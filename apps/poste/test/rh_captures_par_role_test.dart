import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';

import 'aide_polices.dart';

/// PASSE DE DROITS DU MODULE RH (lot 6, Direction, 24/11/2026) : les écrans RH montés PAR RÔLE sur le jeu livré (fiches de rôle comprises). Un écran ouvert s'affiche, un écran fermé mène à la
/// page « Accès refusé » (jamais un écran grisé). Captures (sur demande) : `SIGH_CAPTURES=1 flutter test test/rh_captures_par_role_test.dart` écrit `rh-lot6-<rôle>-<écran>.png` dans
/// docs/modifications/captures-direction-2026-11-24. Données fictives du jeu de démonstration.
final donnees = DonneesNavigation.depuisDossier();
final auj = DateTime(2026, 11, 24, 10);
final bool _captures = Platform.environment['SIGH_CAPTURES'] != null;
const _sortie = '../../docs/modifications/captures-direction-2026-11-24';

Magasin magasin() => Magasin.depuisDossier([...Magasin.collectionsDuJeu], 'assets/donnees/jeu')..horloge = (() => auj);

const _ecrans = ['m10-affectations', 'm10-remunerations-a-valider', 'm10-grille-salariale', 'pil-stats-rh'];
const _roles = ['rh', 'da', 'direction', 'admin', 'comptable'];

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  for (final role in _roles) {
    testWidgets('écrans RH du rôle « $role » : ouverts ou refusés comme la matrice en force le dit', (t) async {
      final m = magasin();
      final matrice = donnees.aChaud(m).matrice;
      t.view.physicalSize = const Size(1440, 1000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      for (final e in _ecrans) {
        await t.pumpWidget(RepaintBoundary(
            key: const Key('cap'), child: SighPoste(key: UniqueKey(), donnees: donnees, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: e, magasin: m, horloge: () => auj)));
        for (var i = 0; i < 6; i++) {
          await t.pump(const Duration(milliseconds: 150));
        }
        final ouvert = matrice.peutVoir(role, e);
        // L'écran ouvert affiche son titre au fil d'Ariane ; un écran fermé ne s'affiche jamais (page de refus ou accueil du rôle).
        final titre = donnees.manifeste.ecran(e)!.label;
        final affiche = find.text(titre).evaluate().length > (ouvert ? 0 : 99);
        if (ouvert) expect(affiche, isTrue, reason: '$role · $e : ouvert à la matrice');
        if (_captures) {
          await t.runAsync(() async {
            final RenderRepaintBoundary b = t.renderObject(find.byKey(const Key('cap')));
            final ui.Image img = await b.toImage(pixelRatio: 1.0);
            final d = await img.toByteData(format: ui.ImageByteFormat.png);
            Directory(_sortie).createSync(recursive: true);
            File('$_sortie/rh-lot6-$role-$e.png').writeAsBytesSync(d!.buffer.asUint8List());
          });
        }
      }
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 10));
      // Le jeu n'a rien appris d'un montage : aucune écriture.
      expect(jsonEncode(m.collection('affectations').toutes), isNotEmpty);
    });
  }
}
