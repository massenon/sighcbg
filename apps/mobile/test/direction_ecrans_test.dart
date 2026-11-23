// LE TÉLÉPHONE DE LA DIRECTION (23/11/2026) : tableau de bord, pilotage et validations en lecture ; droits dérivés de la matrice ; refus nommés ; aucune commande de validation.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_mobile/main.dart';
import 'package:sigh_mobile/moteur/moteur_mobile.dart';

import 'aide_mobile.dart';

typedef Fiche = Map<String, Object?>;

final maintenant = DateTime.utc(2026, 11, 23, 14, 5);

class FauxMoteurDirection implements MoteurMobile, ExtensionsDirection {
  FauxMoteurDirection({String fonction = 'direction', TableauRecu? tableau})
      : droits = SuiviDroits(graineDeTest(), role: mobRoleDroits(reception: false, fonction: fonction)),
        tableauDirection = ValueNotifier(tableau);

  @override
  final SuiviDroits droits;
  @override
  final ValueNotifier<TableauRecu?> tableauDirection;
  @override
  ProfilMobile? get profil => ProfilMobile.direction;
  @override
  ServiceSoignant? get soignant => null;
  @override
  final ValueNotifier<EtatMobile> etat = ValueNotifier(const EtatMobile(horsLigne: true));
  @override
  Future<void> appairer({required String code, required String cleClinique, String agent = ''}) async {}
  @override
  Future<List<RefusAffiche>> aTraiter() async => const [];
  @override
  Future<List<FichePatient>> tournee() async => const [];
  @override
  Future<List<FichePatient>> dossiersCrees() async => const [];
  @override
  Future<String> creerPatient(Map<String, Object?> champs) async => throw StateError('un téléphone de la Direction ne crée aucun dossier');
}

CompteFamille compte(String id, String libelle, List<String> ids) => CompteFamille(
    famille: id, libelle: libelle, module: 'CFG', mode: 'fiche-marquee', collections: const [], champs: const [], roles: const [], profil: '', ecran: '',
    enAttente: ids.length, total: ids.length, nonAmorce: false, ids: ids);

Map<String, Object?> instantane([Map<String, Object?> surcharge = const {}]) =>
    {...(jsonDecode(File('../../packages/schema/indicateurs-clinique.exemple.json').readAsStringSync()) as Map).cast<String, Object?>(), ...surcharge};

MobTableauDirection message(DateTime le, {Map<String, Object?> inst = const {}, List<CompteFamille>? comptes}) => mobDecoderTableauDirection(mobConstruireTableauDirection(
    instantane: instantane(inst),
    comptes: comptes ??
        [
          compte('actes', 'Tarifs des actes (valeurs d’attente)', ['ACT1', 'ACT2']),
          compte('enquetes', 'Modèles d’enquête', ['ENQ1'])
        ],
    libellesElements: {'actes|ACT1': 'Consultation spécialisée', 'actes|ACT2': 'Pansement', 'enquetes|ENQ1': 'Satisfaction des patients'},
    maintenant: le));

TableauRecu recu({DateTime? le, Map<String, Object?> inst = const {}, TableauRecu? precedent, List<CompteFamille>? comptes}) {
  // L'écran juge la fraîcheur à l'heure du téléphone : l'instantané par défaut a 12 minutes à l'instant du test.
  final t = message(le ?? DateTime.now().toUtc().subtract(const Duration(minutes: 12)), inst: inst, comptes: comptes);
  return TableauRecu(tableau: t, avant: precedent?.tableau, recuLe: maintenant);
}

Future<FauxMoteurDirection> ouvrir(WidgetTester t, {String fonction = 'direction', TableauRecu? tableau, bool sans = false}) async {
  t.view.physicalSize = const Size(900, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final m = FauxMoteurDirection(fonction: fonction, tableau: sans ? null : (tableau ?? recu()));
  await t.pumpWidget(SighMobile(moteur: m));
  await t.pumpAndSettle();
  return m;
}

Fiche decision(String role, Map<String, Object?> ecrans) => {'id': 'RBACX-$role', 'role': role, 'statut': 'actif', 'droitsEcrans': ecrans, 'definiLe': '2026-11-23'};
Map<String, Object?> sansVoir() => {'voir': false, 'editer': false, 'annuler': false};

void main() {
  testWidgets('la Direction voit les trois écrans, la date d\'établissement et les indicateurs du mois', (t) async {
    await ouvrir(t);
    expect(find.byKey(const Key('onglet-tableau-de-bord')), findsOneWidget);
    expect(find.byKey(const Key('onglet-pilotage')), findsOneWidget);
    expect(find.byKey(const Key('onglet-validations')), findsOneWidget);
    expect(find.byKey(const Key('fraicheur')), findsOneWidget);
    expect(find.textContaining('Établi le'), findsOneWidget);
    expect(find.textContaining('il y a 12 min'), findsOneWidget);
    expect(find.byKey(const Key('valeur-facture')), findsOneWidget);
    expect(tester(t, 'valeur-facture'), contains('15'));
    expect(tester(t, 'valeur-facture'), contains('FCFA'));
    expect(find.byKey(const Key('etat-jeu')), findsOneWidget, reason: 'l\'exemple est de démonstration : on le dit');
  });

  testWidgets('une mesure non calculable dit « non disponible », jamais zéro', (t) async {
    await ouvrir(t, tableau: recu(inst: {'facturation_mois': {'factures_emises': null, 'montant_facture': null, 'montant_encaisse': 0, 'reste_du': null}}));
    expect(tester(t, 'valeur-facture'), 'non disponible');
    expect(tester(t, 'valeur-factures'), 'non disponible');
    expect(tester(t, 'valeur-encaisse').replaceAll('\u00A0', ' ').replaceAll('\u202F', ' '), '0 FCFA');
  });

  testWidgets('rien reçu de la mère : le refus se nomme (code, motif, geste)', (t) async {
    await ouvrir(t, sans: true);
    expect(find.byKey(const Key('tableau-absent')), findsOneWidget);
    expect(find.text(mobRefusTableauAbsent.motif), findsOneWidget);
    expect(find.text('À faire : ${mobRefusTableauAbsent.geste}'), findsOneWidget);
    expect(find.text(mobRefusTableauAbsent.code), findsOneWidget);
  });

  testWidgets('un tableau ancien se signale', (t) async {
    // L'horloge de l'écran est celle du téléphone : l'instantané de 2026 est donc ancien.
    await ouvrir(t, tableau: recu(le: DateTime.utc(2026, 1, 1)));
    expect(find.textContaining('ancien'), findsOneWidget);
  });

  testWidgets('Pilotage & analyse compare au message précédent et ne juge pas quand une mesure manque', (t) async {
    final avant = recu(inst: {'taux_occupation_lits_pct': 40, 'facturation_mois': {'factures_emises': 1, 'montant_facture': 10000, 'montant_encaisse': 5000, 'reste_du': 5000}});
    await ouvrir(t, tableau: recu(precedent: avant, inst: {'taux_occupation_lits_pct': null}));
    await t.tap(find.byKey(const Key('onglet-pilotage')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('pilotage')), findsOneWidget);
    expect(tester(t, 'variation-facture'), contains('+'));
    expect(tester(t, 'variation-occupation'), 'Variation : non disponible');
    expect(tester(t, 'valeur-occupation'), 'non disponible');
  });

  testWidgets('les validations : liste en lecture seule, renvoi « à valider au poste » nommé, AUCUNE commande de validation', (t) async {
    await ouvrir(t);
    await t.ensureVisible(find.byKey(const Key('onglet-validations')));
    await t.tap(find.byKey(const Key('onglet-validations')));
    await t.pumpAndSettle();
    expect(tester(t, 'validations-total'), contains('3 éléments à valider'));
    await t.tap(find.byKey(const Key('famille-actes')));
    await t.pumpAndSettle();
    expect(find.text('Consultation spécialisée'), findsOneWidget);
    expect(find.byKey(const Key('au-poste-actes')), findsOneWidget);
    expect(find.textContaining('VALIDATION_AU_POSTE'), findsOneWidget);
    expect(find.textContaining('Tarifs des actes (valeurs d’attente)'), findsWidgets);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.byType(ElevatedButton), findsNothing);
    expect(find.textContaining(RegExp(r'^Valider')), findsNothing);
  });

  testWidgets('sans élément à valider, la page le dit', (t) async {
    await ouvrir(t, tableau: recu(comptes: const []));
    await t.ensureVisible(find.byKey(const Key('onglet-validations')));
    await t.tap(find.byKey(const Key('onglet-validations')));
    await t.pumpAndSettle();
    expect(tester(t, 'validations-total'), 'Rien à valider pour votre profil.');
  });

  testWidgets('la DAF a le tableau de bord et les validations de son périmètre', (t) async {
    await ouvrir(t, fonction: 'da');
    expect(find.byKey(const Key('onglet-tableau-de-bord')), findsOneWidget);
    expect(find.byKey(const Key('onglet-validations')), findsOneWidget);
  });

  testWidgets('une décision de la clinique retire un écran à chaud : l\'onglet disparaît, les autres restent', (t) async {
    final m = await ouvrir(t, fonction: 'da');
    m.droits.appliquer(
        rbac: [...m.droits.graine.rbacLivre, decision('da', {'adm-validations': sansVoir()})], modulesActifs: const [], majLe: DateTime(2026, 11, 23, 15));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('onglet-validations')), findsNothing);
    expect(find.byKey(const Key('onglet-tableau-de-bord')), findsOneWidget);
  });

  testWidgets('sans aucun droit, la page le dit', (t) async {
    final m = await ouvrir(t, fonction: 'da');
    m.droits.appliquer(
        rbac: [
          ...m.droits.graine.rbacLivre,
          decision('da', {'adm-validations': sansVoir(), 'm12-tableau-decisionnel': sansVoir(), 'dash-direction': sansVoir()})
        ],
        modulesActifs: const [],
        majLe: DateTime(2026, 11, 23, 15));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('aucun-ecran')), findsOneWidget);
  });

  testWidgets('le tableau reçu pendant que l\'écran est ouvert s\'affiche sans relancer', (t) async {
    final m = await ouvrir(t, sans: true);
    expect(find.byKey(const Key('tableau-absent')), findsOneWidget);
    m.tableauDirection.value = recu();
    await t.pumpAndSettle();
    expect(find.byKey(const Key('tableau-absent')), findsNothing);
    expect(find.byKey(const Key('valeur-facture')), findsOneWidget);
  });

  test('un rôle de soin ou la réception ne reçoit aucun écran de la Direction (RG-13)', () {
    final d = SuiviDroits(graineDeTest());
    for (final role in ['medecin', 'sage_femme', 'infirmier', 'aide_soignant', 'reception']) {
      d.definirRole(role);
      for (final e in mobEcransDirection.keys) {
        expect(d.peutVoir(e), isFalse, reason: '$role/$e');
      }
    }
    d.definirRole(mobRoleDroits(reception: false, fonction: 'caissier'));
    expect(d.role, isNull);
  });
}

String tester(WidgetTester t, String cle) => (t.widget(find.byKey(Key(cle))) as Text).data!;
