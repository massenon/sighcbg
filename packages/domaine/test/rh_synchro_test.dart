// MODULE RH, lot 6 (Direction, 24/11/2026) : les règles de la mère pour les affectations écrites par un poste, et le dépôt de la rémunération. Vecteurs partagés avec le banc Node.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

typedef M = Map<String, Object?>;

M _m(Object? o) => (o as Map).cast<String, Object?>();

void main() {
  final v = _m(jsonDecode(File('test/vecteurs/rh_synchro.json').readAsStringSync()));

  group('identité par le contenu (agent + poste + début + type)', () {
    for (final c in (v['identites'] as List).map(_m)) {
      test(c['nom'] as String, () {
        String id(List l) => rhIdAffectationContenu('${l[0]}', '${l[1]}', l[2], '${l[3]}');
        expect(id(c['a'] as List) == id(c['b'] as List), c['egales']);
      });
    }
  });

  group('le geste relu par la mère', () {
    test('les origines des vecteurs (lues par le banc Node) sont celles du référentiel', () {
      for (final e in _m(v['origines']).entries) {
        expect(gesteReserve(e.key)?.rolesDefaut, e.value, reason: e.key);
      }
    });
    for (final c in (v['droits'] as List).map(_m)) {
      test(c['nom'] as String, () => expect(rhGesteAffectation(_m(c['champs'])), c['geste']));
    }
    test('rôle absent, rôle sans le geste, rôle qui le détient', () {
      final g = DroitsGestes(fiches: const [
        {'id': 'R1', 'role': 'r_sans', 'statut': 'actif', 'droitsGestes': {gesteRhAffecterPoste: false}},
        {'id': 'R2', 'role': 'r_avec', 'statut': 'actif', 'droitsGestes': {gesteRhAffecterPoste: true}},
      ]);
      expect(rhAffectationRefusDroit({'version': 1}, gestes: g)?.code, rhCodeRoleAuteurAbsent);
      expect(rhAffectationRefusDroit({'version': 1, 'roleAuteur': 'r_sans'}, gestes: g)?.code, rhCodeDroitAffectation);
      expect(rhAffectationRefusDroit({'version': 1, 'roleAuteur': 'r_avec'}, gestes: g), isNull);
    });
  });

  group('décisions de la mère (vecteurs partagés avec le banc Node)', () {
    for (final c in (v['decisions'] as List).map(_m)) {
      test(c['nom'] as String, () {
        final d = rhAffectationDecider(
          type: c['type'] as String,
          champs: _m(c['champs']),
          actuel: c['actuel'] == null ? null : _m(c['actuel']),
          existantes: [for (final a in (c['existantes'] as List? ?? const [])) _m(a)],
          maintenant: c['maintenant'] as String,
        );
        final a = _m(c['attendu']);
        expect(d.refus?.code, a['refus']);
        expect(jsonEncode(d.ecrire), jsonEncode(a['ecrire']));
        expect([for (final x in d.alertes) x.code], a['alertes']);
        expect(d.rejeu, a['rejeu']);
      });
    }
  });

  test('les affectations en conflit nommé (versions courantes, non archivées)', () {
    final l = rhAffectationsEnConflit([
      {'id': 'A', 'lignee': 'A', 'version': 1, 'conflitAffectation': {'code': rhCodeChevauchante}},
      {'id': 'B', 'lignee': 'B', 'version': 1, 'conflitAffectation': {'code': rhCodeChevauchante}},
      {'id': 'B#v2', 'lignee': 'B', 'version': 2, 'statut': 'archive'},
    ]);
    expect([for (final a in l) a['id']], ['A']);
  });

  group('dépôt de la rémunération', () {
    test('droit paie relu : refus nommé sans lui', () {
      expect(rhRefusDroitPaie(aLeDroitPaie: false, role: 'x')?.code, rhCodeDroitPaie);
      expect(rhRefusDroitPaie(aLeDroitPaie: true, role: 'x'), isNull);
    });
    test('une fiche de dépôt, jamais doublée tant qu’elle attend', () {
      var n = 0;
      VerdictDepot dep(List<M> depots) => rhRemunerationDeposer(
          action: rhActionProposer,
          cible: 'F2-REM00001',
          libelle: 'Proposition de rémunération',
          role: 'r',
          acteur: 'Agent',
          poste: 'F2',
          maintenant: DateTime.utc(2026, 11, 24),
          depots: depots,
          nouvelId: () => 'VDP-${++n}',
          valeurs: {'agentId': 'AG1', 'nouveauMontant': 100000});
      final a = dep([]);
      expect(a.ok, isTrue);
      expect(a.fiche!['genre'], valGenreRhRemuneration);
      expect(a.fiche!['collection'], colLignesRemuneration);
      expect(a.fiche!['etat'], valDepotDeposee);
      expect('${a.fiche!['libelle']}', isNot(contains('100000')), reason: 'aucun montant dans le libellé');
      final b = dep([a.fiche!]);
      expect(b.dejaDepose, isTrue);
      expect(rhRemunerationDeposer(action: 'x', cible: 'c', libelle: 'l', role: 'r', acteur: 'a', poste: 'p', maintenant: DateTime.utc(2026), depots: const [], nouvelId: () => 'i', valeurs: const {}).ok, isFalse);
    });
  });
}
