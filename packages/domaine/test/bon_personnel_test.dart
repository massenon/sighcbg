// LE BON DE PRISE EN CHARGE DU PERSONNEL (gabarit 80 mm de la Direction, 06/12/2026) : interne, NON FISCALISÉ. Le rendu est éprouvé ligne par ligne : agent seul, ayant droit,
// médicament au PAMP, et l'ABSENCE de tout champ fiscal. L'identité est une identité d'essai (aucune donnée de clinique).
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  final date = DateTime(2026, 12, 6, 9, 30, 15);
  final identite = IdentiteImprimee.depuisFiche({
    'sigle': 'ESSAI', 'nom': 'Clinique d’essai', 'activite': 'Services Médicaux', 'rccm': 'RCCM-ESSAI', 'ifu': '0000000000000', 'bp': 'BP 00',
    'telephones': ['00 00 00 00'], 'formulePolitesse': 'Formule de pied d’essai',
  });
  List<String> brut(EntreeBonPersonnel b) => [for (final l in lignesBonPersonnel(b, identite: identite)) l.brut];
  const consultation = LigneBonPersonnel(designation: 'Consultation', service: 'Médecine', quantite: 1, valeur: 3000);
  const medicament = LigneBonPersonnel(designation: 'Paracétamol', service: 'Pharmacie', quantite: 2, valeur: 450, medicament: true);

  test('agent seul : identité, bandeau, N° du bon, « Lui-même (Titulaire) », valorisation, 100 %, net 0, contrôle interne, pied de l’identité', () {
    final b = EntreeBonPersonnel(numero: 'BM10-0001', date: date, agent: 'AGENT Essai', matricule: 'M12', serviceAgent: 'Laboratoire', operateur: 'Caissier', numeroOperateur: '7', lignes: const [consultation]);
    final l = brut(b);
    final qr = 'M10|ESSAI|BM10-0001|M12|2026-12-06|3000';
    expect(l, containsAllInOrder([
      'Services Médicaux', 'RCCM : RCCM-ESSAI', 'IFU : 0000000000000',
      '********************************', 'BON DE PRISE EN CHARGE INTERNE', '********************************',
      'N° Bon M10 : BM10-0001', 'Date/Heure : 06/12/2026 09:30:15', 'Opérateur : 7 - Caissier',
      'AGENT TITULAIRE', 'Nom : AGENT Essai', 'Matricule : M12', 'Service : Laboratoire', 'BÉNÉFICIAIRE SOIGNÉ', 'Lui-même (Titulaire)',
      'DÉSIGNATION|QTÉ|SERVICE|VAL. STAT.', 'CONSULTATION|1|Médecine|${money(3000, avecDevise: false)}',
      'VALORISATION STATISTIQUE|${money(3000, avecDevise: false)}', 'Prise en charge Clinique|100 %', 'NET À PAYER PAR LE BÉNÉFICIAIRE|0 FCFA',
      '[ CONTRÔLE INTERNE M10 ]', qr, 'ID : $qr', 'Valable pour exécution : Labo / Pharmacie', 'FORMULE DE PIED D’ESSAI',
    ]));
    expect(l.any((x) => x.contains('PAMP')), isFalse, reason: 'aucun médicament : pas de note');
    // Correction de la Direction (06/12/2026) : le bandeau ne porte qu'une ligne, et aucun rappel au-dessus du pied.
    expect(l.any((x) => x.contains('MODULE M10') || x.contains('HORS COMPTABILITÉ') || x.contains('NE PAS COMPTABILISER')), isFalse);
    expect(lignesBonPersonnel(b, identite: identite).where((x) => x.style == StyleLigne.qr).single.gauche, qr);
  });

  test('ayant droit : nom complet, lien et n° de dossier', () {
    final l = brut(EntreeBonPersonnel(
        numero: 'BM10-0002', date: date, agent: 'AGENT Essai', matricule: 'M12', beneficiaire: 'ENFANT Essai', lienBeneficiaire: 'Enfant', dossierBeneficiaire: 'DOS/9', lignes: const [consultation]));
    expect(l, containsAllInOrder(['BÉNÉFICIAIRE SOIGNÉ', 'Nom : ENFANT Essai', 'Lien : Enfant', 'N° de dossier : DOS/9']));
    expect(l, isNot(contains('Lui-même (Titulaire)')));
  });

  test('médicament au PAMP : marqué « * », note RG-02 ; une prestation à valoriser n’est pas comptée pour zéro', () {
    final b = EntreeBonPersonnel(numero: 'BM10-0003', date: date, agent: 'AGENT Essai', matricule: 'M12', lignes: const [consultation, medicament, LigneBonPersonnel(designation: 'Analyse')]);
    final l = brut(b);
    expect(l, contains('PARACÉTAMOL *|2|Pharmacie|${money(450, avecDevise: false)}'));
    expect(l, contains('ANALYSE|1|—|à valoriser'));
    expect(l, contains('* Médicaments valorisés au PAMP (prix d’achat, sans marge). Hors recettes et hors comptabilité SYSCOHADA.'));
    expect(b.valeurStatistique, 3450);
    expect(l, contains('1 prestation(s) à valoriser : non comptée(s) pour zéro'));
    expect(l, contains('ID : M10|ESSAI|BM10-0003|M12|2026-12-06|3450'));
  });

  test('aucun champ fiscal : ni NIM, ni compteurs, ni code MECeF/DGI, ni groupe de taxe, ni « normalisée », ni « FACTURE »', () {
    final b = EntreeBonPersonnel(numero: 'BM10-0004', date: date, agent: 'AGENT Essai', matricule: 'M12', lignes: const [consultation, medicament]);
    // Par le circuit du ticket de caisse, même avec un bloc fiscal et des groupes passés par erreur : le bon ne les imprime jamais.
    final e = entreeBonPersonnel(b);
    final viaTicket = [for (final x in lignesTicketCaisse(e, identite: identite)) x.brut];
    expect(viaTicket, brut(b), reason: 'le ticket de caisse rend le bon, pas une facture');
    for (final x in viaTicket) {
      expect(RegExp(r'NIM|Compteurs|MECeF|DGI|normalis|FACTURE|\[[A-F]\]|\([A-F]\)|TYPE VENTE|ASSUREUR', caseSensitive: false).hasMatch(x), isFalse, reason: x);
    }
    expect(e.mecef, isNull);
    expect(e.baseMecef, isNull);
  });

  test('le bon construit depuis une pièce : part du personnel, médicament, ligne à valoriser, ayant droit ; nom du fichier PDF', () {
    final b = bonPersonnelDePiece({
      'lignes': [
        {'designation': 'Consultation', 'quantite': 1, 'prixUnitaire': 3000, 'montant': 3000, 'partPersonnel': 3000, 'secteur': 'Médecine', 'categorie': 'consultation'},
        {'designation': 'Paracétamol', 'quantite': 2, 'prixUnitaire': 225, 'montant': 450, 'partPersonnel': 450, 'categorie': 'medicament'},
        {'designation': 'Analyse', 'quantite': 1, 'prixAValoriser': true},
      ]
    }, numero: 'BM10-0005', date: date, agent: {'nom': 'AGENT', 'prenom': 'Essai', 'matricule': 'M12', 'service': 'Laboratoire'}, beneficiaire: {'nom': 'ENFANT', 'prenom': 'Essai', 'code': 'DOS/9'}, lien: 'Enfant');
    expect(b.agent, 'AGENT Essai');
    expect(b.beneficiaire, 'ENFANT Essai');
    expect(b.dossierBeneficiaire, 'DOS/9');
    expect([for (final l in b.lignes) l.valeur], [3000, 450, null]);
    expect([for (final l in b.lignes) l.medicament], [false, true, false]);
    expect(b.valeurStatistique, 3450);
    expect(nomFichierBonPersonnel('BM10-0005'), 'Bon_M10_BM10-0005');
    expect(nomFichierBonPersonnel('BM10/00 05'), 'Bon_M10_BM10-00-05');
    expect(qrBonPersonnel(codeClinique: 'ES|SAI', numero: 'B1', matricule: 'M12', date: date, montant: 10), 'M10|ES SAI|B1|M12|2026-12-06|10');
  });
}
