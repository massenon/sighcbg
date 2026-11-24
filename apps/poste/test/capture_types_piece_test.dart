import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/modules/m1/pieces.dart' show amorcerTypesCertificatsDirection;

import 'aide_polices.dart';
import 'm14_aide.dart';

/// CAPTURES des types de pièces certifiantes en éditeur riche avec variables, et du héros (manuel, 24/11/2026). Vrais rendus Flutter du jeu SOBRE de test : aucune donnée réelle.
/// Sur demande seulement : `SIGH_CAPTURES=1 flutter test test/capture_types_piece_test.dart` (dossier par défaut : docs/modifications/captures-direction-2026-11-24).
final bool _actif = Platform.environment['SIGH_CAPTURES'] != null;
final String _sortie = (Platform.environment['SIGH_CAPTURES'] ?? '').length > 1 ? Platform.environment['SIGH_CAPTURES']! : '../../docs/modifications/captures-direction-2026-11-24';

String _texte() => jsonEncode([
      {'insert': 'Certificat de présence'},
      {
        'insert': '\n',
        'attributes': {'header': 2}
      },
      {'insert': 'Je soussigné(e), {{medecin_signataire}}, '},
      {
        'insert': '{{medecin_titre}}',
        'attributes': {'italic': true}
      },
      {'insert': ' (ordre n° {{medecin_numero_ordre}}), certifie avoir examiné le {{date_examen}} '},
      {
        'insert': '{{patient_nom_complet}}',
        'attributes': {'bold': true}
      },
      {'insert': ', né(e) le {{patient_date_naissance}}, pour {{motif}}. Un repos de {{duree_arret}} jour(s) est prescrit.\n'},
      {'insert': 'Établi à {{clinique_ville}}, le {{date_jour}}. Réf. {{piece_numero}}.\n'},
    ]);

Future<void> _ecrire(WidgetTester t, String nom) async {
  await t.runAsync(() async {
    final RenderRepaintBoundary b = t.renderObject(find.byKey(const Key('cap-types')));
    final ui.Image img = await b.toImage(pixelRatio: 1.25);
    final d = await img.toByteData(format: ui.ImageByteFormat.png);
    Directory(_sortie).createSync(recursive: true);
    File('$_sortie/$nom.png').writeAsBytesSync(d!.buffer.asUint8List());
  });
}

Future<void> _monter(WidgetTester t, Magasin m, String role, String ecran) async {
  t.view.physicalSize = const Size(1440, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(RepaintBoundary(
      key: const Key('cap-types'),
      child: SighPoste(key: UniqueKey(), donnees: donneesNav, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: ecran, magasin: m, horloge: () => DateTime(2026, 11, 24, 10))));
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  Magasin magasin() {
    final m = magasinM14();
    m.horloge = () => DateTime(2026, 11, 24, 10);
    amorcerTypesCertificatsDirection(m);
    m.collection('typesPiece').inserer({'id': 'TPC90', 'statut': 'actif', 'sigle': 'CPR', 'libelle': 'Certificat de présence', 'direction': 'DG/DE', 'exigeSignataire': true, 'delaiValiditeJours': 30});
    m.collection(colModelesCertificat).inserer({'statut': 'actif', 'trame': 'TPC90', 'version': 1, 'dateEffet': '2026-11-01', 'corps': _texte(), 'motif': 'Texte initial', 'auteur': 'Direction', 'creeLe': '2026-11-01T08:00:00Z'});
    return m;
  }

  testWidgets('capture : types de pièces certifiantes (liste, Direction)', skip: !_actif, (t) async {
    await _monter(t, magasin(), 'direction', 'cfg-types-piece');
    await _ecrire(t, 'types-piece-01-liste');
  });

  testWidgets('capture : édition du texte en vigueur (éditeur riche, sélecteur de variables, aperçu d’exemple)', skip: !_actif, (t) async {
    await _monter(t, magasin(), 'direction', 'cfg-types-piece');
    await toucherM14(t, find.byKey(const Key('cfa:modele:TPC90')));
    await t.pump(const Duration(milliseconds: 400));
    await _ecrire(t, 'types-piece-02-texte-en-vigueur');
    await toucherM14(t, find.byKey(const Key('kit:texte-riche:outil:variable')));
    await t.pump(const Duration(milliseconds: 400));
    await _ecrire(t, 'types-piece-03-inserer-variable');
  });

  testWidgets('capture : création d’un type de pièce (réglages et texte riche)', skip: !_actif, (t) async {
    await _monter(t, magasin(), 'direction', 'cfg-types-piece');
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Nouveau type de pièce'));
    await t.pump(const Duration(milliseconds: 400));
    await _ecrire(t, 'types-piece-04-creation');
  });

  testWidgets('capture : héros de « Certificats et attestations » (types, tarifs, nouvelle pièce)', skip: !_actif, (t) async {
    await _monter(t, magasin(), 'admin', 'm1-pieces');
    await _ecrire(t, 'types-piece-05-heros-pieces');
  });

  testWidgets('capture : héros d’un écran qui gère l’import (Importer parmi les trois boutons)', skip: !_actif, (t) async {
    await _monter(t, magasin(), 'admin', 'cfg-tarifs');
    await _ecrire(t, 'types-piece-06-heros-import');
  });

  testWidgets('capture : délivrance, texte du modèle proposé dans l’éditeur riche (médecin)', skip: !_actif, (t) async {
    final m = magasin();
    await _monter(t, m, 'medecin', 'm1-pieces');
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Délivrer une pièce').last);
    final ctl = t.widget<FormulaireSigh>(find.byType(FormulaireSigh).last).controleur;
    ctl.poser('typeId', 'TPC90');
    await t.pump(const Duration(milliseconds: 400));
    await _ecrire(t, 'types-piece-07-delivrance');
  });
}
