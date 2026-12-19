import 'package:flutter/material.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../core/theme.dart';
import '../moteur/moteur_mobile.dart';

/// LE TÉLÉPHONE ATTRIBUÉ (Direction, 24/11/2026) : la mère a attribué le code d'appairage à un utilisateur système. La PREMIÈRE ouverture se fait avec ce CODE (gardé en empreinte,
/// valable une fois), puis l'utilisateur DÉFINIT son mot de passe local (politique de la clinique) ; ce mot de passe remplace le code PIN. Un téléphone non attribué garde son code PIN.

/// L'en-tête des écrans du téléphone attribué : le nom, le rôle et l'agent que la mère a attribués (jamais saisis ici).
class EnteteAttribue extends StatelessWidget {
  const EnteteAttribue({super.key, required this.utilisateur});
  final UtilisateurAttribueMobile utilisateur;

  @override
  Widget build(BuildContext context) {
    // Essai piloté du 25/11/2026 : le nom s'affichait deux fois (en gras, puis dans le libellé « nom (rôle) ») ; la sous-ligne est le RÔLE seul (règle du domaine).
    final role = appSousLigneAttribue(nom: utilisateur.nom, libelle: utilisateur.libelle, role: utilisateur.role);
    return Semantics(
      container: true,
      label: 'Utilisateur attribué ${utilisateur.nom}',
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('Téléphone attribué à', style: TextStyle(fontSize: 12)),
        Text(utilisateur.nom, key: const Key('attribue-nom'), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        if (role != null) Text(role, key: const Key('attribue-role'), textAlign: TextAlign.center),
      ]),
    );
  }
}

Future<MobPinCompteur> _echec(CoffrePin coffre, DateTime maintenant) async {
  if (!mobPinBlocageActif) return const MobPinCompteur();
  final c = await coffre.compteur();
  final essais = c.essais + 1;
  final n = essais >= mobPinEssaisMax
      ? MobPinCompteur(essais: 0, bloqueJusquaMs: maintenant.add(mobPinBlocage).millisecondsSinceEpoch)
      : MobPinCompteur(essais: essais, bloqueJusquaMs: c.bloqueJusquaMs);
  await coffre.poserCompteur(n);
  return n;
}

String? _bloque(MobPinCompteur c, DateTime maintenant) {
  final b = c.bloqueJusquaMs;
  if (!mobPinBlocageActif || b == null || b <= maintenant.millisecondsSinceEpoch) return null;
  final s = ((b - maintenant.millisecondsSinceEpoch) / 1000).ceil();
  return 'Trop d’essais : réessayez dans $s s.';
}

/// PREMIÈRE CONNEXION : le code d'appairage, puis la définition du mot de passe local.
class EcranPremiereConnexionMobile extends StatefulWidget {
  const EcranPremiereConnexionMobile({super.key, required this.compte, required this.coffre, required this.termine, this.horloge});
  final ExtensionsCompte compte;
  final CoffrePin coffre;
  final VoidCallback termine;
  final DateTime Function()? horloge;

  @override
  State<EcranPremiereConnexionMobile> createState() => _EtatPremiere();
}

class _EtatPremiere extends State<EcranPremiereConnexionMobile> {
  // Le verrou est posé AU-DESSUS du navigateur de l'application (aucun `Overlay` hérité) : l'écran porte le sien, que demandent les champs de saisie.
  late final OverlayEntry _entree = OverlayEntry(builder: _construire);

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _entree.markNeedsBuild();
  }

  @override
  void didUpdateWidget(covariant oldWidget) {
    super.didUpdateWidget(oldWidget);
    _entree.markNeedsBuild();
  }

  @override
  Widget build(BuildContext context) => Overlay(initialEntries: [_entree]);

  final _code = TextEditingController(), _mdp = TextEditingController(), _conf = TextEditingController();
  bool _codeBon = false, _occupe = false;
  String _message = '';

  DateTime _maintenant() => (widget.horloge ?? DateTime.now)();

  @override
  void dispose() {
    _code.dispose();
    _mdp.dispose();
    _conf.dispose();
    super.dispose();
  }

  Future<void> _validerCode() async {
    if (_occupe) return;
    final bloque = _bloque(await widget.coffre.compteur(), _maintenant());
    if (bloque != null) {
      setState(() => _message = bloque);
      return;
    }
    setState(() => _occupe = true);
    final bon = await widget.compte.verifierCodeAppairage(_code.text);
    if (!mounted) return;
    if (bon && widget.compte.codePremiereConnexionConsomme) {
      final r = uaRefus(uaCodeDejaUtilise);
      setState(() {
        _occupe = false;
        _message = '${r.motif} ${r.geste}.';
      });
      return;
    }
    if (!bon) {
      final c = await _echec(widget.coffre, _maintenant());
      final r = uaRefus(uaCodeAppairageInvalide);
      if (!mounted) return;
      setState(() {
        _occupe = false;
        _message = _bloque(c, _maintenant()) ?? '${r.motif} ${r.geste}.';
      });
      return;
    }
    await widget.coffre.poserCompteur(const MobPinCompteur());
    setState(() {
      _occupe = false;
      _codeBon = true;
      _message = '';
    });
  }

  Future<void> _definir() async {
    if (_occupe) return;
    final u = widget.compte.utilisateurAttribue;
    final r = uaRefusNouveauMotDePasse(_mdp.text, _conf.text, identifiant: u?.id, ancien: _code.text);
    if (r != null) {
      setState(() => _message = '${r.motif} ${r.geste}.');
      return;
    }
    setState(() => _occupe = true);
    await widget.coffre.definir(_mdp.text);
    await widget.compte.consommerCodeAppairage();
    if (!mounted) return;
    setState(() => _occupe = false);
    widget.termine();
  }

  Widget _construire(BuildContext context) {
    final u = widget.compte.utilisateurAttribue;
    return Scaffold(
      appBar: AppBar(title: const Text('Première connexion')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (u != null) EnteteAttribue(utilisateur: u),
              const SizedBox(height: 16),
              Icon(Icons.key_outlined, size: 40, color: ThemeSigh.navy),
              const SizedBox(height: 12),
              if (!_codeBon) ...[
                const Text('Saisissez le code d’appairage remis par la clinique. Il ne sert qu’une fois : vous choisirez ensuite votre mot de passe.',
                    key: Key('premiere-invite'), textAlign: TextAlign.center),
                const SizedBox(height: 16),
                TextField(
                    key: const Key('premiere-code'),
                    controller: _code,
                    obscureText: true,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(labelText: 'Code d’appairage', border: OutlineInputBorder()),
                    onSubmitted: (_) => _validerCode()),
                const SizedBox(height: 16),
                FilledButton(key: const Key('premiere-valider-code'), onPressed: _validerCode, child: const Text('Valider le code')),
              ] else ...[
                const Text('Définissez votre mot de passe : il remplace le code PIN et reste sur ce téléphone, haché. Il vous sera demandé à chaque ouverture.',
                    key: Key('premiere-definir'), textAlign: TextAlign.center),
                const SizedBox(height: 16),
                TextField(
                    key: const Key('premiere-mdp'),
                    controller: _mdp,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Nouveau mot de passe', border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextField(
                    key: const Key('premiere-confirmation'),
                    controller: _conf,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Confirmer le mot de passe', border: OutlineInputBorder()),
                    onSubmitted: (_) => _definir()),
                const SizedBox(height: 16),
                FilledButton(key: const Key('premiere-definir-bouton'), onPressed: _definir, child: const Text('Définir mon mot de passe')),
              ],
              const SizedBox(height: 12),
              Text(_message, key: const Key('premiere-message'), textAlign: TextAlign.center, style: TextStyle(color: ThemeSigh.danger)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// L'OUVERTURE d'un téléphone attribué : son mot de passe local (le code PIN ne vaut pas pour lui). Trois essais, puis un blocage, comme le code PIN.
class EcranMotDePasseMobile extends StatefulWidget {
  const EcranMotDePasseMobile({super.key, required this.compte, required this.coffre, required this.ouvrir, this.horloge});
  final ExtensionsCompte compte;
  final CoffrePin coffre;
  final VoidCallback ouvrir;
  final DateTime Function()? horloge;

  @override
  State<EcranMotDePasseMobile> createState() => _EtatMotDePasse();
}

class _EtatMotDePasse extends State<EcranMotDePasseMobile> {
  // Le verrou est posé AU-DESSUS du navigateur de l'application (aucun `Overlay` hérité) : l'écran porte le sien, que demandent les champs de saisie.
  late final OverlayEntry _entree = OverlayEntry(builder: _construire);

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _entree.markNeedsBuild();
  }

  @override
  void didUpdateWidget(covariant oldWidget) {
    super.didUpdateWidget(oldWidget);
    _entree.markNeedsBuild();
  }

  @override
  Widget build(BuildContext context) => Overlay(initialEntries: [_entree]);

  final _mdp = TextEditingController();
  String _message = '';
  bool _occupe = false;

  DateTime _maintenant() => (widget.horloge ?? DateTime.now)();

  @override
  void dispose() {
    _mdp.dispose();
    super.dispose();
  }

  Future<void> _ouvrir() async {
    if (_occupe) return;
    final bloque = _bloque(await widget.coffre.compteur(), _maintenant());
    if (bloque != null) {
      setState(() => _message = bloque);
      return;
    }
    setState(() => _occupe = true);
    if (await widget.coffre.verifier(_mdp.text)) {
      await widget.coffre.poserCompteur(const MobPinCompteur());
      if (!mounted) return;
      setState(() => _occupe = false);
      widget.ouvrir();
      return;
    }
    // Le code d'appairage ressaisi est dit tel quel : il a servi (CODE_DEJA_UTILISE), ce n'est pas un mot de passe.
    final code = widget.compte.codePremiereConnexionConsomme && await widget.compte.verifierCodeAppairage(_mdp.text);
    final c = await _echec(widget.coffre, _maintenant());
    if (!mounted) return;
    final r = uaRefus(uaCodeDejaUtilise);
    setState(() {
      _occupe = false;
      _mdp.clear();
      _message = _bloque(c, _maintenant()) ?? (code ? '${r.motif} ${r.geste}.' : 'Mot de passe incorrect.');
    });
  }

  Widget _construire(BuildContext context) {
    final u = widget.compte.utilisateurAttribue;
    return Scaffold(
      appBar: AppBar(title: const Text('Ouvrir l’application')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (u != null) EnteteAttribue(utilisateur: u),
              const SizedBox(height: 16),
              Icon(Icons.lock_outline, size: 40, color: ThemeSigh.navy),
              const SizedBox(height: 16),
              TextField(
                  key: const Key('mdp-saisie'),
                  controller: _mdp,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Mot de passe', border: OutlineInputBorder()),
                  onSubmitted: (_) => _ouvrir()),
              const SizedBox(height: 16),
              FilledButton(key: const Key('mdp-ouvrir'), onPressed: _ouvrir, child: const Text('Ouvrir')),
              const SizedBox(height: 12),
              Text(_message, key: const Key('mdp-message'), textAlign: TextAlign.center, style: TextStyle(color: ThemeSigh.danger)),
            ]),
          ),
        ),
      ),
    );
  }
}
