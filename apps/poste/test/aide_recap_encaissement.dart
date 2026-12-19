// LE RÉCAPITULATIF AVANT ENCAISSEMENT (Direction, 08/12/2026) : « Enregistrer et encaisser » ouvre une fenêtre de récapitulatif ; l'encaissement part de « Confirmer
// l'encaissement ». Les essais qui touchent « Enregistrer et encaisser » pour émettre une facture confirment ici, une fois, quand la fenêtre est ouverte (sans fenêtre —
// aucune prestation — rien ne se passe, comme avant).
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Après un toucher sur [touche] : si c'était « Enregistrer et encaisser » et que la fenêtre du récapitulatif est ouverte, confirmer l'encaissement.
Future<void> confirmerRecapSiOuvert(WidgetTester t, Finder touche) async {
  if (!touche.toString().contains('Enregistrer et encaisser')) return;
  await t.pump(const Duration(milliseconds: 300));
  final confirmer = find.byKey(const Key('recap:confirmer'));
  if (confirmer.evaluate().isEmpty) return;
  await t.tap(confirmer);
  await t.pump(const Duration(milliseconds: 300));
}

/// Utilisateur, 09/12/2026 : « Régler en plusieurs modes », « Facture pro-forma » et « Ticket de caisse » ne sont plus au bloc « Actions » de la facturation, mais DANS la
/// fenêtre du récapitulatif. Ouvre la fenêtre (« Enregistrer et encaisser », sans confirmer), puis touche la commande [cle] (`recap:plusieurs-modes`, `recap:proforma`,
/// `recap:ticket`).
Future<void> toucherDepuisRecap(WidgetTester t, String cle) async {
  final ouvrir = find.byKey(const Key('facturation:enregistrer-encaisser'));
  await t.ensureVisible(ouvrir);
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
  await t.tap(ouvrir);
  await t.pump(const Duration(milliseconds: 300));
  await t.tap(find.byKey(Key(cle)));
  for (var i = 0; i < 3; i++) {
    await t.pump(const Duration(milliseconds: 150));
  }
}
