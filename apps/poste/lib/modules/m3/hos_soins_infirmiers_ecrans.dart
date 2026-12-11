import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m2/cr_commun.dart' show dateHeureDe;
import '../m2/cs_modale.dart' show modaleFormulaire;
import '../pil/filtres_tableau_bord.dart';
import '../pil/liste_filtree.dart';
import 'hos_etat_lits_vue.dart' show marquerLitANettoyer, refusLitNonDisponible;

/// HOSPITALISATION › « HOSPITALISATION & SURVEILLANCE » : quatre écrans du lot 1 (Direction, 08/12/2026 ; `docs/suivi/LOTS-ECRANS-2026-12-08.md`). Règles :
/// `hos_soins_infirmiers.dart` du domaine. Droits dérivés de la fiche de surveillance (transferts : des admissions).

const String colTransmissions = 'transmissionsInfirmieres';
const String colEvaluationsInfirmieres = 'evaluationsInfirmieres';
const String colBilansHydriques = 'bilansHydriques';
const String colTransfertsServices = 'transfertsServices';

/// Le service (aile) d'un séjour : celui de sa chambre au plan.
String serviceDuSejour(Fiche a) => hosServiceDeChambre(hosChambreDeAdmission(a));

List<Fiche> _sejours(Magasin m) => hosEnCours(m.collection('admissions').actives);

List<OptionChamp> _optionsSejours(Magasin m) => [
      for (final a in _sejours(m)) OptionChamp('${a['id']}', '${a['lit'] ?? ''} — ${a['patient'] ?? ''} ${a['patientCode'] ?? ''}')
    ];

/// Ce qu'une fiche de soins reprend du séjour (patient, lit, service).
Map<String, Object?> _duSejour(Fiche a) =>
    {'admissionId': a['id'], 'patientId': a['patientId'], 'patient': a['patient'], 'patientCode': a['patientCode'], 'lit': a['lit'], 'service': serviceDuSejour(a)};

ChampDef? _axeService(ContexteEcran c, List<Fiche> l) => tbChoix('service', 'Service', 'Tous les services', [for (final r in l) '${r['service'] ?? ''}']);

String _refus(RefusHosMat r) => '${r.code} : ${r.motif} ${r.geste}';

// =============================================================================================================================================
// 1. TRANSMISSIONS INFIRMIÈRES
// =============================================================================================================================================

class EcranTransmissions extends StatelessWidget with EcranMaquette {
  const EcranTransmissions({super.key});
  @override
  String get titre => 'Transmissions infirmières';
  @override
  String get description => 'Transmissions ciblées par patient et par garde : données, actions, résultats ; la relève imprimée.';
  @override
  String get regle => 'Une transmission validée est intangible : elle ne se modifie plus, on en écrit une nouvelle. Gardes et cibles : listes réglables, à valider.';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [
      if (c.droit.editer) BoutonSigh(key: const Key('transmissions:nouveau'), libelle: 'Nouvelle transmission', icone: LucideIcons.plus, onPressed: () => saisir(context, c)),
      if (peutImprimerTableau(c))
        BoutonSigh(
            key: const Key('transmissions:releve'),
            libelle: 'Imprimer la relève',
            icone: LucideIcons.printer,
            variante: VarianteBouton.secondaire,
            onPressed: () => imprimerReleve(context, c)),
    ];
  }

  @override
  VoidCallback? commandeNouveau(BuildContext context) {
    final c = ContexteEcran.of(context);
    return c.droit.editer ? () => saisir(context, c) : null;
  }

  /// LA RELÈVE : les transmissions des dernières 24 h des séjours en cours, par lit.
  static Future<void> imprimerReleve(BuildContext ctx, ContexteEcran c) {
    final depuis = c.aujourdhui.subtract(const Duration(hours: 24)).toIso8601String();
    final enCours = {for (final a in _sejours(c.magasin)) '${a['id']}'};
    final l = [
      for (final t in c.magasin.collection(colTransmissions).actives)
        if (enCours.contains('${t['admissionId']}') && '${t['dateHeure']}'.compareTo(depuis) >= 0) t
    ]..sort((a, b) => '${a['lit']}${a['dateHeure']}'.compareTo('${b['lit']}${b['dateHeure']}'));
    return imprimerEtatSigh(ctx, titre: 'Relève des transmissions infirmières', sousTitre: 'Dernières 24 heures', colonnes: [
      ColonneEtat(libelle: 'Lit', valeur: (r) => r['lit']),
      ColonneEtat(libelle: 'Patient', valeur: (r) => r['patient']),
      ColonneEtat(libelle: 'Garde', valeur: (r) => r['garde']),
      ColonneEtat(libelle: 'Cible', valeur: (r) => r['cible']),
      ColonneEtat(libelle: 'Données / actions / résultats', valeur: (r) => [r['donnees'], r['actions'], r['resultats']].where((x) => '${x ?? ''}'.isNotEmpty).join(' / ')),
      ColonneEtat(libelle: 'Validée', valeur: (r) => r['validee'] == true ? 'Oui' : 'Non'),
    ], lignes: l);
  }

  static Future<void> saisir(BuildContext ctx, ContexteEcran c, {Fiche? existante}) {
    final m = c.magasin;
    return modaleFormulaire(ctx,
        titre: existante == null ? 'Nouvelle transmission' : 'Modifier la transmission',
        champs: [
          if (existante == null) ChampDef(nom: 'admissionId', libelle: 'Patient hospitalisé', type: TypeChamp.select, requis: true, col: ColChamp.plein, options: _optionsSejours(m)),
          ChampDef(nom: 'garde', libelle: 'Garde', type: TypeChamp.select, requis: true, options: [for (final g in ListesReference.valeurs(cleHosGardes)) OptionChamp(g)]),
          ChampDef(nom: 'cible', libelle: 'Cible', type: TypeChamp.select, requis: true, options: [for (final g in ListesReference.valeurs(cleHosCiblesTransmission)) OptionChamp(g)]),
          const ChampDef(nom: 'donnees', libelle: 'Données', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, col: ColChamp.plein),
          const ChampDef(nom: 'actions', libelle: 'Actions', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, col: ColChamp.plein),
          const ChampDef(nom: 'resultats', libelle: 'Résultats', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, col: ColChamp.plein),
        ],
        initial: existante ?? const {},
        libelleOk: 'Enregistrer',
        valider: (v) {
          final adm = existante == null ? m.collection('admissions').parId(v['admissionId']) : null;
          final refus = hosRefusTransmission(
              admissionId: existante != null ? '${existante['admissionId']}' : (adm == null ? '' : '${adm['id']}'),
              garde: '${v['garde'] ?? ''}',
              cible: '${v['cible'] ?? ''}',
              donnees: '${v['donnees'] ?? ''}'.trim(),
              actions: '${v['actions'] ?? ''}'.trim(),
              resultats: '${v['resultats'] ?? ''}'.trim());
          if (refus != null) return _refus(refus);
          final contenu = {'garde': v['garde'], 'cible': v['cible'], 'donnees': '${v['donnees'] ?? ''}'.trim(), 'actions': '${v['actions'] ?? ''}'.trim(), 'resultats': '${v['resultats'] ?? ''}'.trim(), ...richesDe(v, ['donnees', 'actions', 'resultats'])};
          if (existante != null) {
            final r = hosRefusModifierTransmission(m.collection(colTransmissions).parId(existante['id']) ?? existante);
            if (r != null) return _refus(r);
            m.collection(colTransmissions).mettreAJour(existante['id'], contenu);
          } else {
            m.collection(colTransmissions).inserer({..._duSejour(adm!), ...contenu, 'dateHeure': c.aujourdhui.toIso8601String(), 'auteur': acteur(c).nom, 'validee': false}, prefixe: 'TRM');
          }
          return null;
        });
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final col = m.collection(colTransmissions);
    return ListeFiltreeSigh(
      nom: 'transmissions',
      collectionArchivage: col,
      titre: 'Transmissions infirmières',
      ecoute: col,
      lignes: (c) => [for (final t in col.actives) {...t, 'etat': t['validee'] == true ? 'validee' : 'brouillon'}],
      champDate: 'dateHeure',
      axes: (c) {
        final l = col.actives;
        return [
          _axeService(c, l),
          tbChoix('garde', 'Garde', 'Toutes les gardes', ListesReference.valeurs(cleHosGardes)),
          tbChoix('cible', 'Cible', 'Toutes les cibles', ListesReference.valeurs(cleHosCiblesTransmission)),
          tbTexte('patient', 'Patient (nom ou dossier)'),
        ];
      },
      champsAxes: const ['service', 'garde', 'cible'],
      retenir: (r, f) => f.contient('patient', [r['patient'], r['patientCode']]),
      resume: (r) => '${r['lit']} — ${r['garde']} — ${r['cible']}',
      // L1 (Direction, 09/12/2026, complément) : la mention lit l'état de validation (adoptée, à contresigner, puis « Validé par … »).
      avant: (ctx, _) => const MentionAdoptee('Gardes et cibles', [cleHosGardes, cleHosCiblesTransmission]),
      messageVide: 'Aucune transmission.',
      triInitial: 'dateHeure',
      colonnes: [
        ColonneTableau(cle: 'dateHeure', libelle: 'Date', texte: (r) => dateHeureDe(r['dateHeure'])),
        ColonneTableau(cle: 'lit', libelle: 'Lit'),
        ColonneTableau(cle: 'patient', libelle: 'Patient', texte: (r) => '${r['patient'] ?? ''} — ${r['patientCode'] ?? ''}'),
        ColonneTableau(cle: 'service', libelle: 'Service'),
        ColonneTableau(cle: 'garde', libelle: 'Garde'),
        ColonneTableau(cle: 'cible', libelle: 'Cible'),
        ColonneTableau(cle: 'auteur', libelle: 'Auteur'),
        ColonneTableau(
            cle: 'etat',
            libelle: 'État',
            texte: (r) => r['validee'] == true ? 'Validée' : 'À valider',
            rendu: (_, r) => r['validee'] == true ? const BadgeSigh('Validée', ton: TonSigh.succes) : const BadgeSigh('À valider', ton: TonSigh.attention)),
      ],
      actionsLigne: (ctx, r) => [
        BoutonIcone(
            key: Key('transmissions:historique:${r['id']}'),
            icone: LucideIcons.history,
            libelle: 'Lire l’historique',
            onPressed: () => afficherTiroir<void>(ctx,
                titre: '${r['patient'] ?? ''}',
                sousTitre: 'Historique des transmissions du séjour',
                corps: MiniTableauSigh(colonnes: [
                  ColonneMini('Date', (x) => dateHeureDe(x['dateHeure'])),
                  ColonneMini('Garde', (x) => '${x['garde'] ?? ''}'),
                  ColonneMini('Cible', (x) => '${x['cible'] ?? ''}'),
                  ColonneMini('Actions', (x) => '${x['actions'] ?? ''}'),
                  ColonneMini('Validée', (x) => x['validee'] == true ? 'Oui' : 'Non'),
                ], lignes: hosHistoriqueTransmissions(col.toutes, admissionId: '${r['admissionId']}')))),
        if (c.droit.editer && r['validee'] != true) ...[
          BoutonIcone(key: Key('transmissions:modifier:${r['id']}'), icone: LucideIcons.pencil, libelle: 'Modifier', onPressed: () => saisir(ctx, c, existante: col.parId(r['id']))),
          BoutonIcone(
              key: Key('transmissions:valider:${r['id']}'),
              icone: LucideIcons.badgeCheck,
              libelle: 'Valider (intangible)',
              onPressed: () {
                final t = col.parId(r['id'])!;
                final refus = hosRefusModifierTransmission(t);
                if (refus != null) return direRefus(ctx, refus.code, refus.motif, refus.geste);
                col.mettreAJour(r['id'], hosPatchValiderTransmission(acteur(c).nom, c.aujourdhui));
                ToastsSigh.afficher(ctx, 'Transmission validée.', type: TypeToast.succes);
              }),
        ],
        ...boutonArchiverSigh(ctx, c, col, r, cle: 'transmissions'),
      ],
    );
  }
}

// =============================================================================================================================================
// 2. ÉVALUATIONS INFIRMIÈRES
// =============================================================================================================================================

HosSeuilsEvaluation seuilsEvaluation(Magasin m, DateTime j) => HosSeuilsEvaluation(
      evaModere: reglageEntierPoste(m, cleHosEvaSeuilModere, j),
      evaEleve: reglageEntierPoste(m, cleHosEvaSeuilEleve, j),
      bradenModere: reglageEntierPoste(m, cleHosBradenSeuilModere, j),
      bradenEleve: reglageEntierPoste(m, cleHosBradenSeuilEleve, j),
      chuteModere: reglageEntierPoste(m, cleHosChuteSeuilModere, j),
      chuteEleve: reglageEntierPoste(m, cleHosChuteSeuilEleve, j),
    );

class EcranEvaluationsInfirmieres extends StatelessWidget with EcranMaquette {
  const EcranEvaluationsInfirmieres({super.key});
  @override
  String get titre => 'Évaluations infirmières';
  @override
  String get description => 'Douleur (EVA), escarres (Braden), risque de chute : niveau de risque, évolution, réévaluations dues.';
  @override
  String get regle => 'Le niveau de risque se lit des seuils réglés et la réévaluation est due après un délai réglé : paramètres datés, propositions à valider par le médecin chef.';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [if (c.droit.editer) BoutonSigh(key: const Key('evaluations:nouveau'), libelle: 'Nouvelle évaluation', icone: LucideIcons.plus, onPressed: () => saisir(context, c))];
  }

  @override
  VoidCallback? commandeNouveau(BuildContext context) {
    final c = ContexteEcran.of(context);
    return c.droit.editer ? () => saisir(context, c) : null;
  }

  static Future<void> saisir(BuildContext ctx, ContexteEcran c, {String? admissionId, String? grille}) {
    final m = c.magasin;
    return modaleFormulaire(ctx,
        titre: admissionId == null ? 'Nouvelle évaluation' : 'Réévaluer',
        champs: [
          ChampDef(nom: 'admissionId', libelle: 'Patient hospitalisé', type: TypeChamp.select, requis: true, col: ColChamp.plein, options: _optionsSejours(m)),
          ChampDef(nom: 'grille', libelle: 'Grille', type: TypeChamp.select, requis: true, options: [for (final g in hosGrillesEvaluation) OptionChamp(g.code, g.libelle)]),
          ChampDef(nom: 'score', libelle: 'Score', type: TypeChamp.nombre, requis: true, valider: (v, vs) => hosRefusEvaluation('${vs['grille'] ?? ''}', v)?.motif),
          const ChampDef(nom: 'commentaire', libelle: 'Commentaire', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, col: ColChamp.plein),
        ],
        initial: {if (admissionId != null) 'admissionId': admissionId, 'grille': grille ?? hosGrilleEva},
        libelleOk: 'Enregistrer',
        valider: (v) {
          final adm = m.collection('admissions').parId(v['admissionId']);
          if (adm == null || adm['statut'] != 'en_cours') return 'EVALUATION_SEJOUR_REQUIS : aucun séjour en cours choisi. Choisir un patient hospitalisé.';
          final refus = hosRefusEvaluation('${v['grille'] ?? ''}', v['score']);
          if (refus != null) return _refus(refus);
          m.collection(colEvaluationsInfirmieres).inserer({
            ..._duSejour(adm),
            'grille': v['grille'],
            'score': num.parse('${v['score']}').toInt(),
            if ('${v['commentaire'] ?? ''}'.trim().isNotEmpty) ...{'commentaire': '${v['commentaire']}'.trim(), ...richesDe(v, ['commentaire'])},
            'dateHeure': c.aujourdhui.toIso8601String(),
            'auteur': acteur(c).nom,
          }, prefixe: 'EVI');
          return null;
        });
  }

  static List<Fiche> lignes(ContexteEcran c) {
    final m = c.magasin;
    final s = seuilsEvaluation(m, c.aujourdhui);
    final heures = reglageEntierPoste(m, cleHosReevaluationHeures, c.aujourdhui);
    final toutes = m.collection(colEvaluationsInfirmieres).actives;
    final dernieres = {for (final e in hosDernieresEvaluations(toutes)) '${e['id']}'};
    final enCours = {for (final a in _sejours(m)) '${a['id']}'};
    return [
      for (final e in toutes)
        {
          ...e,
          'niveau': hosNiveauRisque('${e['grille']}', (e['score'] as num?) ?? 0, s),
          'derniere': dernieres.contains('${e['id']}') ? 'oui' : 'non',
          'retard': hosReevaluationEnRetard(e,
                  maintenant: c.aujourdhui, heures: heures, sejourEnCours: enCours.contains('${e['admissionId']}'), derniere: dernieres.contains('${e['id']}'))
              ? 'oui'
              : 'non',
        }
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final col = m.collection(colEvaluationsInfirmieres);
    return ListeFiltreeSigh(
      nom: 'evaluations-infirmieres',
      collectionArchivage: col,
      titre: 'Évaluations infirmières',
      ecoute: Listenable.merge([col, m.collection('admissions'), m.collection(parCollectionParametres)]),
      lignes: lignes,
      champDate: 'dateHeure',
      axes: (c) => [
        tbChoix('grille', 'Grille', 'Toutes les grilles', [for (final g in hosGrillesEvaluation) g.code], etiquette: hosLibelleGrille),
        tbChoix('niveau', 'Niveau de risque', 'Tous les niveaux', [for (final n in hosNiveauxRisque) n.code], etiquette: hosLibelleRisque),
        _axeService(c, col.actives),
        tbChoix('retard', 'Réévaluation', 'Toutes', const ['oui', 'non'], etiquette: (v) => v == 'oui' ? 'En retard' : 'À jour'),
      ],
      champsAxes: const ['grille', 'niveau', 'service', 'retard'],
      resume: (r) => '${r['patient']} — ${hosLibelleGrille('${r['grille']}')} ${r['score']} — ${hosLibelleRisque('${r['niveau']}')}',
      kpis: (rows) => [
        KpiSigh(
            libelle: 'À risque élevé',
            valeur: nombre(rows.where((r) => r['derniere'] == 'oui' && r['niveau'] == hosRisqueEleve).length),
            icone: LucideIcons.triangleAlert,
            ton: TonSigh.danger,
            indice: 'dernière évaluation de chaque grille'),
        KpiSigh(libelle: 'Réévaluations en retard', valeur: nombre(rows.where((r) => r['retard'] == 'oui').length), icone: LucideIcons.clock, ton: TonSigh.attention),
        // Indicateurs du 11/12/2026 (`kpi_ecrans.dart` du domaine) : ils suivent les filtres ; « — » sans évaluation.
        KpiSigh(
            libelle: 'Évaluations du jour',
            valeur: kpiTexteNombre(kpiNombre(rows, champDate: 'dateHeure', periode: kpiJour(c.aujourdhui))),
            icone: LucideIcons.listChecks,
            ton: TonSigh.navy),
        KpiSigh(
            libelle: 'Patients évalués',
            valeur: kpiTexteNombre(kpiDistincts(rows, champsCle: const ['patientCode', 'patientId', 'patient'])),
            icone: LucideIcons.users,
            ton: TonSigh.info,
            indice: 'sur la période affichée'),
      ],
      avant: (ctx, _) => const MentionAdoptee('Seuils des grilles et délai de réévaluation', [
            cleHosGrillesEvaluation,
            cleHosEvaSeuilModere,
            cleHosEvaSeuilEleve,
            cleHosBradenSeuilModere,
            cleHosBradenSeuilEleve,
            cleHosChuteSeuilModere,
            cleHosChuteSeuilEleve,
            cleHosReevaluationHeures,
          ]),
      messageVide: 'Aucune évaluation.',
      triInitial: 'dateHeure',
      colonnes: [
        ColonneTableau(cle: 'dateHeure', libelle: 'Date', texte: (r) => dateHeureDe(r['dateHeure'])),
        ColonneTableau(cle: 'patient', libelle: 'Patient', texte: (r) => '${r['patient'] ?? ''} — ${r['lit'] ?? ''}'),
        ColonneTableau(cle: 'grille', libelle: 'Grille', texte: (r) => hosLibelleGrille('${r['grille']}')),
        ColonneTableau(cle: 'score', libelle: 'Score', droite: true),
        ColonneTableau(
            cle: 'niveau',
            libelle: 'Risque',
            texte: (r) => hosLibelleRisque('${r['niveau']}'),
            rendu: (_, r) => BadgeSigh(hosLibelleRisque('${r['niveau']}'),
                ton: r['niveau'] == hosRisqueEleve ? TonSigh.danger : (r['niveau'] == hosRisqueModere ? TonSigh.attention : TonSigh.succes))),
        ColonneTableau(cle: 'retard', libelle: 'Réévaluation', texte: (r) => r['retard'] == 'oui' ? 'En retard' : '—'),
      ],
      actionsLigne: (ctx, r) => [
        BoutonIcone(
            key: Key('evaluations:evolution:${r['id']}'),
            icone: LucideIcons.chartLine,
            libelle: 'Voir l’évolution',
            onPressed: () => afficherTiroir<void>(ctx,
                titre: '${r['patient'] ?? ''}',
                sousTitre: hosLibelleGrille('${r['grille']}'),
                corps: MiniTableauSigh(colonnes: [
                  ColonneMini('Date', (x) => dateHeureDe(x['d'])),
                  ColonneMini('Score', (x) => '${x['s']}', droite: true),
                ], lignes: [
                  for (final x in hosEvolutionEvaluations(col.toutes, admissionId: '${r['admissionId']}', grille: '${r['grille']}')) {'d': x.$1, 's': x.$2}
                ]))),
        if (c.droit.editer && r['derniere'] == 'oui')
          BoutonIcone(
              key: Key('evaluations:reevaluer:${r['id']}'),
              icone: LucideIcons.refreshCw,
              libelle: 'Réévaluer',
              onPressed: () => saisir(ctx, c, admissionId: '${r['admissionId']}', grille: '${r['grille']}')),
        ...boutonArchiverSigh(ctx, c, col, r, cle: 'evaluations'),
      ],
    );
  }
}

// =============================================================================================================================================
// 3. BILAN HYDRIQUE & DRAINS
// =============================================================================================================================================

class EcranBilanHydrique extends StatelessWidget with EcranMaquette {
  const EcranBilanHydrique({super.key});
  @override
  String get titre => 'Bilan hydrique & drains';
  @override
  String get description => 'Entrées, sorties et drains sur 24 h ; solde calculé, signalé hors des bornes réglées.';
  @override
  String get regle => 'Le solde (entrées − sorties) se calcule à chaque lecture. Bornes du solde : propositions à valider par le médecin chef. La clôture des 24 h arrête les totaux ; rien ne s’efface.';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [
      if (c.droit.editer) BoutonSigh(key: const Key('bilan:saisir'), libelle: 'Saisir', icone: LucideIcons.plus, onPressed: () => saisir(context, c)),
      if (peutImprimerTableau(c))
        BoutonSigh(key: const Key('bilan:fiche24h'), libelle: 'Imprimer la fiche 24 h', icone: LucideIcons.printer, variante: VarianteBouton.secondaire, onPressed: () => imprimer(context, c)),
    ];
  }

  @override
  VoidCallback? commandeNouveau(BuildContext context) {
    final c = ContexteEcran.of(context);
    return c.droit.editer ? () => saisir(context, c) : null;
  }

  static Future<void> imprimer(BuildContext ctx, ContexteEcran c, {Fiche? bilan}) {
    final l = bilan == null ? [for (final b in c.magasin.collection(colBilansHydriques).actives) if (b['clos'] != true) b] : [bilan];
    return imprimerEtatSigh(ctx, titre: 'Fiche de bilan hydrique (24 h)', colonnes: [
      ColonneEtat(libelle: 'Lit', valeur: (r) => r['lit']),
      ColonneEtat(libelle: 'Patient', valeur: (r) => r['patient']),
      ColonneEtat(libelle: 'Début', valeur: (r) => dateHeureDe(r['debut'])),
      ColonneEtat(libelle: 'Entrées (ml)', valeur: (r) => nombre(hosTotalEntrees(r)), droite: true),
      ColonneEtat(libelle: 'Sorties (ml)', valeur: (r) => nombre(hosTotalSorties(r)), droite: true),
      ColonneEtat(libelle: 'Solde (ml)', valeur: (r) => nombre(hosSoldeHydrique(r)), droite: true),
      ColonneEtat(libelle: 'Drains actifs', valeur: (r) => [for (final d in (r['drains'] as List? ?? const [])) if ('${(d as Map)['retireLe'] ?? ''}'.isEmpty) '${d['type']} (${d['site']})'].join(', ')),
    ], lignes: l);
  }

  /// SAISIR une entrée ou une sortie : sur le bilan OUVERT du séjour, sinon un bilan de 24 h s'ouvre maintenant.
  static Future<void> saisir(BuildContext ctx, ContexteEcran c, {Fiche? bilan}) {
    final m = c.magasin;
    final col = m.collection(colBilansHydriques);
    List<OptionChamp> drains(Fiche? b) => [
          const OptionChamp('', 'Aucun (saisie libre)'),
          for (final d in (b?['drains'] as List? ?? const []))
            if ('${(d as Map)['retireLe'] ?? ''}'.isEmpty) OptionChamp('${d['id']}', '${d['type']} — ${d['site']}')
        ];
    return modaleFormulaire(ctx,
        titre: 'Saisir une entrée ou une sortie',
        sousTitre: bilan == null ? null : '${bilan['patient']} — lit ${bilan['lit']}',
        champs: [
          if (bilan == null) ChampDef(nom: 'admissionId', libelle: 'Patient hospitalisé', type: TypeChamp.select, requis: true, col: ColChamp.plein, options: _optionsSejours(m)),
          const ChampDef(nom: 'sens', libelle: 'Sens', type: TypeChamp.select, requis: true, options: [OptionChamp(hosSensEntree, 'Entrée'), OptionChamp(hosSensSortie, 'Sortie')]),
          const ChampDef(nom: 'nature', libelle: 'Nature (perfusion, boisson, diurèse…)'),
          const ChampDef(nom: 'volume', libelle: 'Volume (ml)', type: TypeChamp.nombre, requis: true),
          if (bilan != null) ChampDef(nom: 'drainId', libelle: 'Recueil d’un drain', type: TypeChamp.select, options: drains(bilan)),
        ],
        initial: {'sens': hosSensEntree, 'drainId': ''},
        libelleOk: 'Enregistrer',
        valider: (v) {
          var b = bilan == null ? null : col.parId(bilan['id']);
          VoidCallback? annulerCreation;
          if (b == null) {
            final adm = m.collection('admissions').parId(v['admissionId']);
            if (adm == null || adm['statut'] != 'en_cours') return 'BILAN_SEJOUR_REQUIS : aucun séjour en cours choisi. Choisir un patient hospitalisé.';
            b = col.actives.where((x) => '${x['admissionId']}' == '${adm['id']}' && x['clos'] != true).firstOrNull;
            if (b == null) {
              final ins = col.inserer({..._duSejour(adm), 'debut': c.aujourdhui.toIso8601String(), 'mouvements': <Object?>[], 'drains': <Object?>[], 'clos': false}, prefixe: 'BHY');
              b = ins.fiche;
              annulerCreation = ins.annuler;
            }
          }
          final refus = hosRefusSaisieBilan(b, sens: '${v['sens'] ?? ''}', nature: '${v['nature'] ?? ''}', volume: v['volume'], drainId: '${v['drainId'] ?? ''}');
          if (refus != null) {
            annulerCreation?.call();
            return _refus(refus);
          }
          col.mettreAJour(b['id'], {
            'mouvements': [
              ...((b['mouvements'] as List?) ?? const []),
              {
                'sens': v['sens'],
                if ('${v['nature'] ?? ''}'.trim().isNotEmpty) 'nature': '${v['nature']}'.trim(),
                if ('${v['drainId'] ?? ''}'.isNotEmpty) 'drainId': v['drainId'],
                'volume': num.parse('${v['volume']}').toInt(),
                'dateHeure': c.aujourdhui.toIso8601String(),
                'agent': acteur(c).nom,
              }
            ]
          });
          return null;
        });
  }

  /// RETIRER UN DRAIN (écart relevé par les manuels, 09/12/2026) : date et heure du retrait, agent ; le drain garde sa fiche, n'accepte plus de recueil, et un recueil daté
  /// après son retrait ne compte pas dans les sorties (`hosRefusRetirerDrain`, `hosTotalSorties`, domaine). Annulable.
  static Future<void> retirerDrain(BuildContext ctx, ContexteEcran c, Fiche r) {
    final col = c.magasin.collection(colBilansHydriques);
    final b = col.parId(r['id']) ?? r;
    final actifs = hosDrainsActifs(b);
    return modaleFormulaire(ctx,
        titre: 'Retirer un drain',
        sousTitre: '${r['patient']} — lit ${r['lit']}',
        champs: [
          ChampDef(nom: 'drainId', libelle: 'Drain', type: TypeChamp.select, requis: true, col: ColChamp.plein, options: [
            for (final d in actifs) OptionChamp('${d['id']}', '${d['type']} (${d['site']})${'${d['poseLe'] ?? ''}'.isEmpty ? '' : ' — posé le ${dateHeureDe(d['poseLe'])}'}')
          ]),
          const ChampDef(nom: 'retireLe', libelle: 'Date et heure du retrait', type: TypeChamp.dateHeure, requis: true),
        ],
        initial: {'drainId': actifs.isEmpty ? null : '${actifs.first['id']}', 'retireLe': c.aujourdhui.toIso8601String().substring(0, 16)},
        libelleOk: 'Retirer le drain',
        valider: (v) {
          final f = col.parId(r['id'])!;
          final drainId = '${v['drainId'] ?? ''}', retireLe = '${v['retireLe'] ?? ''}';
          final refus = hosRefusRetirerDrain(f, drainId: drainId, retireLe: retireLe, maintenant: c.aujourdhui);
          if (refus != null) return _refus(refus);
          final annuler = col.mettreAJour(r['id'], hosPatchRetirerDrain(f, drainId: drainId, retireLe: retireLe, agent: acteur(c).nom));
          ToastsSigh.afficher(ctx, 'Drain retiré.', type: TypeToast.succes, annuler: annuler);
          return null;
        });
  }

  static Future<void> _drain(BuildContext ctx, ContexteEcran c, Fiche r) => modaleFormulaire(ctx,
      titre: 'Ajouter un drain',
      sousTitre: '${r['patient']} — lit ${r['lit']}',
      champs: const [ChampDef(nom: 'type', libelle: 'Type de drain', requis: true), ChampDef(nom: 'site', libelle: 'Site', requis: true)],
      libelleOk: 'Ajouter',
      valider: (v) {
        final col = c.magasin.collection(colBilansHydriques);
        final b = col.parId(r['id'])!;
        final refus = hosRefusAjouterDrain(b, type: '${v['type'] ?? ''}', site: '${v['site'] ?? ''}');
        if (refus != null) return _refus(refus);
        final drains = (b['drains'] as List?) ?? const [];
        col.mettreAJour(r['id'], {
          'drains': [
            ...drains,
            {'id': 'DR${drains.length + 1}', 'type': '${v['type']}'.trim(), 'site': '${v['site']}'.trim(), 'poseLe': c.aujourdhui.toIso8601String(), 'agent': acteur(c).nom}
          ]
        });
        return null;
      });

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final col = m.collection(colBilansHydriques);
    final min = reglageEntierPoste(m, cleHosBilanSoldeMin, c.aujourdhui), max = reglageEntierPoste(m, cleHosBilanSoldeMax, c.aujourdhui);
    return ListeFiltreeSigh(
      nom: 'bilan-hydrique',
      collectionArchivage: col,
      titre: 'Bilan hydrique & drains',
      ecoute: Listenable.merge([col, m.collection(parCollectionParametres)]),
      lignes: (c) => [
        for (final b in col.actives)
          {
            ...b,
            'entrees': hosTotalEntrees(b),
            'sorties': hosTotalSorties(b),
            'solde': hosSoldeHydrique(b),
            'horsBornes': hosSoldeHorsBornes(hosSoldeHydrique(b), min: min, max: max) ? 'oui' : 'non',
            'drainActif': hosDrainActif(b) ? 'oui' : 'non',
            'etat': b['clos'] == true ? 'clos' : 'ouvert',
          }
      ],
      champDate: 'debut',
      axes: (c) => [
        _axeService(c, col.actives),
        tbChoix('horsBornes', 'Solde hors bornes', 'Tous', const ['oui', 'non'], etiquette: (v) => v == 'oui' ? 'Hors bornes' : 'Dans les bornes'),
        tbChoix('drainActif', 'Drain actif', 'Tous', const ['oui', 'non'], etiquette: (v) => v == 'oui' ? 'Avec drain actif' : 'Sans drain actif'),
        tbChoix('etat', 'Période', 'Toutes', const ['ouvert', 'clos'], etiquette: (v) => v == 'clos' ? 'Clôturée' : 'En cours'),
      ],
      champsAxes: const ['service', 'horsBornes', 'drainActif', 'etat'],
      resume: (r) => '${r['lit']} — solde ${nombre(r['solde'] as num)} ml',
      avant: (ctx, _) => MentionAdoptee('Solde signalé hors bornes sous ${nombre(min)} ml ou au-dessus de ${nombre(max)} ml', const [cleHosBilanSoldeMin, cleHosBilanSoldeMax, cleHosBilanDureeHeures]),
      messageVide: 'Aucun bilan hydrique.',
      triInitial: 'debut',
      colonnes: [
        ColonneTableau(cle: 'debut', libelle: 'Début', texte: (r) => dateHeureDe(r['debut'])),
        ColonneTableau(cle: 'lit', libelle: 'Lit'),
        ColonneTableau(cle: 'patient', libelle: 'Patient', texte: (r) => '${r['patient'] ?? ''}'),
        ColonneTableau(cle: 'entrees', libelle: 'Entrées (ml)', droite: true, texte: (r) => nombre(r['entrees'] as num)),
        ColonneTableau(cle: 'sorties', libelle: 'Sorties (ml)', droite: true, texte: (r) => nombre(r['sorties'] as num)),
        ColonneTableau(
            cle: 'solde',
            libelle: 'Solde (ml)',
            droite: true,
            texte: (r) => nombre(r['solde'] as num),
            rendu: (_, r) => BadgeSigh(nombre(r['solde'] as num), ton: r['horsBornes'] == 'oui' ? TonSigh.danger : TonSigh.neutre)),
        ColonneTableau(cle: 'drainActif', libelle: 'Drain', texte: (r) => r['drainActif'] == 'oui' ? 'Actif' : '—'),
        ColonneTableau(cle: 'etat', libelle: 'Période', texte: (r) => r['etat'] == 'clos' ? 'Clôturée' : 'En cours'),
      ],
      actionsLigne: (ctx, r) => [
        if (peutImprimerTableau(c))
          BoutonIcone(key: Key('bilan:imprimer:${r['id']}'), icone: LucideIcons.printer, libelle: 'Imprimer la fiche 24 h', onPressed: () => imprimer(ctx, c, bilan: col.parId(r['id']))),
        if (c.droit.editer && r['etat'] == 'ouvert') ...[
          BoutonIcone(key: Key('bilan:saisir:${r['id']}'), icone: LucideIcons.droplet, libelle: 'Saisir', onPressed: () => saisir(ctx, c, bilan: col.parId(r['id']))),
          BoutonIcone(key: Key('bilan:drain:${r['id']}'), icone: LucideIcons.circlePlus, libelle: 'Ajouter un drain', onPressed: () => _drain(ctx, c, r)),
          if (r['drainActif'] == 'oui')
            BoutonIcone(key: Key('bilan:retirer-drain:${r['id']}'), icone: LucideIcons.circleMinus, libelle: 'Retirer un drain', onPressed: () => retirerDrain(ctx, c, r)),
          BoutonIcone(
              key: Key('bilan:cloturer:${r['id']}'),
              icone: LucideIcons.lock,
              libelle: 'Clôturer les 24 h',
              onPressed: () {
                final b = col.parId(r['id'])!;
                final refus = hosRefusCloturerBilan(b, c.aujourdhui, dureeHeures: reglageEntierPoste(m, cleHosBilanDureeHeures, c.aujourdhui));
                if (refus != null) return direRefus(ctx, refus.code, refus.motif, refus.geste);
                final annuler = col.mettreAJour(r['id'], hosPatchCloturerBilan(b, acteur(c).nom, c.aujourdhui));
                ToastsSigh.afficher(ctx, 'Bilan des 24 h clôturé.', type: TypeToast.succes, annuler: annuler);
              }),
        ],
        ...boutonArchiverSigh(ctx, c, col, r, cle: 'bilan'),
      ],
    );
  }
}

// =============================================================================================================================================
// 4. TRANSFERTS ENTRE SERVICES
// =============================================================================================================================================

List<String> _litsDuService(String service) => [for (final l in hosTousLits()) if (l.chambre.aile == service) l.label];

/// Le champ du lit d'accueil pour le [i]-ième service de soins (la liste des lits suit le service choisi).
String _champLitAccueil(int i) => 'litDestination$i';

/// Le détail d'un transfert (tiroir « Voir »).
Widget _detailTransfert(Fiche r) => DescListeSigh([
      ('Service et lit d’origine', '${r['serviceOrigine']} — ${r['litOrigine']}'),
      ('Service et lit d’accueil', '${r['serviceDestination']} — ${r['litDestination']}'),
      ('Motif du transfert', r['motif']),
      ('Statut du transfert', hosLibelleStatutTransfert('${r['etat']}')),
      ('Motif de l’annulation', r['motifAnnulation']),
    ]);

bool _litOccupe(Magasin m, String lit) => hosLitOccupePar(lit, m.collection('admissions').actives) != null || refusLitNonDisponible(m, lit) != null;

class EcranTransfertsServices extends StatelessWidget with EcranMaquette {
  const EcranTransfertsServices({super.key});
  @override
  String get titre => 'Transferts entre services';
  @override
  String get description => 'Mutation d’un hospitalisé vers un autre service : demande, prise en charge par le service d’accueil, annulation motivée.';
  @override
  String get regle => 'Le lit d’accueil est un lit libre du service d’accueil. La prise en charge déplace le séjour (l’ancien lit passe à désinfecter). Un transfert ne s’annule qu’avant sa prise en charge, et toujours avec un motif.';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [if (c.droit.editer) BoutonSigh(key: const Key('transferts:nouveau'), libelle: 'Nouveau transfert', icone: LucideIcons.plus, onPressed: () => demander(context, c))];
  }

  @override
  VoidCallback? commandeNouveau(BuildContext context) {
    final c = ContexteEcran.of(context);
    return c.droit.editer ? () => demander(context, c) : null;
  }

  static Future<void> demander(BuildContext ctx, ContexteEcran c) {
    final m = c.magasin;
    final services = hosServicesDeSoins();
    return modaleFormulaire(ctx,
        titre: 'Nouveau transfert',
        champs: [
          ChampDef(nom: 'admissionId', libelle: 'Patient hospitalisé', type: TypeChamp.select, requis: true, col: ColChamp.plein, options: _optionsSejours(m)),
          ChampDef(nom: 'serviceDestination', libelle: 'Service d’accueil', type: TypeChamp.select, requis: true, sansPreselection: true, options: [for (final s in services) OptionChamp(s)]),
          // Écart relevé par les manuels (09/12/2026) : la liste des lits est celle du SERVICE CHOISI (un champ par service, montré quand ce service est choisi),
          // lits libres seulement.
          for (var i = 0; i < services.length; i++)
            ChampDef(
                nom: _champLitAccueil(i),
                libelle: 'Lit d’accueil (libre)',
                type: TypeChamp.select,
                requis: true,
                sansPreselection: true,
                condition: (controle: 'serviceDestination', quand: [services[i]]),
                options: [
                  for (final l in _litsDuService(services[i]))
                    if (!_litOccupe(m, l)) OptionChamp(l)
                ]),
          const ChampDef(nom: 'motif', libelle: 'Motif', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, requis: true, col: ColChamp.plein),
        ],
        libelleOk: 'Demander le transfert',
        valider: (v) {
          final adm = m.collection('admissions').parId(v['admissionId']);
          final dest = '${v['serviceDestination'] ?? ''}', lit = services.contains(dest) ? '${v[_champLitAccueil(services.indexOf(dest))] ?? ''}' : '';
          final refus = hosRefusTransfert(
              admission: adm,
              serviceOrigine: adm == null ? '' : serviceDuSejour(adm),
              serviceDestination: dest,
              litDestination: lit,
              litsDestination: _litsDuService(dest),
              litOccupe: lit.isNotEmpty && _litOccupe(m, lit),
              motif: '${v['motif'] ?? ''}',
              transferts: m.collection(colTransfertsServices).actives);
          if (refus != null) return _refus(refus);
          m.collection(colTransfertsServices).inserer({
            'admissionId': adm!['id'],
            'patientId': adm['patientId'],
            'patient': adm['patient'],
            'patientCode': adm['patientCode'],
            'serviceOrigine': serviceDuSejour(adm),
            'litOrigine': adm['lit'],
            'serviceDestination': dest,
            'litDestination': lit,
            'motif': '${v['motif']}'.trim(),
            ...richesDe(v, ['motif']),
            'dateHeure': c.aujourdhui.toIso8601String(),
            'etat': hosTransfertDemande,
            'demandePar': acteur(c).nom,
          }, prefixe: 'TSV');
          return null;
        });
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final col = m.collection(colTransfertsServices);
    final services = hosServicesDeSoins();
    return ListeFiltreeSigh(
      nom: 'transferts-services',
      collectionArchivage: col,
      titre: 'Transferts entre services',
      ecoute: Listenable.merge([col, m.collection('admissions')]),
      lignes: (c) => col.actives,
      champDate: 'dateHeure',
      axes: (c) => [
        tbChoix('serviceOrigine', 'Service d’origine', 'Tous les services', services),
        tbChoix('serviceDestination', 'Service d’accueil', 'Tous les services', services),
        tbChoix('etat', 'Statut', 'Tous les statuts', [for (final s in hosStatutsTransfert) s.code], etiquette: hosLibelleStatutTransfert),
      ],
      champsAxes: const ['serviceOrigine', 'serviceDestination', 'etat'],
      resume: (r) => '${r['litOrigine']} → ${r['litDestination']} — ${hosLibelleStatutTransfert('${r['etat']}')}',
      kpis: (rows) => [
        // Écart relevé par les manuels (09/12/2026) : la carte suit les filtres (lignes retenues).
        KpiSigh(libelle: 'Transferts du jour', valeur: nombre(hosTransfertsDuJour(rows, iso(c.aujourdhui))), icone: LucideIcons.arrowLeftRight, ton: TonSigh.navy),
        // Indicateurs du 11/12/2026 (`kpi_ecrans.dart` du domaine) : ils suivent les filtres ; « — » sans transfert.
        KpiSigh(
            libelle: 'En attente de prise en charge',
            valeur: kpiTexteNombre(kpiNombre(rows, champ: 'etat', valeurs: const [hosTransfertDemande])),
            icone: LucideIcons.hourglass,
            ton: TonSigh.attention),
        KpiSigh(
            libelle: 'Transferts du mois',
            valeur: kpiTexteNombre(kpiNombre(rows, champDate: 'dateHeure', periode: kpiMois(c.aujourdhui))),
            icone: LucideIcons.calendarClock,
            ton: TonSigh.info),
        KpiSigh(libelle: 'Annulés', valeur: kpiTexteNombre(kpiNombre(rows, champ: 'etat', valeurs: const [hosTransfertAnnule])), icone: LucideIcons.archive, ton: TonSigh.neutre),
      ],
      messageVide: 'Aucun transfert entre services.',
      triInitial: 'dateHeure',
      colonnes: [
        ColonneTableau(cle: 'dateHeure', libelle: 'Date', texte: (r) => dateHeureDe(r['dateHeure'])),
        ColonneTableau(cle: 'patient', libelle: 'Patient', texte: (r) => '${r['patient'] ?? ''}'),
        ColonneTableau(cle: 'serviceOrigine', libelle: 'Origine', texte: (r) => '${r['serviceOrigine']} (${r['litOrigine']})'),
        ColonneTableau(cle: 'serviceDestination', libelle: 'Accueil', texte: (r) => '${r['serviceDestination']} (${r['litDestination']})'),
        ColonneTableau(cle: 'motif', libelle: 'Motif'),
        ColonneTableau(
            cle: 'etat',
            libelle: 'Statut',
            texte: (r) => hosLibelleStatutTransfert('${r['etat']}'),
            rendu: (_, r) => BadgeSigh(hosLibelleStatutTransfert('${r['etat']}'),
                ton: r['etat'] == hosTransfertPrisEnCharge ? TonSigh.succes : (r['etat'] == hosTransfertAnnule ? TonSigh.neutre : TonSigh.attention))),
      ],
      actionsLigne: (ctx, r) => [
        BoutonIcone(
            key: Key('transferts:voir:${r['id']}'),
            icone: LucideIcons.eye,
            libelle: 'Voir',
            onPressed: () => afficherTiroir<void>(ctx,
                titre: '${r['patient'] ?? ''}',
                corps: _detailTransfert(r))),
        if (c.droit.editer && r['etat'] == hosTransfertDemande) ...[
          BoutonIcone(
              key: Key('transferts:prise:${r['id']}'),
              icone: LucideIcons.logIn,
              libelle: 'Prendre en charge',
              onPressed: () {
                final adm = m.collection('admissions').parId(r['admissionId']);
                final lit = '${r['litDestination']}';
                final refus = hosRefusPriseEnChargeTransfert(r, litOccupe: _litOccupe(m, lit), sejourEnCours: adm?['statut'] == 'en_cours');
                if (refus != null) return direRefus(ctx, refus.code, refus.motif, refus.geste);
                final chambre = hosTousLits().where((l) => l.label == lit).firstOrNull;
                final ancien = '${adm!['lit']}';
                final a1 = m.collection('admissions').mettreAJour(adm['id'], {'lit': lit, if (chambre != null) 'chambre': chambre.chambre.code, if (chambre != null) 'typeChambre': chambre.chambre.type});
                final a2 = marquerLitANettoyer(c, ancien, admissionId: adm['id'], cause: 'transfert');
                final a3 = col.mettreAJour(r['id'], {'etat': hosTransfertPrisEnCharge, 'prisEnChargeLe': c.aujourdhui.toIso8601String(), 'prisEnChargePar': acteur(c).nom});
                ToastsSigh.afficher(ctx, 'Transfert pris en charge : lit $lit.', type: TypeToast.succes, annuler: () {
                  a3();
                  a2?.call();
                  a1();
                });
              }),
          BoutonIcone(
              key: Key('transferts:annuler:${r['id']}'),
              icone: LucideIcons.ban,
              libelle: 'Annuler (avant prise en charge)',
              onPressed: () => modaleFormulaire(ctx,
                  titre: 'Annuler le transfert',
                  champs: const [ChampDef(nom: 'motif', libelle: 'Motif de l’annulation', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, requis: true, col: ColChamp.plein)],
                  libelleOk: 'Annuler le transfert',
                  valider: (v) {
                    final refus = hosRefusAnnulerTransfert(col.parId(r['id'])!, '${v['motif'] ?? ''}');
                    if (refus != null) return _refus(refus);
                    col.mettreAJour(r['id'], {'etat': hosTransfertAnnule, 'motifAnnulation': '${v['motif']}'.trim(), 'motifAnnulationRiche': '${v['motifRiche'] ?? ''}','annuleLe': c.aujourdhui.toIso8601String(), 'annulePar': acteur(c).nom});
                    return null;
                  })),
        ],
        ...boutonArchiverSigh(ctx, c, col, r, cle: 'transferts'),
      ],
    );
  }
}
