import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';

import 'aide_polices.dart';

/// LE CIRCUIT DU PATIENT EN CONSULTATION À L'ÉCRAN (Direction, 06/12/2026) : « Enregistrer l'arrivée » depuis « Rendez-vous & visites » → file d'attente, en attente des
/// constantes → constantes saisies → prêt pour le médecin → appel (en consultation) ; réaffectation ; statut de facturation ; écran d'appel par box et plein écran.
final donnees = DonneesNavigation.depuisDossier();
final maintenant = DateTime(2026, 12, 6, 10);

Future<void> ouvrir(WidgetTester t, Magasin m, String ecran, {String role = 'admin'}) async {
  t.view.physicalSize = const Size(1700, 1300);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(
      key: UniqueKey(), donnees: donnees, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: ecran, magasin: m, horloge: () => maintenant));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> fin(WidgetTester t) => t.pump(const Duration(seconds: 10));

Future<void> toucher(WidgetTester t, Finder f) async {
  await t.ensureVisible(f.first);
  await t.pump();
  await t.tap(f.first);
  await t.pump(const Duration(milliseconds: 300));
  await t.pump(const Duration(milliseconds: 300));
}

Finder onglet(String libelle) => find.descendant(of: find.byKey(const Key('kit:onglets-barre')), matching: find.textContaining(libelle));

/// Le jeu, sans rendez-vous ni file : un seul rendez-vous planifié aujourd'hui pour le premier patient du répertoire.
({Magasin m, Fiche patient, Fiche rdv}) monde({String statut = 'planifiee'}) {
  final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
  for (final n in ['consultations', 'fileAttente', 'constantes']) {
    final col = m.collection(n);
    for (final f in col.actives) {
      col.archiver(f['id']);
    }
  }
  final p = m.collection('patients').actives.first;
  final rdv = m.collection('consultations').inserer({
    'reference': 'RDV-90001',
    'patientId': p['id'],
    'patientCode': p['code'],
    'patient': '${p['nom']} ${p['prenom']}',
    'medecin': 'ESSAI Médecin',
    'motif': 'Contrôle',
    'type': 'Consultation',
    'date': maintenant.toUtc().toIso8601String(),
    'statut': statut,
  }, prefixe: 'CON').fiche;
  return (m: m, patient: p, rdv: rdv);
}

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  testWidgets('« Enregistrer l\'arrivée » : le patient entre en file, en attente des constantes ; le rendez-vous passe en cours', (t) async {
    final w = monde();
    await ouvrir(t, w.m, 'm2-rendezvous');
    await toucher(t, find.text('RDV-90001'));
    expect(find.byKey(const Key('ag:arrivee')), findsOneWidget);
    expect(find.byKey(const Key('ag:caisse')), findsNothing, reason: 'rien à facturer tant que la personne n\'est pas venue');
    await toucher(t, find.byKey(const Key('ag:arrivee')));
    final ticket = w.m.collection('fileAttente').actives.single;
    expect(ticket['etape'], agEtapeConstantes);
    expect(ticket['poste'], 'consultation');
    expect(ticket['rdvId'], w.rdv['id']);
    expect(ticket['praticien'], 'ESSAI Médecin');
    expect(w.m.collection('consultations').actives.single['statut'], 'en_cours');
    await fin(t);
  });

  testWidgets('file d\'attente : l\'étape se lit ; l\'appel est refusé sans constantes, accepté après le relevé', (t) async {
    final w = monde();
    final ticket = w.m.collection('fileAttente').inserer(agTicketArrivee(rdv: w.rdv, patients: w.m.collection('patients').actives, tous: const [], maintenant: maintenant), prefixe: 'FIL').fiche;
    await ouvrir(t, w.m, 'm2-file-attente');
    await toucher(t, onglet('Consultation'));
    expect(find.text('En attente des constantes'), findsOneWidget);
    await toucher(t, find.widgetWithText(BoutonSigh, 'Appeler'));
    expect(w.m.collection('fileAttente').actives.single['etat'], 'attente', reason: 'CONSTANTES_ATTENDUES : rien n\'est écrit');
    expect(find.textContaining('CONSTANTES_ATTENDUES'), findsWidgets);
    // Le relevé de constantes du patient, pris après l'arrivée, le rend prêt — sans aucun geste sur la file.
    w.m.collection('constantes').inserer({'patientId': w.patient['id'], 'patientCode': w.patient['code'], 'dateHeure': maintenant.add(const Duration(minutes: 2)).toUtc().toIso8601String(), 'temperature': 39.2, 'pouls': 80, 'statut': 'actif'}, prefixe: 'CST');
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Prêt pour le médecin'), findsOneWidget);
    // 39,2 °C : l'alerte d'anomalie vitale se lit dans la file du médecin (bornes de la règle existante des constantes).
    expect(find.byKey(const Key('ag:alerte-vitale')), findsOneWidget);
    expect(find.textContaining('température'), findsOneWidget);
    ToastsSigh.viderPourTests();
    await t.pump();
    await toucher(t, find.widgetWithText(BoutonSigh, 'Appeler'));
    final apres = w.m.collection('fileAttente').actives.firstWhere((x) => x['id'] == ticket['id']);
    expect(apres['etat'], 'servi');
    expect(apres['etape'], agEtapeConsultation);
    await fin(t);
  });

  testWidgets('réaffecter : motif obligatoire, l\'ancien praticien reste écrit ; profil en lecture seule : commande absente', (t) async {
    final w = monde();
    w.m.collection('fileAttente').inserer(agTicketArrivee(rdv: w.rdv, patients: w.m.collection('patients').actives, tous: const [], maintenant: maintenant), prefixe: 'FIL');
    await ouvrir(t, w.m, 'm2-file-attente');
    await toucher(t, onglet('Consultation'));
    await toucher(t, find.byTooltip('Réaffecter à un autre médecin'));
    await t.enterText(find.descendant(of: find.byKey(const Key('kit:champ:motif')), matching: find.byType(TextField)), 'absence du praticien');
    await t.pump();
    await toucher(t, find.widgetWithText(BoutonSigh, 'Réaffecter'));
    final apres = w.m.collection('fileAttente').actives.single;
    expect(apres['praticien'], isNull, reason: 'remis en file commune');
    final h = (apres['reaffectations'] as List).single as Map;
    expect(h['de'], 'ESSAI Médecin');
    expect(h['motif'], 'absence du praticien');
    await fin(t);
    await ouvrir(t, w.m, 'm2-file-attente', role: 'direction');
    await toucher(t, onglet('Consultation'));
    expect(find.byTooltip('Réaffecter à un autre médecin'), findsNothing);
    expect(find.widgetWithText(BoutonSigh, 'Appeler'), findsNothing);
    await fin(t);
  });

  testWidgets('rendez-vous : colonne « Facturation » — à facturer une fois venu, « — » avant', (t) async {
    final w = monde(statut: 'en_cours');
    await ouvrir(t, w.m, 'm2-rendezvous');
    expect(find.text('Facturation'), findsWidgets);
    expect(find.text('À facturer'), findsWidgets);
    await toucher(t, find.text('RDV-90001'));
    expect(find.byKey(const Key('ag:constantes')), findsOneWidget, reason: 'en cours sans ticket : « Envoyer aux constantes »');
    expect(find.byKey(const Key('ag:caisse')), findsOneWidget);
    expect(find.byKey(const Key('ag:arrivee')), findsNothing);
    await fin(t);
  });

  testWidgets('écran d\'appel : box par praticien, ticket ANONYME par défaut, « Suivant » / « Répéter », plein écran sans commande', (t) async {
    final w = monde();
    final ticket = w.m.collection('fileAttente').inserer({...agTicketArrivee(rdv: w.rdv, patients: w.m.collection('patients').actives, tous: const [], maintenant: maintenant), 'etape': agEtapePret}, prefixe: 'FIL').fiche;
    await ouvrir(t, w.m, 'm2-affichage');
    expect(find.text('BOX 1'), findsOneWidget);
    expect(find.text('ESSAI Médecin'), findsOneWidget);
    expect(find.textContaining('${w.patient['nom']}'), findsNothing, reason: 'anonyme : jamais le nom du patient');
    expect(find.textContaining('Contrôle'), findsNothing, reason: 'jamais le motif');
    expect(find.byKey(const Key('ag:repeter:Box 1')), findsNothing, reason: 'personne en consultation : rien à répéter');
    await toucher(t, find.byKey(const Key('ag:suivant:Box 1')));
    expect(w.m.collection('fileAttente').actives.single['etape'], agEtapeConsultation);
    await toucher(t, find.byKey(const Key('ag:repeter:Box 1')));
    expect(w.m.collection('fileAttente').actives.firstWhere((x) => x['id'] == ticket['id'])['rappels'], 1);
    await toucher(t, find.byKey(const Key('ag:plein-ecran:ouvrir')));
    expect(find.byKey(const Key('ag:plein-ecran')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('ag:plein-ecran')), matching: find.widgetWithText(BoutonSigh, 'Suivant')), findsNothing);
    await toucher(t, find.byKey(const Key('ag:plein-ecran:quitter')));
    await t.pump(const Duration(milliseconds: 500));
    await t.pump();
    expect(find.byKey(const Key('ag:plein-ecran')), findsNothing);
    await fin(t);
  });
}
