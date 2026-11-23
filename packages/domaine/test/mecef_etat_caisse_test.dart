import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// Décision AX (23/11/2026) : l'état de la caisse vu de la MECeF. Cas écrits à la main (aucune donnée de clinique).
void main() {
  PieceCaisseMecef f(String n, {num? paye, String? paiement, String? mecef, bool proforma = false}) =>
      PieceCaisseMecef(numero: n, montantPaye: paye, statutPaiement: paiement, statutMecef: mecef, proforma: proforma);

  test('une vente encaissée (montant payé positif) compte tant que sa facture n\'est pas normalisée', () {
    final e = etatCaisseMecef([
      f('A', paye: 1000, mecef: 'en_attente'),
      f('B', paye: 500, mecef: 'valide'),
      f('C', paye: 0, mecef: 'en_attente'),
      f('D', paye: 300, mecef: 'rejete'),
      f('E', paye: 700, mecef: 'sans_objet'),
      f('F', paye: 900, proforma: true),
    ], const []);
    expect(e.ventes, 2);
    expect(e.ventesMontant, 1300);
    expect(e.parEtat, {'en_attente': 1, 'refusee': 1});
    expect(e.nonCalculable, isFalse);
  });

  test('les avoirs en attente se comptent À PART, et seuls ceux en attente', () {
    final e = etatCaisseMecef(const [], [
      const AvoirCaisseMecef(reference: 'AV1', montant: 200, statutMecef: 'en_attente'),
      const AvoirCaisseMecef(reference: 'AV2', montant: 50, statutMecef: 'valide'),
    ]);
    expect(e.avoirs, 1);
    expect(e.avoirsMontant, 200);
    expect(e.ventes, 0);
    expect(e.ventesMontant, 0, reason: 'sans pièce le total est connu : zéro');
  });

  test('un montant inconnu rend le total « Non calculable » (null), jamais zéro', () {
    final e = etatCaisseMecef([f('A', paye: 1000), f('B', paiement: 'soldee')], [const AvoirCaisseMecef(statutMecef: 'en_attente')]);
    expect(e.ventes, 2);
    expect(e.ventesIncalculables, 1);
    expect(e.ventesMontant, isNull);
    expect(e.avoirsMontant, isNull);
    expect(e.nonCalculable, isTrue);
  });

  test('sans montant, seul le statut « soldée » dit qu\'une vente est encaissée', () {
    final e = etatCaisseMecef([f('A', paiement: 'impayee'), f('B', paiement: 'soldee')], const []);
    expect(e.ventes, 1);
  });
}
