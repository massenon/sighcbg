/// M1 — TYPES DE PIÈCE CERTIFIANTE ET MODÈLES DE TRAME (Direction, 23/11/2026 ; 25/11/2026 : le jeu des types est vidé, aucune liste de types en dur).
///
/// Une SEULE source des types de certificat : la collection `typesPiece` (« Types de pièces certifiantes »). Les gabarits de texte (trames : repos, initial, guérison, grossesse…) restent écrits
/// dans `cfa_regles.dart` (configuration du logiciel, pas du jeu) ; ce fichier les RELIE aux types de pièce : un type porte, dans son champ `trame` (en base, choisi à l'écran ou importé), la trame
/// qui pré-remplit le corps de la pièce. Aucun type n'a plus de trame « par défaut » écrite dans le code.
///
///  * l'attestation de grossesse lit sa trame ET le réglage daté du terme maximal (`consultation.termeMaxCertificatSemaines`) : un terme hors de 1 à ce maximum est un refus nommé.
library;

import '../configuration/cfa_regles.dart';
import '../format/format_fr.dart';

/// L'identifiant de la trame du type [typeId] (fiche [fiche] du type), ou `null` : le corps de la pièce est alors un texte libre. La trame se lit du champ `trame` de la fiche, jamais d'une
/// table du code ; une trame inconnue des gabarits est ignorée.
String? patTrameDuType(String typeId, [Map<String, Object?>? fiche]) {
  final id = '${fiche?['trame'] ?? ''}'.trim();
  return id.isNotEmpty && cfaTypeCertificat(id) != null ? id : null;
}

/// Les trames proposées à l'écran et à l'import d'un type : les gabarits de `cfa_regles.dart` (identifiant, libellé).
List<(String, String)> patTramesProposees() => [for (final t in cfaTypesCertificat) (t.id, t.libelle)];

/// LA REPRISE DES TRAMES D'AVANT LE 25/11/2026 (migration non destructive) : jusque-là, l'attestation de grossesse livrée (`TPC01`) recevait sa trame d'une table du code, sans la porter en
/// base. Un poste déjà chargé garde ce comportement : la fiche `TPC01` SANS champ `trame` reçoit `trame: grossesse`, une fois. Une fiche qui porte déjà `trame` (même vide : choix de la
/// clinique) n'est jamais touchée ; rejouée, la reprise ne rend rien. Rend, par identifiant, le patch à écrire.
Map<String, Map<String, Object?>> patTramesAReprendre(Iterable<Map<String, Object?>> types) => {
      for (final t in types)
        if (t['id'] == _typeTrameHeritee.$1 && !t.containsKey('trame')) '${t['id']}': {'trame': _typeTrameHeritee.$2}
    };
const _typeTrameHeritee = ('TPC01', 'grossesse');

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
