import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/auth/acc_gabarit.dart' show ChampAcces;

/// L'œil « afficher / masquer le mot de passe » du kit (Direction, 21/11/2026) : masqué par défaut, un tap affiche, un second masque, libellé accessible,
/// clé stable `...:oeil`, focus clavier, état d'affichage perdu à la réouverture. Les écrans (connexion, verrou, réinitialisation, réglages, installation…)
/// sont vérifiés dans leurs tests (`acces_test.dart`, `reglages_poste_test.dart`).
Widget _hote(Widget enfant) => MaterialApp(home: Scaffold(body: Padding(padding: const EdgeInsets.all(16), child: enfant)));

String _libelle(WidgetTester t, String cle) {
  final d = t.getSemantics(find.byKey(Key(cle)));
  return '${d.label} ${d.tooltip}';
}

bool _masque(WidgetTester t, String cle) => t.widget<TextField>(find.byKey(Key(cle))).obscureText;

void main() {
  testWidgets('BasculeMotDePasse : masqué par défaut, tap affiche, second tap masque ; icône et infobulle suivent', (t) async {
    final ctl = TextEditingController(text: 'secret-de-test');
    await t.pumpWidget(_hote(BasculeMotDePasse(
        cleOeil: const Key('x:oeil'),
        constructeur: (_, masque, oeil) => TextField(key: const Key('x'), controller: ctl, obscureText: masque, decoration: InputDecoration(suffixIcon: oeil)))));
    expect(_masque(t, 'x'), isTrue);
    expect(find.byIcon(LucideIcons.eye), findsOneWidget);
    expect(find.byTooltip('Afficher le mot de passe'), findsOneWidget);
    await t.tap(find.byKey(const Key('x:oeil')));
    await t.pump();
    expect(_masque(t, 'x'), isFalse);
    expect(find.byIcon(LucideIcons.eyeOff), findsOneWidget);
    expect(find.byTooltip('Masquer le mot de passe'), findsOneWidget);
    expect(ctl.text, 'secret-de-test', reason: 'la saisie n’est pas touchée');
    await t.tap(find.byKey(const Key('x:oeil')));
    await t.pump();
    expect(_masque(t, 'x'), isTrue);
  });

  testWidgets('le libellé accessible suit l’état, sans jamais contenir la valeur saisie', (t) async {
    final sem = t.ensureSemantics();
    final ctl = TextEditingController(text: 'valeur-secrete-42');
    await t.pumpWidget(_hote(BasculeMotDePasse(
        cleOeil: const Key('x:oeil'),
        constructeur: (_, masque, oeil) => TextField(controller: ctl, obscureText: masque, decoration: InputDecoration(suffixIcon: oeil)))));
    expect(_libelle(t, 'x:oeil'), contains('Afficher le mot de passe'));
    await t.tap(find.byKey(const Key('x:oeil')));
    await t.pump();
    expect(_libelle(t, 'x:oeil'), contains('Masquer le mot de passe'));
    expect(find.bySemanticsLabel(RegExp('valeur-secrete-42')), findsNothing, reason: 'jamais de mot de passe dans un libellé ou une infobulle');
    sem.dispose();
  });

  testWidgets('l’œil prend le focus clavier et se déclenche à la touche Entrée', (t) async {
    await t.pumpWidget(_hote(BasculeMotDePasse(
        cleOeil: const Key('x:oeil'),
        constructeur: (_, masque, oeil) => TextField(key: const Key('x'), obscureText: masque, decoration: InputDecoration(suffixIcon: oeil)))));
    await t.tap(find.byKey(const Key('x')));
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump();
    expect(_masque(t, 'x'), isFalse);
  });

  testWidgets('l’affichage ne survit pas à la réouverture : le champ redevient masqué', (t) async {
    Widget ecran() => _hote(BasculeMotDePasse(
        key: UniqueKey(),
        cleOeil: const Key('x:oeil'),
        constructeur: (_, masque, oeil) => TextField(key: const Key('x'), obscureText: masque, decoration: InputDecoration(suffixIcon: oeil))));
    await t.pumpWidget(ecran());
    await t.tap(find.byKey(const Key('x:oeil')));
    await t.pump();
    expect(_masque(t, 'x'), isFalse);
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(ecran());
    expect(_masque(t, 'x'), isTrue);
  });

  test('cleOeilDe : <clé>:oeil pour une clé textuelle, rien sinon', () {
    expect(cleOeilDe(const Key('acces:motdepasse')), const Key('acces:motdepasse:oeil'));
    expect(cleOeilDe(null), isNull);
  });

  testWidgets('ChampAcces masqué : œil par défaut `<clé>:oeil` ; champ non masqué : pas d’œil', (t) async {
    await t.pumpWidget(_hote(Column(children: [
      ChampAcces(cle: const Key('a:mdp'), libelle: 'Mot de passe', controleur: TextEditingController(), masque: true),
      ChampAcces(cle: const Key('a:id'), libelle: 'Identifiant', controleur: TextEditingController()),
    ])));
    expect(find.byKey(const Key('a:mdp:oeil')), findsOneWidget);
    expect(find.byKey(const Key('a:id:oeil')), findsNothing);
    expect(_masque(t, 'a:mdp'), isTrue);
    await t.tap(find.byKey(const Key('a:mdp:oeil')));
    await t.pump();
    expect(_masque(t, 'a:mdp'), isFalse);
  });

  testWidgets('FormulaireSigh : un champ TypeChamp.motDePasse reçoit l’œil `form:<nom>:oeil`, les autres non', (t) async {
    final ctl = ControleurFormulaire(const [
      ChampDef(nom: 'identifiant', libelle: 'Identifiant'),
      ChampDef(nom: 'nouveau', libelle: 'Nouveau mot de passe', type: TypeChamp.motDePasse),
    ]);
    await t.pumpWidget(_hote(FormulaireSigh(controleur: ctl)));
    expect(find.byKey(const Key('form:nouveau:oeil')), findsOneWidget);
    expect(find.byKey(const Key('form:identifiant:oeil')), findsNothing);
    expect(find.byType(TextField), findsNWidgets(2));
    expect(t.widgetList<TextField>(find.byType(TextField)).where((c) => c.obscureText).length, 1);
    await t.enterText(find.byType(TextField).last, 'abc');
    await t.tap(find.byKey(const Key('form:nouveau:oeil')));
    await t.pump();
    expect(t.widgetList<TextField>(find.byType(TextField)).where((c) => c.obscureText).length, 0);
    expect(ctl['nouveau'], 'abc', reason: 'la saisie et la validation ne changent pas');
  });
}
