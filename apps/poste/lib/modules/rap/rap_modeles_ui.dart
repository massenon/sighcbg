import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/modeles_rapports_poste.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import 'rap_modeles_fichiers.dart';

/// LA CARTE « MODÈLES ENREGISTRÉS » du générateur de rapports, devenue ÉDITABLE (Direction, 23/11/2026) : les quatre modèles d'origine (la graine) et les modèles écrits, versionnés par date avec motif.
///
/// Le geste réservé `rapports_modeles_editer` (aucun rôle écrit ici : `gestePeutEcran`, refait par le service à chaque écriture) règle QUI écrit. Sans lui, les commandes « Nouveau modèle »,
/// « Importer », « Modifier », « Dupliquer » et « Archiver » sont ABSENTES (pas grisées) et le modèle s'ouvre en LECTURE SEULE ; l'export (PDF, HTML, texte, JSON) reste offert à tous.
class CarteModelesRapports extends StatefulWidget {
  const CarteModelesRapports({super.key, required this.c, required this.surCharger, required this.surTelecharger});
  final ContexteEcran c;

  /// Précharge le formulaire du générateur avec le modèle (et en prend la COPIE FIGÉE des textes).
  final void Function(BuildContext, RapModeleEdite) surCharger;

  /// Télécharge le PDF du modèle.
  final void Function(BuildContext, RapModeleEdite) surTelecharger;

  @override
  State<CarteModelesRapports> createState() => _CarteModelesRapportsState();
}

class _CarteModelesRapportsState extends State<CarteModelesRapports> {
  bool _archives = false;

  ContexteEcran get c => widget.c;
  bool get _peut => gestePeutEcran(c, gesteRapportsModelesEditer);

  void _dire(BuildContext ctx, RefusRapModele r) => ToastsSigh.afficher(ctx, '${r.code} : ${r.motif}', type: TypeToast.erreur, detail: r.geste);

  Future<void> _exporter(BuildContext ctx, RapModeleEdite m, String format) async {
    final contenu = switch (format) { 'json' => rapModeleExporterJson(m), 'html' => rapModeleExporterHtml(m), _ => rapModeleExporterTexte(m) };
    final nom = m.nom.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-|-$'), '');
    try {
      final chemin = await FichiersModeles.enregistrer(nom.isEmpty ? 'modele' : nom, contenu, format == 'texte' ? 'txt' : format);
      if (!ctx.mounted) return;
      if (chemin == null) {
        ToastsSigh.afficher(ctx, 'Export annulé : aucun fichier n’a été écrit.', type: TypeToast.info);
      } else {
        ToastsSigh.afficher(ctx, 'Modèle exporté.', type: TypeToast.succes, detail: chemin);
      }
    } catch (e) {
      if (ctx.mounted) ToastsSigh.afficher(ctx, 'Export impossible : le fichier n’a pas pu être écrit.', type: TypeToast.erreur, detail: '$e');
    }
  }

  Future<void> _importer(BuildContext ctx) async {
    String? contenu;
    try {
      contenu = await FichiersModeles.choisir();
    } catch (e) {
      if (ctx.mounted) ToastsSigh.afficher(ctx, 'Import impossible : le fichier n’a pas pu être lu.', type: TypeToast.erreur, detail: '$e');
      return;
    }
    if (contenu == null || !ctx.mounted) return;
    final r = ModelesRapportsPoste.importer(c.magasin, role: c.role, contenu: contenu);
    if (r.refus != null) return _dire(ctx, r.refus!);
    ToastsSigh.afficher(ctx, 'Modèle « ${r.modele!.nom} » importé.', type: TypeToast.succes);
  }

  Future<void> _archiver(BuildContext ctx, RapModeleEdite m) async {
    final motif = await confirmerAvecMotif(ctx,
        titre: 'Archiver ce modèle ?',
        message: 'Le modèle « ${m.nom} » n’apparaîtra plus dans la liste. Il n’est pas supprimé : son historique reste entier et il peut être rétabli.',
        libelleOk: 'Archiver',
        motifObligatoire: false);
    if (motif == null || !ctx.mounted) return;
    final r = ModelesRapportsPoste.archiver(c.magasin, role: c.role, code: m.code, motif: motif);
    if (r.refus != null) return _dire(ctx, r.refus!);
    ToastsSigh.afficher(ctx, 'Modèle archivé.', type: TypeToast.succes);
  }

  Future<void> _retablir(BuildContext ctx, RapModeleEdite m) async {
    final motif = await confirmerAvecMotif(ctx, titre: 'Rétablir ce modèle ?', message: 'Le modèle « ${m.nom} » revient dans la liste.', libelleOk: 'Rétablir', motifObligatoire: false);
    if (motif == null || !ctx.mounted) return;
    final r = ModelesRapportsPoste.retablir(c.magasin, role: c.role, code: m.code, motif: motif);
    if (r.refus != null) return _dire(ctx, r.refus!);
    ToastsSigh.afficher(ctx, 'Modèle rétabli.', type: TypeToast.succes);
  }

  void _dupliquer(BuildContext ctx, RapModeleEdite m) {
    final r = ModelesRapportsPoste.dupliquer(c.magasin, role: c.role, code: m.code);
    if (r.refus != null) return _dire(ctx, r.refus!);
    ToastsSigh.afficher(ctx, 'Modèle dupliqué : « ${r.modele!.nom} ».', type: TypeToast.succes);
  }

  Future<void> _action(BuildContext ctx, String a, RapModeleEdite m) async {
    switch (a) {
      case 'ouvrir':
        return modaleModeleRapport(ctx, c, modele: m);
      case 'dupliquer':
        return _dupliquer(ctx, m);
      case 'archiver':
        return _archiver(ctx, m);
      case 'retablir':
        return _retablir(ctx, m);
      case 'json' || 'html' || 'texte':
        return _exporter(ctx, m, a);
    }
  }

  /// Les autres actions d'un modèle, dans une modale du kit (jamais un menu natif) : les commandes d'écriture n'y figurent QUE pour le détenteur du geste (absentes, pas grisées).
  Future<void> _actions(BuildContext ctx, RapModeleEdite m, bool peut) async {
    final modifiable = peut && !m.archive;
    final choix = await afficherModale<String>(ctx,
        titre: m.nom,
        sousTitre: 'Actions du modèle',
        taille: TailleModale.sm,
        corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          for (final (cle, libelle, icone, visible) in [
            ('ouvrir', modifiable ? 'Modifier' : 'Consulter', modifiable ? LucideIcons.pencil : LucideIcons.eye, true),
            ('dupliquer', 'Dupliquer', LucideIcons.copy, modifiable),
            ('html', 'Exporter en HTML', LucideIcons.fileCode, true),
            ('texte', 'Exporter le texte', LucideIcons.fileText, true),
            ('json', 'Exporter en JSON', LucideIcons.fileJson, true),
            ('archiver', 'Archiver', LucideIcons.archive, modifiable),
            ('retablir', 'Rétablir', LucideIcons.archiveRestore, peut && m.archive),
          ])
            if (visible)
              Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Builder(
                      builder: (c2) => BoutonSigh(key: Key('rap:modele:action:$cle'), libelle: libelle, icone: icone, variante: VarianteBouton.secondaire, onPressed: () => Navigator.of(c2).pop(cle)))),
        ]));
    if (choix == null || !ctx.mounted) return;
    await _action(ctx, choix, m);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
        listenable: c.magasin.collection(colModelesRapports),
        builder: (context, _) {
          final modeles = ModelesRapportsPoste.enVigueur(c.magasin, archives: _archives);
          final peut = _peut;
          return CarteSigh(
              titre: 'Modèles enregistrés',
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (peut)
                  Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Wrap(spacing: 8, runSpacing: 8, children: [
                        BoutonSigh(key: const Key('rap:modele:nouveau'), libelle: 'Nouveau modèle', icone: LucideIcons.plus, taille: TailleBouton.sm, onPressed: () => modaleModeleRapport(context, c)),
                        BoutonSigh(
                            key: const Key('rap:modele:importer'),
                            libelle: 'Importer',
                            icone: LucideIcons.upload,
                            variante: VarianteBouton.secondaire,
                            taille: TailleBouton.sm,
                            onPressed: () => _importer(context)),
                      ])),
                for (final (i, m) in modeles.indexed)
                  Padding(
                      padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
                      // Le bouton de la maquette se lit « nom » + « destinataire » SANS espace (écart E1044) : l'infobulle porte cette forme jointe.
                      child: Tooltip(
                          message: '${m.nom}${m.destinataire}',
                          waitDuration: const Duration(milliseconds: 600),
                          child: Container(
                              decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(8), border: Border.all(color: JetonsShell.slate200), color: m.archive ? JetonsShell.slate50 : null),
                              child: Row(children: [
                                Expanded(
                                    child: InkWell(
                                        key: Key('rap:modele:$i'),
                                        borderRadius: BorderRadius.circular(8),
                                        onTap: m.archive ? null : () => widget.surCharger(context, m),
                                        child: Padding(
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                            child: Row(children: [
                                              Container(
                                                  width: 32,
                                                  height: 32,
                                                  decoration: BoxDecoration(color: TonSigh.navy.fond50, borderRadius: BorderRadius.circular(8)),
                                                  child: Icon(LucideIcons.fileText, size: 16, color: TonSigh.navy.icone600)),
                                              const SizedBox(width: 12),
                                              Expanded(
                                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                                Text(m.nom,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: TextStyle(color: m.archive ? JetonsShell.slate500 : JetonsShell.slate800, fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w500)),
                                                Text(
                                                    [
                                                      m.destinataire,
                                                      if (m.archive) 'archivé',
                                                      if (!m.graine) 'v${m.version}',
                                                    ].where((x) => x.isNotEmpty).join(' · '),
                                                    style: const TextStyle(color: JetonsShell.slate500, fontSize: 12, height: 16 / 12)),
                                              ])),
                                            ])))),
                                IconButton(
                                    key: Key('rap:modele:telecharger:$i'),
                                    tooltip: 'Télécharger le PDF du modèle',
                                    visualDensity: VisualDensity.compact,
                                    constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                                    icon: Icon(LucideIcons.download, size: 16, color: TonSigh.navy.icone600),
                                    onPressed: () => widget.surTelecharger(context, m)),
                                IconButton(
                                    key: Key('rap:modele:menu:$i'),
                                    tooltip: 'Autres actions',
                                    visualDensity: VisualDensity.compact,
                                    constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                                    icon: Icon(LucideIcons.ellipsisVertical, size: 16, color: TonSigh.navy.icone600),
                                    onPressed: () => _actions(context, m, peut)),
                              ])))),
                const SizedBox(height: 10),
                InkWell(
                    key: const Key('rap:modele:archives'),
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => setState(() => _archives = !_archives),
                    child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(children: [
                          SizedBox(
                              width: 20,
                              height: 20,
                              child: Checkbox(
                                  value: _archives,
                                  onChanged: (v) => setState(() => _archives = v == true),
                                  activeColor: JetonsShell.navy900,
                                  visualDensity: VisualDensity.compact,
                                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap)),
                          const SizedBox(width: 8),
                          const Text('Afficher les modèles archivés', style: TextStyle(color: JetonsShell.slate600, fontSize: 12, height: 16 / 12)),
                        ]))),
                if (!peut)
                  const NoteSigh('Les modèles s’ouvrent en lecture seule : votre rôle ne détient pas le geste « Éditer les modèles de rapports » (Rôles & permissions).',
                      key: Key('rap:modele:lecture-seule')),
              ]));
        });
  }
}

/// Le brouillon d'un modèle en cours d'édition : lu par le pied de la modale au moment d'enregistrer.
class _Brouillon {
  _Brouillon(RapModeleEdite? m, List<String> destinataires)
      : sections = {...?m?.sections},
        intro = m?.introRiche ?? '',
        conclusion = m?.conclusionRiche ?? '',
        f = ControleurFormulaire([
          // Sur une rangée (Direction, 01/12/2026).
          const ChampDef(nom: 'nom', libelle: 'Nom du modèle', requis: true, col: ColChamp.demi),
          ChampDef(nom: 'destinataire', libelle: 'Destinataire', type: TypeChamp.select, options: [
            const OptionChamp('', '—'),
            for (final d in {...destinataires, if ((m?.destinataire ?? '').isNotEmpty) m!.destinataire}) OptionChamp(d)
          ]),
          if (m != null) const ChampDef(nom: 'motif', libelle: 'Motif de la modification', col: ColChamp.plein, indicatif: 'Pourquoi le modèle change'),
        ], {
          'nom': m?.nom ?? '',
          'destinataire': m?.destinataire ?? '',
        });
  final ControleurFormulaire f;
  Set<String> sections;
  String intro, conclusion;
}

/// La modale d'un modèle : création ([modele] `null`), modification (nouvelle version, motif) ou consultation en LECTURE SEULE (rôle sans le geste, ou modèle archivé).
Future<void> modaleModeleRapport(BuildContext ctx, ContexteEcran c, {RapModeleEdite? modele}) {
  final peut = gestePeutEcran(c, gesteRapportsModelesEditer) && !(modele?.archive ?? false);
  final b = _Brouillon(modele, rapDestinataires);
  final versions = modele == null ? const <RapModeleEdite>[] : ModelesRapportsPoste.historique(c.magasin, modele.code);

  void enregistrer(BuildContext hote, VoidCallback fermer) {
    final v = b.f.valider();
    if (v == null) return;
    final sections = [for (final s in rapSections) if (b.sections.contains(s.id)) s.id];
    final r = modele == null
        ? ModelesRapportsPoste.creer(c.magasin,
            role: c.role, nom: '${v['nom']}', destinataire: '${v['destinataire'] ?? ''}', sections: sections, introRiche: b.intro, conclusionRiche: b.conclusion)
        : ModelesRapportsPoste.modifier(c.magasin,
            role: c.role,
            code: modele.code,
            motif: '${v['motif'] ?? ''}',
            nom: '${v['nom']}',
            destinataire: '${v['destinataire'] ?? ''}',
            sections: sections,
            introRiche: b.intro,
            conclusionRiche: b.conclusion);
    if (r.refus != null) {
      ToastsSigh.afficher(hote, '${r.refus!.code} : ${r.refus!.motif}', type: TypeToast.erreur, detail: r.refus!.geste);
      return;
    }
    ToastsSigh.afficher(hote, modele == null ? 'Modèle créé.' : 'Nouvelle version du modèle enregistrée.', type: TypeToast.succes);
    fermer();
  }

  return afficherModale<void>(ctx,
      titre: modele == null ? 'Nouveau modèle de rapport' : (peut ? 'Modifier le modèle' : 'Modèle de rapport (lecture seule)'),
      sousTitre: modele?.nom,
      taille: TailleModale.lg,
      corps: _CorpsModele(b: b, modele: modele, lecture: !peut, versions: versions),
      pied: (fermer) => [
            BoutonSigh(key: const Key('rap:modele:fermer'), libelle: 'Fermer', variante: VarianteBouton.secondaire, onPressed: fermer),
            if (peut) BoutonSigh(key: const Key('rap:modele:enregistrer'), libelle: 'Enregistrer', icone: LucideIcons.save, onPressed: () => enregistrer(ctx, fermer)),
          ]);
}

class _CorpsModele extends StatefulWidget {
  const _CorpsModele({required this.b, required this.modele, required this.lecture, required this.versions});
  final _Brouillon b;
  final RapModeleEdite? modele;
  final bool lecture;
  final List<RapModeleEdite> versions;
  @override
  State<_CorpsModele> createState() => _CorpsModeleState();
}

class _CorpsModeleState extends State<_CorpsModele> {
  _Brouillon get b => widget.b;

  Widget _texte(String titre, String valeur, ValueChanged<String> surChange, String cle) {
    if (widget.lecture && texteRicheVide(valeur)) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        LibelleChamp(titre),
        const Text('Aucun texte.', style: TextStyle(color: JetonsShell.slate400, fontSize: 13)),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      LibelleChamp(titre),
      EditeurTexteRiche(key: Key('rap:modele:$cle'), valeur: valeur, lectureSeule: widget.lecture, libelle: titre, hauteur: widget.lecture ? 260 : 180, onChanged: surChange),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.modele;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      if (m != null && m.graine)
        const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: NoteSigh('Modèle d’origine : il n’est jamais écrasé. Enregistrer une modification ajoute une version qui prend le relais ; la version d’origine reste consultable.',
                key: Key('rap:modele:note-graine'))),
      if (widget.lecture)
        DescListeSigh([
          ('Nom', m?.nom ?? ''),
          ('Destinataire', (m?.destinataire ?? '').isEmpty ? '—' : m!.destinataire),
          ('Version', m == null || m.graine ? 'Modèle d’origine' : '${m.version}${m.archive ? ' (archivé)' : ''}'),
        ])
      else
        FormulaireSigh(controleur: b.f),
      const SizedBox(height: 12),
      const LibelleChamp('Sections à inclure'),
      for (final s in rapSections)
        InkWell(
            key: Key('rap:modele:section:${s.id}'),
            borderRadius: BorderRadius.circular(6),
            onTap: widget.lecture
                ? null
                : () => setState(() => b.sections.contains(s.id) ? b.sections.remove(s.id) : b.sections.add(s.id)),
            child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(children: [
                  SizedBox(
                      width: 20,
                      height: 20,
                      child: Checkbox(
                          value: b.sections.contains(s.id),
                          onChanged: widget.lecture ? null : (v) => setState(() => v == true ? b.sections.add(s.id) : b.sections.remove(s.id)),
                          activeColor: JetonsShell.navy900,
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap)),
                  const SizedBox(width: 10),
                  Expanded(child: Text(s.libelle, style: const TextStyle(color: JetonsShell.slate700, fontSize: 13, height: 18 / 13))),
                ]))),
      const SizedBox(height: 12),
      _texte('Texte d’introduction', b.intro, (v) => b.intro = v, 'intro'),
      const SizedBox(height: 12),
      _texte('Texte de conclusion', b.conclusion, (v) => b.conclusion = v, 'conclusion'),
      if (widget.versions.isNotEmpty) ...[
        const SizedBox(height: 16),
        const LibelleChamp('Versions'),
        for (final v in widget.versions)
          Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                  v.graine
                      ? 'Version d’origine : modèle livré avec le logiciel'
                      : 'Version ${v.version} · ${v.dateEffet}${v.archive ? ' · archivé' : ''} · ${v.motif}${v.creePar.isEmpty ? '' : ' · ${v.creePar}'}',
                  style: const TextStyle(color: JetonsShell.slate600, fontSize: 12, height: 16 / 12))),
      ],
    ]);
  }
}
