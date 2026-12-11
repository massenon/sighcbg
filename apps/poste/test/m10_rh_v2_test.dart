import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/m10/rhe_complements.dart';

import 'aide_polices.dart';
import 'm10_aide.dart';
import 'm10_rhc_aide.dart' show posteRhc, fermerToasts;

/// RESSOURCES HUMAINES, écrans hybrides et compléments (Direction, 06/12/2026) : les quatre écrans hybrides gardent l'existant et portent leur ajout ; clôture du départ en cascade,
/// vie d'un contrat, compteurs de congés, QR signé du badge, référentiel des types de vacation. Règles chiffrées : `packages/domaine/test/rh_v2_regles_test.dart`.

bool affiche(WidgetTester t, String x) => texteAffiche(t).contains(sansEspaces(x).toLowerCase());

Future<void> toucher(WidgetTester t, String cle) => cliquer(t, find.byKey(Key(cle)).first);

Future<void> onglet(WidgetTester t, String libelle) async {
  await cliquer(t, find.text(libelle).first);
  await t.pump(const Duration(milliseconds: 200));
}

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);
  tearDown(TypesVacation.debrancher);

  group('sanctions (hybride) : retenues gardées, saisie disciplinaire ajoutée', () {
    testWidgets('l’administrateur détient d’origine la consultation de la carrière (11/12/2026) : les deux onglets', (t) async {
      final m = poste({'evaluations': jeu('evaluations'), 'baremeNS131': jeu('baremeNS131')});
      await ouvrir(t, m, 'm10-sanctions');
      expect(find.byKey(const Key('rhe:onglets-sanctions')), findsOneWidget);
      expect(find.text('Sanctions disciplinaires'), findsWidgets);
      await fermerToasts(t);
    });

    testWidgets('sans le geste de consultation de la carrière (retiré par la fiche de rôle), l’onglet disciplinaire est ABSENT ; les retenues restent', (t) async {
      final m = poste({
        'evaluations': jeu('evaluations'),
        'baremeNS131': jeu('baremeNS131'),
        'rbac': [
          {'id': 'test-rbac-admin', 'role': 'admin', 'statut': 'actif', 'droitsGestes': {gesteRhConsulterCarriere: false}},
        ],
      });
      await ouvrir(t, m, 'm10-sanctions');
      expect(find.byKey(const Key('rhe:onglets-sanctions')), findsNothing);
      expect(find.text('Registre des sanctions'), findsWidgets);
      await fermerToasts(t);
    });

    testWidgets('avec le geste : mise à pied sans durée refusée EN LE NOMMANT, puis enregistrée ; courrier signé « La Direction »', (t) async {
      final m = poste({'evaluations': jeu('evaluations'), 'baremeNS131': jeu('baremeNS131')});
      await ouvrir(t, m, 'm10-sanctions', role: 'rh');
      expect(find.byKey(const Key('rhe:onglets-sanctions')), findsOneWidget);
      expect(find.text('Registre des sanctions'), findsWidgets, reason: 'l’existant reste le premier onglet');
      await onglet(t, 'Sanctions disciplinaires');
      await toucher(t, 'rhe:discipline-nouvelle');
      poser(t, {'employeId': 'EMP02', 'type': 'mise_a_pied', 'dateFaits': '2026-10-20', 'motif': 'Abandon de poste'});
      await toucher(t, 'rhe:discipline-ok');
      expect(m.collection(rh2ColSanctions).actives, isEmpty);
      expect(affiche(t, 'SANCTION_DUREE_REQUISE'), isTrue, reason: 'le refus porte son code');
      poser(t, {'dureeJours': '3', 'dateDebut': '2026-11-02'});
      await toucher(t, 'rhe:discipline-ok');
      final s = m.collection(rh2ColSanctions).actives.single;
      expect([s['reference'], s['type'], s['dureeJours'], s['employeId'], s['dateFaits']], ['SDI-0001', 'mise_a_pied', 3, 'EMP02', '2026-10-20']);
      expect('${s['prononceePar']}'.isNotEmpty, isTrue, reason: 'aucune action anonyme');
      await fermerToasts(t);
      await cliquer(t, find.byTooltip('Courrier de notification').first);
      expect(find.text('Notification de sanction disciplinaire'.toUpperCase()), findsOneWidget);
      expect(affiche(t, 'La Direction'), isTrue);
      expect(affiche(t, 'DAF'), isFalse);
    });
  });

  group('événements (hybride) : cotisations gardées, carrière et ayants droit ajoutés', () {
    testWidgets('un événement de carrière n’engendre aucune participation et alerte les RH ; mariages et naissances proposent l’ayant droit M10', (t) async {
      final m = posteRhc();
      final avant = m.collection('participations').toutes.length;
      await ouvrir(t, m, 'm10-evenements');
      final familiaux = jeu('evenements').where((e) => e['statut'] != 'archive' && rh2LienAyantDroitDe(e['nature']) != null).length;
      expect(find.byTooltip('Ajouter comme ayant droit M10'), findsNWidgets(familiaux));
      expect(find.byKey(const Key('rhe:alertes-rh')), findsNothing);
      await toucher(t, 'rhe:carriere-nouveau');
      poser(t, {'nature': 'fin_contrat', 'date': '2026-11-15', 'beneficiaireId': 'EMP02'});
      await toucher(t, 'rhe:carriere-ok');
      final e = m.collection(rh2ColCarriere).actives.single;
      expect([e['reference'], e['nature'], e['beneficiaireId']], ['ECA-0001', 'fin_contrat', 'EMP02']);
      expect(m.collection('participations').toutes.length, avant);
      expect(find.byKey(const Key('rhe:alertes-rh')), findsOneWidget);
      await fermerToasts(t);
    });

    test('plus de montant de cotisation ni de durée de badge écrits en dur dans les écrans RH, plus de « DAF » ni de nom propre d’exemple', () {
      String src(String f) => File('lib/modules/m10/$f').readAsStringSync();
      expect(src('rhc_evenements.dart').contains('1 000 FCFA'), isFalse);
      expect(src('rhc_evenements.dart').contains('Par exemple « Mariage de'), isFalse);
      expect(src('rhc_badges.dart').contains('24 mois'), isFalse);
      expect(src('rha_personnel.dart').contains('Le taux d’AIB est saisi lors de chaque règlement (aucun taux automatique).'), isTrue);
      expect(src('rhb_propositions.dart').contains('la DAF'), isFalse);
      expect(src('rha_fiches_poste.dart').contains('remises par la clinique'), isFalse);
    });
  });

  group('frais de participation (hybride) : onglet Formations & congrès', () {
    testWidgets('demande enregistrée ; son auteur ne l’approuve pas lui-même (refus nommé)', (t) async {
      final m = posteRhc();
      await ouvrir(t, m, 'm10-participations');
      expect(find.byKey(const Key('rhe:onglets-participations')), findsOneWidget);
      await onglet(t, 'Formations & congrès');
      await toucher(t, 'rhe:formation-nouvelle');
      poser(t, {'employeId': 'EMP03', 'type': 'congres', 'intitule': 'Congrès de spécialité', 'dateDebut': '2026-11-10', 'montantDemande': '150000'});
      await toucher(t, 'rhe:formation-ok');
      final f = m.collection(rh2ColFormations).actives.single;
      expect([f['reference'], f['etat'], f['montantDemande']], ['FCG-0001', 'demande', 150000]);
      await fermerToasts(t);
      await cliquer(t, find.byTooltip('Approuver la demande').first);
      await cliquer(t, find.widgetWithText(BoutonSigh, 'Approuver').last);
      expect(m.collection(rh2ColFormations).actives.single['etat'], 'demande');
      expect(affiche(t, 'FORMATION_AUTO_APPROBATION'), isTrue);
      await fermerToasts(t);
    });
  });

  group('sécurité & entretien (hybride) : onglet Opérations d’hygiène', () {
    testWidgets('opération avec sa liste de contrôle saisie ; un point coché est horodaté et signé', (t) async {
      final m = posteRhc();
      await ouvrir(t, m, 'm10-securite-entretien');
      expect(find.byKey(const Key('rhe:onglets-securite')), findsOneWidget);
      await onglet(t, 'Opérations d’hygiène');
      await toucher(t, 'rhe:hygiene-nouvelle');
      poser(t, {'type': 'bionettoyage_chambre', 'date': '2026-10-30', 'lieu': 'Chambre 4'});
      await toucher(t, 'rhe:hygiene-ok');
      expect(m.collection(rh2ColHygiene).actives, isEmpty, reason: 'aucune liste de contrôle inventée');
      expect(affiche(t, 'HYGIENE_POINTS_REQUIS'), isTrue);
      poser(t, {'points': 'Sols\nSurfaces hautes'});
      await toucher(t, 'rhe:hygiene-ok');
      final o = m.collection(rh2ColHygiene).actives.single;
      expect([o['reference'], o['etat'], o['points']], ['HYG-0001', 'planifiee', 'Sols\nSurfaces hautes']);
      await fermerToasts(t);
      await cliquer(t, find.byTooltip('Liste de contrôle').first);
      await toucher(t, 'rhe:cocher:Sols');
      final apres = m.collection(rh2ColHygiene).actives.single;
      final ex = (apres['executions'] as List).single as Map;
      expect([apres['etat'], ex['point'], '${ex['par']}'.isNotEmpty, '${ex['le']}'.startsWith('2026-10-30')], ['en_cours', 'Sols', true, true]);
    });
  });

  group('fiche employé : clôturer le départ', () {
    testWidgets('cascade : contrat résilié, compte suspendu, badge retiré, droits M10 clos ; dossiers conservés', (t) async {
      final m = poste({'contrats': jeu('contrats'), 'utilisateurs': jeu('utilisateurs'), 'badges': jeu('badges'), 'planning': const [], 'presences': const [], 'conges': const []});
      final nPersonnel = m.collection('personnel').toutes.length;
      await ouvrir(t, m, 'm10-employe-profil');
      expect(find.byKey(const Key('rhe:agent-precedent')), findsNothing, reason: 'premier de la liste');
      expect(find.byKey(const Key('rhe:agent-suivant')), findsOneWidget);
      await onglet(t, 'Dossier & départ');
      await toucher(t, 'rhe:cloturer-depart');
      poser(t, {'date': '2026-10-30', 'motif': 'Démission'});
      await toucher(t, 'rhe:depart-ok');
      final a = m.collection('personnel').toutes.singleWhere((e) => '${e['departClotureLe'] ?? ''}'.isNotEmpty);
      expect([a['dateSortie'], a['motifSortie'], a['statutEmploi'], '${a['departCloturePar']}'.isNotEmpty], ['2026-10-30', 'Démission', 'sorti', true]);
      expect(m.collection('personnel').toutes.length, nPersonnel, reason: 'RG-14 : rien n’est supprimé');
      final id = a['id'];
      for (final c in m.collection('contrats').actives.where((c) => c['employeId'] == id)) {
        final fin = '${c['dateFin'] ?? ''}';
        expect(c['statutContrat'], fin.isEmpty || fin.compareTo('2026-10-30') > 0 ? 'resilie' : 'en_vigueur', reason: '${c['reference']}');
      }
      expect(m.collection('utilisateurs').actives.where((u) => u['employeId'] == id).every((u) => u['actif'] == false), isTrue);
      expect(m.collection('badges').actives.where((b) => b['personnelId'] == id).every((b) => b['etat'] == 'retire'), isTrue);
      final droits = m.collection(colDroitsAssurancePersonnel).actives.singleWhere((d) => d['agentId'] == id);
      expect([droits['clotureLe'], droits['clotureMotif']], ['2026-10-30', 'Démission']);
      expect(find.byKey(const Key('rhe:cloturer-depart')), findsNothing, reason: 'commande absente une fois le départ clôturé');
      await fermerToasts(t);
    });
  });

  group('contrats : statuts, résiliation', () {
    testWidgets('statut calculé affiché ; résilier écrit le motif et l’auteur', (t) async {
      final m = poste({'contrats': jeu('contrats')});
      await ouvrir(t, m, 'm10-contrats');
      expect(affiche(t, 'Expiré') || affiche(t, 'En cours'), isTrue);
      await cliquer(t, find.byTooltip('Résilier le contrat').first);
      poser(t, {'date': '2026-10-30', 'motif': 'Rupture d’un commun accord'});
      await toucher(t, 'rhe:resilier-ok');
      final r = m.collection('contrats').actives.where((c) => c['statutContrat'] == 'resilie').single;
      expect([r['resilieLe'], r['resiliationMotif'], '${r['resiliePar']}'.isNotEmpty], ['2026-10-30', 'Rupture d’un commun accord', true]);
      await fermerToasts(t);
    });
  });

  group('congés : compteurs', () {
    testWidgets('sans règle d’acquisition : « à renseigner », jamais un nombre de jours inventé', (t) async {
      final m = poste({'conges': jeu('conges')});
      await ouvrir(t, m, 'm10-conges');
      expect(find.byKey(const Key('rhe:compteurs-conges')), findsOneWidget);
      expect(m.collection(rh2ColDroitsConges).toutes, isEmpty, reason: 'graine vide');
      final agent = (m.collection('personnel').actives.toList()..sort((a, b) => '${a['nomComplet']}'.compareTo('${b['nomComplet']}'))).first;
      final k = rh2CompteursConges(employeId: agent['id'], conges: m.collection('conges').actives, droits: const [], annee: 2026);
      expect(k.every((x) => x.acquis == null && x.restants == null), isTrue);
      await fermerToasts(t);
    });
  });

  group('badge : QR signé', () {
    test('la clé se crée à la première signature, ne se recrée pas, et signe la charge', () {
      final m = poste({'badges': jeu('badges')});
      expect(rheCleBadges(m, creer: false), isNull);
      final b = m.collection('badges').actives.first;
      final qr = rheQrBadgeSigne(m, b);
      final cle = rheCleBadges(m, creer: false)!;
      expect(cle.length, 64);
      expect(rheCleBadges(m), cle);
      expect(qr, rh2SignerQr(cle, rhcBadgeQR(b)));
      expect(rheVerifierQrBadge(m, qr).verdict, 'valide');
      expect(rheVerifierQrBadge(m, qr).charge, rhcBadgeQR(b));
      expect(rheVerifierQrBadge(m, '${qr}0').verdict, 'invalide');
      expect(rheVerifierQrBadge(m, rhcBadgeQR(b)).verdict, 'absente');
      expect(m.collection('audit').toutes.any((a) => '$a'.contains(cle)), isFalse, reason: 'la clé ne se journalise jamais');
      final autre = poste({'badges': jeu('badges')});
      expect(rheVerifierQrBadge(autre, qr).refus!.code, 'BADGE_CLE_ABSENTE');
    });

    testWidgets('vérifier : bandeau vert pour un jeton valide, rouge pour un jeton faux, « sans jeton » pour un numéro saisi', (t) async {
      final m = poste({'badges': jeu('badges')});
      final b = m.collection('badges').actives.firstWhere((x) => x['etat'] == 'remis');
      final qr = rheQrBadgeSigne(m, b);
      await ouvrir(t, m, 'm10-badges-verification');
      Future<void> verifier(String texte) async {
        await t.enterText(find.byKey(const Key('rhc:saisie')), texte);
        await t.tap(find.widgetWithText(BoutonSigh, 'Vérifier'));
        await t.pump(const Duration(milliseconds: 400));
      }

      await verifier(qr);
      expect(find.byKey(const Key('rhe:signature-valide')), findsOneWidget);
      expect(find.byKey(const Key('rhc:verdict')), findsOneWidget, reason: 'le verdict du badge reste affiché');
      await verifier(qr.replaceFirst('SIG:', 'SIG:0'));
      expect(find.byKey(const Key('rhe:signature-invalide')), findsOneWidget);
      await verifier('${b['numero']}');
      expect(find.byKey(const Key('rhe:signature-absente')), findsOneWidget);
      expect(find.byKey(const Key('rhe:historique-controles')), findsOneWidget);
      expect(m.collection('audit').toutes.where((a) => a['action'] == 'Vérification de badge').length, 3);
      await fermerToasts(t);
    });
  });

  group('types de vacation : référentiel', () {
    test('le magasin branche la collection : un type ajouté entre dans la liste, un horaire saisi donne sa durée', () {
      final m = poste({});
      expect(rhbTypesPlanning.length, rhbTypesPlanningSemence.length);
      m.collection(TypesVacation.collection).inserer({'statut': 'actif', 'code': 'nuit', 'libelle': 'Nuit', 'sigle': 'N', 'debut': '19:00', 'fin': '07:00', 'ton': 'navy'}, prefixe: 'TVA');
      expect(rhbTypePlanning('nuit')!.duree, 12);
      expect(rhbTypePlanning('nuit')!.horairesARenseigner, isFalse);
      expect(rhbTypePlanning('matin')!.horairesARenseigner, isTrue);
      expect(rhbTypesPlanning.length, rhbTypesPlanningSemence.length);
    });
  });
}
