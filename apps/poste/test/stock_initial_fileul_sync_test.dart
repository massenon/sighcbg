import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/import/execution_import.dart';
import 'package:sigh_poste/import/port_magasin.dart';
import 'package:sigh_poste/sync/pont_activite.dart';

import 'aide_grand_stock.dart';

/// LE STOCK INITIAL PAR UN FILEUL (décision AB / R 1 du 23/11/2026, confirmée le soir) : le GESTIONNAIRE DE STOCK crée et importe le stock détail initial et le bon de transfert DEPUIS SON POSTE, un
/// fileul compris ; le journal les porte à la mère et aux autres fileuls AUTOMATIQUEMENT (aucune demande à la mère), contre la VRAIE mère Dart et de VRAIS moteurs de fileul. Le DOUBLE COMPTAGE est
/// contrôlé au rejeu du journal par l'identité de CONTENU du lot (W 1) : mêmes identifiants de fiche chez tous les postes, `LOT_DEJA_IMPORTE`, une cause sur chaque compteur.
final lignesDetail = <List<Object?>>[
  ['Code article', 'Quantité'],
  ['ABA', 30],
];
final lignesTransfert = <List<Object?>>[
  ['Code article', 'Quantité', 'Justificatif'],
  ['PARA500', 4, 'Bon de besoin pharmacie n° 12'],
];

typedef Essai = ({AnalyseImport analyse, ResultatImport? resultat});

/// Le geste de l'écran d'importation : l'analyse de CE poste, puis l'écriture sous l'identité du contenu (exactement `appliquerImportPoste` pour un jeu à identité de contenu).
Essai importer(Magasin m, String role, String par, String jeuId, List<List<Object?>> lignes, {bool fileul = true}) {
  final j = jeuImportParId(jeuId)!;
  final port = PortMagasin(m, aujourdhui: () => jourTest, nomAgent: par, profil: profilDe(role), gardesLevees: fileul);
  final a = analyserLignes(j, lignes, '$jeuId.xlsx', port)..empreinte = 'e-$jeuId';
  if (!a.accepte || a.aEcrire == 0) {
    final code = a.problemes.where((p) => p.code == 'LOT_DEJA_IMPORTE').isNotEmpty ? 'LOT_DEJA_IMPORTE' : a.problemes.firstOrNull?.code ?? 'ANALYSE_REFUSEE';
    return (analyse: a, resultat: ResultatImport.refus(code, a.problemes.map((p) => p.motif).join(' / '), ''));
  }
  return (analyse: a, resultat: appliquerStockInitial(j, a, port));
}

Map<String, num> stockDe(Magasin m, [String code = 'ABA']) {
  final p = m.collection('produits').actives.firstWhere((x) => x['code'] == code);
  return {'gros': p['stockGros'] as num, 'detail': p['stockDetail'] as num, 'stock': p['stock'] as num};
}

List<Fiche> importes(Magasin m, String stockType) =>
    [for (final x in m.collection('mouvements').actives) if ('${x['justificatif']}'.startsWith('Import') && x['stockType'] == stockType) x];

Future<void> tours(Clinique c, int n) async {
  for (var i = 0; i < n; i++) {
    await c.tour();
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
}

void main() {
  test('STOCK DÉTAIL INITIAL fait par un FILEUL : écrit chez lui, arrive à la mère et à l’autre fileul SANS demande, sous les mêmes identifiants, une seule fois', () async {
    final c = Clinique(9461, ':memory:');
    await c.demarrer();
    try {
      final f1 = await c.fileul('F1', 'stock', 'GESTIONNAIRE UN');
      final f2 = await c.fileul('F2', 'stock', 'GESTIONNAIRE DEUX');
      await c.tour();
      expect(stockDe(f1.m)['detail'], 0);
      final r = importer(f1.m, 'stock', f1.par, 'stock-detail', lignesDetail);
      expect(r.resultat!.ok, isTrue, reason: '${r.resultat!.code} ${r.resultat!.motif}');
      expect(stockDe(f1.m), {'gros': 2, 'detail': 30, 'stock': 32}, reason: 'visible chez le gestionnaire tout de suite');
      expect(f1.m.collection(demandesImportCollection).toutes, isEmpty, reason: 'aucune demande à la mère : le journal porte le stock initial');
      await c.converger(() => stockDe(c.mm)['detail'] == 30 && stockDe(f2.m)['detail'] == 30, 'le stock initial arrive à la mère et à l’autre fileul', apres: 4);
      for (final (nom, m) in [('fileul 1', f1.m), ('mère', c.mm), ('fileul 2', f2.m)]) {
        expect(stockDe(m), {'gros': 2, 'detail': 30, 'stock': 32}, reason: '$nom : 30 au détail, une fois');
        expect(importes(m, 'detail'), hasLength(1), reason: '$nom : un seul mouvement d’entrée');
      }
      expect({for (final m in [f1.m, c.mm, f2.m]) importes(m, 'detail').single['id']}, hasLength(1), reason: 'le même identifiant de fiche partout');
      // Le rejeu du journal (redémarrage des ponts, tours répétés) n'ajoute rien.
      await PontActivite(c.mm, c.pontM.transport, etiquette: 'M').cycle();
      await tours(c, 3);
      for (final m in [f1.m, c.mm, f2.m]) {
        expect(stockDe(m)['detail'], 30);
        expect(importes(m, 'detail'), hasLength(1));
      }
      // Le même fichier présenté ensuite, ailleurs : LOT_DEJA_IMPORTE (jamais compté deux fois).
      for (final (m, role, par, fileul) in [(f2.m, 'stock', f2.par, true), (c.mm, 'stock', 'LA MERE', false)]) {
        final bis = importer(m, role, par, 'stock-detail', lignesDetail, fileul: fileul);
        expect(bis.resultat!.code, 'LOT_DEJA_IMPORTE');
        expect(stockDe(m)['detail'], 30);
      }
      // Le stock du magasin ne change pas ; ni les compteurs du jeu d'origine ailleurs.
      expect(stockDe(f2.m, 'PARA500'), {'gros': 10, 'detail': 0, 'stock': 10});
    } finally {
      await c.arreter();
    }
  }, timeout: const Timeout(Duration(seconds: 240)));

  test('DOUBLE COMPTAGE : le même stock détail initial importé par DEUX fileuls avant qu’ils se parlent vaut 30, jamais 60, partout, et le rejeu n’y change rien', () async {
    final c = Clinique(9462, ':memory:');
    await c.demarrer();
    try {
      final f1 = await c.fileul('F1', 'stock', 'GESTIONNAIRE UN');
      final f2 = await c.fileul('F2', 'stock', 'GESTIONNAIRE DEUX');
      await c.tour();
      expect(importer(f1.m, 'stock', f1.par, 'stock-detail', lignesDetail).resultat!.ok, isTrue);
      expect(importer(f2.m, 'stock', f2.par, 'stock-detail', lignesDetail).resultat!.ok, isTrue, reason: 'chacun écrit chez lui, hors ligne l’un de l’autre');
      expect(importes(f1.m, 'detail').single['id'], importes(f2.m, 'detail').single['id'], reason: 'même contenu, mêmes identifiants (série tirée du contenu)');
      await c.converger(() => c.mm.collection('mouvements').actives.any((x) => x['stockType'] == 'detail'), 'la mère reçoit le mouvement', apres: 6);
      for (final (nom, m) in [('fileul 1', f1.m), ('mère', c.mm), ('fileul 2', f2.m)]) {
        expect(stockDe(m)['detail'], 30, reason: '$nom : 30 et non 60');
        expect(stockDe(m)['stock'], 32, reason: '$nom : stock total 32 et non 62');
        expect(importes(m, 'detail'), hasLength(1), reason: '$nom : un seul mouvement');
      }
      await PontActivite(f1.m, f1.pont.transport, etiquette: 'F1', enLectureSeule: collectionsDeLaMereSeule).cycle();
      await PontActivite(f2.m, f2.pont.transport, etiquette: 'F2', enLectureSeule: collectionsDeLaMereSeule).cycle();
      await tours(c, 3);
      for (final m in [f1.m, c.mm, f2.m]) {
        expect(stockDe(m)['detail'], 30, reason: 'rejoué : toujours 30');
      }
      // Un fichier dont UNE cellule change est un AUTRE lot : le garde-fou du stock détail déjà alimenté le refuse (jamais un second stock initial).
      final autre = importer(f1.m, 'stock', f1.par, 'stock-detail', [lignesDetail[0], ['ABA', 31]]);
      expect(autre.resultat!.code, 'STOCK_DETAIL_DEJA_ALIMENTE');
    } finally {
      await c.arreter();
    }
  }, timeout: const Timeout(Duration(seconds: 240)));

  test('BON DE TRANSFERT initial fait par un fileul : le stock se déplace une fois partout (6 au magasin, 4 à la pharmacie), jamais deux fois, même importé par deux fileuls', () async {
    final c = Clinique(9463, ':memory:');
    await c.demarrer();
    try {
      final f1 = await c.fileul('F1', 'stock', 'GESTIONNAIRE UN');
      final f2 = await c.fileul('F2', 'stock', 'GESTIONNAIRE DEUX');
      await c.tour();
      expect(importer(f1.m, 'stock', f1.par, 'transferts', lignesTransfert).resultat!.ok, isTrue);
      expect(importer(f2.m, 'stock', f2.par, 'transferts', lignesTransfert).resultat!.ok, isTrue);
      await c.converger(() => stockDe(c.mm, 'PARA500')['detail'] == 4, 'la mère reçoit les mouvements et les stocks', apres: 6);
      for (final (nom, m) in [('fileul 1', f1.m), ('mère', c.mm), ('fileul 2', f2.m)]) {
        expect(stockDe(m, 'PARA500'), {'gros': 6, 'detail': 4, 'stock': 10}, reason: '$nom : 4 transférés une fois');
        expect([for (final x in m.collection('mouvements').actives) if ('${x['justificatif']}'.contains('Bon de besoin pharmacie n° 12')) x], hasLength(2), reason: '$nom : une sortie du gros et une entrée au détail, une fois');
      }
      // La fiche du BON (collection `transferts`) reste au poste émetteur, comme pour tout transfert : seuls les mouvements et les stocks voyagent. Même identifiant chez les deux émetteurs.
      expect(f1.m.collection('transferts').actives.single['id'], f2.m.collection('transferts').actives.single['id']);
      await tours(c, 3);
      for (final m in [f1.m, c.mm, f2.m]) {
        expect(stockDe(m, 'PARA500'), {'gros': 6, 'detail': 4, 'stock': 10});
      }
      // RG-03 : un second bon (autre justificatif) de 7 dépasse le magasin (6) : refusé en nommant l'article, rien n'est écrit.
      final trop = importer(f2.m, 'stock', f2.par, 'transferts', [lignesTransfert[0], ['PARA500', 7, 'Bon n° 13']]);
      expect(trop.resultat!.ok, isFalse);
      expect(trop.analyse.problemes.map((p) => p.code), contains('RG03_STOCK_INSUFFISANT'));
      expect(stockDe(f2.m, 'PARA500')['gros'], 6);
    } finally {
      await c.arreter();
    }
  }, timeout: const Timeout(Duration(seconds: 240)));

  test('un rôle sans le droit d’écrire sur les écrans de stock n’importe rien ; plus aucun refus RESERVE_A_LA_MERE pour le stock initial', () {
    final m = vide();
    final r = analyserLignes(jeuImportParId('stock-detail')!, lignesDetail, 'x.xlsx', PortMagasin(m, aujourdhui: () => jourTest, nomAgent: 'X', profil: profilDe('reception')));
    expect(r.accepte, isFalse);
    expect(r.problemes.map((p) => p.code), contains('DROIT_IMPORT_REFUSE'));
  });
}
