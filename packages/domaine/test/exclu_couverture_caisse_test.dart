// Raccord du 07/12/2026 : une prestation ou un produit EXCLU par la convention de la compagnie (actes exclus, produits exclus du souscripteur) n'est pas pris en
// charge à la caisse : part assureur nulle, le patient paie tout ; la ligne émise le porte (`exclu`) et la facture et le ticket impriment « Exclu de la couverture ».
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

typedef F = Map<String, Object?>;

void main() {
  const patient = <String, Object?>{'id': 'P1', 'nom': 'ESSAI', 'prenom': 'Un', 'code': 'ESSAI/1/26', 'assureur': 'AAA', 'souscripteurId': 'S1', 'carteExpiration': '2026-12-31'};
  const souscripteurs = <F>[
    {'id': 'S1', 'nom': 'Souscripteur Un', 'assureur': 'AAA', 'police': 'POL-1', 'actesExclus': ['Check-up'], 'produitsExclus': ['Gants']}
  ];
  const couverture = <String, Object?>{'id': 'COU1', 'patientId': 'P1', 'assureur': 'AAA', 'souscripteurId': 'S1', 'carteExpiration': '2026-12-31', 'debut': '2026-01-01'};
  const garanties = <F>[
    {'id': 'G1', 'souscripteurId': 'S1', 'assureur': 'AAA', 'categorie': 'consultation', 'libelle': 'Consultations', 'taux': 80, 'plafond': null, 'unitePlafond': null},
    {'id': 'G2', 'souscripteurId': 'S1', 'assureur': 'AAA', 'categorie': 'pharmacie', 'libelle': 'Pharmacie', 'taux': 80, 'plafond': null, 'unitePlafond': null},
  ];
  F ligne(String designation, String categorie, num prix) => {'designation': designation, 'categorie': categorie, 'quantite': 1, 'prixUnitaire': prix};

  test('la cascade : un acte et un produit exclus ont une part assureur nulle, le reste est couvert', () {
    final t = totauxEmission(
        patient: patient,
        lignes: [ligne('Consultation générale', 'consultation', 10000), ligne('Check-up complet', 'consultation', 20000), ligne('Gants stériles', 'pharmacie', 1000)],
        date: '2026-08-10',
        couvertures: [couverture],
        souscripteurs: souscripteurs,
        garanties: garanties);
    expect(t.partAssureur, 8000);
    expect(t.partPatient, 2000 + 20000 + 1000);
    expect([for (final l in t.repartition.lignes) l['exclu'] == true], [false, true, true]);
  });

  test('la pièce émise porte `exclu` sur la ligne exclue ; le patient paie tout ; le ticket et la facture le disent', () {
    final r = emettreFacture(
        patient: patient,
        lignes: [ligne('Consultation générale', 'consultation', 10000), ligne('Gants stériles', 'pharmacie', 1000)],
        dateRepartition: '2026-08-10',
        dateFacture: '2026-08-10',
        type: 'Consultation',
        mode: 'especes',
        rangDebut: 0,
        couvertures: [couverture],
        souscripteurs: souscripteurs,
        garanties: garanties);
    final lignes = [for (final p in r.pieces) for (final l in (p['lignes'] as List)) (l as Map).cast<String, Object?>()];
    final gants = lignes.singleWhere((l) => l['designation'] == 'Gants stériles');
    expect(gants['exclu'], isTrue);
    expect(gants['partAssureur'], 0);
    expect(gants['partPatient'], 1000);
    final consultation = lignes.singleWhere((l) => l['designation'] == 'Consultation générale');
    expect(consultation.containsKey('exclu'), isFalse);
    expect(consultation['partAssureur'], 8000);

    final entree = EntreeTicket(
        operateur: 'Caissier',
        numero: 'FN-2026-00001',
        date: DateTime(2026, 8, 10),
        lignes: [
          for (final l in lignes)
            LigneArticle(
                designation: '${l['designation']}',
                quantite: l['quantite'] as num,
                prixUnitaire: l['prixUnitaire'] as num,
                montant: l['montant'] as num,
                mention: l['exclu'] == true ? mentionExcluCouverture : '')
        ]);
    for (final rendu in [lignesTicket(entree), lignesTicketCaisse(entree)]) {
      final textes = [for (final x in rendu) x.brut];
      expect(textes.where((t) => t.contains('Exclu de la couverture')), hasLength(1), reason: 'une seule ligne exclue');
    }
  });
}
