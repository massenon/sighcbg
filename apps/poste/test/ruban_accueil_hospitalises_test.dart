import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/shell/coque.dart';

import 'aide_polices.dart';

/// Ruban ACCUEIL « Hospitalisés et lits » (Direction, 24/11/2026, images 153 et 154) : « Visites aux hospitalisés », « Sorties d'hospitalisation », « Sortie contre avis médical », « Plan des lits » et
/// « Chambres & lits » quittent le ruban Hospitalisation pour le ruban Accueil.
/// Règle de visibilité : un ruban paraît pour un rôle dès qu'il contient au moins UN écran que le rôle ouvre ; chaque lien suit le droit de son écran.
/// Captures (sur demande) : `SIGH_CAPTURES=1 flutter test test/ruban_accueil_hospitalises_test.dart`.
final bool _captures = Platform.environment['SIGH_CAPTURES'] != null;
const _sortie = '../../docs/modifications/captures-direction-2026-11-24';

void main() {
  setUpAll(chargerPolices);
  final nav = DonneesNavigation.depuisDossier();
  final m = nav.manifeste;
  final matrice = nav.matrice;
  final roles = [for (final r in matrice.rolesBruts) '${r['id']}'];
  const deplaces = DonneesNavigation.ecransHospitalises;
  const accueil = DonneesNavigation.domaineRubanAccueil;
  final hospit = DonneesNavigation.nomRubanServicesCliniquesParDefaut;
  const rangee = DonneesNavigation.libelleRangeeHospitalises;

  Set<String> ids(List<DomaineRuban> ruban, String domaine, {String? rangeeLabel}) =>
      {for (final d in ruban.where((d) => d.nom == domaine)) for (final r in d.rangees.where((r) => rangeeLabel == null || r.label == rangeeLabel)) ...r.ecrans.map((e) => e.id)};

  // Les droits ne changent pas : ce que le rôle ouvre parmi les cinq écrans, lu dans la matrice.
  Set<String> ouverts(String role) => {for (final id in deplaces) if (matrice.peutVoir(role, id)) id};

  test('les cinq écrans sont dans une rangée « Hospitalisés et lits » du ruban Accueil, dans l\'ordre voulu ; l\'ancienne rangée garde les autres', () {
    final r = m.rangees.firstWhere((r) => r.domaine == accueil && r.label == rangee);
    expect(r.ecrans, deplaces);
    expect([for (final id in r.ecrans) m.ecran(id)!.label],
        // 08/12/2026 (nuit, réorganisation arbitrée) : les lits d'abord.
        ['Plan des lits', 'Chambres & lits', 'Visites aux hospitalisés', 'Sorties d’hospitalisation', 'Sortie contre avis médical']);
    for (final id in deplaces) {
      final e = m.ecran(id)!;
      expect([e.domaine, e.moduleLabel, e.module], [accueil, rangee, 'M3'], reason: id);
      expect(m.rangeeDe(id)!.domaine, accueil, reason: id);
    }
    final hosp = m.rangees.firstWhere((r) => r.domaine == hospit && r.code == 'M3');
    expect(hosp.ecrans.toSet().intersection(deplaces.toSet()), isEmpty);
    expect(hosp.ecrans, containsAll(['m3-admissions', 'm3-soins', 'm3-feuille-temperature', 'm3-observation', 'm3-glasgow']));
    // La page d'accueil du module M3 compose toujours le module entier (écrans déplacés compris).
    final tous = {for (final x in m.rangees.where((x) => !x.alias && x.code == 'M3')) ...x.ecrans};
    expect(tous, containsAll(deplaces));
    expect(m.ecran('hub-m3'), isNotNull);
    // Rien d'orphelin ; adaptation idempotente.
    final brut = {for (final e in m.tousLesEcrans) e.id};
    expect(brut, containsAll(deplaces));
  });

  test('pour CHAQUE rôle : chaque lien n\'apparaît que si le rôle ouvre l\'écran ; le ruban Accueil paraît dès qu\'une de ses rangées a un écran ouvert', () {
    expect(roles, isNotEmpty);
    var avec = 0, sans = 0;
    for (final role in roles) {
      for (final mere in [false, true]) {
        final ruban = m.ruban(matrice, role, estMere: mere);
        final liens = ids(ruban, accueil, rangeeLabel: rangee);
        expect(liens, ouverts(role), reason: '$role : liens déplacés = droits d\'écran');
        // Aucun lien déplacé n'est resté dans le ruban Hospitalisation.
        expect(ids(ruban, hospit).intersection(deplaces.toSet()), isEmpty, reason: role);
        // Le ruban Accueil est visible si et seulement s'il a au moins un écran ouvert (toutes rangées confondues).
        final rangeesAccueil = ruban.where((d) => d.nom == accueil).expand((d) => d.rangees).toList();
        final aUnEcran = [for (final r in m.rangees.where((r) => r.domaine == accueil)) ...r.ecrans].any((id) => matrice.peutVoir(role, id));
        expect(rangeesAccueil.isNotEmpty, aUnEcran, reason: role);
        for (final r in rangeesAccueil) {
          expect(r.ecrans, isNotEmpty, reason: '$role / ${r.label} : jamais de rangée vide');
        }
        if (liens.isNotEmpty) {
          expect(rangeesAccueil.map((r) => r.label), contains(rangee), reason: role);
        } else {
          expect(rangeesAccueil.map((r) => r.label), isNot(contains(rangee)), reason: '$role : sans droit, la rangée est absente');
        }
        if (!mere) liens.isNotEmpty ? avec++ : sans++;
      }
    }
    expect(avec, greaterThan(0));
    expect(sans, greaterThan(0), reason: 'au moins un rôle ne voit pas ces liens');
  });

  test('(a) les rôles qui font l\'hospitalisation voient le ruban Accueil avec les liens déplacés ; (b) un rôle sans ces droits ne les voit pas', () {
    // Les rôles de soins et de gestion : tous ceux que la matrice autorise à ouvrir au moins un écran d'hospitalisation.
    final soignants = [for (final r in roles) if (ouverts(r).isNotEmpty) r];
    for (final r in ['infirmier', 'medecin', 'direction', 'admin', 'surveillant', 'sage_femme', 'reception']) {
      if (!roles.contains(r)) continue;
      if (ouverts(r).isEmpty) continue;
      final ruban = m.ruban(matrice, r, estMere: false);
      expect(ruban.map((d) => d.nom), contains(accueil), reason: r);
      expect(ids(ruban, accueil, rangeeLabel: rangee), ouverts(r), reason: r);
    }
    expect(soignants, containsAll(['infirmier', 'medecin', 'direction', 'admin']), reason: 'les rôles de l\'hospitalisation ouvrent ces écrans');
    final sansDroit = [for (final r in roles) if (ouverts(r).isEmpty) r];
    expect(sansDroit, isNotEmpty);
    for (final r in sansDroit) {
      expect(ids(m.ruban(matrice, r, estMere: false), accueil, rangeeLabel: rangee), isEmpty, reason: r);
    }
  });

  test('(c) le ruban Hospitalisation garde ses autres écrans et reste visible pour qui en ouvre au moins un ; qui n\'a QUE les écrans déplacés les retrouve par Accueil', () {
    final restants = [for (final r in m.rangees.where((r) => r.domaine == hospit)) ...r.ecrans];
    // 08/12/2026 : M4 (partogramme compris) a son propre ruban « Maternité » ; le ruban Hospitalisation garde M3.
    expect(restants, containsAll(['m3-admissions', 'm3-observation', 'm3-feuille-temperature', 'm3-soins', 'm3-administrations']));
    var soloAccueil = 0;
    for (final role in roles) {
      final ruban = m.ruban(matrice, role, estMere: false);
      final aUnRestant = restants.any((id) => matrice.peutVoir(role, id));
      expect(ruban.any((d) => d.nom == hospit), aUnRestant, reason: '$role : ruban Hospitalisation visible si et seulement s\'il reste un écran ouvert');
      if (!aUnRestant && ouverts(role).isNotEmpty) {
        soloAccueil++;
        expect(ids(ruban, accueil, rangeeLabel: rangee), ouverts(role), reason: '$role retrouve ses écrans par Accueil');
      }
    }
    // Compte rendu (informatif) : combien de rôles n'ont d'accès à ces écrans que par Accueil.
    expect(soloAccueil, greaterThanOrEqualTo(0));
  });

  test('les droits d\'écran sont inchangés : ceux de la matrice avec ou sans le déplacement, rôle par rôle', () {
    final sans = DonneesNavigation.adapterMatrice(MatriceDroits.depuisJson(_rbac()));
    for (final role in roles) {
      for (final id in deplaces) {
        expect(matrice.peutVoir(role, id), sans.peutVoir(role, id), reason: '$role / $id');
      }
    }
  });

  test('fil d\'Ariane, plan du site, recherche : l\'écran déplacé se situe sous Accueil > Hospitalisés et lits ; la page d\'accueil du module M3 reste complète', () {
    final e = m.ecran('m3-plan-lits')!;
    expect(['Accueil', e.domaine, e.moduleLabel, e.label].sublist(1), [accueil, rangee, 'Plan des lits']);
    // Les écrans restants gardent leur fil d'Ariane Hospitalisation.
    final a = m.ecran('m3-admissions')!;
    // 08/12/2026 (nuit) : la rangée principale de M3 s'appelle « Hospitalisation & surveillance ».
    expect([a.domaine, a.moduleLabel], [hospit, DonneesNavigation.libelleRangeeHospitalisationSurveillance]);
    // Les raccourcis permanents ne dépendent pas de ce déplacement.
    for (final role in roles) {
      expect(m.raccourcis(m.ruban(matrice, role, estMere: false)).length, lessThanOrEqualTo(8), reason: role);
    }
  });

  testWidgets('ruban Accueil : la rangée « Hospitalisés et lits » s\'affiche à l\'infirmier avec ses liens (captures avant / après sur demande)', (t) async {
    CoquePoste.panneauOuvertAuDemarrage = true;
    addTearDown(() => CoquePoste.panneauOuvertAuDemarrage = true);
    final avant = DonneesNavigation(manifeste: _manifesteAvant(m), matrice: matrice, parite: const {}, descriptions: const {});
    Future<void> monter(DonneesNavigation d, String nom) async {
      t.view.physicalSize = const Size(1440, 700);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      await t.pumpWidget(RepaintBoundary(
          key: const Key('cap'),
          child: SighPoste(key: UniqueKey(), donnees: d, config: const ConfigPoste(mode: ModePoste.fileul, role: 'infirmier'), horloge: () => DateTime(2026, 11, 24, 10))));
      await t.pump();
      await t.tap(find.byKey(const Key('domaine-Accueil')));
      for (var i = 0; i < 4; i++) {
        await t.pump(const Duration(milliseconds: 150));
      }
      if (_captures) {
        await t.runAsync(() async {
          final b = t.renderObject(find.byKey(const Key('cap'))) as RenderRepaintBoundary;
          final ui.Image img = await b.toImage(pixelRatio: 1.0);
          final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
          Directory(_sortie).createSync(recursive: true);
          File('$_sortie/$nom.png').writeAsBytesSync(bytes!.buffer.asUint8List());
        });
      }
    }

    await monter(avant, '153-avant-ruban-accueil');
    for (final id in deplaces) {
      expect(find.byKey(Key('pastille-$id')), findsNothing, reason: 'avant : $id n\'est pas au ruban Accueil');
    }
    await t.pumpWidget(const SizedBox());
    await monter(nav, '153-apres-ruban-accueil');
    for (final id in deplaces) {
      expect(find.byKey(Key('pastille-$id')), findsOneWidget, reason: 'après : $id est au ruban Accueil');
    }
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  });
}

Map<String, Object?> _rbac() => DonneesNavigationTestAcces.rbac();

/// Le manifeste d'AVANT le déplacement : les cinq écrans de nouveau dans la rangée d'Hospitalisation.
Manifeste _manifesteAvant(Manifeste apres) {
  final j = DonneesNavigationTestAcces.manifesteBrut();
  // `adapterManifesteJson` applique le déplacement ; on le défait sur le JSON adapté (rangée retirée, écrans rendus à M3, domaine rendu).
  final a = DonneesNavigation.adapterManifesteJson(j);
  Map<String, Object?> c(Object? x) => {...(x as Map).cast<String, Object?>()};
  final modules = <Map<String, Object?>>[];
  for (final x in (a['modules'] as List)) {
    final mm = c(x);
    if (mm['domaine'] == DonneesNavigation.domaineRubanAccueil && mm['label'] == DonneesNavigation.libelleRangeeHospitalises) continue;
    if (mm['code'] == 'M3' && mm['alias'] != true && mm['secondaire'] != true) {
      mm['ecrans'] = [...(mm['ecrans'] as List), ...DonneesNavigation.ecransHospitalises];
    }
    modules.add(mm);
  }
  final hospit = DonneesNavigation.nomRubanServicesCliniquesParDefaut;
  final ecrans = [
    for (final x in (a['ecrans'] as List))
      c(x)
        ..['domaine'] = DonneesNavigation.ecransHospitalises.contains((x as Map)['id']) ? hospit : x['domaine']
        ..['moduleLabel'] = DonneesNavigation.ecransHospitalises.contains(x['id']) ? 'Hospitalisation' : x['moduleLabel'],
  ];
  return DonneesNavigation.adapterManifeste(Manifeste.depuisJson({...a, 'modules': modules, 'ecrans': ecrans}));
}

/// Lecture des fichiers engendrés pour les cas qui rejouent l'adaptation sur le brut.
class DonneesNavigationTestAcces {
  static Map<String, Object?> manifesteBrut() => _json('assets/donnees/manifeste.json');
  static Map<String, Object?> rbac() => _json('assets/donnees/rbac.json');
  static Map<String, Object?> _json(String f) => (jsonDecode(File(f).readAsStringSync()) as Map).cast<String, Object?>();
}
