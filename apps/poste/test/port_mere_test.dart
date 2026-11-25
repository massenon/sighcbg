import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/config_clinique.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/lancement_poste.dart';
import 'package:sigh_poste/core/parametres_poste.dart';
import 'package:sigh_poste/core/port_mere.dart';
import 'package:sigh_poste/mere/activation.dart';
import 'package:sigh_sync/sigh_sync.dart';

/// LE PORT DE LA MÈRE RÉGLABLE, LE REFUS NOMMÉ D'UN PORT PRIS, LE DÉMARRAGE RÉDUIT (décisions de la Direction du 25/11/2026).
void main() {
  late Directory tmp;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('sigh-port-');
    PortMerePoste.valeur.value = const PortMere(port: portMereParDefaut, source: SourcePortMere.defaut);
  });
  tearDown(() {
    PortMerePoste.valeur.value = const PortMere(port: portMereParDefaut, source: SourcePortMere.defaut);
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  group('lecture du port (config-clinique.json, clé « port »)', () {
    test('lecture sûre : entier ou chiffres entre 1024 et 65535, sinon ignoré', () {
      expect(portMereLu(9100), 9100);
      expect(portMereLu('9100'), 9100);
      expect(portMereLu(' 1024 '), 1024);
      expect(portMereLu(65535), 65535);
      for (final v in [null, '', 80, 1023, 65536, 0, -1, 'abc', '90 00', 9100.5, '9100x', true]) {
        expect(portMereLu(v), isNull, reason: '$v');
      }
    });

    test('un port valide vient de l’installation ; absent : le défaut 9000, « par défaut, à valider »', () {
      final c = ConfigClinique.depuisJson({'relais': 'https://relais.exemple.bj', 'port': 9123});
      expect(c.port, 9123);
      expect(c.portMere.port, 9123);
      expect(c.portMere.source, SourcePortMere.installation);
      expect(c.portMere.libelleSource, 'réglé par l’installation');
      expect(c.portMere.refus, isNull);
      expect(c.portMere.adresseLocale, 'http://127.0.0.1:9123');

      final d = ConfigClinique.depuisJson({'relais': 'https://relais.exemple.bj'});
      expect(d.portMere.port, portMereParDefaut);
      expect(d.portMere.source, SourcePortMere.defaut);
      expect(d.portMere.libelleSource, 'par défaut, à valider');
      expect(d.portMere.refus, isNull);
    });

    test('une valeur invalide est IGNORÉE (défaut appliqué) mais NOMMÉE : PORT_INVALIDE, motif et geste', () {
      final c = ConfigClinique.depuisJson({'relais': 'https://relais.exemple.bj', 'port': 80});
      expect(c.relais, 'https://relais.exemple.bj', reason: 'le reste de la configuration est lu');
      expect(c.port, isNull);
      final p = c.portMere;
      expect(p.port, portMereParDefaut);
      expect(p.source, SourcePortMere.defaut);
      expect(p.refus!.code, refusPortInvalide);
      expect(p.refus!.motif, contains('« 80 »'));
      expect(p.refus!.geste, isNotEmpty);
      // Une clé vide n'est pas une valeur invalide.
      expect(ConfigClinique.depuisJson({'port': ''}).portMere.refus, isNull);
    });

    test('la mère avec son port est acceptée ; le port n’est jamais recopié au dossier des données', () {
      final c = ConfigClinique.depuisJson({'mere': 'http://192.168.1.10:9123', 'port': 9123});
      expect(c.mere, 'http://192.168.1.10:9123');
      expect(c.versJson().containsKey('port'), isFalse);
      expect(c.versJson()['mere'], 'http://192.168.1.10:9123');
    });

    test('lecture des deux fichiers : le port de l’installation (dossier du programme) est suivi ; un port invalide n’efface pas un port valide', () {
      final donnees = Directory('${tmp.path}/donnees')..createSync();
      final programme = Directory('${tmp.path}/programme')..createSync();
      File('${programme.path}/${ConfigClinique.nomFichier}').writeAsStringSync('{"relais": "https://relais.exemple.bj", "port": 9200}');
      File('${donnees.path}/${ConfigClinique.nomFichier}').writeAsStringSync('{"relais": "https://autre.exemple.bj", "port": "pas un port"}');
      ConfigCliniquePoste.charger(dossierDonnees: donnees.path, dossierExecutable: programme.path);
      expect(ConfigCliniquePoste.valeur.value.relais, 'https://autre.exemple.bj');
      expect(PortMerePoste.port, 9200);
      expect(PortMerePoste.valeur.value.source, SourcePortMere.installation);
      expect(PortMerePoste.valeur.value.refus, isNull);
      expect(PortMerePoste.adresseLocale, 'http://127.0.0.1:9200');

      // Sans clé « port » nulle part : le défaut.
      File('${programme.path}/${ConfigClinique.nomFichier}').writeAsStringSync('{"relais": "https://relais.exemple.bj"}');
      File('${donnees.path}/${ConfigClinique.nomFichier}').deleteSync();
      ConfigCliniquePoste.charger(dossierDonnees: donnees.path, dossierExecutable: programme.path);
      expect(PortMerePoste.port, portMereParDefaut);
      expect(PortMerePoste.valeur.value.libelleSource, 'par défaut, à valider');

      // Valeur invalide seule : défaut + PORT_INVALIDE.
      File('${programme.path}/${ConfigClinique.nomFichier}').writeAsStringSync('{"port": 70000}');
      ConfigCliniquePoste.charger(dossierDonnees: donnees.path, dossierExecutable: programme.path);
      expect(PortMerePoste.port, portMereParDefaut);
      expect(PortMerePoste.valeur.value.refus?.code, refusPortInvalide);
      ConfigCliniquePoste.valeur.value = const ConfigClinique();
      ConfigCliniquePoste.dossierEcriture = null;
    });
  });

  group('port occupé au démarrage de la mère', () {
    test('un faux serveur tient le port : refus NOMMÉ PORT_OCCUPE (jamais levé), écrit au journal technique ; le service se relance une fois le port libéré', () async {
      final faux = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = faux.port;
      PortMerePoste.valeur.value = PortMere(port: port, source: SourcePortMere.installation);
      final db = '${tmp.path}/mere.db';
      final service = ServiceMereLocal(ConfigMere(port: port, dbChemin: db, dossierSauvegardes: '${tmp.path}/sauvegardes'));

      final refus = await demarrerServiceMereNomme(service);
      expect(refus, isNotNull, reason: 'un refus RENDU, pas une exception : le poste reste utilisable');
      expect(refus!.code, refusPortOccupe);
      expect(refus.motif, contains('$port'));
      expect(refus.geste, contains('netstat -ano | findstr :$port'));
      expect(service.enMarche, isFalse);
      expect(PortMerePoste.valeur.value.refus?.code, refusPortOccupe, reason: 'l’écran « Réseau local » le dit');

      // La relance : tant que le port est pris, rien ; libéré, le service démarre et le refus se lève.
      var echecs = 0;
      final relance = relancerServiceMere(service.demarrer,
          intervalle: const Duration(milliseconds: 100), surSucces: PortMerePoste.serviceDemarre, surEchec: (_) => echecs++);
      await Future<void>.delayed(const Duration(milliseconds: 350));
      expect(service.enMarche, isFalse);
      expect(echecs, greaterThan(0));
      await faux.close();
      for (var i = 0; i < 50 && !service.enMarche; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      expect(service.enMarche, isTrue);
      expect(relance.isActive, isFalse);
      expect(PortMerePoste.valeur.value.refus, isNull);

      // Le journal technique de la mère garde la trace du refus.
      final lignes = await service.mere!.base.select("SELECT niveau, source, message FROM evenements WHERE message LIKE 'PORT_OCCUPE%'");
      expect(lignes, isNotEmpty);
      expect('${lignes.first['niveau']}', 'erreur');
      expect('${lignes.first['source']}', 'reseau');
      await service.arreter();
    });

    test('l’activation sur un port pris : service_non_demarre qui NOMME PORT_OCCUPE, avec le geste', () async {
      final faux = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final activation = ActivationMere(
          stockage: StockageMemoire(),
          service: ServiceMereLocal(ConfigMere(port: faux.port, dbChemin: ':memory:', dossierSauvegardes: '${tmp.path}/s')),
          relaisPour: (_, __) => _RelaisMuet(),
          portMere: faux.port);
      await expectLater(
          activation.activer(relais: 'https://r.exemple.bj', secretMere: 's', cleClinique: 'CLE-DE-CLINIQUE-0123456789'),
          throwsA(isA<ActivationRefusee>()
              .having((e) => e.code, 'code', 'service_non_demarre')
              .having((e) => e.motif, 'motif', contains(refusPortOccupe))
              .having((e) => e.geste, 'geste', contains('netstat'))));
      await faux.close();
    });

    test('un PORT_INVALIDE (défaut appliqué) est écrit au journal technique une fois le service en marche', () async {
      PortMerePoste.valeur.value = PortMere(port: 0, source: SourcePortMere.defaut, refus: refusPortInvalideDe('abc'));
      final service = ServiceMereLocal(ConfigMere(port: 0, dbChemin: '${tmp.path}/m2.db', dossierSauvegardes: '${tmp.path}/s2'));
      expect(await demarrerServiceMereNomme(service), isNull);
      expect(service.enMarche, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final lignes = await service.mere!.base.select("SELECT niveau FROM evenements WHERE message LIKE 'PORT_INVALIDE%'");
      expect(lignes.map((l) => '${l['niveau']}'), ['avertissement']);
      expect(PortMerePoste.valeur.value.refus?.code, refusPortInvalide, reason: 'la valeur reste ignorée : l’écran continue de le dire');
      await service.arreter();
    });
  });

  test('une mère DÉJÀ ACTIVÉE démarre son service au lancement sans l’assistant, et relit son relais de sa base', () async {
    final db = '${tmp.path}/mere-activee.db';
    // Première vie : activation (le relais saisi est rangé dans la base de la mère).
    final stockage = StockageMemoire();
    final premiere = ActivationMere(
        stockage: stockage,
        service: ServiceMereLocal(ConfigMere(port: 0, dbChemin: db, dossierSauvegardes: '${tmp.path}/s3')),
        relaisPour: (_, __) => _RelaisMuet());
    await premiere.activer(relais: 'https://relais.exemple.bj', secretMere: 'secret-mere-essai', cleClinique: 'CLE-DE-CLINIQUE-0123456789');
    await premiere.service.arreter();

    // Redémarrage de la machine : nouveau processus, mêmes réglages du poste, AUCUN relais ni secret fourni.
    final relance = ActivationMere(
        stockage: stockage,
        service: ServiceMereLocal(ConfigMere(port: 0, dbChemin: db, dossierSauvegardes: '${tmp.path}/s3')),
        relaisPour: (_, __) => throw StateError('le relais n’est pas rappelé au redémarrage'));
    final p = await relance.parametres();
    expect(p.mode, ModePoste.mere);
    expect(await demarrerServiceMereNomme(relance.service), isNull);
    expect(relance.service.enMarche, isTrue);
    final m = (relance.service as ServiceMereLocal).mere!;
    final meta = await m.base.select("SELECT * FROM meta");
    expect(meta.map((l) => l.values.map((v) => '$v').join('|')).join('\n'), contains('https://relais.exemple.bj'),
        reason: 'la mère relit le relais de sa base : son pont repart sans qu’un humain le ressaisisse');
    await relance.service.arreter();
  });

  group('argument --reduit', () {
    test('reconnu (et --minimise), casse indifférente ; absent : fenêtre normale', () {
      expect(demarrageReduit(const ['--reduit']), isTrue);
      expect(demarrageReduit(const ['--MINIMISE']), isTrue);
      expect(demarrageReduit(const ['autre', ' --reduit ']), isTrue);
      expect(demarrageReduit(const []), isFalse);
      expect(demarrageReduit(const ['--reduire', 'reduit']), isFalse);
    });

    test('main lit les arguments et RÉDUIT la fenêtre sans toucher à la connexion', () {
      final src = File('lib/main.dart').readAsStringSync();
      expect(src, contains('Future<void> main(List<String> arguments) async'));
      expect(src, contains('LancementPoste.reduit = demarrageReduit(arguments);'));
      expect(src, contains('await windowManager.minimize();'));
      // La connexion reste exigée : le lancement réduit ne touche pas à la session.
      final i = src.indexOf('SessionPoste? sessionDemarrage(');
      expect(src.substring(i, src.indexOf(';', i)), isNot(contains('reduit')));
      // Le runner Windows transmet la ligne de commande à Dart.
      expect(File('windows/runner/main.cpp').readAsStringSync(), contains('set_dart_entrypoint_arguments'));
    });
  });

  test('main ne connaît plus de port écrit en dur : tout passe par PortMerePoste', () {
    final src = File('lib/main.dart').readAsStringSync();
    final code = src.split('\n').where((l) => !l.trimLeft().startsWith('//')).join('\n');
    expect(code, isNot(contains('9000')));
    expect(code, contains('port: PortMerePoste.port'));
    expect(code, contains('demarrerServiceMereNomme(activation.service)'));
  });
}

class _RelaisMuet implements RelaisMere {
  @override
  Future<void> activer({required String uuid, required String etiquette, required bool remplacer, String? confirmation}) async {}
  @override
  Future<void> desactiver(String uuid) async {}
}
