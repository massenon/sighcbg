import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart' as d;
import 'package:sigh_sync/sigh_sync.dart';
// ignore: implementation_imports
import 'package:sigh_sync/src/mere.dart' show Appareil;

import 'aide_nettoyage.dart';

/// AN (Direction, 23/11/2026) : identité commune par le contenu (budgets, biens, couvertures) et numéros attribués par la MÈRE, avec la VRAIE mère Dart.
void main() {
  late Directory tmp;
  late Mere mere;
  var n = 0;

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('an-mere');
    addTearDown(() => supprimerTemp(tmp));
    mere = await Mere.creer(ConfigMere(port: 19599, dbChemin: '${tmp.path}/mere.db', admin: 'secret-test', dossierSauvegardes: '${tmp.path}/sauvegardes'));
  });

  Future<Map<String, Object?>> op(Appareil a, String collection, String fiche, Map<String, Object?> champs, {String type = 'creer', Map<String, Object?> vu = const {}}) =>
      mere.traiter({'id': 'op${n++}', 'type': type, 'collection': collection, 'fiche': fiche, 'champs': champs, 'hlc': 1000 + n, 'vu': vu}, a);

  final budgetF1 = {'exercice': 2026, 'centreCout': 'lab', 'nature': 'Fonctionnement', 'prevu': 1000000, 'reference': 'BG-2026-PF1-001', 'statut': 'actif'};

  test('un budget créé sur un fileul reçoit son rang définitif de la mère, la provisoire est gardée ; le même budget d\'un second poste ne fait qu\'UNE fiche', () async {
    final id = d.identiteSyncGestion('budgets', budgetF1)!;
    final a = await op(Appareil('F1', 'fileul'), 'budgets', id, budgetF1);
    expect([a['numero'], a['champNumero']], ['BG-2026-001', 'reference']);
    final f = (await mere.lire('budgets', id))!.data;
    expect(f['reference'], 'BG-2026-001');
    expect(f['referenceProvisoire'], 'BG-2026-PF1-001');
    // Le second poste écrit le même budget (même identité), même prévu : fusion sans conflit, aucune seconde fiche, référence de la mère inchangée.
    final b = await op(Appareil('F2', 'fileul'), 'budgets', id, {...budgetF1, 'reference': 'BG-2026-PF2-001'});
    expect(b['statut'], anyOf('acceptee', 'fusionnee'));
    expect((b['conflits'] as List?) ?? const [], isEmpty);
    expect((await mere.lire('budgets', id))!.data['reference'], 'BG-2026-001');
    // Un autre budget reçoit le rang suivant.
    final autre = {...budgetF1, 'centreCout': 'pha', 'reference': 'BG-2026-PF2-002'};
    final c = await op(Appareil('F2', 'fileul'), 'budgets', d.identiteSyncGestion('budgets', autre)!, autre);
    expect(c['numero'], 'BG-2026-002');
  });

  test('montants différents pour le même budget : la première valeur est gardée, le conflit est nommé (champ, valeur gardée, valeur refusée)', () async {
    final id = d.identiteSyncGestion('budgets', budgetF1)!;
    await op(Appareil('F1', 'fileul'), 'budgets', id, budgetF1);
    final b = await op(Appareil('F2', 'fileul'), 'budgets', id, {...budgetF1, 'prevu': 2000000, 'reference': 'BG-2026-PF2-001'});
    expect(b['statut'], 'fusionnee');
    final conflits = (b['conflits'] as List).cast<Map>();
    expect([for (final c in conflits) c['champ']], ['prevu']);
    expect((await mere.lire('budgets', id))!.data['prevu'], 1000000, reason: 'la première valeur est gardée');
    final lignes = await mere.base.select("SELECT champ, a, b FROM conflits WHERE collection='budgets' AND fiche=?", [id]);
    expect(lignes.length, 1);
    expect(lignes.first['champ'], 'prevu');
    expect('${lignes.first['a']}', '1000000');
    expect('${lignes.first['b']}', '2000000');
  });

  test('un bien : IM-NNN par la mère (série sans année), au-dessus du plus grand rang définitif', () async {
    final bien = {'designation': 'Autoclave', 'dateAcquisition': '2025-03-01', 'valeurAcquisition': 1500000, 'reference': 'IM-PF1-001', 'statut': 'actif'};
    await op(Appareil('F0', 'fileul'), 'immobilisations', 'IMM-ancien', {...bien, 'designation': 'Lit', 'reference': 'IM-007'});
    final a = await op(Appareil('F1', 'fileul'), 'immobilisations', d.identiteSyncGestion('immobilisations', bien)!, bien);
    expect(a['numero'], 'IM-008');
    expect(a['champNumero'], 'reference');
  });

  test('l\'action d\'un plan de travail qui désigne le budget par sa référence provisoire est traduite à la définitive', () async {
    final id = d.identiteSyncGestion('budgets', budgetF1)!;
    await op(Appareil('F1', 'fileul'), 'budgets', id, budgetF1);
    final act = await op(Appareil('F1', 'fileul'), d.ptaCollectionActions, 'F1-PTA1', {'exercice': 2026, 'action': 'Audit', 'budgetReference': 'BG-2026-PF1-001', 'statut': 'actif'});
    expect(act['statut'], anyOf('acceptee', 'fusionnee'), reason: '${act['motif'] ?? ''}');
    expect((await mere.lire(d.ptaCollectionActions, 'F1-PTA1'))!.data['budgetReference'], 'BG-2026-001');
  });
}
