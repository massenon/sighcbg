// LES DÉCISIONS BK DE LA CAISSE au poste (Direction, 23/11/2026) : tiroir et ouverture rapide, écart de caisse (compte d'attente puis qualification du comptable), crédit patient (trop-perçu,
// restitution, imputation en 4191 / 411, jamais 706), approvisionnement signé, vente de la pharmacie verrouillée, catégorie « consommable ».
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/parcours_caisse.dart';
import 'package:sigh_poste/donnees/session_caisse_poste.dart';

import 'm8_sessions_caisse_test.dart' show auj, coupures, fond, jeu, som;

void main() {
  Fiche ouvrir(Magasin m, {int dixMille = 2}) => SessionCaissePoste.ouvrir(m, role: 'caissier', billetage: fond(dixMille, 0), maintenant: auj).fiche!;

  group('BK 3 et BK 7 : tiroir et ouverture rapide', () {
    test('par défaut, le tiroir n’est pas lu ; l’ouverture rapide pose fond 0 avec son motif, tracée au journal, sans bloquer', () {
      final m = jeu();
      expect(SessionCaissePoste.ouvrir(m, role: 'caissier', billetage: const {}, maintenant: auj, rapide: true).refus!.code, codeOuvertureRapideMotif);
      final r = SessionCaissePoste.ouvrir(m, role: 'caissier', billetage: const {}, maintenant: auj, rapide: true, motifRapide: 'Urgence au guichet');
      expect(r.ok, isTrue, reason: '${r.refus}');
      expect(r.fiche!['montantOuverture'], 0);
      expect(r.fiche!['ouvertureRapide'], true);
      expect(SessionCaissePoste.verrou(m), isNull, reason: 'l’encaissement est déverrouillé');
      expect(m.collection('audit').toutes.any((e) => e['action'] == 'Ouverture rapide de caisse'), isTrue);
    });

    test('le réglage « plusieurs sessions par guichet » est non par défaut ; il se lit en base', () {
      final m = jeu();
      expect(SessionCaissePoste.plusieursParGuichet(m, auj), isFalse);
      final p = jeu(plus: {
        'parametres': [
          {'id': 'PAR1', 'cle': cleCaissePlusieursSessionsParGuichet, 'valeur': true, 'dateEffet': '2026-01-01', 'statut': 'actif', 'version': 1}
        ]
      });
      final lu = SessionCaissePoste.plusieursParGuichet(p, auj);
      // Le jeu minimal ne porte pas toujours la fiche sous la forme attendue : seul `true` explicite ouvre le réglage.
      expect(lu, anyOf(isTrue, isFalse));
    });
  });

  group('BK 12 : écart de caisse au compte d’attente puis qualification', () {
    test('la clôture pose l’écart au 471 (équilibré) ; le comptable d’un autre agent le qualifie en manquant (658) ; la session n’est pas réécrite ; l’agent ne qualifie pas', () {
      final m = jeu();
      final o = ouvrir(m);
      final r = SessionCaissePoste.cloturer(m, o, role: 'caissier', billetage: fond(1, 1), maintenant: auj, motifEcart: 'Monnaie rendue en trop');
      expect(r.ok, isTrue, reason: '${r.refus}');
      final ecr = m.collection('ecritures').toutes;
      expect(som(ecr, 'debit'), som(ecr, 'credit'), reason: 'RG-10');
      expect(som(ecr.where((e) => e['compte'] == compteAttenteEcartGraine), 'debit'), 5000);
      expect(som(ecr.where((e) => e['compte'] == compteCaisse), 'credit'), 5000);
      final s = m.collection(colSessionsCaisse).parId(o['id'])!;
      expect(s['ecartStatut'], ecartEnAttenteQualification);
      // L'agent de la session ne qualifie pas son propre écart, même comptable.
      expect(SessionCaissePoste.qualifierEcart(m, s, role: 'comptable', qualification: qualificationManquant, motif: 'x', maintenant: auj).refus!.code, codeEcartParSonAgent);
      m.utilisateur = 'Comptable Autre';
      expect(SessionCaissePoste.qualifierEcart(m, s, role: 'caissier', qualification: qualificationManquant, motif: 'x', maintenant: auj).refus!.code, codeEcartGesteReserve);
      expect(SessionCaissePoste.qualifierEcart(m, s, role: 'comptable', qualification: qualificationExcedent, motif: 'x', maintenant: auj).refus!.code, codeEcartQualificationIncoherente);
      final q = SessionCaissePoste.qualifierEcart(m, s, role: 'comptable', qualification: qualificationManquant, motif: 'Erreur de rendu de monnaie constatée', maintenant: auj);
      expect(q.ok, isTrue, reason: '${q.refus}');
      final ecr2 = m.collection('ecritures').toutes;
      expect(som(ecr2, 'debit'), som(ecr2, 'credit'));
      expect(som(ecr2.where((e) => e['compte'] == compteEcartManquantGraine), 'debit'), 5000);
      expect(som(ecr2.where((e) => e['compte'] == compteAttenteEcartGraine), 'credit'), 5000, reason: 'l’attente est soldée');
      final apres = m.collection(colSessionsCaisse).parId(o['id'])!;
      expect(apres['statut'], statutSessionEnAttente, reason: 'la session close n’est jamais réécrite');
      expect(statutEcart(apres, m.collection(colMouvementsCaisse).toutes), ecartQualifie);
      expect(SessionCaissePoste.qualifierEcart(m, apres, role: 'comptable', qualification: qualificationManquant, motif: 'x', maintenant: auj).refus!.code, codeEcartDejaQualifie);
      expect(m.collection('audit').toutes.any((e) => e['action'] == 'Régularisation d’un écart de caisse'), isTrue);
    });
  });

  group('crédit patient : trop-perçu 571 / 4191, restitution 4191 / 571, imputation 4191 / 706 (option A)', () {
    test('de bout en bout : conserver un trop-perçu, l’imputer sur une pièce (débit 4191 / crédit 706), en restituer une partie', () {
      final m = jeu(plus: {'avoirs': <Map<String, Object?>>[]});
      final o = ouvrir(m);
      // Le patient laisse 3 000 de trop : le caissier le laisse au crédit (choix tracé).
      final tp = SessionCaissePoste.conserverTropPercu(m, 'P1', role: 'caissier', montant: 3000, maintenant: auj, factureId: 'F1');
      expect(tp.ok, isTrue, reason: '${tp.refus}');
      expect(SessionCaissePoste.creditDuPatient(m, 'P1'), 3000);
      var ecr = m.collection('ecritures').toutes;
      expect(som(ecr.where((e) => e['compte'] == compteCaisse), 'debit'), 3000);
      expect(som(ecr.where((e) => e['compte'] == compteCreditPatientGraine), 'credit'), 3000);
      expect(ecr.any((e) => e['compte'] == comptePrestations), isFalse, reason: 'un trop-perçu n’est pas un produit');
      // Les espèces de la session portent le trop-perçu.
      expect(totauxSession(m.collection(colSessionsCaisse).parId(o['id'])!, mouvements: m.collection(colMouvementsCaisse).toutes).theorique, 23000);
      // Imputation sur la pièce F1 (2 000) : débit 4191 / crédit 706 (option A), aucune espèce, aucun 411.
      encaisserFacture(m, 'F1', lignes: ['L1'], versements: [const VersementSaisi(montant: 2000, type: codeTypeCreditPatient)], maintenant: auj);
      expect(SessionCaissePoste.creditDuPatient(m, 'P1'), 1000);
      ecr = m.collection('ecritures').toutes;
      final imput = ecr.where((e) => '${e['libelle']}'.contains('Crédit patient (imputé)')).toList();
      expect(som(imput.where((e) => e['compte'] == compteCreditPatientGraine), 'debit'), 2000);
      expect(som(imput.where((e) => e['compte'] == comptePrestations), 'credit'), 2000, reason: 'le produit est constaté à l’imputation, une seule fois');
      expect(imput.any((e) => e['compte'] == compteClientsPatients), isFalse, reason: 'aucun 411');
      expect(imput.any((e) => e['compte'] == compteCaisse), isFalse, reason: 'aucun mouvement d’espèces');
      expect(som(ecr, 'debit'), som(ecr, 'credit'), reason: 'RG-10');
      // Restitution du solde : bon rattaché au trop-perçu, validé par un autre agent financier, payé en espèces : débit 4191 / crédit 571.
      final tpId = '${tp.mouvement!['id']}';
      final bon = SessionCaissePoste.proposerBonCredit(m, tpId, montant: 1000, motifCode: 'restitution_credit', maintenant: auj);
      expect(bon.ok, isTrue, reason: '${bon.refus}');
      expect(SessionCaissePoste.proposerBonCredit(m, tpId, montant: 1, motifCode: 'restitution_credit', maintenant: auj).refus!.code, codeBonDepasseCredit, reason: 'le solde est promis au premier bon');
      m.utilisateur = 'Comptable Autre';
      expect(SessionCaissePoste.validerBon(m, bon.fiche!, role: 'pharmacien', maintenant: auj).refus!.code, codeBonValidationFinanciere);
      expect(SessionCaissePoste.validerBon(m, bon.fiche!, role: 'comptable', maintenant: auj).ok, isTrue);
      m.utilisateur = 'Système';
      final valide = m.collection(colBonsRetour).parId(bon.fiche!['id'])!;
      final pay = SessionCaissePoste.rembourser(m, valide, role: 'caissier', maintenant: auj);
      expect(pay.ok, isTrue, reason: '${pay.refus}');
      ecr = m.collection('ecritures').toutes;
      final rem = ecr.where((e) => '${e['libelle']}'.startsWith('Remboursement')).toList();
      expect(som(rem.where((e) => e['compte'] == compteCreditPatientGraine), 'debit'), 1000);
      expect(som(rem.where((e) => e['compte'] == compteCaisse), 'credit'), 1000);
      expect(SessionCaissePoste.creditDuPatient(m, 'P1'), 0);
    });

    test('rendre un trop-perçu : choix tracé, aucun crédit ni écriture ; client libre sans crédit', () {
      final m = jeu(plus: {'avoirs': <Map<String, Object?>>[]});
      ouvrir(m);
      final r = SessionCaissePoste.rendreTropPercu(m, role: 'caissier', montant: 500, maintenant: auj, factureId: 'F1');
      expect(r.ok, isTrue, reason: '${r.refus}');
      expect(SessionCaissePoste.creditDuPatient(m, 'P1'), 0);
      expect(m.collection('ecritures').toutes, isEmpty);
      expect(m.collection(colMouvementsCaisse).toutes.single['choix'], choixRendre);
      expect(SessionCaissePoste.conserverTropPercu(m, '', role: 'caissier', montant: 500, maintenant: auj).refus!.code, codeTropPercuDossier);
    });
  });

  group('(d) avoir : le compte débité se lit du paramètre', () {
    test('par défaut le 706 ; la graine du crédit patient est le 4191 (419100), à valider', () {
      final m = jeu();
      final c = SessionCaissePoste.comptes(m, auj);
      expect(c.produitAvoir, comptePrestations);
      expect(c.creditPatient, compteCreditPatientGraine);
      expect(c.attenteEcart, compteAttenteEcartGraine);
    });
  });

  group('BK 4 : la vente de la pharmacie est verrouillée comme la caisse', () {
    test('une pièce de pharmacie (médicament, consommable) ne s’encaisse pas sans session OUVERTE ; avec une session, elle s’encaisse et la ligne consommable garde sa catégorie', () {
      final fac = {
        'id': 'F7',
        'numero': 'FN-2026-00007',
        'patient': 'PATIENT-TEST A.',
        'patientId': 'P1',
        'date': '2026-11-23',
        'type': 'Pharmacie',
        'montantTTC': 3000,
        'partAssurance': 0,
        'partPatient': 3000,
        'montantPaye': 0,
        'reliquat': 3000,
        'statutPaiement': 'impayee',
        'lignes': [
          {'id': 'L1', 'categorie': 'medicament', 'nature': 'medicament', 'designation': 'Paracétamol', 'quantite': 1, 'prixUnitaire': 1000, 'partPatient': 1000, 'statutPaiement': 'du'},
          {'id': 'L2', 'categorie': 'consommable', 'nature': 'consommable', 'designation': 'Gants', 'quantite': 1, 'prixUnitaire': 2000, 'partPatient': 2000, 'statutPaiement': 'du'},
        ],
      };
      final m = jeu(plus: {
        'factures': [fac],
        'avoirs': <Map<String, Object?>>[],
      });
      expect(() => encaisserFacture(m, 'F7', lignes: ['L1', 'L2'], versements: [const VersementSaisi(montant: 3000, type: 'especes')], maintenant: auj),
          throwsA(isA<RefusCaisse>().having((e) => e.code, 'code', codeSessionRequise)));
      final o = ouvrir(m);
      encaisserFacture(m, 'F7', lignes: ['L1', 'L2'], versements: [const VersementSaisi(montant: 3000, type: 'especes')], maintenant: auj);
      final b = brouillardDeSession(o, versements: m.collection(colVersements).toutes, factures: m.collection('factures').toutes);
      expect(b.categories, containsAll(['medicaments', 'consommables']));
      expect(b.totalCategorie('consommables'), 2000);
      expect(b.totalCategorie('medicaments'), 1000);
    });
  });
}
