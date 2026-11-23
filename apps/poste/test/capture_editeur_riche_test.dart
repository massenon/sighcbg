import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/modeles_rapports_poste.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';

import 'aide_polices.dart';
import 'm14_aide.dart';

/// CAPTURES de l'éditeur de texte riche et des modèles de rapports éditables (manuel, 23/11/2026). Vrais rendus Flutter (polices réelles) du jeu SOBRE de test : aucune donnée réelle.
/// Sur demande seulement : `SIGH_CAPTURES=1 flutter test test/capture_editeur_riche_test.dart` (dossier par défaut : docs/modifications/captures-direction-2026-11-23).
final bool _actif = Platform.environment['SIGH_CAPTURES'] != null;
final String _sortie = (Platform.environment['SIGH_CAPTURES'] ?? '').length > 1 ? Platform.environment['SIGH_CAPTURES']! : '../../docs/modifications/captures-direction-2026-11-23';

String _intro() => jsonEncode([
      {'insert': 'Introduction'},
      {'insert': '\n', 'attributes': {'header': 2}},
      {'insert': 'Ce rapport présente '},
      {'insert': 'l’activité', 'attributes': {'bold': true}},
      {'insert': ' de la clinique pour la période ci-dessous.\n'},
      {'insert': 'Patients et consultations'},
      {'insert': '\n', 'attributes': {'list': 'bullet'}},
      {'insert': 'Hospitalisations'},
      {'insert': '\n', 'attributes': {'list': 'bullet'}},
      {'insert': 'Faits marquants', 'attributes': {'italic': true}},
      {'insert': '\n', 'attributes': {'list': 'ordered'}},
    ]);

Future<void> _ecrire(WidgetTester t, String nom) async {
  await t.runAsync(() async {
    final RenderRepaintBoundary b = t.renderObject(find.byKey(const Key('cap-riche')));
    final ui.Image img = await b.toImage(pixelRatio: 1.25);
    final d = await img.toByteData(format: ui.ImageByteFormat.png);
    Directory(_sortie).createSync(recursive: true);
    File('$_sortie/$nom.png').writeAsBytesSync(d!.buffer.asUint8List());
  });
}

Future<void> _monter(WidgetTester t, Magasin m, String role) async {
  t.view.physicalSize = const Size(1440, 1100);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(RepaintBoundary(
      key: const Key('cap-riche'),
      child: SighPoste(
          key: UniqueKey(), donnees: donneesNav, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: 'rapports-generateur', magasin: m, horloge: () => DateTime(2026, 11, 23, 10))));
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  Magasin magasin() {
    final m = Magasin.depuisDossier(Magasin.collectionsDuJeu, 'test/fixtures/jeu_sobre');
    m.horloge = () => DateTime(2026, 11, 23, 10);
    ModelesRapportsPoste.modifier(m,
        role: 'direction',
        code: 'GRAINE-1',
        motif: 'Ajout d’un texte d’introduction',
        nom: 'Rapport d’activité mensuel',
        destinataire: 'Direction',
        sections: ['activite', 'financier'],
        introRiche: _intro());
    return m;
  }

  testWidgets('capture : modèles enregistrés (Direction : commandes d’écriture présentes)', skip: !_actif, (t) async {
    await _monter(t, magasin(), 'direction');
    await t.ensureVisible(find.byKey(const Key('rap:modele:nouveau')));
    await t.pump();
    await _ecrire(t, 'editeur-riche-01-modeles');
  });

  testWidgets('capture : édition d’un modèle avec l’éditeur de texte riche', skip: !_actif, (t) async {
    await _monter(t, magasin(), 'direction');
    await toucherM14(t, find.byKey(const Key('rap:modele:menu:0')));
    await toucherM14(t, find.byKey(const Key('rap:modele:action:ouvrir')));
    await t.pump(const Duration(milliseconds: 400));
    await _ecrire(t, 'editeur-riche-02-edition-modele');
  });

  testWidgets('capture : le même modèle en lecture seule (rôle sans le geste)', skip: !_actif, (t) async {
    await _monter(t, magasin(), 'admin');
    await toucherM14(t, find.byKey(const Key('rap:modele:menu:0')));
    await toucherM14(t, find.byKey(const Key('rap:modele:action:ouvrir')));
    await t.pump(const Duration(milliseconds: 400));
    await _ecrire(t, 'editeur-riche-03-modele-lecture-seule');
  });
}
