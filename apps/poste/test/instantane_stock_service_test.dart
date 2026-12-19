import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/sync/pont_activite.dart' show collectionsActivite, collectionsDeLaMereSeule;
import 'package:sigh_poste/sync/service_instantanes_stock.dart';

/// Le lot du soir de la mère (décision AC du 23/11/2026) : l'instantané daté du stock est figé à l'heure réglée, une fois par jour, jamais réécrit, reçu par les fileuls et jamais écrit par eux.
void main() {
  Magasin magasinAvecStock(DateTime Function() horloge) {
    final m = Magasin()..horloge = horloge;
    m.collection('produits').ajouterSansJournal({'id': 'P1', 'designation': 'Article', 'stock': 40, 'stockGros': 30, 'stockDetail': 10, 'statut': 'actif'});
    m.collection('lots').ajouterSansJournal({'id': 'L1', 'produitId': 'P1', 'numeroLot': 'LOT-A', 'quantiteRestante': 40, 'statut': 'actif'});
    return m;
  }

  test('avant l\'heure réglée (23 h par défaut) rien n\'est figé ; à l\'heure, l\'instantané du jour est écrit avec les quantités du moment', () {
    var t = DateTime(2026, 11, 23, 22, 30);
    final m = magasinAvecStock(() => t);
    final s = ServiceInstantanesStock.de(m);
    expect(s.heure(), 23);
    expect(s.figerSiDu(), isNull);
    expect(m.collection(collectionInstantanesStock).toutes, isEmpty);
    t = DateTime(2026, 11, 23, 23, 5);
    final f = s.figerSiDu()!;
    expect(f['id'], '2026-11-23');
    expect(f['date'], '2026-11-23');
    expect(f['articles'], [['P1', 40, 30, 10]]);
    expect(f['lots'], [['L1', 'P1', 'LOT-A', 40]]);
    expect(m.collection(collectionInstantanesStock).toutes, hasLength(1));
  });

  test('un seul instantané par jour : le stock a bougé, le second passage n\'écrit rien et ne réécrit pas le premier', () {
    var t = DateTime(2026, 11, 23, 23, 5);
    final m = magasinAvecStock(() => t);
    final s = ServiceInstantanesStock.de(m);
    s.figerSiDu();
    m.collection('produits').mettreAJour('P1', {'stock': 10, 'stockGros': 10, 'stockDetail': 0});
    t = DateTime(2026, 11, 23, 23, 40);
    expect(s.figerSiDu(), isNull);
    expect(s.figer(t), isNull);
    final f = m.collection(collectionInstantanesStock).parId('2026-11-23')!;
    expect(f['articles'], [['P1', 40, 30, 10]], reason: 'l\'instantané garde l\'état du figement');
    // Le lendemain, un nouvel instantané.
    t = DateTime(2026, 11, 24, 23, 0);
    expect(s.figerSiDu()!['articles'], [['P1', 10, 10, 0]]);
    expect(m.collection(collectionInstantanesStock).toutes, hasLength(2));
  });

  test('un instantané figé ne se modifie pas (refus nommé) ; l\'archivage reste permis (RG-14)', () {
    final m = magasinAvecStock(() => DateTime(2026, 11, 23, 23, 5));
    ServiceInstantanesStock.de(m).figerSiDu();
    final col = m.collection(collectionInstantanesStock);
    expect(() => col.mettreAJour('2026-11-23', {'nbArticles': 99}), throwsA(isA<EcritureRefusee>().having((e) => e.motif, 'motif', contains('INSTANTANE_FIGE'))));
    expect(col.parId('2026-11-23')!['nbArticles'], 1);
    col.archiver('2026-11-23');
    expect(col.parId('2026-11-23')!['statut'], 'archive');
  });

  test('l\'heure est un réglage en base : une version datée à 18 h avance le figement', () {
    var t = DateTime(2026, 11, 23, 18, 30);
    final m = magasinAvecStock(() => t);
    m.collection(parCollectionParametres).ajouterSansJournal({'id': 'V1', 'cle': cleInstantaneStockHeure, 'valeur': 18, 'dateEffet': '2026-11-01', 'statut': 'actif', 'version': 1});
    final s = ServiceInstantanesStock.de(m);
    expect(s.heure(), 18);
    expect(s.figerSiDu(), isNotNull);
    // Hors bornes : le défaut.
    final m2 = magasinAvecStock(() => t);
    m2.collection(parCollectionParametres).ajouterSansJournal({'id': 'V1', 'cle': cleInstantaneStockHeure, 'valeur': 30, 'dateEffet': '2026-11-01', 'statut': 'actif', 'version': 1});
    expect(ServiceInstantanesStock.de(m2).heure(), 23);
  });

  test('la collection voyage : reçue par les fileuls (activité synchronisée), écrite par la mère seule', () {
    expect(collectionsActivite, contains(collectionInstantanesStock));
    expect(collectionsDeLaMereSeule, contains(collectionInstantanesStock));
  });
}
