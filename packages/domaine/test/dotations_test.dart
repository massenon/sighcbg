// Dotations, dons & gratuités (Direction, 08/12/2026) : solde d'enveloppe jamais négatif, plafond au reliquat (recette, test 2), périmètre, expiration, validation, prise en charge
// approuvée, seuil de la Direction, motif « personnel » refusé (ce n'est pas un don), écritures équilibrées (comptes proposés), lots donnés FEFO, étanchéité au comptoir (recette,
// test 1), rapport du donateur (recette, test 3). Vecteurs : test/vecteurs/dotations.json.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

typedef M = Map<String, Object?>;

M mp(Object? v) => {...(v as Map).cast<String, Object?>()};

List<List<Object?>> lignes(List<M> e) => [for (final x in e) [x['compte'], x['debit'], x['credit']]];

void main() {
  final v = lireVecteurs('dotations');
  final jour = '${v['jour']}';
  final env = mp(v['enveloppe']);
  final pec = mp(v['pec']);
  final att = mp(v['attendus']);
  final refus = mp(att['refus']);
  final v70 = mp(v['versement70']);

  group('enveloppe : solde, état, plafond', () {
    test('le solde décrémente à chaque soin réglé et ne devient jamais négatif', () {
      expect(dotSolde(env, const []), 100000);
      expect(dotSolde(env, [v70]), att['soldeApres70']);
      expect(dotSolde({...env, 'montant': 50000}, [v70]), 0, reason: 'jamais négatif');
      expect(dotStatutEnveloppe({...env, 'montant': 70000}, versements: [v70], jour: jour), dotEnvEpuisee);
      expect(dotStatutEnveloppe(env, versements: [v70], jour: jour), dotEnvActive);
    });

    test('une contre-passation rend le montant à l’enveloppe (une source : les versements)', () {
      final cp = {'id': 'VRS2', 'sens': 'contrepassation', 'annule': 'VRS1', 'type': 'dotation', 'montant': 70000};
      expect(dotSolde(env, [v70, cp]), 100000);
    });

    test('recette, test 2 : 70 000 puis 40 000 sur 100 000 → la seconde est limitée au reliquat (30 000), 10 000 restent au patient', () {
      final p = dotPlafonner(40000, dotSolde(env, [v70]));
      expect(p.dotation, mp(att['plafond40'])['dotation']);
      expect(p.patient, mp(att['plafond40'])['patient']);
      final r = dotRefusImputation(env, 40000, jour: jour, versements: [v70]);
      expect(r!.code, refus['soldeInsuffisant']);
      expect(r.geste, contains('30'));
      expect(dotRefusImputation(env, 30000, jour: jour, versements: [v70]), isNull);
    });

    test('expirée, non validée, clôturée, non financière : refus nommés', () {
      expect(dotRefusImputation({...env, 'dateExpiration': '2026-12-07'}, 1000, jour: jour)!.code, refus['expiree']);
      expect(dotStatutEnveloppe({...env, 'dateExpiration': '2026-12-07'}, jour: jour), dotEnvExpiree);
      expect(dotRefusImputation({...env, 'validee': false}, 1000, jour: jour)!.code, refus['nonValidee']);
      expect(dotRefusImputation({...env, 'statutEnveloppe': 'cloturee'}, 1000, jour: jour)!.code, refus['cloturee']);
      expect(dotRefusImputation({...env, 'type': 'nature'}, 1000, jour: jour)!.code, 'DOT_ENVELOPPE_NON_FINANCIERE');
      expect(dotRefusImputation(null, 1000, jour: jour)!.code, 'DOT_ENVELOPPE_INTROUVABLE');
      expect(dotRefusImputation(env, 0, jour: jour)!.code, 'DOT_MONTANT_INVALIDE');
    });

    test('périmètre : seules les parts patient des lignes du périmètre sont éligibles ; vide = tout service', () {
      final f = mp(v['facture70']);
      expect(dotMontantEligible(f, const ['maternite']), att['eligibleFacture70']);
      expect(dotMontantEligible(f, const []), 75000);
      expect(dotMontantEligible(f, const ['pharmacie']), 0);
      expect(dotLibellePerimetre(const []), 'Tout service');
    });

    test('filtres avancés : type, donateur, état lu, affectation', () {
      final fi = mp(v['fondsInterne']);
      final l = [env, fi, {...env, 'id': 'ENV9', 'dateExpiration': '2026-01-01'}];
      expect(dotFiltrerEnveloppes(l, statut: dotEnvExpiree, jour: jour).map((e) => e['id']), ['ENV9']);
      expect(dotFiltrerEnveloppes(l, affectation: 'pharmacie', jour: jour).map((e) => e['id']), ['ENV2'], reason: 'tout service couvre la pharmacie');
      expect(dotFiltrerEnveloppes(l, donateurId: 'DNT2', jour: jour).length, 1);
    });
  });

  group('passerelle de caisse : le versement « Dotation / Fonds social » (payeur, jamais une remise)', () {
    ({String type, num montant, String? modalite}) s(num m) => (type: dotCodeTypeVersement, montant: m, modalite: 'MV-ENV1');

    test('prise en charge approuvée, dans le périmètre et le solde : passe', () {
      expect(dotControlerVersementsCaisse(facture: mp(v['facture70']), saisis: [s(70000)], enveloppes: [env], versements: const [], pecs: [pec], jour: jour), isNull);
    });

    test('au-delà du solde (recette, test 2) : refus qui nomme le reliquat', () {
      final r = dotControlerVersementsCaisse(facture: mp(v['facture40']), saisis: [s(40000)], enveloppes: [env], versements: [v70], pecs: [pec], jour: jour);
      expect(r!.code, refus['soldeInsuffisant']);
      expect(dotControlerVersementsCaisse(facture: mp(v['facture40']), saisis: [s(30000)], enveloppes: [env], versements: [v70], pecs: [pec], jour: jour), isNull);
    });

    test('hors périmètre : une enveloppe « maternité » ne règle pas l’analyse', () {
      final r = dotControlerVersementsCaisse(facture: mp(v['facture70']), saisis: [s(75000)], enveloppes: [env], versements: const [], pecs: [pec], jour: jour);
      expect(r!.code, refus['horsPerimetre']);
    });

    test('sans prise en charge approuvée ni campagne ouverte : refus ; une campagne ouverte de l’enveloppe suffit', () {
      final r = dotControlerVersementsCaisse(facture: mp(v['facture70']), saisis: [s(1000)], enveloppes: [env], versements: const [], pecs: const [], jour: jour);
      expect(r!.code, refus['pecAbsente']);
      final camp = {'id': 'CMP1', 'enveloppeId': 'ENV1', 'dateDebut': jour, 'dateFin': jour, 'statutCampagne': 'ouverte'};
      expect(dotControlerVersementsCaisse(facture: mp(v['facture70']), saisis: [s(1000)], enveloppes: [env], versements: const [], campagnes: [camp], jour: jour), isNull);
      expect(dotControlerVersementsCaisse(facture: mp(v['facture70']), saisis: [s(1000)], enveloppes: [env], versements: const [], campagnes: [{...camp, 'statutCampagne': 'cloturee'}], jour: jour)!.code, refus['pecAbsente']);
    });

    test('taux accordé de 50 % : la part de l’enveloppe ne dépasse pas la moitié des prestations éligibles', () {
      final r = dotControlerVersementsCaisse(facture: mp(v['facture70']), saisis: [s(40000)], enveloppes: [env], versements: const [], pecs: [{...pec, 'taux': 50}], jour: jour);
      expect(r!.code, refus['horsPerimetre']);
      expect(dotControlerVersementsCaisse(facture: mp(v['facture70']), saisis: [s(35000)], enveloppes: [env], versements: const [], pecs: [{...pec, 'taux': 50}], jour: jour), isNull);
    });

    test('un autre type de versement ne passe pas par ce contrôle ; enveloppe non choisie : refus', () {
      expect(dotControlerVersementsCaisse(facture: mp(v['facture70']), saisis: [(type: 'especes', montant: 1, modalite: null)], enveloppes: const [], versements: const [], jour: jour), isNull);
      expect(dotControlerVersementsCaisse(facture: mp(v['facture70']), saisis: [(type: dotCodeTypeVersement, montant: 1, modalite: null)], enveloppes: [env], versements: const [], jour: jour)!.code,
          'DOT_ENVELOPPE_A_CHOISIR');
    });
  });

  group('prises en charge sociales', () {
    test('le motif « personnel » est refusé : les soins du personnel ne sont pas un don (bon non fiscalisé)', () {
      expect(() => dotControlerDemande({...pec, 'motif': 'personnel'}, enveloppe: env, jour: jour), throwsA(isA<DotRefus>().having((r) => r.code, 'code', refus['motifPersonnel'])));
    });

    test('taux, montant, justificatif d’indigence, enveloppe valide : refus nommés', () {
      expect(() => dotControlerDemande({...pec, 'taux': 0}, enveloppe: env, jour: jour), throwsA(isA<DotRefus>()));
      expect(() => dotControlerDemande({...pec, 'montantEstime': 0}, enveloppe: env, jour: jour), throwsA(isA<DotRefus>()));
      expect(() => dotControlerDemande({...pec, 'enquete': const {}}, enveloppe: env, jour: jour), throwsA(isA<DotRefus>().having((r) => r.code, 'code', 'DOT_ENQUETE_INCOMPLETE')));
      expect(() => dotControlerDemande(pec, enveloppe: {...env, 'validee': false}, jour: jour), throwsA(isA<DotRefus>().having((r) => r.code, 'code', refus['nonValidee'])));
      dotControlerDemande(pec, enveloppe: env, jour: jour);
      dotControlerDemande(pec, enveloppe: mp(mp(v['stock'])['enveloppeNature']), jour: jour);
    });

    test('recette : au-delà du seuil, seule la Direction (geste) approuve ; en deçà, un autre que le demandeur', () {
      final d = {...pec, 'statutPec': dotPecDemandee, 'demandeur': 'Agent social'};
      expect(() => dotApprouver(d, peutAccorder: false, seuil: 50000, auteur: 'Autre', date: jour), throwsA(isA<DotRefus>().having((r) => r.code, 'code', refus['validationDirection'])));
      expect(dotApprouver(d, peutAccorder: true, seuil: 50000, auteur: 'Direction', date: jour)['statutPec'], dotPecApprouvee);
      final petit = {...d, 'montantEstime': 20000};
      expect(dotApprouver(petit, peutAccorder: false, seuil: 50000, auteur: 'Autre', date: jour)['validateur'], 'Autre');
      expect(() => dotApprouver(petit, peutAccorder: false, seuil: 50000, auteur: 'Agent social', date: jour), throwsA(isA<DotRefus>().having((r) => r.code, 'code', 'DOT_AUTO_APPROBATION')));
      expect(() => dotRejeter(d, motif: ' ', auteur: 'Direction', date: jour), throwsA(isA<DotRefus>()));
      expect(dotRejeter(d, motif: 'Ressources suffisantes', auteur: 'Direction', date: jour)['statutPec'], dotPecRejetee);
    });
  });

  group('écritures (brouillon, équilibrées RG-10, comptes proposés)', () {
    test('réception d’un don financier externe : banque / fonds à consommer ; fonds interne : rien', () {
      final e = dotEcritureReception(env, jour: jour, numero: 'DOT-1', comptes: const DotComptes());
      expect(lignes(e), att['ecritureReceptionExterne']);
      expect(dotEquilibre(e), isTrue);
      expect(e.every((x) => x['statut'] == 'brouillon'), isTrue);
      expect(dotEcritureReception(mp(v['fondsInterne']), jour: jour, numero: 'DOT-2', comptes: const DotComptes()), isEmpty);
    });

    test('équipement reçu : immobilisation / subvention d’investissement ; nature à zéro : rien, à la valeur estimée : équilibrée', () {
      final eq = {...env, 'type': 'equipement', 'valeurEstimee': 2500000, 'equipement': {'designation': 'Échographe (fictif)'}};
      expect(lignes(dotEcritureReception(eq, jour: jour, numero: 'DOT-3', comptes: const DotComptes())), att['ecritureEquipement']);
      final nat = mp(mp(v['stock'])['enveloppeNature']);
      expect(dotEcritureReception(nat, jour: jour, numero: 'DOT-4', comptes: const DotComptes()), isEmpty);
      expect(dotEquilibre(dotEcritureReception(nat, jour: jour, numero: 'DOT-4', comptes: const DotComptes(), valorisation: dotValorisationEstimee)), isTrue);
    });

    test('compte d’imputation : dons accordés pour le fonds interne, fonds à consommer pour un donateur', () {
      expect(dotCompteImputation(mp(v['fondsInterne']), const DotComptes()), '658200');
      expect(dotCompteImputation(env, const DotComptes()), '477000');
    });

    test('les comptes sont des paramètres datés, adoptés par la Direction le 08/12/2026, à contresigner par le comptable', () {
      for (final c in [dotCleCompteFondsDedies, dotCleCompteDonsAccordes, dotCleCompteImmobilisation, dotCleCompteSubventionInvestissement]) {
        expect(definitionDeParametre(c)!.source, contains('à contresigner par le comptable'), reason: c);
      }
      // Validations du 08/12/2026 (registre VD-32, VD-08) : le seuil est validé par la Direction ; la normalisation est décidée, le comptable contresigne.
      expect(definitionDeParametre(dotCleSeuilValidationDirection)!.source, contains('Validé par la Direction'));
      expect(definitionDeParametre(dotCleMecefPrestationOfferte)!.defaut, dotMecefNormaliser, reason: 'décision du 08/12/2026');
    });
  });

  group('stock : lots donnés, FEFO, étanchéité au comptoir', () {
    final st = mp(v['stock']);
    final p = mp(st['produit']);
    final nat = mp(st['enveloppeNature']);
    final lotCom = mp(st['lotCommercial']);

    test('UC 1 : l’entrée crée un lot tagué « don », coût d’achat 0, le coût moyen n’est pas recalculé', () {
      final r = dotEntreeDonStock(enveloppe: nat, lignes: [mp(st['ligneDon'])], produits: [p], mouvementsExistants: const [], instant: '${jour}T10:00:00', utilisateur: 'Pharmacien d’essai');
      expect(r.lots.single['origineStock'], dotOrigineStockDon);
      expect(r.lots.single['prixAchat'], 0);
      expect(r.produits['PRDX1'], {'stockDetail': 600, 'stock': 600});
      expect(r.produits['PRDX1']!.containsKey('cump'), isFalse);
      expect(r.mouvements.single['valeur'], 0);
      expect(r.valeurEstimee, 750000);
      expect(() => dotEntreeDonStock(enveloppe: {...nat, 'type': 'financiere'}, lignes: [mp(st['ligneDon'])], produits: [p], mouvementsExistants: const [], instant: jour, utilisateur: 'x'),
          throwsA(isA<DotRefus>()));
      expect(() => dotEntreeDonStock(enveloppe: nat, lignes: [{...mp(st['ligneDon']), 'datePeremption': '2026-01-01'}], produits: [p], mouvementsExistants: const [], instant: jour, utilisateur: 'x'),
          throwsA(isA<DotRefus>().having((r) => r.code, 'code', 'DOT_LOT_PERIME')));
    });

    test('recette, test 1 : vendre au comptoir la quantité issue d’un don est refusé ; la FEFO ordinaire ignore les lots donnés', () {
      final lotDon = {'id': 'LOTD', 'produitId': 'PRDX1', 'numeroLot': 'LOT-DON-2026', 'datePeremption': '2026-12-31', 'quantiteRestante': 500, 'origineStock': 'don', 'statut': 'actif'};
      final pApres = {...p, 'stockDetail': 600, 'stock': 600};
      expect(dotRefusVenteStockDon(lignes: [{'produitId': 'PRDX1', 'quantite': 100}], produits: [pApres], lots: [lotCom, lotDon]), isNull);
      final r = dotRefusVenteStockDon(lignes: [{'produitId': 'PRDX1', 'quantite': 101}], produits: [pApres], lots: [lotCom, lotDon]);
      expect(r!.code, refus['venteStockDon']);
      expect(r.motif, contains('Produit issu d’un don — vente interdite'));
      expect(lotFefo('PRDX1', [lotDon, lotCom], jour)!['id'], 'LOTX1', reason: 'le lot donné périme le premier mais ne sort pas par la délivrance payante');
      expect(stkLotsSortables('PRDX1', [lotDon, lotCom], jour).map((l) => l['id']), ['LOTX1']);
    });

    test('remise gratuite à un bénéficiaire : FEFO parmi les lots donnés seulement ; au-delà, rien ne sort (RG-03)', () {
      final d1 = {'id': 'D1', 'produitId': 'PRDX1', 'numeroLot': 'A', 'datePeremption': '2027-03-01', 'quantiteRestante': 10, 'origineStock': 'don', 'enveloppeId': 'ENV3', 'valeurUnitaireEstimee': 1500};
      final d2 = {'id': 'D2', 'produitId': 'PRDX1', 'numeroLot': 'B', 'datePeremption': '2027-01-01', 'quantiteRestante': 5, 'origineStock': 'don', 'enveloppeId': 'ENV3'};
      final r = dotSortieDonPatient(produitId: 'PRDX1', quantite: 7, produits: [p], lots: [d1, d2, lotCom], mouvementsExistants: const [], beneficiaire: 'PATIENTE FICTIVE Une', justificatif: 'PCS-2026-00001', instant: '${jour}T11:00:00', utilisateur: 'Pharmacien d’essai', patientCode: 'X/1/26');
      expect(r.lotsPatch, {'D2': {'quantiteRestante': 0}, 'D1': {'quantiteRestante': 8}});
      expect(r.produits['PRDX1'], {'stockDetail': 93, 'stock': 93});
      expect(r.valeurEstimee, isNull, reason: 'un lot sans valeur estimée : non calculable, pas zéro');
      expect(() => dotSortieDonPatient(produitId: 'PRDX1', quantite: 16, produits: [p], lots: [d1, d2, lotCom], mouvementsExistants: const [], beneficiaire: 'x', justificatif: 'PCS', instant: jour, utilisateur: 'x'),
          throwsA(isA<DotRefus>().having((r) => r.code, 'code', refus['stockDonInsuffisant'])));
      expect(() => dotSortieDonPatient(produitId: 'PRDX1', quantite: 1, produits: [p], lots: [d1], mouvementsExistants: const [], beneficiaire: 'x', justificatif: '', instant: jour, utilisateur: 'x'),
          throwsA(isA<DotRefus>().having((r) => r.code, 'code', 'DOT_BENEFICIAIRE_NON_ELIGIBLE')));
    });
  });

  test('recette, test 3 : le rapport du donateur justifie chaque franc et chaque médicament (dossier, date, acte, validateur)', () {
    final mv = {'reference': 'M000001', 'circuit': 'don_social', 'enveloppeId': 'ENV1', 'date': jour, 'patientCode': 'X/1/26', 'destination': 'PATIENTE FICTIVE Une', 'produit': 'Amoxicilline (fictive)', 'lot': 'A', 'quantite': 3, 'justificatif': 'PCS-2026-00001', 'utilisateur': 'Pharmacien d’essai'};
    final r = dotRapportDonateur(env, versements: [v70], mouvements: [mv], factures: [mp(v['facture70'])], pecs: [pec]);
    expect(r.length, 2);
    final soin = r.firstWhere((x) => x['nature'] == 'Soin réglé');
    expect(soin['dossier'], 'X/1/26');
    expect(soin['acte'], 'Accouchement (fictif)');
    expect(soin['validateur'], "Direction d'essai");
    expect(soin['montant'], 70000);
    expect(r.every((x) => x['incomplete'] == false), isTrue);
    expect(dotRapportDonateur(env, versements: [{...v70, 'patientCode': ''}]).single['incomplete'], isTrue);
  });

  test('bénéficiaire (badge du dossier) : prise en charge approuvée ou case « indigent » ; filtres des prises en charge', () {
    expect(dotBeneficiaire({'id': 'PAT9001'}, [pec]), isTrue);
    expect(dotBeneficiaire({'id': 'PAT9002'}, [pec]), isFalse);
    expect(dotBeneficiaire({'id': 'PAT9002', 'indigent': true}, const []), isTrue);
    expect(dotFiltrerPrisesEnCharge([pec], motif: 'indigence', statut: dotPecApprouvee, du: '2026-12-01', au: jour).length, 1);
    expect(dotFiltrerPrisesEnCharge([pec], validateur: 'Autre'), isEmpty);
  });
}
