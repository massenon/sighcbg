// ESSAI DE PARCOURS (c) : L'AIDE DE L'ASSISTANT (Direction, 25/11/2026). La VRAIE coque du poste ouvre l'assistant (`sup-assistant`) ; les neuf fiches d'aide livrées sont
// chargées comme au démarrage (`chargerFichesAideRedigees`), toutes « Écrite, en attente de validation » (l'état « à valider » de l'écran des fiches). Parcours : l'assistant
// s'ouvre, TROUVE la fiche par sa question ou par un mot-clé, refuse de la citer tant qu'elle n'est pas validée (PAS_DE_FICHE nommé, avec le nombre de fiches en attente et le
// geste) ; validée, il la cite avec son validateur et sa date, et n'offre « Ouvrir l'écran » qu'à un profil qui voit cet écran. Rien n'est écrit au magasin par l'assistant.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/service_assistant.dart';
import 'package:sigh_poste/donnees/fiches_aide_redigees_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';

import '../aide_polices.dart';
import '../m14_aide.dart';

String _textes(WidgetTester t) => [for (final w in t.widgetList<Text>(find.byType(Text))) w.data ?? ''].join(' | ');

Future<void> _demander(WidgetTester t, String question) async {
  await t.enterText(find.byKey(const Key('assistant:champ')), question);
  await t.pump();
  await t.tap(find.byKey(const Key('assistant:envoyer')));
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(chargerPolices);
  setUp(() => ServiceAssistant.stockageDuPoste = StockageMemoire());
  tearDown(() {
    ServiceAssistant.stockageDuPoste = null;
    ToastsSigh.viderPourTests();
  });

  final validateur = gesteReserve(gesteFichesAideValider)!.rolesDefaut.first;
  final q99 = fichesAideAttendues.firstWhere((a) => a.numero == 99).question;

  Magasin magasin() {
    final m = magasinM14();
    m.collection(colFichesAide).remplacerContenu(const []);
    expect(chargerFichesAideRedigees(m), 9, reason: 'les neuf fiches livrées, posées comme au démarrage');
    return m;
  }

  String empreinteFiches(Magasin m) => jsonEncode(m.collection(colFichesAide).toutes);

  casM14('les neuf fiches « à valider » : l’écran des fiches les marque « Écrite, en attente de validation » ; l’assistant s’ouvre, trouve la fiche et REFUSE de la citer, nommément', (t) async {
    final m = magasin();
    await ouvrirM14(t, m, 'cfg-fiches-aide', role: validateur);
    expect(find.text('Écrite, en attente de validation'), findsNWidgets(9), reason: 'les neuf fiches sont marquées en attente de validation');
    expect(find.textContaining('9 rédigée(s), 0 validée(s)'), findsOneWidget);
    final avant = empreinteFiches(m);
    await t.pumpWidget(const SizedBox());
    await ouvrirM14(t, m, 'sup-assistant', role: validateur);
    expect(find.byKey(const Key('assistant:champ')), findsOneWidget, reason: 'l’assistant s’ouvre');
    for (final question in [q99, 'avoir facture']) {
      await _demander(t, question);
      final tx = _textes(t);
      expect(tx, contains('Pas de fiche validée'), reason: '« $question » : une fiche proposée n’est jamais citée');
      expect(tx, contains('fiche(s) correspondante(s) existent mais ne sont pas encore validées'), reason: 'la fiche est TROUVÉE, et son état est dit');
      expect(tx, contains('Geste :'), reason: 'le refus nomme son geste');
      expect(tx, isNot(contains('annule ou réduit une facture déjà émise')), reason: 'le contenu non validé n’est pas cité');
    }
    expect(empreinteFiches(m), avant, reason: 'l’assistant n’écrit rien');
  });

  casM14('fiche VALIDÉE : l’assistant la cite (validateur, date) et offre « Ouvrir l’écran » au profil qui voit l’écran cité ; un profil qui ne le voit pas n’a pas le lien', (t) async {
    final m = magasin();
    m.collection(colFichesAide).mettreAJour('FAI-Q99', {'statut': ficheAideValidee, 'validateurId': 'U-VAL', 'validePar': 'Valideur Fictif', 'valideLe': '2026-11-24'}, journaliser: false);
    await ouvrirM14(t, m, 'sup-assistant', role: validateur);
    await _demander(t, q99);
    final tx = _textes(t);
    expect(tx, contains('annule ou réduit une facture déjà émise'));
    expect(tx, contains('Fiche validée par Valideur Fictif le 24/11/2026'));
    final voitAvoirs = donneesNav.matrice.droit(validateur, 'm8-facture-avoir').voir;
    expect(find.byKey(const Key('assistant:source-m8-facture-avoir')), voitAvoirs ? findsOneWidget : findsNothing);
    // Un profil SANS l'écran des avoirs : la réponse ne lui ouvre pas un écran qu'il ne voit pas.
    final sansAvoirs = [for (final r in donneesNav.matrice.rolesBruts) '${r['id']}'].firstWhere((r) => !donneesNav.matrice.droit(r, 'm8-facture-avoir').voir && donneesNav.matrice.droit(r, 'sup-assistant').voir,
        orElse: () => '');
    if (sansAvoirs.isNotEmpty) {
      await t.pumpWidget(const SizedBox());
      await ouvrirM14(t, m, 'sup-assistant', role: sansAvoirs);
      await _demander(t, q99);
      expect(_textes(t), isNot(contains("Ouvrir l’écran : Factures d’avoir")));
      expect(find.byKey(const Key('assistant:source-m8-facture-avoir')), findsNothing, reason: '$sansAvoirs ne voit pas « Factures d’avoir » : aucun lien');
    }
  });
}
