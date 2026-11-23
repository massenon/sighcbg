import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// LA CAISSE PAR SESSIONS (Direction, 23/11/2026) : billetage, ouverture, verrou, clôture, brouillard, bons de retour, remboursement, alimentation, liquidité, crédit patient.
void main() {
  final gestes = DroitsGestes(fiches: const []);
  final coupures = coupuresEnService(const []);
  String id(String nom) => coupures.firstWhere((c) => c.nom() == nom).id;

  Map<String, Object?> billets(Map<String, int> m) => {for (final e in m.entries) id(e.key): e.value};

  ResultatSession ouvrir({List<Map<String, Object?>> sessions = const [], String utilisateur = 'u1', String poste = 'P1', int fixe = 0, Map<String, int>? b, String role = 'caissier'}) => ouvrirSession(
        sessions: sessions,
        id: 'S-${sessions.length + 1}',
        utilisateur: utilisateur,
        role: role,
        gestes: gestes,
        poste: poste,
        billetage: billets(b ?? {'b10000': 2, 'b5000': 1, 'p100': 5}),
        coupures: coupures,
        maintenant: '2026-11-23T08:00:00.000',
        fondFixe: fixe,
      );

  group('coupures et billetage', () {
    test('les coupures viennent du référentiel : vide, les valeurs d’attente ; une fiche archivée est absente ; la plus grande d’abord', () {
      expect(coupures.first.valeur, 10000);
      final fiches = [
        {'id': 'X1', 'valeur': 1000, 'nature': 'billet', 'actif': true},
        {'id': 'X2', 'valeur': 500, 'nature': 'piece', 'statut': 'archive'},
      ];
      expect(coupuresEnService(fiches).map((c) => c.id), ['X1']);
    });

    test('total, valeur gelée sur la ligne, refus d’une coupure inconnue et d’une quantité invalide', () {
      final r = totalBilletage(billets({'b10000': 2, 'p100': 5}), coupures);
      expect(r.total, 20500);
      expect(r.lignes.first['valeur'], 10000);
      expect(totalBilletage({'ZZ': 1}, coupures).refus!.code, codeBilletageCoupureInconnue);
      expect(totalBilletage({id('b10000'): -1}, coupures).refus!.code, codeBilletageQuantiteInvalide);
      expect(totalBilletage({id('b10000'): 1.5}, coupures).refus!.code, codeBilletageQuantiteInvalide);
    });
  });

  group('ouverture', () {
    test('sans le geste réservé : refus nommé (le caissier l’a d’origine, le comptable non)', () {
      expect(ouvrir().ok, isTrue);
      final r = ouvrir(role: 'comptable');
      expect(r.refus!.code, codeSessionGesteReserve);
      expect(r.refus!.geste, gesteCaisseSession);
    });

    test('la fiche porte fond, billetage, source de comparaison, statut OUVERTE et un numéro de série', () {
      final f = ouvrir().fiche!;
      expect(f['montantOuverture'], 25500);
      expect(f['statut'], statutSessionOuverte);
      expect((f['numero'] as String).startsWith('SC-'), isTrue);
      expect(f['ecartOuverture'], isNull);
      expect(f['sourceAttenduOuverture'], 'aucun');
    });

    test('une seule session ouverte par caissier, et une seule par poste', () {
      final s1 = ouvrir().fiche!;
      expect(ouvrir(sessions: [s1]).refus!.code, codeSessionDejaOuverte);
      expect(ouvrir(sessions: [s1], utilisateur: 'u2').refus!.code, codePosteDejaOuvert);
      expect(ouvrir(sessions: [s1], utilisateur: 'u2', poste: 'P2').ok, isTrue);
    });

    test('l’écart avec la clôture précédente du poste est signalé dès l’ouverture et écrit', () {
      final prec = {'id': 'S0', 'utilisateur': 'u0', 'poste': 'P1', 'statut': statutSessionCloturee, 'montantReel': 30000, 'fermeLe': '2026-11-22T18:00:00'};
      final r = ouvrir(sessions: [prec]);
      expect(r.ok, isTrue);
      expect(r.fiche!['ecartOuverture'], -4500);
      expect(r.fiche!['sourceAttenduOuverture'], 'cloture_precedente');
      expect(r.alertes.single.code, codeOuvertureEcart);
      expect(ouvrir(sessions: [prec], b: {'b10000': 3}).alertes, isEmpty);
    });

    test('le fond fixe réglé prime sur la clôture précédente', () {
      final prec = {'id': 'S0', 'utilisateur': 'u0', 'poste': 'P1', 'statut': statutSessionCloturee, 'montantReel': 30000, 'fermeLe': '2026-11-22T18:00:00'};
      final r = ouvrir(sessions: [prec], fixe: 25500);
      expect(r.fiche!['sourceAttenduOuverture'], 'fond_fixe');
      expect(r.alertes, isEmpty);
    });

    test('verrou : sans session OUVERTE le refus est nommé ; avec, il disparaît ; la session d’un autre ne compte pas', () {
      final s1 = ouvrir().fiche!;
      expect(refusSessionRequise(const [], utilisateur: 'u1', poste: 'P1')!.code, codeSessionRequise);
      expect(refusSessionRequise([s1], utilisateur: 'u1', poste: 'P1'), isNull);
      expect(refusSessionRequise([s1], utilisateur: 'u2', poste: 'P1')!.code, codeSessionRequise);
      expect(refusSessionRequise([{...s1, 'statut': statutSessionEnAttente}], utilisateur: 'u1', poste: 'P1')!.code, codeSessionRequise);
    });
  });

  group('totaux, clôture, validation', () {
    final session = ouvrir().fiche!;
    final versements = [
      {'id': 'V1', 'sessionId': 'S-1', 'sens': sensVersement, 'montant': 10000, 'type': 'especes', 'typeLibelle': 'Espèces', 'factureId': 'F1', 'lignes': ['L1']},
      {'id': 'V2', 'sessionId': 'S-1', 'sens': sensVersement, 'montant': 4000, 'type': 'mobile_money', 'typeLibelle': 'Mobile Money', 'modaliteLibelle': 'MTN', 'factureId': 'F1', 'lignes': ['L2']},
      {'id': 'V3', 'sessionId': 'S-1', 'sens': sensContrepassation, 'montant': 1000, 'type': 'especes', 'typeLibelle': 'Espèces', 'factureId': 'F1', 'lignes': ['L1']},
      {'id': 'V9', 'sessionId': 'S-AUTRE', 'sens': sensVersement, 'montant': 99999, 'type': 'especes'},
    ];
    final mouvements = [
      {'id': 'M1', 'sessionId': 'S-1', 'sens': sensRemboursement, 'montant': 2000},
      {'id': 'M2', 'sessionId': 'S-1', 'sens': sensAlimentation, 'montant': 5000},
    ];

    test('théorique = ouverture + espèces − contre-passations − remboursements + alimentations ; seules les lignes de la session comptent', () {
      final t = totauxSession(session, versements: versements, mouvements: mouvements);
      expect(t.theorique, 25500 + 10000 - 1000 - 2000 + 5000);
      expect(t.parMode['Espèces'], 9000);
      expect(t.parMode['Mobile Money — MTN'], 4000);
    });

    test('« espèces » se lit au compte de trésorerie du type, pas à un code', () {
      final types = [
        {'id': 'T1', 'code': 'liquide', 'libelle': 'Liquide', 'compteTresorerie': '571000', 'actif': true},
        {'id': 'T2', 'code': 'banque', 'libelle': 'Banque', 'compteTresorerie': '521000', 'actif': true},
      ];
      final v = [
        {'sessionId': 'S-1', 'sens': sensVersement, 'montant': 700, 'type': 'liquide'},
        {'sessionId': 'S-1', 'sens': sensVersement, 'montant': 300, 'type': 'banque'},
      ];
      expect(totauxSession(session, versements: v, typesFiches: types).encaissementsEspeces, 700);
    });

    test('clôture : écart non nul sans motif refusé ; avec motif, EN_ATTENTE_VALIDATION, théorique, réel et écart écrits', () {
      final theo = 25500 + 10000 - 1000 - 2000 + 5000;
      final ok = cloturerSession(session: session, utilisateur: 'u1', role: 'caissier', gestes: gestes, billetage: billets({'b10000': 3, 'b5000': 1, 'p100': 5}), coupures: coupures, maintenant: '2026-11-23T18:00:00', versements: versements, mouvements: mouvements);
      // 35 500 compté pour 37 500 attendu : écart −2 000.
      expect(theo, 37500);
      expect(ok.refus!.code, codeClotureMotifEcart);
      final r = cloturerSession(session: session, utilisateur: 'u1', role: 'caissier', gestes: gestes, billetage: billets({'b10000': 3, 'b5000': 1, 'p100': 5}), coupures: coupures, maintenant: '2026-11-23T18:00:00', versements: versements, mouvements: mouvements, motifEcart: 'Monnaie rendue en trop');
      expect(r.ok, isTrue);
      expect(r.fiche!['statut'], statutSessionEnAttente);
      expect(r.fiche!['montantTheorique'], 37500);
      expect(r.fiche!['montantReel'], 35500);
      expect(r.fiche!['ecart'], -2000);
      expect(r.alertes.single.code, codeOuvertureEcart);
    });

    test('clôture sans écart : aucun motif exigé ; seul le caissier de la session la clôture ; une session déjà clôturée est refusée', () {
      final exact = billets({'b10000': 3, 'b5000': 1, 'p100': 5, 'b2000': 1});
      final r = cloturerSession(session: session, utilisateur: 'u1', role: 'caissier', gestes: gestes, billetage: exact, coupures: coupures, maintenant: 'x', versements: versements, mouvements: mouvements);
      expect(r.ok, isTrue);
      expect(r.fiche!['ecart'], 0);
      expect(cloturerSession(session: session, utilisateur: 'u2', role: 'caissier', gestes: gestes, billetage: exact, coupures: coupures, maintenant: 'x').refus!.code, codeSessionAutreCaissier);
      expect(cloturerSession(session: r.fiche!, utilisateur: 'u1', role: 'caissier', gestes: gestes, billetage: exact, coupures: coupures, maintenant: 'x').refus!.code, codeSessionNonOuverte);
    });

    test('validation : comptable, DAF et administrateur d’origine, pas le caissier ; la fiche de rôle règle ; une session non en attente est refusée', () {
      final attente = {...session, 'statut': statutSessionEnAttente};
      expect(validerCloture(session: attente, utilisateur: 'c1', role: 'caissier', gestes: gestes, maintenant: 'x').refus!.code, codeSessionGesteReserve);
      for (final role in ['comptable', 'da', 'admin']) {
        final r = validerCloture(session: attente, utilisateur: 'c1', role: role, gestes: gestes, maintenant: '2026-11-23T19:00:00');
        expect(r.fiche!['statut'], statutSessionCloturee, reason: role);
        expect(r.fiche!['valideePar'], 'c1');
      }
      expect(validerCloture(session: session, utilisateur: 'c1', role: 'comptable', gestes: gestes, maintenant: 'x').refus!.code, codeSessionNonEnAttente);
      final accorde = DroitsGestes(fiches: [
        {'id': 'R1', 'role': 'caissier', 'droitsGestes': {gesteCaisseValiderCloture: true}}
      ]);
      expect(validerCloture(session: attente, utilisateur: 'c1', role: 'caissier', gestes: accorde, maintenant: 'x').ok, isTrue);
    });

    test('brouillard : mode × catégorie, contre-passations déduites, total exact, versement sans ligne retrouvée « non ventilé »', () {
      final factures = [
        {
          'id': 'F1',
          'lignes': [
            {'id': 'L1', 'nature': 'medicament', 'partPatient': 6000},
            {'id': 'L2', 'nature': 'acte', 'partPatient': 4000},
          ]
        }
      ];
      final vs = [
        {'sessionId': 'S-1', 'sens': sensVersement, 'montant': 10000, 'type': 'especes', 'typeLibelle': 'Espèces', 'factureId': 'F1', 'lignes': ['L1', 'L2']},
        {'sessionId': 'S-1', 'sens': sensContrepassation, 'montant': 1000, 'type': 'especes', 'typeLibelle': 'Espèces', 'factureId': 'F1', 'lignes': ['L1', 'L2']},
        {'sessionId': 'S-1', 'sens': sensVersement, 'montant': 777, 'type': 'tpe', 'typeLibelle': 'Carte', 'factureId': 'F?', 'lignes': ['L?']},
      ];
      final b = brouillardDeSession(session, versements: vs, factures: factures);
      expect(b.cellules['Espèces']!['medicaments'], 5400);
      expect(b.cellules['Espèces']!['actes'], 3600);
      expect(b.cellules['Carte']!['non_ventile'], 777);
      expect(b.total, 9000 + 777);
      expect(b.totalCategorie('medicaments'), 5400);
    });
  });

  group('bon de retour, remboursement, alimentation, liquidité, crédit patient', () {
    final avoir = {'id': 'AV1', 'reference': 'AV-2026-0001', 'factureId': 'F1', 'factureNumero': 'FN-1', 'patientId': 'P1', 'patient': 'Patient Test', 'montant': 6000, 'remboursement': 'creance', 'statut': 'actif'};

    ResultatBon proposer({Map<String, Object?>? av, List<Map<String, Object?>> bons = const [], List<Map<String, Object?>> mouvements = const [], num montant = 4000, String motif = 'retour_medicament'}) =>
        proposerBon(avoir: av ?? avoir, bons: bons, mouvements: mouvements, id: 'B${bons.length + 1}', montant: montant, motifCode: motif, utilisateur: 'u1', maintenant: '2026-11-23T10:00:00');

    test('un bon se rattache à un avoir, donc au reçu d’origine ; motif connu ; montant entier positif', () {
      final b = proposer().fiche!;
      expect(b['factureId'], 'F1');
      expect(b['statut'], statutBonPropose);
      expect(proposerBon(avoir: null, bons: const [], mouvements: const [], id: 'B', montant: 1, motifCode: 'retour_medicament', utilisateur: 'u', maintenant: 'x').refus!.code, codeBonAvoirRequis);
      expect(proposer(motif: 'caprice').refus!.code, codeBonMotifInconnu);
      expect(proposer(montant: 0).refus!.code, codeBonMontantInvalide);
      expect(proposer(montant: 10.5).refus!.code, codeBonMontantInvalide);
      expect(proposer(av: {...avoir, 'remboursement': 'especes'}).refus!.code, codeBonAvoirDejaRembourse);
    });

    test('anti double remboursement : le cumul des bons non refusés ne dépasse pas l’avoir ; un bon refusé libère le montant', () {
      final b1 = proposer(montant: 4000).fiche!;
      expect(proposer(bons: [b1], montant: 3000).refus!.code, codeBonDepasseAvoir);
      expect(proposer(bons: [b1], montant: 2000).ok, isTrue);
      final refuse = {...b1, 'statut': statutBonRefuse};
      expect(proposer(bons: [refuse], montant: 6000).ok, isTrue);
    });

    test('valider un bon : pharmacien et comptable d’origine, pas le caissier ; refuser exige un motif', () {
      final b = proposer().fiche!;
      expect(validerBon(bon: b, utilisateur: 'p', role: 'caissier', gestes: gestes, maintenant: 'x').refus!.code, codeBonGesteReserve);
      expect(validerBon(bon: b, utilisateur: 'p', role: 'pharmacien', gestes: gestes, maintenant: 'x').fiche!['statut'], statutBonValide);
      expect(validerBon(bon: b, utilisateur: 'p', role: 'comptable', gestes: gestes, maintenant: 'x').ok, isTrue);
      expect(validerBon(bon: b, utilisateur: 'p', role: 'pharmacien', gestes: gestes, maintenant: 'x', refuser: true).refus, isNotNull);
      expect(validerBon(bon: b, utilisateur: 'p', role: 'pharmacien', gestes: gestes, maintenant: 'x', refuser: true, motifRefus: 'hors délai').fiche!['statut'], statutBonRefuse);
      final valide = validerBon(bon: b, utilisateur: 'p', role: 'pharmacien', gestes: gestes, maintenant: 'x').fiche!;
      expect(validerBon(bon: valide, utilisateur: 'p', role: 'pharmacien', gestes: gestes, maintenant: 'x').refus!.code, codeBonNonPropose);
    });

    final session = {...ouvrir().fiche!};
    final valide = validerBon(bon: proposer().fiche!, utilisateur: 'p', role: 'pharmacien', gestes: gestes, maintenant: 'x').fiche!;

    test('le remboursement exige session ouverte, geste, bon validé ; il décaisse, l’écriture est équilibrée (RG-10)', () {
      ResultatMouvement rembourser({Map<String, Object?>? bon, Map<String, Object?>? s, List<Map<String, Object?>> mouvements = const [], String role = 'caissier', num? montant}) => rembourserBon(
          bon: bon ?? valide, session: s ?? session, utilisateur: 'u1', role: role, gestes: gestes, mouvements: mouvements, id: 'MV${mouvements.length + 1}', maintenant: '2026-11-23T11:00:00', montant: montant);
      expect(rembourserBon(bon: valide, session: null, utilisateur: 'u1', role: 'caissier', gestes: gestes, mouvements: const [], id: 'M', maintenant: 'x').refus!.code, codeSessionRequise);
      expect(rembourser(role: 'pharmacien').refus!.code, codeSessionGesteReserve);
      expect(rembourser(bon: {...valide, 'statut': statutBonPropose}).refus!.code, codeBonNonValide);
      final r = rembourser();
      expect(r.ok, isTrue);
      expect(r.mouvement!['montant'], 4000);
      expect(r.mouvement!['factureId'], 'F1');
      expect(r.ecritures, hasLength(2));
      final debit = r.ecritures.fold<num>(0, (a, e) => a + (e['debit'] as num));
      final credit = r.ecritures.fold<num>(0, (a, e) => a + (e['credit'] as num));
      expect(debit, credit);
      expect(r.ecritures.first['compte'], compteCreditPatientGraine, reason: 'option A : l’avoir non remboursé est un crédit patient (4191), non un 411');
      expect(r.ecritures.last['compte'], '571000');
      // Le bon est soldé : second remboursement refusé ; partiel autorisé jusqu'au reste.
      expect(rembourser(mouvements: [r.mouvement!]).refus!.code, codeBonDejaRembourse);
      final partiel = rembourser(montant: 1500);
      expect(partiel.ok, isTrue);
      expect(rembourser(mouvements: [partiel.mouvement!], montant: 3000).refus!.code, codeBonMontantInvalide);
      expect(remboursementsAEffectuer([valide], [partiel.mouvement!]).single.reste, 2500);
      expect(remboursementsAEffectuer([valide], [r.mouvement!]), isEmpty);
      expect(remboursementsAEffectuer([{...valide, 'statut': statutBonPropose}], const []), isEmpty);
    });

    test('espèces insuffisantes : refus nommé qui dit d’alimenter la caisse', () {
      final petite = {...session, 'montantOuverture': 1000};
      final r = rembourserBon(bon: valide, session: petite, utilisateur: 'u1', role: 'caissier', gestes: gestes, mouvements: const [], id: 'M', maintenant: 'x');
      expect(r.refus!.code, codeRemboursementEspecesInsuffisantes);
      expect(r.refus!.geste, contains('Alimenter'));
    });

    test('alimentation : mouvement interne, écriture équilibrée débit caisse crédit coffre ; compte du coffre non réglé refusé', () {
      final r = alimenterCaisse(session: session, utilisateur: 'c1', role: 'comptable', gestes: gestes, mouvements: const [], id: 'A1', montant: 50000, compteCoffre: '571100', maintenant: '2026-11-23T09:00:00');
      expect(r.ok, isTrue);
      expect(r.mouvement!['approuvePar'], 'c1', reason: 'mouvement tracé, signé par son auteur');
      expect(r.mouvement!['caissier'], 'u1');
      expect(alimenterCaisse(session: session, utilisateur: 'u1', role: 'caissier', gestes: gestes, mouvements: const [], id: 'A1', montant: 50000, compteCoffre: '571100', maintenant: 'x').refus!.code, codeSessionGesteReserve,
          reason: 'le caissier n’approvisionne pas sa propre caisse sans le geste approvisionner_caisse');
      for (final role in ['da', 'comptable']) {
        expect(alimenterCaisse(session: session, utilisateur: 'x', role: role, gestes: gestes, mouvements: const [], id: 'A', montant: 1, compteCoffre: '571100', maintenant: 'x').ok, isTrue, reason: role);
      }
      expect(r.mouvement!['sens'], sensAlimentation);
      expect(r.ecritures.first['compte'], '571000');
      expect(r.ecritures.first['debit'], 50000);
      expect(r.ecritures.last['compte'], '571100');
      expect(r.ecritures.last['credit'], 50000);
      expect(alimenterCaisse(session: session, utilisateur: 'c1', role: 'comptable', gestes: gestes, mouvements: const [], id: 'A', montant: 100, compteCoffre: '', maintenant: 'x').refus!.code, codeAlimentationCompteCoffre);
      expect(alimenterCaisse(session: session, utilisateur: 'c1', role: 'comptable', gestes: gestes, mouvements: const [], id: 'A', montant: -5, compteCoffre: '571100', maintenant: 'x').refus!.code, codeAlimentationMontant);
      expect(alimenterCaisse(session: null, utilisateur: 'c1', role: 'comptable', gestes: gestes, mouvements: const [], id: 'A', montant: 5, compteCoffre: '571100', maintenant: 'x').refus!.code, codeSessionRequise);
    });

    test('liquidité : alerte quand les espèces ne couvrent pas les remboursements en attente (et la réserve)', () {
      expect(alerteLiquidite(especes: 3000, remboursementsEnAttente: 4000)!.code, codeAlertLiquidite);
      expect(alerteLiquidite(especes: 4000, remboursementsEnAttente: 4000), isNull);
      expect(alerteLiquidite(especes: 4000, remboursementsEnAttente: 4000, reserve: 500)!.code, codeAlertLiquidite);
      expect(alerteLiquidite(especes: 0, remboursementsEnAttente: 0), isNull);
    });

    test('crédit patient : l’avoir non remboursé en espèces, rattaché au patient, diminué des remboursements ; pas au caissier', () {
      final mv = [
        {'sens': sensRemboursement, 'patientId': 'P1', 'montant': 2500, 'utilisateur': 'caissier-x'},
        {'sens': sensRemboursement, 'patientId': 'P2', 'montant': 999},
      ];
      expect(creditPatientDisponible('P1', [avoir], const []), 6000);
      expect(creditPatientDisponible('P1', [avoir], mv), 3500);
      expect(creditPatientDisponible('P1', [{...avoir, 'remboursement': 'especes'}], const []), 0);
      expect(creditPatientDisponible('P1', [{...avoir, 'statut': 'archive'}], const []), 0);
      expect(creditPatientDisponible('P3', [avoir], mv), 0);
    });

    test('le journal des mouvements est en ajout seul', () {
      expect(gardeMouvementCaisse('inserer', const {}), isNull);
      expect(gardeMouvementCaisse('mettreAJour', const {}), contains(codeMouvementNonModifiable));
      expect(gardeMouvementCaisse('archiver', const {}), isNotNull);
    });
  });
}

extension on Coupure {
  /// `b10000` : billet de 10 000 ; `p100` : pièce de 100.
  String nom() => '${nature == 'billet' ? 'b' : 'p'}$valeur';
}
