import 'package:flutter/material.dart';

import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/config_poste.dart';
import '../core/controleur_poste.dart';
import '../core/theme.dart';
import '../kit/kit.dart';
import '../mere/activation.dart';
import 'auth/ins_modale.dart' show confirmerRemplacementMere;
import '../shell/contexte_ecran.dart';
import '../sync/etat_sync.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show dateFR;

/// « Ce poste » : où l'on active le MODE MÈRE sur le serveur local, et où on le désactive. Réservé à l'administrateur
/// et à la DAF. Un seul poste peut être mère : le relais refuse la deuxième déclaration en nommant la première.
class ReglagesPoste extends StatefulWidget with EcranMaquette {
  const ReglagesPoste({super.key, required this.controleur, this.etatSync});
  final ControleurPoste controleur;

  /// L'état vivant du lien de synchronisation (celui de la pastille) ; absent : le bloc de santé le dit.
  final SourceEtatSync? etatSync;

  // L'en-tête de `cfg-poste` de la maquette (titre, description, règle) : le mode du poste se lit en deux indicateurs, puis la note de ce qu'il exige.
  @override
  String get titre => 'Ce poste';
  @override
  String get description => 'Mode du poste : fileul ou mère. La mère est le même logiciel avec ses modules complémentaires (synchronisation, supervision, sauvegardes).';
  @override
  String get regle =>
      'Il ne peut y avoir qu’un seul poste mère par clinique : le relais refuse une seconde déclaration en nommant la première. L’activation est atomique : si le service ne démarre pas, le poste reste fileul.';

  @override
  State<ReglagesPoste> createState() => _ReglagesPosteState();
}

class _ReglagesPosteState extends State<ReglagesPoste> {
  final _relais = TextEditingController();
  final _secret = TextEditingController();
  final _cle = TextEditingController();
  final _nom = TextEditingController(text: 'Serveur de la clinique');
  String? _erreur;
  String? _codeErreur;
  ActivationRefusee? _refus;
  bool _occupe = false;

  /// REMPLACEMENT DE LA MÈRE : la saisie du nom de l'ancienne mère d'abord (confirmation renforcée), puis l'activation avec `remplacer`.
  Future<void> _remplacer() async {
    final ancienne = _refus?.etiquetteActuelle;
    if (ancienne == null) return;
    final saisi = await confirmerRemplacementMere(context, ancienne);
    if (saisi == null || !mounted) return;
    await _activer(remplacer: true, confirmation: saisi);
  }

  Future<void> _activer({bool remplacer = false, String? confirmation}) async {
    setState(() {
      _occupe = true;
      _erreur = null;
      _codeErreur = null;
      _refus = null;
    });
    try {
      await widget.controleur.activer(
          relais: _relais.text,
          secretMere: _secret.text,
          cleClinique: _cle.text,
          nomPoste: _nom.text,
          remplacer: remplacer,
          confirmation: confirmation);
      _secret.clear();
      _cle.clear();
    } on ActivationRefusee catch (e) {
      if (mounted) {
        setState(() {
          _erreur = '${e.motif}${e.geste.isEmpty ? '' : ' ${e.geste}.'} (${e.code})';
          _codeErreur = e.code;
          _refus = e;
        });
      }
    } finally {
      if (mounted) setState(() => _occupe = false);
    }
  }

  Future<void> _desactiver() async {
    setState(() => _occupe = true);
    try {
      await widget.controleur.desactiver(secretMere: _secret.text);
      _secret.clear();
    } finally {
      if (mounted) setState(() => _occupe = false);
    }
  }


  /// Sous cette largeur, les deux blocs s'empilent (formulaire d'abord).
  static const largeurDeuxBlocs = 900.0;

  static String _quand(DateTime d) =>
      '${dateFR(d)} à ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  static String _duree(Duration d) {
    if (d.inMinutes >= 60) return '${d.inHours} h ${d.inMinutes % 60} min';
    if (d.inMinutes >= 1) return '${d.inMinutes} min';
    return '${d.inSeconds} s';
  }

  /// Une carte de l'écran : titre, puis son contenu.
  Widget _bloc(BuildContext context, Key cle, String titre, IconData icone, List<Widget> enfants) => Card(
      key: cle,
      margin: EdgeInsets.zero,
      child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Icon(icone, size: 18, color: ThemeSigh.navy),
              const SizedBox(width: 8),
              Expanded(child: Text(titre, style: Theme.of(context).textTheme.titleMedium)),
            ]),
            const SizedBox(height: 12),
            ...enfants,
          ])));

  /// Une ligne « libellé : valeur » de l'état de santé.
  Widget _ligne(String libelle, String valeur, {Key? cle}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(flex: 4, child: Text(libelle, style: const TextStyle(fontSize: 12, color: Colors.black54))),
        Expanded(flex: 5, child: Text(valeur, key: cle, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
      ]));

  /// Le BLOC GAUCHE : le formulaire d'activation (ou, sur la mère, la désactivation), les refus nommés.
  Widget _blocFormulaire(BuildContext context, ConfigPoste c) {
    if (!c.estMere) {
      return _bloc(context, const Key('reglages:bloc-formulaire'), 'Activer le mode mère', LucideIcons.server, [
        const Text(
            'Le relais déclare la mère : il exige le secret de la mère et la clé de clinique, saisis ici et jamais conservés dans le fichier des réglages.'),
        const SizedBox(height: 8),
        TextField(
            key: const Key('relais'),
            controller: _relais,
            decoration: const InputDecoration(labelText: 'Adresse du relais', hintText: 'sighcbg.exemple.bj')),
        BasculeMotDePasse(
            cleOeil: const Key('secret:oeil'),
            constructeur: (_, masque, oeil) => TextField(
                key: const Key('secret'),
                controller: _secret,
                obscureText: masque,
                decoration: InputDecoration(labelText: 'Secret de la mère', suffixIcon: oeil))),
        BasculeMotDePasse(
            cleOeil: const Key('cle:oeil'),
            constructeur: (_, masque, oeil) => TextField(
                key: const Key('cle'),
                controller: _cle,
                obscureText: masque,
                decoration: InputDecoration(labelText: 'Clé de clinique', suffixIcon: oeil))),
        TextField(key: const Key('nom'), controller: _nom, decoration: const InputDecoration(labelText: 'Nom de ce poste')),
        if (_erreur != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_erreur!, key: const Key('erreur'), style: TextStyle(color: ThemeSigh.danger)),
          ),
        const SizedBox(height: 12),
        Wrap(spacing: 12, runSpacing: 8, children: [
          FilledButton.icon(
              key: const Key('activer'),
              onPressed: _occupe ? null : _activer,
              icon: const Icon(Icons.dns),
              label: Text(_occupe ? 'Activation…' : 'Activer le mode mère')),
          // Reprise après sinistre : proposée SEULEMENT quand le relais a dit « une mère existe ET elle ne bat plus » (jamais d'emblée, jamais pour une mère vivante),
          // avec la saisie du nom de l'ancienne mère.
          if (_codeErreur == 'mere_deja_active' && (_refus?.remplacementPossible ?? false))
            OutlinedButton(
                key: const Key('remplacer'),
                onPressed: _occupe ? null : _remplacer,
                child: const Text('Remplacer la mère silencieuse')),
        ]),
      ]);
    }
    return _bloc(context, const Key('reglages:bloc-formulaire'), 'Désactiver le mode mère', LucideIcons.power, [
      const Text(
          'Arrête le service de synchronisation, libère la place au relais, conserve toutes les données. Le secret de la mère est demandé.'),
      BasculeMotDePasse(
          cleOeil: const Key('secret:oeil'),
          constructeur: (_, masque, oeil) => TextField(
              key: const Key('secret'),
              controller: _secret,
              obscureText: masque,
              decoration: InputDecoration(labelText: 'Secret de la mère', suffixIcon: oeil))),
      const SizedBox(height: 12),
      Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
              key: const Key('desactiver'),
              onPressed: _occupe ? null : _desactiver,
              icon: const Icon(Icons.power_settings_new),
              label: const Text('Désactiver le mode mère'))),
    ]);
  }

  /// L'état du lien de synchronisation, lu sur la source de la pastille ; rien n'est inventé.
  List<Widget> _etatSynchronisation(EtatSync e) => [
        _ligne('Lien avec le relais / la mère', e.libelle, cle: const Key('sante:lien')),
        if (e.depuis != null && e.niveau != NiveauSync.synchronise)
          _ligne(e.niveau == NiveauSync.horsLigne ? 'Hors ligne depuis' : 'Situation depuis',
              '${_quand(e.depuis!)} (${_duree(DateTime.now().difference(e.depuis!))})'),
        _ligne('File d’attente d’envoi', e.enAttente == 0 ? 'Vide' : '${e.enAttente} opération(s) en attente', cle: const Key('sante:file')),
        _ligne('Refus à traiter', e.aTraiter == 0 ? 'Aucun' : '${e.aTraiter}'),
      ];

  /// Le BLOC DROIT : l'état de santé de la synchronisation, puis l'état de l'activation de la mère.
  Widget _blocSante(BuildContext context, ConfigPoste c) {
    final ctl = widget.controleur;
    final source = widget.etatSync;
    return _bloc(context, const Key('reglages:bloc-sante'), 'État de santé de la synchronisation', LucideIcons.activity, [
      Card(
        margin: EdgeInsets.zero,
        child: ListTile(
          leading: Icon(c.estMere ? Icons.dns : Icons.computer, color: ThemeSigh.navy),
          title: Text(c.estMere ? 'Ce poste est la MÈRE de la clinique' : 'Ce poste est un poste fileul', key: const Key('mode-courant')),
          subtitle: Text(c.estMere
              ? 'Il porte aussi le service de synchronisation et les modules « Poste mère ».'
              : 'Il travaille avec la mère de la clinique ; il peut en devenir la mère (une seule par clinique).'),
        ),
      ),
      if (ctl.avertissement != null)
        Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(ctl.avertissement!, key: const Key('avertissement'), style: TextStyle(color: ThemeSigh.attention))),
      const SizedBox(height: 8),
      if (source == null)
        const NoteSigh('L’état du lien de synchronisation n’est pas disponible sur ce poste.')
      else
        ValueListenableBuilder<EtatSync>(
            valueListenable: source,
            builder: (_, e, __) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _etatSynchronisation(e))),
      const Divider(height: 24),
      Text('État de l’activation de la mère', style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 4),
      _ligne('Mère de la clinique', c.estMere ? 'Active sur ce poste' : 'Pas sur ce poste', cle: const Key('sante:mere')),
      if (c.estMere && ctl.activeDepuis != null) _ligne('Active depuis', _quand(ctl.activeDepuis!)),
      if (c.estMere && ctl.relais.isNotEmpty) _ligne('Relais déclaré', ctl.relais),
      if (c.estMere) _ligne('Nom du poste', c.nomPoste),
      const SizedBox(height: 4),
      const Text('Une seule mère par clinique : le relais refuse une seconde déclaration en nommant la première.',
          style: TextStyle(fontSize: 12, color: Colors.black54)),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controleur,
      builder: (context, _) {
        final c = widget.controleur.config;
        return ListView(shrinkWrap: true, padding: const EdgeInsets.all(16), children: [
          KpiGrilleSigh(kpis: [
            KpiSigh(
                libelle: 'Mode de ce poste',
                valeur: c.estMere ? 'Mère' : 'Fileul',
                icone: c.estMere ? LucideIcons.server : LucideIcons.monitor,
                ton: c.estMere ? TonSigh.succes : TonSigh.navy),
            KpiSigh(libelle: 'Service de synchronisation', valeur: c.estMere ? 'En marche' : 'Arrêté', icone: LucideIcons.power, ton: c.estMere ? TonSigh.succes : TonSigh.neutre),
          ]),
          const SizedBox(height: 16),
          if (!c.estMere)
            const NoteSigh('À faire sur le serveur local uniquement. Exige l’adresse du relais, le secret de la mère et la clé de clinique.')
          else
            const NoteSigh('Les modules du groupe Poste mère sont maintenant disponibles pour l’administrateur et la Direction.', ton: TonSigh.succes, icone: LucideIcons.check),
          const SizedBox(height: 12),
          LayoutBuilder(builder: (context, k) {
            final formulaire = _blocFormulaire(context, c);
            final sante = _blocSante(context, c);
            if (k.maxWidth >= largeurDeuxBlocs) {
              return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: formulaire),
                const SizedBox(width: 16),
                Expanded(child: sante),
              ]);
            }
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [formulaire, const SizedBox(height: 16), sante]);
          }),
        ]);
      },
    );
  }
}
