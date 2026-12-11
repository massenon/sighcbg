// LE TAUX DE PRISE EN CHARGE SAISI À LA CAISSE (décision de l'utilisateur du 10/12/2026) : libre, ligne par ligne, de 0 à 100 % ; le plafond de la garantie s'applique ; la
// ligne émise porte le taux saisi et le taux du barème qu'il remplace ; le détail de la facture mensuelle de la compagnie le reprend. Vecteurs : test/vecteurs/taux_saisi_caisse.json.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

void main() {
  final v = lireVecteurs('taux_saisi_caisse');
  final e = (v['entree']! as Map).cast<String, Object?>();
  final patient = (e['patient']! as Map).cast<String, Object?>();
  double? d(Object? x) => x == null ? null : (x as num).toDouble();

  group('répartition avec taux saisi', () {
    for (final c in liste(v['cas'])) {
      test('${c['nom']}', () {
        final r = repartir(
            patient: patient,
            lignes: [(c['ligne']! as Map).cast<String, Object?>()],
            date: '${e['date']}',
            couvertures: liste(e['couvertures']),
            souscripteurs: liste(e['souscripteurs']),
            garanties: liste(e['garanties']));
        final l = r.lignes.single, a = (c['attendu']! as Map).cast<String, Object?>();
        expect(d(l['taux']), d(a['taux']), reason: 'taux appliqué');
        expect(d(l['tauxSaisi']), d(a['tauxSaisi']), reason: 'taux saisi');
        if (a.containsKey('tauxBareme')) expect(d(l['tauxBareme']), d(a['tauxBareme']), reason: 'taux du barème gardé');
        expect(d(l['partAssureur']), d(a['partAssureur']));
        expect(d(l['partPatient']), d(a['partPatient']));
        if (a['tauxSaisi'] != null) expect('${l['motif']}', startsWith('Taux saisi à la caisse'));
      });
    }
  });

  group('contrôle de la saisie', () {
    for (final c in liste(v['refus'])) {
      test('« ${c['saisie']} »', () => expect(refusTauxSaisi(c['saisie'])?.code, c['code']));
    }
  });

  test('la pièce émise porte le taux saisi, et la facture mensuelle de la compagnie le reprend', () {
    final lignes = [
      {...ligneSaisie(nature: 'analyse', designation: 'NFS', quantite: 1, prixUnitaire: 10000), 'tauxSaisi': 60},
      ligneSaisie(nature: 'analyse', designation: 'Glycémie', quantite: 1, prixUnitaire: 2000),
    ];
    final p = emettreFacture(
            patient: patient,
            lignes: lignes,
            dateRepartition: '${e['date']}',
            dateFacture: '${e['date']}',
            type: 'externe',
            mode: 'especes',
            rangDebut: 0,
            couvertures: liste(e['couvertures']),
            souscripteurs: liste(e['souscripteurs']),
            garanties: liste(e['garanties']))
        .pieces
        .single;
    final ls = [for (final x in (p['lignes']! as List)) (x as Map).cast<String, Object?>()];
    expect(ls[0]['tauxSaisi'], 60);
    expect(ls[0]['tauxBareme'], 80);
    expect(d(ls[0]['partAssureur']), 6000);
    expect(ls[1].containsKey('tauxSaisi'), isFalse);
    expect(d(ls[1]['partAssureur']), 1600);
    expect(d(p['partAssurance'] ?? p['partAssureur']), 7600);
    final g = AssFilleMere('Souscripteur Un')..factures.add({...p, 'numero': 'FN-ESSAI-1'});
    final detail = assDetailMere([g]);
    expect(detail.first['tauxSaisi'], 60);
    expect(d(detail.first['partAssureur']), 6000);
    expect(assTotalDetailMere(detail), 7600);
  });
}
