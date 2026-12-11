import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../import/selecteurs_import.dart' show ChoisirFichierImport, FichierChoisi;
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../sonorisation/sonorisation_poste.dart';
import 'cfa_commun.dart';

/// `cfg-sonorisation` : « Sonorisation » (Direction, 02/12/2026, `docs/prd/PRD-sonorisation.md`). Les annonces vocales de CE poste : activation par événement, « Écouter »,
/// « Importer un enregistrement (WAV) » (la voix humaine prend le pas sur la voix livrée), « Rétablir la voix livrée », volume, sourdine, plages silencieuses, délai anti-rafale.
/// Les réglages sont PROPRES au poste (jamais synchronisés), versionnés par date ; aucune phrase ne porte de donnée de patient. L'écran n'est pas dans la maquette : il est ajouté au
/// ruban par `DonneesNavigation.adapterManifeste`, ses droits sont ceux de « Paramètres système » (administrateur système et Direction).
class EcranSonorisation extends StatefulWidget with EcranMaquette {
  const EcranSonorisation({super.key, this.service});

  /// Le service de lecture ; absent : celui du poste. Un test pose le sien (faux lanceur).
  final SonorisationPoste? service;

  /// Le sélecteur du WAV, INJECTABLE (aucun test ne dépend d'une boîte de dialogue native).
  static ChoisirFichierImport choisirWav = _choisirWavNatif;

  static Future<FichierChoisi?> _choisirWavNatif() async {
    final f = await FilePicker.pickFile(dialogTitle: 'Enregistrement à importer (.wav)', type: FileType.custom, allowedExtensions: const ['wav']);
    if (f == null) return null;
    return FichierChoisi(f.name, await f.readAsBytes());
  }

  @override
  String get titre => 'Sonorisation';

  @override
  String get description => 'Les annonces vocales de ce poste : quels événements parlent, à quel volume, à quelles heures, et avec quelle voix.';

  @override
  String get regle =>
      'Aucun nom de patient n’est jamais prononcé : les phrases disent le fait, la fiche reste à l’écran. Une voix enregistrée (importée ici) prend le pas sur la voix livrée, elle-même suivie d’une synthèse vocale hors ligne. Ces réglages sont propres à ce poste.';

  @override
  State<EcranSonorisation> createState() => _EtatSonorisation();
}

class _EtatSonorisation extends State<EcranSonorisation> {
  late final SonorisationPoste _s = widget.service ?? SonorisationPoste.courant;
  late ReglagesSonorisation _r = _s.reglages;
  late List<({TextEditingController debut, TextEditingController fin})> _plages = _plagesDe(_r);
  late final TextEditingController _rafale = TextEditingController(text: '${_r.delaiAntiRafaleSecondes}');
  late final TextEditingController _rappel = TextEditingController(text: '${_r.rappelRendezVousMinutes}');
  bool _modifie = false;
  String? _enCours;
  final Map<String, String> _sources = {};

  List<({TextEditingController debut, TextEditingController fin})> _plagesDe(ReglagesSonorisation r) =>
      [for (final p in r.plages) (debut: TextEditingController(text: PlageSilencieuse.hhmm(p.debutMin)), fin: TextEditingController(text: PlageSilencieuse.hhmm(p.finMin)))];

  @override
  void initState() {
    super.initState();
    _chargerSources();
  }

  @override
  void dispose() {
    _rafale.dispose();
    _rappel.dispose();
    for (final p in _plages) {
      p.debut.dispose();
      p.fin.dispose();
    }
    super.dispose();
  }

  Future<void> _chargerSources() async {
    for (final e in catalogueSonore) {
      final src = await _s.sourceDe(e.code);
      if (!mounted) return;
      setState(() => _sources[e.code] = src);
    }
  }

  void _toucher(VoidCallback f) => setState(() {
        f();
        _modifie = true;
      });

  ReglagesSonorisation _brouillon() {
    final plages = <PlageSilencieuse>[];
    for (final p in _plages) {
      final d = PlageSilencieuse.minutesDe(p.debut.text), f = PlageSilencieuse.minutesDe(p.fin.text);
      if (d == null || f == null) throw const FormatException('plage');
      plages.add(PlageSilencieuse(d, f));
    }
    final delai = int.tryParse(_rafale.text.trim());
    if (delai == null) throw const FormatException('delai');
    final rappel = int.tryParse(_rappel.text.trim());
    if (rappel == null) throw const FormatException('rappel');
    return _r.avec(plages: plages, delaiAntiRafaleSecondes: delai, rappelRendezVousMinutes: rappel);
  }

  void _enregistrer() {
    final c = ContexteEcran.of(context);
    ReglagesSonorisation n;
    try {
      n = _brouillon();
    } on FormatException catch (e) {
      final refus = e.message == 'plage'
          ? const RefusSonorisation(sonRefusPlage, 'Une plage silencieuse n’est pas une heure lisible.', 'Saisir les heures au format HH:mm, par exemple 22:00.')
          : e.message == 'rappel'
              ? const RefusSonorisation(sonRefusDelai, 'L’avance du rappel de rendez-vous n’est pas un nombre de minutes.', 'Saisir un nombre entier de minutes (0 : pas de rappel).')
              : const RefusSonorisation(sonRefusDelai, 'Le délai anti-rafale n’est pas un nombre de secondes.', 'Saisir un nombre entier de secondes.');
      ToastsSigh.afficher(context, '${refus.motif} ${refus.geste}', type: TypeToast.erreur, detail: refus.code);
      return;
    }
    final refus = _s.enregistrer(n, auteur: c.utilisateur);
    if (refus.isNotEmpty) {
      ToastsSigh.afficher(context, '${refus.first.motif} ${refus.first.geste}', type: TypeToast.erreur, detail: refus.first.code);
      return;
    }
    setState(() {
      _r = n;
      _modifie = false;
    });
    ToastsSigh.afficher(context, 'Réglages de sonorisation enregistrés pour ce poste.', type: TypeToast.succes);
  }

  Future<void> _ecouter(String code) async {
    setState(() => _enCours = code);
    final r = await _s.ecouter(code);
    if (!mounted) return;
    setState(() => _enCours = null);
    if (!r.jouee) {
      ToastsSigh.afficher(context, 'Rien n’a pu être joué sur ce poste (aucun moteur vocal ni périphérique audio).', type: TypeToast.attention, detail: r.motif);
    }
  }

  Future<void> _importer(String code) async {
    final f = await EcranSonorisation.choisirWav();
    if (f == null || !mounted) return;
    final refus = _s.importer(code, f.octets);
    if (refus != null) {
      ToastsSigh.afficher(context, '${refus.motif} ${refus.geste}', type: TypeToast.erreur, detail: refus.code);
      return;
    }
    final src = await _s.sourceDe(code);
    if (!mounted) return;
    setState(() => _sources[code] = src);
    ToastsSigh.afficher(context, 'Enregistrement importé : cette voix prend le pas sur la voix livrée sur ce poste.', type: TypeToast.succes);
  }

  Future<void> _retablir(String code) async {
    _s.retablir(code);
    final src = await _s.sourceDe(code);
    if (!mounted) return;
    setState(() => _sources[code] = src);
    ToastsSigh.afficher(context, 'Voix livrée rétablie.', type: TypeToast.succes);
  }

  static String _libelleSource(String? s) => switch (s) {
        'enregistrement' => 'Enregistrement du poste',
        'livre' => 'Voix livrée (synthèse neuronale)',
        'synthese' => 'Synthèse vocale du système',
        _ => '…',
      };

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final peut = c.droit.editer;
    return cfaPile([
      if (!peut) const NoteSigh('Lecture seule : régler la sonorisation est réservé à l’administrateur système et à la Direction.', ton: TonSigh.info, icone: LucideIcons.lock),
      const NoteSigh(
          'Les voix livrées sont générées par synthèse neuronale (ce ne sont pas des enregistrements humains) : des enregistrements humains pourront les remplacer (même nom de fichier, ou « Importer un enregistrement » ci-dessous). '
          'Plage silencieuse, volume et délai anti-rafale sont des valeurs d’attente, à valider par la Direction.',
          key: Key('sonorisation:note-voix'),
          ton: TonSigh.info,
          icone: LucideIcons.volume2),
      SectionSigh(titre: 'Réglages de ce poste', child: Padding(padding: const EdgeInsets.all(16), child: _reglages(peut))),
      for (final cat in categoriesSonores.entries)
        SectionSigh(titre: cat.value, child: Column(children: [for (final e in catalogueSonore.where((x) => x.categorie == cat.key)) _ligne(e, peut)])),
    ]);
  }

  Widget _reglages(bool peut) {
    const style = TextStyle(fontSize: 13, height: 20 / 13, color: JetonsShell.slate700);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Checkbox(
            key: const Key('sonorisation:sourdine'),
            value: _r.sourdine,
            onChanged: peut ? (v) => _toucher(() => _r = _r.avec(sourdine: v == true)) : null,
            activeColor: JetonsShell.navy900,
            visualDensity: VisualDensity.compact),
        const Expanded(child: Text('Sourdine : aucune annonce sur ce poste, sauf les alertes critiques', style: style)),
      ]),
      Row(children: [
        const SizedBox(width: 130, child: Text('Volume', style: style)),
        Expanded(
            child: Slider(
                key: const Key('sonorisation:volume'),
                value: _r.volume.clamp(0, 100).toDouble(),
                min: 0,
                max: 100,
                divisions: 20,
                label: '${_r.volume}',
                onChanged: peut ? (v) => _toucher(() => _r = _r.avec(volume: v.round())) : null)),
        SizedBox(width: 90, child: Text('${_r.volume} %${_r.volume == 0 ? ' (muet)' : ''}', style: style)),
      ]),
      // PLANCHER des alertes critiques (décision du 03/12/2026) : un volume réglé plus bas est relevé à ce minimum pour elles seules.
      Padding(
          padding: const EdgeInsets.only(left: 130, bottom: 6),
          child: Text('Alertes critiques : volume minimum ${_r.volumePlancherCritique} %', key: const Key('sonorisation:plancher-critique'), style: style.copyWith(fontWeight: FontWeight.w600))),
      Row(children: [
        const SizedBox(width: 130, child: Text('Anti-rafale (s)', style: style)),
        SizedBox(
            width: 90,
            child: TextField(
                key: const Key('sonorisation:rafale'),
                controller: _rafale,
                enabled: peut,
                keyboardType: TextInputType.number,
                style: style,
                onChanged: (_) => setState(() => _modifie = true))),
        const SizedBox(width: 12),
        const Expanded(child: Text('Jamais deux annonces identiques à moins de ce délai.', style: style)),
      ]),
      Row(children: [
        const SizedBox(width: 130, child: Text('Rappel de rendez-vous (min)', style: style)),
        SizedBox(
            width: 90,
            child: TextField(
                key: const Key('sonorisation:rappel'),
                controller: _rappel,
                enabled: peut,
                keyboardType: TextInputType.number,
                style: style,
                onChanged: (_) => setState(() => _modifie = true))),
        const SizedBox(width: 12),
        const Expanded(child: Text('Combien de minutes avant l’heure du rendez-vous (0 : pas de rappel).', style: style)),
      ]),
      const SizedBox(height: 8),
      const Text('Plages silencieuses (aucune annonce, y compris à cheval sur minuit, sauf les alertes critiques)', style: style),
      for (final (i, p) in _plages.indexed)
        Row(key: Key('sonorisation:plage-$i'), children: [
          const SizedBox(width: 60, child: Text('De', style: style)),
          SizedBox(width: 80, child: TextField(key: Key('sonorisation:plage-$i-debut'), controller: p.debut, enabled: peut, style: style, onChanged: (_) => setState(() => _modifie = true))),
          const SizedBox(width: 12),
          const Text('à', style: style),
          const SizedBox(width: 12),
          SizedBox(width: 80, child: TextField(key: Key('sonorisation:plage-$i-fin'), controller: p.fin, enabled: peut, style: style, onChanged: (_) => setState(() => _modifie = true))),
          if (peut)
            BoutonIcone(
                icone: LucideIcons.trash2,
                libelle: 'Retirer la plage',
                onPressed: () => _toucher(() {
                      final x = _plages.removeAt(i);
                      x.debut.dispose();
                      x.fin.dispose();
                    })),
        ]),
      if (peut)
        Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(children: [
              BoutonSigh(
                  key: const Key('sonorisation:plage-ajouter'),
                  libelle: 'Ajouter une plage',
                  icone: LucideIcons.plus,
                  taille: TailleBouton.sm,
                  variante: VarianteBouton.secondaire,
                  onPressed: () => _toucher(() => _plages = [..._plages, (debut: TextEditingController(text: '12:00'), fin: TextEditingController(text: '13:00'))])),
              const SizedBox(width: 12),
              BoutonSigh(key: const Key('sonorisation:enregistrer'), libelle: 'Enregistrer les réglages', icone: LucideIcons.save, onPressed: _modifie ? _enregistrer : null),
              if (_modifie) const Padding(padding: EdgeInsets.only(left: 12), child: Text('Modifications non enregistrées', style: style)),
            ])),
    ]);
  }

  Widget _ligne(EvenementSonore e, bool peut) {
    const style = TextStyle(fontSize: 13, height: 20 / 13, color: JetonsShell.slate700);
    final perso = _s.aEnregistrementPersonnalise(e.code);
    return Container(
      key: Key('sonorisation:ligne-${e.code}'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: JetonsShell.slate200))),
      child: Row(children: [
        Checkbox(
            key: Key('sonorisation:actif-${e.code}'),
            value: _r.actif(e.code),
            onChanged: peut ? (v) => _toucher(() => _r = _r.avecEvenement(e.code, v == true)) : null,
            activeColor: JetonsShell.navy900,
            visualDensity: VisualDensity.compact),
        Expanded(
            flex: 3,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(e.libelle, style: const TextStyle(fontSize: 13, height: 20 / 13, fontWeight: FontWeight.w500, color: JetonsShell.slate800)),
              if (e.critique)
                Text('Critique : passe toujours', key: Key('sonorisation:critique-${e.code}'), style: style.copyWith(fontWeight: FontWeight.w600, color: JetonsShell.danger700)),
              Text('« ${_s.phrase(e.code) ?? e.gabarit} »', style: style),
            ])),
        Expanded(flex: 2, child: Text(_libelleSource(_sources[e.code]), key: Key('sonorisation:source-${e.code}'), style: style)),
        BoutonSigh(
            key: Key('sonorisation:ecouter-${e.code}'),
            libelle: _enCours == e.code ? 'Lecture…' : 'Écouter',
            icone: LucideIcons.volume2,
            taille: TailleBouton.sm,
            variante: VarianteBouton.secondaire,
            onPressed: _enCours == null ? () => _ecouter(e.code) : null),
        if (peut) ...[
          const SizedBox(width: 8),
          BoutonSigh(
              key: Key('sonorisation:importer-${e.code}'),
              libelle: 'Importer un enregistrement (WAV)',
              icone: LucideIcons.fileUp,
              taille: TailleBouton.sm,
              variante: VarianteBouton.secondaire,
              onPressed: () => _importer(e.code)),
          if (perso) ...[
            const SizedBox(width: 8),
            BoutonSigh(
                key: Key('sonorisation:retablir-${e.code}'),
                libelle: 'Rétablir la voix livrée',
                icone: LucideIcons.rotateCcw,
                taille: TailleBouton.sm,
                variante: VarianteBouton.fantome,
                onPressed: () => _retablir(e.code)),
          ],
        ],
      ]),
    );
  }
}
