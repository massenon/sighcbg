/// LA DÉCISION SIGNÉE, déposée par un poste rattaché et appliquée par la MÈRE (décision AD du 23/11/2026, confirmée le soir).
///
/// Sur un poste rattaché, un « Oui » vaut PROPOSITION, même celui de la Direction : la décision revient à la DAF ou à la Direction sur la mère. En plus, la Direction peut VALIDER À DISTANCE : elle
/// dépose une décision SIGNÉE (auteur, rôle, date et heure, motif, empreinte) que la mère applique sous le rôle de l'auteur, APRÈS avoir contrôlé chez elle le droit réservé
/// ([gesteValiderADistance]) ; sans ce droit, refus nommé et rien n'est écrit.
///
/// L'empreinte est un SCEAU D'INTÉGRITÉ (SHA-256 de l'objet décidé, de la décision, de l'auteur, du rôle, de la date et du motif) : elle prouve que la décision que la mère applique est celle que
/// l'auteur a signée, pas que l'auteur est celui qu'il dit (celui-là vient de la session et du compte signataire, vérifiés par la mère).
library;

import 'dart:convert';

import '../documents/doc_sha256.dart';

/// Les codes de refus nommés.
class CodeDecisionSignee {
  static const reservee = 'VALIDATION_A_DISTANCE_RESERVEE';
  static const empreinteInvalide = 'EMPREINTE_INVALIDE';
  static const incomplete = 'DECISION_SIGNEE_INCOMPLETE';
  static const motifRequis = 'MOTIF_REQUIS';
  static const decisionInconnue = 'DECISION_INCONNUE';
}

/// Un refus de la décision signée : code, motif lisible, geste de correction.
class RefusDecisionSignee {
  const RefusDecisionSignee(this.code, this.motif, this.geste);
  final String code, motif, geste;
}

/// L'empreinte d'une décision : l'objet décidé (`prix:<identifiant de version>`), « oui » ou « non », l'auteur, son rôle, l'instant (ISO 8601 UTC) et le motif.
String decisionSigneeEmpreinte({required String objet, required String decision, required String auteur, required String role, required String le, required String motif}) =>
    docSha256(utf8.encode('DECSIG1|$objet|$decision|${auteur.trim()}|$role|$le|${motif.trim()}'));

/// Les champs de signature à poser sur la fiche déposée. Refus nommé si la décision n'est pas « oui » ou « non », si l'auteur ou le rôle manquent ou si le motif est vide (une validation à
/// distance se motive : elle remplace la présence de l'auteur).
({RefusDecisionSignee? refus, Map<String, Object?>? champs}) decisionSigneeComposer(
    {required String objet, required String decision, required String auteur, required String role, required String le, required String motif}) {
  if (decision != 'oui' && decision != 'non') {
    return (refus: const RefusDecisionSignee(CodeDecisionSignee.decisionInconnue, 'la décision signée est « oui » ou « non »', 'Choisir Oui ou Non.'), champs: null);
  }
  if (auteur.trim().isEmpty || role.isEmpty || le.isEmpty || objet.isEmpty) {
    return (refus: const RefusDecisionSignee(CodeDecisionSignee.incomplete, 'une décision signée porte son auteur, son rôle, sa date et son objet', 'Ouvrir une session, puis recommencer.'), champs: null);
  }
  if (motif.trim().isEmpty) {
    return (refus: const RefusDecisionSignee(CodeDecisionSignee.motifRequis, 'une validation à distance se motive', 'Saisir le motif de la décision.'), champs: null);
  }
  return (
    refus: null,
    champs: {
      'signeePar': auteur.trim(),
      'signeeRole': role,
      'signeeLe': le,
      'signeeMotif': motif.trim(),
      'signeeObjet': objet,
      'signeeDecision': decision,
      'signeeEmpreinte': decisionSigneeEmpreinte(objet: objet, decision: decision, auteur: auteur, role: role, le: le, motif: motif),
    }
  );
}

/// Contrôle fait PAR LA MÈRE avant d'appliquer : la signature est complète et l'empreinte se recalcule (sinon `EMPREINTE_INVALIDE`, la fiche a été altérée), puis le droit réservé [peutADistance]
/// du rôle de l'auteur, lu dans la matrice de la mère (sinon `VALIDATION_A_DISTANCE_RESERVEE`). `null` : la décision peut être appliquée.
RefusDecisionSignee? decisionSigneeControler(Map<String, Object?> d, {required bool peutADistance}) {
  String s(String k) => '${d[k] ?? ''}';
  if (s('signeePar').isEmpty || s('signeeRole').isEmpty || s('signeeLe').isEmpty || s('signeeObjet').isEmpty || s('signeeEmpreinte').isEmpty) {
    return const RefusDecisionSignee(CodeDecisionSignee.incomplete, 'la décision signée est incomplète (auteur, rôle, date, objet ou empreinte manquent)', 'La signer de nouveau depuis le poste.');
  }
  final attendue = decisionSigneeEmpreinte(objet: s('signeeObjet'), decision: s('signeeDecision'), auteur: s('signeePar'), role: s('signeeRole'), le: s('signeeLe'), motif: s('signeeMotif'));
  if (attendue != s('signeeEmpreinte')) {
    return const RefusDecisionSignee(CodeDecisionSignee.empreinteInvalide, 'l’empreinte de la décision signée ne correspond pas à son contenu : elle a été altérée', 'La signer de nouveau depuis le poste.');
  }
  if (!peutADistance) {
    return RefusDecisionSignee(CodeDecisionSignee.reservee, 'le rôle « ${s('signeeRole')} » n’a pas, chez la mère, le droit de valider à distance', 'Décider depuis le poste mère, ou demander ce droit à l’administrateur (« Rôles & permissions »).');
  }
  return null;
}
