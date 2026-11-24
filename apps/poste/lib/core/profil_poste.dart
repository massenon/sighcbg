import 'package:flutter/foundation.dart';

/// Le PROFIL du poste en service (identifiant d'un rôle de la matrice), fixé par le code d'appairage que la mère a émis (24/11/2026). `null` : aucun profil, le poste n'est pas borné.
/// Posé par `main` au démarrage (réglages persistants) et par le rattachement (`ServiceInstallation.rejoindre`) ; la coque en borne la matrice des droits (`MatriceDroits.borneeAuProfil`).
class ProfilPosteCourant {
  static final ValueNotifier<String?> valeur = ValueNotifier<String?>(null);
}

/// L'UTILISATEUR SYSTÈME attribué au poste par le code d'appairage de la mère (identifiant de compte, 24/11/2026). `null` : poste partagé (toute session, bornée au profil).
/// Posé par `main` (réglages persistants, puis l'attribution reçue à chaque tirage) et par le rattachement ; la connexion refuse tout autre compte (`appRefusSessionPoste`).
class UtilisateurPosteCourant {
  static final ValueNotifier<String?> valeur = ValueNotifier<String?>(null);
}
