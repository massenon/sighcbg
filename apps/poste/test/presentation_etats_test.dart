import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/session_caisse_poste.dart';
import 'package:sigh_poste/impression/apercu.dart';
import 'package:sigh_poste/impression/pdf.dart';
import 'package:sigh_poste/impression/piece.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';
import 'm14_aide.dart';

/// DOSSIER DE PRÉSENTATION DES ÉTATS IMPRIMÉS (Direction, 06/12/2026) : ouvre chaque écran du manifeste sur les données FICTIVES de test (`test/fixtures/jeu_reference`),
/// touche le premier « Imprimer… » d'une ligne (pièce complète de la fiche) et écrit la pièce en PDF, avec un sommaire. Aucune donnée réelle.
/// Sur demande seulement : `SIGH_ETATS=<dossier> flutter test test/presentation_etats_test.dart`.
final String _sortie = Platform.environment['SIGH_ETATS'] ?? '';

String _propre(String s) => s.replaceAll(RegExp(r'[\\/:*?"<>|’]'), '-').replaceAll(RegExp(r'\s+'), ' ').trim();

void main() {
  setUpAll(chargerPolices);
  setUpAll(() => SessionCaissePoste.desactiveEnEssai = true);

  testWidgets('présentation des états imprimés : une pièce par écran qui en imprime une', (t) async {
    final manifeste = (jsonDecode(File('../../packages/referentiels/data/manifeste.json').readAsStringSync()) as Map)['ecrans'] as List;
    final ecrans = [for (final e in manifeste) if ((e as Map)['hub'] != true) (id: '${e['id']}', titre: '${e['label'] ?? e['id']}')];
    final captures = <({String ecran, String titreEcran, PieceA4 piece})>[];
    final sansEtat = <String>[];
    final echecs = <String>[];
    var courant = ecrans.first;
    temoinApercu = (p) => captures.add((ecran: courant.id, titreEcran: courant.titre, piece: p));
    addTearDown(() => temoinApercu = null);
    final erreurOrigine = FlutterError.onError;
    for (final e in ecrans) {
      courant = e;
      final avant = captures.length;
      try {
        FlutterError.onError = (_) {};
        final m = Magasin.depuisDossier(Magasin.collectionsDuJeu, 'test/fixtures/jeu_reference');
        await ouvrirM14(t, m, e.id, donnees: donneesLectureSeule('admin', e.id));
        final boutons = find.byWidgetPredicate((w) =>
            (w is BoutonIcone && w.libelle.startsWith('Imprimer') && w.onPressed != null) ||
            (w is BoutonSigh && (w.libelle == 'Imprimer' || w.libelle.startsWith('Imprimer l')) && w.onPressed != null));
        if (boutons.evaluate().isEmpty) {
          sansEtat.add(e.id);
          continue;
        }
        await t.ensureVisible(boutons.first);
        await t.pump();
        await t.tap(boutons.first, warnIfMissed: false);
        for (var i = 0; i < 4; i++) {
          await t.pump(const Duration(milliseconds: 150));
        }
        if (captures.length == avant) sansEtat.add(e.id);
      } catch (x) {
        echecs.add('${e.id} : ${'$x'.split('\n').first}');
      } finally {
        FlutterError.onError = erreurOrigine;
      }
    }
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
    if (_sortie.isEmpty) return;
    await t.runAsync(() async {
      final dossier = Directory(_sortie)..createSync(recursive: true);
      final polices = await PolicesPdf.charger();
      final sommaire = StringBuffer('# États imprimés — présentation\n\nDonnées FICTIVES de test. Une pièce par écran qui imprime une fiche.\n\n| N° | Écran | Pièce | Signatures (intitulé — nom) | Fichier |\n|---|---|---|---|---|\n');
      final interdits = <String>[];
      var n = 0;
      for (final c in captures) {
        n++;
        final nom = '${n.toString().padLeft(3, '0')} - ${_propre(c.ecran)} - ${_propre(c.piece.titre)}';
        final nomCourt = nom.length > 120 ? nom.substring(0, 120) : nom;
        try {
          File('${dossier.path}/$nomCourt.pdf').writeAsBytesSync(await pdfA4(c.piece, polices));
          final sig = c.piece.signatures.map((x) => '${x.role} — ${(x.nom ?? '').trim().isEmpty ? '(à signer à la main)' : x.nom}').join(' ; ');
          sommaire.writeln('| $n | ${c.titreEcran} (`${c.ecran}`) | ${c.piece.titre} | ${sig.isEmpty ? '—' : sig} | $nomCourt.pdf |');
          final textes = [...c.piece.textesImprimes, for (final x in c.piece.signatures) x.role].join(' ');
          if (RegExp(r'\bDAF\b').hasMatch(textes) || RegExp(r'Secrétaire Médical', caseSensitive: false).hasMatch(textes)) interdits.add(nomCourt);
        } catch (x) {
          echecs.add('${c.ecran} (PDF) : ${'$x'.split('\n').first}');
        }
      }
      sommaire.writeln('\n## Contrôle : « DAF » ou « Secrétaire Médical » imprimés\n\n${interdits.isEmpty ? 'Aucun.' : interdits.map((x) => '- $x').join('\n')}\n');
      sommaire.writeln('\n## Écrans sans pièce imprimable par fiche (${sansEtat.length})\n\n${sansEtat.join(', ')}\n');
      if (echecs.isNotEmpty) sommaire.writeln('## Non produits (${echecs.length})\n\n${echecs.map((x) => '- $x').join('\n')}\n');
      File('${dossier.path}/SOMMAIRE.md').writeAsStringSync(sommaire.toString());
    });
    // ignore: avoid_print
    print('ÉTATS : ${captures.length} pièces, ${sansEtat.length} écrans sans pièce, ${echecs.length} échecs');
  }, timeout: const Timeout(Duration(minutes: 60)));
}
