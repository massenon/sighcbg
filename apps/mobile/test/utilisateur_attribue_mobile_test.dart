// LE TÉLÉPHONE ATTRIBUÉ (Direction, 24/11/2026) : la mère a attribué le code d'appairage à un utilisateur. Le démarrage réel (`Demarrage`, coffre du système sur un stockage en
// mémoire) : la PREMIÈRE ouverture se fait avec le CODE D'APPAIRAGE (refus nommés CODE_APPAIRAGE_INVALIDE, MOT_DE_PASSE_FAIBLE), puis l'utilisateur DÉFINIT son mot de passe local, qui
// REMPLACE le code PIN ; l'identité attribuée (nom, rôle) s'affiche. Un téléphone non attribué garde son code PIN. Ce que ces tests NE prouvent PAS : le Keystore Android réel.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_mobile/core/coffre_pin_securise.dart';
import 'package:sigh_mobile/main.dart';
import 'package:sigh_mobile/moteur/moteur_mobile.dart';

import 'aide_suite.dart';

/// Captures sur demande : `SIGH_CAPTURES=../../docs/modifications/captures-direction-2026-11-24 flutter test test/utilisateur_attribue_mobile_test.dart`.
final String? _sortieCaptures = Platform.environment['SIGH_CAPTURES'];

class FauxMoteurAttribue extends FauxMoteurSuite implements ExtensionsCompte {
  FauxMoteurAttribue({this.attribue = true}) : super(fonction: 'infirmier', agent: 'Nom saisi à l’appairage', source: lotSageFemme());
  final bool attribue;
  String empreinteCode = '';
  bool consomme = false;
  int signalements = 0;

  @override
  UtilisateurAttribueMobile? get utilisateurAttribue =>
      attribue ? const UtilisateurAttribueMobile(id: 'USR007', nom: 'Inès Soins', role: 'infirmier', agent: 'PER7', fonction: 'infirmier', libelle: 'Inès Soins (Infirmier)') : null;

  @override
  String get agent => utilisateurAttribue?.nom ?? super.agent;

  @override
  bool get codePremiereConnexionEnAttente => empreinteCode.isNotEmpty && !consomme;

  @override
  bool get codePremiereConnexionConsomme => consomme;

  @override
  Future<bool> verifierCodeAppairage(String saisie) => EmpreinteCode.verifier(empreinteCode, saisie);

  @override
  Future<void> consommerCodeAppairage() async {
    consomme = true;
    signalements++;
  }
}

Future<void> _capture(WidgetTester t, String nom) async {
  final dossier = _sortieCaptures;
  if (dossier == null || dossier.isEmpty) return;
  await t.runAsync(() async {
    final RenderRepaintBoundary b = t.renderObject(find.byKey(const Key('cap-mobile')));
    final ui.Image img = await b.toImage(pixelRatio: 1);
    final d = await img.toByteData(format: ui.ImageByteFormat.png);
    Directory(dossier).createSync(recursive: true);
    File('$dossier/$nom.png').writeAsBytesSync(d!.buffer.asUint8List());
  });
}

Future<void> _demarrer(WidgetTester t, StockageSecretMemoire s, MoteurMobile m) async {
  t.view.physicalSize = const Size(420, 860);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(RepaintBoundary(key: const Key('cap-mobile'), child: Demarrage(stockage: s, creerMoteur: () => m, iterationsPin: 1000)));
  await t.pumpAndSettle();
}

Future<void> _calculer(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await t.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _toucher(WidgetTester t, String cle) async {
  await t.ensureVisible(find.byKey(Key(cle)));
  await t.tap(find.byKey(Key(cle)));
  await _calculer(t);
}

String _message(WidgetTester t, String cle) => t.widget<Text>(find.byKey(Key(cle))).data ?? '';

/// Les vraies polices (Inter de la charte, icônes Material du SDK) pour les captures : sans elles, Flutter dessine des carrés.
Future<void> _polices() async {
  final inter = FontLoader('Inter');
  for (final f in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    inter.addFont(Future.value(ByteData.view(File('../poste/assets/polices/Inter-$f.otf').readAsBytesSync().buffer)));
  }
  await inter.load();
  final sdk = File(Platform.resolvedExecutable).parent.parent.parent.parent.path;
  final f = File('$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (f.existsSync()) await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.view(f.readAsBytesSync().buffer)))).load();
}

void main() {
  setUpAll(() async {
    if (_sortieCaptures != null) await _polices();
  });

  test('l’empreinte du code d’appairage : PBKDF2 salé, jamais le code ; la casse est indifférente', () async {
    final e = await EmpreinteCode.calculer('ABCD2345');
    expect(e, isNot(contains('ABCD2345')));
    expect(await EmpreinteCode.verifier(e, 'abcd2345'), isTrue);
    expect(await EmpreinteCode.verifier(e, 'ABCD2346'), isFalse);
    expect(await EmpreinteCode.verifier('', 'ABCD2345'), isFalse);
    final u = UtilisateurAttribueMobile.depuis('{"id":"USR007","nom":"Inès Soins","role":"infirmier","agent":"PER7"}');
    expect((u!.nom, u.role, u.agent), ('Inès Soins', 'infirmier', 'PER7'));
    expect(UtilisateurAttribueMobile.depuis(''), isNull);
  });

  testWidgets('PREMIÈRE OUVERTURE d’un téléphone attribué : code d’appairage, puis mot de passe local (qui remplace le code PIN) ; refus nommés', (t) async {
    final s = StockageSecretMemoire();
    final m = FauxMoteurAttribue()..profil = ProfilMobile.soignant;
    await t.runAsync(() async => m.empreinteCode = await EmpreinteCode.calculer('ABCD2345'));
    await _demarrer(t, s, m);
    expect(find.byKey(const Key('premiere-code')), findsOneWidget, reason: 'la première ouverture demande le code d’appairage, pas le code PIN');
    expect(find.text('Choisissez un code à 4 chiffres.'), findsNothing);
    expect(find.byKey(const Key('attribue-nom')), findsOneWidget);
    expect(t.widget<Text>(find.byKey(const Key('attribue-nom'))).data, 'Inès Soins');
    // Essai piloté du 25/11/2026 : le nom UNE seule fois ; la sous-ligne est le rôle.
    expect(t.widget<Text>(find.byKey(const Key('attribue-role'))).data, 'Infirmier');
    expect(find.textContaining('Inès Soins'), findsOneWidget, reason: 'le nom de l’utilisateur ne se répète pas sous « Téléphone attribué à »');
    await t.enterText(find.byKey(const Key('premiere-code')), 'ZZZZ9999');
    await _toucher(t, 'premiere-valider-code');
    expect(_message(t, 'premiere-message'), contains('Code d’appairage invalide'));
    await t.enterText(find.byKey(const Key('premiere-code')), 'abcd2345');
    await _toucher(t, 'premiere-valider-code');
    expect(find.byKey(const Key('premiere-mdp')), findsOneWidget);
    await t.enterText(find.byKey(const Key('premiere-mdp')), 'court');
    await t.enterText(find.byKey(const Key('premiere-confirmation')), 'court');
    await _toucher(t, 'premiere-definir-bouton');
    expect(_message(t, 'premiere-message'), contains('politique'));
    expect(m.consomme, isFalse, reason: 'un mot de passe refusé ne consomme pas le code');
    await t.enterText(find.byKey(const Key('premiere-mdp')), 'Soins#Parakou2026');
    await t.enterText(find.byKey(const Key('premiere-confirmation')), 'Soins#Parakou2026');
    await t.pump();
    await _capture(t, '156-mobile-premiere-connexion');
    await _toucher(t, 'premiere-definir-bouton');
    await t.pumpAndSettle();
    expect(m.consomme, isTrue);
    expect(m.signalements, 1, reason: 'la mère est avisée de la première connexion');
    expect(s.valeurs.keys, contains('mdp.hache'));
    expect(s.valeurs.values.join(' '), isNot(contains('Soins#Parakou2026')), reason: 'le mot de passe n’est jamais gardé en clair');
    expect(s.valeurs.containsKey('pin.hache'), isFalse, reason: 'aucun code PIN : le mot de passe le remplace');
    expect(find.byKey(const Key('premiere-code')), findsNothing);

    // Redémarrage : le MOT DE PASSE ouvre l'application ; le code d'appairage ressaisi est refusé en le nommant.
    await t.pumpWidget(const SizedBox());
    await _demarrer(t, s, m);
    expect(find.byKey(const Key('mdp-saisie')), findsOneWidget);
    await t.enterText(find.byKey(const Key('mdp-saisie')), 'ABCD2345');
    await _toucher(t, 'mdp-ouvrir');
    expect(_message(t, 'mdp-message'), contains('déjà servi'));
    await t.enterText(find.byKey(const Key('mdp-saisie')), 'Soins#Parakou2026');
    await _toucher(t, 'mdp-ouvrir');
    await t.pumpAndSettle();
    expect(find.byKey(const Key('mdp-saisie')), findsNothing, reason: 'le téléphone est ouvert');
  });

  testWidgets('un téléphone NON attribué garde son code PIN', (t) async {
    final s = StockageSecretMemoire();
    final m = FauxMoteurAttribue(attribue: false)..profil = ProfilMobile.soignant;
    await _demarrer(t, s, m);
    expect(find.text('Choisissez un code à 4 chiffres.'), findsOneWidget);
    expect(find.byKey(const Key('premiere-code')), findsNothing);
  });
}
