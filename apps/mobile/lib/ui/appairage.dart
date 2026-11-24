import 'package:flutter/material.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show IdentiteClinique, RefusMobile, mobMessageReappairage;

import '../moteur/moteur_mobile.dart';

/// Le refus d'un appairage, DIT EN FRANÇAIS (code expiré, code déjà utilisé, appareil déjà appairé, relais injoignable…) : le moteur lève `code|motif|geste` ; un autre message est rendu tel quel.
String phraseRefusAppairageMobile(Object e) {
  final brut = e is StateError ? e.message : '$e';
  final parts = brut.split('|');
  final code = parts.first;
  final motif = parts.length > 1 ? parts[1] : '';
  final geste = parts.length > 2 ? parts[2] : '';
  final base = switch (code) {
    'code_expire' => 'Ce code a expiré : demandez un nouveau code à la clinique.',
    'code_utilise' => 'Ce code a déjà servi (il ne sert qu’une fois) : demandez un nouveau code à la clinique.',
    'code_invalide' => 'Code d’appairage inconnu : vérifiez-le ou demandez un nouveau code à la clinique.',
    'appareil_deja_appaire' => 'Ce téléphone est déjà appairé : la clinique doit le révoquer, puis vous donner un nouveau code.',
    'relais_injoignable' => motif.isEmpty ? 'Le relais ne répond pas : vérifiez l’adresse du relais et la connexion Internet.' : motif,
    'agent_requis' => 'Le nom de l’agent est obligatoire : aucune action anonyme.',
    _ => motif.isNotEmpty ? motif : 'Appairage refusé : $code',
  };
  return geste.isEmpty || base.contains(geste) ? base : '$base $geste.';
}

/// Appairage : code à usage unique + clé de clinique (scannée par QR sur le vrai téléphone, collée ici) + nom de l'agent. Le profil et la fonction viennent du code.
class EcranAppairage extends StatefulWidget {
  const EcranAppairage({super.key, required this.moteur, required this.apres, this.reappairage = false, this.agentInitial = ''});
  final MoteurMobile moteur;
  final VoidCallback apres;

  /// RÉAPPAIRAGE (23/11/2026) : un téléphone déjà appairé reprend un NOUVEAU code qui nomme son service ; le nom d'appairage ([agentInitial]) est proposé (l'exécutant d'une administration est retrouvé par lui).
  final bool reappairage;
  final String agentInitial;

  @override
  State<EcranAppairage> createState() => _EcranAppairageState();
}

class _EcranAppairageState extends State<EcranAppairage> {
  final _code = TextEditingController();
  final _cle = TextEditingController();
  late final TextEditingController _agent = TextEditingController(text: widget.agentInitial);
  final _relais = TextEditingController();
  String? _erreur;
  bool _en = false;

  Future<void> _valider() async {
    if (_code.text.trim().isEmpty || _cle.text.trim().isEmpty) {
      setState(() => _erreur = 'Le code d’appairage et la clé de clinique sont obligatoires.');
      return;
    }
    if (_agent.text.trim().isEmpty) {
      setState(() => _erreur = 'Le nom de l’agent est obligatoire : aucune action anonyme.');
      return;
    }
    setState(() {
      _en = true;
      _erreur = null;
    });
    try {
      final m = widget.moteur;
      if (widget.reappairage && m is ExtensionsSynchro) {
        await (m as ExtensionsSynchro).reappairer(code: _code.text.trim().toUpperCase(), cleClinique: _cle.text.trim(), agent: _agent.text.trim());
      } else {
        await m.appairer(code: _code.text.trim().toUpperCase(), cleClinique: _cle.text.trim(), agent: _agent.text.trim(), relais: _relais.text.trim());
      }
      widget.apres();
    } on RefusMobile catch (e) {
      // Un réappairage refusé ne change rien : l'ancienne session reste (phrase sans jargon, geste).
      if (mounted) setState(() => _erreur = '${e.motif} ${e.geste}');
    } catch (e) {
      if (mounted) setState(() => _erreur = phraseRefusAppairageMobile(e));
    } finally {
      if (mounted) setState(() => _en = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.reappairage ? '${IdentiteClinique.logiciel}, réappairage' : '${IdentiteClinique.logiciel}, appairage')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (widget.reappairage) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text('$mobMessageReappairage.', key: const Key('reappairage-titre'), style: const TextStyle(fontWeight: FontWeight.w700))),
        const Text('Demandez un code à la mère (DAF / administrateur) : il ne sert qu’une fois. Le profil du téléphone et la fonction du soignant sont fixés par ce code : ils ne se choisissent pas ici.'),
        const SizedBox(height: 12),
        TextField(key: const Key('code'), controller: _code, decoration: const InputDecoration(labelText: 'Code d’appairage')),
        const SizedBox(height: 12),
        TextField(key: const Key('cle'), controller: _cle, decoration: const InputDecoration(labelText: 'Clé de clinique (QR)'), obscureText: true),
        const SizedBox(height: 12),
        TextField(key: const Key('agent'), controller: _agent, decoration: const InputDecoration(labelText: 'Nom de l’agent')),
        if (!widget.reappairage) ...[
          const SizedBox(height: 12),
          TextField(
              key: const Key('relais'),
              controller: _relais,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(
                  labelText: 'Adresse du relais (facultatif)',
                  helperText: 'Laisser vide pour le relais de la clinique. Essai en réseau local : http://adresse:port (émulateur Android : http://10.0.2.2:8100).')),
        ],
        ValueListenableBuilder<EtatMobile>(
          valueListenable: widget.moteur.etat,
          builder: (_, e, __) => e.enAttenteClinique
              ? const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text('Téléphone appairé. En attente de la clinique : elle vous attribue votre profil et votre fonction dès qu’elle est joignable (proposition à valider).',
                      key: Key('attente-clinique')))
              : const SizedBox.shrink(),
        ),
        if (_erreur != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_erreur!, key: const Key('erreur'), style: TextStyle(color: Theme.of(context).colorScheme.error))),
        const SizedBox(height: 16),
        FilledButton(key: const Key('appairer'), onPressed: _en ? null : _valider, child: Text(_en ? 'Appairage…' : (widget.reappairage ? 'Réapparier ce téléphone' : 'Appairer ce téléphone'))),
      ]),
    );
  }
}
