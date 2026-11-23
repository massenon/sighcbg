// LA MIGRATION D'EXEMPLE M002 (Direction de Baguidi, 23/11/2026, BG 6 : « la garder ») : « champs nuls retirés, noms archivés ».
//
// Une fiche qui porte un champ à `null` le porte pour rien : le champ est RETIRÉ de la fiche, et son NOM est ARCHIVÉ dans le journal de la migration (le nom seulement, jamais une valeur : le
// journal ne contient aucune donnée de santé). La migration est NON DESTRUCTIVE : la forme d'ORIGINE de chaque collection touchée est rangée avant l'écriture (`formesAvant`, voir
// `migrerDonnees`), et elle ne perd aucune fiche (archivées comprises, RG-14). Elle est IDEMPOTENTE : sans champ nul, elle ne modifie rien.
//
// Elle n'est PAS dans la chaîne de production [migrationsDonnees] tant que le schéma courant reste 1 : elle sert d'exemple prouvé du mécanisme (suite versionnée de pas reprenables).
// L'ajouter à la chaîne livrée se fait par UN geste, en fin de liste, avec l'incrément de `schemaDonneesCourant` (voir `docs/modifications/mise-a-jour-logiciel-23-11.md`).
library;

import 'schema_donnees.dart';

/// Les clés qu'on ne retire jamais d'une fiche, même à `null` (l'identité de la fiche).
const Set<String> m002ClesProtegees = {'id'};

SortieMigration _m002(ContenuDonnees c, ContexteMigration ctx) {
  final modifiees = <String, List<Map<String, Object?>>>{};
  final noms = <String, List<String>>{};
  var retires = 0;
  for (final e in c.collections.entries) {
    var change = false;
    final nomsCollection = <String>{};
    final fiches = <Map<String, Object?>>[];
    for (final f in e.value) {
      final g = Map<String, Object?>.from(f);
      for (final k in f.keys.toList()) {
        if (f[k] == null && !m002ClesProtegees.contains(k)) {
          g.remove(k);
          nomsCollection.add(k);
          retires++;
          change = true;
        }
      }
      fiches.add(g);
    }
    if (change) {
      modifiees[e.key] = fiches;
      noms[e.key] = nomsCollection.toList()..sort();
    }
  }
  return SortieMigration(modifiees, {'champsRetires': retires, 'nomsArchives': noms});
}

/// La migration n° 2 (exemple). Son numéro suit celui de la chaîne de production : [migrationsDonnees] compte une migration (n° 1).
final MigrationDonnees migrationM002 = MigrationDonnees(
    numero: 2, nom: 'champs-nuls-retires', libelle: 'Champs nuls retirés des fiches, leurs noms archivés au journal (non destructive)', appliquer: _m002);

/// La chaîne de production suivie de M002 : celle que le parcours et les tests utilisent pour prouver une migration à pas reprenables.
List<MigrationDonnees> chaineAvecM002() => [...migrationsDonnees, migrationM002];
