import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_clinique.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/demande_acces_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/core/identifiants.dart';
import 'package:sigh_poste/core/parametres_poste.dart';
import 'package:sigh_poste/core/service_installation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/mere/suivi_demandes_acces.dart';
import 'package:sigh_poste/modules/auth/acc_session.dart';
import 'package:sigh_sync/sigh_sync.dart';

import 'aide_polices.dart';
import 'demande_acces_ecrans_test.dart' show ClientFaux;
import 'installation_ecrans_test.dart' as ins show poste, saisir, toucher, calculer;

/// LA DEMANDE D'ACCÈS SIMPLIFIÉE ET SA RELANCE (demandes de la Direction du 24/11/2026, images 159 à 161) :
///  * le formulaire n'a plus les champs « Adresse de la clinique » et « Empreinte de la clinique » : ils viennent de la configuration posée à l'installation ;
///  * sans configuration, un message clair et un chemin manuel replié ;
///  * la liste des rôles ne propose aucun rôle qui gère le système (dérivé des gestes) ;
///  * le poste demandeur relance l'administrateur (au plus une fois par délai réglé, `RELANCE_TROP_RAPPROCHEE`) ;
///  * à la mère, le bouton de la barre (pastille du nombre) et l'alerte de rappel (« Voir les demandes », « Plus tard »).
/// Captures sur demande : `SIGH_CAPTURES=../../docs/modifications/captures-direction-2026-11-24 flutter test test/demande_acces_relance_test.dart`.
final String? _sortie = Platform.environment['SIGH_CAPTURES'];
final _donnees = DonneesNavigation.depuisDossier();
final _auj = DateTime(2026, 11, 24, 9);
const _mdp = 'Clinique#Parakou26';

Future<void> _capture(WidgetTester t, String cle, String nom) async {
  final dossier = _sortie;
  if (dossier == null || dossier.isEmpty) return;
  await t.pump(const Duration(milliseconds: 400));
  await t.runAsync(() async {
    final RenderRepaintBoundary b = t.renderObject(find.byKey(Key(cle)));
    final ui.Image img = await b.toImage(pixelRatio: 1);
    final d = await img.toByteData(format: ui.ImageByteFormat.png);
    Directory(dossier).createSync(recursive: true);
    File('$dossier/$nom.png').writeAsBytesSync(d!.buffer.asUint8List());
  });
}

Future<void> _monterPoste(WidgetTester t, Magasin m) async {
  t.view.physicalSize = const Size(1600, 1300);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(RepaintBoundary(
      key: const Key('cap-dac'),
      child: SighPoste(
          key: UniqueKey(),
          donnees: _donnees,
          config: ConfigPoste(mode: ModePoste.fileul, role: 'reception'),
          magasin: m,
          session: SessionPoste(exigeConnexion: true, horloge: () => _auj),
          horloge: () => _auj)));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _fin(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 12));
  ToastsSigh.viderPourTests();
}

/// Un poste neuf, sur l'onglet « Demander l'accès ».
Future<(Magasin, ClientFaux)> _ouvrirDemande(WidgetTester t) async {
  final m = ins.poste();
  await t.runAsync(() => ServiceInstallation.de(m).attacher(StockageMemoire(), const ParametresPoste(uuidPoste: 'u')));
  final client = ClientFaux();
  ServiceDemandeAcces.de(m)
    ..stockage = StockageDemandeMemoire()
    ..client = client
    ..uuidPoste = (() => '0194f1a2-cccc-7bbb-8ccc-0123456789ab')
    ..nomPoste = 'CAISSE-3';
  await _monterPoste(t, m);
  await ins.toucher(t, find.byKey(const Key('ins:rejoindre')));
  await ins.toucher(t, find.text('Demander l’accès'));
  return (m, client);
}

void main() {
  setUpAll(() async {
    await chargerPolices();
    ServiceIdentifiants.parametres = AccParametresHachage.tests;
  });
  tearDown(() {
    ToastsSigh.viderPourTests();
    ConfigCliniquePoste.valeur.value = const ConfigClinique();
    ConfigCliniquePoste.dossierEcriture = null;
  });

  final gestes = DroitsGestes(fiches: const [], estArchive: _donnees.matrice.estArchive);
  final roles = ServiceDemandeAcces.rolesProposes(_donnees.matrice, gestes: gestes);

  test('rôles proposés à la demande : aucun rôle qui gère l’appairage ou administre le système (dérivé des gestes, jamais un nom écrit)', () {
    expect(roles, isNotEmpty);
    for (final r in _donnees.matrice.rolesBruts) {
      final id = '${r['id']}';
      if (daRoleReserveSysteme(id, gestes)) expect(roles.map((x) => x.id), isNot(contains(id)), reason: '$id gère le système');
    }
    final libelles = roles.map((r) => r.libelle).toList();
    for (final id in {...gesteReserve(gesteGererAppairage)!.rolesDefaut, ...gesteReserve(gesteSystemeAdministrer)!.rolesDefaut}) {
      final libelle = _donnees.matrice.libelle(id);
      if (libelle != null) expect(libelles, isNot(contains(libelle)));
    }
  });

  test('configuration de la clinique : lue du dossier des données puis de l’installation ; adresses invalides ignorées ; écrite au rattachement', () async {
    final d = Directory.systemTemp.createTempSync('sigh-config-clinique-');
    addTearDown(() => d.deleteSync(recursive: true));
    final inst = Directory('${d.path}/inst')..createSync();
    final donnees = Directory('${d.path}/donnees')..createSync();
    File('${inst.path}/${ConfigClinique.nomFichier}').writeAsStringSync(jsonEncode({'relais': 'relais.exemple.bj', 'mere': 'pas une adresse'}));
    ConfigCliniquePoste.charger(dossierDonnees: donnees.path, dossierExecutable: inst.path);
    expect(ConfigCliniquePoste.valeur.value.relais, 'https://relais.exemple.bj', reason: 'écrit par l’installateur, https ajouté comme à l’activation');
    expect(ConfigCliniquePoste.valeur.value.mere, isEmpty, reason: 'une adresse invalide est ignorée');
    expect(ConfigCliniquePoste.valeur.value.adresseDemande, 'https://relais.exemple.bj');
    await ConfigCliniquePoste.completer(ConfigClinique.depuisJson({'mere': 'http://192.168.1.10:9000', 'empreinte': '0123-4567-89AB-CDEF'}));
    final ecrit = jsonDecode(File('${donnees.path}/${ConfigClinique.nomFichier}').readAsStringSync()) as Map;
    expect(ecrit, {'relais': 'https://relais.exemple.bj', 'mere': 'http://192.168.1.10:9000', 'empreinte': '0123456789abcdef'});
    // Sans relais, la demande part à la mère en réseau local.
    expect(const ConfigClinique(mere: 'http://192.168.1.10:9000').adresseDemande, 'http://192.168.1.10:9000');
    expect(const ConfigClinique().vide, isTrue);
  });

  testWidgets('FORMULAIRE SANS ADRESSE NI EMPREINTE : la configuration de la clinique les donne ; l’empreinte connue part en silence ; aucun rôle système proposé', (t) async {
    ConfigCliniquePoste.valeur.value = const ConfigClinique(relais: 'https://relais.exemple.bj', empreinte: '0123456789abcdef');
    final (_, client) = await _ouvrirDemande(t);
    expect(find.byKey(const Key('dac:nom')), findsOneWidget);
    expect(find.byKey(const Key('dac:adresse')), findsNothing, reason: 'image 161 : le champ « Adresse de la clinique » est retiré');
    expect(find.byKey(const Key('dac:empreinte')), findsNothing, reason: 'image 161 : le champ « Empreinte de la clinique » est retiré');
    expect(find.textContaining('Empreinte de la clinique'), findsNothing);
    expect(find.textContaining('Adresse de la clinique'), findsNothing);
    expect(find.byKey(const Key('dac:sans-adresse')), findsNothing);
    // La liste des rôles : aucun rôle qui gère le système.
    await ins.toucher(t, find.byKey(const Key('dac:role')));
    await t.pump(const Duration(milliseconds: 300));
    final systeme = _donnees.matrice.libelle(gesteReserve(gesteSystemeAdministrer)!.rolesDefaut.first)!;
    expect(find.text(systeme), findsNothing, reason: '« $systeme » n’est jamais proposé à une demande d’accès');
    final caissier = roles.firstWhere((r) => r.id == 'caissier');
    await t.enterText(find.byType(TextField).last, caissier.libelle.substring(0, 6));
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.text(caissier.libelle).last);
    await t.pump(const Duration(milliseconds: 300));
    await ins.saisir(t, 'dac:nom', 'ESSAI Caisse');
    await ins.saisir(t, 'dac:identifiant', 'awa.caisse');
    await ins.saisir(t, 'dac:motdepasse', _mdp);
    await ins.saisir(t, 'dac:confirmation', _mdp);
    await _capture(t, 'cap-dac', '161-demande-acces-formulaire-simplifie');
    await ins.toucher(t, find.byKey(const Key('dac:envoyer')));
    await ins.calculer(t);
    expect(client.ops, ['deposer']);
    expect(client.deposees.single['adresse'], 'https://relais.exemple.bj', reason: 'l’adresse vient de la configuration');
    expect(client.deposees.single['empreinte_attendue'], '0123456789abcdef', reason: 'l’empreinte connue est vérifiée en silence');
    expect(find.text('En attente de rattachement'), findsOneWidget);
    await _fin(t);
  });

  testWidgets('CONFIGURATION ABSENTE : message clair, aucun champ ; « Saisir l’adresse manuellement » (replié) ouvre le seul champ d’adresse', (t) async {
    final (m, client) = await _ouvrirDemande(t);
    expect(find.byKey(const Key('dac:sans-adresse')), findsOneWidget);
    expect(find.textContaining('Ce poste n’a pas encore l’adresse de la clinique'), findsOneWidget);
    expect(find.byKey(const Key('dac:nom')), findsNothing, reason: 'aucun champ tant que l’adresse manque');
    expect(find.byKey(const Key('dac:adresse')), findsNothing, reason: 'le chemin manuel est replié');
    await _capture(t, 'cap-dac', '161-demande-acces-sans-configuration');
    await ins.toucher(t, find.byKey(const Key('dac:manuel')));
    expect(find.byKey(const Key('dac:adresse')), findsOneWidget);
    expect(find.byKey(const Key('dac:nom')), findsOneWidget);
    expect(find.byKey(const Key('dac:empreinte')), findsNothing);
    // Sans adresse, refus nommé ; rien ne part.
    final r = await t.runAsync(() => ServiceDemandeAcces.de(m).deposer(
        adresse: '', nom: 'X Y', identifiant: 'x.y', role: 'caissier', motDePasse: _mdp, confirmation: _mdp, roles: roles, maintenant: _auj));
    expect(r?.code, daAdresseCliniqueAbsente);
    expect(client.ops, isEmpty);
    await _fin(t);
  });

  testWidgets('RELANCE : « Relancer l’administrateur » part, puis RELANCE_TROP_RAPPROCHEE avant le délai réglé ; état en attente, puis refusée avec motif', (t) async {
    final m = ins.poste();
    await t.runAsync(() => ServiceInstallation.de(m).attacher(StockageMemoire(), const ParametresPoste(uuidPoste: 'u')));
    final client = ClientFaux();
    final service = ServiceDemandeAcces.de(m)
      ..stockage = StockageDemandeMemoire()
      ..client = client
      ..uuidPoste = (() => '0194f1a2-dddd-7bbb-8ccc-0123456789ab');
    // La demande a été déposée il y a une heure (délai proposé entre deux relances : 30 minutes).
    final avant = _auj.subtract(const Duration(hours: 1));
    await t.runAsync(() => service.deposer(
        adresse: 'https://relais.exemple.bj', nom: 'ESSAI Caisse', identifiant: 'awa.caisse', role: 'caissier', motDePasse: _mdp, confirmation: _mdp, roles: roles, maintenant: avant));
    expect(service.demande!.envoyeeLe, avant.millisecondsSinceEpoch);
    await _monterPoste(t, m);
    expect(find.text('En attente de rattachement'), findsOneWidget);
    expect(find.byKey(const Key('dac:relancer')), findsOneWidget);
    await ins.toucher(t, find.byKey(const Key('dac:relancer')));
    await ins.calculer(t);
    expect(client.ops.last, 'relancer');
    expect(find.byKey(const Key('dac:relance-ok')), findsOneWidget);
    expect(find.byKey(const Key('dac:derniere-relance')), findsOneWidget);
    await _capture(t, 'cap-dac', '161-demande-acces-relance');
    final n = client.ops.length;
    await ins.toucher(t, find.byKey(const Key('dac:relancer')));
    await ins.calculer(t);
    expect(client.ops.length, n, reason: 'une relance trop rapprochée ne part pas');
    expect(find.textContaining('L’administrateur vient d’être relancé'), findsOneWidget);
    expect(find.textContaining('dans 30 min'), findsOneWidget);
    // La décision arrive : refusée avec motif ; plus de relance possible.
    client
      ..prochainEtat = daEtatRefusee
      ..motif = 'Doublon';
    await ins.toucher(t, find.byKey(const Key('dac:renvoyer')));
    await ins.calculer(t);
    expect(t.widget<Text>(find.byKey(const Key('dac:statut'))).data, 'Refusée');
    expect(find.textContaining('Doublon'), findsOneWidget);
    expect(find.byKey(const Key('dac:relancer')), findsNothing);
    await _fin(t);
  });

  group('MÈRE : bouton de la barre et alerte de rappel', () {
    Future<Magasin> monterMere(WidgetTester t, {required int enAttente, Magasin? magasin, DateTime Function()? horloge}) async {
      final m = magasin ?? Magasin(const {}, 'POSTE');
      SuiviDemandesAcces.de(m).reinitialiser(nombre: enAttente);
      t.view.physicalSize = const Size(1500, 1000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      await t.pumpWidget(RepaintBoundary(
          key: const Key('cap-mere'),
          child: SighPoste(
              key: UniqueKey(), donnees: _donnees, config: ConfigPoste(mode: ModePoste.mere, role: 'admin'), magasin: m, horloge: horloge ?? () => _auj)));
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      return m;
    }

    testWidgets('N demandes en attente : la pastille dit le nombre, l’alerte s’ouvre ; « Voir les demandes » ouvre l’écran', (t) async {
      final m = await monterMere(t, enAttente: 3);
      expect(find.byKey(const Key('barre-demandes-acces')), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('demandes-acces-badge')), matching: find.text('3')), findsOneWidget);
      expect(find.text('3 demandes d’accès attendent votre décision'), findsWidgets);
      expect(find.byKey(const Key('rappel-acces-voir')), findsOneWidget);
      expect(find.byKey(const Key('rappel-acces-plus-tard')), findsOneWidget);
      await _capture(t, 'cap-mere', '161-mere-rappel-demandes-acces');
      await t.tap(find.byKey(const Key('rappel-acces-voir')));
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.byKey(const Key('rappel-acces-voir')), findsNothing);
      expect(find.text('Demandes d’accès'), findsWidgets, reason: 'l’écran « Demandes d’accès » est ouvert');
      // Le rappel ne revient pas avant l'intervalle réglé.
      SuiviDemandesAcces.de(m).enAttente.value = 4;
      SuiviDemandesAcces.de(m).notifyListeners();
      await t.pump(const Duration(milliseconds: 200));
      expect(find.byKey(const Key('rappel-acces-voir')), findsNothing);
      await _fin(t);
    });

    testWidgets('« Plus tard » repousse du report réglé ; le rappel revient ensuite ; sans bloquer', (t) async {
      var maintenant = _auj;
      final m = await monterMere(t, enAttente: 1, horloge: () => maintenant);
      expect(find.text('1 demande d’accès attend votre décision'), findsWidgets);
      await t.tap(find.byKey(const Key('rappel-acces-plus-tard')));
      await t.pump(const Duration(milliseconds: 300));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('rappel-acces-plus-tard')), findsNothing);
      final s = SuiviDemandesAcces.de(m);
      maintenant = _auj.add(const Duration(minutes: 90));
      expect(s.rappelDu(maintenant), isFalse, reason: 'report proposé : 120 minutes');
      maintenant = _auj.add(const Duration(minutes: 121));
      expect(s.rappelDu(maintenant), isTrue);
      await t.pump(const Duration(seconds: 16));
      await t.pump(const Duration(milliseconds: 300));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('rappel-acces-plus-tard')), findsOneWidget, reason: 'le rappel revient après le report');
      // Jamais bloquante : la barre reste là, la modale se referme d'un geste.
      expect(find.byKey(const Key('barre-demandes-acces')), findsOneWidget);
      await t.tap(find.byKey(const Key('rappel-acces-plus-tard')));
      await t.pump(const Duration(milliseconds: 300));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('rappel-acces-plus-tard')), findsNothing);
      await _fin(t);
    });

    testWidgets('aucune demande en attente : ni bouton ni alerte ; sans le geste « gérer l’appairage » : ni bouton ni alerte', (t) async {
      await monterMere(t, enAttente: 0);
      expect(find.byKey(const Key('barre-demandes-acces')), findsNothing);
      expect(find.byKey(const Key('rappel-acces-voir')), findsNothing);
      await _fin(t);
      final sans = Magasin(const {}, 'POSTE')..collection('rbac').inserer({'id': 'admin', 'role': 'admin', 'droitsGestes': {gesteGererAppairage: false}});
      await monterMere(t, enAttente: 5, magasin: sans);
      expect(find.byKey(const Key('barre-demandes-acces')), findsNothing, reason: 'commande absente sans le geste');
      expect(find.byKey(const Key('rappel-acces-voir')), findsNothing);
      await _fin(t);
    });
  });
}
