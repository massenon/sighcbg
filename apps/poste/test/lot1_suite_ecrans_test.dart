// SUITE DU LOT 1 DES ÉCRANS (Direction, 08/12/2026 : `docs/suivi/LOTS-ECRANS-2026-12-08.md`, RD-L1-03 à 06 et 11 à 13 ; placement : `docs/prd/PROPOSITION-RUBANS-PARCOURS-2026-12-08.md`).
// Sept écrans : Urgences, Maladies à déclaration obligatoire, Vaccinations (tous âges), Suivi des maladies chroniques, Contrôle qualité, Analyses sous-traitées,
// Comptes rendus d'imagerie. Place au ruban, droits de l'écran voisin, boutons d'en-tête présents pour un rôle qui écrit et ABSENTS sinon, gestes réservés, quatre
// cartes au plus (« — » pour un indicateur non calculable), chaque filtre réduit la liste, notification sans nom.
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

void kpisAuPlus(int n) => expect(find.byType(KpiSigh).evaluate().length, lessThanOrEqualTo(n));
Finder kpi(String texte) => find.descendant(of: find.byType(KpiSigh), matching: find.text(texte));

Magasin jeu() => Magasin.depuisDossier(Magasin.collectionsDuJeu);

void main() {
  setUpAll(() => SessionCaissePoste.desactiveEnEssai = true);
  setUpAll(chargerPolices);
  setUp(() => ImpressionPoste.enregistrer = (pdf, nom) async => '/faux/$nom.pdf');
  tearDown(ToastsSigh.viderPourTests);

  group('navigation', () {
    const modeles = {
      'm2-urgences': 'm2-salle-soins',
      'm2-maladies-declaration': 'm2-pathologies',
      'm2-vaccinations': 'm2-salle-soins',
      'm2-maladies-chroniques': 'm2-dossiers-consultation',
      'm5-controle-qualite': 'm5-resultats',
      'm5-sous-traitance': 'm5-resultats',
      'm2-comptes-rendus-imagerie': 'm2-imagerie',
    };

    test('les sept écrans : droits de lecture et d’écriture de l’écran voisin, rôle par rôle ; une seule entrée au ruban', () {
      for (final e in modeles.entries) {
        expect(nav.manifeste.ecran(e.key), isNotNull, reason: e.key);
        for (final role in nav.matrice.roles) {
          expect(nav.matrice.peutVoir(role, e.key), nav.matrice.peutVoir(role, e.value), reason: '${e.key} / $role');
          expect(nav.matrice.peutEditer(role, e.key), nav.matrice.peutEditer(role, e.value), reason: '${e.key} / $role (écrire)');
        }
        expect(nav.manifeste.rangees.where((x) => !x.alias && x.ecrans.contains(e.key)).length, 1, reason: e.key);
      }
    });

    List<String> rangee(String domaine, String label) =>
        nav.manifeste.rangees.firstWhere((r) => r.domaine == domaine && r.label == label && !r.alias, orElse: () => throw StateError('$domaine › $label absent')).ecrans;

    test('Soins › « Urgences & santé publique » : après « Consultations & prescriptions », ses quatre écrans dans l’ordre arbitré', () {
      final r = nav.manifeste.rangees.where((r) => r.domaine == 'Soins' && !r.alias).map((r) => r.label).toList();
      expect(r.indexOf(DonneesNavigation.libelleRangeeUrgencesSantePublique), r.indexOf('Consultations & prescriptions') + 1);
      expect(rangee('Soins', DonneesNavigation.libelleRangeeUrgencesSantePublique), ['m2-urgences', 'm2-maladies-declaration', 'm2-vaccinations', 'm2-maladies-chroniques']);
      expect(nav.manifeste.ecran('m2-urgences')!.domaine, 'Soins');
    });

    test('Examens › Laboratoire et Imagerie médicale : places arbitrées', () {
      final l = rangee('Examens', 'Laboratoire');
      expect(l.indexOf('m5-sous-traitance'), l.indexOf('m5-prelevement') + 1);
      expect(l.indexOf('m5-controle-qualite'), l.indexOf('m5-sous-traitance') + 1);
      expect(l.indexOf('m5-resultats'), l.indexOf('m5-controle-qualite') + 1);
      final i = rangee('Examens', 'Imagerie médicale');
      expect(i.indexOf('m2-comptes-rendus-imagerie'), i.indexOf('m2-imagerie-irm') + 1);
      expect(i.indexOf('m2-echographie-galerie'), i.indexOf('m2-comptes-rendus-imagerie') + 1);
    });
  });

  testWidgets('Urgences : « Nouvelle arrivée » pour l’infirmier, absente pour la Direction ; quatre cartes ; « — » si non calculable ; filtres ; actions', (t) async {
    Magasin donnees({bool decide = true}) {
      final m = jeu();
      final c = m.collection('passagesUrgences');
      c.inserer({'id': 'U1', 'numero': 'URG-ESSAI-1', 'patient': 'Urgence Essai Un', 'motif': 'Douleur', 'priorite': 'urgent', 'box': 'Box 1', 'dateHeure': '2026-12-08T08:00:00'});
      if (decide) {
        c.inserer({
          'id': 'U2', 'numero': 'URG-ESSAI-2', 'patient': 'Urgence Essai Deux', 'motif': 'Chute', 'priorite': 'non_urgent', 'box': 'Box 2', 'medecin': 'Médecin Essai',
          'decision': 'hospitalisation', 'decisionLe': '2026-12-08T09:00:00', 'dateHeure': '2026-12-08T08:30:00'
        });
      }
      return m;
    }

    await ouvrir(t, donnees(), 'm2-urgences', 'infirmier');
    expect(find.byKey(const Key('urgences:nouveau')), findsOneWidget);
    expect(find.byType(KpiSigh), findsNWidgets(4));
    expect(kpi('30 min'), findsOneWidget, reason: 'durée moyenne du seul passage décidé');
    expect(find.byKey(const Key('tb:exporter:urgences')), findsOneWidget);
    expect(find.byKey(const Key('mention:a-valider')), findsOneWidget);
    expect(find.byKey(const Key('urgences:box:U1')), findsOneWidget);
    expect(find.byKey(const Key('urgences:soins:U1')), findsOneWidget);
    expect(find.byKey(const Key('urgences:decider:U1')), findsOneWidget);
    expect(find.byKey(const Key('urgences:decider:U2')), findsNothing, reason: 'décidé : ne se modifie plus');
    expect(find.byKey(const Key('urgences:voir:U2')), findsOneWidget);
    await reduit(t, 'priorite', 'urgent', garde: 'Urgence Essai Un', retire: 'Urgence Essai Deux');
    await reduit(t, 'etat', 'decide', garde: 'Urgence Essai Deux', retire: 'Urgence Essai Un');
    await reduit(t, 'boxAffiche', 'Box 2', garde: 'Urgence Essai Deux', retire: 'Urgence Essai Un');
    await reduit(t, 'medecinAffiche', 'Médecin Essai', garde: 'Urgence Essai Deux', retire: 'Urgence Essai Un');
    await ouvrir(t, donnees(decide: false), 'm2-urgences', 'infirmier');
    expect(kpi('—'), findsOneWidget, reason: 'aucun passage décidé : durée moyenne non calculable, jamais 0');
    await ouvrir(t, donnees(), 'm2-urgences', 'direction');
    expect(find.byKey(const Key('urgences:nouveau')), findsNothing);
    expect(find.byKey(const Key('urgences:box:U1')), findsNothing);
  });

  testWidgets('Maladies à déclaration obligatoire : « Déclarer » et registre ; « Marquer transmise » au seul détenteur du geste ; filtres', (t) async {
    Magasin donnees() {
      final m = jeu();
      final c = m.collection('declarationsMdo');
      c.inserer({
        'id': 'D1', 'numero': 'MDO-ESSAI-1', 'maladie': 'Choléra', 'patient': 'Declare Essai Un', 'dateHeure': '2026-12-08T08:00:00', 'service': 'Médecine',
        'dateDebutSignes': '2026-12-06', 'classification': 'suspect'
      });
      c.inserer({'id': 'D2', 'numero': 'MDO-ESSAI-2', 'maladie': 'Rougeole', 'patient': 'Declare Essai Deux', 'dateHeure': '2026-11-20T08:00:00', 'service': 'Pédiatrie'});
      return m;
    }

    await ouvrir(t, donnees(), 'm2-maladies-declaration', 'medecin');
    expect(find.byKey(const Key('mdo:declarer')), findsOneWidget);
    expect(find.byType(KpiSigh), findsNWidgets(3));
    expect(find.byKey(const Key('mdo:transmettre:D1')), findsOneWidget);
    expect(find.byKey(const Key('mdo:completer:D2')), findsOneWidget);
    await reduit(t, 'maladie', 'Rougeole', garde: 'MDO-ESSAI-2', retire: 'MDO-ESSAI-1');
    await reduit(t, 'semaine', '2026-S47', garde: 'MDO-ESSAI-2', retire: 'MDO-ESSAI-1');
    await reduit(t, 'etat', 'a_transmettre', garde: 'MDO-ESSAI-1', retire: 'MDO-ESSAI-2');
    await reduit(t, 'serviceAffiche', 'Médecine', garde: 'MDO-ESSAI-1', retire: 'MDO-ESSAI-2');
    // Le refus nommé : une fiche incomplète ne se marque pas transmise.
    await t.tap(find.byKey(const Key('mdo:transmettre:D2')));
    await t.pump(const Duration(milliseconds: 300));
    // Les deux derniers champs de texte sont ceux de la modale (moyen, référence).
    final champs = find.byType(TextField);
    await t.enterText(champs.at(champs.evaluate().length - 2), 'Téléphone au district');
    await t.tap(find.text('Marquer transmise').last);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('MDO_FICHE_INCOMPLETE'), findsWidgets);
    await t.pump(const Duration(seconds: 15));
    await ouvrir(t, donnees(), 'm2-maladies-declaration', 'infirmier');
    expect(find.byKey(const Key('mdo:completer:D2')), findsOneWidget);
    expect(find.byKey(const Key('mdo:transmettre:D1')), findsNothing, reason: 'geste réservé « mdo_transmettre » : absent, pas grisé');
    await ouvrir(t, donnees(), 'm2-maladies-declaration', 'direction');
    expect(find.byKey(const Key('mdo:declarer')), findsNothing);
  });

  testWidgets('Vaccinations : « Enregistrer une vaccination » ; deux cartes ; filtres vaccin, rappel, lot ; carnet et report', (t) async {
    Magasin donnees() {
      final m = jeu();
      final c = m.collection('vaccinations');
      c.inserer({'id': 'V1', 'patient': 'Vaccin Essai Un', 'patientCode': 'X/1/26', 'vaccin': 'Rage', 'statut': 'fait', 'date': '2026-11-20', 'lot': 'LOT-RAGE', 'rappel': '2026-12-01'});
      c.inserer({'id': 'V2', 'patient': 'Vaccin Essai Deux', 'patientCode': 'X/2/26', 'vaccin': 'BCG', 'statut': 'fait', 'date': '2026-12-08', 'lot': 'LOT-BCG', 'rappel': '2026-12-20'});
      return m;
    }

    await ouvrir(t, donnees(), 'm2-vaccinations', 'infirmier');
    expect(find.byKey(const Key('vaccinations:nouveau')), findsOneWidget);
    expect(find.byType(KpiSigh), findsNWidgets(4));
    expect(find.byKey(const Key('vaccinations:reporter:V1')), findsOneWidget);
    expect(find.byKey(const Key('mention:a-valider')), findsOneWidget);
    await reduit(t, 'vaccin', 'Rage', garde: 'Vaccin Essai Un', retire: 'Vaccin Essai Deux');
    await reduit(t, 'etatRappel', 'du_ce_mois', garde: 'Vaccin Essai Deux', retire: 'Vaccin Essai Un');
    await reduit(t, 'lotAffiche', 'RAGE', garde: 'Vaccin Essai Un', retire: 'Vaccin Essai Deux');
    await ouvrir(t, donnees(), 'm2-vaccinations', 'direction');
    expect(find.byKey(const Key('vaccinations:nouveau')), findsNothing);
    expect(find.byKey(const Key('vaccinations:reporter:V1')), findsNothing);
  });

  testWidgets('Suivi des maladies chroniques : « Inscrire un patient » ; trois cartes ; filtres maladie, perdu de vue, prochaine visite, médecin', (t) async {
    Magasin donnees() {
      final m = jeu();
      final c = m.collection('suivisChroniques');
      c.inserer({
        'id': 'S1', 'patient': 'Chronique Essai Un', 'patientCode': 'Y/1/26', 'maladie': 'Diabète', 'etat': 'actif', 'prochaineVisite': '2026-12-20', 'medecin': 'Médecin Essai',
        'inscritLe': '2026-12-01T08:00:00'
      });
      c.inserer({'id': 'S2', 'patient': 'Chronique Essai Deux', 'patientCode': 'Y/2/26', 'maladie': 'Asthme', 'etat': 'actif', 'prochaineVisite': '2026-05-01', 'inscritLe': '2026-01-10T08:00:00'});
      return m;
    }

    await ouvrir(t, donnees(), 'm2-maladies-chroniques', 'medecin');
    expect(find.byKey(const Key('chroniques:inscrire')), findsOneWidget);
    expect(find.byType(KpiSigh), findsNWidgets(4));
    expect(find.byKey(const Key('chroniques:planifier:S1')), findsOneWidget);
    expect(find.byKey(const Key('chroniques:sortir:S2')), findsOneWidget);
    expect(find.byKey(const Key('chroniques:dossier:S1')), findsOneWidget);
    await reduit(t, 'maladie', 'Asthme', garde: 'Chronique Essai Deux', retire: 'Chronique Essai Un');
    await reduit(t, 'perdu', 'oui', garde: 'Chronique Essai Deux', retire: 'Chronique Essai Un');
    await reduit(t, 'echeance', 'ce_mois', garde: 'Chronique Essai Un', retire: 'Chronique Essai Deux');
    await reduit(t, 'medecinAffiche', 'Médecin Essai', garde: 'Chronique Essai Un', retire: 'Chronique Essai Deux');
    await ouvrir(t, donnees(), 'm2-maladies-chroniques', 'direction');
    expect(find.byKey(const Key('chroniques:inscrire')), findsNothing);
    expect(find.byKey(const Key('chroniques:planifier:S1')), findsNothing);
  });

  testWidgets('Contrôle qualité : accepter/rejeter au seul biologiste ; motif exigé pour accepter un rejet proposé ; courbe ; filtres', (t) async {
    Magasin donnees() {
      final m = jeu();
      final c = m.collection('controlesQualiteLabo');
      c.inserer({
        'id': 'Q1', 'automate': 'Automate Essai A', 'analyseCode': 'GLY', 'analyse': 'Glycémie essai', 'niveau': 'Normal', 'lot': 'L1', 'cible': 1, 'ecartType': 0.1, 'valeur': 1.05,
        'dateHeure': '2026-12-08T08:00:00'
      });
      c.inserer({
        'id': 'Q2', 'automate': 'Automate Essai B', 'analyseCode': 'CRE', 'analyse': 'Créatinine essai', 'niveau': 'Haut', 'lot': 'L2', 'cible': 2, 'ecartType': 0.1, 'valeur': 2.5,
        'dateHeure': '2026-12-07T08:00:00'
      });
      return m;
    }

    await ouvrir(t, donnees(), 'm5-controle-qualite', 'laborantin');
    expect(find.byKey(const Key('cq:nouveau')), findsOneWidget);
    expect(find.byType(KpiSigh), findsNWidgets(2));
    expect(find.byKey(const Key('cq:accepter:Q2')), findsOneWidget);
    expect(find.byKey(const Key('cq:rejeter:Q2')), findsOneWidget);
    await reduit(t, 'automate', 'Automate Essai B', garde: 'Créatinine essai', retire: 'Glycémie essai');
    await reduit(t, 'etat', 'rejete', garde: 'Créatinine essai', retire: 'Glycémie essai');
    await reduit(t, 'analyseCode', 'GLY', garde: 'Glycémie essai', retire: 'Créatinine essai');
    await t.tap(find.byKey(const Key('cq:accepter:Q2')));
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.text('Accepter').last);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('CQ_ACCEPTER_MOTIF_REQUIS'), findsWidgets, reason: 'refus nommé : un rejet proposé ne s’accepte pas sans motif');
    await t.pump(const Duration(seconds: 15));
    await ouvrir(t, donnees(), 'm5-controle-qualite', 'laborantin');
    await t.tap(find.byKey(const Key('cq:courbe:Q1')));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byType(GraphiqueLigne), findsOneWidget);
    await ouvrir(t, donnees(), 'm5-controle-qualite', 'infirmier');
    expect(find.byKey(const Key('cq:nouveau')), findsOneWidget);
    expect(find.byKey(const Key('cq:accepter:Q2')), findsNothing, reason: 'geste réservé du biologiste');
    await ouvrir(t, donnees(), 'm5-controle-qualite', 'direction');
    expect(find.byKey(const Key('cq:nouveau')), findsNothing);
  });

  testWidgets('Analyses sous-traitées : bordereaux ; viser au seul biologiste ; deux cartes ; filtres partenaire, statut, retard', (t) async {
    Magasin donnees() {
      final m = jeu();
      final c = m.collection('bordereauxSousTraitance');
      c.inserer({'id': 'B1', 'numero': 'BST-ESSAI-1', 'partenaire': 'Partenaire Essai Un', 'demandeIds': ['DX'], 'envoyeLe': '2026-11-20T08:00:00', 'dateHeure': '2026-11-20T07:00:00'});
      c.inserer({
        'id': 'B2', 'numero': 'BST-ESSAI-2', 'partenaire': 'Partenaire Essai Deux', 'demandeIds': ['DY'], 'envoyeLe': '2026-12-01T08:00:00', 'recuLe': '2026-12-05',
        'referenceResultat': 'R1', 'dateHeure': '2026-12-01T07:00:00'
      });
      return m;
    }

    await ouvrir(t, donnees(), 'm5-sous-traitance', 'laborantin');
    expect(find.byKey(const Key('st:nouveau')), findsOneWidget);
    expect(find.byType(KpiSigh), findsNWidgets(2));
    expect(find.byKey(const Key('st:recevoir:B1')), findsOneWidget);
    expect(find.byKey(const Key('st:viser:B2')), findsOneWidget);
    expect(find.byKey(const Key('st:facture:B2')), findsOneWidget);
    await reduit(t, 'partenaire', 'Partenaire Essai Deux', garde: 'BST-ESSAI-2', retire: 'BST-ESSAI-1');
    await reduit(t, 'etat', 'envoye', garde: 'BST-ESSAI-1', retire: 'BST-ESSAI-2');
    await reduit(t, 'retard', 'oui', garde: 'BST-ESSAI-1', retire: 'BST-ESSAI-2');
    await ouvrir(t, donnees(), 'm5-sous-traitance', 'infirmier');
    expect(find.byKey(const Key('st:recevoir:B1')), findsOneWidget);
    expect(find.byKey(const Key('st:viser:B2')), findsNothing, reason: 'geste réservé du biologiste');
    await ouvrir(t, donnees(), 'm5-sous-traitance', 'direction');
    expect(find.byKey(const Key('st:nouveau')), findsNothing);
  });

  testWidgets('Comptes rendus d’imagerie : signer au seul radiologue, addendum sur un signé (plus de saisie) ; notification sans nom ; filtres', (t) async {
    Magasin donnees() {
      final m = jeu();
      final c = m.collection('resultatsImagerie');
      c.inserer({
        'id': 'R1', 'reference': 'CR-ESSAI-1', 'examen': 'Examen essai un', 'patient': 'Image Essai Un', 'patientCode': 'I/1/26', 'conclusion': 'Normal', 'statut': 'brouillon',
        'date': '2026-12-08T08:00:00', 'realisateur': 'Radiologue Essai'
      });
      c.inserer({
        'id': 'R2', 'reference': 'CR-ESSAI-2', 'examen': 'Examen essai deux', 'patient': 'Image Essai Deux', 'patientCode': 'I/2/26', 'conclusion': 'Normal', 'statut': 'brouillon',
        'date': '2026-12-08T07:00:00', 'signeLe': '2026-12-08T09:00:00', 'signePar': 'Radiologue Essai Deux'
      });
      return m;
    }

    final m = donnees();
    await ouvrir(t, m, 'm2-comptes-rendus-imagerie', 'responsable_radiologie');
    expect(find.byKey(const Key('crimg:nouveau')), findsOneWidget);
    expect(find.byKey(const Key('crimg:modeles')), findsOneWidget);
    kpisAuPlus(4);
    expect(find.byType(KpiSigh), findsNWidgets(2));
    expect(find.byKey(const Key('crimg:signer:R1')), findsOneWidget);
    expect(find.byKey(const Key('crimg:signer:R2')), findsNothing, reason: 'déjà signé');
    expect(find.byKey(const Key('crimg:addendum:R2')), findsOneWidget);
    expect(find.byKey(const Key('crimg:saisir:R2')), findsNothing, reason: 'signé : ne se réécrit plus');
    expect(find.byKey(const Key('crimg:remettre:R2')), findsOneWidget);
    expect(find.byKey(const Key('crimg:remettre:R1')), findsNothing, reason: 'non signé : ne se remet pas');
    await reduit(t, 'etat', 'signe', garde: 'CR-ESSAI-2', retire: 'CR-ESSAI-1');
    await reduit(t, 'radiologue', 'Radiologue Essai Deux', garde: 'CR-ESSAI-2', retire: 'CR-ESSAI-1');
    // Signer : la notification dit le NOMBRE seul (E8), jamais le patient ni l'agent.
    final avant = m.collection('notifications').toutes.length;
    await t.tap(find.byKey(const Key('crimg:signer:R1')));
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.text('Signer').last);
    await t.pump(const Duration(milliseconds: 300));
    expect(m.collection('resultatsImagerie').parId('R1')!['signeLe'], isNotNull);
    final n = m.collection('notifications').toutes;
    expect(n.length, avant + 1);
    final notif = n.firstWhere((x) => x['type'] == 'imagerie_signee');
    expect(notif['libelle'], '1 compte rendu d’imagerie signé');
    for (final champ in ['libelle', 'detail']) {
      expect('${notif[champ]}', isNot(contains('Image Essai Un')), reason: champ);
    }
    await t.pump(const Duration(seconds: 15));
    await ouvrir(t, donnees(), 'm2-comptes-rendus-imagerie', 'echographiste');
    expect(find.byKey(const Key('crimg:signer:R1')), findsNothing, reason: 'geste réservé du radiologue');
    expect(find.byKey(const Key('crimg:saisir:R1')), findsOneWidget);
    await ouvrir(t, donnees(), 'm2-comptes-rendus-imagerie', 'medecin');
    expect(find.byKey(const Key('crimg:modeles')), findsNothing, reason: 'le catalogue de l’imagerie ne lui est pas ouvert');
    await ouvrir(t, donnees(), 'm2-comptes-rendus-imagerie', 'direction');
    expect(find.byKey(const Key('crimg:nouveau')), findsNothing);
  });

  testWidgets('la modale de validation d’une mention : « Motif (facultatif) », sans astérisque ; les autres gardent « Motif * »', (t) async {
    late BuildContext ctx;
    await t.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (c) {
      ctx = c;
      return const SizedBox();
    }))));
    confirmerAvecMotif(ctx, titre: 'Valider ?', message: 'Motif facultatif.', motifObligatoire: false, motifFacultatif: true);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Motif (facultatif)'), findsOneWidget);
    expect(find.text('Motif *'), findsNothing);
    Navigator.of(ctx, rootNavigator: true).pop();
    await t.pump(const Duration(milliseconds: 300));
    confirmerAvecMotif(ctx, titre: 'Archiver ?', message: 'Le motif est exigé.', motifObligatoire: false);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Motif *'), findsOneWidget, reason: 'un motif que le domaine exige garde son astérisque');
  });
}
