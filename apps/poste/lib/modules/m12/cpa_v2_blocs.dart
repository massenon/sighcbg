import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/lecture_factures_poste.dart';
import '../../donnees/magasin.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../pil/filtres_tableau_bord.dart';
import 'cpa_commun.dart';

/// Blocs ajoutés le 06/12/2026 aux écrans de la comptabilité : grand livre auxiliaire par tiers (fourchette de comptes, non lettrées), balances à six et huit
/// colonnes, balance âgée des fournisseurs, recettes par service et marge par centre. Les règles sont au domaine (`cpa_v2.dart`) ; ici, la mise en page.

Map<String, CpaTiersPiece> indexTiers(ContexteEcran c) => cpaIndexTiers(
    factures: c.magasin.collection('factures').actives,
    facturesFournisseurs: c.magasin.collection('facturesFournisseurs').actives,
    facturesTiers: c.magasin.collection(colFacturesTiers).actives);

ColonneTableau _montant(String cle, String libelle, {bool fort = false}) => ColonneTableau(
    cle: cle,
    libelle: libelle,
    droite: true,
    texte: (r) => n(r[cle]) != 0 ? m(r[cle]) : '',
    valeurExport: (r) => n(r[cle]) != 0 ? valeurExportNombre(r[cle]) : null,
    rendu: (_, r) => n(r[cle]) != 0
        ? Text(m(r[cle]), style: TextStyle(color: JetonsShell.slate800, fontSize: 14, height: 20 / 14, fontWeight: fort ? FontWeight.w700 : FontWeight.w500, fontFeatures: const [FontFeature.tabularFigures()]))
        : const Text('—', style: TextStyle(color: JetonsShell.slate300, fontSize: 14, height: 20 / 14)));

// ---------------------------------------------------------------------------------------------------------------------------------------------------
// GRAND LIVRE AUXILIAIRE
// ---------------------------------------------------------------------------------------------------------------------------------------------------

/// Le grand livre AUXILIAIRE : les lignes d'une fourchette de comptes, par tiers, avec leur solde progressif ; filtre « non lettrées ».
class GrandLivreAuxiliaire extends StatelessWidget {
  const GrandLivreAuxiliaire({super.key});

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return FiltresTableauBord(
      nom: 'grand-livre-auxiliaire',
      titre: 'Grand livre auxiliaire',
      ecoute: ecouteCompta(c, ['factures', 'facturesFournisseurs', colFacturesTiers]),
      axes: (c) => [
        tbTexte('compteDe', 'Compte, de'),
        tbTexte('compteA', 'Compte, à'),
        tbTexte('tiers', 'Tiers'),
        tbChoix('lettrage', 'Lettrage', 'Lettrées et non lettrées', const ['non_lettrees'], etiquette: (_) => 'Non lettrées seulement'),
      ],
      construire: (context, fl, x) {
        final index = indexTiers(c);
        // Sans fourchette saisie, l'auxiliaire porte sur les comptes de tiers (classe 4).
        final sansFourchette = fl['compteDe'].isEmpty && fl['compteA'].isEmpty;
        final de = sansFourchette ? '4' : fl['compteDe'];
        final a = sansFourchette ? '4' : fl['compteA'];
        final groupes = cpaGrandLivreAuxiliaire([for (final e in ecrituresExercice(c)) if (fl.dansPeriode(e['date'])) e],
            tiersDe: (e) => cpaTiersDeLigne(e, index), compteDe: de, compteA: a, nonLettrees: fl['lettrage'] == 'non_lettrees', tiers: fl['tiers']);
        final lignes = [for (final g in groupes) ...g.lignes];
        final t = cpaTotauxEcritures(lignes);
        for (final g in groupes) {
          x.ligne('Grand livre auxiliaire', g.tiers, money(g.solde), serie: 'Solde');
        }
        void imprimer() => afficherApercu(
            context,
            pieceM9(c,
                titre: 'Grand livre auxiliaire',
                sousTitre: 'Exercice ${exerciceChoisi(c)} — comptes ${de.isEmpty ? 'du premier' : cpaBorneCompte(de, haute: false)} à ${a.isEmpty ? 'au dernier' : cpaBorneCompte(a, haute: true)}',
                filtres: fl.enForce(),
                cartouche: [('Tiers', nombre(groupes.length)), ('Total débit', money(t.debit)), ('Total crédit', money(t.credit)), ('Solde', money(t.debit - t.credit))],
                blocs: [
                  for (final g in groupes) ...[
                    BlocTexte('${g.tiers}  (débit ${m(g.debit)} · crédit ${m(g.credit)} · solde ${m(g.solde)})', gras: true, solidaire: true),
                    BlocTableau(TableauEtat(colonnes: [
                      ColonneEtat(libelle: 'Date', valeur: (e) => dateDe(e['date'])),
                      ColonneEtat(libelle: 'N° pièce', valeur: (e) => e['numero']),
                      ColonneEtat(libelle: 'Compte', valeur: (e) => e['compte']),
                      ColonneEtat(libelle: 'Libellé', valeur: (e) => e['libelle']),
                      ColonneEtat(libelle: 'Lettrage', valeur: (e) => e['lettrage'] ?? ''),
                      ColonneEtat(libelle: 'Débit', droite: true, valeur: (e) => n(e['debit']) != 0 ? m(e['debit']) : '', somme: (e) => n(e['debit'])),
                      ColonneEtat(libelle: 'Crédit', droite: true, valeur: (e) => n(e['credit']) != 0 ? m(e['credit']) : '', somme: (e) => n(e['credit'])),
                      ColonneEtat(libelle: 'Solde', droite: true, valeur: (e) => m(e['soldeProgressif'])),
                    ], lignes: g.lignes)),
                  ]
                ],
                signatures: [signComptable]));
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SyntheseKpisSigh(
              key: const Key('gla:totaux'),
              kpis: x.kpis([
                KpiSigh(libelle: 'Tiers', valeur: nombre(groupes.length), icone: LucideIcons.users),
                KpiSigh(libelle: 'Débit des tiers', valeur: money(t.debit), icone: LucideIcons.arrowDownLeft, ton: TonSigh.attention),
                KpiSigh(libelle: 'Crédit des tiers', valeur: money(t.credit), icone: LucideIcons.arrowUpRight, ton: TonSigh.succes),
                KpiSigh(libelle: 'Solde des tiers', valeur: money(t.debit - t.credit), icone: LucideIcons.scale, ton: TonSigh.navy),
              ])),
          const SizedBox(height: 16),
          TableauSigh(
            key: const Key('gla:tableau'),
            titre: 'Grand livre auxiliaire par tiers',
            lignes: lignes,
            nomExport: 'grand-livre-auxiliaire',
            taillePage: 20,
            proposerImport: false,
            messageVide: 'Aucun mouvement de tiers sur cette fourchette de comptes.',
            actions: [
              BoutonSigh(libelle: 'Imprimer l’auxiliaire', icone: LucideIcons.printer, taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: imprimer),
            ],
            colonnes: [
              const ColonneTableau(cle: 'tiers', libelle: 'Tiers'),
              colDateEcriture(),
              colNumeroEcriture(),
              colCompteEcriture(),
              const ColonneTableau(cle: 'libelle', libelle: 'Libellé'),
              ColonneTableau(cle: 'lettrage', libelle: 'Lettrage', sansCoupure: true, texte: (e) => '${e['lettrage'] ?? ''}'),
              colDebitEcriture(),
              colCreditEcriture(),
              ColonneTableau(cle: 'soldeProgressif', libelle: 'Solde du tiers', droite: true, triable: false, texte: (e) => m(e['soldeProgressif'])),
            ],
          ),
        ]);
      },
    );
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------------
// BALANCES À COLONNES ET BALANCE ÂGÉE DES FOURNISSEURS
// ---------------------------------------------------------------------------------------------------------------------------------------------------

/// La balance à SIX ou HUIT colonnes (ouverture, mouvements, [cumuls,] soldes de clôture), sur la période choisie, avec « masquer les comptes soldés ».
class BalanceColonnes extends StatelessWidget {
  const BalanceColonnes({super.key});

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return FiltresTableauBord(
      nom: 'balance-colonnes',
      titre: 'Balance à colonnes',
      libellePeriode: 'Période des mouvements',
      ecoute: ecouteCompta(c),
      axes: (c) => [
        tbChoix('colonnes', 'Présentation', 'Six colonnes', const ['8'], etiquette: (_) => 'Huit colonnes (avec les cumuls)'),
        tbChoix('soldes', 'Comptes soldés', 'Affichés', const ['masquer'], etiquette: (_) => 'Masqués'),
        tbChoix('brouillons', 'Écritures retenues', 'Validées seulement', const ['toutes'], etiquette: (_) => 'Toutes (brouillons compris)'),
      ],
      construire: (context, fl, x) {
        final huit = fl['colonnes'] == '8';
        final b = cpaBalanceColonnes(c.magasin.collection('comptes').actives, ecrituresExercice(c),
            du: fl.du, au: fl.au, masquerSoldes: fl['soldes'] == 'masquer', avecBrouillons: fl['brouillons'] == 'toutes');
        final lignes = [
          for (final l in b)
            <String, Object?>{
              'id': l.num,
              'num': l.num,
              'libelle': l.libelle,
              'ouvertureDebit': l.ouvertureDebit,
              'ouvertureCredit': l.ouvertureCredit,
              'mouvementDebit': l.mouvementDebit,
              'mouvementCredit': l.mouvementCredit,
              'cumulDebit': l.cumulDebit,
              'cumulCredit': l.cumulCredit,
              'soldeDebiteur': l.soldeDebiteur,
              'soldeCrediteur': l.soldeCrediteur,
            }
        ];
        double som(String k) => lignes.fold<double>(0, (a, r) => a + n(r[k]));
        final cles = <(String, String)>[
          ('ouvertureDebit', 'Ouverture, débit'),
          ('ouvertureCredit', 'Ouverture, crédit'),
          ('mouvementDebit', 'Mouvements, débit'),
          ('mouvementCredit', 'Mouvements, crédit'),
          if (huit) ('cumulDebit', 'Cumul, débit'),
          if (huit) ('cumulCredit', 'Cumul, crédit'),
          ('soldeDebiteur', 'Solde débiteur'),
          ('soldeCrediteur', 'Solde créditeur'),
        ];
        final equilibre = (som('soldeDebiteur') * 100).round() == (som('soldeCrediteur') * 100).round();
        void imprimer() => afficherApercu(
            context,
            pieceM9(c,
                titre: huit ? 'Balance générale à huit colonnes' : 'Balance générale à six colonnes',
                sousTitre: 'Exercice ${exerciceChoisi(c)}',
                filtres: fl.enForce(),
                cartouche: [('Comptes', nombre(lignes.length)), ('Solde débiteur', money(som('soldeDebiteur'))), ('Solde créditeur', money(som('soldeCrediteur')))],
                tableaux: [
                  TableauEtat(libelleTotal: 'TOTAUX', colonnes: [
                    ColonneEtat(libelle: 'Compte', valeur: (r) => r['num']),
                    ColonneEtat(libelle: 'Intitulé', valeur: (r) => r['libelle']),
                    for (final k in cles) ColonneEtat(libelle: k.$2, droite: true, valeur: (r) => n(r[k.$1]) != 0 ? m(r[k.$1]) : '', somme: (r) => n(r[k.$1])),
                  ], lignes: lignes)
                ],
                signatures: [signComptable, signDafCompta]));
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SyntheseKpisSigh(
              key: const Key('bal:colonnes-totaux'),
              kpis: x.kpis([
                KpiSigh(libelle: 'Comptes présentés', valeur: nombre(lignes.length), icone: LucideIcons.list),
                KpiSigh(libelle: 'Mouvements, débit', valeur: money(som('mouvementDebit')), icone: LucideIcons.arrowDownLeft, ton: TonSigh.attention),
                KpiSigh(libelle: 'Mouvements, crédit', valeur: money(som('mouvementCredit')), icone: LucideIcons.arrowUpRight, ton: TonSigh.succes),
                KpiSigh(
                    libelle: 'Soldes de clôture',
                    valeur: equilibre ? 'Équilibrés' : money((som('soldeDebiteur') - som('soldeCrediteur')).abs()),
                    icone: LucideIcons.scale,
                    ton: equilibre ? TonSigh.succes : TonSigh.danger),
              ])),
          const SizedBox(height: 16),
          TableauSigh(
            key: ValueKey('bal:colonnes-${huit ? 8 : 6}'),
            titre: huit ? 'Balance à huit colonnes' : 'Balance à six colonnes',
            lignes: lignes,
            nomExport: huit ? 'balance-8-colonnes' : 'balance-6-colonnes',
            taillePage: 20,
            proposerImport: false,
            triInitial: 'num',
            actions: [BoutonSigh(libelle: 'Imprimer la balance à colonnes', icone: LucideIcons.printer, taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: imprimer)],
            colonnes: [
              ColonneTableau(cle: 'num', libelle: 'Compte', sansCoupure: true, rendu: (_, r) => Text('${r['num']}', style: mono)),
              const ColonneTableau(cle: 'libelle', libelle: 'Intitulé'),
              for (final k in cles) _montant(k.$1, k.$2, fort: k.$1.startsWith('solde')),
            ],
          ),
        ]);
      },
    );
  }
}

/// La balance âgée des FOURNISSEURS : factures fournisseurs non soldées, par ancienneté du retard, avec la tranche « Non échu ».
class BalanceAgeeFournisseurs extends StatelessWidget {
  const BalanceAgeeFournisseurs({super.key, required this.borne1, required this.borne2});
  final int borne1, borne2;

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('facturesFournisseurs');
    return ListenableBuilder(
        listenable: col,
        builder: (context, _) {
          final t = cpaBalanceAgeeFournisseurs(col.actives, c.aujourdhui, borne1: borne1, borne2: borne2);
          final lignes = [for (final x in t) <String, Object?>{'id': x.libelle, 'tranche': x.libelle, 'nb': x.nb, 'montant': x.montant}];
          final total = t.fold<double>(0, (a, x) => a + x.montant);
          return TableauSigh(
            key: const Key('bal:agee-fournisseurs'),
            titre: 'Balance âgée des fournisseurs',
            lignes: lignes,
            nomExport: 'balance-agee-fournisseurs',
            recherche: false,
            proposerImport: false,
            actions: [
              BoutonSigh(
                  libelle: 'Imprimer la balance âgée des fournisseurs',
                  icone: LucideIcons.printer,
                  taille: TailleBouton.sm,
                  variante: VarianteBouton.secondaire,
                  onPressed: () => afficherApercu(
                      context,
                      pieceM9(c,
                          titre: 'Balance âgée des fournisseurs',
                          sousTitre: 'Situation au ${dateFR(c.aujourdhui)}',
                          cartouche: [('Dettes non soldées', money(total)), ('Dont non échu', money(t.first.montant))],
                          tableaux: [
                            TableauEtat(libelleTotal: 'TOTAL DES DETTES', colonnes: [
                              ColonneEtat(libelle: 'Échéance', valeur: (r) => r['tranche']),
                              ColonneEtat(libelle: 'Factures', droite: true, valeur: (r) => r['nb'], somme: (r) => n(r['nb'])),
                              ColonneEtat(libelle: 'Reste à payer', droite: true, valeur: (r) => m(r['montant']), somme: (r) => n(r['montant'])),
                            ], lignes: lignes)
                          ],
                          signatures: [signComptable, signDafCompta]))),
            ],
            colonnes: [
              const ColonneTableau(cle: 'tranche', libelle: 'Échéance', triable: false),
              const ColonneTableau(cle: 'nb', libelle: 'Factures', droite: true, triable: false),
              _montant('montant', 'Reste à payer', fort: true),
            ],
          );
        });
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------------
// ANALYTIQUE : recettes par service de ligne, clés de répartition, marge par centre
// ---------------------------------------------------------------------------------------------------------------------------------------------------

/// Les recettes facturées ventilées par le SERVICE de chaque ligne de facture, puis la marge par centre d'exploitation (charges directes et charges indirectes
/// réparties par les clés des centres de support). Les centres, leurs services rattachés et leurs clés se règlent sur la fiche du centre (référentiel).
class MargeParService extends StatelessWidget {
  const MargeParService({super.key});

  /// Règle le rattachement des services (centre d'exploitation) ou la clé de répartition (centre de support) : écrit sur la fiche du centre.
  static void _regler(BuildContext ctx, ContexteEcran c, Fiche centre, List<Fiche> centres, List<String> services) {
    final col = c.magasin.collection('centresCouts');
    final support = centre['type'] == 'support';
    final exploitation = [for (final x in centres) if (x['type'] != 'support') x];
    final cle = cpaCleRepartition(centre);
    final f = ControleurFormulaire([
      if (support)
        for (final x in exploitation) ChampDef(nom: 'cle:${x['code']}', libelle: '${x['libelle']} (%)', type: TypeChamp.nombre)
      else
        ChampDef(
            nom: 'services',
            libelle: 'Services rattachés (séparés par « ; »)',
            col: ColChamp.plein,
            suggestions: services,
            aide: 'Les services sont ceux des lignes de facture. Vide : le centre reçoit le service qui porte son nom.'),
    ], {
      if (support)
        for (final e in cle.entries) 'cle:${e.key}': e.value
      else
        'services': centre['services'] is List ? (centre['services'] as List).join('; ') : '${centre['services'] ?? ''}',
    });
    afficherModale<void>(ctx,
        titre: support ? 'Clé de répartition — ${centre['libelle']}' : 'Services rattachés — ${centre['libelle']}',
        sousTitre: support ? 'Part des charges de ce centre portée par chaque centre d’exploitation ; la somme fait 100 %.' : null,
        corps: FormulaireSigh(controleur: f),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  libelle: 'Enregistrer',
                  icone: LucideIcons.check,
                  onPressed: () {
                    final v = f.valider();
                    if (v == null) return;
                    if (support) {
                      num lu(Object? s) => num.tryParse('${s ?? ''}'.replaceAll(',', '.').trim()) ?? 0;
                      final neuve = <String, num>{
                        for (final x in exploitation)
                          if (lu(v['cle:${x['code']}']) != 0) '${x['code']}': lu(v['cle:${x['code']}'])
                      };
                      final refus = cpaControlerCleRepartition(neuve, centres);
                      if (refus != null) {
                        ToastsSigh.afficher(ctx, 'Clé de répartition refusée.', type: TypeToast.erreur, detail: refus);
                        return;
                      }
                      col.mettreAJour(centre['id'], {'cleRepartition': neuve});
                    } else {
                      col.mettreAJour(centre['id'], {'services': '${v['services'] ?? ''}'.trim()});
                    }
                    fermer();
                    ToastsSigh.afficher(ctx, 'Centre « ${centre['libelle']} » mis à jour.', type: TypeToast.succes);
                  }),
            ]);
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return FiltresTableauBord(
      nom: 'marge-par-service',
      titre: 'Recettes par service et marge par centre',
      ecoute: ecouteCompta(c, ['factures', 'actes', 'naturesFacture', 'consultations', 'admissions']),
      construire: (context, fl, x) {
        final lecteur = lecteurFactures(c.magasin);
        final annee = exerciceChoisi(c);
        final recettes = cpaRecettesParService(c.magasin.collection('factures').actives, (l, f) => lecteur.serviceDeLigne(l, facture: f), exercice: annee, du: fl.du, au: fl.au);
        final centres = c.magasin.collection('centresCouts').actives;
        final marges = cpaMargesParCentre(centres: centres, ecritures: [for (final e in ecrituresExercice(c)) if (fl.dansPeriode(e['date'])) e], recettes: recettes);
        final supports = [for (final s in centres) if (s['type'] == 'support') s];
        for (final r in recettes) {
          x.ligne('Recettes par service', r.service, money(r.recettes));
        }
        for (final mc in marges.centres) {
          x.ligne('Marge par centre', mc.libelle, money(mc.marge));
        }
        final services = [for (final r in recettes) r.service];
        final alertes = [
          if (marges.recettesNonRattachees.isNotEmpty)
            'Recettes de services rattachés à aucun centre : ${marges.recettesNonRattachees.map((r) => '${r.service} (${money(r.recettes)})').join(', ')}.',
          if (marges.supportNonReparti != 0) 'Charges de support sans clé de répartition : ${money(marges.supportNonReparti)}.',
          if (marges.chargesSansCentre != 0) 'Charges sans centre analytique : ${money(marges.chargesSansCentre)}.',
        ];
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TableauSigh(
            key: const Key('ana:recettes-service'),
            titre: 'Recettes facturées par service (ligne par ligne)',
            lignes: [for (final r in recettes) <String, Object?>{'id': r.service, 'service': r.service, 'lignes': r.lignes, 'recettes': r.recettes}],
            nomExport: 'recettes-par-service',
            recherche: false,
            proposerImport: false,
            messageVide: 'Aucune facture sur la période.',
            colonnes: [
              const ColonneTableau(cle: 'service', libelle: 'Service de la ligne'),
              const ColonneTableau(cle: 'lignes', libelle: 'Lignes facturées', droite: true),
              _montant('recettes', 'Recettes', fort: true),
            ],
          ),
          const SizedBox(height: 16),
          if (alertes.isNotEmpty) ...[
            NoteSigh(alertes.join(' '), key: const Key('ana:non-reparti'), ton: TonSigh.attention, icone: LucideIcons.triangleAlert),
            const SizedBox(height: 16),
          ],
          TableauSigh(
            key: const Key('ana:marge-centre'),
            titre: 'Marge par centre d’exploitation',
            lignes: [
              for (final mc in marges.centres)
                <String, Object?>{'id': mc.code, 'centre': mc.libelle, 'recettes': mc.recettes, 'directes': mc.chargesDirectes, 'indirectes': mc.chargesIndirectes, 'marge': mc.marge, 'taux': mc.taux}
            ],
            nomExport: 'marge-par-centre',
            recherche: false,
            proposerImport: false,
            actionsLigne: !c.droit.editer
                ? null
                : (ctx, r) => [
                      BoutonIcone(
                          icone: LucideIcons.link,
                          libelle: 'Services rattachés',
                          onPressed: () => _regler(ctx, c, centres.firstWhere((s) => '${s['code']}' == '${r['id']}'), centres, services)),
                    ],
            colonnes: [
              const ColonneTableau(cle: 'centre', libelle: 'Centre analytique'),
              _montant('recettes', 'Recettes'),
              _montant('directes', 'Charges directes'),
              _montant('indirectes', 'Charges indirectes réparties'),
              _montant('marge', 'Marge', fort: true),
              ColonneTableau(cle: 'taux', libelle: 'Taux de marge', droite: true, texte: (r) => r['taux'] == null ? 'Non calculable' : '${r['taux']} %'),
            ],
          ),
          if (supports.isNotEmpty) ...[
            const SizedBox(height: 16),
            TableauSigh(
              key: const Key('ana:cles'),
              titre: 'Clés de répartition des charges indirectes',
              lignes: [
                for (final s in supports)
                  <String, Object?>{
                    'id': s['id'],
                    'centre': s['libelle'],
                    'cle': cpaCleRepartition(s).isEmpty
                        ? 'Aucune clé : charges non réparties'
                        : cpaCleRepartition(s).entries.map((e) => '${libelleCentre(c, e.key)} ${nombre(e.value)} %').join(' · '),
                  }
              ],
              recherche: false,
              exportable: false,
              proposerImport: false,
              actionsLigne: !c.droit.editer
                  ? null
                  : (ctx, r) => [
                        BoutonIcone(icone: LucideIcons.pencil, libelle: 'Régler la clé', onPressed: () => _regler(ctx, c, supports.firstWhere((s) => s['id'] == r['id']), centres, services)),
                      ],
              colonnes: const [
                ColonneTableau(cle: 'centre', libelle: 'Centre de support'),
                ColonneTableau(cle: 'cle', libelle: 'Clé de répartition'),
              ],
            ),
          ],
        ]);
      },
    );
  }
}
