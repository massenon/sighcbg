import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

typedef M = Map<String, Object?>;

M _m(Object? o) => (o as Map).cast<String, Object?>();

void main() {
  final v = _m(jsonDecode(File('test/vecteurs/hos_fusion.json').readAsStringSync()));

  group('décisions de la mère (vecteurs partagés avec le banc Node)', () {
    for (final c in (v['decisions'] as List).map(_m)) {
      test(c['nom'] as String, () {
        final d = hosDecider(
          collection: c['collection'] as String,
          type: c['type'] as String,
          champs: _m(c['champs']),
          actuel: c['actuel'] == null ? null : _m(c['actuel']),
          maintenant: c['maintenant'] as String,
          prescription: c['prescription'] == null ? null : _m(c['prescription']),
          administrations: [for (final a in (c['administrations'] as List? ?? const [])) _m(a)],
        );
        final a = _m(c['attendu']);
        expect(d.refus?.code, a['refus']);
        expect(d.ecrire, a['ecrire']);
        expect([for (final x in d.alertes) x.code], a['alertes']);
        expect(d.rejeu, a['rejeu']);
      });
    }
  });

  test('(c) les passages administrés deux fois', () {
    final c = _m((v['doubles'] as List).first);
    final g = hosAdministrationsEnDoublon([for (final a in c['administrations'] as List) _m(a)]);
    expect([for (final x in g) [for (final a in x) a['id']]], c['attendu']);
    expect(hosAlerteDoubleAdministration(g.first).code, 'DOUBLE_ADMINISTRATION');
  });

  group('(a) identité par le contenu', () {
    for (final c in (v['identites'] as List).map(_m)) {
      test(c['nom'] as String, () {
        final a = _m(c['a']);
        final ia = hosIdentiteContenu(a['collection'] as String, _m(a['fiche']));
        if (c['nulle'] == true) {
          expect(ia, isNull);
          return;
        }
        final b = _m(c['b']);
        final ib = hosIdentiteContenu(b['collection'] as String, _m(b['fiche']));
        expect(ia, isNotNull);
        expect(ia == ib, c['memeIdentite']);
      });
    }
  });

  group('(f) droits relus dans la matrice de la mère', () {
    test('les origines du JSON sont celles du référentiel des gestes', () {
      final o = _m(_m(v['droits'])['origines']);
      for (final e in o.entries) {
        expect(gesteReserve(e.key)!.rolesDefaut, (e.value as List).cast<String>(), reason: e.key);
      }
    });
    final g = DroitsGestes(fiches: const []);
    for (final c in (_m(v['droits'])['cas'] as List).map(_m)) {
      test(c['nom'] as String, () {
        final r = hosRefusDroit(c['collection'] as String, c['type'] as String, {..._m(c['champs']), champRoleAuteur: c['role']}, gestes: g);
        expect(r?.code, c['attendu']);
      });
    }
    test('une fiche de rôle retire (ou accorde) : la mère relit sa matrice à chaque dépôt', () {
      final retire = DroitsGestes(fiches: [
        {'id': 'R', 'role': 'infirmier', 'statut': 'actif', 'droitsGestes': {gesteHosDeposerSoins: false}}
      ]);
      expect(hosRefusDroit('soins', 'creer', {'etat': 'planifie', champRoleAuteur: 'infirmier'}, gestes: retire)!.code, hosCodeDroitRequis);
      final accorde = DroitsGestes(fiches: [
        {'id': 'R', 'role': 'caissier', 'statut': 'actif', 'droitsGestes': {gesteHosDeposerSoins: true}}
      ]);
      expect(hosRefusDroit('soins', 'creer', {'etat': 'planifie', champRoleAuteur: 'caissier'}, gestes: accorde), isNull);
    });
  });

  group('fusion au pont (symétrique, idempotente)', () {
    M soin(String etat, String par, String le) => {'id': 'S1', 'etat': etat, 'acte': 'Pansement', 'realiseLe': le.isEmpty ? null : le, 'soignant': par};
    test('fait l\'emporte sur dû, dans les deux sens', () {
      final du = soin('planifie', '—', ''), fait = soin('realise', 'Awa', '2026-11-23T10:00:00Z');
      expect(hosFusionnerRecu('soins', {...du}, du, fait)['etat'], 'realise');
      expect(hosFusionnerRecu('soins', {...fait}, fait, du)['etat'], 'realise');
      expect(hosFusionnerRecu('soins', {...fait}, fait, du)['soignant'], 'Awa');
    });
    test('deux faits : le premier (plus ancien) est gardé, quel que soit l\'ordre de fusion ; les conflits se réunissent', () {
      final a = soin('realise', 'Awa', '2026-11-23T10:00:00Z'), b = soin('realise', 'Koffi', '2026-11-23T09:55:00Z');
      final x = hosFusionnerRecu('soins', {...a}, a, b), y = hosFusionnerRecu('soins', {...b}, b, a);
      expect(x['soignant'], 'Koffi');
      expect(y['soignant'], 'Koffi');
      expect(x['realiseLe'], y['realiseLe']);
    });
    test('un ordre : la version la plus récente l\'emporte avec son historique, dans les deux sens', () {
      final v1 = {'id': 'T1', 'type': 'acte', 'statut': 'en_attente', 'detail': 'A', 'version': 1};
      final v2 = {'id': 'T1', 'type': 'acte', 'statut': 'en_attente', 'detail': 'B', 'version': 2, 'historique': [{'version': 1, 'champs': {'detail': 'A'}}]};
      final x = hosFusionnerRecu('taches', {...v1}, v1, v2), y = hosFusionnerRecu('taches', {...v2}, v2, v1);
      expect(x['detail'], 'B');
      expect(y['detail'], 'B');
      expect(x['version'], 2);
      expect((x['historique'] as List).length, 1);
      expect(jsonEncode(x), jsonEncode(y));
    });
    test('une administration enregistrée ne s\'archive pas par la fusion', () {
      final loc = {'id': 'A1', 'statut': 'actif'}, rec = {'id': 'A1', 'statut': 'archive'};
      final f = hosFusionnerRecu('administrations', {'id': 'A1', 'statut': 'archive'}, loc, rec);
      expect(f['statut'], 'actif');
    });
    test('un ordre archivé le reste (l\'annulation l\'emporte) et garde la trace de l\'exécution postérieure', () {
      final annule = {'id': 'T1', 'type': 'acte', 'statut': 'archive', 'detail': 'A'};
      final fait = {'id': 'T1', 'type': 'acte', 'statut': 'fait', 'detail': 'A', 'faitLe': '2026-11-23T12:00:00Z', 'faitPar': 'Awa'};
      final f = hosFusionnerRecu('taches', {...annule}, annule, fait);
      expect(f['statut'], 'archive');
    });
  });

  test('seuls les ordres (acte) et les prescriptions des postes voyagent', () {
    expect(hosFicheSynchronisable('taches', {'type': 'encaissement'}), isFalse);
    expect(hosFicheSynchronisable('taches', {'type': 'acte'}), isTrue);
    expect(hosFicheSynchronisable('prescriptions', {'origine': 'mobile'}), isFalse);
    expect(hosFicheSynchronisable('prescriptions', {'statut': 'en_cours'}), isTrue);
    expect(hosFicheSynchronisable('soins', {}), isTrue);
    expect(hosFicheSynchronisable('patients', {}), isFalse);
  });
}
