// LES SUITES DE LA CAISSE PAR SESSIONS (Direction, réponses du 23/11/2026, nuit) : coupures éditables, compte du coffre, seuil de remise, crédit patient et son imputation, nature « consommable ».
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

const auj = '2026-11-24';
const maint = '2026-11-24T10:00:00.000';

Map<String, Object?> facture() => {
      'id': 'F9',
      'numero': 'FN-2026-00009',
      'patientId': 'P1',
      'patient': 'PATIENT-TEST',
      'date': auj,
      'montantTTC': 8000,
      'partPatient': 8000,
      'partAssurance': 0,
      'montantPaye': 0,
      'reliquat': 8000,
      'statutPaiement': 'impayee',
      'lignes': [
        {'id': 'L1', 'designation': 'Analyse', 'categorie': 'analyse', 'quantite': 1, 'prixUnitaire': 5000, 'partPatient': 5000, 'partAssureur': 0, 'statutPaiement': 'du'},
        {'id': 'L2', 'designation': 'Gants', 'nature': 'consommable', 'categorie': 'autre', 'quantite': 1, 'prixUnitaire': 3000, 'partPatient': 3000, 'partAssureur': 0, 'statutPaiement': 'du'},
      ],
    };

Map<String, Object?> avoir(String id, num montant, {String remb = 'creance', String patient = 'P1'}) =>
    {'id': id, 'reference': 'AV-$id', 'patientId': patient, 'montant': montant, 'remboursement': remb, 'factureNumero': 'FN-1', 'date': '2026-11-20'};

void main() {
  final gestes = DroitsGestes(fiches: const []);

  group('geste des paramètres de caisse', () {
    test('l’administrateur et la DAF d’origine le détiennent, le caissier non ; une fiche de rôle l’accorde ou le retire', () {
      expect(gestes.peut('admin', gesteCaisseParametres), isTrue);
      expect(gestes.peut('da', gesteCaisseParametres), isTrue);
      expect(gestes.peut('caissier', gesteCaisseParametres), isFalse);
      final r = refusParametresCaisse(gestes, 'caissier')!;
      expect(r.code, codeParametresCaisseGeste);
      expect(r.geste, gesteCaisseParametres);
    });

    test('les quatre paramètres se règlent sous le geste (réglable à distance) et le seuil est une PROPOSITION de 10 % à valider', () {
      for (final k in [cleCaisseFondFixe, cleCaisseReserveLiquidite, cleCaisseCompteCoffre, cleCaisseSeuilRemisePct]) {
        expect(gesteDuReglage(k), gesteCaisseParametres, reason: k);
        expect(definitionDeParametre(k)!.geste, gesteCaisseParametres, reason: k);
      }
      // LE PLAFOND DES REMISES (décision de la Direction du 08/12/2026, qui remplace la graine 0 % du registre VD-01) : double, 10 % OU 10 000 FCFA ; graines datées,
      // modifiables par une version datée ; la mention « à valider » est retirée.
      final d = definitionDeParametre(cleCaisseSeuilRemisePct)!;
      expect(d.defaut, 10);
      expect(d.libelle, isNot(contains('à valider')));
      // ADAPTÉ (RD-N77) : la date de la décision est une donnée de la version (`adopteLe`), lue par la mention.
      expect(d.source, contains('Décision de la Direction'));
      // ADAPTÉ (10/12/2026) : la définition porte la MARQUE d'adoption ; la date est celle de l'installation, écrite dans la version 0 au semis (ici, une installation d'essai).
      expect(mentionAvecDateAdoption(d.source!, Parametres.semer(d, installeLe: '2026-12-08').adopteLe), contains('Décision de la Direction du 08/12/2026'));
      final m = definitionDeParametre(cleCaissePlafondRemiseMontant)!;
      expect(m.defaut, 10000);
      expect(m.libelle, isNot(contains('à valider')));
      expect(mentionAvecDateAdoption(m.source!, Parametres.semer(m, installeLe: '2026-12-08').adopteLe), contains('Décision de la Direction du 08/12/2026'));
    });
  });

  group('coupures du franc CFA', () {
    test('créer : valeur entière > 0, nature connue, pas de doublon en service ; sans le geste, refus nommé', () {
      expect(refusCoupure(gestes: gestes, role: 'admin', valeur: 1500, nature: 'billet', existantes: const []), isNull);
      expect(refusCoupure(gestes: gestes, role: 'caissier', valeur: 1500, nature: 'billet', existantes: const [])!.code, codeParametresCaisseGeste);
      expect(refusCoupure(gestes: gestes, role: 'admin', valeur: 0, nature: 'billet', existantes: const [])!.code, codeCoupureValeur);
      expect(refusCoupure(gestes: gestes, role: 'admin', valeur: 12.5, nature: 'billet', existantes: const [])!.code, codeCoupureValeur);
      expect(refusCoupure(gestes: gestes, role: 'admin', valeur: 100, nature: 'jeton', existantes: const [])!.code, codeCoupureNature);
      // 10 000 billet existe dans les valeurs d'attente (référentiel vide).
      expect(refusCoupure(gestes: gestes, role: 'admin', valeur: 10000, nature: 'billet', existantes: const [])!.code, codeCoupureDoublon);
    });

    test('modifier une coupure : elle ne fait pas doublon avec elle-même ; une archivée ne fait pas doublon', () {
      final fiches = [
        {'id': 'C1', 'valeur': 1000, 'nature': 'billet', 'actif': true},
        {'id': 'C2', 'valeur': 500, 'nature': 'billet', 'actif': true},
        {'id': 'C3', 'valeur': 200, 'nature': 'piece', 'statut': 'archive'},
      ];
      expect(refusCoupure(gestes: gestes, role: 'admin', valeur: 1000, nature: 'billet', existantes: fiches, idExclu: 'C1'), isNull);
      expect(refusCoupure(gestes: gestes, role: 'admin', valeur: 500, nature: 'billet', existantes: fiches, idExclu: 'C1')!.code, codeCoupureDoublon);
      expect(refusCoupure(gestes: gestes, role: 'admin', valeur: 200, nature: 'piece', existantes: fiches), isNull);
    });

    test('archiver : jamais la dernière coupure en service ; une coupure créée sert au billetage', () {
      final fiches = [
        {'id': 'C1', 'valeur': 1000, 'nature': 'billet', 'actif': true},
        {'id': 'C2', 'valeur': 500, 'nature': 'billet', 'actif': true},
      ];
      expect(refusArchivageCoupure(gestes: gestes, role: 'admin', existantes: fiches, id: 'C1'), isNull);
      expect(refusArchivageCoupure(gestes: gestes, role: 'admin', existantes: [fiches[0], {...fiches[1], 'statut': 'archive'}], id: 'C1')!.code, codeCoupureDerniere);
      expect(refusArchivageCoupure(gestes: gestes, role: 'admin', existantes: fiches, id: 'ZZ')!.code, codeCoupureIntrouvable);
      final f = ficheCoupure(valeur: 1500, nature: 'billet', ordre: 3);
      expect(f['libelle'], 'Billet de 1500');
      expect(f['aConfirmer'], false);
      final cs = coupuresEnService([{...f, 'id': 'C9'}, ...fiches]);
      expect(totalBilletage({'C9': 2, 'C1': 1}, cs).total, 4000);
    });
  });

  group('compte du coffre', () {
    final plan = [
      {'num': '571100', 'classe': '5', 'libelle': 'Caisse'},
      {'num': '572000', 'classe': '5', 'libelle': 'Coffre'},
      {'num': '706000', 'classe': '7', 'libelle': 'Prestations'},
    ];
    test('vide : désactivé ; un compte de trésorerie du plan : accepté ; la caisse, un compte inconnu ou de produits : refus nommés', () {
      expect(refusCompteCoffre('', plan), isNull);
      expect(refusCompteCoffre('572000', plan), isNull);
      expect(refusCompteCoffre('571100', plan)!.code, codeCoffreCompteCaisse);
      expect(refusCompteCoffre('999999', plan)!.code, codeCoffreCompteInconnu);
      expect(refusCompteCoffre('706000', plan)!.code, codeCoffreCompteInconnu);
    });
  });

  group('remise exceptionnelle', () {
    test('sous le plafond : libre ; au-delà : refus nommé qui dit le plafond, la décision et le geste (la Direction)', () {
      expect(refusRemiseExceptionnelle(brut: 10000, remises: 1000, seuilPct: 10, role: 'caissier', gestes: gestes), isNull);
      final r = refusRemiseExceptionnelle(brut: 10000, remises: 1500, seuilPct: 10, role: 'caissier', gestes: gestes)!;
      expect(r.code, codeRemiseAuDela);
      // ADAPTÉ (RD-N77) : le refus dit la décision, sans date écrite en dur.
      expect(r.motif, contains('décision de la Direction'));
      expect(r.motif, contains('15'));
      expect(r.geste, contains('Autoriser une remise exceptionnelle'));
      expect(r.geste, contains('Direction'));
    });

    test('seule la Direction détient le geste d’origine ; elle couvre par son autorisation ; une autorisation sans le droit ne vaut pas (décision du 08/12/2026)', () {
      expect(refusRemiseExceptionnelle(brut: 10000, remises: 5000, seuilPct: 10, role: 'direction', gestes: gestes), isNull);
      expect(refusRemiseExceptionnelle(brut: 10000, remises: 5000, seuilPct: 10, role: 'da', gestes: gestes)!.code, codeRemiseAuDela);
      expect(refusRemiseExceptionnelle(brut: 10000, remises: 5000, seuilPct: 10, role: 'admin', gestes: gestes)!.code, codeRemiseAuDela);
      expect(refusRemiseExceptionnelle(brut: 10000, remises: 5000, seuilPct: 10, role: 'caissier', gestes: gestes, autorisePar: 'La Direction', roleAutorisateur: 'direction'), isNull);
      expect(refusRemiseExceptionnelle(brut: 10000, remises: 5000, seuilPct: 10, role: 'caissier', gestes: gestes, autorisePar: 'Paul', roleAutorisateur: 'caissier')!.code, codeRemiseAutorisationInvalide);
    });

    test('une fiche de rôle retire le geste à la Direction et l’accorde au comptable ; plafond hors bornes : la graine de 10 %', () {
      final g = DroitsGestes(fiches: [
        {'id': 'R1', 'role': 'direction', 'droitsGestes': {gesteCaisseAutoriserRemise: false}},
        {'id': 'R2', 'role': 'comptable', 'droitsGestes': {gesteCaisseAutoriserRemise: true}},
      ]);
      expect(refusRemiseExceptionnelle(brut: 10000, remises: 5000, seuilPct: 10, role: 'direction', gestes: g)!.code, codeRemiseAuDela);
      expect(refusRemiseExceptionnelle(brut: 10000, remises: 5000, seuilPct: 10, role: 'comptable', gestes: g), isNull);
      expect(g.peut('admin', gesteCaisseAutoriserRemise), isFalse);
      expect(seuilRemiseDe(null), 10);
      expect(seuilRemiseDe(150), 10);
      expect(seuilRemiseDe(5), 5);
      expect(seuilRemiseDe(0), 0);
      expect(refusRemiseExceptionnelle(brut: 10000, remises: 1, seuilPct: 0, role: 'caissier', gestes: gestes)!.code, codeRemiseAuDela);
    });
  });

  group('crédit patient : solde, historique, bons', () {
    final avoirs = [avoir('A1', 6000), avoir('A2', 2000, remb: 'especes'), avoir('A3', 1000, patient: 'P2')];

    test('le crédit est celui du patient (avoir non remboursé en espèces), jamais celui du caissier', () {
      expect(creditPatientDisponible('P1', avoirs, const []), 6000);
      expect(creditPatientDisponible('P2', avoirs, const []), 1000);
      expect(patientsAvecCredit(avoirs), {'P1', 'P2'});
    });

    test('un remboursement, une imputation et un bon en cours le diminuent ; une imputation contre-passée le rend', () {
      final imput = {'id': 'V1', 'type': codeTypeCreditPatient, 'patientId': 'P1', 'montant': 2000, 'sens': sensVersement, 'date': auj, 'factureNumero': 'FN-9'};
      expect(creditPatientDisponible('P1', avoirs, const [], versements: [imput]), 4000);
      expect(creditPatientDisponible('P1', avoirs, const [], versements: [imput, {'id': 'V2', 'sens': sensContrepassation, 'annule': 'V1', 'patientId': 'P1'}]), 6000);
      final bon = {'id': 'B1', 'patientId': 'P1', 'montant': 1000, 'statut': statutBonValide, 'motif': 'Retour', 'propositionLe': '2026-11-21T09:00:00'};
      expect(creditPatientDisponible('P1', avoirs, const [], versements: [imput], bons: [bon]), 3000);
      // Le remboursement versé d'un bon retenu n'est pas compté deux fois.
      final mvt = {'id': 'M1', 'sens': sensRemboursement, 'patientId': 'P1', 'montant': 1000, 'bonId': 'B1', 'statut': 'actif', 'date': auj};
      expect(creditPatientDisponible('P1', avoirs, [mvt], versements: [imput], bons: [bon]), 3000);
      final h = historiqueCredit('P1', avoirs: avoirs, bons: [bon], mouvements: [mvt], versements: [imput]);
      expect(h.map((e) => e.nature), containsAll(['avoir', 'remboursement', 'imputation', 'bon']));
      expect(h.where((e) => e.nature == 'avoir').single.montant, 6000);
      expect(h.where((e) => e.nature == 'imputation').single.montant, -2000);
    });

    test('un bon ne dépasse pas le crédit disponible : refus nommé', () {
      final r = proposerBon(
          avoir: avoirs.first,
          bons: const [],
          mouvements: const [],
          id: 'B1',
          montant: 5000,
          motifCode: 'retour_medicament',
          utilisateur: 'u',
          maintenant: maint,
          creditDisponible: 4000);
      expect(r.refus!.code, codeBonDepasseCredit);
      final ok = proposerBon(avoir: avoirs.first, bons: const [], mouvements: const [], id: 'B1', montant: 4000, motifCode: 'retour_medicament', utilisateur: 'u', maintenant: maint, creditDisponible: 4000);
      expect(ok.ok, isTrue);
    });
  });

  group('imputation du crédit sur la prochaine pièce', () {
    ResultatVersements regler(List<VersementSaisi> v, {num? credit, Map<String, Object?>? f}) =>
        reglerParVersements(f ?? facture(), v, lignes: ['L1', 'L2'], aujourdhui: auj, maintenant: maint, utilisateur: 'c1', creditPatient: credit);

    test('crédit + espèces règlent la pièce : aucun mouvement d’espèces pour la part imputée, débit 4191 contre crédit 706 (option A)', () {
      final r = regler(const [VersementSaisi(montant: 6000, type: codeTypeCreditPatient), VersementSaisi(montant: 2000, type: 'especes')], credit: 6000);
      expect(r.refus, isNull);
      expect(r.encaissement!.facture['statutPaiement'], 'soldee');
      final credit = r.versements.firstWhere((v) => v['type'] == codeTypeCreditPatient);
      expect(credit['compteTresorerie'], compteCreditPatient);
      expect(credit['imputationCredit'], true);
      expect(credit['patientId'], 'P1');
      double s(String compte, String sens) => r.ecritures.where((e) => '${e['compte']}' == compte).fold(0.0, (a, e) => a + (e[sens]! as num));
      expect(s(compteCreditPatient, 'debit'), 6000);
      expect(s(compteCaisse, 'debit'), 2000, reason: 'seule la part payée en espèces entre en caisse');
      expect(s(compteClientsPatients, 'credit'), 0, reason: 'aucun 411 : le logiciel n’en écrit pas pour la part patient');
      expect(s(comptePrestations, 'credit'), 8000, reason: 'option A : le produit est constaté à l’encaissement, imputation comprise (6 000 + 2 000, jamais plus que la pièce)');
      final debit = r.ecritures.fold<double>(0, (a, e) => a + (e['debit']! as num));
      final credite = r.ecritures.fold<double>(0, (a, e) => a + (e['credit']! as num));
      expect(debit, credite, reason: 'RG-10');
    });

    test('imputation : débit 4191 / crédit 706 ; le compte du crédit est lu du paramètre ; l’annulation rend le crédit (débit 706 / crédit 4191) ; rejeu : une seconde annulation est refusée', () {
      final r = reglerParVersements(facture(), const [VersementSaisi(montant: 8000, type: codeTypeCreditPatient)],
          lignes: ['L1', 'L2'], aujourdhui: auj, maintenant: maint, utilisateur: 'c1', creditPatient: 9000, comptes: const ComptesCaisse(creditPatient: '419900'));
      expect(r.refus, isNull);
      expect(r.ecritures.map((e) => e['compte']).toSet(), {'419900', comptePrestations});
      expect(r.ecritures.first['debit'], 8000);
      expect(r.ecritures.last['credit'], 8000);
      expect(r.versements.single['compteTresorerie'], '419900');
      final versement = {...r.versements.single, 'id': 'V1', 'statut': 'actif'};
      final c = contrepasserReglement({...r.encaissement!.facture}, 'V1', [versement], motif: 'erreur de saisie', aujourdhui: auj, maintenant: maint, utilisateur: 'compta');
      expect(c.ok, isTrue, reason: '${c.refus}');
      expect(c.ecritures.first['compte'], comptePrestations);
      expect(c.ecritures.first['debit'], 8000);
      expect(c.ecritures.last['compte'], '419900');
      expect(c.ecritures.last['credit'], 8000);
      expect(c.ecritures.map((e) => e['compte']), isNot(contains(compteClientsPatients)));
      final contre = {...c.contrepassations.first, 'id': 'V2', 'statut': 'actif'};
      expect(contrepasserReglement({...r.encaissement!.facture}, 'V1', [versement, contre], motif: 'rejeu', aujourdhui: auj, maintenant: maint).refusCode, codeVersementDejaAnnule);
    });

    test('le crédit couvre toute la pièce : aucune écriture au compte de la caisse', () {
      final r = regler(const [VersementSaisi(montant: 8000, type: codeTypeCreditPatient)], credit: 9000);
      expect(r.refus, isNull);
      expect(r.ecritures.where((e) => e['compte'] == compteCaisse), isEmpty);
    });

    test('refus nommés : au-delà du solde, solde inconnu, client libre', () {
      expect(regler(const [VersementSaisi(montant: 8000, type: codeTypeCreditPatient)], credit: 5000).refusCode, 'CREDIT_INSUFFISANT');
      expect(regler(const [VersementSaisi(montant: 8000, type: codeTypeCreditPatient)]).refusCode, 'CREDIT_PATIENT_INDISPONIBLE');
      expect(regler(const [VersementSaisi(montant: 8000, type: codeTypeCreditPatient)], credit: 9000, f: {...facture(), 'patientId': null}).refusCode, 'CREDIT_PATIENT_INDISPONIBLE');
    });

    test('sans crédit demandé, rien ne change : le type n’est pas offert aux types de la clinique', () {
      expect(typesVersementEnService(const []).map((t) => t.code), isNot(contains(codeTypeCreditPatient)));
    });

    test('l’imputation ne compte pas dans les espèces de la session (le compte du type n’est pas la caisse)', () {
      expect(codesTypesEspeces(const []), isNot(contains(codeTypeCreditPatient)));
    });
  });

  group('nature « consommable »', () {
    test('le brouillard ventile médicaments, consommables et actes', () {
      final session = {'id': 'S1'};
      final f = {
        ...facture(),
        'lignes': [
          {'id': 'L1', 'nature': 'medicament', 'partPatient': 1000},
          {'id': 'L2', 'nature': 'consommable', 'partPatient': 2000},
          {'id': 'L3', 'nature': 'acte', 'partPatient': 3000},
        ],
      };
      final v = [
        {'sessionId': 'S1', 'factureId': 'F9', 'lignes': ['L1', 'L2', 'L3'], 'montant': 6000, 'sens': sensVersement, 'type': 'especes', 'typeLibelle': 'Espèces'}
      ];
      final b = brouillardDeSession(session, versements: v, factures: [f]);
      expect(b.categories, ['medicaments', 'consommables', 'actes']);
      expect(b.cellules['Espèces']!['consommables'], 2000);
      expect(b.total, 6000);
    });

    test('la graine de la nature de facture est « à valider » et les produits consommables se reconnaissent par leur catégorie de stock', () {
      final g = natureFactureConsommablesSemence(ordre: 20);
      expect(g['libelle'], 'Consommables');
      expect(g['aConfirmer'], true);
      expect(produitEstConsommable({'categorie': 'conso_medical'}), isTrue);
      expect(produitEstConsommable({'categorie': 'medicament'}), isFalse);
    });
  });
}
