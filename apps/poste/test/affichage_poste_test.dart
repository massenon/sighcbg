// L'AFFICHAGE DE CE POSTE (Direction, 01/12/2026) : taille de l'interface (paliers de 90 % à 150 %, facteur d'échelle global) et thème (clair, contraste renforcé), par poste, persistants,
// jamais synchronisés ; offerts à tout utilisateur connecté, dans « Paramètres de ce poste » sur un fileul et dans le menu du profil sur la mère. À 150 %, la coque, le ruban, les listes
// et les formulaires restent utilisables : les débordements sont MESURÉS.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/affichage_poste.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/core/jetons_shell.dart';
import 'package:sigh_poste/core/parametres_poste.dart';
import 'package:sigh_poste/core/service_installation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';

import 'aide_polices.dart';
import 'm14_aide.dart';

Magasin jeu() => Magasin.depuisDossier(Magasin.collectionsDuJeu);

double contraste(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final (h, l) = la > lb ? (la, lb) : (lb, la);
  return (h + 0.05) / (l + 0.05);
}

Future<void> ouvrir(WidgetTester t, Magasin m, String id, {ModePoste mode = ModePoste.fileul, String role = 'admin', Size fenetre = const Size(1600, 1500)}) async {
  t.view.physicalSize = fenetre;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(key: UniqueKey(), donnees: donneesNav, config: ConfigPoste(mode: mode, role: role), ecranInitial: id, magasin: m, horloge: () => aujourdhui));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> attacher(WidgetTester t, Magasin m, StockageMemoire st) =>
    t.runAsync(() => ServiceInstallation.de(m).attacher(st, const ParametresPoste(uuidPoste: 'u', rejoint: true, adresseMere: 'http://192.0.2.10:8787')));

Future<void> laisserEcrire(WidgetTester t) async {
  await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
  await t.pump(const Duration(milliseconds: 300));
}

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  test('contraste renforcé : le blanc reste blanc, les gris des textes gagnent en contraste (slate-400 ≥ 3:1, slate-500 ≥ 7:1 sur blanc)', () {
    const blanc = Color(0xFFFFFFFF);
    expect(AffichagePoste.contrastee(blanc), blanc);
    expect(contraste(JetonsShell.slate400, blanc), lessThan(3));
    expect(contraste(AffichagePoste.contrastee(JetonsShell.slate400), blanc), greaterThanOrEqualTo(3));
    expect(contraste(AffichagePoste.contrastee(JetonsShell.slate500), blanc), greaterThanOrEqualTo(7));
    expect(contraste(AffichagePoste.contrastee(JetonsShell.slate200), blanc), greaterThan(contraste(JetonsShell.slate200, blanc)), reason: 'les bordures se voient mieux');
    // La matrice posée sur l'application dit la même chose que la fonction d'essai.
    final mat = AffichagePoste.matriceContraste;
    expect(mat[0], AffichagePoste.facteurContraste);
    expect(mat[4], closeTo((1 - AffichagePoste.facteurContraste) * 255, 1e-9));
  });

  casM14('fileul : le zoom s’applique à toute l’application, aussitôt, sans perdre l’écran ouvert ; il est rangé dans les paramètres du poste et revient au redémarrage', (t) async {
    final m = jeu();
    final st = StockageMemoire();
    await attacher(t, m, st);
    await ouvrir(t, m, DonneesNavigation.ecranParametresFileul);
    expect(find.byKey(const Key('parametres-poste:affichage')), findsOneWidget);
    expect(find.byKey(const Key('affichage:zoom')), findsNothing, reason: '100 % : aucune transformation');
    final avant = t.getSize(find.byKey(const Key('parametres-poste')));
    await toucherM14(t, find.byKey(const Key('affichage:zoom:125')));
    await laisserEcrire(t);
    expect(find.byKey(const Key('affichage:zoom')), findsOneWidget);
    expect(find.byKey(const Key('parametres-poste')), findsOneWidget, reason: 'l’écran ouvert reste ouvert (clé globale, aucune reconstruction)');
    // La mise en page voit une fenêtre 1,25 fois plus petite ; l'écran est dessiné 1,25 fois plus grand.
    final ctx = t.element(find.byKey(const Key('parametres-poste')));
    expect(MediaQuery.sizeOf(ctx).width, closeTo(1600 / 1.25, 0.01));
    final rect = t.getRect(find.byKey(const Key('parametres-poste')));
    expect(rect.width, greaterThan(avant.width * 0.9), reason: 'mesuré dans la fenêtre réelle : plus grand qu’une mise en page de 1 280 px rendue à 1:1');
    expect((await t.runAsync(st.lire))!.zoom, 1.25, reason: 'persistant, dans les paramètres de CE poste');
    // JOURNALISÉ (Direction, 01/12/2026) : le geste est tracé (ancien et nouveau réglage) ; la valeur appliquée, elle, reste dans les paramètres du poste.
    final trace = m.collection('audit').toutes.firstWhere((a) => a['action'] == 'Affichage de ce poste');
    expect([(trace['avant'] as Map)['zoom'], (trace['apres'] as Map)['zoom']], ['100 %', '125 %']);

    // Redémarrage du poste : un service neuf relit le même stockage.
    final m2 = jeu();
    await t.runAsync(() async => ServiceInstallation.de(m2).attacher(st, (await st.lire())!));
    await ouvrir(t, m2, DonneesNavigation.ecranParametresFileul);
    expect(AffichagePoste.de(m2).zoom, 1.25);
    expect(find.byKey(const Key('affichage:zoom')), findsOneWidget);
    await toucherM14(t, find.byKey(const Key('affichage:zoom:100')));
    await laisserEcrire(t);
    expect(find.byKey(const Key('affichage:zoom')), findsNothing);
  });

  casM14('mère : l’affichage se règle dans le menu du profil (barre du haut) ; le contraste renforcé couvre toute l’application, modales comprises ; persistant', (t) async {
    final m = jeu();
    final st = StockageMemoire();
    await attacher(t, m, st);
    await ouvrir(t, m, 'hub-cfg', mode: ModePoste.mere);
    expect(find.byKey(const Key('hub-carte:${DonneesNavigation.ecranParametresFileul}')), findsNothing, reason: 'la mère n’a pas l’écran des fileuls');
    await toucherM14(t, find.byKey(const Key('barre-profil')));
    expect(find.byKey(const Key('profil:affichage')), findsOneWidget);
    // Un poste NEUF est en contraste renforcé (Direction, 01/12/2026) ; le thème clair se choisit ensuite, et se retient.
    expect(find.byKey(const Key('affichage:contraste')), findsOneWidget);
    // La modale ouverte est DANS le filtre (il enveloppe le navigateur).
    expect(find.descendant(of: find.byKey(const Key('affichage:contraste')), matching: find.byKey(const Key('profil:affichage'))), findsOneWidget);
    await t.tap(find.byKey(const Key('affichage:theme:clair')));
    await laisserEcrire(t);
    expect(find.byKey(const Key('affichage:contraste')), findsNothing);
    expect((await t.runAsync(st.lire))!.theme, 'clair');
    await t.tap(find.byKey(const Key('affichage:theme:contraste')));
    await laisserEcrire(t);
    expect(find.byKey(const Key('affichage:contraste')), findsOneWidget);
    expect((await t.runAsync(st.lire))!.theme, 'contraste');
  });

  casM14('profil clinique sur un fileul : l’affichage lui est ouvert (dans « Paramètres de ce poste » et dans le menu du profil)', (t) async {
    final m = jeu();
    await ouvrir(t, m, DonneesNavigation.ecranParametresFileul, role: 'infirmier');
    expect(find.byKey(const Key('affichage:zoom:150')), findsOneWidget);
    expect(find.byKey(const Key('affichage:theme:contraste')), findsOneWidget);
    await toucherM14(t, find.byKey(const Key('barre-profil')));
    expect(find.byKey(const Key('profil:affichage')), findsOneWidget);
  });

  // À 150 % dans une fenêtre de 1920 × 1080 (la mise en page voit 1280 × 720) : la coque, le ruban, les listes, un formulaire et le menu du profil, sans aucun débordement.
  testWidgets('à 150 % (fenêtre 1920 × 1080) : aucun débordement sur la coque, le ruban, les écrans essayés, un formulaire et le menu du profil', (t) async {
    final debordements = <String>[];
    final avant = FlutterError.onError;
    FlutterError.onError = (d) {
      if (d.toString().contains('overflowed')) {
        debordements.add(d.toString().split('\n').take(3).join(' '));
      } else {
        avant?.call(d);
      }
    };
    try {
      final m = jeu();
      await AffichagePoste.de(m).regler(zoom: 1.5);
      const fenetre = Size(1920, 1080);
      final ecrans = ['hub-cfg', DonneesNavigation.ecranParametresFileul, DonneesNavigation.ecranDocumentsComptables, 'm14-sessions', 'm12-ecritures'];
      for (final e in ecrans) {
        await ouvrir(t, m, e, fenetre: fenetre);
        expect(find.byKey(const Key('affichage:zoom')), findsOneWidget, reason: e);
        expect(debordements, isEmpty, reason: '$e : $debordements');
      }
      // Un formulaire : la création d'une pièce comptable (modale).
      await ouvrir(t, m, DonneesNavigation.ecranDocumentsComptables, fenetre: fenetre);
      await toucherM14(t, find.widgetWithText(BoutonSigh, 'Nouveau'));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const Key('kit:champ:tiers')), findsOneWidget);
      expect(debordements, isEmpty, reason: 'formulaire : $debordements');
      await t.tap(find.widgetWithText(BoutonSigh, 'Annuler').last);
      await t.pump(const Duration(milliseconds: 400));
      // Le menu du profil.
      await toucherM14(t, find.byKey(const Key('barre-profil')));
      expect(find.byKey(const Key('profil:affichage')), findsOneWidget);
      expect(debordements, isEmpty, reason: 'menu du profil : $debordements');
      await t.pump(const Duration(seconds: 10));
    } finally {
      FlutterError.onError = avant;
    }
    expect(debordements, isEmpty);
  });
}
