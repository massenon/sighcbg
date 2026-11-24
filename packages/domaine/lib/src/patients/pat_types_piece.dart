/// M1 — LES RÉGLAGES D'UN TYPE DE PIÈCE CERTIFIANTE (Direction, 24/11/2026) : exige-t-il un signataire, pendant combien de jours la pièce est-elle valable. Règles en Dart pur, partagées
/// par l'écran « Types de pièces certifiantes », la délivrance (« Certificats & attestations ») et l'impression.
///
/// Rien n'est supposé : un type qui ne dit rien EXIGE un signataire (comportement d'avant) et n'a AUCUN délai de validité (la pièce n'en porte pas).
library;

import 'dart:convert';

import '../format/format_fr.dart' show iso;

/// Un refus nommé : code, motif lisible et geste de correction.
typedef PatRefusType = ({String code, String motif, String geste});

const String codeTypePieceNomRequis = 'TYPE_PIECE_NOM_REQUIS';
const String codeTypePieceDelaiInvalide = 'TYPE_PIECE_DELAI_INVALIDE';
const String codeTypePieceSignataireRequis = 'SIGNATAIRE_REQUIS';

/// Un type exige un signataire, sauf s'il dit expressément `false`.
bool patExigeSignataire(Map<String, Object?>? type) => type?['exigeSignataire'] != false && '${type?['exigeSignataire']}' != 'false';

/// Le délai de validité en jours d'un type ; `null` : aucun délai (la pièce ne porte pas de fin de validité).
int? patDelaiValiditeJours(Map<String, Object?>? type) {
  final v = type?['delaiValiditeJours'];
  if (v == null || '$v'.trim().isEmpty) return null;
  final n = v is num ? v.toInt() : int.tryParse('$v'.trim());
  return n != null && n > 0 ? n : null;
}

/// La dernière date (ISO) à laquelle la pièce délivrée le [dateDelivrance] est valable ; `null` quand le type n'a pas de délai. La date de délivrance compte pour le premier jour.
String? patFinValidite(String dateDelivrance, int? delaiJours) {
  if (delaiJours == null) return null;
  final d = DateTime.tryParse(dateDelivrance);
  if (d == null) return null;
  return iso(DateTime.utc(d.year, d.month, d.day).add(Duration(days: delaiJours - 1)));
}

/// Le refus d'un type de pièce à enregistrer (`null` : recevable) : sigle, intitulé et direction émettrice obligatoires ; délai : un entier d'au moins 1 jour, ou vide.
PatRefusType? patRefusTypePiece(Map<String, Object?> saisie) {
  for (final (k, n) in const [('sigle', 'Sigle de référence'), ('libelle', 'Intitulé de la pièce'), ('direction', 'Direction émettrice')]) {
    if ('${saisie[k] ?? ''}'.trim().isEmpty) {
      return (code: codeTypePieceNomRequis, motif: '« $n » est vide.', geste: 'Renseigner « $n ».');
    }
  }
  final d = '${saisie['delaiValiditeJours'] ?? ''}'.trim();
  if (d.isNotEmpty) {
    final n = int.tryParse(d);
    if (n == null || n < 1) {
      return (code: codeTypePieceDelaiInvalide, motif: 'Le délai de validité doit être un nombre entier de jours, d’au moins 1.', geste: 'Corriger le délai, ou le laisser vide si la pièce n’expire pas.');
    }
  }
  return null;
}

/// Le refus d'une délivrance sans signataire quand le type en exige un.
PatRefusType? patRefusSignataire(Map<String, Object?>? type, String medecin) {
  if (!patExigeSignataire(type) || medecin.trim().isNotEmpty) return null;
  return (code: codeTypePieceSignataireRequis, motif: 'Ce type de pièce exige un médecin signataire.', geste: 'Choisir le médecin signataire.');
}

/// Pour les tests de forme : le JSON d'un refus.
String patRefusTypeJson(PatRefusType r) => jsonEncode({'code': r.code, 'motif': r.motif, 'geste': r.geste});
