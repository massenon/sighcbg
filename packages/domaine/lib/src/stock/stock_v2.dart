/// PHARMACIE & STOCKS, spécification de la Direction du 06/12/2026 (dix-huit écrans) : les règles AJOUTÉES aux écrans de M6, en un exemplaire pour le poste, le mobile
/// et la mère. Rien ici ne remplace une règle existante : la délivrance sur ordonnance réglée (`delivrance_lignes.dart`), le transfert direct, l'inventaire et la perte
/// (`mouvements_stock.dart`) restent ce qu'ils étaient.
///
/// Ce que ce fichier porte : la DOTATION INTERNE (service, séjour, prescripteur ; sortie FEFO ; imputation au séjour par la dispensation qu'elle écrit), la VENTE AU
/// COMPTOIR (brouillon, envoi à la caisse, étiquette de posologie, droits d'assurance LUS à la cascade du contrat), les indicateurs du tableau de bord (échéances,
/// consommation, répartition des sorties), les filtres du référentiel produits et les seuils minimum / maximum, le TRANSFERT À DOUBLE VALIDATION (expédition par le
/// magasin, réception par la pharmacie), le déconditionnement, les propositions de commande et de transfert, la nature d'un mouvement, la quarantaine d'un lot, la
/// feuille de comptage SANS stock théorique, les motifs de perte et le procès-verbal de destruction, l'impact comptable d'un écart d'inventaire et d'une perte (exposé
/// à la comptabilité, sans numéro de compte : le plan comptable n'est pas l'affaire du stock), le bon de retour, le point du stock à une date et le contrôle d'un import.
///
/// RG-02 (décision de la Direction, qui fait foi) : un médicament se cède AU PRIX D'ACHAT, SANS MARGE. La spécification du 06/12/2026 parle de « prix de vente public »,
/// de « marge » et de « valeur de vente potentielle » : ce fichier n'en calcule AUCUNE. La valeur de vente d'un article EST son prix d'achat ([stkValeurVente]) ; l'écart
/// est à trancher par la Direction, il n'est pas tranché ici.
///
/// RG-03 : aucune sortie ne rend un stock négatif, et le refus NOMME l'article. RG-14 : rien ne se supprime (un bon s'annule, un lot se bloque, une fiche s'archive).
/// Un refus se nomme : [StkRefus] porte un `code`, un `motif` lisible et le `geste` de correction.
///
/// Les vecteurs (`test/vecteurs/stock_v2.json`) sont écrits À LA MAIN depuis la spécification : la maquette (`prototype_html/`) n'est pas dans ce dépôt et ne porte
/// pas ces écrans. Ils fixent les chiffres ; ils ne prouvent pas une parité.
library;

import '../caisse/prise_en_charge.dart' show carteValide, couvertureALaDate, grilleAppliqueeDe, regleCascade, souscripteurDe, tiersPayantArreteLe;
import '../droits/gestes_reserves.dart' show gesteValiderRefDirection;
import '../format/format_fr.dart';
import '../notifications/notifications_sans_nom.dart' show notifCompte;
import '../format/js.dart';
import '../format/recherche.dart' show normaliser;
import '../numerotation/numerotation.dart';
import 'stock.dart' show joursAvantPeremption, seuilFixe;
import 'stock_v4.dart' show stkPrixCession;

typedef StkFiche = Map<String, Object?>;

/// Un refus NOMMÉ : son code (ce que l'essai et le journal lisent), son motif (ce que l'agent lit), le geste qui le lève.
class StkRefus implements Exception {
  const StkRefus(this.code, this.motif, this.geste);
  final String code, motif, geste;
  @override
  String toString() => '$code : $motif';
}

double _n(Object? v) => nombreOuZero(v);
bool _vrai(Object? v) => v != null && v != '' && v != false && v != 0;
String _t(Object? v) => v == null ? '' : '$v'.trim();
Object _entier(double d) => d == d.truncateToDouble() ? d.toInt() : d;
List<StkFiche> _lignes(Object? v) => [
      if (v is List)
        for (final l in v)
          if (l is Map) l.cast<String, Object?>()
    ];
String _jour(Object? v) {
  final s = _t(v);
  return s.length >= 10 ? s.substring(0, 10) : s;
}

StkFiche? _parId(Iterable<StkFiche> fiches, Object? id) {
  for (final f in fiches) {
    if (f['id'] == id) return f;
  }
  return null;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// RG-02 — la valeur de vente EST le prix d'achat
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// LE PRIX DE CESSION d'un article : son PAMP (le coût moyen pondéré `cump`, recalculé à CHAQUE réception validée), à défaut son prix d'achat ; `null` quand
/// l'article est « à valoriser » : jamais zéro. ZÉRO DÉCALAGE (Direction, 06/12/2026) : le PAMP de la dernière réception validée est le prix de cession IMMÉDIAT, sans
/// attendre l'acceptation d'une proposition de prix. Un produit reçu à 1 200 se cède à 1 200.
num? stkPrixAchat(StkFiche? produit) {
  if (produit == null) return null;
  for (final k in const ['cump', 'prixAchat']) {
    final v = produit[k];
    if (v is num && v > 0) return v;
  }
  return null;
}

/// LA VALEUR DE VENTE d'une quantité : son prix d'achat, sans marge (RG-02). `null` quand l'article n'a pas de prix d'achat.
num? stkValeurVente(StkFiche? produit, Object? quantite) {
  final pu = stkPrixAchat(produit);
  return pu == null ? null : _entier(_n(quantite) * pu) as num;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Lots : échéances, quarantaine, ordre de sortie
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les trois horizons d'échéance du tableau de bord, tirés des DEUX délais de la clinique (échéance urgente et préavis de péremption, paramètres versionnés) : le
/// délai urgent, le préavis, et leur milieu. Avec les valeurs semées (30 et 90 jours) : 30, 60 et 90 jours. Aucun horizon n'est écrit ici.
List<int> stkHorizonsEcheance({required int urgent, required int preavis}) {
  final bas = urgent < preavis ? urgent : preavis, haut = urgent < preavis ? preavis : urgent;
  return {bas, ((bas + haut) / 2).round(), haut}.toList()..sort();
}

/// La tranche d'échéance d'un lot : `perime` (échéance dépassée), `proche` (sous le délai urgent), `a_surveiller` (jusqu'au préavis), `lointain` (au-delà),
/// `sans_date` (date de péremption illisible : dit, jamais rangé « valide »).
String stkTrancheEcheance(int? jours, {required int urgent, required int preavis}) {
  if (jours == null) return 'sans_date';
  if (jours < 0) return 'perime';
  if (jours < urgent) return 'proche';
  if (jours <= preavis) return 'a_surveiller';
  return 'lointain';
}

/// Le libellé d'une tranche, écrit avec les délais EN VIGUEUR (« < 30 j », « 30 à 90 j », « > 90 j »).
String stkLibelleTranche(String tranche, {required int urgent, required int preavis}) => switch (tranche) {
      'perime' => 'Périmés',
      'proche' => '< $urgent j',
      'a_surveiller' => '$urgent à $preavis j',
      'lointain' => '> $preavis j',
      _ => 'Sans date de péremption',
    };

const stkTranchesEcheance = ['perime', 'proche', 'a_surveiller', 'lointain', 'sans_date'];

bool _lotEnStock(StkFiche l) => l['statut'] != 'archive' && _n(l['quantiteRestante']) > 0;

/// Le nombre de lots EN STOCK par tranche d'échéance, à la date [auj].
Map<String, int> stkCompterEcheances(Iterable<StkFiche> lots, DateTime auj, {required int urgent, required int preavis}) {
  final out = {for (final t in stkTranchesEcheance) t: 0};
  for (final l in lots) {
    if (!_lotEnStock(l)) continue;
    final t = stkTrancheEcheance(joursAvantPeremption(auj, l['datePeremption']), urgent: urgent, preavis: preavis);
    out[t] = out[t]! + 1;
  }
  return out;
}

/// Les lots EN STOCK, non périmés, qui périment dans [horizon] jours au plus.
List<StkFiche> stkLotsPerimantSous(Iterable<StkFiche> lots, DateTime auj, int horizon) => [
      for (final l in lots)
        if (_lotEnStock(l))
          if (joursAvantPeremption(auj, l['datePeremption']) case final j? when j >= 0 && j <= horizon) l
    ];

/// Un lot BLOQUÉ (quarantaine) ne sort plus : ni vente, ni dotation, ni transfert.
bool stkLotBloque(StkFiche lot) => lot['bloque'] == true;

/// BLOQUER un lot : le motif est obligatoire (rappel de lot, doute sur la conservation, contrôle en attente). Rend le correctif de la fiche du lot.
StkFiche stkBloquerLot(StkFiche lot, {required Object? motif, required String par, required String le}) {
  if (stkLotBloque(lot)) {
    throw StkRefus('LOT_DEJA_BLOQUE', 'Le lot ${lot['numeroLot']} est déjà en quarantaine.', 'Le lever d’abord, ou le passer en pertes.');
  }
  if (_t(motif).isEmpty) {
    throw StkRefus('MOTIF_QUARANTAINE_ABSENT', 'Un lot ne se bloque pas sans motif (lot ${lot['numeroLot']}).', 'Écrire le motif : rappel de lot, conservation douteuse, contrôle en attente.');
  }
  return {'bloque': true, 'motifBlocage': _t(motif), 'bloquePar': par, 'bloqueLe': le};
}

/// LEVER la quarantaine : le motif de la levée est obligatoire, le blocage reste lisible (qui, quand, pourquoi).
StkFiche stkDebloquerLot(StkFiche lot, {required Object? motif, required String par, required String le}) {
  if (!stkLotBloque(lot)) {
    throw StkRefus('LOT_NON_BLOQUE', 'Le lot ${lot['numeroLot']} n’est pas en quarantaine.', 'Rien à lever.');
  }
  if (_t(motif).isEmpty) {
    throw StkRefus('MOTIF_LEVEE_ABSENT', 'Une quarantaine ne se lève pas sans motif (lot ${lot['numeroLot']}).', 'Écrire ce qui autorise la remise en circulation.');
  }
  return {'bloque': false, 'motifLevee': _t(motif), 'debloquePar': par, 'debloqueLe': le};
}

/// Les lots d'un produit qui PEUVENT sortir, dans l'ordre FEFO (RG-05) : en stock, non périmés au [jour], non bloqués ; à date égale, l'ordre de la collection.
List<StkFiche> stkLotsSortables(Object? produitId, Iterable<StkFiche> lots, String jour) {
  final c = [
    for (final (i, l) in lots.indexed)
      if (l['produitId'] == produitId &&
          _lotEnStock(l) &&
          l['statut'] != 'perime' &&
          !stkLotBloque(l) &&
          // Un lot reçu en DON (Dotations, 08/12/2026) ne sort que gratuitement, à un bénéficiaire (« Dons & gratuités ») : jamais par la FEFO ordinaire.
          l['origineStock'] != 'don' &&
          !(_vrai(l['datePeremption']) && _jour(l['datePeremption']).compareTo(_jour(jour)) < 0))
        (i, l)
  ]..sort((a, b) {
      final d = '${a.$2['datePeremption'] ?? '9999'}'.compareTo('${b.$2['datePeremption'] ?? '9999'}');
      return d != 0 ? d : a.$1.compareTo(b.$1);
    });
  return [for (final x in c) x.$2];
}

/// UNE part d'une sortie : le lot qui la sert (`null` : la quantité n'est rattachée à aucun lot suivi) et la quantité prise.
typedef StkPartLot = ({StkFiche? lot, num quantite});

/// LA SORTIE FEFO d'une quantité : les lots sont vidés du premier à périmer au dernier. Ce que les lots suivis ne couvrent pas sort SANS lot (un article repris sans lot
/// reste délivrable : c'est le stock de la fiche qui fait foi, RG-03 se contrôle sur lui) ; un lot périmé ou bloqué n'est jamais pris.
List<StkPartLot> stkAllouerFefo(Object? produitId, num quantite, Iterable<StkFiche> lots, String jour) {
  final parts = <StkPartLot>[];
  var reste = quantite.toDouble();
  for (final l in stkLotsSortables(produitId, lots, jour)) {
    if (reste <= 0) break;
    final pris = _n(l['quantiteRestante']) < reste ? _n(l['quantiteRestante']) : reste;
    parts.add((lot: l, quantite: _entier(pris) as num));
    reste -= pris;
  }
  if (reste > 0) parts.add((lot: null, quantite: _entier(reste) as num));
  return parts;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Pharmacie interne — la dotation d'un service ou d'un patient hospitalisé
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les trois états d'une dotation (plus l'annulation, RG-14 : une demande ne se supprime pas).
const stkStatutsDotation = [('en_attente', 'En attente'), ('servi', 'Servi'), ('impute', 'Imputé au séjour'), ('facture', 'Facturé'), ('annule', 'Annulé')];

String stkLibelleStatutDotation(Object? code) {
  for (final s in stkStatutsDotation) {
    if (s.$1 == code) return s.$2;
  }
  return '${code ?? ''}';
}

/// L'état d'une dotation, LU (jamais recopié) : « en attente » tant qu'elle n'est pas servie ; servie, elle est « imputée au séjour » quand elle porte un séjour
/// (la facture du séjour la reprendra), « servie » quand c'est une dotation de service ; « facturée » quand sa dispensation porte la pièce qui l'a reprise (`factureId`).
String stkStatutDotation(StkFiche dotation, Iterable<StkFiche> dispensations) {
  if (dotation['statutDotation'] == 'annule') return 'annule';
  if (!_vrai(dotation['dispensationId'])) return 'en_attente';
  final d = _parId(dispensations, dotation['dispensationId']);
  if (d != null && _vrai(d['factureId'])) return 'facture';
  return _vrai(dotation['admissionId']) ? 'impute' : 'servi';
}

/// Le contrôle d'une DEMANDE de dotation à l'enregistrement : un service demandeur, au moins une ligne, des quantités strictement positives, des articles connus.
/// Le séjour est facultatif (une dotation de service ne s'impute à aucun dossier) ; présent, il doit être EN COURS.
void stkControlerDotation(StkFiche v, {required Iterable<StkFiche> produits, Iterable<StkFiche> admissions = const []}) {
  if (_t(v['service']).isEmpty) {
    throw const StkRefus('SERVICE_DEMANDEUR_ABSENT', 'Une dotation se demande au nom d’un service.', 'Choisir le service demandeur.');
  }
  final lg = _lignes(v['lignes']);
  if (lg.isEmpty) {
    throw const StkRefus('DOTATION_VIDE', 'Une dotation porte au moins un article.', 'Ajouter une ligne : article et quantité.');
  }
  for (final l in lg) {
    final p = _parId(produits, l['produitId']);
    if (p == null) {
      throw StkRefus('PRODUIT_INCONNU', 'L’article « ${l['produit'] ?? l['produitId']} » n’est pas au référentiel des produits.', 'Le choisir dans la liste, ou le créer au référentiel.');
    }
    if (_n(l['quantite']) <= 0) {
      throw StkRefus('QUANTITE_INVALIDE', '« ${p['designation']} » : la quantité demandée doit être strictement positive.', 'Corriger la quantité.');
    }
  }
  if (_vrai(v['admissionId'])) {
    final a = _parId(admissions, v['admissionId']);
    if (a == null || a['statut'] != 'en_cours') {
      throw StkRefus('SEJOUR_CLOS', 'Le séjour ${a?['reference'] ?? v['admissionId']} n’est pas en cours : rien ne s’impute à un dossier sorti.', 'Choisir un séjour en cours, ou demander la dotation au nom du service.');
    }
  }
}

/// Ce que SERVIR une dotation écrit.
class StkDotationServie {
  const StkDotationServie({required this.reference, required this.dispensation, required this.mouvements, required this.produits, required this.lots, required this.dotationPatch});

  /// Le numéro du bon de livraison interne (la série des dispensations : le bon EST la dispensation).
  final String reference;

  /// La dispensation écrite : elle porte le séjour (`admissionId`), c'est par elle que la facture du séjour reprend les articles (imputation au dossier).
  final StkFiche dispensation;
  final List<StkFiche> mouvements;
  final List<({Object? id, StkFiche patch, StkFiche avant})> produits;
  final List<({Object? id, StkFiche patch, StkFiche avant})> lots;
  final StkFiche dotationPatch;
}

/// SERVIR une dotation : chaque ligne sort du stock de DÉTAIL (la pharmacie), lot par lot dans l'ordre FEFO ; un mouvement par lot servi, justifié par le bon de
/// livraison interne ; la dispensation écrite impute les articles au séjour. RG-03 : si le stock de détail ne couvre pas UNE ligne, RIEN ne sort et le refus nomme
/// l'article (les lignes d'un même article se cumulent).
StkDotationServie stkServirDotation({
  required StkFiche dotation,
  required Iterable<StkFiche> produits,
  required Iterable<StkFiche> lots,
  required Iterable<StkFiche> mouvementsExistants,
  required Iterable<StkFiche> dispensationsExistantes,
  required String instant,
  required String utilisateur,
}) {
  if (dotation['statutDotation'] == 'annule') {
    throw const StkRefus('DOTATION_ANNULEE', 'Cette dotation est annulée : elle ne se sert plus.', 'Enregistrer une nouvelle demande.');
  }
  if (_vrai(dotation['dispensationId'])) {
    throw StkRefus('DOTATION_DEJA_SERVIE', 'Cette dotation est déjà servie (bon ${dotation['bonLivraison'] ?? ''}) : elle ne sort pas une seconde fois du stock.', 'Enregistrer une nouvelle demande pour un complément.');
  }
  final lg = _lignes(dotation['lignes']);
  if (lg.isEmpty) {
    throw const StkRefus('DOTATION_VIDE', 'Une dotation porte au moins un article.', 'Ajouter une ligne : article et quantité.');
  }
  final liste = produits.toList();
  final demande = <Object?, double>{};
  for (final l in lg) {
    final p = _parId(liste, l['produitId']);
    if (p == null) {
      throw StkRefus('PRODUIT_INCONNU', 'L’article « ${l['produit'] ?? l['produitId']} » n’est pas au référentiel des produits.', 'Le choisir dans la liste, ou le créer au référentiel.');
    }
    if (_n(l['quantite']) <= 0) {
      throw StkRefus('QUANTITE_INVALIDE', '« ${p['designation']} » : la quantité demandée doit être strictement positive.', 'Corriger la quantité.');
    }
    demande[p['id']] = (demande[p['id']] ?? 0) + _n(l['quantite']);
  }
  for (final e in demande.entries) {
    final p = _parId(liste, e.key)!;
    final dispo = _n(p['stockDetail']);
    if (dispo < e.value) {
      throw StkRefus('STOCK_INSUFFISANT', 'Dotation refusée — stock de la pharmacie insuffisant sur « ${p['designation']} » : ${nombre(dispo)} ${p['unite'] ?? ''} en rayon pour ${nombre(e.value)} demandé(s).'.replaceAll('  ', ' '),
          'Transférer l’article du magasin vers la pharmacie, ou réduire la quantité.');
    }
  }
  final jour = _jour(instant);
  final reference = numeroSuivant('stock.dispensations', date: instant, existants: dispensationsExistantes);
  final refs = [...mouvementsExistants];
  final mvts = <StkFiche>[];
  final lignesBon = <StkFiche>[];
  // Les lots sont décomptés AU FIL des lignes : deux lignes du même article ne vident pas deux fois le même lot.
  final restes = {for (final l in lots) l['id']: _n(l['quantiteRestante'])};
  for (final l in lg) {
    final p = _parId(liste, l['produitId'])!;
    final vivants = [
      for (final x in lots)
        if (x['produitId'] == p['id']) {...x, 'quantiteRestante': restes[x['id']]}
    ];
    for (final part in stkAllouerFefo(p['id'], _n(l['quantite']), vivants, jour)) {
      final lot = part.lot;
      if (lot != null) restes[lot['id']] = restes[lot['id']]! - part.quantite;
      final mv = <String, Object?>{
        'reference': numeroSuivant('stock.mouvements', date: instant, existants: refs),
        'date': jour,
        'produitId': p['id'],
        'produit': p['designation'],
        'type': 'sortie',
        'typeLabel': 'Sortie',
        'sens': 'sortie',
        'nature': 'dotation_interne',
        'circuit': 'dotation_interne',
        'destination': _t(dotation['service']),
        'quantite': part.quantite,
        'stockType': 'detail',
        'justificatif': 'Bon de livraison interne $reference',
        if (_vrai(dotation['admissionId'])) 'admissionId': dotation['admissionId'],
        if (lot != null) 'lot': lot['numeroLot'],
        if (lot != null) 'peremption': lot['datePeremption'],
        'valeur': stkValeurVente(p, part.quantite),
        'utilisateur': utilisateur,
      };
      refs.add(mv);
      mvts.add(mv);
      lignesBon.add({
        'produitId': p['id'],
        'code': p['code'],
        'produit': p['designation'],
        'unite': p['unite'],
        'quantite': part.quantite,
        if (_vrai(l['posologie'])) 'posologie': l['posologie'],
        if (lot != null) 'lot': lot['numeroLot'],
        if (lot != null) 'peremption': lot['datePeremption'],
        'prixUnitaire': stkPrixAchat(p),
        'montant': stkValeurVente(p, part.quantite),
      });
    }
  }
  final aValoriser = lignesBon.any((l) => l['montant'] == null);
  final dispensation = <String, Object?>{
    'reference': reference,
    'numero': reference,
    'date': instant,
    'nature': 'dotation_interne',
    'dotationId': dotation['id'],
    'service': dotation['service'],
    'prescripteur': dotation['prescripteur'],
    'patientId': dotation['patientId'],
    'patient': dotation['patient'],
    'patientCode': dotation['patientCode'],
    if (_vrai(dotation['admissionId'])) 'admissionId': dotation['admissionId'],
    if (_vrai(dotation['admissionReference'])) 'admissionReference': dotation['admissionReference'],
    'lignes': lignesBon,
    // RG-02 : valorisée au prix d'achat. Une ligne sans prix d'achat laisse le total « à valoriser », jamais zéro.
    'montant': aValoriser ? null : lignesBon.fold<num>(0, (a, l) => a + (l['montant'] as num)),
    if (aValoriser) 'prixAValoriser': true,
    'dispensateur': utilisateur,
  };
  return StkDotationServie(
    reference: reference,
    dispensation: dispensation,
    mouvements: mvts,
    produits: [
      for (final e in demande.entries)
        () {
          final p = _parId(liste, e.key)!;
          final d = _n(p['stockDetail']) - e.value;
          return (
            id: p['id'],
            patch: <String, Object?>{'stockDetail': _entier(d), 'stock': _entier(_n(p['stockGros']) + d)},
            avant: <String, Object?>{'stockDetail': p['stockDetail'], 'stock': p['stock']},
          );
        }()
    ],
    lots: [
      for (final l in lots)
        if (restes[l['id']] != _n(l['quantiteRestante']))
          (id: l['id'], patch: <String, Object?>{'quantiteRestante': _entier(restes[l['id']]!)}, avant: <String, Object?>{'quantiteRestante': l['quantiteRestante']})
    ],
    dotationPatch: {'statutDotation': 'servi', 'bonLivraison': reference, 'serviLe': instant, 'serviPar': utilisateur},
  );
}

/// Les dotations que le filtre laisse passer. Un axe vide ne filtre pas ; `produit` cherche dans la désignation ET la DCI des lignes (sans casse ni accents).
List<StkFiche> stkFiltrerDotations(Iterable<StkFiche> dotations, Iterable<StkFiche> dispensations,
    {String service = '', String admissionId = '', String prescripteur = '', String produit = '', String statut = ''}) {
  final q = normaliser(produit);
  final disp = dispensations.toList();
  return [
    for (final d in dotations)
      if ((service.isEmpty || _t(d['service']) == service) &&
          (admissionId.isEmpty || _t(d['admissionId']) == admissionId) &&
          (prescripteur.isEmpty || _t(d['prescripteur']) == prescripteur) &&
          (statut.isEmpty || stkStatutDotation(d, disp) == statut) &&
          (q.isEmpty || _lignes(d['lignes']).any((l) => normaliser('${l['produit'] ?? ''} ${l['dci'] ?? ''}').contains(q))))
        d
  ];
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Pharmacie externe — la vente au comptoir
// ---------------------------------------------------------------------------------------------------------------------------------------------

const stkStatutsComptoir = [('brouillon', 'Brouillon'), ('envoye_caisse', 'Envoyé en caisse'), ('paye_delivre', 'Payé et délivré'), ('annule', 'Annulé')];

String stkLibelleStatutComptoir(Object? code) {
  for (final s in stkStatutsComptoir) {
    if (s.$1 == code) return s.$2;
  }
  return '${code ?? ''}';
}

/// L'état d'une vente au comptoir, LU sur l'ordonnance qu'elle a engendrée : « brouillon » tant que rien n'est parti à la caisse ; « envoyé en caisse » dès que la
/// pièce existe ; « payé et délivré » quand l'ordonnance est soldée ET servie en entier (une délivrance partielle laisse la vente « envoyée en caisse »).
String stkStatutVenteComptoir(StkFiche vente, StkFiche? ordonnance) {
  if (vente['statutVente'] == 'annule') return 'annule';
  if (!_vrai(vente['ordonnanceId']) || ordonnance == null) return 'brouillon';
  return ordonnance['statutPaiement'] == 'soldee' && ordonnance['statutDispensation'] == 'servie' ? 'paye_delivre' : 'envoye_caisse';
}

/// Le contrôle d'une vente AVANT l'envoi à la caisse : un patient connu (la pièce de caisse naît sur un dossier), au moins une ligne, des quantités positives, des
/// articles connus. Un client de passage SANS dossier ne passe pas par ici : il se facture à « Facturation » (client libre).
void stkControlerVenteComptoir(StkFiche v, {required Iterable<StkFiche> produits}) {
  if (_t(v['patientCode']).isEmpty) {
    throw const StkRefus('PATIENT_ABSENT', 'Une vente envoyée à la caisse porte un patient connu.', 'Choisir le patient ; un client de passage sans dossier se facture à « Facturation » (client libre).');
  }
  final lg = _lignes(v['lignes']);
  if (lg.isEmpty) {
    throw const StkRefus('VENTE_VIDE', 'Une vente porte au moins un article.', 'Ajouter une ligne : article, quantité, posologie.');
  }
  for (final l in lg) {
    final p = _parId(produits, l['produitId']);
    if (p == null) {
      throw StkRefus('PRODUIT_INCONNU', 'L’article « ${l['produit'] ?? l['produitId']} » n’est pas au référentiel des produits.', 'Le choisir dans la liste, ou le créer au référentiel.');
    }
    if (_n(l['quantite']) <= 0) {
      throw StkRefus('QUANTITE_INVALIDE', '« ${p['designation']} » : la quantité vendue doit être strictement positive.', 'Corriger la quantité.');
    }
  }
}

/// Le total d'une vente au PRIX DE CESSION ([stkPrixCession] : PAMP pour un médicament, RG-02 ; prix validé de la fiche pour les autres articles, Direction
/// 07/12/2026) ; `null` dès qu'une ligne est « à valoriser ».
num? stkTotalVente(StkFiche v, Iterable<StkFiche> produits) {
  num total = 0;
  for (final l in _lignes(v['lignes'])) {
    final pu = stkPrixCession(_parId(produits, l['produitId']));
    if (pu == null) return null;
    total += _entier(_n(l['quantite']) * pu) as num;
  }
  return total;
}

/// LES DROITS D'ASSURANCE d'un patient à la pharmacie, LUS (jamais décidés ici) : la cascade du contrat répond pour la famille « médicament ».
class StkDroitsAssurance {
  const StkDroitsAssurance({required this.couvert, this.assureur = '', this.souscripteur = '', this.taux, this.regle = '', required this.motif});

  /// Une règle du contrat couvre-t-elle le médicament à la date ?
  final bool couvert;
  final String assureur, souscripteur;

  /// Le taux de la règle retenue ; `null` quand rien ne couvre.
  final num? taux;

  /// « Règle appliquée » : le niveau de la cascade et ce qu'il vise.
  final String regle;

  /// Ce que l'écran dit : « Particulier », « Carte expirée », « Aucune règle pharmacie au contrat », ou la règle.
  final String motif;
}

/// La lecture : patient sans assureur → particulier ; carte non valide au [jour] → non couvert, motif dit ; sinon la première règle de la cascade pour une ligne
/// de la famille `medicament`. Lecture SEULE : la part assureur d'une pièce reste calculée par la caisse.
StkDroitsAssurance stkDroitsPharmacie({
  required StkFiche? patient,
  required List<StkFiche> couvertures,
  required List<StkFiche> souscripteurs,
  required List<StkFiche> garanties,
  required String jour,
  String designation = '',
  List<StkFiche> assureurs = const [],
}) {
  if (patient == null || !_vrai(patient['assureur'])) return const StkDroitsAssurance(couvert: false, motif: 'Particulier : aucune compagnie au dossier.');
  final assureur = _t(patient['assureurNom']).isNotEmpty ? _t(patient['assureurNom']) : _t(patient['assureur']);
  // TIERS PAYANT ARRÊTÉ (Direction, 08/12/2026) : compagnie suspendue ou résiliée, la vente se règle au comptant ; le refus est nommé.
  final arret = tiersPayantArreteLe(assureurs, patient['assureur'], jour);
  if (arret != null) return StkDroitsAssurance(couvert: false, assureur: assureur, motif: '${arret.motif} (${arret.code}).');
  if (!carteValide(patient, couvertures, jour)) {
    return StkDroitsAssurance(couvert: false, assureur: assureur, motif: 'Carte non valide à la date : la vente se règle en particulier.');
  }
  final sous = souscripteurDe(patient, couvertures, souscripteurs, jour);
  // La grille appliquée (11/12/2026) : convention, sinon compagnie, sinon la grille propre de l'assuré.
  final regle = regleCascade(grilleAppliqueeDe(sous, couvertureALaDate(patient, couvertures, jour), garanties, jour: jour).lignes, {'libelle': designation, 'categorie': 'medicament'});
  final nomSous = _t(sous?['nom']).isNotEmpty ? _t(sous?['nom']) : _t(patient['souscripteur']);
  if (regle == null) {
    return StkDroitsAssurance(couvert: false, assureur: assureur, souscripteur: nomSous, motif: 'Aucune règle du contrat ne couvre la pharmacie.');
  }
  final taux = regle.garantie['taux'];
  return StkDroitsAssurance(couvert: true, assureur: assureur, souscripteur: nomSous, taux: taux is num ? taux : null, regle: regle.libelle, motif: regle.libelle);
}

/// L'ÉTIQUETTE DE POSOLOGIE d'une ligne délivrée : ce que le patient lit sur la boîte. Une ligne par information, dans cet ordre ; une information absente n'est pas
/// écrite (jamais une ligne vide ni un « null »).
List<String> stkEtiquettePosologie({required StkFiche ligne, StkFiche? produit, required String patient, required String date, String dispensateur = '', String ordonnance = ''}) {
  final dci = _t(produit?['dci']), forme = _t(produit?['forme']);
  final unite = _t(ligne['unite']).isNotEmpty ? _t(ligne['unite']) : _t(produit?['unite']);
  return [
    _t(ligne['produit']).isNotEmpty ? _t(ligne['produit']) : _t(produit?['designation']),
    if (dci.isNotEmpty || forme.isNotEmpty) [dci, forme].where((x) => x.isNotEmpty).join(' — '),
    'Patient : $patient',
    if (_t(ligne['posologie']).isNotEmpty) 'Posologie : ${_t(ligne['posologie'])}',
    if (_t(ligne['duree']).isNotEmpty) 'Durée : ${_t(ligne['duree'])}',
    'Quantité : ${nombre(ligne['quantite'])}${unite.isEmpty ? '' : ' $unite'}',
    if (_t(ligne['lot']).isNotEmpty) 'Lot ${_t(ligne['lot'])}${_t(ligne['peremption']).isEmpty ? '' : ' — péremption ${_dateFR(ligne['peremption'])}'}',
    if (ordonnance.isNotEmpty) 'Ordonnance $ordonnance',
    'Délivré le ${_dateFR(date)}${dispensateur.isEmpty ? '' : ' par $dispensateur'}',
  ];
}

String _dateFR(Object? v) {
  final d = DateTime.tryParse(_t(v));
  return d == null ? _t(v) : dateFR(d.toLocal());
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Mouvements : la nature d'un mouvement (journal), consommation, répartition des sorties
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les natures d'un mouvement que le journal sait filtrer.
const stkCircuitsMouvement = [
  ('achat', 'Achat'),
  ('reprise', 'Reprise du stock initial'),
  ('transfert', 'Transfert'),
  ('vente_externe', 'Vente externe'),
  ('dotation_interne', 'Dotation interne'),
  ('sortie_service', 'Sortie pour un service'),
  ('retour_patient', 'Retour patient'),
  ('deconditionnement', 'Déconditionnement'),
  ('inventaire', 'Inventaire'),
  ('perte', 'Perte'),
];

String stkLibelleNature(Object? code) {
  for (final x in stkCircuitsMouvement) {
    if (x.$1 == code) return x.$2;
  }
  return '${code ?? ''}';
}

/// LA NATURE d'un mouvement : celle qu'il porte (`nature`), sinon celle que son type, son circuit et son justificatif disent. Un mouvement n'est jamais réécrit pour
/// recevoir une nature : elle se LIT.
String stkNatureMouvement(StkFiche m) {
  final n = _t(m['nature']);
  if (stkCircuitsMouvement.any((x) => x.$1 == n)) return n;
  final type = _t(m['type']), j = normaliser(m['justificatif']);
  if (type == 'transfert') return 'transfert';
  if (type == 'inventaire') return 'inventaire';
  if (type == 'perte' || type == 'casse' || type == 'peremption') return 'perte';
  if (type == 'entree') {
    if (j.contains('retour')) return 'retour_patient';
    if (j.contains('reprise') || j.contains('stock initial') || j.contains('import')) return 'reprise';
    return 'achat';
  }
  final circuit = _t(m['circuit']);
  if (circuit == 'delivrance_interne' || circuit == 'dotation_interne') return 'dotation_interne';
  if (circuit == 'delivrance_externe' || _vrai(m['ordonnanceId']) || j.startsWith('facture') || j.startsWith('ordonnance')) return 'vente_externe';
  return 'sortie_service';
}

/// Les mouvements que le filtre du journal laisse passer (dépôt, type, nature, produit, lot, utilisateur, période). Un axe vide ne filtre pas.
List<StkFiche> stkFiltrerMouvements(Iterable<StkFiche> mouvements,
    {String depot = '', String type = '', String nature = '', String produitId = '', String lot = '', String utilisateur = '', String du = '', String au = ''}) {
  final ql = normaliser(lot);
  return [
    for (final m in mouvements)
      if ((depot.isEmpty || _t(m['stockType']) == depot) &&
          (type.isEmpty || _t(m['type']) == type) &&
          (nature.isEmpty || stkNatureMouvement(m) == nature) &&
          (produitId.isEmpty || _t(m['produitId']) == produitId) &&
          (ql.isEmpty || normaliser(m['lot']).contains(ql)) &&
          (utilisateur.isEmpty || _t(m['utilisateur']) == utilisateur) &&
          (du.isEmpty || _jour(m['date']).compareTo(du) >= 0) &&
          (au.isEmpty || _jour(m['date']).compareTo(au) <= 0))
        m
  ];
}

/// Un mouvement de transfert s'écrit deux fois (le magasin débité, la pharmacie créditée) : seul le côté DÉTAIL compte comme une entrée, seul le côté GROS comme une sortie.
bool _sortieReelle(StkFiche m) {
  final nat = stkNatureMouvement(m);
  return nat == 'vente_externe' || nat == 'dotation_interne' || nat == 'sortie_service' || nat == 'perte';
}

/// LES ARTICLES LES PLUS CONSOMMÉS : la quantité sortie par vente, dotation et service (les pertes ne sont pas une consommation), du plus sorti au moins sorti ; à
/// égalité, l'ordre alphabétique.
List<({Object? produitId, String produit, num quantite})> stkTopConsommes(Iterable<StkFiche> mouvements, {required int limite}) {
  final q = <Object?, double>{};
  final nom = <Object?, String>{};
  for (final m in mouvements) {
    final nat = stkNatureMouvement(m);
    if (nat != 'vente_externe' && nat != 'dotation_interne' && nat != 'sortie_service') continue;
    q[m['produitId']] = (q[m['produitId']] ?? 0) + _n(m['quantite']);
    nom[m['produitId']] = _t(m['produit']);
  }
  final l = [for (final e in q.entries) (produitId: e.key, produit: nom[e.key] ?? '', quantite: _entier(e.value) as num)]
    ..sort((a, b) {
      final d = b.quantite.compareTo(a.quantite);
      return d != 0 ? d : a.produit.compareTo(b.produit);
    });
  return l.length > limite ? l.sublist(0, limite) : l;
}

/// La valeur d'un mouvement : celle qu'il porte, sinon sa quantité au prix d'achat de l'article (RG-02) ; zéro quand l'article est inconnu ou sans prix.
num _valeurMouvement(StkFiche m, Map<Object?, StkFiche> produits) {
  if (m['valeur'] is num) return m['valeur'] as num;
  return stkValeurVente(produits[m['produitId']], m['quantite']) ?? 0;
}

/// LA RÉPARTITION DES SORTIES en valeur (au prix d'achat) : vente externe, dotation interne (services compris), pertes.
({num venteExterne, num dotationInterne, num pertes}) stkRepartitionSorties(Iterable<StkFiche> mouvements, Iterable<StkFiche> produits) {
  final idx = {for (final p in produits) p['id']: p};
  num v = 0, d = 0, p = 0;
  for (final m in mouvements) {
    switch (stkNatureMouvement(m)) {
      case 'vente_externe':
        v += _valeurMouvement(m, idx);
      case 'dotation_interne' || 'sortie_service':
        d += _valeurMouvement(m, idx);
      case 'perte':
        p += _valeurMouvement(m, idx);
    }
  }
  return (venteExterne: v, dotationInterne: d, pertes: p);
}

/// ENTRÉES et SORTIES en quantité sur un ensemble de mouvements : une entrée est un achat, une reprise ou un retour ; une sortie est une vente, une dotation, une
/// sortie de service ou une perte. Le transfert (interne) et l'inventaire (correction) ne sont ni l'un ni l'autre.
({num entrees, num sorties}) stkEntreesSorties(Iterable<StkFiche> mouvements) {
  double e = 0, s = 0;
  for (final m in mouvements) {
    final nat = stkNatureMouvement(m);
    if (nat == 'achat' || nat == 'reprise' || nat == 'retour_patient') e += _n(m['quantite']);
    if (_sortieReelle(m)) s += _n(m['quantite']);
  }
  return (entrees: _entier(e) as num, sorties: _entier(s) as num);
}

/// LE CHIFFRE D'AFFAIRES DE LA PHARMACIE sur des lignes de facture déjà filtrées par l'appelant (période, pièces actives) : la somme des montants des lignes de
/// médicament ou de produit. Une ligne sans montant (« à valoriser ») ne compte pas pour zéro : elle est COMPTÉE à part.
({num montant, int lignes, int aValoriser}) stkChiffreAffairesPharmacie(Iterable<StkFiche> lignesFacture) {
  num total = 0;
  var n = 0, av = 0;
  for (final l in lignesFacture) {
    if (!(_vrai(l['produitId']) || l['categorie'] == 'medicament' || l['nature'] == 'medicament')) continue;
    if (l['montant'] is! num) {
      av++;
      continue;
    }
    total += l['montant'] as num;
    n++;
  }
  return (montant: total, lignes: n, aValoriser: av);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Référentiel produits : filtres, seuils minimum / maximum
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le statut d'assurance d'un article, tel que la fiche le DIT : `remboursable`, `exclu`, ou vide (non renseigné : ni l'un ni l'autre n'est supposé).
/// INDICATIF : la part assureur d'une pièce est décidée par la cascade du contrat, à la caisse.
String stkStatutAssurance(StkFiche p) {
  final v = _t(p['assurance']);
  return v == 'remboursable' || v == 'exclu' ? v : '';
}

/// Les produits que le filtre du référentiel laisse passer. `code` cherche dans le code ET le code-barres ; `nom` dans la désignation ; `dci` dans la DCI.
List<StkFiche> stkFiltrerProduits(Iterable<StkFiche> produits,
    {String code = '', String nom = '', String dci = '', String famille = '', String forme = '', String groupeTaxe = '', String statut = ''}) {
  final qc = normaliser(code), qn = normaliser(nom), qd = normaliser(dci);
  return [
    for (final p in produits)
      if ((qc.isEmpty || normaliser(p['code']).contains(qc) || normaliser(p['codeBarres']).contains(qc)) &&
          (qn.isEmpty || normaliser(p['designation']).contains(qn)) &&
          (qd.isEmpty || normaliser(p['dci']).contains(qd)) &&
          (famille.isEmpty || _t(p['categorie']) == famille) &&
          (forme.isEmpty || _t(p['forme']) == forme) &&
          (groupeTaxe.isEmpty || _t(p['groupeTaxe']) == groupeTaxe) &&
          (statut.isEmpty ||
              (statut == 'actif' && p['statut'] != 'archive') ||
              (statut == 'archive' && p['statut'] == 'archive') ||
              ((statut == 'remboursable' || statut == 'exclu') && stkStatutAssurance(p) == statut)))
        p
  ];
}

/// Le contrôle des seuils d'une fiche : ni l'un ni l'autre négatif, et un maximum jamais sous le minimum. Rend le motif du refus, ou `null`.
/// Un seuil VIDE n'est pas un seuil de zéro (écart E18) : il n'est pas contrôlé.
StkRefus? stkRefuserSeuils(Object? minimum, Object? maximum, {String designation = ''}) {
  final a = _t(minimum).isEmpty ? null : num.tryParse(_t(minimum).replaceAll(',', '.'));
  final b = _t(maximum).isEmpty ? null : num.tryParse(_t(maximum).replaceAll(',', '.'));
  final qui = designation.isEmpty ? '' : '« $designation » : ';
  if ((_t(minimum).isNotEmpty && a == null) || (_t(maximum).isNotEmpty && b == null)) {
    return StkRefus('SEUIL_ILLISIBLE', '${qui}un seuil est un nombre.', 'Corriger la saisie, ou laisser le seuil vide.');
  }
  if ((a ?? 0) < 0 || (b ?? 0) < 0) {
    return StkRefus('SEUIL_NEGATIF', '${qui}un seuil ne peut pas être négatif.', 'Corriger le seuil.');
  }
  if (a != null && b != null && b < a) {
    return StkRefus('SEUIL_MAX_SOUS_MIN', '${qui}le seuil maximum (${nombre(b)}) est sous le seuil minimum (${nombre(a)}).', 'Relever le maximum ou baisser le minimum.');
  }
  return null;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Alertes & seuils : propositions de commande et de transfert
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Une proposition : l'article, ce qu'il a, ce qu'il vise, la quantité proposée, et POURQUOI cette quantité (la base du calcul est dite).
typedef StkProposition = ({StkFiche produit, num stock, num minimum, num? maximum, num quantite, String base});

/// LA PROPOSITION DE COMMANDE FOURNISSEUR : les articles dont le stock TOTAL est au seuil minimum ou dessous. La quantité proposée remonte au seuil MAXIMUM quand
/// il est fixé ; sinon elle remonte au minimum (au moins une unité), et la base le dit. Un article SANS seuil minimum n'est pas proposé : il n'a pas de cible
/// (écart E18, il est signalé à part).
List<StkProposition> stkProposerCommande(Iterable<StkFiche> produits) => _proposer(produits, champ: 'stock', plafond: (_) => null);

/// LA PROPOSITION DE TRANSFERT gros → détail : les articles dont le stock de DÉTAIL est au seuil minimum ou dessous ET que le magasin détient. La quantité est
/// bornée par ce que le magasin détient (RG-03) : la proposition ne promet jamais ce qui n'existe pas.
List<StkProposition> stkProposerTransfert(Iterable<StkFiche> produits) =>
    _proposer(produits.where((p) => _n(p['stockGros']) > 0), champ: 'stockDetail', plafond: (p) => _n(p['stockGros']));

List<StkProposition> _proposer(Iterable<StkFiche> produits, {required String champ, required double? Function(StkFiche) plafond}) {
  final out = <StkProposition>[];
  for (final p in produits) {
    if (p['statut'] == 'archive' || !seuilFixe(p['seuilAlerte'])) continue;
    final stock = _n(p[champ]), min = _n(p['seuilAlerte']);
    if (stock > min) continue;
    final max = seuilFixe(p['seuilMax']) && _n(p['seuilMax']) >= min ? _n(p['seuilMax']) : null;
    var q = (max ?? min) - stock;
    var base = max != null ? 'jusqu’au seuil maximum' : 'jusqu’au seuil minimum (maximum non fixé)';
    if (q < 1) q = 1;
    final borne = plafond(p);
    if (borne != null && q > borne) {
      q = borne;
      base = 'tout ce que le magasin détient';
    }
    out.add((produit: p, stock: _entier(stock) as num, minimum: _entier(min) as num, maximum: max == null ? null : _entier(max) as num, quantite: _entier(q) as num, base: base));
  }
  out.sort((a, b) => '${a.produit['designation']}'.compareTo('${b.produit['designation']}'));
  return out;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Transfert à double validation, déconditionnement
// ---------------------------------------------------------------------------------------------------------------------------------------------

const stkStatutsTransfert = [('brouillon', 'Brouillon'), ('en_transit', 'En transit'), ('receptionne', 'Réceptionné'), ('annule', 'Annulé')];

String stkLibelleStatutTransfert(Object? code) {
  for (final s in stkStatutsTransfert) {
    if (s.$1 == code) return s.$2;
  }
  return '${code ?? ''}';
}

/// L'état d'un bon de transfert. Un bon d'AVANT la double validation (émis en un geste : il a déjà débité le magasin et crédité la pharmacie) est « réceptionné ».
String stkStatutTransfert(StkFiche bon) {
  final s = _t(bon['statutTransfert']);
  return stkStatutsTransfert.any((x) => x.$1 == s) ? s : 'receptionne';
}

/// Ce qu'une étape d'un transfert écrit : le correctif du bon, les mouvements, les correctifs de stock.
class StkEtapeTransfert {
  const StkEtapeTransfert({required this.bonPatch, required this.mouvements, required this.produits});
  final StkFiche bonPatch;
  final List<StkFiche> mouvements;
  final List<({Object? id, StkFiche patch, StkFiche avant})> produits;
}

bool _memePersonne(Object? idA, Object? idB, Object? nomA, Object? nomB) => _t(idA).isNotEmpty && _t(idB).isNotEmpty ? _t(idA) == _t(idB) : _t(nomA) == _t(nomB);

Map<Object?, double> _quantitesParProduit(List<StkFiche> lg) {
  final q = <Object?, double>{};
  for (final l in lg) {
    q[l['produitId']] = (q[l['produitId']] ?? 0) + _n(l['quantite']);
  }
  return q;
}

StkFiche _mvtTransfert(StkFiche bon, StkFiche l, String stock, String libelle, String instant, String utilisateur, List<StkFiche> refs) {
  final mv = <String, Object?>{
    'reference': numeroSuivant('stock.mouvements', date: instant, existants: refs),
    'date': _jour(instant),
    'produitId': l['produitId'],
    'produit': l['produit'],
    'type': 'transfert',
    'typeLabel': 'Transfert',
    'nature': 'transfert',
    'quantite': l['quantite'],
    'stockType': stock,
    'justificatif': 'Bon de transfert ${bon['reference']} — $libelle',
    'transfertId': bon['id'],
    if (_vrai(l['lot'])) 'lot': l['lot'],
    'utilisateur': utilisateur,
  };
  refs.add(mv);
  return mv;
}

/// PREMIÈRE VALIDATION — l'EXPÉDITION par le magasin : le bon passe « en transit », le stock GROS est débité, un mouvement par ligne. RG-03 : si une quantité dépasse
/// ce que le magasin détient, RIEN ne part et le refus nomme l'article. La pharmacie n'est PAS encore créditée : entre les deux validations la marchandise est en route,
/// elle n'est dans aucun des deux rayons.
StkEtapeTransfert stkExpedierTransfert(
    {required StkFiche bon, required Iterable<StkFiche> produits, required Iterable<StkFiche> mouvementsExistants, required String instant, required String utilisateur, String? utilisateurId}) {
  final statut = _t(bon['statutTransfert']);
  if (statut != 'brouillon') {
    throw StkRefus('TRANSFERT_NON_EXPEDIABLE', 'Le bon ${bon['reference']} est « ${stkLibelleStatutTransfert(stkStatutTransfert(bon))} » : seul un brouillon s’expédie.', 'Ouvrir un nouveau bon.');
  }
  final lg = _lignes(bon['lignes']);
  if (lg.isEmpty) {
    throw StkRefus('TRANSFERT_VIDE', 'Le bon ${bon['reference']} ne porte aucun article.', 'Ajouter au moins une ligne avant d’expédier.');
  }
  final liste = produits.toList();
  final q = _quantitesParProduit(lg);
  for (final e in q.entries) {
    final p = _parId(liste, e.key);
    if (p == null) {
      throw StkRefus('PRODUIT_INCONNU', 'Un article du bon ${bon['reference']} n’est plus au référentiel des produits.', 'Retirer la ligne, ou restaurer la fiche de l’article.');
    }
    if (e.value <= 0) {
      throw StkRefus('QUANTITE_INVALIDE', '« ${p['designation']} » : la quantité transférée doit être strictement positive.', 'Corriger la quantité.');
    }
    if (_n(p['stockGros']) < e.value) {
      throw StkRefus('QUANTITE_SUPERIEURE_AU_DISPONIBLE',
          'Expédition refusée — « ${p['designation']} » : ${nombre(e.value)} demandé(s) pour ${nombre(p['stockGros'])} ${p['unite'] ?? ''} disponible(s) au magasin.'.replaceAll('  ', ' '), 'Réduire la quantité, ou réceptionner d’abord une livraison.');
    }
  }
  final refs = [...mouvementsExistants];
  return StkEtapeTransfert(
    bonPatch: {'statutTransfert': 'en_transit', 'expediePar': utilisateur, if (utilisateurId != null) 'expedieParId': utilisateurId, 'expedieLe': instant, 'operateur': utilisateur},
    mouvements: [for (final l in lg) _mvtTransfert(bon, l, 'gros', 'expédition', instant, utilisateur, refs)],
    produits: [
      for (final e in q.entries)
        () {
          final p = _parId(liste, e.key)!;
          final g = _n(p['stockGros']) - e.value;
          return (id: p['id'], patch: <String, Object?>{'stockGros': _entier(g), 'stock': _entier(g + _n(p['stockDetail']))}, avant: <String, Object?>{'stockGros': p['stockGros'], 'stock': p['stock']});
        }()
    ],
  );
}

/// SECONDE VALIDATION — la RÉCEPTION par la pharmacie : le bon passe « réceptionné », le stock de DÉTAIL est crédité. Celui qui a expédié ne réceptionne pas son
/// propre bon (deux validations, deux personnes) : [memePersonneAdmise] ne se pose que pour une clinique qui n'a qu'un agent au stock, et le bon le dit alors.
StkEtapeTransfert stkReceptionnerTransfert(
    {required StkFiche bon, required Iterable<StkFiche> produits, required Iterable<StkFiche> mouvementsExistants, required String instant, required String utilisateur, String? utilisateurId, bool memePersonneAdmise = false}) {
  if (_t(bon['statutTransfert']) != 'en_transit') {
    throw StkRefus('TRANSFERT_NON_EN_TRANSIT', 'Le bon ${bon['reference']} est « ${stkLibelleStatutTransfert(stkStatutTransfert(bon))} » : seul un bon en transit se réceptionne.', 'Faire expédier le bon par le magasin.');
  }
  // Deux PERSONNES se comparent par leur identifiant quand les deux sont connus, jamais par un libellé ; à défaut seulement, par le nom écrit sur le bon.
  final meme = _memePersonne(bon['expedieParId'], utilisateurId, bon['expediePar'], utilisateur);
  if (!memePersonneAdmise && meme) {
    throw StkRefus('DOUBLE_VALIDATION', 'Le bon ${bon['reference']} a été expédié par $utilisateur : la réception est faite par une AUTRE personne.', 'Faire réceptionner le bon par l’agent de la pharmacie.');
  }
  final lg = _lignes(bon['lignes']);
  final liste = produits.toList();
  final q = _quantitesParProduit(lg);
  final refs = [...mouvementsExistants];
  return StkEtapeTransfert(
    bonPatch: {'statutTransfert': 'receptionne', 'receptionnaire': utilisateur, 'receptionneLe': instant, if (memePersonneAdmise && meme) 'memePersonne': true},
    mouvements: [for (final l in lg) _mvtTransfert(bon, l, 'detail', 'réception', instant, utilisateur, refs)],
    produits: [
      for (final e in q.entries)
        if (_parId(liste, e.key) case final p?)
          () {
            final d = _n(p['stockDetail']) + e.value;
            return (id: p['id'], patch: <String, Object?>{'stockDetail': _entier(d), 'stock': _entier(_n(p['stockGros']) + d)}, avant: <String, Object?>{'stockDetail': p['stockDetail'], 'stock': p['stock']});
          }()
    ],
  );
}

/// L'ANNULATION d'un bon : un brouillon s'annule sans rien déplacer ; un bon EN TRANSIT restitue le magasin (un mouvement de retour par ligne). Un bon réceptionné
/// ne s'annule pas : la marchandise est en rayon, elle revient par un transfert ou une régularisation. Le motif est obligatoire.
StkEtapeTransfert stkAnnulerTransfert({required StkFiche bon, required Iterable<StkFiche> produits, required Iterable<StkFiche> mouvementsExistants, required Object? motif, required String instant, required String utilisateur}) {
  final statut = _t(bon['statutTransfert']);
  if (statut != 'brouillon' && statut != 'en_transit') {
    throw StkRefus('TRANSFERT_NON_ANNULABLE', 'Le bon ${bon['reference']} est « ${stkLibelleStatutTransfert(stkStatutTransfert(bon))} » : il ne s’annule plus.', 'La marchandise revient au magasin par un inventaire ou une régularisation.');
  }
  if (_t(motif).isEmpty) {
    throw StkRefus('MOTIF_ANNULATION_ABSENT', 'Le bon ${bon['reference']} ne s’annule pas sans motif.', 'Écrire le motif de l’annulation.');
  }
  final patch = <String, Object?>{'statutTransfert': 'annule', 'annulePar': utilisateur, 'annuleLe': instant, 'motifAnnulation': _t(motif)};
  if (statut == 'brouillon') return StkEtapeTransfert(bonPatch: patch, mouvements: const [], produits: const []);
  final lg = _lignes(bon['lignes']);
  final liste = produits.toList();
  final q = _quantitesParProduit(lg);
  final refs = [...mouvementsExistants];
  return StkEtapeTransfert(
    bonPatch: patch,
    mouvements: [for (final l in lg) _mvtTransfert(bon, l, 'gros', 'annulation, retour au magasin', instant, utilisateur, refs)],
    produits: [
      for (final e in q.entries)
        if (_parId(liste, e.key) case final p?)
          () {
            final g = _n(p['stockGros']) + e.value;
            return (id: p['id'], patch: <String, Object?>{'stockGros': _entier(g), 'stock': _entier(g + _n(p['stockDetail']))}, avant: <String, Object?>{'stockGros': p['stockGros'], 'stock': p['stock']});
          }()
    ],
  );
}

/// La quantité EN TRANSIT d'un article : expédiée par le magasin, pas encore réceptionnée. Elle n'est dans aucun des deux stocks, et l'écran le dit.
num stkEnTransit(Object? produitId, Iterable<StkFiche> bons) {
  double q = 0;
  for (final b in bons) {
    if (b['statut'] == 'archive' || _t(b['statutTransfert']) != 'en_transit') continue;
    for (final l in _lignes(b['lignes'])) {
      if (l['produitId'] == produitId) q += _n(l['quantite']);
    }
  }
  return _entier(q) as num;
}

/// Ce qu'un déconditionnement écrit.
typedef StkDeconditionnement = ({StkFiche patch, StkFiche avant, List<StkFiche> mouvements, num unites});

/// LE DÉCONDITIONNEMENT : des boîtes du magasin deviennent des unités à la pharmacie. Le facteur (unités par boîte) est celui de la FICHE (`unitesParBoite`) : sans
/// lui, le geste est refusé, il ne se devine pas. RG-03 : jamais plus de boîtes que le magasin n'en détient. La valeur ne change pas (les mêmes articles, comptés
/// autrement) : aucun prix n'est touché.
StkDeconditionnement stkDeconditionner({required StkFiche produit, required Object? boites, required Iterable<StkFiche> mouvementsExistants, required String instant, required String utilisateur}) {
  final facteur = _n(produit['unitesParBoite']);
  if (facteur <= 1) {
    throw StkRefus('CONDITIONNEMENT_ABSENT', '« ${produit['designation']} » : la fiche ne dit pas combien d’unités contient une boîte.', 'Renseigner « Unités par boîte » à la fiche du produit.');
  }
  final b = _n(boites);
  if (b <= 0 || b != b.truncateToDouble()) {
    throw StkRefus('QUANTITE_INVALIDE', '« ${produit['designation']} » : le nombre de boîtes est un entier strictement positif.', 'Corriger le nombre de boîtes.');
  }
  if (_n(produit['stockGros']) < b) {
    throw StkRefus('QUANTITE_SUPERIEURE_AU_DISPONIBLE', 'Déconditionnement refusé — « ${produit['designation']} » : ${nombre(b)} boîte(s) demandée(s) pour ${nombre(produit['stockGros'])} au magasin.', 'Réduire le nombre de boîtes.');
  }
  final unites = b * facteur;
  final g = _n(produit['stockGros']) - b, d = _n(produit['stockDetail']) + unites;
  final refs = [...mouvementsExistants];
  StkFiche mv(String stock, double q, String sens) {
    final m = <String, Object?>{
      'reference': numeroSuivant('stock.mouvements', date: instant, existants: refs),
      'date': _jour(instant),
      'produitId': produit['id'],
      'produit': produit['designation'],
      'type': 'transfert',
      'typeLabel': 'Transfert',
      'nature': 'deconditionnement',
      'quantite': _entier(q),
      'stockType': stock,
      'justificatif': 'Déconditionnement : ${nombre(b)} boîte(s) de ${nombre(facteur)} → ${nombre(unites)} unité(s) ($sens)',
      'utilisateur': utilisateur,
    };
    refs.add(m);
    return m;
  }

  return (
    patch: <String, Object?>{'stockGros': _entier(g), 'stockDetail': _entier(d), 'stock': _entier(g + d)},
    avant: <String, Object?>{'stockGros': produit['stockGros'], 'stockDetail': produit['stockDetail'], 'stock': produit['stock']},
    mouvements: [mv('gros', b, 'boîtes sorties du magasin'), mv('detail', unites, 'unités entrées à la pharmacie')],
    unites: _entier(unites) as num,
  );
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Inventaire : la feuille de comptage SANS stock théorique, l'impact comptable
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// LA FEUILLE DE COMPTAGE À L'AVEUGLE : l'article, son emplacement, son unité, et une case VIDE. Ni stock théorique, ni prix, ni valeur : celui qui compte ne doit
/// pas savoir ce que le système attend. Triée par emplacement puis par désignation (l'ordre du rayon).
List<StkFiche> stkFeuilleComptage(Iterable<StkFiche> produits) {
  final l = [
    for (final p in produits)
      if (p['statut'] != 'archive') <String, Object?>{'produitId': p['id'], 'code': p['code'], 'designation': p['designation'], 'unite': p['unite'], 'emplacement': _t(p['emplacement']), 'compte': ''}
  ]..sort((a, b) {
      final e = '${a['emplacement']}'.compareTo('${b['emplacement']}');
      return e != 0 ? e : '${a['designation']}'.compareTo('${b['designation']}');
    });
  return l;
}

/// Un IMPACT COMPTABLE proposé à la comptabilité : ce que le stock sait (la pièce, la date, le montant, le sens), SANS numéro de compte. Le plan comptable et le
/// journal sont l'affaire de la comptabilité, qui choisit les comptes (la variation de stock d'un écart d'inventaire, la charge de classe 6 d'une perte).
class StkImpactComptable {
  const StkImpactComptable({required this.origine, required this.piece, required this.date, required this.libelle, required this.montant, required this.sens, this.motif = '', this.magasin = ''});

  /// `ecart_inventaire` ou `perte_stock`.
  final String origine;
  final String piece, date, libelle;

  /// Toujours positif : c'est [sens] qui dit de quel côté.
  final num montant;

  /// `charge` (le stock baisse : manquant, perte) ou `produit` (le stock monte : excédent d'inventaire).
  final String sens;
  final String motif, magasin;

  StkFiche toMap() => {'origine': origine, 'piece': piece, 'date': date, 'libelle': libelle, 'montant': montant, 'sens': sens, 'motif': motif, 'magasin': magasin};
}

/// L'impact d'un inventaire VALIDÉ : UNE ligne pour les manquants (charge) et UNE pour les excédents (produit), chacune au coût moyen pondéré des écarts. Un
/// inventaire sans écart n'a pas d'impact : la liste est vide. Les lignes « non comptées » ne sont pas des écarts.
List<StkImpactComptable> stkImpactInventaire(StkFiche inventaire) {
  num manque = 0, excedent = 0;
  for (final l in _lignes(inventaire['lignes'])) {
    if (l['nonCompte'] == true) continue;
    final v = l['valeur'] is num ? l['valeur'] as num : _n(l['ecart']) * _n(l['cump']);
    if (v < 0) manque += -v;
    if (v > 0) excedent += v;
  }
  final ref = _t(inventaire['reference']), date = _jour(inventaire['date']), mag = _t(inventaire['magasinLabel']).isNotEmpty ? _t(inventaire['magasinLabel']) : _t(inventaire['magasin']);
  return [
    if (manque > 0) StkImpactComptable(origine: 'ecart_inventaire', piece: ref, date: date, libelle: 'Inventaire $ref — manquants constatés ($mag)', montant: manque, sens: 'charge', magasin: mag),
    if (excedent > 0) StkImpactComptable(origine: 'ecart_inventaire', piece: ref, date: date, libelle: 'Inventaire $ref — excédents constatés ($mag)', montant: excedent, sens: 'produit', magasin: mag),
  ];
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Pertes, casses & rebuts : motifs, procès-verbal de destruction, impact comptable
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les motifs d'une perte (spécification du 06/12/2026) et le TYPE de mouvement qui la porte (les types de mouvement existants ne changent pas).
const stkCodesPerte = [
  ('peremption', 'Péremption', 'peremption'),
  ('casse', 'Casse', 'casse'),
  ('chaine_froid', 'Rupture de la chaîne du froid', 'perte'),
  ('autre', 'Autre', 'perte'),
];

String stkLibelleMotifPerte(Object? code) {
  for (final x in stkCodesPerte) {
    if (x.$1 == code) return x.$2;
  }
  return '${code ?? ''}';
}

/// Le type de mouvement d'un motif de perte.
String stkTypeMouvementDeMotif(Object? motif) {
  for (final x in stkCodesPerte) {
    if (x.$1 == motif) return x.$3;
  }
  return 'perte';
}

/// Le motif d'une perte déjà écrite : celui qu'elle porte, sinon celui de son type (une perte d'avant les motifs reste lisible).
String stkMotifDePerte(StkFiche m) {
  final v = _t(m['motifPerte']);
  if (stkCodesPerte.any((x) => x.$1 == v)) return v;
  return switch (_t(m['type'])) { 'peremption' => 'peremption', 'casse' => 'casse', _ => 'autre' };
}

const stkStatutsPerte = [('a_valider', 'À valider'), ('a_valider_direction', 'À valider par la Direction'), ('validee', 'Validée'), ('refusee', 'Refusée')];

/// F9 (VD-29, Direction, 09/12/2026) : le SEUIL de la seconde validation d'une perte de stock (FCFA), paramètre daté (graine 50 000). AU-DELÀ (strictement), la perte validée une
/// première fois par une autre personne que le déclarant passe « À valider par la Direction » ; la Direction la valide (ou la refuse) en second.
const String stkCleSeuilSecondeValidationPerte = 'stock.pertes.seuilSecondeValidation';

/// La valeur d'une perte au coût moyen pondéré : celle qu'elle porte, sinon quantité × CUMP de l'article (la même que son impact comptable).
num stkValeurPerte(StkFiche perte, Iterable<StkFiche> produits) =>
    perte['valeur'] is num ? perte['valeur'] as num : _n(perte['quantite']) * _n(_parId(produits, perte['produitId'])?['cump']);

/// La perte exige-t-elle la seconde validation de la Direction ? [seuil] `null` : aucun seuil, la règle « une autre personne valide » reste seule.
bool stkPerteExigeDirection(num valeur, num? seuil) => seuil != null && valeur > seuil;

/// L'état de validation d'une perte : une perte d'avant la validation (sans champ) est « validée » (elle a déjà décompté le stock, rien n'est rejoué).
String stkStatutPerte(StkFiche m) {
  final v = _t(m['statutPerte']);
  return stkStatutsPerte.any((x) => x.$1 == v) ? v : 'validee';
}

/// Le contrôle d'une DÉCLARATION : un motif connu ; « autre » se précise ; une destruction (péremption, chaîne du froid) porte son procès-verbal.
StkRefus? stkRefuserPerte(StkFiche v) {
  final motif = _t(v['motifPerte']);
  if (!stkCodesPerte.any((x) => x.$1 == motif)) {
    return const StkRefus('MOTIF_PERTE_ABSENT', 'Une perte se déclare avec son motif.', 'Choisir : péremption, casse, rupture de la chaîne du froid ou autre.');
  }
  if (motif == 'autre' && _t(v['observation']).isEmpty) {
    return const StkRefus('MOTIF_PERTE_A_PRECISER', 'Le motif « Autre » se précise.', 'Écrire les circonstances de la perte.');
  }
  if ((motif == 'peremption' || motif == 'chaine_froid') && _t(v['pvDestruction']).isEmpty) {
    return const StkRefus('PV_DESTRUCTION_ABSENT', 'Un produit périmé ou sorti de la chaîne du froid se détruit : la perte porte la référence de son procès-verbal de destruction.', 'Saisir la référence du procès-verbal et joindre la pièce signée.');
  }
  return null;
}

/// LA VALIDATION d'une perte : celui qui déclare ne valide pas sa propre perte. Rend le correctif du mouvement.
///
/// F9 (VD-29, Direction, 09/12/2026) : [valeur] (la valeur de la perte, [stkValeurPerte]) au-delà de [seuilDirection] (paramètre `stock.pertes.seuilSecondeValidation`, 50 000 FCFA
/// semés) : la première validation (une autre personne que le déclarant) la fait passer « À valider par la Direction » ; la seconde est celle de la Direction ([parDirection] : le
/// valideur détient le geste de validation de la Direction), par une personne qui n'est ni le déclarant ni le premier valideur. Refus nommés : `PERTE_SECONDE_VALIDATION_DIRECTION`,
/// `PERTE_MEME_VALIDEUR`. Sans valeur ni seuil, la règle d'avant (une seule validation par une autre personne) reste.
StkFiche stkValiderPerte(StkFiche perte,
    {required String par, String? parId, required String le, bool refuser = false, Object? motifRefus, num? valeur, num? seuilDirection, bool parDirection = false}) {
  final statut = stkStatutPerte(perte);
  if (statut != 'a_valider' && statut != 'a_valider_direction') {
    throw StkRefus('PERTE_DEJA_TRAITEE', 'La perte ${perte['reference']} est déjà « ${stkStatutsPerte.firstWhere((x) => x.$1 == statut).$2} ».', 'Rien à valider.');
  }
  if (_memePersonne(perte['declareParId'], parId, perte['utilisateur'], par)) {
    throw StkRefus('DOUBLE_VALIDATION', 'La perte ${perte['reference']} a été déclarée par $par : elle est validée par une AUTRE personne.', 'La faire valider par la Direction ou le responsable du stock.');
  }
  if (statut == 'a_valider_direction') {
    if (!parDirection) {
      throw StkRefus('PERTE_SECONDE_VALIDATION_DIRECTION', 'La perte ${perte['reference']} dépasse le seuil de seconde validation : elle attend la décision de la Direction.',
          'La faire valider (ou refuser) par la Direction.');
    }
    if (_memePersonne(perte['premiereValidationParId'], parId, perte['premiereValidationPar'], par)) {
      throw StkRefus('PERTE_MEME_VALIDEUR', 'La perte ${perte['reference']} a déjà été validée une première fois par $par : la seconde validation est celle d’une AUTRE personne.',
          'La faire valider par un autre membre de la Direction.');
    }
  }
  if (refuser && _t(motifRefus).isEmpty) {
    throw StkRefus('MOTIF_REFUS_ABSENT', 'La perte ${perte['reference']} ne se refuse pas sans motif.', 'Écrire le motif du refus.');
  }
  if (refuser) return {'statutPerte': 'refusee', 'refusePar': par, 'refuseLe': le, 'motifRefus': _t(motifRefus)};
  // J2 (Direction, 09/12/2026) : au-delà du seuil, la PREMIÈRE validation reste au rôle qui valide déjà une perte (gestionnaire de stock, pharmacien) ; la Direction ne fait que la seconde.
  if (statut == 'a_valider' && parDirection && valeur != null && stkPerteExigeDirection(valeur, seuilDirection)) {
    throw StkRefus('PERTE_PREMIERE_VALIDATION_DIRECTION',
        'La perte ${perte['reference']} dépasse le seuil de seconde validation : la première validation revient au gestionnaire de stock ou au pharmacien, la Direction ne fait que la seconde.',
        'Faire valider la perte d’abord par le gestionnaire de stock ou le pharmacien.');
  }
  if (statut == 'a_valider' && valeur != null && stkPerteExigeDirection(valeur, seuilDirection)) {
    return {'statutPerte': 'a_valider_direction', 'premiereValidationPar': par, if (parId != null) 'premiereValidationParId': parId, 'premiereValidationLe': le, 'seuilSecondeValidation': seuilDirection};
  }
  return {'statutPerte': 'validee', 'validePar': par, 'valideLe': le};
}

/// LA NOTIFICATION d'une perte passée « À valider par la Direction » (relecture des manuels, 09/12/2026) : ANONYME (F5 : le nombre seul, ni produit, ni déclarant, ni premier
/// valideur), adressée aux rôles qui détiennent le geste de validation de la Direction (`geste:valider_ref_direction`) ; « Voir » ouvre les pertes filtrées sur « À valider par la
/// Direction ». [le] : horodatage ISO de la notification. La référence du mouvement (numéro, jamais un nom) permet de retrouver la ligne.
StkFiche stkNotificationPerteDirection(StkFiche perte, {required String le}) => {
      'type': 'perte_a_valider_direction',
      'poste': 'geste:$gesteValiderRefDirection',
      'destinataire': null,
      'libelle': notifCompte(1, 'perte à valider par la Direction', 'pertes à valider par la Direction'),
      'detail': '${_t(perte['reference']).isEmpty ? 'Perte' : 'Perte ${_t(perte['reference'])}'} validée une première fois : au-delà du seuil de seconde validation.',
      'priorite': 'normale',
      'reference': _t(perte['reference']),
      'ecran': 'm6-pertes',
      'filtreLien': {'nom': 'statutPerte', 'valeur': 'a_valider_direction'},
      'lue': false,
      'creeLe': le,
      'statut': 'actif',
    };

/// L'impact comptable d'une perte VALIDÉE : une charge (classe 6, le compte est choisi par la comptabilité) du montant de la perte au coût moyen pondéré. `null`
/// tant que la perte n'est pas validée, ou quand sa valeur est nulle (article sans coût : rien à écrire, et la perte le dit).
StkImpactComptable? stkImpactPerte(StkFiche perte, Iterable<StkFiche> produits) {
  if (stkStatutPerte(perte) != 'validee') return null;
  final p = _parId(produits, perte['produitId']);
  final valeur = perte['valeur'] is num ? perte['valeur'] as num : _n(perte['quantite']) * _n(p?['cump']);
  if (valeur <= 0) return null;
  final motif = stkMotifDePerte(perte);
  return StkImpactComptable(
      origine: 'perte_stock',
      piece: _t(perte['reference']),
      date: _jour(perte['date']),
      libelle: 'Perte de stock ${_t(perte['reference'])} — ${stkLibelleMotifPerte(motif)} — ${_t(perte['produit'])}',
      montant: _entier(valeur.toDouble()) as num,
      sens: 'charge',
      motif: motif,
      magasin: _t(perte['stockType']));
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Dispensation : registre des ordonnances servies, bon de retour
// ---------------------------------------------------------------------------------------------------------------------------------------------

const stkEtatsDelivrance = [('a_delivrer', 'À délivrer'), ('partiel', 'Partiel'), ('total', 'Total')];

String stkLibelleEtatService(Object? code) {
  for (final x in stkEtatsDelivrance) {
    if (x.$1 == code) return x.$2;
  }
  return '${code ?? ''}';
}

/// L'état de service d'une ordonnance RÉGLÉE (en tout ou partie) : à délivrer, partiel, total. `null` : rien à délivrer (sans médicament, ou rien de réglé).
String? stkEtatService(StkFiche ordonnance) {
  final meds = _lignes(ordonnance['medicaments']);
  if (meds.isEmpty) return null;
  final servies = meds.where((l) => _vrai(l['delivreLe'])).length;
  final s = _t(ordonnance['statutDispensation']);
  if (s == 'servie' || servies == meds.length) return 'total';
  if (s == 'partielle' || servies > 0) return 'partiel';
  return ordonnance['statutPaiement'] == 'soldee' || s == 'en_attente' && ordonnance['statutPaiement'] == 'partielle' ? 'a_delivrer' : null;
}

/// Ce qu'un bon de retour écrit.
typedef StkRetour = ({StkFiche bon, List<StkFiche> mouvements, List<({Object? id, StkFiche patch, StkFiche avant})> produits});

/// LE BON DE RETOUR d'une dispensation : le patient (ou le service) rend des unités NON entamées. Chaque ligne retournée ne dépasse pas ce qui a été délivré, moins
/// ce qui est déjà revenu ; le motif est obligatoire ; les unités REVIENNENT au stock de détail (un mouvement d'entrée « retour patient » par ligne), sauf
/// [remiseEnStock] faux (produit non réutilisable : il est retourné, tracé, et part aux pertes par l'écran des pertes). Le remboursement est l'affaire de la caisse.
StkRetour stkBonRetour({
  required StkFiche dispensation,
  required List<StkFiche> lignesRetour,
  required Iterable<StkFiche> produits,
  required Iterable<StkFiche> retoursExistants,
  required Iterable<StkFiche> mouvementsExistants,
  required Object? motif,
  required String instant,
  required String utilisateur,
  bool remiseEnStock = true,
}) {
  final ref = _t(dispensation['reference']).isNotEmpty ? _t(dispensation['reference']) : _t(dispensation['numero']);
  if (_t(motif).isEmpty) {
    throw StkRefus('MOTIF_RETOUR_ABSENT', 'Un retour sur la dispensation $ref se justifie.', 'Écrire le motif du retour.');
  }
  final utiles = [for (final l in lignesRetour) if (_n(l['quantite']) > 0) l];
  if (utiles.isEmpty) {
    throw StkRefus('RETOUR_VIDE', 'Le bon de retour sur $ref ne porte aucune quantité.', 'Saisir la quantité rendue sur au moins une ligne.');
  }
  final delivre = _quantitesParProduit(_lignes(dispensation['lignes']));
  final dejaRendu = <Object?, double>{};
  for (final r in retoursExistants) {
    if (r['statut'] == 'archive' || r['dispensationId'] != dispensation['id']) continue;
    _quantitesParProduit(_lignes(r['lignes'])).forEach((k, v) => dejaRendu[k] = (dejaRendu[k] ?? 0) + v);
  }
  final rendu = _quantitesParProduit(utiles);
  final liste = produits.toList();
  for (final e in rendu.entries) {
    final max = (delivre[e.key] ?? 0) - (dejaRendu[e.key] ?? 0);
    final nom = _parId(liste, e.key)?['designation'] ?? utiles.firstWhere((l) => l['produitId'] == e.key)['produit'];
    if (e.value > max) {
      throw StkRefus('RETOUR_SUPERIEUR_AU_DELIVRE', 'Retour refusé — « $nom » : ${nombre(e.value)} rendu(s) pour ${nombre(max)} encore retournable(s) sur $ref.', 'Corriger la quantité rendue.');
    }
  }
  final refs = [...mouvementsExistants];
  final mvts = <StkFiche>[];
  if (remiseEnStock) {
    for (final l in utiles) {
      final mv = <String, Object?>{
        'reference': numeroSuivant('stock.mouvements', date: instant, existants: refs),
        'date': _jour(instant),
        'produitId': l['produitId'],
        'produit': l['produit'],
        'type': 'entree',
        'typeLabel': 'Entrée',
        'nature': 'retour_patient',
        'quantite': l['quantite'],
        'stockType': 'detail',
        'justificatif': 'Bon de retour sur $ref',
        'dispensationId': dispensation['id'],
        if (_vrai(l['lot'])) 'lot': l['lot'],
        'utilisateur': utilisateur,
      };
      refs.add(mv);
      mvts.add(mv);
    }
  }
  return (
    bon: <String, Object?>{
      'date': instant,
      'nature': 'retour_dispensation',
      'dispensationId': dispensation['id'],
      'dispensationReference': ref,
      'patientId': dispensation['patientId'],
      'patient': dispensation['patient'],
      'motif': _t(motif),
      'remiseEnStock': remiseEnStock,
      'lignes': [
        for (final l in utiles) {'produitId': l['produitId'], 'produit': l['produit'], 'quantite': l['quantite'], if (_vrai(l['lot'])) 'lot': l['lot']}
      ],
      'recuPar': utilisateur,
    },
    mouvements: mvts,
    produits: [
      if (remiseEnStock)
        for (final e in rendu.entries)
          if (_parId(liste, e.key) case final p?)
            () {
              final d = _n(p['stockDetail']) + e.value;
              return (id: p['id'], patch: <String, Object?>{'stockDetail': _entier(d), 'stock': _entier(_n(p['stockGros']) + d)}, avant: <String, Object?>{'stockDetail': p['stockDetail'], 'stock': p['stock']});
            }()
    ],
  );
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Étiquetage & emplacements, suivi des ventes, point du stock à une date, import
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// L'ADRESSE d'un emplacement : allée, étagère, bac. Une partie absente n'est pas écrite ; sans aucune des trois, l'adresse est vide (le code du casier reste seul).
String stkAdresseEmplacement(StkFiche emplacement) => [
      if (_t(emplacement['allee']).isNotEmpty) 'Allée ${_t(emplacement['allee'])}',
      if (_t(emplacement['etagere']).isNotEmpty) 'Étagère ${_t(emplacement['etagere'])}',
      if (_t(emplacement['bac']).isNotEmpty) 'Bac ${_t(emplacement['bac'])}',
    ].join(' · ');

/// Ce qu'une étiquette de CODE-BARRES porte : le code lisible par la douchette (le code-barres de la fiche, à défaut le code article), la désignation, l'emplacement.
/// Un article sans code ni code-barres n'a pas d'étiquette : il est rendu dans [sansCode], jamais imprimé avec un code inventé.
({List<({String code, String designation, String emplacement})> etiquettes, List<StkFiche> sansCode}) stkPlancheCodesBarres(Iterable<StkFiche> produits) {
  final e = <({String code, String designation, String emplacement})>[];
  final sans = <StkFiche>[];
  for (final p in produits) {
    final code = _t(p['codeBarres']).isNotEmpty ? _t(p['codeBarres']) : _t(p['code']);
    if (code.isEmpty) {
      sans.add(p);
    } else {
      e.add((code: code, designation: _t(p['designation']), emplacement: _t(p['emplacement'])));
    }
  }
  return (etiquettes: e, sansCode: sans);
}

/// LE SUIVI DES VENTES de la pharmacie sur des lignes de facture : chiffre d'affaires, part de l'assureur, part de l'assuré, et coût d'achat des quantités vendues.
/// RG-02 : un médicament vendu au prix d'achat a un coût d'achat ÉGAL à son chiffre d'affaires ; l'écart (s'il y en a un : remise, article hors médicament) est rendu
/// tel quel, sans être appelé « marge ». Une ligne dont l'article n'a pas de coût connu est COMPTÉE ([sansCout]), son coût n'est pas pris pour zéro en silence.
({num chiffreAffaires, num partAssureur, num partAssure, num coutAchat, int lignes, int sansCout}) stkSuiviVentes(Iterable<StkFiche> lignesFacture, Iterable<StkFiche> produits) {
  final idx = {for (final p in produits) p['id']: p};
  num ca = 0, ass = 0, pat = 0, cout = 0;
  var n = 0, sans = 0;
  for (final l in lignesFacture) {
    if (!_vrai(l['produitId']) || l['montant'] is! num) continue;
    n++;
    ca += l['montant'] as num;
    ass += l['partAssureur'] is num ? l['partAssureur'] as num : 0;
    pat += l['partPatient'] is num ? l['partPatient'] as num : 0;
    final p = idx[l['produitId']];
    final pu = p == null ? null : (p['cump'] is num && (p['cump'] as num) > 0 ? p['cump'] as num : stkPrixAchat(p));
    if (pu == null) {
      sans++;
    } else {
      cout += _n(l['quantite']) * pu;
    }
  }
  return (chiffreAffaires: ca, partAssureur: ass, partAssure: pat, coutAchat: _entier(cout.toDouble()) as num, lignes: n, sansCout: sans);
}

/// LE STOCK D'UN ARTICLE À UNE DATE, reconstitué en REMONTANT les mouvements postérieurs à [date] depuis le stock d'aujourd'hui : une entrée postérieure se retranche,
/// une sortie postérieure se rajoute. [depot] : `gros`, `detail` ou vide (les deux). Le transfert ne change pas le total ; par dépôt, son côté dit son sens (le
/// magasin est débité, la pharmacie créditée). Une régularisation d'inventaire porte son sens dans `sensRegul` ou le signe de `ecart` ; sans l'un ni l'autre elle
/// n'est pas remontée et l'article est rendu « incertain » (jamais un chiffre faux présenté comme sûr).
({num quantite, bool incertain}) stkStockALaDate(StkFiche produit, Iterable<StkFiche> mouvements, String date, {String depot = ''}) {
  var q = depot == 'gros' ? _n(produit['stockGros']) : (depot == 'detail' ? _n(produit['stockDetail']) : _n(produit['stock']));
  var incertain = false;
  for (final m in mouvements) {
    if (m['statut'] == 'archive' || m['produitId'] != produit['id'] || _jour(m['date']).compareTo(date) <= 0) continue;
    final st = _t(m['stockType']);
    if (depot.isNotEmpty && st != depot) continue;
    final qm = _n(m['quantite']);
    switch (_t(m['type'])) {
      case 'entree':
        q -= qm;
      case 'sortie' || 'perte' || 'casse' || 'peremption':
        q += qm;
      case 'transfert':
        if (depot.isEmpty) break;
        final nat = _t(m['nature']);
        if (nat == 'deconditionnement' || nat == 'transfert' || nat.isEmpty) {
          // Le magasin est débité par un transfert, sauf le retour d'un bon annulé (crédit) ; la pharmacie est créditée.
          final retour = normaliser(m['justificatif']).contains('annulation');
          q += st == 'gros' ? (retour ? -qm : qm) : -qm;
        }
      case 'inventaire':
        final sens = _t(m['sensRegul']);
        if (sens == 'plus' || (m['ecart'] is num && (m['ecart'] as num) > 0)) {
          q -= qm;
        } else if (sens == 'moins' || (m['ecart'] is num && (m['ecart'] as num) < 0)) {
          q += qm;
        } else {
          incertain = true;
        }
    }
  }
  return (quantite: _entier(q) as num, incertain: incertain);
}

/// LE POINT DU STOCK VALORISÉ À UNE DATE, au prix d'achat moyen pondéré (PAMP : le coût moyen pondéré tenu par la fiche). Une ligne par article ; [masquerNuls]
/// retire les articles à quantité nulle. Un article sans coût est « à valoriser » (`valeur` nulle au sens de l'absence, jamais zéro).
List<StkFiche> stkPointStockALaDate(Iterable<StkFiche> produits, Iterable<StkFiche> mouvements, String date, {String depot = '', bool masquerNuls = false}) {
  final mv = mouvements.toList();
  final out = <StkFiche>[];
  for (final p in produits) {
    if (p['statut'] == 'archive') continue;
    final s = stkStockALaDate(p, mv, date, depot: depot);
    if (masquerNuls && s.quantite == 0) continue;
    final pamp = p['cump'] is num && (p['cump'] as num) > 0 ? p['cump'] as num : stkPrixAchat(p);
    out.add({
      'id': p['id'],
      'code': p['code'],
      'designation': p['designation'],
      'categorie': p['categorie'],
      'unite': p['unite'],
      'quantite': s.quantite,
      'pamp': pamp,
      'valeur': pamp == null ? null : _entier(s.quantite * pamp.toDouble()),
      'incertain': s.incertain,
    });
  }
  out.sort((a, b) => '${a['designation']}'.compareTo('${b['designation']}'));
  return out;
}

/// LE CONTRÔLE D'UN IMPORT DE STOCK avant toute écriture : doublons de code DANS le fichier, codes déjà au référentiel, dates de péremption illisibles ou déjà
/// passées au [jour], quantités négatives (RG-03). Chaque anomalie nomme sa ligne (rang à partir de 1) ; une liste vide autorise l'exécution.
List<({int ligne, String code, String motif})> stkControlerImport(List<StkFiche> lignes, {required Iterable<StkFiche> produitsExistants, required String jour}) {
  final out = <({int ligne, String code, String motif})>[];
  final vus = <String, int>{};
  final existants = {for (final p in produitsExistants) normaliser(p['code'])};
  for (final (i, l) in lignes.indexed) {
    final rang = i + 1, code = _t(l['code']);
    if (code.isEmpty) {
      out.add((ligne: rang, code: 'CODE_ABSENT', motif: 'Ligne $rang : le code de l’article manque.'));
    } else {
      final k = normaliser(code);
      if (vus.containsKey(k)) out.add((ligne: rang, code: 'DOUBLON_FICHIER', motif: 'Ligne $rang : le code « $code » figure déjà à la ligne ${vus[k]}.'));
      vus.putIfAbsent(k, () => rang);
      if (existants.contains(k)) out.add((ligne: rang, code: 'DOUBLON_REFERENTIEL', motif: 'Ligne $rang : le code « $code » existe déjà au référentiel des produits.'));
    }
    if (_t(l['quantite']).isNotEmpty && _n(l['quantite']) < 0) {
      out.add((ligne: rang, code: 'QUANTITE_NEGATIVE', motif: 'Ligne $rang : la quantité de « $code » est négative (le stock ne devient jamais négatif).'));
    }
    final d = _t(l['datePeremption']);
    if (d.isNotEmpty) {
      final date = DateTime.tryParse(d);
      if (date == null || !RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(d)) {
        out.add((ligne: rang, code: 'DATE_ILLISIBLE', motif: 'Ligne $rang : la date de péremption « $d » de « $code » n’est pas une date (AAAA-MM-JJ).'));
      } else if (_jour(d).compareTo(jour) < 0) {
        out.add((ligne: rang, code: 'LOT_DEJA_PERIME', motif: 'Ligne $rang : le lot de « $code » est déjà périmé (${dateFR(date)}).'));
      }
    }
  }
  return out;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Entrée en stock gros par lot — fonctions STABLES appelées par les achats (réception d'une livraison)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// LE PRIX D'ACHAT MOYEN PONDÉRÉ (PAMP) après une entrée de [quantite] au prix unitaire [prixUnitaire] : (stock total × coût moyen + quantité × prix) / (stock total
/// + quantité), arrondi à l'unité (même formule que la réception d'une livraison, `achats/reception.dart`). Un stock nul ou un coût moyen absent : le PAMP est le prix
/// de l'entrée. SIGNATURE STABLE : `num stkPampApresEntree(StkFiche produit, num quantite, num prixUnitaire)`.
num stkPampApresEntree(StkFiche produit, num quantite, num prixUnitaire) {
  final stock = _n(produit['stock']), cump = _n(produit['cump']);
  final total = stock + quantite;
  if (total <= 0 || stock <= 0 || cump <= 0) return _entier(prixUnitaire.toDouble()) as num;
  return _entier(arrondiJs((stock * cump + quantite * prixUnitaire) / total)) as num;
}

/// Ce qu'une entrée en stock gros écrit : le correctif du produit (stock gros, stock total, PAMP dans `cump`), le LOT créé, le mouvement d'entrée.
typedef StkEntree = ({StkFiche patch, StkFiche avant, StkFiche lot, StkFiche mouvement, num pamp});

/// L'ENTRÉE EN STOCK GROS D'UN LOT (un achat réceptionné) : le magasin est crédité, le lot naît avec son numéro et sa date de péremption, le PAMP est recalculé, un
/// mouvement d'entrée justifié est écrit. Refus nommés : quantité non positive, prix d'achat absent (jamais zéro), numéro de lot absent, lot déjà périmé au jour de
/// l'entrée. Le prix d'achat EN VIGUEUR de la fiche n'est pas touché ici (il est versionné, il se change par sa propre voie).
/// SIGNATURE STABLE : paramètres nommés ci-dessous ; rend [StkEntree].
StkEntree stkEntreeStockGros({
  required StkFiche produit,
  required num quantite,
  required num? prixUnitaire,
  required Object? numeroLot,
  required Object? datePeremption,
  required String justificatif,
  required Iterable<StkFiche> mouvementsExistants,
  required String instant,
  required String utilisateur,
}) {
  final nom = '« ${produit['designation']} »';
  if (quantite <= 0) throw StkRefus('QUANTITE_INVALIDE', '$nom : la quantité reçue doit être strictement positive.', 'Corriger la quantité.');
  if (prixUnitaire == null || prixUnitaire <= 0) {
    throw StkRefus('PRIX_ACHAT_ABSENT', '$nom : une entrée en stock porte son prix d’achat unitaire (un prix absent n’est pas un prix de zéro).', 'Saisir le prix d’achat de la facture ou du bon de livraison.');
  }
  if (_t(numeroLot).isEmpty) throw StkRefus('LOT_ABSENT', '$nom : une entrée en stock porte son numéro de lot.', 'Saisir le numéro de lot lu sur le conditionnement.');
  final jour = _jour(instant);
  final dp = _t(datePeremption);
  if (dp.isNotEmpty && (DateTime.tryParse(dp) == null || _jour(dp).compareTo(jour) < 0)) {
    throw StkRefus('LOT_DEJA_PERIME', '$nom : le lot ${_t(numeroLot)} est déjà périmé, ou sa date de péremption est illisible ($dp).', 'Refuser le lot à la livraison, ou corriger la date (AAAA-MM-JJ).');
  }
  final pamp = stkPampApresEntree(produit, quantite, prixUnitaire);
  final g = _n(produit['stockGros']) + quantite;
  return (
    patch: <String, Object?>{'stockGros': _entier(g), 'stock': _entier(g + _n(produit['stockDetail'])), 'cump': pamp},
    avant: <String, Object?>{'stockGros': produit['stockGros'], 'stock': produit['stock'], 'cump': produit['cump']},
    lot: <String, Object?>{
      'produitId': produit['id'],
      'produit': produit['designation'],
      'numeroLot': _t(numeroLot),
      'datePeremption': dp,
      'quantiteInitiale': quantite,
      'quantiteRestante': quantite,
      'prixAchat': prixUnitaire,
      'dateEntree': jour,
      'origine': justificatif,
      if (_t(produit['emplacement']).isNotEmpty) 'emplacement': produit['emplacement'],
      'statut': 'actif',
    },
    mouvement: <String, Object?>{
      'reference': numeroSuivant('stock.mouvements', date: instant, existants: mouvementsExistants),
      'date': jour,
      'produitId': produit['id'],
      'produit': produit['designation'],
      'type': 'entree',
      'typeLabel': 'Entrée',
      'nature': 'achat',
      'quantite': quantite,
      'stockType': 'gros',
      'justificatif': justificatif,
      'lot': _t(numeroLot),
      if (dp.isNotEmpty) 'peremption': dp,
      'prixUnitaire': prixUnitaire,
      'valeur': _entier(quantite * prixUnitaire.toDouble()),
      'utilisateur': utilisateur,
    },
    pamp: pamp,
  );
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Ajout de la Direction (06/12/2026) : retour d'un client libre (RL-CL-10), dotation du personnel (M10)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le libellé du mouvement de retour d'un client libre, et celui de la dotation du personnel : ce que le journal des mouvements affiche.
const stkLibelleRetourClientLibre = 'Retour client libre';
const stkLibelleDotationPersonnel = 'Dotation personnel M10';

/// RL-CL-10 — LA VALIDATION D'UN BON DE RETOUR D'UN CLIENT LIBRE. Le médicament NON OUVERT réintègre SON LOT D'ORIGINE au stock de détail, et SEULEMENT à la
/// validation du bon : tant que le bon est « à valider », rien ne bouge. Un mouvement « Retour client libre » horodaté par ligne.
/// Le bon : `{id, reference, statutRetour: 'a_valider', lignes: [{produitId, produit, quantite, lot, nonOuvert}]}`.
/// Refus nommés : bon déjà traité (`RETOUR_DEJA_TRAITE`), bon vide, médicament ouvert (`MEDICAMENT_OUVERT` : il ne revient pas en rayon), lot d'origine absent ou
/// inconnu (`LOT_ORIGINE_INCONNU`), lot périmé ou en quarantaine (`LOT_NON_REINTEGRABLE`), article inconnu.
/// SIGNATURE STABLE. Rend le correctif du bon, les mouvements, les correctifs des produits et des lots.
({StkFiche bonPatch, List<StkFiche> mouvements, List<({Object? id, StkFiche patch, StkFiche avant})> produits, List<({Object? id, StkFiche patch, StkFiche avant})> lots}) stkValiderRetourClientLibre({
  required StkFiche bon,
  required Iterable<StkFiche> produits,
  required Iterable<StkFiche> lots,
  required Iterable<StkFiche> mouvementsExistants,
  required String instant,
  required String utilisateur,
}) {
  final ref = _t(bon['reference']).isNotEmpty ? _t(bon['reference']) : _t(bon['id']);
  if (_t(bon['statutRetour']) != 'a_valider') {
    throw StkRefus('RETOUR_DEJA_TRAITE', 'Le bon de retour $ref n’est pas « à valider » : il ne se valide pas une seconde fois.', 'Rien à valider.');
  }
  final lg = [for (final l in _lignes(bon['lignes'])) if (_n(l['quantite']) > 0) l];
  if (lg.isEmpty) throw StkRefus('RETOUR_VIDE', 'Le bon de retour $ref ne porte aucune quantité.', 'Saisir la quantité rendue.');
  final liste = produits.toList(), tousLots = lots.toList();
  final jour = _jour(instant);
  final cibles = <StkFiche>[];
  for (final l in lg) {
    final p = _parId(liste, l['produitId']);
    if (p == null) throw StkRefus('PRODUIT_INCONNU', 'L’article « ${l['produit'] ?? l['produitId']} » n’est pas au référentiel des produits.', 'Restaurer la fiche de l’article.');
    if (l['nonOuvert'] != true) {
      throw StkRefus('MEDICAMENT_OUVERT', '« ${p['designation']} » : seul un médicament NON OUVERT réintègre le stock.', 'Retirer la ligne du bon ; un produit ouvert se déclare aux pertes.');
    }
    final lot = tousLots.where((x) => x['produitId'] == p['id'] && _t(x['numeroLot']) == _t(l['lot']) && _t(l['lot']).isNotEmpty && x['statut'] != 'archive').firstOrNull;
    if (lot == null) {
      throw StkRefus('LOT_ORIGINE_INCONNU', '« ${p['designation']} » : le lot d’origine${_t(l['lot']).isEmpty ? '' : ' ${_t(l['lot'])}'} n’est pas au registre des lots.', 'Porter sur le bon le numéro de lot lu sur la boîte.');
    }
    if (stkLotBloque(lot) || (_vrai(lot['datePeremption']) && _jour(lot['datePeremption']).compareTo(jour) < 0)) {
      throw StkRefus('LOT_NON_REINTEGRABLE', '« ${p['designation']} » : le lot ${lot['numeroLot']} est périmé ou en quarantaine, il ne revient pas en rayon.', 'Déclarer le produit aux pertes.');
    }
    cibles.add(lot);
  }
  final refs = [...mouvementsExistants];
  final mvts = <StkFiche>[];
  final parProduit = <Object?, double>{}, parLot = <Object?, double>{};
  for (final (i, l) in lg.indexed) {
    parProduit[l['produitId']] = (parProduit[l['produitId']] ?? 0) + _n(l['quantite']);
    parLot[cibles[i]['id']] = (parLot[cibles[i]['id']] ?? 0) + _n(l['quantite']);
    final mv = <String, Object?>{
      'reference': numeroSuivant('stock.mouvements', date: instant, existants: refs),
      'date': jour,
      'horodatage': instant,
      'produitId': l['produitId'],
      'produit': _parId(liste, l['produitId'])!['designation'],
      'type': 'entree',
      'typeLabel': stkLibelleRetourClientLibre,
      'nature': 'retour_patient',
      'circuit': 'retour_client_libre',
      'quantite': l['quantite'],
      'stockType': 'detail',
      'justificatif': 'Bon de retour $ref',
      'bonRetourId': bon['id'],
      'lot': cibles[i]['numeroLot'],
      'peremption': cibles[i]['datePeremption'],
      'utilisateur': utilisateur,
    };
    refs.add(mv);
    mvts.add(mv);
  }
  return (
    bonPatch: <String, Object?>{'statutRetour': 'valide', 'validePar': utilisateur, 'valideLe': instant},
    mouvements: mvts,
    produits: [
      for (final e in parProduit.entries)
        () {
          final p = _parId(liste, e.key)!;
          final d = _n(p['stockDetail']) + e.value;
          return (id: p['id'], patch: <String, Object?>{'stockDetail': _entier(d), 'stock': _entier(_n(p['stockGros']) + d)}, avant: <String, Object?>{'stockDetail': p['stockDetail'], 'stock': p['stock']});
        }()
    ],
    lots: [
      for (final e in parLot.entries)
        () {
          final l = _parId(tousLots, e.key)!;
          return (id: l['id'], patch: <String, Object?>{'quantiteRestante': _entier(_n(l['quantiteRestante']) + e.value)}, avant: <String, Object?>{'quantiteRestante': l['quantiteRestante']});
        }()
    ],
  );
}

/// LA SORTIE D'UNE DOTATION DU PERSONNEL (M10 : médicaments délivrés à un agent ou à sa famille, prise en charge interne). Sortie du stock de DÉTAIL dans l'ordre
/// FEFO, comme toute sortie ; VALORISÉE AU PAMP (le coût moyen pondéré de la fiche, à défaut le prix d'achat ; RG-02 : aucune marge) ; un mouvement « Dotation
/// personnel M10 » par lot servi. RG-03 : si le stock de détail ne couvre pas une ligne, RIEN ne sort et le refus nomme l'article.
/// [lignes] : `[{produitId, quantite}]` ; [beneficiaire] : le libellé écrit sur le mouvement (l'agent, ou « famille de … ») ; [justificatif] : la pièce de M10.
/// SIGNATURE STABLE. Rend les mouvements, les correctifs des produits et des lots, les lignes servies (lot par lot, avec leur valeur) et la valeur totale
/// (`null` dès qu'un article n'a ni coût moyen ni prix d'achat : « à valoriser », jamais zéro).
({List<StkFiche> mouvements, List<({Object? id, StkFiche patch, StkFiche avant})> produits, List<({Object? id, StkFiche patch, StkFiche avant})> lots, List<StkFiche> lignes, num? valeur}) stkSortieDotationPersonnel({
  required List<StkFiche> lignes,
  required Iterable<StkFiche> produits,
  required Iterable<StkFiche> lots,
  required Iterable<StkFiche> mouvementsExistants,
  required String beneficiaire,
  required String justificatif,
  required String instant,
  required String utilisateur,
}) {
  if (_t(justificatif).isEmpty) throw const StkRefus('JUSTIFICATIF_ABSENT', 'Toute sortie de stock porte son justificatif.', 'Donner la référence de la prise en charge du personnel.');
  final utiles = [for (final l in lignes) if (_n(l['quantite']) > 0) l];
  if (utiles.isEmpty) throw const StkRefus('DOTATION_VIDE', 'Une dotation porte au moins un article.', 'Ajouter une ligne : article et quantité.');
  final liste = produits.toList();
  final demande = <Object?, double>{};
  for (final l in utiles) {
    final p = _parId(liste, l['produitId']);
    if (p == null) throw StkRefus('PRODUIT_INCONNU', 'L’article « ${l['produit'] ?? l['produitId']} » n’est pas au référentiel des produits.', 'Le choisir dans la liste.');
    demande[p['id']] = (demande[p['id']] ?? 0) + _n(l['quantite']);
  }
  for (final e in demande.entries) {
    final p = _parId(liste, e.key)!;
    if (_n(p['stockDetail']) < e.value) {
      throw StkRefus('STOCK_INSUFFISANT', 'Dotation refusée — stock de la pharmacie insuffisant sur « ${p['designation']} » : ${nombre(p['stockDetail'] ?? 0)} en rayon pour ${nombre(e.value)} demandé(s).',
          'Transférer l’article du magasin vers la pharmacie, ou réduire la quantité.');
    }
  }
  final jour = _jour(instant);
  final refs = [...mouvementsExistants];
  final mvts = <StkFiche>[], servies = <StkFiche>[];
  final restes = {for (final l in lots) l['id']: _n(l['quantiteRestante'])};
  num? total = 0;
  for (final l in utiles) {
    final p = _parId(liste, l['produitId'])!;
    final pamp = p['cump'] is num && (p['cump'] as num) > 0 ? p['cump'] as num : stkPrixAchat(p);
    final vivants = [
      for (final x in lots)
        if (x['produitId'] == p['id']) {...x, 'quantiteRestante': restes[x['id']]}
    ];
    for (final part in stkAllouerFefo(p['id'], _n(l['quantite']), vivants, jour)) {
      if (part.lot != null) restes[part.lot!['id']] = restes[part.lot!['id']]! - part.quantite;
      final valeur = pamp == null ? null : _entier(part.quantite * pamp.toDouble()) as num;
      total = total == null || valeur == null ? null : total + valeur;
      final mv = <String, Object?>{
        'reference': numeroSuivant('stock.mouvements', date: instant, existants: refs),
        'date': jour,
        'horodatage': instant,
        'produitId': p['id'],
        'produit': p['designation'],
        'type': 'sortie',
        'typeLabel': stkLibelleDotationPersonnel,
        'sens': 'sortie',
        'nature': 'dotation_interne',
        'circuit': 'dotation_personnel',
        'destination': beneficiaire,
        'quantite': part.quantite,
        'stockType': 'detail',
        'justificatif': justificatif,
        if (part.lot != null) 'lot': part.lot!['numeroLot'],
        if (part.lot != null) 'peremption': part.lot!['datePeremption'],
        'valorisation': 'pamp',
        'prixUnitaire': pamp,
        'valeur': valeur,
        'utilisateur': utilisateur,
      };
      refs.add(mv);
      mvts.add(mv);
      servies.add({'produitId': p['id'], 'produit': p['designation'], 'unite': p['unite'], 'quantite': part.quantite, if (part.lot != null) 'lot': part.lot!['numeroLot'], 'pamp': pamp, 'valeur': valeur});
    }
  }
  return (
    mouvements: mvts,
    produits: [
      for (final e in demande.entries)
        () {
          final p = _parId(liste, e.key)!;
          final d = _n(p['stockDetail']) - e.value;
          return (id: p['id'], patch: <String, Object?>{'stockDetail': _entier(d), 'stock': _entier(_n(p['stockGros']) + d)}, avant: <String, Object?>{'stockDetail': p['stockDetail'], 'stock': p['stock']});
        }()
    ],
    lots: [
      for (final l in lots)
        if (restes[l['id']] != _n(l['quantiteRestante']))
          (id: l['id'], patch: <String, Object?>{'quantiteRestante': _entier(restes[l['id']]!)}, avant: <String, Object?>{'quantiteRestante': l['quantiteRestante']})
    ],
    lignes: servies,
    valeur: total,
  );
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Compléments de la Direction (06/12/2026, spécification consolidée) : circuit du client, volume cédé au PAMP
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les circuits d'un client de la pharmacie externe.
const stkCircuitsClient = [('particulier', 'Particulier'), ('assure_m9', 'Assuré M9'), ('personnel_m10', 'Personnel M10'), ('client_libre', 'Client libre')];

String stkLibelleCircuitClient(Object? code) {
  for (final x in stkCircuitsClient) {
    if (x.$1 == code) return x.$2;
  }
  return '${code ?? ''}';
}

/// LE CIRCUIT d'une vente ou d'une pièce : « client libre » (sans dossier patient), « personnel M10 » (l'agent ou sa famille, prise en charge interne), « assuré M9 »
/// (une compagnie au dossier), sinon « particulier ». Lu sur ce que la fiche et le patient portent ; l'ordre est celui-ci (un agent assuré relève de M10).
String stkCircuitClient({StkFiche? patient, StkFiche piece = const {}}) {
  if (piece['clientLibre'] == true || piece['venteComptoir'] == true && patient == null) return 'client_libre';
  if (_vrai(piece['priseEnChargePersonnel']) || _vrai(patient?['personnelId'])) return 'personnel_m10';
  if (_vrai(patient?['assureur']) || _vrai(piece['assureur'])) return 'assure_m9';
  return patient == null ? 'client_libre' : 'particulier';
}

/// LE VOLUME CÉDÉ, VALORISÉ AU PAMP : les quantités sorties par vente, dotation et service (pas les pertes), chacune au coût moyen pondéré de son article (à défaut
/// son prix d'achat). Ce n'est PAS un chiffre d'affaires avec marge : RG-02, la cession se fait au prix de revient. Un mouvement dont l'article n'a pas de coût
/// est COMPTÉ à part ([aValoriser]), jamais pris pour zéro en silence.
({num valeur, num quantite, int mouvements, int aValoriser}) stkVolumeCede(Iterable<StkFiche> mouvements, Iterable<StkFiche> produits) {
  final idx = {for (final p in produits) p['id']: p};
  double v = 0, q = 0;
  var n = 0, av = 0;
  for (final m in mouvements) {
    final nat = stkNatureMouvement(m);
    if (nat != 'vente_externe' && nat != 'dotation_interne' && nat != 'sortie_service') continue;
    n++;
    q += _n(m['quantite']);
    final pu = stkPrixAchat(idx[m['produitId']]);
    if (pu == null) {
      av++;
    } else {
      v += _n(m['quantite']) * pu;
    }
  }
  return (valeur: _entier(v) as num, quantite: _entier(q) as num, mouvements: n, aValoriser: av);
}

/// LES TOTAUX DU SUIVI DES VENTES (spécification consolidée) : volume brut au PAMP, part de l'assureur, part de l'assuré, pris en charge M10 (la part que la clinique
/// supporte pour son personnel). [circuit] : `particulier`, `assure_m9`, `personnel_m10`, `client_libre`, ou vide (tous). Chaque ligne porte le circuit de SA pièce
/// dans `_circuit` (posé par l'appelant avec [stkCircuitClient]).
({num volumeBrut, num partAssureur, num partAssure, num prisEnChargeM10, int lignes, int sansCout}) stkTotauxSuiviVentes(Iterable<StkFiche> lignesFacture, Iterable<StkFiche> produits, {String circuit = ''}) {
  final idx = {for (final p in produits) p['id']: p};
  double brut = 0;
  num ass = 0, pat = 0, m10 = 0;
  var n = 0, sans = 0;
  for (final l in lignesFacture) {
    if (!_vrai(l['produitId'])) continue;
    if (circuit.isNotEmpty && _t(l['_circuit']) != circuit) continue;
    n++;
    final pu = stkPrixAchat(idx[l['produitId']]);
    if (pu == null) {
      sans++;
    } else {
      brut += _n(l['quantite']) * pu;
    }
    ass += l['partAssureur'] is num ? l['partAssureur'] as num : 0;
    pat += l['partPatient'] is num ? l['partPatient'] as num : 0;
    m10 += l['partPersonnel'] is num ? l['partPersonnel'] as num : 0;
  }
  return (volumeBrut: _entier(brut) as num, partAssureur: ass, partAssure: pat, prisEnChargeM10: m10, lignes: n, sansCout: sans);
}
