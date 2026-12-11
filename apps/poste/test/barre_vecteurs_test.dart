// Les vecteurs de la barre supérieure, tirés de la maquette RÉELLE (`prototype_html/build/vecteurs-barre.js`, horloge figée au 16/08/2026 12:00) :
// moteur de notifications rôle par rôle, recherche globale, actions rapides. Le jeu de la sonde voyage avec les vecteurs.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show tarMigrer;
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/shell/centre_notifications.dart';
import 'package:sigh_poste/shell/recherche_globale.dart';

Map<String, Object?> m_(Object? x) => (x as Map).cast<String, Object?>();
List<Map<String, Object?>> l_(Object? x) => [for (final e in (x as List)) m_(e)];

final v = m_(jsonDecode(File('../../packages/domaine/test/vecteurs/barre.json').readAsStringSync()));
final donnees = DonneesNavigation.depuisDossier();
final horloge = DateTime.parse(v['horloge'] as String);

Magasin magasinDeLaSonde() {
  final jeu = m_(v['jeu']);
  final ref = m_(jsonDecode(File('test/fixtures/jeu_reference/referentiels.json').readAsStringSync()));
  // Le prix se lit au RÉFÉRENTIEL (lot T6) : le référentiel de ses prix EN VIGUEUR est la migration des actes et des analyses du jeu livré, sans changer un prix, puis les
  // propositions de la sonde.
  final migration = tarMigrer(actes: l_(jeu['actes']), grille: const [], analyses: l_(ref['analyses']));
  // Les compagnies d'assurance se lisent à la collection `assureurs` (la copie en dur a été supprimée, E4952) : la sonde de la maquette en portait une sans code : elle reçoit celle du jeu de référence.
  final assureurs = l_(jsonDecode(File('test/fixtures/jeu_reference/assureurs.json').readAsStringSync()));
  return Magasin({
    for (final e in jeu.entries) if (e.key != 'assureurs') e.key: l_(e.value),
    'assureurs': assureurs,
    'tarifs': migration.tarifs,
    'versionsTarif': [...migration.versions, ...((jeu['versionsTarif'] as List?) ?? const []).map((x) => (x as Map).cast<String, Object?>())],
  }, 'POSTE', ref);
}

void main() {
  final roles = [for (final r in (v['roles'] as List)) '$r'];

  // ÉCART DATÉ 23/11/2026 : la source `personnel_a_renseigner` (« Les choses à renseigner », décision de la Direction) n'existe pas dans la maquette ; elle est testée à part
  // (`personnel_a_renseigner_notif_test.dart`) et écartée de la comparaison.
  test('le moteur de notifications rend, rôle par rôle, la liste de la maquette (routage, regroupement au-delà de 3, ordre)', () {
    final m = magasinDeLaSonde();
    var lignes = 0;
    for (final r in roles) {
      final centre = CentreNotifications(magasin: m, donnees: () => donnees, role: () => r, horloge: () => horloge);
      final obtenu = [
        for (final n in centre.collecter().where((n) => n.categorie == 'metier' && n.source != 'personnel_a_renseigner'))
          {'source': n.source, 'domaine': n.domaine, 'priorite': n.priorite, 'titre': n.titre, 'detail': n.detail, 'lien': n.lien, 'groupe': n.groupe, 'nombre': n.nombre}
      ];
      final attendu = [
        for (final n in l_(m_(v['notifications'])[r]))
          {
            'source': n['source'],
            'domaine': n['domaine'],
            'priorite': n['priorite'],
            'titre': n['titre'],
            // ÉCART VOULU DATÉ 25/11/2026 (confirmation de la Direction, « Textes DAF et DA restants ») : « geste de la DAF » s'écrit « geste de la Direction ».
            'detail': n['detail'] is String ? (n['detail'] as String).replaceAll('La validation est un geste de la DAF.', 'La validation est un geste de la Direction.') : n['detail'],
            'lien': n['lien'],
            'groupe': n['groupe'],
            'nombre': n['nombre']
          }
      ];
      expect(obtenu, attendu, reason: 'notifications du rôle $r');
      lignes += attendu.length;
      centre.dispose();
    }
    expect(lignes, greaterThan(40), reason: 'la sonde doit couvrir des lignes de chaque source');
  });

  test('un seuil de regroupement : trois articles sous le seuil donnent UNE ligne, un seul reste nommé', () {
    final m = magasinDeLaSonde();
    final centre = CentreNotifications(magasin: m, donnees: () => donnees, role: () => 'stock', horloge: () => horloge);
    final stock = centre.collecter().where((n) => n.source == 'stock_seuil').toList();
    expect(stock.map((n) => n.nombre).toList()..sort(), [1, 3]);
    expect(stock.firstWhere((n) => n.groupe).titre, startsWith('3 article(s)'));
  });

  test('les actions rapides sont celles de la maquette, filtrées par les droits du rôle', () {
    for (final r in roles) {
      final attendu = [for (final a in l_(m_(v['actions'])[r])) a['ecran']];
      final obtenu = [
        for (final a in donnees.barre.actions)
          if (ecranOuvertAuRole(donnees, r, a.ecran)) a.ecran
      ];
      // Décision du 24/11/2026 : le rôle RH, rouvert dans la matrice, voit désormais deux actions rapides de la barre que la maquette (extraite avec le RH archivé) ne lui donnait pas.
      final avecRh = r == 'rh' ? [...attendu, 'm7-besoins', 'rapports-bibliotheque'] : attendu;
      // Décision du 08/12/2026 : l'accueil voit et édite « Assurés et cartes » (m9-assures) ; l'action rapide de la barre, rangée après les admissions, lui est donc ouverte.
      final avecAccueil = r == 'reception' && !avecRh.contains('m9-assures')
          ? [for (final e in avecRh) ...[e, if (e == 'm3-admissions') 'm9-assures']]
          : avecRh;
      expect(obtenu, avecAccueil, reason: 'actions du rôle $r');
    }
  });

  test('la recherche globale rend les mêmes groupes, les mêmes libellés, les mêmes cibles (écran et onglet) que la maquette', () {
    final m = magasinDeLaSonde();
    var requetes = 0, resultats = 0;
    for (final r in m_(v['recherche']).entries) {
      for (final q in m_(r.value).entries) {
        final brut = rechercheGlobale(requete: q.key, role: r.key, nav: donnees, magasin: m);
        final limiteAtteinte = brut.any((g) => g.groupe == 'Écrans' && g.resultats.length >= 12);
        final obtenu = [
          for (final g in brut)
            {
              'groupe': g.groupe,
              'resultats': [
                for (final x in g.resultats) {'label': x.label, 'detail': x.detail, 'icone': x.icone, 'ecran': x.ecran, 'onglet': x.onglet}
              ]
            }
        ];
        // Ouvertures en lecture du 16/11/2026, postérieures au vecteur : un résultat qui mène à un écran ouvert ce jour-là au rôle, et que le vecteur ne portait pas,
        // est retiré AVANT la comparaison — seulement quand c'est bien la matrice qui l'ouvre au rôle.
        final attenduJson = jsonEncode(q.value);
        for (final g in obtenu) {
          (g['resultats'] as List).removeWhere((x) {
            final e = '${(x as Map)['ecran']}';
            return _ouverts1611.contains(e) && donnees.matrice.droit(r.key, e).voir && !attenduJson.contains('"ecran":"$e"');
          });
        }
        // ÉCART VOULU (Direction, 24/11/2026) : la maquette tronquait les écrans aux six premiers dans l'ordre du manifeste (« fournisseur » ne retrouvait jamais l'écran « Fournisseurs »).
        // Le poste classe le libellé avant le module et en garde douze. Chaque écran du vecteur doit y être ; l'ordre et les écrans en plus (jusqu'à douze) sont libres. Deux familles de fiches
        // s'ajoutent (fournisseurs, prescripteurs) : retirées quand le vecteur ne les porte pas. Tout le reste (rubriques, patients, produits…) est comparé à l'identique.
        final attenduG = [for (final g in (q.value as List)) g as Map];
        final vecEcrans = [for (final g in attenduG) if (g['groupe'] == 'Écrans') ...(g['resultats'] as List)];
        final obtEcrans = [for (final g in obtenu) if (g['groupe'] == 'Écrans') g];
        if (obtEcrans.isNotEmpty) {
          final res = (obtEcrans.single['resultats'] as List).cast<Map>();
          // Au-delà de douze correspondances, le classement (libellé avant module) peut en laisser une du vecteur : la présence ne se vérifie que sous la limite.
          for (final x in limiteAtteinte ? const [] : vecEcrans) {
            expect(res.any((r) => r['ecran'] == (x as Map)['ecran']), isTrue, reason: 'écran « ${x['label']} » (${x['ecran']}) du vecteur absent parmi ${res.map((r) => r['label']).toList()} : recherche « ${q.key} » sous ${r.key}');
          }
          expect(res.length, lessThanOrEqualTo(12));
          obtEcrans.single['resultats'] = vecEcrans;
        }
        obtenu.removeWhere((g) => const ['Fournisseurs', 'Prescripteurs & exécutants'].contains(g['groupe']) && !attenduJson.contains('"groupe":"${g['groupe']}"'));
        obtenu.removeWhere((g) => (g['resultats'] as List).isEmpty && !attenduJson.contains('"groupe":"${g['groupe']}"'));
        expect(jsonDecode(jsonEncode(obtenu)), jsonDecode(jsonEncode(q.value)), reason: 'recherche « ${q.key} » sous ${r.key}');
        requetes++;
        resultats += obtenu.fold<int>(0, (a, g) => a + (g['resultats'] as List).length);
      }
    }
    expect(requetes, greaterThan(100));
    expect(resultats, greaterThan(100));
  });

  test('une requête de moins de deux caractères ne cherche rien', () {
    expect(rechercheGlobale(requete: 'p', role: 'admin', nav: donnees, magasin: magasinDeLaSonde()), isEmpty);
  });
}

/// Écrans ouverts en LECTURE par la décision du 16/11/2026 (planning, tarifs, stock, plan des lits, activité et ventes).
const _ouverts1611 = {'m10-planning', 'cfg-tarifs', 'cfg-catalogue', 'm6-stock-detail', 'm6-lots', 'm3-plan-lits', 'm2-stats-consultations', 'm3-stats-hospitalisations', 'm6-point-ventes'};
