/// LES SUITES D'UNE DÉCISION DU TRI ET DES URGENCES (écarts relevés par les manuels, corrigés le 09/12/2026) : une décision prise à l'écran CRÉE la pièce qui en découle,
/// au lieu de la laisser à ressaisir ailleurs.
///
///  * « Orienter » vers la file d'attente (tri à l'arrivée) : le TICKET de la file, au poste choisi, à la priorité de la file qui répond à la priorité du tri.
///  * Décision « Hospitalisation » (urgences) : l'ADMISSION, sur un lit libre s'il est choisi, sinon « en attente de lit » (VD-24, décision du 08/12/2026, nuit :
///    admission sans lit permise, soins possibles, journées facturées à partir de l'attribution du lit).
///  * Décision « Transfert » (urgences) : le COURRIER DE TRANSFERT, pièce imprimable lue du passage (aucune donnée inventée : ce qui n'est pas écrit se dit « — »).
///
/// Fonctions PURES ; un refus se nomme (code, motif, geste). Rien n'est supprimé (RG-14).
library;

import '../hospitalisation/hos_passerelles.dart' show RefusHosMat;
import 'acc_jour.dart' show accOrientationFile, accPrioriteVitale, accPrioriteUrgent;
import 'ag_file.dart' show agTicket;
import 'urg_sante_publique.dart' show urgHospitalisation, urgTransfert, urgLibelleDecision;

typedef FicheSuite = Map<String, Object?>;

String _t(Object? v) => '${v ?? ''}'.trim();

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 1. TRI : « Orienter » vers la file d'attente → le ticket
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// La priorité de la FILE qui répond à la priorité du TRI : urgence vitale → urgence vitale ; urgent → urgence ; sinon par ordre d'arrivée.
String accPrioriteFileDuTri(String prioriteTri) => switch (prioriteTri) {
      accPrioriteVitale => 'urgence_vitale',
      accPrioriteUrgent => 'urgence',
      _ => 'ordre_arrivee',
    };

/// Le refus de créer le ticket de file d'une arrivée orientée vers la file, ou `null` : orientation « file d'attente », poste de la file connu, patient identifié
/// (un ticket appelle un dossier), pas déjà de ticket pour ce tri.
RefusHosMat? accRefusTicketDepuisTri(FicheSuite tri,
    {required String orientation, required String poste, required List<String> postes, required String patientCode, required Iterable<FicheSuite> tickets}) {
  if (orientation != accOrientationFile) return null;
  if (!postes.contains(poste.trim())) {
    return const RefusHosMat('TRI_POSTE_FILE_INCONNU', 'Le poste de la file d’attente n’est pas un poste de la file.', 'Choisir le poste de la file (accueil, consultation…).');
  }
  if (patientCode.trim().isEmpty) {
    return const RefusHosMat('TRI_FILE_SANS_PATIENT', 'Un ticket de la file appelle un dossier : le patient n’est pas identifié.', 'Choisir le dossier du patient (ou le créer à l’accueil).');
  }
  final id = _t(tri['id']);
  if (id.isNotEmpty && tickets.any((t) => _t(t['triId']) == id && t['statut'] != 'archive')) {
    return const RefusHosMat('TRI_TICKET_DEJA', 'Cette arrivée a déjà son ticket dans la file.', 'Aucun geste.');
  }
  return null;
}

/// LE TICKET de la file d'une arrivée orientée vers la file : celui de `agTicket` (numéro d'appel du poste, rang du jour), motif et priorité lus du tri, relié au tri.
FicheSuite accTicketDepuisTri(FicheSuite tri,
    {required String poste, required String patientCode, required Iterable<FicheSuite> patients, required Iterable<FicheSuite> tous, required DateTime maintenant}) {
  final prio = _t(tri['prioriteEnVigueur']).isNotEmpty ? _t(tri['prioriteEnVigueur']) : _t(tri['priorite']);
  return {
    ...agTicket(
        poste: poste.trim(),
        patientCode: patientCode.trim(),
        priorite: accPrioriteFileDuTri(prio),
        motif: _t(tri['motif']).isEmpty ? 'Tri à l’arrivée' : 'Tri à l’arrivée — ${_t(tri['motif'])}',
        patients: patients,
        tous: tous,
        maintenant: maintenant),
    'triId': tri['id'],
    'triNumero': tri['numero'],
  };
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 2. URGENCES : décision « Hospitalisation » → l'admission
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le statut d'une admission SANS LIT (VD-24) : elle existe, les soins sont possibles, les journées ne comptent qu'à partir de l'attribution du lit.
const String hosStatutAttenteLit = 'attente_lit';

/// Le refus de créer l'admission d'un passage décidé « Hospitalisation », ou `null` : décision d'hospitalisation, patient identifié, passage sans admission déjà
/// créée, lit (s'il est choisi) libre.
RefusHosMat? urgRefusAdmission(FicheSuite passage, {required String decision, required String lit, required Set<String> litsOccupes}) {
  if (decision != urgHospitalisation) return null;
  if (_t(passage['patientCode']).isEmpty && _t(passage['patientId']).isEmpty) {
    return const RefusHosMat('URG_ADMISSION_SANS_PATIENT', 'L’admission porte un dossier patient : ce passage n’en a pas.', 'Identifier le patient (dossier) avant de décider l’hospitalisation.');
  }
  if (_t(passage['admissionId']).isNotEmpty) {
    return const RefusHosMat('URG_ADMISSION_DEJA', 'L’admission de ce passage est déjà créée.', 'Ouvrir « Admissions ».');
  }
  if (lit.trim().isNotEmpty && litsOccupes.contains(lit.trim())) {
    return RefusHosMat('LIT_OCCUPE', 'Le lit ${lit.trim()} est déjà occupé.', 'Choisir un lit libre, ou laisser vide : l’admission sera « en attente de lit ».');
  }
  return null;
}

/// LES VALEURS de l'admission d'un passage décidé « Hospitalisation » (à compléter par `hosConstruireAdmission` : chambre, type, référence) : sur le lit choisi
/// (« en cours »), sinon « en attente de lit ». Le diagnostic d'entrée est le motif du passage (le médecin le précise ensuite à l'admission).
FicheSuite urgValeursAdmission(FicheSuite passage, {required String lit, required String service, required String medecin, required String jour}) {
  final sansLit = lit.trim().isEmpty;
  return {
    'patientCode': passage['patientCode'],
    if (_t(passage['patientId']).isNotEmpty) 'patientId': passage['patientId'],
    if (!sansLit) 'lit': lit.trim(),
    if (service.trim().isNotEmpty) 'service': service.trim(),
    if (medecin.trim().isNotEmpty) 'medecinResponsable': medecin.trim(),
    'dateEntree': jour,
    'priseEnCharge': 'plus_8h',
    'diagnosticEntree': _t(passage['motif']),
    'modeEntree': 'urgences',
    'passageUrgenceId': passage['id'],
    'passageUrgenceNumero': passage['numero'],
    'statut': sansLit ? hosStatutAttenteLit : 'en_cours',
  };
}

/// ATTRIBUER UN LIT à une admission en attente de lit : elle passe « en cours » à cette date (les journées comptent à partir de là). Sans lit, ou admission qui
/// n'attend pas de lit : aucun changement (`{}`).
FicheSuite hosPatchAttributionLit(FicheSuite admission, {required String lit, required String jour}) =>
    admission['statut'] == hosStatutAttenteLit && lit.trim().isNotEmpty ? {'statut': 'en_cours', 'litAttribueLe': jour} : const {};

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 3. URGENCES : décision « Transfert » → le courrier de transfert
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le refus d'imprimer le courrier de transfert, ou `null` : passage décidé « Transfert », établissement d'accueil nommé.
RefusHosMat? urgRefusCourrierTransfert(FicheSuite passage) {
  if (passage['decision'] != urgTransfert) {
    return const RefusHosMat('URG_PAS_DE_TRANSFERT', 'Le courrier de transfert suit une décision « Transfert ».', 'Décider le transfert d’abord.');
  }
  if (_t(passage['destination']).isEmpty) {
    return const RefusHosMat('URG_TRANSFERT_DESTINATION', 'Un transfert nomme l’établissement d’accueil.', 'Écrire l’établissement d’accueil.');
  }
  return null;
}

/// LES RUBRIQUES du courrier de transfert (libellé, valeur), lues du passage : ce qui n'est pas écrit se dit « — ». Les premiers soins suivent, un par ligne.
List<(String, String)> urgRubriquesCourrierTransfert(FicheSuite passage, {required String Function(String) libellePriorite}) {
  String v(Object? x) => _t(x).isEmpty ? '—' : _t(x);
  return [
    ('Établissement d’accueil', v(passage['destination'])),
    ('Patient', v('${_t(passage['patient'])} ${_t(passage['patientCode'])}')),
    ('Arrivée aux urgences', v(passage['dateHeure'])),
    ('Motif', v(passage['motif'])),
    ('Priorité au tri', _t(passage['priorite']).isEmpty ? '—' : libellePriorite(_t(passage['priorite']))),
    ('Décision', urgLibelleDecision(_t(passage['decision']))),
    ('Décidé le', v(passage['decisionLe'])),
    ('Médecin', v(passage['medecin'])),
    ('Observations', v(passage['observations'])),
  ];
}

/// Les PREMIERS SOINS du passage, un par ligne (heure, soin, agent).
List<String> urgSoinsCourrierTransfert(FicheSuite passage) => [
      for (final s in (passage['soins'] as List? ?? const []))
        if (s is Map) '${_t(s['dateHeure']).isEmpty ? '—' : _t(s['dateHeure'])} — ${_t(s['acte'])}${_t(s['agent']).isEmpty ? '' : ' (${_t(s['agent'])})'}'
    ];
