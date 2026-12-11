// LES STATISTIQUES DES DOTATIONS & ACTION SOCIALE (Direction, 08/12/2026 au soir). Vecteurs : `test/vecteurs/dot_statistiques.json`.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

void main() {
  final v = lireVecteurs('dot_statistiques');
  final d = (v['donnees'] as Map).cast<String, Object?>();

  DotStatistiques calculer(Map<String, Object?> c) {
    final f = ((c['filtres'] as Map?) ?? const {}).cast<String, Object?>();
    return dotStatistiques(
      enveloppes: liste(d['enveloppes']),
      donateurs: liste(d['donateurs']),
      versements: liste(d['versements']),
      factures: liste(d['factures']),
      pecs: liste(d['pecs']),
      campagnes: liste(d['campagnes']),
      mouvements: liste(d['mouvements']),
      du: '${c['du']}',
      au: '${c['au']}',
      jour: '${v['jour']}',
      fonds: '${f['fonds'] ?? ''}',
      donateur: '${f['donateur'] ?? ''}',
      service: '${f['service'] ?? ''}',
      motif: '${f['motif'] ?? ''}',
      // Sans seuil dans le vecteur : les graines du registre des paramètres.
      seuilEpuisementPct: (c['seuilEpuisementPct'] as num?) ?? definitionDeParametre(dotCleAlerteEpuisementPct)!.defaut as num,
      joursAvantExpiration: definitionDeParametre(dotCleAlerteExpirationJours)!.defaut as int,
    );
  }

  List<List<Object?>> triplets(List<DotAgregat> l) => [for (final a in l) [a.cle, a.montant, a.patients]];
  List<List<Object?>> attendus(Object? x) => [
        for (final t in (x as List)) [(t as List)[0], (t[1] as num).toDouble(), t[2]]
      ];

  for (final c in liste(v['cas'])) {
    test('${c['nom']}', () {
      final s = calculer(c);
      final a = (c['attendu'] as Map).cast<String, Object?>();
      if (a.containsKey('fondsRecus')) {
        expect(s.fondsRecus, (a['fondsRecus'] as num).toDouble(), reason: 'fonds reçus');
        expect(s.consomme, (a['consomme'] as num).toDouble(), reason: 'consommé');
        expect(s.soldeDisponible, (a['soldeDisponible'] as num).toDouble(), reason: 'solde disponible (lu, jamais recopié)');
        expect(s.patientsAides, a['patientsAides'], reason: 'patients aidés (dossiers comptés)');
        expect(triplets(s.parFonds), attendus(a['parFonds']), reason: 'par fonds');
        expect(triplets(s.parDonateur), attendus(a['parDonateur']), reason: 'par donateur');
        expect(triplets(s.parService), attendus(a['parService']), reason: 'par service');
        expect(triplets(s.parMotif), attendus(a['parMotif']), reason: 'par motif');
        final co = (a['couts'] as Map).cast<String, Object?>();
        final obtenu = s.couts.versJson();
        for (final e in co.entries) {
          expect(obtenu[e.key] is num ? (obtenu[e.key] as num).toDouble() : obtenu[e.key], e.value is num ? (e.value as num).toDouble() : e.value, reason: 'coûts : ${e.key}');
        }
      }
      final al = [for (final x in s.alertes) x.versJson()];
      expect(al.length, (a['alertes'] as List).length);
      for (var i = 0; i < al.length; i++) {
        final att = ((a['alertes'] as List)[i] as Map).cast<String, Object?>();
        for (final e in att.entries) {
          final o = al[i][e.key];
          expect(o is num ? o.toDouble() : o, e.value is num ? (e.value as num).toDouble() : e.value, reason: 'alerte $i : ${e.key}');
        }
      }
    });
  }

  test('aucun nom de patient dans les agrégats, les libellés ni les alertes', () {
    final s = calculer(liste(v['cas']).first);
    final textes = [
      for (final l in [s.parFonds, s.parDonateur, s.parService, s.parMotif]) for (final a in l) a.libelle,
      for (final a in s.alertes) a.libelle,
    ].join(' ');
    expect(textes, isNot(contains('PAT')));
    expect(textes, isNot(contains('FICTIVE')));
  });

  test('« non calculable » n’est pas zéro : la part patient est absente quand une pièce manque', () {
    final s = calculer(liste(v['cas']).first);
    expect(s.couts.coutClinique, isNull);
    expect(s.couts.partPatient, isNull);
    expect(s.couts.partDotation, 80000);
  });
}
