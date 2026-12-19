import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m6/points_commun.dart' show champUnique, commande;
import 'cpa_commun.dart';
import 'cpa_v2_blocs.dart';

/// `m12-grand-livre` — « Grand livre » : le détail chronologique des mouvements par compte, avec solde progressif. Écran en LECTURE SEULE : le grand
/// livre est reconstitué depuis les écritures de l'exercice ; toute correction passe par l'écriture d'origine, qui doit rester équilibrée (RG-10).
///
/// Écart E724 (corrigé dans la maquette d'abord) : le plan du jeu porte deux fiches au même numéro (631810) ; la liste ne propose qu'UNE entrée par numéro.
///
/// Lot CLO (décision du 16/11/2026, § 6, point b) : chaque compte porte son SOLDE D'OUVERTURE au 1er janvier — ÉCRIT (à-nouveaux validés), PROVISOIRE (calculé depuis
/// l'exercice précédent non clos) ou INCONNU (« Inconnu » à l'écran et sur l'état imprimé, JAMAIS zéro) — et son SOLDE DE CLÔTURE (ouverture + mouvements validés).
/// Les règles sont au domaine (`cpcOuvertureCompte`, `cpcClotureCompte`).
class EcranGrandLivre extends StatefulWidget with EcranMaquette {
  const EcranGrandLivre({super.key});

  @override
  String get titre => 'Grand livre';

  @override
  String get description =>
      'Détail chronologique des mouvements par compte, avec solde progressif.';

  @override
  String get regle =>
      'Écran en lecture seule. Le grand livre est reconstitué depuis les écritures : il ne se modifie pas ici. Toute correction passe par l’écriture d’origine (Écritures comptables), qui doit rester équilibrée.';

  @override
  State<EcranGrandLivre> createState() => _EtatGrandLivre();
}

class _EtatGrandLivre extends State<EcranGrandLivre> {
  ControleurFormulaire? _compte;

  List<Fiche> _mouvementes(ContexteEcran c) =>
      cpaComptesMouvementes(c.magasin.collection('comptes').actives, ecrituresExercice(c));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_compte != null) return;
    final c = ContexteEcran.of(context);
    final l = _mouvementes(c);
    _compte = champUnique(
        ChampDef(
            nom: 'compte',
            libelle: 'Compte',
            type: TypeChamp.select,
            col: ColChamp.plein,
            options: [for (final x in l) OptionChamp('${x['num']}', '${x['num']} — ${x['libelle']}')]),
        l.isEmpty ? '' : '${l.first['num']}');
    _compte!.addListener(_surChangement);
  }

  void _surChangement() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _compte?.removeListener(_surChangement);
    _compte?.dispose();
    super.dispose();
  }

  /// L'ouverture et la clôture du compte [compte] pour l'exercice choisi.
  static ({CpcOuvertureCompte ouverture, ({double? solde, double mouvements, int brouillons}) cloture}) soldesExtremes(ContexteEcran c, String compte) {
    final annee = exerciceChoisi(c);
    final actives = c.magasin.collection('ecritures').actives;
    final o = cpcOuvertureCompte(c.magasin.collection('exercices').toutes, actives, annee, compte,
        comptesResultat: c.magasin.collection('comptesResultat').actives);
    return (ouverture: o, cloture: cpcClotureCompte(o, actives, annee, compte));
  }

  /// Un solde CONNU (montant et sens) ou « Inconnu » — jamais zéro à la place d'une donnée qui manque.
  static String texteSolde(double? solde) => solde == null ? 'Inconnu' : '${money(solde)}${solde == 0 ? '' : (solde > 0 ? ' (débiteur)' : ' (créditeur)')}';

  void _imprimer(BuildContext ctx, ContexteEcran c, String compte, List<Fiche> rows) {
    final s = cpaSoldeCompte(ecrituresExercice(c), compte);
    final x = soldesExtremes(c, compte);
    final annee = exerciceChoisi(c);
    final lib = cpaCompteLibelle(compte, comptes: c.magasin.collection('comptes').toutes);
    afficherApercu(
        ctx,
        pieceM9(c,
            titre: 'Grand livre',
            sousTitre: 'Compte $compte — $lib',
            cartouche: [
              ('Compte', compte),
              ('Intitulé', lib),
              ('Mouvements', nombre(rows.length)),
              ('Total débit', money(s.debit)),
              ('Total crédit', money(s.credit)),
              ('Solde', money(s.solde)),
              ('Solde d’ouverture au 01/01/$annee', texteSolde(x.ouverture.solde)),
              ('Ouverture', x.ouverture.libelleStatut),
              ('Solde de clôture', texteSolde(x.cloture.solde)),
            ],
            tableaux: [
              TableauEtat(colonnes: [
                ColonneEtat(libelle: 'Date', valeur: (e) => dateDe(e['date'])),
                ColonneEtat(libelle: 'N° pièce', valeur: (e) => e['numero']),
                ColonneEtat(libelle: 'Journal', valeur: (e) => e['journal']),
                ColonneEtat(libelle: 'Libellé', valeur: (e) => e['libelle']),
                ColonneEtat(libelle: 'Débit', droite: true, valeur: (e) => n(e['debit']) != 0 ? m(e['debit']) : '', somme: (e) => n(e['debit'])),
                ColonneEtat(libelle: 'Crédit', droite: true, valeur: (e) => n(e['credit']) != 0 ? m(e['credit']) : '', somme: (e) => n(e['credit'])),
                ColonneEtat(libelle: 'Solde', droite: true, valeur: (e) => m(e['soldeProgressif'])),
              ], lignes: rows)
            ],
            blocs: [
              BlocTexte(
                  'Solde d’ouverture : ${texteSolde(x.ouverture.solde)} — ${x.ouverture.motif} Solde de clôture : ${texteSolde(x.cloture.solde)} (ouverture + mouvements validés de l’exercice${x.cloture.brouillons > 0 ? ' ; ${nombre(x.cloture.brouillons)} ligne(s) en brouillon non retenue(s)' : ''}).',
                  italique: true),
            ],
            signatures: [signComptable]));
  }

  void _imprimerComplet(BuildContext ctx, ContexteEcran c) {
    final e = ecrituresExercice(c);
    final mouv = _mouvementes(c);
    afficherApercu(
        ctx,
        pieceM9(c,
            titre: 'Grand livre général',
            sousTitre: 'Exercice ${exerciceChoisi(c)} — tous comptes mouvementés',
            cartouche: [
              ('Comptes mouvementés', nombre(mouv.length)),
              ('Écritures', nombre(e.length)),
              ('Total débit', money(e.fold<num>(0, (a, x) => a + n(x['debit'])))),
              ('Total crédit', money(e.fold<num>(0, (a, x) => a + n(x['credit'])))),
            ],
            blocs: [
              for (final cp in mouv) ...[
                BlocTexte(
                    '${cp['num']} — ${cp['libelle']}  (solde : ${m(cpaSoldeCompte(e, '${cp['num']}').solde)} · ouverture : ${texteSolde(soldesExtremes(c, '${cp['num']}').ouverture.solde)} · clôture : ${texteSolde(soldesExtremes(c, '${cp['num']}').cloture.solde)})',
                    gras: true),
                BlocTableau(TableauEtat(colonnes: [
                  ColonneEtat(libelle: 'Date', valeur: (x) => dateDe(x['date'])),
                  ColonneEtat(libelle: 'N° pièce', valeur: (x) => x['numero']),
                  ColonneEtat(libelle: 'Libellé', valeur: (x) => x['libelle']),
                  ColonneEtat(libelle: 'Débit', droite: true, valeur: (x) => n(x['debit']) != 0 ? m(x['debit']) : ''),
                  ColonneEtat(libelle: 'Crédit', droite: true, valeur: (x) => n(x['credit']) != 0 ? m(x['credit']) : ''),
                ], lignes: trierPar([for (final x in e) if (x['compte'] == cp['num']) x], (x) => x['date']).take(15).toList())),
              ]
            ],
            signatures: [signComptable, signDafCompta]));
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return ListenableBuilder(
      listenable: ecouteCompta(c),
      builder: (context, _) {
        final e = ecrituresExercice(c);
        final compte = '${_compte!['compte'] ?? ''}';
        final rows = cpaGrandLivre(e, compte);
        final s = cpaSoldeCompte(e, compte);
        final annee = exerciceChoisi(c);
        final x = soldesExtremes(c, compte);
        final o = x.ouverture;
        final tonOuverture = switch (o.statut) {
          CpcStatutOuverture.ecrite => TonSigh.succes,
          CpcStatutOuverture.provisoire => TonSigh.attention,
          CpcStatutOuverture.inconnue => TonSigh.danger,
          CpcStatutOuverture.gestion => TonSigh.neutre,
        };
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          BandeauExercice(annee: annee),
          const SizedBox(height: 16),
          CarteSigh(
              child: Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.end, children: [
            commande(_compte!, largeur: 512),
            BoutonSigh(libelle: 'Imprimer le grand livre', icone: LucideIcons.printer, onPressed: () => _imprimer(context, c, compte, rows)),
            BoutonSigh(
                libelle: 'Grand livre complet',
                icone: LucideIcons.bookOpen,
                variante: VarianteBouton.secondaire,
                onPressed: () => _imprimerComplet(context, c)),
          ])),
          const SizedBox(height: 16),
          KpiGrilleSigh(kpis: [
            KpiSigh(libelle: 'Mouvements', valeur: nombre(rows.length), icone: LucideIcons.fileText),
            KpiSigh(libelle: 'Total débit', valeur: money(s.debit), icone: LucideIcons.arrowDownLeft, ton: TonSigh.attention),
            KpiSigh(libelle: 'Total crédit', valeur: money(s.credit), icone: LucideIcons.arrowUpRight, ton: TonSigh.succes),
            KpiSigh(
                libelle: 'Solde',
                valeur: money(s.solde),
                indice: s.solde >= 0 ? 'Débiteur' : 'Créditeur',
                icone: LucideIcons.scale,
                ton: s.solde >= 0 ? TonSigh.navy : TonSigh.danger),
          ]),
          const SizedBox(height: 16),
          CarteSigh(
              key: const Key('gl-ouverture-cloture'),
              titre: 'Ouverture et clôture du compte — exercice $annee',
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                // Quatre cartes au plus par écran (Direction, 07/12/2026) : l'ouverture et la clôture se lisent en synthèse.
                SyntheseKpisSigh(kpis: [
                  KpiSigh(
                      libelle: 'Solde d’ouverture au 01/01/$annee',
                      valeur: o.solde == null ? 'Inconnu' : money(o.solde!),
                      indice: o.libelleStatut,
                      icone: LucideIcons.calendarPlus,
                      ton: tonOuverture),
                  KpiSigh(
                      libelle: 'Mouvements validés de l’exercice',
                      valeur: money(x.cloture.mouvements),
                      indice: x.cloture.brouillons > 0 ? '${nombre(x.cloture.brouillons)} ligne(s) en brouillon non retenue(s)' : 'Hors à-nouveaux de l’ouverture',
                      icone: LucideIcons.arrowLeftRight,
                      ton: TonSigh.info),
                  KpiSigh(
                      libelle: annee == c.aujourdhui.year ? 'Solde de clôture (à date)' : 'Solde de clôture au 31/12/$annee',
                      valeur: x.cloture.solde == null ? 'Inconnu' : money(x.cloture.solde!),
                      indice: x.cloture.solde == null ? 'L’ouverture est inconnue' : (x.cloture.solde! >= 0 ? 'Débiteur' : 'Créditeur'),
                      icone: LucideIcons.calendarCheck,
                      ton: x.cloture.solde == null ? TonSigh.danger : TonSigh.navy),
                ]),
                const SizedBox(height: 8),
                Text('${o.motif}${o.brouillonsAN > 0 ? ' ${nombre(o.brouillonsAN)} ligne(s) d’à-nouveaux en brouillon ne sont pas retenues : un brouillon n’est pas un fait comptable.' : ''}',
                    key: const Key('gl-ouverture-motif'), style: const TextStyle(color: JetonsShell.slate600, fontSize: 13, height: 18 / 13)),
              ])),
          const SizedBox(height: 16),
          TableauSigh(
            key: ValueKey('gl-$compte'),
            titre: '$compte — ${cpaCompteLibelle(compte, comptes: c.magasin.collection('comptes').toutes)}',
            lignes: rows,
            nomExport: 'grand-livre-$compte',
            taillePage: 20,
            messageVide: 'Aucun mouvement sur ce compte.',
            colonnes: [
              colNumeroEcriture(),
              colDateEcriture(),
              colJournalEcriture(),
              const ColonneTableau(cle: 'libelle', libelle: 'Libellé'),
              const ColonneTableau(cle: 'piece', libelle: 'Pièce'),
              colDebitEcriture(),
              colCreditEcriture(),
              ColonneTableau(
                  cle: 'soldeProgressif',
                  libelle: 'Solde',
                  droite: true,
                  triable: false,
                  texte: (e) => m(e['soldeProgressif']),
                  rendu: (_, e) => Text(m(e['soldeProgressif']),
                      style: TextStyle(
                          color: n(e['soldeProgressif']) < 0 ? JetonsShell.danger600 : JetonsShell.navy900,
                          fontSize: 14,
                          height: 20 / 14,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()]))),
            ],
          ),
          const SizedBox(height: 24),
          // Grand livre auxiliaire (06/12/2026) : par tiers, sur une fourchette de comptes, lettrées ou non.
          const GrandLivreAuxiliaire(),
        ]);
      },
    );
  }
}
