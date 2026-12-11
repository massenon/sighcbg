/// LOGISTIQUE : « Retours fournisseurs », « Demandes des services », « Kits d'urgence », « Rappels de lots » (lot 2 des écrans décidés par la Direction le
/// 08/12/2026 ; fiche : `docs/suivi/LOTS-ECRANS-2026-12-08.md`, RD-L2-01 à 04).
///
///  * Retours fournisseurs : un retour (périmé, non conforme, rappel…) se PRÉPARE, s'EXPÉDIE (la sortie de stock est un mouvement du journal, RG-03 : jamais un stock
///    négatif, le refus nomme l'article), attend l'AVOIR du fournisseur, puis se CLÔT. La valeur à recouvrer est celle des retours expédiés sans avoir.
///  * Demandes des services : ce sont les DOTATIONS de la pharmacie interne (collection `dotations`), LUES ; aucun second registre. Le visa du chef de service (geste
///    `viser_service`, paramètre `validations.visaChefService`) précède la délivrance quand il est actif ; le service RÉCEPTIONNE ce qui lui a été servi.
///  * Kits d'urgence : un kit (lieu, composition de RÉFÉRENCE du type de kit adoptée le 09/12/2026, VM-25, `kits_composition.dart` ; à défaut saisie au kit) se CONTRÔLE à une périodicité réglée (proposition à
///    valider par le pharmacien) ; un contrôle non conforme se RÉASSORTIT par une demande des services (une dotation), jamais par une écriture de stock directe.
///  * Rappels de lots : un rappel nomme un produit et ses numéros de lot ; BLOQUER met en quarantaine les lots en stock (règle `stkBloquerLot`) ; RETIRER prépare le
///    retour fournisseur ; la liste des bénéficiaires (dispensations du lot) est un accès RÉSERVÉ, jamais écrite dans une notification.
///
/// Fonctions PURES ; un refus se nomme (code, motif, geste).
library;

import '../format/format_fr.dart' show nombre;
import '../hospitalisation/hos_passerelles.dart' show RefusHosMat;
import 'stock_v2.dart' show stkLotBloque, stkStatutDotation;
import '../validation/visa_service.dart' show visaServiceAUnChef;
import 'kits_composition.dart' show kitCleLigne;

typedef FicheLog = Map<String, Object?>;

String _t(Object? v) => '${v ?? ''}'.trim();
bool _archive(FicheLog f) => f['statut'] == 'archive' || f['archive'] == true;
double? _nb(Object? v) => v is num ? v.toDouble() : double.tryParse(_t(v).replaceAll(',', '.').replaceAll(' ', ''));
double _n(Object? v) => _nb(v) ?? 0;
String _jour(Object? v) {
  final s = _t(v);
  return s.length >= 10 ? s.substring(0, 10) : s;
}

List<FicheLog> _lignes(Object? v) => [for (final x in (v is List ? v : const [])) if (x is Map) x.cast<String, Object?>()];

// ---------------------------------------------------------------------------------------------------------------------------------------------
// PARAMÈTRES (définitions, graines et sources dans `parametres/definitions_lot3.dart`)
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String cleRtfMotifs = 'listes.m7.motifsRetourFournisseur';
const String cleDemUrgences = 'listes.m6.urgencesDemandeService';
const String cleKitLieux = 'listes.m6.lieuxKitsUrgence';
const String cleKitControleJours = 'stock.kitsUrgenceControleJours';
const String cleRalSources = 'listes.m6.sourcesRappelLot';

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 1. RETOURS FOURNISSEURS
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String rtfPrepare = 'prepare';
const String rtfExpedie = 'expedie';
const String rtfAvoir = 'avoir_recu';
const String rtfClos = 'clos';

const List<({String code, String libelle})> rtfStatuts = [
  (code: rtfPrepare, libelle: 'Préparé'),
  (code: rtfExpedie, libelle: 'Expédié'),
  (code: rtfAvoir, libelle: 'Avoir reçu'),
  (code: rtfClos, libelle: 'Clos'),
];

String rtfLibelleStatut(String c) => rtfStatuts.where((e) => e.code == c).map((e) => e.libelle).firstOrNull ?? c;

/// L'ÉTAT d'un retour, lu de ses dates : clos, avoir reçu, expédié, sinon préparé.
String rtfEtat(FicheLog r) {
  if (_t(r['closLe']).isNotEmpty) return rtfClos;
  if (_t(r['avoirLe']).isNotEmpty) return rtfAvoir;
  if (_t(r['expedieLe']).isNotEmpty) return rtfExpedie;
  return rtfPrepare;
}

/// La valeur d'un retour : celle qu'il porte (quantité × coût moyen au moment de la préparation).
double rtfValeur(FicheLog r) => _n(r['valeur']);

/// LA VALEUR À RECOUVRER : les retours expédiés (non archivés) dont l'avoir n'est pas encore reçu.
double rtfValeurARecouvrer(Iterable<FicheLog> retours) => retours.fold(0.0, (a, r) => !_archive(r) && rtfEtat(r) == rtfExpedie ? a + rtfValeur(r) : a);

/// Le refus d'une SAISIE de retour, ou `null` : fournisseur, motif, produit et lot connus (le lot est celui du produit), quantité positive, au plus le reste du lot (RG-03).
RefusHosMat? rtfRefusSaisie({required String fournisseur, required String motif, required FicheLog? produit, required FicheLog? lot, required Object? quantite}) {
  if (fournisseur.trim().isEmpty) return const RefusHosMat('RTF_FOURNISSEUR_REQUIS', 'Le retour ne nomme pas le fournisseur.', 'Choisir le fournisseur.');
  if (motif.trim().isEmpty) return const RefusHosMat('RTF_MOTIF_REQUIS', 'Le retour ne porte pas son motif.', 'Choisir le motif du retour.');
  if (produit == null) return const RefusHosMat('RTF_PRODUIT_INCONNU', 'L’article n’est pas au référentiel des produits.', 'Choisir l’article dans la liste.');
  if (lot == null || _t(lot['produitId']) != _t(produit['id'])) {
    return const RefusHosMat('RTF_LOT_INCONNU', 'Le lot n’est pas un lot de cet article.', 'Choisir un lot de l’article retourné.');
  }
  final q = _nb(quantite);
  if (q == null || q <= 0) return const RefusHosMat('RTF_QUANTITE', 'La quantité retournée doit être un nombre positif.', 'Saisir la quantité.');
  final reste = _n(lot['quantiteRestante']);
  if (q > reste) {
    return RefusHosMat('RG03_STOCK_NEGATIF', '${_t(produit['designation'])} : ${nombre(q)} à retourner, ${nombre(reste)} au lot ${_t(lot['numeroLot'])}. Le stock ne peut pas devenir négatif.',
        'Réduire la quantité au reste du lot.');
  }
  return null;
}

/// LA SORTIE DE STOCK d'un retour EXPÉDIÉ : le mouvement « sortie » du magasin (gros), le correctif du produit et celui du lot. Refus nommés : retour déjà parti,
/// produit ou lot disparu, stock du magasin ou du lot insuffisant (RG-03, l'article nommé). [reference] : le numéro du mouvement (série `stock.mouvements`).
({RefusHosMat? refus, FicheLog produitPatch, FicheLog lotPatch, FicheLog mouvement}) rtfSortieStock(FicheLog retour,
    {required FicheLog? produit, required FicheLog? lot, required String date, required String utilisateur, required String reference}) {
  ({RefusHosMat? refus, FicheLog produitPatch, FicheLog lotPatch, FicheLog mouvement}) non(RefusHosMat r) => (refus: r, produitPatch: const {}, lotPatch: const {}, mouvement: const {});
  if (rtfEtat(retour) != rtfPrepare) return non(const RefusHosMat('RTF_DEJA_EXPEDIE', 'Ce retour est déjà parti.', 'Aucun geste : attendre l’avoir du fournisseur.'));
  if (produit == null || lot == null) return non(const RefusHosMat('RTF_LOT_INCONNU', 'L’article ou le lot du retour n’est plus au stock.', 'Archiver ce retour et en préparer un nouveau.'));
  final q = _n(retour['quantite']);
  final gros = _n(produit['stockGros'] ?? produit['stock']);
  final reste = _n(lot['quantiteRestante']);
  if (q > gros || q > reste) {
    return non(RefusHosMat('RG03_STOCK_NEGATIF',
        '${_t(produit['designation'])} : ${nombre(q)} à sortir, ${nombre(gros)} au magasin et ${nombre(reste)} au lot ${_t(lot['numeroLot'])}. Le stock ne peut pas devenir négatif.',
        'Corriger la quantité du retour, ou régulariser le stock par un inventaire.'));
  }
  final cump = _n(produit['cump']);
  return (
    refus: null,
    produitPatch: {'stock': _n(produit['stock']) - q, if (produit['stockGros'] != null) 'stockGros': gros - q},
    lotPatch: {'quantiteRestante': reste - q},
    mouvement: {
      'reference': reference,
      'date': date,
      'produitId': produit['id'],
      'produit': produit['designation'],
      'unite': produit['unite'],
      'type': 'sortie',
      'typeLabel': 'Sortie — retour fournisseur',
      'sens': 'sortie',
      'quantite': q,
      'stockType': 'gros',
      'lot': lot['numeroLot'],
      'valeur': q * cump,
      'cump': cump,
      'justificatif': 'Retour fournisseur ${_t(retour['numero'])}',
      'retourId': retour['id'],
      'utilisateur': utilisateur,
    }
  );
}

/// Le refus d'enregistrer l'AVOIR du fournisseur, ou `null` : retour expédié, référence écrite, montant lisible et non négatif.
RefusHosMat? rtfRefusAvoir(FicheLog r, {required String reference, required Object? montant}) {
  if (rtfEtat(r) != rtfExpedie) {
    return RefusHosMat('RTF_ETAT', 'L’avoir se reçoit sur un retour « ${rtfLibelleStatut(rtfExpedie)} ».', rtfEtat(r) == rtfPrepare ? 'Expédier le retour d’abord.' : 'L’avoir est déjà reçu.');
  }
  if (reference.trim().isEmpty) return const RefusHosMat('RTF_AVOIR_REFERENCE', 'L’avoir du fournisseur n’est pas référencé.', 'Écrire le numéro de l’avoir.');
  final m = _nb(montant);
  if (m == null || m < 0) return const RefusHosMat('RTF_AVOIR_MONTANT', 'Le montant de l’avoir doit être un nombre positif ou nul.', 'Saisir le montant de l’avoir.');
  return null;
}

/// Le refus de CLORE, ou `null` : l'avoir est reçu.
RefusHosMat? rtfRefusClore(FicheLog r) => rtfEtat(r) == rtfAvoir
    ? null
    : RefusHosMat('RTF_ETAT', 'Un retour se clôt quand l’avoir du fournisseur est reçu.', rtfEtat(r) == rtfClos ? 'Le retour est déjà clos.' : 'Enregistrer l’avoir d’abord.');

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 2. DEMANDES DES SERVICES (les dotations, lues)
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String demAViser = 'a_viser';
const String demADelivrer = 'a_delivrer';
const String demServie = 'servie';
const String demRecue = 'recue';
const String demAnnulee = 'annulee';

const List<({String code, String libelle})> demStatuts = [
  (code: demAViser, libelle: 'À viser'),
  (code: demADelivrer, libelle: 'À délivrer'),
  (code: demServie, libelle: 'Servie, à réceptionner'),
  (code: demRecue, libelle: 'Réceptionnée'),
  (code: demAnnulee, libelle: 'Annulée'),
];

String demLibelleStatut(String c) => demStatuts.where((e) => e.code == c).map((e) => e.libelle).firstOrNull ?? c;

/// LE VISA D'UNE DEMANDE DES SERVICES EST-IL REQUIS ? K7 (Direction, 09/12/2026) : tant qu'AUCUN chef n'est nommé pour le service de la demande (VD-12 : la clinique les
/// nomme à l'installation), PAS de visa : la pharmacie délivre directement, rien n'est « à viser ». Dès qu'un chef est nommé pour CE service à la [date] (désignation datée de
/// « Organisation & organigramme », à défaut poste de chef de l'organigramme), le visa s'active pour ses demandes. Une demande sans service n'en exige pas.
bool demVisaRequis(FicheLog d,
        {required String date, Iterable<FicheLog> services = const [], Iterable<FicheLog> personnel = const [], Iterable<FicheLog> postes = const []}) =>
    visaServiceAUnChef(_t(d['service']), date: date, services: services, personnel: personnel, postes: postes);

/// L'ÉTAT d'une demande (dotation), LU : annulée ; en attente → « à viser » quand le visa est actif (pour cette demande : [demVisaRequis]) et absent, sinon « à délivrer » ; servie (ou imputée, ou facturée)
/// → « réceptionnée » quand le service l'a confirmée, sinon « servie, à réceptionner ».
String demEtat(FicheLog d, Iterable<FicheLog> dispensations, {required bool visaActif}) {
  final s = stkStatutDotation(d, dispensations);
  if (s == 'annule') return demAnnulee;
  if (s == 'en_attente') return visaActif && _t(d['viseLe']).isEmpty ? demAViser : demADelivrer;
  return _t(d['recuLe']).isNotEmpty ? demRecue : demServie;
}

/// Le refus de VISER, ou `null` : demande en attente, pas encore visée.
RefusHosMat? demRefusViser(FicheLog d, String etat) {
  if (_t(d['viseLe']).isNotEmpty) return const RefusHosMat('DEMANDE_DEJA_VISEE', 'Cette demande est déjà visée.', 'Aucun geste.');
  if (etat != demAViser && etat != demADelivrer) return const RefusHosMat('DEMANDE_NON_EN_ATTENTE', 'Seule une demande en attente se vise.', 'Aucun geste : elle est servie ou annulée.');
  return null;
}

/// Le refus de DÉLIVRER, ou `null` : la demande est « à délivrer » (visée quand le visa est actif).
RefusHosMat? demRefusDelivrer(String etat) => switch (etat) {
      demADelivrer => null,
      demAViser => const RefusHosMat('DEMANDE_NON_VISEE', 'Le visa du chef de service est exigé avant la délivrance.', 'Faire viser la demande par le chef du service.'),
      _ => const RefusHosMat('DEMANDE_NON_EN_ATTENTE', 'Cette demande n’attend plus de délivrance.', 'Aucun geste.'),
    };

/// Le refus de RÉCEPTIONNER, ou `null` : la demande est servie et pas encore réceptionnée.
RefusHosMat? demRefusReceptionner(String etat) => switch (etat) {
      demServie => null,
      demRecue => const RefusHosMat('DEMANDE_DEJA_RECUE', 'Cette demande est déjà réceptionnée.', 'Aucun geste.'),
      _ => const RefusHosMat('DEMANDE_NON_SERVIE', 'Une demande se réceptionne quand la pharmacie l’a servie.', 'Attendre la délivrance.'),
    };

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 3. KITS D'URGENCE
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String kitConforme = 'conforme';
const String kitNonConforme = 'non_conforme';
const String kitJamaisControle = 'jamais_controle';

const List<({String code, String libelle})> kitStatuts = [
  (code: kitConforme, libelle: 'Conforme'),
  (code: kitNonConforme, libelle: 'Non conforme'),
  (code: kitJamaisControle, libelle: 'Jamais contrôlé'),
];

String kitLibelleStatut(String c) => kitStatuts.where((e) => e.code == c).map((e) => e.libelle).firstOrNull ?? c;

/// Les contrôles d'un kit, du plus ancien au plus récent.
List<FicheLog> kitControles(FicheLog kit) => _lignes(kit['controles'])..sort((a, b) => _t(a['date']).compareTo(_t(b['date'])));

/// Le DERNIER contrôle, ou `null`.
FicheLog? kitDernierControle(FicheLog kit) => kitControles(kit).lastOrNull;

/// L'ÉTAT d'un kit : celui de son dernier contrôle (un réassort servi depuis le rend conforme), « jamais contrôlé » sans contrôle.
String kitEtat(FicheLog kit) {
  final d = kitDernierControle(kit);
  if (d == null) return kitJamaisControle;
  return _lignes(d['manquants']).isEmpty || _t(kit['reassortServiLe']).compareTo(_t(d['date'])) >= 0 ? kitConforme : kitNonConforme;
}

/// Le contrôle est-il EN RETARD au [jour] : jamais contrôlé, ou dernier contrôle plus vieux que [delaiJours].
bool kitEnRetard(FicheLog kit, {required String jour, required int delaiJours}) {
  if (_archive(kit)) return false;
  final d = kitDernierControle(kit);
  if (d == null) return true;
  final c = DateTime.tryParse(_jour(d['date'])), j = DateTime.tryParse(jour);
  return c != null && j != null && j.difference(c).inDays > delaiJours;
}

/// Le refus d'un KIT (création), ou `null` : nom, lieu, au moins une ligne, chaque ligne un article et une quantité positive, un article une seule fois.
RefusHosMat? kitRefusKit({required String nom, required String lieu, required List<FicheLog> composition}) {
  if (nom.trim().isEmpty) return const RefusHosMat('KIT_NOM_REQUIS', 'Le kit n’est pas nommé.', 'Nommer le kit.');
  if (lieu.trim().isEmpty) return const RefusHosMat('KIT_LIEU_REQUIS', 'Le kit ne dit pas où il est rangé.', 'Choisir le lieu.');
  if (composition.isEmpty) return const RefusHosMat('KIT_COMPOSITION_VIDE', 'Le kit ne porte aucun article.', 'Saisir la composition (à fournir par le pharmacien).');
  final vus = <String>{};
  for (final l in composition) {
    // M (09/12/2026, VM-25) : une ligne de la composition de référence qui n'est pas au référentiel produits garde son libellé et son CODE (`kitCleLigne`).
    if (_t(l['produitId']).isEmpty && _t(l['code']).isEmpty) return const RefusHosMat('KIT_ARTICLE_INCONNU', 'Une ligne ne nomme pas d’article.', 'Choisir l’article.');
    final q = _nb(l['quantite']);
    if (q == null || q <= 0) return RefusHosMat('KIT_QUANTITE', 'La quantité de « ${_t(l['produit'])} » doit être positive.', 'Corriger la quantité.');
    if (!vus.add(kitCleLigne(l))) return RefusHosMat('KIT_ARTICLE_DOUBLE', '« ${_t(l['produit'])} » figure deux fois dans le kit.', 'Regrouper la quantité sur une ligne.');
  }
  return null;
}

/// LE CONTRÔLE d'un kit : les articles [manquants] (identifiants de la composition), daté et signé. Refus nommé : un manquant hors de la composition.
({RefusHosMat? refus, FicheLog controle}) kitControler(FicheLog kit, {required List<String> manquants, required String date, required String par, String observation = ''}) {
  final comp = {for (final l in _lignes(kit['composition'])) _t(l['produitId']): l};
  final hors = [for (final m in manquants) if (!comp.containsKey(m)) m];
  if (hors.isNotEmpty) return (refus: RefusHosMat('KIT_MANQUANT_HORS_COMPOSITION', 'Un article signalé manquant n’est pas dans la composition : ${hors.join(', ')}.', 'Choisir parmi la composition.'), controle: const {});
  return (
    refus: null,
    controle: {
      'date': date,
      'par': par,
      'manquants': [
        for (final m in manquants) {'produitId': comp[m]!['produitId'], 'produit': comp[m]!['produit'], 'quantite': comp[m]!['quantite']}
      ],
      if (observation.trim().isNotEmpty) 'observation': observation.trim(),
    }
  );
}

/// Les LIGNES DU RÉASSORT d'un kit non conforme (la demande des services qui le complète) : les manquants du dernier contrôle, à la quantité de la composition.
List<FicheLog> kitLignesReassort(FicheLog kit) => [
      for (final l in _lignes(kitDernierControle(kit)?['manquants'])) {'produitId': l['produitId'], 'produit': l['produit'], 'quantite': l['quantite']}
    ];

/// Le refus de RÉASSORTIR, ou `null` : kit non conforme, aucun réassort déjà demandé pour ce contrôle.
RefusHosMat? kitRefusReassortir(FicheLog kit) {
  if (kitEtat(kit) != kitNonConforme) return const RefusHosMat('KIT_CONFORME', 'Le kit est conforme (ou jamais contrôlé) : rien à réassortir.', 'Contrôler le kit d’abord.');
  final d = kitDernierControle(kit)!;
  if (_t(kit['reassortPourControle']) == _t(d['date'])) {
    return const RefusHosMat('KIT_REASSORT_DEJA_DEMANDE', 'Le réassort de ce contrôle est déjà demandé à la pharmacie.', 'Suivre la demande à « Demandes des services ».');
  }
  return null;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 4. RAPPELS DE LOTS
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String ralDeclare = 'declare';
const String ralBloque = 'bloque';
const String ralRetire = 'retire';
const String ralClos = 'clos';

const List<({String code, String libelle})> ralStatuts = [
  (code: ralDeclare, libelle: 'Déclaré'),
  (code: ralBloque, libelle: 'Lots bloqués'),
  (code: ralRetire, libelle: 'Retiré du stock'),
  (code: ralClos, libelle: 'Clos'),
];

String ralLibelleStatut(String c) => ralStatuts.where((e) => e.code == c).map((e) => e.libelle).firstOrNull ?? c;

/// Les numéros de lot d'un rappel (liste, ou texte séparé par « ; » ou « , »).
List<String> ralNumeros(FicheLog r) {
  final v = r['lots'];
  final brut = v is List ? [for (final x in v) '$x'] : _t(v).split(RegExp('[;,]'));
  return [for (final x in brut) if (x.trim().isNotEmpty) x.trim()];
}

/// Les lots EN STOCK visés par le rappel : même produit, numéro rappelé, non archivés.
List<FicheLog> ralLotsVises(FicheLog r, Iterable<FicheLog> lots) {
  final nums = ralNumeros(r).map((x) => x.toLowerCase()).toSet();
  return [for (final l in lots) if (!_archive(l) && _t(l['produitId']) == _t(r['produitId']) && nums.contains(_t(l['numeroLot']).toLowerCase())) l];
}

/// L'ÉTAT d'un rappel : clos, retiré, « lots bloqués » quand tous les lots visés en stock sont en quarantaine (au moins un), sinon déclaré.
String ralEtat(FicheLog r, Iterable<FicheLog> lots) {
  if (_t(r['closLe']).isNotEmpty) return ralClos;
  if (_t(r['retireLe']).isNotEmpty) return ralRetire;
  final v = ralLotsVises(r, lots);
  return v.isNotEmpty && v.every(stkLotBloque) ? ralBloque : ralDeclare;
}

/// Les UNITÉS BLOQUÉES par un rappel : le reste des lots visés en quarantaine.
double ralUnitesBloquees(FicheLog r, Iterable<FicheLog> lots) => ralLotsVises(r, lots).where(stkLotBloque).fold(0.0, (a, l) => a + _n(l['quantiteRestante']));

/// Le refus d'une DÉCLARATION, ou `null` : produit, au moins un numéro de lot, source, motif, date ni vide ni future.
RefusHosMat? ralRefusSaisie(FicheLog r, {required String jour}) {
  if (_t(r['produitId']).isEmpty) return const RefusHosMat('RAPPEL_PRODUIT_REQUIS', 'Le rappel ne nomme pas l’article.', 'Choisir l’article rappelé.');
  if (ralNumeros(r).isEmpty) return const RefusHosMat('RAPPEL_LOTS_REQUIS', 'Le rappel ne nomme aucun numéro de lot.', 'Écrire les numéros de lot rappelés (séparés par « ; »).');
  if (_t(r['source']).isEmpty) return const RefusHosMat('RAPPEL_SOURCE_REQUISE', 'La source du rappel n’est pas dite.', 'Choisir la source (fabricant, autorité, fournisseur…).');
  if (_t(r['motif']).isEmpty) return const RefusHosMat('RAPPEL_MOTIF_REQUIS', 'Le rappel ne porte pas son motif.', 'Écrire le motif du rappel.');
  final d = _jour(r['dateRappel']);
  if (d.isEmpty || d.compareTo(jour) > 0) return const RefusHosMat('RAPPEL_DATE', 'La date du rappel est vide ou future.', 'Corriger la date du rappel.');
  return null;
}

/// Le refus de BLOQUER les lots (geste réservé), ou `null` : rappel ni clos ni retiré, au moins un lot visé en stock, au moins un non encore bloqué.
RefusHosMat? ralRefusBloquer(FicheLog r, Iterable<FicheLog> lots) {
  final e = ralEtat(r, lots);
  if (e == ralClos || e == ralRetire) return const RefusHosMat('RAPPEL_ETAT', 'Ce rappel est déjà retiré ou clos.', 'Aucun geste.');
  final v = ralLotsVises(r, lots);
  if (v.isEmpty) return const RefusHosMat('RAPPEL_AUCUN_LOT_EN_STOCK', 'Aucun lot rappelé n’est au stock de la clinique.', 'Vérifier les numéros, puis clore le rappel avec ce constat.');
  if (v.every(stkLotBloque)) return const RefusHosMat('RAPPEL_DEJA_BLOQUE', 'Tous les lots rappelés sont déjà en quarantaine.', 'Retirer du stock, ou clore.');
  return null;
}

/// Le refus de RETIRER DU STOCK (préparer le retour au fournisseur), ou `null` : lots bloqués, rien encore retiré, du stock restant.
RefusHosMat? ralRefusRetirer(FicheLog r, Iterable<FicheLog> lots) {
  final e = ralEtat(r, lots);
  if (e != ralBloque) return RefusHosMat('RAPPEL_ETAT', 'On retire du stock un rappel dont les lots sont bloqués.', e == ralDeclare ? 'Bloquer les lots d’abord.' : 'Aucun geste.');
  if (ralUnitesBloquees(r, lots) <= 0) return const RefusHosMat('RAPPEL_RIEN_A_RETIRER', 'Les lots bloqués n’ont plus de stock.', 'Clore le rappel.');
  return null;
}

/// Le refus de CLORE, ou `null` : pas déjà clos, conclusion écrite ; tant qu'un lot visé a du stock non retiré, la clôture est refusée.
RefusHosMat? ralRefusClore(FicheLog r, Iterable<FicheLog> lots, {required String conclusion}) {
  if (_t(r['closLe']).isNotEmpty) return const RefusHosMat('RAPPEL_DEJA_CLOS', 'Ce rappel est déjà clos.', 'Aucun geste.');
  if (conclusion.trim().isEmpty) return const RefusHosMat('RAPPEL_CONCLUSION_REQUISE', 'La clôture d’un rappel porte sa conclusion.', 'Écrire la conclusion (lots retournés, détruits, aucun en stock…).');
  if (_t(r['retireLe']).isEmpty && ralLotsVises(r, lots).any((l) => _n(l['quantiteRestante']) > 0)) {
    return const RefusHosMat('RAPPEL_STOCK_RESTANT', 'Un lot rappelé a encore du stock.', 'Bloquer puis retirer du stock avant de clore.');
  }
  return null;
}

/// LES BÉNÉFICIAIRES d'un rappel (accès RÉSERVÉ) : les lignes de dispensation du même produit et d'un lot rappelé — dossier, patient, date, quantité, pièce.
List<FicheLog> ralBeneficiaires(FicheLog r, Iterable<FicheLog> dispensations) {
  final nums = ralNumeros(r).map((x) => x.toLowerCase()).toSet();
  return [
    for (final d in dispensations)
      if (!_archive(d))
        for (final l in _lignes(d['lignes']))
          if (_t(l['produitId']) == _t(r['produitId']) && nums.contains(_t(l['lot']).toLowerCase()))
            {'reference': d['reference'], 'date': d['date'], 'patientCode': d['patientCode'], 'patient': d['patient'], 'service': d['service'], 'lot': l['lot'], 'quantite': l['quantite']}
  ];
}
