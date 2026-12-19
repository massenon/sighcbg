// Intentions I42 à I55 de l'assistant (décision de l'utilisateur du 10/12/2026) : maternité, soins et urgences, laboratoire, bloc, imagerie, banque de sang, pharmacie et
// achats. Ce que ce fichier prouve, sur les vecteurs `test/vecteurs/assistant_domaines.json` : chaque réponse cite des écrans que l'agent VOIT, respecte la matrice en force
// et les catégories sensibles (PTME, données obstétricales, sérologies et transfusion refusées à qui n'y a pas droit), ne recopie aucun nom ni contenu clinique, n'écrit rien
// (fiches gelées, magasin inchangé) et refuse l'écriture et l'avis médical en les nommant.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

Map<String, Object?> _json(String chemin) => (jsonDecode(File(chemin).readAsStringSync()) as Map).cast<String, Object?>();

void main() {
  final v = _json('test/vecteurs/assistant_domaines.json');
  final maintenant = DateTime.parse('${v['maintenant']}');
  final magasin = {for (final e in (v['magasin'] as Map).entries) '${e.key}': [for (final f in (e.value as List)) (f as Map).cast<String, Object?>()]};
  final matrice = MatriceDroits.depuisJson(_json('../rbac/data/rbac.json'));
  final assistant = AssistantAst();

  ContexteAst contexte(String role, {List<Map<String, Object?>> fiches = const [], Set<String> enPlus = const {}, List<String>? lectures}) {
    bool voit(String r, String e) => matrice.peutVoir(r, e) || (r == role && enPlus.contains(e));
    return ContexteAst(
      role: role,
      lire: (nom) {
        lectures?.add(nom);
        return [for (final f in (magasin[nom] ?? const <Map<String, Object?>>[])) {...f}];
      },
      peutVoirEcran: (e) => voit(role, e),
      sensibles: DroitsSensibles(fiches: fiches, peutVoirEcran: voit),
      maintenant: maintenant,
      libelleEcran: (e) => e,
    );
  }

  String tout(ReponseAst r) =>
      [r.titre, ...r.lignes, if (r.tableau != null) for (final l in r.tableau!.lignes) l.map((x) => x.trim()).join(' : ')].join(' | ');

  group('les vecteurs des intentions I42 à I55', () {
    for (final c in [for (final x in (v['cas'] as List)) (x as Map).cast<String, Object?>()]) {
      final role = '${c['role']}';
      test('« ${c['question']} » ($role)', () {
        final fiches = [for (final f in (c['fichesRbac'] as List? ?? const [])) (f as Map).cast<String, Object?>()];
        final enPlus = {for (final e in (c['ecransEnPlus'] as List? ?? const [])) '$e'};
        final cx = contexte(role, fiches: fiches, enPlus: enPlus);
        final r = assistant.repondre('${c['question']}', cx);
        final texte = tout(r);
        final raison = '${r.toJson()}';
        if (c['intention'] != null) expect(r.intention, c['intention'], reason: raison);
        if (c['statut'] != null) expect(r.statut, c['statut'], reason: raison);
        if (c['code'] != null) expect(r.code, c['code'], reason: raison);
        for (final t in (c['contient'] as List? ?? const [])) {
          expect(texte, contains('$t'), reason: raison);
        }
        for (final t in (c['absent'] as List? ?? const [])) {
          expect('$raison $texte', isNot(contains('$t')), reason: 'ne doit pas paraître : $t');
        }
        // La source est citée, et n'est qu'un écran que l'agent voit.
        if (r.statut == 'reponse') expect(r.sources, isNotEmpty, reason: raison);
        for (final s in r.sources) {
          expect(cx.peutVoirEcran(s.ecran), isTrue, reason: '${s.ecran} cité sans droit');
        }
      });
    }
  });

  test('chaque intention I42 à I55 a son exécuteur, au moins un vecteur, et cite ses écrans', () {
    final cat = CatalogueAst();
    final couvertes = {for (final x in (v['cas'] as List)) (x as Map)['intention']};
    for (var i = 42; i <= 55; i++) {
      final id = 'I$i';
      expect(cat[id], isNotNull, reason: id);
      expect(executeursAst.keys, contains(id));
      expect(couvertes, contains(id), reason: '$id sans vecteur');
      expect(cat[id]!.ecransLecture, isNotEmpty, reason: '$id : une intention de registre a un droit d’écran');
    }
  });

  test('le registre PTME n’est lu que sous la catégorie PTME : sans elle, la collection n’est même pas ouverte', () {
    final lues = <String>[];
    final r = assistant.repondre('Combien de fiches au registre PTME ce mois-ci ?',
        contexte('sage_femme', fiches: const [{'statut': 'actif', 'role': 'sage_femme', 'donneesSensibles': {'ptme_vih': false}}], lectures: lues));
    expect(r.code, 'LECTURE_NON_AUTORISEE');
    expect(lues, isNot(contains('ptme')));
  });

  test('rien n’est écrit : toutes les questions laissent le magasin identique', () {
    final avant = jsonEncode(magasin);
    for (final c in [for (final x in (v['cas'] as List)) (x as Map).cast<String, Object?>()]) {
      assistant.repondre('${c['question']}', contexte('${c['role']}', enPlus: {for (final e in (c['ecransEnPlus'] as List? ?? const [])) '$e'}));
    }
    expect(jsonEncode(magasin), avant);
  });
}
