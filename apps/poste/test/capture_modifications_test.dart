import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';

import 'aide_polices.dart';
import 'aide_prix.dart' show semerGrilleDeReference;
import 'capture_manuel_test.dart' show anonymiser;
import 'controle_noms_manuel_test.dart' show nomsReels, trouves;

/// CAPTURES DU DOSSIER DE MODIFICATIONS du 25 et 26/11/2026 (docs/modifications/modifications-25-26-11-2026.md) : les écrans créés ou changés, en vrais rendus Flutter sur le jeu de démonstration
/// (noms du personnel neutralisés, aucune donnée réelle). Écrits en PNG dans le dossier donné par SIGH_CAPTURES (par défaut docs/modifications/captures-26-11).
/// Sur demande seulement : `SIGH_CAPTURES=1 flutter test test/capture_modifications_test.dart`.
final bool _actif = Platform.environment['SIGH_CAPTURES'] != null;
final String _sortie = (Platform.environment['SIGH_CAPTURES'] ?? '').length > 1 ? Platform.environment['SIGH_CAPTURES']! : '../../docs/modifications/captures-26-11';
final _donnees = DonneesNavigation.depuisDossier();
final _le = DateTime(2026, 11, 26, 10);
final _nomsReels = nomsReels();

typedef Geste = Future<void> Function(WidgetTester t);

class Cap {
  const Cap(this.nom, this.ecran, {this.role = 'admin', this.gestes = const [], this.taille = const Size(1440, 900), this.prix = false});
  final String nom, ecran, role;
  final List<Geste> gestes;
  final Size taille;
  final bool prix;
}

Future<void> _pomper(WidgetTester t, [int n = 4]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}

Geste _toucherTexte(String texte) => (t) async {
      await t.tap(find.text(texte).first);
      await _pomper(t, 4);
    };

Geste _toucherBouton(String libelle) => (t) async {
      await t.tap(find.widgetWithText(BoutonSigh, libelle).first);
      await _pomper(t, 5);
    };

final List<Cap> _captures = [
  Cap('01-organisation-services', 'cfg-organisation'),
  Cap('02-organisation-fonctions', 'cfg-organisation', gestes: [_toucherTexte('Fonctions')]),
  Cap('03-organisation-postes', 'cfg-organisation', gestes: [_toucherTexte('Postes (organigramme)')]),
  Cap('04-personnel-barre-sur-une-ligne', 'm10-personnel'),
  Cap('05-primes-grille', 'm10-primes', taille: const Size(1600, 900)),
  Cap('06-primes-nouvelle-prime', 'm10-primes', taille: const Size(1440, 1500), gestes: [_toucherBouton('Nouvelle prime')]),
  Cap('07-tarifs-consultation', 'm2-tarifs-consultation', role: 'da', prix: true, taille: const Size(1600, 900)),
  Cap('08-boitier-de-ce-poste-caissier', 'mecef-boitier', role: 'caissier'),
  Cap('09-configuration-fiscale-mecef', 'mecef-config'),
  Cap('10-exercice-de-reference', 'm12-baseline-2025'),
  Cap('11-etats-financiers', 'm12-etats-financiers'),
  Cap('12-regles-matrice-documents', 'cfg-regles'),
  Cap('13-parametres-fiscaux', 'cfg-fiscalite'),
];

void main() {
  setUpAll(() async {
    await chargerPolices();
    final mono = FontLoader('monospace');
    for (final f in ['Regular', 'Bold']) {
      mono.addFont(Future.value(ByteData.view(File('assets/polices/pdf/LiberationMono-$f.ttf').readAsBytesSync().buffer)));
    }
    await mono.load();
  });
  tearDown(ToastsSigh.viderPourTests);

  for (final c in _captures) {
    testWidgets('capture modifications : ${c.nom}', skip: !_actif, (t) async {
      t.view.physicalSize = c.taille;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      final m = anonymiser(Magasin.depuisDossier(Magasin.collectionsDuJeu, 'assets/donnees/jeu'), Magasin.collectionsDuJeu);
      if (c.prix) semerGrilleDeReference(m, provisoire: false);
      await t.pumpWidget(RepaintBoundary(
          key: const Key('cap-mod'),
          child: SighPoste(
              key: UniqueKey(),
              donnees: _donnees,
              config: ConfigPoste(mode: ModePoste.fileul, role: c.role),
              ecranInitial: c.ecran,
              magasin: m,
              horloge: () => _le)));
      await _pomper(t, 6);
      for (final g in c.gestes) {
        await g(t);
      }
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 200)));
      await _pomper(t, 2);
      final textes = [
        for (final e in find.byWidgetPredicate((w) => w is RichText).evaluate()) (e.widget as RichText).text.toPlainText(),
        for (final e in find.byType(EditableText).evaluate()) (e.widget as EditableText).controller.text,
      ].join('\n');
      final reels = trouves(textes, _nomsReels);
      expect(reels, isEmpty, reason: '${c.nom} : nom(s) d’agent réel à l’écran : ${reels.join(', ')}');
      await t.runAsync(() async {
        final RenderRepaintBoundary b = t.renderObject(find.byKey(const Key('cap-mod')));
        final ui.Image img = await b.toImage(pixelRatio: 1.0);
        final d = await img.toByteData(format: ui.ImageByteFormat.png);
        Directory(_sortie).createSync(recursive: true);
        File('$_sortie/${c.nom}.png').writeAsBytesSync(d!.buffer.asUint8List());
      });
      await t.pumpWidget(const SizedBox());
    });
  }
}
