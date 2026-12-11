import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/impression/pdf.dart' show PolicesPdf, pdfTestPapier;
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';
import 'm14_aide.dart';

/// CONFIGURATION v2 (07/12/2026) : les écrans des chantiers 0 à 9 (nomenclatures, groupe de taxe, identité, natures fiscales, déclencheurs de rappel, règles versionnées,
/// tarifs, organisation, papier par format, opérateurs GSM). Les règles chiffrées sont au domaine (`packages/domaine/test/configuration_v2_test.dart`,
/// `nomenclatures_import_test.dart`, `groupe_taxe_prestation_test.dart`) ; ici, ce que l'écran montre et les commandes présentes.
void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  Future<void> onglet(WidgetTester t, String id) => toucherM14(t, find.byKey(Key('kit:onglet:$id')));

  casM14('chantier 0 : la CIM-10 s’importe depuis « Pathologies & morbidité », les tranches du ministère depuis la ventilation', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'm2-pathologies');
    expect(find.byKey(const Key('importer-pathologies-cim10')), findsOneWidget);
    await onglet(t, 'ventilation');
    expect(find.byKey(const Key('cs:importer-tranches')), findsOneWidget);
  });

  casM14('chantier 0 : BI-RADS — la graine ACR « à valider par le radiologue » se dit, se sème, et reste à valider', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-imagerie-catalogue');
    await onglet(t, 'birads');
    expect(find.byKey(const Key('birads:graine')), findsOneWidget);
    await toucherM14(t, find.byKey(const Key('birads:semer')));
    final f = m.collection(colCategoriesBirads).actives;
    expect(f.length, 2 * biradsGraineAcr.length);
    expect(f.every((x) => x['aValider'] == true), isTrue);
    expect(find.byKey(const Key('birads:semer')), findsNothing, reason: 'semée une fois');
  });

  casM14('chantier 1 et 6 : « Tarifs et prix » montre le groupe de taxe (vide : à régler par le comptable), le centre de coût, le remboursable et la révision par lot', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-tarifs');
    expect(find.text('GROUPE DE TAXE'), findsWidgets);
    expect(find.text('CENTRE DE COÛT'), findsWidgets);
    expect(find.text('REMBOURSABLE (M9)'), findsWidgets);
    expect(find.byKey(const Key('cft:revision-lot')), findsOneWidget);
    await toucherM14(t, find.byKey(const Key('cft:revision-lot')));
    expect(find.byKey(const Key('cft:revision-compte')), findsOneWidget);
  });

  casM14('chantier 2 : l’identité porte la mention d’activité, la BP, le n° d’employeur CNSS et l’aperçu du ticket 80 mm', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-branding');
    expect(find.text('Mention d’activité (sous la dénomination)'), findsOneWidget);
    expect(find.text('Boîte postale (BP)'), findsOneWidget);
    expect(find.text('Numéro d’employeur CNSS'), findsOneWidget);
    expect(find.byKey(const Key('cfa:branding:ticket')), findsOneWidget);
  });

  casM14('chantier 3 : les natures fiscales — avec MECeF, sans MECeF « Non fiscalisé », préfixe et compteur', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-natures-facture');
    await onglet(t, 'natures-fiscales');
    expect(find.byKey(const Key('cfa:natures-fiscales')), findsOneWidget);
    expect(find.text(mentionNonFiscalise), findsNWidgets(2));
    expect(find.text('Normalisée (FA)'), findsOneWidget);
  });

  casM14('chantier 4 : trois déclencheurs de rappel, le canal, et ce qui n’est pas branché', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-rappels');
    await onglet(t, 'declencheurs');
    for (final d in declencheursRappel) {
      expect(find.byKey(Key('rappels:declencheur:${d.code}')), findsOneWidget, reason: d.code);
    }
    expect(find.textContaining('la sage-femme'), findsWidgets);
  });

  casM14('chantier 5 : les règles versionnées se lisent dans les paramètres réels, avec leur statut, et se valident', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-regles');
    expect(find.byKey(const Key('cfg:regles-versionnees')), findsOneWidget);
    expect(find.byKey(const Key('regle:statut:recouvrement.seuilAutorisationPerte')), findsOneWidget);
    expect(find.byKey(const Key('regle:statut:$cleCotisationEvenements')), findsOneWidget);
    final valider = find.byKey(const Key('regle:valider:$cleCotisationEvenements'));
    expect(valider, findsOneWidget);
    await toucherM14(t, valider);
    // I (09/12/2026) : la validation demande un motif FACULTATIF, puis s'enregistre avec le rôle et la date.
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Valider').last);
    expect(m.collection(colValidationsParametres).actives.single['cle'], cleCotisationEvenements);
    expect(m.collection(colValidationsParametres).actives.single['valideRole'], isNotEmpty);
    expect(find.byKey(const Key('regle:valider:$cleCotisationEvenements')), findsNothing, reason: 'version validée : la commande disparaît');
  });

  casM14('chantier 7 : l’organisation désigne le chef du service, à une date', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-organisation');
    expect(find.text('CHEF DE SERVICE'), findsWidgets);
    expect(find.byWidgetPredicate((w) => w.key is ValueKey<String> && '${(w.key as ValueKey<String>).value}'.startsWith('org:chef:')), findsWidgets);
  });

  casM14('chantier 8 : le papier par format se lit, se règle, et s’imprime en test (PDF)', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-entetes');
    expect(find.byKey(const Key('cfa:papier-formats')), findsOneWidget);
    for (final f in formatsPapier.keys) {
      expect(find.byKey(Key('papier:test:$f')), findsOneWidget, reason: f);
      expect(find.byKey(Key('papier:regler:$f')), findsOneWidget, reason: f);
    }
    // Le PDF de test de chaque format (la même fabrique que le bouton « Test »).
    await t.runAsync(() async {
      final p = await PolicesPdf.charger();
      for (final f in formatsPapier.keys) {
        final octets = await pdfTestPapier(f, p, reglage: lireReglagePapier(f, 'filigrane=Essai'));
        expect(String.fromCharCodes(octets.take(4)), '%PDF', reason: f);
      }
    });
  });
}
