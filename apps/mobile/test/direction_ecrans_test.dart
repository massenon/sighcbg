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
  final ValueNotifier<DateTime?> publicationSuspendue = ValueNotifier(null);
  @override
  final ValueNotifier<Map<String, DecisionMobile>> decisions = ValueNotifier(const {});

  /// Les dépôts que le téléphone a faits (le moteur réel les écrit en file ; la mère les contrôle).
  final List<Fiche> deposes = [];

  /// Même composition que le moteur réel : le droit est refait au geste, le motif est obligatoire, la publication suspendue refuse.
  @override
  Future<void> valider({required String famille, required String id, required String libelle, required String motif}) async {
    if (publicationSuspendue.value != null) throw mobRefusPublicationSuspendue;
    final v = decisionSigneeDeposerMobile(
        famille: famille, id: id, libelle: libelle, auteur: 'Dr Directeur', role: droits.role ?? '', maintenant: maintenant, motif: motif, peutADistance: droits.peutGeste(gesteValiderADistance), nouvelId: 'VDP-MOB-${deposes.length}');
    if (!v.ok) throw RefusMobile(v.refus!.code, v.refus!.motif, v.refus!.geste ?? '');
    deposes.add(v.fiche!);
    decisions.value = {...decisions.value, '$famille|$id': decisionMobileLire(v.fiche)};
  }

  @override
  ProfilMobile? get profil => ProfilMobile.direction;
  @override
  ServiceSoignant? get soignant => null;
  @override
  final ValueNotifier<EtatMobile> etat = ValueNotifier(const EtatMobile(horsLigne: true));
  @override
  Future<void> appairer({required String code, required String cleClinique, String agent = '', String relais = ''}) async {}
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

MobTableauDirection message(DateTime le, {Map<String, Object?> inst = const {}, List<CompteFamille>? comptes, Map<String, Object?>? ventilations}) => mobDecoderTableauDirection(mobConstruireTableauDirection(
    ventilations: ventilations,
    instantane: instantane(inst),
    comptes: comptes ??
        [
          compte('actes', 'Tarifs des actes (valeurs d’attente)', ['ACT1', 'ACT2']),
          compte('enquetes', 'Modèles d’enquête', ['ENQ1'])
        ],
    libellesElements: {'actes|ACT1': 'Consultation spécialisée', 'actes|ACT2': 'Pansement', 'enquetes|ENQ1': 'Satisfaction des patients'},
    maintenant: le));

TableauRecu recu({DateTime? le, Map<String, Object?> inst = const {}, TableauRecu? precedent, List<CompteFamille>? comptes, Map<String, Object?>? ventilations}) {
  // L'écran juge la fraîcheur à l'heure du téléphone : l'instantané par défaut a 12 minutes à l'instant du test.
  final t = message(le ?? DateTime.now().toUtc().subtract(const Duration(minutes: 12)), inst: inst, comptes: comptes, ventilations: ventilations);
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

  testWidgets('les validations SANS le geste réservé (la DAF) : liste en lecture seule, renvoi « à valider au poste » nommé, AUCUNE commande de validation', (t) async {
    await ouvrir(t, fonction: 'da');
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

  Map<String, Object?> ventilationsDemo() => {
        'seuil': 5,
        'recettes': {
          'j7': {
            'modes': [
              {'code': 'especes', 'nb': 8, 'montant': 12000},
              {'code': 'autres', 'nb': null, 'montant': null}
            ],
            'categories': [
              {'code': 'consultation', 'nb': 6, 'montant': 9000}
            ]
          },
          'j30': {
            'modes': [
              {'code': 'especes', 'nb': 20, 'montant': 50000}
            ],
            'categories': <Object?>[]
          }
        },
        'frequentation': {
          'j7': [
            {'code': 'cardiologie', 'nb': 7}
          ],
          'j30': [
            {'code': 'cardiologie', 'nb': 25},
            {'code': 'autres', 'nb': null}
          ]
        },
        'creances': [
          {'code': 't0_30', 'nb': 6, 'montant': 30000},
          {'code': 't31_60', 'nb': null, 'montant': null}
        ],
        'stocks_critiques': [
          {'code': 'medicament', 'sous_seuil': 6, 'proches_peremption': null, 'perimes': 5}
        ],
      };

  Future<void> aller(WidgetTester t, String onglet) async {
    await t.ensureVisible(find.byKey(Key('onglet-$onglet')));
    await t.tap(find.byKey(Key('onglet-$onglet')));
    await t.pumpAndSettle();
  }

  group('ventilations non nominatives (ADR-0007 amendé)', () {
    test('l\'exemple de test est conforme au schéma fermé', () => expect(ventValider(ventilationsDemo()), isEmpty));

    testWidgets('le tableau de bord montre les recettes et les créances ; une ligne masquée le dit, jamais un zéro ni un effectif < 5', (t) async {
      await ouvrir(t, tableau: recu(ventilations: ventilationsDemo()));
      expect(find.byKey(const Key('ventilation-recettes-modes')), findsOneWidget);
      expect(find.textContaining('masqué : effectif inférieur à 5'), findsWidgets);
      expect(find.byKey(const Key('note-petits-effectifs')), findsOneWidget);
      expect(find.textContaining('RG13_PETIT_EFFECTIF'), findsOneWidget);
      // 30 jours par défaut : espèces 20 ; la bascule à 7 jours montre 8, et la ligne regroupée masquée.
      expect(tester(t, 'mode-especes-valeur').replaceAll(' ', ' ').replaceAll(' ', ' '), '50 000 FCFA · 20');
      await t.tap(find.text('7 jours'));
      await t.pumpAndSettle();
      expect(tester(t, 'mode-especes-valeur').replaceAll(' ', ' ').replaceAll(' ', ' '), '12 000 FCFA · 8');
      expect(tester(t, 'mode-autres-valeur'), 'masqué : effectif inférieur à 5');
      expect(find.byKey(const Key('ventilation-creances')), findsOneWidget);
      expect(tester(t, 'tranche-t31_60-valeur'), 'masqué : effectif inférieur à 5');
    });

    testWidgets('Pilotage & analyse montre la fréquentation par service et les stocks critiques (comptes), les comptes masqués dits', (t) async {
      await ouvrir(t, tableau: recu(ventilations: ventilationsDemo()));
      await aller(t, 'pilotage');
      expect(find.byKey(const Key('ventilation-frequentation')), findsOneWidget);
      expect(tester(t, 'service-cardiologie-valeur'), '25');
      expect(tester(t, 'service-autres-valeur'), 'masqué : effectif inférieur à 5');
      expect(tester(t, 'stock-medicament-valeur'), contains('Sous leur seuil : 6'));
      expect(tester(t, 'stock-medicament-valeur'), contains('Proches de la péremption : masqué'));
      expect(find.byKey(const Key('note-petits-effectifs')), findsOneWidget);
    });

    testWidgets('sans ventilations jointes par la mère, rien n\'est inventé', (t) async {
      await ouvrir(t);
      expect(find.byKey(const Key('ventilation-recettes-modes')), findsNothing);
    });
  });

  group('valider depuis le téléphone par une décision signée', () {
    Future<void> ouvrirFamille(WidgetTester t, String id) async {
      await aller(t, 'validations');
      await t.tap(find.byKey(Key('famille-$id')));
      await t.pumpAndSettle();
    }

    testWidgets('la Direction (geste réservé) a la commande ; la DAF et les rôles élargis ne l\'ont pas : elle est ABSENTE', (t) async {
      await ouvrir(t);
      await ouvrirFamille(t, 'actes');
      expect(find.byKey(const Key('valider-actes-ACT1')), findsOneWidget);
      expect(find.byKey(const Key('au-poste-actes')), findsNothing);
      expect(tester(t, 'validations-total'), contains('décision signée'));
      for (final role in ['da', 'comptable', 'dm']) {
        await ouvrir(t, fonction: role);
        await aller(t, 'validations');
        await t.tap(find.byKey(const Key('famille-actes')));
        await t.pumpAndSettle();
        expect(find.byKey(const Key('valider-actes-ACT1')), findsNothing, reason: role);
        expect(find.byKey(const Key('au-poste-actes')), findsOneWidget, reason: role);
      }
    });

    testWidgets('sans motif : refus nommé MOTIF_REQUIS, rien n\'est déposé ; avec motif : « transmise à la mère, en attente », jamais « validé » avant l\'acquittement', (t) async {
      final m = await ouvrir(t);
      await ouvrirFamille(t, 'actes');
      await t.tap(find.byKey(const Key('valider-actes-ACT1')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('signer-envoyer')));
      await t.pumpAndSettle();
      expect(find.descendant(of: find.byKey(const Key('refus-signature')), matching: find.text('MOTIF_REQUIS')), findsOneWidget);
      expect(m.deposes, isEmpty);
      await t.enterText(find.byKey(const Key('motif-validation')), 'Tarif conforme à la grille de la Direction.');
      await t.tap(find.byKey(const Key('signer-envoyer')));
      await t.pumpAndSettle();
      expect(m.deposes, hasLength(1));
      final d = m.deposes.single;
      expect(d['genre'], valGenreReferentielSigne);
      expect([d['famille'], d['cible'], d['signeeRole'], d['signeePar']], ['actes', 'ACT1', 'direction', 'Dr Directeur']);
      expect('${d['signeeEmpreinte']}'.length, 64);
      expect(tester(t, 'decision-actes-ACT1'), contains('Transmise à la mère, en attente'));
      expect(find.textContaining('Validée'), findsNothing);
      expect(find.byKey(const Key('valider-actes-ACT1')), findsNothing, reason: 'pas de second geste tant que la mère n\'a pas répondu');
    });

    testWidgets('l\'acquittement de la mère s\'affiche (appliquée) ; son refus se nomme et rouvre la commande', (t) async {
      final m = await ouvrir(t);
      await ouvrirFamille(t, 'actes');
      m.decisions.value = {'actes|ACT1': decisionMobileLire({'etat': valDepotAppliquee})};
      await t.pumpAndSettle();
      expect(tester(t, 'decision-actes-ACT1'), contains('la mère a appliqué votre décision signée'));
      m.decisions.value = {'actes|ACT2': decisionMobileLire({'etat': valDepotRefusee, 'resultatCode': 'EMPREINTE_INVALIDE', 'resultatMotif': 'altérée', 'resultatGeste': 'La signer de nouveau.'})};
      await t.pumpAndSettle();
      expect(find.descendant(of: find.byKey(const Key('decision-actes-ACT2')), matching: find.text('EMPREINTE_INVALIDE')), findsOneWidget);
      expect(find.byKey(const Key('valider-actes-ACT2')), findsOneWidget);
    });

    testWidgets('la clinique retire le geste : la commande disparaît à chaud et « à valider au poste » revient ; refusé au geste aussi', (t) async {
      final m = await ouvrir(t);
      await ouvrirFamille(t, 'actes');
      expect(find.byKey(const Key('valider-actes-ACT1')), findsOneWidget);
      m.droits.appliquer(
          rbac: [
            ...m.droits.graine.rbacLivre,
            {'id': 'RBAC-direction', 'role': 'direction', 'statut': 'actif', 'droitsGestes': {gesteValiderADistance: false}, 'definiLe': '2026-11-23'}
          ],
          modulesActifs: const [],
          majLe: DateTime(2026, 11, 23, 22));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('valider-actes-ACT1')), findsNothing);
      expect(find.byKey(const Key('au-poste-actes')), findsOneWidget);
      await expectLater(m.valider(famille: 'actes', id: 'ACT1', libelle: 'x', motif: 'ok'), throwsA(isA<RefusMobile>().having((r) => r.code, 'code', 'VALIDATION_A_DISTANCE_RESERVEE')));
      expect(m.deposes, isEmpty);
    });

    testWidgets('publication suspendue : les trois écrans le disent, plus aucun indicateur ni commande de validation, refus nommé au geste', (t) async {
      final m = await ouvrir(t, tableau: recu(ventilations: ventilationsDemo()));
      m.publicationSuspendue.value = DateTime.utc(2026, 11, 23, 20, 15);
      await t.pumpAndSettle();
      for (final onglet in ['tableau-de-bord', 'pilotage', 'validations']) {
        await aller(t, onglet);
        expect(find.byKey(const Key('publication-suspendue')), findsOneWidget, reason: onglet);
        expect(find.text(mobRefusPublicationSuspendue.code), findsOneWidget, reason: onglet);
        expect(find.textContaining('Publication suspendue'), findsWidgets, reason: onglet);
        expect(find.byKey(const Key('valeur-facture')), findsNothing, reason: onglet);
        expect(find.byKey(const Key('ventilation-recettes-modes')), findsNothing, reason: onglet);
        expect(find.byType(FilledButton), findsNothing, reason: onglet);
      }
      await expectLater(m.valider(famille: 'actes', id: 'ACT1', libelle: 'x', motif: 'ok'), throwsA(isA<RefusMobile>().having((r) => r.code, 'code', 'PUBLICATION_SUSPENDUE')));
      // La reprise rend les données.
      m.publicationSuspendue.value = null;
      await t.pumpAndSettle();
      await aller(t, 'tableau-de-bord');
      expect(find.byKey(const Key('valeur-facture')), findsOneWidget);
    });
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
