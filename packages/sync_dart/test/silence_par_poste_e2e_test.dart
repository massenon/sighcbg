// L'ALERTE DE SILENCE PAR POSTE DE BOUT EN BOUT (Direction, 24/11/2026 ; lot G du plan ADR-0010). Chaîne RÉELLE : le VRAI relais Laravel (`php -S`, SQLite jetable, crochets du
// banc ouverts pour raccourcir le délai), une vraie mère, un vrai poste fileul relié au relais. Le poste se tait : la tâche planifiée du relais (`relais:surveiller`, jouée ici à
// la main comme le cron) ouvre son silence, la mère le relève et l'écrit au journal d'appairage (la cloche des gestionnaires) et au tableau (`/admin/etat` → `silences`) ;
// le poste revient : le silence se ferme de lui-même, la mère note « de retour » et l'efface du tableau.
@Timeout(Duration(minutes: 6))
library;

import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart' show appEvtAppareilDeRetour, appEvtAppareilSilencieux, cheminFileulRelais;
import 'package:sigh_sync/src/fileul.dart';
import 'package:sigh_sync/src/mere.dart';
import 'package:test/test.dart';

import 'appairage_e2e_relais_test.dart' show RelaisPhp, appeler, secretMere;

void main() {
  final raison = RelaisPhp.indisponible();
  RelaisPhp? relais;
  late Mere mere;
  late Directory dossier;

  setUp(() async {
    if (raison != null) return;
    relais = await RelaisPhp.lancer(plus: {'RELAIS_BANC': 'true', 'RELAIS_SILENCE_MS_BANC': '2500'});
    dossier = Directory.systemTemp.createTempSync('silence-poste-');
    mere = await Mere.creer(ConfigMere(
        port: 0, dbChemin: ':memory:', admin: 'adm-essai', relais: relais!.url, secretRelais: secretMere, cleBase64: base64.encode(List.filled(32, 5)),
        dossierSauvegardes: '${dossier.path}${Platform.pathSeparator}sauvegardes'));
    await mere.demarrer();
  });
  tearDown(() async {
    if (raison != null) return;
    await mere.arreter();
    await relais?.arreter();
    try {
      dossier.deleteSync(recursive: true);
    } catch (_) {}
  });

  Future<Map<String, Object?>> chez(String methode, String chemin, [Object? corps]) =>
      appeler(methode, 'http://127.0.0.1:${mere.portEcoute}$chemin', entetes: {'x-admin': 'adm-essai'}, corps: corps);

  Future<List<Map>> journal() async => [for (final e in ((await chez('GET', '/admin/appairage/journal'))['evenements'] as List)) e as Map];

  Future<void> cron() async {
    final r = await relais!.artisan(['relais:surveiller']);
    expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
  }

  test('SILENCE PAR POSTE : le poste se tait, le cron du relais ouvre l’alerte, la mère la note (cloche et tableau) ; il revient, tout s’efface de soi-même', skip: raison, () async {
    final code = await chez('POST', '/admin/code', {'etiquette': 'Poste du laboratoire', 'role': 'fileul', 'profil': 'caissier'});
    final f = Fileul(ConfigFileul(port: 0, mere: 'http://127.0.0.1:${mere.portEcoute}', dbChemin: ':memory:', nom: 'Labo', chemin: cheminFileulRelais));
    expect((await f.commande('POST /appairer', {'code': code['code']}, const {})).$1, 200);
    expect(f.relie, isTrue, reason: '${f.etat.relaisErreur}');
    await f.cycleRelais(); // un signe au relais (relève et dépôt)
    await cron();
    await mere.pont.releverSilences();
    expect((await chez('GET', '/admin/etat'))['silences'], isEmpty, reason: 'il vient de parler : pas de silence');

    // Le poste se tait au-delà du délai (raccourci par le banc : 2,5 s).
    await Future<void>.delayed(const Duration(milliseconds: 3200));
    await cron();
    await mere.pont.releverSilences();
    final silences = (await chez('GET', '/admin/etat'))['silences'] as List;
    expect(silences.map((s) => (s as Map)['appareil']), contains(f.uuid), reason: 'le tableau d’appairage le montre');
    expect((silences.firstWhere((s) => (s as Map)['appareil'] == f.uuid) as Map)['type'], 'poste');
    final evt = (await journal()).where((e) => e['type'] == appEvtAppareilSilencieux && e['appareil'] == f.uuid).toList();
    expect(evt, hasLength(1), reason: 'un événement au journal d’appairage : la cloche des gestionnaires le reçoit');
    expect(evt.single['etiquette'], 'Poste du laboratoire');
    expect('${evt.single['motif']}', contains('délai'));
    // Rejouer ne double rien.
    await cron();
    await mere.pont.releverSilences();
    expect((await journal()).where((e) => e['type'] == appEvtAppareilSilencieux && e['appareil'] == f.uuid), hasLength(1));

    // Le poste revient : effacement automatique.
    await f.cycleRelais();
    await cron();
    await mere.pont.releverSilences();
    expect(((await chez('GET', '/admin/etat'))['silences'] as List).map((s) => (s as Map)['appareil']), isNot(contains(f.uuid)));
    expect((await journal()).where((e) => e['type'] == appEvtAppareilDeRetour && e['appareil'] == f.uuid), hasLength(1));
  });
}
