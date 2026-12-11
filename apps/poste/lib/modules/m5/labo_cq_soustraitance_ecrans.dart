import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../documents/panneau_scan.dart' show SelecteursScan, annoncerRefus;
import '../../documents/service_fichiers.dart' show ServiceFichiers, docFamilleSousTraitance;
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import '../m2/cr_commun.dart' show dateHeureDe;
import '../m2/cs_modale.dart' show modaleFormulaire;
import '../pil/filtres_tableau_bord.dart';
import '../pil/liste_filtree.dart';

/// EXAMENS › LABORATOIRE : « Contrôle qualité » et « Analyses sous-traitées » (suite du lot 1, Direction, 08/12/2026 ; RD-L1-11 et 12). Règles : `labo_cq_soustraitance.dart`
/// du domaine. Droits dérivés de « Saisie des résultats » ; accepter ou rejeter un contrôle et viser un résultat sous-traité sont des gestes réservés du biologiste.

const String colControlesQualite = 'controlesQualiteLabo';
const String colBordereauxSousTraitance = 'bordereauxSousTraitance';

String _refus(RefusHosMat r) => '${r.code} : ${r.motif} ${r.geste}';

/// UN CONTRÔLE REJETÉ BLOQUE LA SÉRIE (09/12/2026) : le refus de valider le résultat patient [r] (technique ou biologique) quand la dernière série de contrôle qualité de
/// son analyse est REJETÉE par le biologiste (domaine `cqRefusValidationPatient`), ou `null`. L'analyse se lit par son code de demande, puis par le code de saisie.
RefusHosMat? refusCqSeriePatient(ContexteEcran c, Fiche r, {String? codeSaisie}) {
  final points = c.magasin.collection(colControlesQualite).toutes;
  for (final code in {'${r['analyseCode'] ?? ''}'.trim(), (codeSaisie ?? '').trim()}) {
    final refus = cqRefusValidationPatient(analyseCode: code, points: points);
    if (refus != null) return refus;
  }
  return null;
}
List<OptionChamp> _options(Iterable<String> l) => [for (final x in l) OptionChamp(x)];
String _date(Object? v) {
  final d = DateTime.tryParse('${v ?? ''}');
  return d == null ? '—' : dateFR(d);
}

String _nb(Object? v) {
  final n = v is num ? v : num.tryParse('${v ?? ''}'.replaceAll(',', '.'));
  return n == null ? '—' : nombre(n);
}

/// Les analyses du catalogue (code, libellé), actives.
List<OptionChamp> _analyses(Magasin m) => [for (final a in m.collection('analyses').actives) OptionChamp('${a['code']}', '${a['code']} — ${a['designation'] ?? ''}')];

// =============================================================================================================================================
// 1. CONTRÔLE QUALITÉ
// =============================================================================================================================================

class EcranControleQualite extends StatelessWidget with EcranMaquette {
  const EcranControleQualite({super.key});
  @override
  String get titre => 'Contrôle qualité';
  @override
  String get description => 'Les contrôles de qualité interne par automate et par analyse : écart à la cible, règles violées, décision du biologiste, courbe.';
  @override
  String get regle =>
      'Le statut calculé par les règles de contrôle (1-2s, 1-3s, 2-2s, R-4s, 4-1s, 10x) n’est qu’une proposition : le biologiste accepte ou rejette. Règles retenues et automates : adoptés par la Direction, à contresigner par le biologiste.';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [
      if (c.droit.editer) BoutonSigh(key: const Key('cq:nouveau'), libelle: 'Saisir un contrôle', icone: LucideIcons.plus, onPressed: () => saisir(context, c)),
      if (peutImprimerTableau(c))
        BoutonSigh(
            key: const Key('cq:carnet'), libelle: 'Carnet d’automate', icone: LucideIcons.bookOpen, variante: VarianteBouton.secondaire, onPressed: () => carnet(context, c)),
    ];
  }

  @override
  VoidCallback? commandeNouveau(BuildContext context) {
    final c = ContexteEcran.of(context);
    return c.droit.editer ? () => saisir(context, c) : null;
  }

  static List<String> _rejet(Magasin m, DateTime j) => cqReglesDe(reglageTexteA(m.collection(parCollectionParametres).toutes, cleCqReglesRejet, iso(j)));
  static List<String> _alerte(Magasin m, DateTime j) => cqReglesDe(reglageTexteA(m.collection(parCollectionParametres).toutes, cleCqReglesAlerte, iso(j)));

  static Future<void> saisir(BuildContext ctx, ContexteEcran c) {
    final m = c.magasin;
    return modaleFormulaire(ctx,
        titre: 'Saisir un contrôle',
        sousTitre: 'Automates, niveaux et règles : adoptés par la Direction, à contresigner par le biologiste',
        champs: [
          ChampDef(nom: 'automate', libelle: 'Automate', type: TypeChamp.select, requis: true, sansPreselection: true, options: _options(ListesReference.valeurs(cleCqAutomates))),
          ChampDef(nom: 'analyseCode', libelle: 'Analyse', type: TypeChamp.select, requis: true, recherche: true, sansPreselection: true, options: _analyses(m)),
          ChampDef(nom: 'niveau', libelle: 'Niveau', type: TypeChamp.select, requis: true, sansPreselection: true, options: _options(ListesReference.valeurs(cleCqNiveaux))),
          const ChampDef(nom: 'lot', libelle: 'Lot du contrôle', requis: true),
          const ChampDef(nom: 'cible', libelle: 'Valeur cible (notice)', type: TypeChamp.nombre, requis: true, col: ColChamp.tiers),
          const ChampDef(nom: 'ecartType', libelle: 'Écart type (notice)', type: TypeChamp.nombre, requis: true, col: ColChamp.tiers),
          const ChampDef(nom: 'valeur', libelle: 'Valeur mesurée', type: TypeChamp.nombre, requis: true, col: ColChamp.tiers),
        ],
        libelleOk: 'Enregistrer le contrôle',
        valider: (v) {
          final a = m.collection('analyses').actives.where((x) => '${x['code']}' == '${v['analyseCode']}').firstOrNull;
          final p = <String, Object?>{
            'automate': v['automate'],
            'analyseCode': v['analyseCode'],
            'analyse': '${a?['designation'] ?? v['analyseCode'] ?? ''}',
            'niveau': v['niveau'],
            'lot': '${v['lot'] ?? ''}'.trim(),
            'cible': num.tryParse('${v['cible']}'.replaceAll(',', '.')),
            'ecartType': num.tryParse('${v['ecartType']}'.replaceAll(',', '.')),
            'valeur': num.tryParse('${v['valeur']}'.replaceAll(',', '.')),
            'dateHeure': c.aujourdhui.toIso8601String(),
            'auteur': acteur(c).nom,
          };
          final refus = cqRefusSaisie(p);
          if (refus != null) return _refus(refus);
          final col = m.collection(colControlesQualite);
          final violees = cqReglesViolees(cqSerie(p, col.actives));
          final propose = cqStatutPropose(violees, rejet: _rejet(m, c.aujourdhui), alerte: _alerte(m, c.aujourdhui));
          final ins = col.inserer({...p, 'reglesViolees': violees, 'statutPropose': propose}, prefixe: 'CQ');
          // E8 : un rejet proposé avise le biologiste par le NOMBRE seul.
          if (propose == cqRejete) {
            notifierSansNom(c,
                type: 'cq_rejet_propose',
                poste: 'geste:$gesteLaboCqDecider',
                singulier: 'contrôle qualité à rejeter (proposition)',
                pluriel: 'contrôles qualité à rejeter (proposition)',
                detail: 'Règles violées : ${violees.join(', ')}.',
                reference: '${ins.fiche['id']}',
                ecran: 'm5-controle-qualite',
                fiche: ins.fiche,
                priorite: 'haute');
          }
          return null;
        });
  }

  static List<Fiche> lignes(ContexteEcran c) {
    final m = c.magasin;
    final pts = m.collection(colControlesQualite).actives;
    final rejet = _rejet(m, c.aujourdhui), alerte = _alerte(m, c.aujourdhui);
    return [
      for (final p in pts)
        () {
          final violees = cqReglesViolees(cqSerie(p, pts));
          final propose = cqStatutPropose(violees, rejet: rejet, alerte: alerte);
          final z = cqZ(p);
          return <String, Object?>{...p, 'violees': violees, 'propose': propose, 'etat': cqStatut(p, propose), 'z': z, 'jour': '${p['dateHeure'] ?? ''}'.length >= 10 ? '${p['dateHeure']}'.substring(0, 10) : ''};
        }()
    ];
  }

  /// LE CARNET D'AUTOMATE : tous les contrôles, par automate puis date.
  static Future<void> carnet(BuildContext ctx, ContexteEcran c) {
    final l = lignes(c)..sort((a, b) => '${a['automate']}${a['dateHeure']}'.compareTo('${b['automate']}${b['dateHeure']}'));
    return imprimerEtatSigh(ctx, titre: 'Carnet d’automate — contrôle qualité', colonnes: [
      ColonneEtat(libelle: 'Automate', valeur: (r) => r['automate']),
      ColonneEtat(libelle: 'Date', valeur: (r) => dateHeureDe(r['dateHeure'])),
      ColonneEtat(libelle: 'Analyse', valeur: (r) => r['analyse']),
      ColonneEtat(libelle: 'Niveau / lot', valeur: (r) => '${r['niveau']} / ${r['lot']}'),
      ColonneEtat(libelle: 'Valeur', valeur: (r) => _nb(r['valeur']), droite: true),
      ColonneEtat(libelle: 'z', valeur: (r) => r['z'] == null ? '—' : (r['z'] as double).toStringAsFixed(2).replaceAll('.', ','), droite: true),
      ColonneEtat(libelle: 'Règles', valeur: (r) => (r['violees'] as List).join(', ')),
      ColonneEtat(libelle: 'Statut', valeur: (r) => cqLibelleStatut('${r['etat']}')),
    ], lignes: l);
  }

  Future<void> _decider(BuildContext ctx, ContexteEcran c, Fiche r, String decision) => modaleFormulaire(ctx,
      titre: decision == cqAccepte ? 'Accepter le contrôle' : 'Rejeter le contrôle',
      sousTitre: '${r['analyse']} — ${r['niveau']} — ${(r['violees'] as List).isEmpty ? 'aucune règle violée' : 'règles : ${(r['violees'] as List).join(', ')}'}',
      champs: const [ChampDef(nom: 'motif', libelle: 'Motif et action engagée', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, col: ColChamp.plein)],
      libelleOk: decision == cqAccepte ? 'Accepter' : 'Rejeter',
      valider: (v) {
        final m = c.magasin;
        final col = m.collection(colControlesQualite);
        final refus = cqRefusDecision(col.parId(r['id'])!,
            decision: decision, violees: [for (final x in r['violees'] as List) '$x'], rejet: _rejet(m, c.aujourdhui), motif: '${v['motif'] ?? ''}');
        if (refus != null) return _refus(refus);
        col.mettreAJour(r['id'], {
          'decision': decision,
          'decisionLe': c.aujourdhui.toIso8601String(),
          'decisionPar': acteur(c).nom,
          if ('${v['motif'] ?? ''}'.trim().isNotEmpty) ...{'decisionMotif': '${v['motif']}'.trim(), 'decisionMotifRiche': '${v['motifRiche'] ?? ''}'},
        });
        return null;
      });

  /// LA COURBE (Levey-Jennings) de la série du point : z de chaque contrôle, bornes ±2 et ±3 écarts types.
  void _courbe(BuildContext ctx, ContexteEcran c, Fiche r) {
    final serie = cqSerie(c.magasin.collection(colControlesQualite).parId(r['id']) ?? r, c.magasin.collection(colControlesQualite).actives);
    final z = [for (final p in serie) cqZ(p) ?? 0];
    List<num> cst(num x) => [for (final _ in z) x];
    // L'axe borné symétriquement : la plus grande des lignes de contrôle et des écarts, plus une graduation.
    final borne = [...cst(3), for (final x in z) x.abs()].fold<num>(0, (a, b) => a > b ? a : b).ceil() + 1;
    afficherTiroir<void>(ctx,
        titre: '${r['analyse']} — ${r['niveau']}',
        sousTitre: '${r['automate']} — lot ${r['lot']}',
        corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          GraphiqueLigne(
              key: Key('cq:graphique:${r['id']}'),
              etiquettes: [for (final p in serie) _date(p['dateHeure'])],
              min: -borne.toDouble(),
              max: borne.toDouble(),
              series: [
                SerieGraphique('Écart à la cible (écarts types)', z, couleur: JetonsShell.navy600, aire: false),
                SerieGraphique('+2', cst(2), couleur: JetonsShell.slate400, aire: false),
                SerieGraphique('−2', cst(-2), couleur: JetonsShell.slate400, aire: false),
                SerieGraphique('+3', cst(3), couleur: JetonsShell.danger400, aire: false),
                SerieGraphique('−3', cst(-3), couleur: JetonsShell.danger400, aire: false),
              ]),
          const SizedBox(height: 12),
          MiniTableauSigh(colonnes: [
            ColonneMini('Date', (x) => dateHeureDe(x['dateHeure'])),
            ColonneMini('Valeur', (x) => _nb(x['valeur']), droite: true),
            ColonneMini('z', (x) => cqZ(x)?.toStringAsFixed(2).replaceAll('.', ',') ?? '—', droite: true),
          ], lignes: serie),
        ]));
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final col = m.collection(colControlesQualite);
    final decider = gestePeutEcran(c, gesteLaboCqDecider);
    final jour = iso(c.aujourdhui);
    return ListeFiltreeSigh(
      nom: 'controle-qualite',
      collectionArchivage: col,
      titre: 'Contrôle qualité',
      ecoute: Listenable.merge([col, m.collection(parCollectionParametres)]),
      lignes: lignes,
      champDate: 'dateHeure',
      axes: (c) => [
        tbChoix('automate', 'Automate', 'Tous les automates', [...ListesReference.valeurs(cleCqAutomates), ...tbDistincts(col.actives, 'automate')]),
        tbChoix('analyseCode', 'Analyse', 'Toutes les analyses', tbDistincts(col.actives, 'analyseCode')),
        tbChoix('etat', 'Statut', 'Tous les statuts', [for (final s in cqStatuts) s.code], etiquette: cqLibelleStatut),
      ],
      champsAxes: const ['automate', 'analyseCode', 'etat'],
      resume: (r) => '${r['automate']} — ${r['analyse']} ${r['niveau']} — ${cqLibelleStatut('${r['etat']}')}',
      kpis: (rows) => [
        KpiSigh(libelle: 'Contrôles du jour', valeur: nombre(rows.where((r) => r['jour'] == jour).length), icone: LucideIcons.clipboardCheck, ton: TonSigh.navy),
        KpiSigh(libelle: 'Rejetés', valeur: nombre(rows.where((r) => r['etat'] == cqRejete).length), icone: LucideIcons.circleX, ton: TonSigh.danger, indice: 'décision ou proposition'),
      ],
      avant: (ctx, _) => const MentionAValider('Automates, niveaux et règles de contrôle retenues (rejet, alerte) : adoptés par la Direction, à contresigner par le biologiste (paramètres datés).'),
      messageVide: 'Aucun contrôle de qualité.',
      triInitial: 'dateHeure',
      colonnes: [
        ColonneTableau(cle: 'dateHeure', libelle: 'Date', texte: (r) => dateHeureDe(r['dateHeure'])),
        ColonneTableau(cle: 'automate', libelle: 'Automate'),
        ColonneTableau(cle: 'analyse', libelle: 'Analyse'),
        ColonneTableau(cle: 'niveau', libelle: 'Niveau'),
        ColonneTableau(cle: 'lot', libelle: 'Lot'),
        ColonneTableau(cle: 'valeur', libelle: 'Valeur', droite: true, texte: (r) => _nb(r['valeur'])),
        ColonneTableau(cle: 'z', libelle: 'z', droite: true, texte: (r) => r['z'] == null ? '—' : (r['z'] as double).toStringAsFixed(2).replaceAll('.', ',')),
        ColonneTableau(cle: 'violees', libelle: 'Règles', texte: (r) => (r['violees'] as List).isEmpty ? '—' : (r['violees'] as List).join(', ')),
        ColonneTableau(
            cle: 'etat',
            libelle: 'Statut',
            texte: (r) => '${cqLibelleStatut('${r['etat']}')}${'${r['decision'] ?? ''}'.isEmpty ? ' (proposé)' : ''}',
            rendu: (_, r) => BadgeSigh('${cqLibelleStatut('${r['etat']}')}${'${r['decision'] ?? ''}'.isEmpty ? ' (proposé)' : ''}',
                ton: r['etat'] == cqRejete ? TonSigh.danger : (r['etat'] == cqAlerte ? TonSigh.attention : TonSigh.succes))),
      ],
      actionsLigne: (ctx, r) => [
        BoutonIcone(key: Key('cq:courbe:${r['id']}'), icone: LucideIcons.chartLine, libelle: 'Courbe', onPressed: () => _courbe(ctx, c, r)),
        if (decider && '${r['decision'] ?? ''}'.isEmpty) ...[
          BoutonIcone(key: Key('cq:accepter:${r['id']}'), icone: LucideIcons.badgeCheck, libelle: 'Accepter', onPressed: () => _decider(ctx, c, r, cqAccepte)),
          BoutonIcone(key: Key('cq:rejeter:${r['id']}'), icone: LucideIcons.ban, libelle: 'Rejeter', onPressed: () => _decider(ctx, c, r, cqRejete)),
        ],
        if (peutImprimerTableau(c))
          BoutonIcone(
              key: Key('cq:imprimer:${r['id']}'),
              icone: LucideIcons.printer,
              libelle: 'Imprimer la fiche de contrôle',
              onPressed: () => imprimerFicheSigh(ctx,
                  titre: 'Fiche de contrôle qualité',
                  sousTitre: '${r['automate']} — ${r['analyse']}',
                  rubriques: [
                    ('Date', dateHeureDe(r['dateHeure'])),
                    ('Niveau / lot', '${r['niveau']} / ${r['lot']}'),
                    ('Cible / écart type', '${_nb(r['cible'])} / ${_nb(r['ecartType'])}'),
                    ('Valeur mesurée', _nb(r['valeur'])),
                    ('Règles violées', (r['violees'] as List).join(', ')),
                    ('Statut', cqLibelleStatut('${r['etat']}')),
                    ('Motif de la décision', r['decisionMotif']),
                  ],
                  riches: {'Motif de la décision': r['decisionMotifRiche']},
                  qualite: 'Le biologiste',
                  signataire: '${r['decisionPar'] ?? ''}')),
        ...boutonArchiverSigh(ctx, c, col, r, cle: 'cq'),
      ],
    );
  }
}

// =============================================================================================================================================
// 2. ANALYSES SOUS-TRAITÉES
// =============================================================================================================================================

class EcranSousTraitance extends StatelessWidget with EcranMaquette {
  const EcranSousTraitance({super.key});
  @override
  String get titre => 'Analyses sous-traitées';
  @override
  String get description => 'Les bordereaux d’envoi aux laboratoires partenaires : envoi, réception du résultat, visa du biologiste, rapprochement de la facture.';
  @override
  String get regle =>
      'Seules les demandes prélevées d’une analyse marquée « sous-traitée » au catalogue se mettent sur un bordereau. Le visa du résultat est un geste du biologiste. Le retard se lit d’un délai réglé (adopté par la Direction, à contresigner par le biologiste).';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [if (c.droit.editer) BoutonSigh(key: const Key('st:nouveau'), libelle: 'Nouveau bordereau', icone: LucideIcons.plus, onPressed: () => nouveau(context, c))];
  }

  @override
  VoidCallback? commandeNouveau(BuildContext context) {
    final c = ContexteEcran.of(context);
    return c.droit.editer ? () => nouveau(context, c) : null;
  }

  static List<Fiche> _envoyables(Magasin m) =>
      stDemandesEnvoyables(m.collection('demandesAnalyses').actives, m.collection('analyses').actives, m.collection(colBordereauxSousTraitance).toutes);

  static Future<void> nouveau(BuildContext ctx, ContexteEcran c) {
    final m = c.magasin;
    final col = m.collection(colBordereauxSousTraitance);
    final env = _envoyables(m);
    final partenaires = {...ListesReference.valeurs(cleStPartenaires), ...tbDistincts(col.toutes, 'partenaire')}.toList();
    return modaleFormulaire(ctx,
        titre: 'Nouveau bordereau',
        sousTitre: env.isEmpty ? 'Aucune demande prélevée d’une analyse sous-traitée n’attend' : '${nombre(env.length)} demande(s) à envoyer',
        champs: [
          ChampDef(nom: 'partenaire', libelle: 'Laboratoire partenaire', requis: true, col: ColChamp.plein, suggestions: partenaires),
          ChampDef(nom: 'demandeIds', libelle: 'Demandes à envoyer', type: TypeChamp.multiselect, requis: true, col: ColChamp.plein, options: [
            for (final d in env) OptionChamp('${d['id']}', '${d['reference'] ?? d['id']} — ${d['analyse'] ?? d['analyseCode']} — ${d['patientCode'] ?? ''}')
          ]),
          const ChampDef(nom: 'note', libelle: 'Note (conditions de transport)', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, col: ColChamp.plein),
        ],
        libelleOk: 'Préparer le bordereau',
        valider: (v) {
          final ids = [for (final x in (v['demandeIds'] as List? ?? const [])) '$x'];
          final refus = stRefusBordereau(partenaire: '${v['partenaire'] ?? ''}', demandeIds: ids, envoyables: {for (final d in env) '${d['id']}'});
          if (refus != null) return _refus(refus);
          col.inserer({
            'numero': numeroSuivant('labo.bordereaux-sous-traitance', date: c.aujourdhui.toIso8601String(), existants: col.toutes),
            'dateHeure': c.aujourdhui.toIso8601String(),
            'partenaire': '${v['partenaire']}'.trim(),
            'demandeIds': ids,
            'lignes': [
              for (final d in env)
                if (ids.contains('${d['id']}')) {'demandeId': d['id'], 'reference': d['reference'], 'analyseCode': d['analyseCode'], 'analyse': d['analyse'], 'patientCode': d['patientCode']}
            ],
            if ('${v['note'] ?? ''}'.trim().isNotEmpty) ...{'note': '${v['note']}'.trim(), ...richesDe(v, ['note'])},
            'preparePar': acteur(c).nom,
          }, prefixe: 'BST');
          return null;
        });
  }

  static List<Fiche> lignes(ContexteEcran c) {
    final m = c.magasin;
    final delai = reglageEntierPoste(m, cleStDelaiJours, c.aujourdhui);
    return [
      for (final b in m.collection(colBordereauxSousTraitance).actives)
        {...b, 'etat': stEtat(b), 'retard': stEnRetard(b, jour: iso(c.aujourdhui), delaiJours: delai) ? 'oui' : 'non', 'nbAnalyses': (b['demandeIds'] as List? ?? const []).length}
    ];
  }

  Future<void> _recevoir(BuildContext ctx, ContexteEcran c, Fiche r) => modaleFormulaire(ctx,
      titre: 'Recevoir le résultat',
      sousTitre: '${r['numero']} — ${r['partenaire']}',
      champs: [
        const ChampDef(nom: 'date', libelle: 'Reçu le', type: TypeChamp.date, requis: true),
        const ChampDef(nom: 'reference', libelle: 'Référence du compte rendu du partenaire (PDF à joindre ensuite)', requis: true),
        // ÉCART RELEVÉ PAR LES MANUELS (09/12/2026) : le résultat de chaque demande, tel que rendu par le partenaire ; le visa le recopie dans la saisie des résultats.
        for (final l in (r['lignes'] as List? ?? const []))
          if (l is Map)
            ChampDef(nom: 'res_${l['demandeId']}', libelle: 'Résultat — ${l['reference'] ?? l['demandeId']} — ${l['analyse'] ?? l['analyseCode'] ?? ''}', col: ColChamp.plein),
        const ChampDef(nom: 'observations', libelle: 'Observations', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, col: ColChamp.plein),
      ],
      initial: {'date': iso(c.aujourdhui)},
      libelleOk: 'Enregistrer la réception',
      valider: (v) {
        final m = c.magasin;
        final col = m.collection(colBordereauxSousTraitance);
        final refus = stRefusRecevoir(col.parId(r['id'])!, date: '${v['date'] ?? ''}', reference: '${v['reference'] ?? ''}', jour: iso(c.aujourdhui));
        if (refus != null) return _refus(refus);
        col.mettreAJour(r['id'], {
          'recuLe': v['date'],
          // La date de la pièce (nom normalisé du compte rendu joint chez la mère).
          'date': v['date'],
          'referenceResultat': '${v['reference']}'.trim(),
          'resultats': {
            for (final e in v.entries)
              if (e.key.startsWith('res_') && '${e.value ?? ''}'.trim().isNotEmpty) e.key.substring(4): '${e.value}'.trim()
          },
          if ('${v['observations'] ?? ''}'.trim().isNotEmpty) ...{'observations': '${v['observations']}'.trim(), ...richesDe(v, ['observations'])},
          'recuPar': acteur(c).nom,
        });
        notifierSansNom(c,
            type: 'soustraitance_a_viser',
            poste: 'geste:$gesteLaboSousTraitanceViser',
            singulier: 'résultat sous-traité à viser',
            pluriel: 'résultats sous-traités à viser',
            detail: 'Bordereau ${r['numero']}.',
            reference: '${r['numero']}',
            ecran: 'm5-sous-traitance',
            fiche: r);
        return null;
      });

  Future<void> _rapprocher(BuildContext ctx, ContexteEcran c, Fiche r) => modaleFormulaire(ctx,
      titre: 'Rapprocher la facture du partenaire',
      sousTitre: '${r['numero']} — ${r['partenaire']}',
      champs: const [
        ChampDef(nom: 'reference', libelle: 'Numéro de la facture', requis: true),
        ChampDef(nom: 'montant', libelle: 'Montant facturé (FCFA)', type: TypeChamp.nombre, requis: true),
      ],
      libelleOk: 'Rapprocher',
      valider: (v) {
        final m = c.magasin;
        final col = m.collection(colBordereauxSousTraitance);
        final b = col.parId(r['id'])!;
        final refus = stRefusRapprocher(b, reference: '${v['reference'] ?? ''}', montant: v['montant']);
        if (refus != null) return _refus(refus);
        // ÉCART RELEVÉ PAR LES MANUELS (09/12/2026) : le rapprochement PASSE L'ÉCRITURE (achats, brouillon) sur les comptes réglés par la clinique (VD-37) ; sans eux, refus nommé.
        final jour = iso(c.aujourdhui);
        final params = m.collection(parCollectionParametres).toutes;
        final charge = '${reglageTexteA(params, cleStCompteCharge, jour) ?? ''}'.trim(), fournisseur = '${reglageTexteA(params, cleStCompteFournisseur, jour) ?? ''}'.trim();
        final refusComptes = stRefusComptes(compteCharge: charge, compteFournisseur: fournisseur);
        if (refusComptes != null) return _refus(refusComptes);
        final montant = num.parse('${v['montant']}'.replaceAll(',', '.'));
        final ecritures = m.collection('ecritures');
        final lignes = stEcritureFacture(b,
            reference: '${v['reference']}', montant: montant, jour: jour, numero: dotNumeroSuivant('LST', jour, ecritures.toutes), compteCharge: charge, compteFournisseur: fournisseur);
        final desequilibre = cpaRefusEquilibreAuto(lignes, origine: 'Écriture du rapprochement d’une facture de sous-traitance');
        if (desequilibre != null) return '${desequilibre.code} : ${desequilibre.motif} ${desequilibre.geste}';
        for (final e in lignes) {
          ecritures.inserer(e, prefixe: 'ECR');
        }
        col.mettreAJour(r['id'], {
          'factureReference': '${v['reference']}'.trim(),
          'factureMontant': montant,
          'factureRapprocheeLe': c.aujourdhui.toIso8601String(),
          'factureRapprocheePar': acteur(c).nom,
          'ecritureNumero': lignes.first['numero'],
        });
        return null;
      });

  /// JOINDRE le compte rendu du partenaire (PDF) au bordereau, par le service des pièces commun (rangé chez la mère sous un nom normalisé, journalisé).
  Future<void> _joindre(BuildContext ctx, ContexteEcran c, Fiche r) async {
    final col = c.magasin.collection(colBordereauxSousTraitance);
    final b = col.parId(r['id'])!;
    final refus = stRefusJoindre(b);
    if (refus != null) return direRefus(ctx, refus.code, refus.motif, refus.geste);
    final f = await SelecteursScan.choisir(docFamilleSousTraitance);
    if (f == null || !ctx.mounted) return;
    try {
      if ('${b['date'] ?? ''}'.isEmpty) col.mettreAJour(r['id'], {'date': b['recuLe']}, journaliser: false);
      final d = await ServiceFichiers.de(c.magasin).deposer(famille: docFamilleSousTraitance, ficheId: r['id'], nomOrigine: f.nom, octets: f.octets);
      if (ctx.mounted) ToastsSigh.afficher(ctx, d.remplacement ? 'Compte rendu remplacé.' : 'Compte rendu du partenaire joint.', type: TypeToast.succes, detail: '${d.scan['nomNormalise']}', annuler: d.annuler);
    } catch (e) {
      if (ctx.mounted) annoncerRefus(ctx, e);
    }
  }

  Future<void> _ouvrirPiece(BuildContext ctx, ContexteEcran c, Fiche r) async {
    try {
      await ServiceFichiers.de(c.magasin).ouvrir(famille: docFamilleSousTraitance, fiche: c.magasin.collection(colBordereauxSousTraitance).parId(r['id'])!);
    } catch (e) {
      if (ctx.mounted) annoncerRefus(ctx, e);
    }
  }

  /// VISER : le compte rendu du partenaire doit être joint ; le visa RECOPIE le résultat reçu de chaque demande dans la saisie des résultats (état « saisi ») ; une demande
  /// déjà saisie n'est pas réécrite, et c'est dit.
  void _viser(BuildContext ctx, ContexteEcran c, Fiche r) {
    final m = c.magasin;
    final col = m.collection(colBordereauxSousTraitance);
    final b = col.parId(r['id'])!;
    final refus = stRefusViser(b) ?? stRefusViserSansPiece(b);
    if (refus != null) return direRefus(ctx, refus.code, refus.motif, refus.geste);
    final maintenant = c.aujourdhui.toIso8601String();
    final demandes = m.collection('demandesAnalyses');
    final recopies = stRecopiesAuVisa(b, demandes.toutes, visePar: acteur(c).nom, viseLe: maintenant);
    col.mettreAJour(r['id'], {'viseLe': maintenant, 'visePar': acteur(c).nom});
    var n = 0;
    for (final x in recopies) {
      if (x.patch == null) continue;
      demandes.mettreAJour(x.demandeId, x.patch!);
      n++;
    }
    final ecartees = [for (final x in recopies) if (x.patch == null) '${x.demandeId} : ${x.ecartee}'];
    ToastsSigh.afficher(ctx, 'Résultat visé — ${nombre(n)} résultat(s) recopié(s) dans la saisie des résultats.',
        type: ecartees.isEmpty ? TypeToast.succes : TypeToast.attention, detail: ecartees.isEmpty ? null : 'Non recopié(s) : ${ecartees.join(' ; ')}', duree: const Duration(seconds: 8));
  }

  static List<(String, Object?)> _detail(Fiche r) => [
        ('Préparé le', dateHeureDe(r['dateHeure'])),
        ('Laboratoire partenaire', r['partenaire']),
        ('Analyses', '${(r['demandeIds'] as List? ?? const []).length}'),
        ('Statut', stLibelleStatut(stEtat(r))),
        ('Envoyé le', '${r['envoyeLe'] ?? ''}'.isEmpty ? null : dateHeureDe(r['envoyeLe'])),
        ('Résultat reçu le', '${r['recuLe'] ?? ''}'.isEmpty ? null : _date(r['recuLe'])),
        ('Référence du résultat', r['referenceResultat']),
        ('Visé le', '${r['viseLe'] ?? ''}'.isEmpty ? null : dateHeureDe(r['viseLe'])),
        ('Visé par', r['visePar']),
        ('Facture', '${r['factureReference'] ?? ''}'.isEmpty ? null : '${r['factureReference']} — ${_nb(r['factureMontant'])} FCFA'),
        ('Écriture', r['ecritureNumero']),
        ('Compte rendu du partenaire', stPieceJointe(r) ? 'Joint (${(r['scan'] as Map)['nomNormalise'] ?? ''})' : 'À joindre'),
        ('Note', r['note']),
        ('Observations', r['observations']),
      ];

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final col = m.collection(colBordereauxSousTraitance);
    final viser = gestePeutEcran(c, gesteLaboSousTraitanceViser);
    return ListeFiltreeSigh(
      nom: 'sous-traitance',
      collectionArchivage: col,
      titre: 'Analyses sous-traitées',
      ecoute: Listenable.merge([col, m.collection('demandesAnalyses'), m.collection(parCollectionParametres)]),
      lignes: lignes,
      champDate: 'dateHeure',
      axes: (c) => [
        tbChoix('partenaire', 'Partenaire', 'Tous les partenaires', tbDistincts(col.actives, 'partenaire')),
        tbChoix('etat', 'Statut', 'Tous les statuts', [for (final s in stStatuts) s.code], etiquette: stLibelleStatut),
        tbChoix('retard', 'Retard', 'Tous', const ['oui', 'non'], etiquette: (v) => v == 'oui' ? 'En retard' : 'Dans les délais'),
      ],
      champsAxes: const ['partenaire', 'etat', 'retard'],
      resume: (r) => '${r['numero']} — ${r['partenaire']} — ${stLibelleStatut('${r['etat']}')}',
      kpis: (rows) => [
        KpiSigh(libelle: 'En attente du résultat', valeur: nombre(rows.where((r) => r['etat'] == stEnvoye).length), icone: LucideIcons.hourglass, ton: TonSigh.info),
        KpiSigh(libelle: 'En retard', valeur: nombre(rows.where((r) => r['retard'] == 'oui').length), icone: LucideIcons.triangleAlert, ton: TonSigh.danger),
      ],
      avant: (ctx, _) {
        final n = _envoyables(m).length;
        final delai = reglageEntierPoste(m, cleStDelaiJours, c.aujourdhui);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (n > 0) NoteSigh(key: const Key('st:envoyables'), '${nombre(n)} demande${n > 1 ? 's' : ''} prélevée${n > 1 ? 's' : ''} à envoyer : « Nouveau bordereau ».', ton: TonSigh.info),
          MentionAValider('« En retard » au-delà de ${nombre(delai)} jours ; partenaires : adopté par la Direction, à contresigner par le biologiste.'),
        ]);
      },
      messageVide: 'Aucun bordereau de sous-traitance.',
      triInitial: 'dateHeure',
      colonnes: [
        ColonneTableau(cle: 'dateHeure', libelle: 'Date', texte: (r) => dateHeureDe(r['dateHeure'])),
        ColonneTableau(cle: 'numero', libelle: 'Bordereau'),
        ColonneTableau(cle: 'partenaire', libelle: 'Partenaire'),
        ColonneTableau(cle: 'nbAnalyses', libelle: 'Analyses', droite: true),
        ColonneTableau(
            cle: 'etat',
            libelle: 'Statut',
            texte: (r) => stLibelleStatut('${r['etat']}'),
            rendu: (_, r) => BadgeSigh(stLibelleStatut('${r['etat']}'), ton: r['etat'] == stVise ? TonSigh.succes : (r['etat'] == stRecu ? TonSigh.attention : TonSigh.info))),
        ColonneTableau(cle: 'retard', libelle: 'Retard', texte: (r) => r['retard'] == 'oui' ? 'En retard' : '—'),
        ColonneTableau(cle: 'factureReference', libelle: 'Facture', texte: (r) => '${r['factureReference'] ?? ''}'.isEmpty ? '—' : '${r['factureReference']}'),
      ],
      actionsLigne: (ctx, r) => [
        BoutonIcone(
            key: Key('st:voir:${r['id']}'),
            icone: LucideIcons.eye,
            libelle: 'Voir',
            onPressed: () => afficherTiroir<void>(ctx,
                titre: '${r['numero']}',
                corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  DescListeSigh(_detail(r)),
                  const SizedBox(height: 12),
                  MiniTableauSigh(colonnes: [
                    ColonneMini('Demande', (x) => '${x['reference'] ?? x['demandeId'] ?? ''}'),
                    ColonneMini('Analyse', (x) => '${x['analyse'] ?? x['analyseCode'] ?? ''}'),
                    ColonneMini('Dossier', (x) => '${x['patientCode'] ?? ''}'),
                  ], lignes: [for (final l in (r['lignes'] as List? ?? const [])) if (l is Map) l.cast<String, Object?>()]),
                ]))),
        if (c.droit.editer && r['etat'] == stPrepare)
          BoutonIcone(
              key: Key('st:envoyer:${r['id']}'),
              icone: LucideIcons.send,
              libelle: 'Envoyer',
              onPressed: () {
                final refus = stRefusEnvoyer(col.parId(r['id'])!);
                if (refus != null) return direRefus(ctx, refus.code, refus.motif, refus.geste);
                final annuler = col.mettreAJour(r['id'], {'envoyeLe': c.aujourdhui.toIso8601String(), 'envoyePar': acteur(c).nom});
                ToastsSigh.afficher(ctx, 'Bordereau envoyé.', type: TypeToast.succes, annuler: annuler);
              }),
        if (c.droit.editer && r['etat'] == stEnvoye)
          BoutonIcone(key: Key('st:recevoir:${r['id']}'), icone: LucideIcons.fileDown, libelle: 'Recevoir le résultat', onPressed: () => _recevoir(ctx, c, r)),
        // Le compte rendu du partenaire (PDF) : joint au résultat reçu, ouvert par qui lit le bordereau (écart relevé par les manuels, 09/12/2026).
        if (c.droit.editer && (r['etat'] == stRecu || r['etat'] == stVise))
          BoutonIcone(
              key: Key('st:joindre:${r['id']}'),
              icone: LucideIcons.paperclip,
              libelle: stPieceJointe(r) ? 'Remplacer le compte rendu du partenaire (PDF)' : 'Joindre le compte rendu du partenaire (PDF)',
              onPressed: () => _joindre(ctx, c, r)),
        if (stPieceJointe(r))
          BoutonIcone(key: Key('st:ouvrir-pdf:${r['id']}'), icone: LucideIcons.fileText, libelle: 'Ouvrir le compte rendu du partenaire', onPressed: () => _ouvrirPiece(ctx, c, r)),
        if (viser && r['etat'] == stRecu)
          BoutonIcone(key: Key('st:viser:${r['id']}'), icone: LucideIcons.badgeCheck, libelle: 'Viser (biologiste)', onPressed: () => _viser(ctx, c, r)),
        if (c.droit.editer && (r['etat'] == stRecu || r['etat'] == stVise) && '${r['factureReference'] ?? ''}'.isEmpty)
          BoutonIcone(key: Key('st:facture:${r['id']}'), icone: LucideIcons.receipt, libelle: 'Rapprocher la facture', onPressed: () => _rapprocher(ctx, c, r)),
        if (peutImprimerTableau(c))
          BoutonIcone(
              key: Key('st:imprimer:${r['id']}'),
              icone: LucideIcons.printer,
              libelle: 'Imprimer le bordereau',
              onPressed: () => imprimerFicheSigh(ctx,
                  titre: 'Bordereau d’envoi d’analyses sous-traitées',
                  sousTitre: '${r['numero']} — ${r['partenaire']}',
                  rubriques: _detail(r),
                  riches: {'Note': r['noteRiche'], 'Observations': r['observationsRiche']},
                  suite: [for (final l in (r['lignes'] as List? ?? const [])) if (l is Map) '${l['reference'] ?? l['demandeId']} — ${l['analyse'] ?? l['analyseCode']} — dossier ${l['patientCode'] ?? ''}'],
                  qualite: 'Préparé par',
                  signataire: '${r['preparePar'] ?? ''}')),
        ...boutonArchiverSigh(ctx, c, col, r, cle: 'st'),
      ],
    );
  }
}
