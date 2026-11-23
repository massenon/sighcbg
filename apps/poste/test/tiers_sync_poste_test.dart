import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart' as d;
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/service_droits.dart';
import 'package:sigh_poste/donnees/tiers_poste.dart';
import 'package:sigh_poste/sync/pont_activite.dart';
import 'package:sigh_poste/sync/transcription_mobile.dart' show PieceSync;
import 'package:sigh_sync/sigh_sync.dart';
// ignore: implementation_imports
import 'package:sigh_sync/src/mere.dart' show Appareil;

import 'aide_nettoyage.dart';
import 'm9_aide.dart' show magasin;

/// LES FACTURES À UN TIERS À TRAVERS LES POSTES (BE 4, 7, 8, 12 ; 23/11/2026) contre la VRAIE mère Dart : un fileul émet SA pièce hors ligne sous un numéro PROVISOIRE ; la mère lui donne le rang
/// DÉFINITIF (deux fileuls ne forment jamais le même numéro) et chaque poste le lit ; la fiche du tiers, le règlement et le lettrage voyagent ; une pièce émise ne se réécrit pas ; l'avoir d'un tiers
/// (collection `avoirs`) ne part jamais vers un téléphone. Données fictives.
typedef M = Map<String, Object?>;

class _Liaison {
  _Liaison(this.mere);
  final Mere mere;
  int n = 0;
}

class _Transport implements TransportPont {
  _Transport(this.l, this.app);
  final _Liaison l;
  final Appareil app;
  @override
  Future<List<PieceSync>> liste(String c) async {
    final rows = await l.mere.base.select('SELECT id,data,archive FROM fiches WHERE collection=?', [c]);
    return [for (final r in rows) PieceSync('${r['id']}', (jsonDecode(r['data'] as String) as Map).cast<String, Object?>(), archive: (r['archive'] as int) != 0)];
  }

  @override
  Future<void> ecrire(String c, String fiche, {required bool existe, required Map<String, Object?> champs}) async {
    final f = await l.mere.lire(c, fiche);
    final vu = <String, Object?>{for (final k in champs.keys) if (f != null && f.fieldseq[k] != null) k: f.fieldseq[k]};
    final r = await l.mere.traiter({'id': 'op${l.n++}', 'type': existe ? 'modifier' : 'creer', 'collection': c, 'fiche': fiche, 'champs': jsonDecode(jsonEncode(champs)), 'hlc': 1000 + l.n, 'vu': vu}, app);
    if (r['statut'] == 'refusee') throw StateError('${r['code']} : ${r['motif']}');
  }

  @override
  Future<void> restaurer(String collection, String fiche) async => throw StateError('non porté');
}

void main() {
  final jour = DateTime(2031, 3, 10, 9);

  Magasin poste(String etiquette, {required bool fileul}) {
    final jeu = magasin();
    final m = Magasin({
      'factures': <M>[
        for (final (i, patient) in [('1', 'Patient Un'), ('2', 'Patient Deux')])
          {
            'id': '$etiquette-FAC$i',
            'numero': '$etiquette-FN-0000$i',
            'patientId': 'PAT$i',
            'patient': patient,
            'statut': 'actif',
            'lignes': [
              {'id': 'L1', 'designation': 'Soins', 'montant': 10000, 'partAssureur': 0, 'partPatient': 10000}
            ],
            'partPatient': 10000,
          }
      ],
      'situationsAib': [for (final s in jeu.collection('situationsAib').toutes) {...s}],
      'baremeAib': [for (final b in jeu.collection('baremeAib').toutes) {...b}],
      for (final n in ['facturesMere', d.colFacturesTiers, d.colTiersPayeurs, d.colReglementsTiers, d.colLettragesTiers, 'avoirs', 'ecritures', 'modulesActifs', 'rbac', 'utilisateurs', 'postes', 'notifications', 'audit']) n: <M>[],
    }, 'POSTE')
      ..horloge = (() => jour)
      ..etiquettePoste = etiquette;
    ServiceDroits.de(m).fileulRattache = () => fileul;
    return m;
  }

  TiersPoste tp(Magasin m, String role) => TiersPoste(m, role: role, horloge: () => jour, auteur: 'Test');

  test('deux fileuls émettent hors ligne : rang provisoire, puis rang DÉFINITIF de la mère, lu par tous ; tiers, règlement, lettrage partout ; pièce émise non réécrite', () async {
    final dir = Directory.systemTemp.createTempSync('tiers-pont');
    addTearDown(() => supprimerTemp(dir));
    final mere = await Mere.creer(ConfigMere(port: 19598, dbChemin: '${dir.path}/mere.db', admin: 'secret-test', dossierSauvegardes: '${dir.path}/sauvegardes'));
    final liaison = _Liaison(mere);
    final f1 = poste('F1', fileul: true), f2 = poste('F2', fileul: true), mm = poste('M', fileul: false);
    final p1 = PontActivite(f1, _Transport(liaison, Appareil('F1', 'fileul')), etiquette: 'F1', enLectureSeule: collectionsDeLaMereSeule, reservesAuMere: true);
    final p2 = PontActivite(f2, _Transport(liaison, Appareil('F2', 'fileul')), etiquette: 'F2', enLectureSeule: collectionsDeLaMereSeule, reservesAuMere: true);
    final pm = PontActivite(mm, _Transport(liaison, Appareil('mere', 'mere')), etiquette: 'M');
    Future<void> tour() async {
      for (var i = 0; i < 3; i++) {
        for (final p in [p1, p2, pm]) {
          await p.cycle();
        }
      }
    }

    // Le tiers est créé sur la mère ; les fileuls le lisent.
    final t = tp(mm, 'admin').creerTiers({'nom': 'Entreprise fictive SARL', 'ifu': '1201555000123', 'type': 'entreprise', 'delaiPaiementJours': 30, 'dateEffet': '2031-01-01'});
    expect(t['ok'], isTrue, reason: '$t');
    expect(t['fiche'], isNotNull);
    await tour();
    for (final m in [f1, f2]) {
      expect(m.collection(d.colTiersPayeurs).toutes.single['code'], 'TP-001', reason: 'la fiche du tiers voyage');
    }

    // Chaque fileul émet SA pièce (hors ligne, sans mère).
    String emettre(Magasin m, String patientFac) {
      final p = tp(m, 'caissier').proposer({
        'tiersCode': 'TP-001',
        'lignes': [
          {'factureId': patientFac, 'ligneId': 'L1', 'montant': 10000}
        ]
      });
      expect(p['ok'], isTrue, reason: '$p');
      expect(tp(m, 'comptable').deciderAib(p['id'], {'appliquer': false, 'motif': 'Exonéré'})['ok'], isTrue);
      final e = tp(m, 'caissier').emettre(p['id']);
      expect(e['ok'], isTrue, reason: '$e');
      expect(e['numero'], matches(RegExp(r'^FT-2031-PROV-F[12]-0001$')), reason: 'rang provisoire du poste');
      return '${p['id']}';
    }

    final id1 = emettre(f1, 'F1-FAC1');
    final id2 = emettre(f2, 'F2-FAC2');
    await tour();
    final n1 = (await mere.lire(d.colFacturesTiers, id1))!.data['numero'], n2 = (await mere.lire(d.colFacturesTiers, id2))!.data['numero'];
    expect({n1, n2}, {'FT-2031-00001', 'FT-2031-00002'}, reason: 'la mère donne deux rangs DÉFINITIFS distincts');
    // Chaque poste lit les DEUX pièces sous leur numéro définitif, y compris celui qui l'avait émise provisoirement.
    for (final m in [f1, f2, mm]) {
      final numeros = {for (final f in m.collection(d.colFacturesTiers).toutes) '${f['numero']}'};
      expect(numeros, {'FT-2031-00001', 'FT-2031-00002'}, reason: 'plus aucun numéro provisoire');
    }
    expect(f1.collection(d.colFacturesTiers).parId(id1)!['numero'], n1);

    // Règlement et lettrage écrits par la mère, lus par les fileuls ; la créance des postes est la même.
    final r = tp(mm, 'comptable').reglement({'tiersCode': 'TP-001', 'montant': 10000, 'referencePaiement': 'VIR-9', 'mode': 'virement'});
    expect(r['ok'], isTrue, reason: '$r');
    final l = tp(mm, 'comptable').lettrer(r['id'], [
      {'factureTiersId': id1, 'montant': 10000}
    ]);
    expect(l['ok'], isTrue, reason: '$l');
    await tour();
    for (final m in [f1, f2, mm]) {
      expect(tp(m, 'comptable').creances()['total'], 10000, reason: 'une pièce lettrée (10 000), l\'autre due (10 000)');
    }
    // Les patients : la part du patient a été réduite sur le poste émetteur.
    expect(f1.collection('factures').parId('F1-FAC1')!['partPatient'], 0);
    // Une pièce émise ne se réécrit pas, d'aucun poste.
    expect(() => f1.collection(d.colFacturesTiers).mettreAJour(id1, {'base': 1}), throwsA(isA<EcritureRefusee>()));
  });

  test('BE 12 : la collection `avoirs` entière ne part jamais vers un téléphone (l\'avoir d\'un tiers y est écrit) ; le banc Node le dit aussi', () {
    final js = File('../../packages/sync/banc/mere.js').readAsStringSync();
    final jamais = RegExp(r'const MOBILE_JAMAIS = \[([^\]]*)\]').firstMatch(js)!.group(1)!;
    expect(jamais, contains("'avoirs'"));
    final dart = File('../../packages/sync_dart/lib/src/mere.dart').readAsStringSync();
    expect(dart, contains("{...facturesTiersCollectionsSync, 'avoirs'}"));
  });
}
