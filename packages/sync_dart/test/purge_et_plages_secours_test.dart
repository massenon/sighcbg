import 'dart:convert';

import 'package:sigh_domaine/sigh_domaine.dart' show registresNumerotes, registreNumeroDuRang, colRangsNonUtilises;
import 'package:sigh_sync/src/mere.dart';
import 'package:test/test.dart';

/// V-SEC-1012-PURGE et V-SYNC-1012-REG (décisions de l'utilisateur du 10/12/2026).
void main() {
  var n = 0;
  Map<String, Object?> op(String collection, String fiche, Map<String, Object?> champs, {String type = 'creer'}) =>
      {'id': 'op-${n++}', 'collection': collection, 'fiche': fiche, 'type': type, 'hlc': DateTime(2025, 6, 1).millisecondsSinceEpoch, 'champs': champs, 'vu': <String, Object?>{}};
  final mereApp = Appareil('MERE', 'mere');

  test('PURGE : les anciennes lignes du journal portant un secret en clair sont rechiffrées (même seq, même identifiant, rien de supprimé), une fois, rejouable', () async {
    final m = await Mere.creer(ConfigMere(port: 0, dbChemin: ':memory:'));
    await m.demarrer();
    addTearDown(m.arreter);
    await m.traiter(op('secretsEmecef', 'JETON-EMECEF', {'jeton': 'JETON-CLAIR-ANCIEN', 'saisiLe': '2026-12-01'}), mereApp);
    await m.traiter(op('secretsEmecef', 'JETON-EMECEF', {'jeton': 'JETON-CLAIR-SECOND'}, type: 'modifier'), mereApp);
    await m.traiter(op('secretsRh', 'CLE-BADGES', {'cle': 'ab' * 32, 'statut': 'actif'}), mereApp);
    await m.traiter(op('patients', 'P1', {'nom': 'TEMOIN'}), mereApp);
    final avant = await m.base.select('SELECT seq, id, collection FROM operations ORDER BY seq');
    expect(await m.purgerSecretsEnClair(), greaterThanOrEqualTo(3));
    final apres = await m.base.select('SELECT seq, id, collection, champs FROM operations ORDER BY seq');
    expect([for (final r in apres) '${r['seq']}|${r['id']}'], [for (final r in avant) '${r['seq']}|${r['id']}'], reason: 'mêmes lignes, mêmes seq, mêmes identifiants : rien de supprimé');
    final texte = jsonEncode([for (final r in apres) r['champs']]) + jsonEncode(await m.base.select('SELECT data FROM fiches'));
    for (final s in ['JETON-CLAIR-ANCIEN', 'JETON-CLAIR-SECOND', 'ab' * 32]) {
      expect(texte.contains(s), isFalse, reason: 'plus aucun secret en clair dans le journal ni dans l’état : $s');
    }
    expect(texte, contains('TEMOIN'), reason: 'les autres lignes ne sont pas touchées');
    // La valeur rechiffrée se relit avec la clé de la clinique, dans le format du poste (AAD `secret|collection|fiche`).
    final ligne = (jsonDecode('${apres.firstWhere((r) => r['collection'] == 'secretsEmecef')['champs']}') as Map);
    final clair = await m.pont.env.dechiffrerOctets(base64.decode('${ligne['valeurChiffree']}'), 'secret|secretsEmecef|JETON-EMECEF');
    expect(utf8.decode(clair), 'JETON-CLAIR-ANCIEN');
    expect(await m.base.select("SELECT message FROM evenements WHERE source='securite'"), isNotEmpty, reason: 'la réécriture est dite au journal technique');
    expect(await m.purgerSecretsEnClair(), 0, reason: 'rejouable : rien de plus');
  });

  test('PLAGES DE SECOURS : deux fileuls hors ligne numérotent dans leurs plages ; aucun doublon ; la mère saute les plages ; les trous de l’année révolue sont inscrits avec leur motif', () async {
    final m = await Mere.creer(ConfigMere(port: 0, dbChemin: ':memory:'));
    final f1 = Appareil('F1', 'fileul'), f2 = Appareil('F2', 'fileul');
    final regle = registresNumerotes['avortements']!.single;
    final p1 = await m.allouerPlage('F1', 'avortements', 4, 1, annee: 2025);
    final p2 = await m.allouerPlage('F2', 'avortements', 4, 1, annee: 2025);
    expect(p2['debut'], (p1['fin']! as int) + 1, reason: 'deux plages disjointes');
    // Hors ligne : chacun imprime deux pièces au numéro DÉFINITIF de sa plage.
    String num(int rang) => registreNumeroDuRang(regle, rang, date: DateTime(2025, 6, 1));
    final d1 = p1['debut']! as int, d2 = p2['debut']! as int;
    for (final (app, fiche, rang) in [(f1, 'F1-AV1', d1), (f1, 'F1-AV2', d1 + 1), (f2, 'F2-AV1', d2)]) {
      final r = await m.traiter(op('avortements', fiche, {'dateAdmission': '2025-06-01', 'numeroOrdre': num(rang)}), app);
      expect(r['statut'], 'acceptee', reason: '$r');
    }
    // Une pièce écrite en ligne (provisoire) : la mère saute les plages réservées.
    final r = await m.traiter(op('avortements', 'M-AV1', {'dateAdmission': '2025-06-02', 'numeroOrdre': 'PROV-M-1'}), mereApp);
    expect(r['numero'], num((p2['fin']! as int) + 1));
    final fiches = [for (final x in await m.base.select("SELECT data FROM fiches WHERE collection='avortements'")) (jsonDecode(x['data'] as String) as Map)['numeroOrdre']];
    expect(fiches.toSet(), hasLength(fiches.length), reason: 'aucun doublon');
    expect(await m.base.select("SELECT * FROM conflits WHERE collection='avortements'"), isEmpty);
    // L'année 2025 est révolue : les rangs non utilisés sont inscrits au registre, une seule fois.
    final inscrits = await m.cloreRangsNonUtilises();
    expect(inscrits, 8 - 3, reason: '8 rangs réservés, 3 utilisés');
    expect(await m.cloreRangsNonUtilises(), 0, reason: 'une seule inscription par rang');
    final trous = [for (final x in await m.base.select('SELECT data FROM fiches WHERE collection=?', [colRangsNonUtilises])) (jsonDecode(x['data'] as String) as Map)];
    expect(trous.map((t) => t['numero']).toSet().intersection(fiches.toSet()), isEmpty, reason: 'un trou n’est jamais un numéro porté');
    expect(trous.every((t) => '${t['motif']}'.contains('non utilisé')), isTrue);
    final pourFileul = (await m.tirerPour(Appareil('M0', 'mere'), 0, 5000))['ops'] as List;
    expect(pourFileul.where((o) => (o as Map)['collection'] == colRangsNonUtilises), hasLength(5), reason: 'les postes reçoivent les trous justifiés');
    final pourTel = (await m.tirerPour(Appareil('T1', 'mobile', 'soignant'), 0, 5000))['ops'] as List;
    expect(pourTel.where((o) => (o as Map)['collection'] == colRangsNonUtilises), isEmpty, reason: 'jamais vers un téléphone');
  });
}
