// FORMULAIRE D'OUVERTURE DU DOSSIER ET ÉCRAN « ÉLÉMENTS MÉDICAUX » (Direction, 23/11/2026) : allergies et antécédents en saisie libre qui enrichit le référentiel, quartier libre,
// CRUD des référentiels (créer, modifier, archiver, restaurer, rechercher, doublon refusé et nommé), navigation et droits dérivés de l'écran voisin.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/modules/m1/elements_medicaux.dart';

import 'aide_polices.dart';

final donnees = DonneesNavigation.depuisDossier();
final auj = DateTime(2026, 11, 23, 10);

Magasin magasin([Map<String, List<Map<String, Object?>>> jeux = const {}]) => Magasin({
      'audit': const [],
      'rbac': const [],
      'patients': [
        {'id': 'P1', 'code': 'CBG/1/26', 'nom': 'AGORO', 'prenom': 'Awa', 'quartier': 'Akpakpa', 'statut': 'actif'},
        {'id': 'P2', 'code': 'CBG/2/26', 'nom': 'ESSAI', 'prenom': 'Patient', 'quartier': 'Zongo', 'statut': 'actif'},
      ],
      for (final e in jeux.entries) e.key: [for (final x in e.value) {...x}],
    }, 'POSTE');

Future<void> ouvrir(WidgetTester t, Magasin m, String ecran, {String role = 'admin'}) async {
  t.view.physicalSize = const Size(1600, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(key: UniqueKey(), donnees: donnees, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: ecran, magasin: m, horloge: () => auj));
  for (var i = 0; i < 5; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> toucher(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  // Un défilement ANIMÉ en cours (la page se ramène vers le champ qui a gardé le focus, plus d'une seconde) fait IGNORER les pointeurs au Scrollable : on le laisse finir avant de toucher.
  bool defile() => find.byType(Scrollable).evaluate().any((e) => ((e as StatefulElement).state as ScrollableState).position.isScrollingNotifier.value);
  for (var i = 0; i < 30 && defile(); i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 150));
  }
}

Future<void> saisir(WidgetTester t, String champ, String valeur) async {
  await t.enterText(find.descendant(of: find.byKey(Key('kit:champ:$champ')), matching: find.byType(TextField)).first, valeur);
  await t.pump();
}

void cas(String nom, Future<void> Function(WidgetTester) corps) => testWidgets(nom, (t) async {
      await corps(t);
      await t.pump(const Duration(seconds: 10));
    });

void main() {
  setUpAll(chargerPolices);
  tearDown(() {
    ToastsSigh.viderPourTests();
    ElementsReference.debrancher();
  });

  group('ouverture du dossier patient : allergies et antécédents en saisie libre, quartier libre', () {
    cas('les champs ne sont pas bloquants : saisie libre acceptée, aide sans phrase de blocage, quartier en texte libre, sans pastilles de suggestions (01/12/2026)', (t) async {
      final m = magasin();
      await ouvrir(t, m, 'm1-patient-nouveau');
      final ctl = t.widget<FormulaireSigh>(find.byType(FormulaireSigh).first).controleur;
      final all = ctl.champs.firstWhere((c) => c.nom == 'allergies');
      final ant = ctl.champs.firstWhere((c) => c.nom == 'antecedents');
      expect(all.type, TypeChamp.multiselect);
      expect(all.saisieLibre, isTrue);
      expect(ant.saisieLibre, isTrue);
      expect(all.aide, isNot(contains('bloque')), reason: 'l’aide ne laisse pas croire à un blocage de saisie');
      expect(all.options.map((o) => o.valeur), isNot(contains('Aucune allergie connue')));
      final q = ctl.champs.firstWhere((c) => c.nom == 'quartier');
      expect(q.type, TypeChamp.texte, reason: 'jamais une liste imposée');
      expect(q.suggestions, isEmpty, reason: 'plus de pastilles de quartiers sous le champ (Direction, 01/12/2026)');
    });

    cas('un dossier s’ouvre avec un quartier hors de toute liste et une allergie absente de la liste ; la nouvelle allergie enrichit le référentiel', (t) async {
      final m = magasin();
      await ouvrir(t, m, 'm1-patient-nouveau');
      await saisir(t, 'nom', 'Bounoukia');
      await saisir(t, 'prenom', 'Zapeto');
      final ctl = t.widget<FormulaireSigh>(find.byType(FormulaireSigh).first).controleur;
      ctl.poser('naissanceConnue', 'age');
      await t.pump();
      await saisir(t, 'age', '41');
      await saisir(t, 'telephone', '97000001');
      await saisir(t, 'quartier', 'Village de passage');
      // la saisie libre de la liste des allergies
      await toucher(t, find.descendant(of: find.byKey(const Key('kit:champ:allergies')), matching: find.byType(InkWell)).first);
      await t.enterText(find.byKey(const Key('kit:libre:allergies')), 'gluten');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pump();
      expect(ctl['allergies'], ['Gluten']);
      await t.tapAt(const Offset(5, 5));
      await t.pump(const Duration(milliseconds: 300));
      await toucher(t, find.text('Ouvrir le dossier').last);
      final cree = m.collection('patients').toutes.firstWhere((x) => x['nom'] == 'Bounoukia');
      expect(cree['quartier'], 'Village de passage', reason: 'le quartier ne bloque jamais l’ouverture');
      expect(cree['allergies'], ['Gluten']);
      final ref = m.collection(colElementsReference).toutes.where((f) => f['liste'] == refListeAllergies).map((f) => f['libelle']);
      expect(ref, contains('Gluten'), reason: 'la nouvelle allergie entre au référentiel');
      expect(patAllergies, contains('Gluten'));
      expect(patAllergies.last, 'Aucune allergie connue');
    });

    test('une allergie déjà proposée (autre casse, sans accent) n’est pas ajoutée deux fois', () {
      final m = magasin();
      expect(enrichirElementsMedicaux(m, allergies: ['penicilline', 'Latex'], antecedents: ['hypertension arterielle']), ['Latex']);
      expect(enrichirElementsMedicaux(m, allergies: ['LATEX']), isEmpty);
    });
  });

  group('« Éléments médicaux » (m1-elements-medicaux)', () {
    test('rangée « Patients & Dossier médical », juste après « Antécédents & allergies », droits dérivés de ce voisin pour tous les rôles', () {
      final nav = donnees;
      final rangee = nav.manifeste.rangeeDe(DonneesNavigation.ecranElementsMedicaux);
      expect(rangee, isNotNull);
      expect(rangee!.domaine, 'Soins');
      expect(rangee.ecrans.indexOf(DonneesNavigation.ecranElementsMedicaux), rangee.ecrans.indexOf('m1-antecedents') + 1);
      final roles = [for (final r in nav.matrice.rolesBruts) '${r['id']}'];
      expect(roles, isNotEmpty);
      const e = DonneesNavigation.ecranElementsMedicaux;
      for (final r in roles) {
        expect(nav.matrice.peutVoir(r, e), nav.matrice.peutVoir(r, 'm1-antecedents'), reason: '$r voir');
        expect(nav.matrice.peutEditer(r, e), nav.matrice.peutEditer(r, 'm1-antecedents'), reason: '$r éditer');
        expect(nav.matrice.peutAnnuler(r, e), nav.matrice.peutAnnuler(r, 'm1-antecedents'), reason: '$r annuler');
      }
    });

    cas('l’ouverture amorce la liste d’attente ; créer, rechercher, modifier, archiver (annulable), restaurer ; un doublon est refusé et nommé', (t) async {
      final m = magasin();
      await ouvrir(t, m, 'm1-elements-medicaux');
      final col = m.collection(colElementsReference);
      expect(col.actives.where((f) => f['liste'] == refListeAllergies).length, greaterThanOrEqualTo(5), reason: 'la liste d’attente est amorcée en fiches');
      expect(col.actives.any((f) => f['libelle'] == 'Aucune allergie connue'), isFalse, reason: '« Aucune » n’est pas un élément');
      // créer
      await toucher(t, find.widgetWithText(BoutonSigh, 'Nouvel élément'));
      var ctl = t.widget<FormulaireSigh>(find.byType(FormulaireSigh).last).controleur;
      ctl.poser('liste', refListeAllergies);
      ctl.poser('libelle', 'latex');
      await toucher(t, find.widgetWithText(BoutonSigh, 'Créer'));
      expect(col.actives.any((f) => f['libelle'] == 'Latex' && f['liste'] == refListeAllergies), isTrue);
      expect(patAllergies, contains('Latex'));
      // doublon : refusé, nommé, rien d'écrit
      final avant = col.toutes.length;
      await toucher(t, find.widgetWithText(BoutonSigh, 'Nouvel élément'));
      ctl = t.widget<FormulaireSigh>(find.byType(FormulaireSigh).last).controleur;
      ctl.poser('liste', refListeAllergies);
      ctl.poser('libelle', ' LATEX ');
      await toucher(t, find.widgetWithText(BoutonSigh, 'Créer'));
      expect(find.textContaining('ELEMENT_DOUBLON'), findsWidgets);
      expect(col.toutes.length, avant);
      await toucher(t, find.descendant(of: find.byKey(const Key('kit:modale-panneau')), matching: find.widgetWithText(BoutonSigh, 'Annuler')));
      // archiver un élément : il n'est plus proposé, la fiche reste (RG-14)
      final latex = col.actives.firstWhere((f) => f['libelle'] == 'Latex');
      col.archiver(latex['id']);
      await t.pump();
      expect(patAllergies, isNot(contains('Latex')));
      expect(col.toutes.any((f) => f['id'] == latex['id']), isTrue, reason: 'jamais de suppression physique');
      // recréer un élément archivé : refus nommé qui oriente vers la restauration
      expect(refRefuser(refListeAllergies, 'Latex', col.toutes)?.code, 'ELEMENT_ARCHIVE_EXISTANT');
      col.restaurer(latex['id']);
      await t.pump();
      expect(patAllergies, contains('Latex'));
    });

    cas('modifier un libellé ne réécrit pas les dossiers ; la valeur d’attente renommée ne revient pas ; un profil sans droit d’écriture ne voit aucune commande', (t) async {
      final m = magasin({
        'patients': [
          {'id': 'P1', 'code': 'CBG/1/26', 'nom': 'AGORO', 'prenom': 'Awa', 'allergies': ['Pénicilline'], 'statut': 'actif'},
        ]
      });
      await ouvrir(t, m, 'm1-elements-medicaux');
      final col = m.collection(colElementsReference);
      final peni = col.actives.firstWhere((f) => f['libelle'] == 'Pénicilline');
      col.mettreAJour(peni['id'], {'libelle': 'Pénicillines'});
      await t.pump();
      expect(patAllergies, contains('Pénicillines'));
      expect(patAllergies, isNot(contains('Pénicilline')));
      expect(m.collection('patients').parId('P1')!['allergies'], ['Pénicilline'], reason: 'les dossiers déjà saisis gardent leur libellé');
      // lecture seule : commandes absentes
      await ouvrir(t, m, 'm1-elements-medicaux', role: 'anesthesiste');
      expect(find.widgetWithText(BoutonSigh, 'Nouvel élément'), findsNothing);
    });
  });
}
