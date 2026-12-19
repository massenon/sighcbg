// CAISSE › ENCAISSEMENTS & CAISSE : Cautions & avances, File d'encaissement, Recettes par caissier (Direction, 08/12/2026, nuit). Vecteurs :
// `test/vecteurs/cai_encaissements_lot1.json`.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

void main() {
  final v = lireVecteurs('cai_encaissements_lot1');
  final ca = (v['cautions'] as Map).cast<String, Object?>();
  final registre = caiRegistreCautions(mouvements: liste(ca['mouvements']), versements: liste(ca['versements']), admissions: liste(ca['admissions']));

  test('le registre des cautions : versée, consommée, rendue, solde CALCULÉ, complément non couvert, état', () {
    final attendu = liste(ca['attendu']);
    expect(registre.length, attendu.length);
    for (var i = 0; i < registre.length; i++) {
      memes(registre[i].versJson(), attendu[i], 'caution[$i]');
    }
  });

  test('une caution rendue n’est plus disponible pour la facture de sortie (même lecture que hosCautionDuPatient)', () {
    for (final e in (ca['disponibleHos'] as Map).entries) {
      expect(hosCautionDuPatient(e.key, liste(ca['mouvements']), liste(ca['versements'])).disponible, e.value, reason: e.key);
    }
  });

  CaiCaution de(String pid) => registre.firstWhere((c) => c.patientId == pid);

  for (final c in liste(v['refusRestitution'])) {
    test('rendre une caution : ${c['nom']}', () {
      final r = caiRefusRestitutionCaution(de('${c['patientId']}'), c['montant'] as num);
      expect(r?.code, c['code']);
      if (r != null) expect(r.geste, isNotEmpty);
    });
  }

  for (final c in liste(v['refusComplement'])) {
    test('demander un complément : ${c['nom']}', () {
      expect(caiRefusComplementCaution(sejourEnCours: c['sejour'] == true, montant: c['montant'] as num)?.code, c['code']);
    });
  }

  test('la file d’encaissement : tâches non faites, pièce existante, reste dû hors lignes libres, jamais une pièce soldée ; urgence puis ancienneté', () {
    final f = (v['file'] as Map).cast<String, Object?>();
    final l = caiFileEncaissement(taches: liste(f['taches']), factures: liste(f['factures']), maintenant: DateTime.parse('${f['maintenant']}'));
    final attendu = liste(f['attendu']);
    expect(l.length, attendu.length);
    for (var i = 0; i < l.length; i++) {
      memes(l[i].versJson(), attendu[i], 'file[$i]');
    }
  });

  test('la catégorie « Restitution de caution » est une sortie d’espèces de la caisse', () {
    final cat = categoriesOperationLibre.firstWhere((c) => c.code == caiCategorieRestitutionCaution);
    expect(cat.entree, isFalse);
  });

  test('les recettes par caissier : même journal que « Recettes par période », ventilées par service, écarts des sessions closes de la période', () {
    final r = (v['recettes'] as Map).cast<String, Object?>();
    final tx = [
      for (final t in liste(r['transactions']))
        LigneTransaction(
            id: '${t['id']}',
            date: '${t['date']}',
            heure: '',
            numeroRecu: '',
            factureId: '${t['factureId']}',
            factureNumero: '',
            patient: '',
            patientCode: '',
            type: 'especes',
            libelleMode: 'Espèces',
            modalite: '',
            reference: '',
            montant: t['montant'] as num,
            encaissePar: '${t['encaissePar']}',
            contrepassation: t['contrepassation'] == true)
    ];
    final l = caiRecettesParCaissier(
        transactions: tx,
        factures: liste(r['factures']),
        lecteur: LecteurFactures(const ReferentielsFactures()),
        sessions: liste(r['sessions']),
        du: '${r['du']}',
        au: '${r['au']}');
    final attendu = liste(r['attendu']);
    expect(l.length, attendu.length);
    for (var i = 0; i < l.length; i++) {
      memes(l[i].versJson(), attendu[i], 'caissier[$i]');
    }
  });
}
