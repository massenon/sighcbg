// L'EXTRACTION DES CHAMPS D'UNE FACTURE FOURNISSEUR (décision de l'utilisateur du 10/12/2026) : lecture LOCALE, champs préremplis « lus par la machine — à vérifier ».
// Vecteurs : test/vecteurs/ocr_facture_extraction.json (textes OCR FICTIFS). Un champ non trouvé reste vide ; un montant douteux n'est jamais deviné.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

void main() {
  final v = lireVecteurs('ocr_facture_extraction');
  final fournisseurs = liste(v['fournisseurs']);
  final exclus = [for (final x in (v['ifusExclus'] as List)) '$x'];
  group('extraction', () {
    for (final c in liste(v['cas'])) {
      test('${c['nom']}', () {
        final r = ocrExtraireFacture('${c['texte']}', fournisseurs: fournisseurs, ifusExclus: exclus).versJson();
        final a = (c['attendu']! as Map).cast<String, Object?>();
        for (final k in const ['date', 'fournisseurId', 'ifu', 'numero']) {
          expect(r[k], a[k], reason: k);
        }
        for (final k in const ['ttc', 'ht', 'tva']) {
          expect(r[k] == null ? null : (r[k]! as num).toDouble(), a[k] == null ? null : (a[k]! as num).toDouble(), reason: k);
        }
        final lignes = liste(r['lignes']), attendues = liste(a['lignes']);
        expect(lignes.length, attendues.length, reason: 'lignes');
        for (var i = 0; i < lignes.length; i++) {
          expect(lignes[i]['libelle'], attendues[i]['libelle']);
          for (final k in const ['quantite', 'prixUnitaire', 'montant']) {
            expect((lignes[i][k]! as num).toDouble(), (attendues[i][k]! as num).toDouble(), reason: 'ligne $i $k');
          }
        }
        expect((r['douteux']! as List).toSet(), {...(a['douteux']! as List)}, reason: 'doutes nommés');
      });
    }
  });

  test('un montant mal lu n’est jamais corrigé', () {
    expect(ocrMontantLu('1 25O 000'), isNull);
    expect(ocrMontantLu('1 250 000'), 1250000);
    expect(ocrMontantLu('1.250.000 F CFA'), 1250000);
    expect(ocrMontantLu('125 000,50'), 125000.5);
    expect(ocrMontantLu('12 50 000'), isNull, reason: 'groupes irréguliers');
  });

  group('la trace des corrections (RG-12)', () {
    for (final c in liste(v['corrections'])) {
      test('${c['nom']}', () {
        expect(ocrChampsCorriges((c['lu']! as Map).cast<String, Object?>(), (c['enregistre']! as Map).cast<String, Object?>()), c['attendu']);
      });
    }
  });
}
