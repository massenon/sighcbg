import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' show QuillEditor;
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/kit/kit.dart';

Widget _hote(Widget enfant) => MaterialApp(home: Scaffold(body: SingleChildScrollView(child: Padding(padding: const EdgeInsets.all(16), child: enfant))));

void main() {
  testWidgets('édition : la saisie sort en Delta JSON, le gras s’applique à la sélection', (t) async {
    final sorties = <String>[];
    await t.pumpWidget(_hote(EditeurTexteRiche(valeur: '', onChanged: sorties.add)));
    expect(find.byKey(const Key('kit:texte-riche:outil:gras')), findsOneWidget);
    await t.tap(find.byType(QuillEditor));
    await t.pump();
    await t.tap(find.byKey(const Key('kit:texte-riche:outil:gras')));
    await t.pump();
    t.testTextInput.updateEditingValue(const TextEditingValue(text: 'Bonjour\n', selection: TextSelection.collapsed(offset: 7)));
    await t.pump();
    expect(sorties, isNotEmpty);
    expect(texteRicheEnTexte(sorties.last), 'Bonjour');
    expect(texteRicheRefus(sorties.last), isNull);
    expect(texteRicheLignes(sorties.last).first.passages.first.gras, isTrue, reason: 'le gras choisi avant la frappe s’applique');
    expect(texteRicheEnHtml(sorties.last), contains('<strong>Bonjour</strong>'));
  });

  testWidgets('la barre d’outils : cibles de 36 px au moins', (t) async {
    await t.pumpWidget(_hote(const EditeurTexteRiche()));
    for (final c in ['gras', 'italique', 'souligne', 'titre1', 'puces', 'numeros', 'centre']) {
      final s = t.getSize(find.descendant(of: find.byKey(Key('kit:texte-riche:outil:$c')), matching: find.byType(Container)).first);
      expect(s.width, greaterThanOrEqualTo(36), reason: c);
      expect(s.height, greaterThanOrEqualTo(36), reason: c);
    }
  });

  testWidgets('lecture seule : aucune barre d’outils (commande ABSENTE), le texte s’affiche', (t) async {
    final json = jsonEncode([
      {'insert': 'Texte figé'},
      {'insert': '\n', 'attributes': {'header': 1}},
    ]);
    await t.pumpWidget(_hote(EditeurTexteRiche(valeur: json, lectureSeule: true)));
    await t.pump();
    expect(find.byKey(const Key('kit:texte-riche:lecture')), findsOneWidget);
    expect(find.byKey(const Key('kit:texte-riche:outil:gras')), findsNothing);
    expect(find.textContaining('Texte figé', findRichText: true), findsOneWidget);
  });

  testWidgets('une valeur posée de l’extérieur remplace le contenu', (t) async {
    Widget ed(String v) => _hote(EditeurTexteRiche(valeur: v, lectureSeule: true));
    await t.pumpWidget(ed(texteRicheDepuisTexte('Premier')));
    expect(find.textContaining('Premier', findRichText: true), findsOneWidget);
    await t.pumpWidget(ed(texteRicheDepuisTexte('Second')));
    await t.pump();
    expect(find.textContaining('Second', findRichText: true), findsOneWidget);
    expect(find.textContaining('Premier', findRichText: true), findsNothing);
  });

  testWidgets('un contenu qui n’est pas un document Delta (ancien texte brut) s’affiche tel quel, sans lever (25/11/2026)', (t) async {
    await t.pumpWidget(_hote(const EditeurTexteRiche(valeur: '{pas du json', lectureSeule: true)));
    expect(t.takeException(), isNull);
    await t.pumpWidget(_hote(const EditeurTexteRiche(valeur: 'Ancienne observation\nsur deux lignes', lectureSeule: true)));
    expect(t.takeException(), isNull);
    expect(find.textContaining('Ancienne observation', findRichText: true), findsOneWidget);
  });
}
