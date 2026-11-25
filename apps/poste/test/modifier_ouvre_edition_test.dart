import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';
import 'm14_aide.dart';

/// CLIQUET DU 25/11/2026 (Direction : « Modifier » ouvrait la modale de création « Nouvelle prestation »). Pour CHAQUE écran du ruban qui porte une commande « Modifier… » dans un tableau :
///  1. « Modifier » ouvre une modale d'ÉDITION : son titre n'est pas un titre de création (« Nouveau… », « Nouvelle… ») ni celui que la commande de création de l'écran ouvre ;
///  2. quand la modale est un formulaire du kit, ses champs sont PRÉREMPLIS par la ligne (au moins une valeur non vide) ;
///  3. un champ TEXTE RICHE présent dans la modale de création l'est aussi dans la modale d'édition (sauf écart nommé ci-dessous) ;
///  4. dans le code source, aucun champ `TypeChamp.texteRiche` n'est réservé à la création (`if (e == null)` / `if (existante == null)` juste au-dessus).
///
/// Les rôles : `admin` puis `direction` (le premier qui voit une commande « Modifier » sur l'écran). Un écran sans ligne ou sans commande « Modifier » pour ces rôles n'est pas jugé ici.

/// Écarts NOMMÉS au point 3 (champ riche de création absent de l'édition), avec leur raison. Vide au 25/11/2026.
const ecartsRicheCreationSeule = <String, String>{};

final _titreCreation = RegExp(r'^(Nouveau|Nouvelle|Créer|Ajouter)\b');

Set<String> _champsRiches(WidgetTester t) {
  final f = find.byType(FormulaireSigh);
  if (f.evaluate().isEmpty) return const {};
  final ctl = t.widget<FormulaireSigh>(f.last).controleur;
  return {for (final c in ctl.champs) if (c.type == TypeChamp.texteRiche && ctl.visible(c)) c.nom};
}

String? _titre(WidgetTester t) {
  final f = find.byKey(const Key('kit:modale-titre'));
  return f.evaluate().isEmpty ? null : t.widget<Text>(f.last).data;
}

Future<void> _fermer(WidgetTester t) async {
  final annuler = find.widgetWithText(BoutonSigh, 'Annuler');
  if (annuler.evaluate().isNotEmpty) {
    await t.tap(annuler.last, warnIfMissed: false);
  } else {
    Navigator.of(t.element(find.byKey(const Key('kit:modale-titre')).last), rootNavigator: true).pop();
  }
  await t.pump(const Duration(milliseconds: 400));
}

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  test('source : aucun champ texte riche réservé à la création', () {
    final fautifs = <String>[];
    final garde = RegExp(r'if\s*\(\s*(e|existante|ex|ligne|f)\s*==\s*null\s*\)\s*\n?\s*(const\s+)?ChampDef\([^;]*?TypeChamp\.texteRiche', multiLine: true);
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final s = f.readAsStringSync();
      for (final m in garde.allMatches(s)) {
        if (m.group(0)!.length < 600) fautifs.add('${f.path} : ${s.substring(0, m.start).split('\n').length}');
      }
    }
    expect(fautifs, isEmpty, reason: 'un champ riche se rend en création ET en édition (Direction, 25/11/2026)');
  });

  final ids = <String>{
    for (final r in donneesNav.manifeste.rangees) ...r.ecrans,
    'm2-tarifs-consultation',
  }.toList()
    ..sort();
  late Magasin m;
  setUpAll(() => m = magasinM14());

  for (final id in ids) {
    testWidgets('« Modifier » ouvre une modale d’édition préremplie : $id', (t) async {
      for (final role in const ['admin', 'direction']) {
        await ouvrirM14(t, m, id, role: role);
        final modifier = find.byWidgetPredicate((w) => w is BoutonIcone && w.libelle.startsWith('Modifier'));
        if (modifier.evaluate().isEmpty) continue;
        // La modale de CRÉATION de l'écran, quand il en a une (titre et champs riches).
        String? titreCreation;
        var richesCreation = <String>{};
        final nouveau = find.byWidgetPredicate((w) => w is BoutonSigh && _titreCreation.hasMatch(w.libelle) && w.onPressed != null);
        if (nouveau.evaluate().isNotEmpty) {
          await t.tap(nouveau.first, warnIfMissed: false);
          await t.pump(const Duration(milliseconds: 400));
          titreCreation = _titre(t);
          if (titreCreation != null) {
            richesCreation = _champsRiches(t);
            await _fermer(t);
          } else {
            // La création a mené à un autre écran : on rouvre celui-ci.
            await ouvrirM14(t, m, id, role: role);
          }
        }
        // CHAQUE commande « Modifier… » distincte de la première ligne (« Modifier », « Modifier le prix »…), l'écran rouvert entre deux.
        final libelles = <String>{
          for (final e in find.byWidgetPredicate((w) => w is BoutonIcone && w.libelle.startsWith('Modifier')).evaluate()) (e.widget as BoutonIcone).libelle,
        };
        var premier = true;
        for (final libelle in libelles) {
          if (!premier) await ouvrirM14(t, m, id, role: role);
          premier = false;
          final bouton = find.byWidgetPredicate((w) => w is BoutonIcone && w.libelle == libelle);
          if (bouton.evaluate().isEmpty) continue;
          await t.ensureVisible(bouton.first);
          await t.pump();
          await t.tap(bouton.first, warnIfMissed: false);
          await t.pump(const Duration(milliseconds: 400));
          final titre = _titre(t);
          if (titre == null) continue; // « Modifier » ouvre un écran de saisie complet ou un tiroir : hors de ce cliquet.
          expect(_titreCreation.hasMatch(titre), isFalse, reason: '$id ($role) : « $libelle » ouvre « $titre », un titre de création');
          if (titreCreation != null && titreCreation.isNotEmpty) {
            expect(titre == titreCreation, isFalse, reason: '$id ($role) : « $libelle » ouvre la modale de création « $titreCreation »');
          }
          final form = find.byType(FormulaireSigh);
          if (form.evaluate().isEmpty) continue;
          final ctl = t.widget<FormulaireSigh>(form.last).controleur;
          final remplis = [
            for (final c in ctl.champs)
              if (c.type != TypeChamp.section && c.type != TypeChamp.case_ && ctl[c.nom] != null && '${ctl[c.nom]}'.isNotEmpty && '${ctl[c.nom]}' != '[]') c.nom
          ];
          expect(remplis, isNotEmpty, reason: '$id ($role) : la modale d’édition « $titre » n’est pas préremplie');
          // Le champ riche de la création se retrouve dans la modale d'ÉDITION de la fiche (la commande « Modifier » elle-même, pas « Modifier le prix »).
          if (libelle == 'Modifier' && !ecartsRicheCreationSeule.containsKey(id)) {
            final manquants = richesCreation.difference(_champsRiches(t));
            expect(manquants, isEmpty, reason: '$id ($role) : champ(s) riche(s) de la création absent(s) de l’édition : $manquants');
          }
        }
        break;
      }
      await t.pump(const Duration(seconds: 10));
    });
  }
}
