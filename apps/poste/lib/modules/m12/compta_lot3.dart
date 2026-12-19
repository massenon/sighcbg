import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../impression/apercu.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import '../m2/cr_commun.dart' show dateHeureDe;
import '../m2/cs_modale.dart' show modaleFormulaire;
import '../pil/filtres_tableau_bord.dart';
import '../pil/liste_filtree.dart';

/// COMPTA : « Rapprochement MECeF ↔ comptabilité » (MECeF), « Comptes de tiers & lettrage » (Comptabilité courante), « Clôture mensuelle » et « Export comptable »
/// (États & clôtures) — lot 2 des écrans, Direction, 08/12/2026 (RD-L2-05 à 08). Règles : `compta_lot3.dart` du domaine. Les pièces et les écritures sont LUES : aucune
/// écriture n'est passée ici (le lettrage, la justification d'un écart, la fiche d'un mois et l'historique des exports seulement).

const String colJustificationsMecef = 'justificationsMecef';
const String colCloturesMensuelles = 'cloturesMensuelles';
const String colExportsComptables = 'exportsComptables';

String _refus(RefusHosMat r) => '${r.code} : ${r.motif} ${r.geste}';
String _moisFr(String mois) {
  final d = DateTime.tryParse('$mois-01');
  return d == null ? mois : moisAnnee(d);
}

List<String> _piecesCompagnies(Magasin m) => [for (final x in m.collection('facturesMere').actives) '${x['id']}'];

// Les comptes d'AIB lus : ceux de TOUTES les versions des paramètres de l'AIB, la graine et le compte décidé (449200, VC-15) — aucune écriture émise n'est réécrite.
RapprochementMecefCompta _rmc(Magasin m, String mois) => rmcDuMois(mois,
    factures: m.collection('factures').toutes,
    avoirs: m.collection('avoirs').toutes,
    ecritures: m.collection('ecritures').toutes,
    piecesCompagnies: _piecesCompagnies(m),
    comptesAib: rmcComptesAibDe(m.collection(cpaCollection).toutes));

// =============================================================================================================================================
// 1. RAPPROCHEMENT MECeF ↔ COMPTABILITÉ
// =============================================================================================================================================

class EcranRapprochementMecefCompta extends StatelessWidget with EcranMaquette {
  const EcranRapprochementMecefCompta({super.key});
  @override
  String get titre => 'Rapprochement MECeF ↔ comptabilité';
  @override
  String get description => 'Mois par mois : factures normalisées − avoirs − reste à encaisser − pertes = encaissements comptabilisés ; l’écart se justifie.';
  @override
  String get regle =>
      'Comptabilité à l’encaissement : la facture entière est normalisée, la part non encaissée n’entre pas en comptabilité. Un écart se justifie (texte daté), il ne se compense jamais. Les pièces sont en lecture seule.';

  static List<Fiche> lignes(ContexteEcran c) {
    final m = c.magasin;
    final just = m.collection(colJustificationsMecef).toutes;
    return [
      for (final mois in rmcMois(factures: m.collection('factures').toutes, ecritures: m.collection('ecritures').toutes))
        () {
          final r = _rmc(m, mois);
          final j = rmcJustification(mois, just);
          return <String, Object?>{
            'id': mois,
            'mois': mois,
            'date': '$mois-01',
            'fv': r.totalFacturesNormalisees,
            'fa': r.totalAvoirsNormalises,
            'reste': r.resteAEncaisser,
            'pertes': r.pertesConstatees,
            'attendu': r.encaissementsAttendus,
            'comptabilise': r.encaissementsComptabilises,
            'horsVentes': r.encaissementsHorsVentes,
            'ecart': r.ecart,
            'type': rmcTypeEcart(r),
            'justifie': j == null ? 'non' : 'oui',
            'justification': j?['texte'],
            'justifiePar': j?['par'],
            'nbFactures': r.facturesNormalisees,
          };
        }()
    ];
  }

  static List<(String, Object?)> _detail(Fiche r) => [
        ('Mois', _moisFr('${r['mois']}')),
        ('Factures normalisées (${r['nbFactures']})', money(r['fv'] as num)),
        ('Avoirs normalisés', money(r['fa'] as num)),
        ('Reste à encaisser', money(r['reste'] as num)),
        ('Pertes constatées sur créances', money(r['pertes'] as num)),
        ('Encaissements attendus', money(r['attendu'] as num)),
        ('Encaissements comptabilisés', money(r['comptabilise'] as num)),
        ('Écart', money(r['ecart'] as num)),
        ('Type d’écart', rmcLibelleType('${r['type']}')),
        ('Trésorerie hors ventes (à expliquer)', (r['horsVentes'] as num) == 0 ? null : money(r['horsVentes'] as num)),
        ('Justification', r['justification']),
        ('Justifié par', r['justifiePar']),
      ];

  Future<void> _justifier(BuildContext ctx, ContexteEcran c, Fiche r) => modaleFormulaire(ctx,
      titre: 'Justifier l’écart',
      sousTitre: '${_moisFr('${r['mois']}')} — écart ${money(r['ecart'] as num)}',
      champs: const [ChampDef(nom: 'texte', libelle: 'Cause de l’écart et pièce qui la prouve', type: TypeChamp.textarea, lignes: 3, requis: true, col: ColChamp.plein)],
      libelleOk: 'Enregistrer la justification',
      valider: (v) {
        final m = c.magasin;
        final refus = rmcRefusJustifier(_rmc(m, '${r['mois']}'), '${v['texte'] ?? ''}');
        if (refus != null) return _refus(refus);
        m.collection(colJustificationsMecef).inserer({
          'mois': r['mois'],
          'texte': '${v['texte']}'.trim(),
          'ecart': r['ecart'],
          'le': c.aujourdhui.toIso8601String(),
          'par': acteur(c).nom,
        }, prefixe: 'JRM');
        return null;
      });

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    return ListeFiltreeSigh(
      nom: 'rapprochement-mecef',
      titre: 'Rapprochement MECeF ↔ comptabilité',
      ecoute: Listenable.merge([m.collection('factures'), m.collection('avoirs'), m.collection('ecritures'), m.collection(colJustificationsMecef)]),
      lignes: lignes,
      champDate: 'date',
      axes: (c) => [
        tbChoix('mois', 'Mois', 'Tous les mois', rmcMois(factures: m.collection('factures').toutes, ecritures: m.collection('ecritures').toutes), etiquette: _moisFr),
        tbChoix('type', 'Type d’écart', 'Tous', [for (final t in rmcTypesEcart) t.code], etiquette: rmcLibelleType),
      ],
      champsAxes: const ['mois', 'type'],
      resume: (r) => '${_moisFr('${r['mois']}')} — écart ${money(r['ecart'] as num)} — ${rmcLibelleType('${r['type']}')}',
      kpis: (rows) {
        final dernier = rows.isEmpty ? null : (rows.toList()..sort((a, b) => '${b['mois']}'.compareTo('${a['mois']}'))).first;
        return [
          KpiSigh(
              libelle: dernier == null ? 'Écart du mois' : 'Écart — ${_moisFr('${dernier['mois']}')}',
              valeur: dernier == null ? '—' : money(dernier['ecart'] as num),
              icone: LucideIcons.gitCompare,
              ton: dernier == null || dernier['type'] == rmcConcorde ? TonSigh.succes : TonSigh.danger,
              indice: dernier == null ? 'aucune pièce' : (dernier['justifie'] == 'oui' ? 'justifié' : null)),
          // Indicateurs du 11/12/2026 (`kpi_ecrans.dart` du domaine), sur le DERNIER mois retenu par les filtres (comme la carte d'écart) ; les écarts justifiés, sur tous
          // les mois retenus qui portent un écart ; « — » sans pièce ou sans écart.
          KpiSigh(
              libelle: 'Factures normalisées',
              valeur: kpiTexteNombre(kpiSomme(rows, champMontant: 'nbFactures', champ: 'mois', valeurs: dernier == null ? const [] : ['${dernier['mois']}'])?.toInt()),
              icone: LucideIcons.receipt,
              ton: TonSigh.navy,
              indice: dernier == null ? null : _moisFr('${dernier['mois']}')),
          KpiSigh(
              libelle: 'Encaissements comptabilisés',
              valeur: kpiTexteMontant(kpiSomme(rows, champMontant: 'comptabilise', champ: 'mois', valeurs: dernier == null ? const [] : ['${dernier['mois']}'])),
              icone: LucideIcons.banknote,
              ton: TonSigh.info,
              indice: dernier == null ? null : _moisFr('${dernier['mois']}')),
          KpiSigh(
              libelle: 'Écarts justifiés',
              valeur: kpiTexteNombre(kpiNombre([for (final r in rows) if (r['type'] != rmcConcorde) r], champ: 'justifie', valeurs: const ['oui'])),
              icone: LucideIcons.penLine,
              ton: TonSigh.attention,
              indice: 'mois retenus portant un écart'),
        ];
      },
      // Le bandeau « Définition du rapprochement : adoptée le 08/12/2026, à contresigner… » n'est plus affiché (demande du 11/12/2026) ; la mention reste aux paramètres.
      messageVide: 'Aucune pièce normalisée ni écriture.',
      triInitial: 'mois',
      colonnes: [
        ColonneTableau(cle: 'mois', libelle: 'Mois', texte: (r) => _moisFr('${r['mois']}')),
        ColonneTableau(cle: 'fv', libelle: 'Normalisé', droite: true, texte: (r) => money(r['fv'] as num)),
        ColonneTableau(cle: 'reste', libelle: 'Reste à encaisser', droite: true, texte: (r) => money(r['reste'] as num)),
        ColonneTableau(cle: 'attendu', libelle: 'Attendu', droite: true, texte: (r) => money(r['attendu'] as num)),
        ColonneTableau(cle: 'comptabilise', libelle: 'Comptabilisé', droite: true, texte: (r) => money(r['comptabilise'] as num)),
        ColonneTableau(cle: 'ecart', libelle: 'Écart', droite: true, texte: (r) => money(r['ecart'] as num)),
        ColonneTableau(
            cle: 'type',
            libelle: 'Type',
            texte: (r) => rmcLibelleType('${r['type']}'),
            rendu: (_, r) => BadgeSigh('${rmcLibelleType('${r['type']}')}${r['type'] != rmcConcorde && r['justifie'] == 'oui' ? ' (justifié)' : ''}',
                ton: r['type'] == rmcConcorde ? TonSigh.succes : (r['justifie'] == 'oui' ? TonSigh.attention : TonSigh.danger))),
      ],
      actionsLigne: (ctx, r) => [
        BoutonIcone(
            key: Key('rmc:detail:${r['id']}'),
            icone: LucideIcons.eye,
            libelle: 'Détail de l’écart',
            onPressed: () => afficherTiroir<void>(ctx, titre: 'Rapprochement — ${_moisFr('${r['mois']}')}', corps: DescListeSigh(_detail(r)))),
        if (c.droit.editer && r['type'] != rmcConcorde)
          BoutonIcone(key: Key('rmc:justifier:${r['id']}'), icone: LucideIcons.penLine, libelle: 'Justifier', onPressed: () => _justifier(ctx, c, r)),
        if (peutImprimerTableau(c))
          BoutonIcone(
              key: Key('rmc:imprimer:${r['id']}'),
              icone: LucideIcons.printer,
              libelle: 'Imprimer l’état du mois',
              onPressed: () => imprimerFicheSigh(ctx, titre: 'État de rapprochement MECeF ↔ comptabilité', sousTitre: _moisFr('${r['mois']}'), rubriques: _detail(r), qualite: 'Établi par')),
      ],
    );
  }
}

// =============================================================================================================================================
// 2. COMPTES DE TIERS & LETTRAGE
// =============================================================================================================================================

class EcranComptesTiers extends StatelessWidget with EcranMaquette {
  const EcranComptesTiers({super.key});
  @override
  String get titre => 'Comptes de tiers & lettrage';
  @override
  String get description => 'Les lignes des comptes de tiers (patients, compagnies, litiges, cautions, fournisseurs, personnel) : soldes, lettrage, échéances.';
  @override
  String get regle =>
      'Le lettrage rapproche des lignes d’un même compte de tiers dont le total s’annule ; le dé-lettrage exige un motif. Lettrer est un geste réservé. L’échéance d’une ligne sans échéance est sa date plus un délai réglé (proposition à valider par le comptable).';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [if (gestePeutEcran(c, gesteComptaLettrer)) BoutonSigh(key: const Key('ct:lettrer'), libelle: 'Lettrer', icone: LucideIcons.link, onPressed: () => lettrer(context, c))];
  }

  static List<Fiche> lignes(ContexteEcran c) =>
      ctLignes(c.magasin.collection('ecritures').toutes, jour: iso(c.aujourdhui), delaiJours: reglageEntierPoste(c.magasin, cleCtEcheanceJours, c.aujourdhui));

  /// LETTRER : choisir le compte, puis ses lignes non lettrées (le total doit s'annuler, règle `cpcLettrer`).
  static Future<void> lettrer(BuildContext ctx, ContexteEcran c, {String? compte}) {
    final rows = lignes(c);
    final comptes = {for (final r in rows) if (r['lettre'] != 'oui') '${r['compte']}'}.toList()..sort();
    if (compte == null) {
      return modaleFormulaire(ctx,
          titre: 'Lettrer — choisir le compte',
          champs: [
            ChampDef(nom: 'compte', libelle: 'Compte de tiers', type: TypeChamp.select, requis: true, sansPreselection: true, col: ColChamp.plein, options: [
              for (final x in comptes) OptionChamp(x, '$x — ${rows.firstWhere((r) => '${r['compte']}' == x)['compteLibelle'] ?? ''}')
            ]),
          ],
          libelleOk: 'Choisir les lignes',
          valider: (v) {
            scheduleMicrotask(() {
              if (ctx.mounted) lettrer(ctx, c, compte: '${v['compte']}');
            });
            return null;
          });
    }
    final candidates = [for (final r in rows) if ('${r['compte']}' == compte && r['lettre'] != 'oui') r];
    return modaleFormulaire(ctx,
        titre: 'Lettrer le compte $compte',
        sousTitre: 'Au moins deux lignes dont le total s’annule.',
        champs: [
          ChampDef(nom: 'ids', libelle: 'Lignes à lettrer', type: TypeChamp.multiselect, requis: true, col: ColChamp.plein, options: [
            for (final r in candidates) OptionChamp('${r['id']}', '${dateFR(DateTime.tryParse('${r['date']}') ?? DateTime(1970))} — ${r['numero'] ?? ''} — ${r['libelle'] ?? ''} — ${money(r['net'] as num)}')
          ]),
        ],
        libelleOk: 'Lettrer',
        valider: (v) {
          final col = c.magasin.collection('ecritures');
          final ids = [for (final x in (v['ids'] as List? ?? const [])) '$x'];
          final r = cpcLettrer(col.toutes, compte, ids);
          if (!r.ok) return 'LETTRAGE_REFUSE : ${r.motif} Choisir des lignes du même compte dont le total s’annule.';
          for (final id in r.ids) {
            col.mettreAJour(id, {'lettrage': r.code, 'lettreLe': c.aujourdhui.toIso8601String(), 'lettrePar': acteur(c).nom});
          }
          return null;
        });
  }

  Future<void> _delettrer(BuildContext ctx, ContexteEcran c, Fiche r) async {
    final motif = await confirmerAvecMotif(ctx,
        titre: 'Dé-lettrer « ${r['lettrage']} » (compte ${r['compte']}) ?', message: 'Toutes les lignes qui portent ce code redeviennent non lettrées.', libelleOk: 'Dé-lettrer');
    if (motif == null || !ctx.mounted) return;
    final col = c.magasin.collection('ecritures');
    final x = cpcDelettrer(col.toutes, '${r['compte']}', '${r['lettrage']}', motif);
    if (!x.ok) {
      direRefus(ctx, 'DELETTRAGE_REFUSE', '${x.motif}', 'Écrire le motif du dé-lettrage.');
      return;
    }
    final annulations = [
      for (final id in x.ids) col.mettreAJour(id, {'lettrage': null, 'lettreLe': null, 'lettrePar': null, 'delettreMotif': motif})
    ];
    ToastsSigh.afficher(ctx, 'Dé-lettrage fait sur ${annulations.length} ligne(s).', type: TypeToast.succes, annuler: () {
      for (final a in annulations) {
        a();
      }
    });
  }

  /// Les lignes d'un compte, avec leur solde progressif.
  static List<Fiche> _releve(List<Fiche> rows, String compte) {
    final l = [for (final r in rows) if ('${r['compte']}' == compte) r]..sort((a, b) => '${a['date']}'.compareTo('${b['date']}'));
    var s = 0.0;
    return [
      for (final r in l) {...r, 'solde': s += (r['net'] as num).toDouble()}
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final lettrerOk = gestePeutEcran(c, gesteComptaLettrer);
    return ListeFiltreeSigh(
      nom: 'comptes-tiers',
      titre: 'Comptes de tiers & lettrage',
      ecoute: Listenable.merge([m.collection('ecritures'), m.collection(parCollectionParametres)]),
      lignes: lignes,
      champDate: 'date',
      axes: (c) {
        final rows = lignes(c);
        return [
          tbChoix('typeTiers', 'Type de tiers', 'Tous les types', [for (final t in ctTypesTiers) t.code], etiquette: ctLibelleType),
          tbChoix('tiers', 'Tiers', 'Tous les tiers', tbDistincts(rows, 'tiers')),
          tbChoix('lettre', 'Lettrage', 'Lettrées et non lettrées', const ['oui', 'non'], etiquette: (v) => v == 'oui' ? 'Lettrées' : 'Non lettrées'),
          tbChoix('echu', 'Échéance', 'Toutes', const ['oui', 'non'], etiquette: (v) => v == 'oui' ? 'Échues' : 'Non échues'),
        ];
      },
      champsAxes: const ['typeTiers', 'tiers', 'lettre', 'echu'],
      resume: (r) => '${r['compte']} — ${r['tiers']} — ${r['numero'] ?? ''} — ${money(r['net'] as num)}',
      kpis: (rows) {
        final s = ctSoldes(rows);
        return [
          KpiSigh(libelle: 'Solde', valeur: money(s.solde), icone: LucideIcons.scale, ton: TonSigh.navy, indice: 'débit − crédit'),
          KpiSigh(libelle: 'Non lettré', valeur: money(s.nonLettre), icone: LucideIcons.link, ton: TonSigh.info),
          KpiSigh(libelle: 'Échu', valeur: money(s.echu), icone: LucideIcons.clock, ton: TonSigh.danger),
          // Indicateur du 11/12/2026 (`kpi_ecrans.dart` du domaine) : le NOMBRE de lignes non lettrées retenues par les filtres ; « — » sans ligne.
          KpiSigh(libelle: 'Lignes non lettrées', valeur: kpiTexteNombre(kpiNombre(rows, champ: 'lettre', valeurs: const ['non'])), icone: LucideIcons.listChecks, ton: TonSigh.attention),
        ];
      },
      avant: (ctx, _) =>
          MentionAValider('Échéance par défaut : ${nombre(reglageEntierPoste(m, cleCtEcheanceJours, c.aujourdhui))} jours après la date de la ligne, adopté par la Direction, à contresigner par le comptable.'),
      messageVide: 'Aucune ligne de compte de tiers.',
      triInitial: 'date',
      colonnes: [
        ColonneTableau(cle: 'date', libelle: 'Date', texte: (r) => dateFR(DateTime.tryParse('${r['date']}') ?? DateTime(1970))),
        const ColonneTableau(cle: 'compte', libelle: 'Compte'),
        ColonneTableau(cle: 'typeTiers', libelle: 'Type', texte: (r) => ctLibelleType('${r['typeTiers']}')),
        const ColonneTableau(cle: 'tiers', libelle: 'Tiers'),
        ColonneTableau(cle: 'numero', libelle: 'Pièce', texte: (r) => '${r['numero'] ?? ''}'),
        ColonneTableau(cle: 'net', libelle: 'Montant', droite: true, texte: (r) => money(r['net'] as num)),
        ColonneTableau(cle: 'echeanceCalc', libelle: 'Échéance', texte: (r) => '${r['echeanceCalc']}'.isEmpty ? '—' : dateFR(DateTime.parse('${r['echeanceCalc']}'))),
        ColonneTableau(
            cle: 'lettrage',
            libelle: 'Lettrage',
            texte: (r) => '${r['lettrage'] ?? ''}',
            rendu: (_, r) => '${r['lettrage'] ?? ''}'.isEmpty
                ? (r['echu'] == 'oui' ? const BadgeSigh('Échue', ton: TonSigh.danger) : const SizedBox.shrink())
                : BadgeSigh('${r['lettrage']}', ton: TonSigh.succes, icone: LucideIcons.link)),
      ],
      actionsLigne: (ctx, r) => [
        BoutonIcone(
            key: Key('ct:compte:${r['id']}'),
            icone: LucideIcons.bookOpen,
            libelle: 'Voir le compte',
            onPressed: () => afficherTiroir<void>(ctx,
                titre: 'Compte ${r['compte']}',
                sousTitre: '${r['compteLibelle'] ?? ''}',
                corps: MiniTableauSigh(colonnes: [
                  ColonneMini('Date', (x) => dateFR(DateTime.tryParse('${x['date']}') ?? DateTime(1970))),
                  ColonneMini('Pièce', (x) => '${x['numero'] ?? ''}'),
                  ColonneMini('Montant', (x) => money(x['net'] as num), droite: true),
                  ColonneMini('Lettrage', (x) => '${x['lettrage'] ?? ''}'),
                  ColonneMini('Solde', (x) => money(x['solde'] as num), droite: true),
                ], lignes: _releve(lignes(c), '${r['compte']}')))),
        if (lettrerOk && '${r['lettrage'] ?? ''}'.isEmpty)
          BoutonIcone(key: Key('ct:lettrer:${r['id']}'), icone: LucideIcons.link, libelle: 'Lettrer ce compte', onPressed: () => lettrer(ctx, c, compte: '${r['compte']}')),
        if (lettrerOk && '${r['lettrage'] ?? ''}'.isNotEmpty)
          BoutonIcone(key: Key('ct:delettrer:${r['id']}'), icone: LucideIcons.unlink, libelle: 'Dé-lettrer', onPressed: () => _delettrer(ctx, c, r)),
        if (peutImprimerTableau(c))
          BoutonIcone(
              key: Key('ct:imprimer:${r['id']}'),
              icone: LucideIcons.printer,
              libelle: 'Imprimer le relevé du compte',
              onPressed: () => imprimerEtatSigh(ctx, titre: 'Relevé du compte ${r['compte']}', sousTitre: '${r['compteLibelle'] ?? ''}', colonnes: [
                    ColonneEtat(libelle: 'Date', valeur: (x) => dateFR(DateTime.tryParse('${x['date']}') ?? DateTime(1970))),
                    ColonneEtat(libelle: 'Pièce', valeur: (x) => x['numero']),
                    ColonneEtat(libelle: 'Libellé', valeur: (x) => x['libelle']),
                    ColonneEtat(libelle: 'Montant', valeur: (x) => money(x['net'] as num), droite: true),
                    ColonneEtat(libelle: 'Lettrage', valeur: (x) => x['lettrage']),
                    ColonneEtat(libelle: 'Solde', valeur: (x) => money(x['solde'] as num), droite: true),
                  ], lignes: _releve(lignes(c), '${r['compte']}'))),
      ],
    );
  }
}

// =============================================================================================================================================
// 3. CLÔTURE MENSUELLE
// =============================================================================================================================================

class EcranClotureMensuelle extends StatelessWidget with EcranMaquette {
  const EcranClotureMensuelle({super.key});
  @override
  String get titre => 'Clôture mensuelle';
  @override
  String get description => 'Les contrôles du mois (pièces équilibrées, aucun brouillon, rapprochement MECeF), la clôture et la réouverture motivée.';
  @override
  String get regle =>
      'Un mois clos ferme la saisie de ses écritures (le lettrage reste ouvert) ; la clôture est refusée tant qu’un contrôle est en échec. Clôturer et rouvrir sont des gestes réservés ; rouvrir porte son motif. Rien ne se supprime : l’historique du mois reste.';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [
      if (c.droit.editer)
        BoutonSigh(
            key: const Key('clm:controles'), libelle: 'Lancer les contrôles', icone: LucideIcons.listChecks, variante: VarianteBouton.secondaire, onPressed: () => controler(context, c)),
      if (gestePeutEcran(c, gesteComptaMoisCloturer))
        BoutonSigh(key: const Key('clm:cloturer'), libelle: 'Clôturer le mois', icone: LucideIcons.lock, onPressed: () => cloturer(context, c)),
    ];
  }

  static List<({String code, String libelle, bool ok, String detail})> _controles(Magasin m, String mois) =>
      cmControles(mois, ecritures: m.collection('ecritures').toutes, rapprochement: _rmc(m, mois), justification: rmcJustification(mois, m.collection(colJustificationsMecef).toutes));

  /// L3 (Direction, 09/12/2026, VD-19) : les ALERTES des plages d'écritures par poste (trous, poste non synchronisé : dernier battement `postesClinique` reçu). Elles
  /// nomment le poste et ne bloquent pas la clôture. Les plages d'écritures attribuées par la mère (RD-N19) ne sont pas encore écrites : les trous se rattachent au poste
  /// que portent les écritures voisines, sinon « poste non identifié ».
  static List<AlerteClotureMois> _alertes(Magasin m, String mois) => cmAlertesPlagesPostes(mois,
      ecritures: m.collection('ecritures').toutes, postes: [for (final p in m.collection('postesClinique').toutes) {'id': p['id'], 'vuLe': p['vuLe'], 'statut': p['statut']}]);

  static List<Map<String, Object?>> _alertesJson(List<AlerteClotureMois> a) => [for (final x in a) {'code': x.code, 'poste': x.poste, 'detail': x.detail}];

  static List<String> _mois(ContexteEcran c) {
    final m = c.magasin;
    return {
      ...rmcMois(factures: m.collection('factures').toutes, ecritures: m.collection('ecritures').toutes),
      for (final f in m.collection(colCloturesMensuelles).actives) '${f['mois']}',
    }.toList()
      ..sort((a, b) => b.compareTo(a));
  }

  static List<Fiche> lignes(ContexteEcran c) {
    final m = c.magasin;
    final clotures = m.collection(colCloturesMensuelles).toutes;
    return [
      for (final mois in _mois(c))
        () {
          final ctl = _controles(m, mois);
          final f = cmFiche(mois, clotures);
          final echecs = ctl.where((x) => !x.ok).length;
          return <String, Object?>{
            'id': mois,
            'mois': mois,
            'date': '$mois-01',
            'etat': cmEtat(mois, clotures),
            'echecs': echecs,
            'enEchec': echecs > 0 ? 'oui' : 'non',
            'controles': [for (final x in ctl) {'libelle': x.libelle, 'ok': x.ok, 'detail': x.detail}],
            'alertes': _alertesJson(_alertes(m, mois)),
            'clotureLe': f?['clotureLe'],
            'cloturePar': f?['cloturePar'],
            'historique': f?['historique'],
            'ficheId': f?['id'],
            // Les écritures du mois encore en BROUILLON (indicateur « Brouillons en attente », 11/12/2026).
            'brouillons': kpiNombre(m.collection('ecritures').toutes,
                    champDate: 'date', periode: kpiMois(DateTime.parse('$mois-01')), champ: 'statut', valeurs: const ['brouillon']) ??
                0,
          };
        }()
    ];
  }

  static List<OptionChamp> _optionsMois(ContexteEcran c, {bool sansClos = false}) => [
        for (final mois in _mois(c))
          if (!sansClos || cmEtat(mois, c.magasin.collection(colCloturesMensuelles).toutes) != cmClos) OptionChamp(mois, _moisFr(mois))
      ];

  /// Écrit (ou complète) la fiche du mois ; rend l'annulation.
  static VoidCallback _poser(ContexteEcran c, String mois, Map<String, Object?> patch, {Map<String, Object?>? evenement}) {
    final col = c.magasin.collection(colCloturesMensuelles);
    final f = cmFiche(mois, col.toutes);
    final hist = [
      for (final h in (f?['historique'] as List? ?? const [])) if (h is Map) h,
      if (evenement != null) {...evenement, 'le': c.aujourdhui.toIso8601String(), 'par': acteur(c).nom},
    ];
    if (f == null) return col.inserer({'mois': mois, 'etat': cmOuvert, ...patch, 'historique': hist}, prefixe: 'CLM').annuler;
    return col.mettreAJour(f['id'], {...patch, 'historique': hist});
  }

  /// « Lancer les contrôles » : le résultat est GARDÉ sur la fiche du mois (date, agent, résultats).
  static Future<void> controler(BuildContext ctx, ContexteEcran c) => modaleFormulaire(ctx,
      titre: 'Lancer les contrôles',
      champs: [ChampDef(nom: 'mois', libelle: 'Mois', type: TypeChamp.select, requis: true, sansPreselection: true, options: _optionsMois(c))],
      libelleOk: 'Contrôler',
      valider: (v) {
        final mois = '${v['mois']}';
        final ctl = _controles(c.magasin, mois);
        final alertes = _alertes(c.magasin, mois);
        _poser(c, mois, {
          'controleLe': c.aujourdhui.toIso8601String(),
          'controlePar': acteur(c).nom,
          'controles': [for (final x in ctl) {'code': x.code, 'libelle': x.libelle, 'ok': x.ok, 'detail': x.detail}],
          'alertes': _alertesJson(alertes),
        });
        final ko = ctl.where((x) => !x.ok).length;
        scheduleMicrotask(() {
          if (ctx.mounted) {
            ToastsSigh.afficher(ctx, ko == 0 ? 'Contrôles passés : le mois peut être clos.' : '$ko contrôle(s) en échec.',
                type: ko == 0 && alertes.isEmpty ? TypeToast.succes : TypeToast.attention,
                detail: alertes.isEmpty ? null : '${alertes.length} alerte(s) des plages d’écritures par poste (sans blocage) : ${alertes.map((a) => a.detail).take(3).join(' ')}');
          }
        });
        return null;
      });

  static Future<void> cloturer(BuildContext ctx, ContexteEcran c) => modaleFormulaire(ctx,
      titre: 'Clôturer le mois',
      sousTitre: 'Les écritures du mois ne se saisiront plus ; le lettrage reste ouvert.',
      champs: [ChampDef(nom: 'mois', libelle: 'Mois', type: TypeChamp.select, requis: true, sansPreselection: true, options: _optionsMois(c, sansClos: true))],
      libelleOk: 'Clôturer',
      valider: (v) {
        final m = c.magasin;
        final mois = '${v['mois']}';
        final ctl = _controles(m, mois);
        final refus = cmRefusCloturer(mois, jour: iso(c.aujourdhui), clotures: m.collection(colCloturesMensuelles).toutes, controles: ctl);
        if (refus != null) return _refus(refus);
        _poser(c, mois, {
          'etat': cmClos,
          'clotureLe': c.aujourdhui.toIso8601String(),
          'cloturePar': acteur(c).nom,
          'controles': [for (final x in ctl) {'code': x.code, 'libelle': x.libelle, 'ok': x.ok, 'detail': x.detail}],
          // L3 : les alertes des plages d'écritures par poste sont GARDÉES avec la clôture (elles ne l'ont pas empêchée).
          'alertes': _alertesJson(_alertes(m, mois)),
        }, evenement: {'geste': 'cloture'});
        return null;
      });

  Future<void> _rouvrir(BuildContext ctx, ContexteEcran c, Fiche r) async {
    final motif = await confirmerAvecMotif(ctx,
        titre: 'Rouvrir ${_moisFr('${r['mois']}')} ?', message: 'La saisie des écritures du mois redevient possible. Le motif est gardé dans l’historique du mois.', libelleOk: 'Rouvrir', dangereux: true);
    if (motif == null || !ctx.mounted) return;
    final refus = cmRefusRouvrir('${r['mois']}', clotures: c.magasin.collection(colCloturesMensuelles).toutes, motif: motif);
    if (refus != null) {
      direRefus(ctx, refus.code, refus.motif, refus.geste);
      return;
    }
    final annuler = _poser(c, '${r['mois']}', {'etat': cmRouvert, 'rouvertLe': c.aujourdhui.toIso8601String(), 'rouvertPar': acteur(c).nom, 'motifReouverture': motif},
        evenement: {'geste': 'reouverture', 'motif': motif});
    ToastsSigh.afficher(ctx, 'Mois rouvert.', type: TypeToast.succes, annuler: annuler);
  }

  static List<(String, Object?)> _detail(Fiche r) => [
        ('Mois', _moisFr('${r['mois']}')),
        ('Statut', cmLibelleStatut('${r['etat']}')),
        for (final x in (r['controles'] as List? ?? const [])) if (x is Map) ('${x['libelle']}', '${x['ok'] == true ? 'Passé' : 'En échec'} — ${x['detail']}'),
        // L3 (09/12/2026) : ALERTES seulement (plages d'écritures par poste), le poste en cause nommé ; elles n'empêchent pas la clôture.
        for (final x in (r['alertes'] as List? ?? const [])) if (x is Map) ('Alerte — ${x['poste']}', '${x['detail']}'),
        ('Clôturé le', '${r['clotureLe'] ?? ''}'.isEmpty ? null : dateHeureDe(r['clotureLe'])),
        ('Clôturé par', r['cloturePar']),
        // Relecture des manuels (09/12/2026) : l'HISTORIQUE DES RÉOUVERTURES (motif, qui, quand), lu de l'historique du mois, jamais réécrit.
        for (final h in reouvertures(r)) ('Rouvert le ${dateHeureDe(h['le'])}', '${h['par'] ?? ''} — ${h['motif'] ?? ''}'),
      ];

  /// Les RÉOUVERTURES d'un mois (historique de sa fiche), de la plus ancienne à la plus récente.
  static List<Map> reouvertures(Fiche r) => [
        for (final h in (r['historique'] as List? ?? const [])) if (h is Map && h['geste'] == 'reouverture') h
      ]..sort((a, b) => '${a['le']}'.compareTo('${b['le']}'));

  /// Imprime l'historique des réouvertures d'un mois (motif, qui, quand).
  static Future<void> imprimerReouvertures(BuildContext ctx, Fiche r) => imprimerEtatSigh(ctx,
      titre: 'Historique des réouvertures',
      sousTitre: _moisFr('${r['mois']}'),
      colonnes: [
        ColonneEtat(libelle: 'Rouvert le', valeur: (x) => dateHeureDe(x['le'])),
        ColonneEtat(libelle: 'Par', valeur: (x) => x['par']),
        ColonneEtat(libelle: 'Motif', valeur: (x) => x['motif']),
      ],
      lignes: [for (final h in reouvertures(r)) h.cast<String, Object?>()]);

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final rouvrir = gestePeutEcran(c, gesteComptaMoisRouvrir);
    return ListeFiltreeSigh(
      nom: 'cloture-mensuelle',
      titre: 'Clôture mensuelle',
      ecoute: Listenable.merge([m.collection('ecritures'), m.collection('factures'), m.collection(colCloturesMensuelles), m.collection(colJustificationsMecef)]),
      lignes: lignes,
      champDate: 'date',
      axes: (c) => [
        tbChoix('mois', 'Mois', 'Tous les mois', _mois(c), etiquette: _moisFr),
        tbChoix('etat', 'Statut', 'Tous les statuts', [for (final s in cmStatuts) s.code], etiquette: cmLibelleStatut),
        tbChoix('enEchec', 'Contrôles', 'Tous', const ['oui', 'non'], etiquette: (v) => v == 'oui' ? 'En échec' : 'Passés'),
      ],
      champsAxes: const ['mois', 'etat', 'enEchec'],
      resume: (r) => '${_moisFr('${r['mois']}')} — ${cmLibelleStatut('${r['etat']}')} — ${r['echecs']} contrôle(s) en échec',
      kpis: (rows) => [
        KpiSigh(
            libelle: 'Contrôles en échec',
            valeur: nombre(rows.where((r) => r['etat'] != cmClos).fold<int>(0, (a, r) => a + (r['echecs'] as int))),
            icone: LucideIcons.triangleAlert,
            ton: TonSigh.danger,
            indice: 'mois non clos'),
        // Indicateurs du 11/12/2026 (`kpi_ecrans.dart` du domaine) : ils suivent les filtres ; « — » sans mois.
        KpiSigh(libelle: 'Mois clos', valeur: kpiTexteNombre(kpiNombre(rows, champ: 'etat', valeurs: const [cmClos])), icone: LucideIcons.lock, ton: TonSigh.succes),
        KpiSigh(
            libelle: 'Dernier mois clos',
            valeur: () {
              final d = kpiDernier(rows, champ: 'mois', champFiltre: 'etat', valeurs: const [cmClos]);
              return d == null ? '—' : _moisFr(d);
            }(),
            icone: LucideIcons.calendarClock,
            ton: TonSigh.navy),
        KpiSigh(
            libelle: 'Brouillons en attente',
            valeur: kpiTexteNombre(kpiSomme(rows, champMontant: 'brouillons')?.toInt()),
            icone: LucideIcons.penLine,
            ton: TonSigh.attention,
            indice: 'écritures à valider'),
      ],
      messageVide: 'Aucun mois à contrôler.',
      triInitial: 'mois',
      colonnes: [
        ColonneTableau(cle: 'mois', libelle: 'Mois', texte: (r) => _moisFr('${r['mois']}')),
        ColonneTableau(cle: 'echecs', libelle: 'Contrôles en échec', droite: true, texte: (r) => nombre(r['echecs'] as int)),
        ColonneTableau(cle: 'clotureLe', libelle: 'Clôturé le', texte: (r) => '${r['clotureLe'] ?? ''}'.isEmpty ? '—' : dateHeureDe(r['clotureLe'])),
        ColonneTableau(
            cle: 'etat',
            libelle: 'Statut',
            texte: (r) => cmLibelleStatut('${r['etat']}'),
            rendu: (_, r) => BadgeSigh(cmLibelleStatut('${r['etat']}'), ton: r['etat'] == cmClos ? TonSigh.succes : (r['etat'] == cmRouvert ? TonSigh.attention : TonSigh.info))),
      ],
      actionsLigne: (ctx, r) => [
        BoutonIcone(
            key: Key('clm:voir:${r['id']}'),
            icone: (r['echecs'] as int) > 0 ? LucideIcons.triangleAlert : LucideIcons.eye,
            libelle: (r['echecs'] as int) > 0 ? 'Voir le contrôle en échec' : 'Voir les contrôles',
            onPressed: () => afficherTiroir<void>(ctx, titre: _moisFr('${r['mois']}'), corps: DescListeSigh(_detail(r)))),
        if (rouvrir && r['etat'] == cmClos) BoutonIcone(key: Key('clm:rouvrir:${r['id']}'), icone: LucideIcons.lockOpen, libelle: 'Rouvrir (motif)', onPressed: () => _rouvrir(ctx, c, r)),
        if (peutImprimerTableau(c) && reouvertures(r).isNotEmpty)
          BoutonIcone(
              key: Key('clm:reouvertures:${r['id']}'),
              icone: LucideIcons.history,
              libelle: 'Imprimer l’historique des réouvertures',
              onPressed: () => imprimerReouvertures(ctx, r)),
        if (peutImprimerTableau(c) && r['etat'] == cmClos)
          BoutonIcone(
              key: Key('clm:imprimer:${r['id']}'),
              icone: LucideIcons.printer,
              libelle: 'Imprimer le procès-verbal de clôture',
              onPressed: () => imprimerFicheSigh(ctx,
                  titre: 'Procès-verbal de clôture mensuelle', sousTitre: _moisFr('${r['mois']}'), rubriques: _detail(r), qualite: 'Clôturé par', signataire: '${r['cloturePar'] ?? ''}')),
      ],
    );
  }
}

// =============================================================================================================================================
// 4. EXPORT COMPTABLE
// =============================================================================================================================================

class EcranExportComptable extends StatelessWidget with EcranMaquette {
  const EcranExportComptable({super.key});
  @override
  String get titre => 'Export comptable';
  @override
  String get description => 'Exporter les écritures d’une période et d’un journal (FEC générique, archive CSV, Sage Saari à valider) ; l’historique permet de télécharger à nouveau.';
  @override
  String get regle =>
      'Le fichier s’enregistre par « Enregistrer sous » (Téléchargements). Le gabarit Sage Saari est une proposition à valider par le comptable (modèle d’import non remis). Télécharger à nouveau régénère le fichier avec les mêmes paramètres.';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [if (c.droit.editer) BoutonSigh(key: const Key('exc:exporter'), libelle: 'Exporter (format choisi)', icone: LucideIcons.fileSpreadsheet, onPressed: () => exporter(context, c))];
  }

  static List<String> _journaux(Magasin m) => tbDistincts(m.collection('ecritures').actives, 'journal').toList()..sort();

  /// Produit et enregistre le fichier ; rend le chemin, ou `null` (annulé par l'agent).
  static Future<String?> _ecrire(ContexteEcran c, {required String format, required String du, required String au, required String journal}) async {
    final m = c.magasin;
    final l = exEcritures(m.collection('ecritures').toutes, du: du, au: au, journal: journal);
    return ImpressionPoste.enregistrerTexte(exContenu(format, l, comptes: m.collection('comptes').toutes), exNomFichier(format, du: du, au: au, journal: journal));
  }

  static Future<void> exporter(BuildContext ctx, ContexteEcran c) {
    final m = c.magasin;
    // 11/12/2026 : la période proposée est le mois précédent s'il porte des écritures, sinon celle des DERNIÈRES écritures (`exPeriodeParDefaut`) ; le refus EXPORT_VIDE
    // dit où se trouvent les écritures.
    final periode = exPeriodeParDefaut(m.collection('ecritures').toutes, aujourdhui: c.aujourdhui);
    return modaleFormulaire(ctx,
        titre: 'Exporter les écritures',
        sousTitre: cpaMentionSageAValider,
        champs: [
          const ChampDef(nom: 'du', libelle: 'Du', type: TypeChamp.date, requis: true, col: ColChamp.tiers),
          const ChampDef(nom: 'au', libelle: 'Au', type: TypeChamp.date, requis: true, col: ColChamp.tiers),
          ChampDef(nom: 'journal', libelle: 'Journal', type: TypeChamp.select, indicatif: 'Tous les journaux', col: ColChamp.tiers, options: [for (final j in _journaux(m)) OptionChamp(j)]),
          ChampDef(nom: 'format', libelle: 'Format', type: TypeChamp.select, requis: true, col: ColChamp.plein, options: [for (final f in exFormats) OptionChamp(f.code, f.libelle)]),
        ],
        initial: {'du': periode.du, 'au': periode.au, 'format': exFec},
        libelleOk: 'Exporter',
        valider: (v) {
          final du = '${v['du'] ?? ''}', au = '${v['au'] ?? ''}', journal = '${v['journal'] ?? ''}', format = '${v['format'] ?? ''}';
          final n = exEcritures(m.collection('ecritures').toutes, du: du, au: au, journal: journal).length;
          final refus = exRefus(format: format, du: du, au: au, nbEcritures: n, ecritures: m.collection('ecritures').toutes, journal: journal);
          if (refus != null) return _refus(refus);
          scheduleMicrotask(() async {
            final chemin = await _ecrire(c, format: format, du: du, au: au, journal: journal);
            if (chemin == null) return;
            m.collection(colExportsComptables).inserer({
              'dateHeure': c.aujourdhui.toIso8601String(),
              'du': du,
              'au': au,
              'journal': journal,
              'format': format,
              'lignes': n,
              'fichier': chemin,
              'par': acteur(c).nom,
            }, prefixe: 'EXC');
            m.journaliser('Export comptable', 'M12', 'Ecriture', exNomFichier(format, du: du, au: au, journal: journal), null, {'lignes': n, 'fichier': chemin});
            if (ctx.mounted) ToastsSigh.afficher(ctx, 'Export enregistré.', type: TypeToast.succes, detail: '$n ligne(s) · $chemin${format == exSage ? ' · $cpaMentionSageAValider' : ''}');
          });
          return null;
        });
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final col = m.collection(colExportsComptables);
    return ListeFiltreeSigh(
      nom: 'export-comptable',
      collectionArchivage: col,
      titre: 'Historique des exports comptables',
      ecoute: Listenable.merge([col, m.collection('ecritures')]),
      lignes: (c) => [for (final x in col.actives) {...x, 'journalAffiche': '${x['journal'] ?? ''}'.isEmpty ? 'Tous' : x['journal']}],
      champDate: 'dateHeure',
      axes: (c) => [
        tbChoix('journalAffiche', 'Journal', 'Tous', [...tbDistincts(col.actives.map((x) => {'j': '${x['journal'] ?? ''}'.isEmpty ? 'Tous' : x['journal']}), 'j')]),
        tbChoix('format', 'Format', 'Tous les formats', [for (final f in exFormats) f.code], etiquette: exLibelleFormat),
      ],
      champsAxes: const ['journalAffiche', 'format'],
      resume: (r) => '${exLibelleFormat('${r['format']}')} — ${r['du']} au ${r['au']} — ${r['journalAffiche']} — ${r['lignes']} ligne(s)',
      avant: (ctx, _) => const MentionAValider('Sage Saari : gabarit à valider par le comptable (VC-10, modèle d’import non remis).'),
      messageVide: 'Aucun export : « Exporter (format choisi) ».',
      triInitial: 'dateHeure',
      colonnes: [
        ColonneTableau(cle: 'dateHeure', libelle: 'Exporté le', texte: (r) => dateHeureDe(r['dateHeure'])),
        ColonneTableau(cle: 'format', libelle: 'Format', texte: (r) => exLibelleFormat('${r['format']}')),
        ColonneTableau(cle: 'du', libelle: 'Période', texte: (r) => '${r['du']} → ${r['au']}'),
        const ColonneTableau(cle: 'journalAffiche', libelle: 'Journal'),
        const ColonneTableau(cle: 'lignes', libelle: 'Lignes', droite: true),
        const ColonneTableau(cle: 'par', libelle: 'Par'),
      ],
      actionsLigne: (ctx, r) => [
        BoutonIcone(
            key: Key('exc:voir:${r['id']}'),
            icone: LucideIcons.history,
            libelle: 'Historique',
            onPressed: () => afficherTiroir<void>(ctx,
                titre: exLibelleFormat('${r['format']}'),
                corps: DescListeSigh([
                  ('Exporté le', dateHeureDe(r['dateHeure'])),
                  ('Période', '${r['du']} → ${r['au']}'),
                  ('Journal', r['journalAffiche']),
                  ('Lignes', '${r['lignes']}'),
                  ('Fichier', r['fichier']),
                  ('Par', r['par']),
                  for (final x in (r['retelechargements'] as List? ?? const []))
                    if (x is Map) ('Téléchargé à nouveau', '${dateHeureDe(x['dateHeure'])} — ${x['par'] ?? ''} — ${x['lignes'] ?? ''} ligne(s)'),
                ]))),
        if (c.droit.editer)
          BoutonIcone(
              key: Key('exc:retelecharger:${r['id']}'),
              icone: LucideIcons.download,
              libelle: 'Télécharger à nouveau',
              onPressed: () async {
                final n = exEcritures(m.collection('ecritures').toutes, du: '${r['du']}', au: '${r['au']}', journal: '${r['journal'] ?? ''}').length;
                final chemin = await _ecrire(c, format: '${r['format']}', du: '${r['du']}', au: '${r['au']}', journal: '${r['journal'] ?? ''}');
                if (chemin == null) return;
                // RG-12 (relecture des manuels, 09/12/2026) : un nouveau téléchargement n'est jamais anonyme : journal, et trace sur la fiche de l'export (qui, quand, lignes).
                final trace = {'dateHeure': c.aujourdhui.toIso8601String(), 'par': acteur(c).nom, 'lignes': n, 'fichier': chemin};
                final avant = [for (final x in (col.parId(r['id'])?['retelechargements'] as List? ?? const [])) x];
                col.mettreAJour(r['id'], {'retelechargements': [...avant, trace]});
                m.journaliser('Export comptable téléchargé à nouveau', 'M12', 'Ecriture', exNomFichier('${r['format']}', du: '${r['du']}', au: '${r['au']}', journal: '${r['journal'] ?? ''}'),
                    null, {'export': r['id'], 'lignes': n, 'lignesOrigine': r['lignes'], 'fichier': chemin});
                if (!ctx.mounted) return;
                ToastsSigh.afficher(ctx, 'Export régénéré.', type: TypeToast.succes, detail: n == r['lignes'] ? chemin : '$chemin · $n ligne(s) aujourd’hui contre ${r['lignes']} à l’export d’origine');
              }),
        ...boutonArchiverSigh(ctx, c, col, r, cle: 'exc'),
      ],
    );
  }
}
