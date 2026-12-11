import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../kit/validation_poste.dart';
import '../../shell/contexte_ecran.dart';
import '../../donnees/tarifs_poste.dart';
import '../m10/rhf_complements.dart' show rhfPrimesPourPaie;
import 'filtres_tableau_bord.dart';
import 'pil_commun.dart';

/// Le pilotage de GESTION : m10-cout-agent (coût global d'un agent), m12-rentabilite-groupes (recettes et charges par groupe) et m12-tableau-decisionnel
/// (la grille objectif fixé / réel atteint). Les règles vivent dans `pilotage/pil_stats.dart` et `pil_tableaux.dart` du domaine, rejouées sur les vecteurs
/// des écrans réels de la maquette.

// =====================================================================================================================================================
// m10-cout-agent
// =====================================================================================================================================================

/// `m10-cout-agent` — « Coût global de l'agent » : DEUX colonnes à ne JAMAIS additionner — le coût employeur (brut + CNSS patronale 16,4 % + VPS 4 %) et les
/// retenues de l'agent (CNSS ouvrière 3,6 %, ORTB), qui sortent de SON salaire, pas de la caisse de la clinique. L'ITS, progressif, se lit sur le bulletin :
/// le recalculer ici créerait une seconde vérité. Cet écran LIT, il ne génère pas la paie (M11).
class EcranCoutAgent extends StatefulWidget with EcranMaquette {
  const EcranCoutAgent({super.key});

  @override
  String get titre => 'Coût global de l’agent';

  @override
  String get description => 'Ce que coûte un agent à l’établissement — salaire et charges patronales — et l’historique de ses paies.';

  @override
  String get regle =>
      'Deux colonnes à ne jamais additionner : le coût employeur (brut + CNSS patronale 16,4 % + VPS 4 %) et les retenues de l’agent (CNSS ouvrière 3,6 %, ORTB), qui sortent de SON salaire, pas de la caisse de la clinique. L’ITS, progressif, se lit sur le bulletin — le recalculer ici créerait une seconde vérité.';

  @override
  State<EcranCoutAgent> createState() => _EtatCoutAgent();
}

class _EtatCoutAgent extends State<EcranCoutAgent> {
  ControleurFormulaire? _f;

  @override
  void dispose() {
    _f?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final agents = trierPar(pilActives(c, 'personnel'), (a) => a['nomComplet']);
    _f ??= ControleurFormulaire([
      ChampDef(nom: 'agent', libelle: 'Agent', type: TypeChamp.select, recherche: true, options: [
        const OptionChamp('', '— Choisir un agent —'),
        for (final a in agents) OptionChamp('${a['id']}', '${a['nomComplet']} — ${a['poste'] ?? ''}'),
      ]),
      const ChampDef(nom: 'du', libelle: 'Paies du', type: TypeChamp.date),
      const ChampDef(nom: 'au', libelle: 'au', type: TypeChamp.date),
    ]);
    final f = _f!;
    return ListenableBuilder(
      listenable: Listenable.merge([pilEcoute(c, ['personnel', 'bulletins', 'avances', rh2ColLotsPrimes, colBonsPersonnel]), f]),
      builder: (context, _) {
        Fiche? a;
        for (final x in agents) {
          if ('${x['id']}' == '${f['agent']}') a = x;
        }
        // Deux onglets (10/12/2026) : le coût d'UN agent (l'écran d'avant, inchangé) et la vue d'ensemble filtrée et exportable de TOUS les agents.
        return OngletsSigh(onglets: [
          OngletDef(
              id: 'agent',
              libelle: 'Par agent',
              construire: (_) => pilPile([
                    CarteSigh(
                        child: LayoutBuilder(builder: (_, k) {
                      final large = k.maxWidth >= 640;
                      return Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.end, children: [
                        SizedBox(width: large ? (k.maxWidth - 24 - 24) * 0.5 : k.maxWidth, child: PilChamp(f, 'agent')),
                        SizedBox(width: 200, child: PilChamp(f, 'du')),
                        SizedBox(width: 200, child: PilChamp(f, 'au')),
                      ]);
                    })),
                    if (a == null)
                      const CarteSigh(child: VideSigh('Choisir un agent pour lire son coût global et l’historique de ses paies.', icone: LucideIcons.user))
                    else
                      ..._corps(c, a, pilBorne(f, 'du'), pilBorne(f, 'au')),
                  ])),
          OngletDef(id: 'tous', libelle: 'Tous les agents (filtres et export)', construire: (_) => _vueEnsemble(c)),
        ]);
      },
    );
  }

  /// LA VUE D'ENSEMBLE FILTRÉE ET EXPORTABLE (décision de l'utilisateur du 10/12/2026) : le coût de TOUS les agents retenus par les filtres avancés (période des paies, service,
  /// fonction, catégorie), avec « Exporter » (Excel) et « Imprimer » (aperçu, enregistré en PDF) du bandeau commun des tableaux de bord : deux gestes réservés, absents sans
  /// le droit ; journalisés (RG-12). Les montants sont ceux du moteur (`pilCoutAgent`) : rien n'est recalculé ici ; un agent sans salaire de base est dit « non calculable ».
  Widget _vueEnsemble(ContexteEcran c) => FiltresTableauBord(
        nom: 'cout-global-agents',
        titre: 'Coût global des agents',
        libellePeriode: 'Période des paies',
        ecoute: pilEcoute(c, ['personnel', 'bulletins']),
        axes: (c) {
          final tous = pilActives(c, 'personnel');
          return [
            tbChoix('service', 'Service', 'Tous les services', tbDistincts(tous, 'service')),
            tbChoix('fonction', 'Fonction', 'Toutes les fonctions', tbDistincts(tous, 'fonction'), etiquette: tbLibelleCode),
            tbChoix('categorie', 'Catégorie', 'Toutes les catégories', tbDistincts(tous, 'categorie')),
          ];
        },
        construire: (context, fl, sortie) {
          final taux = PaiTauxPaie.aLaDate(c.magasin.collection(parCollectionParametres).toutes, c.aujourdhui);
          final ortb = PaiParametresOrtb.aLaDate(c.aujourdhui, obligations: c.magasin.collection('obligationsFiscales').toutes, historique: c.magasin.collection('historiqueObligations').toutes);
          final bulletins = pilActives(c, 'bulletins');
          final lignes = <Fiche>[];
          num cout = 0, brut = 0, net = 0;
          var nonCalculables = 0;
          for (final a in trierPar(pilActives(c, 'personnel'), (a) => a['nomComplet'])) {
            if (!(fl.egal('service', a['service']) && fl.egal('fonction', a['fonction']) && fl.egal('categorie', a['categorie']))) continue;
            if (!pilCoutAgentCalculable(a)) {
              nonCalculables++;
              lignes.add({'agent': a['nomComplet'], 'service': a['service'], 'fonction': a['fonction'], 'cout': null, 'paies': 0, 'brut': null, 'net': null});
              continue;
            }
            final r = pilCoutAgent(a, bulletins, fl.du, fl.au, taux: taux, ortb: ortb);
            final b = r.bulletins.fold<num>(0, (s, x) => s + x.$2), n = r.bulletins.fold<num>(0, (s, x) => s + x.$3);
            cout += r.coutMensuel;
            brut += b;
            net += n;
            lignes.add({'agent': a['nomComplet'], 'service': a['service'], 'fonction': a['fonction'], 'cout': r.coutMensuel, 'paies': r.bulletins.length, 'brut': b, 'net': n});
          }
          String mt(Object? v) => v is num ? money(v, avecDevise: false) : 'non calculable';
          for (final l in lignes) {
            sortie.ligne('Agent', l['agent'], mt(l['cout']), serie: 'Coût employeur mensuel');
          }
          return pilPile([
            KpiGrilleSigh(colonnes: 4, kpis: sortie.kpis([
              KpiSigh(libelle: 'Agents retenus', valeur: nombre(lignes.length), icone: LucideIcons.users, ton: TonSigh.navy, indice: nonCalculables > 0 ? '$nonCalculables non calculable(s)' : null),
              KpiSigh(libelle: 'Coût employeur mensuel', valeur: money(cout), icone: LucideIcons.building2, ton: TonSigh.info),
              KpiSigh(libelle: 'Brut versé sur la période', valeur: money(brut), icone: LucideIcons.wallet, ton: TonSigh.succes),
              KpiSigh(libelle: 'Net payé sur la période', valeur: money(net), icone: LucideIcons.handCoins, ton: TonSigh.neutre),
            ])),
            TableauSigh(
              titre: 'Coût global par agent',
              nomExport: 'cout-global-agents',
              taillePage: 15,
              messageVide: 'Aucun agent ne correspond aux filtres.',
              lignes: lignes,
              colonnes: [
                const ColonneTableau(cle: 'agent', libelle: 'Agent'),
                const ColonneTableau(cle: 'service', libelle: 'Service'),
                ColonneTableau(cle: 'fonction', libelle: 'Fonction', texte: (l) => tbLibelleCode('${l['fonction'] ?? ''}')),
                ColonneTableau(cle: 'cout', libelle: 'Coût employeur mensuel', droite: true, texte: (l) => mt(l['cout'])),
                ColonneTableau(cle: 'paies', libelle: 'Paies', droite: true, texte: (l) => nombre(l['paies'] ?? 0)),
                ColonneTableau(cle: 'brut', libelle: 'Brut versé', droite: true, texte: (l) => mt(l['brut'])),
                ColonneTableau(cle: 'net', libelle: 'Net payé', droite: true, texte: (l) => mt(l['net'])),
              ],
            ),
          ]);
        },
      );

  List<Widget> _corps(ContexteEcran c, Fiche a, String du, String au) {
    if (!pilCoutAgentCalculable(a)) return [pilNote(pilCoutAgentNonCalculable(a), icone: LucideIcons.wallet)];
    // UNE SEULE SOURCE (lot 1) : les taux datés de la paie et la fiche ORTB-PARAMETRES EN VIGUEUR aujourd'hui, celles que lit le moteur de paie.
    final r = pilCoutAgent(a, pilActives(c, 'bulletins'), du, au,
        taux: PaiTauxPaie.aLaDate(c.magasin.collection(parCollectionParametres).toutes, c.aujourdhui),
        ortb: PaiParametresOrtb.aLaDate(c.aujourdhui, obligations: c.magasin.collection('obligationsFiscales').toutes, historique: c.magasin.collection('historiqueObligations').toutes));
    final note = pilNoteAvances(pilActives(c, 'avances'), a);
    // Relevé du 07/12/2026 : le coût GLOBAL du mois (borne « au », à défaut le mois courant) = coût employeur + primes du lot validé + consommation M10.
    final mois = (au.length >= 7 ? au : iso(c.aujourdhui)).substring(0, 7);
    final primes = rhfPrimesPourPaie(c.magasin, mois, employeId: a['id']);
    final global = pilKpisCoutGlobal(
        coutEmployeur: r.coutMensuel,
        primes: primes.lignes.fold<num>(0, (s, l) => s + l.montant),
        primesValidees: primes.valide,
        consommation: pilConsommationM10Mois(pilActives(c, colBonsPersonnel), agentId: a['id'], mois: mois),
        mois: mois);
    return [
      pilKpis(r.vue.kpis, const [LucideIcons.wallet, LucideIcons.building2, LucideIcons.calendar, LucideIcons.radio]),
      CarteSigh(titre: 'Coût global du mois', child: pilKpis(global, const [LucideIcons.building2, LucideIcons.award, LucideIcons.pill, LucideIcons.sigma])),
      CarteSigh(titre: 'Composition mensuelle', sansRemplissage: true, child: pilMiniTable(r.vue.tables[0], aGauche: const [0, 1])),
      TableauSigh(
        titre: 'Historique des paies — ${a['nomComplet']}',
        taillePage: 12,
        nomExport: 'historique-paies',
        messageVide:
            'Aucun bulletin émis pour cet agent : la paie se génère à l’écran « Calcul de la paie » (M11). Cet écran LIT, il ne génère pas.',
        lignes: [for (final b in r.bulletins) {'periode': b.$1, 'brut': b.$2, 'net': b.$3}],
        colonnes: [
          const ColonneTableau(cle: 'periode', libelle: 'Période'),
          ColonneTableau(cle: 'brut', libelle: 'Brut', droite: true, texte: (l) => money(l['brut'], avecDevise: false)),
          ColonneTableau(cle: 'net', libelle: 'Net payé', droite: true, texte: (l) => money(l['net'], avecDevise: false)),
        ],
      ),
      if (note != null) pilNote(note, icone: LucideIcons.handCoins),
    ];
  }
}

// =====================================================================================================================================================
// m12-rentabilite-groupes
// =====================================================================================================================================================

/// `m12-rentabilite-groupes` — « Recettes & charges par groupe » : les recettes se lisent par groupe de prestation (lignes payables), les charges par centre
/// de coûts (écritures VALIDÉES de classe 6). Le rapprochement centre → groupe est ARRÊTÉ (01/09/2026), affiché centre par centre, contestable ligne à ligne.
/// Les charges TRANSVERSES (administration, entretien, ambulance) ne sont pas ventilées : les répartir exigerait une clé qu'aucun document ne donne.
class EcranRentabiliteGroupes extends StatefulWidget with EcranMaquette {
  const EcranRentabiliteGroupes({super.key});

  @override
  String get titre => 'Recettes & charges par groupe';

  @override
  String get description =>
      'Recettes par groupe de prestation, charges par centre de coûts, et le bénéfice brut par groupe — rapprochement arrêté.';

  @override
  String get regle =>
      'Les recettes se lisent par groupe de prestation (les catégories des lignes payables) ; les charges par centre de coûts (écritures VALIDÉES de classe 6). Le rapprochement centre → groupe s’affiche centre par centre, contestable ligne à ligne. Les charges transverses (administration, entretien, ambulance) ne sont pas ventilées : les répartir exigerait une clé qu’aucun document ne donne — le bénéfice brut se lit AVANT elles. Les deux colonnes viennent de DEUX registres : les recettes des lignes de facture (M8), les charges du journal (M12). Ils ne se calibrent pas l’un sur l’autre, et le jeu de démonstration en porte la marque — c’est la RÉPARTITION entre groupes qui s’y lit, pas le résultat de l’exercice, qui se lit au compte de résultat.';

  @override
  State<EcranRentabiliteGroupes> createState() => _EtatRentabilite();
}

class _EtatRentabilite extends State<EcranRentabiliteGroupes> {
  final ControleurFormulaire _f = pilControleurPlage();

  @override
  void dispose() {
    _f.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([pilEcoute(c, ['factures', 'ecritures', 'centresCouts', 'tarifs']), _f]),
      builder: (context, _) {
        final r = pilRentabilite(
            factures: pilActives(c, 'factures'),
            ecritures: pilActives(c, 'ecritures'),
            centresCouts: pilToutes(c, 'centresCouts'),
            secteurParCode: secteursDesActes(TarifsPoste.actesPourSecteurs(c.magasin)),
            du: pilBorne(_f, 'du'),
            au: pilBorne(_f, 'au'));
        final v = r.vue;
        return pilPile([
          pilBandeauPlage(_f),
          pilKpis(v.kpis, const [LucideIcons.receipt, LucideIcons.wallet, LucideIcons.scale, LucideIcons.fileQuestion]),
          pilCarteTable(v.tables[0], titre: 'Recettes par groupe de prestation'),
          pilCarteTable(v.tables[1],
              titre: 'Rapprochement ARRÊTÉ le 01/09/2026 — centre par centre, contestable ligne à ligne', vide: 'Aucune charge validée sur la période.'),
          CarteSigh(
              titre: 'Bénéfice brut par groupe — avant charges transverses',
              child: pilPile([
                pilMiniTable(v.tables[2]),
                pilNote(v.notes.first, icone: LucideIcons.scale),
              ])),
          pilSource('Lignes payables des factures et écritures validées du magasin.'),
        ]);
      },
    );
  }
}

// =====================================================================================================================================================
// m12-tableau-decisionnel
// =====================================================================================================================================================

/// `m12-tableau-decisionnel` — « Tableau de bord décisionnel » : objectif fixé face au réel atteint, sur quatre axes (BFR_TABLEAU.txt §2.B). AUCUN OBJECTIF
/// N'EST DOCUMENTÉ : les huit cibles sont des PROPOSITIONS, marquées à valider ; corriger une cible l'ARRÊTE (la mention tombe, la date et l'auteur sont
/// portés). `sens` dit de quel côté se trouve la réussite. « Non calculable » n'est pas zéro.
class EcranTableauDecisionnel extends StatelessWidget with EcranMaquette {
  const EcranTableauDecisionnel({super.key});

  @override
  String get titre => 'Tableau de bord décisionnel';

  @override
  String get description =>
      'Objectif fixé face au réel atteint, sur quatre axes : trésorerie et BFR, activité clinique, logistique et pharmacie, performance administrative.';

  @override
  String get regle =>
      'Les cibles ne sont pas documentées : aucun document de cadrage n’en fixe. Elles sont proposées, arrêtées par la Direction ou l’administrateur, et corrigeables à l’onglet « Objectifs & seuils ». Un indicateur dont la donnée manque affiche « non calculable » — jamais un zéro, qui se lirait comme un échec.';

  @override
  List<Widget> actionsEntete(BuildContext context) => [
        BoutonSigh(
            libelle: 'Détail du BFR',
            icone: LucideIcons.scale,
            variante: VarianteBouton.secondaire,
            onPressed: () => ContexteEcran.of(context).aller('m12-bfr')),
        BoutonSigh(
            libelle: 'Coût à l’activité',
            icone: LucideIcons.calculator,
            variante: VarianteBouton.secondaire,
            onPressed: () => ContexteEcran.of(context).aller('m12-cout-activite')),
      ];

  @override
  Widget build(BuildContext context) => OngletsSigh(onglets: [
        OngletDef(id: 'grille', libelle: 'Grille objectif / réel', construire: (ctx) => const _GrilleObjectifReel()),
        OngletDef(id: 'objectifs', libelle: 'Objectifs & seuils', construire: (ctx) => const _ObjectifsSeuils()),
      ]);
}

const _registresPilotage = ['factures', 'produits', 'facturesFournisseurs', 'mouvements', 'admissions', 'facturesMere', 'objectifsPilotage', 'assureurs'];

/// L'HORIZON d'observation du tableau décisionnel (relevé du 07/12/2026) : 3, 6 ou 12 mois glissants ; partagé par la grille et l'impression. `null` (à
/// l'ouverture) : la période paramétrée `comptabilite.periodeBfrJours`, jamais une constante.
final ValueNotifier<String?> _horizonMois = ValueNotifier<String?>(null);

/// Les horizons : les périodicités de la Direction (trimestre, semestre, année), en fenêtre GLISSANTE de même longueur.
final List<(String, String)> _horizons = [for (final p in pilPeriodicitesDa) if (const {'trimestre', 'semestre', 'annee'}.contains(p.$1)) (p.$1, '${p.$2} glissant${p.$1 == 'annee' ? 'e' : ''}')];

/// Les jours de l'horizon choisi (la longueur de la période calendaire qui contient [auj]) ; `null` : la période paramétrée.
int? _horizonJours(DateTime auj) {
  final n = _horizonMois.value;
  if (n == null) return null;
  final b = pilBornesDa(n, auj);
  return b.fin.difference(b.debut).inDays + 1;
}

// Relevé du 07/12/2026 : le reste dû RÉEL des compagnies (factures à la compagnie lues) et le stock au PAMP.
List<PilIndicateur> _indicateurs(ContexteEcran c) => pilIndicateurs(
    factures: pilActives(c, 'factures'),
    produits: pilActives(c, 'produits'),
    facturesFournisseurs: pilActives(c, 'facturesFournisseurs'),
    mouvements: pilActives(c, 'mouvements'),
    admissions: pilActives(c, 'admissions'),
    facturesMere: pilActives(c, 'facturesMere'),
    objectifs: pilActives(c, 'objectifsPilotage'),
    auj: c.aujourdhui,
    jours: _horizonJours(c.aujourdhui),
    resteDuReel: true);

CpcBfr _bfr(ContexteEcran c) => cpcBfr(
    factures: pilActives(c, 'factures'),
    produits: pilActives(c, 'produits'),
    facturesFournisseurs: pilActives(c, 'facturesFournisseurs'),
    meres: pilActives(c, 'facturesMere'),
    auj: c.aujourdhui,
    jours: _horizonJours(c.aujourdhui));

class _GrilleObjectifReel extends StatelessWidget {
  const _GrilleObjectifReel();

  void _imprimer(BuildContext ctx, ContexteEcran c, List<PilIndicateur> ind, CpcBfr b) {
    afficherApercu(
        ctx,
        PieceA4(
          titre: 'Tableau de bord décisionnel',
          sousTitre: 'Objectif fixé / réel atteint — arrêté au ${dateFR(DateTime.parse(b.arrete))}',
          reference: PieceA4.reference_(c.aujourdhui, ImpressionPoste.prochainNumero()),
          utilisateur: acteur(c).nom,
          edite: c.aujourdhui,
          cartouche: [
            ('Besoin en fonds de roulement', money(b.bfr)),
            ('En-cours clients', money(b.creances)),
            ('Stocks', money(b.stocks)),
            ('Dettes fournisseurs', money(b.dettes)),
            ('Objectifs en alerte', nombre(ind.where((x) => x.etat == 'alerte').length)),
            ('Cibles non arbitrées', nombre(ind.where((x) => x.aValider).length)),
          ],
          blocs: [
            BlocTableau(TableauEtat(colonnes: [
              ColonneEtat(libelle: 'Axe', valeur: (r) => pilLibelleAxe(r['axe'])),
              ColonneEtat(libelle: 'Indicateur', valeur: (r) => '${r['label']}'),
              ColonneEtat(libelle: 'Objectif', valeur: (r) => '${r['objectif']}', droite: true),
              ColonneEtat(libelle: 'Réel atteint', valeur: (r) => '${r['reel']}', droite: true),
              ColonneEtat(libelle: 'État', valeur: (r) => '${r['etat']}'),
            ], lignes: [
              for (final x in ind)
                {
                  'axe': x.axe,
                  'label': x.label,
                  'objectif': '${pilObjectifTexte(x)}${x.aValider ? ' (à valider)' : ''}',
                  'reel': pilValeurIndicateur(x),
                  'etat': pilLibelleEtat(x.etat),
                }
            ])),
          ],
          signatures: const [Signature('La Direction', qualite: PaiQualite.direction)],
        ));
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([pilEcoute(c, _registresPilotage), _horizonMois]),
      builder: (context, _) {
        final ind = _indicateurs(c);
        final b = _bfr(c);
        final aValider = ind.where((x) => x.aValider).length;
        final k = pilCompteGrille(ind);
        final alertes = cpcAlertesRecouvrement(
            factures: pilActives(c, 'factures'), objectifs: pilActives(c, 'objectifsPilotage'), auj: c.aujourdhui, meres: pilActives(c, 'facturesMere'));
        final delaiPaiement = pilDelaiPaiementAssureurs(pilActives(c, 'facturesMere'));
        final noms = {for (final a in pilActives(c, 'assureurs')) '${a['code']}': '${a['nom']}'};
        return pilPile([
          if (aValider > 0)
            pilNote(
                '$aValider cible(s) en attente d’arbitrage de la Direction. Aucun document de cadrage ne fixe d’objectif de DSO, de taux d’occupation ou de rotation : les valeurs affichées sont des propositions. L’onglet « Objectifs & seuils » les corrige.',
                ton: TonSigh.attention,
                icone: LucideIcons.triangleAlert),
          pilKpis([
            PilKpi('Objectifs atteints', nombre(k.atteints), ton: 'succes'),
            PilKpi('Sous surveillance', nombre(k.vigilance), ton: 'attention'),
            PilKpi('Seuils franchis', nombre(k.alertes), ton: 'danger'),
            PilKpi('Non calculables', nombre(k.indisponibles), indice: k.indisponibles > 0 ? 'donnée manquante, jamais un zéro' : null),
          ], const [LucideIcons.checkCircle2, LucideIcons.eye, LucideIcons.siren, LucideIcons.circleHelp]),
          // Quatre cartes au plus par écran (Direction, 07/12/2026) : le délai de paiement des compagnies se lit dans la ligne de synthèse ; le choix de l'horizon vient après.
          SyntheseSigh(elements: [
            // Du dépôt du relevé au dernier règlement reçu, en moyenne.
            ('Délai de paiement des compagnies', delaiPaiement == null ? 'Non calculable' : '${nombre(delaiPaiement)} j'),
          ]),
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            const Text('Horizon :', style: TextStyle(color: JetonsShell.slate500, fontSize: 12, height: 16 / 12)),
            for (final h in _horizons)
              BoutonSigh(
                  key: Key('pil:horizon:${h.$1}'),
                  libelle: h.$2,
                  taille: TailleBouton.sm,
                  variante: _horizonMois.value == h.$1 ? VarianteBouton.primaire : VarianteBouton.secondaire,
                  onPressed: () => _horizonMois.value = h.$1),
          ]),
          pilNote(
              'Besoin en fonds de roulement au ${dateFR(DateTime.parse(b.arrete))} : ${money(b.bfr)}${b.bfrJours != null ? ', soit ${nombre(b.bfrJours)} jours de chiffre d’affaires' : ''}.',
              icone: LucideIcons.scale),
          // UNE CARTE PAR AXE — la grille du document : quatre postes différents les lisent.
          for (final axe in pilAxesPilotage)
            if (ind.any((x) => x.axe == axe.$1))
              CarteSigh(
                  titre: axe.$2,
                  sansRemplissage: true,
                  child: MiniTableauSigh(lignes: [
                    for (final x in ind.where((x) => x.axe == axe.$1)) {'x': x}
                  ], colonnes: [
                    ColonneMini('Indicateur', (r) => '', rendu: (r) {
                      final x = r['x'] as PilIndicateur;
                      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(x.label, style: const TextStyle(color: JetonsShell.slate700, fontSize: 14, height: 20 / 14)),
                        if (x.aide != null) Text(x.aide!, style: const TextStyle(color: JetonsShell.slate400, fontSize: 12, height: 16 / 12)),
                      ]);
                    }),
                    ColonneMini('Objectif', (r) => '', droite: true, rendu: (r) {
                      final x = r['x'] as PilIndicateur;
                      return Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(pilObjectifTexte(x), style: const TextStyle(color: JetonsShell.slate600, fontSize: 14, height: 20 / 14)),
                        if (x.aValider)
                          const Padding(
                              padding: EdgeInsets.only(left: 6),
                              child: Text('À VALIDER', style: TextStyle(color: JetonsShell.warning600, fontSize: 10, height: 1.3))),
                      ]);
                    }),
                    ColonneMini('Réel atteint', (r) => '', droite: true, rendu: (r) {
                      final x = r['x'] as PilIndicateur;
                      return Text(pilValeurIndicateur(x),
                          style: TextStyle(color: x.reel == null ? JetonsShell.slate400 : JetonsShell.slate700, fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600));
                    }),
                    ColonneMini('Écart', (r) => '', droite: true, rendu: (r) {
                      final x = r['x'] as PilIndicateur;
                      if (x.ecart == null) return const Text('—');
                      return Text(pilEcartTexte(x),
                          style: TextStyle(color: x.ecart! >= 0 ? JetonsShell.success600 : JetonsShell.danger600, fontSize: 14, height: 20 / 14));
                    }),
                    ColonneMini('État', (r) => '', rendu: (r) {
                      final x = r['x'] as PilIndicateur;
                      return BadgeSigh(pilLibelleEtat(x.etat), ton: pilTon(pilTonIndicateur(x.etat)));
                    }),
                  ])),
          if (alertes.isNotEmpty)
            TableauSigh(
              titre: 'Compagnies au-delà du seuil d’ancienneté',
              taillePage: 8,
              nomExport: 'alertes-recouvrement',
              triInitial: 'montant',
              sensInitial: 'desc',
              lignes: [for (final a in alertes) {'assureur': noms[a.assureur] ?? a.assureur, 'nb': a.nb, 'jours': a.jours, 'montant': a.montant}],
              colonnes: [
                const ColonneTableau(cle: 'assureur', libelle: 'Compagnie'),
                const ColonneTableau(cle: 'nb', libelle: 'Factures', droite: true),
                ColonneTableau(
                    cle: 'jours',
                    libelle: 'Ancienneté max.',
                    droite: true,
                    texte: (r) => '${r['jours']} j',
                    rendu: (_, r) => Text('${r['jours']} j',
                        style: const TextStyle(color: JetonsShell.danger600, fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600))),
                ColonneTableau(cle: 'montant', libelle: 'Montant dû', droite: true, texte: (r) => money(r['montant'], avecDevise: false)),
              ],
              actions: [
                BoutonSigh(
                    libelle: 'Ouvrir les relances',
                    icone: LucideIcons.send,
                    taille: TailleBouton.sm,
                    variante: VarianteBouton.secondaire,
                    onPressed: () => c.aller('m9-relances')),
              ],
            ),
          Wrap(spacing: 8, runSpacing: 8, children: [
            BoutonSigh(key: const Key('pil:imprimer-grille'), libelle: 'Imprimer la grille', icone: LucideIcons.printer, onPressed: () => _imprimer(context, c, ind, b)),
          ]),
        ]);
      },
    );
  }
}

/// LES OBJECTIFS SE CORRIGENT ICI, ET NULLE PART AILLEURS. Ils vivent au magasin (collection `objectifsPilotage`) : les écrire dans le code aurait obligé la
/// Direction à demander une livraison pour changer un seuil de relance. La commande de correction est ABSENTE sans le droit d'éditer (RG-13).
class _ObjectifsSeuils extends StatelessWidget {
  const _ObjectifsSeuils();

  /// « le JJ/MM/AAAA » : la date de la VALIDATION si elle existe, sinon celle de l'ancien arrêt ; rien quand aucune n'est portée.
  static String _dateArret(Fiche r) {
    final d = pilVrai(r['valideLe']) ? '${r['valideLe']}' : (pilVrai(r['arreteLe']) ? '${r['arreteLe']}' : null);
    if (d == null) return '';
    final t = DateTime.tryParse(d.length >= 10 ? d.substring(0, 10) : d);
    return t == null ? '' : ' le ${dateFR(t)}';
  }

  void _consulter(BuildContext ctx, Fiche r) => afficherTiroir<void>(ctx,
      titre: '${r['label']}',
      sousTitre: 'Objectif de pilotage',
      corps: Padding(
          padding: const EdgeInsets.all(20),
          child: pilPile([
            DescListeSigh([
              ('Axe', pilLibelleAxe(r['axe'])),
              ('Objectif', '${nombre(r['cible'])} ${r['unite']}'),
              ('Seuil d’alerte', '${nombre(r['alerte'])} ${r['unite']}'),
              ('Réussite', r['sens'] == 'haut' ? 'valeur la plus haute' : 'valeur la plus basse'),
              ('Statut', pilVrai(r['aValider']) ? 'À valider (non arrêté)' : 'Arrêté${_dateArret(r)}'),
            ]),
            if (r['source'] != null)
              pilNote('Origine de la valeur proposée : ${r['source']}',
                  ton: pilVrai(r['aValider']) ? TonSigh.attention : TonSigh.neutre, icone: LucideIcons.fileSearch),
          ])));

  Future<void> _modifier(BuildContext ecran, ContexteEcran c, Fiche r) => afficherModale<void>(ecran,
      titre: 'Modifier — ${r['label']}',
      corps: _ModaleObjectif(contexte: c, ecran: ecran, objectif: r),
      pied: null);

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('objectifsPilotage');
    final vp = ValidationPoste(c);
    return ListenableBuilder(
      listenable: Listenable.merge([col, c.magasin.collection(valCollectionValidations)]),
      builder: (context, _) => pilPile([
        pilNote(
            'Une cible corrigée ici est arrêtée par la Direction : la mention « à valider » tombe d’elle-même. Le sens dit de quel côté se trouve la réussite — un DSO se veut bas, un taux d’occupation haut ; sans lui, la grille colorerait en rouge un indicateur excellent.',
            icone: LucideIcons.target),
        TableauSigh(
          archivage: ArchivageLot(collection: col, droit: c.droit.annuler, entite: 'objectif'),
          titre: 'Objectifs et seuils d’alerte',
          taillePage: 12,
          nomExport: 'objectifs-pilotage',
          lignes: col.actives.toList(),
          alClicLigne: (r) => _consulter(context, r),
          colonnes: [
            ColonneTableau(cle: 'axe', libelle: 'Axe', texte: (r) => pilLibelleAxe(r['axe'])),
            const ColonneTableau(cle: 'label', libelle: 'Indicateur'),
            ColonneTableau(cle: 'cible', libelle: 'Objectif', droite: true, texte: (r) => '${nombre(r['cible'])} ${r['unite']}'),
            ColonneTableau(
                cle: 'alerte',
                libelle: 'Seuil d’alerte',
                droite: true,
                texte: (r) => '${nombre(r['alerte'])} ${r['unite']}',
                rendu: (_, r) =>
                    Text('${nombre(r['alerte'])} ${r['unite']}', style: const TextStyle(color: JetonsShell.danger600, fontSize: 14, height: 20 / 14))),
            ColonneTableau(
                cle: 'sens',
                libelle: 'Réussite',
                texte: (r) => r['sens'] == 'haut' ? 'Le plus haut possible' : 'Le plus bas possible',
                rendu: (_, r) => BadgeSigh(r['sens'] == 'haut' ? 'Le plus haut possible' : 'Le plus bas possible',
                    ton: r['sens'] == 'haut' ? TonSigh.info : TonSigh.navy)),
            ColonneTableau(
                cle: 'aValider',
                libelle: 'Statut',
                texte: (r) => vp.etat('objectifs_pilotage', r['id']) != null ? vp.texteBadge('objectifs_pilotage', r['id']) : (pilVrai(r['aValider']) ? 'À valider' : 'Arrêté'),
                rendu: (_, r) =>
                    vp.badge('objectifs_pilotage', r['id']) ??
                    (pilVrai(r['aValider']) ? const BadgeSigh('À valider', ton: TonSigh.attention) : const BadgeSigh('Arrêté', ton: TonSigh.succes))),
          ],
          actionsLigne: (ctx, r) => [
            BoutonIcone(icone: LucideIcons.eye, libelle: 'Consulter', onPressed: () => _consulter(ctx, r)),
            // « Arrêter » est le geste de validation (moteur commun) ; « Modifier » ne l'arrête pas : une cible déjà arrêtée puis corrigée REVIENT à valider.
            ...vp.boutons(ctx, 'objectifs_pilotage', r['id'], libelle: 'Arrêter'),
            if (c.droit.editer) BoutonIcone(icone: LucideIcons.pencil, libelle: 'Modifier', onPressed: () => _modifier(context, c, r)),
            if (c.droit.annuler)
              BoutonIcone(
                  icone: LucideIcons.archive,
                  libelle: 'Archiver',
                  onPressed: () {
                    final annuler = col.archiver(r['id']);
                    ToastsSigh.afficher(context, 'Objectif archivé.', annuler: annuler, messageAnnulation: 'Archivage annulé.');
                  }),
          ],
        ),
      ]),
    );
  }
}

class _ModaleObjectif extends StatefulWidget {
  const _ModaleObjectif({required this.contexte, required this.ecran, required this.objectif});
  final ContexteEcran contexte;

  /// Le contexte de l'ÉCRAN : une modale vit au-dessus de la coque, hors du `ContexteEcran` — messages et enregistrements passent par lui.
  final BuildContext ecran;
  final Fiche objectif;
  @override
  State<_ModaleObjectif> createState() => _EtatModaleObjectif();
}

class _EtatModaleObjectif extends State<_ModaleObjectif> {
  late final ControleurFormulaire _f;

  @override
  void initState() {
    super.initState();
    final o = widget.objectif;
    _f = ControleurFormulaire([
      const ChampDef(nom: 'label', libelle: 'Indicateur', requis: true, col: ColChamp.plein),
      const ChampDef(nom: 'cible', libelle: 'Objectif', type: TypeChamp.nombre, requis: true),
      const ChampDef(nom: 'alerte', libelle: 'Seuil d’alerte', type: TypeChamp.nombre, requis: true),
      const ChampDef(nom: 'unite', libelle: 'Unité', type: TypeChamp.select, requis: true, options: [OptionChamp('jours'), OptionChamp('%'), OptionChamp('tours')]),
      const ChampDef(nom: 'sens', libelle: 'La réussite est…', type: TypeChamp.select, requis: true, options: [
        OptionChamp('bas', 'la valeur la plus BASSE'),
        OptionChamp('haut', 'la valeur la plus HAUTE'),
      ]),
      const ChampDef(nom: 'aide', libelle: 'Ce que mesure l’indicateur', col: ColChamp.plein),
    ], {
      'label': '${o['label'] ?? ''}',
      'cible': pilTexteNombre(pilN(o['cible'])),
      'alerte': pilTexteNombre(pilN(o['alerte'])),
      'unite': '${o['unite'] ?? 'jours'}',
      'sens': '${o['sens'] ?? 'bas'}',
      'aide': '${o['aide'] ?? ''}',
    });
  }

  @override
  void dispose() {
    _f.dispose();
    super.dispose();
  }

  Future<void> _enregistrer() async {
    final v = _f.valider();
    if (v == null) return;
    final cible = num.tryParse('${v['cible']}'.replaceAll(',', '.')), alerte = num.tryParse('${v['alerte']}'.replaceAll(',', '.'));
    if (cible == null || alerte == null) {
      ToastsSigh.afficher(widget.ecran, 'L’objectif et le seuil d’alerte doivent être des nombres.', type: TypeToast.attention);
      return;
    }
    final c = widget.contexte;
    // Lot L1 : la Direction, la DAF ou l'administrateur qui enregistre ARRÊTE la cible du même geste (le motif est demandé quand le chiffre change) ;
    // saisie par un autre profil, elle attend l'arrêt.
    final r = await ValidationPoste(c).enregistrer(widget.ecran, const ValidationCrud('objectifs_pilotage', libelle: 'Arrêter'),
        c.magasin.collection('objectifsPilotage'), avant: widget.objectif, valeurs: {...v, 'cible': cible, 'alerte': alerte});
    if (r == null || !mounted) return;
    Navigator.of(context).pop();
    ToastsSigh.afficher(widget.ecran, 'Modifications enregistrées.', type: TypeToast.succes, annuler: r.annuler, messageAnnulation: 'Modification annulée.');
  }

  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.all(20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        FormulaireSigh(controleur: _f),
        const SizedBox(height: 16),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: () => Navigator.of(context).pop()),
          const SizedBox(width: 8),
          if (ValidationPoste(widget.contexte).boutonModale(widget.ecran, const ValidationCrud('objectifs_pilotage', libelle: 'Arrêter'), widget.objectif,
                  () => Navigator.of(context).pop()) case final b?) ...[b, const SizedBox(width: 8)],
          BoutonSigh(key: const Key('pil:enregistrer-objectif'), libelle: 'Enregistrer', onPressed: _enregistrer),
        ]),
      ]));
}
