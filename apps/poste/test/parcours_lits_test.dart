import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/jetons_shell.dart';
import 'package:sigh_poste/donnees/chambres_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/m3/hos_etat_lits_vue.dart';

import 'aide_polices.dart';
import 'hos_aide.dart';

/// L'ÉTAT DES LITS AU PLAN (Direction, 06/12/2026) : à nettoyer après une sortie, fin de bionettoyage, hors service ; une admission y est refusée en le nommant.
Magasin magasinEssai() => Magasin({
      'admissions': [for (final x in liste(carte(vecteurs['admissions'])['etatFinal'])) {...x}],
      'factures': const <Fiche>[],
      'audit': const <Fiche>[],
    }, 'POSTE');

/// Un lit libre du plan (aucune admission en cours).
String litLibre(Magasin m) {
  ChambresPoste.assurer(m);
  hosPoserChambres(ChambresPoste.lire(m));
  return hosTousLits().map((l) => l.label).firstWhere((l) => ChambresPoste.occupant(m, l) == null);
}

Color? couleurDuPoint(WidgetTester t, String lit) => (t.widget<Container>(find.byKey(Key('plan:point:$lit'))).decoration as BoxDecoration).color;

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  testWidgets('un lit à nettoyer se lit au plan, refuse l\'admission, et se rend par « Fin de bionettoyage »', (t) async {
    final m = magasinEssai();
    final lit = litLibre(m);
    final fiche = ficheDuLit(m, lit)!;
    expect(refusLitNonDisponible(m, lit), isNull);
    m.collection(ChambresPoste.colLits).mettreAJour(fiche['id'], hosPatchLitANettoyer(fiche, 'agent', horlogeEssai, admissionId: 'ADM-X'));
    expect(refusLitNonDisponible(m, lit), contains('LIT_A_NETTOYER'));
    await ouvrir(t, m, 'm3-plan-lits');
    expect(couleurDuPoint(t, lit), JetonsShell.info500);
    await toucher(t, find.byKey(Key('plan:lit:$lit')));
    expect(find.byKey(const Key('plan:etat-lit')), findsOneWidget);
    expect(find.widgetWithText(BoutonSigh, 'Créer une admission'), findsNothing, reason: 'commande ABSENTE sur un lit à nettoyer');
    await toucher(t, find.byKey(const Key('lit:fin-bionettoyage')));
    final apres = ficheDuLit(m, lit)!;
    expect(apres['etat'], hosLitDisponible);
    expect(apres['nettoyePar'], isNotNull);
    expect(refusLitNonDisponible(m, lit), isNull);
    expect(couleurDuPoint(t, lit), JetonsShell.success500);
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('mettre hors service exige un motif ; le lit hors service se remet en service, à nettoyer', (t) async {
    final m = magasinEssai();
    final lit = litLibre(m);
    await ouvrir(t, m, 'm3-plan-lits');
    await toucher(t, find.byKey(Key('plan:lit:$lit')));
    await toucher(t, find.byKey(const Key('lit:hors-service')));
    await t.enterText(find.descendant(of: find.byKey(const Key('kit:champ:motif')), matching: find.byType(TextField)), 'sommier cassé');
    await t.pump();
    await toucher(t, find.widgetWithText(BoutonSigh, 'Mettre hors service').last);
    expect(ficheDuLit(m, lit)!['etat'], hosLitHorsService);
    expect(ficheDuLit(m, lit)!['horsServiceMotif'], 'sommier cassé');
    expect(refusLitNonDisponible(m, lit), contains('LIT_HORS_SERVICE'));
    expect(couleurDuPoint(t, lit), JetonsShell.slate400);
    ToastsSigh.viderPourTests();
    await t.pump();
    await toucher(t, find.byKey(Key('plan:lit:$lit')));
    expect(find.byKey(const Key('lit:hors-service')), findsNothing);
    await toucher(t, find.byKey(const Key('lit:remettre-en-service')));
    expect(ficheDuLit(m, lit)!['etat'], hosLitANettoyer);
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('profil en lecture seule : aucun geste sur l\'état du lit', (t) async {
    final m = magasinEssai();
    final lit = litLibre(m);
    await ouvrir(t, m, 'm3-plan-lits', role: 'direction');
    await toucher(t, find.byKey(Key('plan:lit:$lit')));
    expect(find.byKey(const Key('lit:hors-service')), findsNothing);
    await t.pump(const Duration(seconds: 10));
  });
}
