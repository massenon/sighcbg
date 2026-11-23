// LA SANTÉ DE LA SYNCHRONISATION (écran « Synchronisation » du poste, décision U 12 du 23/11/2026) : les règles qui jugent un fileul, un téléphone, la mère et une boîte du relais.
//
// Les SEUILS sont des réglages de la collection `parametres` (famille `mere`, versions datées, bornés) : ce fichier les LIT, il n'en porte aucun. Ceux d'un fileul (en retard, silencieux,
// retard de journal) sont ceux de la supervision de la mère (`mereSeuilsSupervisionA`) : une seule source. Dart pur, aucune horloge : l'instant est toujours fourni.
//
// Un refus se nomme, une valeur absente se dit : « jamais vu » n'est ni « à jour » ni zéro, et un état dont le calcul est impossible est `inconnu`, jamais `ok`.
library;

import '../parametres/parametres_clinique.dart' show seuilEntierA;
import 'mere_reglages.dart';

const String synchroCleHistoriqueJours = 'mere.synchroHistoriqueJours';
const String synchroCleIntervalleReleveMin = 'mere.synchroIntervalleReleveMinutes';
const String synchroCleMereEnRetardMin = 'mere.synchroMereEnRetardMinutes';
const String synchroCleMereSilencieuseMin = 'mere.synchroMereSilencieuseMinutes';
const String synchroCleMobileEnRetardHeures = 'mere.synchroMobileEnRetardHeures';
const String synchroCleMobileSilencieuxHeures = 'mere.synchroMobileSilencieuxHeures';
const String synchroCleBoiteEnveloppesMax = 'mere.synchroBoiteEnveloppesMax';
const String synchroCleFileulJamaisVuJours = 'mere.synchroFileulJamaisVuJours';

/// Les états d'une liaison (poste, téléphone, mère), du meilleur au pire, puis les deux états sans mesure.
const String synchroAJour = 'a_jour';
const String synchroEnRetard = 'en_retard';
const String synchroSilencieux = 'silencieux';

/// Appairé et jamais contacté : encore dans le délai d'attente du premier contact (`jamais_vu`), ou au-delà (`jamais_vu_depasse`, l'ALERTE de la décision U 11).
const String synchroJamaisVu = 'jamais_vu';
const String synchroJamaisVuDepasse = 'jamais_vu_depasse';

/// Rien n'est publié ou mesuré : à dire comme tel.
const String synchroNonPublie = 'non_publie';

const int _minute = 60 * 1000;
const int _heure = 60 * _minute;
const int _jour = 24 * _heure;

/// Tous les seuils de l'écran, EN VIGUEUR à une date.
class SeuilsSynchro {
  const SeuilsSynchro({
    required this.historiqueJours,
    required this.intervalleReleveMin,
    required this.fileulEnRetardMin,
    required this.fileulSilencieuxMin,
    required this.fileulRetardOperations,
    required this.mereEnRetardMin,
    required this.mereSilencieuseMin,
    required this.mobileEnRetardHeures,
    required this.mobileSilencieuxHeures,
    required this.boiteEnveloppesMax,
    required this.fileulJamaisVuJours,
  });
  final int historiqueJours, intervalleReleveMin;
  final int fileulEnRetardMin, fileulSilencieuxMin, fileulRetardOperations;
  final int mereEnRetardMin, mereSilencieuseMin;
  final int mobileEnRetardHeures, mobileSilencieuxHeures;
  final int boiteEnveloppesMax, fileulJamaisVuJours;

  Map<String, Object?> json() => {
        'historiqueJours': historiqueJours,
        'intervalleReleveMin': intervalleReleveMin,
        'fileulEnRetardMin': fileulEnRetardMin,
        'fileulSilencieuxMin': fileulSilencieuxMin,
        'fileulRetardOperations': fileulRetardOperations,
        'mereEnRetardMin': mereEnRetardMin,
        'mereSilencieuseMin': mereSilencieuseMin,
        'mobileEnRetardHeures': mobileEnRetardHeures,
        'mobileSilencieuxHeures': mobileSilencieuxHeures,
        'boiteEnveloppesMax': boiteEnveloppesMax,
        'fileulJamaisVuJours': fileulJamaisVuJours,
      };

  factory SeuilsSynchro.depuisJson(Map<String, Object?> j) {
    int n(String k) => (j[k] as num).toInt();
    return SeuilsSynchro(
      historiqueJours: n('historiqueJours'),
      intervalleReleveMin: n('intervalleReleveMin'),
      fileulEnRetardMin: n('fileulEnRetardMin'),
      fileulSilencieuxMin: n('fileulSilencieuxMin'),
      fileulRetardOperations: n('fileulRetardOperations'),
      mereEnRetardMin: n('mereEnRetardMin'),
      mereSilencieuseMin: n('mereSilencieuseMin'),
      mobileEnRetardHeures: n('mobileEnRetardHeures'),
      mobileSilencieuxHeures: n('mobileSilencieuxHeures'),
      boiteEnveloppesMax: n('boiteEnveloppesMax'),
      fileulJamaisVuJours: n('fileulJamaisVuJours'),
    );
  }
}

/// Les seuils de synchronisation à [date] (AAAA-MM-JJ), lus dans [fiches] (versions de `parametres`). Une paire « en retard < silencieux » renversée ou égale retombe sur ses valeurs
/// d'attente ENSEMBLE (un seuil de silence plus court que celui du retard rendrait « en retard » inatteignable) ; une valeur hors bornes retombe sur son défaut, jamais sur zéro.
SeuilsSynchro seuilsSynchroA(Iterable<Map<String, Object?>> fiches, String date) {
  int v(String cle) => seuilEntierA(fiches, cle, date);
  (int, int) paire(String c1, String c2) {
    final a = v(c1), b = v(c2);
    return a < b ? (a, b) : (seuilEntierA(const [], c1, date), seuilEntierA(const [], c2, date));
  }

  final mere = paire(synchroCleMereEnRetardMin, synchroCleMereSilencieuseMin);
  final mobile = paire(synchroCleMobileEnRetardHeures, synchroCleMobileSilencieuxHeures);
  final poste = mereSeuilsSupervisionA(fiches, date);
  return SeuilsSynchro(
    historiqueJours: v(synchroCleHistoriqueJours),
    intervalleReleveMin: v(synchroCleIntervalleReleveMin),
    fileulEnRetardMin: poste.posteSilenceAttentionMin,
    fileulSilencieuxMin: poste.posteSilenceAlerteMin,
    fileulRetardOperations: poste.posteRetardOperations,
    mereEnRetardMin: mere.$1,
    mereSilencieuseMin: mere.$2,
    mobileEnRetardHeures: mobile.$1,
    mobileSilencieuxHeures: mobile.$2,
    boiteEnveloppesMax: v(synchroCleBoiteEnveloppesMax),
    fileulJamaisVuJours: v(synchroCleFileulJamaisVuJours),
  );
}

/// Un jugement : l'état nommé, le niveau d'alerte (`ok`, `attention`, `alerte`, `inconnu` : celui de la supervision de la mère) et une phrase lisible.
class JugementSynchro {
  const JugementSynchro(this.etat, this.niveau, this.detail);
  final String etat, niveau, detail;

  Map<String, Object?> json() => {'etat': etat, 'niveau': niveau, 'detail': detail};

  @override
  String toString() => '$etat/$niveau';
}

String _duree(int ms) {
  if (ms >= _jour) return '${(ms / _jour).toStringAsFixed(ms % _jour == 0 ? 0 : 1)} j';
  if (ms >= _heure) return '${(ms / _heure).toStringAsFixed(ms % _heure == 0 ? 0 : 1)} h';
  if (ms >= _minute) return '${ms ~/ _minute} min';
  return '${ms ~/ 1000} s';
}

/// Le jugement d'un POSTE FILEUL, vu de la mère. [dernierContactMs] : `null` tant que la mère ne l'a jamais vu ; [appaireLeMs] : l'instant de son appairage (`null` : inconnu) ;
/// [retardJournal] : opérations de la mère qu'il n'a pas reprises (`null` : non calculable).
///
/// - jamais vu depuis plus que `fileulJamaisVuJours` : ALERTE (`jamais_vu_depasse`) ; avant, ou si l'appairage est inconnu : `jamais_vu`, niveau `inconnu` (jamais « ok ») ;
/// - silence au-delà de `fileulSilencieuxMin` : ALERTE (`silencieux`) ;
/// - silence au-delà de `fileulEnRetardMin`, ou retard de journal au-delà de `fileulRetardOperations` : ATTENTION (`en_retard`) ;
/// - sinon `a_jour`.
JugementSynchro synchroJugerFileul({
  required int? dernierContactMs,
  required int? retardJournal,
  required int maintenantMs,
  required int? appaireLeMs,
  required SeuilsSynchro seuils,
}) {
  if (dernierContactMs == null) {
    if (appaireLeMs == null) {
      return const JugementSynchro(synchroJamaisVu, 'inconnu', 'Jamais vu depuis son appairage ; la date d\'appairage n\'est pas connue.');
    }
    final attente = maintenantMs - appaireLeMs;
    if (attente > seuils.fileulJamaisVuJours * _jour) {
      return JugementSynchro(synchroJamaisVuDepasse, 'alerte',
          'Appairé il y a ${_duree(attente)} et jamais vu : le poste n\'a jamais pris contact avec la mère (éteint, hors réseau, mauvaise adresse ?).');
    }
    return JugementSynchro(synchroJamaisVu, 'inconnu', 'En attente de son premier contact (appairé il y a ${_duree(attente < 0 ? 0 : attente)}).');
  }
  final silence = maintenantMs - dernierContactMs;
  final s = silence < 0 ? 0 : silence;
  if (s > seuils.fileulSilencieuxMin * _minute) {
    return JugementSynchro(synchroSilencieux, 'alerte', 'Silencieux depuis ${_duree(s)} : poste éteint, hors réseau ou en panne ?');
  }
  if (s > seuils.fileulEnRetardMin * _minute) {
    return JugementSynchro(synchroEnRetard, 'attention', 'Vu il y a ${_duree(s)} : en retard.');
  }
  if (retardJournal != null && retardJournal > seuils.fileulRetardOperations) {
    return JugementSynchro(synchroEnRetard, 'attention', 'Retard de journal de $retardJournal opération(s) : au-delà de ${seuils.fileulRetardOperations}.');
  }
  return JugementSynchro(synchroAJour, 'ok', 'Vu il y a ${_duree(s)}${retardJournal == null ? '' : ', retard de journal $retardJournal opération(s)'}.');
}

/// Le jugement d'un TÉLÉPHONE appairé : il ne parle qu'au relais ; [dernierSigneMs] est son dernier dépôt ou sa dernière relève connus de la mère (`null` : jamais vu).
JugementSynchro synchroJugerMobile({required int? dernierSigneMs, required int maintenantMs, required SeuilsSynchro seuils}) {
  if (dernierSigneMs == null) return const JugementSynchro(synchroJamaisVu, 'inconnu', 'Appairé, jamais vu.');
  final age = maintenantMs - dernierSigneMs;
  final a = age < 0 ? 0 : age;
  if (a > seuils.mobileSilencieuxHeures * _heure) return JugementSynchro(synchroSilencieux, 'alerte', 'Silencieux depuis ${_duree(a)}.');
  if (a > seuils.mobileEnRetardHeures * _heure) return JugementSynchro(synchroEnRetard, 'attention', 'Dernier signe il y a ${_duree(a)} : en retard.');
  return JugementSynchro(synchroAJour, 'ok', 'Dernier signe il y a ${_duree(a)}.');
}

/// Le jugement du battement de LA MÈRE (vu du relais ou de son propre poste) : [battementMs] est le dernier échange réussi, `null` si aucun n'est connu (`non_publie`, niveau `inconnu`).
JugementSynchro synchroJugerMere({required int? battementMs, required int maintenantMs, required SeuilsSynchro seuils}) {
  if (battementMs == null) return const JugementSynchro(synchroNonPublie, 'inconnu', 'Aucun battement vers le relais n\'est connu.');
  final age = maintenantMs - battementMs;
  final a = age < 0 ? 0 : age;
  if (a > seuils.mereSilencieuseMin * _minute) return JugementSynchro(synchroSilencieux, 'alerte', 'Aucun battement depuis ${_duree(a)} : la mère est silencieuse.');
  if (a > seuils.mereEnRetardMin * _minute) return JugementSynchro(synchroEnRetard, 'attention', 'Dernier battement il y a ${_duree(a)} : en retard.');
  return JugementSynchro(synchroAJour, 'ok', 'Dernier battement il y a ${_duree(a)}.');
}

/// Une boîte du relais « grossit » quand elle garde plus d'enveloppes non relevées que le seuil ([enveloppes] `null` : non mesurée).
JugementSynchro synchroJugerBoite({required int? enveloppes, required SeuilsSynchro seuils}) {
  if (enveloppes == null) return const JugementSynchro(synchroNonPublie, 'inconnu', 'Le relais ne dit pas combien d\'enveloppes attendent.');
  if (enveloppes > seuils.boiteEnveloppesMax) {
    return JugementSynchro('grossit', 'attention', '$enveloppes enveloppe(s) non relevées : au-delà de ${seuils.boiteEnveloppesMax}.');
  }
  return JugementSynchro(synchroAJour, 'ok', '$enveloppes enveloppe(s) non relevée(s).');
}

/// Le pire niveau d'une liste : `alerte` > `attention` > `inconnu` > `ok` (un « inconnu » ne rassure jamais ; liste vide : `ok`).
String synchroPireNiveau(Iterable<String> niveaux) {
  const ordre = ['ok', 'inconnu', 'attention', 'alerte'];
  var pire = 0;
  for (final n in niveaux) {
    final i = ordre.indexOf(n);
    if (i > pire) pire = i;
  }
  return ordre[pire];
}

/// Le jugement de la LIAISON d'un FILEUL avec sa mère, vu du fileul : [dernierEchangeMs] est le dernier cycle réussi (`null` : jamais), [horsLigne] la coupure déclarée par le moteur,
/// [enAttente] les saisies pas encore acceptées, [refus] les refus à traiter. Les seuils sont ceux d'un fileul vu de la mère (le même délai fait « en retard » des deux côtés).
JugementSynchro synchroJugerLiaisonFileul({
  required int? dernierEchangeMs,
  required bool horsLigne,
  required bool suspendu,
  required int enAttente,
  required int refus,
  required int maintenantMs,
  required SeuilsSynchro seuils,
}) {
  if (suspendu) return const JugementSynchro('suspendu', 'alerte', 'Ce poste est suspendu par la mère : aucune saisie ne part.');
  if (dernierEchangeMs == null) {
    return JugementSynchro(horsLigne ? synchroSilencieux : synchroJamaisVu, horsLigne ? 'alerte' : 'inconnu',
        horsLigne ? 'Aucun échange avec la mère n\'a encore abouti, et la liaison est coupée.' : 'Aucun échange avec la mère depuis le démarrage de ce poste.');
  }
  final age = maintenantMs - dernierEchangeMs;
  final a = age < 0 ? 0 : age;
  if (a > seuils.fileulSilencieuxMin * _minute) return JugementSynchro(synchroSilencieux, 'alerte', 'Dernier échange il y a ${_duree(a)} : la mère ne répond plus à ce poste.');
  if (horsLigne || a > seuils.fileulEnRetardMin * _minute || enAttente > seuils.fileulRetardOperations) {
    return JugementSynchro(synchroEnRetard, 'attention',
        horsLigne ? 'Liaison coupée ; dernier échange il y a ${_duree(a)}.' : 'Dernier échange il y a ${_duree(a)}, $enAttente saisie(s) en attente.');
  }
  if (refus > 0) return JugementSynchro(synchroAJour, 'attention', '$refus opération(s) refusée(s) par la mère : à traiter.');
  return JugementSynchro(synchroAJour, 'ok', 'Dernier échange il y a ${_duree(a)}.');
}

/// Le libellé d'un état de synchronisation (une seule table : l'écran, l'historique et le relevé la lisent).
String synchroLibelleEtat(String etat) => switch (etat) {
      synchroAJour => 'à jour',
      synchroEnRetard => 'en retard',
      synchroSilencieux => 'silencieux',
      synchroJamaisVu => 'jamais vu (en attente du premier contact)',
      synchroJamaisVuDepasse => 'jamais vu (alerte)',
      synchroNonPublie => 'non publié',
      'grossit' => 'boîte qui grossit',
      'suspendu' => 'suspendu',
      final autre => autre,
    };
