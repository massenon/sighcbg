// MODULE RH, lot 6 (Direction, 24/11/2026) : la VRAIE mère et le module RH. Les affectations quittent la configuration (famille A, règles du domaine), lignes de rémunération et grille restent R ;
// le MÊME filtrage (`tirerPour`) sert le réseau local (`/sync/pull`) et le relais (tranches chiffrées) : un poste fileul reçoit tout, un téléphone rien. Données fictives.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_sync/sigh_sync.dart';
import 'package:sigh_sync/src/mere.dart' show Appareil, familles, collectionsConfigurationPoste;
import 'package:test/test.dart';

void main() {
  late Mere mere;
  late Directory dir;
  final mereApp = Appareil('MERE', 'mere');
  final fileul = Appareil('F1', 'fileul');
  final mobile = Appareil('T1', 'mobile');
  var n = 0;

  Future<Map<String, Object?>> op(Appareil app, String type, String c, String fiche, Map<String, Object?> champs) =>
      mere.traiter({'id': 'op${n++}', 'type': type, 'collection': c, 'fiche': fiche, 'champs': champs, 'hlc': 1000 + n}, app);

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('rh-mere');
    mere = await Mere.creer(ConfigMere(port: 0, dbChemin: '${dir.path}/mere.db', admin: 'secret-test', dossierSauvegardes: '${dir.path}/s'));
    for (final (uuid, role) in [('F1', 'fileul'), ('T1', 'mobile')]) {
      await mere.base.exec('INSERT INTO appareils(uuid,etiquette,role,etat) VALUES(?,?,?,?)', [uuid, uuid, role, 'actif']);
    }
  });
  tearDown(() async {
    try {
      dir.deleteSync(recursive: true);
    } catch (_) {}
  });

  test('familles : affectations en A (hors configuration), lignes et grille en R', () {
    expect(familles[colAffectations], 'A');
    expect(collectionsConfigurationPoste, isNot(contains(colAffectations)));
    for (final c in rhCollectionsDeposees) {
      expect(familles[c], 'R', reason: c);
    }
  });

  test('un fileul écrit une affectation (rôle d’origine du geste) ; une ligne de rémunération reste refusée (la mère seule l’écrit)', () async {
    final id = rhIdAffectationContenu('AG1', 'PO1', '2026-11-01', 'principale');
    final r = await op(fileul, 'creer', colAffectations, id,
        {'id': id, 'lignee': id, 'version': 1, 'agentId': 'AG1', 'posteId': 'PO1', 'debut': '2026-11-01', 'type': 'principale', 'motif': 'embauche', 'roleAuteur': 'rh'});
    expect(r['statut'], 'acceptee', reason: '$r');
    final f = await mere.lire(colAffectations, id);
    expect(f!.data.containsKey('roleAuteur'), isFalse, reason: 'le rôle déclaré n’est jamais gardé');
    final l = await op(fileul, 'creer', colLignesRemuneration, 'F1-REM00001', {'agentId': 'AG1', 'nouveauMontant': 1});
    expect(l['statut'], 'refusee');
    expect(l['code'], 'droit_refuse');
    final t = await op(mobile, 'creer', colAffectations, 'X', {'agentId': 'AG1', 'roleAuteur': 'rh'});
    expect(t['statut'], 'refusee', reason: 'un téléphone n’écrit jamais une affectation');
    final s = await op(fileul, 'creer', colAffectations, 'Y', {'id': 'Y', 'version': 1, 'agentId': 'AG1', 'posteId': 'PO1', 'debut': '2026-11-01', 'type': 'interim', 'roleAuteur': 'infirmier'});
    expect(s['code'], rhCodeDroitAffectation);
    expect(await mere.lire(colAffectations, 'Y'), isNull, reason: 'rien n’est écrit');
  });

  test('le MÊME filtrage pour les deux chemins : le fileul reçoit affectations, lignes et grille ; le téléphone rien', () async {
    final id = rhIdAffectationContenu('AG1', 'PO1', '2026-11-01', 'principale');
    await op(mereApp, 'creer', colAffectations, id, {'id': id, 'lignee': id, 'version': 1, 'agentId': 'AG1', 'posteId': 'PO1', 'debut': '2026-11-01', 'type': 'principale', 'motif': 'm'});
    await op(mereApp, 'creer', colLignesRemuneration, 'M-REM00001', {'agentId': 'AG1', 'nouveauMontant': 150000, 'statut': 'proposee'});
    await op(mereApp, 'creer', colGrillesSalariales, 'M-GRS00001', {'dateEffet': '2027-01-01', 'statut': 'actif'});
    Set<String> collections(Map<String, Object?> page) => {for (final o in (page['ops'] as List)) '${(o as Map)['collection']}'};
    for (final viaRelais in [false, true]) {
      final pf = await mere.tirerPour(fileul, 0, 500, viaRelais: viaRelais);
      expect(collections(pf), containsAll([colAffectations, colLignesRemuneration, colGrillesSalariales]), reason: 'fileul, relais=$viaRelais');
      final pm = await mere.tirerPour(mobile, 0, 500, viaRelais: viaRelais);
      expect(collections(pm).intersection({colAffectations, colLignesRemuneration, colGrillesSalariales}), isEmpty, reason: 'téléphone, relais=$viaRelais');
      expect(jsonEncode(pm), isNot(contains('150000')));
    }
  });
}
