import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/tarifs_poste.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';
import 'aide_prix.dart';
import 'm14_aide.dart';

/// « Tarifs et prix » : valider un prix PROVISOIRE (valeur d'attente), avec le SECTEUR obligatoire (Direction, 20/11/2026). Le jeu livré ne porte plus AUCUN prix (21/11/2026) : le test
/// pose lui-même des prix provisoires (import d'une grille) sur une prestation liée à un acte (MG01 : commande de sa famille) et sur une prestation sans acte (ABCG : « Valider le prix provisoire »).
Future<void> chercher(WidgetTester t, String texte) async {
  await t.enterText(find.byKey(const Key('kit:tableau-recherche')).first, texte);
  await t.pump(const Duration(milliseconds: 500));
}

Magasin jeuLivre() {
  final m = Magasin.depuisDossier(Magasin.collectionsDuJeu, 'assets/donnees/jeu');
  semerPrix(m, {'ABCG': 4000, 'MG01': 5000}, assure: {'MG01': 3000});
  // MG01 est un acte : sa fiche de lecture porte le marquage « tarif d'attente » que la commande de sa famille valide.
  final acte = m.collection('actes').actives.firstWhere((a) => a['code'] == 'MG01');
  m.collection('actes').remplacerContenu([for (final a in m.collection('actes').toutes) a['id'] == acte['id'] ? {...a, 'prix': 5000, 'tarifProvisoire': true} : a]);
  return m;
}

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  for (final code in ['ABCG']) {
    casM14('« Valider » un prix provisoire ($code) : secteur et motif exigés, le prix cesse d\'être provisoire', (t) async {
      final m = jeuLivre();
      await ouvrirM14(t, m, 'cfg-tarifs', role: 'admin');
      await chercher(t, code);
      final bouton = find.byKey(Key('cft:valider:$code'));
      expect(bouton, findsOneWidget, reason: 'la commande « Valider » est sur la ligne d\'un prix provisoire');
      expect(TarifsPoste.lire(m).instantane(TarifsPoste.lire(m).parCode[code]!, '2026-11-20')!.provisoire, isTrue);
      await toucherM14(t, bouton);
      expect(find.text('Valider le prix provisoire'), findsWidgets);
      expect(find.byKey(const Key('kit:champ:secteur')), findsOneWidget, reason: 'le secteur est un champ de la validation');
      // Sans motif : refus visible, rien n'est validé.
      await toucherM14(t, find.byKey(Key('cft:valider-provisoire:$code')));
      expect(find.text('Renseignez le secteur et le motif.'), findsOneWidget, reason: 'un refus se dit à l\'écran');
      expect(TarifsPoste.lire(m).instantane(TarifsPoste.lire(m).parCode[code]!, '2026-11-20')!.provisoire, isTrue);
      // Secteur choisi + motif : validé.
      await choisirM14(t, 'secteur', 'Médecine générale');
      await saisir(t, 'motif', 'Grille reçue de la Direction');
      await toucherM14(t, find.byKey(Key('cft:valider-provisoire:$code')));
      final h = TarifsPoste.lire(m);
      expect(h.instantane(h.parCode[code]!, '2026-11-20')!.provisoire, isFalse, reason: 'le Oui lève le marquage « tarif d\'attente »');
      expect(h.parCode[code]!['secteur'], 'Médecine générale');
      expect(find.textContaining('n’est plus provisoire'), findsOneWidget);
    });
  }

  casM14('une prestation liée à un acte garde la commande « Valider » de sa famille', (t) async {
    final m = jeuLivre();
    await ouvrirM14(t, m, 'cfg-tarifs', role: 'admin');
    await chercher(t, 'MG01');
    expect(find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('val:valider:actes:')), findsOneWidget);
  });

  casM14('le champ « Secteur » est aussi obligatoire dans « Proposer un changement » et pré-rempli', (t) async {
    final m = jeuLivre();
    await ouvrirM14(t, m, 'cfg-tarifs', role: 'admin');
    await chercher(t, 'MG01');
    await toucherM14(t, find.byTooltip('Proposer un changement').first);
    expect(find.byKey(const Key('kit:champ:secteur')), findsOneWidget);
    expect(find.text('Médecine générale'), findsWidgets, reason: 'le secteur de la prestation est pré-rempli');
  });

  casM14('un profil qui ne décide pas les prix n\'a pas la commande « Valider » sur la ligne', (t) async {
    final m = jeuLivre();
    await ouvrirM14(t, m, 'cfg-tarifs', role: 'comptable');
    await chercher(t, 'MG01');
    expect(find.byKey(const Key('cft:valider:MG01')), findsNothing);
  });
}
