// BARRE SUPÉRIEURE PENDANT LA SYNCHRONISATION (essai piloté du 25/11/2026, défaut 3) : la pastille s'allongeait (« Synchronisation… · depuis 42 s · 543 en attente ») et
// « Rechercher un p… », « Administrateu… » étaient tronqués. À 1280, 1536 et 1920 px de large, barre CHARGÉE (installation, demandes d'accès, synchronisation, cloche) :
// la pastille reste compacte (la durée passe dans son infobulle), le nom et le rôle du profil sont entiers, l'invite de recherche n'est jamais coupée.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/theme.dart';
import 'package:sigh_poste/shell/barre_superieure.dart';
import 'package:sigh_poste/sync/etat_sync.dart';

import 'aide_polices.dart';

bool _coupe(WidgetTester t, Key cle) {
  final p = t.renderObject<RenderParagraph>(find.descendant(of: find.byKey(cle), matching: find.byType(RichText)).first);
  return p.didExceedMaxLines;
}

void main() {
  setUpAll(chargerPolices);

  for (final largeur in const [1280.0, 1536.0, 1920.0]) {
    testWidgets('à $largeur px : pastille compacte, profil entier, recherche lisible', (t) async {
      t.view.physicalSize = Size(largeur, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final etat = ValueNotifier(EtatSync(niveau: NiveauSync.enCours, enAttente: 543, depuis: DateTime.now().subtract(const Duration(seconds: 42))));
      await t.pumpWidget(MaterialApp(
          theme: ThemeSigh.clair(),
          home: Scaffold(
              body: Column(children: [
        BarreSuperieure(
          config: const ConfigPoste(mode: ModePoste.mere, nomPoste: 'Poste principal'),
          etatSync: etat,
          nomRole: 'Administrateur',
          nomAgent: 'Administrateur',
          surRecherche: () {},
          surActions: () {},
          surPleinEcran: () {},
          surNotifications: () {},
          surProfil: () {},
          surSynchro: () {},
          installation: ValueNotifier(true),
          surInstallation: () {},
          demandesAcces: ValueNotifier(3),
          surDemandesAcces: () {},
          nombreAlertes: 12,
        ),
      ]))));
      await t.pump();
      // Aucun débordement (une erreur de rendu ferait échouer le test) ; la pastille dit l'état et le compte, pas la durée.
      expect(find.text('Synchronisation… · 543 en attente'), findsOneWidget);
      expect(find.textContaining('depuis 42 s'), findsNothing, reason: 'la durée n’allonge plus la pastille');
      final info = t.widget<Tooltip>(find.ancestor(of: find.byKey(const Key('pastille-sync')), matching: find.byType(Tooltip)).first);
      expect(info.message, contains('depuis 4'), reason: 'la durée est dans l’infobulle');
      expect(info.message, contains('543 en attente'));
      expect(t.getSize(find.byKey(const Key('pastille-sync'))).width, lessThanOrEqualTo(largeurMaxPastilleSync));
      // Le profil garde sa largeur utile : nom et rôle entiers.
      expect(_coupe(t, const Key('nom-courant')), isFalse, reason: 'nom du profil tronqué à $largeur px');
      expect(_coupe(t, const Key('role-courant')), isFalse, reason: 'rôle du profil tronqué à $largeur px');
      // La recherche : l'invite (longue ou courte selon la place) n'est jamais coupée, et la case garde une largeur utile.
      expect(_coupe(t, const Key('recherche-invite')), isFalse, reason: 'invite de recherche tronquée à $largeur px');
      expect(t.getSize(find.byKey(const Key('recherche-globale'))).width, greaterThanOrEqualTo(largeur >= 1536 ? 380 : 200));
      if (largeur >= 1920) expect(find.text('Rechercher un patient, un produit, un employé, un écran…'), findsOneWidget);
    });
  }

  testWidgets('largeur d’un téléphone : la loupe et l’avatar seuls, sans débordement', (t) async {
    t.view.physicalSize = const Size(420, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
          theme: ThemeSigh.clair(),
        home: Scaffold(
            body: BarreSuperieure(
                config: const ConfigPoste(mode: ModePoste.fileul),
                etatSync: ValueNotifier(const EtatSync(niveau: NiveauSync.synchronise)),
                nomRole: 'Administrateur',
                surRecherche: () {},
                surProfil: () {}))));
    await t.pump();
    expect(find.byKey(const Key('nom-courant')), findsNothing);
    expect(find.byKey(const Key('barre-profil')), findsOneWidget);
  });
}
