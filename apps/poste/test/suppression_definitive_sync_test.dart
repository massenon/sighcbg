import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/sync/pont_activite.dart';

import 'archivage_sync_test.dart' show Journal, TransportFictif, poste, tour;

/// LA SUPPRESSION DÉFINITIVE VOYAGE (Direction, 29/11/2026) : la pierre tombale d'une fiche supprimée sur un poste arrive aux autres postes et à la mère par la synchronisation habituelle ; les données
/// sont effacées partout, la fiche n'est vue nulle part, et aucun poste ne la renvoie ensuite à la mère (elle ne ressuscite pas).
void main() {
  test('trois postes : la suppression d’une fiche archivée efface ses données partout, sans résurrection', () async {
    final j = Journal();
    final ma = poste(), mb = poste(), mm = poste();
    final pa = PontActivite(ma, TransportFictif(j), etiquette: 'A');
    final pb = PontActivite(mb, TransportFictif(j), etiquette: 'B');
    final pm = PontActivite(mm, TransportFictif(j), etiquette: 'M');

    ma.collection('patients').inserer({'nom': 'AGORO', 'telephone': '97000000', 'code': 'CBG/1/26', 'statut': 'actif'}, prefixe: 'PAT');
    ma.collection('patients').inserer({'nom': 'BELLO', 'code': 'CBG/2/26', 'statut': 'actif'}, prefixe: 'PAT');
    await tour([pa, pb, pm]);
    // Le pont préfixe l'identifiant de l'étiquette du poste (`A-PAT00001`) : on le lit après la première synchronisation.
    final id = '${ma.collection('patients').actives.firstWhere((f) => f['nom'] == 'AGORO')['id']}';
    for (final m in [mb, mm]) {
      expect(m.collection('patients').actives, hasLength(2), reason: 'les deux fiches sont partout');
    }

    // Archivée, puis supprimée définitivement sur le poste A.
    ma.collection('patients').archiver(id);
    await tour([pa, pb, pm]);
    expect(mb.collection('patients').archivees.map((f) => f['nom']), ['AGORO']);
    expect(ma.collection('patients').supprimerDefinitivement([id], motif: 'doublon', par: 'Admin', quand: DateTime.utc(2026, 11, 29)), 1);
    await tour([pa, pb, pm]);

    for (final m in [ma, mb, mm]) {
      final col = m.collection('patients');
      expect(col.toutes.map((f) => f['nom']), ['BELLO'], reason: 'la fiche supprimée n\'est vue nulle part');
      expect(col.archivees, isEmpty);
      final tombale = col.toutesAvecSupprimees.where((f) => f['statut'] == 'supprime').toList();
      expect(tombale, hasLength(1), reason: 'une seule pierre tombale par poste, aucune fiche ressuscitée');
      expect(col.toutesAvecSupprimees, hasLength(2), reason: 'la pierre tombale et la fiche restée active : aucun doublon');
      expect(tombale.first['statut'], 'supprime');
      expect(tombale.first['nom'], isNull, reason: 'les données sont effacées');
      expect(tombale.first['telephone'], isNull);
      expect(tombale.first['code'], isNull);
    }

    // Le journal partagé (la mère) porte, lui aussi, des champs effacés.
    final chezLaMere = j.fiches['patients']!.values.firstWhere((f) => f['statut'] == 'supprime');
    expect(chezLaMere['nom'], isNull);
    // Des tours de plus ne la ressuscitent pas.
    await tour([pa, pb, pm]);
    expect(mb.collection('patients').toutes.map((f) => f['nom']), ['BELLO']);
    expect(mb.collection('patients').toutesAvecSupprimees.where((f) => CollectionMagasin.estSupprimee(f)), hasLength(1));
  });
}
