import 'package:flutter/material.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import 'sp_commun.dart' show RefusSpec;

/// LES PRESTATIONS DES SPÉCIALITÉS RÉALISÉES PAR UN PRESTATAIRE EXTERNE (Direction, 23/11/2026). Les modales d'ajout d'une prestation d'une spécialité (« Nouvelle consultation » de chaque
/// spécialité, « Nouvelle visite » de la médecine du travail) proposent « Prestation réalisée par : personne de la clinique / prestataire externe ». Pour un prestataire externe : le prestataire
/// (liste des fiches de M10 « Prestataires externes » + « Autre prestataire… » à saisie libre qui crée la fiche), la rémunération de cette prestation (par défaut le tarif par acte du prestataire)
/// et la référence de sa pièce. UNE SOURCE : la collection `prestataires` de M10, son tarif par acte et son compteur d'actes réalisés ; aucun second modèle. Les règles sont dans
/// `spec_prestataire.dart` du domaine.

/// Les champs « Prestation réalisée par » à poser dans une modale d'ajout. Le champ « Praticien » de la modale (personne de la clinique) ne s'affiche que pour la clinique : voir [condition].
List<ChampDef> champsPrestationExterne(Magasin m) {
  final prestataires = trierPar<Fiche>(m.collection('prestataires').actives, (p) => '${p['nom']}'.toLowerCase());
  const externe = (controle: 'realisePar', quand: [specRealiseParExterne]);
  return [
    const ChampDef(
        nom: 'realisePar',
        libelle: 'Prestation réalisée par',
        type: TypeChamp.select,
        requis: true,
        recherche: false,
        options: [OptionChamp(specRealiseParClinique, 'Une personne de la clinique'), OptionChamp(specRealiseParExterne, 'Un prestataire externe')],
        aide: 'Un prestataire externe est un intervenant extérieur rémunéré à l’acte (écran « Prestataires externes »).'),
    ChampDef(
        nom: 'prestataireId',
        libelle: 'Prestataire externe',
        type: TypeChamp.select,
        requis: true,
        sansPreselection: true,
        condition: externe,
        options: [
          for (final p in prestataires) OptionChamp('${p['id']}', '${p['nom']}${'${p['specialite'] ?? ''}'.isEmpty ? '' : ' — ${p['specialite']}'}'),
          const OptionChamp(specChoixAutrePrestataire, 'Autre prestataire…'),
        ]),
    const ChampDef(
        nom: 'prestataireAutre',
        libelle: 'Nom du prestataire',
        requis: true,
        condition: (controle: 'prestataireId', quand: [specChoixAutrePrestataire]),
        aide: 'La fiche du prestataire est créée à l’écran « Prestataires externes » (tarif par acte à fournir, spécialité et IFU à compléter) et proposée ensuite dans la liste.'),
    const ChampDef(
        nom: 'remunerationPrestataire',
        libelle: 'Rémunération du prestataire pour cette prestation (FCFA)',
        type: TypeChamp.nombre,
        condition: externe,
        aide: 'Rémunération à l’acte. Laisser vide : le tarif par acte du prestataire s’applique ; sans tarif remis, la rémunération reste « à valider » (jamais zéro).'),
    const ChampDef(
        nom: 'referencePrestataire',
        libelle: 'Référence ou pièce du prestataire',
        condition: externe,
        aide: 'Numéro de la facture, du bon ou du compte rendu remis par le prestataire (facultatif).'),
  ];
}

/// La prestation externe résolue d'une saisie : rien n'est écrit tant que [ecrire] n'est pas appelé.
class PrestationExterne {
  PrestationExterne._(this.prestataire, this.remuneration, this.reference);
  final SpecPrestataireRetenu prestataire;
  final ({num? montant, bool aValider, String source, SpecRefusPrestataire? refus}) remuneration;
  final Object? reference;

  /// Le nom porté sur la consultation comme « praticien » (le prestataire signe la prestation).
  String get nom => prestataire.nom;
}

/// Résout la saisie d'une modale : `null` quand la prestation est réalisée par la clinique ; sinon la prestation externe. Lève [RefusSpec] (refus nommé, `CODE — motif geste`) AVANT toute écriture.
PrestationExterne? resoudrePrestationExterne(Magasin m, Map<String, Object?> v) {
  if ('${v['realisePar'] ?? specRealiseParClinique}' != specRealiseParExterne) return null;
  final r = specResoudrePrestataire(v['prestataireId'], nomLibre: v['prestataireAutre'], prestataires: m.collection('prestataires').toutes);
  if (r.prestataire == null) throw RefusSpec('${r.refus!.code} — ${r.refus!.motif} ${r.refus!.geste}');
  final rem = specRemunerationExterne(r.prestataire!, v['remunerationPrestataire']);
  if (rem.refus != null) throw RefusSpec('${rem.refus!.code} — ${rem.refus!.motif} ${rem.refus!.geste}');
  return PrestationExterne._(r.prestataire!, rem, v['referencePrestataire']);
}

/// Écrit la prestation externe : crée la fiche du prestataire saisi librement (modèle de M10, tarif par acte « à fournir »), compte la prestation pour un ACTE RÉALISÉ du prestataire (montant dû
/// = tarif par acte × actes réalisés), et rend ce qui se pose sur la fiche de la prestation. Chaque écriture est défaisable : [annulations] reçoit de quoi la défaire.
///
/// Le référentiel des prestataires est tenu par la mère : sur un poste rattaché l'écriture est refusée. La création d'une fiche refusée est un REFUS NOMMÉ (rien n'est écrit) ; le compteur
/// d'actes refusé laisse la prestation enregistrée avec son lien (le compteur se tient à la mère).
Map<String, Object?> ecrirePrestationExterne(Magasin m, PrestationExterne p, {required String specialite, required DateTime date, required List<VoidCallback> annulations}) {
  final col = m.collection('prestataires');
  var id = p.prestataire.id ?? '';
  if (p.prestataire.nouveau) {
    try {
      final ins = col.inserer(
          specFichePrestataireNouveau(p.prestataire.nom,
              reference: numeroSuivant('rh.prestataires', date: date, existants: col.toutes), specialiteClinique: specialite),
          prefixe: 'PRE');
      annulations.add(ins.annuler);
      id = '${ins.fiche['id']}';
    } on EcritureRefusee catch (e) {
      throw RefusSpec(
          'PRESTATAIRE_NON_CREE — La fiche du prestataire « ${p.prestataire.nom} » ne peut pas être créée sur ce poste (${e.motif}). Choisir un prestataire de la liste, ou faire créer la fiche à l’écran « Prestataires externes » sur le poste mère.');
    }
  }
  final fiche = col.parId(id);
  if (fiche != null) {
    final n = (fiche['actesRealises'] is num ? fiche['actesRealises'] as num : num.tryParse('${fiche['actesRealises'] ?? ''}') ?? 0) + 1;
    try {
      annulations.add(col.mettreAJour(id, {'actesRealises': n}));
    } on EcritureRefusee {
      // compteur tenu par la mère : la prestation garde son lien, le compteur s'ajuste là-bas
    }
  }
  return specChampsPrestationExterne(prestataire: p.prestataire, prestataireId: id, remuneration: p.remuneration, reference: p.reference);
}
