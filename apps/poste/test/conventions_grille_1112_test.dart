import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';
import 'm9_aide.dart';

/// Corrections du 11/12/2026 (Conventions & garanties) : sans barème de référence sur le poste, la grille se saisit ligne à ligne (le bouton n'affichait
/// qu'un avertissement) ; la modale « Exclusions et accords » lit le catalogue à jour (actes, analyses, certificats et attestations, produits).
void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  cas('sans barème : « Saisir la grille » ouvre la saisie ligne à ligne et pose les garanties saisies', (t) async {
    final m = magasin();
    m.referentiels.remove('garanties');
    await ouvrir(t, m, 'm9-conventions');
    await toucher(t, find.text('CNSS Borgou').first);
    await t.pumpAndSettle();
    expect(find.text('Saisir la grille depuis le barème de référence'), findsNothing);
    await toucher(t, find.widgetWithText(BoutonSigh, 'Saisir la grille'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('conventions:grille-libre')), findsOneWidget);
    expect(find.textContaining('Aucun barème de référence n’est installé sur ce poste'), findsOneWidget);
    final champs = t.widgetList(find.byWidgetPredicate((w) => w.key is ValueKey<String> && '${(w.key as ValueKey<String>).value}'.startsWith('kit:champ:fam_taux_'))).toList();
    expect(champs, isNotEmpty);
    final premier = '${(champs.first.key as ValueKey<String>).value}'.substring('kit:champ:'.length);
    await saisir(t, premier, '80');
    await toucher(t, find.byKey(const Key('conventions:grille-libre:enregistrer')));
    await t.pumpAndSettle();
    final posees = m.collection('garanties').actives.where((g) => g['souscripteurId'] == 'SOU006').toList();
    expect(posees.length, 1);
    expect(posees.single['taux'], 80);
    expect(posees.single['categorie'], premier.substring('fam_taux_'.length));
  });

  cas('sans barème et sans taux : rien n’est écrit, le refus est dit', (t) async {
    final m = magasin();
    m.referentiels.remove('garanties');
    await ouvrir(t, m, 'm9-conventions');
    await toucher(t, find.text('CNSS Borgou').first);
    await t.pumpAndSettle();
    await toucher(t, find.widgetWithText(BoutonSigh, 'Nouvelle version de la grille'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('conventions:grille-libre')), findsOneWidget);
    await toucher(t, find.byKey(const Key('conventions:grille-libre:enregistrer')));
    await t.pumpAndSettle();
    expect(find.text('Aucun taux saisi : la grille n’est pas enregistrée.'), findsOneWidget);
    expect(m.collection('garanties').actives.where((g) => g['souscripteurId'] == 'SOU006'), isEmpty);
  });

  cas('exclusions et accords : produits, analyses, certificats et accords se choisissent au catalogue', (t) async {
    final m = magasin();
    m.referentiels.remove('garanties');
    await ouvrir(t, m, 'm9-conventions');
    await toucher(t, find.text('CNSS Borgou').first);
    await t.pumpAndSettle();
    await toucher(t, find.widgetWithText(BoutonSigh, 'Modifier').last);
    await t.pumpAndSettle();
    for (final nom in ['actesExclus', 'analysesExclues', 'certificatsExclus', 'produitsExclus', 'accordPrealable']) {
      expect(find.byKey(Key('kit:champ:$nom')), findsOneWidget, reason: nom);
    }
    final produit = m.collection('produits').actives.first;
    await choisir(t, 'produitsExclus', '${produit['designation']}');
    await t.tapAt(const Offset(5, 5));
    await t.pumpAndSettle();
    await toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer'));
    await t.pumpAndSettle();
    final s = m.collection('souscripteurs').parId('SOU006')!;
    expect(s['produitsExclus'], contains('${produit['designation']}'));
  });
}
