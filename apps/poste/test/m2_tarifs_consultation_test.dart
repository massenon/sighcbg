import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/tarifs_poste.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/m2/cs_tarifs_consultation.dart';

import 'aide_polices.dart';
import 'aide_prix.dart';
import 'aide_qualite.dart' show ouvrir, toucher, saisir, choisir, cas, donnees, aujourdhui;

/// « Tarifs de consultation » (Direction, 21/11/2026) : l'écran qui fixe le prix de chaque type de consultation, et le formulaire « Nouvelle consultation » qui CHOISIT ce prix au lieu de le saisir.
/// Rien n'est recopié : les types viennent du référentiel de prix et des spécialités du magasin, les prix du moteur des prix.
List<Map<String, Object?>> livre(String nom) =>
    [for (final x in (jsonDecode(File('assets/donnees/jeu/$nom.json').readAsStringSync()) as List)) (x as Map).cast<String, Object?>()];

Magasin magasin() {
  // Le jeu livré ne porte aucun prix (Direction, 21/11/2026) : la grille d'attente de la référence de test est posée, comme le ferait la clinique par un import.
  final m = _magasinSansPrix();
  semerGrilleDeReference(m, provisoire: false);
  return m;
}

Magasin _magasinSansPrix() => Magasin({
      'audit': const <Fiche>[],
      'specialites': specFichesDeBase(),
      'patients': [for (final p in livre('patients').take(3)) {...p}],
      'personnel': livre('personnel'),
      'actes': livre('actes'),
      'catalogueTarifs': livre('catalogueTarifs'),
      'tarifs': livre('tarifs'),
      'versionsTarif': livre('versionsTarif'),
      'couverturesAssurance': livre('couverturesAssurance'),
      'consultations': const <Fiche>[],
      'factures': const <Fiche>[],
      'ecritures': const <Fiche>[],
      'fileAttente': const <Fiche>[],
    }, 'POSTE', {...(jsonDecode(File('test/fixtures/jeu_reference/referentiels.json').readAsStringSync()) as Map).cast<String, Object?>()});

bool aTooltip(String t) => find.byTooltip(t).evaluate().isNotEmpty;

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  group('les types de consultation, tirés des données', () {
    test('toutes les prestations de la famille consultation et toutes les spécialités actives, aucune liste en dur', () {
      final m = magasin();
      final types = typesConsultation(m);
      final h = TarifsPoste.lire(m);
      final prestations = [for (final p in h.tarifs) if (p['statut'] != 'archive' && p['famille'] == 'CONSULTATION') '${p['code']}'];
      expect(prestations, isNotEmpty);
      for (final code in prestations) {
        expect(types.where((t) => t.valeur == code && !t.estSpecialite), hasLength(1), reason: code);
      }
      final specs = [for (final f in m.collection('specialites').actives) '${f['code']}'];
      expect(specs.length, 14);
      expect(types.where((t) => t.estSpecialite).map((t) => t.specialite).toList(), specs);
      // Une fiche de plus, un type de plus : rien n'est écrit dans le code.
      m.collection('specialites').inserer({'code': 'dermatologie', 'libelle': 'Dermatologie', 'statut': 'actif', 'ordre': 99, 'modele': {'version': 1, 'sections': []}}, prefixe: 'SPE');
      expect(typesConsultation(m).any((t) => t.valeur == 'spec:dermatologie'), isTrue);
    });

    test('le prix d\'un type est celui du moteur des prix à la date ; un type sans prix est « absent », jamais zéro', () {
      final m = magasin();
      final h = TarifsPoste.lire(m);
      final jour = tarIso(aujourdhui);
      final cardio = typeConsultationDe(m, 'spec:cardiologie')!;
      final p = prixDuType(m, cardio, jour);
      expect(p.absent, isFalse);
      expect(p.na, TarifsPoste.prixActe(m, cardio.codePrix, aujourdhui: aujourdhui));
      expect(h.parCode[cardio.codePrix], isNotNull);
      final sante = typeConsultationDe(m, 'spec:sante-publique')!;
      expect(sante.codePrix, isNull);
      expect(prixDuType(m, sante, jour).absent, isTrue);
      expect(prixDuType(m, sante, jour).na, isNull);
      expect(optionsTarifDuPrix(prixDuType(m, sante, jour)), isEmpty);
    });
  });

  group('l\'écran « Tarifs de consultation »', () {
    cas('la liste montre chaque type avec le prix du moteur ; « à valider » quand il n\'y en a pas', (t) async {
      final m = magasin();
      await ouvrir(t, m, 'm2-tarifs-consultation', role: 'admin');
      expect(find.text('Types de consultation et prix en vigueur'), findsOneWidget);
      expect(find.text('Consultation généraliste'), findsOneWidget);
      expect(find.text('Consultation — Cardiologie'), findsOneWidget);
      final prix = TarifsPoste.prixActe(m, 'CH01', aujourdhui: aujourdhui)!;
      expect(find.text(money(prix, avecDevise: false)), findsWidgets);
      expect(find.text('à valider'), findsWidgets, reason: 'la spécialité sans acte de consultation n\'a pas de prix');
      expect(find.byKey(const Key('tarifs-consultation:sans-prix')), findsOneWidget);
    });

    cas('« Éditer » ouvre la modale de « Tarifs et prix » ; le Oui met le prix en vigueur et l\'écran le relit', (t) async {
      final m = magasin();
      await ouvrir(t, m, 'm2-tarifs-consultation', role: 'admin');
      await t.enterText(find.byType(TextField).first, 'Consultation généraliste');
      await t.pump(const Duration(milliseconds: 400));
      await toucher(t, find.byTooltip('Éditer').first);
      expect(find.text('Proposer un changement de prix'), findsOneWidget);
      expect(find.textContaining('MG01'), findsWidgets);
      await saisir(t, 'prixNonAssure', '6000');
      await choisir(t, 'etatAssure', 'Prix unique (aucune colonne assurée)');
      await saisir(t, 'motif', 'Test : nouveau prix de la consultation générale');
      await toucher(t, find.widgetWithText(BoutonSigh, 'Valider'));
      expect(TarifsPoste.prixActe(m, 'MG01', aujourdhui: aujourdhui), 6000);
      expect(find.text(money(6000, avecDevise: false)), findsWidgets);
    });

    cas('un type de spécialité sans prix : la commande ouvre « Fixer le prix » prérempli (famille consultation, libellé de la spécialité), jamais « Nouvelle prestation » (25/11/2026)', (t) async {
      final m = magasin();
      await ouvrir(t, m, 'm2-tarifs-consultation', role: 'admin');
      await t.enterText(find.byType(TextField).first, 'Santé publique');
      await t.pump(const Duration(milliseconds: 400));
      await toucher(t, find.byTooltip('Éditer').first);
      expect(find.text('Fixer le prix'), findsWidgets);
      expect(find.text('Nouvelle prestation'), findsNothing);
      final libelle = t.widget<TextField>(find.descendant(of: find.byKey(const Key('kit:champ:libelle')), matching: find.byType(TextField)));
      expect(libelle.controller?.text, 'Consultation — Santé publique');
    });

    cas('les droits : la commande est ABSENTE sans le geste « décider un prix » (le médecin lit), présente pour la DAF qui ouvre l\'écran par « Tarifs et prix »', (t) async {
      final m = magasin();
      await ouvrir(t, m, 'm2-tarifs-consultation', role: 'medecin');
      expect(find.text('Consultation généraliste'), findsOneWidget, reason: 'la lecture est celle de « Consultations »');
      expect(aTooltip('Éditer'), isFalse, reason: 'une commande interdite est absente, jamais grisée');
      expect(aTooltip('Archiver'), isFalse);
      expect(find.byKey(const Key('tarifs-consultation:ajouter')), findsNothing, reason: '« Ajouter » est absent sans le geste');
      expect(find.textContaining('Lecture seule'), findsOneWidget);

      await ouvrir(t, m, 'm2-tarifs-consultation', role: 'da');
      expect(find.text('Consultation généraliste'), findsOneWidget);
      expect(aTooltip('Éditer'), isTrue);
      expect(aTooltip('Archiver'), isTrue, reason: 'un type porté par une prestation de prix s’archive');
      expect(find.byKey(const Key('tarifs-consultation:ajouter')), findsOneWidget);

      await ouvrir(t, m, 'm2-tarifs-consultation', role: 'caissier');
      expect(find.text('Consultation généraliste'), findsNothing, reason: 'un profil qui n\'ouvre ni « Consultations » ni « Tarifs et prix » n\'a pas l\'écran');
    });

    // 08/12/2026 (Direction, doublon de « Tarifs et prix ») : l'écran quitte la navigation ; il reste au manifeste adapté (son adresse s'ouvre) avec ses droits.
    test('hors navigation depuis le 08/12/2026 : aucune rangée, mais l’écran et ses droits restent, sans toucher au manifeste', () {
      final nav = donnees.aChaud(magasin());
      expect(File('assets/donnees/manifeste.json').readAsStringSync().contains('m2-tarifs-consultation'), isFalse, reason: 'le manifeste de la maquette n\'est pas modifié à la main : l\'adaptation passe par adapterManifeste');
      final e = nav.manifeste.ecran('m2-tarifs-consultation')!;
      expect(e.label, 'Tarifs de consultation');
      expect(nav.manifeste.rangees.where((r) => r.ecrans.contains('m2-tarifs-consultation')), isEmpty);
      expect(DonneesNavigation.ecransHorsNavigation, contains('m2-tarifs-consultation'));
      expect(nav.matrice.peutVoir('medecin', 'm2-tarifs-consultation'), isTrue);
      expect(nav.matrice.peutVoir('da', 'm2-tarifs-consultation'), isTrue);
      expect(nav.matrice.peutVoir('caissier', 'm2-tarifs-consultation'), isFalse);
    });
  });

  group('« Nouvelle consultation » : le tarif se choisit', () {
    Future<void> remplir(WidgetTester t, String type) async {
      await toucher(t, find.text('Nouveau').first);
      expect(find.text('Nouvelle consultation'), findsOneWidget);
      expect(find.byKey(const Key('kit:champ:typeConsultation')), findsOneWidget);
      expect(find.textContaining('Type de consultation'), findsWidgets);
      await choisir(t, 'patientCode', 'CBG/2/26 — BIO-GUERA Hadjara');
      await choisir(t, 'typeConsultation', type);
      await saisir(t, 'motif', 'Test');
    }

    cas('le champ « Type de consultation » liste les consultations généralistes ET toutes les spécialités ; le tarif est une sélection, pas une saisie', (t) async {
      final m = magasin();
      await ouvrir(t, m, 'm2-consultations', role: 'admin');
      await toucher(t, find.text('Nouveau').first);
      await toucher(t, find.descendant(of: find.byKey(const Key('kit:champ:typeConsultation')), matching: find.byType(InkWell)).first);
      for (final x in typesConsultation(m).take(6)) {
        expect(find.text(x.libelle).evaluate().isNotEmpty || find.textContaining(x.libelle).evaluate().isNotEmpty, isTrue, reason: x.libelle);
      }
      // Le panneau est paresseux (plus de neuf entrées) : on cherche la spécialité sans prix.
      await t.enterText(find.byType(TextField).last, 'Santé publique');
      await t.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('Consultation — Santé publique — tarif à valider'), findsOneWidget);
      // Aucun champ « Tarif » de saisie libre : le champ nombre d'avant n'existe plus.
      expect(find.byKey(const Key('kit:champ:tarif')), findsNothing);
    });

    cas('un type de spécialité : le tarif proposé est celui du moteur des prix, la consultation le porte avec son code de prix et sa spécialité', (t) async {
      final m = magasin();
      await ouvrir(t, m, 'm2-consultations', role: 'admin');
      await remplir(t, 'Consultation — Cardiologie');
      expect(find.byKey(const Key('kit:champ:tarifSel_spec:cardiologie')), findsOneWidget, reason: 'le tarif est un champ de SÉLECTION du type choisi');
      final prix = TarifsPoste.prixActe(m, 'CH01', aujourdhui: aujourdhui)!;
      expect(find.textContaining(money(prix)), findsWidgets);
      await toucher(t, find.widgetWithText(BoutonSigh, 'Créer'));
      final c = m.collection('consultations').toutes.single;
      expect(c['tarif'], prix);
      expect(c['tarifCode'], 'CH01');
      expect(c['specialite'], 'cardiologie');
      expect(c['type'], 'Consultation — Cardiologie');
    });

    cas('un type sans prix en vigueur : refus NOMMÉ qui renvoie à « Tarifs de consultation » ; rien n\'est écrit, jamais un tarif saisi ni zéro', (t) async {
      final m = magasin();
      await ouvrir(t, m, 'm2-consultations', role: 'admin');
      await remplir(t, 'Consultation — Santé publique — tarif à valider');
      expect(find.byKey(const Key('kit:champ:tarifSel_spec:sante-publique')), findsNothing, reason: 'pas de prix, donc pas de tarif à choisir');
      await toucher(t, find.widgetWithText(BoutonSigh, 'Créer'));
      expect(find.textContaining('TARIF_CONSULTATION_ABSENT'), findsOneWidget);
      expect(find.textContaining('Tarifs de consultation'), findsWidgets);
      expect(m.collection('consultations').toutes, isEmpty);
    });
  });
}
