// Le ruban Dart doit rendre EXACTEMENT ce que N.treeRuban(rôle) rend dans la maquette, pour chaque rôle ; les cartes de « Paramètres système », ce que N.treeParametres rend.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

Map<String, Object?> json(String chemin) =>
    (jsonDecode(File(chemin).readAsStringSync()) as Map)
        .cast<String, Object?>();

void main() {
  testsAccueilEtRaccourcis();
  final manifeste =
      Manifeste.depuisJson(json('../referentiels/data/manifeste.json'));
  final matrice = MatriceDroits.depuisJson(json('../rbac/data/rbac.json'));
  final cas = ((json('test/vecteurs/ruban.json'))['cas'] as List).cast<Map>();

  for (final c in cas) {
    final role = '${c['role']}';
    // Un rôle que la maquette a extrait ARCHIVÉ et que la matrice porte désormais ACTIF (rôle RH, décision de la Direction du 24/11/2026, reporté de sa fiche de rôle par
    // `tools/baguidi/reporter-role-rouvert.mjs`) : le vecteur (ruban vide) ne vaut plus. Son ruban est mesuré sur la matrice : les écrans qu'elle lui ouvre, rien d'autre.
    if (c['archive'] == true && matrice.roleConnu(role) && !matrice.estArchive(role)) {
      test('ruban du rôle « $role » (archivé à la maquette, rouvert dans la matrice) = les écrans que la matrice lui ouvre', () {
        final ruban = manifeste.ruban(matrice, role, estMere: true);
        final ids = [for (final d in ruban) for (final r in d.rangees) ...r.ecrans.map((e) => e.id)];
        expect(ids, isNotEmpty, reason: 'un rôle actif sans ruban');
        for (final id in ids) {
          expect(matrice.peutVoir(role, id), isTrue, reason: id);
        }
        if (role == 'rh') {
          expect(ids, containsAll(['m10-personnel', 'm10-employe-profil', 'm11-calcul', 'dash-rh']));
          expect(ruban.map((d) => d.nom).toSet().difference({'RH', 'Administration', 'Pilotage', 'Logistique'}), isEmpty);
          expect(ids.where((id) => RegExp(r'^(m[1-689]|m12|m13|m14|cfg|mecef|mere|rls)-').hasMatch(id) && id != 'm7-besoins'), isEmpty);
        }
      });
      continue;
    }
    // ÉCART VOULU (Direction, 07/12/2026) : le rôle comptable est RÉGLÉ par décision (fiche `RBAC22`, reportée dans la matrice par `reporter-role-rouvert.mjs`) : son ruban
    // n'est plus celui de la maquette ; il est mesuré sur la matrice, sans les tableaux de la Direction, le coût par agent ni la rentabilité des groupes.
    if (role == 'comptable') {
      test('ruban du rôle « comptable » (réglé le 07/12/2026) = les écrans que la matrice lui ouvre, sans les quatre écrans retirés', () {
        final ids = [for (final d in manifeste.ruban(matrice, role, estMere: true)) for (final r in d.rangees) ...r.ecrans.map((e) => e.id)];
        expect(ids, isNotEmpty);
        for (final id in ids) {
          expect(matrice.peutVoir(role, id), isTrue, reason: id);
        }
        for (final id in const ['dash-da', 'dash-croise', 'm10-cout-agent', 'm12-rentabilite-groupes']) {
          expect(ids, isNot(contains(id)), reason: id);
        }
      });
      continue;
    }
    // ÉCART VOULU (Direction, 08/12/2026) : l'accueil gère les couvertures à « Assurés et cartes » (m9-assures, fiche RBAC16) : son ruban est celui de la maquette PLUS cet écran.
    if (role == 'reception') {
      test('ruban du rôle « reception » (08/12/2026) = N.tree(reception) de la maquette, plus « Assurés et cartes »', () {
        final attendu = [for (final d in (c['domaines'] as List)) for (final r in (d as Map)['rangees'] as List) ...((r as Map)['ecrans'] as List).cast<String>()];
        final ids = [for (final d in manifeste.ruban(matrice, role, estMere: true)) for (final r in d.rangees) ...r.ecrans.map((e) => e.id)];
        expect(ids.toSet(), {...attendu, 'm9-assures'});
      });
      continue;
    }
    test('ruban du rôle « $role » = N.tree($role) de la maquette', () {
      final attendu = [
        for (final d in (c['domaines'] as List))
          for (final r in (d as Map)['rangees'] as List)
            [
              '${d['domaine']}',
              '${(r as Map)['code']}',
              '${r['label']}',
              ...(r['ecrans'] as List).cast<String>()
            ],
      ];
      final obtenu = [
        for (final d in manifeste.ruban(matrice, role, estMere: true))
          for (final r in d.rangees)
            [d.nom, r.code, r.label, ...r.ecrans.map((e) => e.id)],
      ];
      expect(obtenu, attendu);
    });
    test('cartes de « Paramètres système » du rôle « $role » = N.treeParametres de la maquette (poste mère)', () {
      final attendu = [
        for (final d in (c['cartes'] as List))
          for (final r in (d as Map)['rangees'] as List)
            ['${d['domaine']}', '${(r as Map)['code']}', ...(r['ecrans'] as List).cast<String>()],
      ];
      final obtenu = [
        for (final d in manifeste.cartesParametres(matrice, role, estMere: true, domaines: {'Système', 'Poste mère', 'Relais en ligne'}))
          for (final r in d.rangees) [d.nom, r.code, ...r.ecrans.map((e) => e.id)],
      ];
      expect(obtenu, attendu);
    });
  }

  test(
      'un poste FILEUL n\'a jamais le domaine « Poste mère », même pour l\'administrateur',
      () {
    expect(manifeste.ruban(matrice, 'admin', estMere: true).map((d) => d.nom),
        contains('Poste mère'));
    expect(manifeste.ruban(matrice, 'admin', estMere: false).map((d) => d.nom),
        isNot(contains('Poste mère')));
  });

  test(
      '« Poste mère » ne s\'ouvre pas au caissier parce que le poste est la mère : les droits restent ceux de la matrice',
      () {
    expect(
        manifeste.ruban(matrice, 'caissier', estMere: true).map((d) => d.nom),
        isNot(contains('Poste mère')));
  });

  test('les 26 écrans complémentaires de la mère sont au manifeste (dont les deux écrans SMS, ADR-0009, la restauration de la clé et la reprise d’un poste, décision 12)', () {
    final mere =
        manifeste.tousLesEcrans.where((e) => e.id.startsWith('mere-')).toList();
    expect(mere.length, 26);
  });

  test('un rôle archivé n\'a aucun ruban', () {
    expect(manifeste.ruban(matrice, 'pharmacien', estMere: true), isEmpty);
  });
}

void testsAccueilEtRaccourcis() {
  final manifeste =
      Manifeste.depuisJson(json('../referentiels/data/manifeste.json'));
  final matrice = MatriceDroits.depuisJson(json('../rbac/data/rbac.json'));
  test(
      'l\'accueil d\'un rôle est un écran qu\'il VOIT (sinon la page d\'ouverture serait fermée)',
      () {
    for (final r in [
      'admin',
      'direction',
      'medecin',
      'caissier',
      'reception',
      'comptable',
      'stock',
      'laborantin'
    ]) {
      final h = matrice.accueil(r);
      expect(h, isNotNull, reason: r);
      expect(matrice.peutVoir(r, h!), isTrue, reason: '$r → $h');
    }
  });
  test(
      'raccourcis permanents : Patients, Consultations, Pharmacie, Facturation — seulement ceux dont le module est visible',
      () {
    final admin =
        manifeste.raccourcis(manifeste.ruban(matrice, 'admin', estMere: false));
    expect(admin.map((r) => r.court),
        ['Patients', 'Consultations', 'Pharmacie', 'Facturation']);
    final caissier = manifeste
        .raccourcis(manifeste.ruban(matrice, 'caissier', estMere: false));
    expect(caissier.map((r) => r.court), isNot(contains('Consultations')));
  });
}
