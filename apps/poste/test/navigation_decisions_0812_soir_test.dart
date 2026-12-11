import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/main.dart';

/// DÉCISIONS DE NAVIGATION DE LA DIRECTION DU 08/12/2026 AU SOIR : ruban « Dotations » supprimé (sa rangée au ruban Assurance), « Catalogue de l'imagerie » à l'Accueil seul,
/// courriers et répertoire des ambulances à l'Accueil seul, trois fusions en écrans à onglets, « Spécialités » et « Médecine du travail » au ruban Soins. Rien n'est écrit dans
/// `manifeste.json` ni dans `rbac.json` : tout passe par l'adaptation (`DonneesNavigation`).
void main() {
  final nav = DonneesNavigation.depuisDossier();
  final m = nav.manifeste;
  final brut = (jsonDecode(File('assets/donnees/rbac.json').readAsStringSync()) as Map).cast<String, Object?>();
  final origine = MatriceDroits.depuisJson(brut);
  final roles = [for (final r in nav.matrice.rolesBruts) '${r['id']}'];

  List<String> idsDuRuban(String role, String domaine, {String? rangee}) => [
        for (final d in m.ruban(nav.matrice, role, estMere: false).where((d) => d.nom == domaine))
          for (final r in d.rangees.where((r) => rangee == null || r.label == rangee))
            for (final e in r.ecrans) e.id
      ];

  test('1. plus de ruban « Dotations » : « Dotations & action sociale » est le troisième méga-menu du ruban « Assurance »', () {
    expect(m.domaines.map((d) => d.nom), isNot(contains('Dotations')));
    expect([for (final r in m.rangees.where((r) => r.domaine == 'Assurance')) r.label],
        ['Assurances & Créances', DonneesNavigation.libelleRangeeAssurancePersonnel, DonneesNavigation.libelleRangeeDotations]);
    for (final role in roles) {
      for (final id in DonneesNavigation.ecransRangeeDotations) {
        expect(idsDuRuban(role, 'Assurance').contains(id), nav.matrice.peutVoir(role, id), reason: '$role / $id');
      }
    }
  });

  test('2. « Catalogue de l’imagerie » : plus dans le ruban Système, toujours dans Accueil › Tarification', () {
    const id = DonneesNavigation.ecranCatalogueImagerie;
    expect(m.rangees.where((r) => r.domaine == 'Système' && r.ecrans.contains(id)), isEmpty);
    expect(m.rangees.where((r) => r.ecrans.contains(id)).map((r) => '${r.domaine}|${r.label}').toList(), ['Accueil|${DonneesNavigation.libelleRangeeTarification}']);
    expect(idsDuRuban('admin', 'Accueil', rangee: DonneesNavigation.libelleRangeeTarification), contains(id));
  });

  test('3. courriers et répertoire des ambulances : à l’Accueil seulement ; « Interventions ambulance » reste à l’Administration ; chaque rôle qui les ouvrait les ouvre encore', () {
    for (final id in DonneesNavigation.ecransCourriersAccueil) {
      expect(m.rangees.where((r) => r.ecrans.contains(id)).map((r) => '${r.domaine}|${r.label}').toList(), ['Accueil|${DonneesNavigation.libelleRangeeCourriersAccueil}'], reason: id);
    }
    // 08/12/2026 (nuit) : « Administration & Ambulance » est coupé ; les interventions sont à « Ambulance & parc technique ».
    final adm = [for (final r in m.rangees.where((r) => r.domaine == 'Administration' && r.code == 'M13')) ...r.ecrans];
    expect(adm, contains('m13-ambulance'));
    expect(adm.toSet().intersection(DonneesNavigation.ecransCourriersAccueil.toSet()), isEmpty);
    var vus = 0;
    for (final role in roles) {
      for (final id in DonneesNavigation.ecransCourriersAccueil) {
        // Le droit d'écran n'a pas changé (matrice engendrée) ; le rôle qui l'ouvrait le retrouve à l'Accueil.
        expect(nav.matrice.peutVoir(role, id), origine.peutVoir(role, id), reason: '$role / $id : droit inchangé');
        expect(idsDuRuban(role, 'Accueil').contains(id), nav.matrice.peutVoir(role, id), reason: '$role / $id');
        if (nav.matrice.peutVoir(role, id)) vus++;
      }
    }
    expect(vus, greaterThan(0));
  });

  test('4. trois fusions en onglets : l’écran absorbé quitte la navigation, l’écran qui reste est ouvert à l’UNION des rôles ; son onglet propre ne s’ouvre jamais par la seule union', () {
    for (final e in DonneesNavigation.ecransFusionnesEnOnglets.entries) {
      expect(m.ecran(e.key), isNull, reason: '${e.key} quitte la navigation');
      expect(m.rangees.where((r) => r.ecrans.contains(e.key)), isEmpty, reason: e.key);
      expect(m.ecran(e.value), isNotNull, reason: e.value);
      expect(DonneesNavigation.ecranOuvert(e.key), e.value);
      // Un écran absorbé AJOUTÉ par le logiciel (« Bons de retour et remboursements », nuit du 08 au 09/12) n'est pas dans la matrice d'origine : ses droits sont DÉRIVÉS (ils restent).
      final ajoute = DonneesNavigation.ecransAjoutes.containsKey(e.key);
      for (final role in roles) {
        expect(nav.matrice.peutVoir(role, e.value), origine.peutVoir(role, e.value) || (ajoute ? nav.matrice.peutVoir(role, e.key) : origine.peutVoir(role, e.key)),
            reason: '$role : union ${e.value}');
        if (!ajoute) expect(nav.matrice.droit(role, e.key), origine.droit(role, e.key), reason: '$role : ${e.key} garde ses droits');
        // L'onglet de l'écran qui reste n'est jamais ouvert par la seule union.
        if (!origine.peutVoir(role, e.value)) expect(nav.ongletPropreOuvert(role, e.value), isFalse, reason: '$role : onglet ${e.value}');
      }
    }
    expect(m.ecran('m2-ordonnances')!.label, 'Ordonnances & prescriptions');
    // 08/12/2026 (nuit, réorganisation arbitrée) : l'import des types de pièces est à « Règles & paramètres », après les fiches d'aide.
    final cfg = m.rangees.firstWhere((r) => r.domaine == 'Système' && r.label == 'Règles & paramètres');
    expect(cfg.ecrans.indexOf(DonneesNavigation.ecranImportTypesPiece), cfg.ecrans.indexOf('cfg-fiches-aide') + 1);
  });

  test('5. « Spécialités » et « Médecine du travail » au ruban Soins, plus au ruban Hospitalisation', () {
    for (final l in DonneesNavigation.rangeesRevenuesAuxSoins) {
      expect(m.rangees.where((r) => r.label == l && r.code == 'M2').map((r) => r.domaine).toSet(), {'Soins'}, reason: l);
    }
    expect(m.rangees.where((r) => r.domaine == DonneesNavigation.nomRubanServicesCliniquesParDefaut).map((r) => r.label).toList(),
        [DonneesNavigation.libelleRangeeHospitalisationSurveillance, DonneesNavigation.libelleRangeeBlocAnesthesie]);
  });

  test('A bis. 14 rubans dans l’ordre demandé (administrateur, poste mère) ; plus de ruban « Relais en ligne »', () {
    expect([for (final d in m.ruban(nav.matrice, 'admin', estMere: true)) d.nom], [
      'Accueil', 'Soins', 'Examens', 'Hospitalisation', 'Maternité', 'Logistique', 'Caisse', 'Compta', 'Assurance', 'RH', 'Administration', 'Système', 'Poste mère', 'Pilotage'
    ]);
    expect(m.domaines.map((d) => d.nom), isNot(contains(DonneesNavigation.domaineRubanRelais)));
  });

  test('A bis 1. le méga-menu du relais est au ruban « Poste mère », juste après « Liaison avec le relais », sans écran en double', () {
    final mere = [for (final r in m.rangees.where((r) => r.domaine == DonneesNavigation.domaineRubanPosteMere)) r];
    final i = mere.indexWhere((r) => r.label == DonneesNavigation.libelleRangeeLiaisonRelais);
    expect(mere[i + 1].code, 'RLS');
    expect(mere[i + 1].ecrans, hasLength(12));
    expect(mere[i + 1].ecrans.toSet().intersection(mere[i].ecrans.toSet()), isEmpty);
    expect(m.tousLesEcrans.where((e) => e.module == 'RLS' && !e.hub).every((e) => e.domaine == DonneesNavigation.domaineRubanPosteMere), isTrue);
    // Un poste fileul n'a ni la console de la mère ni le relais : dans « Réseau & Poste », seulement « Ce poste » (réorganisation arbitrée, 08/12/2026, nuit).
    final fileul = m.ruban(nav.matrice, 'admin', estMere: false).where((d) => d.nom == DonneesNavigation.domaineRubanPosteMere).toList();
    expect([for (final d in fileul) for (final r in d.rangees) r.label], [DonneesNavigation.libelleRangeeCePoste]);
  });

  test('A bis 2. « Hospitalisation » : deux méga-menus, « Hospitalisation & surveillance » et « Bloc opératoire & anesthésie »', () {
    final h = [for (final r in m.rangees.where((r) => r.domaine == DonneesNavigation.nomRubanServicesCliniquesParDefaut)) r];
    expect(h.map((r) => r.label).toList(), [DonneesNavigation.libelleRangeeHospitalisationSurveillance, DonneesNavigation.libelleRangeeBlocAnesthesie]);
    expect(h[0].ecrans, containsAll(['m3-admissions', 'm3-feuille-temperature', 'm3-soins', 'm3-administrations', 'm3-demande-examen', 'm3-bons-pansements', 'm3-surveillance', 'm3-transfusion', 'm3-glasgow', 'm3-rapport', DonneesNavigation.ecranPosteSoins, 'm3-observation']));
    expect(h[1].ecrans.toSet(), {'m3-cpa', DonneesNavigation.ecranBlocProgrammation, 'm3-bloc-cro', 'm3-cr-anesthesie', 'm3-bloc-checklist', DonneesNavigation.ecranBlocDossier});
    expect(h[0].ecrans.toSet().intersection(h[1].ecrans.toSet()), isEmpty);
  });

  test('A bis 3. ruban « Examens » : imagerie et laboratoire (banque de sang et donneurs compris) ; le laborantin et l’échographiste le voient', () {
    final ex = [for (final r in m.rangees.where((r) => r.domaine == DonneesNavigation.domaineRubanExamens)) r];
    expect(ex.map((r) => r.label).toList(), ['Laboratoire', 'Imagerie médicale']);
    expect(ex[0].ecrans, containsAll(['m5-banque-sang', 'm5-donneurs']));
    for (final role in ['laborantin', 'echographiste', 'responsable_radiologie', if (nav.matrice.roleConnu('biologiste')) 'biologiste']) {
      expect(m.ruban(nav.matrice, role, estMere: false).map((d) => d.nom), contains(DonneesNavigation.domaineRubanExamens), reason: role);
    }
  });

  test('A ter 1. « Maternité » : « Suivi & soins » puis « Registres & comptes rendus »', () {
    final mat = [for (final r in m.rangees.where((r) => r.domaine == DonneesNavigation.domaineRubanMaternite)) r];
    expect(mat.map((r) => r.label).toList(), [DonneesNavigation.libelleRangeeMatSuivi, DonneesNavigation.libelleRangeeMatRegistres]);
    // Ordre de la réorganisation arbitrée (08/12/2026, nuit) ; les deux écrans (N) sont créés par le lot 1 (salle de naissance, vaccination du nouveau-né).
    expect(mat[0].ecrans, [
      'm4-dossier-obstetrical', 'm4-maternite', 'm4-cpn', DonneesNavigation.ecranMatEchographie, 'm4-ptme', DonneesNavigation.ecranMatHospitalisation,
      DonneesNavigation.ecranSalleNaissance, 'm4-partogramme', 'm4-accouchements', 'm4-dossier-bebe', DonneesNavigation.ecranVaccinationNouveauNe,
      DonneesNavigation.ecranMatSuitesCouches, 'm4-cpon', 'm4-planification', 'm4-soins-curatifs'
    ]);
    expect(mat[1].ecrans, ['m4-naissances', 'm4-deces', 'm4-sonu', DonneesNavigation.ecranMatAvortements, DonneesNavigation.ecranMatSaa, 'm4-comptes-rendus']);
    for (final role in roles) {
      for (final id in [DonneesNavigation.ecranMatAvortements, DonneesNavigation.ecranMatSaa]) {
        expect(nav.matrice.droit(role, id), origine.peutVoir(role, 'm4-accouchements') ? origine.droit(role, 'm4-accouchements') : Droit.aucun, reason: '$role / $id');
      }
    }
  });

  test('A ter 3. « Caisse » : « Facturation » puis « Encaissements & caisse », dans l’ordre demandé', () {
    final c = [for (final r in m.rangees.where((r) => r.domaine == DonneesNavigation.domaineRubanCaisse)) r];
    expect(c.map((r) => r.label).toList(), [DonneesNavigation.libelleRangeeCaisseFacturation, DonneesNavigation.libelleRangeeCaisseEncaissements]);
    // Ordre de la réorganisation arbitrée (08/12/2026, nuit) ; les trois écrans (N) de caisse sont créés par le lot 1.
    expect(c[0].ecrans, ['m8-dashboard', 'm8-facturation', 'm8-factures', 'm8-facture-fiche', 'm8-proforma', DonneesNavigation.ecranFacturesTiers, DonneesNavigation.ecranPrisesEnChargePersonnel, 'm8-facture-avoir']);
    expect(c[1].ecrans, [
      DonneesNavigation.ecranSessionsCaisse, DonneesNavigation.ecranFileEncaissement, 'm8-paiements', 'm8-reliquats', DonneesNavigation.ecranCautions,
      // Nuit du 08 au 09/12/2026 : « Bons de retour et remboursements » est un onglet de « Remboursements & annulations ».
      DonneesNavigation.ecranCreditsPatients, 'm8-remboursements', 'm8-operations',
      // 11/12/2026 : le bon de décaissement suit les opérations de caisse dont il prolonge le geste (sortie de fonds signée).
      DonneesNavigation.ecranBonsDecaissement, 'm8-caisse', DonneesNavigation.ecranEtatCaisseModalite,
      DonneesNavigation.ecranRapprochementMobileMoney, 'm8-recettes', DonneesNavigation.ecranRecettesCaissiers, DonneesNavigation.ecranParametresCaisse
    ]);
  });

  test('A ter 4 / A quinquies. « Poste mère » s’affiche « Réseau & Poste » ; un fileul n’y voit que « Ce poste », sous le geste qui ouvrait Système', () {
    expect(DonneesNavigation.libelleRuban(DonneesNavigation.domaineRubanPosteMere), 'Réseau & Poste');
    expect(m.domaines.map((d) => d.nom), contains(DonneesNavigation.domaineRubanPosteMere));
    for (final role in roles) {
      final fileul = m.ruban(nav.matrice, role, estMere: false);
      final rp = fileul.where((d) => d.nom == DonneesNavigation.domaineRubanPosteMere).expand((d) => d.rangees).map((r) => r.code).toSet();
      expect(rp.difference({'CFG'}), isEmpty, reason: '$role : jamais la console de la mère sur un fileul');
      // Comme aujourd'hui : « Ce poste » au ruban seulement pour qui voyait le ruban Système.
      expect(rp.isNotEmpty, rp.isNotEmpty && fileul.any((d) => d.nom == 'Système'), reason: role);
    }
  });

  test('A quinquies. le plan arbitré est appliqué : chaque méga-menu porte ses écrans dans l’ordre du document ; les écrans non placés restent à la fin, listés', () {
    final restes = <String>[];
    for (final (domaine, rangeesPlan) in DonneesNavigation.planRubans) {
      final rangees = [for (final r in m.rangees.where((r) => r.domaine == domaine)) r];
      expect([for (final r in rangees.take(rangeesPlan.length)) r.label], [for (final p in rangeesPlan) p.label], reason: domaine);
      for (final p in rangeesPlan) {
        final r = rangees.firstWhere((x) => x.label == p.label);
        final presents = [for (final id in p.ecrans) if (m.ecran(id) != null) id];
        expect(r.ecrans.take(presents.length).toList(), presents, reason: '$domaine / ${p.label}');
        restes.addAll([for (final id in r.ecrans.skip(presents.length)) '$domaine / ${p.label} : $id']);
      }
    }
    // Les écrans existants que le document ne place pas (gardés à la fin de leur méga-menu, à faire trancher).
    // RD-N42 (Direction, nuit du 08 au 09/12) : plus aucun écran non placé ; « Mon espace » et « Mon compte » sont au menu du profil.
    expect(restes, isEmpty);
    // Ordre des rubans.
    expect([for (final d in m.ruban(nav.matrice, 'admin', estMere: true)) DonneesNavigation.libelleRuban(d.nom)], [
      'Accueil', 'Soins', 'Examens', 'Hospitalisation', 'Maternité', 'Logistique', 'Caisse', 'Compta', 'Assurance', 'RH', 'Administration', 'Système', 'Réseau & Poste', 'Pilotage'
    ]);
  });

  group('lien profond vers un écran absorbé : son onglet s’ouvre', () {
    for (final (ancien, reste, onglet) in [
      ('m2-prescriptions', 'm2-ordonnances', 'Prescriptions'),
      ('cfg-entetes', 'cfg-branding', 'Papier à en-tête officiel'),
      ('m11-avances', 'm11-prets-etudes', 'Avances sur salaire'),
    ]) {
      testWidgets('$ancien → $reste, onglet « $onglet »', (t) async {
        t.view.physicalSize = const Size(1600, 1200);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        await t.pumpWidget(SighPoste(
            key: UniqueKey(),
            donnees: nav,
            config: const ConfigPoste(mode: ModePoste.fileul, role: 'admin'),
            ecranInitial: ancien,
            magasin: Magasin.depuisDossier(Magasin.collectionsDuJeu),
            horloge: () => DateTime(2026, 12, 8, 10)));
        for (var i = 0; i < 6; i++) {
          await t.pump(const Duration(milliseconds: 100));
        }
        expect(find.byKey(Key('kit:onglet:$ancien:actif')), findsOneWidget, reason: 'l’onglet de l’ancien écran est actif');
        expect(find.byKey(Key('kit:onglet:$reste')), findsOneWidget, reason: 'l’autre onglet est offert');
        expect(find.text(onglet), findsWidgets);
      });
    }
  });
}
