// ACCUEIL › ACCUEIL DU JOUR : Venues du jour et Tri à l'arrivée (Direction, 08/12/2026, nuit). Vecteurs : `test/vecteurs/acc_jour.json`.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

void main() {
  final v = lireVecteurs('acc_jour');

  test('les venues du jour : arrivés ce jour (archivés exclus), étape lue du circuit, de la caisse et des examens, assurance en vigueur', () {
    final l = accVenuesDuJour(
        tickets: liste(v['tickets']),
        constantes: liste(v['constantes']),
        taches: liste(v['taches']),
        demandes: liste(v['demandes']),
        couvertures: liste(v['couvertures']),
        jour: '${v['jour']}');
    final attendu = liste(v['venues']);
    expect(l.length, attendu.length);
    for (var i = 0; i < l.length; i++) {
      memes(l[i].versJson(), attendu[i], 'venue[$i]');
    }
    for (final e in accEtapesVenue) {
      expect(accEtapeSuivante(e.code), isNotEmpty);
    }
  });

  final g = (v['grille'] as Map).cast<String, Object?>();
  List<String> s(Object? x) => [for (final e in x as List) '$e'];

  for (final c in liste(v['priorites'])) {
    test('priorité selon la grille : ${c['signes']}', () {
      expect(accPrioriteTri(s(c['signes']), signesVitaux: s(g['vitaux']), signesUrgents: s(g['urgents'])), c['attendu']);
    });
  }

  for (final c in liste(v['orientations'])) {
    test('orientation proposée : ${c['priorite']} (grossesse ${c['grossesse']})', () {
      expect(accOrientationProposee('${c['priorite']}', grossesse: c['grossesse'] == true), c['attendu']);
    });
  }

  for (final c in liste(v['refusTri'])) {
    test('tri : ${c['nom']}', () {
      final r = accRefusTri(
          motif: '${c['motif']}', priorite: '${c['priorite']}', prioriteGrille: '${c['grille']}', orientation: '${c['orientation']}', justification: '${c['justification']}');
      expect(r?.code, c['code']);
      if (r != null) expect(r.geste, isNotEmpty);
    });
  }

  for (final c in liste(v['refusOrienter'])) {
    test('orienter : ${c['nom']}', () {
      expect(accRefusOrienter((c['tri'] as Map).cast<String, Object?>(), '${c['orientation']}')?.code, c['code']);
    });
  }

  final re = (v['reevaluation'] as Map).cast<String, Object?>();
  for (final c in liste(re['cas'])) {
    test('réévaluation : ${c['nom']}', () {
      final tri = (c['tri'] as Map).cast<String, Object?>();
      expect(accReevaluationDue(tri, DateTime.parse('${re['maintenant']}'), re['minutes'] as int), c['due']);
      expect(accPrioriteEnVigueur(tri), c['priorite']);
    });
  }

  test('la grille de tri est une liste de référence « à valider par le médecin chef »', () {
    for (final cle in [cleAccTriSignesVitaux, cleAccTriSignesUrgents, cleAccTriReevaluationMinutes]) {
      expect(definitionDeParametre(cle)!.source, contains('médecin chef'), reason: cle);
    }
    expect(ListesReference.semence(cleAccTriSignesVitaux), isNotEmpty);
  });
}
