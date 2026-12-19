// LOT 2 DES ÉCRANS (Direction, 08/12/2026 : `docs/suivi/LOTS-ECRANS-2026-12-08.md`, RD-L2-01 à 12 ; placement : `docs/prd/PROPOSITION-RUBANS-PARCOURS-2026-12-08.md`).
// Douze écrans : Retours fournisseurs, Demandes des services, Kits d'urgence, Rappels de lots, Rapprochement MECeF ↔ comptabilité, Comptes de tiers & lettrage, Clôture
// mensuelle, Export comptable, Accords préalables, Extrait de compte assureur, Statistiques des assurances, Événements indésirables. Place au ruban, droits de l'écran
// voisin, boutons d'en-tête présents pour un rôle qui écrit et ABSENTS sinon, gestes réservés, quatre cartes au plus (« — » pour un indicateur non calculable), chaque
// filtre réduit la liste, notification sans nom, garde du mois clos au moteur.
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
import 'package:sigh_poste/modules/pil/filtres_tableau_bord.dart';
import 'package:sigh_poste/modules/pil/pil_commun.dart' show PilChamp;

import 'aide_polices.dart';

final nav = DonneesNavigation.depuisDossier();
final maintenant = DateTime(2026, 12, 8, 10);

Future<void> ouvrir(WidgetTester t, Magasin m, String ecran, String role) async {
  t.view.physicalSize = const Size(1800, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(
      key: UniqueKey(), donnees: nav, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: ecran, magasin: m, horloge: () => maintenant));
  for (var i = 0; i < 5; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> filtrer(WidgetTester t, String nom, String valeur) async {
  final f = t.widget<PilChamp>(find.descendant(of: find.byType(FiltresTableauBord), matching: find.byType(PilChamp)).first);
  f.maitre.poser(nom, valeur);
  await t.pump(const Duration(milliseconds: 300));
}

Future<void> reduit(WidgetTester t, String nom, String valeur, {required String garde, required String retire}) async {
  expect(find.textContaining(retire), findsWidgets, reason: 'visible sans filtre : $retire');
  await filtrer(t, nom, valeur);
  expect(find.textContaining(retire), findsNothing, reason: 'le filtre « $nom » retire $retire');
  expect(find.textContaining(garde), findsWidgets, reason: 'le filtre « $nom » garde $garde');
  await filtrer(t, nom, '');
}

Finder kpi(String texte) => find.descendant(of: find.byType(KpiSigh), matching: find.text(texte));
Finder cle(String k) => find.byKey(Key(k));

Magasin jeu() => Magasin.depuisDossier(Magasin.collectionsDuJeu);

/// Un lot du jeu qui a du stock (au moins 5), non bloqué, dont l'article a 5 unités au magasin.
Map<String, Object?> lotEnStock(Magasin m) => m.collection('lots').actives.firstWhere((l) {
      final p = m.collection('produits').parId(l['produitId']);
      return l['bloque'] != true && ((l['quantiteRestante'] as num?) ?? 0) >= 5 && p != null && ((p['stockGros'] as num?) ?? 0) >= 5;
    });

/// La fenêtre ouverte : son formulaire (le dernier monté).
ControleurFormulaire formulaireOuvert(WidgetTester t) => t.widget<FormulaireSigh>(find.byType(FormulaireSigh).last).controleur;

void main() {
  setUpAll(() => SessionCaissePoste.desactiveEnEssai = true);
  setUpAll(chargerPolices);
  setUp(() => ImpressionPoste.enregistrer = (pdf, nom) async => '/faux/$nom.pdf');
  tearDown(ToastsSigh.viderPourTests);

  group('navigation', () {
    const modeles = {
      'm7-retours-fournisseurs': 'm7-ecarts',
      'm6-rappels-lots': 'm6-lots',
      'mecef-rapprochement-compta': 'm12-ecritures',
      'm12-comptes-tiers': 'm12-grand-livre',
      'm12-cloture-mensuelle': 'm12-cloture',
      'm12-export-comptable': 'm12-ecritures',
      'm9-accords-prealables': 'm9-prises-en-charge',
      'm9-extrait-compte': 'm9-historique',
      'pil-stats-assurances': 'm9-dashboard',
    };
    const composes = {
      'm6-demandes-services': ['m6-pharmacie-interne', 'm3-soins'],
      'm6-kits-urgence': ['m6-pharmacie-interne', 'm3-soins'],
      'm13-evenements-indesirables': ['m13-evenements', 'm3-soins'],
    };

    test('les douze écrans : droits de l’écran voisin (ou du premier modèle vu) ; une seule entrée au ruban', () {
      for (final e in modeles.entries) {
        expect(nav.manifeste.ecran(e.key), isNotNull, reason: e.key);
        for (final role in nav.matrice.roles) {
          expect(nav.matrice.peutVoir(role, e.key), nav.matrice.peutVoir(role, e.value), reason: '${e.key} / $role');
          expect(nav.matrice.peutEditer(role, e.key), nav.matrice.peutEditer(role, e.value), reason: '${e.key} / $role (écrire)');
        }
      }
      for (final e in composes.entries) {
        expect(nav.manifeste.ecran(e.key), isNotNull, reason: e.key);
        for (final role in nav.matrice.roles) {
          final modele = e.value.where((x) => nav.matrice.peutVoir(role, x)).firstOrNull;
          expect(nav.matrice.peutVoir(role, e.key), modele != null, reason: '${e.key} / $role');
          if (modele != null) expect(nav.matrice.peutEditer(role, e.key), nav.matrice.peutEditer(role, modele), reason: '${e.key} / $role (écrire)');
        }
      }
      for (final id in DonneesNavigation.ecransLot3) {
        expect(nav.manifeste.rangees.where((x) => !x.alias && x.ecrans.contains(id)).length, 1, reason: id);
      }
      expect(nav.matrice.peutEditer('infirmier', 'm6-demandes-services'), isTrue, reason: 'le service de soins demande');
      expect(nav.matrice.peutVoir('caissier', 'm12-comptes-tiers'), isFalse);
    });

    List<String> rangee(String domaine, String label) =>
        nav.manifeste.rangees.firstWhere((r) => r.domaine == domaine && r.label == label && !r.alias, orElse: () => throw StateError('$domaine › $label absent')).ecrans;
    void apres(List<String> l, String ecran, String precedent) => expect(l.indexOf(ecran), l.indexOf(precedent) + 1, reason: '$ecran après $precedent');

    test('les places arbitrées dans les méga-menus', () {
      apres(rangee('Logistique', 'Achats & Fournisseurs'), 'm7-retours-fournisseurs', 'm7-ecarts');
      final ph = rangee('Logistique', 'Pharmacie & Stocks');
      apres(ph, 'm6-demandes-services', 'm6-stock-detail');
      apres(ph, 'm6-kits-urgence', 'm6-dispensation');
      apres(ph, 'm6-rappels-lots', 'm6-lots');
      apres(rangee('Compta', 'MECeF — Facture normalisée'), 'mecef-rapprochement-compta', 'mecef-journal');
      apres(rangee('Compta', 'Comptabilité courante'), 'm12-comptes-tiers', 'm12-journaux');
      final ec = rangee('Compta', 'États & clôtures');
      expect(ec.first, 'm12-cloture-mensuelle');
      apres(ec, 'm12-export-comptable', 'm12-etats-financiers');
      final ass = rangee('Assurance', 'Assurances & Créances');
      apres(ass, 'm9-accords-prealables', 'm9-assures');
      apres(ass, 'm9-extrait-compte', 'm9-historique');
      apres(rangee('Pilotage', 'Pilotage & analyse'), 'pil-stats-assurances', 'pil-stats-rh');
      apres(rangee('Administration', 'Direction & secrétariat'), 'm13-evenements-indesirables', 'm13-evenements');
    });
  });

  testWidgets('Retours fournisseurs : « Nouveau retour » au stock, absent pour la Direction ; expédier sort du stock (mouvement) ; deux cartes ; filtres', (t) async {
    late String lotId;
    Magasin donnees() {
      final m = jeu();
      final l = lotEnStock(m);
      lotId = '${l['id']}';
      final c = m.collection('retoursFournisseurs');
      c.inserer({
        'id': 'R1', 'numero': 'RTF-ESSAI-1', 'fournisseur': 'Fournisseur Essai Un', 'motif': 'perime', 'motifLibelle': 'Périmé', 'produitId': l['produitId'], 'produit': 'Article essai',
        'lotId': l['id'], 'lot': l['numeroLot'], 'quantite': 5, 'valeur': 125, 'dateHeure': '2026-12-08T08:00:00'
      });
      c.inserer({
        'id': 'R2', 'numero': 'RTF-ESSAI-2', 'fournisseur': 'Fournisseur Essai Deux', 'motif': 'non_conforme', 'produitId': l['produitId'], 'produit': 'Article essai', 'lotId': l['id'],
        'lot': l['numeroLot'], 'quantite': 4, 'valeur': 400, 'expedieLe': '2026-12-07T08:00:00', 'dateHeure': '2026-12-06T08:00:00'
      });
      return m;
    }

    final m = donnees();
    await ouvrir(t, m, 'm7-retours-fournisseurs', 'stock');
    expect(cle('rtf:nouveau'), findsOneWidget);
    expect(find.byType(KpiSigh), findsNWidgets(3));
    expect(kpi(money(400)), findsOneWidget, reason: 'valeur à recouvrer : le retour expédié sans avoir');
    expect(cle('rtf:expedier:R1'), findsOneWidget);
    expect(cle('rtf:expedier:R2'), findsNothing, reason: 'déjà parti');
    expect(cle('rtf:avoir:R2'), findsOneWidget);
    expect(cle('mention:a-valider'), findsNothing, reason: 'bandeau « Motifs de retour » retiré de l’affichage le 11/12/2026');
    await reduit(t, 'etat', 'expedie', garde: 'RTF-ESSAI-2', retire: 'RTF-ESSAI-1');
    await reduit(t, 'fournisseur', 'Fournisseur Essai Un', garde: 'RTF-ESSAI-1', retire: 'RTF-ESSAI-2');
    await reduit(t, 'motif', 'non_conforme', garde: 'RTF-ESSAI-2', retire: 'RTF-ESSAI-1');
    final avantLot = m.collection('lots').parId(lotId)!['quantiteRestante'] as num;
    final avantMvts = m.collection('mouvements').toutes.length;
    await t.tap(cle('rtf:expedier:R1'));
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.text('Expédier').last);
    await t.pump(const Duration(milliseconds: 300));
    expect(m.collection('lots').parId(lotId)!['quantiteRestante'], avantLot - 5);
    expect(m.collection('mouvements').toutes.length, avantMvts + 1);
    expect(m.collection('mouvements').toutes.where((x) => x['justificatif'] == 'Retour fournisseur RTF-ESSAI-1').length, 1);
    expect(m.collection('retoursFournisseurs').parId('R1')!['expedieLe'], isNotNull);
    await t.pump(const Duration(seconds: 15));
    await ouvrir(t, donnees(), 'm7-retours-fournisseurs', 'direction');
    expect(cle('rtf:nouveau'), findsNothing);
    expect(cle('rtf:expedier:R1'), findsNothing);
  });

  testWidgets('Demandes des services : les dotations lues ; délivrer à la pharmacie seule ; « À viser » non calculable sans visa ; filtres', (t) async {
    Magasin donnees() {
      final m = jeu();
      final c = m.collection('dotations');
      c.inserer({
        'id': 'D1', 'service': 'Service Essai Un', 'date': '2026-12-08T08:00:00', 'statutDotation': 'en_attente', 'urgence': 'urgente',
        'lignes': [{'produitId': 'PRD0001', 'produit': 'Article essai', 'quantite': 2}]
      });
      c.inserer({
        'id': 'D2', 'service': 'Service Essai Deux', 'date': '2026-12-07T08:00:00', 'statutDotation': 'servi', 'dispensationId': 'DSP-ESSAI',
        'lignes': [{'produitId': 'PRD0001', 'produit': 'Article essai', 'quantite': 1}]
      });
      return m;
    }

    await ouvrir(t, donnees(), 'm6-demandes-services', 'stock');
    expect(cle('dem:nouveau'), findsOneWidget);
    expect(find.byType(KpiSigh), findsNWidgets(4));
    expect(kpi('—'), findsOneWidget, reason: 'visa du chef de service inactif : « à viser » non calculable, jamais 0');
    expect(cle('dem:delivrer:D1'), findsOneWidget);
    expect(cle('dem:receptionner:D2'), findsOneWidget);
    expect(cle('dem:viser:D1'), findsNothing, reason: 'geste « viser_service » : à personne d’origine');
    await reduit(t, 'etat', 'servie', garde: 'Service Essai Deux', retire: 'Service Essai Un');
    await reduit(t, 'urgence', 'urgente', garde: 'Service Essai Un', retire: 'Service Essai Deux');
    await reduit(t, 'service', 'Service Essai Deux', garde: 'Service Essai Deux', retire: 'Service Essai Un');
    await ouvrir(t, donnees(), 'm6-demandes-services', 'infirmier');
    expect(cle('dem:nouveau'), findsOneWidget, reason: 'le service demande');
    expect(cle('dem:delivrer:D1'), findsNothing, reason: 'le service ne délivre pas');
    await ouvrir(t, donnees(), 'm6-demandes-services', 'comptable');
    expect(cle('dem:nouveau'), findsNothing);
  });

  testWidgets('Kits d’urgence : « Nouveau kit » et « Contrôle périodique » ; réassortir un kit non conforme ; deux cartes ; filtres', (t) async {
    Magasin donnees() {
      final m = jeu();
      final c = m.collection('kitsUrgence');
      c.inserer({
        'id': 'K1', 'nom': 'Kit Essai Un', 'lieu': 'Urgences', 'composition': [{'produitId': 'PRD0001', 'produit': 'Article essai', 'quantite': 2}], 'controles': <Object?>[]
      });
      c.inserer({
        'id': 'K2', 'nom': 'Kit Essai Deux', 'lieu': 'Maternité', 'composition': [{'produitId': 'PRD0001', 'produit': 'Article essai', 'quantite': 2}],
        'controles': [
          {'date': '2026-12-05T08:00:00', 'par': 'Agent essai', 'manquants': [{'produitId': 'PRD0001', 'produit': 'Article essai', 'quantite': 2}]}
        ]
      });
      return m;
    }

    await ouvrir(t, donnees(), 'm6-kits-urgence', 'stock');
    expect(cle('kit:nouveau'), findsOneWidget);
    expect(cle('kit:controle-periodique'), findsOneWidget);
    expect(find.byType(KpiSigh), findsNWidgets(4));
    expect(cle('kit:reassortir:K2'), findsOneWidget);
    expect(cle('kit:reassortir:K1'), findsNothing, reason: 'jamais contrôlé : rien à réassortir');
    await reduit(t, 'etat', 'non_conforme', garde: 'Kit Essai Deux', retire: 'Kit Essai Un');
    await reduit(t, 'retard', 'oui', garde: 'Kit Essai Un', retire: 'Kit Essai Deux');
    await reduit(t, 'lieu', 'Maternité', garde: 'Kit Essai Deux', retire: 'Kit Essai Un');
    await ouvrir(t, donnees(), 'm6-kits-urgence', 'comptable');
    expect(cle('kit:nouveau'), findsNothing);
    expect(cle('kit:controler:K1'), findsNothing);
  });

  testWidgets('Rappels de lots : bloquer (geste) met les lots en quarantaine ; bénéficiaires en accès réservé ; deux cartes ; filtres', (t) async {
    late String lotId;
    Magasin donnees() {
      final m = jeu();
      final l = lotEnStock(m);
      lotId = '${l['id']}';
      final c = m.collection('rappelsLots');
      c.inserer({
        'id': 'A1', 'numero': 'RAL-ESSAI-1', 'produitId': l['produitId'], 'produit': 'Article essai', 'lots': [l['numeroLot']], 'source': 'fabricant', 'motif': 'Défaut essai',
        'dateRappel': '2026-12-07'
      });
      c.inserer({
        'id': 'A2', 'numero': 'RAL-ESSAI-2', 'produitId': 'PRD0001', 'produit': 'Article essai', 'lots': ['ZZZ-ESSAI'], 'source': 'autorite', 'motif': 'Défaut essai',
        'dateRappel': '2026-12-01', 'closLe': '2026-12-02T08:00:00', 'conclusion': 'Aucun en stock'
      });
      return m;
    }

    final m = donnees();
    await ouvrir(t, m, 'm6-rappels-lots', 'stock');
    expect(cle('ral:nouveau'), findsOneWidget);
    expect(find.byType(KpiSigh), findsNWidgets(4));
    expect(cle('ral:bloquer:A1'), findsOneWidget);
    expect(cle('ral:beneficiaires:A1'), findsNothing, reason: 'accès réservé');
    await reduit(t, 'etat', 'clos', garde: 'RAL-ESSAI-2', retire: 'RAL-ESSAI-1');
    await reduit(t, 'source', 'fabricant', garde: 'RAL-ESSAI-1', retire: 'RAL-ESSAI-2');
    await t.tap(cle('ral:bloquer:A1'));
    await t.pump(const Duration(milliseconds: 300));
    expect(m.collection('lots').parId(lotId)!['bloque'], isTrue);
    expect('${m.collection('lots').parId(lotId)!['motifBlocage']}', contains('RAL-ESSAI-1'));
    await t.pump(const Duration(seconds: 15));
    await ouvrir(t, donnees(), 'm6-rappels-lots', 'admin');
    expect(cle('ral:beneficiaires:A1'), findsOneWidget);
    await ouvrir(t, donnees(), 'm6-rappels-lots', 'direction');
    expect(cle('ral:nouveau'), findsNothing);
    expect(cle('ral:bloquer:A1'), findsNothing);
  });

  testWidgets('Rapprochement MECeF ↔ comptabilité : mois par mois, une carte ; justifier au comptable seul ; filtres mois et type d’écart', (t) async {
    Magasin donnees() {
      final m = jeu();
      // Deux mois que le jeu ne porte pas (le jeu couvre l'exercice 2026) : l'un concorde, l'autre a une facture normalisée non encaissée en comptabilité.
      m.collection('factures').inserer({'id': 'FX1', 'numero': 'FN-ESSAI-1', 'date': '2027-01-15', 'statutMecef': 'valide', 'montantTTC': 1000, 'reliquat': 0});
      m.collection('factures').inserer({'id': 'FX2', 'numero': 'FN-ESSAI-2', 'date': '2027-02-10', 'statutMecef': 'valide', 'montantTTC': 500, 'reliquat': 0});
      m.collection('ecritures').inserer({'id': 'EX1', 'numero': 'CAI-ESSAI-1', 'journal': 'CAI', 'date': '2027-01-15', 'compte': '571100', 'debit': 1000, 'credit': 0, 'pieceId': 'FX1', 'statut': 'brouillon'});
      m.collection('ecritures').inserer({'id': 'EX2', 'numero': 'CAI-ESSAI-1', 'journal': 'CAI', 'date': '2027-01-15', 'compte': '706000', 'debit': 0, 'credit': 1000, 'statut': 'brouillon'});
      return m;
    }

    final jan = moisAnnee(DateTime(2027, 1)), fev = moisAnnee(DateTime(2027, 2));
    await ouvrir(t, donnees(), 'mecef-rapprochement-compta', 'comptable');
    expect(find.byType(KpiSigh), findsNWidgets(4));
    expect(kpi(money(-500)), findsOneWidget, reason: 'l’écart du mois le plus récent retenu');
    expect(cle('rmc:justifier:2027-02'), findsOneWidget, reason: 'écart : la facture n’est pas encaissée en comptabilité');
    expect(cle('rmc:justifier:2027-01'), findsNothing, reason: 'concordant');
    expect(cle('rmc:detail:2027-01'), findsOneWidget);
    await reduit(t, 'mois', '2027-02', garde: fev, retire: jan);
    await reduit(t, 'type', 'concorde', garde: jan, retire: fev);
    await ouvrir(t, donnees(), 'mecef-rapprochement-compta', 'direction');
    expect(cle('rmc:justifier:2027-02'), findsNothing, reason: 'lecture seule');
  });

  testWidgets('Comptes de tiers & lettrage : « Lettrer » au détenteur du geste ; trois cartes ; filtres type, tiers, lettrage', (t) async {
    Magasin donnees() {
      final m = jeu();
      m.collection('ecritures').inserer({
        'id': 'ET1', 'numero': 'ESSAI-T1', 'journal': 'OD', 'date': '2026-12-08', 'echeance': '2026-12-01', 'compte': '411110', 'tiersNom': 'Tiers Essai Un', 'debit': 5000, 'credit': 0,
        'statut': 'brouillon'
      });
      m.collection('ecritures').inserer({
        'id': 'ET2', 'numero': 'ESSAI-T2', 'journal': 'OD', 'date': '2026-12-08', 'compte': '401100', 'tiersNom': 'Tiers Essai Deux', 'debit': 0, 'credit': 3000, 'lettrage': 'Z',
        'statut': 'brouillon'
      });
      return m;
    }

    await ouvrir(t, donnees(), 'm12-comptes-tiers', 'comptable');
    expect(cle('ct:lettrer'), findsOneWidget);
    expect(find.byType(KpiSigh), findsNWidgets(4));
    await filtrer(t, 'tiers', 'Tiers Essai Un');
    expect(find.textContaining('ESSAI-T1'), findsWidgets);
    expect(find.textContaining('ESSAI-T2'), findsNothing);
    expect(cle('ct:lettrer:ET1'), findsOneWidget);
    expect(kpi(money(5000)), findsWidgets, reason: 'solde, non lettré et échu de la ligne retenue');
    await filtrer(t, 'tiers', '');
    await filtrer(t, 'typeTiers', 'fournisseurs');
    await filtrer(t, 'lettre', 'oui');
    expect(find.textContaining('ESSAI-T2'), findsWidgets);
    expect(find.textContaining('ESSAI-T1'), findsNothing);
    expect(cle('ct:delettrer:ET2'), findsOneWidget);
    await ouvrir(t, donnees(), 'm12-comptes-tiers', 'aide_comptable');
    expect(cle('ct:lettrer'), findsNothing, reason: 'geste réservé « compta_lettrer »');
  });

  testWidgets('Clôture mensuelle : clôturer au comptable, rouvrir à la Direction ; une carte ; filtres ; un mois clos refuse ses écritures au moteur', (t) async {
    Magasin donnees() {
      final m = jeu();
      m.collection('cloturesMensuelles').inserer({'id': 'CLM1', 'mois': '2026-09', 'etat': 'clos', 'clotureLe': '2026-10-02T08:00:00', 'cloturePar': 'Agent Essai'});
      return m;
    }

    final sep = moisAnnee(DateTime(2026, 9)), oct = moisAnnee(DateTime(2026, 10));
    final m = donnees();
    await ouvrir(t, m, 'm12-cloture-mensuelle', 'comptable');
    expect(cle('clm:controles'), findsOneWidget);
    expect(cle('clm:cloturer'), findsOneWidget);
    expect(find.byType(KpiSigh), findsNWidgets(4));
    // ADAPTÉ (décision du 09/12/2026, K6) : rouvrir un mois clos = Direction, administrateur ET comptable.
    expect(cle('clm:rouvrir:2026-09'), findsOneWidget, reason: 'K6 : le comptable rouvre aussi');
    await reduit(t, 'etat', 'clos', garde: sep, retire: oct);
    await reduit(t, 'mois', '2026-10', garde: oct, retire: sep);
    expect(() => m.collection('ecritures').inserer({'numero': 'OD-ESSAI', 'journal': 'OD', 'date': '2026-09-15', 'compte': '571100', 'debit': 1, 'credit': 0}),
        throwsA(isA<EcritureRefusee>()), reason: 'mois clos : aucune écriture ne s’y ajoute');
    await ouvrir(t, donnees(), 'm12-cloture-mensuelle', 'direction');
    expect(cle('clm:rouvrir:2026-09'), findsOneWidget);
    expect(cle('clm:cloturer'), findsNothing);
    expect(cle('clm:controles'), findsNothing);
  });

  testWidgets('Export comptable : « Exporter » au comptable, absent pour la Direction ; aucune carte ; historique, télécharger à nouveau ; filtre format', (t) async {
    Magasin donnees() {
      final m = jeu();
      final c = m.collection('exportsComptables');
      c.inserer({'id': 'X1', 'dateHeure': '2026-12-01T08:00:00', 'du': '2026-11-01', 'au': '2026-11-30', 'journal': 'CAI', 'format': 'fec', 'lignes': 3, 'par': 'Exporteur Essai Un'});
      c.inserer({'id': 'X2', 'dateHeure': '2026-12-02T08:00:00', 'du': '2026-11-01', 'au': '2026-11-30', 'journal': '', 'format': 'sage_saari', 'lignes': 5, 'par': 'Exporteur Essai Deux'});
      return m;
    }

    await ouvrir(t, donnees(), 'm12-export-comptable', 'comptable');
    expect(cle('exc:exporter'), findsOneWidget);
    expect(find.byType(KpiSigh), findsNothing);
    expect(cle('exc:retelecharger:X1'), findsOneWidget);
    await reduit(t, 'format', 'sage_saari', garde: 'Exporteur Essai Deux', retire: 'Exporteur Essai Un');
    await reduit(t, 'journalAffiche', 'CAI', garde: 'Exporteur Essai Un', retire: 'Exporteur Essai Deux');
    await ouvrir(t, donnees(), 'm12-export-comptable', 'direction');
    expect(cle('exc:exporter'), findsNothing);
  });

  testWidgets('Accords préalables : le registre des bons ; accorder/refuser au Responsable Assurance ; renouveler ; deux cartes ; filtres', (t) async {
    Magasin donnees() {
      final m = jeu();
      final c = m.collection('bonsPriseEnCharge');
      c.inserer({
        'id': 'B1', 'numeroBon': 'AP-ESSAI-1', 'assureur': 'CIE-ESSAI-1', 'assureurNom': 'Compagnie Essai Un', 'patientId': 'PX', 'patient': 'Patient Essai', 'patientCode': 'X/1/26',
        'objet': 'Séances essai', 'statutBon': 'en_attente', 'creeLe': '2026-12-01', 'statut': 'actif'
      });
      c.inserer({
        'id': 'B2', 'numeroBon': 'AP-ESSAI-2', 'assureur': 'CIE-ESSAI-2', 'assureurNom': 'Compagnie Essai Deux', 'patientId': 'PY', 'patient': 'Patient Essai Bis', 'patientCode': 'X/2/26',
        'objet': 'Hospitalisation essai', 'statutBon': 'validee', 'validiteAu': '2026-12-10', 'creeLe': '2026-11-20', 'statut': 'actif'
      });
      return m;
    }

    await ouvrir(t, donnees(), 'm9-accords-prealables', 'responsable_assurance');
    expect(cle('ap:nouveau'), findsOneWidget);
    expect(find.byType(KpiSigh), findsNWidgets(4));
    expect(cle('ap:accorder:B1'), findsOneWidget);
    expect(cle('ap:refuser:B1'), findsOneWidget);
    expect(cle('ap:renouveler:B2'), findsOneWidget);
    expect(cle('ap:accorder:B2'), findsNothing, reason: 'déjà accordé');
    await reduit(t, 'proche', 'oui', garde: 'AP-ESSAI-2', retire: 'AP-ESSAI-1');
    await reduit(t, 'statutLu', 'en_attente', garde: 'AP-ESSAI-1', retire: 'AP-ESSAI-2');
    await reduit(t, 'compagnie', 'Compagnie Essai Deux', garde: 'AP-ESSAI-2', retire: 'AP-ESSAI-1');
    await reduit(t, 'acte', 'Séances essai', garde: 'AP-ESSAI-1', retire: 'AP-ESSAI-2');
    // ADAPTÉ (décision du 09/12/2026, K8) : accorder / refuser = Responsable Assurance, administrateur, Direction ET comptable ; ni le caissier ni l'aide-comptable.
    await ouvrir(t, donnees(), 'm9-accords-prealables', 'comptable');
    expect(cle('ap:accorder:B1'), findsOneWidget, reason: 'K8 : le comptable accorde ou refuse');
    for (final r in ['caissier', 'aide_comptable']) {
      await ouvrir(t, donnees(), 'm9-accords-prealables', r);
      expect(cle('ap:accorder:B1'), findsNothing, reason: 'K8 : $r');
    }
    await ouvrir(t, donnees(), 'm9-accords-prealables', 'direction');
    expect(cle('ap:nouveau'), findsNothing);
  });

  testWidgets('Extrait de compte assureur et Statistiques des assurances : lecture seule ; deux et quatre cartes', (t) async {
    await ouvrir(t, jeu(), 'm9-extrait-compte', 'comptable');
    expect(find.byType(KpiSigh), findsNWidgets(2));
    await ouvrir(t, jeu(), 'pil-stats-assurances', 'direction');
    expect(find.byType(KpiSigh), findsNWidgets(4));
    expect(find.byType(KpiSigh).evaluate().length, lessThanOrEqualTo(4));
  });

  testWidgets('Événements indésirables : déclarer (notification sans nom), clore à la Direction seule ; deux cartes ; filtres', (t) async {
    Magasin donnees() {
      final m = jeu();
      final c = m.collection('evenementsIndesirables');
      c.inserer({
        'id': 'E1', 'numero': 'EIN-ESSAI-1', 'type': 'chute', 'typeLibelle': 'Chute', 'gravite': 'critique', 'graviteLibelle': 'Critique', 'service': 'Service Essai Un',
        'dateEvenement': '2026-12-07', 'description': 'Chute au lever du lit'
      });
      c.inserer({
        'id': 'E2', 'numero': 'EIN-ESSAI-2', 'type': 'medicament', 'typeLibelle': 'Médicament', 'gravite': 'mineur', 'graviteLibelle': 'Mineur', 'service': 'Service Essai Deux',
        'dateEvenement': '2026-12-05', 'description': 'Erreur de dose rattrapée', 'analyseLe': '2026-12-06T08:00:00', 'actionLe': '2026-12-06T09:00:00'
      });
      return m;
    }

    final m = donnees();
    await ouvrir(t, m, 'm13-evenements-indesirables', 'infirmier');
    expect(cle('ei:declarer'), findsOneWidget);
    expect(find.byType(KpiSigh), findsNWidgets(2));
    expect(cle('ei:analyser:E1'), findsOneWidget);
    expect(cle('ei:clore:E2'), findsNothing, reason: 'geste réservé');
    await reduit(t, 'gravite', 'critique', garde: 'EIN-ESSAI-1', retire: 'EIN-ESSAI-2');
    await reduit(t, 'etat', 'action', garde: 'EIN-ESSAI-2', retire: 'EIN-ESSAI-1');
    await reduit(t, 'type', 'medicament', garde: 'EIN-ESSAI-2', retire: 'EIN-ESSAI-1');
    await reduit(t, 'service', 'Service Essai Un', garde: 'EIN-ESSAI-1', retire: 'EIN-ESSAI-2');
    // Déclarer : la notification dit le NOMBRE seul (E8), jamais le déclarant.
    final avant = m.collection('notifications').toutes.length;
    await t.tap(cle('ei:declarer'));
    await t.pump(const Duration(milliseconds: 300));
    final f = formulaireOuvert(t);
    f.poser('type', 'chute');
    f.poser('gravite', 'critique');
    final service = optionsServices().isEmpty ? 'Service Essai Un' : optionsServices().first.valeur;
    f.poser('service', service);
    f.poser('description', 'Chute dans le couloir, sol mouillé');
    await t.pump(const Duration(milliseconds: 100));
    await t.tap(find.text('Déclarer').last);
    await t.pump(const Duration(milliseconds: 300));
    final ei = m.collection('evenementsIndesirables').toutes.firstWhere((x) => '${x['numero']}'.startsWith('EIN-2026-'));
    expect(ei['declarePar'], isNotNull, reason: 'RG-12 : aucune action anonyme');
    final n = m.collection('notifications').toutes;
    expect(n.length, avant + 1);
    final notif = n.firstWhere((x) => x['type'] == 'evenement_indesirable');
    expect(notif['libelle'], '1 événement indésirable déclaré');
    expect(notif['priorite'], 'haute', reason: 'gravité comptée « grave »');
    expect(notif['poste'], 'geste:$gesteEiClore');
    for (final champ in ['libelle', 'detail']) {
      expect('${notif[champ]}', isNot(contains('${ei['declarePar']}')), reason: champ);
    }
    await t.pump(const Duration(seconds: 15));
    await ouvrir(t, donnees(), 'm13-evenements-indesirables', 'direction');
    expect(cle('ei:clore:E2'), findsOneWidget);
    await ouvrir(t, donnees(), 'm13-evenements-indesirables', 'reception');
    expect(cle('ei:declarer'), findsNothing);
    expect(cle('ei:analyser:E1'), findsNothing);
  });
}
