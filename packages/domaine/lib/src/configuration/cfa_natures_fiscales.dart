/// LES NATURES FISCALES DES PIÈCES DE VENTE (Configuration v2, 07/12/2026) : ce que la clinique émet, et ce qui passe ou non par la normalisation MECeF.
///
/// Ce tableau DÉCRIT les règles en vigueur (décisions de la Direction du 06/12/2026), il ne les change pas :
///  * avec MECeF : la facture de vente (type FV de l'e-MCF, normalisée sur la facture entière), l'avoir (FA, référence de la facture d'origine), la facture à un tiers payeur
///    (FV avec acheteur) ; la pro-forma N'EST PAS normalisée (document sans valeur fiscale) ;
///  * sans MECeF, mention « Non fiscalisé » : le relevé récapitulatif de créances d'assurance (jamais re-normalisé, il porte les codes MECeF des factures qu'il regroupe) et le
///    bon de prise en charge du personnel M10 (avantage interne, aucun appel e-MCF).
/// Le PRÉFIXE et le COMPTEUR de chacune viennent du référentiel de numérotation unique (`numerotation.dart`, séries datées, réglables à « Numérotation des pièces ») : aucun
/// numéro n'est écrit ici. Fonctions PURES.
library;

import '../numerotation/numerotation.dart';

/// La mention imprimée sur une pièce qui ne passe pas par la normalisation.
const String mentionNonFiscalise = 'Non fiscalisé';

/// Une nature fiscale de pièce.
class NatureFiscale {
  const NatureFiscale({
    required this.code,
    required this.libelle,
    required this.serie,
    required this.collection,
    required this.normalisee,
    this.typeDgi,
    this.mention,
    required this.regle,
  });

  /// Identifiant stable (jamais imprimé).
  final String code;
  final String libelle;

  /// La série du référentiel de numérotation (préfixe, millésime, rang).
  final String serie;

  /// La collection où les pièces émises portent leur numéro (le compteur se lit sur elles).
  final String collection;

  /// Passe-t-elle par la normalisation MECeF ?
  final bool normalisee;

  /// Le type de facture e-MCF (FV, FA) quand elle est normalisée ; `null` sinon.
  final String? typeDgi;

  /// La mention imprimée (« Non fiscalisé ») quand elle ne l'est pas.
  final String? mention;

  /// La règle appliquée, en une phrase.
  final String regle;
}

/// Le tableau des natures (dans l'ordre de l'écran) : quatre relèvent de la caisse fiscale, deux en sont exclues.
const List<NatureFiscale> naturesFiscales = [
  NatureFiscale(
      code: 'facture-vente',
      libelle: 'Facture de vente',
      serie: 'caisse.factures',
      collection: 'factures',
      normalisee: true,
      typeDgi: 'FV',
      regle: 'La facture entière (montant brut) est normalisée dès le passage en caisse ; la part assureur devient une créance sur la compagnie.'),
  NatureFiscale(
      code: 'avoir',
      libelle: 'Avoir (facture d’avoir)',
      serie: 'caisse.avoirs',
      collection: 'avoirs',
      normalisee: true,
      typeDgi: 'FA',
      regle: 'Normalisé avec la référence et le code MECeF de la facture d’origine ; il ne contre-passe que la part imputée.'),
  NatureFiscale(
      code: 'proforma',
      libelle: 'Facture pro-forma',
      serie: 'caisse.proformas',
      collection: 'factures',
      normalisee: false,
      regle: 'Devis sans valeur fiscale : JAMAIS normalisée, numérotée dans sa propre série.'),
  NatureFiscale(
      code: 'facture-tiers',
      libelle: 'Facture à un tiers payeur',
      serie: 'caisse.factures-tiers',
      collection: 'facturesTiers',
      normalisee: true,
      typeDgi: 'FV',
      regle: 'Vente normalisée distincte, adressée au tiers identifié par son IFU ; réglée par chèque ou virement.'),
  NatureFiscale(
      code: 'releve-assurance',
      libelle: 'Relevé récapitulatif de créances d’assurance',
      serie: 'assurances.factures-meres',
      collection: 'facturesMere',
      normalisee: false,
      mention: mentionNonFiscalise,
      regle: 'Jamais re-normalisé : il porte les numéros et codes MECeF des factures individuelles déjà signées.'),
  NatureFiscale(
      code: 'bon-m10',
      libelle: 'Bon de prise en charge du personnel (M10)',
      serie: 'rh.bons-personnel',
      collection: 'bonsPersonnel',
      normalisee: false,
      mention: mentionNonFiscalise,
      regle: 'Avantage interne : aucun appel e-MCF, aucun code MECeF, aucune écriture de vente ; ticket interne avec QR de contrôle.'),
];

/// La nature fiscale d'un code, `null` si inconnue.
NatureFiscale? natureFiscale(String code) => naturesFiscales.where((n) => n.code == code).firstOrNull;

/// Ce que l'écran affiche d'une nature à une date : le préfixe en vigueur, le format, le COMPTEUR (le plus grand rang déjà porté dans la série, cette année pour une série
/// annuelle) et le prochain numéro. [numerosEmis] : les numéros (ou les fiches) de la collection de la nature, archivées comprises (un numéro ne se réutilise jamais).
({String prefixe, String format, int compteur, String prochain}) etatNatureFiscale(NatureFiscale n, String date, Iterable<Object?> numerosEmis) {
  final s = Numerotation.serie(n.serie, date: date);
  return (
    prefixe: s.prefixe,
    format: s.formatLisible,
    compteur: rangMaximal(n.serie, date: date, existants: numerosEmis),
    prochain: numeroSuivant(n.serie, date: date, existants: numerosEmis),
  );
}
