import 'package:sigh_domaine/sigh_domaine.dart' show numeroFormate;
import 'package:sigh_sync/src/mere.dart';
import 'package:test/test.dart';

/// RACCORD DU 07/12/2026 : la MÈRE contrôle les numéros des bons de prise en charge du personnel (M10) et des factures à la compagnie venus d'un fileul, comme les codes de dossier :
/// un numéro DÉFINITIF doit appartenir à une plage réservée à CE poste et n'être porté par aucune autre pièce ; sinon, refus nommé et conflit consigné pour la synchronisation.
void main() {
  late Mere m;
  setUp(() async => m = await Mere.creer(ConfigMere(port: 0, dbChemin: ':memory:')));
  var n = 0;
  final f1 = Appareil('F1', 'fileul'), f2 = Appareil('F2', 'fileul');
  Map<String, Object?> op(String collection, String fiche, String type, Map<String, Object?> champs) =>
      {'id': 'op-${n++}', 'collection': collection, 'fiche': fiche, 'type': type, 'hlc': DateTime(2026, 12, 7).millisecondsSinceEpoch, 'champs': champs};
  String bon(int rang) => numeroFormate('rh.bons-personnel', date: '2026-12-07', rang: rang);
  String fm(int rang) => numeroFormate('assurances.factures-meres', date: '2026-12-07', rang: rang);
  Future<int> conflits(String code) async => (await m.base.select('SELECT 1 FROM conflits WHERE champ=?', [code])).length;

  test('bons M10 : dans la plage du poste, acceptés ; hors plage ou dans la plage d’un autre poste, refusés (numero_hors_plage) ; doublon refusé ; provisoire accepté', () async {
    final p1 = await m.allouerPlage('F1', 'bonsPersonnel', 5, 0, annee: 2026);
    final p2 = await m.allouerPlage('F2', 'bonsPersonnel', 5, 0, annee: 2026);
    final ok = await m.traiter(op('bonsPersonnel', 'B1', 'creer', {'numero': bon((p1['debut'] as int))}), f1);
    expect(ok['statut'], 'acceptee', reason: '$ok');
    final autre = await m.traiter(op('bonsPersonnel', 'B2', 'creer', {'numero': bon((p2['debut'] as int))}), f1);
    expect(autre['code'], 'numero_hors_plage', reason: 'rang de la plage du poste F2');
    final loin = await m.traiter(op('bonsPersonnel', 'B3', 'creer', {'numero': bon(900)}), f1);
    expect(loin['code'], 'numero_hors_plage');
    final dup = await m.traiter(op('bonsPersonnel', 'B4', 'creer', {'numero': bon((p1['debut'] as int))}), f1);
    expect(dup['code'], 'doublon_numero');
    final prov = await m.traiter(op('bonsPersonnel', 'B5', 'creer', {'numero': 'PEC-M10-2026-PROV-F1-K3F9-1'}), f1);
    expect(prov['statut'], 'acceptee');
    final f2ok = await m.traiter(op('bonsPersonnel', 'B6', 'creer', {'numero': bon((p2['debut'] as int))}), f2);
    expect(f2ok['statut'], 'acceptee');
    expect(await conflits('numero_hors_plage'), 2, reason: 'le conflit apparaît dans la synchronisation');
    expect(await conflits('doublon_numero'), 1);
  });

  test('factures à la compagnie : le numéro posé à la validation du brouillon (modifier) est contrôlé aussi ; la mère elle-même n’est pas contrainte', () async {
    final p = await m.allouerPlage('F1', 'facturesMere', 3, 0, annee: 2026);
    expect((await m.traiter(op('facturesMere', 'M1', 'creer', {'etat': 'brouillon'}), f1))['statut'], 'acceptee');
    final ko = await m.traiter(op('facturesMere', 'M1', 'modifier', {'numero': fm((p['fin'] as int) + 10)}), f1);
    expect(ko['code'], 'numero_hors_plage');
    final ok = await m.traiter(op('facturesMere', 'M1', 'modifier', {'numero': fm((p['debut'] as int))}), f1);
    expect(ok['statut'], 'acceptee', reason: '$ok');
    final mere = await m.traiter(op('facturesMere', 'M2', 'creer', {'numero': fm(500)}), Appareil('mere', 'mere'));
    expect(mere['statut'], 'acceptee');
  });
}
