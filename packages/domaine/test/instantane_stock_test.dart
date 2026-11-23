import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import '../tool/src/assistant_mesure.dart';

/// L'instantané daté du stock (décision AC du 23/11/2026) : construit, choisi (le plus proche ANTÉRIEUR OU ÉGAL), lu par l'assistant qui dit la date RÉELLE ; « non calculable » avant le premier.
Map<String, Object?> _json(String chemin) => (jsonDecode(File(chemin).readAsStringSync()) as Map).cast<String, Object?>();

void main() {
  final rbac = _json('../rbac/data/rbac.json');
  final manifeste = Manifeste.depuisJson(_json('../referentiels/data/manifeste.json'));
  final magasin = _json('test/vecteurs/assistant_magasin_agents.json');
  final a = AssistantAst();

  ContexteAst cx(String role, Map<String, List<Map<String, Object?>>> en) {
    final base = contexteMesure(magasin, rbac, manifeste, role);
    return ContexteAst(
        role: role,
        lire: (n) => en[n] ?? base.lire(n),
        peutVoirEcran: base.peutVoirEcran,
        sensibles: base.sensibles,
        maintenant: base.maintenant,
        session: base.session,
        libelleEcran: base.libelleEcran,
        matrice: base.matrice);
  }

  String tout(ReponseAst r) => [r.titre, ...r.lignes].join(' | ');

  Map<String, Object?> inst(String jour, num total, {num gros = 0, num detail = 0, num lot = 0}) => construireInstantaneStock(
        produits: [
          {'id': 'A1', 'stock': total, 'stockGros': gros, 'stockDetail': detail, 'statut': 'actif'},
          {'id': 'A2', 'stock': 7, 'stockGros': 7, 'stockDetail': 0, 'statut': 'archive'},
        ],
        lots: [
          {'id': 'L1', 'produitId': 'A1', 'numeroLot': 'LOT-A', 'quantiteRestante': lot, 'statut': 'actif'}
        ],
        jour: jour,
        figeLe: DateTime.utc(int.parse(jour.substring(0, 4)), int.parse(jour.substring(5, 7)), int.parse(jour.substring(8, 10)), 22, 0),
      );

  group('construction et choix', () {
    test('la fiche porte une ligne par article actif et par lot, l’identifiant du jour et l’instant du figement', () {
      final i = inst('2026-11-20', 40, gros: 30, detail: 10, lot: 40);
      expect(i['id'], '2026-11-20');
      expect(i['figeLe'], '2026-11-20T22:00:00.000Z');
      expect(i['nbArticles'], 1, reason: 'l’article archivé n’y figure pas');
      expect(i['articles'], [['A1', 40, 30, 10]]);
      expect(i['lots'], [['L1', 'A1', 'LOT-A', 40]]);
      expect(idInstantaneStock('2026-11-20'), i['id']);
    });

    test('le plus proche ANTÉRIEUR ou égal ; avant le premier : rien ; une fiche archivée ou à date illisible est ignorée', () {
      final l = [inst('2026-11-10', 10), inst('2026-11-15', 15), inst('2026-11-20', 20), {...inst('2026-11-18', 18), 'statut': 'archive'}, {'id': 'X', 'date': 'illisible'}];
      expect(instantaneStockLePlusProche(l, '2026-11-15')!['date'], '2026-11-15', reason: 'égal');
      expect(instantaneStockLePlusProche(l, '2026-11-19')!['date'], '2026-11-15', reason: 'antérieur le plus proche (le 18 est archivé)');
      expect(instantaneStockLePlusProche(l, '2026-12-31')!['date'], '2026-11-20');
      expect(instantaneStockLePlusProche(l, '2026-11-09'), isNull, reason: 'avant le premier instantané : non calculable');
      expect(instantaneStockLePlusProche(const [], '2026-11-20'), isNull);
      expect(instantaneStockPremierJour(l), '2026-11-10');
      expect(instantaneStockPremierJour(const []), isNull);
    });

    test('la lecture d’un article : total, gros, détail et lots ; un article absent de l’instantané est dit absent, jamais zéro', () {
      final s = stockDansInstantane(inst('2026-11-20', 40, gros: 30, detail: 10, lot: 40), 'A1')!;
      expect([s.total, s.gros, s.detail, s.jour], [40, 30, 10, '2026-11-20']);
      expect(s.lots.single['numeroLot'], 'LOT-A');
      expect(stockDansInstantane(inst('2026-11-20', 40), 'A9'), isNull);
    });

    test('quand figer : à l’heure réglée ou après, une fois par jour ; jamais avant', () {
      final l = [inst('2026-11-22', 1)];
      expect(instantaneStockDu(l, DateTime(2026, 11, 23, 22, 59), 23), isFalse);
      expect(instantaneStockDu(l, DateTime(2026, 11, 23, 23, 0), 23), isTrue);
      expect(instantaneStockDu(l, DateTime(2026, 11, 23, 23, 30), 23), isTrue, reason: 'la mère allumée tard le fait à son démarrage');
      expect(instantaneStockDu([...l, inst('2026-11-23', 2)], DateTime(2026, 11, 23, 23, 30), 23), isFalse, reason: 'un seul instantané par jour, jamais réécrit');
      expect(instantaneStockDu(const [], DateTime(2026, 11, 23, 6), 5), isTrue);
    });

    test('l’heure du figement est un réglage : 23 h par défaut, bornée de 0 à 23', () {
      expect(seuilEntierA(const [], cleInstantaneStockHeure, '2026-11-23'), 23);
      expect(definitionDeParametre(cleInstantaneStockHeure)!.min, 0);
      expect(definitionDeParametre(cleInstantaneStockHeure)!.max, 23);
    });
  });

  group('l’assistant lit l’instantané', () {
    // « fin du mois dernier » = 31/10/2026 à la date de référence du magasin d’essai.
    const q = 'Combien il y avait d’EXEMPLE/Article à la fin du mois dernier ?';

    test('un instantané du jour même : l’état exact, sa date dite', () {
      final r = a.repondre(q, cx('caissier', {'instantanesStock': [inst('2026-10-31', 33, gros: 20, detail: 13, lot: 33)]}));
      expect(r.statut, 'reponse');
      expect(r.titre, contains('33 en stock au 31/10/2026 (instantané)'));
      expect(tout(r), contains('Instantané du 31/10/2026'));
      expect(tout(r), contains('Magasin (gros) : 20 ; détail : 13'));
      expect(tout(r), contains('LOT-A (33)'));
    });

    test('l’instantané le plus proche AVANT la date : sa date RÉELLE est dite, jamais celle de la question', () {
      final r = a.repondre(q, cx('caissier', {'instantanesStock': [inst('2026-10-27', 29, gros: 20, detail: 9), inst('2026-11-05', 99)]}));
      expect(r.titre, contains('29 en stock au 27/10/2026 (instantané)'));
      expect(tout(r), contains('plus proche AVANT le 31/10/2026'));
      expect(tout(r), contains('Ce n’est pas l’état du 31/10/2026 lui-même'));
      expect(tout(r), isNot(contains('99')), reason: 'l’instantané postérieur n’est pas lu');
    });

    test('avant le premier instantané, sans reconstitution possible : « non calculable », dite avec la date du premier', () {
      final mouvementIllisible = {'id': 'M9', 'produitId': 'A1', 'type': 'sortie', 'quantite': 3, 'date': ''};
      final r = a.repondre(q, cx('caissier', {'instantanesStock': [inst('2026-11-10', 10)], 'mouvements': [mouvementIllisible]}));
      expect(r.statut, 'non_calculable');
      expect(tout(r), contains('précède le premier instantané du stock (10/11/2026)'));
      final aucun = a.repondre(q, cx('caissier', {'instantanesStock': const [], 'mouvements': [mouvementIllisible]}));
      expect(aucun.statut, 'non_calculable');
      expect(tout(aucun), contains('Aucun instantané du stock n’a encore été figé'));
    });

    test('un article absent de l’instantané le plus proche est « non calculable » en le disant, pas zéro', () {
      final i = construireInstantaneStock(produits: [{'id': 'A9', 'stock': 1, 'statut': 'actif'}], lots: const [], jour: '2026-10-30', figeLe: DateTime.utc(2026, 10, 30, 22));
      final r = a.repondre(q, cx('caissier', {'instantanesStock': [i]}));
      expect(r.statut, 'non_calculable');
      expect(tout(r), contains('ne contient pas cet article'));
    });
  });
}
