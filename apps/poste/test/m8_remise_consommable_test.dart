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


Future<void> ajouterLibreRemise(WidgetTester t, String libelle, String prix, String remisePct) async {
  await choisir(t, 'Acte / consultation', 'Ligne libre');
  await saisir(t, 'designation', libelle);
  await saisir(t, 'prix', prix);
  await saisir(t, 'remise', remisePct);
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

  cas('sous le seuil proposé (5 % < 10 %) : le caissier émet sans autorisation', (t) async {
    final m = magasin();
    final avant = m.collection('factures').actives.length;
    await ouvrir(t, m, role: 'caissier');
    await ajouterLibreRemise(t, 'Soin test', '1000', '5');
    await toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer et encaisser'));
    expect(m.collection('factures').actives.length, avant + 1);
    expect(find.textContaining('REMISE_AU_DELA_DU_SEUIL'), findsNothing);
  });

  cas('au-delà du seuil (30 % > 10 %) : le caissier est refusé EN NOMMANT le seuil « à valider » ; la pièce n’est pas émise', (t) async {
    final m = magasin();
    // Aucun responsable autorisé dans ce jeu : le refus seul.
    for (final u in m.collection('utilisateurs').actives.toList()) {
      m.collection('utilisateurs').mettreAJour(u['id'], {'role': 'reception'});
    }
    final avant = m.collection('factures').actives.length;
    await ouvrir(t, m, role: 'caissier');
    await ajouterLibreRemise(t, 'Soin test', '1000', '30');
    await toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer et encaisser'));
    expect(m.collection('factures').actives.length, avant);
    expect(find.textContaining('REMISE_AU_DELA_DU_SEUIL'), findsWidgets);
    expect(find.textContaining('à valider'), findsWidgets);
  });

  cas('au-delà du seuil : un responsable autorisé couvre la remise, son nom est TRACÉ sur la pièce', (t) async {
    final m = magasin();
    final avant = m.collection('factures').actives.length;
    await ouvrir(t, m, role: 'caissier');
    await ajouterLibreRemise(t, 'Soin test', '1000', '30');
    await toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer et encaisser'));
    expect(m.collection('factures').actives.length, avant, reason: 'refusée tant que personne n’autorise');
    expect(find.byKey(const Key('remise:autoriser')), findsOneWidget);
    await t.tap(find.byKey(const Key('remise:autoriser')));
    await t.pump(const Duration(milliseconds: 400));
    final apres = m.collection('factures').actives;
    expect(apres.length, avant + 1);
    final autorisateurs = SessionCaissePoste.autorisateursRemise(m).map((a) => a.nom);
    expect(autorisateurs, contains(apres.first['remiseAutorisePar']));
  });

  cas('l’administrateur (geste détenu) émet seul la même remise, tracée à son nom', (t) async {
    final m = magasin();
    final avant = m.collection('factures').actives.length;
    await ouvrir(t, m, role: 'admin');
    await ajouterLibreRemise(t, 'Soin test', '1000', '30');
    await toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer et encaisser'));
    expect(m.collection('factures').actives.length, avant + 1);
    expect(m.collection('factures').actives.first['remiseAutorisePar'], isNotEmpty);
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
