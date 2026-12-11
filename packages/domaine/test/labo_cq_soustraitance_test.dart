// EXAMENS › LABORATOIRE : contrôle qualité et analyses sous-traitées (Direction, 08/12/2026). Vecteurs : `test/vecteurs/labo_cq_soustraitance.json`.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

Map<String, Object?> _m(Object? v) => (v as Map).cast<String, Object?>();
List<String> _s(Object? v) => [for (final x in (v as List? ?? const [])) '$x'];

void main() {
  final v = lireVecteurs('labo_cq_soustraitance');
  final rejet = _s(v['rejet']), alerte = _s(v['alerte']);

  group('contrôle qualité', () {
    for (final c in liste(v['reglesDe'])) {
      test('règles lues de « ${c['reglage']} »', () => expect(cqReglesDe(c['reglage']), _s(c['codes'])));
    }
    for (final c in liste(v['series'])) {
      test('série : ${c['nom']}', () {
        final z = [for (final x in c['z'] as List) (x as num).toDouble()];
        final serie = [
          for (var i = 0; i < z.length; i++) {'id': 'P$i', 'cible': 0, 'ecartType': 1, 'valeur': z[i], 'dateHeure': '2026-12-0${i % 9 + 1}'}
        ];
        final violees = cqReglesViolees(serie);
        expect(violees, _s(c['violees']));
        expect(cqStatutPropose(violees, rejet: rejet, alerte: alerte), c['statut']);
      });
    }
    test('la série d’un point : même automate, analyse, niveau et lot, jusqu’à lui', () {
      final pts = liste(v['points']);
      final s = _m(v['serieDe']);
      final p = pts.firstWhere((x) => x['id'] == s['point']);
      final serie = cqSerie(p, pts);
      expect([for (final x in serie) x['id']], _s(s['ids']));
      expect(cqReglesViolees(serie), _s(s['violees']));
      expect(cqZ({'cible': 1, 'ecartType': 0, 'valeur': 2}), isNull, reason: 'écart type nul : non calculable');
    });
    for (final c in liste(v['refusSaisie'])) {
      test('saisie : ${c['nom']}', () => expect(cqRefusSaisie(_m(c['point']))?.code, c['code']));
    }
    for (final c in liste(v['refusDecision'])) {
      test('décision : ${c['nom']}', () {
        final r = cqRefusDecision(_m(c['point']), decision: '${c['decision']}', violees: _s(c['violees']), rejet: rejet, motif: '${c['motif']}');
        expect(r?.code, c['code']);
        if (r != null) expect(r.geste, isNotEmpty);
      });
    }
    for (final c in liste(v['validationPatient'])) {
      test('validation d’un résultat patient : ${c['nom']}', () {
        final r = cqRefusValidationPatient(analyseCode: '${c['analyseCode']}', automate: '${c['automate'] ?? ''}', points: liste(c['points']));
        expect(r?.code, c['code']);
        if (r != null) expect([r.motif, r.geste].every((x) => x.isNotEmpty), isTrue);
      });
    }
    test('le statut en vigueur : la décision du biologiste l’emporte sur la proposition', () {
      expect(cqStatut({'decision': cqAccepte}, cqRejete), cqAccepte);
      expect(cqStatut({}, cqAlerte), cqAlerte);
    });
  });

  group('analyses sous-traitées', () {
    final st = _m(v['sousTraitance']);
    final bs = liste(st['bordereaux']);
    Map<String, Object?> b(String id) => bs.firstWhere((x) => x['id'] == id);
    final jour = '${st['jour']}';
    test('demandes envoyables : prélevées, sous-traitées au catalogue, non validées, sur aucun bordereau actif', () {
      expect([for (final d in stDemandesEnvoyables(liste(st['demandes']), liste(st['analyses']), bs)) d['id']], _s(st['envoyables']));
    });
    test('état et retard', () {
      _m(st['etats']).forEach((id, e) => expect(stEtat(b(id)), e, reason: id));
      _m(st['retards']).forEach((id, r) => expect(stEnRetard(b(id), jour: jour, delaiJours: st['delai'] as int), r, reason: id));
    });
    for (final c in liste(st['refusBordereau'])) {
      test('bordereau : ${c['nom']}', () {
        expect(stRefusBordereau(partenaire: '${c['partenaire']}', demandeIds: _s(c['demandes']), envoyables: _s(st['envoyables']).toSet())?.code, c['code']);
      });
    }
    for (final c in liste(st['refusGestes'])) {
      test('geste : ${c['nom']}', () {
        final x = b('${c['bordereau']}');
        final r = switch ('${c['geste']}') {
          'envoyer' => stRefusEnvoyer(x),
          'recevoir' => stRefusRecevoir(x, date: '${c['date']}', reference: '${c['reference']}', jour: jour),
          'viser' => stRefusViser(x),
          _ => stRefusRapprocher(x, reference: '${c['reference']}', montant: c['montant']),
        };
        expect(r?.code, c['code']);
      });
    }
  });

  // ADAPTÉ (décision du 09/12, L1) : valeurs ADOPTÉES par la Direction, « à contresigner par le biologiste » (elles étaient « à valider »).
  test('règles de contrôle, automates et délai : adoptés, « à contresigner par le biologiste », validables par lui ou par l’administrateur', () {
    for (final cle in [cleCqAutomates, cleCqNiveaux, cleCqReglesRejet, cleCqReglesAlerte, cleStPartenaires, cleStDelaiJours]) {
      final d = definitionDeParametre(cle)!;
      expect(professionnelsNommes(d.source), ['biologiste'], reason: cle);
      expect(sourceDocumentee(d), isTrue, reason: cle);
      expect(mentionAContresigner(d.source), isTrue, reason: cle);
    }
    expect(roleEstProfessionnelNomme('Biologiste médical', const ['biologiste']), isTrue);
    expect(ListesReference.semence(cleStPartenaires), isEmpty, reason: 'aucun partenaire n’est nommé par le logiciel');
    expect(cqReglesDe(definitionDeParametre(cleCqReglesRejet)!.defaut), isNotEmpty);
  });
}
