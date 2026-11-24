import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// Statistiques RH (lot 5a) : les vecteurs `vecteurs/rh_statistiques.json` (petits jeux FICTIFS), le masquage des petits effectifs et ses garanties, les corrections C7, C8, C9.
typedef M = Map<String, Object?>;
M obj(Object? o) => (o as Map).cast<String, Object?>();
List<M> liste(Object? o) => [for (final x in (o as List)) obj(x)];

final cas = liste(jsonDecode(File('test/vecteurs/rh_statistiques.json').readAsStringSync()));

List<M>? fiches(Object? o) => o == null ? null : liste(o);

EntreeStatsRh entree(M e, {bool? droitRemuneration, String? service, int? seuil}) => EntreeStatsRh(
      personnel: fiches(e['personnel']) ?? const [],
      dateReference: e['dateReference'] as String,
      du: e['du'] as String,
      au: e['au'] as String,
      droitStatistiques: e['droitStatistiques'] as bool,
      droitRemuneration: droitRemuneration ?? (e['droitRemuneration'] as bool? ?? false),
      service: service ?? '',
      seuil: seuil ?? 5,
      affectations: fiches(e['affectations']),
      postes: fiches(e['postes']),
      remunerations: fiches(e['remunerations']),
      presences: fiches(e['presences']),
      conges: fiches(e['conges']),
      heuresSup: fiches(e['heuresSup']),
    );

/// Une cellule du résultat comme dans les vecteurs : un nombre, ou le code.
Object? lue(Object? v) => v;

void main() {
  group('vecteurs', () {
    for (final c in cas) {
      test(c['nom'] as String, () {
        final r = statsRhCalculer(entree(obj(c['entree'])));
        final a = obj(c['attendu']);
        final j = r.toJson();
        if (a['refus'] != null) {
          expect(r.ok, isFalse);
          expect(j['code'], a['refus']);
          expect((j['motif'] as String).isNotEmpty && (j['geste'] as String).isNotEmpty, isTrue, reason: 'un refus se nomme : code, motif, geste');
          expect(r.indicateurs, isEmpty);
          expect(r.blocs, isEmpty);
          return;
        }
        expect(r.ok, isTrue);
        for (final e in obj(a['indicateurs'] ?? {}).entries) {
          final i = r.indicateur(e.key);
          expect(i, isNotNull, reason: 'indicateur ${e.key}');
          expect(i!.valeur.toJson(), e.value, reason: 'indicateur ${e.key}');
        }
        for (final e in obj(a['manques'] ?? {}).entries) {
          expect(r.indicateur(e.key)!.manque, e.value, reason: 'donnée manquante de ${e.key}');
        }
        for (final e in obj(a['blocs'] ?? {}).entries) {
          final b = r.bloc(e.key);
          expect(b, isNotNull, reason: 'bloc ${e.key}');
          final att = obj(e.value);
          if (att['calculable'] != null) expect(b!.calculable, att['calculable'], reason: '${e.key} calculable');
          if (att['manque'] != null) expect(b!.manque, att['manque'], reason: '${e.key} : donnée manquante');
          if (att['colonnes'] != null) expect([for (final c in b!.colonnes) c.cle], att['colonnes'], reason: '${e.key} colonnes');
          for (final l in obj(att['lignes'] ?? {}).entries) {
            final ligne = b!.lignes.where((x) => x.cle == l.key).firstOrNull;
            expect(ligne, isNotNull, reason: '${e.key} : ligne ${l.key}');
            expect([for (final x in ligne!.cellules) x.toJson()], l.value, reason: '${e.key} / ${l.key}');
          }
        }
        for (final id in (a['absents'] as List? ?? const [])) {
          expect(r.bloc('$id'), isNull, reason: 'le bloc $id doit être ABSENT, pas à zéro');
          expect(jsonEncode(j).contains('"id":"$id"'), isFalse);
        }
        // Les pyramides : chaque cellule visible vaut la grille réelle, et aucune cellule masquée n'est restée visible.
        for (final cle in ['age', 'anciennete']) {
          final grille = a['_grille_$cle'];
          if (grille == null) continue;
          final b = r.bloc('pyramide_$cle')!;
          final g = [for (final l in (grille as List)) (l as List).cast<int>()];
          expect(b.lignes.length, g.length);
          for (var i = 0; i < g.length; i++) {
            for (var k = 0; k < g[i].length; k++) {
              final v = b.lignes[i].cellules[k];
              if (v.nombre != null) expect(v.nombre, g[i][k], reason: 'pyramide $cle $i,$k');
              if (g[i][k] > 0 && g[i][k] < 5) expect(v.masquee, isTrue, reason: 'pyramide $cle $i,$k : un petit effectif ne se montre jamais');
            }
          }
        }
        // RG-13 : le résultat ne porte ni nom ni identifiant d'agent.
        final texte = jsonEncode(j);
        expect(texte.contains('Agent fictif'), isFalse);
      });
    }
  });

  group('masquage des petits effectifs', () {
    /// La garantie : une cellule de 1 à seuil-1 est masquée ; une ligne (ou colonne d'un croisé) qui porte une cellule masquée a une somme masquée d'au moins le seuil, sauf si
    /// toutes ses cellules non nulles sont masquées (aucune voisine à masquer).
    void garantie(List<List<int>> m, int seuil) {
      final k = statRhMasquer(m, seuil);
      for (var i = 0; i < m.length; i++) {
        for (var j = 0; j < m[i].length; j++) {
          if (m[i][j] > 0 && m[i][j] < seuil) expect(k[i][j], isTrue, reason: '$m cellule $i,$j');
        }
      }
      void ligne(List<(int, int)> cs) {
        final masque = [for (final (i, j) in cs) if (k[i][j]) m[i][j]];
        if (masque.fold<int>(0, (a, b) => a + b) == 0) return;
        final somme = masque.fold<int>(0, (a, b) => a + b);
        final resteVisible = [for (final (i, j) in cs) if (!k[i][j] && m[i][j] > 0) 1];
        expect(somme >= seuil || resteVisible.isEmpty, isTrue, reason: '$m : somme masquée $somme');
      }

      for (var i = 0; i < m.length; i++) {
        ligne([for (var j = 0; j < m[i].length; j++) (i, j)]);
      }
      if (m.length > 1 && m.first.length > 1) {
        for (var j = 0; j < m.first.length; j++) {
          ligne([for (var i = 0; i < m.length; i++) (i, j)]);
        }
      }
    }

    test('répartitions et croisés tirés au hasard : jamais une soustraction ne retrouve un effectif sous le seuil', () {
      final hasard = Random(24112026);
      for (var n = 0; n < 400; n++) {
        final nl = 1 + hasard.nextInt(4), nc = 1 + hasard.nextInt(5);
        garantie([
          for (var i = 0; i < nl; i++) [for (var j = 0; j < nc; j++) hasard.nextInt(4) == 0 ? 0 : hasard.nextInt(14)]
        ], 5 + hasard.nextInt(3));
      }
    });

    test('un voisin est masqué par complément : [12, 3] devient [masqué, masqué] (le total 15 ne retrouve pas le 3)', () {
      expect(statRhMasquer([[12, 3]], 5)[0], [true, true]);
      expect(statRhMasquer([[30, 12, 3]], 5)[0], [false, true, true]);
      expect(statRhMasquer([[7, 3, 2]], 5)[0], [false, true, true], reason: '3 + 2 = 5 suffit : pas de complément');
    });

    test('un effectif nul ne désigne personne : visible dans une ligne d’au moins le seuil, masqué dans un petit groupe', () {
      expect(statRhMasquer([[9, 0]], 5)[0], [false, false]);
      expect(statRhMasquer([[3, 0]], 5)[0], [true, true]);
    });

    test('le seuil se lit en base et ne descend jamais sous 5', () {
      expect(statRhSeuil(null), 5);
      expect(statRhSeuil('3'), 5);
      expect(statRhSeuil(''), 5);
      expect(statRhSeuil('abc'), 5);
      expect(statRhSeuil(8), 8);
      expect(statRhSeuil('7'), 7);
      expect(statRhCleSeuil, 'rh.statistiques.seuilPetitEffectif');
      expect(statRhSeuil(null), ventSeuilPetitEffectif, reason: 'une seule constante, celle des ventilations');
    });

    test('un seuil plus haut masque davantage (réglable) ; un seuil plus bas que 5 est ramené à 5', () {
      final c = obj(cas.firstWhere((x) => (x['nom'] as String).startsWith('effectifs')));
      final e = obj(c['entree']);
      final haut = statsRhCalculer(entree(e, seuil: 8));
      expect(haut.bloc('effectif_service')!.lignes.first.cellules.first.masquee, isTrue, reason: '7 agents < 8');
      final bas = statsRhCalculer(entree(e, seuil: 2));
      expect(bas.seuil, 5);
      expect(bas.bloc('effectif_service')!.lignes.first.cellules.first.nombre, 7);
    });

    test('un effectif total sous le seuil est masqué lui aussi', () {
      final e = obj(obj(cas.first['entree']));
      final petit = statsRhCalculer(entree({...e, 'personnel': fiches(e['personnel'])!.take(3).toList()}));
      expect(petit.indicateur('effectif')!.valeur.masquee, isTrue);
      for (final b in petit.blocs.where((b) => b.calculable && b.lignes.isNotEmpty && !b.reserveRemuneration)) {
        for (final l in b.lignes) {
          expect(l.cellules.every((c) => c.nombre == null || c.nombre == 0), isTrue, reason: '${b.id} / ${l.cle} : aucune cellule de moins de 5 personnes');
        }
      }
    });

    test('filtre par service : un service de 3 agents est entièrement masqué', () {
      final e = obj(cas.first['entree']);
      final r = statsRhCalculer(entree(e, service: 'Admin'));
      expect(r.indicateur('effectif')!.valeur.masquee, isTrue);
      expect(r.bloc('effectif_service')!.lignes.every((l) => l.cellules.first.masquee), isTrue);
    });
  });

  group('non calculable, droits', () {
    test('une statistique sans sa donnée est « non calculable » et nomme la donnée, jamais zéro', () {
      final e = obj(cas.first['entree']);
      final r = statsRhCalculer(entree(e));
      expect(r.bloc('pyramide_age')!.calculable, isFalse);
      expect(r.bloc('pyramide_age')!.manque, 'date de naissance');
      expect(r.bloc('pyramide_age')!.lignes, isEmpty);
      expect(r.indicateur('mutations')!.valeur.calculable, isFalse);
      expect(r.indicateur('duree_moyenne_poste')!.manque, 'registre des affectations de poste');
      expect(r.bloc('absenteisme')!.manque, contains('pointages'));
      expect(r.bloc('heures_sup')!.calculable, isFalse);
      expect(r.bloc('vacance_service')!.calculable, isFalse);
    });

    test('sans le droit de rémunération, ni masse salariale ni salaire moyen : absents, même avec des salaires en fiche', () {
      final c = obj(cas.firstWhere((x) => (x['nom'] as String).startsWith('rémunération avec')));
      final sans = statsRhCalculer(entree(obj(c['entree']), droitRemuneration: false));
      expect(sans.bloc('masse_salariale'), isNull);
      expect(sans.bloc('salaire_categorie'), isNull);
      expect(sans.blocs.any((b) => b.reserveRemuneration), isFalse);
      final texte = jsonEncode(sans.toJson());
      expect(texte.contains('masse'), isFalse);
      expect(texte.contains('300000'), isFalse);
      final avec = statsRhCalculer(entree(obj(c['entree']), droitRemuneration: true));
      expect(avec.bloc('masse_salariale')!.reserveRemuneration, isTrue);
    });

    test('sans historique de rémunération, la masse reprend le salaire de la fiche et le dit', () {
      final r = statsRhCalculer(EntreeStatsRh(
        personnel: [
          for (var k = 0; k < 6; k++) {'id': 'Q$k', 'service': 'Soins', 'categorie': 'B', 'dateEmbauche': '2020-01-01', 'salaireBase': 100000}
        ],
        dateReference: '2026-11-24',
        du: '2026-11-01',
        au: '2026-11-30',
        droitStatistiques: true,
        droitRemuneration: true,
      ));
      expect(r.bloc('masse_salariale')!.lignes.single.cellules.map((c) => c.toJson()), [6, 600000]);
      expect(r.avertissements.any((a) => a.contains('Aucun historique de rémunération')), isTrue);
    });

    test('un agent archivé sans date de sortie n’est dans aucun effectif, et on le dit sans le nommer', () {
      final r = statsRhCalculer(EntreeStatsRh(
        personnel: [
          for (var k = 0; k < 5; k++) {'id': 'U$k', 'nom': 'Nom secret $k', 'service': 'Soins', 'dateEmbauche': '2020-01-01'},
          {'id': 'U9', 'nom': 'Nom secret 9', 'service': 'Soins', 'dateEmbauche': '2020-01-01', 'statut': 'archive'},
        ],
        dateReference: '2026-11-24',
        du: '2026-01-01',
        au: '2026-11-24',
        droitStatistiques: true,
      ));
      expect(r.indicateur('effectif')!.valeur.nombre, 5);
      expect(r.avertissements.single, startsWith('1 fiche(s) archivée(s)'));
      expect(jsonEncode(r.toJson()).contains('Nom secret'), isFalse);
    });

    test('l’ancienneté se compte en années révolues à l’anniversaire de la date (EX-14)', () {
      List<M> cinq(String embauche) => [
            for (var k = 0; k < 5; k++) {'id': 'V${embauche}_$k', 'service': 'Soins', 'dateEmbauche': embauche, 'dateNaissance': embauche}
          ];
      final r = statsRhCalculer(EntreeStatsRh(
        personnel: [...cinq('2025-11-25'), ...cinq('2025-11-24'), ...cinq('2016-11-24'), ...cinq('2016-11-25')],
        dateReference: '2026-11-24',
        du: '2026-01-01',
        au: '2026-11-24',
        droitStatistiques: true,
      ));
      final b = r.bloc('effectif_anciennete')!;
      // la veille de l'anniversaire : une année de moins
      expect({for (final l in b.lignes) l.cle: l.cellules.first.toJson()}, {'t0': 5, 't1': 5, 't2': 0, 't3': 5, 't4': 5});
    });

    test('tranches réglables en base : valeur illisible ou non croissante, la graine', () {
      final graineAge = [25, 35, 45, 55], graineAnc = [1, 3, 5, 10];
      expect(statRhBornes(null, const []), isEmpty);
      expect(statRhBornes(statRhBornesAgeSemence, graineAge), graineAge);
      expect(statRhBornes(statRhBornesAncienneteSemence, graineAnc), graineAnc);
      expect(statRhBornes('20,30,40', graineAge), [20, 30, 40]);
      expect(statRhBornes('40,30', graineAge), graineAge);
      expect(statRhBornes('x', graineAge), graineAge);
      expect(statRhBornes(null, graineAnc), graineAnc);
      expect(statRhBornes('1;2;5', graineAnc), [1, 2, 5]);
    });

    test('une date de référence ou une période invalide est un refus nommé', () {
      final base = EntreeStatsRh(personnel: const [], dateReference: '31/11/2026', du: '2026-01-01', au: '2026-11-24', droitStatistiques: true);
      expect(statsRhCalculer(base).toJson()['code'], 'DATE_REFERENCE_INVALIDE');
    });
  });

  group('corrections des écarts du PRD (C7, C8, C9)', () {
    final auj = DateTime(2026, 11, 24, 10);
    final personnel = <M>[
      {'id': 'a'},
      {'id': 'b'},
      {'id': 'c'},
    ];
    final evaluations = <M>[
      {'employeId': 'a', 'periode': 'Novembre 2026'},
      {'employeId': 'b', 'periode': 'Octobre 2026'},
      {'employeId': 'c', 'periode': 'Novembre 2026', 'statut': 'archive'},
    ];

    test('C7 — « Agents à évaluer » compte les agents sans évaluation du mois, pas l’effectif', () {
      final k = rhaKpiAgentsAEvaluer(personnel, evaluations, auj);
      expect(k.valeur, '2');
      expect(k.valeur, isNot('${personnel.length}'));
      final tous = rhaKpisDashboard(personnel, const [], auj, evaluations: evaluations);
      expect(tous.last.libelle, 'Agents à évaluer');
      expect(tous.last.valeur, '2');
    });

    test('C7 — sans registre des évaluations : « Non calculable », jamais l’effectif', () {
      expect(rhaKpiAgentsAEvaluer(personnel, null, auj).valeur, 'Non calculable');
      expect(rhaKpisDashboard(personnel, const [], auj).last.valeur, 'Non calculable');
    });

    test('C7 — « Évaluations du mois » (tableau de bord RH) compte les évaluations de la période', () {
      final d = tbaRh(personnel: personnel, planning: const [], auj: auj, evaluations: evaluations);
      expect(d.kpis[3].libelle, 'Évaluations du mois');
      expect(d.kpis[3].valeur, '1');
      expect(tbaRh(personnel: personnel, planning: const [], auj: auj).kpis[3].valeur, 'Non calculable');
    });

    test('C8 — l’indice de l’effectif ne porte plus « 44 agents » écrit en dur', () {
      for (final taille in [3, 44, 61]) {
        final d = tbaRh(personnel: [for (var k = 0; k < taille; k++) {'id': 'p$k'}], planning: const [], auj: auj, evaluations: const []);
        expect(d.kpis[0].valeur.replaceAll(RegExp(r'\s'), ''), '$taille');
        expect(d.kpis[0].indice, isNot(contains('44')));
        expect(d.kpis[0].indice, 'Organigramme de la clinique');
      }
    });

    test('C9 — le cube du Pilotage compte « Non renseigné » un agent sans sexe, jamais Masculin', () {
      final source = pilSourcesCroise.firstWhere((s) => s.code == 'personnel');
      final r = pilCroiser(
        source: source,
        donnees: PilDonneesCroise(auj: auj, personnel: [
          {'id': '1', 'sexe': 'F'},
          {'id': '2', 'sexe': 'M'},
          {'id': '3'},
          {'id': '4', 'sexe': ''},
        ]),
        lignes: 'sexe',
        mesure: 'nombre',
        periode: 'tout',
      );
      expect(r.table['Féminin']!['Total'], 1);
      expect(r.table['Masculin']!['Total'], 1, reason: 'seul l’agent de sexe M est Masculin');
      expect(r.table['Non renseigné']!['Total'], 2);
    });
  });
}
