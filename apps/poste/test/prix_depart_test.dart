import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/tarifs_poste.dart';

import '../tool/jeu_baguidi/prix_depart.dart';

/// Les prix de départ posés et validés par la Direction le 03/12/2026 (décision du décideur) : les trois journées d'hospitalisation, les analyses de laboratoire et l'imagerie du jeu livré
/// portent un prix VALIDÉ et MODIFIABLE ; aucun médicament n'en reçoit ; aucune version n'est provisoire ni en attente ; chaque motif le dit.
Magasin neuf() => Magasin.depuisDossier(Magasin.collectionsDuJeu, 'assets/donnees/jeu');

void main() {
  test('206 prix de départ : toutes les prestations du catalogue, aucun médicament', () {
    expect(prixDepart.length, 206);
    final m = neuf();
    final h = TarifsPoste.lire(m);
    final familles = <String, int>{};
    for (final code in prixDepart.keys) {
      final p = h.parCode[code];
      expect(p, isNotNull, reason: code);
      familles[p!['famille'] as String] = (familles[p['famille'] as String] ?? 0) + 1;
    }
    expect(familles, {'HOSPITALISATION': 3, 'LABO': 50, 'IMAGERIE': 23, 'CONSULTATION': 9, 'ACTE': 43, 'GYNECO': 31, 'AMI': 40, 'CERTIFICAT': 7});
    // Aucune prestation du catalogue (hors produits) ne reste sans prix de départ.
    expect([for (final p in h.tarifs) if (!prixDepart.containsKey('${p['code']}') && p['famille'] != 'PRODUIT') p['code']], isEmpty);
    expect(familles.containsKey('PRODUIT'), isFalse);
  });

  test('chaque ligne a une version 1 validée par la Direction, assuré = non assuré, motif écrit, ni provisoire ni en attente', () {
    final m = neuf();
    final h = TarifsPoste.lire(m);
    const jour = '2026-12-03';
    for (final e in prixDepart.entries) {
      final s = h.instantane(h.parCode[e.key]!, jour);
      expect(s, isNotNull, reason: e.key);
      expect(s!.na, e.value, reason: e.key);
      expect(s.pa, e.value, reason: e.key);
      expect(s.provisoire, isFalse, reason: e.key);
      expect(s.vrs['statut'], 'valide', reason: e.key);
      expect(s.vrs['decidePar'], 'Direction', reason: e.key);
      expect(s.vrs['motif'], contains('Prix de départ posé et validé par la Direction le 03/12/2026, modifiable'), reason: e.key);
      expect(h.versionsDe(e.key).where((v) => v['statut'] == 'propose'), isEmpty, reason: e.key);
      expect(tarCauseSansPrix(h, h.parCode[e.key]!, jour), isNull, reason: e.key);
    }
    // Montants plausibles pour une clinique du Bénin (FCFA).
    expect(prixDepart['HO01']! < prixDepart['HO02']! && prixDepart['HO02']! < prixDepart['HO03']!, isTrue);
    for (final e in prixDepart.entries) {
      if (e.key.startsWith('L') || e.key == 'MA18') expect(e.value, inInclusiveRange(1000, 12000), reason: e.key);
      if (e.key.startsWith('IMG-RX')) expect(e.value, inInclusiveRange(10000, 25000), reason: e.key);
      if (e.key.startsWith('IMG-MAM')) expect(e.value, inInclusiveRange(25000, 35000), reason: e.key);
      if (e.key.startsWith('IMG-TDM')) expect(e.value, inInclusiveRange(60000, 120000), reason: e.key);
      final fam = h.parCode[e.key]!['famille'];
      if (fam == 'CONSULTATION') expect(e.value, inInclusiveRange(2000, 15000), reason: e.key);
      if (fam == 'ACTE') expect(e.value, inInclusiveRange(1000, 60000), reason: e.key);
      if (fam == 'GYNECO') expect(e.value, inInclusiveRange(2000, 200000), reason: e.key);
      if (fam == 'AMI') expect(e.value, inInclusiveRange(500, 5000), reason: e.key);
      if (fam == 'CERTIFICAT') expect(e.value, 5000, reason: e.key);
      if (e.key.startsWith('IMG-IRM')) expect(e.value, inInclusiveRange(120000, 200000), reason: e.key);
    }
  });

  test('une version est immuable : le prix d’une version posée ne se réécrit pas, une correction AJOUTE une version', () {
    final m = neuf();
    final versions = m.collection(tarCollectionVersions);
    final refus = tarGardeVersion('modifier', {...versions.parId('HO01@2026-12-03@1')!, 'prixNonAssure': 99999}, versions.parId('HO01@2026-12-03@1'));
    expect(refus, contains('IMMUABLE'));
  });
}
