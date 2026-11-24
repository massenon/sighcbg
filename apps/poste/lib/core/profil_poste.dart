import 'package:flutter/foundation.dart';

/// Le PROFIL du poste en service (identifiant d'un rôle de la matrice), fixé par le code d'appairage que la mère a émis (24/11/2026). `null` : aucun profil, le poste n'est pas borné.
/// Posé par `main` au démarrage (réglages persistants) et par le rattachement (`ServiceInstallation.rejoindre`) ; la coque en borne la matrice des droits (`MatriceDroits.borneeAuProfil`).
class ProfilPosteCourant {
  static final ValueNotifier<String?> valeur = ValueNotifier<String?>(null);
}
