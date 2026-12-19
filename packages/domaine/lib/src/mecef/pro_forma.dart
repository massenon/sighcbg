/// TANT QUE LE MECeF N'EST PAS ACTIF, TOUTE FACTURE ÉMISE EST UNE PRO-FORMA (règle énoncée le 10/12/2026) : « Tant que le MECeF ou le boîtier n'est pas actif,
/// toutes les factures émises sont des PRO-FORMA, et leur titre aussi. »
///
/// Ce fichier dit, pour une pièce de caisse, ce qu'elle EST À L'IMPRESSION (titre, mention) : une facture normalisée n'existe que lorsque le module MECeF est en
/// service (bascule P0-5) ET que la pièce a réellement été certifiée par le boîtier ou l'e-MECeF (état stocké `valide` et numéro porté, [porteBlocFiscal]). Dans tous
/// les autres cas (module fermé, boîtier non relié ou non activé, e-MECeF non configuré, transmission en cours, refus, expiration), la pièce s'imprime « FACTURE
/// PRO-FORMA » avec la mention qu'elle n'est pas une facture normalisée, et dit pourquoi. Rien n'est fabriqué : ni code, ni QR, ni compteurs.
///
/// Ce que la règle NE CHANGE PAS ici (décisions antérieures, contradictions consignées le 10/12/2026 dans DECISIONS, à trancher par la Direction) : la pièce garde son numéro
/// de la série des factures (`FN-AAAA-`), son encaissement, son écriture comptable (comptabilité à l'encaissement, 07/12/2026) et son état fiscal `en_attente` ; elle se
/// normalise a posteriori par la retransmission existante, et sa réimpression porte alors le titre et le bloc fiscal de la facture normalisée. La pro-forma DEVIS
/// (`proforma: true`, série `PRO-AAAA-`, écran « Factures pro-forma ») reste une estimation, sans encaissement ni écriture.
library;

import 'etats.dart';
import 'normalisation.dart' show estBonPriseEnChargePersonnel;

/// Ce qu'une pièce de caisse est à l'impression.
enum NatureFactureImprimee {
  /// Facture normalisée : MECeF en service et pièce certifiée (code MECeF/DGI, NIM, compteurs, QR).
  normalisee,

  /// Facture émise mais NON normalisée : pro-forma (règle du 10/12/2026).
  proFormaNonNormalisee,

  /// Pro-forma DEVIS : estimation établie avant toute vente (`proforma: true`).
  proFormaDevis,

  /// Bon de prise en charge du personnel : non fiscalisé (Direction, 06/12/2026), ni facture ni pro-forma.
  bonPersonnel,
}

/// La nature imprimée d'une pièce. [mecefEnService] : l'état du module MECEF lu par l'appelant dans les fermetures en vigueur (`CfbFermetures.mecefEnService`).
NatureFactureImprimee natureFactureImprimee(Map<String, Object?> piece, {required bool mecefEnService}) {
  if (piece['proforma'] == true) return NatureFactureImprimee.proFormaDevis;
  if (estBonPriseEnChargePersonnel(piece)) return NatureFactureImprimee.bonPersonnel;
  // Certifiée : l'état `valide` et le numéro porté ([porteBlocFiscal]), ou le code MECeF/DGI rendu par le dispositif à la confirmation.
  final certifiee = porteBlocFiscal(piece) || (piece['statutMecef'] == 'valide' && '${piece['codeMecefDgi'] ?? ''}'.trim().isNotEmpty);
  if (mecefEnService && piece['factureSimple'] != true && certifiee) return NatureFactureImprimee.normalisee;
  return NatureFactureImprimee.proFormaNonNormalisee;
}

/// Vrai quand la pièce s'imprime comme une PRO-FORMA (devis, ou facture émise non normalisée).
bool factureImprimeeProForma(Map<String, Object?> piece, {required bool mecefEnService}) {
  final n = natureFactureImprimee(piece, mecefEnService: mecefEnService);
  return n == NatureFactureImprimee.proFormaDevis || n == NatureFactureImprimee.proFormaNonNormalisee;
}

/// Le titre imprimé d'une pièce de caisse.
const String titreFactureNormalisee = 'Facture normalisée';
const String titreFactureProForma = 'Facture pro-forma';
const String titreBonPersonnel = 'Bon de prise en charge du personnel';

String titreFactureImprimee(NatureFactureImprimee n) => switch (n) {
      NatureFactureImprimee.normalisee => titreFactureNormalisee,
      NatureFactureImprimee.proFormaNonNormalisee || NatureFactureImprimee.proFormaDevis => titreFactureProForma,
      NatureFactureImprimee.bonPersonnel => titreBonPersonnel,
    };

/// Pourquoi une pièce émise n'est pas normalisée, dit en clair (jamais un code seul).
String raisonNonNormalisee(Map<String, Object?> piece, {required bool mecefEnService}) {
  if (!mecefEnService) return 'le module MECeF n’est pas en service';
  if (piece['factureSimple'] == true) return 'facture simple, non transmise au dispositif MECeF';
  return switch ('${piece['statutMecef'] ?? ''}') {
    'rejete' => 'la normalisation a été refusée',
    'expiree' => 'la demande de normalisation a expiré',
    'a_verifier' => 'la normalisation est à vérifier',
    'en_attente' => 'le boîtier MECeF ou l’e-MECeF n’est pas actif : la normalisation est en attente',
    _ => 'la pièce n’a pas été transmise au dispositif MECeF',
  };
}

/// La mention imprimée sur une pièce émise non normalisée.
String mentionFactureProFormaNonNormalisee(Map<String, Object?> piece, {required bool mecefEnService}) =>
    'FACTURE PRO-FORMA : ce document n’est pas une facture normalisée (${raisonNonNormalisee(piece, mecefEnService: mecefEnService)}). '
    'Il ne porte ni code MECeF/DGI, ni QR code, ni compteurs. Une fois la pièce certifiée, sa réimpression est la facture normalisée.';

/// La mention imprimée sur une pro-forma devis (inchangée).
const String mentionFactureProFormaDevis =
    'Facture pro-forma — document non fiscal, établi à titre d’estimation. Elle ne vaut pas facture normalisée et ne peut servir de justificatif comptable.';

/// La mention imprimée sur une facture normalisée.
const String mentionFactureNormalisee = 'Facture normalisée conforme au dispositif de facturation électronique en vigueur en République du Bénin.';

/// La mention imprimée sur un bon de prise en charge du personnel.
const String mentionBonPersonnelNonFiscalise = 'Bon de prise en charge interne du personnel : non fiscalisé, ce n’est pas une facture.';

/// La mention de la pièce, selon sa nature.
String mentionFactureImprimee(Map<String, Object?> piece, {required bool mecefEnService}) =>
    switch (natureFactureImprimee(piece, mecefEnService: mecefEnService)) {
      NatureFactureImprimee.normalisee => mentionFactureNormalisee,
      NatureFactureImprimee.proFormaNonNormalisee => mentionFactureProFormaNonNormalisee(piece, mecefEnService: mecefEnService),
      NatureFactureImprimee.proFormaDevis => mentionFactureProFormaDevis,
      NatureFactureImprimee.bonPersonnel => mentionBonPersonnelNonFiscalise,
    };

/// La mention COURTE (ticket 80 mm) d'une pièce émise non normalisée.
String mentionCourteProForma(Map<String, Object?> piece, {required bool mecefEnService}) =>
    'Ce document n’est pas une facture normalisée (${raisonNonNormalisee(piece, mecefEnService: mecefEnService)}).';
