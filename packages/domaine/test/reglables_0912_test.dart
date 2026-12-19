import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// RD-N78 (décision du 09/12/2026) : les dernières valeurs en dur relevées par le cliquet deviennent RÉGLABLES (paramètres datés, défaut = valeur d'avant) :
/// tranches de durée de la mise en observation, tranches d'âge du registre des avortements, origines et types de prélèvement du laboratoire (listes réglables).
void main() {
  final v = jsonDecode(File('test/vecteurs/reglables_0912.json').readAsStringSync()) as Map<String, Object?>;
  List<int>? ints(Object? x) => x == null ? null : [for (final e in x as List) (e as num).toInt()];

  group('mise en observation : tranches de durée', () {
    final o = v['observation'] as Map<String, Object?>;
    for (final c in (o['tranches'] as List).cast<Map<String, Object?>>()) {
      test('réglage « ${c['reglage']} »', () => expect(hosTranchesObservation(c['reglage']), ints(c['attendu'])));
    }
    for (final c in (o['classement'] as List).cast<Map<String, Object?>>()) {
      test('${c['heures']} h, référence ${c['reference']} h, tranches ${c['tranches']}', () {
        expect(hosTrancheObservation((c['heures'] as num).toInt(), (c['reference'] as num).toInt(), tranches: ints(c['tranches'])), c['attendu']);
      });
    }
  });

  group('registre des avortements : tranches d’âge', () {
    final a = v['ageAvortement'] as Map<String, Object?>;
    for (final c in (a['bornes'] as List).cast<Map<String, Object?>>()) {
      test('réglage « ${c['reglage']} »', () => expect(matBornesTranchesAge(c['reglage']), ints(c['attendu'])));
    }
    for (final c in (a['tranche'] as List).cast<Map<String, Object?>>()) {
      test('âge ${c['age']}, bornes ${c['bornes']}', () {
        expect(matTrancheAgeAvortement((c['age'] as num?)?.toInt(), bornes: ints(c['bornes'])), c['attendu']);
      });
    }
    for (final c in (a['options'] as List).cast<Map<String, Object?>>()) {
      test('options ${c['bornes']}', () {
        expect([for (final t in matTranchesAgeAvortement(ints(c['bornes'])!)) [t.$1, t.$2]], c['attendu']);
      });
    }
  });

  group('laboratoire : listes réglables', () {
    final l = v['labo'] as Map<String, Object?>;
    tearDown(ListesReference.debrancher);
    test('graines = les listes d’avant', () {
      ListesReference.debrancher();
      expect([for (final o in laboOrigines) [o.$1, o.$2]], l['originesGraine']);
      expect([for (final o in laboTypesPrelevement) [o.$1, o.$2]], l['typesGraine']);
    });
    test('les deux listes passent par le CRUD générique des listes', () {
      expect(listesReglablesCrud, containsAll([cleLaboOrigines, cleLaboTypesPrelevement]));
    });
    test('une version datée règle libellé, ordre et archivage ; les codes calculés restent', () {
      final r = l['regle'] as Map<String, Object?>;
      final d = definitionDeParametre('${r['cle']}')!;
      ListesReference.brancher(
          () => [
                {...Parametres.semer(d).toJson()},
                {'cle': d.cle, 'famille': d.famille, 'type': 'texte', 'valeur': r['valeur'], 'defaut': d.defaut, 'dateEffet': '2026-12-01', 'version': 1, 'auteur': 'Agent Essai'},
              ],
          horloge: () => DateTime(2026, 12, 10));
      expect([for (final o in laboOrigines) [o.$1, o.$2]], r['attendu']);
      expect(laboOrigineDemande({'serviceDemandeur': 'Urgences'}), 'urgences');
    });
  });

  group('mentions adoptées, datées par la version', () {
    for (final c in (v['mentions'] as List).cast<Map<String, Object?>>()) {
      test('${c['cle']}', () {
        // ADAPTÉ (10/12/2026) : la date est celle de l'INSTALLATION, écrite dans la version 0 semée (ici une installation d'essai au 09/12/2026).
        final m = mentionParametresAdoptes(['${c['cle']}'],
            versions: (cle) => [Parametres.semer(definitionDeParametre(cle)!, installeLe: '2026-12-09')],
            validations: const [],
            date: '2026-12-10',
            definition: definitionDeParametre,
            repli: 'REPLI');
        expect(m, c['attendu']);
      });
    }
  });
}
