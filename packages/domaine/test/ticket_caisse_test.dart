// Le ticket de caisse 80 mm suit le modèle remis par la Direction (06/12/2026) : en-tête lu dans l'identité, bloc fiscal d'une pièce normalisée, opérateur, type de vente,
// assureur, assuré, « FACTURE », lignes avec groupe de taxe, total, montant en lettres, cadre des parts, pied. Données fictives.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  setUp(() => IdentiteClinique.appliquer({
        'nomCourt': 'CLINIQUE DE L’ESSAI',
        'activite': 'Services Médicaux',
        'slogan': '',
        'rccm': 'RB/XXX/26 B 0001',
        'ifu': '0000000000000',
        'bp': 'BP : 000 VILLE',
        'telephones': ['00 00 00 01', '00 00 00 02'],
        'formuleArrete': 'Arrêté la présente facture à la somme de',
        'formulePolitesse': 'Bon rétablissement',
      }));
  tearDown(IdentiteClinique.reinitialiser);

  // Les montants s'impriment au format français (espace fine entre les milliers) : la comparaison se fait sur des espaces simples.
  String plat(String x) => x.replaceAll(' ', ' ').replaceAll(' ', ' ');

  const lignes = [
    LigneArticle(designation: 'Consultation de cardiologie', quantite: 1, prixUnitaire: 15000, montant: 15000, groupeTaxe: 'A'),
    LigneArticle(designation: 'Électrocardiogramme', quantite: 2, prixUnitaire: 7350, montant: 14700),
  ];
  final date = DateTime(2026, 12, 4, 10, 22, 31);

  test('facture ASSURANCE normalisée : 29 700 dont 23 760 pour l’assureur et 5 940 pour l’assuré, dans l’ordre du modèle', () {
    final t = lignesTicketCaisse(EntreeTicket(
      operateur: 'AGENT Caisse',
      numeroOperateur: '12',
      numero: 'FN-2026-00042',
      date: date,
      typeVente: 'ASSURANCE',
      assureur: 'COMPAGNIE D’ESSAI',
      patient: 'PATIENT Essai',
      lignes: lignes,
      total: 29700,
      partAssureur: 23760,
      partPatient: 5940,
      regle: 5940,
      modeReglement: 'Espèces',
      bonPriseEnCharge: 'BPC-0007',
      service: 'Cardiologie',
      libellesGroupesTaxe: const {'A': 'Exonéré'},
      mecef: const BlocMecef(nim: 'ED00000000', code: 'ABCD-EFGH-IJKL-MNOP-QRST-UVWX', compteurs: '24398/24401 FV', heure: '04/12/2026 10:22:31', qr: 'F;0000000000000;ABCDEFGH'),
    ));
    expect([for (final l in t) if (l.style != StyleLigne.filet) plat(l.brut)], [
      'CLINIQUE DE L’ESSAI',
      'Services Médicaux',
      'RCCM : RB/XXX/26 B 0001',
      'IFU : 0000000000000',
      'BP : 000 VILLE - Tél. : 00 00 00 01 / 00 00 00 02',
      'F;0000000000000;ABCDEFGH',
      'MECeF NIM : ED00000000',
      'MECeF Compteurs : 24398/24401 FV',
      'MECeF Heure : 04/12/2026 10:22:31',
      'CODE MECeF/DGI',
      'ABCD-EFGH-IJKL-MNOP-QRST-UVWX',
      'OPERATEUR : 12 - AGENT Caisse',
      'TYPE VENTE : ASSURANCE',
      'ASSUREUR : COMPAGNIE D’ESSAI',
      'ASSURE : PATIENT Essai',
      'BON DE PRISE EN CHARGE : BPC-0007',
      'SERVICE : Cardiologie',
      'FACTURE',
      'N° : FN-2026-00042',
      'CONSULTATION DE CARDIOLOGIE (A)',
      '1 x 15 000|15 000',
      'ÉLECTROCARDIOGRAMME ()',
      '2 x 7 350|14 700',
      '[A] Exonéré|15 000',
      'MONTANT TOTAL|29 700',
      'Arrêté la présente facture à la somme de :',
      'Vingt Neuf Mille Sept Cents',
      'PART ASSUREUR|23 760',
      'PART ASSURE|5 940',
      'MONTANT ENCAISSE (Espèces)|5 940',
      'RESTE A PAYER PATIENT|0',
      'BON RÉTABLISSEMENT',
    ]);
    // Le rendu s'appuie sur les styles : titre, QR puis lignes fiscales, cadre des parts, formule d'arrêté, pied.
    StyleLigne style(String brut) => t.firstWhere((l) => plat(l.brut) == brut).style;
    expect(style('CLINIQUE DE L’ESSAI'), StyleLigne.titre);
    expect(style('F;0000000000000;ABCDEFGH'), StyleLigne.qr);
    expect(style('MECeF NIM : ED00000000'), StyleLigne.fiscal);
    expect(style('FACTURE'), StyleLigne.grandTitre);
    expect(style('CONSULTATION DE CARDIOLOGIE (A)'), StyleLigne.designation);
    expect(style('Arrêté la présente facture à la somme de :'), StyleLigne.arrete);
    expect(style('Vingt Neuf Mille Sept Cents'), StyleLigne.lettres);
    expect(style('PART ASSUREUR|23 760'), StyleLigne.paireCadre);
    expect(style('PART ASSURE|5 940'), StyleLigne.paireCadre);
    expect(style('BON RÉTABLISSEMENT'), StyleLigne.pied);
    // Un filet sépare chaque ligne de prestation.
    final i = t.indexWhere((l) => plat(l.brut) == '1 x 15 000|15 000');
    expect(t[i + 1].style, StyleLigne.filet);
    expect(t.where((l) => l.gauche.contains('DUPLICATA')), isEmpty);
    expect(t.where((l) => l.gauche.toLowerCase().contains('remise')), isEmpty, reason: 'aucune remise n’est imprimée');
  });

  test('facture d’un PARTICULIER non normalisée : ni bloc fiscal ni QR, « PARTICULIER », part assureur 0, la date de la pièce est dite', () {
    final t = lignesTicketCaisse(EntreeTicket(
      operateur: 'AGENT Caisse',
      numero: 'FN-2026-00043',
      date: date,
      patient: 'PATIENT Essai',
      lignes: const [LigneArticle(designation: 'Consultation de cardiologie', quantite: 1, prixUnitaire: 29700, montant: 29700)],
      total: 29700,
      partAssureur: 0,
      partPatient: 29700,
      regle: 20000,
    ));
    final brut = [for (final l in t) plat(l.brut)];
    expect(brut.where((x) => x.contains('MECeF')), isEmpty);
    expect(t.where((l) => l.style == StyleLigne.qr), isEmpty);
    expect(
        brut,
        containsAllInOrder([
          'OPERATEUR : AGENT Caisse',
          'TYPE VENTE : COMPTANT',
          'ASSUREUR : PARTICULIER',
          'ASSURE : PATIENT Essai',
          'FACTURE',
          'N° : FN-2026-00043',
          'Date : 04/12/2026 10:22:31',
          'MONTANT TOTAL|29 700',
          'Vingt Neuf Mille Sept Cents',
          'PART ASSUREUR|0',
          'PART ASSURE|29 700',
          'MONTANT ENCAISSE|20 000',
          'RESTE A PAYER PATIENT|9 700',
        ]));
    expect(brut.where((x) => x.startsWith('[')), isEmpty, reason: 'aucun groupe de taxe sur la pièce : aucun récapitulatif');
    expect(brut.where((x) => x.startsWith('BON DE PRISE') || x.startsWith('SERVICE')), isEmpty);
  });

  test('réédition : la mention DUPLICATA suit le numéro ; une identité vide n’imprime ni ligne ni libellé', () {
    IdentiteClinique.appliquer({'activite': '', 'rccm': '', 'formulePolitesse': '', 'bp': '', 'telephones': <String>[]});
    final t = lignesTicketCaisse(EntreeTicket(operateur: 'AGENT', numero: 'FN-1', date: date, total: 1000, partPatient: 1000, duplicata: true));
    final brut = [for (final l in t) plat(l.brut)];
    expect(brut[brut.indexOf('N° : FN-1') + 1], 'DUPLICATA');
    expect(brut.where((x) => x.startsWith('RCCM') || x.startsWith('BP') || x.contains('Tél.')), isEmpty);
    expect(t.where((l) => l.style == StyleLigne.pied), isEmpty);
    expect(brut.where((x) => x.startsWith('ASSURE :')), isEmpty, reason: 'vente sans patient nommé');
  });

  test('double assurance : la facture complémentaire, non normalisée, affiche le numéro et le code MECeF/DGI de la facture n° 1', () {
    final t = lignesTicketCaisse(EntreeTicket(
        operateur: 'AGENT', numero: 'FN-2', date: date, typeVente: 'ASSURANCE', assureur: 'SECONDE COMPAGNIE', total: 5940, partAssureur: 5940, partPatient: 0, factureParente: 'FN-1', codeMecefParente: 'ABCD-EFGH'));
    final brut = [for (final l in t) l.brut];
    expect(brut, containsAllInOrder(['N° : FN-2', 'Complément de la facture N° FN-1', 'CODE MECeF/DGI : ABCD-EFGH']));
    expect(brut.where((x) => x.startsWith('MECeF NIM')), isEmpty, reason: 'elle n’a pas de bloc fiscal propre');
  });

  test('montant en lettres du ticket : mots en capitale initiale, sans trait d’union ni devise', () {
    expect(montantEnLettresTicket(29700), 'Vingt Neuf Mille Sept Cents');
    expect(montantEnLettresTicket(5940), 'Cinq Mille Neuf Cent Quarante');
    expect(montantEnLettresTicket(0), 'Zéro');
  });
}
