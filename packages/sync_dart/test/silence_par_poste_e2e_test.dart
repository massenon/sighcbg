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

  // Le délai de silence raccourci par le banc. Le test NE DÉPEND PAS de la charge de la machine (décision du 24/11/2026) : aucune pause fixe ;
  // « pas de silence » ne s'affirme que sur un échange dont la durée MESURÉE (signe puis cron) est restée sous ce délai, et l'ouverture du silence s'attend
  // comme un ÉTAT, avec une échéance large.
  // Pourquoi 15 s et plus 2,5 s : un signe suivi du cron (`php artisan`) prend déjà ≈ 2,2 s sur une machine au repos (mesuré le 24/11/2026). Avec 2,5 s, un échange un peu
  // lent ouvrait un silence passager que la relève automatique de la mère (toutes les 5 s, hors du contrôle du test) notait au journal : événements en double, test rouge.
  const seuilMs = 15000;
  const echeance = Duration(minutes: 2);

  setUp(() async {
    if (raison != null) return;
    relais = await RelaisPhp.lancer(plus: {'RELAIS_BANC': 'true', 'RELAIS_SILENCE_MS_BANC': '$seuilMs'});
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

  /// Un signe au relais (relève et dépôt) PUIS le cron, rejoués jusqu'à ce que l'ensemble tienne sous le délai de silence, mesuré : alors, et alors seulement, le relais
  /// a forcément jugé le poste « récent » (signe postérieur au début de la mesure, jugement antérieur à sa fin). Une machine chargée rejoue ; elle ne fait pas rougir.
  Future<void> signeFraisPuisCron(Fileul f) async {
    final limite = DateTime.now().add(echeance);
    while (true) {
      final chrono = Stopwatch()..start();
      await f.cycleRelais();
      await cron();
      if (chrono.elapsedMilliseconds < seuilMs) return;
      if (DateTime.now().isAfter(limite)) fail('aucun échange signe + cron n’a tenu sous $seuilMs ms en ${echeance.inMinutes} min');
    }
  }

  test('SILENCE PAR POSTE : le poste se tait, le cron du relais ouvre l’alerte, la mère la note (cloche et tableau) ; il revient, tout s’efface de soi-même', skip: raison, () async {
    final code = await chez('POST', '/admin/code', {'etiquette': 'Poste du laboratoire', 'role': 'fileul', 'profil': 'caissier'});
    final f = Fileul(ConfigFileul(port: 0, mere: 'http://127.0.0.1:${mere.portEcoute}', dbChemin: ':memory:', nom: 'Labo', chemin: cheminFileulRelais));
    expect((await f.commande('POST /appairer', {'code': code['code']}, const {})).$1, 200);
    expect(f.relie, isTrue, reason: '${f.etat.relaisErreur}');
    await signeFraisPuisCron(f);
    await mere.pont.releverSilences();
    expect((await chez('GET', '/admin/etat'))['silences'], isEmpty, reason: 'il vient de parler : pas de silence');

    // Le poste se tait au-delà du délai (raccourci par le banc) : on ATTEND l'état « silence ouvert », cron joué comme le ferait cPanel, échéance large.
    final limite = DateTime.now().add(echeance);
    late List silences;
    while (true) {
      await cron();
      await mere.pont.releverSilences();
      silences = (await chez('GET', '/admin/etat'))['silences'] as List;
      if (silences.any((s) => (s as Map)['appareil'] == f.uuid)) break;
      if (DateTime.now().isAfter(limite)) fail('le silence du poste ne s’est pas ouvert en ${echeance.inMinutes} min');
      await Future<void>.delayed(const Duration(milliseconds: 250)); // intervalle de sondage, pas une attente de résultat
    }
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

    // Le poste revient : effacement automatique (signe et cron tenus sous le délai, mesuré).
    await signeFraisPuisCron(f);
    await mere.pont.releverSilences();
    expect(((await chez('GET', '/admin/etat'))['silences'] as List).map((s) => (s as Map)['appareil']), isNot(contains(f.uuid)));
    expect((await journal()).where((e) => e['type'] == appEvtAppareilDeRetour && e['appareil'] == f.uuid), hasLength(1));
  });
}
