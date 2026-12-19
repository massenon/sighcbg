/// LES AXES DE LECTURE DU REGISTRE DES FACTURES (Direction, 06/12/2026) : le SERVICE, le CAISSIER, le type de vente, le statut du règlement, le statut fiscal, le mode de
/// règlement et le type de prestation d'une facture, tels que l'écran « Factures » et le module Assurances les FILTRENT, puis les totaux recalculés sur ce qui reste.
///
/// Rien n'est écrit : tout se DÉRIVE à la lecture, d'après la pièce, ses lignes, ses versements et les référentiels de la clinique.
///  - LE SERVICE d'une LIGNE ([LecteurFactures.serviceDeLigne]) : ce que la ligne porte (`serviceLigne`, posé à l'émission, puis `secteur` ou `service`), sinon le secteur de
///    l'acte au catalogue (par son code, puis par son libellé), sinon le service du séjour (hospitalisation), la spécialité de la consultation d'origine, le secteur de la
///    nature de la facture, enfin le secteur de recette de la catégorie (vocabulaire arrêté `groupesPrestation` : une analyse relève du laboratoire, un produit de la
///    pharmacie, un examen d'imagerie de l'imagerie). Aucune liste de services n'est écrite ici ; ce qui ne se déduit pas reste VIDE (« non renseigné »), jamais deviné.
///  - LE CAISSIER d'un versement ([LecteurFactures.caissierDuVersement]) : `encaissePar` (posé à l'encaissement depuis le 06/12/2026), sinon l'auteur de la pièce de caisse
///    (`caissier`), sinon l'auteur de la session de caisse du versement ; une facture d'avant les versements se lit par ses lignes réglées (`payePar`) et son dernier
///    règlement. Inconnu : vide (« non renseigné »).
library;

import '../format/js.dart' show nombreOuZero;
import '../format/recherche.dart';
import '../stock/points.dart' show groupesPrestation;
import 'prise_en_charge_personnel.dart' show montantImputeDeLaPiece;
import 'versements.dart';

/// Le libellé d'un axe qui ne se déduit pas (service d'une ligne, caissier d'un ancien versement) : dit à l'écran, jamais deviné.
const String libelleAxeNonRenseigne = 'Non renseigné';

/// La clé de filtre d'un axe non renseigné (une valeur vide voudrait dire « tous »).
const String cleAxeNonRenseigne = '~';

/// Le champ posé sur chaque ligne d'une NOUVELLE facture : le service de la ligne, figé à l'émission. Distinct de `service` et de `secteur`, que la cascade de prise en
/// charge lit (« service exécutant ») : le poser ne change aucune répartition.
const String champServiceLigne = 'serviceLigne';

/// Les champs posés sur chaque versement à l'encaissement : le nom et l'identifiant de l'agent connecté.
const String champEncaissePar = 'encaissePar';
const String champEncaisseParId = 'encaisseParId';

const String typeVenteComptant = 'comptant';
const String typeVenteAssurance = 'assurance';

/// Le filtre « Particulier » de l'axe compagnie : les factures sans assureur.
const String filtreParticulier = '-';

/// Les statuts du règlement d'une facture, dans l'ordre du filtre : (code, libellé).
const List<(String, String)> statutsReglementFacture = [
  ('soldee', 'Réglée'),
  ('partielle', 'Partielle'),
  ('impayee', 'Impayée'),
  ('avoir', 'Avoir'),
  // Passe d'intégration (06/12/2026, M10) : une pièce dont le personnel est pris en charge à 100 % n'est jamais « Impayée » ni en reliquat.
  ('prise_en_charge', 'Pris en charge (100 %)'),
];

/// Les statuts fiscaux d'une facture, dans l'ordre du filtre : (code, libellé).
const List<(String, String)> statutsFiscauxFacture = [
  ('normalisee', 'Normalisée'),
  ('en_attente', 'En attente'),
  ('simple', 'Facture simple'),
  ('sans_objet', 'Sans objet'),
];

bool _vide(Object? v) => v == null || '$v'.trim().isEmpty || '$v' == 'null';
String _t(Object? v) => _vide(v) ? '' : '$v'.trim();
double _n(Object? v) => nombreOuZero(v);

/// Le type de vente : « assurance » dès qu'une compagnie porte une part de la pièce, sinon « comptant ».
String typeVenteDeFacture(Map<String, Object?> f) => !_vide(f['assureur']) ? typeVenteAssurance : typeVenteComptant;

/// Le statut du règlement : « avoir » pour une pièce contre-passée par un avoir (`avoirIds`, `montantAvoirs`) ; sinon le statut de la pièce.
String statutReglementDeFacture(Map<String, Object?> f) {
  final avoirs = f['avoirIds'];
  if ((avoirs is List && avoirs.isNotEmpty) || _n(f['montantAvoirs']) > 0) return 'avoir';
  // LA PIÈCE 100 % PERSONNEL (Direction, 06/12/2026) : rien n'est imputé au patient (`montantImputeDeLaPiece` nul) : « Pris en charge (100 %) », avant toute lecture du paiement.
  if (f['priseEnChargePersonnel'] == true && montantImputeDeLaPiece(f) <= 0) return 'prise_en_charge';
  final s = _t(f['statutPaiement']);
  if (s.isNotEmpty) return s;
  if (_n(f['reliquat']) <= 0 && _n(f['montantPaye']) > 0) return 'soldee';
  return _n(f['montantPaye']) > 0 ? 'partielle' : 'impayee';
}

/// Le statut fiscal : « normalisée » avec un numéro rendu par le dispositif, « en attente » tant que la pièce relève du registre fiscal sans être normalisée,
/// « facture simple » quand elle n'en relève pas (pro-forma, pièce émise MECeF fermé : aucun `statutMecef`).
String statutFiscalDeFacture(Map<String, Object?> f) {
  final s = _t(f['statutMecef']);
  if (f['proforma'] == true || s.isEmpty) return 'simple';
  // Une pièce JAMAIS normalisée puis annulée est « Sans objet » (Direction, 06/12/2026) : elle ne relève plus du registre fiscal, elle n'attend rien.
  if (s == 'sans_objet') return 'sans_objet';
  return s == 'valide' ? 'normalisee' : 'en_attente';
}

/// Les catégories de prestation des lignes d'une facture.
Set<String> prestationsDeFacture(Map<String, Object?> f) => {
      for (final l in (f['lignes'] as List? ?? const []))
        if (l is Map && !_vide(l['categorie'])) '${l['categorie']}'
    };

/// Les référentiels que la lecture consulte : rien d'autre ne décide du service ou du caissier.
class ReferentielsFactures {
  const ReferentielsFactures({
    this.actes = const [],
    this.naturesFacture = const [],
    this.consultations = const [],
    this.admissions = const [],
    this.versements = const [],
    this.sessionsCaisse = const [],
  });

  /// Le catalogue des actes (`code`, `libelle`, `secteur`).
  final Iterable<Map<String, Object?>> actes;

  /// Les natures de facture (`libelle`, `secteur`).
  final Iterable<Map<String, Object?>> naturesFacture;

  /// Les consultations (`id`, `specialiteLibelle`, `type`).
  final Iterable<Map<String, Object?>> consultations;

  /// Les séjours (`id`, `factureId`, `service`).
  final Iterable<Map<String, Object?>> admissions;

  /// Le journal des versements.
  final Iterable<Map<String, Object?>> versements;

  /// Les sessions de caisse (`id`, `nomUtilisateur`).
  final Iterable<Map<String, Object?>> sessionsCaisse;
}

/// La lecture indexée du registre : les référentiels sont rangés UNE fois, chaque facture se lit ensuite sans reparcourir les collections.
class LecteurFactures {
  LecteurFactures(ReferentielsFactures r) {
    for (final a in r.actes) {
      if (a['statut'] == 'archive' || _vide(a['secteur'])) continue;
      if (!_vide(a['code'])) _acteParCode.putIfAbsent('${a['code']}', () => _t(a['secteur']));
      if (!_vide(a['libelle'])) _acteParLibelle.putIfAbsent(normaliser(a['libelle']), () => _t(a['secteur']));
    }
    for (final x in r.naturesFacture) {
      if (x['statut'] == 'archive' || _vide(x['secteur']) || _vide(x['libelle'])) continue;
      _natureParLibelle.putIfAbsent(normaliser(x['libelle']), () => _t(x['secteur']));
    }
    for (final x in r.consultations) {
      final s = _t(x['specialiteLibelle']).isNotEmpty ? _t(x['specialiteLibelle']) : _t(x['service']);
      if (s.isNotEmpty && x['id'] != null) _serviceParConsultation['${x['id']}'] = s;
    }
    for (final x in r.admissions) {
      final s = _t(x['service']);
      if (s.isEmpty) continue;
      if (x['id'] != null) _serviceParAdmission['${x['id']}'] = s;
      if (!_vide(x['factureId'])) _serviceParFactureSejour['${x['factureId']}'] = s;
    }
    for (final v in r.versements) {
      if (v['factureId'] != null) (_versementsParFacture['${v['factureId']}'] ??= []).add(v);
    }
    for (final s in r.sessionsCaisse) {
      final nom = _t(s['nomUtilisateur']);
      if (s['id'] != null && nom.isNotEmpty) _caissierParSession['${s['id']}'] = nom;
    }
  }

  final Map<String, String> _acteParCode = {};
  final Map<String, String> _acteParLibelle = {};
  final Map<String, String> _natureParLibelle = {};
  final Map<String, String> _serviceParConsultation = {};
  final Map<String, String> _serviceParAdmission = {};
  final Map<String, String> _serviceParFactureSejour = {};
  final Map<String, List<Map<String, Object?>>> _versementsParFacture = {};
  final Map<String, String> _caissierParSession = {};

  /// Le secteur de recette d'une catégorie ou d'une nature de ligne (vocabulaire arrêté du domaine), ou vide.
  static String _secteurDeCategorie(String categorie) {
    if (categorie.isEmpty) return '';
    for (final g in groupesPrestation) {
      if (g.categories.contains(categorie)) return g.label;
    }
    return '';
  }

  /// LE SERVICE D'UNE LIGNE ; vide quand rien ne le dit (« non renseigné »).
  String serviceDeLigne(Map<String, Object?> ligne, {Map<String, Object?> facture = const {}}) {
    // 1. Ce que la ligne porte.
    for (final k in const [champServiceLigne, 'secteur', 'service']) {
      if (!_vide(ligne[k])) return _t(ligne[k]);
    }
    final nature = _t(ligne['nature']);
    final categorie = _t(ligne['categorie']);
    // 2. Un produit sorti du stock, une analyse, un examen d'imagerie : le secteur de recette de sa catégorie.
    if (!_vide(ligne['produitId']) || nature == 'medicament' || nature == 'consommable') return _secteurDeCategorie('medicament');
    if (nature == 'analyse' || categorie == 'analyse' || !_vide(ligne['demandeId'])) return _secteurDeCategorie('analyse');
    if (categorie == 'imagerie' || !_vide(ligne['demandeImagerieId'])) return _secteurDeCategorie('imagerie');
    // 3. Le séjour : le service de l'admission de la pièce, sinon le secteur de recette de l'hospitalisation.
    if (nature == 'hospitalisation' || categorie == 'hospitalisation') {
      final s = _serviceParAdmission['${facture['admissionId']}'] ?? _serviceParFactureSejour['${facture['id']}'];
      return s ?? _secteurDeCategorie('hospitalisation');
    }
    // 4. Un acte : son secteur au catalogue, par son code puis par son libellé.
    final parCode = _acteParCode['${ligne['acteCode'] ?? ligne['code'] ?? ''}'];
    if (parCode != null) return parCode;
    final parLibelle = _acteParLibelle[normaliser(ligne['designation'])];
    if (parLibelle != null) return parLibelle;
    // 5. La consultation d'origine (la spécialité du praticien), puis le secteur de la nature de la facture.
    final cons = _serviceParConsultation['${facture['consultationId']}'];
    if (cons != null) return cons;
    final nat = _natureParLibelle[normaliser(facture['type'])];
    if (nat != null) return nat;
    // 6. Le secteur de recette de la catégorie, s'il existe ; sinon rien n'est dit.
    return _secteurDeCategorie(categorie);
  }

  /// Les services des lignes d'une facture, dans l'ordre des lignes ; une ligne sans service compte pour [cleAxeNonRenseigne].
  List<String> servicesDeFacture(Map<String, Object?> f) {
    final out = <String>[];
    for (final l in (f['lignes'] as List? ?? const [])) {
      if (l is! Map) continue;
      final s = serviceDeLigne(l.cast<String, Object?>(), facture: f);
      final cle = s.isEmpty ? cleAxeNonRenseigne : s;
      if (!out.contains(cle)) out.add(cle);
    }
    return out;
  }

  /// La facture avec le service de chacune de ses lignes posé ([champServiceLigne]) : à appeler à l'ÉMISSION d'une nouvelle pièce. Une ligne sans service déductible n'est pas marquée.
  Map<String, Object?> avecServiceDesLignes(Map<String, Object?> f) {
    final lignes = f['lignes'];
    if (lignes is! List) return f;
    return {
      ...f,
      'lignes': [
        for (final l in lignes)
          if (l is Map && _vide(l[champServiceLigne]))
            () {
              final s = serviceDeLigne(l.cast<String, Object?>(), facture: f);
              return s.isEmpty ? l : {...l, champServiceLigne: s};
            }()
          else
            l
      ],
    };
  }

  /// LE CAISSIER D'UN VERSEMENT ; vide quand rien ne le dit.
  String caissierDuVersement(Map<String, Object?> v) {
    // Le champ posé à l'encaissement, puis l'auteur de la pièce de caisse (le champ historique du journal des versements).
    if (!_vide(v[champEncaissePar])) return _t(v[champEncaissePar]);
    if (!_vide(v['caissier'])) return _t(v['caissier']);
    return _caissierParSession['${v['sessionId']}'] ?? '';
  }

  /// Les versements EN VIGUEUR écrits pour la facture (hors contre-passations et versements contre-passés).
  List<Map<String, Object?>> versementsVivants(Map<String, Object?> f) {
    final siens = [for (final v in _versementsParFacture['${f['id']}'] ?? const <Map<String, Object?>>[]) if (v['statut'] != 'archive') v];
    final annules = {for (final v in siens) if (v['sens'] == sensContrepassation) '${v['annule']}'};
    return [for (final v in siens) if (v['sens'] != sensContrepassation && !annules.contains('${v['id']}')) v];
  }

  /// Les caissiers qui ont encaissé la facture ; un règlement dont l'auteur est inconnu compte pour [cleAxeNonRenseigne] ; une facture sans règlement n'en a aucun.
  List<String> caissiersDeFacture(Map<String, Object?> f) {
    final out = <String>[];
    void ajouter(String nom) {
      final cle = nom.isEmpty ? cleAxeNonRenseigne : nom;
      if (!out.contains(cle)) out.add(cle);
    }

    final vivants = versementsVivants(f);
    if (vivants.isNotEmpty) {
      for (final v in vivants) {
        ajouter(caissierDuVersement(v));
      }
      return out;
    }
    // Une facture d'avant les versements : ses lignes réglées, puis son dernier règlement.
    for (final l in (f['lignes'] as List? ?? const [])) {
      if (l is Map && !_vide(l['payePar'])) ajouter(_t(l['payePar']));
    }
    final dr = f['dernierReglement'];
    if (dr is Map && !_vide(dr[champEncaissePar])) ajouter(_t(dr[champEncaissePar]));
    if (out.isEmpty && _n(f['montantPaye']) > 0) ajouter('');
    return out;
  }

  /// Les types de versement qui ont réglé la facture (versements écrits, ou le mode unique d'une pièce d'avant les versements).
  List<String> modesDeFacture(Map<String, Object?> f) {
    final out = <String>[];
    for (final v in versementsDeFacture(f, _versementsParFacture['${f['id']}'] ?? const [])) {
      if (v.type.isNotEmpty && !out.contains(v.type)) out.add(v.type);
    }
    return out;
  }

  /// La facture passe-t-elle le filtre ? Les axes se COMBINENT (tous doivent être satisfaits) ; un axe vide laisse tout passer.
  bool retient(Map<String, Object?> f, FiltreFactures x) {
    if (x.du.isNotEmpty || x.au.isNotEmpty) {
      final j = _t(f['date']);
      final jour = j.length > 10 ? j.substring(0, 10) : j;
      if (jour.isEmpty) return false;
      if (x.du.isNotEmpty && jour.compareTo(x.du) < 0) return false;
      if (x.au.isNotEmpty && jour.compareTo(x.au) > 0) return false;
    }
    if (x.patient.trim().isNotEmpty) {
      final q = normaliser(x.patient.trim());
      if (!normaliser(f['patient']).contains(q) && !normaliser(f['patientCode']).contains(q)) return false;
    }
    if (x.assureur.isNotEmpty) {
      if (x.assureur == filtreParticulier ? !_vide(f['assureur']) : _t(f['assureur']) != x.assureur) return false;
    }
    if (x.typeVente.isNotEmpty && typeVenteDeFacture(f) != x.typeVente) return false;
    if (x.statut.isNotEmpty && statutReglementDeFacture(f) != x.statut) return false;
    if (x.fiscal.isNotEmpty && statutFiscalDeFacture(f) != x.fiscal) return false;
    if (x.nature.isNotEmpty && _t(f['type']) != x.nature) return false;
    if (x.prestation.isNotEmpty && !prestationsDeFacture(f).contains(x.prestation)) return false;
    if (x.mode.isNotEmpty && !modesDeFacture(f).contains(x.mode)) return false;
    if (x.caissier.isNotEmpty && !caissiersDeFacture(f).contains(x.caissier)) return false;
    if (x.service.isNotEmpty && !servicesDeFacture(f).contains(x.service)) return false;
    return true;
  }

  /// Les factures retenues par le filtre, dans leur ordre.
  List<Map<String, Object?>> filtrer(Iterable<Map<String, Object?>> factures, FiltreFactures x) => [
        for (final f in factures)
          if (retient(f, x)) f
      ];
}

/// Le filtre combiné du registre des factures. Chaque axe vide laisse tout passer.
class FiltreFactures {
  const FiltreFactures({
    this.du = '',
    this.au = '',
    this.patient = '',
    this.assureur = '',
    this.typeVente = '',
    this.statut = '',
    this.fiscal = '',
    this.mode = '',
    this.caissier = '',
    this.service = '',
    this.prestation = '',
    this.nature = '',
  });

  /// Les bornes de la période (`AAAA-MM-JJ`), incluses.
  final String du, au;

  /// Le nom ou le numéro de dossier du patient (sans casse ni accents).
  final String patient;

  /// Le code de la compagnie, ou [filtreParticulier].
  final String assureur;
  final String typeVente, statut, fiscal, mode, caissier, service, prestation, nature;
}

/// Les totaux d'un ensemble de factures : ce que le filtre laisse, additionné.
class TotauxFactures {
  const TotauxFactures({this.nombre = 0, this.montantTotal = 0, this.partAssureur = 0, this.partAssure = 0, this.encaisse = 0, this.reste = 0});
  final int nombre;
  final double montantTotal, partAssureur, partAssure, encaisse, reste;
}

/// Additionne le montant total, la part de l'assureur, la part de l'assuré, l'encaissé et le reste dû des [factures].
TotauxFactures totauxFactures(Iterable<Map<String, Object?>> factures) {
  var k = 0;
  double total = 0, assureur = 0, assure = 0, encaisse = 0, reste = 0;
  for (final f in factures) {
    k++;
    total += _n(f['montantTTC']);
    assureur += _vide(f['assureur']) ? 0 : _n(f['partAssurance']);
    assure += f['partPatient'] == null ? _n(f['montantTTC']) : _n(f['partPatient']);
    encaisse += _n(f['montantPaye']);
    reste += _n(f['reliquat']);
  }
  return TotauxFactures(nombre: k, montantTotal: total, partAssureur: assureur, partAssure: assure, encaisse: encaisse, reste: reste);
}
