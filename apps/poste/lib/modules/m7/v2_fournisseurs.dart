import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../pil/filtres_tableau_bord.dart' show tbPeriodes;
import '../pil/pil_filtres_stats.dart' show pilBornesPeriode;
import 'v2_commun.dart';

/// FOURNISSEURS, DEUXIÈME VAGUE (Direction, 06/12/2026) : identité fiscale et bancaire, soldes (achats de la période, payé, encours), fiche à onglets
/// (Identité & fiscalité, Catalogue & derniers prix d'achat, Historique), extrait de compte exportable. Règles : `packages/domaine` (`achats/achats_v2.dart`).

String _m(Object? v) => money(v, avecDevise: false);
String _date(Object? v) {
  final d = DateTime.tryParse('${v ?? ''}');
  return d == null ? '' : dateFR(d);
}

const _mono = TextStyle(fontFamily: 'LiberationMono', color: JetonsShell.slate800, fontSize: 12, height: 16 / 12);

/// Les champs AJOUTÉS au formulaire du fournisseur : identité fiscale (IFU, RCCM), coordonnées, domiciliation bancaire, délai de règlement, AIB, statut.
final champsFournisseurV2 = <ChampDef>[
  const ChampDef.section('Identité & fiscalité'),
  ChampDef(
      nom: 'ifu',
      libelle: 'IFU',
      aide: 'Facultatif. Treize chiffres s’il est saisi.',
      valider: (v, _) => achIfu(v).isEmpty || achIfu(v).length == 13 ? null : 'Un IFU compte treize chiffres (${achIfu(v).length} saisi(s)).'),
  const ChampDef(nom: 'rccm', libelle: 'RCCM'),
  const ChampDef(nom: 'adresse', libelle: 'Adresse', col: ColChamp.plein),
  const ChampDef(nom: 'courriel', libelle: 'Courriel', type: TypeChamp.email),
  const ChampDef(nom: 'delaiReglement', libelle: 'Délai de règlement (jours)', type: TypeChamp.nombre, aide: 'Sert à proposer l’échéance d’une facture. Vide : aucune échéance n’est proposée.'),
  const ChampDef(nom: 'banque', libelle: 'Banque'),
  const ChampDef(nom: 'rib', libelle: 'RIB'),
  const ChampDef(nom: 'assujettiAib', libelle: 'Assujetti à l’AIB (retenue à la source sur ses factures)', type: TypeChamp.case_, col: ColChamp.plein),
  ChampDef(nom: 'statutFournisseur', libelle: 'Statut', type: TypeChamp.select, options: [for (final s in achStatutsFournisseur) OptionChamp(s.$1, s.$2)]),
];

/// Ce que le formulaire écrit : les champs d'origine et ceux de cette vague ; un refus du domaine (IFU, délai) rend le formulaire « en erreur ».
Fiche versFicheFournisseur(Map<String, Object?> saisie) {
  try {
    return achValeursFournisseur(saisie);
  } on AchRefus catch (e) {
    throw FormulaireInvalide([e.code]);
  }
}

/// Les filtres de l'annuaire : catégorie (le type), assujetti à l'AIB, statut. La raison sociale et l'IFU se cherchent dans la barre de recherche.
/// [fiches] (08/12/2026) : l'annuaire passe ses fournisseurs pour le filtre « Ville » (valeurs distinctes des fiches) ; sans fiches, pas de filtre « Ville ».
List<FiltreTableau> filtresFournisseurs([Iterable<Fiche> fiches = const []]) => [
      FiltreTableau(nom: 'type', libelle: 'Catégorie', options: [for (final t in typesFournisseur) OptionChamp(t)]),
      filtreCalcule('assujettiAib', 'AIB', const [('oui', 'Assujetti à l’AIB'), ('non', 'Non assujetti')], (f) => achAssujettiAib(f) ? 'oui' : 'non'),
      filtreCalcule('statutFournisseur', 'Statut', achStatutsFournisseur, achStatutFournisseur),
      if (fiches.any((f) => '${f['ville'] ?? ''}'.trim().isNotEmpty)) filtreDistinct('ville', 'Ville', fiches),
    ];

/// Les colonnes ajoutées à l'annuaire.
List<ColonneTableau> colonnesFournisseursV2() => [
      ColonneTableau(cle: 'ifu', libelle: 'IFU', sansCoupure: true, texte: (f) => '${f['ifu'] ?? ''}', rendu: (_, f) => Text('${f['ifu'] ?? ''}', style: _mono)),
      ColonneTableau(
          cle: 'assujettiAib',
          libelle: 'AIB',
          valeur: (f) => achAssujettiAib(f) ? 'oui' : 'non',
          texte: (f) => achAssujettiAib(f) ? 'Assujetti' : 'Non assujetti',
          rendu: (_, f) => achAssujettiAib(f) ? const BadgeSigh('Assujetti', ton: TonSigh.info) : const Text('—', style: TextStyle(color: JetonsShell.slate400))),
      ColonneTableau(
          cle: 'statutFournisseur',
          libelle: 'Statut',
          valeur: achStatutFournisseur,
          texte: (f) => achLibelleStatutFournisseur(achStatutFournisseur(f)),
          rendu: (_, f) => BadgeSigh(achLibelleStatutFournisseur(achStatutFournisseur(f)), ton: achStatutFournisseur(f) == 'suspendu' ? TonSigh.danger : TonSigh.succes)),
    ];

/// L'ONGLET « SOLDES » : par fournisseur, les achats de la période, ce qui en est payé, et l'encours (reste dû de toutes ses factures). Le tableau s'exporte
/// (« Exporter ») et s'imprime comme tous les tableaux ; ses totaux sont au-dessus.
class SoldesFournisseurs extends StatefulWidget {
  const SoldesFournisseurs({super.key});
  @override
  State<SoldesFournisseurs> createState() => _EtatSoldes();
}

class _EtatSoldes extends State<SoldesFournisseurs> {
  late final ControleurFormulaire _f;

  @override
  void initState() {
    super.initState();
    _f = ControleurFormulaire([
      ChampDef(nom: 'periode', libelle: 'Période des achats', type: TypeChamp.select, options: [
        for (final p in tbPeriodes)
          if (p.$1 != 'perso') OptionChamp(p.$1, p.$2)
      ]),
    ], {
      'periode': 'annee'
    })
      ..addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _f.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final factures = c.magasin.collection('facturesFournisseurs');
    final fournisseurs = c.magasin.collection('fournisseurs');
    return ListenableBuilder(
        listenable: Listenable.merge([factures, fournisseurs]),
        builder: (context, _) {
          final b = pilBornesPeriode('${_f['periode'] ?? ''}', c.aujourdhui);
          final rows = achSoldesFournisseurs(fournisseurs: fournisseurs.actives, factures: factures.actives, du: b?.$1 ?? '', au: b?.$2 ?? '');
          num somme(String k) => rows.fold<num>(0, (a, r) => a + (r[k] as num));
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(width: 320, child: FormulaireSigh(controleur: _f)),
            const SizedBox(height: 12),
            KpiGrilleSigh(colonnes: 3, kpis: [
              KpiSigh(libelle: 'Achats de la période', valeur: money(somme('achats')), icone: LucideIcons.shoppingCart, ton: TonSigh.info),
              KpiSigh(libelle: 'Payé sur ces achats', valeur: money(somme('paye')), icone: LucideIcons.circleCheck, ton: TonSigh.succes),
              KpiSigh(libelle: 'Encours fournisseurs', valeur: money(somme('encours')), icone: LucideIcons.wallet, ton: TonSigh.attention),
            ]),
            const SizedBox(height: 16),
            TableauSigh(
              key: const Key('fournisseurs:soldes'),
              titre: 'Soldes des fournisseurs',
              lignes: rows,
              triInitial: 'encours',
              sensInitial: 'desc',
              nomExport: 'soldes-fournisseurs',
              proposerImport: false,
              filtres: filtresFournisseurs(),
              colonnes: [
                ColonneTableau(cle: 'code', libelle: 'Code', sansCoupure: true, texte: (f) => '${f['code'] ?? ''}', rendu: (_, f) => Text('${f['code'] ?? ''}', style: _mono)),
                const ColonneTableau(cle: 'nom', libelle: 'Raison sociale'),
                ColonneTableau(cle: 'ifu', libelle: 'IFU', sansCoupure: true, texte: (f) => '${f['ifu'] ?? ''}'),
                const ColonneTableau(cle: 'nbFactures', libelle: 'Factures', droite: true),
                ColonneTableau(cle: 'achats', libelle: 'Achats de la période', droite: true, texte: (f) => _m(f['achats'])),
                ColonneTableau(cle: 'paye', libelle: 'Payé', droite: true, texte: (f) => _m(f['paye'])),
                ColonneTableau(
                    cle: 'encours',
                    libelle: 'Encours',
                    droite: true,
                    texte: (f) => _m(f['encours']),
                    rendu: (_, f) => Text(_m(f['encours']), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: (f['encours'] as num) > 0 ? JetonsShell.warning600 : JetonsShell.slate700))),
              ],
            ),
          ]);
        });
  }
}

/// L'extrait de compte imprimé : solde à l'ouverture, pièces de la période, solde dû ; totaux refaits depuis les lignes imprimées.
PieceA4 pieceExtraitCompte(Fiche f, ({num ouverture, List<Fiche> lignes, num debit, num credit, num solde}) x,
        {required String compte, required String periode, required String utilisateur, required DateTime edite, required String reference}) =>
    PieceA4(
      titre: 'Extrait de compte fournisseur',
      sousTitre: '${f['nom']} — $periode',
      reference: reference,
      utilisateur: utilisateur,
      edite: edite,
      cartouche: [
        ('Code', '${f['code']}'),
        ('Raison sociale', '${f['nom']}'),
        ('IFU', '${f['ifu'] ?? ''}'.isEmpty ? '—' : '${f['ifu']}'),
        ('Compte', compte),
        ('Solde à l’ouverture', money(x.ouverture)),
        ('Solde dû', money(x.solde)),
      ],
      blocs: [
        if (x.lignes.isEmpty)
          const BlocTexte('Aucune pièce sur la période.', italique: true)
        else
          BlocTableau(TableauEtat(colonnes: [
            ColonneEtat(libelle: 'Date', valeur: (l) => _date(l['date'])),
            ColonneEtat(libelle: 'Pièce', valeur: (l) => l['reference']),
            ColonneEtat(libelle: 'Libellé', valeur: (l) => l['libelle']),
            ColonneEtat(libelle: 'Débit', valeur: (l) => _m(l['debit']), droite: true, somme: (l) => l['debit'] as num),
            ColonneEtat(libelle: 'Crédit', valeur: (l) => _m(l['credit']), droite: true, somme: (l) => l['credit'] as num),
            ColonneEtat(libelle: 'Solde dû', valeur: (l) => _m(l['solde']), droite: true),
          ], lignes: x.lignes)),
      ],
      signatures: const [Signature('Le Comptable', qualite: PaiQualite.comptable)],
    );

/// LA FICHE DU FOURNISSEUR en trois onglets. [origine] : la fiche d'origine (ses indicateurs et l'historique de ses commandes), reprise telle quelle en tête du
/// premier onglet.
class FicheFournisseurOnglets extends StatelessWidget {
  const FicheFournisseurOnglets({super.key, required this.fournisseur, required this.origine});
  final Fiche fournisseur;
  final Widget origine;

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final f = fournisseur;
    final code = '${f['code']}';
    final m = c.magasin;
    final commandes = [for (final x in m.collection('commandes').actives) if ('${x['fournisseur']}' == code) x];
    final livraisons = [for (final x in m.collection('livraisons').actives) if ('${x['fournisseur']}' == code) x];
    final factures = [for (final x in m.collection('facturesFournisseurs').actives) if ('${x['fournisseur']}' == code) x];
    final catalogue = achCatalogueFournisseur(code, commandes: commandes, livraisons: livraisons);
    final extrait = achExtraitCompte(code: code, factures: factures);
    final compte = compteFournisseurAchats(c, null);
    return OngletsSigh(onglets: [
      OngletDef(
          id: 'identite',
          libelle: 'Identité & fiscalité',
          construire: (_) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                DescListeSigh([
                  ('RCCM', '${f['rccm'] ?? ''}'.isEmpty ? '—' : f['rccm']),
                  ('Courriel', '${f['courriel'] ?? ''}'.isEmpty ? '—' : f['courriel']),
                  ('RIB', '${f['rib'] ?? ''}'.isEmpty ? '—' : '${'${f['banque'] ?? ''}'.isEmpty ? '' : '${f['banque']} — '}${f['rib']}'),
                  ('Délai de règlement', f['delaiReglement'] == null ? '—' : '${f['delaiReglement']} jours'),
                  ('AIB', achAssujettiAib(f) ? const BadgeSigh('Assujetti à l’AIB', ton: TonSigh.info) : 'Non assujetti'),
                  ('Statut', BadgeSigh(achLibelleStatutFournisseur(achStatutFournisseur(f)), ton: achStatutFournisseur(f) == 'suspendu' ? TonSigh.danger : TonSigh.succes)),
                ]),
                const SizedBox(height: 16),
                origine,
              ])),
      OngletDef(
          id: 'catalogue',
          libelle: 'Catalogue & derniers prix d’achat',
          compte: catalogue.length,
          construire: (_) => catalogue.isEmpty
              ? const VideSigh('Aucun article commandé ni reçu de ce fournisseur.', icone: LucideIcons.package)
              : MiniTableauSigh(colonnes: [
                  ColonneMini('Article', (x) => '${x['produit']}'),
                  ColonneMini('Dernier prix d’achat', (x) => _m(x['dernierPrix']), droite: true),
                  ColonneMini('Date', (x) => _date(x['date'])),
                  ColonneMini('Pièce', (x) => '${x['source']} ${x['piece']}'),
                  ColonneMini('Reçu', (x) => qte(x['quantiteRecue']), droite: true),
                ], lignes: catalogue)),
      OngletDef(
          id: 'historique',
          libelle: 'Historique',
          construire: (_) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                KpiGrilleSigh(colonnes: 2, kpis: [
                  KpiSigh(libelle: 'Solde dû (compte $compte)', valeur: money(extrait.solde), icone: LucideIcons.wallet, ton: extrait.solde > 0 ? TonSigh.attention : TonSigh.succes),
                  KpiSigh(libelle: 'Bons de commande / de livraison / factures', valeur: '${commandes.length} / ${livraisons.length} / ${factures.length}', icone: LucideIcons.files),
                ]),
                intertitre('Extrait de compte'),
                TableauSigh(
                  key: const Key('fournisseur:extrait'),
                  lignes: extrait.lignes,
                  recherche: false,
                  proposerImport: false,
                  taillePage: 10,
                  nomExport: 'extrait-compte-$code',
                  messageVide: 'Aucune facture, aucun règlement : le compte est vide.',
                  filtres: [filtrePeriodeAchats(c)],
                  actions: [
                    BoutonSigh(
                        libelle: 'Imprimer l’extrait',
                        icone: LucideIcons.printer,
                        taille: TailleBouton.sm,
                        variante: VarianteBouton.secondaire,
                        onPressed: () => afficherApercu(
                            context,
                            pieceExtraitCompte(f, extrait,
                                compte: compte,
                                periode: 'toutes les pièces',
                                utilisateur: acteur(c).nom,
                                edite: c.aujourdhui,
                                reference: PieceA4.reference_(c.aujourdhui, ImpressionPoste.prochainNumero())))),
                  ],
                  colonnes: [
                    ColonneTableau(cle: 'date', libelle: 'Date', sansCoupure: true, texte: (l) => _date(l['date'])),
                    const ColonneTableau(cle: 'nature', libelle: 'Nature'),
                    ColonneTableau(cle: 'reference', libelle: 'Pièce', sansCoupure: true, texte: (l) => '${l['reference'] ?? ''}'),
                    ColonneTableau(cle: 'debit', libelle: 'Débit', droite: true, texte: (l) => _m(l['debit'])),
                    ColonneTableau(cle: 'credit', libelle: 'Crédit', droite: true, texte: (l) => _m(l['credit'])),
                    ColonneTableau(cle: 'solde', libelle: 'Solde dû', droite: true, texte: (l) => _m(l['solde'])),
                  ],
                ),
                intertitre('Bons de commande'),
                MiniTableauSigh(colonnes: [
                  ColonneMini('N°', (x) => commandeReferenceAffichee(x['reference'])),
                  ColonneMini('Date', (x) => _date(x['date'])),
                  ColonneMini('Montant', (x) => _m(x['montant']), droite: true),
                  ColonneMini('Statut', (x) => libelleCommande(x['statutCommande'])),
                ], lignes: trierPar(commandes, (x) => x['date'], descendant: true)),
                intertitre('Bons de livraison et réceptions'),
                MiniTableauSigh(colonnes: [
                  ColonneMini('N° BL', (x) => '${x['reference']}'),
                  ColonneMini('Commande', (x) => '${x['commandeRef'] ?? ''}'),
                  ColonneMini('Date', (x) => _date(x['date'])),
                  ColonneMini('Montant reçu', (x) => _m(x['montant']), droite: true),
                  ColonneMini('Statut', (x) => achLibelleStatutBL(achStatutBL(x))),
                ], lignes: trierPar(livraisons, (x) => x['date'], descendant: true)),
                intertitre('Factures et règlements'),
                MiniTableauSigh(colonnes: [
                  ColonneMini('N° interne', (x) => '${x['reference']}'),
                  ColonneMini('N° facture', (x) => '${x['numeroFournisseur'] ?? ''}'),
                  ColonneMini('Date', (x) => _date(x['date'])),
                  ColonneMini('Net à payer', (x) => _m(achTotauxFacture(x).netAPayer), droite: true),
                  ColonneMini('Réglé', (x) => _m(achTotauxFacture(x).regle), droite: true),
                  ColonneMini('Reste', (x) => _m(achTotauxFacture(x).reste), droite: true),
                ], lignes: trierPar(factures, (x) => x['date'], descendant: true)),
              ])),
    ]);
  }
}
