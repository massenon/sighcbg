// MODULE RH, lot 4 (24/11/2026) : les deux aides du domaine que les écrans de rémunération appellent (dernière période de paie validée, montant tiré d'un pourcentage), et le geste
// réservé « Régler la grille salariale » (origine proposée : DAF et Direction, réglable).
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  group('dernierePeriodePaieValidee', () {
    final bulletins = [
      {'id': 'B1', 'employeId': 'A', 'annee': 2026, 'mois': 7, 'statutBulletin': 'valide'},
      {'id': 'B2', 'employeId': 'A', 'annee': 2026, 'mois': 8, 'statutBulletin': 'diffuse'},
      {'id': 'B3', 'employeId': 'A', 'annee': 2026, 'mois': 9, 'statutBulletin': 'a_valider'},
      {'id': 'B4', 'employeId': 'B', 'annee': 2026, 'mois': 10, 'statutBulletin': 'valide'},
      {'id': 'B5', 'employeId': 'A', 'annee': 2026, 'mois': 11, 'statutBulletin': 'valide', 'statut': 'archive'},
    ];
    test('la plus récente période validée ou diffusée (mois 0 à 11 vers AAAA-MM)', () {
      expect(dernierePeriodePaieValidee(bulletins), '2026-11');
    });
    test('par agent : la paie validée des autres ne fige pas cet agent ; un bulletin à valider ou archivé ne compte pas', () {
      expect(dernierePeriodePaieValidee(bulletins, agentId: 'A'), '2026-09');
      expect(dernierePeriodePaieValidee(bulletins, agentId: 'C'), isNull);
    });
    test('aucune paie validée : null (aucun refus PAIE_DEJA_VALIDEE)', () {
      expect(dernierePeriodePaieValidee(const []), isNull);
    });
    test('branchée sur la proposition : une date d’effet dans la dernière période validée est refusée, la suivante passe', () {
      final p = dernierePeriodePaieValidee(bulletins, agentId: 'A');
      ResultatRemuneration proposer(String effet) => proposerRemuneration(
          id: 'R', agentId: 'A', lignes: const [], nouveauMontant: 110000, motif: motifRemMerite, dateEffet: effet, auteur: 'X', peutProposer: true, aujourdhui: '2026-11-24', montantDossier: 100000, dernierePeriodeValidee: p);
      final r = proposer('2026-09-15');
      expect(r.refus?.code, 'PAIE_DEJA_VALIDEE');
      expect(r.refus?.extra['periode'], '2026-09');
      expect(proposer('2026-10-01').ok, isTrue);
    });
  });

  group('montantDepuisPourcentage', () {
    test('arrondi au franc', () {
      expect(montantDepuisPourcentage(100000, 5), 105000);
      expect(montantDepuisPourcentage(90000, 3.5), 93150);
      expect(montantDepuisPourcentage(123457, 2.5), 126543);
    });
    test('_____ sans ancien montant (jamais zéro)', () {
      expect(montantDepuisPourcentage(null, 5), isNull);
      expect(montantDepuisPourcentage(0, 5), isNull);
      expect(montantDepuisPourcentage(100000, null), isNull);
    });
  });

  test('paramètres de la prime et des congés d’ancienneté : réglables à l’écran (famille « rh » du panneau générique ; taux et seuil par la confirmation fiscale), aucun inventé', () {
    for (final cle in ['rh.primeAnciennetePlafondAns', 'rh.congesAnciennete', 'rh.effectifCibleBloquant']) {
      final d = definitionDeParametre(cle)!;
      expect(d.famille, 'rh', reason: cle);
      expect(parFamillesReglageDedie.contains(d.famille), isFalse, reason: '$cle se règle au panneau « Paramètres »');
    }
    expect(definitionDeParametre('rh.congesAnciennete')!.defaut, '', reason: 'aucun palier inventé');
    expect(definitionDeParametre('rh.primeAnciennetePlafondAns')!.defaut, 0, reason: '0 : aucun plafond');
    for (final cle in [paiCleAncienneteTaux, paiCleAncienneteSeuil]) {
      expect(definitionDeParametre(cle)!.famille, paiFamilleBaremes, reason: '$cle : réglage dédié (confirmation fiscale)');
    }
  });

  test('« Régler la grille salariale » : la RH, la DAF et la Direction d’origine (Direction, 24/11/2026), et l’administrateur (demande du 13/12/2026) ; une fiche de rôle retire', () {
    final d = DroitsGestes(fiches: const []);
    expect(d.rolesAvec(gesteRhReglerGrille, const ['admin', 'rh', 'da', 'direction', 'comptable']), ['admin', 'rh', 'da', 'direction']);
    expect(gesteReserve(gesteRhReglerGrille)?.module, 'M10');
    final f = DroitsGestes(fiches: const [
      {'id': 'R1', 'role': 'rh', 'statut': 'actif', 'droitsGestes': {gesteRhReglerGrille: false}}
    ]);
    expect(f.peut('rh', gesteRhReglerGrille), isFalse);
  });
}
