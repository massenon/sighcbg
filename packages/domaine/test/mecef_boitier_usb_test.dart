import 'dart:async';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// LA LIAISON USB DU BOÎTIER (Direction, 24/11/2026) sur un FAUX boîtier : la sonde est injectée, aucune commande du CC300 n'est supposée.
class FausseSonde implements SondeBoitier {
  FausseSonde({this.reponse, this.erreur, this.ports = const [], this.silence = false});
  ReponseHttpMecef? reponse;
  Object? erreur;
  List<String> ports;
  bool silence;
  final List<Uri> appels = [];

  @override
  Future<ReponseHttpMecef> obtenir(Uri url, Duration delai) {
    appels.add(url);
    if (silence) return Completer<ReponseHttpMecef>().future; // ne répond jamais
    if (erreur != null) return Future.error(erreur!);
    return Future.value(reponse!);
  }

  @override
  Future<List<String>> listerPorts() async => ports;
}

ReglagesBoitierUsb pilote({String adresse = 'http://localhost:4000', String chemin = '/etat', Object delai = 1}) =>
    ReglagesBoitierUsb.depuisValeurs(voie: boitierVoiePiloteLocal, adresse: adresse, chemin: chemin, delai: delai);

ReglagesBoitierUsb serie(String port) => ReglagesBoitierUsb.depuisValeurs(voie: boitierVoiePortSerie, port: port, delai: 1);

const demande = DemandeCertification(cle: 'F1', total: 10000, base: 10000, aib: 0);

void main() {
  group('réglages (lus en base, jamais en dur)', () {
    test('le registre déclare les cinq réglages, famille mecef, voie « non réglée » par défaut, sources « à valider »', () {
      final defs = {for (final d in definitionsParametres) d.cle: d};
      for (final k in [cleBoitierVoie, cleBoitierAdresseLocale, cleBoitierCheminTest, cleBoitierPortSerie, cleBoitierDelaiSecondes]) {
        expect(defs[k], isNotNull, reason: k);
        expect(defs[k]!.famille, 'mecef');
        expect(defs[k]!.mobile, isFalse);
        expect(defs[k]!.source, contains('valider'), reason: k);
      }
      expect(defs[cleBoitierVoie]!.defaut, boitierVoieNonReglee);
      expect(defs[cleBoitierPortSerie]!.defaut, '', reason: 'aucun port n’est supposé');
      expect(defs[cleBoitierDelaiSecondes]!.bornesStrictes, isTrue);
    });

    test('voie inconnue = non réglée ; délai hors bornes = semence, et dit', () {
      final r = ReglagesBoitierUsb.depuisValeurs(voie: 'bluetooth', delai: 0);
      expect(r.voie, boitierVoieNonReglee);
      expect(r.delaiIgnore, isTrue);
      expect(r.delaiSecondes, boitierDelaiDefautSecondes);
      expect(r.refus!.code, boitierCodeNonReglee);
    });

    test('refus nommés : adresse vide, non locale, illisible ; port vide ou illisible', () {
      expect(pilote(adresse: '').refus!.code, boitierCodeReglage);
      final distant = pilote(adresse: 'http://192.168.1.20:4000').refus!;
      expect(distant.motif, contains('n’est pas locale'));
      expect(distant.geste, isNotEmpty);
      expect(pilote(adresse: 'ftp://localhost').refus!.code, boitierCodeReglage);
      expect(pilote(chemin: 'etat').refus!.code, boitierCodeReglage);
      expect(pilote(adresse: 'http://127.0.0.1:4000').refus, isNull);
      expect(serie('').refus!.code, boitierCodeReglage);
      expect(serie('USB1').refus!.code, boitierCodeReglage);
      expect(serie('COM4').refus, isNull);
      expect(serie('/dev/ttyACM0').refus, isNull);
    });
  });

  group('Tester le boîtier (pilote local)', () {
    test('branché et répond : 200', () async {
      final s = FausseSonde(reponse: const ReponseHttpMecef(200, 'Ready'));
      final t = await testerBoitier(pilote(), s);
      expect(t.etat, EtatBoitier.branche);
      expect(t.code, boitierCodeBranche);
      expect(t.repond, isTrue);
      expect(s.appels.single.toString(), 'http://localhost:4000/etat');
      expect(t.versJournal()['detail'], 'Ready');
    });

    test('pilote présent, boîtier débranché : 503', () async {
      final t = await testerBoitier(pilote(), FausseSonde(reponse: const ReponseHttpMecef(503, 'DeviceNotConnected')));
      expect(t.etat, EtatBoitier.debranche);
      expect(t.geste, contains('Brancher'));
    });

    test('rien n’écoute : port introuvable', () async {
      final t = await testerBoitier(pilote(), FausseSonde(erreur: const BoitierInjoignable('connexion refusée')));
      expect(t.etat, EtatBoitier.introuvable);
      expect(t.code, boitierCodeIntrouvable);
    });

    test('pas de réponse dans le délai réglé', () async {
      final t = await testerBoitier(pilote(delai: 1), FausseSonde(silence: true));
      expect(t.etat, EtatBoitier.sansReponse);
      expect(t.motif, contains('1 s'));
    });

    test('réponse inattendue : statut inconnu, ou réponse illisible', () async {
      expect((await testerBoitier(pilote(), FausseSonde(reponse: const ReponseHttpMecef(404, 'Not Found')))).etat, EtatBoitier.reponseInattendue);
      expect((await testerBoitier(pilote(), FausseSonde(erreur: const BoitierReponseIllisible('octets')))).etat, EtatBoitier.reponseInattendue);
    });

    test('liaison non réglée : aucun appel', () async {
      final s = FausseSonde(reponse: const ReponseHttpMecef(200, 'Ready'));
      final t = await testerBoitier(ReglagesBoitierUsb.depuisValeurs(), s);
      expect(t.etat, EtatBoitier.nonReglee);
      expect(s.appels, isEmpty);
    });
  });

  group('Tester le boîtier (port série virtuel)', () {
    test('port absent : introuvable, avec les ports vus', () async {
      final t = await testerBoitier(serie('COM7'), FausseSonde(ports: ['COM1', 'COM3']));
      expect(t.etat, EtatBoitier.introuvable);
      expect(t.detail, contains('COM1, COM3'));
    });

    test('port présent : NON interrogé (jeu de commandes non publié), jamais « branché »', () async {
      final t = await testerBoitier(serie('com3'), FausseSonde(ports: ['COM1', 'COM3']));
      expect(t.etat, EtatBoitier.protocoleNonDocumente);
      expect(t.repond, isFalse);
    });
  });

  group('adaptateur boîtier USB : aucune facture bloquée, aucun numéro', () {
    test('sans liaison réglée, l’adaptateur d’avant (motif inchangé)', () {
      final a = adaptateurPourModeEtLiaison('boitier', modeleBoitier: 'ELTRADE CC300', reglages: ReglagesBoitierUsb.depuisValeurs(), sonde: FausseSonde());
      expect(a, isNot(isA<AdaptateurBoitierUsb>()));
      expect(a.refus!.motif, adaptateurPourMode('boitier', modeleBoitier: 'ELTRADE CC300').refus!.motif);
    });

    test('en mode e-MECeF, la liaison du boîtier ne compte pas', () {
      final a = adaptateurPourModeEtLiaison('emecef', reglages: pilote(), sonde: FausseSonde());
      expect(a.mode, 'emecef');
      expect(a, isNot(isA<AdaptateurBoitierUsb>()));
    });

    test('liaison réglée : non configuré pour l’émission (MECEF_NON_CONFIGURE), la liaison est nommée', () {
      final a = adaptateurPourModeEtLiaison('boitier', modeleBoitier: 'ELTRADE CC300', reglages: pilote(), sonde: FausseSonde());
      expect(a, isA<AdaptateurBoitierUsb>());
      expect(a.configure, isFalse);
      expect(a.refus!.code, mecefCodeNonConfigure);
      expect(a.refus!.motif, contains('http://localhost:4000'));
      expect(a.refus!.motif, contains('adaptateur ELTRADE CC300 : intégration à fournir par l’éditeur du boîtier'));
    });

    test('branché, débranché en cours de facture, pas de réponse, réponse invalide, reprise : toujours un refus nommé, jamais un numéro', () async {
      final s = FausseSonde(reponse: const ReponseHttpMecef(200, 'Ready'));
      final a = AdaptateurBoitierUsb(reglages: pilote(), sonde: s, modeleBoitier: 'ELTRADE CC300');
      final codes = <String>[];
      Future<void> essai() async {
        final r = await a.emettre(demande);
        expect(r.ok, isFalse);
        expect(r.numero, isNull);
        final champs = champsEnAttenteCertification(r.refus!, a.mode);
        expect(champs['statutMecef'], 'en_attente');
        codes.add(r.refus!.code);
      }

      await essai(); // branché : l'émission n'est pas branchée
      s.reponse = const ReponseHttpMecef(503, 'DeviceNotConnected');
      await essai(); // débranché en cours de facture
      s.silence = true;
      await essai(); // pas de réponse
      s
        ..silence = false
        ..reponse = const ReponseHttpMecef(500, '<html>');
      await essai(); // réponse invalide
      s.reponse = const ReponseHttpMecef(200, 'Ready');
      await essai(); // reprise
      expect(codes, [mecefCodeNonConfigure, boitierCodeDebranche, boitierCodeSansReponse, boitierCodeReponse, mecefCodeNonConfigure]);
    });
  });
}
