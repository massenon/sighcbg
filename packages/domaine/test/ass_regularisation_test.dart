// LA CARTE À VÉRIFIER ET LA RÉGULARISATION DES FACTURES DÉJÀ ÉMISES (décision de l'utilisateur du 10/12/2026). Vecteurs : test/vecteurs/ass_regularisation.json.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

void main() {
  final v = lireVecteurs('ass_regularisation');
  final factures = liste(v['factures']);
  final meres = liste(v['facturesMere']);

  group('factures touchées', () {
    for (final c in liste(v['touchees'])) {
      test('${c['nom']}', () {
        final r = assFacturesTouchees(factures, 'P1', depuis: '${c['depuis']}', facturesMere: meres);
        expect([for (final f in r) f['id']], c['attendu']);
        final cons = (c['consolidees']! as Map).cast<String, Object?>();
        for (final f in r) {
          expect(f['consolideeDans'], cons[f['id']], reason: '${f['id']}');
        }
      });
    }
  });

  group('écart de régularisation', () {
    for (final c in liste(v['ecarts'])) {
      test('${c['nom']}', () {
        final n = (c['nouveau']! as Map).cast<String, Object?>();
        final e = assEcartRegularisation(ancienne: (c['ancienne']! as Map).cast<String, Object?>(), nouvellePartPatient: n['patient']! as num, nouvellePartAssureur: n['assureur']! as num);
        final a = (c['attendu']! as Map).cast<String, Object?>();
        expect(e.aReclamerPatient, a['aReclamerPatient']);
        expect(e.aRendrePatient, a['aRendrePatient']);
        expect(e.aReclamerAssureur, a['aReclamerAssureur']);
        expect(e.aRendreAssureur, a['aRendreAssureur']);
        expect(assEcartTexte(e, (x) => '$x F').isNotEmpty, isTrue);
      });
    }
  });

  test('marque « à vérifier », confirmation, lignes à réémettre sans parts ni règlement', () {
    final m = assMarqueAVerifier(par: 'Caissier', le: '2026-12-10T09:00', quoi: 'ajoutee');
    expect(assCarteAVerifier(m), isTrue);
    final c = {...m, ...assConfirmationCarte(par: 'Assurance', le: '2026-12-10T10:00')};
    expect(assCarteAVerifier(c), isFalse);
    expect(c['verifieePar'], 'Assurance');
    final l = assLignesAReemettre({
      'lignes': [
        {'nature': 'acte', 'designation': 'Consultation', 'quantite': 1, 'prixUnitaire': 5000, 'partAssureur': 4000, 'partPatient': 1000, 'statutPaiement': 'paye', 'tauxSaisi': 60}
      ]
    });
    expect(l.single.keys.toSet(), {'nature', 'designation', 'quantite', 'prixUnitaire', 'tauxSaisi'});
  });
}
