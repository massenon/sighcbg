import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../pil/filtres_tableau_bord.dart';
import 'cpa_commun.dart';

/// `m12-dashboard` — « Tableau de bord — Comptabilité SYSCOHADA » : tout est CALCULÉ depuis les écritures de l'exercice, rien n'est fourni.
///
/// Écart E720 : « Produits et charges (12 mois) » lit `K.parMois`, dont le mois de référence est ÉCRIT EN DUR (1er août 2026) dans la maquette. Corrigé au
/// lot 0 (E3832) : le mois de référence suit l'exercice choisi et l'horloge du poste (`cpaMoisReference`).

class EcranDashboardCompta extends StatelessWidget with EcranMaquette {
  const EcranDashboardCompta({super.key});

  @override
  String get titre => 'Tableau de bord — Comptabilité SYSCOHADA';

  @override
  String get description =>
      'Équilibre des journaux, trésorerie, charges et produits, créances et dettes.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    // Filtres avancés et export (Direction, 06/12/2026) : la période, le journal, l'origine et le statut bornent les écritures de l'exercice, puis les mêmes calculs
    // sont rejoués. Filtre vide = l'exercice entier, donc les chiffres d'avant.
    return FiltresTableauBord(
      nom: 'tableau-bord-comptabilite',
      titre: 'Tableau de bord — Comptabilité SYSCOHADA',
      ecoute: ecouteCompta(c),
      axes: (c) {
        final toutes = ecrituresExercice(c);
        return [
          tbChoix('journal', 'Journal', 'Tous les journaux', tbDistincts(toutes, 'journal'), etiquette: (v) => '$v — ${cpaJournalLibelle(v)}'),
          tbChoix('origine', 'Origine de l’écriture', 'Toutes les origines', tbDistincts(toutes, 'origine')),
          tbChoix('statut', 'Statut de l’écriture', 'Tous les statuts', tbDistincts(toutes, 'statut'), etiquette: (v) => statutsMetier[v]?.$1 ?? tbLibelleCode(v)),
        ];
      },
      construire: (context, fl, x) {
        final e = [
          for (final r in ecrituresExercice(c))
            if (fl.dansPeriode(r['date']) && fl.egal('journal', r['journal']) && fl.egal('origine', r['origine']) && fl.egal('statut', r['statut'])) r
        ];
        // Corrigé le 06/12/2026 : les brouillons ne comptent pas dans les indicateurs, sauf quand le filtre « Statut » les demande expressément.
        // Référentiel SYSCOHADA (07/12/2026, à valider par le comptable) : trésorerie 571, 521, 513, 515, 55 ; créance des compagnies au compte en vigueur.
        final t = cpaTableauDeBord(e, avecBrouillons: fl['statut'].isNotEmpty, racines: cpaRacinesDuReferentiel());
        final ref = cpaMoisReference(exerciceChoisi(c), c.aujourdhui);
        final prod = parMois([for (final x in e) if ('${x['compte']}'.startsWith('7')) x], 'date', champValeur: 'credit', ref: ref);
        final ch = parMois([for (final x in e) if ('${x['compte']}'.startsWith('6')) x], 'date', champValeur: 'debit', ref: ref);
        final parJournal = cpaGrouper(e, 'journal');
        final parOrigine = cpaGrouper(e, 'origine');
        final centres = cpaChargesParCentre(e, (k) => libelleCentre(c, k));
        final alertes = <Widget>[
          if (t.totalDebit != t.totalCredit)
            NoteSigh(
                'Déséquilibre constaté : écart de ${money(t.ecart)} entre le total des débits et celui des crédits. À régulariser avant clôture.',
                ton: TonSigh.danger,
                icone: LucideIcons.scale3d),
          if (t.brouillons > 0)
            NoteSigh('${t.brouillons} écriture(s) en brouillon à valider.${fl['statut'].isEmpty ? ' Elles ne comptent pas dans les indicateurs.' : ''}',
                ton: TonSigh.attention, icone: LucideIcons.fileClock),
          if (t.brouillonsDesequilibres > 0)
            NoteSigh('${t.brouillonsDesequilibres} pièce(s) en brouillon déséquilibrée(s) : elles ne peuvent pas être validées tant que débit ≠ crédit.',
                key: const Key('tb:brouillons-desequilibres'), ton: TonSigh.danger, icone: LucideIcons.scale3d),
        ];
        x.serie('Produits et charges (12 mois)', prod.etiquettes, 'Produits', prod.valeurs);
        x.serie('Produits et charges (12 mois)', ch.etiquettes, 'Charges', ch.valeurs);
        x.serie('Écritures par journal', [for (final k in parJournal.keys) cpaJournalLibelle(k)], 'Écritures', [for (final k in parJournal.keys) parJournal[k]!.length]);
        for (final ct in centres) {
          x.ligne('Charges par centre de coûts', ct.$1, money(ct.$2));
        }
        x.serie('Origine des écritures', parOrigine.keys.toList(), 'Écritures', [for (final k in parOrigine.keys) parOrigine[k]!.length]);
        // QUATRE CARTES AU PLUS (Direction, 07/12/2026) : les autres indicateurs se lisent dans la ligne de synthèse sous la grille, et sortent à l'export comme avant.
        final synthese = <(String, String)>[
          ('Charges', money(t.charges)),
          ('Créances clients', money(t.clients)),
          ('Créances sur les patients', money(t.clientsPatients)),
          ('Créances sur les assureurs', money(t.clientsAssurances)),
          ('Dettes fournisseurs', money(t.fournisseurs)),
          ('Écritures de l’exercice', nombre(t.nbEcritures)),
        ];
        for (final e in synthese) {
          x.ligne('Indicateur', e.$1, e.$2);
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // Sous filtre, un solde n'est plus un solde : le dire (un mouvement n'est pas une position).
          if (fl.actif) ...[
            const NoteSigh(
                'Filtre en force : la trésorerie, les créances et les dettes affichées sont les MOUVEMENTS des écritures retenues, pas les soldes à date. Réinitialiser les filtres pour lire les soldes de l’exercice.',
                key: Key('tb:note-mouvements'),
                ton: TonSigh.info,
                icone: LucideIcons.info),
            const SizedBox(height: 16),
          ],
          if (alertes.isNotEmpty) ...[
            LayoutBuilder(builder: (_, k) {
              final l = k.maxWidth >= 640 ? (k.maxWidth - 8) / 2 : k.maxWidth;
              return Wrap(spacing: 8, runSpacing: 8, children: [for (final a in alertes) SizedBox(width: l, child: a)]);
            }),
            const SizedBox(height: 16),
          ],
          KpiGrilleSigh(kpis: x.kpis([
            KpiSigh(libelle: 'Trésorerie disponible', valeur: money(t.tresorerie), icone: LucideIcons.wallet),
            KpiSigh(libelle: 'Chiffre d’affaires', valeur: money(t.chiffreAffaires), icone: LucideIcons.trendingUp, ton: TonSigh.succes),
            KpiSigh(
                libelle: 'Résultat',
                valeur: money(t.resultat),
                icone: t.resultat >= 0 ? LucideIcons.smile : LucideIcons.frown,
                ton: t.resultat >= 0 ? TonSigh.succes : TonSigh.danger),
            KpiSigh(
                libelle: 'Équilibre',
                valeur: t.equilibre ? 'Équilibré' : money(t.ecart),
                icone: LucideIcons.scale,
                ton: t.equilibre ? TonSigh.succes : TonSigh.danger),
          ])),
          SyntheseSigh(elements: synthese),
          const SizedBox(height: 16),
          deuxCartes(
            CarteSigh(
                titre: 'Produits et charges (12 mois)',
                child: GraphiqueLigne(etiquettes: prod.etiquettes, series: [
                  SerieGraphique('Produits', prod.valeurs, couleur: JetonsShell.success500),
                  SerieGraphique('Charges', ch.valeurs, couleur: JetonsShell.danger500),
                ])),
            CarteSigh(
                titre: 'Écritures par journal',
                child: GraphiqueAnneau(
                    etiquettes: [for (final k in parJournal.keys) cpaJournalLibelle(k)],
                    valeurs: [for (final k in parJournal.keys) parJournal[k]!.length])),
          ),
          const SizedBox(height: 16),
          deuxCartes(
            CarteSigh(
                titre: 'Charges par centre de coûts',
                child: ClassementSigh([for (final x in centres) (libelle: x.$1, valeur: x.$2)])),
            CarteSigh(
                titre: 'Origine des écritures',
                child: GraphiqueBarres(horizontal: true, hauteur: 260, etiquettes: parOrigine.keys.toList(), series: [
                  SerieGraphique('Écritures', [for (final k in parOrigine.keys) parOrigine[k]!.length])
                ])),
          ),
          const SizedBox(height: 16),
          SectionSigh(
            titre: 'Automatisation des écritures',
            child: MiniTableauSigh(colonnes: [
              ColonneMini('Opération métier', (x) => '${x['op']}'),
              ColonneMini('Module d’origine', (x) => '${x['mod']}'),
              ColonneMini('Journal', (x) => '${x['journal']}', rendu: (x) => BadgeSigh('${x['journal']}', ton: TonSigh.navy)),
              ColonneMini('Compte débité', (x) => '${x['debit']}', rendu: (x) => Text('${x['debit']}', style: mono)),
              ColonneMini('Compte crédité', (x) => '${x['credit']}', rendu: (x) => Text('${x['credit']}', style: mono)),
            ], lignes: [
              for (final a in cpaAutomatisations) {'op': a.$1, 'mod': a.$2, 'journal': a.$3, 'debit': a.$4, 'credit': a.$5}
            ]),
          ),
          const SizedBox(height: 16),
          SectionSigh(
            titre: 'Accès rapides',
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: RaccourcisSigh(aller: c.aller, items: const [
                RaccourciDef(id: 'm12-ecritures', icone: LucideIcons.pencilLine, libelle: 'Saisir une écriture', detail: 'Équilibre contrôlé'),
                RaccourciDef(id: 'm12-grand-livre', icone: LucideIcons.bookOpen, libelle: 'Grand livre', detail: 'Par compte'),
                RaccourciDef(id: 'm12-balance', icone: LucideIcons.scale, libelle: 'Balance', detail: 'Générale et âgée'),
                RaccourciDef(id: 'm12-etats-financiers', icone: LucideIcons.fileSpreadsheet, libelle: 'États financiers', detail: 'Bilan et résultat'),
              ]),
            ),
          ),
        ]);
      },
    );
  }
}
