// ESSAI DE PARCOURS (e, côté téléphone) : APPAIRAGE D'UN MOBILE PAR LE MOTEUR DE L'APPLICATION (`MoteurMobileSync`, Direction, 25/11/2026). La VRAIE mère
// (`packages/sync_dart`) émet le code d'un téléphone (ce que fait « Appairer un mobile » de la console) ; le VRAI relais Laravel (`php -S`, base SQLite jetable) porte
// l'appairage ; le moteur de l'application reçoit le profil fixé par la mère. Refus nommés (`code|motif|geste`). L'affichage du code et du QR à la console est éprouvé par
// `apps/poste/test/parcours/parcours_code_mobile_qr_test.dart`, dont cet essai reprend les outils. Ignoré, avec sa raison, sans PHP ou `apps/web/vendor`.
@Timeout(Duration(minutes: 4))
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_mobile/moteur/moteur_mobile.dart';
import 'package:sigh_sync/sigh_sync.dart' show ConfigMere, Mere;

import '../../poste/test/parcours/outils_parcours.dart';
import 'aide_mobile.dart';

const _admin = 'secret-admin-parcours-mobile-app-25-11';
const _secretMere = 'secret-mere-parcours-mobile-app-0123456789';

void main() {
  final raison = RelaisPhp.indisponible();
  RelaisPhp? relais;
  late Mere mere;
  late Directory dossier;

  setUpAll(() async {
    if (raison != null) return;
    relais = await RelaisPhp.lancer(secretMere: _secretMere);
  });
  tearDownAll(() async => relais?.arreter());
  setUp(() async {
    HttpOverrides.global = null;
    if (raison != null) return;
    dossier = Directory.systemTemp.createTempSync('parcours-mobile-app-');
    mere = await Mere.creer(ConfigMere(
        port: 0, dbChemin: '${dossier.path}${Platform.pathSeparator}mere.db', admin: _admin, relais: relais!.url, secretRelais: _secretMere, dossierSauvegardes: '${dossier.path}${Platform.pathSeparator}s'));
    await mere.demarrer();
  });
  tearDown(() async {
    if (raison != null) return;
    await mere.arreter();
    try {
      dossier.deleteSync(recursive: true);
    } catch (_) {}
  });

  Future<Map<String, Object?>> chez(String methode, String chemin, [Object? corps]) =>
      appelerHttp(methode, 'http://127.0.0.1:${mere.portEcoute}$chemin', entetes: {'x-admin': _admin}, corps: corps);

  test('le moteur de l’application s’appaire avec le code et la clé montrés par la console : profil fixé par la mère, téléphone relevé ; refus nommés (agent, clé, code déjà servi)', skip: raison, () async {
    final c = await chez('POST', '/admin/code-mobile', {'etiquette': 'Téléphone réception parcours', 'profil': 'reception'});
    expect(c['statut'], 200, reason: '$c');
    final code = '${c['code']}', cle = '${c['cle']}';
    final moteur = MoteurMobileSync.creer(dbChemin: ':memory:', relais: relais!.url, graine: graineDeTest());
    addTearDown(moteur.arreter);
    // Sans le nom de l'agent : refus nommé, rien n'est consommé.
    await expectLater(moteur.appairer(code: code, cleClinique: cle), throwsA(predicate((e) => '$e'.contains('agent_requis'))));
    // Une clé mal recopiée pour un code inconnu : refus `code|motif|geste`.
    final distrait = MoteurMobileSync.creer(dbChemin: ':memory:', relais: relais!.url, graine: graineDeTest());
    addTearDown(distrait.arreter);
    Object? refus;
    try {
      await distrait.appairer(code: 'ZZZZ9999', cleClinique: base64.encode(List<int>.filled(32, 7)), agent: 'Agent distrait');
    } catch (e) {
      refus = e;
    }
    expect('$refus'.split('|'), hasLength(3), reason: 'refus nommé code|motif|geste : $refus');
    expect('$refus'.split('|').first, isNot(contains('appairage_refuse')), reason: 'le relais nomme sa raison : $refus');

    await moteur.appairer(code: code, cleClinique: cle, agent: 'Agent de la réception');
    await attendreEtat(() async {
      final etat = await chez('GET', '/admin/etat');
      return (etat['appareils'] as List).any((a) => (a as Map)['etiquette'] == 'Téléphone réception parcours' && a['role'] == 'mobile');
    }, 'la mère relève le téléphone par le relais', tour: moteur.actualiser);
    await attendreEtat(() => moteur.profil != null, 'la bienvenue de la mère (profil) arrive', tour: moteur.actualiser);
    expect(moteur.profil, ProfilMobile.receptionSecours, reason: 'le profil vient de la mère, jamais du téléphone');
    // Le code a servi : un second téléphone est refusé, nommément.
    final second = MoteurMobileSync.creer(dbChemin: ':memory:', relais: relais!.url, graine: graineDeTest());
    addTearDown(second.arreter);
    Object? reemploi;
    try {
      await second.appairer(code: code, cleClinique: cle, agent: 'Autre agent');
    } catch (e) {
      reemploi = e;
    }
    expect('$reemploi'.split('|'), hasLength(3), reason: 'un code ne sert qu’une fois : $reemploi');
    sansSecretEnClair('${relais!.journal}', [cle, code, _secretMere], 'journal du relais');
  });
}
