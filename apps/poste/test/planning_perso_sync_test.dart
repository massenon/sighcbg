import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/planning_rh_poste.dart';
import 'package:sigh_poste/sync/pont_activite.dart';
import 'package:sigh_poste/sync/transcription_mobile.dart' show PieceSync;

/// PLANNING PERSONNALISÉ (AW, Direction, 23/11/2026) : une version du modèle posée sur un poste rejoint la mère et les autres postes. Elle est IMMUABLE : famille B (ajout seul) à
/// la mère Dart et au banc Node, et la garde de collection refuse toujours de la réécrire chez celui qui la reçoit. Jamais vers un téléphone. Données de test fictives.
class _Journal {
  final Map<String, Map<String, Map<String, Object?>>> fiches = {};
}

class _Transport implements TransportPont {
  _Transport(this.j);
  final _Journal j;
  @override
  Future<void> restaurer(String collection, String fiche) async => throw StateError('non porté');
  @override
  Future<List<PieceSync>> liste(String c) async => [for (final e in (j.fiches[c] ?? {}).entries) PieceSync(e.key, jsonDecode(jsonEncode(e.value)) as Map<String, Object?>)];
  @override
  Future<void> ecrire(String c, String fiche, {required bool existe, required Map<String, Object?> champs}) async {
    // La famille B de la mère : une ligne écrite ne se modifie jamais.
    if (existe) throw StateError('journal_immuable : un journal ne se modifie pas');
    final col = j.fiches.putIfAbsent(c, () => {});
    col[fiche] = jsonDecode(jsonEncode(champs)) as Map<String, Object?>;
  }
}

void main() {
  Magasin poste() => Magasin({
        'planningsPersonnalises': [],
        'regimesTravail': [],
        'regimesIndividuels': [],
        'planning': [],
        'personnel': [
          {'id': 'EMPS1', 'statut': 'actif', 'nomComplet': 'AGENT Synchro Fictif', 'matricule': '0', 'fonction': 'infirmier', 'service': 'Soins'}
        ],
      }, 'POSTE');

  test('la collection voyage : famille B à la mère Dart et au banc Node, au pont du poste ; jamais vers un téléphone', () {
    expect(collectionsActivite, contains('planningsPersonnalises'));
    expect(collectionsActivite, contains('regimesIndividuels'), reason: 'les régimes individuels voyagent aussi');
    final dart = File('../../packages/sync_dart/lib/src/mere.dart').readAsStringSync();
    expect(dart, contains("'planningsPersonnalises': 'B'"));
    expect(dart, contains("'regimesIndividuels': 'B'"));
    expect(dart, contains("collectionsPlanningPersoJamaisMobile = {'planningsPersonnalises'}"));
    expect(dart, contains('...collectionsPlanningPersoJamaisMobile'), reason: 'exclue au chemin de lecture du mobile');
    final js = File('../../packages/sync/banc/mere.js').readAsStringSync();
    expect(js, contains("planningsPersonnalises: 'B'"));
    final jamais = RegExp(r'const MOBILE_JAMAIS = \[([^\]]*)\]').firstMatch(js)!.group(1)!;
    expect(jamais, contains("'planningsPersonnalises'"));
  });

  test('une version posée chez un fileul arrive à la mère et à l’autre fileul, sans doublon ; reçue, elle reste immuable', () async {
    final j = _Journal();
    final mf1 = poste(), mf2 = poste(), mm = poste();
    final p1 = PontActivite(mf1, _Transport(j), etiquette: 'F1');
    final p2 = PontActivite(mf2, _Transport(j), etiquette: 'F2');
    final pm = PontActivite(mm, _Transport(j), etiquette: 'M');
    Future<void> tour() async {
      for (var i = 0; i < 3; i++) {
        for (final p in [p1, p2, pm]) {
          await p.cycle();
        }
      }
    }

    final r = PlanningRhPoste(mf1, auteur: () => 'Administrateur', role: 'admin', horloge: () => DateTime(2026, 12, 1)).definirPlanningPerso(
        employeId: 'EMPS1', periodicite: 'hebdomadaire', dateEffet: '2026-12-07', jours: [{'jour': 1, 'type': 'garde_soins'}], motif: 'Sonde de synchronisation');
    expect(r['ok'], isTrue, reason: '$r');
    await tour();
    for (final m in [mm, mf2]) {
      final v = m.collection('planningsPersonnalises').toutes.single;
      expect([v['employeId'], v['periodicite'], v['dateEffet']], ['EMPS1', 'hebdomadaire', '2026-12-07']);
      expect(v['jours'], [{'jour': 1, 'type': 'garde_soins'}]);
      expect(() => m.collection('planningsPersonnalises').mettreAJour(v['id'], {'motif': 'Réécrit'}), throwsA(isA<EcritureRefusee>()), reason: 'la garde vaut chez celui qui reçoit');
    }
    expect(mf1.collection('planningsPersonnalises').toutes, hasLength(1), reason: 'l’auteur ne se réimporte pas');
    expect(p1.motifsRefus, isEmpty, reason: 'aucune modification n’a été envoyée à un journal immuable');
  });
}
