/// LES CARTES SAISIES À LA CAISSE, À VÉRIFIER PAR L'ASSURANCE (décisions de l'utilisateur du 10/12/2026) : une couverture AJOUTÉE ou MODIFIÉE depuis la caisse porte la marque
/// « à vérifier » (`aVerifier`, champ de la couverture : il VOYAGE avec la synchronisation). Chaque poste — celui de l'Assurance compris — écrit LUI-MÊME la notification à partir
/// des couvertures qu'il détient, une seule par poste (rejouable, sans doublon), pour les rôles qui MODIFIENT « Assurés et cartes » (poste `editeurs:m9-assures` : la matrice
/// décide, aucun rôle n'est écrit ici).
///
/// La notification ne NOMME PERSONNE (F5, VD-17, 09/12/2026) : elle dit le NOMBRE seul (« 1 carte d'assurance à vérifier »), et « Voir » ouvre « Assurés et cartes » filtré sur
/// les cartes à vérifier. Qui a saisi, quand, l'ancienne et la nouvelle valeur sont au JOURNAL et sur la fiche (RG-12). Pur : vecteurs `test/vecteurs/ass_notification_caisse.json`.
library;

import '../caisse/valorisation.dart' show posteEditeursEcran;
import '../notifications/notifications_sans_nom.dart' show notifCompte;

/// L'écran « Assurés et cartes ».
const String ecranAssuresCartes = 'm9-assures';

/// Le type de la notification, et sa référence (une seule par poste).
const String typeNotifCartesAVerifier = 'cartes_a_verifier';
const String referenceNotifCartesAVerifier = 'cartes-a-verifier';

/// Le filtre « à vérifier » du tableau de « Assurés et cartes », posé par « Voir ».
const String filtreCartesAVerifier = 'aVerifier';
const String valeurFiltreCartesAVerifier = 'oui';

/// Le nombre de couvertures ACTIVES (non archivées, non closes) qui portent la marque « à vérifier ».
int assNombreCartesAVerifier(Iterable<Map<String, Object?>> couvertures) => couvertures
    .where((c) => c['statut'] != 'archive' && (c['aVerifier'] == true || c['grilleAVerifier'] == true) && (c['fin'] == null || '${c['fin']}'.isEmpty))
    .length;

/// La notification d'un poste pour [nombre] cartes à vérifier (sans nom).
Map<String, Object?> assNotificationCartesAVerifier({required int nombre, required String le}) => {
      'type': typeNotifCartesAVerifier,
      'poste': posteEditeursEcran(ecranAssuresCartes),
      'ecran': ecranAssuresCartes,
      'libelle': notifCompte(nombre, 'carte d’assurance à vérifier', 'cartes d’assurance à vérifier'),
      'detail': 'Cartes ou grilles saisies ou modifiées à la caisse : à confirmer ou à corriger à « Assurés et cartes ».',
      'priorite': 'normale',
      'reference': referenceNotifCartesAVerifier,
      'nombre': nombre,
      'filtreLien': {'nom': filtreCartesAVerifier, 'valeur': valeurFiltreCartesAVerifier},
      'creeLe': le,
      'lue': false,
      'statut': 'actif',
    };

/// CE QUE LE POSTE DOIT FAIRE de sa notification, d'après le [nombre] de cartes à vérifier et sa notification non lue [existante] : `inserer` (aucune, et il y a des cartes),
/// `maj` (le nombre a changé), `eteindre` (plus rien à vérifier : la notification est marquée lue), ou `rien`. Rejouable : un second passage ne fait rien.
String assActionNotifCartes({required int nombre, Map<String, Object?>? existante}) {
  if (existante == null) return nombre > 0 ? 'inserer' : 'rien';
  if (nombre == 0) return 'eteindre';
  return (existante['nombre'] as num?)?.toInt() == nombre ? 'rien' : 'maj';
}
