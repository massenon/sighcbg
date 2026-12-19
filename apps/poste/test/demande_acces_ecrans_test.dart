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
import 'package:sigh_poste/modules/auth/acc_session.dart';
import 'package:sigh_poste/modules/mere/mrd_demandes_acces.dart';
import 'package:sigh_sync/sigh_sync.dart';

import 'aide_polices.dart';
import 'installation_ecrans_test.dart' as ins show poste, saisir, toucher, calculer;
import 'mra_ecrans_test.dart' as mra show SourceFauxMra, monter, fin, toucher;

/// LA DEMANDE D'ACCÈS D'UN POSTE FILEUL (Direction, 24/11/2026), CÔTÉ ÉCRANS : l'onglet « Demander l'accès » de « Rejoindre une clinique », l'écran « En attente de rattachement »
/// (envoyée, en attente, refusée avec motif, approuvée et rattachée sans code), et l'écran « Demandes d'accès » de la mère (liste, approuver avec rôle modifié et confirmation
/// renforcée, refuser avec motif, bloquer ; commandes absentes sans le geste `gerer_appairage`).
///
/// Captures sur demande : `SIGH_CAPTURES=../../docs/modifications/captures-direction-2026-11-24 flutter test test/demande_acces_ecrans_test.dart`.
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

/// Un client de demande d'accès SANS réseau : il joue la clinique (le canal réel est éprouvé de bout en bout dans `packages/sync_dart/test/demande_acces_e2e_test.dart`).
class ClientFaux extends ClientDemandeAcces {
  final List<String> ops = [];
  final List<Map<String, Object?>> deposees = [];
  String prochainEtat = daEtatEnAttente;
  String motif = '';
  bool injoignable = false;

  @override
  Future<void> operer(DemandeAccesLocale d, String op, {DateTime? maintenant}) async {
    ops.add(op);
    if (injoignable) {
      d.derniereErreur = daCliniqueInjoignable;
      throw RefusDemandeAcces(daRefus(daCliniqueInjoignable));
    }
    if (op == 'deposer') deposees.add(d.versJson());
    if (op == 'relancer') d.relanceLe = (maintenant ?? _auj).millisecondsSinceEpoch;
    d.kid ??= '0123456789abcdef';
    d.envoyeeLe ??= (maintenant ?? _auj).millisecondsSinceEpoch;
    d.expireLe = (maintenant ?? _auj).add(const Duration(hours: 72)).millisecondsSinceEpoch;
    d.etat = op == 'annuler' ? daEtatAnnulee : prochainEtat;
    d.motif = motif;
    if (d.etat == daEtatApprouvee) {
      d.code = 'APPR2345';
      d.utilisateur = 'USR009';
      d.roleAccorde = 'caissier';
      d.decideLe = (maintenant ?? _auj).millisecondsSinceEpoch;
      // Par le relais, la clé d'appairage arrive avec le code (chiffrée pour ce poste).
      if (d.parRelais) d.cleAppairage = 'Q0xFLUQtQVBQQUlSQUdFLURFLUVTU0FJLTMyLU9DVEVUUw==';
    }
    if (d.etat != daEtatNonEnvoyee) d.empreinte = null;
  }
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

Future<void> _finPoste(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 12));
  ToastsSigh.viderPourTests();
}

Future<void> _choisirRole(WidgetTester t, String libelle) async {
  await ins.toucher(t, find.byKey(const Key('dac:role')));
  await t.pump(const Duration(milliseconds: 300));
  // Le panneau du kit propose une recherche dès neuf entrées : on y tape le début du libellé.
  await t.enterText(find.byType(TextField).last, libelle.substring(0, 6));
  await t.pump(const Duration(milliseconds: 300));
  await t.tap(find.text(libelle).last);
  await t.pump(const Duration(milliseconds: 300));
}

void main() {
  setUpAll(() async {
    await chargerPolices();
    ServiceIdentifiants.parametres = AccParametresHachage.tests;
  });
  tearDown(ToastsSigh.viderPourTests);

  final gestes = DroitsGestes(fiches: const [], estArchive: _donnees.matrice.estArchive);
  final roles = ServiceDemandeAcces.rolesProposes(_donnees.matrice, gestes: gestes);
  // À la mère, les rôles ACCORDABLES sont tous les rôles actifs (un rôle qui gère le système s'accorde, il ne se demande pas).
  final tousRoles = daRolesProposes(_donnees.matrice.rolesBruts, archives: {for (final r in _donnees.matrice.rolesBruts) if (_donnees.matrice.estArchive('${r['id']}')) '${r['id']}'});
  final caissier = roles.firstWhere((r) => r.id == 'caissier');

  test('les rôles proposés sont les rôles ACTIFS de la matrice qui ne gèrent pas le système, avec leur libellé (jamais une liste écrite)', () {
    expect(roles.map((r) => r.id),
        containsAll(_donnees.matrice.rolesBruts.where((r) => r['archive'] != true && !daRoleReserveSysteme('${r['id']}', gestes)).map((r) => '${r['id']}')));
    for (final r in _donnees.matrice.rolesBruts.where((r) => r['archive'] == true)) {
      expect(roles.map((x) => x.id), isNot(contains(r['id'])), reason: 'un rôle archivé n’est pas proposé : ${r['id']}');
    }
    expect(ServiceDemandeAcces.controlerAdresse('relais.exemple.bj'), isNull, reason: 'l’adresse du relais se saisit comme à l’activation');
    expect(ServiceDemandeAcces.controlerAdresse('http://192.168.1.10:9000'), isNull);
    expect(ServiceDemandeAcces.controlerAdresse('pas une adresse'), isNotNull);
  });

  testWidgets('FILEUL : « Demander l’accès » (onglet), mot de passe faible nommé, demande déposée (empreinte seule), écran « En attente de rattachement », refus avec motif', (t) async {
    final m = ins.poste();
    await t.runAsync(() => ServiceInstallation.de(m).attacher(StockageMemoire(), const ParametresPoste(uuidPoste: 'u')));
    // L'adresse de la clinique vient de la configuration posée à l'installation (image 161 : plus de champ d'adresse).
    ConfigCliniquePoste.valeur.value = const ConfigClinique(mere: 'http://192.168.1.10:9000');
    addTearDown(() => ConfigCliniquePoste.valeur.value = const ConfigClinique());
    final stock = StockageDemandeMemoire();
    final client = ClientFaux();
    ServiceDemandeAcces.de(m)
      ..stockage = stock
      ..client = client
      ..uuidPoste = (() => '0194f1a2-aaaa-7bbb-8ccc-0123456789ab')
      ..nomPoste = 'CAISSE-2';
    await _monterPoste(t, m);
    await ins.toucher(t, find.byKey(const Key('ins:rejoindre')));
    expect(find.text('J’ai un code d’appairage'), findsOneWidget);
    expect(find.text('Demander l’accès'), findsOneWidget);
    expect(find.byKey(const Key('rej:code')), findsOneWidget, reason: 'le code reste le premier onglet');
    await ins.toucher(t, find.text('Demander l’accès'));
    expect(find.byKey(const Key('dac:nom')), findsOneWidget);

    await ins.saisir(t, 'dac:nom', 'ESSAI Caisse');
    await _choisirRole(t, caissier.libelle);
    await ins.saisir(t, 'dac:identifiant', 'awa.caisse');
    await ins.saisir(t, 'dac:motdepasse', 'faible');
    await ins.saisir(t, 'dac:confirmation', 'faible');
    await _capture(t, 'cap-dac', '157-demande-acces-formulaire');
    await ins.toucher(t, find.byKey(const Key('dac:envoyer')));
    await ins.calculer(t);
    expect(find.textContaining('caractères minimum'), findsOneWidget, reason: 'MOT_DE_PASSE_FAIBLE : les règles manquantes sont nommées');
    expect(client.ops, isEmpty, reason: 'rien ne part');

    await ins.saisir(t, 'dac:motdepasse', _mdp);
    await ins.saisir(t, 'dac:confirmation', _mdp);
    await ins.toucher(t, find.byKey(const Key('dac:envoyer')));
    await ins.calculer(t);
    expect(client.ops, ['deposer']);
    final deposee = jsonEncode(client.deposees.single);
    expect(deposee, isNot(contains(_mdp)), reason: 'le mot de passe ne voyage jamais en clair');
    expect((client.deposees.single['empreinte'] as Map)['algorithme'], 'argon2id');
    expect(client.deposees.single['role'], 'caissier');
    expect(jsonEncode(await t.runAsync(() async => (await stock.lire()) ?? const <String, Object?>{})), isNot(contains(_mdp)), reason: 'le poste ne garde pas le mot de passe');

    expect(find.text('En attente de rattachement'), findsOneWidget);
    expect(t.widget<Text>(find.byKey(const Key('dac:statut'))).data, 'En attente');
    expect(find.textContaining('24/11/2026'), findsWidgets, reason: 'la date d’envoi est dite');
    expect(find.byKey(const Key('dac:renvoyer')), findsOneWidget);
    expect(find.byKey(const Key('dac:annuler')), findsOneWidget);
    expect(m.collection('patients').toutes, isEmpty, reason: 'aucune donnée de la clinique avant l’approbation');
    await _capture(t, 'cap-dac', '157-demande-acces-en-attente');

    client
      ..prochainEtat = daEtatRefusee
      ..motif = 'Inconnu du service';
    await ins.toucher(t, find.byKey(const Key('dac:renvoyer')));
    await ins.calculer(t);
    expect(t.widget<Text>(find.byKey(const Key('dac:statut'))).data, 'Refusée');
    expect(find.textContaining('Inconnu du service'), findsOneWidget);
    expect(find.byKey(const Key('dac:renvoyer')), findsNothing, reason: 'une demande refusée ne se renvoie pas : on en dépose une nouvelle');
    await _capture(t, 'cap-dac', '157-demande-acces-refusee');
    await _finPoste(t);
  });

  testWidgets('FILEUL : clinique injoignable → « Pas encore envoyée » ; approuvée → rattaché SANS saisie de code (rôle accordé dit)', (t) async {
    final m = ins.poste();
    final service = ServiceInstallation.de(m);
    await t.runAsync(() => service.attacher(StockageMemoire(), const ParametresPoste(uuidPoste: 'u')));
    String? codeRecu;
    service.rattacherMoteur = ({required adresse, required code}) async {
      codeRecu = code;
      return null;
    };
    final client = ClientFaux()..injoignable = true;
    ServiceDemandeAcces.de(m)
      ..stockage = StockageDemandeMemoire()
      ..client = client
      ..uuidPoste = (() => '0194f1a2-bbbb-7bbb-8ccc-0123456789ab');
    await t.runAsync(() => ServiceDemandeAcces.de(m).deposer(
        adresse: 'http://192.168.1.10:9000', nom: 'ESSAI Caisse', identifiant: 'awa.caisse', role: 'reception', motDePasse: _mdp, confirmation: _mdp, roles: roles, maintenant: _auj));
    await _monterPoste(t, m);
    expect(find.text('En attente de rattachement'), findsOneWidget);
    expect(t.widget<Text>(find.byKey(const Key('dac:statut'))).data, 'Pas encore envoyée');
    expect(find.textContaining('pas encore (clinique injoignable)'), findsOneWidget);

    client
      ..injoignable = false
      ..prochainEtat = daEtatApprouvee;
    await ins.toucher(t, find.byKey(const Key('dac:renvoyer')));
    await ins.calculer(t);
    expect(codeRecu, 'APPR2345', reason: 'le code interne sert au rattachement, sans saisie');
    expect(service.rattache, isTrue);
    expect(ServiceDemandeAcces.de(m).demande!.etat, daEtatRattache);
    expect(ServiceDemandeAcces.de(m).demande!.code, isNull, reason: 'le code ne reste pas sur le poste');
    expect(ServiceIdentifiants.de(m).codeAppairageEnAttente('USR009'), isFalse, reason: 'le mot de passe choisi vaut : aucun code de première connexion');
    await _finPoste(t);
  });

  testWidgets('FILEUL PAR LE RELAIS : chemin choisi à l’écran, demande déposée au relais ; approuvée → rattaché PAR LE RELAIS SEUL avec la clé reçue (attente de la mère dite sans erreur)', (t) async {
    final m = ins.poste();
    final service = ServiceInstallation.de(m);
    await t.runAsync(() => service.attacher(StockageMemoire(), const ParametresPoste(uuidPoste: 'u')));
    var localAppele = false;
    service.rattacherMoteur = ({required adresse, required code}) async {
      localAppele = true;
      return null;
    };
    final appels = <(String, String, String)>[];
    var valide = false;
    service.rattacherParRelaisMoteur = ({required adresse, required code, required cle}) async {
      appels.add((adresse, code, cle));
      return valide;
    };
    final client = ClientFaux();
    ServiceDemandeAcces.de(m)
      ..stockage = StockageDemandeMemoire()
      ..client = client
      ..uuidPoste = (() => '0194f1a2-cccc-7bbb-8ccc-0123456789ab');
    ConfigCliniquePoste.valeur.value = const ConfigClinique(relais: 'https://relais.exemple.bj');
    addTearDown(() => ConfigCliniquePoste.valeur.value = const ConfigClinique());
    await _monterPoste(t, m);
    await ins.toucher(t, find.byKey(const Key('ins:rejoindre')));
    await ins.toucher(t, find.text('Demander l’accès'));
    expect(find.byKey(const Key('dac:adresse')), findsNothing, reason: 'l’adresse vient de la configuration posée à l’installation');
    await ins.saisir(t, 'dac:nom', 'ESSAI Domicile');
    await _choisirRole(t, caissier.libelle);
    await ins.saisir(t, 'dac:identifiant', 'awa.domicile');
    await ins.saisir(t, 'dac:motdepasse', _mdp);
    await ins.saisir(t, 'dac:confirmation', _mdp);
    await ins.toucher(t, find.byKey(const Key('dac:envoyer')));
    await ins.calculer(t);
    expect(client.deposees.single['par_relais'], isTrue, reason: 'le chemin choisi part avec la demande');
    expect(t.widget<Text>(find.byKey(const Key('dac:chemin'))).data, 'Par le relais (Internet)');
    expect(t.widget<Text>(find.byKey(const Key('dac:relevee'))).data, contains('pas encore'));

    client.prochainEtat = daEtatApprouvee;
    await ins.toucher(t, find.byKey(const Key('dac:renvoyer')));
    await ins.calculer(t);
    expect(appels.single.$1, 'https://relais.exemple.bj', reason: 'le rattachement passe par le relais, à l’adresse saisie');
    expect(appels.single.$3, isNotEmpty, reason: 'avec la clé d’appairage reçue chiffrée');
    expect(localAppele, isFalse, reason: 'jamais le réseau local');
    expect(ServiceDemandeAcces.de(m).demande!.etat, daEtatApprouvee, reason: 'la mère n’a pas encore validé : on attend, sans refus');
    expect(find.textContaining('rattachement repart'), findsNothing, reason: 'l’attente de la mère n’est pas un refus');
    valide = true;
    await ins.toucher(t, find.byKey(const Key('dac:renvoyer')));
    await ins.calculer(t);
    expect(service.rattache, isTrue);
    expect(ServiceDemandeAcces.de(m).demande!.etat, daEtatRattache);
    expect(ServiceDemandeAcces.de(m).demande!.cleAppairage, isNull, reason: 'la clé ne reste pas sur le poste');
    await _finPoste(t);
  });

  group('MÈRE : « Demandes d’accès »', () {
    Map<String, Object?> etat() => {
          'empreinte': '0123-4567-89AB-CDEF',
          'validite_s': 72 * 3600,
          'roles': [for (final r in tousRoles) {'id': r.id, 'libelle': r.libelle}],
          'demandes': [
            {'id': 'd-1', 'poste': 'u-1', 'poste_nom': 'CAISSE-2', 'nom': 'ESSAI Caisse', 'identifiant': 'awa.caisse', 'role': 'caissier', 'etat': daEtatEnAttente, 'cree_le': _auj.millisecondsSinceEpoch, 'origine': 'relais'},
            {'id': 'd-2', 'poste': 'u-2', 'poste_nom': 'DIR-ADJ', 'nom': 'DIR Adjoint', 'identifiant': 'dir.adjoint', 'role': 'direction', 'etat': daEtatEnAttente, 'cree_le': _auj.millisecondsSinceEpoch},
            {'id': 'd-3', 'poste': 'u-3', 'nom': 'Ancien Refus', 'identifiant': 'ancien.x', 'role': 'reception', 'etat': daEtatRefusee, 'motif': 'Inconnu', 'decide_par': 'Admin', 'cree_le': _auj.millisecondsSinceEpoch},
          ],
        };

    mra.SourceFauxMra source() {
      final s = _SourceDemandes(etat());
      return s;
    }

    testWidgets('liste, approuver avec rôle MODIFIÉ, rôle élevé : confirmation renforcée, refuser avec motif, bloquer ; empreinte affichée', (t) async {
      final s = source() as _SourceDemandes;
      await mra.monter(t, EcranDemandesAcces(source: s), donnees: _donnees, taille: const Size(1900, 1200));
      expect(find.text('ESSAI Caisse'), findsOneWidget);
      expect(find.text('Relais (Internet)'), findsOneWidget, reason: 'la provenance de la demande déposée au relais');
      expect(find.text('Réseau local'), findsNWidgets(2));
      expect(find.text('0123-4567-89AB-CDEF'), findsOneWidget, reason: 'l’empreinte de la clinique, à saisir sur le poste');
      expect(find.byKey(const Key('dac-approuver-d-1')), findsOneWidget);
      expect(find.byKey(const Key('dac-approuver-d-3')), findsNothing, reason: 'une demande tranchée n’a plus de commande de décision');
      expect(find.byKey(const Key('dac-detail-d-3')), findsOneWidget, reason: 'mais elle garde son « Détail » (26/11/2026)');
      expect(find.textContaining('empreinte du mot'), findsNothing);
      await _capture(t, 'cap-mra', '157-mere-demandes-acces');

      await mra.toucher(t, find.byKey(const Key('dac-approuver-d-1')));
      await _capture(t, 'cap-mra', '157-mere-approuver-demande');
      await mra.toucher(t, find.byKey(const Key('dac-approuver-ok')));
      await t.pump(const Duration(milliseconds: 500));
      final ap = s.gestesAppairage.last;
      expect(ap.$1, '/admin/acces/approuver');
      expect(ap.$2['role'], 'caissier', reason: 'le rôle souhaité est présélectionné');
      expect(ap.$2['role_approbateur'], 'admin');

      // Rôle élevé : sans la confirmation (identifiant ressaisi), la modale refuse.
      await mra.toucher(t, find.byKey(const Key('dac-approuver-d-2')));
      final n = s.gestesAppairage.length;
      await mra.toucher(t, find.byKey(const Key('dac-approuver-ok')));
      expect(s.gestesAppairage.length, n, reason: 'confirmation renforcée exigée');
      expect(find.textContaining('Confirmation renforcée'), findsWidgets);
      await t.enterText(find.descendant(of: find.byKey(const Key('kit:champ:confirmation')), matching: find.byType(TextField)), 'dir.adjoint');
      await t.pump();
      await mra.toucher(t, find.byKey(const Key('dac-approuver-ok')));
      await t.pump(const Duration(milliseconds: 500));
      expect(s.gestesAppairage.last.$2['confirmation'], 'dir.adjoint');

      await mra.toucher(t, find.byKey(const Key('dac-refuser-d-1')));
      await t.enterText(find.descendant(of: find.byKey(const Key('kit:champ:motif')), matching: find.byType(TextField)), 'Inconnu du service');
      await t.pump();
      await mra.toucher(t, find.byKey(const Key('mra-motif-ok')));
      await t.pump(const Duration(milliseconds: 500));
      expect(s.gestesAppairage.last.$1, '/admin/acces/refuser');
      expect(s.gestesAppairage.last.$2['motif'], 'Inconnu du service');

      await mra.toucher(t, find.byKey(const Key('dac-bloquer-d-2')));
      await t.enterText(find.descendant(of: find.byKey(const Key('kit:champ:motif')), matching: find.byType(TextField)), 'Envoi en masse');
      await t.pump();
      await mra.toucher(t, find.byKey(const Key('mra-motif-ok')));
      await t.pump(const Duration(milliseconds: 500));
      expect(s.gestesAppairage.last.$1, '/admin/acces/bloquer');
      await mra.fin(t);
    });

    testWidgets('sans le geste « gérer l’appairage » : commandes ABSENTES ; sans le geste des accès élevés : rôles élevés absents de la liste', (t) async {
      final s = source() as _SourceDemandes;
      final m = Magasin(const {}, 'POSTE')..collection('rbac').inserer({'id': 'admin', 'role': 'admin', 'droitsGestes': {gesteGererAppairage: false}});
      await mra.monter(t, EcranDemandesAcces(source: s), donnees: _donnees, magasin: m);
      expect(find.text('ESSAI Caisse'), findsOneWidget, reason: 'la liste se lit');
      expect(find.byKey(const Key('dac-approuver-d-1')), findsNothing);
      expect(find.byKey(const Key('dac-refuser-d-1')), findsNothing);
      expect(find.byKey(const Key('dac-bloquer-d-1')), findsNothing);
      await mra.fin(t);

      // Témoin : avec le geste des accès élevés (origine de l'administrateur), la liste des rôles accordables montre les rôles élevés.
      Future<int> elevesProposes(Magasin mg) async {
        await mra.monter(t, EcranDemandesAcces(source: s), donnees: _donnees, magasin: mg);
        await mra.toucher(t, find.byKey(const Key('dac-approuver-d-1')));
        await mra.toucher(t, find.descendant(of: find.byKey(const Key('kit:champ:role')), matching: find.text(caissier.libelle)).first);
        await t.pump(const Duration(milliseconds: 400));
        final n = find.textContaining('(privilèges élevés)').evaluate().length;
        await mra.fin(t);
        return n;
      }

      expect(await elevesProposes(Magasin(const {}, 'POSTE')), greaterThan(0));
      final m2 = Magasin(const {}, 'POSTE')..collection('rbac').inserer({'id': 'admin', 'role': 'admin', 'droitsGestes': {gesteApprouverAccesEleve: false}});
      expect(await elevesProposes(m2), 0, reason: 'un rôle élevé n’est pas proposé sans le geste');
    });

    test('la commande « Demandes d’accès » n’existe que pour les détenteurs de « gérer l’appairage »', () {
      final avec = DonneesNavigation.adapterMatrice(_donnees.matrice, gestes: DroitsGestes(fiches: const []));
      final sans = DonneesNavigation.adapterMatrice(_donnees.matrice, gestes: DroitsGestes(fiches: const [
        {'id': 'admin', 'role': 'admin', 'droitsGestes': {gesteGererAppairage: false}}
      ]));
      expect(avec.peutVoir('admin', DonneesNavigation.ecranDemandesAcces), isTrue);
      expect(sans.peutVoir('admin', DonneesNavigation.ecranDemandesAcces), isFalse);
      expect(avec.peutVoir('reception', DonneesNavigation.ecranDemandesAcces), isFalse);
    });
  });
}

class _SourceDemandes extends mra.SourceFauxMra {
  _SourceDemandes(this.donnees);
  final Map<String, Object?> donnees;
  @override
  Future<Map<String, Object?>> appairage(String methode, String chemin, [Map<String, Object?>? corps]) async {
    if (methode == 'GET' && chemin == '/admin/acces/demandes') return donnees;
    return super.appairage(methode, chemin, corps);
  }
}
