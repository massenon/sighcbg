/// M1 — TYPES DE PIÈCE CERTIFIANTE ET MODÈLES DE TRAME (Direction, 23/11/2026).
///
/// Une SEULE source des types de certificat : la collection `typesPiece` (« Certificats & attestations »). Les gabarits de texte (trames : repos, initial, guérison, grossesse…) restent écrits
/// dans `cfa_regles.dart` ; ce fichier les RELIE aux types de pièce : un type porte (champ `trame`, sinon le défaut ci-dessous) la trame qui pré-remplit le corps de la pièce.
///
///  * trois types sont ajoutés, marqués « à valider » (sigle, direction : propositions ; prix : à valider, AUCUN prix inventé) : « Certificat de repos », « Certificat initial » (constatation
///    initiale) et « Certificat de guérison » ;
///  * l'attestation de grossesse lit sa trame ET le réglage daté du terme maximal (`consultation.termeMaxCertificatSemaines`) : un terme hors de 1 à ce maximum est un refus nommé.
library;

import '../configuration/cfa_regles.dart';
import '../format/format_fr.dart';
import 'pat_pieces.dart';

/// Le motif porté par la fiche amorcée de chacun des trois types : ce qui reste à valider.
const String patMotifTypesCertificatsAValider =
    'Type de pièce créé par la Direction le 23/11/2026 (le gabarit de texte existait sans type de pièce) : sigle et direction proposés, prix à valider ; aucun prix n’a été inventé. À valider par la Direction.';

/// Les trois types créés le 23/11/2026. Le sigle et la direction sont des PROPOSITIONS ; la prestation de grille (`tarifCode`) est ouverte SANS PRIX (« à valider »).
const patTypesPieceCertificatsDirection = <PatTypePiece>[
  PatTypePiece('TPC17', 'CRP', 'Certificat de repos', 'DG/DE', 'CERT-REP', null, null),
  PatTypePiece('TPC18', 'CIN', 'Certificat initial', 'DG/DE', 'CERT-INI', null, null),
  PatTypePiece('TPC19', 'CGU', 'Certificat de guérison', 'DG/DE', 'CERT-GUE', null, null),
];

/// La trame (identifiant de `cfaTypesCertificat`) de chaque type qui en porte une PAR DÉFAUT : l'attestation de grossesse (TPC01) et les trois types créés. Une fiche `typesPiece` qui porte
/// `trame` l'emporte (donnée en base).
const patTramesParDefaut = <String, String>{
  'TPC01': 'grossesse',
  'TPC17': 'repos',
  'TPC18': 'initial',
  'TPC19': 'guerison',
};

/// L'identifiant de la trame du type [typeId] (fiche [fiche] du type si on l'a), ou `null` : le corps de la pièce est alors un texte libre.
String? patTrameDuType(String typeId, [Map<String, Object?>? fiche]) {
  final f = '${fiche?['trame'] ?? ''}'.trim();
  final id = f.isNotEmpty ? f : patTramesParDefaut[typeId];
  return id != null && cfaTypeCertificat(id) != null ? id : null;
}

/// La fiche `typesPiece` d'un des trois types, à amorcer, ou `null` si elle existe déjà (même identifiant ou même prestation) ou si son sigle est pris par un autre type.
Map<String, Object?>? patFicheTypeCertificatAAmorcer(PatTypePiece t, Iterable<Map<String, Object?>> typesPiece) {
  final f = patFicheTypePieceAAmorcer(t, typesPiece, motifAValider: patMotifTypesCertificatsAValider);
  if (f == null) return null;
  return {...f, 'trame': patTramesParDefaut[t.id], 'source': 'Décision de la Direction du 23/11/2026'};
}

/// La prestation de grille d'un des trois types : identité SEULE, aucune version de prix (« jamais tarifé » : le prix est à valider, par « Tarifs et prix »).
Map<String, Object?> patPrestationTypeCertificat(PatTypePiece t) => {
      'id': t.tarifCode,
      'code': t.tarifCode,
      'codeGrille': t.tarifCode,
      'codesAlias': [t.tarifCode],
      'libelle': t.libelle,
      'famille': 'CERTIFICAT',
      'statut': 'actif',
      'typePieceId': t.id,
      'aValider': true,
      'source': 'Type de pièce créé le 23/11/2026 : prestation sans prix, prix à valider (aucun prix proposé par le logiciel).',
    };

/// Les champs à saisir pour la trame [trameId] (clés de `cfaChampsCertificat`), dans l'ordre de la trame.
List<String> patChampsTrame(String trameId) => cfaTypeCertificat(trameId)?.champs ?? const [];

/// Le refus nommé de la saisie d'une trame (`null` : recevable). Le TERME d'un certificat de grossesse est borné par le réglage en vigueur [termeMax] (de 1 à ce nombre de semaines) ; un champ
/// de la trame laissé vide est refusé, nommé, avec le geste de correction.
({String code, String motif, String geste})? patRefusTrame(String trameId, Map<String, Object?> valeurs, {required int termeMax}) {
  for (final k in patChampsTrame(trameId)) {
    final v = valeurs[k];
    final libelle = cfaChampsCertificat[k]?.libelle ?? k;
    if (v == null || '$v'.trim().isEmpty) {
      return (code: 'TRAME_CHAMP_REQUIS', motif: 'La mention « $libelle » est vide : le corps du certificat resterait à points de suspension.', geste: 'Renseigner « $libelle ».');
    }
    if (k == 'termeSemaines') {
      final e = cfaErreurTerme(v, termeMax);
      if (e != null) return (code: 'TERME_HORS_BORNES', motif: e, geste: 'Corriger le terme (réglage « terme maximal d’un certificat de grossesse », daté).');
    }
  }
  return null;
}

/// Le corps de la pièce : la trame [trameId] composée avec le [praticien], le [patient] et les [valeurs] saisies ; [complement] (texte libre) est ajouté après.
String patComposerContenu(String trameId, Map<String, Object?> valeurs, {required String praticien, required String patient, String complement = '', String? modele}) {
  final t = cfaTypeCertificat(trameId);
  if (t == null) return complement.trim();
  // [modele] : le texte de la version du modèle en vigueur à la date de délivrance (`patCorpsModele`) ; absent, la graine du code.
  final corps = cfaComposerCertificat(modele ?? t.trame,{...valeurs, 'praticien': praticien, 'patient': patient});
  final suite = complement.trim();
  return suite.isEmpty ? corps : '$corps\n$suite';
}

/// Le texte du prix d'un type de pièce, tel que l'écran le dit : montant, « prix à valider » (prestation sans prix en vigueur) ou « non tarifé » (aucune prestation).
String patTextePrixType({required bool tarife, required num? prix}) =>
    !tarife ? 'non tarifé' : (prix == null ? 'prix à valider' : money(prix));
