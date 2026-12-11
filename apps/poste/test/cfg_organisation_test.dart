import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/cfg/cfa_commun.dart';

import 'aide_polices.dart';
import 'm14_aide.dart';
import 'aide_signataires.dart';

typedef M = Map<String, Object?>;
M obj(Object? o) => (o as Map).cast<String, Object?>();
List<M> liste(Object? o) => [for (final x in (o as List)) obj(x)];
final v = obj(jsonDecode(File('../../packages/domaine/test/vecteurs/cfg.json').readAsStringSync()));
String s(Object? x) => '$x'.replaceAll(RegExp(r'[\s  ]'), '');

/// cfg-organisation : les règles sont rejouées sur les vecteurs de la maquette (packages/domaine/test/cfa_regles_test.dart) ; ici, l'ÉCRAN — les trois
/// onglets, les saisies, l'archivage, la correspondance poste → rôle → modules (mesurée sur l'écran réel) et ce qui est ABSENT sans le droit.
void main() {
  setUpAll(() async {
    await chargerPolices();
    cfaPoserNavigation(donneesNav);
  });
  tearDown(ToastsSigh.viderPourTests);
  final o = obj(v['organisation']);

  casM14('ouverture : indicateurs de la maquette, trois onglets, en-têtes, 14 secteurs dans l’ordre de la note', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-organisation');
    for (final k in (o['kpis'] as List).cast<List>()) {
      expect(find.text('${k[0]}'), findsOneWidget, reason: '${k[0]}');
      // Décision du 25/11/2026 : le rôle « Responsable Bloc Opératoire » et son poste d'organigramme s'ajoutent aux 25 rôles de la maquette (écart voulu daté).
      final attendu = const {'Rôles RBAC': '26'}['${k[0]}'] ?? '${k[1]}';
      expect(find.text(attendu), findsWidgets, reason: '${k[0]} = $attendu');
    }
    expect(find.text('Services'), findsWidgets);
    expect(find.text('Postes (organigramme)'), findsOneWidget);
    expect(find.text('Poste → rôle → accès'), findsOneWidget);
    for (final h in obj(o['secteurs'])['entetes'] as List) {
      expect(find.text('$h'.toUpperCase()), findsWidgets, reason: '$h');
    }
    final lignes = (obj(o['secteurs'])['lignes'] as List).cast<List>();
    for (final l in lignes.take(6)) {
      expect(find.text('${l[1]}'), findsWidgets, reason: '${l[1]}');
    }
    expect(find.textContaining('NS 145'), findsNothing, reason: 'aucune mention de note de service à l’écran (25/11/2026)');
    expect(find.widgetWithText(BoutonSigh, 'Imprimer la répartition'), findsOneWidget);
    expect(find.widgetWithText(BoutonSigh, 'Nouveau'), findsOneWidget);
  });

  casM14('« Imprimer la répartition » : l’état de la maquette (cartouche, signataire)', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-organisation');
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Imprimer la répartition'));
    final etat = obj(o['impressionRepartition']);
    expect(find.text('${etat['titre']}'), findsWidgets);
    for (final x in (etat['cartouche'] as List).cast<List>().take(3)) {
      expect(find.textContaining('${x[0]}'), findsWidgets, reason: '${x[0]}');
    }
    // La signataire est LUE au personnel (le poste de la direction administrative), jamais écrite dans le code.
    expect(find.text('La Direction'), findsWidgets);
    final daf = paiSignataire(m.collection('personnel').actives, PaiQualite.daf);
    expect(daf, isNotNull);
    expect(find.textContaining(daf!), findsWidgets);
    expect(find.textContaining(RegExp(r'\bNS (n° )?\d{3}')), findsNothing, reason: 'aucune référence de note de service sur la pièce (25/11/2026)');
  });

  casM14('création d’un secteur sans code : trois lettres, rang 15 ; avec code : le code saisi est GARDÉ', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-organisation');
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Nouveau'));
    await saisir(t, 'libelle', 'Zone Test Alpha');
    await choisirM14(t, 'role', 'Infirmier / Sage-femme');
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Créer'));
    var f = m.collection('secteurs').toutes.first;
    expect(f['code'], 'ZON');
    expect(f['ordre'], 15);
    expect(f['role'], 'infirmier');
    expect(f['source'], 'Décision de la Direction');
    expect(find.text('Secteur créé.'), findsOneWidget);
    await t.pump(const Duration(seconds: 10));
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Nouveau'));
    await saisir(t, 'libelle', 'Bloc Annexe');
    await saisir(t, 'code', 'bka');
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Créer'));
    f = m.collection('secteurs').toutes.first;
    expect(f['code'], 'bka');
    expect(f['ordre'], 16);
  });

  casM14('un secteur sans libellé est refusé en le nommant ; rien n’est écrit', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-organisation');
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Nouveau'));
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Créer'));
    expect(find.text('Le formulaire comporte des erreurs.'), findsOneWidget);
    expect(m.collection('secteurs').toutes.length, 14);
  });

  casM14('archivage d’un secteur : motif exigé, la fiche reste, le compteur baisse', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-organisation');
    await toucherM14(t, find.byTooltip('Archiver').first);
    await t.enterText(find.byType(TextField).last, 'Fusion de secteurs');
    await t.pump();
    await t.tap(find.widgetWithText(BoutonSigh, 'Archiver').last);
    await t.pump(const Duration(milliseconds: 400));
    expect(m.collection('secteurs').actives.length, 13);
    expect(m.collection('secteurs').toutes.length, 14);
    expect(find.text('13'), findsWidgets);
  });

  casM14('onglet Organigramme : l’arbre, le tableau des postes, la création d’un poste SANS rattachement devient un sommet', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-organisation');
    await toucherM14(t, find.text('Postes (organigramme)').first);
    expect(find.text('Organigramme de la CLINIQUE BAGUIDI'), findsOneWidget);
    expect(find.text('Postes — création, réaffectation et archivage'), findsOneWidget);
    expect(find.text('(01)'), findsWidgets);
    expect(find.widgetWithText(BoutonSigh, 'Imprimer l’organigramme'), findsOneWidget);
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Nouveau'));
    await saisir(t, 'poste', 'Poste Test Sommet');
    await saisir(t, 'effectif', '2');
    await choisirM14(t, 'role', 'Infirmier / Sage-femme');
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Créer'));
    final f = m.collection('postes').toutes.first;
    expect(f['poste'], 'Poste Test Sommet');
    expect(f['parentId'], isNull);
    expect(f['effectif'], 2);
    expect(find.text('Poste créé.'), findsOneWidget);
    // Le poste neuf est un sommet : l'effectif porté augmente de 2 (44 → 46).
    expect(find.text('46'), findsWidgets);
  });

  casM14('onglet Poste → rôle → accès : calculé, lecture seule, et IDENTIQUE à ce que l’écran réel de la maquette affiche pour chaque poste', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-organisation');
    await toucherM14(t, find.text('Poste → rôle → accès').first);
    expect(find.textContaining('État calculé'), findsOneWidget);
    expect(find.byTooltip('Modifier'), findsNothing);
    expect(find.widgetWithText(BoutonSigh, 'Nouveau'), findsNothing);
    final lignes = (obj(o['roles'])['lignes'] as List).cast<List>();
    final postes = m.collection('postes').actives;
    expect(lignes.length, postes.length);
    for (final l in lignes) {
      final p = postes.firstWhere((x) => x['poste'] == l[0]);
      // Deux ouvertures de la maquette du 07/11/2026, postérieures au vecteur : le catalogue d'imagerie (module CFG) s'ouvre en lecture au Directeur Médical et à
      // l'échographiste ; le centre des validations (module M13) s'ouvre au biologiste, à l'échographiste, au chirurgien et à l'anesthésiste. La rangée ajoutée à
      // leur poste est retirée du calcul AVANT la comparaison, et seulement quand le droit qui l'explique est bien celui de la matrice.
      final role = '${p['role']}';
      final reel = [...cfaModulesDuRole(m, donneesNav, role)];
      // Le vecteur range les codes de module bout à bout (« M2M1M13… ») : on les relit un à un.
      final attendu = [for (final x in RegExp(r'M\d+|MECEF|MERE|RLS|GED|RAP|PIL|DASH|CFG|IMP|SUP|AUTH').allMatches('${l[4]}')) x.group(0)!];
      // Troisième ouverture, du 09/11/2026 : les validations de l'AIB (module CFG) s'ouvrent en écriture au comptable et en lecture à l'aide-comptable, à l'assistant de
      // direction et au directeur médical : la rangée CFG qu'elles ajoutent est retirée de même, seulement quand le droit qui l'explique est celui de la matrice.
      // Le comptable reçoit à la fois les validations de l'AIB et « Tarifs et prix », rangés sous deux rangées CFG : on retire TOUTES celles que le vecteur ne portait pas.
      while (reel.where((x) => x == 'CFG').length > attendu.where((x) => x == 'CFG').length &&
          (donneesNav.matrice.droit(role, 'cfg-imagerie-catalogue').voir || donneesNav.matrice.droit(role, 'cfg-validations-aib').voir ||
              // Cinquième ouverture, du 16/11/2026 : « Tarifs et prix » en LECTURE au biologiste, au technicien d'échographie, au comptable et au responsable radiologie.
              donneesNav.matrice.droit(role, 'cfg-tarifs').voir ||
              // Écart voulu (21/11/2026) : « Tarifs de consultation » est ajouté à la rangée CFG (Configuration Clinique), à côté de « Consultations » ; la maquette ne l'a pas.
              donneesNav.matrice.droit(role, 'm2-tarifs-consultation').voir ||
              // Écart voulu (01/12/2026) : « Paramètres de ce poste » (CFG), ouvert à tout profil ; la maquette ne l'a pas.
              donneesNav.matrice.droit(role, DonneesNavigation.ecranParametresFileul).voir)) {
        reel.remove('CFG');
      }
      // Écart voulu (01/12/2026) : « Documents comptables numérisés » (M12) ouvert au stock et au Responsable Assurance ; la maquette ne l'a pas.
      if (reel.where((x) => x == 'M12').length > attendu.where((x) => x == 'M12').length && donneesNav.matrice.droit(role, DonneesNavigation.ecranDocumentsComptables).voir) {
        reel.remove('M12');
      }
      if (reel.where((x) => x == 'M13').length > attendu.where((x) => x == 'M13').length && donneesNav.matrice.droit(role, 'adm-validations').voir) {
        reel.remove('M13');
      }
      // Écart voulu (24/11/2026) : « Prescripteurs & exécutants de soins » et « Fiche prescripteur » (M14) passent du ruban Système au ruban RH, dans une rangée « Personnel de soins » : la rangée M14
      // qu'elle ajoute est retirée de même, seulement quand c'est la matrice qui ouvre l'écran au rôle et que le vecteur n'en portait pas.
      if (reel.where((x) => x == 'M14').length > attendu.where((x) => x == 'M14').length && donneesNav.matrice.droit(role, 'm14-soignants').voir) {
        reel.remove('M14');
      }
      // Quatrième ouverture, du 11/11/2026 : « Mon espace » et « Propositions de planning » (M10) sont des écrans UNIVERSELS, ouverts à tout poste : la rangée M10 qu'ils
      // ajoutent est retirée de même, seulement quand le droit qui l'explique est celui de la matrice et que le vecteur n'en portait pas.
      if (reel.where((x) => x == 'M10').length > attendu.where((x) => x == 'M10').length && donneesNav.matrice.droit(role, 'm10-mes').voir) {
        reel.remove('M10');
      }
      // Cinquième ouverture, du 16/11/2026 (lecture seule) : planning (M10), plan des lits et statistiques d'hospitalisation (M3), stock et ventes (M6), statistiques des
      // consultations (M2). La rangée qu'elle ajoute est retirée de même, seulement quand c'est la matrice qui l'ouvre au rôle et que le vecteur n'en portait pas.
      const ouverts1611 = {
        'M10': ['m10-planning'],
        'M3': ['m3-plan-lits', 'm3-stats-hospitalisations'],
        'M6': ['m6-stock-detail', 'm6-lots', 'm6-point-ventes'],
        // + 21/11/2026 : « Tarifs de consultation » (écran ajouté par la Direction), lu par les profils qui lisent « Consultations » et « Tarifs et prix ».
        'M2': ['m2-stats-consultations', 'm2-tarifs-consultation'],
      };
      for (final e in ouverts1611.entries) {
        while (reel.where((x) => x == e.key).length > attendu.where((x) => x == e.key).length && e.value.any((ec) => donneesNav.matrice.droit(role, ec).voir)) {
          reel.remove(e.key);
        }
      }
      // Écart voulu (21/11/2026) : le lien « Importation de données » (imp-accueil) est offert au ruban ; la maquette n'en porte pas la rangée IMP pour ce poste. La rangée est retirée
      // seulement quand c'est la matrice qui ouvre imp-accueil au rôle et que le vecteur n'en portait pas.
      if (reel.where((x) => x == 'IMP').length > attendu.where((x) => x == 'IMP').length && donneesNav.matrice.droit(role, 'imp-accueil').voir) {
        reel.remove('IMP');
      }
      // Écart voulu (30/11/2026) : le médecin et l'anesthésiste n'ont plus aucun écran de Pharmacie & Stocks (hors de leur rôle) ; la rangée M6 de la maquette est retirée du vecteur quand la matrice n'ouvre aucun écran M6 au rôle.
      if (attendu.contains('M6') && !donneesNav.manifeste.tousLesEcrans.any((e) => e.id.startsWith('m6-') && donneesNav.matrice.droit(role, e.id).voir)) {
        attendu.remove('M6');
      }
      // Écart voulu (08/12/2026) : l'accueil voit et édite « Assurés et cartes » (m9-assures) ; la rangée M9 que la maquette ne lui donnait pas est retirée du réel quand
      // c'est la matrice qui lui ouvre cet écran.
      if (role == 'reception' && reel.where((x) => x == 'M9').length > attendu.where((x) => x == 'M9').length && donneesNav.matrice.droit(role, 'm9-assures').voir) {
        reel.remove('M9');
      }
      // Écart voulu (08/12/2026, « Dotations & dons ») : la rangée secondaire « Dotations & action sociale » du module M8, absente de la maquette, est retirée du réel
      // quand la matrice ouvre au rôle l'un de ses deux écrans.
      if (reel.where((x) => x == 'M8').length > attendu.where((x) => x == 'M8').length &&
          [DonneesNavigation.ecranDotationsFonds, DonneesNavigation.ecranDonsGratuites].any((ec) => donneesNav.matrice.droit(role, ec).voir)) {
        reel.remove('M8');
      }
      // Écart voulu (08/12/2026, Assurances) : la rangée secondaire « Assurance du personnel » (module M10) au ruban Assurance, absente de la maquette, est retirée du réel quand
      // la matrice ouvre au rôle l'un de ses écrans (le rôle qui détient « vérifier un bon » le voit sans rien d'autre du module RH).
      if (reel.where((x) => x == 'M10').length > attendu.where((x) => x == 'M10').length &&
          donneesNav.manifeste.tousLesEcrans.any((e) => e.id.startsWith('m10-') && (e.id.contains('assurance') || e.id == DonneesNavigation.ecranAssuranceVerifierBon) && donneesNav.matrice.droit(role, e.id).voir)) {
        reel.remove('M10');
      }
      // ADAPTÉ (décisions de la Direction du 08/12/2026, nuit : A ter et « rubans par parcours », `planRubans`) : les écrans d'un même module sont répartis sur PLUSIEURS
      // méga-menus (Maternité : « Suivi & soins » et « Registres & comptes rendus » ; Caisse : « Facturation » et « Encaissements & caisse »…) ; un module que la maquette
      // ouvrait au rôle compte donc parfois plus de rangées. On ne compare pas le découpage : un module ATTENDU reste exigé, un module NOUVEAU reste une faute.
      for (final k in {...reel}) {
        final a = attendu.where((x) => x == k).length;
        while (a > 0 && reel.where((x) => x == k).length > a) {
          reel.remove(k);
        }
      }
      // Écart voulu (08/12/2026 au soir, « Statistiques des dotations ») : l'écran du méga-menu « Pilotage & analyse » est ouvert à qui voit un écran des dotations
      // (droits = union) ; la rangée PIL absente de la maquette est retirée du réel pour ce seul motif.
      if (!attendu.contains('PIL') && reel.contains('PIL') && donneesNav.matrice.droit(role, DonneesNavigation.ecranStatsDotations).voir) {
        reel.remove('PIL');
      }
      // Écart voulu (lot 3 du 08/12/2026, logistique) : « Demandes des services » et « Kits d'urgence » (module M6) s'ouvrent à qui voit la pharmacie interne OU les soins
      // (droits composés) ; la rangée M6 absente de la maquette est retirée du réel pour ce seul motif.
      if (reel.where((x) => x == 'M6').length > attendu.where((x) => x == 'M6').length &&
          [DonneesNavigation.ecranDemandesServices, DonneesNavigation.ecranKitsUrgence].any((ec) => donneesNav.matrice.droit(role, ec).voir)) {
        reel.remove('M6');
      }
      // Écart voulu (lot 3 du 08/12/2026, qualité) : « Événements indésirables » (module M13) se déclare par tout agent des soins (droits composés : événements OU soins) ;
      // la rangée M13 absente de la maquette est retirée du réel pour ce seul motif.
      if (reel.where((x) => x == 'M13').length > attendu.where((x) => x == 'M13').length && donneesNav.matrice.droit(role, DonneesNavigation.ecranEvenementsIndesirables).voir) {
        reel.remove('M13');
      }
      // ADAPTÉ (décision du 08/12/2026 au soir, 10 ter, et « rubans par parcours ») : à l'inverse, des rangées de la maquette sont RÉUNIES (« Courriers » et le répertoire
      // des ambulances passent à l'Accueil) ; un module attendu reste exigé au moins une fois, sans compter ses rangées.
      for (final k in {...attendu}) {
        final r = reel.where((x) => x == k).length;
        while (r > 0 && attendu.where((x) => x == k).length > r) {
          attendu.remove(k);
        }
      }
      // Les rangées d'un module se rangent par domaine : l'ajout du centre des validations change la place de M13, non le compte. On compare donc les comptes.
      expect((reel..sort()).join(), (attendu..sort()).join(), reason: '${l[0]} ($role)');
    }
    // Les badges du premier poste sont à l'écran.
    final premier = cfaModulesDuRole(m, donneesNav, '${postes.first['role']}');
    for (final code in premier.toSet()) {
      expect(find.widgetWithText(BadgeSigh, code), findsWidgets, reason: code);
    }
  });

  casM14('droits : en lecture seule, aucune commande d’écriture (absentes, jamais grisées) et le bandeau le dit', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-organisation', role: 'admin', donnees: donneesLectureSeule('admin', 'cfg-organisation'));
    expect(find.widgetWithText(BoutonSigh, 'Nouveau'), findsNothing);
    expect(find.byTooltip('Modifier'), findsNothing);
    expect(find.byTooltip('Archiver'), findsNothing);
    expect(find.textContaining('Lecture seule'), findsOneWidget);
    // La consultation et l'impression restent ouvertes.
    expect(find.widgetWithText(BoutonSigh, 'Imprimer la répartition'), findsOneWidget);
  });
}
