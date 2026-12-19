// LOT 1 DES ÉCRANS (Direction, 08/12/2026 : `docs/suivi/LOTS-ECRANS-2026-12-08.md`, placement : `docs/prd/PROPOSITION-RUBANS-PARCOURS-2026-12-08.md`, arbitré).
// Onze écrans nouveaux et la finition des statistiques des dotations : place au ruban, droits dérivés de l'écran voisin, boutons d'en-tête présents pour un rôle
// qui écrit et ABSENTS sinon, quatre cartes au plus, chaque filtre du bandeau réduit la liste, actions de ligne.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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

/// Pose un axe du bandeau de filtres (le premier formulaire du bandeau du kit).
Future<void> filtrer(WidgetTester t, String nom, String valeur) async {
  final f = t.widget<PilChamp>(find.descendant(of: find.byType(FiltresTableauBord), matching: find.byType(PilChamp)).first);
  f.maitre.poser(nom, valeur);
  await t.pump(const Duration(milliseconds: 300));
}

/// Le filtre [nom] = [valeur] retire [retire] et garde [garde].
Future<void> reduit(WidgetTester t, String nom, String valeur, {required String garde, required String retire}) async {
  expect(find.textContaining(retire), findsWidgets, reason: 'visible sans filtre : $retire');
  await filtrer(t, nom, valeur);
  expect(find.textContaining(retire), findsNothing, reason: 'le filtre « $nom » retire $retire');
  expect(find.textContaining(garde), findsWidgets, reason: 'le filtre « $nom » garde $garde');
  await filtrer(t, nom, '');
}

void kpisAuPlus(int n) => expect(find.byType(KpiSigh).evaluate().length, lessThanOrEqualTo(n));

Magasin jeu() => Magasin.depuisDossier(Magasin.collectionsDuJeu);

void main() {
  setUpAll(() => SessionCaissePoste.desactiveEnEssai = true);
  setUpAll(chargerPolices);
  setUp(() => ImpressionPoste.enregistrer = (pdf, nom) async => '/faux/$nom.pdf');
  tearDown(ToastsSigh.viderPourTests);

  group('navigation', () {
    const modeles = {
      'm2-venues-jour': 'm2-file-attente',
      'm2-tri-arrivee': 'm2-file-attente',
      'm3-transmissions': 'm3-surveillance',
      'm3-evaluations-infirmieres': 'm3-surveillance',
      'm3-bilan-hydrique': 'm3-surveillance',
      'm3-transferts-services': 'm3-admissions',
      'm4-salle-naissance': 'm4-partogramme',
      'm4-vaccination-nouveau-ne': 'm4-accouchements',
      'm8-cautions': 'm8-caisse',
      'm8-file-encaissement': 'm8-caisse',
      'm8-recettes-caissiers': 'm8-recettes',
    };

    test('les onze écrans : droits de lecture et d’écriture de l’écran voisin, rôle par rôle', () {
      for (final e in modeles.entries) {
        expect(nav.manifeste.ecran(e.key), isNotNull, reason: e.key);
        for (final role in nav.matrice.roles) {
          expect(nav.matrice.peutVoir(role, e.key), nav.matrice.peutVoir(role, e.value), reason: '${e.key} / $role');
        }
      }
    });

    List<String> rangee(String domaine, String label) =>
        nav.manifeste.rangees.firstWhere((r) => r.domaine == domaine && r.label == label && !r.alias, orElse: () => throw StateError('$domaine › $label absent')).ecrans;

    test('« Accueil du jour » en TÊTE du ruban Accueil : Venues du jour, puis Tri à l’arrivée', () {
      final r = nav.manifeste.rangees.where((r) => r.domaine == 'Accueil' && !r.alias).toList();
      expect(r.first.label, DonneesNavigation.libelleRangeeAccueilDuJour);
      expect(r.first.ecrans, ['m2-venues-jour', 'm2-tri-arrivee']);
      expect(nav.manifeste.ecran('m2-venues-jour')!.domaine, 'Accueil');
      // Une seule entrée par écran au ruban.
      for (final id in modeles.keys) {
        expect(nav.manifeste.rangees.where((x) => !x.alias && x.ecrans.contains(id)).length, 1, reason: id);
      }
    });

    test('RD-N42 (nuit du 08 au 09/12) : places des écrans non placés ; « Mon espace » et « Mon compte » hors des rubans', () {
      final h = rangee('Hospitalisation', DonneesNavigation.libelleRangeeHospitalisationSurveillance);
      expect(h.take(3), [DonneesNavigation.ecranPosteSoins, 'm3-admissions', 'm3-observation']);
      final ph = rangee('Logistique', 'Pharmacie & Stocks');
      expect(ph.indexOf('m6-mouvements'), ph.indexOf('m6-transferts') + 1);
      final b = rangee('RH', 'Badges & vie au travail');
      expect(b.indexOf('m10-badges-modeles'), b.indexOf('m10-badges-impression') + 1);
      final rp = rangee('Système', 'Règles & paramètres');
      expect(rp.indexOf('cfg-smtp'), rp.indexOf('cfg-notifications') + 1);
      final d = rangee('Pilotage', 'Tableaux de bord par poste');
      expect(d.indexOf('dash-medecin'), d.indexOf('dash-infirmier') + 1);
      for (final id in DonneesNavigation.ecransMenuProfil) {
        expect(nav.manifeste.rangees.where((r) => !r.alias && r.ecrans.contains(id)), isEmpty, reason: id);
        expect(nav.manifeste.ecran(id), isNotNull, reason: '$id reste au manifeste (menu du profil, recherche)');
      }
    });

    test('nuit du 08 au 09/12 : « Bons de retour et remboursements » est un onglet de « Remboursements & annulations »', () {
      expect(DonneesNavigation.ecranOuvert(DonneesNavigation.ecranRemboursementsCaisse), 'm8-remboursements');
      expect(nav.manifeste.rangees.where((r) => !r.alias && r.ecrans.contains(DonneesNavigation.ecranRemboursementsCaisse)), isEmpty);
      for (final role in ['caissier', 'comptable', 'admin']) {
        expect(nav.matrice.peutVoir(role, 'm8-remboursements'), isTrue, reason: role);
      }
    });

    test('Hospitalisation & surveillance, Suivi & soins, Encaissements & caisse : l’ordre du document arbitré', () {
      final h = rangee('Hospitalisation', DonneesNavigation.libelleRangeeHospitalisationSurveillance);
      // Nuit du 08 au 09/12 (RD-N42) : « Mise en observation » se range entre les admissions et les transmissions.
      expect(h.indexOf('m3-transmissions'), h.indexOf('m3-observation') + 1);
      expect(h.indexOf('m3-evaluations-infirmieres'), h.indexOf('m3-surveillance') + 1);
      expect(h.indexOf('m3-bilan-hydrique'), h.indexOf('m3-glasgow') + 1);
      expect(h.indexOf('m3-transferts-services'), h.indexOf('m3-transfusion') + 1);
      final mat = rangee('Maternité', DonneesNavigation.libelleRangeeMatSuivi);
      expect(mat.indexOf('m4-salle-naissance'), mat.indexOf('m4-partogramme') - 1);
      expect(mat.indexOf('m4-vaccination-nouveau-ne'), mat.indexOf('m4-dossier-bebe') + 1);
      final ca = rangee('Caisse', DonneesNavigation.libelleRangeeCaisseEncaissements);
      expect(ca.indexOf('m8-file-encaissement'), ca.indexOf('m8-sessions-caisse') + 1);
      expect(ca.indexOf('m8-cautions'), ca.indexOf('m8-reliquats') + 1);
      expect(ca.indexOf('m8-recettes-caissiers'), ca.indexOf('m8-recettes') + 1);
    });
  });

  testWidgets('Venues du jour : lecture seule, quatre cartes, filtres étape et service, actions de ligne', (t) async {
    final m = jeu();
    final fa = m.collection('fileAttente');
    fa.inserer({'id': 'K1', 'numero': 'C-001', 'poste': 'consultation', 'posteLabel': 'Consultation', 'patient': 'Venue Essai Un', 'patientCode': 'E/1/26', 'arriveeLe': '2026-12-08T08:00:00', 'etape': 'constantes', 'etat': 'attente'});
    fa.inserer({'id': 'K2', 'numero': 'L-001', 'poste': 'laboratoire', 'posteLabel': 'Laboratoire', 'patient': 'Venue Essai Deux', 'patientCode': 'E/2/26', 'arriveeLe': '2026-12-08T09:00:00', 'etat': 'attente'});
    await ouvrir(t, m, 'm2-venues-jour', 'reception');
    expect(find.byType(KpiSigh), findsNWidgets(4));
    expect(find.byKey(const Key('tb:exporter:venues-du-jour')), findsOneWidget);
    expect(find.byKey(const Key('tb:imprimer:venues-du-jour')), findsOneWidget);
    expect(find.byKey(const Key('venues:dossier:K1')), findsOneWidget);
    expect(find.byKey(const Key('venues:suivante:K1')), findsOneWidget);
    await reduit(t, 'etape', 'constantes', garde: 'Venue Essai Un', retire: 'Venue Essai Deux');
    await reduit(t, 'service', 'Laboratoire', garde: 'Venue Essai Deux', retire: 'Venue Essai Un');
    await reduit(t, 'tranche', '08', garde: 'Venue Essai Un', retire: 'Venue Essai Deux');
    await filtrer(t, 'assure', 'oui');
    expect(find.textContaining('Venue Essai'), findsNothing, reason: 'aucun des deux n’est assuré');
  });

  testWidgets('Tri à l’arrivée : « Nouveau tri » pour l’accueil, absent pour la Direction ; aucune carte ; filtres ; orienter, réévaluer', (t) async {
    Magasin avecTris() {
      final m = jeu();
      final c = m.collection('trisArrivee');
      c.inserer({'id': 'TA1', 'numero': 'TRI-URGENT', 'dateHeure': '2026-12-08T09:00:00', 'motif': 'Chute', 'priorite': 'urgent', 'orientationProposee': 'urgences', 'statut': 'en_attente'});
      c.inserer({'id': 'TA2', 'numero': 'TRI-CALME', 'dateHeure': '2026-12-08T09:30:00', 'motif': 'Toux', 'priorite': 'non_urgent', 'orientationProposee': 'file', 'statut': 'oriente', 'orientation': 'file'});
      return m;
    }

    await ouvrir(t, avecTris(), 'm2-tri-arrivee', 'reception');
    expect(find.byKey(const Key('tri:nouveau')), findsOneWidget);
    expect(find.byType(KpiSigh), findsNothing);
    expect(find.byKey(const Key('tri:orienter:TA1')), findsOneWidget);
    expect(find.byKey(const Key('tri:reevaluer:TA1')), findsOneWidget);
    expect(find.byKey(const Key('tri:orienter:TA2')), findsNothing, reason: 'déjà orientée');
    expect(find.byKey(const Key('mention:a-valider')), findsOneWidget);
    await reduit(t, 'prioriteEnVigueur', 'urgent', garde: 'TRI-URGENT', retire: 'TRI-CALME');
    await reduit(t, 'orientationAffichee', 'file', garde: 'TRI-CALME', retire: 'TRI-URGENT');
    await reduit(t, 'etat', 'oriente', garde: 'TRI-CALME', retire: 'TRI-URGENT');
    await ouvrir(t, avecTris(), 'm2-tri-arrivee', 'direction');
    expect(find.byKey(const Key('tri:nouveau')), findsNothing);
    expect(find.byKey(const Key('tri:orienter:TA1')), findsNothing);
  });

  Magasin hospitalisation() {
    final m = jeu();
    final adm = m.collection('admissions');
    adm.inserer({'id': 'ADM-E1', 'statut': 'en_cours', 'lit': 'A1 LIT1', 'chambre': 'A1', 'patient': 'Hospi Essai Un', 'patientCode': 'H/1/26', 'patientId': 'PH1', 'dateEntree': '2026-12-07'});
    adm.inserer({'id': 'ADM-E2', 'statut': 'en_cours', 'lit': 'B1 LIT1', 'chambre': 'B1', 'patient': 'Hospi Essai Deux', 'patientCode': 'H/2/26', 'patientId': 'PH2', 'dateEntree': '2026-12-07'});
    return m;
  }

  testWidgets('Transmissions infirmières : en-tête pour l’infirmier, absent pour la Direction ; filtres garde, cible, service ; valider', (t) async {
    Magasin donnees() {
      final m = hospitalisation();
      final c = m.collection('transmissionsInfirmieres');
      c.inserer({'id': 'TR1', 'admissionId': 'ADM-E1', 'patient': 'Hospi Essai Un', 'service': 'Aile A — Médecine', 'lit': 'A1 LIT1', 'garde': 'Matin', 'cible': 'Douleur', 'actions': 'x', 'dateHeure': '2026-12-08T08:00:00'});
      c.inserer({'id': 'TR2', 'admissionId': 'ADM-E2', 'patient': 'Hospi Essai Deux', 'service': 'Aile B — Maternité', 'lit': 'B1 LIT1', 'garde': 'Nuit', 'cible': 'Respiration', 'actions': 'y', 'dateHeure': '2026-12-08T02:00:00', 'validee': true});
      return m;
    }

    await ouvrir(t, donnees(), 'm3-transmissions', 'infirmier');
    expect(find.byKey(const Key('transmissions:nouveau')), findsOneWidget);
    expect(find.byKey(const Key('transmissions:releve')), findsOneWidget);
    expect(find.byType(KpiSigh), findsNothing);
    expect(find.byKey(const Key('transmissions:valider:TR1')), findsOneWidget);
    expect(find.byKey(const Key('transmissions:valider:TR2')), findsNothing, reason: 'validée : intangible');
    expect(find.byKey(const Key('transmissions:modifier:TR2')), findsNothing);
    expect(find.byKey(const Key('transmissions:historique:TR1')), findsOneWidget);
    await reduit(t, 'garde', 'Nuit', garde: 'Hospi Essai Deux', retire: 'Hospi Essai Un');
    await reduit(t, 'cible', 'Douleur', garde: 'Hospi Essai Un', retire: 'Hospi Essai Deux');
    await reduit(t, 'service', 'Aile A — Médecine', garde: 'Hospi Essai Un', retire: 'Hospi Essai Deux');
    await t.tap(find.byKey(const Key('transmissions:valider:TR1')));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('transmissions:valider:TR1')), findsNothing);
    await t.pump(const Duration(seconds: 15));
    await ouvrir(t, donnees(), 'm3-transmissions', 'direction');
    expect(find.byKey(const Key('transmissions:nouveau')), findsNothing);
    expect(find.byKey(const Key('transmissions:valider:TR1')), findsNothing);
  });

  testWidgets('Évaluations infirmières : deux cartes, filtres grille et niveau, réévaluer, évolution', (t) async {
    Magasin donnees() {
      final m = hospitalisation();
      final c = m.collection('evaluationsInfirmieres');
      c.inserer({'id': 'EV1', 'admissionId': 'ADM-E1', 'patient': 'Hospi Essai Un', 'service': 'Aile A — Médecine', 'grille': 'eva', 'score': 8, 'dateHeure': '2026-12-06T08:00:00'});
      c.inserer({'id': 'EV2', 'admissionId': 'ADM-E2', 'patient': 'Hospi Essai Deux', 'service': 'Aile B — Maternité', 'grille': 'braden', 'score': 20, 'dateHeure': '2026-12-08T08:00:00'});
      return m;
    }

    await ouvrir(t, donnees(), 'm3-evaluations-infirmieres', 'infirmier');
    expect(find.byKey(const Key('evaluations:nouveau')), findsOneWidget);
    expect(find.byType(KpiSigh), findsNWidgets(4));
    kpisAuPlus(4);
    expect(find.byKey(const Key('evaluations:reevaluer:EV1')), findsOneWidget);
    expect(find.byKey(const Key('evaluations:evolution:EV1')), findsOneWidget);
    await reduit(t, 'grille', 'braden', garde: 'Hospi Essai Deux', retire: 'Hospi Essai Un');
    await reduit(t, 'niveau', 'eleve', garde: 'Hospi Essai Un', retire: 'Hospi Essai Deux');
    await reduit(t, 'retard', 'oui', garde: 'Hospi Essai Un', retire: 'Hospi Essai Deux');
    await ouvrir(t, donnees(), 'm3-evaluations-infirmieres', 'direction');
    expect(find.byKey(const Key('evaluations:nouveau')), findsNothing);
  });

  testWidgets('Bilan hydrique & drains : saisir et fiche 24 h, filtres drain et bornes, clôturer, ajouter un drain', (t) async {
    Magasin donnees() {
      final m = hospitalisation();
      final c = m.collection('bilansHydriques');
      c.inserer({
        'id': 'BH1', 'admissionId': 'ADM-E1', 'patient': 'Hospi Essai Un', 'lit': 'A1 LIT1', 'service': 'Aile A — Médecine', 'debut': '2026-12-08T06:00:00',
        'drains': [{'id': 'DR1', 'type': 'Redon', 'site': 'Abdomen'}],
        'mouvements': [{'sens': 'entree', 'nature': 'Perfusion', 'volume': 3000}]
      });
      c.inserer({'id': 'BH2', 'admissionId': 'ADM-E2', 'patient': 'Hospi Essai Deux', 'lit': 'B1 LIT1', 'service': 'Aile B — Maternité', 'debut': '2026-12-08T07:00:00', 'drains': [], 'mouvements': []});
      return m;
    }

    await ouvrir(t, donnees(), 'm3-bilan-hydrique', 'infirmier');
    expect(find.byKey(const Key('bilan:saisir')), findsOneWidget);
    expect(find.byKey(const Key('bilan:fiche24h')), findsOneWidget);
    expect(find.byType(KpiSigh), findsNothing);
    expect(find.byKey(const Key('bilan:cloturer:BH1')), findsOneWidget);
    expect(find.byKey(const Key('bilan:drain:BH1')), findsOneWidget);
    await reduit(t, 'drainActif', 'oui', garde: 'Hospi Essai Un', retire: 'Hospi Essai Deux');
    await reduit(t, 'horsBornes', 'non', garde: 'Hospi Essai Deux', retire: 'Hospi Essai Un');
    await t.tap(find.byKey(const Key('bilan:cloturer:BH1')));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('BILAN_PERIODE_EN_COURS'), findsWidgets, reason: 'refus nommé : les 24 h ne sont pas écoulées');
    await t.pump(const Duration(seconds: 15));
    await ouvrir(t, donnees(), 'm3-bilan-hydrique', 'direction');
    expect(find.byKey(const Key('bilan:saisir')), findsNothing);
  });

  testWidgets('Transferts entre services : « Nouveau transfert », une carte, filtres, prise en charge et annulation avant elle seulement', (t) async {
    Magasin donnees() {
      final m = hospitalisation();
      final c = m.collection('transfertsServices');
      c.inserer({'id': 'TS1', 'admissionId': 'ADM-E1', 'patient': 'Hospi Essai Un', 'serviceOrigine': 'Aile A — Médecine', 'litOrigine': 'A1 LIT1', 'serviceDestination': 'Aile C — VIP', 'litDestination': 'C1 LIT1', 'motif': 'Confort', 'etat': 'demande', 'dateHeure': '2026-12-08T09:00:00'});
      c.inserer({'id': 'TS2', 'admissionId': 'ADM-E2', 'patient': 'Hospi Essai Deux', 'serviceOrigine': 'Aile B — Maternité', 'litOrigine': 'B1 LIT1', 'serviceDestination': 'Aile A — Médecine', 'litDestination': 'A2 LIT1', 'motif': 'Avis', 'etat': 'pris_en_charge', 'dateHeure': '2026-12-07T09:00:00'});
      return m;
    }

    await ouvrir(t, donnees(), 'm3-transferts-services', 'infirmier');
    expect(find.byKey(const Key('transferts:nouveau')), findsOneWidget);
    expect(find.byType(KpiSigh), findsNWidgets(4));
    expect(find.byKey(const Key('transferts:annuler:TS1')), findsOneWidget);
    expect(find.byKey(const Key('transferts:prise:TS1')), findsOneWidget);
    expect(find.byKey(const Key('transferts:annuler:TS2')), findsNothing, reason: 'pris en charge : ne s’annule plus');
    await reduit(t, 'serviceOrigine', 'Aile B — Maternité', garde: 'Hospi Essai Deux', retire: 'Hospi Essai Un');
    await reduit(t, 'serviceDestination', 'Aile C — VIP', garde: 'Hospi Essai Un', retire: 'Hospi Essai Deux');
    await reduit(t, 'etat', 'demande', garde: 'Hospi Essai Un', retire: 'Hospi Essai Deux');
    await ouvrir(t, donnees(), 'm3-transferts-services', 'direction');
    expect(find.byKey(const Key('transferts:nouveau')), findsNothing);
    expect(find.byKey(const Key('transferts:prise:TS1')), findsNothing);
  });

  testWidgets('Tableau de la salle de naissance : lecture seule, quatre cartes, filtres d’alerte, ouvrir le partogramme', (t) async {
    final m = jeu();
    final p = m.collection('partogrammes');
    p.inserer({'id': 'PE1', 'patient': 'Parturiente Essai Une', 'patientCode': 'S/1/26', 'lit': 'B2 LIT2', 'debut': '2026-12-08T06:00:00', 'clos': false, 'mesures': [{'heure': 0, 'dilatation': 4, 'bdf': 140}, {'heure': 2, 'dilatation': 5, 'bdf': 140}]});
    p.inserer({'id': 'PE2', 'patient': 'Parturiente Essai Deux', 'patientCode': 'S/2/26', 'lit': 'B3 LIT1', 'debut': '2026-12-08T09:45:00', 'clos': false, 'mesures': [{'heure': 0, 'dilatation': 5, 'bdf': 140}]});
    await ouvrir(t, m, 'm4-salle-naissance', 'sage_femme');
    expect(find.byType(KpiSigh), findsNWidgets(4));
    expect(find.byKey(const Key('salle:partogramme:PE1')), findsOneWidget);
    expect(find.byKey(const Key('mention:a-valider')), findsOneWidget);
    expect(find.byKey(const Key('tb:imprimer:salle-naissance')), findsOneWidget);
    for (final mot in ['Nouveau', 'Archiver']) {
      expect(find.textContaining(mot), findsNothing, reason: 'lecture seule : $mot');
    }
    await reduit(t, 'enAlerte', 'oui', garde: 'Parturiente Essai Une', retire: 'Parturiente Essai Deux');
    await reduit(t, 'alerte', 'ligne_alerte', garde: 'Parturiente Essai Une', retire: 'Parturiente Essai Deux');
    await reduit(t, 'lit', 'B3 LIT1', garde: 'Parturiente Essai Deux', retire: 'Parturiente Essai Une');
  });

  testWidgets('Vaccination du nouveau-né : « Enregistrer une vaccination » pour la sage-femme, absent pour la Direction ; filtres ; saisir', (t) async {
    Magasin donnees() {
      final m = jeu();
      m.collection('naissances').inserer({'id': 'NE1', 'mere': 'Mere Essai Vaccin', 'mereCode': 'V/1/26', 'dateHeure': '2026-12-08T05:00:00', 'vivant': true});
      return m;
    }

    await ouvrir(t, donnees(), 'm4-vaccination-nouveau-ne', 'sage_femme');
    expect(find.byKey(const Key('vnn:nouveau')), findsOneWidget);
    kpisAuPlus(4);
    expect(find.byKey(const Key('vnn:saisir:NE1')), findsOneWidget);
    expect(find.byKey(const Key('vnn:voir:NE1')), findsOneWidget);
    expect(find.byKey(const Key('mention:a-valider')), findsOneWidget);
    await filtrer(t, 'manque', 'non');
    expect(find.textContaining('Mere Essai Vaccin'), findsNothing, reason: 'complets seulement : le nouveau-né sans vaccin disparaît');
    await filtrer(t, 'manque', '');
    await filtrer(t, 'statut', 'a_renseigner');
    expect(find.textContaining('Mere Essai Vaccin'), findsWidgets);
    await filtrer(t, 'statut', '');
    await ouvrir(t, donnees(), 'm4-vaccination-nouveau-ne', 'direction');
    expect(find.byKey(const Key('vnn:nouveau')), findsNothing);
    expect(find.byKey(const Key('vnn:saisir:NE1')), findsNothing);
  });

  Magasin caisse() {
    final m = jeu();
    m.collection('factures').inserer({'id': 'FE1', 'numero': 'FC-ESSAI-1', 'type': 'Pharmacie', 'patient': 'Caisse Essai Un', 'patientCode': 'C/1/26', 'reliquat': 3000, 'lignes': [{'id': 'L1', 'partPatient': 3000}]});
    m.collection('factures').inserer({'id': 'FE2', 'numero': 'FC-ESSAI-2', 'type': 'Consultation', 'patient': 'Caisse Essai Deux', 'patientCode': 'C/2/26', 'reliquat': 5000, 'lignes': [{'id': 'L1', 'partPatient': 5000}]});
    final ta = m.collection('taches');
    ta.inserer({'id': 'TE1', 'type': 'encaissement', 'statut': 'en_attente', 'factureId': 'FE1', 'ordonnanceId': 'O1', 'reference': 'FC-ESSAI-1', 'patient': 'Caisse Essai Un', 'patientCode': 'C/1/26', 'creeLe': '2026-12-08T08:00:00'});
    ta.inserer({'id': 'TE2', 'type': 'encaissement', 'statut': 'en_attente', 'factureId': 'FE2', 'reference': 'FC-ESSAI-2', 'patient': 'Caisse Essai Deux', 'patientCode': 'C/2/26', 'creeLe': '2026-12-08T09:00:00', 'urgent': true});
    return m;
  }

  testWidgets('File d’encaissement : « Encaisser » pour le caissier, absent pour la Direction ; filtres origine et urgence', (t) async {
    await ouvrir(t, caisse(), 'm8-file-encaissement', 'caissier');
    kpisAuPlus(4);
    // Le jeu livré porte déjà des tâches en attente (plus anciennes) : le filtre « patient » ne garde que les deux pièces de l'essai.
    await filtrer(t, 'patient', 'Caisse Essai');
    expect(find.byKey(const Key('file:encaisser:TE1')), findsOneWidget);
    expect(find.byKey(const Key('file:voir:TE1')), findsOneWidget);
    expect(find.byKey(const Key('tb:exporter:file-encaissement')), findsOneWidget);
    await reduit(t, 'origine', 'ordonnance', garde: 'FC-ESSAI-1', retire: 'FC-ESSAI-2');
    await reduit(t, 'urgent', 'oui', garde: 'FC-ESSAI-2', retire: 'FC-ESSAI-1');
    await ouvrir(t, caisse(), 'm8-file-encaissement', 'direction');
    await filtrer(t, 'patient', 'Caisse Essai');
    expect(find.byKey(const Key('file:voir:TE1')), findsOneWidget);
    expect(find.byKey(const Key('file:encaisser:TE1')), findsNothing);
  });

  testWidgets('Cautions & avances : en-tête pour le caissier, absent pour la Direction ; quatre cartes ; filtres état et séjour', (t) async {
    Magasin donnees() {
      final m = jeu();
      final p = m.collection('patients');
      p.inserer({'id': 'PC1', 'code': 'K/1/26', 'nom': 'Caution', 'prenom': 'Essai Un'});
      p.inserer({'id': 'PC2', 'code': 'K/2/26', 'nom': 'Caution', 'prenom': 'Essai Deux'});
      m.collection('admissions').inserer({'id': 'ADM-C1', 'statut': 'en_cours', 'patientId': 'PC1', 'lit': 'A3 LIT1'});
      final mv = m.collection('mouvementsCaisse');
      mv.inserer({'id': 'MC1', 'categorie': 'caution_hospitalisation', 'patientOperationId': 'PC1', 'montant': 50000, 'date': '2026-12-07'});
      mv.inserer({'id': 'MC2', 'categorie': 'caution_hospitalisation', 'patientOperationId': 'PC2', 'montant': 20000, 'date': '2026-12-06'});
      return m;
    }

    await ouvrir(t, donnees(), 'm8-cautions', 'caissier');
    expect(find.byKey(const Key('cautions:nouvelle')), findsOneWidget);
    expect(find.byType(KpiSigh), findsNWidgets(4));
    expect(find.byKey(const Key('cautions:complement:PC1')), findsOneWidget);
    expect(find.byKey(const Key('cautions:rendre:PC2')), findsOneWidget, reason: 'séjour clos, solde positif : à rendre');
    expect(find.byKey(const Key('cautions:rendre:PC1')), findsNothing, reason: 'séjour en cours');
    await reduit(t, 'etat', 'a_rendre', garde: 'Essai Deux', retire: 'Essai Un');
    await reduit(t, 'sejour', 'en_cours', garde: 'Essai Un', retire: 'Essai Deux');
    await ouvrir(t, donnees(), 'm8-cautions', 'direction');
    expect(find.byKey(const Key('cautions:nouvelle')), findsNothing);
    expect(find.byKey(const Key('cautions:rendre:PC2')), findsNothing);
  });

  testWidgets('Recettes par caissier : lecture, quatre cartes, export et impression au bandeau', (t) async {
    await ouvrir(t, jeu(), 'm8-recettes-caissiers', 'direction');
    expect(find.byType(KpiSigh), findsNWidgets(4));
    expect(find.byKey(const Key('tb:exporter:recettes-caissiers')), findsOneWidget);
    expect(find.byKey(const Key('tb:imprimer:recettes-caissiers')), findsOneWidget);
    expect(find.byKey(const Key('liste:recettes-caissiers')), findsOneWidget);
  });

  testWidgets('Statistiques des dotations : « Imprimer » et « Exporter » au bandeau du kit (E1, E3)', (t) async {
    await ouvrir(t, jeu(), DonneesNavigation.ecranStatsDotations, 'direction');
    expect(find.byKey(const Key('tb:imprimer:statistiques-dotations')), findsOneWidget);
    expect(find.byKey(const Key('tb:exporter:statistiques-dotations')), findsOneWidget);
    expect(find.byKey(const Key('kit:champ:periode')), findsWidgets);
    expect(find.byKey(const Key('kit:champ:fonds')), findsWidgets);
    expect(find.byType(KpiSigh), findsNWidgets(4));
  });
}
