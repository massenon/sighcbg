import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/service_parametres.dart';
import 'package:sigh_poste/donnees/boitier_usb_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/mecef_poste.dart';
import 'package:sigh_poste/donnees/normalisation_mecef.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';
import 'm14_aide.dart';

/// LA LIAISON USB DU BOÎTIER (Direction, 24/11/2026 : le CC300 se branche en USB). Un FAUX boîtier : un serveur HTTP local (la voie « pilote local ») et un faux
/// port série injecté (la voie « port série »). Aucune commande du CC300 n'est supposée ; aucune facture n'est bloquée ni ne reçoit de numéro.
final aujourdhui = DateTime(2026, 10, 30);

Magasin magasin() => Magasin.depuisDossier(Magasin.collectionsDuJeu);

void regler(Magasin m, Map<String, Object> v) {
  final s = serviceParametres(m, auteur: () => 'DAF', horloge: () => aujourdhui);
  for (final e in v.entries) {
    final r = s.regler(e.key, e.value, parametreDateIso(aujourdhui), motif: 'essai');
    expect(r.ok, isTrue, reason: '${e.key} : ${r.refus?.motif}');
  }
}

Fiche vente(Magasin m) => m.collection('factures').inserer({
      'numero': 'FN-TEST-USB',
      'montantTTC': 10000,
      'montantPaye': 10000,
      'statutPaiement': 'soldee',
      'statutMecef': 'en_attente',
      'statut': 'actif',
      'lignes': [
        {'id': 'L1', 'designation': 'Consultation', 'quantite': 1, 'prixUnitaire': 10000, 'partAssureur': 0, 'partPatient': 10000, 'statutPaiement': 'paye'}
      ],
    }, prefixe: 'FAC').fiche;

/// Un faux pilote local : il rend le statut et le corps qu'on lui donne, ou se tait.
class FauxPilote {
  late HttpServer serveur;
  int statut = 200;
  String corps = 'Ready';
  bool silence = false;
  final List<String> chemins = [];

  Future<void> demarrer([int port = 0]) async {
    serveur = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    serveur.listen((req) async {
      chemins.add(req.uri.path);
      if (silence) return; // ne répond jamais
      req.response
        ..statusCode = statut
        ..write(corps);
      await req.response.close();
    });
  }

  String get adresse => 'http://127.0.0.1:${serveur.port}';
  Future<void> arreter() => serveur.close(force: true);
}

class FauxPorts implements SondeBoitier {
  FauxPorts(this.ports);
  List<String> ports;
  @override
  Future<ReponseHttpMecef> obtenir(Uri url, Duration delai) => throw StateError('aucun appel HTTP en voie série');
  @override
  Future<List<String>> listerPorts() async => ports;
}

void main() {
  setUpAll(chargerPolices);
  tearDown(() {
    ToastsSigh.viderPourTests();
    sondePourTests = null;
  });

  test('les réglages se LISENT au registre : voie « non réglée » semée, aucun port supposé ; une version datée les règle', () {
    final m = magasin();
    final r0 = reglagesBoitierDuPoste(m, aujourdhui);
    expect(r0.voie, boitierVoieNonReglee);
    expect(r0.portSerie, isEmpty);
    expect(adaptateurDuPoste(m, aujourdhui), isNot(isA<AdaptateurBoitierUsb>()), reason: 'sans liaison réglée, rien ne change');
    regler(m, {cleBoitierVoie: boitierVoiePortSerie, cleBoitierPortSerie: 'COM4', cleBoitierDelaiSecondes: 3});
    final r = reglagesBoitierDuPoste(m, aujourdhui);
    expect([r.voie, r.portSerie, r.delaiSecondes], [boitierVoiePortSerie, 'COM4', 3]);
    // Le registre refuse un délai hors de ses bornes, en le nommant.
    final h = serviceParametres(m, auteur: () => 'DAF', horloge: () => aujourdhui).regler(cleBoitierDelaiSecondes, 0, parametreDateIso(aujourdhui), motif: 'essai');
    expect(h.ok, isFalse);
  });

  group('faux boîtier derrière un pilote HTTP local (dart:io réel)', () {
    late FauxPilote pilote;
    HttpOverrides? avant;
    setUp(() async {
      // La liaison du banc de widgets simule toute requête HTTP (statut 400) : ces essais parlent au VRAI client de dart:io.
      avant = HttpOverrides.current;
      HttpOverrides.global = null;
      pilote = FauxPilote();
      await pilote.demarrer();
    });
    tearDown(() async {
      await pilote.arreter();
      HttpOverrides.global = avant;
    });

    test('branché et répond, débranché, pas de réponse, réponse invalide, port introuvable, reprise ; chaque essai au journal', () async {
      final m = magasin();
      regler(m, {cleBoitierVoie: boitierVoiePiloteLocal, cleBoitierAdresseLocale: pilote.adresse, cleBoitierCheminTest: '/etat', cleBoitierDelaiSecondes: 1});
      final etats = <EtatBoitier>[];
      Future<void> essai() async => etats.add((await essayerBoitier(m, aujourdhui, sonde: const SondeBoitierPoste())).etat);

      await essai(); // branché
      expect(pilote.chemins.last, '/etat');
      pilote.statut = 503;
      pilote.corps = 'DeviceNotConnected';
      await essai(); // débranché
      pilote.silence = true;
      await essai(); // pas de réponse
      pilote
        ..silence = false
        ..statut = 418
        ..corps = '<html>';
      await essai(); // réponse invalide
      final port = pilote.serveur.port;
      await pilote.arreter();
      // Sous Windows, une connexion refusée sur la boucle locale n'est dite qu'après environ deux secondes de nouvelles tentatives : délai élargi.
      regler(m, {cleBoitierDelaiSecondes: 5});
      await essai(); // rien n'écoute : introuvable
      pilote = FauxPilote();
      await pilote.demarrer(port);
      await essai(); // reprise
      expect(etats, [EtatBoitier.branche, EtatBoitier.debranche, EtatBoitier.sansReponse, EtatBoitier.reponseInattendue, EtatBoitier.introuvable, EtatBoitier.branche]);
      final journal = essaisBoitier(m);
      expect(journal.length, 6);
      expect(journal.first['reference'], boitierCodeBranche, reason: 'le plus récent d’abord');
      expect(journal.map((e) => e['succes']).toList(), [true, false, false, false, false, true]);
      expect(journal.every((e) => e['module'] == 'MECEF' && '${e['utilisateur']}'.isNotEmpty), isTrue);
    });

    test('débranché EN COURS de facture : la vente encaissée reste en attente, sans numéro, puis se retransmet sans doublon à la reprise', () async {
      final m = magasin();
      regler(m, {cleBoitierVoie: boitierVoiePiloteLocal, cleBoitierAdresseLocale: pilote.adresse, cleBoitierDelaiSecondes: 1});
      final f = vente(m);
      // Le boîtier répondait à l'ouverture de la caisse...
      expect((await essayerBoitier(m, aujourdhui, sonde: const SondeBoitierPoste())).repond, isTrue);
      // ...puis on le débranche pendant la facture.
      pilote.statut = 503;
      final ad = adaptateurDuPoste(m, aujourdhui);
      expect(ad, isA<AdaptateurBoitierUsb>());
      final emis = await ad.emettre(const DemandeCertification(cle: 'F', total: 10000, base: 10000, aib: 0));
      expect(emis.ok, isFalse);
      expect(emis.refus!.code, boitierCodeDebranche);
      final r = normaliserVente(m, '${f['id']}', maintenant: aujourdhui);
      expect(r.ok, isFalse);
      expect(r.code, mecefCodeNonConfigure, reason: 'l’émission n’est pas branchée : la vente attend, elle n’est pas refusée');
      expect(r.motif, contains(pilote.adresse));
      var apres = m.collection('factures').parId(f['id'])!;
      expect([apres['statutMecef'], apres['numeroMecef'], apres['modeMecef'], apres['modeleBoitierMecef']], ['en_attente', null, 'boitier', 'ELTRADE CC300']);
      // Reprise : le boîtier revient ; la vente se retransmet, toujours sans numéro fabriqué, et sans changer d'état.
      pilote.statut = 200;
      expect((await essayerBoitier(m, aujourdhui, sonde: const SondeBoitierPoste())).repond, isTrue);
      normaliserVente(m, '${f['id']}', maintenant: aujourdhui);
      apres = m.collection('factures').parId(f['id'])!;
      expect([apres['statutMecef'], apres['numeroMecef']], ['en_attente', null]);
      expect(numerosPris(m).where((n) => n.contains('USB')), isEmpty);
    });

    test('une adresse non locale est refusée au réglage du test : rien n’est appelé', () async {
      final m = magasin();
      regler(m, {cleBoitierVoie: boitierVoiePiloteLocal, cleBoitierAdresseLocale: 'http://10.0.0.5:${pilote.serveur.port}'});
      final t = await essayerBoitier(m, aujourdhui, sonde: const SondeBoitierPoste());
      expect(t.etat, EtatBoitier.nonReglee);
      expect(t.code, boitierCodeReglage);
      expect(pilote.chemins, isEmpty);
    });
  });

  group('faux port série injecté', () {
    test('port absent : introuvable ; port présent : non interrogé (jeu de commandes non publié)', () async {
      final m = magasin();
      regler(m, {cleBoitierVoie: boitierVoiePortSerie, cleBoitierPortSerie: 'COM4'});
      final sonde = FauxPorts(['COM1']);
      expect((await essayerBoitier(m, aujourdhui, sonde: sonde)).etat, EtatBoitier.introuvable);
      sonde.ports = ['COM1', 'COM4'];
      final t = await essayerBoitier(m, aujourdhui, sonde: sonde);
      expect(t.etat, EtatBoitier.protocoleNonDocumente);
      expect(t.repond, isFalse);
    });

    test('la détection Windows lit la table SERIALCOMM (lecture seule) et trie les ports', () async {
      const sortie = '\r\nHKEY_LOCAL_MACHINE\\HARDWARE\\DEVICEMAP\\SERIALCOMM\r\n    \\Device\\Serial0    REG_SZ    COM1\r\n    \\Device\\USBSER000    REG_SZ    COM12\r\n    \\Device\\VCP0    REG_SZ    COM4\r\n';
      expect(portsDepuisRegistre(sortie), ['COM1', 'COM4', 'COM12']);
      expect(portsDepuisRegistre(''), isEmpty);
      if (Platform.isWindows) {
        final s = SondeBoitierPoste(lanceur: (exe, args) async {
          expect([exe, ...args], ['reg', 'query', r'HKLM\HARDWARE\DEVICEMAP\SERIALCOMM']);
          return ProcessResult(0, 0, sortie, '');
        });
        expect(await s.listerPorts(), ['COM1', 'COM4', 'COM12']);
        final vide = SondeBoitierPoste(lanceur: (exe, args) async => ProcessResult(0, 1, '', 'introuvable'));
        expect(await vide.listerPorts(), isEmpty, reason: 'aucune table : aucun port, pas une panne');
      }
    });
  });

  casM14('« Liaison USB du boîtier » : la voie se règle, « Tester le boîtier » rend un état nommé et le garde au journal', (t) async {
    final m = magasin();
    sondePourTests = FauxPorts(['COM3', 'COM4']);
    await ouvrirM14(t, m, 'mecef-config', horloge: aujourdhui);
    final carte = find.byKey(const Key('mecef:boitier-usb'));
    expect(carte, findsOneWidget);
    expect(find.descendant(of: carte, matching: find.text('Non réglée')), findsWidgets);
    expect(find.descendant(of: carte, matching: find.text('À valider : aucune spécification officielle du boîtier n’est publique')), findsOneWidget);
    // Détecter les ports, en choisir un, enregistrer.
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Détecter les ports'));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Ports détectés : COM3, COM4'), findsOneWidget);
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Choisir COM4'));
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Enregistrer la liaison'));
    final r = reglagesBoitierDuPoste(m, aujourdhui);
    expect([r.voie, r.portSerie], [boitierVoiePortSerie, 'COM4']);
    // Tester le boîtier : port présent, boîtier non interrogé ; l'essai est au journal.
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Tester le boîtier'));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('mecef:boitier-usb:resultat')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('mecef:boitier-usb:resultat')), matching: find.textContaining('Port présent, boîtier non interrogé ($boitierCodeProtocole)')), findsOneWidget);
    expect(essaisBoitier(m).single['reference'], boitierCodeProtocole);
    expect(find.byKey(const Key('mecef:boitier-usb:dernier-essai')), findsOneWidget);
    // Débranché : le port disparaît.
    (sondePourTests! as FauxPorts).ports = ['COM3'];
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Tester le boîtier'));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.descendant(of: find.byKey(const Key('mecef:boitier-usb:resultat')), matching: find.textContaining('Port introuvable ($boitierCodeIntrouvable)')), findsOneWidget);
    expect(essaisBoitier(m).length, 2);
  });

  casM14('sans le droit « configuration MECeF », ni réglage ni test (commandes absentes)', (t) async {
    await ouvrirM14(t, magasin(), 'mecef-config', role: 'direction', horloge: aujourdhui);
    expect(find.byKey(const Key('mecef:boitier-usb')), findsOneWidget);
    expect(find.widgetWithText(BoutonSigh, 'Enregistrer la liaison'), findsNothing);
    expect(find.widgetWithText(BoutonSigh, 'Tester le boîtier'), findsNothing);
    expect(find.byKey(const Key('kit:champ:voie')), findsNothing);
  });

  casM14('POSTE DE CAISSE (26/11/2026) : le caissier n’a pas la configuration fiscale mais l’écran « Boîtier de ce poste » : il teste le boîtier, il ne règle rien', (t) async {
    final m = magasin();
    sondePourTests = FauxPorts(['COM3']);
    await ouvrirM14(t, m, 'mecef-boitier', role: 'caissier', horloge: aujourdhui);
    expect(find.text('Boîtier de ce poste'), findsWidgets);
    expect(find.byKey(const Key('mecef:boitier-usb')), findsOneWidget);
    expect(find.widgetWithText(BoutonSigh, 'Tester le boîtier'), findsOneWidget, reason: 'le test se fait au poste de caisse où le boîtier est branché');
    expect(find.widgetWithText(BoutonSigh, 'Enregistrer la liaison'), findsNothing, reason: 'rien ne se règle ici : la liaison se règle sur la mère');
    expect(find.textContaining('Modifier les paramètres fiscaux'), findsNothing, reason: 'la configuration fiscale n’est pas sur cet écran');
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Tester le boîtier'));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('mecef:boitier-usb:resultat')), findsOneWidget);
    // Le caissier n'ouvre toujours pas la configuration fiscale.
    final nav = donneesNav.aChaud(m);
    expect(nav.matrice.peutVoir('caissier', 'mecef-config'), isFalse);
    expect(nav.matrice.peutVoir('caissier', 'mecef-boitier'), isTrue);
  });
}
