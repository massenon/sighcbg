// RELECTURE DES MANUELS (09/12/2026, point G du lot de corrections) :
//  · « Ouvrir le dossier » (Venues du jour, Maladies chroniques), « Ouvrir le partogramme » (Salle de naissance), « Ouvrir les sessions de caisse » (Recettes par caissier)
//    ouvrent l'écran SUR le patient, la parturiente ou le caissier de la ligne (passerelle des fiches `CiblesFiches`) ;
//  · « Voir » d'une notification ouvre l'écran FILTRÉ : sur la fiche signalée (`FiltreDeLien.fiche`, « Tout afficher » le retire), sur un filtre du tableau, ou sur un axe
//    du bandeau de filtres ; la perte « À valider par la Direction » mène aux pertes ainsi filtrées.
// Données d'ESSAI (fictives) : aucun nom réel.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show stkNotificationPerteDirection;
import 'package:sigh_poste/donnees/session_caisse_poste.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';
import 'lot1_ecrans_test.dart' show jeu, ouvrir;

Future<void> attendre(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

bool selectionne(WidgetTester t, String champ, String valeur) =>
    t.widgetList<FormulaireSigh>(find.byType(FormulaireSigh)).any((f) => '${f.controleur[champ]}' == valeur);

void main() {
  setUpAll(() => SessionCaissePoste.desactiveEnEssai = true);
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);
  tearDown(CiblesFiches.vider);

  const patient = {'id': 'PG1', 'code': 'E/999/26', 'nom': 'ZZESSAI', 'prenom': 'Dossier', 'sexe': 'F', 'statut': 'actif'};

  testWidgets('Venues du jour : « Ouvrir le dossier » ouvre le dossier DU patient de la ligne', (t) async {
    final m = jeu();
    m.collection('patients').inserer({...patient});
    m.collection('fileAttente').inserer({
      'id': 'K1', 'numero': 'C-001', 'poste': 'consultation', 'posteLabel': 'Consultation', 'patientId': 'PG1', 'patient': 'ZZESSAI Dossier', 'patientCode': 'E/999/26',
      'arriveeLe': '2026-12-08T08:00:00', 'etape': 'constantes', 'etat': 'attente'
    });
    await ouvrir(t, m, 'm2-venues-jour', 'reception');
    await t.tap(find.byKey(const Key('venues:dossier:K1')));
    await attendre(t);
    expect(selectionne(t, 'dossier', 'PG1'), isTrue, reason: 'le dossier présélectionné est celui du patient de la ligne');
  });

  testWidgets('Maladies chroniques : « Ouvrir le dossier » ouvre le dossier DU patient suivi', (t) async {
    final m = jeu();
    m.collection('patients').inserer({...patient});
    m.collection('suivisChroniques').inserer({
      'id': 'S1', 'patientId': 'PG1', 'patient': 'ZZESSAI Dossier', 'patientCode': 'E/999/26', 'maladie': 'Diabète', 'etat': 'actif', 'prochaineVisite': '2026-12-20',
      'inscritLe': '2026-12-01T08:00:00'
    });
    await ouvrir(t, m, 'm2-maladies-chroniques', 'medecin');
    await t.tap(find.byKey(const Key('chroniques:dossier:S1')));
    await attendre(t);
    expect(selectionne(t, 'dossier', 'PG1'), isTrue);
  });

  testWidgets('Salle de naissance : « Ouvrir le partogramme » ouvre le partogramme DE la parturiente', (t) async {
    final m = jeu();
    final p = m.collection('partogrammes');
    p.inserer({'id': 'PE1', 'patient': 'Parturiente Essai Une', 'patientCode': 'S/1/26', 'lit': 'B2 LIT2', 'debut': '2026-12-08T06:00:00', 'clos': false, 'mesures': [{'heure': 0, 'dilatation': 4, 'bdf': 140}]});
    p.inserer({'id': 'PE2', 'patient': 'Parturiente Essai Deux', 'patientCode': 'S/2/26', 'lit': 'B3 LIT1', 'debut': '2026-12-08T09:45:00', 'clos': false, 'mesures': [{'heure': 0, 'dilatation': 5, 'bdf': 140}]});
    await ouvrir(t, m, 'm4-salle-naissance', 'sage_femme');
    for (final id in ['PE2', 'PE1']) {
      await ouvrir(t, m, 'm4-salle-naissance', 'sage_femme');
      await t.tap(find.byKey(Key('salle:partogramme:$id')));
      await attendre(t);
      expect(selectionne(t, 'travail', id), isTrue, reason: 'le partogramme $id est présélectionné');
    }
  });

  testWidgets('Recettes par caissier : « Ouvrir les sessions de caisse » montre les sessions DE ce caissier ; « Tous les caissiers » les rend toutes', (t) async {
    final m = jeu();
    final s = m.collection('sessionsCaisse');
    s.inserer({'id': 'SG1', 'numero': 'SES-G1', 'nomUtilisateur': 'Caissier Essai Un', 'utilisateurNom': 'Caissier Essai Un', 'utilisateur': 'cu', 'ouvreLe': '2026-12-08T07:00:00', 'fermeLe': '2026-12-08T09:00:00', 'statut': 'cloturee', 'ecart': 0});
    s.inserer({'id': 'SG2', 'numero': 'SES-G2', 'nomUtilisateur': 'Caissier Essai Deux', 'utilisateurNom': 'Caissier Essai Deux', 'utilisateur': 'cd', 'ouvreLe': '2026-12-08T07:30:00', 'fermeLe': '2026-12-08T09:30:00', 'statut': 'cloturee', 'ecart': 0});
    await ouvrir(t, m, 'm8-recettes-caissiers', 'direction');
    await t.tap(find.byKey(const Key('recettes-caissiers:sessions:Caissier Essai Un')));
    await attendre(t);
    expect(find.byKey(const Key('sessions:caissier')), findsOneWidget);
    expect(find.text('SES-G1'), findsWidgets);
    expect(find.text('SES-G2'), findsNothing, reason: 'les sessions d’un autre caissier sont filtrées');
    await t.tap(find.byKey(const Key('sessions:tous')));
    await attendre(t);
    expect(find.text('SES-G2'), findsWidgets);
    expect(find.byKey(const Key('sessions:caissier')), findsNothing);
  });

  group('« Voir » ouvre l’écran filtré', () {
    Future<void> pertes(WidgetTester t, String filtre, String valeur) async {
      final m = jeu();
      final mv = m.collection('mouvements');
      mv.inserer({'id': 'MPG1', 'reference': 'MVT-G1-ESSAI-1', 'type': 'casse', 'produit': 'Produit Essai Un', 'quantite': 1, 'date': '2026-12-08', 'statutPerte': 'a_valider_direction'});
      mv.inserer({'id': 'MPG2', 'reference': 'MVT-G1-ESSAI-2', 'type': 'casse', 'produit': 'Produit Essai Deux', 'quantite': 1, 'date': '2026-12-08', 'statutPerte': 'a_valider'});
      FiltreDeLien.poser('m6-pertes', filtre, valeur);
      await ouvrir(t, m, 'm6-pertes', 'direction');
    }

    testWidgets('sur la fiche signalée ; « Tout afficher » retire le filtre', (t) async {
      await pertes(t, FiltreDeLien.fiche, 'MPG2');
      expect(find.byKey(const Key('kit:tableau-lien-fiche')), findsOneWidget);
      expect(find.textContaining('MVT-G1-ESSAI-2'), findsWidgets);
      expect(find.textContaining('MVT-G1-ESSAI-1'), findsNothing);
      await t.tap(find.byKey(const Key('kit:tableau-lien-tout')));
      await attendre(t);
      expect(find.textContaining('MVT-G1-ESSAI-1'), findsWidgets);
      expect(find.byKey(const Key('kit:tableau-lien-fiche')), findsNothing);
    });

    testWidgets('perte « À valider par la Direction » : la notification mène aux pertes ainsi filtrées', (t) async {
      final n = stkNotificationPerteDirection({'reference': 'MVT-G1-ESSAI-1'}, le: '2026-12-08T10:00:00');
      final f = (n['filtreLien']! as Map).cast<String, Object?>();
      await pertes(t, '${f['nom']}', '${f['valeur']}');
      expect(find.textContaining('MVT-G1-ESSAI-1'), findsWidgets);
      expect(find.textContaining('MVT-G1-ESSAI-2'), findsNothing);
    });

    testWidgets('sur un axe du bandeau de filtres (liste filtrée du lot du 08/12)', (t) async {
      final m = jeu();
      final c = m.collection('suivisChroniques');
      c.inserer({'id': 'S1', 'patient': 'Chronique Essai Un', 'patientCode': 'Y/1/26', 'maladie': 'Diabète', 'etat': 'actif', 'prochaineVisite': '2026-12-20', 'inscritLe': '2026-12-01T08:00:00'});
      c.inserer({'id': 'S2', 'patient': 'Chronique Essai Deux', 'patientCode': 'Y/2/26', 'maladie': 'Asthme', 'etat': 'actif', 'prochaineVisite': '2026-05-01', 'inscritLe': '2026-01-10T08:00:00'});
      FiltreDeLien.poser('m2-maladies-chroniques', 'maladie', 'Asthme');
      await ouvrir(t, m, 'm2-maladies-chroniques', 'medecin');
      expect(find.textContaining('Chronique Essai Deux'), findsWidgets);
      expect(find.textContaining('Chronique Essai Un'), findsNothing);
    });
  });
}
