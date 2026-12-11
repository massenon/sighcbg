import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/impression/apercu.dart' show temoinApercu;
import 'package:sigh_poste/impression/piece.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/modules/m2/cs_fiche.dart' show EditeurMedicamentsCs, EditeurMedicamentsCsState, valeurLigneLibreCs;

import 'aide_polices.dart';

/// NOUVELLE ORDONNANCE (Direction, 08/12/2026) : la carte « Rappels de facturation » et l'aide du catalogue ont disparu ; la « Ligne libre » (à la charge du patient) est
/// imprimée mais ni facturée, ni envoyée en caisse, ni déstockée ; « Prescrire et transmettre » ouvre d'abord un RÉCAPITULATIF, et la transmission n'a lieu qu'à la confirmation.
final donnees = DonneesNavigation.depuisDossier();
final jour = DateTime(2026, 12, 8, 10);

Future<void> ouvrir(WidgetTester t, Magasin m) async {
  t.view.physicalSize = const Size(1440, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(
      key: UniqueKey(),
      donnees: donnees,
      config: const ConfigPoste(mode: ModePoste.fileul, role: 'admin'),
      ecranInitial: 'm2-ordonnance-nouvelle',
      magasin: m,
      horloge: () => jour));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> pause(WidgetTester t) async {
  for (var i = 0; i < 5; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// Amène le bouton à l'écran (le formulaire défile), puis le touche.
Future<void> toucher(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pump(const Duration(milliseconds: 100));
  await t.tap(f);
}

ControleurFormulaire entete(WidgetTester t) => t.widget<FormulaireSigh>(find.byType(FormulaireSigh).first).controleur;
ControleurFormulaire ligne(WidgetTester t) =>
    t.widget<FormulaireSigh>(find.descendant(of: find.byKey(const Key('prescription-medicaments')), matching: find.byType(FormulaireSigh)).first).controleur;

/// Un patient sans allergie déclarée, un prescripteur, une ligne libre.
String remplir(WidgetTester t, Magasin m) {
  final e = entete(t);
  final codes = {for (final o in e.champs.firstWhere((c) => c.nom == 'patientCode').options) o.valeur};
  final pt = m.collection('patients').actives.firstWhere((p) => codes.contains(p['code']) && patAllergiesDuPatient(p).isEmpty);
  e.poser('patientCode', pt['code']);
  e.poser('medecin', e.champs.firstWhere((c) => c.nom == 'medecin').options.first.valeur);
  final l = ligne(t);
  l.poser('produitId', valeurLigneLibreCs);
  l.poser('nomLibre', 'Vitamine C');
  l.poser('dosage', '500 mg');
  l.poser('posologie', '1 cp par jour');
  return '${pt['code']}';
}

void main() {
  // Les vraies polices : la feuille A4 de l'aperçu (« Imprimer ») est mise en page comme à l'écran.
  setUpAll(chargerPolices);

  testWidgets('les rappels et l’aide du catalogue ont disparu de l’écran', (t) async {
    final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
    await ouvrir(t, m);
    expect(find.text('Rappels de facturation'), findsNothing);
    expect(find.textContaining('facturés au prix d’achat'), findsNothing);
    expect(find.textContaining('seul l’encaissement les libère, ligne par ligne'), findsNothing);
    expect(find.textContaining('carte est valide à la date de facturation'), findsNothing);
    expect(find.textContaining('Catalogue de la pharmacie'), findsNothing);
    expect(find.textContaining('Base MECeF'), findsNothing);
  });

  testWidgets('ligne libre : « Modifier » revient sans perte, « Imprimer » la porte, « Confirmer » seul transmet, sans facture ni stock', (t) async {
    final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
    await ouvrir(t, m);
    final code = remplir(t, m);
    await pause(t);
    expect(find.byKey(const Key('cs:ligne-libre-mention')), findsOneWidget, reason: 'la ligne libre se dit « à la charge du patient » à l’écran');
    final ordAvant = m.collection('ordonnances').toutes.length;
    final facAvant = m.collection('factures').toutes.length;
    final mvtAvant = m.collection('mouvements').toutes.length;
    final tacAvant = m.collection('taches').toutes.length;

    await toucher(t, find.widgetWithText(BoutonSigh, 'Prescrire et transmettre').last);
    await pause(t);
    expect(find.byKey(const Key('ord:recap')), findsOneWidget);
    for (final b in ['Annuler', 'Imprimer', 'Confirmer et transmettre']) {
      expect(find.widgetWithText(BoutonSigh, b), findsOneWidget, reason: b);
    }
    // 08/12/2026 : « Annuler » est celui de la fenêtre seule (retour au formulaire) ; abandonner est un bouton à part du formulaire.
    expect(find.widgetWithText(BoutonSigh, 'Modifier'), findsNothing);
    expect(find.byKey(const Key('ord:abandonner')), findsOneWidget);
    expect(find.byKey(const Key('ord:recap-libre')), findsOneWidget);
    expect(find.text(csMentionChargePatient), findsWidgets);
    expect(m.collection('ordonnances').toutes.length, ordAvant, reason: 'rien n’est transmis avant la confirmation');

    // Imprimer : l'ordonnance (projet) porte la ligne libre, marquée, et le nom du prescripteur sous la signature.
    PieceA4? piece;
    temoinApercu = (p) => piece = p;
    addTearDown(() => temoinApercu = null);
    await toucher(t, find.widgetWithText(BoutonSigh, 'Imprimer'));
    await pause(t);
    expect(piece, isNotNull);
    final cellules = [
      for (final b in piece!.blocs.whereType<BlocTableau>())
        for (final l in b.tableau.lignes) '${b.tableau.colonnes.first.valeur(l)}'
    ];
    expect(cellules, contains('Vitamine C 500 mg ($csMentionChargePatient)'));
    expect(piece!.signatures.first.nom, entete(t)['medecin']);
    await toucher(t, find.widgetWithText(BoutonSigh, 'Fermer').last);
    await pause(t);

    // Annuler : la fenêtre se ferme, retour au formulaire, rien de perdu ni transmis.
    await toucher(t, find.widgetWithText(BoutonSigh, 'Annuler'));
    await pause(t);
    expect(find.byKey(const Key('ord:recap')), findsNothing);
    expect(ligne(t)['nomLibre'], 'Vitamine C');
    expect(m.collection('ordonnances').toutes.length, ordAvant);

    // Confirmer et transmettre : l'ordonnance naît, sans facture, sans tâche, sans mouvement de stock.
    await toucher(t, find.widgetWithText(BoutonSigh, 'Prescrire et transmettre').last);
    await pause(t);
    await toucher(t, find.widgetWithText(BoutonSigh, 'Confirmer et transmettre'));
    await pause(t);
    expect(m.collection('ordonnances').toutes.length, ordAvant + 1);
    final ord = m.collection('ordonnances').toutes.singleWhere((o) => o['medicamentsLibres'] != null);
    expect(ord['patientCode'], code);
    expect((ord['medicaments'] as List), isEmpty);
    final libres = (ord['medicamentsLibres'] as List).cast<Map>();
    expect(libres.single['nom'], 'Vitamine C');
    expect(libres.single['aLaChargeDuPatient'], isTrue);
    expect(ord['statutPaiement'], 'sans_objet');
    expect(ord['factureId'], isNull);
    expect(m.collection('factures').toutes.length, facAvant, reason: 'ni facturée, ni envoyée en caisse');
    expect(m.collection('taches').toutes.length, tacAvant);
    expect(m.collection('mouvements').toutes.length, mvtAvant, reason: 'jamais déstockée');
    await t.pump(const Duration(seconds: 13)); // le toast de transmission s'efface
  });

  testWidgets('« Abandonner l’ordonnance » demande confirmation ; « Continuer la saisie » garde tout ; la phrase des tâches d’aval n’est plus affichée', (t) async {
    final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
    await ouvrir(t, m);
    remplir(t, m);
    await pause(t);
    expect(find.textContaining('naissent bloquées'), findsNothing);
    final ordAvant = m.collection('ordonnances').toutes.length;
    await toucher(t, find.byKey(const Key('ord:abandonner')));
    await pause(t);
    expect(find.text('Abandonner l’ordonnance ?'), findsOneWidget);
    await toucher(t, find.widgetWithText(BoutonSigh, 'Continuer la saisie'));
    await pause(t);
    expect(ligne(t)['nomLibre'], 'Vitamine C', reason: 'rien n’est perdu');
    expect(m.collection('ordonnances').toutes.length, ordAvant);
  });

  testWidgets('ligne libre avec un médicament du catalogue : seul le catalogue est facturé', (t) async {
    final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
    await ouvrir(t, m);
    remplir(t, m);
    final editeur = t.state<EditeurMedicamentsCsState>(find.byType(EditeurMedicamentsCs));
    editeur.ajouter();
    await pause(t);
    final lignes = find.descendant(of: find.byKey(const Key('prescription-medicaments')), matching: find.byType(FormulaireSigh));
    final l2 = t.widget<FormulaireSigh>(lignes.at(1)).controleur;
    final pr = l2.champs.firstWhere((c) => c.nom == 'produitId').options.firstWhere((o) {
      if (o.valeur == valeurLigneLibreCs) return false;
      final p = m.collection('produits').parId(o.valeur);
      return p != null && nombreOuZero(p['prixAchat']) > 0;
    });
    l2.poser('produitId', pr.valeur);
    l2.poser('quantite', '2');
    await pause(t);
    await toucher(t, find.widgetWithText(BoutonSigh, 'Prescrire et transmettre').last);
    await pause(t);
    await toucher(t, find.widgetWithText(BoutonSigh, 'Confirmer et transmettre'));
    await pause(t);
    final ord = m.collection('ordonnances').toutes.singleWhere((o) => o['medicamentsLibres'] != null);
    expect((ord['medicaments'] as List).length, 1);
    expect((ord['medicamentsLibres'] as List).length, 1);
    final fac = m.collection('factures').parId(ord['factureId'])!;
    final designations = [for (final l in (fac['lignes'] as List).cast<Map>()) '${l['designation']}'];
    expect(designations.any((d) => d.contains('Vitamine C')), isFalse, reason: 'la ligne libre n’entre jamais dans la facture');
    expect(designations, hasLength(1));
    await t.pump(const Duration(seconds: 13)); // le toast de transmission s'efface
  });
}
