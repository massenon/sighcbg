import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/modules/m7/v2_fournisseurs.dart';

import 'aide_polices.dart';

/// ACHATS & FOURNISSEURS, DEUXIÈME VAGUE (Direction, 06/12/2026 : spécification des onze écrans). Les règles sont rejouées sur leurs vecteurs
/// (`packages/domaine/test/achats_v2_test.dart`) ; ici, les ÉCRANS et la couche d'écriture, sur le jeu sobre : le cas de recette (100 commandés, 90 conformes,
/// 10 endommagés), les gestes des commandes, le traitement d'un écart, le visa du biologiste, la fiche du fournisseur, la fiche de la facture.
final donnees = DonneesNavigation.depuisDossier();
final aujourdhui = DateTime(2026, 10, 30);
num n(Object? v) => v is num ? v : (num.tryParse('${v ?? ''}') ?? 0);
String sp(String s) => s.replaceAll(' ', ' ').replaceAll(' ', ' ');

Magasin magasin() => Magasin.depuisDossier(Magasin.collectionsDuJeu, 'test/fixtures/jeu_sobre');

Future<void> ouvrir(WidgetTester t, Magasin m, String ecran, {String role = 'stock'}) async {
  t.view.physicalSize = const Size(1700, 1300);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(
      key: UniqueKey(), donnees: donnees, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: ecran, magasin: m, horloge: () => aujourdhui));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> toucher(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  await t.pump(const Duration(milliseconds: 300));
}

Finder ong(String id) => find.byWidgetPredicate((w) => w.key != null && RegExp("'kit:onglet:$id(:actif)?'").hasMatch('${w.key}'));
Future<void> onglet(WidgetTester t, String id) => toucher(t, ong(id));

Future<void> choisir(WidgetTester t, String champ, String cible) async {
  await toucher(t, find.descendant(of: find.byKey(Key('kit:champ:$champ')), matching: find.byType(InkWell)).first);
  if (find.text(cible).evaluate().isEmpty) {
    await t.enterText(find.byType(TextField).last, cible);
    await t.pump(const Duration(milliseconds: 200));
  }
  await toucher(t, find.text(cible).last);
  await t.pump(const Duration(milliseconds: 400));
}

Future<void> ecrire(WidgetTester t, String champ, String texte) async {
  await t.enterText(find.descendant(of: find.byKey(Key('kit:champ:$champ')), matching: find.byType(TextField)), texte);
  await t.pump(const Duration(milliseconds: 200));
}

Finder bouton(String libelle) => find.widgetWithText(BoutonSigh, libelle);

void cas(String nom, Future<void> Function(WidgetTester) corps) => testWidgets(nom, (t) async {
      await corps(t);
      await t.pump(const Duration(seconds: 10));
    });

const refCommande = 'BC-TEST-V2';

/// La commande du cas de recette : 100 unités à 1 000 F, déjà validée et envoyée.
Fiche poserCommande(Magasin m, {String statut = 'transmise', String ref = refCommande}) => m.collection('commandes').inserer({
      'reference': ref,
      'date': '2099-01-01',
      'fournisseur': 'CAME',
      'fournisseurNom': '${m.collection('fournisseurs').actives.firstWhere((f) => f['code'] == 'CAME')['nom']}',
      'delaiLivraison': 7,
      'statutCommande': statut,
      if (statut != 'brouillon' && statut != 'attente_validation') 'valideePar': 'Directrice administrative',
      'statut': 'actif',
      'lignes': [
        {'produitId': 'PRD0002', 'produit': 'ACCUZON', 'unite': 'Unité', 'quantite': 100, 'prixUnitaire': 1000, 'montant': 100000}
      ],
      'montant': 100000,
    }, prefixe: 'COM').fiche;

Fiche commande(Magasin m, [String ref = refCommande]) => m.collection('commandes').toutes.firstWhere((x) => x['reference'] == ref);

/// La réception du cas de recette, écrite comme l'écran l'écrit : 90 acceptés, 10 endommagés. Rend le bon de livraison.
Fiche recevoirRecette(Magasin m) {
  final x = achReceptionner(
      commande: commande(m),
      saisies: [
        {'conforme': 90, 'refusee': 10, 'typeEcart': 'endommage', 'lot': 'LOT-R1', 'peremption': '2028-12-31', 'prixAchat': 1000}
      ],
      entete: {'numeroBLFournisseur': 'BLF-7781', 'date': '2026-10-30', 'controleur1': 'A', 'controleur2': 'B'},
      produits: m.collection('produits').actives,
      lots: m.collection('lots').actives,
      mouvements: m.collection('mouvements').toutes,
      livraisons: m.collection('livraisons').toutes,
      jour: '2026-10-30');
  final bl = m.collection('livraisons').inserer({...x.livraison, 'statut': 'actif'}, prefixe: 'LIV').fiche;
  for (final p in x.majProduits) {
    m.collection('produits').mettreAJour(p.id, p.patch);
  }
  for (final l in x.nouveauxLots) {
    m.collection('lots').inserer(l, prefixe: 'LOT');
  }
  m.collection('commandes').mettreAJour(commande(m)['id'], x.patchCommande);
  return bl;
}

/// La facture du fournisseur pour les 100 commandés, enregistrée comme l'écran l'enregistre.
Fiche facturerRecette(Magasin m, {bool comptabilisee = false}) {
  final col = m.collection('facturesFournisseurs');
  final f = achFactureEnregistree(
      saisie: {'numeroFournisseur': 'FA-7781', 'date': '2026-10-30'},
      lignes: [
        {'produitId': 'PRD0002', 'produit': 'ACCUZON', 'unite': 'Unité', 'quantite': 100, 'prixUnitaire': 1000}
      ],
      commande: commande(m),
      livraisons: m.collection('livraisons').actives,
      factures: col.toutes,
      referenceSuivante: () => 'FF-2026-0900');
  return col.inserer({...f, if (comptabilisee) 'ecritureIds': ['ECR-A', 'ECR-B'], 'statut': 'actif'}, prefixe: 'FF').fiche;
}

Fiche facture(Magasin m) => m.collection('facturesFournisseurs').toutes.firstWhere((x) => x['reference'] == 'FF-2026-0900');

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  group('cas de recette : 100 commandés, 90 conformes, 10 endommagés', () {
    cas('réception : 90 entrent en stock gros au prix d’achat saisi (PAMP recalculé), un lot est écrit, un écart « endommagé » est ouvert pour 10, la commande est partiellement livrée',
        (t) async {
      final m = magasin();
      poserCommande(m);
      final p = {...m.collection('produits').parId('PRD0002')!};
      final lotsAvant = m.collection('lots').actives.length;
      await ouvrir(t, m, 'm7-receptions');
      await toucher(t, bouton('Réceptionner').first);
      expect(find.text('Réception de la commande $refCommande'), findsOneWidget);
      await ecrire(t, 'referenceBL', 'BLF-7781');
      await t.enterText(find.byKey(const Key('recu:0')), '90');
      await t.enterText(find.byKey(const Key('refuse:0')), '10');
      await t.enterText(find.byKey(const Key('lot:0')), 'LOT-R1');
      await t.enterText(find.byKey(const Key('peremption:0')), '31/12/2028');
      await t.pump();
      // Refusé sans motif : refus nommé, rien n'est écrit.
      await toucher(t, bouton('Valider la réception'));
      expect(find.textContaining('10 refusé(s) sans motif'), findsOneWidget);
      expect(m.collection('lots').actives.length, lotsAvant);
      await toucher(t, find.byKey(const Key('type:0')));
      await toucher(t, find.text('Endommagé').last);
      await toucher(t, bouton('Valider la réception'));

      final apres = m.collection('produits').parId('PRD0002')!;
      expect(apres['stockGros'], n(p['stockGros']) + 90);
      expect(apres['stock'], n(p['stock']) + 90);
      expect(apres['cump'], pampApresEntree(stock: n(p['stock']), pamp: n(p['cump']), quantite: 90, prix: 1000));
      // RG-02 : la valeur de cession lue par le stock est le prix d'achat, sans marge.
      expect(stkValeurVente({'cump': apres['cump']}, 1), apres['cump']);
      final bl = m.collection('livraisons').actives.first;
      expect([bl['numeroBLFournisseur'], bl['depot'], bl['resultatControle'], bl['montant'], achStatutBL(bl)], ['BLF-7781', 'gros', 'avec_reserves', 90000, 'litige']);
      final e = (bl['ecarts'] as List).cast<Map>().single;
      expect([e['type'], e['quantite'], e['valeur'], e['statutEcart']], ['endommage', 10, 10000, 'ouvert']);
      final lot = m.collection('lots').actives.firstWhere((l) => l['numeroLot'] == 'LOT-R1');
      expect([lot['produitId'], lot['quantiteRestante'], lot['datePeremption'], lot['prixAchat']], ['PRD0002', 90, '2028-12-31', 1000]);
      expect(m.collection('lots').actives.length, lotsAvant + 1);
      final mv = m.collection('mouvements').actives.first;
      expect([mv['type'], mv['quantite'], mv['stockType'], mv['lot']], ['entree', 90, 'gros', 'LOT-R1']);
      expect(commande(m)['statutCommande'], 'partielle');
      expect(find.textContaining('90 unité(s) en stock, 1 écart(s) ouvert(s)'), findsOneWidget);
    });

    cas('écarts : l’écart ouvert paraît au registre avec son type ; « Avoir reçu » le couvre, porte l’avoir sur la facture et solde la commande', (t) async {
      final m = magasin();
      poserCommande(m);
      final bl = recevoirRecette(m);
      facturerRecette(m, comptabilisee: true);
      await ouvrir(t, m, 'm7-ecarts');
      expect(find.text('Endommagé'), findsWidgets);
      expect(find.text('Ouvert — réclamation'), findsWidgets);
      expect(find.byTooltip('Fiche de non-conformité'), findsWidgets);
      await toucher(t, find.byTooltip('Avoir reçu').first);
      await ecrire(t, 'numero', 'AV-7781');
      await toucher(t, bouton('Enregistrer l’avoir'));
      final apres = m.collection('livraisons').parId(bl['id'])!;
      final e = (apres['ecarts'] as List).cast<Map>().single;
      expect([e['statutEcart'], e['avoirRef'], achStatutBL(apres)], ['avoir_recu', 'AV-7781', 'receptionne']);
      final f = facture(m);
      final a = (f['avoirs'] as List).cast<Map>().single;
      expect([a['numero'], a['montant'], achTotauxFacture(f).netAPayer], ['AV-7781', 10000, 90000]);
      // L'écart soldé par l'avoir n'est plus attendu : la commande est livrée.
      expect(commande(m)['statutCommande'], 'livree');
      // La facture comptabilisée : l'avoir contre-passe la charge (pièce équilibrée, brouillon).
      final ecr = [for (final x in m.collection('ecritures').actives) if (x['origine'] == 'Avoir fournisseur') x];
      expect(ecr.length, 2);
      expect(ecr.fold<num>(0, (s, x) => s + n(x['debit'])), ecr.fold<num>(0, (s, x) => s + n(x['credit'])));
    });

    cas('écarts : un profil qui lit l’écran (Direction) n’a aucun geste de traitement ; la relivraison annonce un bon et le reliquat reçu clôt l’écart', (t) async {
      final m = magasin();
      poserCommande(m);
      final bl = recevoirRecette(m);
      await ouvrir(t, m, 'm7-ecarts', role: 'direction');
      expect(find.byTooltip('Avoir reçu'), findsNothing);
      expect(find.byTooltip('Relivraison du reliquat'), findsNothing);
      expect(find.byTooltip('Clôturer l’écart'), findsNothing);
      expect(find.byTooltip('Fiche de non-conformité'), findsWidgets);

      await ouvrir(t, m, 'm7-ecarts');
      await toucher(t, find.byTooltip('Relivraison du reliquat').first);
      await ecrire(t, 'numeroBLFournisseur', 'BLF-7790');
      await toucher(t, bouton('Annoncer le bon de livraison'));
      final bl2 = m.collection('livraisons').actives.firstWhere((l) => l['numeroBLFournisseur'] == 'BLF-7790');
      expect([achStatutBL(bl2), (bl2['lignes'] as List).cast<Map>().single['quantite']], ['en_attente_controle', 10]);
      final e = (m.collection('livraisons').parId(bl['id'])!['ecarts'] as List).cast<Map>().single;
      expect([e['statutEcart'], e['relivraisonRef']], ['relivraison', bl2['reference']]);
      // Le bon annoncé attend son contrôle à l'écran des réceptions ; le reliquat reçu clôt l'écart et la commande est livrée.
      await ouvrir(t, m, 'm7-receptions');
      expect(find.byKey(const Key('receptions:bl-a-controler')), findsOneWidget);
      await toucher(t, bouton('Contrôler').first);
      await t.enterText(find.byKey(const Key('lot:0')), 'LOT-R2');
      await t.enterText(find.byKey(const Key('peremption:0')), '2028-06-30');
      await t.pump();
      await toucher(t, bouton('Valider la réception'));
      final clos = (m.collection('livraisons').parId(bl['id'])!['ecarts'] as List).cast<Map>().single;
      expect([clos['statutEcart'], commande(m)['statutCommande'], achStatutBL(m.collection('livraisons').parId(bl2['id'])!)], ['cloture', 'livree', 'receptionne']);
    });

    cas('facture : rapprochement à trois en anomalie, payable à hauteur de 90 ; comptabilisée au journal des achats, un règlement au-delà du payable est refusé', (t) async {
      final m = magasin();
      poserCommande(m);
      recevoirRecette(m);
      facturerRecette(m);
      expect([facture(m)['statutRappro'], facture(m)['ecart'], facture(m)['montantLivraison']], ['anomalie', 10000, 90000]);
      await ouvrir(t, m, 'm7-factures-fournisseurs', role: 'comptable');
      // Totaux du registre.
      final tot = achTotauxFactures(m.collection('facturesFournisseurs').actives);
      expect(sp((t.widget(find.byKey(const Key('factures:total-net'))) as Text).data!), sp('Net à payer : ${money(tot.netAPayer)}'));
      expect(find.byKey(const Key('factures:total-aib')), findsOneWidget);
      // La fiche : prix du bon de commande contre prix facturé, payable, ventilation comptable lue du domaine.
      await toucher(t, find.text('FF-2026-0900').first);
      await t.pumpAndSettle();
      expect(find.byKey(const Key('facture:rapprochement')), findsOneWidget);
      expect(find.text('Quantité facturée ≠ reçue'), findsOneWidget);
      expect(find.byKey(const Key('facture:payable')), findsOneWidget);
      expect(find.textContaining('Payable maintenant : ${money(90000)}'), findsOneWidget);
      expect(find.byKey(const Key('facture:ventilation')), findsOneWidget);
      expect(find.text(achComptesAchat().charge), findsWidgets);
      expect(find.text('Scan de la facture'), findsOneWidget);
      // Non comptabilisée : « Enregistrer un règlement » est ABSENT.
      expect(bouton('Enregistrer un règlement'), findsNothing);
      await toucher(t, bouton('Valider et comptabiliser'));
      await toucher(t, bouton('Valider et comptabiliser').last);
      final f = facture(m);
      final ids = (f['ecritureIds'] as List);
      expect(ids.length, 2);
      final ecr = [for (final x in m.collection('ecritures').actives) if (ids.contains(x['id'])) x];
      expect({for (final x in ecr) x['journal']}, {achComptesAchat().journal});
      expect(ecr.every((x) => x['statut'] == 'brouillon'), isTrue);
      expect(ecr.fold<num>(0, (s, x) => s + n(x['debit'])), 100000);
      expect(ecr.fold<num>(0, (s, x) => s + n(x['credit'])), 100000);
      expect(achStatutComptable(f), 'comptabilisee');
    });

    cas('règlement : proposé au payable (90 000), refusé au-delà en nommant l’écart ; virement, chèque, espèces et Mobile Money seuls', (t) async {
      final m = magasin();
      poserCommande(m);
      recevoirRecette(m);
      facturerRecette(m, comptabilisee: true);
      await ouvrir(t, m, 'm7-factures-fournisseurs', role: 'comptable');
      await toucher(t, find.byTooltip('Enregistrer un règlement').first);
      expect(find.byKey(const Key('reglement:payable')), findsOneWidget);
      for (final mode in ['Virement', 'Chèque', 'Espèces', 'Mobile Money']) {
        expect(achModesReglement.map((x) => x.$2), contains(mode));
      }
      expect(achModesReglement.length, 4);
      await choisir(t, 'mode', 'Virement');
      final banque = m.collection('banques').actives.firstWhere((b) => b['nature'] != 'caisse');
      await choisir(t, 'compteTresorerie', '${banque['intitule']} (${banque['compteComptable']})');
      await ecrire(t, 'montant', '95000');
      await toucher(t, bouton('Enregistrer le règlement'));
      expect(find.textContaining('La facture FF-2026-0900 n’est payable qu’à hauteur de'), findsOneWidget);
      expect(facture(m)['reglements'], isNull);
      await ecrire(t, 'montant', '90000');
      await toucher(t, bouton('Enregistrer le règlement'));
      final f = facture(m);
      final r = (f['reglements'] as List).cast<Map>().single;
      expect([r['mode'], r['montant'], f['statutPaiement'], achTotauxFacture(f).reste], ['virement', 90000, 'partielle', 10000]);
      final ecr = [for (final x in m.collection('ecritures').actives) if ((f['ecritureReglementIds'] as List).contains(x['id'])) x];
      expect([for (final x in ecr) '${x['compte']}'], containsAll(['${banque['compteComptable']}']));
      expect(ecr.fold<num>(0, (s, x) => s + n(x['debit'])), ecr.fold<num>(0, (s, x) => s + n(x['credit'])));
      // Plus rien n'est payable tant que l'écart est ouvert.
      expect(achPayable(f, m.collection('livraisons').actives).payable, 0);
    });
  });

  group('bons de commande', () {
    cas('totaux hors taxes / TVA / toutes taxes ; envoyer une commande validée ; l’annuler exige un motif', (t) async {
      final m = magasin();
      poserCommande(m, statut: 'validee');
      m.collection('commandes').mettreAJour(commande(m)['id'], {'tauxTva': 18});
      await ouvrir(t, m, 'm7-commandes');
      num ttc = 0;
      for (final c in m.collection('commandes').actives) {
        ttc += achTotauxCommande(c).ttc;
      }
      expect(sp((t.widget(find.byKey(const Key('commandes:total-ttc'))) as Text).data!), sp('Toutes taxes : ${money(ttc)}'));
      expect(achTotauxCommande(commande(m)).ttc, 118000);
      for (final f in ['Origine', 'Période', 'Statut', 'Fournisseur']) {
        expect(find.byTooltip(f), findsWidgets, reason: 'filtre $f');
      }
      await toucher(t, find.byTooltip('Envoyer au fournisseur').first);
      expect([commande(m)['statutCommande'], commande(m)['dateEnvoi']], ['transmise', '2026-10-30']);
      // Envoyer n'existe que sur une commande « validée » : une commande en attente de validation ne part pas (refus nommé du domaine).
      expect(() => achEnvoyerCommande({'reference': 'X', 'statutCommande': 'attente_validation'}, jour: '2026-10-30', par: 'A'), throwsA(isA<AchRefus>()));
      await toucher(t, find.byTooltip('Annuler la commande').first);
      await toucher(t, bouton('Annuler la commande'));
      expect(find.text('Le motif est obligatoire.'), findsOneWidget);
      await t.enterText(find.byType(TextField).last, 'Commande passée en double');
      await t.pump();
      await toucher(t, bouton('Annuler la commande'));
      expect([commande(m)['statutCommande'], commande(m)['motifAnnulation']], ['annulee', 'Commande passée en double']);
      // Rien n'est supprimé (RG-14) : la commande annulée reste au registre, sans geste d'écriture.
      expect(m.collection('commandes').actives.any((c) => c['reference'] == refCommande), isTrue);
    });

    cas('générer la réception annonce un bon « en attente de contrôle » et ouvre son pointage ; dupliquer prépare un brouillon neuf', (t) async {
      final m = magasin();
      poserCommande(m);
      await ouvrir(t, m, 'm7-commandes');
      await toucher(t, find.byTooltip('Générer la réception').first);
      await toucher(t, bouton('Annoncer le bon de livraison'));
      expect(find.text('Le formulaire comporte des erreurs.'), findsOneWidget);
      await ecrire(t, 'numeroBLFournisseur', 'BLF-1');
      await toucher(t, bouton('Annoncer le bon de livraison'));
      final bl = m.collection('livraisons').actives.firstWhere((l) => l['numeroBLFournisseur'] == 'BLF-1');
      expect([achStatutBL(bl), bl['commandeRef'], bl['depot']], ['en_attente_controle', refCommande, 'gros']);
      expect(find.text('Contrôle du bon ${bl['reference']} — commande $refCommande'), findsOneWidget);
      await toucher(t, bouton('Annuler').last);

      final avant = m.collection('commandes').actives.length;
      await toucher(t, find.byTooltip('Dupliquer').first);
      expect(find.text('Dupliquer la commande $refCommande'), findsOneWidget);
      await toucher(t, bouton('Créer la commande'));
      expect(m.collection('commandes').actives.length, avant + 1);
      final copie = m.collection('commandes').actives.firstWhere((c) => c['dupliqueeDe'] == refCommande);
      expect([copie['statutCommande'], copie['montant'], copie['valideePar'], copie['date'], achOrigineCommande(copie)], ['brouillon', 100000, isNull, '2026-10-30', 'direct']);
      expect(copie['reference'], isNot(refCommande));
    });

    cas('bons de livraison : le bon annoncé se lit « En attente de contrôle », son scan se rattache aux documents comptables numérisés', (t) async {
      final m = magasin();
      poserCommande(m);
      final bl = m
          .collection('livraisons')
          .inserer({
            ...achPreparerLivraison(commande: commande(m), livraisons: m.collection('livraisons').toutes, saisie: {'numeroBLFournisseur': 'BLF-2', 'date': '2099-01-02'}),
            'statut': 'actif'
          }, prefixe: 'LIV')
          .fiche;
      await ouvrir(t, m, 'm7-livraisons');
      expect(find.text('En attente de contrôle'), findsWidgets);
      expect(find.byTooltip('Contrôler la livraison'), findsWidgets);
      await toucher(t, find.text('${bl['reference']}').first);
      await t.pumpAndSettle();
      expect(find.text('Scan du bon de livraison signé'), findsOneWidget);
      final docs = m.collection('documentsComptables').actives.length;
      await toucher(t, find.byKey(const Key('scan:rattacher')));
      expect(m.collection('documentsComptables').actives.length, docs + 1);
      final doc = m.collection('documentsComptables').actives.firstWhere((d) => d['pieceAchat'] == bl['reference']);
      expect([doc['type'], doc['numeroPiece'], m.collection('livraisons').parId(bl['id'])!['documentId']], ['Bon de livraison', 'BLF-2', doc['id']]);
    });
  });

  group('besoins', () {
    cas('filtres période, statut, urgence, demandeur, service ; le statut se déduit de l’étape', (t) async {
      final m = magasin();
      await ouvrir(t, m, 'm7-besoins');
      await onglet(t, 'tous');
      for (final f in ['Période', 'Statut', 'Urgence', 'Demandeur', 'Service demandeur', 'Étape']) {
        expect(find.byTooltip(f), findsWidgets, reason: 'filtre $f');
      }
      final statuts = {for (final b in m.collection('besoins').actives) achLibelleStatutBesoin(achStatutBesoin(b))};
      expect(find.text(statuts.first), findsWidgets);
    });
  });

  group('procès-verbaux', () {
    Fiche pv(Magasin m, String nature) => m.collection('pvReceptions').inserer({
          'reference': nature == natureReactifs ? 'PV-REA-2099-0001' : 'PV-CON-2099-0001',
          'nature': nature,
          'date': '2099-01-01',
          'livraisonRef': 'BL-TEST',
          'fournisseurNom': 'Fournisseur de test',
          'lignes': [
            {'produit': 'Réactif de test', 'unite': 'Flacon', 'commandee': 4, 'livree': 4, 'ecart': 0}
          ],
          'conclusion': conclusionConforme,
          'reserves': '',
          'magasinier': 'A',
          'representantFournisseur': 'Livreur',
          ...achComplementPv(nature: nature, saisie: {
            'commissionMagasinier': 'A',
            'commissionSurveillant': 'B',
            'commissionComptable': 'C',
            'integrite': true,
            'temperature': 'conforme',
            'peremptionSuffisante': true,
            'certificatAnalyse': true
          }),
          'statut': 'actif',
        }, prefixe: 'PVR').fiche;

    cas('réactifs : le visa du biologiste suit le geste du validateur du laboratoire — absent pour le gestionnaire de stock, offert au biologiste', (t) async {
      final m = magasin();
      final r = pv(m, natureReactifs);
      expect(achRefusUtilisationReactifs(r)?.code, 'VISA_BIOLOGISTE_REQUIS');
      await ouvrir(t, m, 'm7-pv-reception-reactifs');
      expect(find.byTooltip('Apposer le visa du biologiste'), findsNothing);
      expect(find.text('En attente'), findsWidgets);
      await ouvrir(t, m, 'm7-pv-reception-reactifs', role: 'laborantin');
      await toucher(t, find.byTooltip('Apposer le visa du biologiste').first);
      final vise = m.collection('pvReceptions').parId(r['id'])!;
      expect(vise['visaBiologiste'], isA<Map>());
      expect(achRefusUtilisationReactifs(vise), isNull);
      expect(find.textContaining('utilisables au laboratoire'), findsOneWidget);
    });

    cas('consommables : le PV se marque signé (commission), puis la Direction le valide ; le gestionnaire de stock ne valide pas', (t) async {
      final m = magasin();
      final r = pv(m, natureConsommables);
      await ouvrir(t, m, 'm7-pv-reception-consommables');
      expect(find.byTooltip('Valider le PV (Direction)'), findsNothing);
      await toucher(t, find.byTooltip('Marquer signé').first);
      expect(achStatutPv(m.collection('pvReceptions').parId(r['id'])!), 'signe');
      expect(find.byTooltip('Valider le PV (Direction)'), findsNothing, reason: 'le gestionnaire de stock ne détient pas le geste « Valider les achats »');
      await ouvrir(t, m, 'm7-pv-reception-consommables', role: 'da');
      await toucher(t, find.byTooltip('Valider le PV (Direction)').first);
      final v = m.collection('pvReceptions').parId(r['id'])!;
      expect([achStatutPv(v), v['validePar']], ['valide', isNotNull]);
    });
  });

  group('fournisseurs', () {
    test('le formulaire porte l’identité fiscale et bancaire ; un IFU saisi compte treize chiffres', () {
      expect([for (final c in champsFournisseurV2) c.nom].where((x) => x.isNotEmpty), ['ifu', 'rccm', 'adresse', 'courriel', 'delaiReglement', 'banque', 'rib', 'assujettiAib', 'statutFournisseur']);
      final ifu = champsFournisseurV2.firstWhere((c) => c.nom == 'ifu');
      expect(ifu.valider!('123', const {}), contains('treize chiffres'));
      expect(ifu.valider!('3 2026 0000 0001', const {}), isNull);
      expect(ifu.valider!('', const {}), isNull);
      expect(() => versFicheFournisseur({'code': 'X', 'nom': 'Y', 'type': 'Autre', 'ifu': '12'}), throwsA(isA<FormulaireInvalide>()));
    });

    cas('annuaire filtrable (catégorie, AIB, statut) ; onglet « Soldes » : achats de la période, payé, encours ; fiche à trois onglets avec extrait de compte', (t) async {
      final m = magasin();
      await ouvrir(t, m, 'm7-fournisseurs');
      for (final f in ['Catégorie', 'AIB', 'Statut']) {
        expect(find.byTooltip(f), findsWidgets, reason: 'filtre $f');
      }
      await onglet(t, 'soldes');
      expect(find.byKey(const Key('fournisseurs:soldes')), findsOneWidget);
      final soldes = achSoldesFournisseurs(fournisseurs: m.collection('fournisseurs').actives, factures: m.collection('facturesFournisseurs').actives, du: '2026-01-01', au: '2026-12-31');
      final encours = soldes.fold<num>(0, (a, s) => a + n(s['encours']));
      for (final l in ['Achats de la période', 'Payé sur ces achats', 'Encours fournisseurs']) {
        expect(find.text(l), findsOneWidget, reason: l);
      }
      expect(find.text(money(encours)), findsWidgets);
      await onglet(t, 'annuaire');
      final f = m.collection('fournisseurs').actives.firstWhere((x) => m.collection('facturesFournisseurs').actives.any((y) => y['fournisseur'] == x['code']));
      await toucher(t, find.text('${f['code']}').first);
      await t.pumpAndSettle();
      for (final l in ['Identité & fiscalité', 'Catalogue & derniers prix d’achat', 'Historique']) {
        expect(find.text(l), findsOneWidget, reason: l);
      }
      await onglet(t, 'historique');
      expect(find.byKey(const Key('fournisseur:extrait')), findsOneWidget);
      expect(find.text('Extrait de compte'), findsOneWidget);
      expect(find.textContaining('Solde dû (compte'), findsOneWidget);
    });
  });
}
