// EXAMENS › IMAGERIE MÉDICALE › COMPTES RENDUS D'IMAGERIE (Direction, 08/12/2026). Vecteurs : `test/vecteurs/img_comptes_rendus.json`.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

void main() {
  final v = lireVecteurs('img_comptes_rendus');
  final crs = liste(v['comptesRendus']);
  Map<String, Object?> cr(String id) => crs.firstWhere((x) => x['id'] == id);

  test('état lu du compte rendu : en rédaction, à signer, signé, rendu, remis ; verrou', () {
    (v['etats'] as Map).forEach((id, e) => expect(crEtat(cr('$id')), e, reason: '$id'));
    (v['verrouilles'] as Map).forEach((id, x) => expect(crVerrouille(cr('$id')), x, reason: '$id'));
  });

  test('ancien compte rendu rendu sans signature : à régulariser par la signature du radiologue (archivé exclu)', () {
    (v['rendusSansSignature'] as Map).forEach((id, x) => expect(crRenduSansSignature(cr('$id')), x, reason: '$id'));
  });

  test('indicateurs : à signer, signés du jour (archivés exclus)', () {
    expect(crNombreASigner(crs), v['aSigner']);
    expect(crNombreSignesDuJour(crs, '${v['jour']}'), v['signesDuJour']);
  });

  for (final c in liste(v['refus'])) {
    test('${c['nom']}', () {
      final r = cr('${c['cr']}');
      final refus = switch ('${c['geste']}') {
        'signer' => crRefusSigner(r),
        'modifier' => crRefusModifier(r),
        'addendum' => crRefusAddendum(r, '${c['texte']}'),
        'rendre' => crRefusRendre(r),
        _ => crRefusRemettre(r, '${c['destinataire']}'),
      };
      expect(refus?.code, c['code']);
      if (refus != null) expect(refus.geste, isNotEmpty);
    });
  }

  test('signature et addendum : des patchs datés et nommés, l’addendum s’ajoute sans rien effacer', () {
    final le = DateTime(2026, 12, 8, 10);
    expect(crPatchSigner(par: 'Radiologue Essai', le: le), {'signeLe': le.toIso8601String(), 'signePar': 'Radiologue Essai'});
    final a = crPatchAddendum({'addenda': [{'texte': 'Premier'}]}, texte: ' Second ', par: 'Radiologue Essai', le: le);
    expect((a['addenda'] as List).length, 2);
    expect(((a['addenda'] as List).last as Map)['texte'], 'Second');
  });

  test('le geste de signature : au Responsable Radiologie d’origine, ni à l’administrateur ni au technicien', () {
    final d = gestesOrigine();
    expect(d.peut('responsable_radiologie', gesteImagerieCrSigner), isTrue);
    for (final r in ['admin', 'echographiste', 'medecin']) {
      expect(d.peut(r, gesteImagerieCrSigner), isFalse, reason: r);
    }
    expect(d.peut('laborantin', gesteLaboCqDecider), isTrue);
    expect(d.peut('laborantin', gesteLaboSousTraitanceViser), isTrue);
    expect(d.peut('dm', gesteMdoTransmettre), isTrue);
    expect(d.peut('reception', gesteMdoTransmettre), isFalse);
  });
}
