// LA MIGRATION M002 (Direction de Baguidi, 23/11/2026, BG 6) : « champs nuls retirés, noms archivés ». Depuis le passage du schéma des données à la VERSION 2, elle est la
// migration n° 2 de la chaîne de production ([migrationsDonnees], voir `schema_donnees.dart`, où vit son code). Ce fichier ne garde que ses noms d'usage.
library;

import 'schema_donnees.dart';

/// La migration n° 2 de la chaîne de production.
MigrationDonnees get migrationM002 => migrationsDonnees[1];

/// La chaîne de production ARRÊTÉE à M002 (migrations n° 1 et 2). Conservée pour les tests qui la nomment ; depuis le schéma 3 (24/11/2026, reprise RH), la chaîne complète est
/// [migrationsDonnees].
List<MigrationDonnees> chaineAvecM002() => migrationsDonnees.sublist(0, 2);
