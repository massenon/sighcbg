import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// LES DÉCISIONS BK DE LA CAISSE (Direction, 23/11/2026) : coupures du franc CFA, une session par agent et par guichet (tiroir), ouverture rapide, fond « à confirmer », clôture sans auto-validation,
/// écart de caisse (compte d'attente, qualification par le comptable), crédit patient (trop-perçu 4191, restitution), validation d'un remboursement selon le motif.
void main() {
  final gestes = DroitsGestes(fiches: const []);
  final coupures = coupuresEnService(const []);
  String id(String nom) => coupures.firstWhere((c) => '${c.nature == 'billet' ? 'b' : 'p'}${c.valeur}' == nom).id;
  Map<String, Object?> billets(Map<String, int> m) => {for (final e in m.entries) id(e.key): e.value};

  ResultatSession ouvrir({
    List<Map<String, Object?>> sessions = const [],
    String utilisateur = 'u1',
    String poste = 'P1',
    String tiroir = '',
    bool plusieurs = false,
    bool rapide = false,
    String motifRapide = '',
    Map<String, int>? b,
  }) =>
      ouvrirSession(
        sessions: sessions,
        id: 'S-${sessions.length + 1}',
        utilisateur: utilisateur,
        role: 'caissier',
        gestes: gestes,
        poste: poste,
        billetage: billets(b ?? {'b10000': 2}),
        coupures: coupures,
        maintenant: '2026-11-23T08:00:00.000',
        plusieursParGuichet: plusieurs,
        tiroir: tiroir,
        rapide: rapide,
        motifRapide: motifRapide,
      );

  group('BK 5 : coupures du franc CFA par défaut', () {
    test('billets 10 000, 5 000, 2 000, 1 000, 500 ; pièces 500, 250, 100, 50, 25, 10, 5 ; graine « à confirmer »', () {
      final s = coupuresCaisseSemence();
      expect([for (final c in s) if (c['nature'] == 'billet') c['valeur']], [10000, 5000, 2000, 1000, 500]);
      expect([for (final c in s) if (c['nature'] == 'piece') c['valeur']], [500, 250, 100, 50, 25, 10, 5]);
      expect(s.every((c) => c['aConfirmer'] == true), isTrue);
    });
  });

  group('BK 3 : une session par agent et par guichet, plusieurs avec un tiroir propre', () {
    test('par défaut : un guichet n’a qu’une session, même avec un tiroir ; le refus nomme le réglage', () {
      final s1 = ouvrir(tiroir: 'T1').fiche!;
      final r = ouvrir(sessions: [s1], utilisateur: 'u2', tiroir: 'T2');
      expect(r.refus!.code, codePosteDejaOuvert);
      expect(r.refus!.geste, contains('plusieursSessionsParGuichet'));
    });

    test('réglage oui : le deuxième agent du guichet exige son propre tiroir ; sans tiroir, refus nommé', () {
      final s1 = ouvrir(tiroir: 'T1', plusieurs: true).fiche!;
      expect(s1['tiroir'], 'T1');
      expect(ouvrir(sessions: [s1], utilisateur: 'u2', plusieurs: true).refus!.code, codeSessionTiroirRequis);
      expect(ouvrir(sessions: [s1], utilisateur: 'u2', plusieurs: true, tiroir: 'T1').refus!.code, codeSessionTiroirDejaUtilise);
      final s2 = ouvrir(sessions: [s1], utilisateur: 'u2', plusieurs: true, tiroir: 'T2');
      expect(s2.ok, isTrue);
      expect(s2.fiche!['tiroir'], 'T2');
    });

    test('réglage oui : la session déjà ouverte sans tiroir ne se partage pas ; un même agent n’a toujours qu’une session', () {
      final sansTiroir = ouvrir().fiche!;
      expect(ouvrir(sessions: [sansTiroir], utilisateur: 'u2', plusieurs: true, tiroir: 'T9').refus!.code, codeSessionTiroirRequis);
      final s1 = ouvrir(tiroir: 'T1', plusieurs: true).fiche!;
      expect(ouvrir(sessions: [s1], plusieurs: true, tiroir: 'T2').refus!.code, codeSessionDejaOuverte);
    });

    test('un tiroir se compare à sa propre clôture précédente, pas à celle du guichet', () {
      final cloT1 = {'id': 'S0', 'utilisateur': 'u0', 'poste': 'P1', 'tiroir': 'T1', 'statut': statutSessionCloturee, 'montantReel': 50000, 'fermeLe': '2026-11-22T18:00:00'};
      final cloT2 = {'id': 'S00', 'utilisateur': 'u0', 'poste': 'P1', 'tiroir': 'T2', 'statut': statutSessionCloturee, 'montantReel': 7000, 'fermeLe': '2026-11-22T19:00:00'};
      final r = ouvrir(sessions: [cloT1, cloT2], tiroir: 'T1', plusieurs: true);
      expect(r.fiche!['montantAttenduOuverture'], 50000);
    });
  });

  group('BK 7 : ouverture rapide', () {
    test('fond 0 sans billetage, motif obligatoire, jamais bloquante ; la session est marquée', () {
      expect(ouvrir(rapide: true).refus!.code, codeOuvertureRapideMotif);
      final r = ouvrir(rapide: true, motifRapide: 'Urgence : accouchement en cours');
      expect(r.ok, isTrue);
      expect(r.fiche!['montantOuverture'], 0);
      expect(r.fiche!['ouvertureRapide'], true);
      expect(r.fiche!['motifOuvertureRapide'], contains('Urgence'));
      expect(r.alertes.map((a) => a.code), contains(codeOuvertureRapide));
      expect(r.fiche!['ecartOuverture'], isNull, reason: 'pas d’écart reproché à un fond déclaré après coup');
    });

    test('l’ouverture rapide reste soumise au geste réservé et au verrou d’unicité', () {
      final s1 = ouvrir().fiche!;
      expect(ouvrir(sessions: [s1], rapide: true, motifRapide: 'urgence').refus!.code, codeSessionDejaOuverte);
    });
  });

  group('BK 10 : le caissier clôture seul ; la validation vient après et jamais de l’agent', () {
    final session = ouvrir().fiche!;

    test('la session suivante peut ouvrir tant que la clôture n’est pas validée, son fond attendu est « à confirmer »', () {
      final attente = {...session, 'statut': statutSessionEnAttente, 'montantReel': 20000, 'fermeLe': '2026-11-22T18:00:00'};
      final r = ouvrir(sessions: [attente], utilisateur: 'u2');
      expect(r.ok, isTrue);
      expect(r.fiche!['attenduAConfirmer'], true);
      expect(r.alertes.map((a) => a.code), contains(codeFondAConfirmer));
      final validee = {...attente, 'statut': statutSessionCloturee};
      final r2 = ouvrir(sessions: [validee], utilisateur: 'u2');
      expect(r2.fiche!.containsKey('attenduAConfirmer'), isFalse);
      expect(r2.alertes.map((a) => a.code), isNot(contains(codeFondAConfirmer)));
    });

    test('l’agent de la session ne valide jamais sa propre clôture, même s’il détient le geste', () {
      final attente = {...session, 'statut': statutSessionEnAttente};
      final accorde = DroitsGestes(fiches: [
        {'id': 'R1', 'role': 'caissier', 'droitsGestes': {gesteCaisseValiderCloture: true}}
      ]);
      expect(validerCloture(session: attente, utilisateur: 'u1', role: 'caissier', gestes: accorde, maintenant: 'x').refus!.code, codeClotureValideeParSonAgent);
      expect(validerCloture(session: attente, utilisateur: 'c1', role: 'comptable', gestes: gestes, maintenant: 'x').ok, isTrue);
    });
  });

  group('BK 12 : écart de caisse, compte d’attente puis qualification par le comptable', () {
    final session = ouvrir().fiche!;

    ResultatSession clore(Map<String, int> compte, {ComptesCaisse comptes = const ComptesCaisse()}) => cloturerSession(
        session: session,
        utilisateur: 'u1',
        role: 'caissier',
        gestes: gestes,
        billetage: billets(compte),
        coupures: coupures,
        maintenant: '2026-11-23T18:00:00',
        motifEcart: 'comptage',
        comptes: comptes);

    double somme(List<Map<String, Object?>> e, String compte, String sens) => e.where((x) => x['compte'] == compte).fold(0.0, (a, x) => a + (x[sens]! as num));

    test('un manquant produit une écriture équilibrée débit attente (471) / crédit caisse, le statut de l’écart attend sa qualification', () {
      final r = clore({'b10000': 1, 'b5000': 1}); // 15 000 pour 20 000 : -5 000
      expect(r.fiche!['ecart'], -5000);
      expect(r.fiche!['ecartStatut'], ecartEnAttenteQualification);
      expect(somme(r.ecritures, compteAttenteEcartGraine, 'debit'), 5000);
      expect(somme(r.ecritures, compteCaisseDeLaRegle, 'credit'), 5000);
      expect(r.ecritures.fold<double>(0, (a, e) => a + (e['debit']! as num)), r.ecritures.fold<double>(0, (a, e) => a + (e['credit']! as num)), reason: 'RG-10');
    });

    test('un excédent produit débit caisse / crédit attente ; aucun écart, aucune écriture', () {
      final r = clore({'b10000': 2, 'b500': 3});
      expect(r.fiche!['ecart'], 1500);
      expect(somme(r.ecritures, compteCaisseDeLaRegle, 'debit'), 1500);
      expect(somme(r.ecritures, compteAttenteEcartGraine, 'credit'), 1500);
      final exact = cloturerSession(session: session, utilisateur: 'u1', role: 'caissier', gestes: gestes, billetage: billets({'b10000': 2}), coupures: coupures, maintenant: 'x');
      expect(exact.ecritures, isEmpty);
      expect(exact.fiche!.containsKey('ecartStatut'), isFalse);
    });

    test('le compte d’attente est lu du paramètre, jamais en dur', () {
      final r = clore({'b10000': 1}, comptes: const ComptesCaisse(attenteEcart: '471900'));
      expect(somme(r.ecritures, '471900', 'debit'), 10000);
      expect(somme(r.ecritures, compteAttenteEcartGraine, 'debit'), 0);
    });

    test('ComptesCaisse.depuis : vide ou absent, la graine ; sinon la version en vigueur', () {
      final c = ComptesCaisse.depuis((k) => {cleCaisseCompteEcartManquant: '658100', cleCaisseCompteEcartExcedent: ' '}[k]);
      expect(c.ecartManquant, '658100');
      expect(c.ecartExcedent, compteEcartExcedentGraine);
      expect(c.creditPatient, compteCreditPatientGraine);
    });

    final manquant = {...clore({'b10000': 1, 'b5000': 1}).fiche!};
    final excedent = {...clore({'b10000': 2, 'b500': 3}).fiche!, 'id': 'S-2'};

    ResultatMouvement qualifier(Map<String, Object?> s, String q, {String role = 'comptable', String utilisateur = 'c1', String motif = 'erreur de rendu de monnaie', List<Map<String, Object?>> mouvements = const [], DroitsGestes? g}) =>
        qualifierEcart(session: s, qualification: q, motif: motif, utilisateur: utilisateur, role: role, gestes: g ?? gestes, mouvements: mouvements, id: 'MV1', maintenant: '2026-11-24T09:00:00');

    test('le comptable qualifie un manquant (charge 658) : écriture de régularisation datée et motivée qui solde l’attente ; la session n’est pas réécrite', () {
      final r = qualifier(manquant, qualificationManquant);
      expect(r.ok, isTrue);
      expect(r.mouvement!['sens'], sensRegularisationEcart);
      expect(r.mouvement!['motif'], contains('rendu'));
      expect(r.mouvement!['date'], '2026-11-24');
      expect(somme(r.ecritures, compteEcartManquantGraine, 'debit'), 5000);
      expect(somme(r.ecritures, compteAttenteEcartGraine, 'credit'), 5000);
      expect(statutEcart(manquant, const []), ecartEnAttenteQualification);
      expect(statutEcart(manquant, [r.mouvement!]), ecartQualifie);
      expect(manquant['statut'], statutSessionEnAttente, reason: 'la fiche de session reste telle qu’elle a été close');
    });

    test('un excédent se qualifie en produit (758) : débit attente, crédit 758', () {
      final r = qualifier(excedent, qualificationExcedent);
      expect(somme(r.ecritures, compteAttenteEcartGraine, 'debit'), 1500);
      expect(somme(r.ecritures, compteEcartExcedentGraine, 'credit'), 1500);
    });

    test('refus nommés : geste réservé, agent de la session, qualification incohérente, motif absent, déjà qualifié, sans écart, session ouverte', () {
      expect(qualifier(manquant, qualificationManquant, role: 'caissier').refus!.code, codeEcartGesteReserve);
      expect(qualifier(manquant, qualificationManquant, utilisateur: 'u1').refus!.code, codeEcartParSonAgent);
      expect(qualifier(manquant, qualificationExcedent).refus!.code, codeEcartQualificationIncoherente);
      expect(qualifier(excedent, qualificationManquant).refus!.code, codeEcartQualificationIncoherente);
      expect(qualifier(manquant, 'autre').refus!.code, codeEcartQualificationIncoherente);
      expect(qualifier(manquant, qualificationManquant, motif: ' ').refus!.code, codeEcartMotifRequis);
      final deja = qualifier(manquant, qualificationManquant).mouvement!;
      expect(qualifier(manquant, qualificationManquant, mouvements: [deja]).refus!.code, codeEcartDejaQualifie);
      expect(qualifier({...manquant, 'ecart': 0}, qualificationManquant).refus!.code, codeEcartNul);
      expect(qualifier({...manquant, 'statut': statutSessionOuverte}, qualificationManquant).refus!.code, codeEcartSessionOuverte);
    });

    test('le geste est réglable par la fiche de rôle (accordé au DAF, retiré au comptable) ; la file du comptable ne liste que les écarts non qualifiés', () {
      final fiches = DroitsGestes(fiches: [
        {'id': 'R1', 'role': 'da', 'droitsGestes': {gesteCaisseQualifierEcart: true}},
        {'id': 'R2', 'role': 'comptable', 'droitsGestes': {gesteCaisseQualifierEcart: false}},
      ]);
      expect(qualifier(manquant, qualificationManquant, role: 'da', g: fiches).ok, isTrue);
      expect(qualifier(manquant, qualificationManquant, g: fiches).refus!.code, codeEcartGesteReserve);
      final reg = qualifier(manquant, qualificationManquant).mouvement!;
      expect(ecartsAQualifier([manquant, excedent], const []).length, 2);
      expect(ecartsAQualifier([manquant, excedent], [reg]).single['id'], excedent['id']);
    });

    test('totauxSession ignore la régularisation (aucune espèce ne bouge)', () {
      final reg = qualifier(manquant, qualificationManquant).mouvement!;
      expect(totauxSession(session, mouvements: [reg]).theorique, 20000);
    });
  });

  group('crédit patient : trop-perçu conservé (571 / 4191), restitution (4191 / 571)', () {
    final session = ouvrir().fiche!;

    ResultatMouvement conserver({num montant = 3000, String patientId = 'P1', Map<String, Object?>? s, String role = 'caissier'}) => conserverTropPercu(
        session: s ?? session,
        utilisateur: 'u1',
        role: role,
        gestes: gestes,
        mouvements: const [],
        id: 'TP1',
        montant: montant,
        patientId: patientId,
        patient: 'Patient Test',
        factureId: 'F1',
        factureNumero: 'FN-1',
        maintenant: '2026-11-23T10:00:00');

    test('le trop-perçu est un crédit : débit 571 contre crédit 4191, jamais un produit ; il entre dans les espèces de la session', () {
      final r = conserver();
      expect(r.ok, isTrue);
      expect(r.ecritures.first['compte'], compteCaisseDeLaRegle);
      expect(r.ecritures.first['debit'], 3000);
      expect(r.ecritures.last['compte'], compteCreditPatientGraine);
      expect(r.ecritures.last['credit'], 3000);
      expect(r.ecritures.map((e) => e['compte']), isNot(contains('706000')));
      expect(totauxSession(session, mouvements: [r.mouvement!]).theorique, 23000);
      expect(creditPatientDisponible('P1', const [], [r.mouvement!]), 3000);
      expect(creditPatientDisponible('P2', const [], [r.mouvement!]), 0, reason: 'rattaché au dossier du patient');
    });

    test('refus nommés : dossier requis (client libre), montant, session, geste', () {
      expect(conserver(patientId: '').refus!.code, codeTropPercuDossier);
      expect(conserver(montant: 0).refus!.code, codeTropPercuMontant);
      expect(conserver(montant: 10.5).refus!.code, codeTropPercuMontant);
      expect(conserver(s: {...session, 'statut': statutSessionEnAttente}).refus!.code, codeSessionRequise);
      expect(conserver(role: 'comptable').refus!.code, codeSessionGesteReserve);
    });

    test('restitution : bon rattaché au trop-perçu (reçu d’origine), cumul plafonné ; débit 4191 / crédit 571 au paiement', () {
      final tp = conserver().mouvement!;
      ResultatBon proposer({num montant = 2000, List<Map<String, Object?>> bons = const [], num credit = 3000, String motif = 'restitution_credit'}) => proposerBonCredit(
          tropPercu: tp, bons: bons, id: 'B${bons.length + 1}', montant: montant, motifCode: motif, utilisateur: 'u1', maintenant: '2026-11-23T11:00:00', creditDisponible: credit);
      expect(proposerBonCredit(tropPercu: null, bons: const [], id: 'B', montant: 1, motifCode: 'restitution_credit', utilisateur: 'u', maintenant: 'x', creditDisponible: 1).refus!.code, codeBonRecuRequis);
      final b1 = proposer().fiche!;
      expect(b1['factureNumero'], 'FN-1');
      expect(b1['source'], 'credit');
      expect(proposer(bons: [b1], montant: 1500).refus!.code, codeBonDepasseAvoir);
      expect(proposer(montant: 2000, credit: 1000).refus!.code, codeBonDepasseCredit);
      expect(proposer(motif: 'caprice').refus!.code, codeBonMotifInconnu);
      // La validation : un motif financier exige la validation financière ; le pharmacien seul ne valide pas.
      expect(validerBon(bon: b1, utilisateur: 'p', role: 'pharmacien', gestes: gestes, maintenant: 'x').refus!.code, codeBonValidationFinanciere);
      final valide = validerBon(bon: b1, utilisateur: 'c', role: 'comptable', gestes: gestes, maintenant: 'x').fiche!;
      expect(validerBon(bon: b1, utilisateur: 'c', role: 'da', gestes: gestes, maintenant: 'x').ok, isTrue);
      final r = rembourserBon(bon: valide, session: session, utilisateur: 'u1', role: 'caissier', gestes: gestes, mouvements: [tp], id: 'MV2', maintenant: '2026-11-23T12:00:00');
      // La session de l'essai ne détient pas le trop-perçu dans ses mouvements passés : ouverture 20 000 + 3 000 conservés.
      expect(r.ok, isTrue, reason: '${r.refus}');
      expect(r.ecritures.first['compte'], compteCreditPatientGraine);
      expect(r.ecritures.first['debit'], 2000);
      expect(r.ecritures.last['compte'], compteCaisseDeLaRegle);
      expect(creditPatientDisponible('P1', const [], [tp, r.mouvement!], bons: [valide]), 1000);
    });
  });

  group('BK 13 : un seul geste de validation d’un remboursement', () {
    final avoir = {'id': 'AV1', 'reference': 'AV-1', 'factureId': 'F1', 'factureNumero': 'FN-1', 'patientId': 'P1', 'patient': 'Patient Test', 'montant': 6000, 'remboursement': 'creance', 'statut': 'actif'};
    ResultatBon bon(String motif) => proposerBon(avoir: avoir, bons: const [], mouvements: const [], id: 'B', montant: 1000, motifCode: motif, utilisateur: 'u', maintenant: '2026-11-23T10:00:00');

    test('retour de médicament : le pharmacien, la DAF et le comptable valident ; les autres motifs : DAF et comptable, jamais le pharmacien seul', () {
      final med = bon('retour_medicament').fiche!;
      final autre = bon('erreur_facturation').fiche!;
      for (final r in ['pharmacien', 'comptable', 'da']) {
        expect(validerBon(bon: med, utilisateur: 'x', role: r, gestes: gestes, maintenant: 'x').ok, isTrue, reason: r);
      }
      expect(validerBon(bon: autre, utilisateur: 'x', role: 'pharmacien', gestes: gestes, maintenant: 'x').refus!.code, codeBonValidationFinanciere);
      expect(validerBon(bon: autre, utilisateur: 'x', role: 'comptable', gestes: gestes, maintenant: 'x').ok, isTrue);
      expect(validerBon(bon: autre, utilisateur: 'x', role: 'da', gestes: gestes, maintenant: 'x').ok, isTrue);
      expect(validerBon(bon: med, utilisateur: 'x', role: 'caissier', gestes: gestes, maintenant: 'x').refus!.code, codeBonGesteReserve);
    });

    test('un seul geste : la fiche de rôle retire le pharmacien du retour de médicament sans nouveau geste', () {
      final fiches = DroitsGestes(fiches: [
        {'id': 'R1', 'role': 'pharmacien', 'droitsGestes': {gesteCaisseValiderBonRetour: false}}
      ]);
      expect(validerBon(bon: bon('retour_medicament').fiche!, utilisateur: 'x', role: 'pharmacien', gestes: fiches, maintenant: 'x').refus!.code, codeBonGesteReserve);
      expect(gestesReserves.where((g) => g.id.contains('rembours') || g.id == gesteCaisseValiderBonRetour).length, 1);
    });
  });

  group('compléments BK : trop-perçu rendu, vieillissement, rejeu, crédit d’un autre patient, approvisionnement', () {
    final session = ouvrir().fiche!;

    test('le caissier choisit de façon tracée : RENDRE (aucun crédit, aucune écriture, aucun effet sur les espèces) ou LAISSER AU CRÉDIT', () {
      final rendu = rendreTropPercu(session: session, utilisateur: 'u1', role: 'caissier', gestes: gestes, mouvements: const [], id: 'R1', montant: 500, maintenant: '2026-11-23T10:00:00', factureNumero: 'FN-1');
      expect(rendu.ok, isTrue);
      expect(rendu.mouvement!['sens'], sensTropPercuRendu);
      expect(rendu.mouvement!['choix'], choixRendre);
      expect(rendu.ecritures, isEmpty);
      expect(totauxSession(session, mouvements: [rendu.mouvement!]).theorique, 20000);
      expect(creditPatientDisponible('P1', const [], [rendu.mouvement!]), 0);
      expect(rendreTropPercu(session: session, utilisateur: 'u1', role: 'caissier', gestes: gestes, mouvements: const [], id: 'R', montant: 0, maintenant: 'x').refus!.code, codeTropPercuMontant);
      expect(rendreTropPercu(session: null, utilisateur: 'u1', role: 'caissier', gestes: gestes, mouvements: const [], id: 'R', montant: 5, maintenant: 'x').refus!.code, codeSessionRequise);
    });

    test('les crédits ne périment pas : un état de vieillissement dit l’âge du plus ancien crédit par patient', () {
      final avoirs = [
        {'id': 'AV1', 'patientId': 'P1', 'patient': 'Un', 'montant': 4000, 'remboursement': 'creance', 'statut': 'actif', 'date': '2026-08-01'},
        {'id': 'AV2', 'patientId': 'P2', 'patient': 'Deux', 'montant': 1000, 'remboursement': 'creance', 'statut': 'actif', 'date': '2026-11-13'},
      ];
      final tp = {'id': 'M1', 'sens': sensTropPercu, 'patientId': 'P2', 'patient': 'Deux', 'montant': 500, 'date': '2026-10-01', 'statut': 'actif'};
      final l = vieillissementCredits(avoirs: avoirs, mouvements: [tp], jour: '2026-11-23');
      expect(l.map((e) => e.patientId), ['P1', 'P2'], reason: 'le plus ancien d’abord');
      expect(l.first.plusAncienJours, 114);
      expect(l.last.plusAncienJours, 53, reason: 'le trop-perçu d’octobre est plus ancien que l’avoir de novembre');
      expect(l.last.solde, 1500);
      final bon = {'id': 'B', 'patientId': 'P1', 'montant': 4000, 'statut': statutBonValide};
      expect(vieillissementCredits(avoirs: avoirs, mouvements: const [], jour: '2026-11-23', bons: [bon]).map((e) => e.patientId), ['P2']);
    });

    test('la mère refuse au rejeu un encaissement daté après la clôture de sa session ; avant, ou session ouverte, ou régularisation : accepté', () {
      final close = {'id': 'S1', 'numero': 'SC-2026-0001', 'statut': statutSessionCloturee, 'fermeLe': '2026-11-23T18:00:00'};
      expect(refusRejeuSessionCloturee('versements', {'sessionId': 'S1', 'dateHeure': '2026-11-23T18:30:00'}, close)!.code, codeSessionCloturee);
      expect(refusRejeuSessionCloturee('mouvementsCaisse', {'sessionId': 'S1', 'dateHeure': '2026-11-24T08:00:00', 'sens': sensRemboursement}, close)!.code, codeSessionCloturee);
      expect(refusRejeuSessionCloturee('versements', {'sessionId': 'S1', 'dateHeure': '2026-11-23T17:59:00'}, close), isNull);
      expect(refusRejeuSessionCloturee('versements', {'sessionId': 'S1', 'dateHeure': '2026-11-23T18:30:00'}, {...close, 'statut': statutSessionOuverte}), isNull);
      expect(refusRejeuSessionCloturee('versements', {'sessionId': 'S1', 'dateHeure': '2026-11-23T18:30:00'}, null), isNull);
      expect(refusRejeuSessionCloturee('mouvementsCaisse', {'sessionId': 'S1', 'dateHeure': '2026-11-24T09:00:00', 'sens': sensRegularisationEcart}, close), isNull);
      expect(refusRejeuSessionCloturee('factures', {'sessionId': 'S1', 'dateHeure': '2026-11-24T09:00:00'}, close), isNull);
    });

    test('un crédit ne règle que les pièces de son titulaire (CREDIT_AUTRE_PATIENT) ; au-delà du solde : CREDIT_INSUFFISANT', () {
      final f = {
        'id': 'F9', 'numero': 'FN-9', 'patientId': 'P1', 'patient': 'Un', 'date': '2026-11-23', 'montantTTC': 8000, 'partPatient': 8000, 'partAssurance': 0, 'montantPaye': 0, 'reliquat': 8000, 'statutPaiement': 'impayee',
        'lignes': [{'id': 'L1', 'libelle': 'Acte', 'montant': 8000, 'partPatient': 8000, 'statutPaiement': 'du'}],
      };
      ResultatVersements regler({String? titulaire, num credit = 9000}) => reglerParVersements(f, const [VersementSaisi(montant: 8000, type: codeTypeCreditPatient)],
          lignes: ['L1'], aujourdhui: '2026-11-23', maintenant: '2026-11-23T10:00:00', creditPatient: credit, creditDuPatientId: titulaire);
      expect(regler(titulaire: 'P2').refusCode, 'CREDIT_AUTRE_PATIENT');
      expect(regler(titulaire: 'P1', credit: 100).refusCode, 'CREDIT_INSUFFISANT');
      expect(regler(titulaire: 'P1').refus, isNull);
    });
  });

  group('(d) facture payée remboursée sur avoir validé : débit 706 / crédit 4191, puis débit 4191 / crédit 571 (option A, sans 411)', () {
    test('l’avoir débite le compte produit réglé (706 par défaut, ou un compte de rabais) et crédite le crédit patient, le remboursement solde le 4191', () {
      final facture = {'id': 'F1', 'numero': 'FN-1', 'patientId': 'P1', 'patient': 'Patient Test', 'montantTTC': 6000, 'montantAvoirs': 0, 'statut': 'soldee'};
      final lignes = [
        {'id': 'L1', 'montant': 6000}
      ];
      AvoirEmis emettre({String compte = '706000'}) =>
          emettreAvoir(facture: facture, idAvoir: 'AV1', lignes: lignes, motif: 'retour', jour: '2026-11-23', utilisateur: 'u', compteProduit: compte);
      final a = emettreAvoir(facture: facture, idAvoir: 'AV1', lignes: lignes, motif: 'retour', jour: '2026-11-23', utilisateur: 'u', compteCreance: compteCreditPatientGraine);
      expect(a.ecritures.first['compte'], '706000');
      expect(a.ecritures.first['debit'], 6000);
      expect(a.ecritures.last['compte'], compteCreditPatientGraine);
      expect(a.ecritures.last['credit'], 6000);
      expect(emettre().ecritures.last['compte'], '411000', reason: 'le défaut reste le 411 (pièce à créance constatée : facture à une entreprise)');
      expect(emettre(compte: '709000').ecritures.first['compte'], '709000');
    });
  });
}

/// Le compte de la caisse tel que les moteurs l'écrivent (le test ne le recopie pas : il lit la constante du domaine).
const String compteCaisseDeLaRegle = compteCaisse;
