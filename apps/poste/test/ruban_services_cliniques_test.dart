import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/shell/ecran_hub.dart' show ModuleHub;

/// Le NOUVEAU RUBAN « Hospitalisation » (Direction, 23/11/2026 ; proposé d'abord « Services cliniques ») : Spécialités, Médecine du travail, Hospitalisation (M3) et Maternité, Naissances & Décès (M4) quittent « Soins » ; le Laboratoire (M5) y reste.
/// Seul le rattachement visuel change : identifiants, droits et manifeste de la maquette restent ceux d'avant. Le ruban suit les DROITS des rôles.
void main() {
  final nom = DonneesNavigation.nomRubanServicesCliniquesParDefaut;
  final brut = (jsonDecode(File('assets/donnees/manifeste.json').readAsStringSync()) as Map).cast<String, Object?>();
  final rbac = (jsonDecode(File('assets/donnees/rbac.json').readAsStringSync()) as Map).cast<String, Object?>();
  // AVANT : le manifeste de la maquette tel qu'il était servi avant le déplacement (les autres adaptations du 20 et 21/11 en plus).
  final avant = _sansDeplacement(brut);
  final apres = DonneesNavigation.adapterManifeste(Manifeste.depuisJson(DonneesNavigation.adapterManifesteJson(brut)));
  final avantM = DonneesNavigation.adapterManifeste(Manifeste.depuisJson(avant));
  final matrice = DonneesNavigation.adapterMatrice(MatriceDroits.depuisJson(rbac));
  final roles = [for (final r in matrice.rolesBruts) '${r['id']}'];
  // 08/12/2026 : M4 a son propre ruban « Maternité » (étape 11 bis) ; 08/12/2026 au soir : « Spécialités » et « Médecine du travail » reviennent à « Soins ». Le ruban
  // Hospitalisation ne porte plus que M3.
  const codes = {'M3'};
  // 08/12/2026 (nuit) : la rangée M3 est coupée en deux méga-menus, « Hospitalisation & surveillance » et « Bloc opératoire & anesthésie ».
  final cles = [
    for (final l in DonneesNavigation.rangeesServicesCliniques) '${DonneesNavigation.moduleRangeesServicesCliniques}|$l',
    'M3|${DonneesNavigation.libelleRangeeHospitalisationSurveillance}',
    'M3|${DonneesNavigation.libelleRangeeBlocAnesthesie}',
  ];
  String cle(RangeeRuban r) => '${r.code}|${r.label}';

  Set<String> idsDesRangees(List<DomaineRuban> ruban, String domaine) =>
      {for (final d in ruban.where((d) => d.nom == domaine)) for (final r in d.rangees.where((r) => cles.contains(cle(r)))) ...r.ecrans.map((e) => e.id)};

  test('le nom du ruban est UN SEUL réglage : « Hospitalisation » (décision du 23/11/2026), lu dans DonneesNavigation ; renommer suit partout', () {
    expect(nom, 'Hospitalisation');
    // Renommer = changer le réglage : tout le manifeste suit (rangées, écrans, ruban).
    final autre = Manifeste.depuisJson(DonneesNavigation.adapterManifesteJson(brut, nomRubanServicesCliniques: 'Pôle clinique'));
    expect(autre.domaines.map((d) => d.nom), contains('Pôle clinique'));
    expect(autre.domaines.map((d) => d.nom), isNot(contains(nom)));
    expect(autre.rangees.where((r) => r.domaine == 'Pôle clinique' && !r.alias).map((r) => '${r.code}|${r.label}').toList(), cles);
  });

  test('les sections déplacées quittent « Soins » : domaine inséré après Soins, rangées et écrans déplacés, identifiants inchangés', () {
    final noms = apres.domaines.map((d) => d.nom).toList();
    // 08/12/2026 (nuit) : le ruban « Examens » s'intercale entre « Soins » et « Hospitalisation ».
    expect(noms.indexOf(nom), noms.indexOf(DonneesNavigation.domaineRubanExamens) + 1);
    expect(noms.indexOf(DonneesNavigation.domaineRubanExamens), noms.indexOf('Soins') + 1);
    final rangees = apres.rangees.where((r) => r.domaine == nom).toList();
    // L'ordre du méga-menu est celui de la capture : Spécialités, Médecine du travail, Hospitalisation, Maternité ; le Laboratoire reste dans Soins.
    expect([for (final r in rangees) '${r.code}|${r.label}'], cles);
    expect(apres.rangees.where((r) => r.domaine == 'Soins' && cles.contains('${r.code}|${r.label}')), isEmpty);
    // Soins ne garde que ce qui est au-dessus : Patients & Dossier médical, Consultations & prescriptions, Imagerie médicale ; rien d'orphelin.
    expect(apres.rangees.where((r) => r.domaine == 'Soins').map((r) => r.label).toList(),
        // 08/12/2026 (suite du lot 1, arbitré) : « Urgences & santé publique » après « Consultations & prescriptions ».
        ['Patients & Dossier médical', 'Consultations & prescriptions', 'Urgences & santé publique', 'Spécialités', 'Médecine du travail']);
    // 08/12/2026 (nuit, réorganisation arbitrée) : le Laboratoire d'abord.
    expect(apres.rangees.where((r) => r.domaine == DonneesNavigation.domaineRubanExamens).map((r) => r.label).toList(), ['Laboratoire', 'Imagerie médicale']);
    expect(apres.rangees.where((r) => r.domaine == 'Soins' && !r.alias).map((r) => '${r.code}|${r.label}').toSet().intersection(cles.toSet()), isEmpty);
    // Mêmes écrans, dans le même ordre, avant et après ; seuls le domaine et le fil d'Ariane changent.
    for (final r in rangees) {
      final ancienne = avantM.rangees.firstWhere((x) => x.code == r.code && x.label == r.label);
      expect(r.ecrans, ancienne.ecrans);
      expect(ancienne.domaine, 'Soins');
    }
    for (final e in apres.tousLesEcrans.where((e) => cles.contains('${e.module}|${e.moduleLabel}'))) {
      expect(e.domaine, nom, reason: e.id);
      final a = avantM.ecran(e.id)!;
      expect([e.label, e.module, e.moduleLabel, e.hub, e.roles], [a.label, a.module, a.moduleLabel, a.hub, a.roles], reason: e.id);
    }
    expect(apres.tousLesEcrans.map((e) => e.id).toSet(), avantM.tousLesEcrans.map((e) => e.id).toSet());
    // Le manifeste de la maquette n'est pas modifié ; l'adaptation est idempotente.
    expect(((brut['modules'] as List).cast<Map>()).where((m) => m['code'] == 'M3').single['domaine'], 'Soins');
    expect(DonneesNavigation.adapterManifesteJson(DonneesNavigation.adapterManifesteJson(brut)), DonneesNavigation.adapterManifesteJson(brut));
  });

  test('les sections déplacées portent les écrans demandés par la Direction', () {
    final labels = <String, List<String>>{};
    for (final r in apres.rangees.where((r) => r.domaine == nom || r.domaine == DonneesNavigation.domaineRubanMaternite)) {
      labels.putIfAbsent(r.code, () => []).addAll([for (final id in r.ecrans) apres.ecran(id)!.label]);
    }
    // 08/12/2026 (nuit) : le bloc a son méga-menu.
    expect([for (final id in apres.rangees.firstWhere((r) => r.label == DonneesNavigation.libelleRangeeBlocAnesthesie).ecrans) id],
        ['m3-cpa', DonneesNavigation.ecranBlocProgrammation, 'm3-bloc-checklist', 'm3-cr-anesthesie', 'm3-bloc-cro', DonneesNavigation.ecranBlocDossier]);
    // 08/12/2026 au soir : « Médecine du travail » et « Spécialités » sont au ruban Soins.
    final mdt = apres.rangees.firstWhere((r) => r.domaine == 'Soins' && r.label == 'Médecine du travail');
    // 08/12/2026 (nuit, réorganisation arbitrée) : l'ordre du document.
    expect([for (final id in mdt.ecrans) apres.ecran(id)!.label], ['Conventions de visites', 'Entreprises clientes et salariés', 'Visites de médecine du travail']);
    expect(apres.rangees.firstWhere((r) => r.domaine == 'Soins' && r.label == 'Spécialités').ecrans, ['m2-specialites']);
    expect(apres.rangees.where((r) => r.domaine == nom && DonneesNavigation.rangeesRevenuesAuxSoins.contains(r.label)), isEmpty);
    expect(labels['M3'], containsAll(['Admissions', 'Feuille de température', 'Score de Glasgow']));
    // 24/11/2026 : 5 écrans (visites, sorties, sortie contre avis médical, plan des lits, chambres) passent au ruban Accueil (ruban_accueil_hospitalises_test.dart).
    expect(labels['M3']!.toSet().intersection({'Plan des lits', 'Chambres & lits', 'Sortie contre avis médical', 'Visites aux hospitalisés'}), isEmpty);
    expect(labels['M4'], containsAll(['Partogramme', 'Registre des naissances', 'Registre des décès']));
    // 23/11/2026 : + « Programmation du bloc », « Dossier opératoire » et « Mon service » (modules hospitaliers courants) : 20 écrans de la maquette + 3 écrans de la cible, moins les 5 écrans déplacés vers Accueil le 24/11/2026.
    // 08/12/2026 (lot 1) : + transmissions, évaluations infirmières, bilan hydrique & drains, transferts entre services.
    expect(labels['M3']!.length, 22);
    expect(labels['M3'], containsAll(['Programmation du bloc', 'Dossier opératoire', 'Mon service (poste de soins)']));
    // 08/12/2026 : + 5 écrans de la spécification Maternité (demande d'imagerie, hospitalisation maternité, suites de couches, avortements, SAA), au ruban « Maternité ».
    // 08/12/2026 (lot 1) : + tableau de la salle de naissance, vaccination du nouveau-né.
    expect(labels['M4']!.length, 21);
    // Le Laboratoire (M5) est au ruban « Examens » (08/12/2026, nuit) avec TOUS ses écrans (catalogue, banque de sang, donneurs…).
    expect(labels.containsKey('M5'), isFalse);
    final labo = apres.rangees.firstWhere((r) => r.domaine == DonneesNavigation.domaineRubanExamens && r.code == 'M5');
    expect(labo.ecrans, avantM.rangees.firstWhere((r) => r.code == 'M5').ecrans);
    expect(labo.ecrans, containsAll(['m5-demandes', 'm5-catalogue', 'm5-banque-sang', 'm5-donneurs']));
    expect(apres.tousLesEcrans.where((e) => e.module == 'M5' && !e.hub).every((e) => e.domaine == DonneesNavigation.domaineRubanExamens), isTrue);
  });

  test('RBAC : pour CHAQUE rôle, la visibilité des écrans déplacés est strictement la même qu\'avant ; le ruban n\'apparaît que s\'il en voit un', () {
    expect(roles, isNotEmpty);
    var avecRuban = 0, sansRuban = 0;
    for (final role in roles) {
      for (final mere in [false, true]) {
        final rAvant = avantM.ruban(matrice, role, estMere: mere);
        final rApres = apres.ruban(matrice, role, estMere: mere);
        // Même ensemble d'écrans visibles, rangée par rangée.
        for (final c in cles) {
          final a = {for (final d in rAvant.where((d) => d.nom == 'Soins')) for (final r in d.rangees.where((r) => cle(r) == c)) ...r.ecrans.map((e) => e.id)};
          final b = {for (final d in rApres.where((d) => d.nom == nom)) for (final r in d.rangees.where((r) => cle(r) == c)) ...r.ecrans.map((e) => e.id)};
          expect(b, a, reason: '$role / $c');
          // Et ces écrans sont exactement ceux que la matrice ouvre.
          final attendus = {for (final r in apres.rangees.where((r) => r.domaine == nom && '${r.code}|${r.label}' == c)) for (final id in r.ecrans) if (matrice.peutVoir(role, id)) id};
          expect(b, attendus, reason: '$role / $c');
        }
        // Une section sans écran visible est ABSENTE (jamais vide), le ruban sans aucun écran visible aussi.
        final domaine = rApres.where((d) => d.nom == nom).firstOrNull;
        if (domaine != null) {
          expect(domaine.rangees, isNotEmpty);
          for (final r in domaine.rangees) {
            expect(r.ecrans, isNotEmpty, reason: '$role / ${r.code}');
          }
        }
        final aUnEcran = idsDesRangees(rAvant, 'Soins').isNotEmpty;
        expect(domaine != null, aUnEcran, reason: '$role : le ruban paraît si et seulement si un écran déplacé est visible');
        // Les autres domaines (et Soins hors des trois sections) sont inchangés.
        expect([for (final d in rApres.where((d) => d.nom != nom && d.nom != 'Soins')) (d.nom, d.nombreEcrans)], [for (final d in rAvant.where((d) => d.nom != 'Soins')) (d.nom, d.nombreEcrans)], reason: role);
        final soinsAvant = {for (final d in rAvant.where((d) => d.nom == 'Soins')) for (final r in d.rangees.where((r) => !cles.contains(cle(r)))) ...r.ecrans.map((e) => e.id)};
        final soinsApres = {for (final d in rApres.where((d) => d.nom == 'Soins')) for (final r in d.rangees) ...r.ecrans.map((e) => e.id)};
        expect(soinsApres, soinsAvant, reason: role);
        if (!mere) {
          domaine != null ? avecRuban++ : sansRuban++;
        }
      }
    }
    // Il existe des rôles des deux sortes : la preuve n'est pas vide.
    expect(avecRuban, greaterThan(0));
    expect(sansRuban, greaterThan(0), reason: 'au moins un rôle sans aucun écran clinique ne voit pas le ruban');
  });

  test('les raccourcis, le plan du site (cartes de hub) et la page d\'accueil du module restent cohérents', () {
    // Les raccourcis permanents (M1, M2, M6, M8) ne dépendent pas du ruban déplacé.
    for (final role in roles) {
      final avantR = avantM.raccourcis(avantM.ruban(matrice, role, estMere: false)).map((r) => r.hub).toList();
      final apresR = apres.raccourcis(apres.ruban(matrice, role, estMere: false)).map((r) => r.hub).toList();
      expect(apresR, avantR, reason: role);
    }
    // La page d'accueil d'un module déplacé garde son module et nomme le nouveau domaine.
    for (final c in codes) {
      final hub = ModuleHub.depuis(apres, c)!;
      expect(hub.domaine, nom);
      expect(hub.ecrans, ModuleHub.depuis(avantM, c)!.ecrans);
      expect(apres.ecran('hub-${c.toLowerCase()}'), isNotNull);
    }
    // Fil d'Ariane de la coque : Accueil > domaine de l'écran > module > écran.
    final e = apres.ecran('m3-admissions') ?? apres.tousLesEcrans.firstWhere((x) => x.module == 'M3' && !x.hub);
    expect(['Accueil', e.domaine, e.moduleLabel, e.label].take(3), ['Accueil', nom, DonneesNavigation.libelleRangeeHospitalisationSurveillance]);
    expect(apres.ecran('m3-cpa')!.moduleLabel, DonneesNavigation.libelleRangeeBlocAnesthesie);
  });

  test('les spécialités engendrées par des fiches entrent dans la rangée « Spécialités » du ruban Soins (08/12/2026 au soir), jamais dans Hospitalisation', () {
    final nav = DonneesNavigation.depuisDossier().avecSpecialites([
      {'code': 'cardiologie', 'libelle': 'Cardiologie', 'statut': 'actif'}
    ]);
    final ruban = nav.manifeste.ruban(nav.matrice, 'admin', estMere: false);
    final dans = {for (final d in ruban) d.nom: [for (final r in d.rangees.where((r) => r.label == 'Spécialités')) ...r.ecrans.map((e) => e.id)]};
    expect(dans['Soins'], containsAll(['m2-specialites', 'spec-cardiologie']));
    expect(dans[nom] ?? const [], isEmpty);
    expect(nav.manifeste.ecran('spec-cardiologie')!.domaine, 'Soins');
    expect(nav.manifeste.rangees.where((r) => r.label == 'Spécialités' && r.domaine == nom), isEmpty, reason: 'aucune rangée orpheline dans Hospitalisation');
  });

  test('la matrice « Rôles & permissions » (rangées de module) et cfg-modules affichent le domaine du ruban adapté', () {
    final domaineDe = {for (final r in apres.rangees.where((r) => !r.alias)) '${r.code}|${r.label}': r.domaine};
    expect(domaineDe['M3|${DonneesNavigation.libelleRangeeHospitalisationSurveillance}'], nom);
    expect(domaineDe['M3|${DonneesNavigation.libelleRangeeBlocAnesthesie}'], nom);
    // 08/12/2026 (nuit) : la rangée principale de M4 s'appelle « Suivi & soins », la secondaire « Registres & comptes rendus ».
    expect(domaineDe['M4|${DonneesNavigation.libelleRangeeMatSuivi}'], DonneesNavigation.domaineRubanMaternite);
    expect(domaineDe['M4|${DonneesNavigation.libelleRangeeMatRegistres}'], DonneesNavigation.domaineRubanMaternite);
    expect(domaineDe['M2|Spécialités'], 'Soins');
    expect(domaineDe['M2|Médecine du travail'], 'Soins');
    expect(domaineDe['M5|Laboratoire'], DonneesNavigation.domaineRubanExamens, reason: '08/12/2026 (nuit) : le Laboratoire est au ruban « Examens »');
    expect(domaineDe['M2|Imagerie médicale'], DonneesNavigation.domaineRubanExamens);
    expect(domaineDe['M1|Patients & Dossier médical'], 'Soins');
  });
}

/// Le manifeste tel qu'il était servi AVANT le déplacement : on rejoue les adaptations existantes sur un manifeste dont les trois rangées sont restées dans « Soins ».
Map<String, Object?> _sansDeplacement(Map<String, Object?> brut) {
  final a = DonneesNavigation.adapterManifesteJson(brut);
  // L'adaptation a déplacé ; on remet les trois rangées et leurs écrans dans « Soins » (état antérieur), domaine inséré retiré.
  final nom = DonneesNavigation.nomRubanServicesCliniquesParDefaut;
  Map<String, Object?> c(Object? m) => {...(m as Map).cast<String, Object?>()};
  return {
    ...a,
    'domaines': [for (final d in (a['domaines'] as List)) if ((d as Map)['nom'] != nom) d],
    'modules': [for (final m in (a['modules'] as List)) c(m)..['domaine'] = (m as Map)['domaine'] == nom ? 'Soins' : m['domaine']],
    'ecrans': [for (final e in (a['ecrans'] as List)) c(e)..['domaine'] = (e as Map)['domaine'] == nom ? 'Soins' : e['domaine']],
  };
}
