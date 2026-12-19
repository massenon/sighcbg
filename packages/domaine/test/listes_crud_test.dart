// L2 (Direction, 09/12/2026) : les listes réglables se gèrent par un CRUD (ajouter, modifier, réordonner, archiver, restaurer), versionné par date. Vecteurs :
// `test/vecteurs/listes_crud.json`.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

List<Map<String, Object?>> _liste(Object? v) => [for (final x in (v as List? ?? const [])) (x as Map).cast<String, Object?>()];

void main() {
  final v = lireVecteurs('listes_crud');

  group('lecture du réglage', () {
    for (final c in _liste(v['lecture'])) {
      test('« ${c['texte']} »', () {
        final l = lireListeReglable(c['texte']);
        expect([for (final e in l) e.toJson()], [
          for (final a in _liste(c['elements'])) {'code': a['code'], 'libelle': a['libelle'], if (a['ton'] != null) 'ton': a['ton'], 'archive': a['archive']}
        ]);
      });
    }
  });

  group('opérations', () {
    for (final c in _liste(v['operations'])) {
      test('${c['nom']}', () {
        final r = switch ('${c['op']}') {
          'ajouter' => listeAjouter(c['texte'], c['libelle']),
          'renommer' => listeRenommer(c['texte'], '${c['cle']}', c['libelle']),
          'deplacer' => listeDeplacer(c['texte'], '${c['cle']}', c['pas'] as int),
          'archiver' => listeArchiver(c['texte'], '${c['cle']}', peutEtreVide: c['peutEtreVide'] == true),
          _ => listeRestaurer(c['texte'], '${c['cle']}'),
        };
        if (c['refus'] != null) {
          expect(r.refus?.code, c['refus']);
          expect(r.refus!.motif, isNotEmpty);
          expect(r.refus!.geste, isNotEmpty);
          expect(r.texte, isNull);
        } else {
          expect(r.refus, isNull, reason: r.refus?.motif);
          expect(r.texte, c['attendu']);
          // Relire ce qui s'écrit rend les mêmes éléments (aller-retour stable).
          expect(ecrireListeReglable(lireListeReglable(r.texte)), r.texte);
        }
      });
    }
  });

  test('les listes du CRUD : des réglages texte du registre ; graine non vide sauf les partenaires', () {
    for (final cle in listesReglablesCrud) {
      final d = definitionDeParametre(cle);
      expect(d, isNotNull, reason: cle);
      expect(d!.type, TypeParametre.texte, reason: cle);
      expect(lireListeReglable(d.defaut).isEmpty, listesReglablesPouvantEtreVides.contains(cle), reason: cle);
      // L1 : adoptées par la Direction le 09/12/2026, à contresigner par le professionnel nommé.
      expect(mentionAContresigner(d.source), isTrue, reason: cle);
    }
  });

  test('un élément archivé n’est plus proposé, mais une fiche qui porte son code le lit toujours', () {
    final r = (v['lectureReglage'] as Map).cast<String, Object?>();
    final cle = '${r['cle']}';
    final d = definitionDeParametre(cle)!;
    ListesReference.brancher(() => [
          Parametre(cle: cle, famille: d.famille, type: d.type, valeur: r['version'], defaut: d.defaut, dateEffet: '2026-12-01', version: 1, auteur: 'Test', motif: 'essai', creeLe: '2026-12-01T00:00:00.000')
              .toJson()
        ], horloge: () => DateTime(2026, 12, 9));
    addTearDown(ListesReference.debrancher);
    expect([for (final e in ListesReference.entrees(cle)) e.code], r['proposes']);
    final a = (r['libelleArchive'] as Map).cast<String, Object?>();
    expect(ListesReference.libelleDe(cle, a['code']), a['libelle']);
    expect(ListesReference.valeurs(cle).any((x) => x.startsWith(listeMarqueArchive)), isFalse);
  });
}
