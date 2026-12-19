// LA REMISE EXCEPTIONNELLE ET LA NATURE « CONSOMMABLE » À LA FACTURATION (Direction de Baguidi, réponses du 23/11/2026, nuit) : le seuil réglé aux paramètres de caisse (proposition de 10 % de la pièce)
// est APPLIQUÉ à l'émission ; au-delà, l'autorisation d'un rôle qui détient le geste `caisse_autoriser_remise` est exigée (refus nommé sans) ; la nature « Consommable » se propose et se ventile.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/session_caisse_poste.dart';
import 'package:sigh_poste/impression/apercu.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';

import 'aide_polices.dart';
import 'aide_recap_encaissement.dart';

final donnees = DonneesNavigation.depuisDossier();
final aujourdhui = DateTime(2026, 10, 30);
num n(Object? v) => v is num ? v : (num.tryParse('${v ?? ''}') ?? 0);

Magasin magasin() {
  final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
  // Une convention saisie pour le souscripteur du patient assuré : consultation couverte à 80 %, plafonnée.
  m.collection('garanties').inserer({
    'id': 'GAR-T',
    'souscripteurId': 'SOU003',
    'assureur': 'OLEA',
    'categorie': 'consultation',
    'libelle': 'Consultation',
    'taux': 80,
    'plafond': 5000,
    'unitePlafond': 'acte',
    'statut': 'actif'
  });
  m.collection('patients').mettreAJour('PAT0008', {'carteExpiration': '2099-12-31'});
  return m;
}

Future<void> ouvrir(WidgetTester t, Magasin m, {String role = 'admin'}) async {
  t.view.physicalSize = const Size(1600, 1100);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(
      key: UniqueKey(),
      donnees: donnees,
      config: ConfigPoste(mode: ModePoste.fileul, role: role),
      ecranInitial: 'm8-facturation',
      magasin: m,
      horloge: () => aujourdhui));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> toucher(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  // Près du bas d'une page courte, `ensureVisible` pose le défilement AU-DELÀ de sa fin ; la page s'y replace à l'image suivante, et un toucher immédiat
  // tombe à côté. Révélé quand le bloc « Facture normalisée » a disparu de la facture patient et que la page a raccourci (E3771) : on laisse la page se
  // replacer avant de toucher.
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
  await t.tap(f);
  await t.pump(const Duration(milliseconds: 300));
  await confirmerRecapSiOuvert(t, f);
}

/// Ouvre la liste dont le résumé affiche [courant] et y choisit [cible].
Future<void> choisir(WidgetTester t, String courant, String cible) async {
  await toucher(t, find.text(courant).first);
  if (find.text(cible).evaluate().isEmpty) {
    // Longue liste : le panneau ne construit que les lignes visibles, on cherche.
    await t.enterText(find.byType(TextField).last, cible);
    await t.pump(const Duration(milliseconds: 200));
  }
  await toucher(t, find.text(cible).last);
}

Future<void> saisir(WidgetTester t, String champ, String valeur) async {
  final f = find.descendant(
      of: find.byKey(Key('kit:champ:$champ')), matching: find.byType(TextField));
  await t.ensureVisible(f);
  await t.enterText(f, valeur);
  await t.pump();
}

Future<void> ajouterLibre(WidgetTester t, String libelle, String prix,
    {String quantite = '1'}) async {
  await choisir(t, 'Acte / consultation', 'Ligne libre');
  await saisir(t, 'designation', libelle);
  await saisir(t, 'prix', prix);
  await saisir(t, 'quantite', quantite);
  await toucher(t, find.widgetWithText(BoutonSigh, 'Ajouter'));
}


void main() {
  setUpAll(() => SessionCaissePoste.desactiveEnEssai = true);
  setUpAll(chargerPolices);
  setUp(() => ImpressionPoste.enregistrer = (pdf, nom) async => '/faux/$nom.pdf');
  tearDown(ToastsSigh.viderPourTests);

  void cas(String nom, Future<void> Function(WidgetTester) corps) => testWidgets(nom, (t) async {
        await corps(t);
        await t.pump(const Duration(seconds: 15));
      });

  // REMISES AUTORISÉES (Direction, 08/12/2026, remplace « aucune remise » des 01 et 05/12/2026) : les champs de remise n'existent que pour le geste « Accorder une remise »
  // (administrateur et Direction d'origine) ; le caissier ne les voit pas (absents, jamais grisés) et sa ligne s'émet sans remise.
  cas('sans le geste « Accorder une remise » (caissier) : aucun champ de remise, la ligne s’émet sans remise ni autorisation', (t) async {
    final m = magasin();
    final avant = m.collection('factures').actives.length;
    await ouvrir(t, m, role: 'caissier');
    for (final cle in const ['remise', 'typeRemise', 'motifRemise', 'remiseGlobale', 'motifRemiseGlobale']) {
      expect(find.byKey(Key('kit:champ:$cle')), findsNothing, reason: cle);
    }
    await ajouterLibre(t, 'Soin test', '1000');
    await toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer et encaisser'));
    expect(m.collection('factures').actives.length, avant + 1);
    expect(find.textContaining('REMISE_AU_DELA_DU_SEUIL'), findsNothing);
    expect(m.collection('factures').actives.first['remiseAutorisePar'], isNull);
  });

  cas('nature « Consommable » : proposée, ses articles sont les consommables du stock, la ligne porte la nature', (t) async {
    final m = magasin();
    await ouvrir(t, m, role: 'admin');
    await choisir(t, 'Acte / consultation', 'Consommable');
    await toucher(t, find.widgetWithText(BoutonSigh, 'Ajouter'));
    final prod = m.collection('produits');
    // La ligne ajoutée est le premier consommable du stock.
    await toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer et encaisser'));
    final f = m.collection('factures').actives.first;
    final l = (f['lignes'] as List).cast<Map>().first;
    expect(l['nature'], natureLigneConsommable);
    expect(l['categorie'], 'consommable', reason: 'catégorie de garantie distincte (Direction, 23/11/2026) : taux réglé séparément par assureur');
    expect(produitEstConsommable(prod.parId(l['produitId'])!), isTrue);
  });
}
