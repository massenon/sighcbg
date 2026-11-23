import 'package:flutter/material.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../donnees/tarifs_poste.dart';

/// UN ACTE ET UN TARIF POUR CHAQUE NATURE DE VISITE AJOUTÉE (Direction, 23/11/2026). Une nature saisie par « Autre… » entre au référentiel `elementsReference` (liste `naturesVisiteTravail`) ;
/// ce geste lui ouvre sa prestation (l'« acte ») au catalogue tarifaire, famille consultation, secteur « Médecine du travail », SANS AUCUNE VERSION DE PRIX : « sans prix en vigueur, à valider ».
/// Aucun prix n'est écrit ici, jamais zéro : la Direction le pose par « Tarifs et prix », et la visite génère alors sa pièce de caisse. La DAF est prévenue (une notification par acte).
///
/// Le référentiel des prix s'écrit sur la MÈRE seule (famille R) : sur un poste rattaché l'écriture est refusée, la nature reste sans acte et la mère l'ouvre à la reprise des demandes
/// (même appel, rejouable : une nature déjà dotée de son acte n'est pas touchée). Rend, pour chaque acte ouvert, de quoi le défaire (une visite annulée défait aussi son acte).
List<({String acte, String libelle, VoidCallback annuler})> assurerActesNaturesTravail(Magasin m, {DateTime Function()? horloge}) {
  final h = TarifsPoste.lire(m);
  // Référentiel absent (poste neuf, avant la reprise des prix) : rien n'est inventé.
  if (h.vide) return const [];
  final natures = m.collection(colElementsReference);
  final ouverts = <({String acte, String libelle, VoidCallback annuler})>[];
  for (final f in natures.actives.toList()) {
    if (f['liste'] != refListeNaturesVisiteTravail) continue;
    final deja = '${f['acteCode'] ?? ''}';
    if (deja.isNotEmpty && TarifsPoste.prestationActe(m, deja) != null) continue;
    final libelle = '${f['libelle']}';
    final acte = mdtCodeActeNature(TarifsPoste.codesPris(m));
    final annulations = <VoidCallback>[];
    try {
      annulations.add(m.collection(tarCollectionTarifs).inserer(mdtPrestationNature(libelle: libelle, codeActe: acte)).annuler);
      m.journaliser('Nature de visite ajoutée : acte ouvert au catalogue tarifaire', 'CFG', 'prix', acte, null, {'libelle': libelle, 'état': 'sans prix en vigueur, à valider'});
      annulations.add(natures.mettreAJour(f['id'], {'acteCode': acte, 'codeTarif': mdtCodeGrilleNature(acte)}));
      final dejaPrevenue = m.collection('notifications').toutes.any((n) => n['type'] == 'prix_a_tarifer' && n['reference'] == acte && n['statut'] != 'archive');
      if (!dejaPrevenue) {
        annulations.add(m.collection('notifications').inserer({
          'type': 'prix_a_tarifer',
          'poste': posteEditeursEcran(ecranTarifsEtPrix),
          'ecran': ecranTarifsEtPrix,
          'destinataire': null,
          'libelle': 'Visite de médecine du travail sans prix à tarifer : $libelle',
          'detail': 'La nature « $libelle » vient d’être ajoutée (acte $acte). Ses visites ne génèrent pas de pièce de caisse tant que le prix n’est pas arrêté : « Tarifs et prix », secteur Médecine du travail (« à valider »).',
          'priorite': 'normale',
          'reference': acte,
          'lue': false,
          'creeLe': (horloge ?? DateTime.now)().toUtc().toIso8601String(),
          'statut': 'actif',
        }, prefixe: 'NOT').annuler);
      }
      ouverts.add((
        acte: acte,
        libelle: libelle,
        annuler: () {
          for (final u in annulations.reversed) {
            u();
          }
        }
      ));
    } on EcritureRefusee {
      // Référentiel des prix tenu par la mère : l'acte s'ouvre là-bas ; ce qui a pu s'écrire ici est défait.
      for (final u in annulations.reversed) {
        u();
      }
    }
  }
  return ouverts;
}

/// L'acte de la nature de libellé [libelle] (ajoutée), s'il est ouvert : le code de l'acte et celui de la grille.
({String acte, String codeTarif})? acteDeNatureAjoutee(Magasin m, String libelle) {
  for (final f in m.collection(colElementsReference).actives) {
    if (f['liste'] != refListeNaturesVisiteTravail || refCle(f['libelle']) != refCle(libelle)) continue;
    final acte = '${f['acteCode'] ?? ''}';
    if (acte.isEmpty || TarifsPoste.prestationActe(m, acte) == null) return null;
    return (acte: acte, codeTarif: '${f['codeTarif'] ?? mdtCodeGrilleNature(acte)}');
  }
  return null;
}
