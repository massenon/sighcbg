/// LA MISE À JOUR VUE PAR LA MÈRE (Direction de Baguidi, 23/11/2026, BG 2, BG 4, BG 5) : le format des données de la mère, l'état « déploiement en cours », et le contrôle de l'écart de
/// version avec un fileul (erreur 426 nommée). Les règles sont celles du domaine (`majEcartVersion`) ; la mère ne fait que LIRE ses réglages datés et sa méta.
///
/// Le démarrage ne migre JAMAIS seul : le numéro de format de la mère ne change que par un geste explicite (`marquerSchemaMere`, appelé par le parcours après la migration du magasin).
library;

import 'package:sigh_domaine/sigh_domaine.dart';

import 'commun.dart';
import 'depot.dart';
import 'reglages_mere.dart';

/// La clé de méta de l'état « déploiement en cours » (la mère est migrée, des fileuls ne le sont pas encore).
const String metaDeploiement = 'maj_deploiement';

/// Le préfixe des clés de méta où la mère retient le format DÉCLARÉ par chaque fileul (jamais une donnée de santé : un numéro).
const String metaSchemaFileulPrefixe = 'schema_fileul_';

/// Le format des données de la mère : celui de sa méta ; sans numéro (base d'avant la chaîne), celui du logiciel.
Future<int> schemaDeLaMere(Depot base) async => base.metaInt(schemaCleMeta, schemaDonneesCourant);

Future<bool> deploiementEnCours(Depot base) async => (await base.meta(metaDeploiement)) == '1';

Future<void> declarerDeploiement(Depot base, bool actif) => base.poserMeta(metaDeploiement, actif ? '1' : '0');

/// Le verdict d'écart pour un fileul qui déclare le format [schemaFileul]. Les tolérances sont les RÉGLAGES datés de la mère.
Future<VerdictEcart> verdictEcartMere(Depot base, {required int schemaFileul, required DateTime maintenant}) async => majEcartVersion(
    schemaMere: await schemaDeLaMere(base),
    schemaFileul: schemaFileul,
    tolere: await seuilMere(base, cleMajEcartVersionTolere, maintenant),
    tolereDeploiement: await seuilMere(base, cleMajEcartVersionDeploiement, maintenant),
    deploiement: await deploiementEnCours(base));

/// Le CONTRÔLE fait à chaque échange avec un fileul : retient le format déclaré (pour l'écran « Mise à jour »), puis lève l'erreur 426 nommée si l'écart dépasse la tolérance. Un fileul qui ne
/// déclare rien (version d'avant) n'est pas refusé : on ne devine pas son format.
Future<void> controlerEcartFileul(Depot base, String uuid, String? entete, DateTime maintenant) async {
  final n = int.tryParse(entete ?? '');
  if (n == null || n < 0) return;
  final cle = '$metaSchemaFileulPrefixe$uuid';
  if (await base.meta(cle) != '$n') await base.poserMeta(cle, n);
  final v = await verdictEcartMere(base, schemaFileul: n, maintenant: maintenant);
  if (!v.accepte) {
    final r = v.refus!;
    throw Err(majStatutEcartVersion, r.code, r.motif, {'geste': r.geste, ...r.plus});
  }
}

/// Le format de la mère, posé EXPLICITEMENT (après la migration du magasin). Refus nommé : plus récent que le logiciel (`SCHEMA_PLUS_RECENT`), ou plus ancien que le format actuel sans
/// [retourArriere] (on ne rabaisse pas un format par erreur).
Future<void> marquerSchemaMere(Depot base, int schema, {bool retourArriere = false}) async {
  if (schema > schemaDonneesCourant) {
    final r = refusSchemaPlusRecent(schema, objet: 'Cette base de la mère');
    throw Err(409, r.code, r.motif, {'geste': r.geste, ...r.plus});
  }
  final actuel = await schemaDeLaMere(base);
  if (schema < actuel && !retourArriere) {
    throw Err(409, 'SCHEMA_PLUS_ANCIEN', 'le format de la mère est $actuel : le rabaisser à $schema n’est permis que par un retour arrière déclaré', {'geste': 'Utiliser le retour arrière du parcours « Mise à jour du logiciel ».'});
  }
  await base.poserMeta(schemaCleMeta, schema);
}

/// L'état rendu à l'écran « Mise à jour du logiciel » de la console de la mère : formats, déploiement, fileuls et format déclaré par chacun.
Future<Map<String, Object?>> etatMiseAJourMere(Depot base, DateTime maintenant) async {
  final mere = await schemaDeLaMere(base);
  final dep = await deploiementEnCours(base);
  final fileuls = <Map<String, Object?>>[];
  for (final a in await base.select("SELECT uuid, etiquette, etat FROM appareils WHERE role='fileul' ORDER BY etiquette")) {
    final n = int.tryParse(await base.meta('$metaSchemaFileulPrefixe${a['uuid']}') ?? '');
    final v = n == null ? null : await verdictEcartMere(base, schemaFileul: n, maintenant: maintenant);
    fileuls.add({'uuid': a['uuid'], 'etiquette': a['etiquette'], 'etat': a['etat'], 'schema': n, 'verdict': v?.etat, if (v?.refus != null) 'code': v!.refus!.code});
  }
  return {
    'schemaMere': mere,
    'logiciel': schemaDonneesCourant,
    'deploiement': dep,
    'toleranceOrdinaire': await seuilMere(base, cleMajEcartVersionTolere, maintenant),
    'toleranceDeploiement': await seuilMere(base, cleMajEcartVersionDeploiement, maintenant),
    'texte': majEtatDeploiement(deploiement: dep, schemaMere: mere, schemasFileuls: [for (final f in fileuls) if (f['schema'] != null) f['schema'] as int]),
    'fileuls': fileuls,
  };
}
