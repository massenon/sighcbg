// LE RAPPORT D'ACTIVITÉ PAR SECTEUR (décision de l'utilisateur du 11/12/2026). Vecteurs : `test/vecteurs/pil_activite_secteurs.json` (données fictives).
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

void main() {
  final v = lireVecteurs('pil_activite_secteurs');

  RapportActiviteSecteurs calculer(Map<String, Object?> c) => actRapportSecteurs(
        secteursTexte: c['secteurs'] ?? v['secteurs'],
        rattachementsTexte: c['rattachements'] ?? v['rattachements'],
        catalogue: liste(v['catalogue']),
        factures: liste(v['factures']),
        consultations: c['sansConsultations'] == true ? null : liste(v['consultations']),
        du: '${c['du']}',
        au: '${c['au']}',
      );

  num? n(Object? x) => x as num?;

  for (final c in liste(v['cas'])) {
    test('${c['nom']}', () {
      final r = calculer(c);
      final a = (c['attendu'] as Map).cast<String, Object?>();
      if (a.containsKey('refus')) {
        expect(r.ok, isFalse);
        expect(r.refus!.code, a['refus']);
        expect(r.secteurs, isEmpty, reason: 'un refus ne rend aucun chiffre');
        return;
      }
      expect(r.ok, isTrue);
      for (final s in liste(a['secteurs'])) {
        final o = r.secteurs.firstWhere((x) => x.secteur.code == s['code']);
        expect(o.total, n(s['total']), reason: 'total du secteur ${s['code']}');
        if (s['total'] == null) expect(o.motif, isNotEmpty, reason: 'un « non calculable » dit pourquoi (${s['code']})');
        final lignes = [for (final l in o.lignes) [l.libelle, l.valeur]];
        expect(lignes, [for (final l in (s['lignes'] as List)) [(l as List)[0], n(l[1])]], reason: 'lignes du secteur ${s['code']}');
      }
      if (a.containsKey('nonRattaches')) {
        expect([for (final x in r.nonRattaches) [x.code, x.nombre]], a['nonRattaches'], reason: 'actes du catalogue non rattachés');
      }
      for (final code in (a['nonRattachesContient'] as List? ?? const [])) {
        expect(r.nonRattaches.map((x) => x.code), contains(code));
      }
      if (a.containsKey('horsRattachement')) {
        expect([for (final x in r.horsRattachement) [x.libelle, x.nombre]], a['horsRattachement'], reason: 'lignes facturées hors rattachement');
      }
      for (final m in (a['remarques'] as List? ?? const [])) {
        expect(r.remarques.any((x) => x.contains('$m')), isTrue, reason: 'remarque attendue : $m (${r.remarques})');
      }
    });
  }

  test('le rapport ne rend aucun champ de patient', () {
    final j = calculer({'du': '2026-11-01', 'au': '2026-11-30'}).versJson().toString().toLowerCase();
    expect(j.contains('patient'), isFalse);
  });

  test('la graine de l’installation : huit secteurs, un qui compte les consultations, un qui rend un montant, chaque rattachement vers un secteur connu', () {
    final illisibles = <String>[];
    final secteurs = actLireSecteurs(definitionDeParametre(actCleSecteurs)!.defaut, illisibles: illisibles);
    final rattachements = actLireRattachements(definitionDeParametre(actCleRattachements)!.defaut, illisibles: illisibles);
    expect(illisibles, isEmpty);
    expect(secteurs, hasLength(8));
    expect(secteurs.where((s) => s.mode == actModeConsultations), hasLength(1));
    expect(secteurs.where((s) => s.mode == actModeRecettes), hasLength(1));
    final codes = {for (final s in secteurs) s.code};
    for (final r in rattachements) {
      expect(codes, contains(r.secteur), reason: r.cle);
    }
    expect(definitionDeParametre(actCleSecteurs)!.famille, 'listes_rap');
    expect(definitionDeParametre(actCleRattachements)!.source, contains('valider'));
  });

  test('un acte non rattaché par la graine est signalé, jamais compté ailleurs', () {
    final r = actRapportSecteurs(
      secteursTexte: 'a=A|actes',
      rattachementsTexte: '',
      catalogue: const [
        {'code': 'Z1', 'libelle': 'Acte Z', 'famille': 'ACTE', 'statut': 'actif'}
      ],
      factures: const [
        {
          'date': '2026-11-05',
          'statut': 'actif',
          'lignes': [
            {'acteCode': 'Z1', 'designation': 'Acte Z', 'quantite': 2}
          ]
        }
      ],
      consultations: const [],
      du: '2026-11-01',
      au: '2026-11-30',
    );
    expect(r.secteurs.single.total, isNull);
    expect(r.nonRattaches.single.code, 'Z1');
    expect(r.nonRattaches.single.nombre, 2);
  });
}
