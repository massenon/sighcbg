import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  group('couverture et statut financier', () {
    test('M10 > M9 > particulier', () {
      expect(csCouverturePatient({'personnelId': 'AG1', 'assureur': 'X'}), 'm10');
      expect(csCouverturePatient({'assureur': 'X'}), 'm9');
      expect(csCouverturePatient({}), 'particulier');
      expect(csCouverturePatient(null), 'particulier');
    });
    test('factures : M10, MECeF, réglé, partiel, à régler, sans facture', () {
      expect(csStatutFinancierFactures([]), 'sans_facture');
      expect(csStatutFinancierFactures([{'statutPaiement': 'impayee'}]), 'a_regler');
      expect(csStatutFinancierFactures([{'statutPaiement': 'partielle'}]), 'partiel');
      expect(csStatutFinancierFactures([{'statutPaiement': 'soldee'}]), 'regle');
      expect(csStatutFinancierFactures([{'statutPaiement': 'soldee', 'numeroMecef': 'M-1'}]), 'facture_mecef');
      expect(csStatutFinancierFactures([{'statutPaiement': 'soldee', 'priseEnChargePersonnel': true, 'numeroMecef': 'M-1'}]), 'pris_en_charge');
      expect(csStatutFinancierFactures([{'statutPaiement': 'soldee', 'statut': 'archive'}]), 'sans_facture');
    });
    test('dossier : lu sur les factures de ses ordonnances', () {
      final d = {'id': 'D1', 'ordonnanceIds': ['O1']};
      final o = [{'id': 'O1', 'factureId': 'F1'}];
      expect(csStatutFinancierDossier(d, ordonnances: o, factures: [{'id': 'F1', 'statutPaiement': 'impayee'}]), 'a_regler');
      expect(csStatutFinancierDossier(d, ordonnances: o, factures: [{'id': 'F2', 'statutPaiement': 'soldee'}]), 'sans_facture');
    });
  });

  group('examens prescrits (laboratoire + imagerie)', () {
    final factures = [
      {'id': 'F1', 'statutPaiement': 'impayee'},
      {'id': 'F2', 'statutPaiement': 'soldee', 'numeroMecef': 'M-2'},
    ];
    final ordonnances = [{'id': 'O1', 'factureId': 'F1'}, {'id': 'O2', 'factureId': 'F2'}];
    test('statuts du laboratoire', () {
      final l = csExamensPrescrits(analyses: [
        {'id': 'A1', 'ordonnanceId': 'O1', 'etatAnalyse': 'en_attente', 'bloqueParPaiement': true},
        {'id': 'A2', 'ordonnanceId': 'O2', 'etatAnalyse': 'attente_prelevement', 'bloqueParPaiement': false},
        {'id': 'A3', 'ordonnanceId': 'O2', 'etatAnalyse': 'preleve'},
        {'id': 'A4', 'ordonnanceId': 'O2', 'etatAnalyse': 'valide'},
        {'id': 'A5', 'statut': 'archive', 'etatAnalyse': 'valide'},
      ], imagerie: const [], ordonnances: ordonnances, factures: factures);
      expect([for (final x in l) x['statutExamen']], ['prescrit', 'facture', 'en_cours', 'resultat_valide']);
      expect(l[1]['financier'], 'facture_mecef');
      expect(l[3]['resultatConsultable'], isTrue);
      expect(l[0]['resultatConsultable'], isFalse);
    });
    test('statuts de l’imagerie, compte rendu rendu = résultat validé', () {
      final l = csExamensPrescrits(analyses: const [], imagerie: [
        {'id': 'I1', 'statut': 'demandee', 'bloqueParPaiement': true, 'factureId': 'F1'},
        {'id': 'I2', 'statut': 'payee'},
        {'id': 'I3', 'statut': 'executee'},
        {'id': 'I4', 'statut': 'validee'},
        {'id': 'I5', 'statut': 'executee'},
      ], factures: factures, comptesRendusImagerie: [
        {'demandeImagerieId': 'I5', 'statut': 'rendu'}
      ]);
      expect([for (final x in l) x['statutExamen']], ['prescrit', 'facture', 'en_cours', 'resultat_valide', 'resultat_valide']);
      expect(l.first['source'], 'imagerie');
    });
    test('résultats en attente d’un dossier', () {
      final d = {'id': 'D1', 'ordonnanceIds': ['O2'], 'etat': 'attente_labo'};
      expect(csResultatsEnAttente(d, ordonnances: ordonnances, analyses: [{'id': 'A', 'ordonnanceId': 'O2', 'etatAnalyse': 'preleve'}], imagerie: const []), isTrue);
      expect(csResultatsEnAttente(d, ordonnances: ordonnances, analyses: [{'id': 'A', 'ordonnanceId': 'O2', 'etatAnalyse': 'valide'}], imagerie: const []), isFalse);
      expect(csResultatsEnAttente({'etat': 'attente_labo'}, ordonnances: const [], analyses: const [], imagerie: const []), isTrue);
    });
  });

  test('paiement d’un soin : trois valeurs et M10', () {
    expect(csStatutPaiementSoin({'statutPaiement': 'impayee'}), 'non_reglee');
    expect(csStatutPaiementSoin({'statutPaiement': 'payee'}), 'reglee');
    expect(csStatutPaiementSoin({'statutPaiement': 'impayee', 'factureId': 'F'}, factures: [{'id': 'F', 'statutPaiement': 'partielle'}]), 'partielle');
    expect(csStatutPaiementSoin({'factureId': 'F'}, factures: [{'id': 'F', 'priseEnChargePersonnel': true}]), 'pris_en_charge');
  });
}
