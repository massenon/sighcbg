import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/kit/kit.dart';

/// Saisie dans un champ passé à l'ÉDITEUR RICHE (audit du 25/11/2026) : il n'y a plus de `TextField`, la valeur se pose au contrôleur du formulaire (un texte simple y est accepté et
/// converti sans perte). Rend `false` quand le champ [nom] n'est pas un champ riche (l'appelant tape alors dans son `TextField`).
Future<bool> poserSiRiche(WidgetTester t, String nom, String valeur) async {
  final riche = find.byKey(Key('kit:champ:$nom:riche'));
  if (riche.evaluate().isEmpty) return false;
  final form = find.ancestor(of: riche.last, matching: find.byType(FormulaireSigh));
  t.widget<FormulaireSigh>(form.first).controleur.poser(nom, valeur);
  await t.pump();
  return true;
}
