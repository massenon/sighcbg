import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/icones.dart' as ic;
import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../core/service_installation.dart';
import '../../donnees/tarifs_poste.dart';
import 'cs_tarifs_consultation.dart' show assurerConsultationsSpecialites;
import '../../impression/piece.dart' show BlocTexte;
import '../cfg/cfg_groupe_taxe.dart' show groupeTaxeDuCode, texteGroupeTaxe, modaleGroupeTaxe, ficheTarifDuCode;
import '../m1/commun_m1.dart' show imprimerM1;
import 'praticiens_commun.dart' show praticiens, libelleDePraticien, nomDePraticien, agentsEnPoste;
import 'sp_commun.dart';

/// Le code de la prestation de consultation d'une fiche (prestation de « Tarifs de consultation », à défaut l'acte de consultation) ; vide sans l'un ni l'autre.
String codeConsultationSpec(Fiche f) {
  final p = '${f['codePrixConsultation'] ?? ''}'.trim();
  return p.isNotEmpty ? p : '${f['acteConsultation'] ?? ''}'.trim();
}

/// Le groupe de taxe DGI de la consultation d'une fiche : LU sur la prestation tarifée (une source, `tarifs`), jamais recopié sur la fiche.
String? groupeTaxeSpec(Magasin m, Fiche f) => codeConsultationSpec(f).isEmpty ? null : groupeTaxeDuCode(m, codeConsultationSpec(f));

/// Le premier jour de la période d'un filtre (`jour`, `mois`, `annee`, comme les filtres des postes) et son dernier jour, en jours ISO.
({String du, String au}) _bornesPeriode(String v, DateTime auj) => switch (v) {
      'jour' => (du: iso(auj), au: iso(auj)),
      'annee' => (du: iso(DateTime(auj.year)), au: iso(auj)),
      _ => (du: iso(DateTime(auj.year, auj.month)), au: iso(auj)),
    };

/// Le nom d'un praticien par son identifiant : la liste partagée, à défaut la fiche du personnel (toute fonction) ; « — » introuvable.
String nomReferentSpec(Magasin m, Object? id) {
  final n = nomDePraticien(m, id);
  if (n != '—') return n;
  return m.collection('personnel').actives.where((e) => '${e['id']}' == '$id').map((e) => '${e['nomComplet'] ?? ''}').firstOrNull ?? '—';
}

/// Le tarif de la consultation d'une spécialité, LU au référentiel tarifaire (prestation de « Tarifs de consultation », à défaut l'acte de consultation) à la date du jour ;
/// null : aucun prix en vigueur (« à valider », jamais zéro ni un prix inventé).
num? tarifConsultationSpec(Magasin m, Fiche f, DateTime aujourdhui) {
  final code = '${f['codePrixConsultation'] ?? ''}';
  if (code.isNotEmpty) return TarifsPoste.prix(m, code, null, false, aujourdhui: aujourdhui).montant;
  final acte = '${f['acteConsultation'] ?? ''}';
  return acte.isEmpty ? null : TarifsPoste.prixActe(m, acte, aujourdhui: aujourdhui);
}

/// Le libellé de la section analytique d'une fiche (centre de coûts de M12), « — » sans section.
String sectionAnalytiqueSpec(Magasin m, Fiche f) {
  final code = '${f['sectionAnalytique'] ?? ''}';
  if (code.isEmpty) return '—';
  return m.collection('centresCouts').actives.where((x) => x['code'] == code).map((x) => '${x['libelle']}').firstOrNull ?? code;
}

/// Les icônes proposées à une spécialité : celles que le poste sait dessiner (les autres retomberaient sur un rond).
const _icones = [
  'stethoscope',
  'heart-pulse',
  'brain',
  'bone',
  'baby',
  'scissors',
  'droplets',
  'activity',
  'scan-line',
  'scan-search',
  'briefcase',
  'shield-check',
  'megaphone',
  'hand-heart',
  'calendar-heart',
  'syringe',
  'pill',
  'thermometer',
];

const _typesQuestion = [
  ('texte', 'Texte court'),
  ('longtexte', 'Texte long'),
  ('nombre', 'Nombre'),
  ('choix', 'Choix dans une liste'),
  ('oui_non', 'Oui / Non'),
  ('date', 'Date'),
];

/// `m2-specialites` — « Spécialités » : le répertoire ADMINISTRABLE des spécialités de la clinique. Une fiche = une spécialité : libellé, description,
/// praticiens rattachés, actes du catalogue, MODÈLE de consultation. Ajouter une quinzième fiche fait naître son ruban, son hub, son formulaire, son
/// agenda et ses statistiques, sans une ligne de code. Gynécologie, chirurgie et imagerie renvoient vers leurs écrans existants.
/// Les actes d'une fiche de spécialité qui existent réellement au catalogue des actes.
int _actesPresents(Map<String, Object?> r, Set<String> codesActes) =>
    (r['actes'] as List? ?? const []).where((a) => codesActes.contains('$a')).length;

class EcranSpecialites extends StatelessWidget with EcranMaquette {
  const EcranSpecialites({super.key});

  @override
  String get titre => 'Spécialités';

  @override
  String get description =>
      'Les spécialités de la clinique, une fiche chacune : modèle de consultation, praticiens, actes. Une fiche de plus, c’est une spécialité de plus au ruban.';

  @override
  String get regle =>
      'Une spécialité est une DONNÉE, pas un module : sa fiche engendre son entrée du ruban, son hub, le formulaire de consultation (du modèle), l’agenda et la file, et les statistiques. Gynécologie, chirurgie et imagerie ont déjà leurs écrans : leur fiche y renvoie, rien n’est dupliqué. Une fiche s’archive, elle ne se supprime pas : ses consultations restent lisibles.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final col = colSpecialites(m);
    return ListenableBuilder(
        listenable: Listenable.merge([col, m.collection('consultations'), m.collection('actes'), m.collection('tarifs')]),
        builder: (context, _) {
          final actives = specialitesActives(m);
          // Statut Actif / Inactif (Spécification Spécialités, 08/12/2026) : une fiche INACTIVE est une fiche archivée (RG-14) ; elle reste au référentiel, hors du ruban.
          final rows = [...actives, for (final f in col.toutes) if (f['statut'] == 'archive') f];
          final consultations = m.collection('consultations').actives;
          // Un acte ne se compte que s'il existe au catalogue : sans catalogue, aucune donnée, donc 0.
          final codesActes = {for (final a in m.collection('actes').actives) '${a['code']}'};
          int n(Fiche f) => consultations.where((x) => specDeLaConsultation(x) == '${f['code']}' && x['statut'] == 'terminee').length;
          final mois = iso(DateTime(c.aujourdhui.year, c.aujourdhui.month));
          int nMois(Fiche f) => consultations.where((x) => specDeLaConsultation(x) == '${f['code']}' && x['statut'] == 'terminee' && '${x['date'] ?? ''}'.compareTo(mois) >= 0).length;
          String chef(Fiche f) => specVraiRep(f['chefServiceId']) ? nomReferentSpec(m, f['chefServiceId']) : '—';
          // LE PILOTAGE (Spécification Spécialités, 08/12/2026) : quatre cartes et une ligne de synthèse d'activité COMPARÉE (mois en cours au jour, période précédente de
          // même longueur), recomptées des registres ; le facturé est ce que la caisse a émis, jamais l'encaissé.
          final mp = _bornesPeriode('mois', c.aujourdhui);
          final syn = specSyntheseComparee(consultations, [for (final f in actives) '${f['code']}'], du: mp.du, au: mp.au);
          final aRegler = actives.where((f) => tarifConsultationSpec(m, f, c.aujourdhui) == null || groupeTaxeSpec(m, f) == null || !specVraiRep(f['sectionAnalytique'])).length;
          final meneuse = ([...syn.lignes]..sort((a, b) => b.courant.compareTo(a.courant))).where((l) => l.courant > 0).firstOrNull;
          String libelleDe(String code) => actives.where((f) => f['code'] == code).map((f) => '${f['libelle']}').firstOrNull ?? code;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            KpiGrilleSigh(kpis: [
              KpiSigh(
                  libelle: 'Spécialités actives',
                  valeur: nombre(actives.length),
                  icone: LucideIcons.stethoscope,
                  ton: TonSigh.navy,
                  indice: 'Inactives : ${nombre(rows.length - actives.length)}'),
              KpiSigh(
                  libelle: 'Consultations du mois',
                  valeur: nombre(syn.courant),
                  icone: LucideIcons.clipboardList,
                  ton: TonSigh.info,
                  indice: 'Période précédente : ${nombre(syn.precedent)} (${specEcart(syn.courant, syn.precedent)})'),
              KpiSigh(
                  libelle: 'Facturé du mois',
                  valeur: money(syn.factureCourant),
                  icone: LucideIcons.receipt,
                  ton: TonSigh.succes,
                  indice: 'Période précédente : ${money(syn.facturePrecedent)}'),
              KpiSigh(
                  libelle: 'Tarif, taxe ou centre à régler',
                  valeur: nombre(aRegler),
                  icone: LucideIcons.settings2,
                  ton: aRegler > 0 ? TonSigh.attention : TonSigh.neutre,
                  indice: 'Parmi les fiches actives'),
            ]),
            const SizedBox(height: 8),
            // La ligne de synthèse d'activité comparée : une ligne de texte, pas un bandeau.
            Text(
                'Synthèse du ${dateFR(DateTime.parse(mp.du))} au ${dateFR(DateTime.parse(mp.au))} : ${nombre(syn.courant)} consultation(s), ${specEcart(syn.courant, syn.precedent)} '
                'par rapport au ${dateFR(DateTime.parse(syn.duPrecedent))} – ${dateFR(DateTime.parse(syn.auPrecedent))}'
                '${meneuse == null ? '' : ' · plus active : ${libelleDe(meneuse.code)} (${nombre(meneuse.courant)})'}.',
                key: const Key('spec:synthese'),
                style: const TextStyle(color: JetonsShell.slate600, fontSize: 12, height: 16 / 12)),
            const SizedBox(height: 16),
            TableauSigh(
              archivage: ArchivageLot(collection: col, droit: c.droit.annuler, entite: 'spécialité', archiver: effetArchivageAvecMotif(col)),
              titre: 'Spécialités de la clinique',
              lignes: rows,
              taillePage: 14,
              nomExport: 'specialites',
              messageVide: 'Aucune spécialité.',
              triInitial: 'ordre',
              // Filtres avancés (07/12/2026) : le chef de service ou médecin référent (personnel RH), le tarif lu ; l'export reprend la synthèse filtrée.
              filtres: [
                FiltreTableau(
                    nom: 'chef',
                    libelle: 'Médecin référent',
                    options: [for (final id in {for (final f in rows) if (specVraiRep(f['chefServiceId'])) '${f['chefServiceId']}'}) OptionChamp(id, nomReferentSpec(m, id))],
                    correspond: (r, v) => '${r['chefServiceId'] ?? ''}' == v),
                FiltreTableau(
                    nom: 'tarif',
                    libelle: 'Tarif',
                    options: const [OptionChamp('fixe', 'Tarif en vigueur'), OptionChamp('a_valider', 'Tarif à valider')],
                    correspond: (r, v) => (tarifConsultationSpec(m, r, c.aujourdhui) != null) == (v == 'fixe')),
                // Spécification Spécialités, 08/12/2026 : la période (spécialités qui ont eu de l'activité) et le statut.
                FiltreTableau(
                    nom: 'periode',
                    libelle: 'Période',
                    options: const [OptionChamp('jour', 'Aujourd’hui'), OptionChamp('mois', 'Ce mois'), OptionChamp('annee', 'Cette année')],
                    correspond: (r, v) {
                      final b = _bornesPeriode(v, c.aujourdhui);
                      return specSyntheseComparee(consultations, ['${r['code']}'], du: b.du, au: b.au).courant > 0;
                    }),
                FiltreTableau(
                    nom: 'statut',
                    libelle: 'Statut',
                    options: const [OptionChamp('actif', 'Active'), OptionChamp('archive', 'Inactive')],
                    correspond: (r, v) => (r['statut'] == 'archive') == (v == 'archive')),
              ],
              actions: [
                if (c.droit.editer)
                  BoutonSigh(libelle: 'Nouvelle spécialité', icone: LucideIcons.plus, taille: TailleBouton.sm, onPressed: () => _editer(context, null)),
                BoutonSigh(
                    key: const Key('spec:synthese-pdf'),
                    libelle: 'Synthèse (PDF)',
                    icone: LucideIcons.fileText,
                    taille: TailleBouton.sm,
                    variante: VarianteBouton.secondaire,
                    onPressed: () => imprimerM1(context,
                        titre: 'SYNTHÈSE D’ACTIVITÉ DES SPÉCIALITÉS',
                        sousTitre: 'Du ${dateFR(DateTime.parse(mp.du))} au ${dateFR(DateTime.parse(mp.au))}',
                        cartouche: [
                          ('Consultations', '${nombre(syn.courant)} (${specEcart(syn.courant, syn.precedent)})'),
                          ('Facturé', money(syn.factureCourant)),
                          ('Période précédente', '${dateFR(DateTime.parse(syn.duPrecedent))} – ${dateFR(DateTime.parse(syn.auPrecedent))}'),
                        ],
                        blocs: [
                          for (final l in syn.lignes)
                            BlocTexte('${libelleDe(l.code)} : ${nombre(l.courant)} consultation(s) (précédente : ${nombre(l.precedent)}, ${specEcart(l.courant, l.precedent)}) — facturé ${money(l.factureCourant)}'),
                        ])),
              ],
              alClicLigne: (r) {
                if (r['statut'] != 'archive') _fiche(context, r);
              },
              colonnes: [
                ColonneTableau(cle: 'ordre', libelle: '№', valeur: (r) => r['ordre'] ?? 9999),
                ColonneTableau(
                    cle: 'libelle',
                    libelle: 'Spécialité',
                    texte: (r) => '${r['libelle']} ${r['description'] ?? ''}',
                    rendu: (_, r) => Row(children: [
                          Icon(ic.icone('${r['icone']}'), size: 16, color: JetonsShell.navy700),
                          const SizedBox(width: 8),
                          Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            // La description ne s'affiche plus dans le tableau (fiche et modification la portent) ; la recherche la lit encore.
                            Text('${r['libelle']}', style: const TextStyle(color: JetonsShell.slate800, fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w500)),
                          ])),
                        ])),
                const ColonneTableau(cle: 'code', libelle: 'Code'),
                ColonneTableau(
                    cle: 'praticiens',
                    libelle: 'Praticiens',
                    droite: true,
                    valeur: (r) => (r['praticiens'] as List? ?? const []).length,
                    texte: (r) => '${(r['praticiens'] as List? ?? const []).length}'),
                ColonneTableau(
                    cle: 'actes',
                    libelle: 'Actes',
                    droite: true,
                    valeur: (r) => _actesPresents(r, codesActes),
                    texte: (r) => '${_actesPresents(r, codesActes)}'),
                ColonneTableau(cle: 'chefServiceId', libelle: 'Médecin référent', valeur: chef, texte: chef),
                ColonneTableau(cle: 'sectionAnalytique', libelle: 'Section analytique', valeur: (r) => sectionAnalytiqueSpec(m, r), texte: (r) => sectionAnalytiqueSpec(m, r)),
                ColonneTableau(
                    cle: 'tarif',
                    libelle: 'Tarif consultation',
                    droite: true,
                    valeur: (r) => tarifConsultationSpec(m, r, c.aujourdhui) ?? -1,
                    texte: (r) => tarifConsultationSpec(m, r, c.aujourdhui) == null ? 'à valider' : money(tarifConsultationSpec(m, r, c.aujourdhui))),
                ColonneTableau(cle: 'groupeTaxe', libelle: 'Groupe de taxe', valeur: (r) => groupeTaxeSpec(m, r) ?? '', texte: (r) => texteGroupeTaxe(groupeTaxeSpec(m, r))),
                ColonneTableau(
                    cle: 'statut',
                    libelle: 'Statut',
                    texte: (r) => r['statut'] == 'archive' ? 'Inactive' : 'Active',
                    rendu: (_, r) => r['statut'] == 'archive' ? const BadgeSigh('Inactive', ton: TonSigh.neutre) : const BadgeSigh('Active', ton: TonSigh.succes)),
                ColonneTableau(cle: 'consultationsMois', libelle: 'Ce mois', droite: true, valeur: nMois, texte: (r) => '${nMois(r)}'),
                ColonneTableau(cle: 'consultations', libelle: 'Consultations', droite: true, valeur: n, texte: (r) => '${n(r)}'),
                ColonneTableau(
                    cle: 'renvoi',
                    libelle: 'Écrans',
                    texte: (r) => (r['renvoi'] as List? ?? const []).isEmpty ? 'Génériques' : 'Renvoie vers des écrans existants',
                    rendu: (_, r) => (r['renvoi'] as List? ?? const []).isEmpty
                        ? const BadgeSigh('Génériques', ton: TonSigh.neutre)
                        : const BadgeSigh('Renvoie vers des écrans existants', ton: TonSigh.info)),
              ],
              actionsLigne: (ctx, r) => r['statut'] == 'archive'
                  ? [
                      // Une fiche inactive se RÉACTIVE (l'archivage est annulable) : elle revient au ruban avec ses consultations.
                      if (c.droit.annuler)
                        BoutonIcone(
                            icone: LucideIcons.archiveRestore,
                            libelle: 'Réactiver la spécialité',
                            onPressed: () {
                              col.restaurer(r['id']);
                              ToastsSigh.afficher(context, 'Spécialité réactivée — elle revient au ruban.', type: TypeToast.succes);
                            }),
                    ]
                  : [
                      BoutonIcone(icone: LucideIcons.arrowRight, libelle: 'Ouvrir la spécialité', onPressed: () => _ouvrir(context, r)),
                      if (c.droit.editer) BoutonIcone(icone: LucideIcons.pencil, libelle: 'Modifier la fiche', onPressed: () => _editer(context, r)),
                      if (c.droit.editer)
                        BoutonIcone(
                            key: Key('spec:affecter:${r['code']}'),
                            icone: LucideIcons.userPlus,
                            libelle: 'Affecter les praticiens (personnel RH)',
                            onPressed: () => _affecter(context, r)),
                      if (c.droit.editer)
                        BoutonIcone(
                            key: Key('spec:tarif-centre:${r['code']}'),
                            icone: LucideIcons.settings2,
                            libelle: 'Configurer le tarif, le groupe de taxe et le centre de coût',
                            onPressed: () => _configurer(context, r)),
                    ],
            ),
          ]);
        });
  }

  void _ouvrir(BuildContext ecran, Fiche r) {
    final c = ContexteEcran.of(ecran);
    final id = specIdEcran('${r['code']}');
    if (c.ouvre?.call(id) ?? true) {
      c.aller(id);
    } else {
      ToastsSigh.afficher(ecran, 'Cette spécialité n’est pas ouverte à votre profil.', type: TypeToast.attention);
    }
  }

  void _fiche(BuildContext ecran, Fiche r) {
    final c = ContexteEcran.of(ecran);
    final m = c.magasin;
    final questions = specQuestionsPlates(r['modele']);
    final modele = (r['modele'] as Map?)?.cast<String, Object?>() ?? const {};
    final noms = {
      for (final p in m.collection('personnel').actives) '${p['id']}': '${p['nomComplet']}',
      for (final p in praticiens(m)) '${p['id']}': '${p['nomComplet']}',
    };
    afficherTiroir<void>(ecran,
        titre: '${r['libelle']}',
        sousTitre: '${r['code']}',
        largeurMax: 672,
        corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DescListeSigh([
            ('Description', r['description']),
            ('Médecin référent', specVraiRep(r['chefServiceId']) ? nomReferentSpec(m, r['chefServiceId']) : '—'),
            ('Praticiens rattachés', (r['praticiens'] as List? ?? const []).isEmpty ? 'Aucun : tous les prescripteurs' : [for (final p in r['praticiens'] as List) noms['$p'] ?? '$p'].join(', ')),
            ('Section analytique', sectionAnalytiqueSpec(m, r)),
            ('Tarif de consultation', tarifConsultationSpec(m, r, c.aujourdhui) == null ? 'à valider (« Tarifs de consultation »)' : money(tarifConsultationSpec(m, r, c.aujourdhui))),
            if (specOutilsDe(r).isNotEmpty) ('Aides de calcul', [for (final o in specOutilsDe(r)) specCodesOutils[o]].join(', ')),
            if (r['seancesAlerteAvant'] != null) ('Alerte de renouvellement', 'quand il reste ${r['seancesAlerteAvant']} séance(s)'),
            ('Actes du catalogue', (r['actes'] as List? ?? const []).isEmpty ? '—' : (r['actes'] as List).join(', ')),
            ('Acte de consultation', '${r['acteConsultation'] ?? ''}'.isNotEmpty ? r['acteConsultation'] : ('${r['codePrixConsultation'] ?? ''}'.isNotEmpty ? 'Prestation ${r['codePrixConsultation']} (prix aux « Tarifs de consultation »)' : 'Aucun')),
            ('Source', r['source']),
          ]),
          const SizedBox(height: 12),
          CarteSigh(
              titre: 'Modèle de consultation',
              sansRemplissage: true,
              child: MiniTableauSigh(
                  vide: 'Aucune question.',
                  colonnes: [
                    ColonneMini('Section', (l) => '${l['s']}'),
                    ColonneMini('Question', (l) => '${l['q']}'),
                    ColonneMini('Type', (l) => '${l['t']}'),
                  ],
                  lignes: [
                    for (final q in questions)
                      {'s': q['section'], 'q': q['libelle'], 't': _typesQuestion.where((x) => x.$1 == q['type']).map((x) => x.$2).firstOrNull ?? q['type']}
                  ])),
          const SizedBox(height: 8),
          Text(
              'Examen clinique : ${(modele['appareils'] as List? ?? const []).isEmpty ? 'aucun appareil' : (modele['appareils'] as List).map((a) => csAppareilExamen('$a')['label']).join(', ')} · Antécédents : ${modele['antecedents'] == true ? 'oui' : 'non'}',
              style: const TextStyle(color: JetonsShell.slate500, fontSize: 12, height: 16 / 12)),
          if ((r['renvoi'] as List? ?? const []).isNotEmpty) ...[
            const SizedBox(height: 12),
            NoteSigh('Cette spécialité renvoie vers : ${[for (final x in (r['renvoi'] as List).cast<Map>()) x['libelle']].join(', ')}.'),
          ],
        ]),
        pied: (fermer) => [
              BoutonSigh(
                  libelle: 'Ouvrir',
                  icone: LucideIcons.arrowRight,
                  variante: VarianteBouton.secondaire,
                  onPressed: () {
                    fermer();
                    _ouvrir(ecran, r);
                  }),
              if (c.droit.editer)
                BoutonSigh(
                    libelle: 'Modifier',
                    icone: LucideIcons.pencil,
                    onPressed: () {
                      fermer();
                      _editer(ecran, r);
                    }),
              if (c.droit.annuler)
                BoutonSigh(
                    libelle: 'Archiver',
                    icone: LucideIcons.archive,
                    variante: VarianteBouton.danger,
                    onPressed: () {
                      fermer();
                      _archiver(ecran, r);
                    }),
            ]);
  }

  Future<void> _archiver(BuildContext ecran, Fiche r) async {
    final c = ContexteEcran.of(ecran);
    final motif = await confirmerAvecMotif(ecran,
        titre: 'Archiver la spécialité « ${r['libelle']} » ?',
        message:
            'Archivage logique : la spécialité quitte le ruban, ses consultations restent lisibles au dossier des patients. L’opération est annulable.',
        libelleOk: 'Archiver',
        dangereux: true);
    if (motif == null || !ecran.mounted) return;
    final col = colSpecialites(c.magasin);
    col.mettreAJour(r['id'], {'_motifArchivage': motif});
    final annuler = col.archiver(r['id']);
    ToastsSigh.afficher(ecran, 'Spécialité archivée.', type: TypeToast.succes, annuler: annuler, messageAnnulation: 'Archivage annulé.');
  }

  void _editer(BuildContext ecran, Fiche? r) {
    final c = ContexteEcran.of(ecran);
    final m = c.magasin;
    final creation = r == null;
    final existants = [for (final f in colSpecialites(m).toutes) '${f['code']}'];
    final modele = (r?['modele'] as Map?)?.cast<String, Object?>() ?? const {};
    final questions = <Fiche>[for (final q in specQuestionsPlates(r?['modele'])) {...q}];
    final actes = [for (final a in m.collection('actes').actives) OptionChamp('${a['code']}', '${a['code']} — ${a['libelle']}')];
    final champs = [
      const ChampDef.section('Identité de la spécialité'),
      const ChampDef(nom: 'libelle', libelle: 'Libellé', requis: true),
      ChampDef(
          nom: 'code',
          libelle: 'Code (adresse des écrans)',
          requis: true,
          aide: creation ? 'Minuscules, chiffres et tirets : ne se change plus ensuite (exemple : dermatologie).' : 'Le code ne se change pas : il est dans l’adresse des écrans.',
          valider: (v, _) => creation ? specRefusCode('$v', existants) : null),
      const ChampDef(nom: 'description', libelle: 'Description', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein),
      ChampDef(nom: 'icone', libelle: 'Icône du ruban', type: TypeChamp.select, options: [for (final i in _icones) OptionChamp(i)]),
      const ChampDef(nom: 'ordre', libelle: 'Place au ruban', type: TypeChamp.nombre),
      const ChampDef.section('Rattachements'),
      // Les praticiens se choisissent dans LA liste partagée (soignants habilités et personnel RH, sans doublon) complétée des agents de toute fonction : un kinésithérapeute
      // ou un orthophoniste se rattache comme un médecin. La valeur est l'IDENTIFIANT (homonymes).
      ChampDef(
          nom: 'chefServiceId',
          libelle: 'Chef de service / médecin référent',
          type: TypeChamp.select,
          col: ColChamp.plein,
          options: [const OptionChamp('', '— Aucun —'), ..._optionsPersonnel(m)]),
      ChampDef(
          nom: 'praticiens',
          libelle: 'Praticiens rattachés',
          type: TypeChamp.multiselect,
          col: ColChamp.plein,
          aide: 'Laisser vide : tous les prescripteurs de la clinique peuvent consulter.',
          options: _optionsPersonnel(m)),
      ChampDef(
          nom: 'sectionAnalytique',
          libelle: 'Section analytique (centre de coûts)',
          type: TypeChamp.select,
          options: [const OptionChamp('', '— Aucune —'), for (final x in m.collection('centresCouts').actives) OptionChamp('${x['code']}', '${x['libelle']}')]),
      ChampDef(
          nom: 'seancesAlerteAvant',
          libelle: 'Alerte de renouvellement des séances',
          type: TypeChamp.nombre,
          aide: 'Nombre de séances restantes qui lève l’alerte. Vide : alerte quand les séances prescrites sont épuisées.'),
      ChampDef(nom: 'outils', libelle: 'Aides de calcul de la consultation', type: TypeChamp.multiselect, col: ColChamp.plein, options: [for (final o in specCodesOutils.entries) OptionChamp(o.key, o.value)]),
      // Paramètre de l'outil « suivi de grossesse » (08/12/2026) : vide par défaut, aucune durée n'est semée.
      const ChampDef(
          nom: 'dpaJours',
          libelle: 'Durée de référence de la grossesse (jours)',
          type: TypeChamp.nombre,
          aide: 'Sert à la date prévue d’accouchement (règle de Naegele ou usage de la clinique), à valider par le médecin. Vide : la date prévue n’est pas calculée.'),
      ChampDef(nom: 'actes', libelle: 'Actes du catalogue', type: TypeChamp.multiselect, col: ColChamp.plein, options: actes),
      ChampDef(
          nom: 'acteConsultation',
          libelle: 'Acte facturé à la consultation',
          type: TypeChamp.select,
          col: ColChamp.plein,
          aide: 'Passe par la caisse à chaque consultation. Vide : consultation non facturée.',
          options: [const OptionChamp('', '— Aucun —'), ...actes]),
      const ChampDef.section('Examen clinique et antécédents'),
      ChampDef(
          nom: 'appareils',
          libelle: 'Appareils examinés (examen par appareil du dossier de consultation)',
          type: TypeChamp.multiselect,
          col: ColChamp.plein,
          options: [for (final a in csAppareils) OptionChamp('${a['code']}', '${a['label']}')]),
      const ChampDef(nom: 'antecedents', libelle: 'Recueillir les antécédents', type: TypeChamp.case_),
    ];
    final ctl = ControleurFormulaire(champs, {
      'libelle': r?['libelle'],
      'code': r?['code'],
      'description': r?['description'],
      'icone': r?['icone'] ?? 'stethoscope',
      'ordre': r?['ordre'] ?? (rowsMax(m) + 1),
      'praticiens': [for (final p in (r?['praticiens'] as List? ?? const [])) '$p'],
      'chefServiceId': r?['chefServiceId'] ?? '',
      'sectionAnalytique': r?['sectionAnalytique'] ?? '',
      'seancesAlerteAvant': r?['seancesAlerteAvant'],
      'outils': [for (final o in (r?['outils'] as List? ?? const [])) '$o'],
      'dpaJours': r?['dpaJours'],
      'actes': [for (final a in (r?['actes'] as List? ?? const [])) '$a'],
      'acteConsultation': r?['acteConsultation'] ?? '',
      'appareils': [for (final a in (modele['appareils'] as List? ?? const [])) '$a'],
      'antecedents': modele['antecedents'] == true,
    });
    afficherModale<void>(ecran,
        titre: creation ? 'Nouvelle spécialité' : 'Modifier — ${r['libelle']}',
        taille: TailleModale.lg,
        corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FormulaireSigh(controleur: ctl),
          const SizedBox(height: 12),
          CarteSigh(titre: 'Modèle de consultation — les questions', child: _EditeurQuestions(ecran, questions)),
        ]),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  libelle: creation ? 'Créer la spécialité' : 'Enregistrer',
                  icone: LucideIcons.save,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) {
                      ToastsSigh.afficher(ecran, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
                      return;
                    }
                    final nouveau = specModeleDepuisQuestions(questions,
                        appareils: [for (final a in (v['appareils'] as List? ?? const [])) '$a'], antecedents: v['antecedents'] == true);
                    final refus = specRefusModele(nouveau);
                    if (refus != null) {
                      ToastsSigh.afficher(ecran, refus, type: TypeToast.erreur);
                      return;
                    }
                    final col = colSpecialites(m);
                    final donnees = <String, Object?>{
                      'libelle': '${v['libelle']}'.trim(),
                      'description': '${v['description'] ?? ''}'.trim(),
                      'icone': '${v['icone']}',
                      'ordre': nombreOuZero(v['ordre']).toInt(),
                      'praticiens': [for (final p in (v['praticiens'] as List? ?? const [])) '$p'],
                      'chefServiceId': specVraiRep(v['chefServiceId']) ? '${v['chefServiceId']}' : null,
                      'sectionAnalytique': specVraiRep(v['sectionAnalytique']) ? '${v['sectionAnalytique']}' : null,
                      'seancesAlerteAvant': specVraiRep(v['seancesAlerteAvant']) ? nombreOuZero(v['seancesAlerteAvant']).toInt() : null,
                      'outils': [for (final o in (v['outils'] as List? ?? const [])) '$o'],
                      'dpaJours': specVraiRep(v['dpaJours']) ? nombreOuZero(v['dpaJours']).toInt() : null,
                      'actes': [for (final a in (v['actes'] as List? ?? const [])) '$a'],
                      'acteConsultation': '${v['acteConsultation'] ?? ''}',
                      'modele': nouveau,
                    };
                    if (creation) {
                      final ins = col.inserer({
                        ...donnees,
                        'code': '${v['code']}'.trim(),
                        'statut': 'actif',
                        'source': 'Créée dans l’application par ${acteur(c).nom}',
                      }, prefixe: 'SPE');
                      // AUTOMATIQUE : la spécialité est aussitôt un service (champ « Service » de tous les écrans) et sa consultation s'ouvre « sans prix, à valider » (la mère seule écrit les prix).
                      final ouverts = ServiceInstallation.de(m).rattache ? const <String>[] : assurerConsultationsSpecialites(m, horloge: () => c.aujourdhui);
                      fermer();
                      ToastsSigh.afficher(ecran, ouverts.isEmpty ? 'Spécialité créée — elle paraît au ruban et parmi les services.' : 'Spécialité créée — au ruban, parmi les services ; sa consultation attend son prix (« Tarifs de consultation »).',
                          type: TypeToast.succes, detail: '${donnees['libelle']}', messageAnnulation: 'Création annulée.', annuler: ins.annuler);
                    } else {
                      final annuler = col.mettreAJour(r['id'], donnees);
                      fermer();
                      ToastsSigh.afficher(ecran, 'Fiche enregistrée.', type: TypeToast.succes, annuler: annuler);
                    }
                  }),
            ]);
  }

  /// « Affecter les praticiens » (Spécification Spécialités, 08/12/2026) : le référent et les praticiens rattachés, choisis dans le personnel RH EN POSTE (sans doublon, sans
  /// agent sorti) ; la valeur est l'identifiant de l'agent.
  void _affecter(BuildContext ecran, Fiche r) {
    final c = ContexteEcran.of(ecran);
    final m = c.magasin;
    final ctl = ControleurFormulaire([
      ChampDef(
          nom: 'chefServiceId',
          libelle: 'Chef de service / médecin référent',
          type: TypeChamp.select,
          col: ColChamp.plein,
          options: [const OptionChamp('', '— Aucun —'), ..._optionsPersonnel(m)]),
      ChampDef(
          nom: 'praticiens',
          libelle: 'Praticiens rattachés',
          type: TypeChamp.multiselect,
          col: ColChamp.plein,
          aide: 'Laisser vide : tous les prescripteurs de la clinique peuvent consulter.',
          options: _optionsPersonnel(m)),
    ], {
      'chefServiceId': r['chefServiceId'] ?? '',
      'praticiens': [for (final p in (r['praticiens'] as List? ?? const [])) '$p'],
    });
    afficherModale<void>(ecran,
        titre: 'Affecter les praticiens — ${r['libelle']}',
        taille: TailleModale.md,
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  libelle: 'Enregistrer',
                  icone: LucideIcons.save,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    final annuler = colSpecialites(m).mettreAJour(r['id'], {
                      'chefServiceId': specVraiRep(v['chefServiceId']) ? '${v['chefServiceId']}' : null,
                      'praticiens': [for (final p in (v['praticiens'] as List? ?? const [])) '$p'],
                    });
                    fermer();
                    ToastsSigh.afficher(ecran, 'Praticiens affectés.', type: TypeToast.succes, annuler: annuler);
                  }),
            ]);
  }

  /// « Configurer le tarif et le centre de coût » (Spécification Spécialités, 08/12/2026) : le centre de coût (section analytique) et l'acte facturé se règlent sur la fiche ;
  /// le PRIX et le GROUPE DE TAXE restent sur la prestation tarifée (une seule source : « Tarifs de consultation » et la modale du groupe de taxe, lue par la caisse).
  void _configurer(BuildContext ecran, Fiche r) {
    final c = ContexteEcran.of(ecran);
    final m = c.magasin;
    final actes = [for (final a in m.collection('actes').actives) OptionChamp('${a['code']}', '${a['code']} — ${a['libelle']}')];
    final ctl = ControleurFormulaire([
      ChampDef(
          nom: 'sectionAnalytique',
          libelle: 'Centre de coût (section analytique)',
          type: TypeChamp.select,
          col: ColChamp.plein,
          options: [const OptionChamp('', '— Aucun —'), for (final x in m.collection('centresCouts').actives) OptionChamp('${x['code']}', '${x['libelle']}')]),
      ChampDef(
          nom: 'acteConsultation',
          libelle: 'Acte facturé à la consultation',
          type: TypeChamp.select,
          col: ColChamp.plein,
          aide: 'Passe par la caisse à chaque consultation, avec le centre de coût de la spécialité. Vide : consultation non facturée.',
          options: [const OptionChamp('', '— Aucun —'), ...actes]),
    ], {'sectionAnalytique': r['sectionAnalytique'] ?? '', 'acteConsultation': r['acteConsultation'] ?? ''});
    final code = codeConsultationSpec(r);
    final tarif = tarifConsultationSpec(m, r, c.aujourdhui);
    afficherModale<void>(ecran,
        titre: 'Tarif, groupe de taxe et centre de coût — ${r['libelle']}',
        taille: TailleModale.md,
        corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          DescListeSigh([
            ('Tarif de consultation', tarif == null ? 'à valider (« Tarifs de consultation »)' : money(tarif)),
            ('Groupe de taxe DGI', texteGroupeTaxe(groupeTaxeSpec(m, r))),
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (code.isNotEmpty && ficheTarifDuCode(m, code) != null)
              BoutonSigh(
                  key: const Key('spec:groupe-taxe'),
                  libelle: 'Régler le groupe de taxe',
                  icone: LucideIcons.receipt,
                  taille: TailleBouton.sm,
                  variante: VarianteBouton.secondaire,
                  onPressed: () => modaleGroupeTaxe(ecran, c, code, titre: 'Groupe de taxe — consultation de ${r['libelle']}')),
            if (c.ouvre?.call('m2-tarifs-consultation') ?? true)
              BoutonSigh(
                  libelle: 'Tarifs de consultation',
                  icone: LucideIcons.arrowRight,
                  taille: TailleBouton.sm,
                  variante: VarianteBouton.secondaire,
                  onPressed: () {
                    Navigator.of(ecran).maybePop();
                    c.aller('m2-tarifs-consultation');
                  }),
          ]),
          const SizedBox(height: 12),
          FormulaireSigh(controleur: ctl),
        ]),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  libelle: 'Enregistrer',
                  icone: LucideIcons.save,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    final annuler = colSpecialites(m).mettreAJour(r['id'], {
                      'sectionAnalytique': specVraiRep(v['sectionAnalytique']) ? '${v['sectionAnalytique']}' : null,
                      'acteConsultation': '${v['acteConsultation'] ?? ''}',
                    });
                    fermer();
                    ToastsSigh.afficher(ecran, 'Configuration enregistrée.', type: TypeToast.succes, annuler: annuler);
                  }),
            ]);
  }

  /// Les options des listes de praticiens : la liste partagée (`praticiens()`), puis les agents actifs qu'elle ne retient pas (toute fonction), sans doublon ; valeur = identifiant.
  static List<OptionChamp> _optionsPersonnel(Magasin m) {
    final tous = praticiens(m, personnelDabord: true);
    final ids = {for (final p in tous) '${p['id']}'};
    final noms = {for (final p in tous) normaliser('${p['nomComplet']}')};
    return [
      for (final p in tous) OptionChamp('${p['id']}', libelleDePraticien(p)),
      // Jamais un agent sorti (Spécification Spécialités, 08/12/2026) : la lecture partagée du personnel en poste.
      for (final e in agentsEnPoste(m))
        if (!ids.contains('${e['id']}') && noms.add(normaliser('${e['nomComplet'] ?? ''}'))) OptionChamp('${e['id']}', '${e['nomComplet'] ?? ''}'),
    ];
  }

  /// La plus grande place au ruban déjà prise : la nouvelle fiche passe en dernier.
  static int rowsMax(Magasin m) =>
      specialitesActives(m).fold<int>(0, (a, f) => ((f['ordre'] as num?)?.toInt() ?? 0) > a ? (f['ordre'] as num).toInt() : a);
}

bool specVraiRep(Object? v) => v != null && v != '' && v != false;

/// L'éditeur des questions du modèle : la liste ordonnée, une question = section, libellé, type, choix, unité, bornes. Ajouter, modifier, retirer.
class _EditeurQuestions extends StatefulWidget {
  const _EditeurQuestions(this.ecran, this.questions);
  final BuildContext ecran;
  final List<Fiche> questions;

  @override
  State<_EditeurQuestions> createState() => _EtatEditeur();
}

class _EtatEditeur extends State<_EditeurQuestions> {
  String _type(Object? t) => _typesQuestion.where((x) => x.$1 == t).map((x) => x.$2).firstOrNull ?? '$t';

  @override
  Widget build(BuildContext context) {
    final qs = widget.questions;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (qs.isEmpty)
        const Padding(
            padding: EdgeInsets.only(bottom: 6),
            child: Text('Aucune question — en ajouter, ou cocher au moins un appareil d’examen clinique.',
                style: TextStyle(color: JetonsShell.slate400, fontSize: 12, height: 16 / 12))),
      for (final (i, q) in qs.indexed)
        Container(
            key: Key('spec-question:$i'),
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: JetonsShell.slate200)),
            child: Row(children: [
              Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${i + 1}. ${q['libelle']}',
                    overflow: TextOverflow.ellipsis, style: const TextStyle(color: JetonsShell.slate800, fontSize: 14, height: 20 / 14)),
                Text(
                    '${q['section'] ?? ''} · ${_type(q['type'])}${q['unite'] != null ? ' (${q['unite']})' : ''}${(q['options'] as List? ?? const []).isNotEmpty ? ' — ${(q['options'] as List).join(' · ')}' : ''}',
                    style: const TextStyle(color: JetonsShell.slate400, fontSize: 12, height: 16 / 12)),
              ])),
              BoutonIcone(icone: LucideIcons.arrowUp, libelle: 'Monter la question', onPressed: i == 0 ? null : () => setState(() => qs.insert(i - 1, qs.removeAt(i)))),
              BoutonIcone(icone: LucideIcons.pencil, libelle: 'Modifier la question', onPressed: () => _editer(q, i)),
              const SizedBox(width: 4),
              BoutonIcone(icone: LucideIcons.trash2, libelle: 'Retirer la question', onPressed: () => setState(() => qs.removeAt(i))),
            ])),
      Align(
          alignment: Alignment.centerLeft,
          child: BoutonSigh(
              libelle: 'Ajouter une question',
              icone: LucideIcons.plus,
              taille: TailleBouton.sm,
              variante: VarianteBouton.secondaire,
              onPressed: () => _editer(null, -1))),
    ]);
  }

  void _editer(Fiche? q, int idx) {
    final qs = widget.questions;
    final champs = [
      const ChampDef(nom: 'libelle', libelle: 'Question', requis: true, col: ColChamp.plein),
      ChampDef(nom: 'section', libelle: 'Section du formulaire', col: ColChamp.plein, aide: 'Les questions qui se suivent sous le même titre forment une carte.'),
      ChampDef(nom: 'type', libelle: 'Type de réponse', type: TypeChamp.select, requis: true, options: [for (final x in _typesQuestion) OptionChamp(x.$1, x.$2)]),
      const ChampDef(nom: 'requis', libelle: 'Réponse obligatoire', type: TypeChamp.case_),
      const ChampDef(nom: 'optionsTexte', libelle: 'Choix proposés (séparés par |)', col: ColChamp.plein, aide: 'Pour une question à choix.'),
      const ChampDef(nom: 'unite', libelle: 'Unité (nombre)', condition: (controle: 'type', quand: ['nombre'])),
      const ChampDef(nom: 'min', libelle: 'Minimum', type: TypeChamp.nombre, condition: (controle: 'type', quand: ['nombre'])),
      const ChampDef(nom: 'max', libelle: 'Maximum', type: TypeChamp.nombre, condition: (controle: 'type', quand: ['nombre'])),
    ];
    final ctl = ControleurFormulaire(champs, {
      'libelle': q?['libelle'],
      'section': q?['section'] ?? (qs.isEmpty ? 'Questions' : qs.last['section']),
      'type': q?['type'] ?? 'texte',
      'requis': q?['requis'] == true,
      'optionsTexte': (q?['options'] as List? ?? const []).join('|'),
      'unite': q?['unite'],
      'min': q?['min'] == null ? '' : '${q!['min']}',
      'max': q?['max'] == null ? '' : '${q!['max']}',
    });
    afficherModale<void>(widget.ecran,
        titre: q != null ? 'Modifier la question' : 'Nouvelle question',
        taille: TailleModale.md,
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  libelle: q != null ? 'Enregistrer' : 'Ajouter',
                  icone: q != null ? LucideIcons.save : LucideIcons.plus,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    final optionsTexte = '${v['optionsTexte'] ?? ''}';
                    if (v['type'] == 'choix' && optionsTexte.trim().isEmpty) {
                      ToastsSigh.afficher(widget.ecran, 'Une question à choix a besoin de ses choix.', type: TypeToast.erreur);
                      return;
                    }
                    final neuf = <String, Object?>{
                      'code': q != null ? q['code'] : _codeNeuf(qs),
                      'libelle': '${v['libelle']}'.trim(),
                      'section': '${v['section'] ?? ''}'.trim(),
                      'type': v['type'],
                      if (v['requis'] == true) 'requis': true,
                      if (v['type'] == 'choix') 'options': [for (final x in optionsTexte.split('|')) if (x.trim().isNotEmpty) x.trim()],
                      if (v['type'] == 'nombre' && '${v['unite'] ?? ''}'.trim().isNotEmpty) 'unite': '${v['unite']}'.trim(),
                      if (v['type'] == 'nombre' && '${v['min'] ?? ''}'.trim().isNotEmpty) 'min': nombreOuZero(v['min']),
                      if (v['type'] == 'nombre' && '${v['max'] ?? ''}'.trim().isNotEmpty) 'max': nombreOuZero(v['max']),
                    };
                    fermer();
                    setState(() {
                      if (q != null) {
                        qs[idx] = neuf;
                      } else {
                        qs.add(neuf);
                      }
                    });
                  }),
            ]);
  }

  /// Un code unique dans le modèle, lisible : `qN`.
  String _codeNeuf(List<Fiche> qs) {
    var n = qs.length + 1;
    while (qs.any((q) => q['code'] == 'q$n')) {
      n++;
    }
    return 'q$n';
  }
}
