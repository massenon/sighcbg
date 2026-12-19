/// ACHATS & FOURNISSEURS, DEUXIÈME VAGUE (Direction, 06/12/2026 : spécification des onze écrans).
///
/// Règles PURES, ajoutées à côté de celles de la maquette (`besoins.dart`, `commandes.dart`, `reception.dart`, `pv_reception.dart`, `factures_fournisseurs.dart`,
/// qui restent rejouées sur leurs vecteurs) ; rejouées sur `test/vecteurs/achats-v2.json`. Rien n'est une collection de plus : un écart vit sur SON bon de livraison
/// (`ecarts`), un règlement et un avoir sur LEUR facture (`reglements`, `avoirs`). Une source, jamais deux.
///
///  * le besoin approuvé se CONVERTIT en bon de commande (une commande en attente de la validation de la Direction, RG-04) ;
///  * une commande se livre en PLUSIEURS bons (livraison partielle) : le reste à livrer se lit sur les bons réceptionnés ;
///  * la réception EXIGE, pour toute quantité acceptée, le lot, la péremption et le prix d'achat unitaire : c'est ce prix qui recalcule le coût moyen pondéré
///    (PAMP), donc la valeur de cession (RG-02, sans marge). Le stock n'est crédité que de ce qui est accepté (RG-03 : une entrée ne rend jamais un stock négatif) ;
///  * ce qui n'est pas accepté OUVRE un écart (manquant, endommagé, péremption trop courte, erreur de référence) ; la facture n'est payable qu'à hauteur de ce
///    qui est reçu tant que l'écart n'est ni couvert par un avoir ni relivré ;
///  * l'AIB d'une facture fournisseur est au TAUX SAISI (décision du 01/12/2026) : rien ici ne porte un taux ;
///  * les comptes des pièces se LISENT (automatisation documentée du journal des achats, Paramètres de l'AIB, fiche de trésorerie) : aucun n'est écrit ici.
library;

import '../comptabilite/cpa_ecritures.dart';
import '../comptabilite/cpa_referentiels.dart';
import '../comptabilite/cpa_v2.dart' show cpaExigerEquilibre;
import '../format/format_fr.dart';
import '../format/js.dart';
import '../format/recherche.dart';
import '../numerotation/numerotation.dart';
import '../parametres/enumerations.dart';
import '../parametres/listes_reference.dart';
import '../stock/stock.dart' show transformerLot, joursAvantPeremption;
import 'factures_fournisseurs.dart';
import 'fournisseurs_m7.dart';
import 'nombres.dart';
import 'pv_reception.dart';
import 'reception.dart' show pampApresEntree;

typedef AchFiche = Map<String, Object?>;

/// Un refus NOMMÉ des achats : un code stable, le motif lu par l'agent, le geste qui corrige. Rien n'a été écrit.
class AchRefus implements Exception {
  const AchRefus(this.code, this.motif, this.geste);
  final String code, motif, geste;
  @override
  String toString() => '$code : $motif';
}

num _n(Object? v) => nombreEntier(v);
String _t(Object? v) => v == null ? '' : '$v'.trim();
bool _vide(Object? v) => _t(v).isEmpty;
String _jour(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);
bool _actif(AchFiche f) => f['statut'] != 'archive';
List<AchFiche> _liste(Object? v) => [
      for (final x in (v as List? ?? const []))
        if (x is Map) x.cast<String, Object?>()
    ];
List<AchFiche> achLignes(AchFiche f) => _liste(f['lignes']);
String _libelle(List<(String, String)> paires, Object? code) => paires.where((p) => p.$1 == '$code').firstOrNull?.$2 ?? _t(code);

/// Un nombre SAISI (virgule ou point) ; `null` quand le champ est vide ou illisible : jamais zéro à la place d'une absence.
num? achNombreSaisi(Object? v) {
  if (v is num) return entierSiPossible(v);
  final t = _t(v).replaceAll(' ', '').replaceAll(' ', '').replaceAll(' ', '').replaceAll(',', '.');
  if (t.isEmpty) return null;
  final x = num.tryParse(t);
  return x == null ? null : entierSiPossible(x);
}

// =============================================================================================================================================
// 1. BONS D'EXPRESSION DE BESOINS : le statut lu par l'agent, la conversion en bon de commande
// =============================================================================================================================================

/// Les cinq statuts de la spécification ; ils se DÉDUISENT de l'étape du circuit (une vue, jamais un second champ).
const achStatutsBesoin = [
  ('brouillon', 'Brouillon'),
  ('en_attente', 'En attente'),
  ('approuve', 'Approuvé'),
  ('rejete', 'Rejeté'),
  ('converti', 'Converti en BC'),
];

String achStatutBesoin(AchFiche b) {
  if (!_vide(b['commandeRef'])) return 'converti';
  return switch (_t(b['etape'])) {
    'brouillon' => 'brouillon',
    'rejete' => 'rejete',
    'accorde' || 'prepare' || 'livre' || 'distribue' || 'cloture' => 'approuve',
    _ => 'en_attente',
  };
}

String achLibelleStatutBesoin(Object? code) => _libelle(achStatutsBesoin, code);

/// Le fournisseur HABITUEL des articles d'un bon : celui que portent le plus de ses lignes au référentiel ; `null` quand aucune ligne n'en nomme un (jamais deviné).
String? achFournisseurHabituel(Iterable<AchFiche> lignes, Iterable<AchFiche> produits) {
  final compte = <String, int>{};
  for (final l in lignes) {
    final p = produits.where((x) => x['id'] == l['produitId']).firstOrNull;
    final f = _t(p?['fournisseur']);
    if (f.isNotEmpty) compte[f] = (compte[f] ?? 0) + 1;
  }
  if (compte.isEmpty) return null;
  final cles = compte.keys.toList()..sort((a, b) => compte[b] != compte[a] ? compte[b]!.compareTo(compte[a]!) : a.compareTo(b));
  return cles.first;
}

/// CONVERTIR un besoin approuvé en bon de commande : la saisie et les lignes à passer à `commandeEnregistree` (la commande naît « en attente de validation
/// Direction », RG-04 ; elle porte son origine et la référence du besoin). La quantité commandée est la quantité ACCORDÉE (à défaut la demandée d'un bon approuvé en bloc).
({AchFiche saisie, List<AchFiche> lignes}) achConvertirBesoin({required AchFiche bon, required Object? fournisseur, required String jour}) {
  final ref = _t(bon['reference']);
  final st = achStatutBesoin(bon);
  if (st == 'converti') {
    throw AchRefus('BESOIN_DEJA_CONVERTI', 'Le besoin $ref est déjà converti en bon de commande (${bon['commandeRef']}).', 'Ouvrir la commande ${bon['commandeRef']}');
  }
  if (st != 'approuve') {
    throw AchRefus('BESOIN_NON_APPROUVE', 'Le besoin $ref est « ${achLibelleStatutBesoin(st).toLowerCase()} » : seul un besoin approuvé se convertit en bon de commande.', 'Faire arbitrer le besoin par la Direction');
  }
  if (_vide(fournisseur)) {
    throw AchRefus('FOURNISSEUR_REQUIS', 'Aucun fournisseur habituel ne se lit sur les articles du besoin $ref.', 'Choisir le fournisseur de la commande');
  }
  final lignes = <AchFiche>[];
  for (final l in achLignes(bon)) {
    final q = l['quantiteAccordee'] == null ? _n(l['quantiteDemandee']) : _n(l['quantiteAccordee']);
    if (q <= 0) continue;
    final pu = _n(l['prixAchat']);
    lignes.add({'produitId': l['produitId'], 'produit': l['produit'], 'unite': l['unite'], 'quantite': q, 'prixUnitaire': pu, 'montant': q * pu});
  }
  if (lignes.isEmpty) {
    throw AchRefus('BESOIN_SANS_QUANTITE', 'Aucune quantité n’est accordée sur le besoin $ref : il n’y a rien à commander.', 'Renseigner les quantités accordées');
  }
  return (
    saisie: {
      'date': jour,
      'fournisseur': fournisseur,
      'statutCommande': 'attente_validation',
      'origine': 'besoin',
      'besoinRef': ref,
      'observations': 'Besoin $ref — ${_t(bon['service'])}',
    },
    lignes: lignes
  );
}

// =============================================================================================================================================
// 2. BONS DE COMMANDE : origine, totaux, envoi, annulation, duplication, reste à livrer
// =============================================================================================================================================

/// D'où vient une commande : d'un besoin approuvé, d'une alerte de stock, ou d'une saisie directe (toute commande d'avant cette vague est « directe »). Trois issues
/// que le LOGICIEL pose (la conversion d'un besoin, la commande née des alertes, la saisie) : personne ne les choisit dans une liste.
const String achOrigineBesoin = 'besoin';
const String achOrigineAlerte = 'alerte';
const String achOrigineDirecte = 'direct';

String achLibelleOrigine(Object? code) => switch ('$code') {
      achOrigineBesoin => 'Besoin approuvé',
      achOrigineAlerte => 'Alerte de stock',
      _ => 'Saisie directe',
    };

List<(String, String)> get achOriginesCommande =>
    [(achOrigineBesoin, achLibelleOrigine(achOrigineBesoin)), (achOrigineAlerte, achLibelleOrigine(achOrigineAlerte)), (achOrigineDirecte, achLibelleOrigine(achOrigineDirecte))];

String achOrigineCommande(AchFiche c) => _t(c['origine']) == achOrigineBesoin || _t(c['origine']) == achOrigineAlerte ? _t(c['origine']) : achOrigineDirecte;

/// Les totaux d'une commande : hors taxes (somme des lignes), TVA au taux SAISI sur la commande (`tauxTva`, en pourcentage ; vide : aucune TVA), toutes taxes.
({num ht, num tva, num ttc, num? taux}) achTotauxCommande(AchFiche c) {
  final ht = achLignes(c).fold<num>(0, (a, l) => a + _n(l['montant']));
  final taux = achNombreSaisi(c['tauxTva']);
  final tva = taux == null || taux <= 0 ? 0 : arrondiJs(ht * taux / 100);
  return (ht: entierSiPossible(ht), tva: entierSiPossible(tva), ttc: entierSiPossible(ht + tva), taux: taux == null || taux <= 0 ? null : taux);
}

/// ENVOYER une commande validée au fournisseur : elle devient « Transmise », datée et attribuée. Refus nommé avant la validation de la Direction (RG-04).
AchFiche achEnvoyerCommande(AchFiche c, {required String jour, required String par}) {
  if (c['statutCommande'] != 'validee') {
    throw AchRefus('COMMANDE_NON_VALIDEE', 'La commande ${c['reference']} n’est pas « validée » : elle ne part pas chez le fournisseur avant la validation de la Direction.',
        'Faire valider la commande, puis l’envoyer');
  }
  return {'statutCommande': 'transmise', 'dateEnvoi': jour, 'envoyeePar': par};
}

/// ANNULER une commande : motif obligatoire, refusée dès qu'un bon de livraison lui est rattaché (ce qui est reçu ne s'annule pas : il se retourne).
AchFiche achAnnulerCommande(AchFiche c, {required Iterable<AchFiche> livraisons, required Object? motif, required String par, required String le}) {
  final ref = _t(c['reference']);
  if (c['statutCommande'] == 'annulee') throw AchRefus('COMMANDE_DEJA_ANNULEE', 'La commande $ref est déjà annulée.', 'Aucun geste : la commande est close');
  if (const ['livree', 'soldee', 'partielle'].contains(c['statutCommande']) || achLivraisonsDeCommande(ref, livraisons).isNotEmpty) {
    throw AchRefus('COMMANDE_DEJA_LIVREE', 'La commande $ref porte déjà un bon de livraison : elle ne s’annule plus.', 'Traiter le reste par un écart de livraison ou un retour au fournisseur');
  }
  if (_vide(motif)) throw const AchRefus('MOTIF_REQUIS', 'Le motif de l’annulation est obligatoire.', 'Écrire pourquoi la commande est annulée');
  return {'statutCommande': 'annulee', 'motifAnnulation': _t(motif), 'annuleePar': par, 'annuleeLe': le};
}

/// DUPLIQUER une commande : la saisie et les lignes d'un BROUILLON neuf (ni référence, ni validation, ni envoi repris), daté du jour.
({AchFiche saisie, List<AchFiche> lignes}) achDupliquerCommande(AchFiche c, {required String jour}) => (
      saisie: {
        'date': jour,
        'fournisseur': c['fournisseur'],
        'statutCommande': 'brouillon',
        'origine': 'direct',
        'dupliqueeDe': c['reference'],
        if (!_vide(c['tauxTva'])) 'tauxTva': c['tauxTva'],
        if (!_vide(c['observations'])) 'observations': c['observations'],
      },
      lignes: [
        for (final l in achLignes(c))
          {'produitId': l['produitId'], 'produit': l['produit'], 'unite': l['unite'], 'quantite': l['quantite'], 'prixUnitaire': l['prixUnitaire'], 'montant': l['montant']}
      ]
    );

/// Les lignes d'une commande née des ALERTES de stock : les propositions du stock (`stkProposerCommande`, passées telles quelles : produit, quantité) pour les
/// articles dont [fournisseur] est le fournisseur habituel ; le prix unitaire est le prix d'achat de la fiche (0 s'il manque : la ligne le dit, elle se corrige).
List<AchFiche> achLignesDepuisAlertes(Iterable<({AchFiche produit, num quantite})> propositions, Object? fournisseur) => [
      for (final p in propositions)
        if (_t(p.produit['fournisseur']) == _t(fournisseur) && p.quantite > 0)
          {
            'produitId': p.produit['id'],
            'produit': p.produit['designation'],
            'unite': p.produit['unite'],
            'quantite': entierSiPossible(p.quantite),
            'prixUnitaire': _n(p.produit['prixAchat']),
            'montant': entierSiPossible(p.quantite * _n(p.produit['prixAchat'])),
          }
    ];

/// Les bons de livraison ACTIFS d'une commande.
List<AchFiche> achLivraisonsDeCommande(Object? commandeRef, Iterable<AchFiche> livraisons) => [
      for (final l in livraisons)
        if (_actif(l) && !_vide(commandeRef) && _t(l['commandeRef']) == _t(commandeRef)) l
    ];

/// La quantité ACCEPTÉE d'une ligne de bon : `quantiteAcceptee` (cette vague), à défaut la quantité livrée des bons d'avant.
num achAccepteeLigne(AchFiche l) => l['quantiteAcceptee'] == null ? _n(l['quantiteLivree']) : _n(l['quantiteAcceptee']);

/// Le RESTE À LIVRER d'une commande, ligne par ligne : commandé − accepté sur les bons contrôlés − ce qu'un écart a soldé sans relivraison (avoir reçu, clôture
/// sans suite). Un bon « en attente de contrôle » ne compte pas : rien n'y est encore accepté.
List<AchFiche> achResteALivrer(AchFiche commande, Iterable<AchFiche> livraisons) {
  final bons = [
    for (final l in achLivraisonsDeCommande(commande['reference'], livraisons))
      if (achStatutBL(l) != 'en_attente_controle') l
  ];
  final recu = <String, num>{}, solde = <String, num>{};
  for (final b in bons) {
    for (final l in achLignes(b)) {
      recu['${l['produitId']}'] = (recu['${l['produitId']}'] ?? 0) + achAccepteeLigne(l);
    }
    for (final e in achEcartsDuBL(b)) {
      if (achEcartSoldeSansLivraison(e)) solde['${e['produitId']}'] = (solde['${e['produitId']}'] ?? 0) + _n(e['quantite']);
    }
  }
  // Une commande qui porte deux fois le même article : ses lignes se servent dans l'ordre.
  final out = <AchFiche>[];
  for (final l in achLignes(commande)) {
    final id = '${l['produitId']}';
    final q = _n(l['quantite']);
    final r = (recu[id] ?? 0) < q ? (recu[id] ?? 0) : q;
    recu[id] = (recu[id] ?? 0) - r;
    final apres = q - r;
    final s = (solde[id] ?? 0) < apres ? (solde[id] ?? 0) : apres;
    solde[id] = (solde[id] ?? 0) - s;
    out.add({
      'produitId': l['produitId'],
      'produit': l['produit'],
      'unite': l['unite'],
      'commandee': q,
      'recue': entierSiPossible(r),
      'soldee': entierSiPossible(s),
      'reste': entierSiPossible(apres - s),
      'prixUnitaire': _n(l['prixUnitaire']),
    });
  }
  return out;
}

/// Le statut d'une commande d'après ce qui lui reste à livrer : « partiellement livrée » tant qu'une ligne attend, « livrée » sinon.
String achStatutCommandeApresLivraison(AchFiche commande, Iterable<AchFiche> livraisons) =>
    achResteALivrer(commande, livraisons).any((l) => _n(l['reste']) > 0) ? 'partielle' : 'livree';

// =============================================================================================================================================
// 3. BONS DE LIVRAISON : plusieurs par commande, numéro du fournisseur, dépôt de destination, statut
// =============================================================================================================================================

const achStatutsBL = [('en_attente_controle', 'En attente de contrôle'), ('receptionne', 'Réceptionné'), ('litige', 'Litige')];

/// Le statut d'un bon : « en attente de contrôle » tant qu'il n'est pas pointé ; ensuite « litige » tant qu'un de ses écarts est ouvert, « réceptionné » sinon.
String achStatutBL(AchFiche l) {
  if (l['statutBL'] == 'en_attente_controle') return 'en_attente_controle';
  return achEcartsDuBL(l).any(achEcartOuvert) ? 'litige' : 'receptionne';
}

String achLibelleStatutBL(Object? code) => _libelle(achStatutsBL, code);

/// Le DÉPÔT de destination : un des dépôts du stock dont la fiche du produit tient le compte (le stock gros, le stock de détail) ; les libellés sont ceux du
/// référentiel du stock. À défaut de choix : le stock gros.
const String achDepotGros = 'gros';
const String achDepotDetail = 'detail';

/// Le champ de la fiche produit qui tient le stock d'un dépôt.
String achChampStockDepot(Object? depot) => achDepotDe(depot) == achDepotDetail ? 'stockDetail' : 'stockGros';

List<(String, String)> get achDepots => [(achDepotGros, enumTypesStock.libelle(achDepotGros)), (achDepotDetail, enumTypesStock.libelle(achDepotDetail))];
String achDepotDe(Object? code) => _t(code) == achDepotDetail ? achDepotDetail : achDepotGros;
String achLibelleDepot(Object? code) => enumTypesStock.libelle(achDepotDe(code));

/// ANNONCER un bon de livraison sur une commande (« Générer la réception ») : le bon naît « en attente de contrôle » avec les lignes qui restent à livrer.
/// Refus nommés : commande non validée, annulée ou sans reste ; numéro du bon du fournisseur absent.
AchFiche achPreparerLivraison({required AchFiche commande, required Iterable<AchFiche> livraisons, required AchFiche saisie}) {
  final ref = _t(commande['reference']);
  if (!const ['validee', 'transmise', 'partielle'].contains(commande['statutCommande'])) {
    throw AchRefus('COMMANDE_NON_RECEPTIONNABLE',
        'La commande $ref n’est ni validée, ni envoyée, ni partiellement livrée : aucun bon de livraison ne s’y rattache.', 'Faire valider la commande, ou choisir une commande en cours');
  }
  if (_vide(saisie['numeroBLFournisseur'])) {
    throw const AchRefus('NUMERO_BL_REQUIS', 'Le numéro du bon de livraison du fournisseur est obligatoire.', 'Recopier le numéro porté par le bon signé');
  }
  if (_vide(saisie['date'])) throw const AchRefus('DATE_REQUISE', 'La date de livraison est obligatoire.', 'Renseigner la date');
  final reste = [for (final l in achResteALivrer(commande, livraisons)) if (_n(l['reste']) > 0) l];
  if (reste.isEmpty) {
    throw AchRefus('RIEN_A_LIVRER', 'La commande $ref n’a plus rien à livrer.', 'Aucun geste : la commande est entièrement livrée');
  }
  return {
    'reference': numeroSuivant('achats.livraisons', date: saisie['date'], existants: livraisons),
    'numeroBLFournisseur': _t(saisie['numeroBLFournisseur']),
    'commandeRef': ref,
    'date': _jour(saisie['date']),
    'fournisseur': commande['fournisseur'],
    'fournisseurNom': commande['fournisseurNom'],
    'depot': achDepotDe(saisie['depot']),
    'statutBL': 'en_attente_controle',
    'lignes': [
      for (final l in reste)
        {'produitId': l['produitId'], 'produit': l['produit'], 'unite': l['unite'], 'quantite': l['reste'], 'prixUnitaire': l['prixUnitaire'], 'montant': 0}
    ],
    'montant': 0,
    'controlePar': const <String>[],
    if (!_vide(saisie['observations'])) 'observations': _t(saisie['observations']),
  };
}

/// Les indicateurs de l'écran des bons de livraison (cette vague) : par statut, et la valeur acceptée.
({int total, int enAttente, int receptionnes, int litiges, num valeur}) achIndicateursBL(Iterable<AchFiche> actives) {
  final l = actives.toList();
  int nb(String s) => l.where((x) => achStatutBL(x) == s).length;
  return (
    total: l.length,
    enAttente: nb('en_attente_controle'),
    receptionnes: nb('receptionne'),
    litiges: nb('litige'),
    valeur: entierSiPossible(l.fold<num>(0, (a, x) => a + _n(x['montant'])))
  );
}

// =============================================================================================================================================
// 4. RÉCEPTION & CONTRÔLE : pointage, lots, péremptions, prix d'achat, entrée en stock, écarts
// =============================================================================================================================================

/// Le résultat du contrôle, déduit du pointage : tout est accepté (conforme), une partie (avec réserves), rien (non conforme).
const achResultatsControle = [('conforme', conclusionConforme), ('avec_reserves', conclusionAvecReserves), ('non_conforme', conclusionNonConforme)];

String achLibelleResultat(Object? code) => _libelle(achResultatsControle, code);

/// Les types d'écart : la LISTE DE LA CLINIQUE (réglage daté `listes.m7.typesEcartLivraison`, entrées « code=Libellé » ; valeur d'attente : les quatre types de la
/// spécification). Le code [achEcartManquant] est posé par le logiciel sur ce qui n'est ni accepté ni refusé ; les autres se choisissent au pointage.
const String achCleTypesEcart = 'listes.m7.typesEcartLivraison';
const String achEcartManquant = 'manquant';

List<(String, String)> get achTypesEcart => [for (final e in ListesReference.entrees(achCleTypesEcart)) (e.code, e.libelle)];

String achLibelleTypeEcart(Object? code) => _vide(code) ? 'Écart de quantité' : ListesReference.libelleDe(achCleTypesEcart, code);

/// La péremption d'un lot tombe-t-elle dans le préavis de la clinique ([preavis] jours, paramètre du stock) ? L'écran le SIGNALE ; l'agent décide d'accepter ou
/// de refuser le lot (« péremption trop courte »).
bool achPeremptionCourte(Object? peremption, String jour, int preavis) {
  final j = joursAvantPeremption(DateTime.tryParse(jour) ?? DateTime(1970), peremption);
  return j != null && j <= preavis;
}

/// Ce que la réception écrit, dans l'ordre : le bon (créé ou mis à jour), les produits, les lots, les mouvements, la commande, les relivraisons closes.
class AchReception {
  const AchReception({
    required this.livraison,
    required this.livraisonId,
    required this.majProduits,
    required this.nouveauxLots,
    required this.majLots,
    required this.mouvements,
    required this.patchCommande,
    required this.relivraisonsCloses,
    required this.resultat,
    required this.nbEcarts,
    required this.message,
  });

  /// La fiche du bon : à INSÉRER quand [livraisonId] est nul (réception directe), sinon le correctif du bon annoncé.
  final AchFiche livraison;
  final Object? livraisonId;
  final List<({Object? id, AchFiche patch})> majProduits;
  final List<AchFiche> nouveauxLots;
  final List<({Object? id, AchFiche patch})> majLots;
  final List<AchFiche> mouvements;
  final AchFiche patchCommande;

  /// Les bons dont un écart « relivraison attendue » désignait CE bon : l'écart se clôt (le reliquat est livré).
  final List<({Object? id, AchFiche patch})> relivraisonsCloses;
  final String resultat;
  final int nbEcarts;
  final String message;
}

/// RÉCEPTIONNER : le pointage d'un bon de livraison contre SA commande.
///
/// [saisies] : une par ligne attendue, dans l'ordre — `conforme` (quantité acceptée), `refusee` (quantité livrée mais refusée) et son `typeEcart`, `lot`,
/// `peremption`, `prixAchat` (prix d'achat unitaire réellement facturé). Ce qui n'est ni accepté ni refusé est MANQUANT.
/// [entete] : `numeroBLFournisseur`, `date`, `depot`, `controleur1..3`, `observations`. [livraison] : le bon annoncé, ou `null` (réception directe de la commande).
/// [jour] : la date du poste (un lot déjà périmé ne s'accepte pas). Lève [AchRefus].
AchReception achReceptionner({
  required AchFiche commande,
  AchFiche? livraison,
  required List<AchFiche> saisies,
  required AchFiche entete,
  required Iterable<AchFiche> produits,
  required Iterable<AchFiche> lots,
  required Iterable<AchFiche> mouvements,
  required Iterable<AchFiche> livraisons,
  required String jour,
}) {
  final ref = _t(commande['reference']);
  if (!const ['validee', 'transmise', 'partielle'].contains(commande['statutCommande'])) {
    throw AchRefus('COMMANDE_NON_RECEPTIONNABLE', 'La commande $ref n’est ni validée, ni envoyée, ni partiellement livrée : rien ne s’y réceptionne.', 'Faire valider la commande');
  }
  if (livraison != null && achStatutBL(livraison) != 'en_attente_controle') {
    throw AchRefus('BL_DEJA_CONTROLE', 'Le bon ${livraison['reference']} est déjà contrôlé : un bon ne se pointe qu’une fois.', 'Annoncer un nouveau bon pour le reliquat');
  }
  final numero = _t(entete['numeroBLFournisseur']).isEmpty ? _t(livraison?['numeroBLFournisseur']) : _t(entete['numeroBLFournisseur']);
  if (numero.isEmpty) throw const AchRefus('NUMERO_BL_REQUIS', 'Le numéro du bon de livraison du fournisseur est obligatoire.', 'Recopier le numéro porté par le bon signé');
  final date = _jour(_vide(entete['date']) ? (livraison?['date']) : entete['date']);
  if (date.isEmpty) throw const AchRefus('DATE_REQUISE', 'La date de réception est obligatoire.', 'Renseigner la date');
  final attendues = livraison != null
      ? [for (final l in achLignes(livraison)) {...l, 'reste': l['quantite']}]
      : [for (final l in achResteALivrer(commande, livraisons)) if (_n(l['reste']) > 0) l];
  if (attendues.isEmpty) throw AchRefus('RIEN_A_LIVRER', 'La commande $ref n’a plus rien à livrer.', 'Aucun geste : la commande est entièrement livrée');
  final depot = achDepotDe(_vide(entete['depot']) ? (livraison?['depot']) : entete['depot']);
  final controleurs = [
    for (final k in const ['controleur1', 'controleur2', 'controleur3'])
      if (!_vide(entete[k])) _t(entete[k])
  ];
  final refBL = livraison != null ? _t(livraison['reference']) : numeroSuivant('achats.livraisons', date: date, existants: livraisons);

  final lignesBL = <AchFiche>[];
  final ecarts = <AchFiche>[];
  final stock = <Object?, ({num total, num depot, num pamp})>{};
  final majLots = <Object?, AchFiche>{};
  final nouveauxLots = <AchFiche>[];
  final mvts = <AchFiche>[];
  final dejaEcrits = [...mouvements];
  num montant = 0, accepteTotal = 0;
  final champDepot = achChampStockDepot(depot);

  for (final (i, a) in attendues.indexed) {
    final s = i < saisies.length ? saisies[i] : const <String, Object?>{};
    final nom = _t(a['produit']);
    final attendu = _n(a['reste']);
    final conforme = achNombreSaisi(s['conforme']) ?? 0;
    final refusee = achNombreSaisi(s['refusee']) ?? 0;
    if (conforme < 0 || refusee < 0) throw AchRefus('QUANTITE_INVALIDE', '$nom : une quantité ne peut pas être négative.', 'Corriger la quantité');
    if (conforme + refusee > attendu) {
      throw AchRefus('QUANTITE_EXCEDE_COMMANDE',
          '$nom : ${nombre(conforme + refusee)} livrés pour ${nombre(attendu)} attendus. Ce qui dépasse la commande ne se réceptionne pas.', 'Refuser le surplus, ou établir une commande complémentaire');
    }
    final prixCommande = _n(a['prixUnitaire']);
    num prix = prixCommande;
    final lot = _t(s['lot']);
    final peremption = _jour(s['peremption']);
    if (conforme > 0) {
      if (lot.isEmpty) throw AchRefus('LOT_REQUIS', '$nom : le numéro de lot est obligatoire pour toute quantité acceptée.', 'Saisir le numéro de lot porté par le conditionnement');
      if (peremption.isEmpty || DateTime.tryParse(peremption) == null) {
        throw AchRefus('PEREMPTION_REQUISE', '$nom : la date de péremption du lot $lot est obligatoire.', 'Saisir la date de péremption (AAAA-MM-JJ)');
      }
      if (peremption.compareTo(jour) <= 0) {
        throw AchRefus('LOT_PERIME', '$nom : le lot $lot est périmé (${dateFR(DateTime.parse(peremption))}) : il ne s’accepte pas.', 'Le porter en quantité refusée, type « péremption trop courte »');
      }
      final p = achNombreSaisi(s['prixAchat']);
      if (p == null || p <= 0) {
        throw AchRefus('PRIX_ACHAT_REQUIS', '$nom : le prix d’achat unitaire est obligatoire : c’est lui qui recalcule le coût moyen pondéré.', 'Saisir le prix d’achat unitaire de la facture ou du bon');
      }
      prix = p;
    }
    final type = _t(s['typeEcart']);
    if (refusee > 0 && (type.isEmpty || type == achEcartManquant || !achTypesEcart.any((t) => t.$1 == type))) {
      throw AchRefus('TYPE_ECART_REQUIS', '$nom : ${nombre(refusee)} refusé(s) sans motif.',
          'Dire pourquoi : ${[for (final t in achTypesEcart) if (t.$1 != achEcartManquant) t.$2.toLowerCase()].join(', ')}');
    }
    final manquant = attendu - conforme - refusee;
    lignesBL.add({
      'produitId': a['produitId'],
      'produit': a['produit'],
      'unite': a['unite'],
      'quantite': attendu,
      'quantiteLivree': entierSiPossible(conforme + refusee),
      'quantiteAcceptee': conforme,
      if (refusee > 0) 'quantiteRefusee': refusee,
      'ecart': entierSiPossible(conforme - attendu),
      'prixCommande': prixCommande,
      'prixUnitaire': prix,
      'montant': entierSiPossible(conforme * prix),
      if (conforme > 0) 'lot': lot,
      if (conforme > 0) 'datePeremption': peremption,
    });
    montant += conforme * prix;
    accepteTotal += conforme;
    void ecart(String t, num q) => ecarts.add({
          'id': 'E${ecarts.length + 1}',
          'produitId': a['produitId'],
          'produit': a['produit'],
          'unite': a['unite'],
          'type': t,
          'quantite': entierSiPossible(q),
          'prixUnitaire': prix,
          'valeur': entierSiPossible(q * prix),
          'statutEcart': 'ouvert',
          'ouvertLe': date,
          if (!_vide(s['observation'])) 'observation': _t(s['observation']),
        });
    if (refusee > 0) ecart(type, refusee);
    if (manquant > 0) ecart(achEcartManquant, manquant);

    if (conforme <= 0) continue;
    final p = produits.where((x) => x['id'] == a['produitId']).firstOrNull;
    if (p == null) continue; // hors référentiel : porté au bon, sans entrée en stock (comme la règle d'origine)
    final avant = stock[p['id']] ?? (total: _n(p['stock']), depot: _n(p[champDepot]), pamp: _n(p['cump']));
    stock[p['id']] = (total: avant.total + conforme, depot: avant.depot + conforme, pamp: pampApresEntree(stock: avant.total, pamp: avant.pamp, quantite: conforme, prix: prix));
    final existant = lots.where((x) => _actif(x) && x['produitId'] == p['id'] && _t(x['numeroLot']) == lot).firstOrNull;
    final neuf = nouveauxLots.where((x) => x['produitId'] == p['id'] && _t(x['numeroLot']) == lot).firstOrNull;
    if (existant != null) {
      final base = majLots[existant['id']] ?? existant;
      majLots[existant['id']] = {'quantiteRestante': _n(base['quantiteRestante']) + conforme, 'quantiteInitiale': _n(base['quantiteInitiale']) + conforme};
    } else if (neuf != null) {
      neuf['quantiteRestante'] = _n(neuf['quantiteRestante']) + conforme;
      neuf['quantiteInitiale'] = _n(neuf['quantiteInitiale']) + conforme;
    } else {
      // La fiche du lot est celle du registre des lots (règle du stock, `transformerLot` : désignation et statut d'échéance), jamais une seconde écriture.
      nouveauxLots.add(
        transformerLot({
          'produitId': p['id'],
          'numeroLot': lot,
          'datePeremption': peremption,
          'quantiteRestante': conforme,
          'quantiteInitiale': conforme,
          'emplacement': p['emplacement'],
          'dateEntree': date,
          'origine': 'Réception $refBL — commande $ref',
          'prixAchat': prix,
          'fournisseur': commande['fournisseur'],
        }, DateTime.tryParse(jour) ?? DateTime(1970), [p]),
      );
    }
    final mv = <String, Object?>{
      'reference': numeroSuivant('stock.mouvements', date: date, existants: dejaEcrits),
      'date': date,
      'produitId': p['id'],
      'produit': p['designation'],
      'type': 'entree',
      'typeLabel': 'Entrée',
      'quantite': conforme,
      'stockType': depot,
      'lot': lot,
      'prixUnitaire': prix,
      'valeur': entierSiPossible(conforme * prix),
      'justificatif': 'Bon de livraison $refBL',
      'utilisateur': controleurs.isEmpty ? null : controleurs.first,
    };
    dejaEcrits.add(mv);
    mvts.add(mv);
  }

  final resultat = ecarts.isEmpty ? 'conforme' : (accepteTotal > 0 ? 'avec_reserves' : 'non_conforme');
  final fiche = <String, Object?>{
    if (livraison == null) 'reference': refBL,
    'numeroBLFournisseur': numero,
    if (livraison == null) 'commandeRef': ref,
    'date': date,
    if (livraison == null) 'fournisseur': commande['fournisseur'],
    if (livraison == null) 'fournisseurNom': commande['fournisseurNom'],
    'depot': depot,
    'lignes': lignesBL,
    'ecarts': ecarts,
    'montant': entierSiPossible(montant),
    'controlePar': controleurs,
    'statutBL': 'receptionne',
    'statutReception': ecarts.isEmpty ? 'conforme' : 'ecart',
    'resultatControle': resultat,
    'observations': _vide(entete['observations']) ? (livraison?['observations']) : _t(entete['observations']),
  };
  // Le reste à livrer se relit avec CE bon contrôlé.
  final vue = <String, Object?>{...?livraison, ...fiche, 'reference': refBL, 'commandeRef': ref, 'statut': 'actif'};
  final autres = [for (final l in livraisons) if (livraison == null || l['id'] != livraison['id']) l];
  // Un écart « relivraison attendue » qui désignait ce bon se clôt : le reliquat est livré.
  final closes = <({Object? id, AchFiche patch})>[];
  final autresApres = <AchFiche>[];
  for (final l in autres) {
    final es = achEcartsDuBL(l);
    if (_actif(l) && es.any((e) => e['statutEcart'] == 'relivraison' && _t(e['relivraisonRef']) == refBL)) {
      final maj = [
        for (final e in es)
          e['statutEcart'] == 'relivraison' && _t(e['relivraisonRef']) == refBL ? {...e, 'statutEcart': 'cloture', 'clotureLe': date, 'issue': 'Reliquat livré par le bon $refBL'} : e
      ];
      closes.add((id: l['id'], patch: {'ecarts': maj}));
      autresApres.add({...l, 'ecarts': maj});
    } else {
      autresApres.add(l);
    }
  }
  final statut = achStatutCommandeApresLivraison(commande, [...autresApres, vue]);
  return AchReception(
    livraison: fiche,
    livraisonId: livraison?['id'],
    majProduits: [
      for (final e in stock.entries) (id: e.key, patch: {champDepot: entierSiPossible(e.value.depot), 'stock': entierSiPossible(e.value.total), 'cump': e.value.pamp})
    ],
    nouveauxLots: nouveauxLots,
    majLots: [for (final e in majLots.entries) (id: e.key, patch: e.value)],
    mouvements: mvts,
    patchCommande: {'statutCommande': statut},
    relivraisonsCloses: closes,
    resultat: resultat,
    nbEcarts: ecarts.length,
    message: ecarts.isEmpty
        ? 'Réception $refBL enregistrée — livraison conforme, ${nombre(accepteTotal)} unité(s) en stock.'
        : 'Réception $refBL enregistrée — ${nombre(accepteTotal)} unité(s) en stock, ${ecarts.length} écart(s) ouvert(s).',
  );
}

// =============================================================================================================================================
// 5. ÉCARTS DE LIVRAISON : registre, traitement (avoir, relivraison, clôture)
// =============================================================================================================================================

/// Les quatre statuts d'un écart.
const achStatutsEcart = [
  ('ouvert', 'Ouvert — réclamation'),
  ('avoir_recu', 'Avoir reçu'),
  ('relivraison', 'Relivraison attendue'),
  ('cloture', 'Clôturé'),
];

String achLibelleStatutEcart(Object? code) => _libelle(achStatutsEcart, _vide(code) ? 'ouvert' : code);

/// Les écarts d'un bon : ceux qu'il PORTE (`ecarts`), sinon — bon d'avant cette vague reçu « avec écart » — un écart par ligne dont l'écart n'est pas nul, ouvert, sans type
/// (un manquant quand il manque ; un surplus reste un « écart de quantité »).
List<AchFiche> achEcartsDuBL(AchFiche l) {
  if (l['ecarts'] is List) return _liste(l['ecarts']);
  // Un bon d'avant ne porte d'écart que s'il a été reçu « avec écart » (la règle d'origine, `registreEcarts`) : un bon déclaré conforme n'en ouvre aucun.
  if (l['statutReception'] != 'ecart') return const [];
  final out = <AchFiche>[];
  for (final x in achLignes(l)) {
    final e = _n(x['ecart']);
    if (e == 0) continue;
    out.add({
      'id': 'L${out.length + 1}',
      'produitId': x['produitId'],
      'produit': x['produit'],
      'unite': x['unite'],
      'type': e < 0 ? achEcartManquant : '',
      'quantite': entierSiPossible(e.abs()),
      'prixUnitaire': _n(x['prixUnitaire']),
      'valeur': entierSiPossible(e.abs() * _n(x['prixUnitaire'])),
      'statutEcart': 'ouvert',
      'ouvertLe': l['date'],
      'herite': true,
    });
  }
  return out;
}

/// L'écart attend-il encore le fournisseur (réclamation ouverte, ou relivraison promise) ?
bool achEcartOuvert(AchFiche e) => const ['', 'ouvert', 'relivraison'].contains(_t(e['statutEcart']));

/// L'écart est-il soldé SANS livraison (avoir reçu, ou clos sans relivraison) ? Sa quantité n'est alors plus attendue sur la commande.
bool achEcartSoldeSansLivraison(AchFiche e) => e['statutEcart'] == 'avoir_recu' || (e['statutEcart'] == 'cloture' && _vide(e['relivraisonRef']));

/// Le REGISTRE des écarts : une ligne par écart de chaque bon actif contrôlé, du plus récent au plus ancien.
List<AchFiche> achRegistreEcarts(Iterable<AchFiche> livraisons) {
  final out = <AchFiche>[];
  for (final l in livraisons) {
    if (!_actif(l) || l['statutBL'] == 'en_attente_controle') continue;
    for (final e in achEcartsDuBL(l)) {
      final st = _vide(e['statutEcart']) ? 'ouvert' : _t(e['statutEcart']);
      // La ligne du bon dit ce qui était attendu et ce qui a été livré pour cet article.
      final ligne = achLignes(l).where((x) => x['produitId'] == e['produitId']).firstOrNull;
      out.add({
        ...e,
        'commandee': ligne?['quantite'],
        'livree': ligne?['quantiteLivree'],
        'id': '${l['id']}#${e['id']}',
        'ecartId': e['id'],
        'blId': l['id'],
        'bl': l['reference'],
        'commande': l['commandeRef'],
        'date': l['date'],
        'fournisseur': l['fournisseurNom'],
        'fournisseurCode': l['fournisseur'],
        'typeLibelle': achLibelleTypeEcart(e['type']),
        'statutEcart': st,
        'statutLibelle': achLibelleStatutEcart(st),
      });
    }
  }
  out.sort((a, b) => '${b['date']}'.compareTo('${a['date']}'));
  return out;
}

/// Les indicateurs du registre : écarts ouverts, valeur encore réclamée, avoirs reçus, clôturés.
({int ouverts, num valeurOuverte, int avoirs, int relivraisons, int clotures}) achIndicateursEcarts(Iterable<AchFiche> registre) {
  final l = registre.toList();
  return (
    ouverts: l.where((e) => e['statutEcart'] == 'ouvert').length,
    valeurOuverte: entierSiPossible(l.where(achEcartOuvert).fold<num>(0, (a, e) => a + _n(e['valeur']))),
    avoirs: l.where((e) => e['statutEcart'] == 'avoir_recu').length,
    relivraisons: l.where((e) => e['statutEcart'] == 'relivraison').length,
    clotures: l.where((e) => e['statutEcart'] == 'cloture').length,
  );
}

/// TRAITER un écart : `avoir` (l'avoir du fournisseur est reçu : son numéro est exigé), `relivraison` (le fournisseur relivre : le bon du reliquat est exigé),
/// `cloturer` (clôture ; sans avoir ni relivraison, le motif est exigé). Rend le correctif du BON (`ecarts`). Un écart clôturé ne se rouvre pas.
AchFiche achTraiterEcart({
  required AchFiche livraison,
  required Object? ecartId,
  required String action,
  Object? avoirRef,
  Object? relivraisonRef,
  Object? motif,
  required String par,
  required String le,
}) {
  final es = achEcartsDuBL(livraison);
  final e = es.where((x) => '${x['id']}' == '$ecartId').firstOrNull;
  if (e == null) throw AchRefus('ECART_INTROUVABLE', 'Cet écart n’existe plus sur le bon ${livraison['reference']}.', 'Rouvrir le registre des écarts');
  final st = _vide(e['statutEcart']) ? 'ouvert' : _t(e['statutEcart']);
  if (st == 'cloture') throw AchRefus('ECART_CLOS', 'L’écart sur ${e['produit']} est clôturé : il ne se rouvre pas.', 'Ouvrir une réclamation par une nouvelle réception');
  final AchFiche maj;
  switch (action) {
    case 'avoir':
      if (_vide(avoirRef)) throw const AchRefus('AVOIR_REQUIS', 'Le numéro de l’avoir du fournisseur est obligatoire.', 'Enregistrer l’avoir sur la facture, puis le rattacher');
      if (st == 'avoir_recu') throw AchRefus('ECART_DEJA_COUVERT', 'L’écart est déjà couvert par l’avoir ${e['avoirRef']}.', 'Clôturer l’écart');
      maj = {...e, 'statutEcart': 'avoir_recu', 'avoirRef': _t(avoirRef), 'avoirLe': le, 'traitePar': par};
    case 'relivraison':
      if (st != 'ouvert') throw AchRefus('ECART_NON_OUVERT', 'L’écart est « ${achLibelleStatutEcart(st).toLowerCase()} » : une relivraison ne s’annonce que sur un écart ouvert.', 'Clôturer l’écart');
      if (_vide(relivraisonRef)) throw const AchRefus('RELIVRAISON_REQUISE', 'Le bon de livraison du reliquat est obligatoire.', 'Annoncer le bon du reliquat sur la commande');
      maj = {...e, 'statutEcart': 'relivraison', 'relivraisonRef': _t(relivraisonRef), 'relivraisonLe': le, 'traitePar': par};
    case 'cloturer':
      if (st == 'ouvert' && _vide(motif)) {
        throw const AchRefus('MOTIF_REQUIS', 'Clôturer un écart sans avoir ni relivraison exige son motif.', 'Écrire ce qui a été convenu avec le fournisseur');
      }
      maj = {...e, 'statutEcart': 'cloture', 'clotureLe': le, 'cloturePar': par, if (!_vide(motif)) 'issue': _t(motif)};
    default:
      throw AchRefus('ACTION_INCONNUE', 'Traitement inconnu : $action.', 'Choisir avoir, relivraison ou clôture');
  }
  return {
    'ecarts': [for (final x in es) '${x['id']}' == '$ecartId' ? maj : x]
  };
}

/// La valeur des écarts encore OUVERTS (ni avoir, ni reliquat livré) des bons [livraisons] : ce que la facture ne peut pas encore payer.
num achValeurEcartsOuverts(Iterable<AchFiche> livraisons) {
  num v = 0;
  for (final l in livraisons) {
    if (!_actif(l) || l['statutBL'] == 'en_attente_controle') continue;
    for (final e in achEcartsDuBL(l)) {
      // Un surplus hérité (sans type) n'est pas une retenue sur la facture.
      if (achEcartOuvert(e) && !_vide(e['type'])) v += _n(e['valeur']);
    }
  }
  return entierSiPossible(v);
}

// =============================================================================================================================================
// 6-7. PROCÈS-VERBAUX : commission, signature, validation ; réactifs : contrôles et visa du biologiste
// =============================================================================================================================================

const achStatutsPv = [('etabli', 'Établi'), ('signe', 'Signé'), ('valide', 'Validé')];

String achStatutPv(AchFiche pv) => achStatutsPv.any((s) => s.$1 == _t(pv['statutPv'])) ? _t(pv['statutPv']) : 'etabli';
String achLibelleStatutPv(Object? code) => _libelle(achStatutsPv, code);

/// La température d'arrivée d'un réactif.
const achEtatsTemperature = [('conforme', 'Conforme'), ('hors_plage', 'Hors plage')];

/// Les compléments d'un PV (cette vague), à poser sur la fiche qu'`etablirPv` rend : la COMMISSION de réception (magasinier, surveillant ou pharmacien, comptable),
/// les observations, et pour les réactifs les quatre contrôles. Refus nommés : commission incomplète, température non renseignée. La conclusion reste celle de la
/// commission (la règle d'origine ne la déduit pas des contrôles, écart E19) : c'est le VISA du biologiste qui ouvre l'utilisation au laboratoire.
AchFiche achComplementPv({required String nature, required AchFiche saisie}) {
  for (final (k, qui) in const [('commissionMagasinier', 'le magasinier'), ('commissionSurveillant', 'le surveillant ou le pharmacien'), ('commissionComptable', 'le comptable')]) {
    if (_vide(saisie[k])) throw AchRefus('PV_COMMISSION_INCOMPLETE', 'La commission de réception est incomplète : $qui n’est pas nommé.', 'Nommer les trois membres de la commission');
  }
  final v = <String, Object?>{
    'commission': {'magasinier': _t(saisie['commissionMagasinier']), 'surveillant': _t(saisie['commissionSurveillant']), 'comptable': _t(saisie['commissionComptable'])},
    'observations': _t(saisie['observations']),
    'statutPv': 'etabli',
  };
  if (nature != natureReactifs) return v;
  final temp = _t(saisie['temperature']);
  if (!achEtatsTemperature.any((x) => x.$1 == temp)) {
    throw const AchRefus('PV_TEMPERATURE_REQUISE', 'La température à l’arrivée n’est pas renseignée.', 'Dire si elle est conforme ou hors plage');
  }
  final integrite = saisie['integrite'] == true, peremption = saisie['peremptionSuffisante'] == true;
  return {
    ...v,
    'integrite': integrite,
    'temperature': temp,
    if (!_vide(saisie['temperatureRelevee'])) 'temperatureRelevee': _t(saisie['temperatureRelevee']),
    'peremptionSuffisante': peremption,
    'certificatAnalyse': saisie['certificatAnalyse'] == true,
    'chaineFroid': temp == 'conforme',
  };
}

/// SIGNER le PV (la commission l'a signé), puis le VALIDER (la Direction). On ne valide pas un PV non signé ; rien ne revient en arrière.
AchFiche achSignerPv(AchFiche pv, {required String par, required String le}) {
  if (achStatutPv(pv) != 'etabli') throw AchRefus('PV_DEJA_SIGNE', 'Le PV ${pv['reference']} est déjà ${achLibelleStatutPv(achStatutPv(pv)).toLowerCase()}.', 'Aucun geste');
  return {'statutPv': 'signe', 'signePar': par, 'signeLe': le};
}

AchFiche achValiderPv(AchFiche pv, {required String par, required String le}) {
  final st = achStatutPv(pv);
  if (st == 'valide') throw AchRefus('PV_DEJA_VALIDE', 'Le PV ${pv['reference']} est déjà validé.', 'Aucun geste');
  if (st != 'signe') throw AchRefus('PV_NON_SIGNE', 'Le PV ${pv['reference']} n’est pas signé par la commission : il ne se valide pas.', 'Le faire signer, puis le valider');
  return {'statutPv': 'valide', 'validePar': par, 'valideLe': le};
}

/// Le VISA DU BIOLOGISTE sur un PV de réactifs : obligatoire avant toute utilisation au laboratoire. Refusé sur un lot conclu « Non conforme ».
AchFiche achViserPvReactifs(AchFiche pv, {required String biologiste, required String le}) {
  if (pv['nature'] != natureReactifs) throw const AchRefus('PV_SANS_VISA', 'Le visa du biologiste ne concerne que les réactifs.', 'Aucun geste');
  if (pv['visaBiologiste'] is Map) throw AchRefus('PV_DEJA_VISE', 'Le PV ${pv['reference']} porte déjà le visa du biologiste.', 'Aucun geste');
  if (pv['conclusion'] == conclusionNonConforme) {
    throw AchRefus('PV_NON_CONFORME', 'Le PV ${pv['reference']} conclut « Non conforme » : ces réactifs ne reçoivent pas de visa.', 'Retourner le lot au fournisseur');
  }
  if (_vide(biologiste)) throw const AchRefus('BIOLOGISTE_REQUIS', 'Le visa porte le nom du biologiste.', 'Ouvrir la session du biologiste');
  return {
    'visaBiologiste': {'par': biologiste, 'le': le}
  };
}

/// Le refus d'UTILISER au laboratoire les réactifs d'un PV, ou `null` quand ils sont utilisables. (Un PV d'avant cette vague, sans contrôle ni visa, est refusé de
/// la même façon : le visa ne se présume pas.)
AchRefus? achRefusUtilisationReactifs(AchFiche pv) {
  if (pv['nature'] != natureReactifs) return null;
  if (pv['conclusion'] == conclusionNonConforme) {
    return AchRefus('REACTIFS_NON_CONFORMES', 'Les réactifs du PV ${pv['reference']} sont conclus « Non conforme ».', 'Ne pas les utiliser : les retourner au fournisseur');
  }
  if (pv['visaBiologiste'] is! Map) {
    return AchRefus('VISA_BIOLOGISTE_REQUIS', 'Les réactifs du PV ${pv['reference']} n’ont pas le visa du biologiste : ils ne s’utilisent pas au laboratoire.', 'Faire viser le PV par le biologiste');
  }
  return null;
}

// =============================================================================================================================================
// 8-9. FOURNISSEURS : fiche complète, soldes, catalogue et derniers prix, extrait de compte
// =============================================================================================================================================

const achStatutsFournisseur = [('actif', 'Actif'), ('suspendu', 'Suspendu')];

String achStatutFournisseur(AchFiche f) => f['statutFournisseur'] == 'suspendu' ? 'suspendu' : 'actif';
String achLibelleStatutFournisseur(Object? code) => _libelle(achStatutsFournisseur, code);
bool achAssujettiAib(AchFiche f) => f['assujettiAib'] == true;

/// L'IFU saisi, chiffres seuls ; vide s'il n'est pas saisi (il n'est jamais exigé).
String achIfu(Object? v) => _t(v).replaceAll(RegExp(r'[^0-9]'), '');

/// Ce que le formulaire du fournisseur écrit : les sept champs de la maquette (`valeursFournisseur`) PLUS l'identité fiscale et bancaire de cette vague. Un champ
/// vide reste vide. Refus nommés : IFU saisi qui n'a pas treize chiffres, délai de règlement négatif.
AchFiche achValeursFournisseur(AchFiche saisie) {
  final v = valeursFournisseur(saisie);
  final ifu = achIfu(saisie['ifu']);
  if (ifu.isNotEmpty && ifu.length != 13) {
    throw AchRefus('IFU_INVALIDE', 'L’IFU saisi porte ${ifu.length} chiffre(s) : un IFU en compte treize.', 'Corriger l’IFU, ou le laisser vide');
  }
  final delai = achNombreSaisi(saisie['delaiReglement']);
  if (delai != null && delai < 0) throw const AchRefus('DELAI_INVALIDE', 'Le délai de règlement ne peut pas être négatif.', 'Saisir un nombre de jours');
  return {
    ...v,
    'ifu': ifu,
    'rccm': _t(saisie['rccm']),
    'adresse': _t(saisie['adresse']),
    'courriel': _t(saisie['courriel']),
    'banque': _t(saisie['banque']),
    'rib': _t(saisie['rib']),
    'delaiReglement': delai,
    'assujettiAib': saisie['assujettiAib'] == true,
    'statutFournisseur': saisie['statutFournisseur'] == 'suspendu' ? 'suspendu' : 'actif',
  };
}

bool _dans(Object? date, String du, String au) {
  final j = _jour(date);
  return (du.isEmpty || j.compareTo(du) >= 0) && (au.isEmpty || j.compareTo(au) <= 0);
}

/// Les SOLDES par fournisseur : achats de la période (factures datées dans [du]..[au], toutes taxes), payé sur ces factures, et l'ENCOURS (reste dû de toutes
/// ses factures actives, quelle que soit la période : une dette ne disparaît pas en changeant de mois).
List<AchFiche> achSoldesFournisseurs({required Iterable<AchFiche> fournisseurs, required Iterable<AchFiche> factures, String du = '', String au = ''}) => [
      for (final f in fournisseurs)
        () {
          final siennes = [for (final x in factures) if (_actif(x) && _t(x['fournisseur']) == _t(f['code'])) x];
          final periode = [for (final x in siennes) if (_dans(x['date'], du, au)) x];
          return <String, Object?>{
            ...f,
            'nbFactures': periode.length,
            'achats': entierSiPossible(periode.fold<num>(0, (a, x) => a + achTotauxFacture(x).ttc)),
            'paye': entierSiPossible(periode.fold<num>(0, (a, x) => a + achTotauxFacture(x).regle)),
            'encours': entierSiPossible(siennes.fold<num>(0, (a, x) => a + achTotauxFacture(x).reste)),
          };
        }()
    ];

/// Le CATALOGUE d'un fournisseur : chaque article qu'il a livré ou qu'on lui a commandé, avec son DERNIER prix d'achat (celui du bon réceptionné le plus récent,
/// à défaut celui de la dernière commande), la date et la pièce qui le portent.
List<AchFiche> achCatalogueFournisseur(Object? code, {required Iterable<AchFiche> commandes, required Iterable<AchFiche> livraisons}) {
  final vus = <String, AchFiche>{};
  void voir(AchFiche piece, AchFiche l, String source, bool recu) {
    final id = '${l['produitId'] ?? l['produit']}';
    final a = vus[id];
    final date = _jour(piece['date']);
    final quantite = recu ? achAccepteeLigne(l) : 0;
    if (a == null) {
      vus[id] = {
        'id': id,
        'produitId': l['produitId'],
        'produit': l['produit'],
        'unite': l['unite'],
        'dernierPrix': _n(l['prixUnitaire']),
        'date': date,
        'piece': piece['reference'],
        'source': source,
        'recu': recu,
        'quantiteRecue': quantite,
      };
      return;
    }
    a['quantiteRecue'] = _n(a['quantiteRecue']) + quantite;
    // Un prix reçu l'emporte sur un prix commandé ; à source égale, le plus récent.
    final mieux = (recu && a['recu'] != true) || (recu == (a['recu'] == true) && date.compareTo('${a['date']}') > 0);
    if (mieux) {
      a.addAll({'dernierPrix': _n(l['prixUnitaire']), 'date': date, 'piece': piece['reference'], 'source': source, 'recu': recu});
    }
  }

  for (final c in commandes) {
    if (!_actif(c) || _t(c['fournisseur']) != _t(code) || c['statutCommande'] == 'annulee') continue;
    for (final l in achLignes(c)) {
      voir(c, l, 'Commande', false);
    }
  }
  for (final b in livraisons) {
    if (!_actif(b) || _t(b['fournisseur']) != _t(code) || b['statutBL'] == 'en_attente_controle') continue;
    for (final l in achLignes(b)) {
      if (achAccepteeLigne(l) > 0) voir(b, l, 'Réception', true);
    }
  }
  return trierPar(vus.values.toList(), (x) => x['produit']);
}

/// L'EXTRAIT DE COMPTE d'un fournisseur sur [du]..[au] : le solde dû à l'ouverture, puis chaque pièce dans l'ordre (facture au crédit ; retenue d'AIB, avoir et
/// règlement au débit), le solde dû après chacune. Le solde est celui du compte du fournisseur (crédits − débits).
({num ouverture, List<AchFiche> lignes, num debit, num credit, num solde}) achExtraitCompte({required Object? code, required Iterable<AchFiche> factures, String du = '', String au = ''}) {
  final pieces = <AchFiche>[];
  void piece(Object? date, String nature, Object? reference, String libelle, num debit, num credit) {
    if (debit == 0 && credit == 0) return;
    pieces.add({'date': _jour(date), 'nature': nature, 'reference': reference, 'libelle': libelle, 'debit': entierSiPossible(debit), 'credit': entierSiPossible(credit)});
  }

  for (final f in factures) {
    if (!_actif(f) || _t(f['fournisseur']) != _t(code)) continue;
    final t = achTotauxFacture(f);
    final ref = f['reference'];
    piece(f['date'], 'Facture', ref, 'Facture ${_t(f['numeroFournisseur']).isEmpty ? ref : f['numeroFournisseur']}', 0, t.ttc);
    final r = f['retenueAib'];
    if (r is Map) piece(r['date'] ?? f['date'], 'Retenue AIB', ref, 'AIB retenu à la source (${r['taux']} %)', _n(r['montant']), 0);
    for (final a in _liste(f['avoirs'])) {
      piece(a['date'], 'Avoir', a['numero'], 'Avoir ${a['numero']} sur $ref', _n(a['montant']), 0);
    }
    final rs = _liste(f['reglements']);
    for (final x in rs) {
      piece(x['date'], 'Règlement', x['reference'] ?? ref, 'Règlement ${achLibelleModeReglement(x['mode'])} de $ref', _n(x['montant']), 0);
    }
    // Une facture « payée » d'avant cette vague ne porte pas ses règlements : elle se solde à sa date de paiement.
    if (rs.isEmpty && t.regle > 0) piece(f['datePaiement'] ?? f['date'], 'Règlement', ref, 'Règlement de $ref', t.regle, 0);
  }
  const ordre = {'Facture': 0, 'Retenue AIB': 1, 'Avoir': 2, 'Règlement': 3};
  pieces.sort((a, b) {
    final d = '${a['date']}'.compareTo('${b['date']}');
    return d != 0 ? d : ordre['${a['nature']}']!.compareTo(ordre['${b['nature']}']!);
  });
  num ouverture = 0;
  for (final p in pieces) {
    if (du.isNotEmpty && '${p['date']}'.compareTo(du) < 0) ouverture += _n(p['credit']) - _n(p['debit']);
  }
  var solde = ouverture;
  num debit = 0, credit = 0;
  final lignes = <AchFiche>[];
  for (final p in pieces) {
    if (!_dans(p['date'], du, au)) continue;
    solde += _n(p['credit']) - _n(p['debit']);
    debit += _n(p['debit']);
    credit += _n(p['credit']);
    lignes.add({...p, 'id': 'X${lignes.length + 1}', 'solde': entierSiPossible(solde)});
  }
  return (ouverture: entierSiPossible(ouverture), lignes: lignes, debit: entierSiPossible(debit), credit: entierSiPossible(credit), solde: entierSiPossible(solde));
}

// =============================================================================================================================================
// 10-11. FACTURES FOURNISSEURS : rapprochement à trois, totaux, payable, comptabilisation, règlement, avoir
// =============================================================================================================================================

/// Les modes de règlement admis pour un fournisseur : la LISTE DE LA CLINIQUE (réglage daté `listes.m7.modesReglementFournisseur`, entrées « code=Libellé » ; valeur
/// d'attente : virement, chèque, espèces, Mobile Money — spécification du 06/12/2026).
const String achCleModesReglement = 'listes.m7.modesReglementFournisseur';

List<(String, String)> get achModesReglement => [for (final e in ListesReference.entrees(achCleModesReglement)) (e.code, e.libelle)];

String achLibelleModeReglement(Object? code) => ListesReference.libelleDe(achCleModesReglement, code);

const achStatutsComptables = [('a_comptabiliser', 'À comptabiliser'), ('comptabilisee', 'Comptabilisée')];

String achStatutComptable(AchFiche f) => ((f['ecritureIds'] as List?) ?? const []).isNotEmpty ? 'comptabilisee' : 'a_comptabiliser';
String achLibelleStatutComptable(Object? code) => _libelle(achStatutsComptables, code);

/// Les totaux d'une facture : hors taxes, TVA, toutes taxes (le montant facturé), AIB retenu à la source (au taux SAISI à la retenue), avoirs, réglé, net à payer
/// (toutes taxes − AIB retenu − avoirs) et reste. Une facture « payée » ou « soldée » d'avant cette vague, sans règlement porté, est réglée pour son net.
({num ht, num tva, num ttc, num aibRetenu, num avoirs, num netAPayer, num regle, num reste}) achTotauxFacture(AchFiche f) {
  final ttc = _n(f['montantFacture']);
  final tva = _n(f['montantTVA']);
  final ht = f['montantHT'] == null ? ttc - tva : _n(f['montantHT']);
  final aib = f['retenueAib'] is Map ? _n((f['retenueAib'] as Map)['montant']) : 0;
  final avoirs = _liste(f['avoirs']).fold<num>(0, (a, x) => a + _n(x['montant']));
  final net = ttc - aib - avoirs;
  final rs = _liste(f['reglements']);
  final regle = rs.isNotEmpty ? rs.fold<num>(0, (a, x) => a + _n(x['montant'])) : (statutsDetteFournisseurSoldee.contains(_t(f['statutPaiement'])) ? net : 0);
  final reste = net - regle;
  return (
    ht: entierSiPossible(ht),
    tva: entierSiPossible(tva),
    ttc: entierSiPossible(ttc),
    aibRetenu: entierSiPossible(aib),
    avoirs: entierSiPossible(avoirs),
    netAPayer: entierSiPossible(net),
    regle: entierSiPossible(regle),
    reste: entierSiPossible(reste < 0 ? 0 : reste)
  );
}

/// Le statut de règlement LU sur les totaux (payée, partielle, impayée) : c'est celui que le règlement écrit dans `statutPaiement`.
String achStatutReglement(AchFiche f) {
  final t = achTotauxFacture(f);
  if (t.netAPayer > 0 && t.reste <= 0) return reglementPayee;
  if (t.netAPayer <= 0 && _liste(f['avoirs']).isNotEmpty) return reglementPayee;
  return t.regle > 0 ? reglementPartielle : reglementImpayee;
}

/// Les totaux d'un registre de factures (le pied de l'écran).
({num ht, num tva, num ttc, num aibRetenu, num netAPayer, num reste}) achTotauxFactures(Iterable<AchFiche> factures) {
  num ht = 0, tva = 0, ttc = 0, aib = 0, net = 0, reste = 0;
  for (final f in factures) {
    final t = achTotauxFacture(f);
    ht += t.ht;
    tva += t.tva;
    ttc += t.ttc;
    aib += t.aibRetenu;
    net += t.netAPayer;
    reste += t.reste;
  }
  return (ht: entierSiPossible(ht), tva: entierSiPossible(tva), ttc: entierSiPossible(ttc), aibRetenu: entierSiPossible(aib), netAPayer: entierSiPossible(net), reste: entierSiPossible(reste));
}

/// Les bons CONTRÔLÉS que la facture rapproche : celui qu'elle nomme (`blRef`), sinon tous ceux de sa commande.
List<AchFiche> achLivraisonsDeFacture(AchFiche f, Iterable<AchFiche> livraisons) {
  final tous = [for (final l in livraisons) if (_actif(l) && l['statutBL'] != 'en_attente_controle') l];
  if (!_vide(f['blRef'])) {
    final par = [for (final l in tous) if (_t(l['reference']) == _t(f['blRef'])) l];
    if (par.isNotEmpty) return par;
  }
  return _vide(f['commandeRef']) ? const [] : [for (final l in tous) if (_t(l['commandeRef']) == _t(f['commandeRef'])) l];
}

/// LE RAPPROCHEMENT À TROIS : bon de commande = réception = facture, article par article. Chaque ligne dit la quantité commandée, reçue (acceptée), facturée, le
/// prix du bon de commande et le prix facturé, et ses anomalies (`quantite` : facturé ≠ reçu ; `prix` : prix facturé ≠ prix du bon de commande ; `hors_commande`).
/// Une facture sans lignes (pièce d'avant cette vague) se rapproche sur les MONTANTS. `statut` : `rapproche`, `anomalie`, ou `non_rapproche` (ni commande ni bon).
({List<AchFiche> lignes, num montantCommande, num montantRecu, num montantFacture, num ecart, String statut, int anomalies}) achRapprocher(
    {required AchFiche facture, AchFiche? commande, required Iterable<AchFiche> livraisons}) {
  final bons = achLivraisonsDeFacture(facture, livraisons);
  final lf = achLignes(facture);
  final t = achTotauxFacture(facture);
  final montantCommande = commande == null ? 0 : achLignes(commande).fold<num>(0, (a, l) => a + _n(l['montant']));
  final montantRecu = bons.fold<num>(0, (a, b) => a + achLignes(b).fold<num>(0, (x, l) => x + achAccepteeLigne(l) * _n(l['prixUnitaire'])));
  if (commande == null && bons.isEmpty) {
    return (lignes: const [], montantCommande: 0, montantRecu: 0, montantFacture: t.ht, ecart: 0, statut: 'non_rapproche', anomalies: 0);
  }
  if (lf.isEmpty) {
    final base = bons.isEmpty ? montantCommande : montantRecu;
    // La pièce d'origine porte son écart (facturé − livré) : il fait foi quand elle n'a pas de lignes.
    final ecart = facture['ecart'] == null ? t.ht - base : _n(facture['ecart']);
    return (
      lignes: const [],
      montantCommande: entierSiPossible(montantCommande),
      montantRecu: entierSiPossible(montantRecu),
      montantFacture: t.ht,
      ecart: entierSiPossible(ecart),
      statut: ecart == 0 ? 'rapproche' : 'anomalie',
      anomalies: ecart == 0 ? 0 : 1
    );
  }
  final ids = <String>[];
  void noter(Object? id) {
    if (!ids.contains('$id')) ids.add('$id');
  }

  for (final l in commande == null ? const <AchFiche>[] : achLignes(commande)) {
    noter(l['produitId']);
  }
  for (final b in bons) {
    for (final l in achLignes(b)) {
      noter(l['produitId']);
    }
  }
  for (final l in lf) {
    noter(l['produitId']);
  }
  final lignes = <AchFiche>[];
  var anomalies = 0;
  for (final id in ids) {
    final lc = commande == null ? const <AchFiche>[] : [for (final l in achLignes(commande)) if ('${l['produitId']}' == id) l];
    final lr = [for (final b in bons) for (final l in achLignes(b)) if ('${l['produitId']}' == id) l];
    final lfa = [for (final l in lf) if ('${l['produitId']}' == id) l];
    final qc = lc.fold<num>(0, (a, l) => a + _n(l['quantite']));
    final qr = lr.fold<num>(0, (a, l) => a + achAccepteeLigne(l));
    final qf = lfa.fold<num>(0, (a, l) => a + _n(l['quantite']));
    final pc = lc.isEmpty ? null : _n(lc.first['prixUnitaire']);
    final pf = lfa.isEmpty ? null : _n(lfa.first['prixUnitaire']);
    final soucis = <String>[
      if (lc.isEmpty && commande != null && qf > 0) 'hors_commande',
      if (qf != qr) 'quantite',
      if (pc != null && pf != null && pc != pf) 'prix',
    ];
    if (soucis.isNotEmpty) anomalies++;
    final source = lfa.firstOrNull ?? lr.firstOrNull ?? lc.firstOrNull ?? const <String, Object?>{};
    lignes.add({
      'id': id,
      'produitId': source['produitId'],
      'produit': source['produit'],
      'unite': source['unite'],
      'commandee': entierSiPossible(qc),
      'recue': entierSiPossible(qr),
      'facturee': entierSiPossible(qf),
      'prixCommande': pc,
      'prixFacture': pf,
      'ecartQuantite': entierSiPossible(qf - qr),
      'ecartPrix': pc == null || pf == null ? null : entierSiPossible(pf - pc),
      'anomalies': soucis,
    });
  }
  final montantFacture = lf.fold<num>(0, (a, l) => a + _n(l['quantite']) * _n(l['prixUnitaire']));
  return (
    lignes: lignes,
    montantCommande: entierSiPossible(montantCommande),
    montantRecu: entierSiPossible(montantRecu),
    montantFacture: entierSiPossible(montantFacture),
    ecart: entierSiPossible(montantFacture - montantRecu),
    statut: anomalies == 0 ? 'rapproche' : 'anomalie',
    anomalies: anomalies
  );
}

/// Le libellé d'une anomalie de ligne du rapprochement.
String achLibelleAnomalie(Object? code) => switch ('$code') {
      'quantite' => 'Quantité facturée ≠ reçue',
      'prix' => 'Prix facturé ≠ prix du bon de commande',
      'hors_commande' => 'Article absent du bon de commande',
      _ => '$code',
    };

/// ENREGISTRER une facture fournisseur sur SA commande : numéro du fournisseur obligatoire (et unique chez ce fournisseur), lignes facturées (quantité, prix
/// unitaire), TVA saisie à part. Le rapprochement à trois est calculé et PORTÉ par la fiche (`statutRappro`, `ecart`, `montantLivraison`). L'échéance, quand elle
/// n'est pas saisie, suit le délai de règlement de la fiche du fournisseur ; sans délai, elle reste vide (jamais devinée).
AchFiche achFactureEnregistree({
  required AchFiche saisie,
  required List<AchFiche> lignes,
  required AchFiche commande,
  AchFiche? fournisseur,
  required Iterable<AchFiche> livraisons,
  required Iterable<AchFiche> factures,
  required String Function() referenceSuivante,
}) {
  if (_vide(saisie['numeroFournisseur'])) throw const AchRefus('NUMERO_FACTURE_REQUIS', 'Le numéro de la facture du fournisseur est obligatoire.', 'Recopier le numéro porté par la facture');
  if (_vide(saisie['date'])) throw const AchRefus('DATE_REQUISE', 'La date de la facture est obligatoire.', 'Renseigner la date');
  final code = _t(commande['fournisseur']);
  if (factures.any((x) => _actif(x) && _t(x['fournisseur']) == code && _t(x['numeroFournisseur']) == _t(saisie['numeroFournisseur']))) {
    throw AchRefus('FACTURE_DEJA_SAISIE', 'La facture ${saisie['numeroFournisseur']} de ${commande['fournisseurNom']} est déjà enregistrée.', 'Ouvrir la facture existante');
  }
  final lf = <AchFiche>[];
  for (final l in lignes) {
    final q = achNombreSaisi(l['quantite']) ?? 0, pu = achNombreSaisi(l['prixUnitaire']) ?? 0;
    if (q < 0 || pu < 0) throw AchRefus('LIGNE_INVALIDE', '${l['produit']} : une quantité ou un prix facturé ne peut pas être négatif.', 'Corriger la ligne');
    if (q == 0) continue;
    lf.add({'produitId': l['produitId'], 'produit': l['produit'], 'unite': l['unite'], 'quantite': q, 'prixUnitaire': pu, 'montant': entierSiPossible(q * pu)});
  }
  if (lf.isEmpty) throw const AchRefus('FACTURE_SANS_LIGNE', 'La facture ne porte aucune ligne facturée.', 'Saisir au moins une quantité facturée');
  final ht = lf.fold<num>(0, (a, l) => a + _n(l['montant']));
  final tva = achNombreSaisi(saisie['montantTVA']) ?? 0;
  if (tva < 0) throw const AchRefus('TVA_INVALIDE', 'La TVA ne peut pas être négative.', 'Corriger la TVA');
  final date = _jour(saisie['date']);
  var echeance = _jour(saisie['echeance']);
  final delai = achNombreSaisi(fournisseur?['delaiReglement']);
  if (echeance.isEmpty && delai != null) echeance = iso(DateTime.parse(date).add(Duration(days: delai.toInt())));
  final fiche = <String, Object?>{
    'reference': referenceSuivante(),
    'numeroFournisseur': _t(saisie['numeroFournisseur']),
    if (!_vide(saisie['numeroNormalise'])) 'numeroNormalise': _t(saisie['numeroNormalise']),
    'date': date,
    'commandeRef': commande['reference'],
    if (!_vide(saisie['blRef'])) 'blRef': _t(saisie['blRef']),
    'fournisseur': code,
    'fournisseurNom': commande['fournisseurNom'],
    if (!_vide(fournisseur?['ifu'])) 'fournisseurIfu': fournisseur!['ifu'],
    'lignes': lf,
    'montantHT': entierSiPossible(ht),
    if (tva > 0) 'montantTVA': tva,
    'montantFacture': entierSiPossible(ht + tva),
    'echeance': echeance,
    'statutPaiement': reglementImpayee,
  };
  final r = achRapprocher(facture: fiche, commande: commande, livraisons: livraisons);
  return {...fiche, 'montantLivraison': r.montantRecu, 'ecart': r.ecart, 'statutRappro': r.statut == 'non_rapproche' ? 'anomalie' : r.statut};
}

/// Ce que la facture peut encore PAYER : son reste, diminué de la valeur des écarts encore ouverts sur ses bons (ni avoir, ni reliquat livré). Recette :
/// 100 commandés, 90 acceptés, 10 endommagés → la facture de 100 n'est payable qu'à hauteur de 90 jusqu'à l'avoir ou la relivraison.
({num payable, num retenuEcarts}) achPayable(AchFiche facture, Iterable<AchFiche> livraisons) {
  final t = achTotauxFacture(facture);
  final ouverts = achValeurEcartsOuverts(achLivraisonsDeFacture(facture, livraisons));
  final plafond = t.netAPayer - ouverts - t.regle;
  final p = plafond < t.reste ? plafond : t.reste;
  return (payable: entierSiPossible(p < 0 ? 0 : p), retenuEcarts: ouverts);
}

/// Les comptes de la pièce d'achat : ceux de l'automatisation DOCUMENTÉE du journal des achats (« Réception d'une commande », `cpaAutomatisations`) — le journal,
/// le compte de charge débité, le compte fournisseur crédité. Lus, jamais réécrits ici.
({String journal, String charge, String fournisseur}) achComptesAchat() {
  final a = cpaAutomatisations.firstWhere((x) => x.$2.startsWith('M7'));
  return (journal: a.$3, charge: a.$4, fournisseur: a.$5);
}

/// La VENTILATION COMPTABLE d'une facture, telle qu'elle sera écrite : la charge au débit pour le montant toutes taxes (la TVA d'une clinique exonérée n'est pas
/// récupérable : elle reste dans la charge — À VALIDER par le Comptable), le fournisseur au crédit. [compteFournisseur] : celui des Paramètres quand ils en portent un.
List<AchFiche> achVentilationFacture(AchFiche f, {String? compteFournisseur}) {
  final c = achComptesAchat();
  final ttc = achTotauxFacture(f).ttc;
  return [
    {'compte': c.charge, 'compteLibelle': cpaCompteLibelle(c.charge), 'debit': ttc, 'credit': 0},
    {'compte': _vide(compteFournisseur) ? c.fournisseur : compteFournisseur, 'compteLibelle': cpaCompteLibelle(_vide(compteFournisseur) ? c.fournisseur : compteFournisseur), 'debit': 0, 'credit': ttc},
  ];
}

/// La mention portée partout où la ventilation est montrée.
const String achVentilationAValider =
    'Ventilation proposée : la charge porte le montant toutes taxes (TVA non récupérée), le fournisseur est crédité du même montant. À valider par le Comptable.';

/// VALIDER ET COMPTABILISER : les lignes de la pièce du journal des achats, en brouillon, équilibrées (RG-10, contrôlé avant d'écrire), numérotées à la suite du
/// journal. Refus nommés : déjà comptabilisée, montant nul, exercice clos (le refus du domaine comptable est relayé tel quel).
List<AchFiche> achEcrituresFacture({
  required AchFiche facture,
  required Iterable<AchFiche> ecritures,
  Iterable<AchFiche> exercices = const [],
  String? compteFournisseur,
  String centreCout = '',
  String? saisiPar,
}) {
  final ref = _t(facture['reference']);
  if (achStatutComptable(facture) == 'comptabilisee') {
    throw AchRefus('FACTURE_DEJA_COMPTABILISEE', 'La facture $ref est déjà comptabilisée.', 'La corriger par un avoir, jamais en la réécrivant');
  }
  if (achTotauxFacture(facture).ttc <= 0) throw AchRefus('FACTURE_SANS_MONTANT', 'La facture $ref ne porte aucun montant.', 'Renseigner le montant facturé');
  return _piece(
      journal: achComptesAchat().journal,
      date: _jour(facture['date']),
      libelle: 'Facture fournisseur $ref : ${_t(facture['fournisseurNom'])}',
      lignes: achVentilationFacture(facture, compteFournisseur: compteFournisseur),
      facture: facture,
      ecritures: ecritures,
      exercices: exercices,
      centreCout: centreCout,
      origine: 'Facture fournisseur',
      saisiPar: saisiPar);
}

List<AchFiche> _piece({
  required String journal,
  required String date,
  required String libelle,
  required List<AchFiche> lignes,
  required AchFiche facture,
  required Iterable<AchFiche> ecritures,
  required Iterable<AchFiche> exercices,
  required String centreCout,
  required String origine,
  String? saisiPar,
}) {
  final List<AchFiche> posees;
  try {
    posees = cpaEcrituresDeSaisie(
        date: date,
        journal: journal,
        libelle: libelle,
        centreCout: centreCout,
        piece: _t(facture['reference']),
        lignes: lignes,
        statut: 'brouillon',
        exercice: cpaAnnee(date) ?? DateTime.parse(date).year,
        toutes: ecritures,
        exercices: exercices);
    // RG-10 : une pièce automatique déséquilibrée n'est jamais écrite, brouillon compris (contrôle du domaine comptable, refus nommé).
    cpaExigerEquilibre(posees, origine: origine);
  } on CpaRefus catch (e) {
    throw AchRefus('ECRITURE_REFUSEE', e.toString(), 'Corriger la date de la pièce ou rouvrir l’exercice');
  }
  return [
    for (final l in posees) {...l, 'origine': origine, 'pieceId': facture['id'], 'pieceNumero': facture['reference'], if (saisiPar != null) 'saisiPar': saisiPar}
  ];
}

/// ENREGISTRER UN RÈGLEMENT : le correctif de la facture (`reglements`, `statutPaiement`, `datePaiement` quand elle est soldée) et, quand un compte de trésorerie
/// est donné ([tresorerie] : la fiche `banques` du compte de sortie), les lignes de la pièce de règlement en brouillon (fournisseur au débit, trésorerie au crédit).
/// Refus nommés : facture non comptabilisée, mode hors de la liste, montant absent, montant au-delà de ce qui est PAYABLE (écart de livraison ouvert compris).
({AchFiche patch, AchFiche reglement, List<AchFiche> ecritures}) achEnregistrerReglement({
  required AchFiche facture,
  required Iterable<AchFiche> livraisons,
  required AchFiche saisie,
  AchFiche? tresorerie,
  required Iterable<AchFiche> ecritures,
  Iterable<AchFiche> exercices = const [],
  String? compteFournisseur,
  required String par,
}) {
  final ref = _t(facture['reference']);
  if (achStatutComptable(facture) != 'comptabilisee') {
    throw AchRefus('FACTURE_NON_COMPTABILISEE', 'La facture $ref n’est pas comptabilisée : elle ne se règle pas avant.', 'Valider et comptabiliser la facture');
  }
  final mode = _t(saisie['mode']);
  if (!achModesReglement.any((m) => m.$1 == mode)) {
    throw AchRefus('MODE_REQUIS', 'Le mode de règlement est obligatoire : ${[for (final m in achModesReglement) m.$2.toLowerCase()].join(', ')}.', 'Choisir le mode de règlement');
  }
  final montant = achNombreSaisi(saisie['montant']);
  if (montant == null || montant <= 0) throw const AchRefus('MONTANT_REQUIS', 'Le montant du règlement est obligatoire.', 'Saisir le montant réglé');
  if (_vide(saisie['date'])) throw const AchRefus('DATE_REQUISE', 'La date du règlement est obligatoire.', 'Renseigner la date');
  final t = achTotauxFacture(facture);
  final p = achPayable(facture, livraisons);
  if (montant > p.payable) {
    throw AchRefus(
        'REGLEMENT_EXCEDE_PAYABLE',
        p.retenuEcarts > 0
            ? 'La facture $ref n’est payable qu’à hauteur de ${money(p.payable)} : ${money(p.retenuEcarts)} restent suspendus à un écart de livraison ouvert (reste dû : ${money(t.reste)}).'
            : 'Le règlement de ${money(montant)} dépasse le reste dû de la facture $ref (${money(t.reste)}).',
        p.retenuEcarts > 0 ? 'Régler ${money(p.payable)} au plus ; le solde attend l’avoir du fournisseur ou la relivraison' : 'Saisir un montant au plus égal au reste dû');
  }
  final date = _jour(saisie['date']);
  final existants = _liste(facture['reglements']);
  final reglement = <String, Object?>{
    'id': 'R${existants.length + 1}',
    'date': date,
    'mode': mode,
    'montant': montant,
    if (!_vide(saisie['reference'])) 'reference': _t(saisie['reference']),
    if (tresorerie != null) 'compteTresorerie': tresorerie['compteComptable'],
    'par': par,
  };
  final apres = <String, Object?>{...facture, 'reglements': [...existants, reglement]};
  final statut = achStatutReglement(apres);
  final lignes = tresorerie == null
      ? const <AchFiche>[]
      : _piece(
          journal: tresorerie['nature'] == 'caisse' ? _journalCaisse : _journalBanque,
          date: date,
          libelle: 'Règlement ${achLibelleModeReglement(mode).toLowerCase()} facture fournisseur $ref : ${_t(facture['fournisseurNom'])}',
          lignes: [
            {
              'compte': _vide(compteFournisseur) ? achComptesAchat().fournisseur : compteFournisseur,
              'compteLibelle': cpaCompteLibelle(_vide(compteFournisseur) ? achComptesAchat().fournisseur : compteFournisseur),
              'debit': montant,
              'credit': 0
            },
            {'compte': tresorerie['compteComptable'], 'compteLibelle': _t(tresorerie['intitule']), 'debit': 0, 'credit': montant},
          ],
          facture: facture,
          ecritures: ecritures,
          exercices: exercices,
          centreCout: '',
          origine: 'Règlement fournisseur',
          saisiPar: par);
  return (
    patch: {'reglements': [...existants, reglement], 'statutPaiement': statut, if (statut == reglementPayee) 'datePaiement': date},
    reglement: reglement,
    ecritures: lignes
  );
}

/// Le journal de la pièce de règlement : celui dont le compte de contrepartie est le compte de la fiche de trésorerie (journaux du référentiel comptable).
String get _journalCaisse => cpaJournaux.firstWhere((j) => j.$1 == 'CAI').$1;
String get _journalBanque => cpaJournaux.firstWhere((j) => j.$1 == 'BQ').$1;

/// ENREGISTRER UN AVOIR du fournisseur sur la facture : numéro, date et montant obligatoires ; l'avoir ne dépasse pas ce qui reste dû. Rend le correctif de la
/// facture et, quand elle est comptabilisée, la pièce qui contre-passe la charge au prorata (fournisseur au débit, charge au crédit), en brouillon.
({AchFiche patch, AchFiche avoir, List<AchFiche> ecritures}) achEnregistrerAvoir({
  required AchFiche facture,
  required AchFiche saisie,
  required Iterable<AchFiche> ecritures,
  Iterable<AchFiche> exercices = const [],
  String? compteFournisseur,
  required String par,
}) {
  final ref = _t(facture['reference']);
  if (_vide(saisie['numero'])) throw const AchRefus('AVOIR_NUMERO_REQUIS', 'Le numéro de l’avoir du fournisseur est obligatoire.', 'Recopier le numéro porté par l’avoir');
  if (_vide(saisie['date'])) throw const AchRefus('DATE_REQUISE', 'La date de l’avoir est obligatoire.', 'Renseigner la date');
  final montant = achNombreSaisi(saisie['montant']);
  if (montant == null || montant <= 0) throw const AchRefus('MONTANT_REQUIS', 'Le montant de l’avoir est obligatoire.', 'Saisir le montant de l’avoir');
  final existants = _liste(facture['avoirs']);
  if (existants.any((a) => _t(a['numero']) == _t(saisie['numero']))) {
    throw AchRefus('AVOIR_DEJA_SAISI', 'L’avoir ${saisie['numero']} est déjà porté par la facture $ref.', 'Aucun geste');
  }
  final t = achTotauxFacture(facture);
  if (montant > t.reste) {
    throw AchRefus('AVOIR_EXCEDE_RESTE', 'L’avoir de ${money(montant)} dépasse le reste dû de la facture $ref (${money(t.reste)}).', 'Corriger le montant ; un trop-payé se rembourse hors de cette facture');
  }
  final date = _jour(saisie['date']);
  final avoir = <String, Object?>{
    'id': 'A${existants.length + 1}',
    'numero': _t(saisie['numero']),
    'date': date,
    'montant': montant,
    if (!_vide(saisie['motif'])) 'motif': _t(saisie['motif']),
    if (!_vide(saisie['ecart'])) 'ecart': _t(saisie['ecart']),
    'par': par,
  };
  final apres = <String, Object?>{...facture, 'avoirs': [...existants, avoir]};
  final c = achComptesAchat();
  final lignes = achStatutComptable(facture) != 'comptabilisee'
      ? const <AchFiche>[]
      : _piece(
          journal: c.journal,
          date: date,
          libelle: 'Avoir ${avoir['numero']} sur facture fournisseur $ref : ${_t(facture['fournisseurNom'])}',
          lignes: [
            {
              'compte': _vide(compteFournisseur) ? c.fournisseur : compteFournisseur,
              'compteLibelle': cpaCompteLibelle(_vide(compteFournisseur) ? c.fournisseur : compteFournisseur),
              'debit': montant,
              'credit': 0
            },
            {'compte': c.charge, 'compteLibelle': cpaCompteLibelle(c.charge), 'debit': 0, 'credit': montant},
          ],
          facture: facture,
          ecritures: ecritures,
          exercices: exercices,
          centreCout: '',
          origine: 'Avoir fournisseur',
          saisiPar: par);
  final statut = achStatutReglement(apres);
  return (patch: {'avoirs': [...existants, avoir], 'statutPaiement': statut, if (statut == reglementPayee && _vide(facture['datePaiement'])) 'datePaiement': date}, avoir: avoir, ecritures: lignes);
}
