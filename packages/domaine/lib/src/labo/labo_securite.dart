/// LABORATOIRE & BANQUE DE SANG : SÉCURITÉ, CLASSEMENTS ET FILTRES (Spécification Laboratoire & Banque de sang, Direction, 08/12/2026 ; analyse
/// `docs/prd/ANALYSE-LABORATOIRE-2026-12-08.md`).
///
/// Règles PURES : le poste lit ses collections, appelle ces fonctions, écrit ce qu'elles rendent. Un refus se nomme (code, motif, geste). Aucune valeur biologique n'est
/// écrite ici : les bornes de référence et les seuils critiques sont saisis sur la fiche analyse (version datée, « à valider par le biologiste » tant qu'ils sont vides) ;
/// la compatibilité transfusionnelle est la table RÉGLÉE de l'hospitalisation (`transfusion.compatibilite`, `hosRefusTransfusion`) : un seul contrôle, jamais deux.
///
///  * classements des demandes (statut, origine, urgence, statut du tube, statut de saisie, type de prélèvement, remise) : les filtres avancés des écrans ;
///  * drapeau d'un résultat numérique (bas, haut, critique) aux bornes AU PATIENT (sexe, âge, grossesse) ;
///  * grossesse en cours d'une patiente à une date (dossier de grossesse, accouchement) ;
///  * banque de sang : statut d'une poche, libération (quatre marqueurs négatifs), réservation (compatibilité ABO / Rh bloquante), délivrance, destruction motivée,
///    péremption proche ;
///  * délai de rendu (TAT : validation biologique − prélèvement) ;
///  * stabilité d'un flacon de réactif après ouverture.
library;

import '../hospitalisation/hos_passerelles.dart' show RefusHosMat;
import '../hospitalisation/hos_securite.dart' show hosRefusTransfusion, hosProduitsSanguins;
import '../parametres/listes_reference.dart' show ListesReference;
import '../parametres/parametres.dart';
import 'dem_regles.dart' show demReglee, demServiceMaternite, demServiceHospitalisation;
import 'res_etats.dart' show resultatRendu;

typedef FicheLaboS = Map<String, Object?>;

String _t(Object? v) => '${v ?? ''}'.trim();
bool _vrai(Object? v) => v != null && v != false && v != '' && v != 0 && v != 'false' && v != 'non';
String _jour(Object? v) {
  final s = _t(v);
  return s.length >= 10 ? s.substring(0, 10) : s;
}

String _sansAccents(String s) => s
    .toUpperCase()
    .replaceAll(RegExp('[ÉÈÊË]'), 'E')
    .replaceAll(RegExp('[ÀÂÄ]'), 'A')
    .replaceAll(RegExp('[ÎÏ]'), 'I')
    .replaceAll(RegExp('[ÔÖ]'), 'O')
    .replaceAll(RegExp('[ÛÜÙ]'), 'U');

double? _nombre(Object? v) {
  if (v is num) return v.toDouble();
  final s = _t(v).replaceAll(',', '.').replaceAll(RegExp(r'\s'), '');
  return s.isEmpty ? null : double.tryParse(s);
}

/// Jours calendaires de [de] à [a] (`AAAA-MM-JJ`), ou `null`.
int? _jours(String de, String a) {
  final x = DateTime.tryParse(_jour(de)), y = DateTime.tryParse(_jour(a));
  if (x == null || y == null) return null;
  return DateTime.utc(y.year, y.month, y.day).difference(DateTime.utc(x.year, x.month, x.day)).inDays;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// PARAMÈTRES DATÉS
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String cleLaboPeremptionPocheJours = 'laboratoire.peremptionPocheAlerteJours';

const String _source = 'Spécification du laboratoire : filtre « Péremption < 5 jours » ; adopté par la Direction, contresignature du biologiste à recueillir';
// Décision de l'utilisateur du 10/12/2026 : la date d'adoption est celle de l'installation (version 0 semée) ; ici, la marque seule.
const String _adopteLe = adopteALInstallation;

/// Les définitions versées au registre des paramètres (famille « laboratoire »).
List<DefinitionParametre> laboSecuriteDefinitionsParametres() => const [
      DefinitionParametre(
          cle: cleLaboPeremptionPocheJours,
          famille: 'laboratoire',
          type: TypeParametre.entier,
          defaut: 5,
          min: 1,
          max: 60,
          libelle: 'Banque de sang : péremption proche d’une poche (jours)',
          aide: 'Une poche dont la date de péremption tombe dans ce nombre de jours est dite « péremption proche » (filtre de la banque de sang). Valeur de la spécification du laboratoire, adoptée par la Direction, à contresigner par le biologiste. Entier de 1 à 60 ; hors bornes, 5 s’applique.',
          source: _source,
          // RD-N77 (09/12/2026) : la date d'adoption est une donnée de la version, jamais écrite dans la source.
          adopteLe: _adopteLe,
          appliquePar: 'Banque de sang (m5)'),
      // RD-N78 (décision du 09/12/2026) : les origines d'une demande et les types de prélèvement sont des LISTES RÉGLABLES (« code=Libellé », fenêtre générique des
      // listes, `listesReglablesCrud`) : le CODE est ce que la règle calcule et compare ([laboOrigineDemande], [laboTypePrelevement]) ; le libellé, l'ordre et l'archivage
      // se règlent par une version datée. Graine = la liste d'avant, adoptée par la Direction, à contresigner par le biologiste.
      DefinitionParametre(
          cle: cleLaboOrigines,
          famille: 'listes_m5',
          type: TypeParametre.texte,
          defaut: 'externe=Externe; urgences=Urgences; maternite=Maternité; hospitalisation=Hospitalisation; consultation=Consultation',
          libelle: 'Laboratoire : origines d’une demande',
          aide: 'Les origines proposées aux filtres du laboratoire, entrées « code=Libellé » séparées par un point-virgule. Le code est calculé par la règle (service demandeur, patient externe) : seul le libellé, l’ordre et l’archivage se règlent. Adopté par la Direction, à contresigner par le biologiste.',
          source: _sourceListes,
          adopteLe: _listesAdopteLe,
          branche: true,
          appliquePar: 'Laboratoire (m5) : banque de sang, comparatif, filtres'),
      DefinitionParametre(
          cle: cleLaboTypesPrelevement,
          famille: 'listes_m5',
          type: TypeParametre.texte,
          defaut: 'sanguin=Sanguin; urinaire=Urinaire; selles=Selles; genital=Vaginal / urétral; autre=Autre',
          libelle: 'Laboratoire : types de prélèvement',
          aide: 'Les types proposés aux filtres du laboratoire, entrées « code=Libellé » séparées par un point-virgule. Le code est calculé d’après l’échantillon : seul le libellé, l’ordre et l’archivage se règlent. Adopté par la Direction, à contresigner par le biologiste.',
          source: _sourceListes,
          adopteLe: _listesAdopteLe,
          branche: true,
          appliquePar: 'Laboratoire (m5) : filtres des demandes'),
    ];

/// RD-N78 : les clés des deux listes réglables du laboratoire.
const String cleLaboOrigines = 'listes.m5.originesDemandeLabo';
const String cleLaboTypesPrelevement = 'listes.m5.typesPrelevementLabo';
const String _sourceListes = 'Adopté par la Direction, à contresigner par le biologiste (liste d’avant, aucun document de la clinique ne la fixe)';
const String _listesAdopteLe = adopteALInstallation;

/// La valeur entière en vigueur de [cleLaboPeremptionPocheJours] (réglage illisible ou hors bornes : la graine).
int laboPeremptionPocheJours(Object? reglage) {
  final v = int.tryParse(_t(reglage));
  return v != null && v >= 1 && v <= 60 ? v : 5;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// CLASSEMENTS DES DEMANDES (filtres avancés)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Statut d'une demande au registre : attente de paiement, à prélever, en cours d'analyse, validée (résultat rendu).
const List<(String, String)> laboStatutsDemande = [
  ('attente_paiement', 'En attente de paiement'),
  ('a_prelever', 'À prélever'),
  ('en_cours', 'En cours d’analyse'),
  ('validee', 'Validée'),
];

String laboStatutDemande(FicheLaboS r) {
  if (resultatRendu(r['etatAnalyse'])) return 'validee';
  if (!_vrai(r['preleveLe'])) return demReglee(r) ? 'a_prelever' : 'attente_paiement';
  return 'en_cours';
}

/// Origine d'une demande : externe (accueil), urgences, maternité, hospitalisation, consultation (ambulatoire interne). RD-N78 (09/12/2026) : la LISTE (libellés, ordre,
/// archivage) se lit du réglage [cleLaboOrigines] ; les codes restent ceux que calcule [laboOrigineDemande].
List<(String, String)> get laboOrigines => [for (final e in ListesReference.entrees(cleLaboOrigines)) (e.code, e.libelle)];

String laboOrigineDemande(FicheLaboS r) {
  final service = _sansAccents('${r['secteurDemandeur'] ?? ''} ${r['serviceDemandeur'] ?? ''}');
  if (demServiceMaternite(r)) return 'maternite';
  if (service.contains('URGENCE')) return 'urgences';
  if (demServiceHospitalisation(r)) return 'hospitalisation';
  if (r['origine'] == 'accueil-externe' || _vrai(r['patientExterne']) || r['origineDemande'] == 'externe') return 'externe';
  return 'consultation';
}

/// Demande urgente : la case « urgent » de la demande, ou une urgence de la fiche du service (« un examen urgent », « bilan entier en urgence »).
bool laboUrgente(FicheLaboS r) => _vrai(r['urgent']) || (_t(r['urgence']).isNotEmpty && r['urgence'] != 'aucune');

/// Statut du tube d'une demande d'hospitalisation : à prélever au lit, tube reçu au laboratoire (rien saisi), en cours, validé.
const List<(String, String)> laboStatutsTube = [
  ('a_prelever_lit', 'À prélever au lit'),
  ('tube_recu', 'Tube reçu au laboratoire'),
  ('en_cours', 'En cours'),
  ('valide', 'Validé'),
];

bool _valeursSaisies(FicheLaboS r) {
  final v = r['valeurs'];
  return (v is Map && v.isNotEmpty) || _vrai(r['resultat']);
}

String laboStatutTube(FicheLaboS r) {
  if (resultatRendu(r['etatAnalyse'])) return 'valide';
  if (!_vrai(r['preleveLe'])) return 'a_prelever_lit';
  if (_vrai(r['recuLaboLe']) && !_valeursSaisies(r)) return 'tube_recu';
  return 'en_cours';
}

/// Statut de saisie (paillasse) : à saisir, saisi non validé biologiquement, validé.
const List<(String, String)> laboStatutsSaisie = [
  ('a_saisir', 'À saisir'),
  ('saisi_non_valide', 'Saisi, non validé biologiquement'),
  ('valide', 'Validé biologiquement'),
];

String laboStatutSaisie(FicheLaboS r) {
  if (resultatRendu(r['etatAnalyse'])) return 'valide';
  if (r['etatAnalyse'] == 'valide_technique' || _valeursSaisies(r)) return 'saisi_non_valide';
  return 'a_saisir';
}

/// Type de prélèvement d'après l'échantillon : sanguin, urinaire, selles, génital (vaginal, urétral), autre. RD-N78 (09/12/2026) : la LISTE se lit du réglage
/// [cleLaboTypesPrelevement] ; les codes restent ceux que calcule [laboTypePrelevement].
List<(String, String)> get laboTypesPrelevement => [for (final e in ListesReference.entrees(cleLaboTypesPrelevement)) (e.code, e.libelle)];

String laboTypePrelevement(Object? echantillon) {
  final e = _sansAccents(_t(echantillon));
  if (e.isEmpty) return 'autre';
  if (e.contains('URIN')) return 'urinaire';
  if (e.contains('SELLE')) return 'selles';
  if (e.contains('VAGIN') || e.contains('URETR') || e.contains('GENITA') || e.contains('ENDOCOL')) return 'genital';
  if (RegExp('SANG|SERUM|PLASMA|CAPILLA|EDTA|CITRAT|HEPARIN').hasMatch(e)) return 'sanguin';
  return 'autre';
}

/// File de la salle de prélèvement : en attente, appelé, prélevé.
const List<(String, String)> laboStatutsFile = [('en_attente', 'En attente'), ('appele', 'Appelé'), ('preleve', 'Prélevé')];

String laboStatutFile(FicheLaboS r) => _vrai(r['preleveLe']) ? 'preleve' : (_vrai(r['appeleLe']) ? 'appele' : 'en_attente');

/// Remise d'un résultat rendu : prêt non retiré, remis (au patient ou au service).
const List<(String, String)> laboStatutsRemise = [('pret', 'Prêt, non retiré'), ('remis', 'Remis')];

String laboStatutRemise(FicheLaboS r) => _vrai(r['remisLe']) ? 'remis' : 'pret';

/// Le patch de « Marquer comme remis » : un résultat RENDU seulement, à une personne nommée. Refus nommés.
({FicheLaboS? patch, RefusHosMat? refus}) laboPatchRemise(FicheLaboS r, {required String remisA, required String utilisateur, required DateTime maintenant}) {
  if (!resultatRendu(r['etatAnalyse'])) {
    return (patch: null, refus: const RefusHosMat('RESULTAT_NON_VALIDE', 'Ce résultat n’est pas validé biologiquement : il ne se remet pas.', 'Attendre la validation biologique.'));
  }
  if (_vrai(r['remisLe'])) {
    return (patch: null, refus: RefusHosMat('DEJA_REMIS', 'Ce résultat a déjà été remis le ${_jour(r['remisLe'])} à ${_t(r['remisA'])}.', 'Consulter la remise déjà tracée.'));
  }
  if (remisA.trim().isEmpty) {
    return (patch: null, refus: const RefusHosMat('DESTINATAIRE_REQUIS', 'La personne à qui le résultat est remis n’est pas nommée.', 'Saisir le patient, son accompagnant ou le service.'));
  }
  if (utilisateur.trim().isEmpty) return (patch: null, refus: const RefusHosMat('REMISE_ANONYME', 'Aucune action anonyme.', 'Se connecter.'));
  return (patch: {'remisLe': maintenant.toUtc().toIso8601String(), 'remisA': remisA.trim(), 'remisPar': utilisateur}, refus: null);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// DRAPEAU D'UN RÉSULTAT AUX BORNES DU PATIENT
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Drapeaux : `CB` critique bas, `B` bas, `N` normal, `H` haut, `CH` critique haut ; `null` : non évaluable (valeur non numérique, aucune borne).
/// [variable] porte `min` / `max` (bornes au patient) et, si le biologiste les a saisis, `critiqueMin` / `critiqueMax` (valeurs paniques). Un seuil critique absent n'est
/// JAMAIS zéro : aucune alerte critique n'est levée sans seuil saisi.
String? laboDrapeau(FicheLaboS variable, Object? valeur) {
  final x = _nombre(valeur);
  if (x == null) return null;
  final cmin = _nombre(variable['critiqueMin']), cmax = _nombre(variable['critiqueMax']);
  if (cmin != null && x < cmin) return 'CB';
  if (cmax != null && x > cmax) return 'CH';
  final min = _nombre(variable['min']), max = _nombre(variable['max']);
  if (min == null && max == null) return null;
  if (min != null && x < min) return 'B';
  if (max != null && x > max) return 'H';
  return 'N';
}

bool laboDrapeauCritique(String? d) => d == 'CB' || d == 'CH';

String laboLibelleDrapeau(String? d) =>
    switch (d) { 'CB' => 'Critique bas', 'CH' => 'Critique haut', 'B' => 'Bas', 'H' => 'Haut', 'N' => 'Normal', _ => 'Non évalué' };

// ---------------------------------------------------------------------------------------------------------------------------------------------
// GROSSESSE EN COURS (bornes « Femme enceinte »)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// La patiente est-elle enceinte au [jour] (`AAAA-MM-JJ`) ? Un dossier de grossesse actif dont la DDR est passée et la date prévue d'accouchement (DPA) pas encore
/// dépassée, sans accouchement enregistré pour cette grossesse (ou, à défaut de lien, pour la patiente depuis la DDR). Une demande qui DÉCLARE la grossesse
/// (`grossesse: true`) l'emporte. Rien n'est présumé au-delà de la DPA : le prescripteur le déclare.
bool laboEnceinte(Object? patientId,
    {required Iterable<FicheLaboS> grossesses, Iterable<FicheLaboS> accouchements = const [], required String jour, Object? declaration}) {
  if (declaration == true || declaration == 'oui') return true;
  final pid = _t(patientId);
  if (pid.isEmpty) return false;
  for (final g in grossesses) {
    if (_t(g['patientId']) != pid || g['statut'] == 'archive' || g['statut'] == 'cloture') continue;
    final ddr = _jour(g['ddr']);
    if (ddr.isEmpty || ddr.compareTo(jour) > 0) continue;
    final dpa = _jour(g['dpa']);
    if (dpa.isEmpty || dpa.compareTo(jour) < 0) continue;
    final accouchee = accouchements.any((a) =>
        a['statut'] != 'archive' &&
        (_t(a['grossesseId']) == _t(g['id']) ||
            (_t(a['grossesseId']).isEmpty && _t(a['patientId']) == pid && _jour(a['dateHeure']).compareTo(ddr) >= 0)) &&
        _jour(a['dateHeure']).compareTo(jour) <= 0);
    if (!accouchee) return true;
  }
  return false;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// DÉLAI DE RENDU (TAT)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Délai de rendu en minutes : heure de validation biologique − heure de validation du prélèvement ; `null` si l'une manque ou si l'ordre est incohérent.
int? laboDelaiRenduMinutes(FicheLaboS r) {
  final a = DateTime.tryParse(_t(r['preleveLe'])), b = DateTime.tryParse(_t(r['valideLe']));
  if (a == null || b == null || b.isBefore(a)) return null;
  return b.difference(a).inMinutes;
}

/// Délai moyen (minutes, arrondi) sur les demandes RENDUES qui portent les deux heures ; `null` sans aucune.
int? laboDelaiRenduMoyen(Iterable<FicheLaboS> demandes) {
  final d = [for (final r in demandes) if (resultatRendu(r['etatAnalyse'])) laboDelaiRenduMinutes(r)].whereType<int>().toList();
  if (d.isEmpty) return null;
  return (d.reduce((a, b) => a + b) / d.length).round();
}

/// « 2 h 05 », « 45 min ».
String laboTexteDelai(int? minutes) {
  if (minutes == null) return 'Non calculable';
  if (minutes < 60) return '$minutes min';
  return '${minutes ~/ 60} h ${(minutes % 60).toString().padLeft(2, '0')}';
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// BANQUE DE SANG
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les statuts d'une poche. « Détruite » est un statut, pas une suppression (RG-14).
const List<(String, String)> sangStatutsPoche = [
  ('disponible', 'Disponible'),
  ('reserve', 'Réservée pour un patient'),
  ('quarantaine', 'Quarantaine'),
  ('delivre', 'Délivrée au service'),
  ('transfuse', 'Transfusée'),
  ('detruit', 'Détruite'),
];

/// Les produits sanguins : la liste de l'hospitalisation (une seule source).
List<(String, String)> get sangProduits => [for (final p in hosProduitsSanguins) (p.code, p.libelle)];

/// Les marqueurs infectieux obligatoires avant la mise à disposition d'une poche issue d'un donneur.
const List<(String, String)> sangMarqueurs = [('vih', 'VIH'), ('vhb', 'Hépatite B'), ('vhc', 'Hépatite C'), ('syphilis', 'Syphilis')];

/// Le statut d'une poche : celui écrit par les gestes de la banque de sang ; pour une fiche plus ancienne, déduit (transfusée, réservée, disponible).
String sangStatutPoche(FicheLaboS p) {
  final s = _t(p['statutPoche']);
  if (sangStatutsPoche.any((x) => x.$1 == s)) return s;
  if (_vrai(p['transfuseeLe'])) return 'transfuse';
  if (_vrai(p['reserve'])) return 'reserve';
  return 'disponible';
}

String sangLibelleStatut(String s) => sangStatutsPoche.firstWhere((x) => x.$1 == s, orElse: () => (s, s)).$2;

/// « O+ » → (abo O, rh pos) ; `null` si illisible.
({String abo, String rh})? sangAboRh(Object? groupe) {
  final m = RegExp(r'^(AB|A|B|O)\s*([+-])$').firstMatch(_t(groupe).toUpperCase().replaceAll('−', '-'));
  if (m == null) return null;
  return (abo: m.group(1)!, rh: m.group(2) == '-' ? 'neg' : 'pos');
}

/// Périmée au [jour] (par la DATE, jamais par l'état enregistré).
bool sangPerimeeLe(FicheLaboS p, String jour) {
  final d = _jour(p['datePeremption']);
  return d.isNotEmpty && d.compareTo(jour) < 0;
}

/// Péremption proche : la date tombe dans [jours] jours (bornes comprises), la poche n'étant ni périmée, ni transfusée, ni détruite.
bool sangPeremptionProche(FicheLaboS p, String jour, int jours) {
  final s = sangStatutPoche(p);
  if (s == 'transfuse' || s == 'detruit') return false;
  final j = _jours(jour, _t(p['datePeremption']));
  return j != null && j >= 0 && j <= jours;
}

/// La poche se met-elle à disposition ? Issue d'un donneur de la clinique, les QUATRE marqueurs doivent être saisis « négatif » ; reçue d'un centre de transfusion,
/// elle arrive qualifiée. Refus nommés.
RefusHosMat? sangRefusLiberation(FicheLaboS p, {required String jour}) {
  if (sangPerimeeLe(p, jour)) return RefusHosMat('POCHE_PERIMEE', 'La poche ${_t(p['reference'])} est périmée depuis le ${_jour(p['datePeremption'])}.', 'Déclarer sa destruction.');
  final s = sangStatutPoche(p);
  if (s != 'quarantaine') return RefusHosMat('POCHE_NON_EN_QUARANTAINE', 'La poche est « ${sangLibelleStatut(s)} » : il n’y a rien à libérer.', 'Aucun geste requis.');
  if (_t(p['origine']) == 'centre') return null;
  final positifs = [for (final m in sangMarqueurs) if (_t(p['marqueur_${m.$1}']) == 'positif') m.$2];
  if (positifs.isNotEmpty) {
    return RefusHosMat('MARQUEUR_POSITIF', 'Dépistage positif (${positifs.join(', ')}) : la poche ne se met jamais à disposition.', 'Déclarer sa destruction et informer le médecin du donneur.');
  }
  final manquants = [for (final m in sangMarqueurs) if (_t(p['marqueur_${m.$1}']) != 'negatif') m.$2];
  if (manquants.isNotEmpty) {
    return RefusHosMat('QUALIFICATION_INCOMPLETE', 'Qualification biologique du don incomplète : ${manquants.join(', ')} non saisi(s) « négatif ».', 'Saisir la qualification biologique du don.');
  }
  return null;
}

/// Le contrôle d'une RÉSERVATION pour un patient : poche disponible, non périmée, produit dit, compatibilité ABO / Rh de la table réglée (`hosRefusTransfusion`, un seul
/// contrôle). [aboPatient] / [rhPatient] : lus sur la carte de groupe du patient. Refus nommés ; la réservation VERROUILLE la poche (statut « réservée »).
RefusHosMat? sangRefusReservation(FicheLaboS p,
    {required Object? patientId, required String aboPatient, required String rhPatient, Object? reglage, required String jour}) {
  if (_t(patientId).isEmpty) return const RefusHosMat('PATIENT_REQUIS', 'Le patient receveur n’est pas choisi.', 'Choisir le patient.');
  final s = sangStatutPoche(p);
  if (s != 'disponible') {
    return RefusHosMat('POCHE_NON_DISPONIBLE', 'La poche ${_t(p['reference'])} est « ${sangLibelleStatut(s)} » : elle ne se réserve pas.', 'Choisir une poche disponible.');
  }
  final g = sangAboRh(p['groupe']);
  return hosRefusTransfusion({
    'produit': p['produit'],
    'poche': p['reference'],
    'peremption': p['datePeremption'],
    'aboPatient': aboPatient,
    'rhPatient': rhPatient,
    'aboPoche': g?.abo,
    'rhPoche': g?.rh,
    // La réservation n'est pas la pose : le contrôle ultime au lit reste celui de la surveillance transfusionnelle.
    'controleUltime': true,
  }, reglage: reglage, jour: jour);
}

/// Le patch d'une réservation acceptée.
FicheLaboS sangPatchReservation({required Object? patientId, required String patientCode, required String utilisateur, required DateTime maintenant}) => {
      'statutPoche': 'reserve',
      'reserve': true,
      'reserveePourPatientId': patientId,
      'reserveePourPatientCode': patientCode,
      'reserveeLe': maintenant.toUtc().toIso8601String(),
      'reserveePar': utilisateur,
    };

/// La DÉLIVRANCE au service : une poche RÉSERVÉE, non périmée, à un service nommé. Le patient reste celui de la réservation (traçabilité poche → receveur).
({FicheLaboS? patch, RefusHosMat? refus}) sangDelivrer(FicheLaboS p, {required String service, required String utilisateur, required DateTime maintenant, required String jour}) {
  if (sangStatutPoche(p) != 'reserve') {
    return (patch: null, refus: const RefusHosMat('POCHE_NON_RESERVEE', 'Seule une poche réservée pour un patient se délivre.', 'Réserver la poche d’abord (contrôle de compatibilité).'));
  }
  if (sangPerimeeLe(p, jour)) return (patch: null, refus: RefusHosMat('POCHE_PERIMEE', 'La poche est périmée depuis le ${_jour(p['datePeremption'])}.', 'Déclarer sa destruction.'));
  if (service.trim().isEmpty) return (patch: null, refus: const RefusHosMat('SERVICE_REQUIS', 'Le service destinataire n’est pas dit.', 'Choisir le service.'));
  return (patch: {'statutPoche': 'delivre', 'delivreeLe': maintenant.toUtc().toIso8601String(), 'delivreePar': utilisateur, 'delivreeAuService': service.trim()}, refus: null);
}

/// La DESTRUCTION : un statut motivé (péremption, dépistage positif, rupture de chaîne du froid…), jamais une suppression (RG-14). Une poche transfusée ne se détruit pas.
({FicheLaboS? patch, RefusHosMat? refus}) sangDetruire(FicheLaboS p, {required String motif, required String utilisateur, required DateTime maintenant}) {
  final s = sangStatutPoche(p);
  if (s == 'transfuse' || s == 'detruit') {
    return (patch: null, refus: RefusHosMat('POCHE_NON_DESTRUCTIBLE', 'La poche est « ${sangLibelleStatut(s)} ».', 'Aucun geste requis.'));
  }
  if (motif.trim().isEmpty) return (patch: null, refus: const RefusHosMat('MOTIF_REQUIS', 'La destruction d’une poche est motivée.', 'Dire pourquoi (péremption, dépistage positif, poche abîmée…).'));
  return (patch: {'statutPoche': 'detruit', 'reserve': false, 'detruiteLe': maintenant.toUtc().toIso8601String(), 'detruitePar': utilisateur, 'motifDestruction': motif.trim()}, refus: null);
}

/// La fiche d'une poche RÉCEPTIONNÉE : reçue d'un centre de transfusion (qualifiée, disponible) ou issue d'un don à la clinique (QUARANTAINE jusqu'à la qualification).
FicheLaboS sangFicheReception(Map<String, Object?> saisie) {
  final f = <String, Object?>{...saisie};
  final v = saisie['volume'];
  if (v is String) f['volume'] = v.trim().isEmpty ? null : (num.tryParse(v.trim()) ?? v);
  f['statutPoche'] = _t(saisie['origine']) == 'centre' ? 'disponible' : 'quarantaine';
  f['reserve'] = false;
  return f;
}

/// Les transfusions (surveillance transfusionnelle) qui portent cette poche : la traçabilité poche → receveur.
List<FicheLaboS> sangTransfusionsDe(FicheLaboS p, Iterable<FicheLaboS> surveillances) => [
      for (final t in surveillances)
        if (_t(t['pochePSL']).isNotEmpty && _t(t['pochePSL']) == _t(p['reference'])) t
    ];

/// Le donneur est-il à jour de dépistage ? « negatif » si ses quatre marqueurs du dernier don sont négatifs, « positif » si l'un l'est, sinon « incomplet ».
String sangStatutSerologique(FicheLaboS donneur) {
  if (sangMarqueurs.any((m) => _t(donneur['marqueur_${m.$1}']) == 'positif')) return 'positif';
  if (sangMarqueurs.every((m) => _t(donneur['marqueur_${m.$1}']) == 'negatif')) return 'negatif';
  return 'incomplet';
}

const List<(String, String)> sangStatutsSerologiques = [('negatif', 'Quatre marqueurs négatifs'), ('positif', 'Un marqueur positif'), ('incomplet', 'Qualification incomplète')];

// ---------------------------------------------------------------------------------------------------------------------------------------------
// RÉACTIFS : STABILITÉ APRÈS OUVERTURE
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Statut du flacon d'un réactif : fermé (aucune ouverture déclarée), ouvert (dans sa stabilité), périmé (stabilité après ouverture dépassée, ou date de la boîte passée).
const List<(String, String)> laboStatutsFlacon = [('ferme', 'En stock, fermé'), ('ouvert', 'Ouvert, en cours d’utilisation'), ('perime', 'Périmé')];

String laboStatutFlacon(FicheLaboS produit, String jour) {
  final peremption = _jour(produit['datePeremption']);
  if (peremption.isNotEmpty && peremption.compareTo(jour) < 0) return 'perime';
  final ouvert = _jour(produit['flaconOuvertLe']);
  if (ouvert.isEmpty) return 'ferme';
  final stab = _nombre(produit['stabiliteApresOuvertureJours']);
  final ecoules = _jours(ouvert, jour);
  if (stab != null && ecoules != null && ecoules > stab) return 'perime';
  return 'ouvert';
}

/// Le patch de « Déclarer l'ouverture du flacon » : date du jour, stabilité après ouverture saisie (jours, > 0). Refus nommés.
({FicheLaboS? patch, RefusHosMat? refus}) laboPatchOuvertureFlacon({required Object? stabiliteJours, required String utilisateur, required String jour}) {
  final s = _nombre(stabiliteJours);
  if (s == null || s <= 0 || s != s.roundToDouble()) {
    return (patch: null, refus: const RefusHosMat('STABILITE_INVALIDE', 'La stabilité après ouverture est un nombre entier de jours, supérieur à zéro.', 'Saisir la durée lue sur la notice du réactif.'));
  }
  if (utilisateur.trim().isEmpty) return (patch: null, refus: const RefusHosMat('OUVERTURE_ANONYME', 'Aucune action anonyme.', 'Se connecter.'));
  return (patch: {'flaconOuvertLe': jour, 'stabiliteApresOuvertureJours': s.toInt(), 'flaconOuvertPar': utilisateur}, refus: null);
}
