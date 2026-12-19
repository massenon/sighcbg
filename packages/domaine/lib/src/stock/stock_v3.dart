/// PHARMACIE & STOCKS, décisions de la Direction du 06/12/2026 (suite de `stock_v2.dart`) : ce que les décisions TRANCHÉES ajoutent aux règles du stock.
///
///  * LE JOURNAL DES MOUVEMENTS EST INALTÉRABLE (piste d'audit) : ni modification ni archivage d'un mouvement ; une erreur se corrige par un MOUVEMENT INVERSE
///    TRACÉ ([stkGardeMouvement], [stkCorrigerMouvement]). Seules les ANNOTATIONS d'un mouvement (validation d'une perte, pièce jointe, écriture comptable liée,
///    marque de correction) s'ajoutent ; son contenu (article, quantité, sens, dépôt, date, lot, justificatif, auteur) ne change jamais.
///  * L'IMPACT COMPTABLE d'un écart d'inventaire et d'une perte validée devient une ÉCRITURE ÉQUILIBRÉE (RG-10) : les comptes sont LUS (automatisation documentée
///    « Perte ou casse de stock » du plan, vérifiée au plan comptable de la clinique), jamais écrits ici ([stkEcrituresImpact]).
///  * LE PAMP DE LA DERNIÈRE RÉCEPTION VALIDÉE EST LE PRIX DE CESSION IMMÉDIAT ([stkPampVersion]) : le moteur de prix en fait la version du prix d'achat.
///  * La DISPENSATION : le registre des ordonnances servies (à délivrer, partiel, délivré) et des bons du personnel M10 ([stkRegistreDispensation]).
///  * La VENTE D'UN CLIENT LIBRE à la pharmacie externe ([stkLignesClientLibre]) : comptant intégral, ni crédit ni chèque (RL-CL-01 à 05, tenus par la caisse).
///  * Le POINT DU STOCK et le SUIVI DES VENTES : filtres et export ([stkFiltrerLignesVentes]).
library;

import '../comptabilite/cpa_ecritures.dart';
import '../comptabilite/cpa_v2.dart' show cpaRefusEquilibreAuto;
import '../comptabilite/cpa_syscohada.dart' show CpaComptesSyscohada, cpaComptePerteStockPour;
import '../format/format_fr.dart';
import '../format/js.dart';
import '../format/recherche.dart' show normaliser;
import '../numerotation/numerotation.dart';
import 'stock_v2.dart';
import 'stock_v4.dart' show stkPrixCession;

double _n(Object? v) => nombreOuZero(v);
String _t(Object? v) => v == null ? '' : '$v'.trim();
bool _vrai(Object? v) => v != null && v != '' && v != false && v != 0;
Object _entier(double d) => d == d.truncateToDouble() ? d.toInt() : d;
String _jour(Object? v) {
  final s = _t(v);
  return s.length >= 10 ? s.substring(0, 10) : s;
}

List<StkFiche> _lignes(Object? v) => [
      if (v is List)
        for (final l in v)
          if (l is Map) l.cast<String, Object?>()
    ];

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Le journal des mouvements est INALTÉRABLE (Direction, 06/12/2026)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le code du refus d'une modification ou d'un archivage d'un mouvement.
const stkCodeMouvementInalterable = 'MOUVEMENT_INALTERABLE';

/// LE CONTENU d'un mouvement : ce qui ne change jamais une fois écrit. Tout autre champ est une ANNOTATION (validation d'une perte, pièce jointe, écriture liée,
/// marque de correction) et peut s'ajouter.
const stkChampsFigesMouvement = [
  'reference', 'date', 'horodatage', 'produitId', 'produit', 'type', 'typeLabel', 'sens', 'nature', 'circuit', 'quantite', 'stockType', 'lot', 'peremption', //
  'justificatif', 'utilisateur', 'valeur', 'prixUnitaire', 'valorisation', 'sensRegul', 'ecart', 'destination', 'dispensationId', 'bonRetourId',
];

bool _memeValeur(Object? a, Object? b) {
  if (a is num && b is num) return a == b;
  if (a is List || b is List || a is Map || b is Map) return '$a' == '$b';
  return _t(a) == _t(b);
}

/// LA GARDE DU JOURNAL DES MOUVEMENTS, tenue AU MOTEUR du magasin (masquer un bouton ne protège rien). [operation] : `inserer`, `modifier` (avec la fiche telle
/// qu'elle serait [apres] et telle qu'elle est [avant]), `archiver`. Rend le motif du refus (nommé) ou `null`.
///
/// Une insertion passe toujours. Une modification passe tant qu'elle ne touche AUCUN champ du contenu ([stkChampsFigesMouvement]). Un archivage est refusé, sauf
/// [annulationDuGeste] : le « Annuler » du message qui suit le geste qui vient d'écrire ce mouvement, sur ce poste (le geste se défait en entier, il n'a pas
/// encore été lu par personne) ; partout ailleurs, l'erreur se corrige par un mouvement inverse ([stkCorrigerMouvement]).
String? stkGardeMouvement(String operation, StkFiche apres, StkFiche? avant, {bool annulationDuGeste = false}) {
  final ref = _t(apres['reference']).isNotEmpty ? _t(apres['reference']) : _t(apres['id']);
  if (operation == 'archiver') {
    if (annulationDuGeste) return null;
    return '$stkCodeMouvementInalterable : le mouvement $ref ne s’archive pas, le journal des mouvements est inaltérable (décision de la Direction). '
        'Geste : le corriger par un mouvement inverse (« Corriger », écran « Mouvements de stock »).';
  }
  if (operation == 'modifier' && avant != null) {
    final changes = [for (final k in stkChampsFigesMouvement) if (!_memeValeur(avant[k], apres[k])) k];
    if (changes.isEmpty) return null;
    return '$stkCodeMouvementInalterable : le mouvement $ref ne se modifie pas (${changes.join(', ')}), le journal des mouvements est inaltérable (décision de la Direction). '
        'Geste : le corriger par un mouvement inverse (« Corriger », écran « Mouvements de stock »).';
  }
  return null;
}

/// Ce qu'une correction écrit : le mouvement inverse, la marque posée sur le mouvement corrigé (une annotation), le correctif du produit.
typedef StkCorrection = ({StkFiche mouvement, StkFiche marque, ({Object? id, StkFiche patch, StkFiche avant})? produit});

const _sensInverse = {'entree': 'sortie', 'sortie': 'entree', 'perte': 'entree', 'casse': 'entree', 'peremption': 'entree'};

/// LA CORRECTION D'UN MOUVEMENT : le mouvement INVERSE (même article, même dépôt, même quantité, sens contraire), tracé (motif, mouvement corrigé, auteur), et le
/// correctif du stock du dépôt concerné. Le mouvement corrigé reste au journal, marqué « corrigé par … ». [avecStock] : le mouvement d'origine a fait bouger le
/// stock (vrai pour tout mouvement écrit par un écran de geste ; un mouvement saisi au registre ne le fait pas, écart E20 : sa correction non plus).
///
/// Refus nommés : `MOTIF_CORRECTION_ABSENT`, `MOUVEMENT_DEJA_CORRIGE`, `CORRECTION_NON_PERMISE` (un transfert s'annule par son bon, une régularisation par un nouvel
/// inventaire, une correction ne se corrige pas), `STOCK_INSUFFISANT` (RG-03 : l'inverse d'une entrée ne rend pas le stock négatif, l'article est nommé).
StkCorrection stkCorrigerMouvement({
  required StkFiche mouvement,
  required StkFiche? produit,
  required Iterable<StkFiche> mouvementsExistants,
  required Object? motif,
  required String instant,
  required String utilisateur,
  bool avecStock = true,
}) {
  final ref = _t(mouvement['reference']);
  if (_t(motif).isEmpty) {
    throw StkRefus('MOTIF_CORRECTION_ABSENT', 'La correction du mouvement $ref se motive : le journal dit pourquoi.', 'Écrire le motif de la correction.');
  }
  if (_vrai(mouvement['corrigePar'])) {
    throw StkRefus('MOUVEMENT_DEJA_CORRIGE', 'Le mouvement $ref est déjà corrigé par ${mouvement['corrigePar']}.', 'Rien à corriger une seconde fois.');
  }
  if (_vrai(mouvement['corrige'])) {
    throw StkRefus('CORRECTION_NON_PERMISE', 'Le mouvement $ref est lui-même une correction : il ne se corrige pas.', 'Saisir le mouvement juste, avec son justificatif.');
  }
  final type = _t(mouvement['type']);
  final inverse = _sensInverse[type];
  if (inverse == null) {
    throw StkRefus(
        'CORRECTION_NON_PERMISE',
        type == 'transfert'
            ? 'Le mouvement $ref appartient à un bon de transfert : il ne se corrige pas seul (les deux magasins resteraient faux).'
            : 'Le mouvement $ref est une régularisation d’inventaire : il ne se corrige pas par un mouvement isolé.',
        type == 'transfert' ? 'Annuler le bon de transfert, ou émettre un bon de retour.' : 'Lancer un nouvel inventaire de l’article.');
  }
  final q = _n(mouvement['quantite']);
  final depot = _t(mouvement['stockType']).isEmpty ? 'gros' : _t(mouvement['stockType']);
  final champ = depot == 'detail' ? 'stockDetail' : 'stockGros';
  ({Object? id, StkFiche patch, StkFiche avant})? correctif;
  if (avecStock && produit != null) {
    final dispo = _n(produit[champ]);
    final apres = inverse == 'sortie' ? dispo - q : dispo + q;
    if (apres < 0) {
      throw StkRefus('STOCK_INSUFFISANT',
          'Correction refusée — « ${produit['designation']} » : ${nombre(dispo)} en stock ${depot == 'detail' ? 'à la pharmacie' : 'au magasin'}, l’inverse de $ref en retirerait ${nombre(q)}.',
          'Corriger d’abord les sorties qui ont suivi, ou faire un inventaire de l’article.');
    }
    final autre = _n(produit[depot == 'detail' ? 'stockGros' : 'stockDetail']);
    correctif = (
      id: produit['id'],
      patch: <String, Object?>{champ: _entier(apres), 'stock': _entier(apres + autre)},
      avant: <String, Object?>{champ: produit[champ], 'stock': produit['stock']},
    );
  }
  final mv = <String, Object?>{
    'reference': numeroSuivant('stock.mouvements', date: instant, existants: mouvementsExistants),
    'date': _jour(instant),
    'horodatage': instant,
    'produitId': mouvement['produitId'],
    'produit': mouvement['produit'],
    'type': inverse,
    'typeLabel': inverse == 'entree' ? 'Entrée' : 'Sortie',
    'nature': 'correction',
    'quantite': mouvement['quantite'],
    'stockType': depot,
    if (_vrai(mouvement['lot'])) 'lot': mouvement['lot'],
    'justificatif': 'Correction de $ref — ${_t(motif)}',
    'corrige': ref,
    'motifCorrection': _t(motif),
    'utilisateur': utilisateur,
    if (!avecStock) 'sansEffetStock': true,
  };
  return (mouvement: mv, marque: <String, Object?>{'corrigePar': mv['reference'], 'corrigeLe': instant}, produit: correctif);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// L'écriture comptable d'un écart d'inventaire ou d'une perte (RG-10)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le libellé de l'automatisation documentée qui porte les comptes du stock (`cpaAutomatisations`) : lue, jamais réécrite ici.
const stkAutomatisationPerte = 'Perte ou casse de stock';

/// La mention portée partout où l'écriture du stock est montrée.
const stkEcritureAValider =
    'Comptes du référentiel SYSCOHADA de la Direction : perte, casse ou péremption en 6031 / 6032 (variation des stocks) contre le stock 31 / 32, ou en 658 au choix du comptable, jamais en 651100 ; inventaire en 603 (variation de stocks) ; l’inverse pour un excédent. À valider par le Comptable.';

/// Les comptes de l'écriture du stock : le journal (celui de l'automatisation documentée), le compte de CHARGE et le compte de STOCK. RÉFÉRENTIEL SYSCOHADA (Direction, 07/12/2026,
/// à valider par le comptable) : une PERTE (casse, péremption ; [origine] `perte_stock`) va au compte du paramètre `comptabilite.comptePerteStock` (603 ou 658 ; jamais une perte sur
/// créance) ; un écart d'INVENTAIRE ([origine] `ecart_inventaire`) va à la variation de stocks (`comptabilite.compteVariationStock`) ; le stock est `comptabilite.compteStock`.
/// [comptes] : ceux du référentiel (en vigueur si absent). `null` : l'automatisation n'existe pas (rien n'est inventé).
({String journal, String charge, String stock})? stkComptesStock({String origine = 'perte_stock', CpaComptesSyscohada? comptes}) {
  final c = comptes ?? CpaComptesSyscohada.enVigueur();
  for (final a in cpaAutomatisations) {
    if (a.$1 == stkAutomatisationPerte) return (journal: a.$3, charge: origine == 'perte_stock' ? c.perteStock : c.variationStock, stock: c.stock);
  }
  return null;
}

/// L'ÉCRITURE d'un impact comptable du stock ([stkImpactInventaire], [stkImpactPerte]) : une pièce ÉQUILIBRÉE (RG-10, contrôlée par le domaine comptable avant
/// d'écrire), en brouillon, au journal de l'automatisation, numérotée à la suite. Charge : débit du compte de charge, crédit du compte de stock ; produit : l'inverse.
/// [comptes] : le plan comptable de la clinique (fiches `comptes`, numéro dans `num`) : un compte absent du plan est REFUSÉ, jamais créé.
/// IDEMPOTENTE : une pièce du stock déjà écrite (même origine, même pièce, même sens) est refusée.
/// Refus nommés : `AUTOMATISATION_ABSENTE`, `COMPTE_ABSENT_DU_PLAN`, `ECRITURE_DEJA_PASSEE`, `ECRITURE_REFUSEE` (exercice clos…), `ECRITURE_DESEQUILIBREE`.
List<StkFiche> stkEcrituresImpact({
  required StkImpactComptable impact,
  required Iterable<StkFiche> comptes,
  required Iterable<StkFiche> ecritures,
  Iterable<StkFiche> exercices = const [],
  Object? pieceId,
  String? saisiPar,
}) {
  var c = stkComptesStock(origine: impact.origine);
  if (c == null) {
    throw const StkRefus('AUTOMATISATION_ABSENTE', 'L’automatisation « Perte ou casse de stock » n’est pas au référentiel comptable : aucun compte n’est inventé.',
        'Demander au Comptable de la documenter, puis recommencer.');
  }
  final plan = {for (final x in comptes) if (x['statut'] != 'archive') _t(x['num'] ?? x['numero'])};
  // 6031 contre 31, 6032 contre 32 (arbitrage du 07/12/2026) : une PERTE suit la famille du stock quand le plan porte le compte jumeau.
  if (impact.origine == 'perte_stock') c = (journal: c.journal, charge: cpaComptePerteStockPour(c.charge, c.stock, plan), stock: c.stock);
  for (final k in [c.charge, c.stock]) {
    if (plan.isNotEmpty && !plan.contains(k)) {
      throw StkRefus('COMPTE_ABSENT_DU_PLAN', 'Le compte $k de l’automatisation « $stkAutomatisationPerte » n’est pas au plan comptable de la clinique.', 'Ouvrir le compte au plan comptable, puis recommencer.');
    }
  }
  final origine = impact.origine == 'perte_stock' ? 'Perte de stock' : 'Écart d’inventaire';
  final deja = ecritures.any((e) => e['statut'] != 'archive' && _t(e['origine']) == origine && _t(e['pieceNumero']) == impact.piece && _t(e['sensStock']) == impact.sens);
  if (deja) {
    throw StkRefus('ECRITURE_DEJA_PASSEE', 'L’écriture de « ${impact.libelle} » est déjà passée : elle ne s’écrit pas deux fois.', 'La retrouver au journal ${c.journal} (pièce ${impact.piece}).');
  }
  final m = impact.montant;
  final charge = impact.sens == 'charge';
  final lignes = <StkFiche>[
    {'compte': charge ? c.charge : c.stock, 'debit': m, 'credit': 0},
    {'compte': charge ? c.stock : c.charge, 'debit': 0, 'credit': m},
  ];
  final List<StkFiche> posees;
  try {
    posees = cpaEcrituresDeSaisie(
        date: impact.date,
        journal: c.journal,
        libelle: impact.libelle,
        centreCout: '',
        piece: impact.piece,
        lignes: lignes,
        statut: 'brouillon',
        exercice: cpaAnnee(impact.date) ?? DateTime.parse(impact.date).year,
        toutes: ecritures,
        exercices: exercices);
  } on CpaRefus catch (e) {
    throw StkRefus('ECRITURE_REFUSEE', 'L’écriture de « ${impact.libelle} » est refusée par la comptabilité : $e', 'Corriger la date de la pièce ou faire rouvrir l’exercice par le Comptable.');
  }
  final r = cpaRefusEquilibreAuto(posees, origine: origine);
  if (r != null) throw StkRefus(r.code, r.motif, r.geste);
  return [
    for (final l in posees)
      {
        ...l,
        'origine': origine,
        'pieceId': pieceId,
        'pieceNumero': impact.piece,
        'sensStock': impact.sens,
        'aValider': stkEcritureAValider,
        if (saisiPar != null) 'saisiPar': saisiPar,
      }
  ];
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Zéro décalage : le PAMP de la réception validée est le prix de cession immédiat
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le prix de la VERSION de prix d'achat qu'une réception validée pose pour un article cédé au prix d'achat (RG-02) : son PAMP, en francs entiers (la pièce de caisse
/// n'accepte que des montants entiers). `null` : pas de PAMP (rien n'est posé, l'article garde son prix en vigueur).
int? stkPampVersion(StkFiche produit) {
  final c = produit['cump'];
  if (c is! num || c <= 0) return null;
  return arrondiJs(c.toDouble()).toInt();
}

/// Le motif de la version posée au PAMP.
String stkMotifVersionPamp(String reference) => 'PAMP de la réception validée n° $reference : prix de cession immédiat (décision de la Direction : prix d’achat, sans marge)';

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Dispensation : le registre des ordonnances servies et des bons M10
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les états d'une ordonnance au registre de la dispensation.
const stkEtatsDispensation = [('a_delivrer', 'À délivrer'), ('partiel', 'Partiel'), ('total', 'Délivré')];

String stkLibelleEtatDispensation(Object? code) {
  for (final x in stkEtatsDispensation) {
    if (x.$1 == code) return x.$2;
  }
  return '${code ?? ''}';
}

/// LE REGISTRE DE LA DISPENSATION : une ligne par ordonnance RÉGLÉE (pièce de caisse soldée ou partiellement réglée, normalisée MECeF ou non) portant des médicaments,
/// et une ligne par BON DU PERSONNEL M10 portant des produits (le bon a fait sortir le stock à son émission, sans facture DGI : il est « délivré »). Chaque ligne
/// porte `etat` (à délivrer, partiel, total), `source` (`ordonnance` ou `bon_m10`), la référence, le patient, la date, le nombre de lignes et la pièce de caisse.
List<StkFiche> stkRegistreDispensation({required Iterable<StkFiche> ordonnances, required Iterable<StkFiche> factures, Iterable<StkFiche> bonsM10 = const []}) {
  final parOrd = <Object?, StkFiche>{};
  for (final f in factures) {
    if (f['statut'] == 'archive' || f['ordonnanceId'] == null) continue;
    parOrd.putIfAbsent(f['ordonnanceId'], () => f);
  }
  final out = <StkFiche>[];
  for (final o in ordonnances) {
    if (o['statut'] == 'archive') continue;
    final fac = parOrd[o['id']];
    final regle = {...o, if (fac != null) 'statutPaiement': fac['statutPaiement'] ?? o['statutPaiement']};
    final etat = stkEtatService(regle);
    if (etat == null) continue;
    out.add({
      'id': o['id'],
      'source': 'ordonnance',
      'reference': o['numero'],
      'date': o['date'],
      'patient': o['patient'],
      'patientCode': o['patientCode'],
      'prescripteur': o['medecin'],
      'lignes': _lignes(o['medicaments']).length,
      'etat': etat,
      'piece': fac?['numero'],
      'mecef': _vrai(fac?['numeroMecef']) ? fac!['numeroMecef'] : null,
    });
  }
  for (final b in bonsM10) {
    if (b['statut'] == 'archive') continue;
    final prods = [for (final l in _lignes(b['lignes'])) if (l['nature'] == 'produit') l];
    if (prods.isEmpty) continue;
    out.add({
      'id': b['id'],
      'source': 'bon_m10',
      'reference': b['numero'],
      'date': b['date'],
      'patient': b['beneficiaire'],
      'patientCode': b['patientCode'],
      'prescripteur': b['emisPar'],
      'lignes': prods.length,
      'etat': 'total',
      'piece': 'Bon M10 (sans facture DGI)',
      'mecef': null,
    });
  }
  out.sort((a, b) => _t(b['date']).compareTo(_t(a['date'])));
  return out;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Client libre à la pharmacie externe
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les LIGNES DE LA PIÈCE d'un client libre (client de passage sans dossier) : chaque article au PRIX DE CESSION (PAMP, à défaut le prix d'achat : RG-02, aucune
/// marge). Le règlement (comptant intégral, ni crédit ni chèque ni virement : RL-CL-01 à 05) est tenu par la caisse, qui reçoit ces lignes.
/// Refus nommés : `VENTE_VIDE`, `PRODUIT_INCONNU`, `PRIX_A_VALORISER` (un article sans prix ne se vend pas, il n'est jamais facturé à zéro), `STOCK_INSUFFISANT`
/// (RG-03, l'article est nommé ; la vente ne part pas en caisse si la pharmacie ne peut pas servir).
List<StkFiche> stkLignesClientLibre(StkFiche vente, Iterable<StkFiche> produits) {
  final lg = [for (final l in _lignes(vente['lignes'])) if (_n(l['quantite']) > 0) l];
  if (lg.isEmpty) throw const StkRefus('VENTE_VIDE', 'La vente du client libre ne porte aucun article.', 'Ajouter une ligne : article et quantité.');
  final idx = {for (final p in produits) p['id']: p};
  final demande = <Object?, double>{};
  final out = <StkFiche>[];
  for (final l in lg) {
    final p = idx[l['produitId']];
    if (p == null) throw StkRefus('PRODUIT_INCONNU', 'L’article « ${l['produit'] ?? l['produitId']} » n’est pas au référentiel des produits.', 'Le choisir dans la liste.');
    // Prix de cession (08/12/2026) : PAMP pour un médicament (RG-02), prix validé de la fiche pour un autre article (Direction, 07/12/2026).
    final pu = stkPrixCession(p);
    if (pu == null) {
      throw StkRefus('PRIX_A_VALORISER', '« ${p['designation']} » n’a pas de prix d’achat : il ne se vend pas (jamais à zéro).', 'Faire fixer son prix d’achat (Référentiel produits), puis recommencer.');
    }
    demande[p['id']] = (demande[p['id']] ?? 0) + _n(l['quantite']);
    if (_n(p['stockDetail']) < demande[p['id']]!) {
      throw StkRefus('STOCK_INSUFFISANT', 'Vente refusée — « ${p['designation']} » : ${nombre(p['stockDetail'] ?? 0)} à la pharmacie pour ${nombre(demande[p['id']]!)} demandé(s).',
          'Transférer l’article du magasin vers la pharmacie, ou réduire la quantité.');
    }
    final q = _n(l['quantite']);
    out.add({
      'nature': 'medicament',
      'produitId': p['id'],
      'designation': p['designation'],
      'quantite': _entier(q),
      'prixUnitaire': pu,
      'montant': _entier(q * pu.toDouble()),
      if (_vrai(l['posologie'])) 'posologie': l['posologie'],
    });
  }
  return out;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Suivi des ventes : les lignes filtrées
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les lignes de MÉDICAMENT des pièces de caisse, à plat, avec ce que le suivi des ventes filtre : le circuit du client (`_circuit`, posé par l'appelant avec
/// [stkCircuitClient]), la compagnie, le produit, le dispensateur, la date. [du] / [au] : bornes de date (AAAA-MM-JJ, incluses), vides : ouvertes. Les pièces
/// archivées et les pro-forma n'entrent pas.
List<StkFiche> stkFiltrerLignesVentes(Iterable<StkFiche> lignes,
    {String circuit = '', String compagnie = '', String produit = '', String dispensateur = '', String du = '', String au = ''}) {
  return [
    for (final l in lignes)
      if ((circuit.isEmpty || _t(l['_circuit']) == circuit) &&
          (compagnie.isEmpty || normaliser(l['_compagnie']) == normaliser(compagnie)) &&
          (produit.isEmpty || _t(l['produitId']) == produit) &&
          (dispensateur.isEmpty || normaliser(l['_dispensateur']) == normaliser(dispensateur)) &&
          (du.isEmpty || _jour(l['_date']).compareTo(du) >= 0) &&
          (au.isEmpty || _jour(l['_date']).compareTo(au) <= 0))
        l
  ];
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Annulation d'une dotation du personnel M10 (symétrique de `stkSortieDotationPersonnel`)
// ---------------------------------------------------------------------------------------------------------------------------------------------

const stkLibelleAnnulationDotationPersonnel = 'Annulation dotation personnel M10';

/// L'ANNULATION D'UNE DOTATION DU PERSONNEL (bon M10 annulé) : chaque sortie de la dotation REVIENT, par un MOUVEMENT INVERSE horodaté « Annulation dotation
/// personnel M10 », au stock de détail et à SON LOT D'ORIGINE (lu sur la sortie : article + numéro de lot). Le mouvement initial n'est JAMAIS modifié (journal
/// inaltérable) : il reçoit seulement l'annotation `annulePar` / `annuleLe` ([marques]). [sorties] : les mouvements que `stkSortieDotationPersonnel` a écrits pour
/// le bon (lus au journal par leur référence). Une sortie sans lot revient au stock seul.
/// Refus nommés : `MOTIF_ANNULATION_ABSENT`, `DOTATION_VIDE` (aucune sortie de dotation), `DOTATION_DEJA_ANNULEE`, `LOT_ORIGINE_INCONNU` (la sortie porte un lot
/// que le registre des lots ne connaît plus), `PRODUIT_INCONNU`.
/// SIGNATURE STABLE.
({
  List<StkFiche> mouvements,
  List<({Object? id, StkFiche patch, StkFiche avant})> produits,
  List<({Object? id, StkFiche patch, StkFiche avant})> lots,
  List<({Object? id, StkFiche patch})> marques,
  num? valeur
}) stkAnnulerDotationPersonnel({
  required Iterable<StkFiche> sorties,
  required Iterable<StkFiche> produits,
  required Iterable<StkFiche> lots,
  required Iterable<StkFiche> mouvementsExistants,
  required Object? motif,
  required String instant,
  required String utilisateur,
}) {
  if (_t(motif).isEmpty) {
    throw const StkRefus('MOTIF_ANNULATION_ABSENT', 'L’annulation d’une dotation du personnel se motive.', 'Écrire le motif de l’annulation du bon.');
  }
  final s = [for (final m in sorties) if (m['statut'] != 'archive' && _t(m['type']) == 'sortie' && _t(m['circuit']) == 'dotation_personnel') m];
  if (s.isEmpty) {
    throw const StkRefus('DOTATION_VIDE', 'Aucune sortie de dotation du personnel à annuler pour ce bon.', 'Vérifier les mouvements du bon au registre des mouvements.');
  }
  for (final m in s) {
    if (_vrai(m['annulePar'])) {
      throw StkRefus('DOTATION_DEJA_ANNULEE', 'La sortie ${m['reference']} est déjà annulée par ${m['annulePar']} : elle ne revient pas deux fois au stock.', 'Rien à annuler.');
    }
  }
  final liste = produits.toList(), tousLots = lots.toList();
  final parProduit = <Object?, double>{}, parLot = <Object?, double>{};
  for (final m in s) {
    final p = liste.where((x) => x['id'] == m['produitId']).firstOrNull;
    if (p == null) throw StkRefus('PRODUIT_INCONNU', 'L’article « ${m['produit'] ?? m['produitId']} » n’est plus au référentiel des produits.', 'Le restaurer, puis recommencer.');
    parProduit[p['id']] = (parProduit[p['id']] ?? 0) + _n(m['quantite']);
    if (_vrai(m['lot'])) {
      final l = tousLots.where((x) => x['produitId'] == m['produitId'] && _t(x['numeroLot']) == _t(m['lot'])).firstOrNull;
      if (l == null) {
        throw StkRefus('LOT_ORIGINE_INCONNU', 'Le lot ${m['lot']} de « ${m['produit']} » (sortie ${m['reference']}) n’est plus au registre des lots.', 'Restaurer le lot, ou faire un inventaire de l’article.');
      }
      parLot[l['id']] = (parLot[l['id']] ?? 0) + _n(m['quantite']);
    }
  }
  final refs = [...mouvementsExistants];
  final mvts = <StkFiche>[];
  final marques = <({Object? id, StkFiche patch})>[];
  num? total = 0;
  for (final m in s) {
    final v = m['valeur'];
    total = total == null || v is! num ? null : total + v;
    final mv = <String, Object?>{
      'reference': numeroSuivant('stock.mouvements', date: instant, existants: refs),
      'date': _jour(instant),
      'horodatage': instant,
      'produitId': m['produitId'],
      'produit': m['produit'],
      'type': 'entree',
      'typeLabel': stkLibelleAnnulationDotationPersonnel,
      'sens': 'entree',
      'nature': 'annulation_dotation',
      'circuit': 'annulation_dotation_personnel',
      'destination': m['destination'],
      'quantite': m['quantite'],
      'stockType': 'detail',
      'justificatif': 'Annulation de ${m['reference']} (${_t(m['justificatif'])}) — ${_t(motif)}',
      'annule': m['reference'],
      if (_vrai(m['lot'])) 'lot': m['lot'],
      if (_vrai(m['peremption'])) 'peremption': m['peremption'],
      'valorisation': m['valorisation'],
      'prixUnitaire': m['prixUnitaire'],
      'valeur': m['valeur'],
      'utilisateur': utilisateur,
    };
    refs.add(mv);
    mvts.add(mv);
    marques.add((id: m['id'], patch: <String, Object?>{'annulePar': mv['reference'], 'annuleLe': instant}));
  }
  return (
    mouvements: mvts,
    produits: [
      for (final e in parProduit.entries)
        () {
          final p = liste.firstWhere((x) => x['id'] == e.key);
          final d = _n(p['stockDetail']) + e.value;
          return (id: p['id'], patch: <String, Object?>{'stockDetail': _entier(d), 'stock': _entier(_n(p['stockGros']) + d)}, avant: <String, Object?>{'stockDetail': p['stockDetail'], 'stock': p['stock']});
        }()
    ],
    lots: [
      for (final e in parLot.entries)
        () {
          final l = tousLots.firstWhere((x) => x['id'] == e.key);
          return (id: l['id'], patch: <String, Object?>{'quantiteRestante': _entier(_n(l['quantiteRestante']) + e.value)}, avant: <String, Object?>{'quantiteRestante': l['quantiteRestante']});
        }()
    ],
    marques: marques,
    valeur: total,
  );
}
