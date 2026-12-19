/// M1 — LE CONTRÔLE D'ALLERGIE À LA PRESCRIPTION (Direction, 06/12/2026) : « alerte BLOQUANTE à la prescription d'un médicament auquel le patient est allergique ; levée
/// seulement par le prescripteur, avec un motif tracé ».
///
/// La correspondance se lit sur les DONNÉES : les allergies du dossier du patient, et, sur la fiche du produit, sa DCI (`dci`), sa classe (`classe`,
/// `classeTherapeutique`) et sa désignation. Aucune table d'allergènes n'est écrite ici : un produit dont la fiche ne porte ni DCI ni classe n'est rapproché que par sa
/// désignation (c'est ce que le référentiel des produits porte aujourd'hui ; la DCI et la classe s'y ajoutent par l'import du référentiel, sans une ligne de code).
/// Fonction PURE, exposée pour la prescription (ordonnance, pharmacie) : elle ne refuse rien elle-même, elle NOMME l'alerte ; la levée se construit ici et se trace par l'appelant.
library;

import '../format/recherche.dart';
import 'pat_patients.dart';

/// Les allergies du dossier : une liste, ou un texte séparé par « ; » ou « , ». « Aucune allergie connue » et les vides ne comptent pas.
List<String> patAllergiesDuPatient(FichePat? patient) {
  final v = patient?['allergies'];
  final brut = v is List ? [for (final x in v) '$x'] : '${v ?? ''}'.split(RegExp(r'[;,]'));
  return [
    for (final a in brut)
      if (a.trim().isNotEmpty && a.trim() != patAucuneAllergie) a.trim()
  ];
}

/// Une alerte d'allergie : l'allergie du dossier, le produit, et par quoi ils se rapprochent (`dci`, `classe`, `designation`).
class AlerteAllergie {
  const AlerteAllergie({required this.allergie, required this.produit, required this.par});
  final String allergie;
  final String produit;
  final String par;

  String get code => 'ALLERGIE_PATIENT';
  String get motif => 'Le patient est allergique à « $allergie » : « $produit » lui correspond (${switch (par) { 'dci' => 'DCI', 'classe' => 'classe', _ => 'désignation' }}).';
  String get geste => 'Choisir un autre médicament, ou lever l’alerte : seul le prescripteur le peut, avec un motif écrit, qui est tracé.';
  String get message => '$motif $geste ($code)';
}

bool _correspond(String allergie, Object? texte) {
  final a = normaliser(allergie).trim();
  final t = normaliser('${texte ?? ''}');
  if (a.length < 3 || t.isEmpty) return false;
  return RegExp('(^|[^a-z0-9])${RegExp.escape(a)}').hasMatch(t);
}

/// Le produit correspond-il à une allergie du patient ? `null` : aucune alerte. La DCI d'abord, puis la classe, puis la désignation.
AlerteAllergie? patControleAllergie(FichePat? patient, FichePat produit) {
  final nom = '${produit['designation'] ?? produit['libelle'] ?? produit['code'] ?? ''}';
  for (final a in patAllergiesDuPatient(patient)) {
    if (_correspond(a, produit['dci'])) return AlerteAllergie(allergie: a, produit: nom, par: 'dci');
    if (_correspond(a, produit['classe']) || _correspond(a, produit['classeTherapeutique'])) return AlerteAllergie(allergie: a, produit: nom, par: 'classe');
    if (_correspond(a, nom)) return AlerteAllergie(allergie: a, produit: nom, par: 'designation');
  }
  return null;
}

/// Toutes les alertes d'une prescription (une par ligne concernée, dans l'ordre des lignes).
List<AlerteAllergie> patControleAllergies(FichePat? patient, Iterable<FichePat> produits) =>
    [for (final p in produits) if (patControleAllergie(patient, p) case final a?) a];

/// Le refus d'une levée : qui lève n'est pas le prescripteur, ou le motif manque.
class RefusLeveeAllergie implements Exception {
  const RefusLeveeAllergie(this.code, this.motif, this.geste);
  final String code;
  final String motif;
  final String geste;
  String get message => '$motif $geste ($code)';
  @override
  String toString() => message;
}

/// LA LEVÉE de l'alerte : par le PRESCRIPTEUR seulement ([auteur] doit être [prescripteur]), avec un motif. Rend la trace à écrire sur la ligne prescrite et au journal.
FichePat patLeverAlerteAllergie(AlerteAllergie alerte, {required String prescripteur, required String auteur, required String motif, required DateTime maintenant}) {
  if (prescripteur.trim().isEmpty || normaliser(prescripteur) != normaliser(auteur)) {
    throw const RefusLeveeAllergie('LEVEE_RESERVEE_PRESCRIPTEUR', 'Seul le prescripteur peut lever une alerte d’allergie.', 'Faire lever l’alerte par le prescripteur de l’ordonnance.');
  }
  if (motif.trim().isEmpty) {
    throw const RefusLeveeAllergie('MOTIF_REQUIS', 'La levée d’une alerte d’allergie demande un motif.', 'Écrire pourquoi le médicament est prescrit malgré l’allergie.');
  }
  return {
    'allergieLevee': true,
    'allergie': alerte.allergie,
    'allergiePar': alerte.par,
    'allergieLeveePar': prescripteur.trim(),
    'allergieLeveeMotif': motif.trim(),
    'allergieLeveeLe': maintenant.toUtc().toIso8601String(),
  };
}
