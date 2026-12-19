// LE PARCOURS GUIDÉ DE MISE À JOUR DU LOGICIEL (Direction de Baguidi, 23/11/2026, décisions BG 1 à BG 16) : les RÈGLES PURES.
//
// Le parcours, à la mère : (1) une COPIE vérifiée récente (refus nommé COPIE_TROP_ANCIENNE, bouton « Faire une copie maintenant »), (2) un EXPORT portable chiffré (jamais lisible sans la clé de
// la clinique), (3) la MIGRATION de format, lancée EXPLICITEMENT (le démarrage ne migre jamais seul ; une migration est une suite versionnée de pas reprenables, journalisés), (4) le CONTRÔLE
// après migration, (5) le RETOUR ARRIÈRE (restauration de la copie vérifiée dans un dossier neuf, puis bascule guidée ; visé en moins de `maj.retourArriereMinutes`).
// Un SEUL droit ouvre tout le parcours : [gesteLancerMiseAJour] (BG 3). Les durées et écarts sont des RÉGLAGES (bornés, datés), jamais des valeurs écrites ici : les accesseurs ci-dessous
// ne lisent que la définition du paramètre.
//
// Le JOURNAL du parcours (`maj/journal.jsonl`) ne porte AUCUNE donnée de santé : des dates, des noms de copie, des numéros de schéma, des COMPTES par collection (BG 11).
library;

import '../parametres/definitions.dart' show definitionDeParametre;
import '../parametres/parametres_clinique.dart' show seuilSeme;
import 'maj_regles.dart';
import 'sauvegarde_horssite.dart' show RefusSauvegarde;

const String cleMajRetourArriereMinutes = 'maj.retourArriereMinutes';
const String cleMajArretMaxMinutes = 'maj.arretMaxMinutes';
const String cleMajEcartVersionTolere = 'maj.ecartVersionTolere';
const String cleMajEcartVersionDeploiement = 'maj.ecartVersionDeploiement';

/// Les valeurs d'attente SEMÉES (BG 16) : lues à la définition du paramètre, jamais répétées ici. Celles que le poste lit à la base restent prioritaires.
int get majRetourArriereDefaut => seuilSeme(cleMajRetourArriereMinutes);
int get majRetourArriereMin => definitionDeParametre(cleMajRetourArriereMinutes)!.min!;
int get majRetourArriereMax => definitionDeParametre(cleMajRetourArriereMinutes)!.max!;
int get majArretMaxDefaut => seuilSeme(cleMajArretMaxMinutes);
int get majArretMaxMin => definitionDeParametre(cleMajArretMaxMinutes)!.min!;
int get majArretMaxMax => definitionDeParametre(cleMajArretMaxMinutes)!.max!;
int get majEcartVersionDefaut => seuilSeme(cleMajEcartVersionTolere);
int get majEcartVersionMin => definitionDeParametre(cleMajEcartVersionTolere)!.min!;
int get majEcartVersionMax => definitionDeParametre(cleMajEcartVersionTolere)!.max!;
int get majEcartDeploiementDefaut => seuilSeme(cleMajEcartVersionDeploiement);

RefusSauvegarde _r(String code, String motif, String geste, [Map<String, Object?> plus = const {}]) => RefusSauvegarde(code, motif, geste, plus);

/// Le libellé du bouton qui répare une copie absente ou trop ancienne.
const String majBoutonFaireCopie = 'Faire une copie maintenant';

/// L'INDICATION de la fenêtre de mise à jour (BG 8) : à l'écran seulement, jamais une contrainte technique.
const String majIndicationFenetre = 'Faire la mise à jour la nuit, hors des heures de soins. Cette indication n’est pas une contrainte : le logiciel ne l’impose pas.';

/// L'ARRÊT MAXIMAL TOLÉRÉ, dit AVANT de lancer (réglage `maj.arretMaxMinutes`, valeur « à valider » par la Direction).
String majTexteArretPrevu(int minutes) => 'Arrêt prévu : au plus $minutes minutes ; fenêtre conseillée : la nuit. (Durée réglable, à valider par la Direction.)';

/// La durée MESURÉE d'une opération d'arrêt (migration, retour arrière) contre l'arrêt maximal toléré. Un dépassement n'est pas un refus : alerte nommée `ARRET_TROP_LONG`, écrite au
/// journal et dite à l'écran.
RefusSauvegarde? majAlerteArret({required Duration duree, required int minutesMax, String operation = 'La mise à jour'}) {
  if (duree <= Duration(minutes: minutesMax)) return null;
  final minutes = duree.inMinutes;
  return _r('ARRET_TROP_LONG', '$operation a duré $minutes minute(s) ; l’arrêt maximal toléré est de $minutesMax minute(s)',
      'Relever l’arrêt maximal toléré (réglage « Arrêt maximal toléré pour une mise à jour ») si la clinique l’accepte, ou préparer la prochaine mise à jour pour qu’elle soit plus courte.', {'minutes': minutes, 'minutesMax': minutesMax});
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 1. La copie vérifiée récente
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Avant toute migration : la COPIE vérifiée ET l'EXPORT portable doivent dater de moins de [ageMaxHeures] (réglage) et avoir été relus. Chaque manque est NOMMÉ ; la copie manquante ou
/// trop ancienne se répare par le bouton [majBoutonFaireCopie]. Liste vide : on peut migrer.
List<RefusSauvegarde> majControlerAvantMigration({required DateTime maintenant, required int ageMaxHeures, PreuveMaj? copie, PreuveMaj? export}) {
  final r = <RefusSauvegarde>[];
  RefusSauvegarde? un(String objet, String cle, String genre, PreuveMaj? p, String reparer) {
    if (p == null) return _r('${cle}_ABSENT${genre}', 'aucun${genre == 'E' ? 'e' : ''} $objet n’est connu de ce poste', reparer, {'bouton': reparer});
    final age = maintenant.difference(p.date);
    if (age > Duration(hours: ageMaxHeures)) {
      return _r('${cle}_TROP_ANCIEN${genre == 'E' ? 'NE' : ''}', 'la dernière $objet date de ${age.inHours} heure(s) ; le maximum accepté avant une migration est de $ageMaxHeures heure(s)', reparer,
          {'ageHeures': age.inHours, 'maxHeures': ageMaxHeures, 'bouton': reparer});
    }
    if (!p.verifiee) return _r('${cle}_NON_VERIFIE${genre == 'E' ? 'E' : ''}', 'la dernière $objet n’a pas été relue et contrôlée : une copie jamais vérifiée n’est pas une garantie', reparer, {'bouton': reparer});
    return null;
  }

  final a = un('copie', 'COPIE', 'E', copie, majBoutonFaireCopie);
  final b = un('export portable', 'EXPORT', '', export, 'Exporter la base maintenant');
  if (a != null) r.add(a);
  if (b != null) r.add(b);
  return r;
}

/// LE DÉMARRAGE NE MIGRE JAMAIS SEUL (BG 4) : un magasin d'un format plus ANCIEN que le logiciel n'est pas ouvert ; le refus nomme l'écart et le geste (le parcours « Mise à jour du logiciel »).
/// Rien n'a été modifié.
RefusSauvegarde refusMigrationALancer(int lu, int cible, {String objet = 'Ce magasin'}) => _r(
    'MIGRATION_A_LANCER',
    '$objet est au format $lu des données, ce logiciel écrit le format $cible : la migration ne se lance jamais toute seule au démarrage',
    'Lancer la mise à jour du format depuis le parcours « Mise à jour du logiciel » (copie vérifiée récente et export portable exigés). Rien n’a été modifié.',
    {'schemaLu': lu, 'schemaLogiciel': cible});

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 2. Les étapes du parcours (ce que l'écran affiche)
// ---------------------------------------------------------------------------------------------------------------------------------------------

enum StatutEtapeMaj { aFaire, fait, sansObjet, refuse }

class EtapeMaj {
  const EtapeMaj({required this.id, required this.libelle, required this.statut, this.refus});
  final String id;
  final String libelle;
  final StatutEtapeMaj statut;
  final RefusSauvegarde? refus;
}

/// Les étapes dans l'ordre : copie, export, migration (explicite), contrôle, retour arrière. [refusAvant] vient de [majControlerAvantMigration] ; [schemaMagasin] est le schéma écrit
/// dans la méta du magasin, [schemaCible] celui du logiciel ; [controleFait] : le contrôle post-migration a réussi.
List<EtapeMaj> majEtapes({required List<RefusSauvegarde> refusAvant, required int schemaMagasin, required int schemaCible, bool controleFait = false}) {
  RefusSauvegarde? de(String prefixe) {
    for (final x in refusAvant) {
      if (x.code.startsWith(prefixe)) return x;
    }
    return null;
  }

  final copie = de('COPIE_');
  final export = de('EXPORT_');
  final aMigrer = schemaMagasin < schemaCible;
  return [
    EtapeMaj(id: 'copie', libelle: 'Copie vérifiée récente', statut: copie == null ? StatutEtapeMaj.fait : StatutEtapeMaj.refuse, refus: copie),
    EtapeMaj(id: 'export', libelle: 'Export portable chiffré', statut: export == null ? StatutEtapeMaj.fait : StatutEtapeMaj.refuse, refus: export),
    EtapeMaj(id: 'migration', libelle: 'Migration du format des données', statut: aMigrer ? StatutEtapeMaj.aFaire : StatutEtapeMaj.sansObjet),
    EtapeMaj(id: 'controle', libelle: 'Contrôle après migration', statut: controleFait ? StatutEtapeMaj.fait : (aMigrer ? StatutEtapeMaj.aFaire : StatutEtapeMaj.sansObjet)),
    const EtapeMaj(id: 'retour', libelle: 'Retour arrière (si besoin)', statut: StatutEtapeMaj.aFaire),
  ];
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 3. L'écart de version mère / fileul (erreur 426)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le code HTTP de l'écart de version refusé : « Upgrade Required » (BG 5).
const int majStatutEcartVersion = 426;

class VerdictEcart {
  const VerdictEcart({required this.ecart, required this.tolerance, required this.deploiement, required this.schemaMere, required this.schemaFileul, this.refus});
  final int ecart;
  final int tolerance;
  final bool deploiement;
  final int schemaMere;
  final int schemaFileul;
  final RefusSauvegarde? refus;
  bool get accepte => refus == null;

  /// `identique`, `tolere` (écart dans la tolérance : on synchronise) ou `refuse` (426).
  String get etat => refus != null ? 'refuse' : (ecart == 0 ? 'identique' : 'tolere');
  int get statutHttp => accepte ? 200 : majStatutEcartVersion;
}

/// L'écart de FORMAT entre la mère et un fileul. La tolérance est [tolere] (réglage `maj.ecartVersionTolere`), portée au plus grand de [tolere] et [tolereDeploiement] tant que l'état
/// « déploiement en cours » est déclaré ([deploiement]). Au-delà : refus 426 NOMMÉ, dans le sens de l'écart ; « mère d'abord » (un fileul plus récent que la mère attend la mère). Le fileul
/// garde sa file : un refus n'efface rien.
VerdictEcart majEcartVersion({required int schemaMere, required int schemaFileul, required int tolere, required int tolereDeploiement, bool deploiement = false}) {
  final tolerance = deploiement ? (tolere > tolereDeploiement ? tolere : tolereDeploiement) : tolere;
  final ecart = (schemaMere - schemaFileul).abs();
  RefusSauvegarde? refus;
  if (ecart > tolerance) {
    final fileulRecent = schemaFileul > schemaMere;
    refus = fileulRecent
        ? _r(
            'ECART_VERSION_FILEUL_RECENT',
            'ce poste écrit le format $schemaFileul des données, la mère est au format $schemaMere : l’écart ($ecart) dépasse ce que la clinique tolère ($tolerance). La mère se met à jour d’abord',
            'Mettre la mère à jour (parcours « Mise à jour du logiciel »), puis revenir sur ce poste. Ses saisies restent dans sa file, rien n’est perdu.',
            {'statut': majStatutEcartVersion, 'sens': 'fileul_recent', 'schemaMere': schemaMere, 'schemaFileul': schemaFileul, 'tolerance': tolerance, 'deploiement': deploiement})
        : _r(
            'ECART_VERSION_FILEUL_ANCIEN',
            'ce poste écrit le format $schemaFileul des données, la mère est au format $schemaMere : l’écart ($ecart) dépasse ce que la clinique tolère ($tolerance)',
            'Mettre ce poste à jour (installer la version courante du logiciel, puis lancer le parcours « Mise à jour du logiciel »). Ses saisies restent dans sa file, rien n’est perdu.',
            {'statut': majStatutEcartVersion, 'sens': 'fileul_ancien', 'schemaMere': schemaMere, 'schemaFileul': schemaFileul, 'tolerance': tolerance, 'deploiement': deploiement});
  }
  return VerdictEcart(ecart: ecart, tolerance: tolerance, deploiement: deploiement, schemaMere: schemaMere, schemaFileul: schemaFileul, refus: refus);
}

/// L'ordre de la mise à jour (BG 5, « mère d'abord ») : la mère est migrée en premier ; tant que des fileuls restent au format d'avant, la mère déclare « déploiement en cours ».
/// Rend le texte d'état affiché à l'écran.
String majEtatDeploiement({required bool deploiement, required int schemaMere, required Iterable<int> schemasFileuls}) {
  final retard = schemasFileuls.where((s) => s < schemaMere).length;
  if (deploiement) return 'Déploiement en cours : $retard fileul(s) restent au format d’avant ; l’écart toléré est élargi le temps du déploiement.';
  if (retard > 0) return 'Aucun déploiement déclaré, mais $retard fileul(s) sont au format d’avant : déclarer le déploiement en cours, ou les mettre à jour.';
  return 'Mère et fileuls au même format.';
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 4. Le retour arrière
// ---------------------------------------------------------------------------------------------------------------------------------------------

class VerdictRetourArriere {
  const VerdictRetourArriere({required this.minutes, required this.minutesVisees, this.alerte});
  final int minutes;
  final int minutesVisees;
  final RefusSauvegarde? alerte;
  bool get dansLeDelai => alerte == null;
}

/// La durée MESURÉE de la restauration contre la durée VISÉE (réglage `maj.retourArriereMinutes`). Un dépassement n'est pas un refus : c'est une alerte nommée écrite au journal et dite à
/// l'écran (la mesure sur le matériel de la clinique reste à faire, BG 9).
VerdictRetourArriere majMesurerRetourArriere({required Duration duree, required int minutesVisees}) {
  final minutes = duree.inMinutes;
  final trop = duree > Duration(minutes: minutesVisees);
  return VerdictRetourArriere(
      minutes: minutes,
      minutesVisees: minutesVisees,
      alerte: trop
          ? _r('RETOUR_ARRIERE_TROP_LONG', 'la restauration a pris $minutes minute(s) ; la clinique vise moins de $minutesVisees minute(s)', 'Mesurer sur le matériel de la clinique et relever la durée visée, ou alléger la copie.',
              {'minutes': minutes, 'minutesVisees': minutesVisees})
          : null);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 5. Le journal `maj/journal.jsonl` (aucune donnée de santé)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les SEULES clés qu'une ligne du journal de mise à jour peut porter.
const Set<String> majClesJournal = {'le', 'etape', 'evenement', 'copie', 'schemaAvant', 'schemaApres', 'pas', 'comptes', 'code', 'dureeSecondes', 'ok'};

final RegExp _nomSur = RegExp(r'^[A-Za-z0-9._-]{1,120}$');

/// Une ligne du journal : des dates, un nom de copie (nom de fichier sans chemin), des numéros, des COMPTES par collection. Un nom de copie qui n'est pas un nom de fichier sûr est remplacé
/// par `?` (jamais recopié : un chemin ou un libellé libre pourrait porter un nom de patient).
Map<String, Object?> majLigneJournal(
    {required DateTime le, required String etape, required String evenement, String? copie, int? schemaAvant, int? schemaApres, int? pas, Map<String, int>? comptes, String? code, int? dureeSecondes, bool? ok}) {
  final nom = copie == null ? null : (copie.split(RegExp(r'[\\/]')).last);
  return {
    'le': le.toUtc().toIso8601String(),
    'etape': etape,
    'evenement': evenement,
    if (copie != null) 'copie': nom != null && _nomSur.hasMatch(nom) ? nom : '?',
    if (schemaAvant != null) 'schemaAvant': schemaAvant,
    if (schemaApres != null) 'schemaApres': schemaApres,
    if (pas != null) 'pas': pas,
    if (comptes != null) 'comptes': {for (final e in comptes.entries) e.key: e.value},
    if (code != null) 'code': code,
    if (dureeSecondes != null) 'dureeSecondes': dureeSecondes,
    if (ok != null) 'ok': ok,
  };
}

/// Une ligne relue du disque ne porte que des clés connues, des nombres et des textes courts : sinon elle est REFUSÉE au versement (un fichier altéré n'entre pas au journal d'audit).
bool majLigneJournalSure(Map<String, Object?> l) {
  for (final e in l.entries) {
    if (!majClesJournal.contains(e.key)) return false;
    final v = e.value;
    if (e.key == 'comptes') {
      if (v is! Map) return false;
      for (final c in v.entries) {
        if (c.value is! int || '${c.key}'.length > 80) return false;
      }
    } else if (v is! num && v is! bool && !(v is String && v.length <= 200)) {
      return false;
    }
  }
  return l['le'] is String && l['etape'] is String && l['evenement'] is String;
}

/// Compare les COMPTES par collection d'avant et d'après une migration : une migration non destructrice ne perd AUCUNE fiche (archivées comprises, RG-14). Rend les écarts (vide : conforme).
Map<String, List<int>> majEcartsDeComptes(Map<String, int> avant, Map<String, int> apres) {
  final r = <String, List<int>>{};
  for (final k in {...avant.keys, ...apres.keys}) {
    final a = avant[k] ?? 0;
    final b = apres[k] ?? 0;
    if (a != b) r[k] = [a, b];
  }
  return r;
}
