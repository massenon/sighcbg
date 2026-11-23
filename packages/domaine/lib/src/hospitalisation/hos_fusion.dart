// L'HOSPITALISATION QUI VOYAGE DES FILEULS VERS LA MÈRE (Direction de Baguidi, 23/11/2026, « suites hospitalisation et mobile » : OUI, avec des règles de fusion).
//
// Quatre collections de l'hospitalisation traversent les postes : la feuille de soins (`soins`), les ordres médicaux (`taches` de type `acte`), les prescriptions (`prescriptions`, celles des
// postes : jamais les pièces du téléphone, `origine: mobile`) et les administrations de traitements (`administrations`). Ce fichier porte les règles PURES, partagées par la mère (qui décide à
// chaque écriture d'un poste, `hosDecider`), par le pont du poste (qui fusionne ce qu'il reçoit, `hosFusionnerRecu`) et par le poste qui signale (`hosAdministrationsEnDoublon`).
//
// Les règles de la Direction :
//  (a) IDENTITÉ PAR LE CONTENU : le même soin, le même ordre, la même prescription saisis sur deux postes ne font qu'UNE fiche (`hosIdentiteContenu`). Une ADMINISTRATION n'a PAS d'identité par le
//      contenu : deux administrations du même passage sont deux fiches (règle c), aucune n'est perdue ;
//  (b) un acte déjà FAIT (soin réalisé, ordre fait) ou ADMINISTRÉ ne se défait JAMAIS : « fait » l'emporte sur « dû », l'horodatage et l'exécutant du PREMIER fait sont gardés, le second est noté en
//      conflit nommé (`executionsEnConflit`), jamais écrasé ; un acte fait ne s'archive pas (`ACTE_IRREVERSIBLE`) ;
//  (c) DOUBLE ADMINISTRATION : deux administrations du même passage (même prescription, même ligne, même rang) par deux postes : conflit NOMMÉ `DOUBLE_ADMINISTRATION`, alerte à la mère et au
//      soignant, les deux fiches gardées (RG-14) ;
//  (d) un ordre ou une prescription MODIFIÉ(E) sur deux postes : la version la plus récente PAR L'HORLOGE DE LA MÈRE gagne, l'autre reste en historique (`historique`), et un refus nommé
//      `ORDRE_DEJA_EXECUTE` est rendu si l'ordre a déjà été exécuté (une exécution se rattache à la version qu'elle a exécutée : `versionExecutee`) ;
//  (e) une ANNULATION d'ordre (archivage, RG-14) l'emporte sur une exécution postérieure : l'exécution est gardée, marquée `executionApresAnnulation`, et ALERTÉE (`EXECUTION_APRES_ANNULATION`) ;
//  (f) droits : l'auteur déclare son rôle (`roleAuteur`) ; la mère RELIT le geste dans SA matrice (`DROIT_HOSPITALISATION_REQUIS`), comme pour la paie des demandes d'import.
//
// Aucun rôle n'est écrit ici : les gestes réservés viennent de `gestes_reserves.dart`. Les règles chiffrées sont éprouvées par les vecteurs `test/vecteurs/hos_fusion.json`, rejoués aussi par le banc Node.
library;

import 'dart:convert';

import '../droits/gestes_reserves.dart' show DroitsGestes, gesteHosDeposerOrdres, gesteHosDeposerReglement, gesteHosDeposerSoins;
import '../sync/gestion_synchronisee.dart' show empreinteContenu;

const String colHosSoins = 'soins';
const String colHosTaches = 'taches';
const String colHosPrescriptions = 'prescriptions';
const String colHosAdministrations = 'administrations';

/// Les quatre collections de l'hospitalisation qui traversent les postes.
const List<String> hosCollectionsFusion = [colHosSoins, colHosTaches, colHosPrescriptions, colHosAdministrations];

/// Celles dont l'identité de synchronisation se tire du contenu (jamais l'administration : voir règle c).
const List<String> hosCollectionsIdentiteContenu = [colHosSoins, colHosTaches, colHosPrescriptions];

/// Les codes nommés (refus et alertes).
const String hosCodeOrdreDejaExecute = 'ORDRE_DEJA_EXECUTE';
const String hosCodeActeIrreversible = 'ACTE_IRREVERSIBLE';
const String hosCodeDroitRequis = 'DROIT_HOSPITALISATION_REQUIS';
const String hosCodeRoleAuteurAbsent = 'ROLE_AUTEUR_ABSENT';
const String hosCodeDoubleAdministration = 'DOUBLE_ADMINISTRATION';
const String hosCodeExecutionEnDouble = 'EXECUTION_EN_DOUBLE';
const String hosCodeExecutionApresAnnulation = 'EXECUTION_APRES_ANNULATION';

/// Le champ où le pont du fileul écrit le rôle de l'auteur du geste (la mère le relit dans sa matrice).
const String champRoleAuteur = 'roleAuteur';

/// Les champs qui voyagent comme références : `collection → champ → collection cible`. Un identifiant local ne dit rien sur un autre poste : le pont le traduit en identité de synchronisation à l'envoi
/// et en identifiant local à la réception.
const Map<String, Map<String, String>> hosReferencesChamps = {
  colHosSoins: {'patientId': 'patients', 'admissionId': 'admissions'},
  colHosTaches: {'patientId': 'patients', 'factureId': 'factures'},
  colHosPrescriptions: {'patientId': 'patients'},
  colHosAdministrations: {'patientId': 'patients', 'prescriptionId': 'prescriptions'},
};

/// Les champs de CONTENU d'un ordre ou d'une prescription : ce qui est prescrit (versionné, jamais réécrit une fois exécuté). Liste d'attente, à valider avec le service.
const Map<String, List<String>> hosChampsContenu = {
  colHosTaches: ['detail', 'urgent'],
  colHosPrescriptions: ['lignes', 'modalite'],
};

/// Les champs d'EXÉCUTION (ce qui dit « fait ») : l'horodatage et l'exécutant.
const Map<String, List<String>> hosChampsExecution = {
  colHosSoins: ['realiseLe', 'soignant'],
  colHosTaches: ['faitLe', 'faitPar'],
};

/// Les champs du RÈGLEMENT (ce que la caisse écrit sur un ordre ou une prescription).
const Map<String, List<String>> hosChampsReglement = {
  colHosTaches: ['montant', 'factureId', 'factureNumero'],
  colHosPrescriptions: ['statutPaiement', 'montant', 'factureId', 'factureNumero'],
};

/// Le champ d'état par collection, et le rang de chaque état (un état ne régresse jamais).
const Map<String, String> hosChampEtat = {colHosSoins: 'etat', colHosTaches: 'statut', colHosPrescriptions: 'statut'};
const Map<String, Map<String, int>> hosRangsEtat = {
  colHosSoins: {'planifie': 0, 'realise': 1},
  colHosTaches: {'bloque': 0, 'en_attente': 1, 'fait': 2},
  colHosPrescriptions: {'en_cours': 0, 'termine': 1},
};

/// L'état qui vaut « fait » (exécuté), par collection.
const Map<String, String> hosEtatFait = {colHosSoins: 'realise', colHosTaches: 'fait'};

typedef RefusHos = ({String code, String motif, String geste});

class AlerteHos {
  const AlerteHos(this.code, this.motif);
  final String code;
  final String motif;
  Map<String, Object?> versJson() => {'code': code, 'motif': motif};
  @override
  String toString() => '$code : $motif';
}

/// La décision de la mère pour une écriture d'un poste : un [refus] éventuel, ce qu'il faut [ecrire] (champs à poser, y compris les marques de conflit et d'historique), les [alertes], et [rejeu] si
/// l'écriture ne change rien (acceptée sans effet).
class DecisionHos {
  const DecisionHos({this.refus, this.ecrire = const {}, this.alertes = const [], this.rejeu = false});
  final RefusHos? refus;
  final Map<String, Object?> ecrire;
  final List<AlerteHos> alertes;
  final bool rejeu;
}

String _s(Object? v) => '${v ?? ''}';
String _json(Object? v) => jsonEncode(v);
bool _egal(Object? a, Object? b) => _json(a) == _json(b);
bool _archivee(Map<String, Object?> f) => f['statut'] == 'archive';

/// Une fiche de [collection] est-elle de l'hospitalisation qui voyage ? Les ordres sont les `taches` de type `acte` ; une prescription du téléphone (`origine: mobile`) n'est jamais une prescription
/// d'hospitalisation (elle suit son propre chemin, la transcription).
bool hosFicheSynchronisable(String collection, Map<String, Object?> f) {
  switch (collection) {
    case colHosSoins:
    case colHosAdministrations:
      return true;
    case colHosTaches:
      return f['type'] == 'acte';
    case colHosPrescriptions:
      return f['origine'] != 'mobile';
  }
  return false;
}

String _jour(Object? v) {
  final s = _s(v);
  return s.length >= 10 ? s.substring(0, 10) : s;
}

/// L'identité de synchronisation COMMUNE (a) d'un soin, d'un ordre ou d'une prescription : « admission + objet + horaire prévu ». L'admission est désignée par le CODE du dossier du patient (RG-01 : le même
/// sur tous les postes), jamais par un identifiant local. `null` quand la clé est incomplète (la fiche garde alors l'identité propre à son poste : jamais une identité inventée) ou pour une administration.
String? hosIdentiteContenu(String collection, Map<String, Object?> f) {
  final code = _s(f['patientCode']).trim();
  if (code.isEmpty) return null;
  switch (collection) {
    case colHosSoins:
      if (_s(f['acte']).trim().isEmpty || _s(f['date']).isEmpty) return null;
      return 'SOI.${empreinteContenu([code, f['acte'], _jour(f['date']), f['heure']])}';
    case colHosTaches:
      if (f['type'] != 'acte' || _s(f['detail']).trim().isEmpty) return null;
      return 'ORD.${empreinteContenu([code, f['detail'], _jour(f['date'])])}';
    case colHosPrescriptions:
      final lignes = [for (final l in (f['lignes'] as List? ?? const [])) if (l is Map) _s(l['libelle'])];
      if (lignes.isEmpty || _s(f['date']).isEmpty || f['origine'] == 'mobile') return null;
      return 'PRE.${empreinteContenu([code, f['modalite'], _jour(f['date']), lignes.join(';')])}';
  }
  return null;
}

int? _rang(String collection, Object? etat) => hosRangsEtat[collection]?[_s(etat)];

/// L'instant de l'exécution d'une fiche (vide s'il n'est pas porté).
String _execLe(String collection, Map<String, Object?> f) {
  final c = hosChampsExecution[collection];
  return c == null ? '' : _s(f[c.first]);
}

String _execPar(String collection, Map<String, Object?> f) {
  final c = hosChampsExecution[collection];
  return c == null ? '' : _s(f[c.last]);
}

bool _fait(String collection, Map<String, Object?> f) => hosEtatFait[collection] != null && _s(f[hosChampEtat[collection]]) == hosEtatFait[collection];

/// Le geste qui permet à un rôle de déposer ces champs d'une collection (relu dans la matrice de la mère). `null` : aucun champ de ce type n'est écrit.
Set<String> hosGestesRequis(String collection, String type, Map<String, Object?> champs) {
  if (collection == colHosAdministrations || collection == colHosSoins) return {gesteHosDeposerSoins};
  // La création d'un ordre ou d'une prescription est le fait de qui l'ordonne.
  if (type == 'creer') return {gesteHosDeposerOrdres};
  final requis = <String>{};
  final etat = hosChampEtat[collection]!;
  final fait = hosEtatFait[collection] ?? 'termine';
  for (final k in champs.keys) {
    if (k == champRoleAuteur || k.startsWith('_') || k == 'idSync' || k == 'id') continue;
    if ((hosChampsContenu[collection] ?? const []).contains(k) || k == 'statutAvantArchivage' || (k == etat && champs[k] == 'archive')) {
      requis.add(gesteHosDeposerOrdres);
    } else if ((hosChampsExecution[collection] ?? const []).contains(k) || (k == etat && champs[k] == fait) || k == 'versionExecutee') {
      requis.add(gesteHosDeposerSoins);
    } else if ((hosChampsReglement[collection] ?? const []).contains(k) || k == etat) {
      requis.add(gesteHosDeposerReglement);
    } else {
      requis.add(gesteHosDeposerOrdres);
    }
  }
  return requis;
}

/// (f) Le contrôle de DROIT que la mère refait pour un poste rattaché : le rôle de l'auteur détient-il le geste de chaque champ écrit ? `null` : recevable. [roleAuteur] absent : refus nommé.
RefusHos? hosRefusDroit(String collection, String type, Map<String, Object?> champs, {required DroitsGestes gestes}) {
  final role = _s(champs[champRoleAuteur]).trim();
  if (role.isEmpty) {
    return (
      code: hosCodeRoleAuteurAbsent,
      motif: 'L’écriture d’hospitalisation (« $collection ») ne dit pas le rôle de son auteur : la mère ne peut pas relire le droit.',
      geste: 'Mettre le poste à jour, puis refaire le geste'
    );
  }
  for (final g in hosGestesRequis(collection, type, champs)) {
    if (!gestes.peut(role, g)) {
      return (
        code: hosCodeDroitRequis,
        motif: 'Le rôle « $role » ne détient pas le geste réservé « $g » : il ne dépose pas cette écriture d’hospitalisation (« $collection »).',
        geste: 'Demander à un rôle qui détient le geste, ou à la Direction de l’accorder dans Rôles et permissions › Gestes réservés'
      );
    }
  }
  return null;
}

List<Map<String, Object?>> _liste(Object? v) => [for (final x in (v as List? ?? const [])) if (x is Map) x.cast<String, Object?>()];

/// La version courante d'un ordre ou d'une prescription (1 tant qu'aucune modification n'a été versionnée).
int hosVersion(Map<String, Object?> f) => (f['version'] is num) ? (f['version'] as num).toInt() : 1;

/// Les administrations d'une prescription (par son identifiant) parmi [toutes], hors archivées.
List<Map<String, Object?>> hosAdministrationsDe(Object? prescriptionId, Iterable<Map<String, Object?>> toutes) =>
    [for (final a in toutes) if (_s(a['prescriptionId']) == _s(prescriptionId) && !_archivee(a)) a];

/// Les passages ADMINISTRÉS DEUX FOIS (c) : les groupes de fiches actives qui portent la même prescription, la même ligne et le même rang. Aucune n'est perdue : toutes restent, le conflit est nommé.
List<List<Map<String, Object?>>> hosAdministrationsEnDoublon(Iterable<Map<String, Object?>> administrations) {
  final groupes = <String, List<Map<String, Object?>>>{};
  for (final a in administrations) {
    if (_archivee(a) || _s(a['prescriptionId']).isEmpty) continue;
    groupes.putIfAbsent('${a['prescriptionId']}|${a['ligneIndex']}|${a['rang']}', () => []).add(a);
  }
  return [for (final g in groupes.values) if (g.length > 1) g];
}

AlerteHos hosAlerteDoubleAdministration(List<Map<String, Object?>> groupe) {
  final qui = {for (final a in groupe) _s(a['executant']).isEmpty ? '—' : _s(a['executant'])}.join(' et ');
  final a = groupe.first;
  return AlerteHos(hosCodeDoubleAdministration, '${_s(a['libelle'])} : le passage n° ${a['rang']} a été administré ${groupe.length} fois (par $qui). Les deux administrations sont gardées.');
}

/// LA DÉCISION DE LA MÈRE pour une écriture d'un poste (b à e). [type] : `creer`, `modifier` ou `archiver`. [actuel] : la fiche que la mère détient (`null` à la création). [champs] : ce que l'écriture pose.
/// [maintenant] : l'instant de la MÈRE (ISO UTC) : c'est lui qui ordonne les versions. [prescription] : pour une administration, la prescription qu'elle exécute (`null` si inconnue) ; [administrations] :
/// toutes les administrations actives que la mère détient (pour détecter le double passage et savoir si une prescription a été exécutée).
DecisionHos hosDecider({
  required String collection,
  required String type,
  required Map<String, Object?> champs,
  Map<String, Object?>? actuel,
  required String maintenant,
  Map<String, Object?>? prescription,
  Iterable<Map<String, Object?>> administrations = const [],
}) {
  final metier = {...champs}..remove(champRoleAuteur);
  final archivage = type == 'archiver' || _s(metier['statut']) == 'archive';

  if (collection == colHosAdministrations) {
    if (type == 'creer' && actuel == null) {
      final ecrire = <String, Object?>{};
      final alertes = <AlerteHos>[];
      if (prescription != null) {
        ecrire['versionExecutee'] = hosVersion(prescription);
        if (_archivee(prescription)) {
          ecrire['executionApresAnnulation'] = true;
          alertes.add(AlerteHos(hosCodeExecutionApresAnnulation, '${_s(metier['libelle'])} : administré après l’annulation de la prescription ${_s(prescription['reference'])} : l’annulation l’emporte, l’administration est gardée et signalée.'));
        }
      }
      final doubles = [for (final a in administrations) if (_s(a['prescriptionId']) == _s(metier['prescriptionId']) && '${a['ligneIndex']}' == '${metier['ligneIndex']}' && '${a['rang']}' == '${metier['rang']}' && !_archivee(a)) a];
      if (doubles.isNotEmpty) {
        ecrire['doubleAdministration'] = true;
        alertes.add(hosAlerteDoubleAdministration([...doubles, metier]));
      }
      return DecisionHos(ecrire: ecrire, alertes: alertes);
    }
    // Une administration déjà faite ne se défait jamais : ni archivage, ni retour en arrière (b).
    if (archivage && !(actuel != null && _archivee(actuel))) {
      return DecisionHos(refus: (
        code: hosCodeActeIrreversible,
        motif: 'Une administration enregistrée ne se défait jamais (RG-14) : elle ne s’archive pas par un poste.',
        geste: 'Signaler l’erreur à l’infirmier responsable : une correction se fait par une nouvelle écriture motivée'
      ));
    }
    // Hors archivage : les corrections de texte (observation) passent, champ à champ, comme toute fiche.
    final change = <String, Object?>{for (final e in metier.entries) if (actuel == null || !_egal(actuel[e.key], e.value)) e.key: e.value};
    return DecisionHos(ecrire: change, rejeu: change.isEmpty);
  }

  final etat = hosChampEtat[collection]!;
  final contenu = hosChampsContenu[collection] ?? const <String>[];
  final exec = hosChampsExecution[collection] ?? const <String>[];

  if (actuel == null) {
    // Création : un poste ne crée pas un ordre déjà exécuté sans exécutant ; pour le reste, la fiche est écrite telle quelle, versionnée à 1 pour un ordre.
    return DecisionHos(ecrire: {if (contenu.isNotEmpty) 'version': 1, if (contenu.isNotEmpty) 'versionLe': maintenant});
  }

  final ecrire = <String, Object?>{};
  final alertes = <AlerteHos>[];
  final annule = _archivee(actuel);

  // (b) Un acte fait ne s'archive pas.
  if (archivage && !annule && _fait(collection, actuel)) {
    return DecisionHos(refus: (
      code: hosCodeActeIrreversible,
      motif: collection == colHosSoins
          ? 'Ce soin est déjà réalisé (${_execPar(collection, actuel)}) : un acte fait ne se défait jamais (RG-14).'
          : 'Cet ordre est déjà fait (${_execPar(collection, actuel)}) : un acte fait ne se défait jamais (RG-14).',
      geste: 'Signaler l’erreur à l’infirmier responsable : une correction se fait par une nouvelle écriture motivée'
    ));
  }

  // (d) Le contenu d'un ordre ou d'une prescription.
  final contenuModifie = {for (final k in contenu) if (metier.containsKey(k) && !_egal(actuel[k], metier[k])) k: metier[k]};
  RefusHos? refus;
  if (contenuModifie.isNotEmpty && !annule) {
    final executee = collection == colHosTaches ? _s(actuel['statut']) == 'fait' : hosAdministrationsDe(actuel['id'], administrations).isNotEmpty;
    final precedent = {for (final k in contenuModifie.keys) k: actuel[k]};
    final v = hosVersion(actuel);
    if (executee) {
      refus = (
        code: hosCodeOrdreDejaExecute,
        motif: 'Cet ordre a déjà été exécuté (version $v) : l’exécution reste attachée à la version qu’elle a exécutée, elle ne se réécrit pas. La modification est gardée dans l’historique, sans effet.',
        geste: 'Établir un nouvel ordre plutôt que de modifier celui-ci'
      );
      final deja = _liste(actuel['versionsRefusees']);
      final entree = {'sur': v, 'le': maintenant, 'champs': contenuModifie};
      if (!deja.any((x) => _egal(x['champs'], contenuModifie))) ecrire['versionsRefusees'] = [...deja, entree];
    } else {
      final historique = _liste(actuel['historique']);
      ecrire['historique'] = [
        ...historique,
        {'version': v, 'le': _s(actuel['versionLe']), 'remplaceeLe': maintenant, 'champs': precedent}
      ];
      ecrire['version'] = v + 1;
      ecrire['versionLe'] = maintenant;
      ecrire.addAll(contenuModifie);
    }
  }

  // Le reste des champs, un par un.
  for (final e in metier.entries) {
    final k = e.key;
    if (contenu.contains(k)) continue;
    if (k == 'version' || k == 'versionLe' || k == 'historique' || k == 'versionsRefusees') continue;
    if (_egal(actuel[k], e.value)) continue;
    // Les champs d'exécution sont réglés avec l'état, plus bas.
    if (exec.contains(k)) continue;
    if (k == etat) {
      final ra = _rang(collection, actuel[k]), rn = _rang(collection, e.value);
      if (_s(e.value) == 'archive') {
        // (e) L'archivage d'un ordre est posé ; il l'emporte sur toute exécution postérieure.
        if (!annule) {
          ecrire[k] = e.value;
          if (metier.containsKey('statutAvantArchivage')) ecrire['statutAvantArchivage'] = metier['statutAvantArchivage'];
        }
        continue;
      }
      if (annule) continue; // l'annulation l'emporte : l'état reste « archive »
      if (ra != null && rn != null && rn <= ra) continue; // un état ne régresse jamais
      ecrire[k] = e.value;
      continue;
    }
    if (k == 'statutAvantArchivage') continue;
    ecrire[k] = e.value;
  }

  // (b) L'exécution : le premier fait est gardé ; le second est noté en conflit nommé.
  final poseFait = hosEtatFait[collection] != null && _s(metier[etat]) == hosEtatFait[collection];
  if (poseFait && exec.isNotEmpty) {
    final entrant = {for (final k in exec) k: metier[k]};
    final par = _s(metier[exec.last]), le = _s(metier[exec.first]);
    if (annule) {
      // (e) Exécution après annulation : gardée, marquée, alertée ; l'état reste « archive ».
      for (final k in exec) {
        if (metier.containsKey(k) && _s(actuel[k]).isEmpty) ecrire[k] = metier[k];
      }
      ecrire['executionApresAnnulation'] = true;
      alertes.add(AlerteHos(hosCodeExecutionApresAnnulation, 'Un ordre annulé a été exécuté après son annulation (${par.isEmpty ? 'exécutant non dit' : par}) : l’annulation l’emporte, l’exécution est gardée et signalée.'));
    } else if (!_fait(collection, actuel)) {
      for (final k in exec) {
        if (metier.containsKey(k)) ecrire[k] = metier[k];
      }
      ecrire[etat] = hosEtatFait[collection];
      if (contenu.isNotEmpty) ecrire['versionExecutee'] = hosVersion(actuel);
    } else {
      final parA = _execPar(collection, actuel), leA = _execLe(collection, actuel);
      final memeActe = parA == par && (le.isEmpty || leA.isEmpty || le == leA);
      if (!memeActe) {
        // Le premier fait (le plus ancien horodatage connu, à défaut celui que la mère détient) est gardé.
        final entrantPlusTot = le.isNotEmpty && leA.isNotEmpty && le.compareTo(leA) < 0;
        final perdant = entrantPlusTot ? {'par': parA, 'le': leA} : {'par': par, 'le': le};
        final retenu = entrantPlusTot ? par : parA;
        if (entrantPlusTot) {
          for (final k in exec) {
            if (entrant[k] != null) ecrire[k] = entrant[k];
          }
        }
        final deja = _liste(actuel['executionsEnConflit']);
        if (!deja.any((x) => _s(x['par']) == perdant['par'] && _s(x['le']) == perdant['le'])) {
          ecrire['executionsEnConflit'] = [...deja, {...perdant, 'retenu': retenu}];
          alertes.add(AlerteHos(hosCodeExecutionEnDouble, 'Cet acte a été marqué fait deux fois (${perdant['par']} et $retenu) : le premier est gardé, le second est noté.'));
        }
      }
    }
  } else if (exec.isNotEmpty) {
    // Des champs d'exécution sans l'état « fait » : seulement s'ils ne défont rien.
    for (final k in exec) {
      if (metier.containsKey(k) && _s(actuel[k]).isEmpty && _s(metier[k]).isNotEmpty) ecrire[k] = metier[k];
    }
  }

  ecrire.removeWhere((k, v) => _egal(actuel[k], v));
  return DecisionHos(refus: refus, ecrire: ecrire, alertes: alertes, rejeu: ecrire.isEmpty && refus == null);
}

/// LA FUSION AU PONT d'un poste (fileul ou mère) : [fusion] est la fusion champ à champ déjà faite ; elle est corrigée en place pour qu'un acte fait ne se défasse pas, que le premier fait soit gardé et
/// que la version la plus récente d'un ordre l'emporte (avec son historique). Idempotente et symétrique : deux postes qui se fusionnent dans l'ordre inverse convergent.
Map<String, Object?> hosFusionnerRecu(String collection, Map<String, Object?> fusion, Map<String, Object?> local, Map<String, Object?> recu) {
  if (!hosCollectionsFusion.contains(collection)) return fusion;
  if (collection == colHosAdministrations) {
    // Une administration enregistrée ne s'archive pas : l'archivage d'un poste qui ne l'a pas vue ne la défait pas.
    if (_archivee(fusion) && !(_archivee(local) && _archivee(recu))) {
      fusion['statut'] = local['statut'] == 'archive' ? recu['statut'] : local['statut'];
      if (fusion['statut'] == 'archive' || fusion['statut'] == null) fusion['statut'] = 'actif';
      fusion.remove('statutAvantArchivage');
    }
    return fusion;
  }
  final etat = hosChampEtat[collection]!;
  final exec = hosChampsExecution[collection] ?? const <String>[];
  final annuleLocal = _archivee(local), annuleRecu = _archivee(recu);
  // L'état : le rang le plus avancé (l'archivage, décision d'annulation, l'emporte déjà par `fusionnerArchivage`).
  if (!_archivee(fusion)) {
    final rl = _rang(collection, local[etat]), rr = _rang(collection, recu[etat]);
    if (rl != null && rr != null) fusion[etat] = rr > rl ? recu[etat] : local[etat];
  }
  // Le premier fait : l'horodatage et l'exécutant les plus anciens (la mère, détentrice du premier arrivé, fait foi en cas d'égalité).
  if (exec.isNotEmpty && _fait(collection, local) && _fait(collection, recu)) {
    final ll = _execLe(collection, local), lr = _execLe(collection, recu);
    final prendRecu = lr.isNotEmpty && (ll.isEmpty || lr.compareTo(ll) < 0);
    for (final k in exec) {
      final v = prendRecu ? recu[k] : local[k];
      if (v != null) fusion[k] = v;
    }
    // Les conflits nommés se réunissent (sans doublon).
    final reunis = [..._liste(local['executionsEnConflit'])];
    for (final x in _liste(recu['executionsEnConflit'])) {
      if (!reunis.any((y) => _s(y['par']) == _s(x['par']) && _s(y['le']) == _s(x['le']))) reunis.add(x);
    }
    if (reunis.isNotEmpty) fusion['executionsEnConflit'] = reunis;
  } else if (exec.isNotEmpty && _fait(collection, fusion)) {
    final source = _fait(collection, recu) ? recu : local;
    for (final k in exec) {
      if (source[k] != null) fusion[k] = source[k];
    }
    for (final k in const ['executionsEnConflit', 'versionExecutee', 'executionApresAnnulation']) {
      if (source[k] != null) fusion[k] = source[k];
    }
  }
  if (annuleLocal || annuleRecu) {
    for (final k in const ['executionApresAnnulation']) {
      final v = local[k] ?? recu[k];
      if (v != null) fusion[k] = v;
    }
  }
  // (d) Le contenu : la version la plus récente de la MÈRE (champ `version`) l'emporte ; l'historique et les refus se réunissent.
  if ((hosChampsContenu[collection] ?? const []).isNotEmpty) {
    final vl = hosVersion(local), vr = hosVersion(recu);
    if (vr > vl) {
      for (final k in hosChampsContenu[collection]!) {
        if (recu.containsKey(k)) fusion[k] = recu[k];
      }
      fusion['version'] = vr;
      if (recu['versionLe'] != null) fusion['versionLe'] = recu['versionLe'];
    } else if (vl >= vr && local.containsKey('version')) {
      fusion['version'] = vl;
      if (local['versionLe'] != null) fusion['versionLe'] = local['versionLe'];
    }
    for (final cle in const ['historique', 'versionsRefusees']) {
      final a = _liste(local[cle]), b = _liste(recu[cle]);
      final tous = [...a];
      for (final x in b) {
        if (!tous.any((y) => _egal(y, x))) tous.add(x);
      }
      if (tous.isNotEmpty) fusion[cle] = tous;
    }
  }
  return fusion;
}
