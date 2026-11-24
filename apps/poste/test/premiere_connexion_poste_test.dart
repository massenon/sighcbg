import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/core/identifiants.dart';
import 'package:sigh_poste/core/profil_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/modules/auth/acc_session.dart';
import 'package:sigh_poste/sync/configuration_sync.dart';
import 'package:sigh_poste/sync/transcription_mobile.dart' show PieceSync;

import 'aide_polices.dart';

/// L'UTILISATEUR ATTRIBUÉ SUR SON POSTE FILEUL (Direction, 24/11/2026) : la première session s'ouvre avec le CODE D'APPAIRAGE (gardé en empreinte seulement, valable une fois),
/// l'écran impose de DÉFINIR le mot de passe (politique de la clinique, `MOT_DE_PASSE_FAIBLE` nommé), sauvegardé au poste ; ensuite le mot de passe ouvre la session et se change
/// depuis « Mon compte » (ancien mot de passe demandé). Le poste attribué ne garde que le compte de son utilisateur.
///
/// Captures sur demande : `SIGH_CAPTURES=../../docs/modifications/captures-direction-2026-11-24 flutter test test/premiere_connexion_poste_test.dart`.
final String? _sortieCaptures = Platform.environment['SIGH_CAPTURES'];
final _donnees = DonneesNavigation.depuisDossier();
final _auj = DateTime(2026, 11, 24, 9);
const _code = 'ABCD2345';

Future<void> _capture(WidgetTester t, String nom) async {
  final dossier = _sortieCaptures;
  if (dossier == null || dossier.isEmpty) return;
  await t.pump(const Duration(milliseconds: 400));
  await t.runAsync(() async {
    final RenderRepaintBoundary b = t.renderObject(find.byKey(const Key('cap-poste')));
    final ui.Image img = await b.toImage(pixelRatio: 1);
    final d = await img.toByteData(format: ui.ImageByteFormat.png);
    Directory(dossier).createSync(recursive: true);
    File('$dossier/$nom.png').writeAsBytesSync(d!.buffer.asUint8List());
  });
}

Magasin _poste() => Magasin({
      'audit': const <Map<String, Object?>>[],
      'utilisateurs': [
        {'id': 'USR002', 'identifiant': 'awa.caisse', 'nomComplet': 'Awa Caisse', 'role': 'caissier', 'statut': 'actif'},
        {'id': 'USR003', 'identifiant': 'bio.labo', 'nomComplet': 'Bio Labo', 'role': 'laborantin', 'statut': 'actif'},
      ],
      'tentativesConnexion': const <Map<String, Object?>>[],
      'reglages': <Map<String, Object?>>[{'id': 'planDuSiteActif', 'statut': 'actif', 'valeur': true}],
    }, 'POSTE');

Future<ResultatConnexion> _essayer(Magasin m, String id, String secret) =>
    ServiceIdentifiants.de(m).verifier(identifiant: id, motDePasse: secret, rolesArchives: const {}, libelleRole: (r) => r, maintenant: _auj);

void main() {
  setUpAll(() async {
    await chargerPolices();
    ServiceIdentifiants.parametres = AccParametresHachage.tests;
  });
  tearDown(() {
    UtilisateurPosteCourant.valeur.value = null;
    ToastsSigh.viderPourTests();
  });

  test('le CODE D’APPAIRAGE ouvre la première connexion, une seule fois ; refus nommés ; jamais gardé en clair', () async {
    final m = _poste();
    final ident = ServiceIdentifiants.de(m);
    UtilisateurPosteCourant.valeur.value = 'USR002';
    await ident.poserCodeAppairage('USR002', _code, maintenant: _auj);
    expect(ident.codeAppairageEnAttente('USR002'), isTrue);
    expect(jsonEncode(m.exporterCollections()), isNot(contains(_code)), reason: 'seule l’empreinte du code est gardée');
    // Une autre saisie, alors qu'aucun mot de passe n'est défini : CODE_APPAIRAGE_INVALIDE, tentative écrite.
    final faux = await _essayer(m, 'awa.caisse', 'ZZZZ9999');
    expect(faux.accepte, isFalse);
    expect(faux.decision.message, contains('Code d’appairage invalide'));
    expect(m.collection('tentativesConnexion').toutes.first['motif'], uaCodeAppairageInvalide);
    // Le code (casse indifférente) : première connexion, changement OBLIGATOIRE.
    final bon = await _essayer(m, 'awa.caisse', _code.toLowerCase());
    expect(bon.accepte, isTrue);
    expect(bon.doitChanger, isTrue);
    expect(bon.premiereConnexion, isTrue);
    // Le mot de passe est défini et sauvegardé au poste, le code est consommé.
    await ident.definir('USR002', 'Parakou#Caisse2026', par: 'Awa Caisse', doitChanger: false, maintenant: _auj);
    ident.consommerCodeAppairage('USR002', maintenant: _auj);
    expect(ident.codeAppairageEnAttente('USR002'), isFalse);
    final rejeu = await _essayer(m, 'awa.caisse', _code);
    expect(rejeu.accepte, isFalse);
    expect(rejeu.decision.message, contains('déjà servi'));
    expect(m.collection('tentativesConnexion').toutes.first['motif'], uaCodeDejaUtilise);
    final ensuite = await _essayer(m, 'awa.caisse', 'Parakou#Caisse2026');
    expect(ensuite.accepte, isTrue);
    expect(ensuite.doitChanger, isFalse);
    expect(jsonEncode(m.collection('audit').toutes), isNot(contains(_code)));
  });

  test('un poste ATTRIBUÉ ne garde que le compte de son utilisateur ; un poste partagé garde tout', () async {
    final m = _poste();
    final ident = ServiceIdentifiants.de(m);
    for (final id in ['USR002', 'USR003']) {
      await ident.definir(id, 'Parakou#Caisse2026', par: 'test', doitChanger: false, maintenant: _auj);
    }
    await ident.poserCodeAppairage('USR003', _code, maintenant: _auj);
    expect(ident.retirerComptesEtrangers(null), 0);
    expect(ident.retirerComptesEtrangers('USR002'), 3);
    expect([for (final f in m.collection('utilisateurs').toutes) f['id']], ['USR002']);
    expect([for (final f in m.collection('identifiants').toutes) f['id']], ['USR002']);
    expect(m.collection(ServiceIdentifiants.collectionCodesAppairage).toutes, isEmpty);
  });

  test('un compte MODIFIÉ par la mère se synchronise vers le poste, ses compteurs locaux gardés', () async {
    final m = _poste();
    m.collection('utilisateurs').mettreAJour('USR002', {'echecs': 2});
    final a = ApplicateurConfiguration(m, (c) async => [
          if (c == 'utilisateurs') const PieceSync('USR002', {'id': 'USR002', 'identifiant': 'awa.caisse', 'nomComplet': 'Awa Caisse-Seconde', 'role': 'caissier', 'statut': 'actif'}),
        ]);
    await a.tirer();
    final f = m.collection('utilisateurs').parId('USR002')!;
    expect(f['nomComplet'], 'Awa Caisse-Seconde');
    expect(f['echecs'], 2, reason: 'le compteur d’échecs reste celui du poste');
  });

  testWidgets('ÉCRAN : première connexion par le code, définition du mot de passe imposée, puis « Mon compte » pour le changer (captures)', (t) async {
    final m = _poste();
    UtilisateurPosteCourant.valeur.value = 'USR002';
    await t.runAsync(() => ServiceIdentifiants.de(m).poserCodeAppairage('USR002', _code, maintenant: _auj));
    final s = SessionPoste(exigeConnexion: true, horloge: () => _auj);
    t.view.physicalSize = const Size(1440, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    Future<void> monter({String? ecran}) async {
      await t.pumpWidget(RepaintBoundary(
          key: const Key('cap-poste'),
          child: SighPoste(key: UniqueKey(), donnees: _donnees, config: const ConfigPoste(mode: ModePoste.fileul, role: 'caissier'), ecranInitial: ecran, magasin: m, session: s, horloge: () => _auj)));
      for (var i = 0; i < 4; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> calculer() async {
      for (var i = 0; i < 8; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
        await t.pump(const Duration(milliseconds: 50));
      }
      await t.pump(const Duration(milliseconds: 400));
    }

    Future<void> bouton(String libelle) async {
      final f = find.widgetWithText(BoutonSigh, libelle).first;
      await t.ensureVisible(f);
      await t.pump();
      await t.tap(f);
      await t.pump(const Duration(milliseconds: 300));
    }

    await monter();
    expect(find.byKey(const Key('acces:premiere-connexion')), findsOneWidget, reason: 'l’écran dit que la première connexion se fait avec le code');
    expect(find.text('Code d’appairage (première connexion)'), findsOneWidget);
    final champId = t.widget<TextField>(find.byKey(const Key('acces:identifiant')));
    expect(champId.controller!.text, 'awa.caisse', reason: 'l’identifiant de l’utilisateur attribué est proposé');
    await t.enterText(find.byKey(const Key('acces:motdepasse')), _code);
    await t.pump();
    await bouton('Se connecter');
    await calculer();
    expect(find.text('Première connexion : définir votre mot de passe'), findsOneWidget);
    expect(s.etat, EtatSession.deconnectee, reason: 'aucune session avant la définition du mot de passe');
    // Trop faible : MOT_DE_PASSE_FAIBLE nommé (la règle manquante est dite), le code n'est pas consommé.
    await t.enterText(find.byKey(const Key('acces:nouveau')), 'court');
    await t.enterText(find.byKey(const Key('acces:confirmation')), 'court');
    await t.pump();
    await bouton('Définir le mot de passe et se connecter');
    await calculer();
    expect(find.textContaining('politique'), findsWidgets);
    expect(ServiceIdentifiants.de(m).codeAppairageEnAttente('USR002'), isTrue);
    await t.enterText(find.byKey(const Key('acces:nouveau')), 'Parakou#Caisse2026');
    await t.enterText(find.byKey(const Key('acces:confirmation')), 'Parakou#Caisse2026');
    await t.pump();
    await _capture(t, '156-premiere-connexion-definir-mot-de-passe');
    await bouton('Définir le mot de passe et se connecter');
    await calculer();
    expect(s.etat, EtatSession.connectee, reason: 'la première session s’ouvre après la définition du mot de passe');
    expect(ServiceIdentifiants.de(m).possede('USR002'), isTrue, reason: 'le mot de passe est sauvegardé au poste (haché)');
    expect(ServiceIdentifiants.de(m).codeAppairageEnAttente('USR002'), isFalse, reason: 'le code a servi une fois');

    // Le profil (avatar de la barre) ▸ « Changer mon mot de passe » (l'actuel est demandé), enregistré au poste. La modale « À votre arrivée » est d'abord lue.
    if (find.text('J’ai pris connaissance').evaluate().isNotEmpty) {
      await t.tap(find.text('J’ai pris connaissance').last);
      await t.pump(const Duration(milliseconds: 400));
    }
    await t.tap(find.byKey(const Key('barre-profil')));
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(find.byKey(const Key('profil-lien:auth-reset')));
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 150));
    }
    expect(find.text('Changer mon mot de passe'), findsWidgets);
    final hashAvant = m.collection('identifiants').parId('USR002')!['hash'];
    expect(t.widget<TextField>(find.byKey(const Key('acces:identifiant'))).controller!.text, 'awa.caisse');
    await t.enterText(find.byKey(const Key('acces:actuel')), 'Parakou#Caisse2026');
    await t.enterText(find.byKey(const Key('acces:nouveau')), 'Baguidi#Coeur2027');
    await t.enterText(find.byKey(const Key('acces:confirmation')), 'Baguidi#Coeur2027');
    await t.pump();
    await _capture(t, '156-changer-mon-mot-de-passe');
    await bouton('Définir le mot de passe');
    await calculer();
    expect(find.text('Mot de passe mis à jour.'), findsOneWidget);
    expect(m.collection('identifiants').parId('USR002')!['hash'], isNot(hashAvant));
    expect((await t.runAsync(() => _essayer(m, 'awa.caisse', 'Baguidi#Coeur2027')))!.accepte, isTrue);
    expect(s.etat, EtatSession.connectee, reason: 'la session reste ouverte');
    await t.pump(const Duration(seconds: 2));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  });
}
