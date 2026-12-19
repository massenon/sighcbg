/// L'ÉCRAN « SYNCHRONISATION » CÔTÉ MÈRE (décision U 12 du 23/11/2026) : ce que la mère sait de sa propre santé de synchronisation, rassemblé en UN seul état que le poste dessine.
///
/// Rien n'est inventé ici : les compteurs sont ceux que la mère tient déjà (appareils, dernier contact, curseur de journal, battement, enveloppes du relais) ; les jugements et les seuils
/// sont ceux du domaine (`synchro_sante.dart`), lus aux réglages de la mère. Aucune règle n'est écrite deux fois. Aucun nom de personne ni de patient : un poste ne porte que son
/// étiquette d'appairage.
library;

import 'dart:convert';

import 'commun.dart';
import 'depot.dart' show Ligne;
import 'mere.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'reglages_mere.dart';

/// La source de vérité de l'écran : un appel, un état. [maintenant] est injectable (essais).
Future<Map<String, Object?>> etatSynchronisationMere(Mere m, {int? maintenant}) async {
  final base = m.base;
  final now = maintenant ?? maintenantMs();
  final seuils = await seuilsSynchroMere(base, DateTime.fromMillisecondsSinceEpoch(now));
  // Un appareil appairé avant le suivi de la date d'appairage : le délai « jamais vu » compte à partir de la première lecture (jamais d'une date inventée dans le passé).
  await m.verrou.executer(() => base.exec("UPDATE appareils SET appaire_le=? WHERE appaire_le IS NULL AND dernier_contact IS NULL", [now]));
  final seq = await m.seqMax();
  final conflits = <String, int>{};
  for (final c in await base.select("SELECT appareil, COUNT(*) AS n FROM conflits WHERE etat='ouvert' GROUP BY appareil")) {
    conflits['${c['appareil']}'] = (c['n'] as num).toInt();
  }

  // La boîte du relais : enveloppes déposées par chaque appareil et pas encore relevées par la mère. `null` : le relais ne répond pas (dit, jamais zéro).
  Map<String, int>? boites;
  if (m.pont.actif) {
    try {
      final liste = (await m.pont.rel('GET', '/mere/appareils'))['appareils'] as List;
      boites = {};
      for (final a in liste) {
        final uuid = '${(a as Map)['uuid']}';
        final recu = await base.metaInt('recu_n:$uuid');
        final reste = (a['max_n'] as num).toInt() - recu;
        boites[uuid] = reste < 0 ? 0 : reste;
      }
    } catch (_) {
      boites = null;
    }
  }

  final fileuls = <Map<String, Object?>>[];
  final mobiles = <Map<String, Object?>>[];
  for (final a in await base.select("SELECT uuid,etiquette,role,dernier_contact,dernier_releve,dernier_seq,appaire_le,profil,fonction FROM appareils WHERE etat='actif' ORDER BY role, etiquette, uuid")) {
    final uuid = '${a['uuid']}';
    final direct = (a['dernier_contact'] as num?)?.toInt();
    final releve = (a['dernier_releve'] as num?)?.toInt();
    // Le dernier signe de vie : contact direct ou dépôt relevé au relais, le plus récent des deux (un téléphone n'a que le second).
    final contact = direct == null ? releve : (releve == null || direct >= releve ? direct : releve);
    final appaire = (a['appaire_le'] as num?)?.toInt();
    final boite = boites?[uuid];
    if (a['role'] == 'mobile') {
      final j = synchroJugerMobile(dernierSigneMs: contact, maintenantMs: now, seuils: seuils);
      final b = synchroJugerBoite(enveloppes: boites == null ? null : (boite ?? 0), seuils: seuils);
      mobiles.add({
        'uuid': uuid,
        'etiquette': synchroNomPoste('${a['etiquette'] ?? ''}', uuid),
        'profil': a['profil'],
        'fonction': a['fonction'],
        'dernierContact': contact,
        'appaireLe': appaire,
        ...j.json(),
        'boite': boites == null ? null : (boite ?? 0),
        'boiteEtat': b.etat,
        'boiteNiveau': b.niveau,
      });
    } else {
      final retard = contact == null ? null : (() {
        final r = seq - ((a['dernier_seq'] as num?)?.toInt() ?? 0);
        return r < 0 ? 0 : r;
      })();
      final j = synchroJugerFileul(dernierContactMs: contact, retardJournal: retard, maintenantMs: now, appaireLeMs: appaire, seuils: seuils);
      final b = synchroJugerBoite(enveloppes: boites == null ? null : (boite ?? 0), seuils: seuils);
      fileuls.add({
        'uuid': uuid,
        'poste': synchroNomPoste('${a['etiquette'] ?? ''}', uuid),
        'dernierContact': contact,
        'appaireLe': appaire,
        'retardJournal': retard,
        'conflitsOuverts': conflits[uuid] ?? 0,
        ...j.json(),
        'boite': boites == null ? null : (boite ?? 0),
        'boiteEtat': b.etat,
        'boiteNiveau': b.niveau,
      });
    }
  }

  final battement = await base.metaInt('relais_dernier_ok');
  final retardReplication = seq - await base.metaInt('rep_seq');
  final mere = m.pont.actif
      ? synchroJugerMere(battementMs: battement == 0 ? null : battement, maintenantMs: now, seuils: seuils)
      : const JugementSynchro(synchroNonPublie, 'inconnu', 'Aucun relais configuré : la mère ne bat vers aucun relais.');
  final publies = m.pont.actif ? await m.pont.fileulsPublies() : null;

  final historique = [
    for (final e in await base.select("SELECT quand, niveau, message FROM evenements WHERE source='synchro' ORDER BY quand DESC, id DESC LIMIT 40"))
      {'quand': e['quand'], 'message': e['message']}
  ];
  return {
    'maintenant': now,
    'seuils': seuils.json(),
    'protocole': versionProtocole,
    'seqMax': seq,
    'relais': {
      'actif': m.pont.actif,
      'dernierBattement': battement == 0 ? null : battement,
      'retardReplication': retardReplication < 0 ? 0 : retardReplication,
      'enveloppesDeposees': await base.metaInt('rep_n'),
      'boiteMesuree': boites != null,
      'boiteTotale': boites?.values.fold<int>(0, (a, b) => a + b),
      ...mere.json().map((k, v) => MapEntry('mere${k[0].toUpperCase()}${k.substring(1)}', v)),
    },
    'publication': {
      'protocole': versionProtocole,
      'fileulsPublies': publies?.length,
      'publiee': m.pont.actif && publies != null,
    },
    'fileuls': fileuls,
    'mobiles': mobiles,
    'niveau': synchroPireNiveau([
      mere.niveau,
      for (final f in fileuls) f['niveau'] as String,
      for (final f in fileuls) f['boiteNiveau'] as String? ?? 'ok',
      for (final x in mobiles) x['niveau'] as String,
      for (final x in mobiles) x['boiteNiveau'] as String? ?? 'ok',
    ]),
    'dernierReleve': await base.metaInt('synchro_dernier_releve'),
    'historique': historique,
  };
}

/// LE RELEVÉ PÉRIODIQUE : au plus un par « intervalle de relevé » réglé (10 min par défaut), la mère compare l'état de chaque poste et de chaque téléphone au relevé précédent et INSCRIT
/// chaque changement d'état à son journal technique (source `synchro`). L'historique n'est donc pas un tableau de mesures mais la suite des changements, que la durée de conservation
/// réglée (90 jours par défaut) borne. Rend le nombre de changements inscrits ; `null` quand le relevé n'est pas encore dû.
Future<int?> releverSynchronisation(Mere m, {int? maintenant}) async {
  final base = m.base;
  final now = maintenant ?? maintenantMs();
  final seuils = await seuilsSynchroMere(base, DateTime.fromMillisecondsSinceEpoch(now));
  final dernier = await base.metaInt('synchro_dernier_releve');
  if (dernier != 0 && now - dernier < seuils.intervalleReleveMin * 60000) return null;
  final etat = await etatSynchronisationMere(m, maintenant: now);
  final avant = <String, String>{};
  final brut = await base.meta('synchro_etats');
  if (brut != null && brut.isNotEmpty) {
    try {
      for (final e in (jsonDecode(brut) as Map).entries) {
        avant['${e.key}'] = '${e.value}';
      }
    } catch (_) {/* un relevé précédent illisible vaut « aucun » */}
  }
  final apres = <String, String>{};
  var inscrits = 0;
  for (final x in [...(etat['fileuls'] as List), ...(etat['mobiles'] as List)]) {
    final f = (x as Map).cast<String, Object?>();
    final cle = '${f['uuid']}';
    final nom = '${f['poste'] ?? f['etiquette']}';
    final e = '${f['etat']}';
    apres[cle] = e;
    if (avant.containsKey(cle) && avant[cle] != e) {
      await m.verrou.executer(() => m.evenement('info', 'synchro', '« $nom » : ${synchroLibelleEtat(avant[cle]!)} → ${synchroLibelleEtat(e)}. ${f['detail']}', quand: now));
      inscrits++;
    } else if (!avant.containsKey(cle) && e != synchroAJour) {
      await m.verrou.executer(() => m.evenement('info', 'synchro', '« $nom » : ${synchroLibelleEtat(e)}. ${f['detail']}', quand: now));
      inscrits++;
    }
  }
  await m.verrou.executer(() async {
    await base.poserMeta('synchro_etats', jsonEncode(apres));
    await base.poserMeta('synchro_dernier_releve', now);
    // La conservation réglée : un changement plus ancien que la durée (90 jours par défaut, 30 à 365) est retiré.
    await base.exec("DELETE FROM evenements WHERE source='synchro' AND quand<?", [now - seuils.historiqueJours * 86400000]);
  });
  return inscrits;
}

/// LA LIAISON RÉELLE DE LA MÈRE AU RELAIS (barre supérieure, 24/11/2026) : ce que la pastille « Synchronisé / Hors ligne » et la modale « Synchronisation » du poste mère affichent.
///
/// Une seule lecture, sans appel réseau (la barre l'interroge toutes les quelques secondes) : le dernier échange RÉUSSI avec le relais (le battement part toutes les 300 ms, un dépôt ou une relève
/// comptent aussi), jugé avec les seuils réglés (`synchroJugerMere`), ce qui reste à répliquer vers le relais, et le dernier échec NOMMÉ. Sans relais configuré, la mère le dit (`actif: false`) :
/// ce n'est pas une panne, c'est une mère qui travaille seule.
Future<Map<String, Object?>> liaisonRelaisMere(Mere m, {int? maintenant}) async {
  final base = m.base;
  final now = maintenant ?? maintenantMs();
  final seuils = await seuilsSynchroMere(base, DateTime.fromMillisecondsSinceEpoch(now));
  final actif = m.pont.actif;
  final meta = await base.metaInt('relais_dernier_ok');
  final vif = m.pont.dernierEchangeRelaisMs;
  final dernier = vif > meta ? vif : meta;
  final j = actif
      ? synchroJugerMere(battementMs: dernier == 0 ? null : dernier, maintenantMs: now, seuils: seuils)
      : const JugementSynchro(synchroNonPublie, 'inconnu', 'Aucun relais configuré : la mère travaille seule.');
  final reste = await m.seqMax() - await base.metaInt('rep_seq');
  return {
    'maintenant': now,
    'actif': actif,
    'dernierEchange': dernier == 0 ? null : dernier,
    'etat': j.etat,
    'niveau': j.niveau,
    'detail': j.detail,
    'enAttente': reste < 0 ? 0 : reste,
    'echec': actif ? m.pont.dernierEchecRelais : null,
    'protocole': versionProtocole,
  };
}

/// « ENVOI SUR TOUS LES POSTES FILEULS » (mère seule) : la mère inscrit la demande (date, journal technique) puis attend, au plus [attenteMs], que CHAQUE fileul actif se manifeste après elle.
/// Un fileul ne reçoit pas d'ordre : il tient une boucle permanente (un passage par seconde au plus, envoi puis réception) ; la demande mesure donc sa réponse, poste par poste. Un poste qui ne
/// se manifeste pas dans le délai est nommé avec son code et son geste ; jamais « tout va bien » par défaut.
Future<Map<String, Object?>> demanderSynchroFileuls(Mere m, {int attenteMs = 4000}) async {
  final base = m.base;
  final debut = maintenantMs();
  await m.verrou.executer(() async {
    await base.poserMeta('synchro_demandee_le', debut);
    await m.evenement('info', 'synchro', 'Envoi demandé à tous les postes fileuls.');
  });
  Future<List<Ligne>> postes() => m.verrou.executer(() => base.select("SELECT uuid,etiquette,dernier_contact,dernier_seq,appaire_le FROM appareils WHERE etat='actif' AND role<>'mobile' ORDER BY etiquette, uuid"));
  var lus = await postes();
  final fin = debut + attenteMs;
  bool tousRepondus(List<Ligne> l) => l.every((p) => ((p['dernier_contact'] as num?)?.toInt() ?? 0) >= debut);
  while (!tousRepondus(lus) && maintenantMs() < fin) {
    await Future<void>.delayed(const Duration(milliseconds: 150));
    lus = await postes();
  }
  final seq = await m.seqMax();
  final resultats = <Map<String, Object?>>[];
  for (final p in lus) {
    final contact = (p['dernier_contact'] as num?)?.toInt();
    final repondu = contact != null && contact >= debut;
    final retard = seq - ((p['dernier_seq'] as num?)?.toInt() ?? 0);
    final nom = synchroNomPoste('${p['etiquette'] ?? ''}', '${p['uuid']}');
    resultats.add({
      'uuid': '${p['uuid']}',
      'poste': nom,
      'repondu': repondu,
      'dernierContact': contact,
      'retardJournal': contact == null ? null : (retard < 0 ? 0 : retard),
      if (!repondu) ...{
        'code': contact == null ? 'poste_jamais_vu' : 'poste_ne_repond_pas',
        'motif': contact == null
            ? 'Ce poste n’a encore jamais pris contact avec la mère.'
            : 'Ce poste n’a pas répondu dans les ${(attenteMs / 1000).round()} secondes : il est éteint, coupé du réseau ou suspendu.',
        'geste': 'Vérifier que le poste est allumé et relié au réseau de la clinique, puis demander de nouveau',
      },
    });
  }
  return {'demandeLe': debut, 'postes': resultats, 'tousRepondus': resultats.every((r) => r['repondu'] == true)};
}
