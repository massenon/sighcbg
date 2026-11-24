import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart' as d;
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/bloc_programmation_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';

import 'aide_polices.dart';

/// « Dossier opératoire » repris (Direction, 24/11/2026, image 155) : sélecteur sans intervention choisie, état vide utile, dossier à trois onglets, états des étapes lus des fiches existantes,
/// droits, urgence, aucune écriture par la simple lecture. Captures (sur demande) : `SIGH_CAPTURES=1 flutter test test/m3_bloc_dossier_test.dart`.
final donnees = DonneesNavigation.depuisDossier();
final auj = DateTime(2026, 11, 24, 10);
final bool _captures = Platform.environment['SIGH_CAPTURES'] != null;
const _sortie = '../../docs/modifications/captures-direction-2026-11-24';

Magasin magasin([Map<String, List<Fiche>> plus = const {}]) {
  final m = Magasin({
    'patients': [
      {'id': 'PAT1', 'statut': 'actif', 'code': 'CBG/1/26', 'nom': 'TIAMOU', 'prenom': 'Bodje', 'dateNaissance': '1990-05-01', 'allergies': ['Pénicilline']},
      {'id': 'PAT2', 'statut': 'actif', 'code': 'CBG/2/26', 'nom': 'BIALI', 'prenom': 'Buke'},
    ],
    'personnel': [
      {'id': 'm-010', 'statut': 'actif', 'nomComplet': 'Dr SURGEON Un', 'poste': 'Chirurgien'},
      {'id': 'm-011', 'statut': 'actif', 'nomComplet': 'Dr ANESTH Deux', 'poste': 'Anesthésiste'},
    ],
    'sallesBloc': [
      {'id': 'SAL1', 'statut': 'actif', 'code': 'B1', 'libelle': 'Bloc 1', 'ouvertureDebut': '08:00', 'ouvertureFin': '16:00'},
    ],
    'audit': const <Fiche>[],
    for (final e in plus.entries) e.key: [for (final f in e.value) {...f}],
  }, 'POSTE', {...(jsonDecode(File('test/fixtures/jeu_reference/referentiels.json').readAsStringSync()) as Map).cast<String, Object?>()});
  m.horloge = () => auj;
  return m;
}

Fiche programmer(Magasin m, {String patient = 'CBG/1/26', String heure = '09:00', bool urgence = false, String acte = 'Cure de hernie', List<String> equipe = const ['m-010', 'm-011']}) {
  final r = BlocProgrammationPoste.programmer(m, role: 'admin', saisie: {
    'patientCode': patient,
    'acte': acte,
    'salleId': 'SAL1',
    'date': '2026-11-24',
    'heure': heure,
    'dureeMinutes': 60,
    'urgence': urgence,
    'equipe': [
      for (final (i, p) in equipe.indexed) {'personnelId': p, 'poste': i == 0 ? d.blocPosteOperateur : d.blocPosteAnesthesie}
    ],
  });
  expect(r.refus, isEmpty, reason: '${r.refus}');
  return r.fiche!;
}

Future<void> attendre(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 150));
  }
}

Future<void> monter(WidgetTester t, Magasin m, {String role = 'admin'}) async {
  t.view.physicalSize = const Size(1440, 1500);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(RepaintBoundary(
      key: const Key('cap'),
      child: SighPoste(key: UniqueKey(), donnees: donnees, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: 'm3-bloc-dossier', magasin: m, horloge: () => auj)));
  await attendre(t);
}

Future<void> capturer(WidgetTester t, String nom) async {
  if (!_captures) return;
  await t.runAsync(() async {
    final RenderRepaintBoundary b = t.renderObject(find.byKey(const Key('cap')));
    final ui.Image img = await b.toImage(pixelRatio: 1.0);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    Directory(_sortie).createSync(recursive: true);
    File('$_sortie/$nom.png').writeAsBytesSync(data!.buffer.asUint8List());
  });
}

Finder onglet(String texte) => find.descendant(of: find.byKey(const Key('kit:onglets-barre')), matching: find.textContaining(texte));

Future<void> choisir(WidgetTester t, String patient) async {
  await t.tap(find.text(patient).first);
  await attendre(t);
}

void cas(String nom, Future<void> Function(WidgetTester) corps) => testWidgets(nom, (t) async {
      await corps(t);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 10));
    });

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  group('sans intervention choisie', () {
    cas('aucune intervention : état vide utile, bouton « Programmer » selon le droit, aucun bandeau', (t) async {
      await monter(t, magasin());
      expect(find.byKey(const Key('fiche-selecteur-vide')), findsOneWidget);
      expect(find.text('Aucune intervention programmée.'), findsOneWidget);
      expect(find.byType(NoteSigh), findsNothing, reason: 'la Direction ne veut plus de bandeau explicatif');
      expect(find.byKey(const Key('dossier:vide-programmer')), findsOneWidget);
      await capturer(t, '155-apres-sans-selection-vide');
      // Un rôle sans le geste de programmer n'a pas la commande : absente, pas grisée.
      await monter(t, magasin(), role: 'infirmier');
      expect(find.byKey(const Key('fiche-selecteur-vide')), findsOneWidget);
      expect(find.byKey(const Key('dossier:vide-programmer')), findsNothing);
    });

    cas('des interventions : le sélecteur les liste (patient, acte, salle, équipe, statut, complétude) avec ses filtres', (t) async {
      final m = magasin();
      programmer(m);
      programmer(m, patient: 'CBG/2/26', heure: '11:00', acte: 'Césarienne');
      await monter(t, m);
      expect(find.byKey(const Key('fiche-selecteur')), findsOneWidget);
      expect(find.byKey(const Key('dossier:entete')), findsNothing, reason: 'rien n’est ouvert tant qu’on ne choisit pas');
      expect(find.text('TIAMOU Bodje'), findsOneWidget);
      expect(find.text('Césarienne'), findsOneWidget);
      expect(find.text('Bloc 1'), findsNWidgets(2));
      expect(find.textContaining('Programmée'), findsWidgets);
      expect(find.textContaining('/13'), findsWidgets, reason: 'complétude du dossier, par intervention');
      expect(find.text('Programmées'), findsOneWidget);
      expect(find.byType(NoteSigh), findsNothing);
      await capturer(t, '155-apres-sans-selection-interventions');
    });
  });

  group('avec une intervention', () {
    cas('l’en-tête dit le patient, son âge, ses allergies, l’acte, la salle, l’équipe, l’état et la complétude', (t) async {
      final m = magasin();
      programmer(m);
      await monter(t, m);
      await choisir(t, 'TIAMOU Bodje');
      expect(find.byKey(const Key('dossier:entete')), findsOneWidget);
      expect(find.textContaining('CBG/1/26 · 36 ans'), findsOneWidget);
      expect(find.byKey(const Key('dossier:allergies')), findsOneWidget);
      expect(find.text('Allergie : Pénicilline'), findsOneWidget);
      expect(find.textContaining('Cure de hernie'), findsWidgets);
      expect(find.textContaining('Dr SURGEON Un'), findsWidgets);
      expect(find.byKey(const Key('dossier:completude')), findsOneWidget);
      expect(find.byKey(const Key('dossier:changer')), findsOneWidget);
      // Programmée : le pré-opératoire est « à faire » et rien n'est encore manquant.
      expect(find.byKey(const Key('dossier:manquantes')), findsNothing);
      expect(t.widget<BadgeSigh>(find.byKey(const Key('dossier:etat:cpa'))).libelle, 'À faire');
      await capturer(t, '155-apres-dossier-pre-operatoire');
      // Revenir à la liste.
      await t.tap(find.byKey(const Key('dossier:changer')));
      await attendre(t);
      expect(find.byKey(const Key('fiche-selecteur')), findsOneWidget);
    });

    cas('trois onglets : chaque phase porte ses étapes et le bouton de l’écran propriétaire', (t) async {
      final m = magasin();
      programmer(m);
      await monter(t, m);
      await choisir(t, 'TIAMOU Bodje');
      expect(find.byKey(const Key('dossier:phase:pre')), findsOneWidget);
      for (final e in ['consentement', 'cpa', 'bilan', 'jeune']) {
        expect(find.byKey(Key('dossier:etape:$e')), findsOneWidget, reason: e);
      }
      expect(find.byKey(const Key('dossier:ouvrir:cpa')), findsOneWidget);
      await t.tap(onglet('Per-opératoire'));
      await attendre(t);
      expect(find.byKey(const Key('dossier:phase:per')), findsOneWidget);
      for (final e in ['checklist_entree', 'cro', 'cra', 'checklist_sortie', 'equipe']) {
        expect(find.byKey(Key('dossier:etape:$e')), findsOneWidget, reason: e);
      }
      expect(find.byKey(const Key('dossier:ouvrir:cro')), findsOneWidget);
      expect(t.widget<BadgeSigh>(find.byKey(const Key('dossier:etat:equipe'))).libelle, 'Fait', reason: 'l’équipe est lue de l’intervention');
      await capturer(t, '155-apres-dossier-per-operatoire');
      await t.tap(onglet('Post-opératoire'));
      await attendre(t);
      expect(find.byKey(const Key('dossier:phase:post')), findsOneWidget);
      for (final e in ['surveillance', 'reveil', 'prescriptions', 'sortie']) {
        expect(find.byKey(Key('dossier:etape:$e')), findsOneWidget, reason: e);
      }
      await capturer(t, '155-apres-dossier-post-operatoire');
    });

    cas('une étape faite se lit des fiches existantes ; une étape en retard est SIGNALÉE (pastille), sans rien bloquer', (t) async {
      final m = magasin();
      final i = programmer(m);
      m.collection('cpa').inserer({'statut': 'actif', 'patientId': 'PAT1', 'patientCode': 'CBG/1/26', 'date': '2026-11-20', 'jeuneConsigne': true, 'reference': 'CPA-1'}, prefixe: 'CPA');
      m.collection(d.colInterventionsBloc).mettreAJour(i['id'], {'etat': d.blocEtatEnCours});
      await monter(t, m);
      await choisir(t, 'TIAMOU Bodje');
      expect(t.widget<BadgeSigh>(find.byKey(const Key('dossier:etat:cpa'))).libelle, 'Fait');
      expect(t.widget<BadgeSigh>(find.byKey(const Key('dossier:etat:jeune'))).libelle, 'Fait');
      expect(t.widget<BadgeSigh>(find.byKey(const Key('dossier:etat:consentement'))).libelle, 'Manquant');
      expect(find.byKey(const Key('dossier:manquantes')), findsOneWidget);
      expect(find.byKey(const Key('dossier:terminer')), findsOneWidget, reason: 'aucune pastille ne bloque les commandes');
    });

    cas('la lecture n’écrit rien : ouvrir, parcourir les onglets, revenir à la liste ne change aucune fiche ni le journal', (t) async {
      final m = magasin();
      programmer(m);
      String etat() => jsonEncode([for (final n in ['interventionsBloc', 'consentementsBloc', 'cpa', 'checklistsBloc', 'crAnesthesie', 'crOperatoires', 'audit']) m.collection(n).toutes]);
      final avant = etat();
      await monter(t, m);
      await choisir(t, 'TIAMOU Bodje');
      await t.tap(onglet('Per-opératoire'));
      await attendre(t);
      await t.tap(onglet('Post-opératoire'));
      await attendre(t);
      await t.tap(find.byKey(const Key('dossier:changer')));
      await attendre(t);
      expect(etat(), avant);
    });
  });

  group('consentement, urgence et droits', () {
    Fiche texteValide() => {'id': 'TCB1', 'statut': 'actif', 'code': 'CONS-GEN', 'version': 1, 'dateEffet': '2026-11-01', 'texte': 'Je consens à l’intervention décrite.', 'validation': 'valide'};

    cas('sans texte en vigueur le dossier le dit ; avec un texte validé, il est lu en éditeur riche (lecture seule) et la signature est offerte puis affichée', (t) async {
      final m = magasin();
      final i = programmer(m);
      await monter(t, m, role: 'chirurgien');
      await choisir(t, 'TIAMOU Bodje');
      expect(find.byKey(const Key('consentement:sans-texte')), findsOneWidget);
      expect(find.byKey(const Key('consentement:signer')), findsNothing);
      m.collection(d.colTextesConsentementBloc).inserer({...texteValide()}..remove('id'), prefixe: 'TCB');
      await attendre(t);
      expect(find.byKey(const Key('dossier:consentement-texte-en-vigueur')), findsOneWidget);
      expect(find.byType(EditeurTexteRiche), findsOneWidget);
      expect(find.byKey(const Key('consentement:signer')), findsOneWidget);
      BlocProgrammationPoste.signer(m, i, role: 'chirurgien', signataire: 'Awa TIAMOU', qualite: d.blocQualitePatient);
      await attendre(t);
      expect(find.byKey(const Key('consentement:signer')), findsNothing);
      expect(find.byKey(const Key('consentement:revoquer')), findsOneWidget);
      expect(find.text('Awa TIAMOU (le patient)'), findsOneWidget);
      expect(find.byKey(const Key('dossier:consentement-texte-signe')), findsOneWidget);
      expect(t.widget<BadgeSigh>(find.byKey(const Key('dossier:etat:consentement'))).libelle, 'Fait');
    });

    cas('sans le geste « faire signer », la commande est absente et le dossier le dit', (t) async {
      final m = magasin({
        d.colTextesConsentementBloc: [texteValide()],
        'rbac': [
          {'id': 'R9', 'role': 'infirmier', 'statut': 'actif', 'droitsGestes': {d.gesteBlocSignerConsentement: false}},
        ]
      });
      programmer(m);
      await monter(t, m, role: 'infirmier');
      await choisir(t, 'TIAMOU Bodje');
      expect(find.byKey(const Key('consentement:signer')), findsNothing);
      expect(find.byKey(const Key('consentement:sans-droit')), findsOneWidget);
    });

    cas('démarrer sans consentement : refus nommé CONSENTEMENT_REQUIS, rien ne change ; en urgence, le démarrage passe', (t) async {
      final m = magasin();
      final i = programmer(m);
      await monter(t, m);
      await choisir(t, 'TIAMOU Bodje');
      await t.tap(find.byKey(const Key('dossier:demarrer')));
      await attendre(t);
      expect(find.textContaining(d.codeBlocSansConsentement), findsWidgets);
      expect(m.collection(d.colInterventionsBloc).parId(i['id'])!['etat'], d.blocEtatProgrammee);
      ToastsSigh.viderPourTests();

      final m2 = magasin();
      final u = programmer(m2, urgence: true);
      await monter(t, m2);
      await choisir(t, 'TIAMOU Bodje');
      expect(find.textContaining('Urgence'), findsWidgets);
      await t.tap(find.byKey(const Key('dossier:demarrer')));
      await attendre(t);
      expect(m2.collection(d.colInterventionsBloc).parId(u['id'])!['etat'], d.blocEtatEnCours);
      expect(find.byKey(const Key('dossier:terminer')), findsOneWidget);
    });

    cas('un rôle sans droit d’édition n’a ni « Démarrer » ni « Terminer »', (t) async {
      final m = magasin();
      programmer(m);
      await monter(t, m, role: 'direction');
      await choisir(t, 'TIAMOU Bodje');
      expect(find.byKey(const Key('dossier:demarrer')), findsNothing);
      expect(find.byKey(const Key('dossier:terminer')), findsNothing);
    });
  });
}
