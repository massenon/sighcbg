// Achats & fournisseurs du 06/12/2026 : les règles chiffrées rejouées sur `test/vecteurs/achats-v2.json` (cas de recette de la Direction : 100 commandés, 90 conformes,
// 10 endommagés), puis les refus nommés et les transitions.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

typedef M = Map<String, Object?>;

M m(Object? x) => (x as Map).cast<String, Object?>();
List<M> lm(Object? x) => [for (final y in (x as List? ?? const [])) m(y)];

Matcher refus(String code) => throwsA(isA<AchRefus>().having((e) => e.code, 'code', code));

void main() {
  final v = m(jsonDecode(File('test/vecteurs/achats-v2.json').readAsStringSync()));

  group('PAMP et totaux (vecteurs)', () {
    test('le coût moyen pondéré après une entrée', () {
      for (final c in lm(v['pamp'])) {
        expect(pampApresEntree(stock: c['stock'] as num, pamp: c['pamp'] as num, quantite: c['quantite'] as num, prix: c['prix'] as num), c['attendu'], reason: '$c');
      }
    });

    test('totaux d’une commande : hors taxes, TVA au taux SAISI, toutes taxes', () {
      for (final c in lm(v['totauxCommande'])) {
        final t = achTotauxCommande(m(c['commande']));
        expect([t.ht, t.tva, t.ttc], [c['ht'], c['tva'], c['ttc']], reason: '$c');
      }
      expect(achTotauxCommande({'lignes': const []}).taux, isNull);
    });

    test('totaux d’une facture : AIB retenu, avoirs, net à payer, reste ; une pièce « payée » d’avant est réglée pour son net', () {
      for (final c in lm(v['totauxFacture'])) {
        final f = m(c['facture']);
        final t = achTotauxFacture(f);
        expect([t.ht, t.tva, t.ttc, t.aibRetenu, t.avoirs, t.netAPayer, t.regle, t.reste], [for (final k in ['ht', 'tva', 'ttc', 'aibRetenu', 'avoirs', 'netAPayer', 'regle', 'reste']) c[k]],
            reason: '$f');
        expect(achStatutReglement(f), c['statut']);
      }
    });

    test('extrait de compte et soldes par fournisseur', () {
      final x = m(v['extrait']);
      final a = m(x['attendu']);
      final e = achExtraitCompte(code: x['code'], factures: lm(x['factures']), du: '${x['du']}', au: '${x['au']}');
      expect([e.ouverture, e.debit, e.credit, e.solde], [a['ouverture'], a['debit'], a['credit'], a['solde']]);
      expect([for (final l in e.lignes) [l['date'], l['nature'], l['debit'], l['credit'], l['solde']]], a['lignes']);
      final soldes = achSoldesFournisseurs(fournisseurs: [
        {'code': 'FRN-A'},
        {'code': 'FRN-B'}
      ], factures: lm(x['factures']), du: '${x['du']}', au: '${x['au']}');
      for (final s in soldes) {
        final att = m(m(x['soldes'])[s['code']]);
        expect({for (final k in att.keys) k: s[k]}, att, reason: '${s['code']}');
      }
    });
  });

  group('cas de recette : 100 commandés, 90 conformes, 10 endommagés', () {
    final r = m(v['recette']);
    final att = m(r['attendu']);
    final jour = '${r['jour']}';
    final commande = m(r['commande']);
    final produits = lm(r['produits']);

    AchReception recevoir({List<M>? saisies, M? entete, M? livraison, List<M> livraisons = const [], List<M>? prod, List<M> lots = const [], M? cmd}) => achReceptionner(
        commande: cmd ?? commande,
        livraison: livraison,
        saisies: saisies ?? lm(r['saisies']),
        entete: entete ?? m(r['entete']),
        produits: prod ?? produits,
        lots: lots,
        mouvements: const [],
        livraisons: livraisons,
        jour: jour);

    test('90 entrent en stock gros, le PAMP est recalculé, un lot et un mouvement sont écrits, un écart est OUVERT pour 10', () {
      final x = recevoir();
      expect(x.majProduits.single.patch, {'stockGros': att['stockGros'], 'stock': att['stock'], 'cump': att['pamp']});
      final lot = x.nouveauxLots.single;
      expect({for (final k in m(att['lot']).keys) k: lot[k]}, att['lot']);
      expect(lot['produit'], 'Article de recette');
      expect([x.mouvements.single['type'], x.mouvements.single['quantite'], x.mouvements.single['stockType'], x.mouvements.single['lot']], ['entree', att['accepte'], 'gros', 'LOT-R1']);
      expect(x.livraison['montant'], att['montantBL']);
      final e = lm(x.livraison['ecarts']).single;
      expect({for (final k in m(att['ecart']).keys) k: e[k]}, att['ecart']);
      expect([x.resultat, x.patchCommande['statutCommande'], x.nbEcarts], [att['resultat'], att['statutCommande'], 1]);
      final bl = <String, Object?>{...x.livraison, 'id': 'LIV-1', 'statut': 'actif'};
      expect(achStatutBL(bl), att['statutBL']);
      expect(achResteALivrer(commande, [bl]).single['reste'], att['resteALivrer']);
      // RG-02 : la valeur de cession lue par le stock est un prix d'achat, sans marge.
      expect(stkValeurVente({'cump': att['pamp']}, 1), att['pamp']);
    });

    test('la facture de 100 se rapproche en ANOMALIE (facturé ≠ reçu) et n’est payable qu’à hauteur de 90 ; l’avoir ou la relivraison libère le solde', () {
      final af = m(r['attenduFacture']);
      final x = recevoir();
      final bl = <String, Object?>{...x.livraison, 'id': 'LIV-1', 'statut': 'actif'};
      final cmd = <String, Object?>{...commande, ...x.patchCommande};
      var f = achFactureEnregistree(
          saisie: m(r['facture']), lignes: lm(m(r['facture'])['lignes']), commande: cmd, livraisons: [bl], factures: const [], referenceSuivante: () => 'FF-2026-0900');
      expect([f['montantFacture'], f['montantLivraison'], f['ecart'], f['statutRappro'], f['echeance']], [af['montantFacture'], af['montantLivraison'], af['ecart'], af['statutRappro'], '']);
      final rap = achRapprocher(facture: f, commande: cmd, livraisons: [bl]);
      expect([rap.lignes.single['commandee'], rap.lignes.single['recue'], rap.lignes.single['facturee'], rap.lignes.single['ecartQuantite'], rap.lignes.single['anomalies']], [100, 90, 100, 10, ['quantite']]);
      // Non comptabilisée : aucun règlement.
      M regl(num montant) => {'date': '2026-12-08', 'mode': 'virement', 'montant': montant, 'reference': 'VIR-1'};
      expect(() => achEnregistrerReglement(facture: f, livraisons: [bl], saisie: regl(1000), ecritures: const [], par: 'Agent'), refus('FACTURE_NON_COMPTABILISEE'));
      final ecr = achEcrituresFacture(facture: {...f, 'id': 'FF-1'}, ecritures: const []);
      expect(ecr.fold<num>(0, (a, l) => a + (l['debit'] as num)), ecr.fold<num>(0, (a, l) => a + (l['credit'] as num)));
      expect([for (final l in ecr) l['compte']], [achComptesAchat().charge, achComptesAchat().fournisseur]);
      expect(ecr.every((l) => l['journal'] == achComptesAchat().journal && l['statut'] == 'brouillon' && l['pieceId'] == 'FF-1'), isTrue);
      f = {...f, 'id': 'FF-1', 'ecritureIds': ['E1', 'E2']};
      expect(() => achEcrituresFacture(facture: f, ecritures: const []), refus('FACTURE_DEJA_COMPTABILISEE'));
      final p = achPayable(f, [bl]);
      expect([p.payable, p.retenuEcarts], [af['payable'], af['retenuEcarts']]);
      expect(() => achEnregistrerReglement(facture: f, livraisons: [bl], saisie: regl(95000), ecritures: const [], par: 'Agent'), refus('REGLEMENT_EXCEDE_PAYABLE'));
      expect(() => achEnregistrerReglement(facture: f, livraisons: [bl], saisie: {...regl(1000), 'mode': 'troc'}, ecritures: const [], par: 'Agent'), refus('MODE_REQUIS'));
      final caisse = <String, Object?>{'nature': 'caisse', 'compteComptable': '571000', 'intitule': 'Caisse de la clinique'};
      final rg = achEnregistrerReglement(facture: f, livraisons: [bl], saisie: regl(90000), tresorerie: caisse, ecritures: const [], par: 'Agent');
      final a1 = m(af['apresReglement90000']);
      expect(rg.patch['statutPaiement'], a1['statutPaiement']);
      expect([for (final l in rg.ecritures) [l['compte'], l['debit'], l['credit']]], [
        [achComptesAchat().fournisseur, 90000, 0],
        ['571000', 0, 90000]
      ]);
      f = {...f, ...rg.patch};
      expect([achTotauxFacture(f).reste, achPayable(f, [bl]).payable], [a1['reste'], a1['payable']]);

      // Voie 1 : l'avoir du fournisseur.
      expect(() => achEnregistrerAvoir(facture: f, saisie: {'numero': 'AV-1', 'date': '2026-12-10', 'montant': 10001}, ecritures: const [], par: 'Agent'), refus('AVOIR_EXCEDE_RESTE'));
      final av = achEnregistrerAvoir(facture: f, saisie: {'numero': 'AV-1', 'date': '2026-12-10', 'montant': 10000, 'motif': '10 boîtes endommagées'}, ecritures: const [], par: 'Agent');
      final a2 = m(af['apresAvoir10000']);
      final fAvoir = <String, Object?>{...f, ...av.patch};
      expect([av.patch['statutPaiement'], achTotauxFacture(fAvoir).netAPayer, achTotauxFacture(fAvoir).reste], [a2['statutPaiement'], a2['netAPayer'], a2['reste']]);
      expect([for (final l in av.ecritures) [l['compte'], l['debit'], l['credit']]], [
        [achComptesAchat().fournisseur, 10000, 0],
        [achComptesAchat().charge, 0, 10000]
      ]);
      final blAvoir = <String, Object?>{...bl, ...achTraiterEcart(livraison: bl, ecartId: 'E1', action: 'avoir', avoirRef: 'AV-1', par: 'Agent', le: '2026-12-10')};
      expect([achStatutBL(blAvoir), achStatutCommandeApresLivraison(cmd, [blAvoir]), achValeurEcartsOuverts([blAvoir])], ['receptionne', a2['statutCommande'], 0]);

      // Voie 2 : la relivraison du reliquat.
      final a3 = m(af['apresRelivraison']);
      final bl2 = <String, Object?>{
        ...achPreparerLivraison(commande: cmd, livraisons: [bl], saisie: {'numeroBLFournisseur': 'BLF-7790', 'date': '2026-12-12'}),
        'id': 'LIV-2',
        'statut': 'actif'
      };
      expect([bl2['statutBL'], lm(bl2['lignes']).single['quantite'], bl2['reference']], ['en_attente_controle', 10, isNot(bl['reference'])]);
      final blRel = <String, Object?>{...bl, ...achTraiterEcart(livraison: bl, ecartId: 'E1', action: 'relivraison', relivraisonRef: bl2['reference'], par: 'Agent', le: '2026-12-12')};
      expect(achStatutBL(blRel), 'litige');
      final apres = <String, Object?>{...produits.single, ...x.majProduits.single.patch};
      final y = recevoir(
          cmd: cmd,
          livraison: bl2,
          livraisons: [blRel, bl2],
          prod: [apres],
          lots: [
            {...x.nouveauxLots.single, 'id': 'LOT-1'}
          ],
          saisies: [
            {'conforme': 10, 'lot': 'LOT-R2', 'peremption': '2028-06-30', 'prixAchat': 1000}
          ],
          entete: {'date': '2026-12-12', 'controleur1': 'Contrôleur Un', 'controleur2': 'Contrôleur Deux'});
      expect([y.patchCommande['statutCommande'], y.majProduits.single.patch['stock'], y.majProduits.single.patch['cump'], y.resultat, y.livraisonId], [a3['statutCommande'], a3['stock'], a3['pamp'], 'conforme', 'LIV-2']);
      final clos = y.relivraisonsCloses.single;
      expect([clos.id, lm(clos.patch['ecarts']).single['statutEcart']], ['LIV-1', a3['statutEcart']]);
      expect(achPayable(f, [
        {...blRel, ...clos.patch},
        {...bl2, ...y.livraison}
      ]).payable, a3['payable']);
    });

    test('lot, péremption et prix d’achat sont OBLIGATOIRES pour toute quantité acceptée ; un refus exige son type ; rien au-delà du commandé', () {
      M s(M plus) => {...lm(r['saisies']).single, ...plus};
      expect(() => recevoir(saisies: [s({'lot': ''})]), refus('LOT_REQUIS'));
      expect(() => recevoir(saisies: [s({'peremption': ''})]), refus('PEREMPTION_REQUISE'));
      expect(() => recevoir(saisies: [s({'peremption': '2026-12-06'})]), refus('LOT_PERIME'));
      expect(() => recevoir(saisies: [s({'prixAchat': ''})]), refus('PRIX_ACHAT_REQUIS'));
      expect(() => recevoir(saisies: [s({'prixAchat': 0})]), refus('PRIX_ACHAT_REQUIS'));
      expect(() => recevoir(saisies: [s({'typeEcart': ''})]), refus('TYPE_ECART_REQUIS'));
      expect(() => recevoir(saisies: [s({'conforme': 95})]), refus('QUANTITE_EXCEDE_COMMANDE'));
      expect(() => recevoir(entete: {...m(r['entete']), 'numeroBLFournisseur': ''}), refus('NUMERO_BL_REQUIS'));
      expect(() => recevoir(cmd: {...commande, 'statutCommande': 'attente_validation'}), refus('COMMANDE_NON_RECEPTIONNABLE'));
      // Rien d'accepté : aucun lot n'est exigé, tout est manquant, le contrôle conclut « non conforme ».
      final rien = recevoir(saisies: [
        {'conforme': 0}
      ]);
      expect([rien.resultat, rien.majProduits, rien.mouvements, lm(rien.livraison['ecarts']).single['type'], lm(rien.livraison['ecarts']).single['quantite']], ['non_conforme', isEmpty, isEmpty, 'manquant', 100]);
      // Tout accepté : conforme, la commande est livrée.
      final tout = recevoir(saisies: [s({'conforme': 100, 'refusee': 0, 'typeEcart': ''})]);
      expect([tout.resultat, tout.patchCommande['statutCommande'], tout.nbEcarts, tout.livraison['statutReception']], ['conforme', 'livree', 0, 'conforme']);
      // Le même lot déjà au registre : sa quantité s'ajoute, aucun second lot.
      final deja = recevoir(lots: [
        {'id': 'LOT-9', 'produitId': 'PRD-A', 'numeroLot': 'LOT-R1', 'quantiteRestante': 5, 'quantiteInitiale': 20, 'statut': 'actif'}
      ]);
      expect([deja.nouveauxLots, deja.majLots.single.id, deja.majLots.single.patch], [isEmpty, 'LOT-9', {'quantiteRestante': 95, 'quantiteInitiale': 110}]);
      expect(achPeremptionCourte('2027-01-15', jour, 90), isTrue);
      expect(achPeremptionCourte('2028-01-31', jour, 90), isFalse);
    });
  });

  group('besoins et commandes', () {
    final bon = <String, Object?>{
      'reference': 'BEB-2026-0100',
      'service': 'Laboratoire',
      'etape': 'accorde',
      'lignes': [
        {'produitId': 'P1', 'produit': 'Gants', 'unite': 'Boîte', 'quantiteDemandee': 10, 'quantiteAccordee': 6, 'prixAchat': 2500},
        {'produitId': 'P2', 'produit': 'Seringues', 'unite': 'Boîte', 'quantiteDemandee': 4, 'quantiteAccordee': 0, 'prixAchat': 900},
        {'produitId': 'P3', 'produit': 'Compresses', 'unite': 'Paquet', 'quantiteDemandee': 3, 'quantiteAccordee': null, 'prixAchat': 1000},
      ]
    };

    test('les cinq statuts se déduisent de l’étape ; un besoin converti le dit', () {
      expect([for (final e in ['brouillon', 'soumis', 'controle_stock', 'validation_da', 'complement', 'rejete', 'accorde', 'prepare', 'distribue']) achStatutBesoin({'etape': e})],
          ['brouillon', 'en_attente', 'en_attente', 'en_attente', 'en_attente', 'rejete', 'approuve', 'approuve', 'approuve']);
      expect(achStatutBesoin({'etape': 'prepare', 'commandeRef': 'BC-2026-0001'}), 'converti');
      expect(achLibelleStatutBesoin('converti'), 'Converti en BC');
    });

    test('convertir : la commande naît en attente de validation, à la quantité ACCORDÉE, avec son origine', () {
      final c = achConvertirBesoin(bon: bon, fournisseur: 'FRN-A', jour: '2026-12-06');
      expect(c.saisie, {'date': '2026-12-06', 'fournisseur': 'FRN-A', 'statutCommande': 'attente_validation', 'origine': 'besoin', 'besoinRef': 'BEB-2026-0100', 'observations': 'Besoin BEB-2026-0100 — Laboratoire'});
      expect([for (final l in c.lignes) [l['produitId'], l['quantite'], l['prixUnitaire'], l['montant']]], [
        ['P1', 6, 2500, 15000],
        ['P3', 3, 1000, 3000]
      ]);
      expect(() => achConvertirBesoin(bon: {...bon, 'etape': 'soumis'}, fournisseur: 'FRN-A', jour: '2026-12-06'), refus('BESOIN_NON_APPROUVE'));
      expect(() => achConvertirBesoin(bon: {...bon, 'commandeRef': 'BC-1'}, fournisseur: 'FRN-A', jour: '2026-12-06'), refus('BESOIN_DEJA_CONVERTI'));
      expect(() => achConvertirBesoin(bon: bon, fournisseur: '', jour: '2026-12-06'), refus('FOURNISSEUR_REQUIS'));
      expect(achFournisseurHabituel(lm(bon['lignes']), [
        {'id': 'P1', 'fournisseur': 'FRN-B'},
        {'id': 'P2', 'fournisseur': 'FRN-A'},
        {'id': 'P3', 'fournisseur': 'FRN-B'}
      ]), 'FRN-B');
      expect(achFournisseurHabituel(lm(bon['lignes']), const []), isNull);
    });

    test('envoyer, annuler, dupliquer ; l’origine d’une commande d’avant est « directe »', () {
      final c = <String, Object?>{'reference': 'BC-1', 'fournisseur': 'FRN-A', 'statutCommande': 'validee', 'tauxTva': 18, 'lignes': lm(m(m(v['recette'])['commande'])['lignes'])};
      expect(achEnvoyerCommande(c, jour: '2026-12-06', par: 'Agent'), {'statutCommande': 'transmise', 'dateEnvoi': '2026-12-06', 'envoyeePar': 'Agent'});
      expect(() => achEnvoyerCommande({...c, 'statutCommande': 'attente_validation'}, jour: '2026-12-06', par: 'Agent'), refus('COMMANDE_NON_VALIDEE'));
      expect(() => achAnnulerCommande(c, livraisons: const [], motif: ' ', par: 'Agent', le: 'x'), refus('MOTIF_REQUIS'));
      expect(
          () => achAnnulerCommande(c, livraisons: [
                {'commandeRef': 'BC-1', 'statut': 'actif'}
              ], motif: 'Erreur', par: 'Agent', le: 'x'),
          refus('COMMANDE_DEJA_LIVREE'));
      expect(achAnnulerCommande(c, livraisons: const [], motif: 'Doublon', par: 'Agent', le: 'x')['statutCommande'], 'annulee');
      final d = achDupliquerCommande(c, jour: '2026-12-07');
      expect([d.saisie['statutCommande'], d.saisie['dupliqueeDe'], d.saisie['date'], d.saisie['tauxTva'], d.lignes.length, d.saisie.containsKey('valideePar')], ['brouillon', 'BC-1', '2026-12-07', 18, 1, false]);
      expect([achOrigineCommande(c), achOrigineCommande({'origine': 'alerte'}), achLibelleOrigine('besoin')], ['direct', 'alerte', 'Besoin approuvé']);
      expect([for (final s in ['partielle', 'annulee']) libelleCommande(s)], ['Partiellement livrée', 'Annulée']);
      // L'état ne régresse pas : une commande partiellement livrée ne repasse pas « transmise », une commande annulée ne revient pas.
      expect(rangCircuit('commandes', 'partielle')! > rangCircuit('commandes', 'transmise')!, isTrue);
      expect(refusCircuitAchat('commandes', 'modifier', {'statutCommande': 'transmise'}, etatActuel: 'annulee')?.code, 'etat_regressif');
      expect(refusCircuitAchat('commandes', 'modifier', {'statutCommande': 'partielle'}, etatActuel: 'transmise'), isNull);
    });

    test('une commande née des alertes ne prend que les articles du fournisseur choisi', () {
      final l = achLignesDepuisAlertes([
        (produit: {'id': 'P1', 'designation': 'Gants', 'unite': 'Boîte', 'fournisseur': 'FRN-A', 'prixAchat': 2500}, quantite: 12),
        (produit: {'id': 'P2', 'designation': 'Seringues', 'unite': 'Boîte', 'fournisseur': 'FRN-B', 'prixAchat': 900}, quantite: 5),
      ], 'FRN-A');
      expect(l, [
        {'produitId': 'P1', 'produit': 'Gants', 'unite': 'Boîte', 'quantite': 12, 'prixUnitaire': 2500, 'montant': 30000}
      ]);
    });
  });

  group('écarts', () {
    final bl = <String, Object?>{
      'id': 'LIV-1',
      'reference': 'BL-00009',
      'date': '2026-07-01',
      'statut': 'actif',
      'ecarts': [
        {'id': 'E1', 'produitId': 'P1', 'produit': 'Gants', 'type': 'manquant', 'quantite': 4, 'valeur': 10000, 'statutEcart': 'ouvert'}
      ]
    };
    M traiter(String action, {M? sur, Object? avoir, Object? rel, Object? motif}) =>
        {...(sur ?? bl), ...achTraiterEcart(livraison: sur ?? bl, ecartId: 'E1', action: action, avoirRef: avoir, relivraisonRef: rel, motif: motif, par: 'Agent', le: '2026-12-06')};

    test('ouvert → avoir reçu, relivraison ou clôture ; un écart clôturé ne se rouvre pas', () {
      expect(() => traiter('avoir'), refus('AVOIR_REQUIS'));
      expect(() => traiter('relivraison'), refus('RELIVRAISON_REQUISE'));
      expect(() => traiter('cloturer'), refus('MOTIF_REQUIS'));
      final avoir = traiter('avoir', avoir: 'AV-7');
      expect([lm(avoir['ecarts']).single['statutEcart'], lm(avoir['ecarts']).single['avoirRef'], achStatutBL(avoir)], ['avoir_recu', 'AV-7', 'receptionne']);
      final clos = traiter('cloturer', sur: avoir);
      expect(lm(clos['ecarts']).single['statutEcart'], 'cloture');
      expect(() => traiter('avoir', sur: clos, avoir: 'AV-8'), refus('ECART_CLOS'));
      expect(() => traiter('relivraison', sur: avoir, rel: 'BL-00010'), refus('ECART_NON_OUVERT'));
      expect(lm(traiter('cloturer', motif: 'Geste commercial refusé')['ecarts']).single['issue'], 'Geste commercial refusé');
    });

    test('un bon d’avant cette vague porte ses écarts par ses lignes : ouverts, un manquant quand il manque', () {
      final ancien = <String, Object?>{
        'id': 'LIV-0',
        'reference': 'BL-ANCIEN',
        'statut': 'actif',
        'statutReception': 'ecart',
        'fournisseurNom': 'Fournisseur',
        'date': '2026-08-11',
        'lignes': [
          {'produitId': 'P1', 'produit': 'Gants', 'quantite': 10, 'quantiteLivree': 7, 'ecart': -3, 'prixUnitaire': 100},
          {'produitId': 'P2', 'produit': 'Seringues', 'quantite': 5, 'quantiteLivree': 5, 'ecart': 0, 'prixUnitaire': 50},
        ]
      };
      final reg = achRegistreEcarts([ancien, bl]);
      expect([for (final e in reg) [e['bl'], e['type'], e['quantite'], e['valeur'], e['statutEcart']]], [
        ['BL-ANCIEN', 'manquant', 3, 300, 'ouvert'],
        ['BL-00009', 'manquant', 4, 10000, 'ouvert']
      ]);
      final k = achIndicateursEcarts(reg);
      expect([k.ouverts, k.valeurOuverte, k.clotures], [2, 10300, 0]);
      expect(achStatutBL(ancien), 'litige');
      expect(lm({...ancien, ...achTraiterEcart(livraison: ancien, ecartId: 'L1', action: 'cloturer', motif: 'Soldé', par: 'Agent', le: 'x')}['ecarts']).single['statutEcart'], 'cloture');
    });
  });

  group('procès-verbaux', () {
    const commission = {'commissionMagasinier': 'A', 'commissionSurveillant': 'B', 'commissionComptable': 'C', 'observations': 'RAS'};

    test('la commission est à trois ; consommables : aucun contrôle de réactif', () {
      expect(() => achComplementPv(nature: natureConsommables, saisie: {...commission, 'commissionComptable': ''}), refus('PV_COMMISSION_INCOMPLETE'));
      expect(achComplementPv(nature: natureConsommables, saisie: commission), {
        'commission': {'magasinier': 'A', 'surveillant': 'B', 'comptable': 'C'},
        'observations': 'RAS',
        'statutPv': 'etabli'
      });
    });

    test('réactifs : intégrité, température (conforme ou hors plage), péremption, certificat', () {
      M s(M plus) => {...commission, 'integrite': true, 'temperature': 'conforme', 'peremptionSuffisante': true, 'certificatAnalyse': true, 'conclusion': conclusionConforme, ...plus};
      expect(() => achComplementPv(nature: natureReactifs, saisie: s({'temperature': ''})), refus('PV_TEMPERATURE_REQUISE'));
      final ok = achComplementPv(nature: natureReactifs, saisie: s({}));
      expect([ok['integrite'], ok['temperature'], ok['peremptionSuffisante'], ok['certificatAnalyse'], ok['chaineFroid']], [true, 'conforme', true, true, true]);
      final hors = achComplementPv(nature: natureReactifs, saisie: s({'temperature': 'hors_plage', 'conclusion': conclusionNonConforme}));
      expect([hors['temperature'], hors['chaineFroid']], ['hors_plage', false]);
    });

    test('signé puis validé ; le VISA du biologiste est exigé avant toute utilisation au laboratoire', () {
      final pv = <String, Object?>{'reference': 'PV-REA-2026-0001', 'nature': natureReactifs, 'conclusion': conclusionConforme, 'statutPv': 'etabli'};
      expect(() => achValiderPv(pv, par: 'D', le: 'x'), refus('PV_NON_SIGNE'));
      final signe = <String, Object?>{...pv, ...achSignerPv(pv, par: 'A', le: 'x')};
      expect(() => achSignerPv(signe, par: 'A', le: 'x'), refus('PV_DEJA_SIGNE'));
      expect(achValiderPv(signe, par: 'D', le: 'y'), {'statutPv': 'valide', 'validePar': 'D', 'valideLe': 'y'});
      expect(achRefusUtilisationReactifs(pv)?.code, 'VISA_BIOLOGISTE_REQUIS');
      final vise = <String, Object?>{...pv, ...achViserPvReactifs(pv, biologiste: 'Biologiste', le: 'z')};
      expect(achRefusUtilisationReactifs(vise), isNull);
      expect(() => achViserPvReactifs(vise, biologiste: 'Biologiste', le: 'z'), refus('PV_DEJA_VISE'));
      expect(() => achViserPvReactifs({...pv, 'conclusion': conclusionNonConforme}, biologiste: 'Biologiste', le: 'z'), refus('PV_NON_CONFORME'));
      expect(() => achViserPvReactifs({...pv, 'nature': natureConsommables}, biologiste: 'Biologiste', le: 'z'), refus('PV_SANS_VISA'));
      expect(achRefusUtilisationReactifs({...pv, 'nature': natureConsommables}), isNull);
    });
  });

  group('fournisseurs', () {
    test('la fiche garde les champs d’origine et écrit l’identité fiscale ; un IFU saisi compte treize chiffres', () {
      final f = achValeursFournisseur({'code': 'FRN-A', 'nom': 'Fournisseur', 'type': 'Autre', 'ifu': '3 2026 0000 0001', 'rccm': 'RB/PKO/26 B 1', 'delaiReglement': '30', 'assujettiAib': true});
      expect([f['code'], f['ifu'], f['rccm'], f['delaiReglement'], f['assujettiAib'], f['statutFournisseur'], f['courriel']], ['FRN-A', '3202600000001', 'RB/PKO/26 B 1', 30, true, 'actif', '']);
      expect(() => achValeursFournisseur({'code': 'FRN-A', 'nom': 'Fournisseur', 'type': 'Autre', 'ifu': '123'}), refus('IFU_INVALIDE'));
      expect(achValeursFournisseur({'code': 'FRN-A', 'nom': 'Fournisseur', 'type': 'Autre'})['ifu'], '');
    });

    test('le catalogue donne le DERNIER prix d’achat : le prix reçu l’emporte sur le prix commandé', () {
      final cat = achCatalogueFournisseur('FRN-A', commandes: [
        {'reference': 'BC-1', 'fournisseur': 'FRN-A', 'date': '2026-11-01', 'statut': 'actif', 'lignes': [
          {'produitId': 'P1', 'produit': 'Gants', 'unite': 'Boîte', 'quantite': 10, 'prixUnitaire': 2500},
          {'produitId': 'P2', 'produit': 'Seringues', 'unite': 'Boîte', 'quantite': 5, 'prixUnitaire': 900}
        ]},
        {'reference': 'BC-2', 'fournisseur': 'FRN-B', 'date': '2026-11-02', 'statut': 'actif', 'lignes': [
          {'produitId': 'P9', 'produit': 'Autre', 'quantite': 1, 'prixUnitaire': 1}
        ]}
      ], livraisons: [
        {'reference': 'BL-1', 'fournisseur': 'FRN-A', 'date': '2026-10-15', 'statut': 'actif', 'lignes': [
          {'produitId': 'P1', 'produit': 'Gants', 'unite': 'Boîte', 'quantite': 10, 'quantiteAcceptee': 8, 'prixUnitaire': 2600}
        ]}
      ]);
      expect([for (final x in cat) [x['produit'], x['dernierPrix'], x['piece'], x['source'], x['quantiteRecue']]], [
        ['Gants', 2600, 'BL-1', 'Réception', 8],
        ['Seringues', 900, 'BC-1', 'Commande', 0]
      ]);
    });
  });
}
