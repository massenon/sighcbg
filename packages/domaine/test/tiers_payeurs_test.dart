// LA FACTURE À UN TIERS (Direction de Baguidi, BE 1 à BE 12, 23/11/2026) : fiche du tiers, proposition à partir des LIGNES de plusieurs patients, décision de l'AIB (jamais le caissier),
// numéro à rang provisoire puis définitif, montant dû à deux modes, écritures équilibrées (D4 respectée), créance, règlement, lettrage, balance âgée, pièce figée, RG-09 inchangée.
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

typedef F = Map<String, Object?>;

CpdFiche v(String id, String situation, num taux, {String? effet, bool arrete = true}) => {
      'id': id, 'situation': situation, 'taux': taux, 'dateEffet': effet, 'statutArret': arrete ? cpdStatutArrete : cpdStatutNonArrete, 'arrete': arrete, 'aValider': !arrete, 'statut': 'actif',
    };
CpdFiche s(String code, String declencheur, int ordre) => {'id': 'S-$code', 'code': code, 'libelle': code, 'declencheur': declencheur, 'ordre': ordre, 'statut': 'actif'};

F facture(String id, String patientId, {List<F>? lignes, String numero = ''}) => {
      'id': id,
      'numero': numero.isEmpty ? 'FN-$id' : numero,
      'patientId': patientId,
      'patient': 'Patient $patientId',
      'patientCode': 'P/$patientId',
      'montantTTC': 30000,
      'statut': 'actif',
      'lignes': lignes ??
          [
            {'id': 'L1', 'designation': 'Consultation', 'montant': 10000, 'partAssureur': 0},
            {'id': 'L2', 'designation': 'Examen', 'montant': 20000, 'partAssureur': 5000},
          ],
    };

F tiers({String code = 'TP-001', String? ifu = '1201555000123', String nom = 'GIZ Bénin SARL', int? delai = 30, String type = 'entreprise', String dateEffet = '2026-01-01', String statut = 'actif'}) =>
    {'id': 'TPY-$code', 'code': code, 'version': 1, 'dateEffet': dateEffet, 'dateFin': null, 'nom': nom, 'ifu': ifu, 'type': type, 'delaiPaiementJours': delai, 'statut': statut};

void main() {
  setUp(Numerotation.reinitialiser);
  tearDown(Numerotation.reinitialiser);
  final situations = [s('ifu_actif', cpdDeclencheurIfuRenseigne, 1), s('ifu_inactif_ou_absent', cpdDeclencheurIfuAbsent, 2)];
  final bareme = [v('B1', 'ifu_inactif_ou_absent', 5, effet: '2026-09-07'), v('B2', 'ifu_actif', 1, arrete: false)];
  final patients = {'FAC1': facture('FAC1', 'PAT1'), 'FAC2': facture('FAC2', 'PAT2')};

  VerdictTiers proposer({
    String role = 'caissier',
    List<F>? demandees,
    List<F> pieces = const [],
    List<F>? versions,
    String date = '2026-11-20',
    String code = 'TP-001',
    List<F> meres = const [],
    DroitsGestes? gestes,
  }) =>
      tiersProposer(
          role: role,
          gestes: gestes,
          tiersCode: code,
          date: date,
          tiersVersions: versions ?? [tiers()],
          demandees: demandees ??
              [
                {'factureId': 'FAC1', 'ligneId': 'L1', 'montant': 10000},
                {'factureId': 'FAC2', 'ligneId': 'L2', 'montant': 15000},
              ],
          facturePatient: (id) => patients[id],
          piecesTiers: pieces,
          facturesMere: meres,
          auteur: 'Caissière',
          instant: '2026-11-20T10:00:00Z');

  F brouillon([F plus = const {}]) => {...proposer().donnees!, 'id': 'FTP1', ...plus};
  F decision({bool appliquer = true, int taux = 5}) => {'appliquer': appliquer, 'taux': appliquer ? taux : 0, 'situation': 'ifu_inactif_ou_absent'};

  group('BE 1 : le caissier propose et émet, il ne décide jamais de l\'AIB', () {
    test('le caissier propose ; le médecin est refusé (FACTURE_TIERS_RESERVEE)', () {
      expect(proposer().ok, isTrue);
      expect(proposer(role: 'medecin').refus!.code, 'FACTURE_TIERS_RESERVEE');
      expect(proposer(role: '').refus!.code, 'FACTURE_TIERS_RESERVEE');
    });

    test('décider de l\'AIB : le caissier est refusé (IMPUTATION_AIB_RESERVEE), le comptable décide ; le logiciel ne décide jamais (AIB_DECISION_ABSENTE)', () {
      final b = brouillon();
      F decider(String role, Map<String, Object?> saisie) => tiersDeciderAib(
              role: role, facture: b, saisie: saisie, acteur: 'X', instant: '2026-11-20T11:00:00Z', situations: situations, versions: bareme)
          .toJson();
      expect(decider('caissier', {'appliquer': true, 'taux': '5', 'mode': 'base_plus_aib'})['code'], 'IMPUTATION_AIB_RESERVEE');
      expect(decider('comptable', const {})['code'], 'AIB_DECISION_ABSENTE');
      final ok = decider('comptable', {'appliquer': true, 'taux': '2,5', 'mode': 'aib_soustrait'});
      expect(ok['ok'], isTrue);
      expect([(ok['decision'] as Map)['taux'], (ok['decision'] as Map)['mode']], [2.5, 'aib_soustrait'], reason: 'le taux SAISI (décimal) et qui porte l’AIB (01/12/2026)');
      expect(decider('comptable', {'appliquer': false})['code'], 'AIB_MOTIF_ABSENT');
      final non = decider('da', {'appliquer': false, 'motif': 'Le tiers paie lui-même son AIB'});
      expect((non['decision'] as Map)['taux'], 0);
    });

    test('le taux se SAISIT (01/12/2026) : illisible, nul ou sans « qui la porte », refus nommés ; plus de barème ni de refus AIB_SANS_BAREME (D1, D8 supprimées)', () {
      String? code(Map<String, Object?> saisie) =>
          tiersDeciderAib(role: 'comptable', facture: brouillon(), saisie: saisie, acteur: 'X', instant: 'i', situations: situations, versions: bareme).refus?.code;
      expect(code({'appliquer': true, 'taux': 'abc', 'mode': 'base_plus_aib'}), 'AIB_TAUX_INVALIDE');
      expect(code({'appliquer': true, 'taux': '0', 'mode': 'base_plus_aib'}), 'AIB_TAUX_NUL');
      expect(code({'appliquer': true, 'taux': '5', 'mode': 'autre'}), 'AIB_MODE_INCONNU');
      expect(code({'appliquer': true, 'taux': '5'}), isNull, reason: 'non dit : la pièce suit le réglage de la clinique');
      expect(code({'appliquer': true, 'taux': '1', 'mode': 'base_plus_aib', 'situation': 'ifu_actif'}), isNull, reason: 'l’ancien refus du 1 % non arrêté n’existe plus');
    });

    test('l\'émission exige la décision (TIERS_AIB_DECISION_ABSENTE) ; une pièce émise ne se redécide pas', () {
      expect(tiersControleEmission(role: 'caissier', facture: brouillon())!.refus!.code, 'TIERS_AIB_DECISION_ABSENTE');
      expect(tiersControleEmission(role: 'caissier', facture: brouillon({'aibDecision': decision()})), isNull);
      expect(tiersControleEmission(role: 'medecin', facture: brouillon({'aibDecision': decision()}))!.refus!.code, 'FACTURE_TIERS_RESERVEE');
      expect(tiersControleEmission(role: 'caissier', facture: brouillon({'aibDecision': decision(), 'statut': 'actif'}))!.refus!.code, 'FACTURE_TIERS_DEJA_EMISE');
      final r = tiersDeciderAib(
          role: 'comptable', facture: brouillon({'statut': 'actif'}), saisie: {'appliquer': false, 'motif': 'm'}, acteur: 'X', instant: 'i', situations: situations, versions: bareme);
      expect(r.refus!.code, 'FACTURE_TIERS_EMISE');
    });
  });

  group('BE 4 : plusieurs patients par pièce, une prestation pour un seul tiers', () {
    test('deux patients sur une pièce : montants, patients dits, part restante du patient calculée', () {
      final p = proposer().donnees!;
      expect(p['statut'], 'brouillon');
      expect(p['numero'], isNull, reason: 'un brouillon n\'a aucun numéro');
      expect(p['base'], 25000);
      expect((p['patients'] as List).length, 2);
      expect(p['patientIds'], ['PAT1', 'PAT2']);
      // ligne 1 : 10 000 de 10 000 → reste 0 ; ligne 2 : 20 000 - 5 000 assureur = 15 000, 15 000 pris → reste 0.
      expect(p['partPatientRestante'], 0);
      expect(p['piecesFilles'], ['FN-FAC1', 'FN-FAC2']);
      expect(p['delaiPaiementJours'], 30);
    });

    test('une ligne déjà prise (brouillon ou pièce) ne se refacture pas au-delà de ce qui reste ; un avoir TOTAL la libère', () {
      final deja = {...proposer().donnees!, 'id': 'FTP1'};
      final r = proposer(pieces: [deja], demandees: [
        {'factureId': 'FAC1', 'ligneId': 'L1', 'montant': 1}
      ]);
      expect(r.refus!.code, 'FACTURE_TIERS_MONTANT_DEPASSE');
      final libre = {...deja, 'statut': 'actif', 'montantAvoirs': 25000, 'montantTTC': 25000};
      expect(proposer(pieces: [libre], demandees: [
        {'factureId': 'FAC1', 'ligneId': 'L1', 'montant': 1}
      ]).ok, isTrue);
    });

    test('refus nommés : ligne double, ligne inconnue, facture inconnue, montant non entier, prix manquant, ligne déjà encaissée (le tiers se facture AVANT)', () {
      F l(String f, String lg, Object? m) => {'factureId': f, 'ligneId': lg, 'montant': m};
      expect(proposer(demandees: [l('FAC1', 'L1', 100), l('FAC1', 'L1', 100)]).refus!.code, 'FACTURE_TIERS_LIGNE_DOUBLE');
      expect(proposer(demandees: [l('FAC1', 'L9', 100)]).refus!.code, 'FACTURE_TIERS_LIGNE_INCONNUE');
      expect(proposer(demandees: [l('ZZZ', 'L1', 100)]).refus!.code, 'FACTURE_PATIENT_INTROUVABLE');
      expect(proposer(demandees: [l('FAC1', 'L1', 100.5)]).refus!.code, 'FACTURE_TIERS_MONTANT_INVALIDE');
      expect(proposer(demandees: [l('FAC1', 'L1', 0)]).refus!.code, 'FACTURE_TIERS_MONTANT_INVALIDE');
      expect(proposer(demandees: []).refus!.code, 'FACTURE_TIERS_SANS_LIGNE');
      patients['PX'] = facture('PX', 'PAT3', lignes: [
        {'id': 'L1', 'designation': 'Sans prix', 'montant': null, 'prixManquant': true},
        {'id': 'L2', 'designation': 'Déjà payée', 'montant': 5000, 'montantRegle': 5000},
      ]);
      expect(proposer(demandees: [l('PX', 'L1', 100)]).refus!.code, 'FACTURE_TIERS_PRIX_MANQUANT');
      expect(proposer(demandees: [l('PX', 'L2', 100)]).refus!.code, 'FACTURE_TIERS_APRES_ENCAISSEMENT');
      patients.remove('PX');
    });

    test('tiers : inconnu, sans version à la date, sans IFU, date illisible', () {
      expect(proposer(code: 'TP-999').refus!.code, 'TIERS_INCONNU');
      expect(proposer(date: '2025-01-01').refus!.code, 'TIERS_SANS_VERSION');
      expect(proposer(versions: [tiers(ifu: null)]).ok, isTrue, reason: 'l’IFU d’un tiers payeur n’est plus exigé (01/12/2026)');
      expect(proposer(date: '20/11/2026').refus!.code, 'FACTURE_TIERS_DATE_INVALIDE');
    });

    test('CONVERGENCE (BE 9) : une facture patient déjà réclamée par une facture du relevé de M9 ou une facture mère émise est refusée', () {
      final releve = {'id': 'FTP9', 'numero': 'FT-2026-0009', 'type': typeFactureTiersPayeur, 'origine': 'releve', 'statut': 'actif', 'montantTTC': 5000, 'piecesFilles': ['FN-FAC1']};
      final r = proposer(pieces: [releve]);
      expect(r.refus!.code, 'FILLE_DEJA_FACTUREE');
      expect(r.refus!.motif, contains('FT-2026-0009'));
      final mere = {'id': 'FM1', 'numero': 'FM-2026-0001', 'statut': 'actif', 'piecesFilles': ['FN-FAC2']};
      expect(proposer(meres: [mere]).refus!.code, 'FILLE_DEJA_FACTUREE');
    });
  });

  group('BE 8 : numéro FT-AAAA-… en rang provisoire du poste, puis rang définitif de la mère', () {
    test('provisoire : année de la pièce, rang propre au poste ; il ne ressemble à aucun numéro définitif', () {
      final n1 = tiersNumeroFactureProvisoire(date: '2026-11-20', poste: 'pf-1', pieces: const []);
      expect(n1, 'FT-2026-PROV-PF1-0001');
      expect(tiersNumeroProvisoire(n1), isTrue);
      final n2 = tiersNumeroFactureProvisoire(date: '2026-11-20', poste: 'pf-1', pieces: [
        {'numero': n1}
      ]);
      expect(n2, 'FT-2026-PROV-PF1-0002');
      expect(tiersNumeroFactureProvisoire(date: '2026-11-20', poste: 'PF2', pieces: [
        {'numero': n1}
      ]), 'FT-2026-PROV-PF2-0001');
      expect(tiersNumeroFactureProvisoire(date: '2027-01-02', poste: 'PF1', pieces: [
        {'numero': n1}
      ]), 'FT-2027-PROV-PF1-0001');
    });

    test('définitif : le plus grand rang définitif de l\'année + 1 ; les provisoires ne comptent pas ; une référence définitive ne se réécrit jamais', () {
      expect(tiersNumeroFactureDefinitif(date: '2026-11-20', pieces: const []), 'FT-2026-0001');
      expect(tiersNumeroFactureDefinitif(date: '2026-11-20', pieces: [
        {'numero': 'FT-2026-0004'},
        {'numero': 'FT-2025-0099'},
        {'numero': 'FT-2026-PROV-PF1-0007'}
      ]), 'FT-2026-0005');
      expect(tiersNumeroDefinitifDe('FT-2026-PROV-PF1-0001', ['FT-2026-0001', 'FT-2026-0002']), 'FT-2026-0003');
      expect(tiersNumeroDefinitifDe('FT-2026-0001', ['FT-2026-0001']), isNull);
    });

    test('le rejeu : le numéro ne change que de provisoire à définitif de la même année, une seule fois', () {
      final avant = {...brouillon({'aibDecision': decision()}), 'statut': 'actif', 'origine': 'lignes', 'numero': 'FT-2026-PROV-PF1-0001'};
      expect(tiersRefusRejeu(avant, {...avant, 'numero': 'FT-2026-0003'}), isNull);
      expect(tiersRefusRejeu(avant, {...avant, 'numero': 'FT-2025-0003'})!['code'], 'FACTURE_TIERS_NUMERO_FIGE');
      final def = {...avant, 'numero': 'FT-2026-0003'};
      expect(tiersRefusRejeu(def, {...def, 'numero': 'FT-2026-0004'})!['code'], 'FACTURE_TIERS_NUMERO_FIGE');
    });

    test('une pièce émise ne se réécrit jamais : montant, tiers, lignes figés ; les traces MECeF et les avoirs portés évoluent', () {
      final avant = {...brouillon({'aibDecision': decision()}), 'statut': 'actif', 'origine': 'lignes', 'numero': 'FT-2026-0003'};
      expect(tiersRefusRejeu(avant, {...avant, 'base': 1})!['code'], 'FACTURE_TIERS_FIGEE');
      expect(tiersRefusRejeu(avant, {...avant, 'tiersCode': 'TP-002'})!['code'], 'FACTURE_TIERS_FIGEE');
      expect(tiersRefusRejeu(avant, {...avant, 'montantAvoirs': 100, 'statutMecef': 'valide', 'numeroMecef': 'N1'}), isNull);
      expect(tiersRefusRejeu({...avant, 'statut': 'brouillon'}, {...avant, 'base': 1, 'statut': 'brouillon'}), isNull, reason: 'un brouillon se complète');
    });
  });

  group('BE 2 : le montant dû, réglage à deux modes', () {
    test('base + AIB (défaut d\'attente) : le net à payer du moteur MECeF ; AIB soustrait : base moins AIB ; sans AIB, les deux coïncident', () {
      expect(tiersMontantDu(base: 25000, aib: 1250, mode: tiersModeBasePlusAib), 26250);
      expect(tiersMontantDu(base: 25000, aib: 1250, mode: tiersModeAibSoustrait), 23750);
      expect(tiersMontantDu(base: 25000, aib: 0, mode: tiersModeBasePlusAib), tiersMontantDu(base: 25000, aib: 0, mode: tiersModeAibSoustrait));
      expect(tiersModeDe('n\'importe quoi'), tiersModeBasePlusAib, reason: 'une valeur illisible retombe sur le défaut d\'attente');
      expect(definitionDeParametre(cleTiersModeMontantDu)!.defaut, tiersModeBasePlusAib);
      expect(definitionDeParametre(cleTiersModeMontantDu)!.source, contains('à confirmer'));
    });

    test('lu en base, versionné par date : la version datée l\'emporte, sinon le défaut', () {
      final fiches = [
        {'cle': cleTiersModeMontantDu, 'valeur': tiersModeAibSoustrait, 'dateEffet': '2026-12-01', 'statut': 'actif'}
      ];
      expect(tiersModeMontantDuA(const [], '2026-11-20'), tiersModeBasePlusAib);
      expect(tiersModeMontantDuA(fiches, '2026-11-20'), tiersModeBasePlusAib, reason: 'pas encore en vigueur');
      expect(tiersModeMontantDuA(fiches, '2026-12-05'), tiersModeAibSoustrait);
    });

    test('l\'émission fige le mode et le montant dû sur la pièce', () {
      final b = brouillon({'aibDecision': decision()});
      final m1 = tiersMontantsEmission(b, mode: tiersModeBasePlusAib).donnees!;
      expect([m1['aibMontant'], m1['netAPayer'], m1['montantDu'], m1['modeMontantDu']], [1250, 26250, 26250, tiersModeBasePlusAib]);
      final m2 = tiersMontantsEmission(b, mode: tiersModeAibSoustrait).donnees!;
      expect([m2['aibMontant'], m2['netAPayer'], m2['montantDu'], m2['modeMontantDu']], [1250, 26250, 23750, tiersModeAibSoustrait]);
      expect(tiersMontantsEmission(brouillon(), mode: tiersModeBasePlusAib).refus!.code, 'TIERS_AIB_DECISION_ABSENTE');
    });
  });

  group('BE 6 : les écritures de la facture et de l\'avoir, équilibrées (RG-10), D4 respectée', () {
    F emise(String mode, {bool avecAib = true}) {
      final b = brouillon({'aibDecision': decision(appliquer: avecAib)});
      return {...b, ...tiersMontantsEmission(b, mode: mode).donnees!, 'statut': 'actif', 'numero': 'FT-2026-0001', 'id': 'FTP1', 'tiersNom': 'GIZ'};
    }

    int deb(List<F> e) => e.fold<int>(0, (n, x) => n + (x['debit'] as int));
    int cre(List<F> e) => e.fold<int>(0, (n, x) => n + (x['credit'] as int));

    test('mode base + AIB : clients au débit du net, produit et AIB collecté au crédit, brouillon, journal des ventes', () {
      final r = ecrituresFactureTiers(emise(tiersModeBasePlusAib), comptes: CpdComptesAib.graine);
      expect(r.passee, isTrue);
      expect(deb(r.ecritures), cre(r.ecritures), reason: 'RG-10');
      expect(deb(r.ecritures), 26250);
      expect(r.ecritures.every((x) => x['statut'] == 'brouillon' && x['journal'] == 'VTE'), isTrue);
      expect(r.ecritures.firstWhere((x) => x['compte'] == CpdComptesAib.graine.retenu)['credit'], 1250, reason: 'AIB COLLECTÉ, sens non subi');
      expect(r.ecritures.any((x) => x['compte'] == CpdComptesAib.graine.subi), isFalse, reason: 'D4 : jamais de compte d\'AIB subi');
    });

    test('l\'assureur RETIENT l\'AIB (01/12/2026) : la facture est passée — débit Clients du dû (base − AIB), débit AIB subi, crédit HT et TVA ; l\'avoir contre-passe au prorata', () {
      final f = emise(tiersModeAibSoustrait);
      final r = ecrituresFactureTiers(f, comptes: CpdComptesAib.graine);
      expect(r.passee, isTrue);
      final subi = r.ecritures.firstWhere((e) => e['compte'] == CpdComptesAib.graine.subi);
      expect([subi['debit'], subi['credit']], [f['aibMontant'], 0]);
      expect(r.ecritures.any((e) => e['compte'] == CpdComptesAib.graine.retenu), isFalse, reason: 'rien en AIB collecté : c’est l’assureur qui retient');
      expect(deb(r.ecritures), cre(r.ecritures), reason: 'RG-10');
      expect(r.ecritures.firstWhere((e) => e['compte'] == '411000')['debit'], f['montantDu']);
      final a = ecrituresAvoirFactureTiers(f, montant: f['montantTTC'] as num, numeroAvoir: 'AV-1', pieceAvoirId: 'A1', jour: '2026-11-21', comptes: CpdComptesAib.graine);
      expect(a.passee, isTrue);
      expect(deb(a.ecritures), cre(a.ecritures));
      expect(a.ecritures.firstWhere((e) => e['compte'] == CpdComptesAib.graine.subi)['credit'], f['aibMontant']);
      final ancienne = ecrituresAvoirFactureTiers({...f, 'ecritureStatut': 'non_passee'}, montant: 1000, numeroAvoir: 'AV-2', pieceAvoirId: 'A2', jour: '2026-11-21', comptes: CpdComptesAib.graine);
      expect(ancienne.passee, isFalse, reason: 'une pièce d’avant le 01/12/2026 sans écriture : son avoir n’en passe pas');
    });

    test('mode AIB soustrait SANS AIB (taux 0) : les deux modes coïncident, l\'écriture est passée', () {
      final r = ecrituresFactureTiers(emise(tiersModeAibSoustrait, avecAib: false), comptes: CpdComptesAib.graine);
      expect(r.passee, isTrue);
      expect(deb(r.ecritures), 25000);
      expect(deb(r.ecritures), cre(r.ecritures));
    });

    test('l\'avoir contre-passe au prorata CUMULÉ : chaque avoir équilibré, la somme des avoirs refait exactement la facture', () {
      final f = emise(tiersModeBasePlusAib);
      var cumul = 0;
      var debits = 0, credits = 0;
      var auteur = f;
      for (final m in [7001, 9999, 8000]) {
        final r = ecrituresAvoirFactureTiers(auteur, montant: m, numeroAvoir: 'AV-$m', pieceAvoirId: 'A$m', jour: '2026-11-21', comptes: CpdComptesAib.graine);
        expect(r.passee, isTrue);
        expect(deb(r.ecritures), cre(r.ecritures), reason: 'RG-10 pour l\'avoir $m');
        debits += deb(r.ecritures);
        credits += cre(r.ecritures);
        cumul += m;
        auteur = {...auteur, 'montantAvoirs': cumul};
      }
      expect(cumul, 25000);
      expect(credits, 26250, reason: 'la créance entière est contre-passée : base + AIB');
      expect(debits, credits);
    });
  });

  group('BE 7 : la créance, le règlement reçu, le lettrage, la balance âgée', () {
    F piece(String id, {String tiersCode = 'TP-001', int du = 26250, String date = '2026-10-01', Object? delai = 30, String statut = 'actif', num avoirs = 0}) => {
          'id': id, 'numero': 'FT-2026-$id', 'type': typeFactureTiersPayeur, 'statut': statut, 'tiersCode': tiersCode, 'tiersNom': tiersCode, 'montantDu': du, 'montantTTC': 25000, 'date': date,
          'delaiPaiementJours': delai, if (avoirs > 0) 'montantAvoirs': avoirs,
        };
    F reglement(String id, int montant, {String tiersCode = 'TP-001', String ref = 'VIR1'}) => {'id': id, 'numero': 'RGT-$id', 'tiersCode': tiersCode, 'montant': montant, 'referencePaiement': ref, 'statut': 'actif'};
    F lettrage(String regl, String fac, int m) => {'id': 'L$regl$fac', 'reglementId': regl, 'factureTiersId': fac, 'montant': m, 'statut': 'actif'};
    const bornes = (borne1: 30, borne2: 90);

    test('créance = dû moins lettrages, jamais négative ; une pièce non émise (brouillon, archive) n\'en a pas', () {
      final f = piece('A');
      expect(tiersCreanceFacture(f, const []), 26250);
      expect(tiersCreanceFacture(f, [lettrage('R1', 'A', 10000)]), 16250);
      expect(tiersCreanceFacture(f, [lettrage('R1', 'A', 99999)]), 0);
      expect(tiersCreanceFacture(f, [{...lettrage('R1', 'A', 10000), 'statut': 'archive'}]), 26250, reason: 'un lettrage défait ne compte plus');
      expect(tiersCreanceFacture(piece('A', statut: 'brouillon'), const []), 0);
      expect(tiersCreanceFacture(piece('A', statut: 'archive'), const []), 0);
    });

    test('un avoir réduit la créance au prorata, un avoir total l\'annule', () {
      expect(tiersCreanceFacture(piece('A', avoirs: 25000), const []), 0);
      expect(tiersCreanceFacture(piece('A', avoirs: 12500), const []), 13125);
    });

    test('le règlement : montant entier > 0, référence, mode, doublon par tiers, tiers connu, geste (le caissier encaisse un règlement)', () {
      VerdictTiers regl(Map<String, Object?> saisie, {String role = 'caissier', List<F> deja = const []}) =>
          tiersValiderReglement(role: role, saisie: saisie, tiersVersions: [tiers()], reglements: deja, aujourdhui: '2026-11-20');
      final ok = {'tiersCode': 'TP-001', 'montant': 5000, 'referencePaiement': 'VIR1', 'mode': 'virement'};
      expect(regl(ok).ok, isTrue);
      expect(regl(ok, role: 'medecin').refus!.code, 'REGLEMENT_TIERS_RESERVE');
      expect(regl({...ok, 'tiersCode': 'TP-9'}).refus!.code, 'TIERS_INCONNU');
      expect(regl({...ok, 'montant': 0}).refus!.code, 'REGLEMENT_TIERS_MONTANT_INVALIDE');
      expect(regl({...ok, 'montant': 10.5}).refus!.code, 'REGLEMENT_TIERS_MONTANT_INVALIDE');
      expect(regl({...ok, 'referencePaiement': ' '}).refus!.code, 'REGLEMENT_TIERS_REFERENCE_ABSENTE');
      expect(regl({...ok, 'mode': ''}).refus!.code, 'REGLEMENT_TIERS_MODE_ABSENT');
      expect(regl(ok, deja: [reglement('R0', 100)]).refus!.code, 'REGLEMENT_TIERS_DEJA_SAISI');
    });

    test('le lettrage : corriger_facture_tiers (pas le caissier), même tiers, dans le dû, dans le reste du règlement ; un trop-perçu reste non lettré', () {
      final factures = [piece('A'), piece('B', du: 10000), piece('C', tiersCode: 'TP-002')];
      final r = reglement('R1', 30000);
      VerdictTiers lettrer(List<Map<String, Object?>> aff, {String role = 'comptable', List<F> deja = const [], F? regl}) =>
          tiersLettrer(role: role, reglement: regl ?? r, affectations: aff, factures: factures, lettrages: deja);
      expect(lettrer([{'factureTiersId': 'A', 'montant': 100}], role: 'caissier').refus!.code, 'LETTRAGE_TIERS_RESERVE');
      expect(lettrer([{'factureTiersId': 'A', 'montant': 26250}, {'factureTiersId': 'B', 'montant': 3750}]).donnees, {'lettre': 30000, 'resteNonLettre': 0});
      expect(lettrer([{'factureTiersId': 'A', 'montant': 20000}]).donnees!['resteNonLettre'], 10000);
      expect(lettrer(const []).refus!.code, 'LETTRAGE_TIERS_VIDE');
      expect(lettrer([{'factureTiersId': 'A', 'montant': 1}, {'factureTiersId': 'A', 'montant': 1}]).refus!.code, 'LETTRAGE_TIERS_FACTURE_DOUBLE');
      expect(lettrer([{'factureTiersId': 'Z', 'montant': 1}]).refus!.code, 'LETTRAGE_TIERS_FACTURE_INCONNUE');
      expect(lettrer([{'factureTiersId': 'C', 'montant': 1}]).refus!.code, 'LETTRAGE_TIERS_AUTRE_TIERS');
      expect(lettrer([{'factureTiersId': 'A', 'montant': 0}]).refus!.code, 'LETTRAGE_TIERS_MONTANT_INVALIDE');
      expect(lettrer([{'factureTiersId': 'B', 'montant': 10001}]).refus!.code, 'LETTRAGE_TIERS_DEPASSE');
      expect(lettrer([{'factureTiersId': 'A', 'montant': 26250}], regl: reglement('R2', 1000)).refus!.code, 'LETTRAGE_TIERS_AU_DELA_DU_REGLEMENT');
      // un règlement plus grand que les factures dues : le surplus reste non lettré (jamais rendu)
      final gros = reglement('R3', 50000);
      final v1 = lettrer([{'factureTiersId': 'A', 'montant': 26250}, {'factureTiersId': 'B', 'montant': 10000}], regl: gros);
      expect(v1.donnees!['resteNonLettre'], 13750);
    });

    test('balance âgée : tranches lues des bornes, échéance = date + délai du tiers, sans délai « non calculable » (jamais zéro), règlements non lettrés à part', () {
      final factures = [
        piece('A', date: '2026-11-10'), // 10 jours : tranche 1, échéance 10/12 : pas en retard
        piece('B', date: '2026-09-01', du: 10000), // 80 jours : tranche 2, échéance 01/10 : en retard
        piece('C', date: '2026-06-01', du: 5000, delai: null), // 172 jours : tranche 3, délai absent
        piece('D', tiersCode: 'TP-002', date: '2026-11-01', du: 7000),
        piece('E', date: '2026-11-01', du: 100, statut: 'brouillon'),
      ];
      final b = tiersCreances(date: '2026-11-20', factures: factures, lettrages: [lettrage('R1', 'B', 4000)], reglements: [reglement('R1', 9000)], bornes: bornes);
      final l1 = (b['lignes'] as List).cast<F>().firstWhere((l) => l['code'] == 'TP-001');
      expect([l1['tranche1'], l1['tranche2'], l1['tranche3']], [26250, 6000, 5000]);
      expect(l1['du'], 26250 + 6000 + 5000);
      expect(l1['enRetard'], 6000, reason: 'B (échue le 01/10) ; C n\'a pas d\'échéance calculable ; A n\'est pas échue');
      expect(l1['echeanceIncalculable'], 5000);
      expect(b['total'], 26250 + 6000 + 5000 + 7000);
      expect(b['nonLettre'], 5000, reason: 'le règlement R1 de 9 000, 4 000 lettrés');
      expect(tiersEcheance(piece('A', date: '2026-11-10')), '2026-12-10');
      expect(tiersEcheance(piece('C', delai: null)), isNull);
      // les bornes sont un réglage : 10 et 20 jours changent les tranches
      final b2 = tiersCreances(date: '2026-11-20', factures: [piece('A', date: '2026-11-01')], lettrages: const [], reglements: const [], bornes: (borne1: 10, borne2: 20));
      expect((b2['lignes'] as List).single['tranche2'], 26250);
    });

    test('les bornes se lisent en base (30 et 90 semées), une paire incohérente retombe ensemble sur les valeurs semées', () {
      expect(bornesBalanceAgeeTiersA(const [], '2026-11-20'), (borne1: 30, borne2: 90));
      final f = [
        {'cle': cleTiersBalanceBorne1, 'valeur': 15, 'dateEffet': '2026-01-01', 'statut': 'actif'},
        {'cle': cleTiersBalanceBorne2, 'valeur': 45, 'dateEffet': '2026-01-01', 'statut': 'actif'},
      ];
      expect(bornesBalanceAgeeTiersA(f, '2026-11-20'), (borne1: 15, borne2: 45));
      final mauvais = [
        {'cle': cleTiersBalanceBorne1, 'valeur': 50, 'dateEffet': '2026-01-01', 'statut': 'actif'},
        {'cle': cleTiersBalanceBorne2, 'valeur': 40, 'dateEffet': '2026-01-01', 'statut': 'actif'},
      ];
      expect(bornesBalanceAgeeTiersA(mauvais, '2026-11-20'), (borne1: 30, borne2: 90));
    });

    test('les deux circuits alimentent la MÊME créance (BE 9) : une pièce née du relevé de M9, sans code de tiers, figure par son IFU', () {
      final releve = {'id': 'R', 'numero': 'FT-2026-0001', 'type': typeFactureTiersPayeur, 'origine': 'releve', 'statut': 'actif', 'netAPayer': 18900, 'montantTTC': 18000, 'acheteurIfu': '1201555000123', 'acheteurNom': 'NSIA', 'date': '2026-11-01'};
      final b = tiersCreances(date: '2026-11-20', factures: [releve, piece('A', date: '2026-11-10')], lettrages: const [], reglements: const [], bornes: bornes);
      final codes = [for (final l in (b['lignes'] as List).cast<F>()) l['code']];
      expect(codes, containsAll(['ifu:1201555000123', 'TP-001']));
      expect(tiersDuDeLaPiece(releve), 18900, reason: 'le net à payer de la pièce du relevé');
    });
  });

  group('fiche du tiers : champs, versions datées', () {
    test('nom, type, IFU (13 chiffres) et délai (0 à 365) contrôlés avec des refus nommés', () {
      F champs([Map<String, Object?> plus = const {}]) => {'nom': 'GIZ', 'type': 'entreprise', ...plus};
      expect(tiersLireChamps(champs()).ok, isTrue);
      expect(tiersLireChamps(champs({'nom': ' '})).refus!.code, 'TIERS_NOM_ABSENT');
      expect(tiersLireChamps(champs({'type': 'x'})).refus!.code, 'TIERS_TYPE_INCONNU');
      expect(tiersLireChamps(champs({'ifu': '123'})).refus!.code, 'IFU_INVALIDE');
      expect(tiersLireChamps(champs({'ifu': '1201 5550 00123'})).donnees!['ifu'], '1201555000123');
      expect(tiersLireChamps(champs({'delaiPaiementJours': 400})).refus!.code, 'TIERS_DELAI_INVALIDE');
      expect(tiersLireChamps(champs({'delaiPaiementJours': ''})).donnees!['delaiPaiementJours'], isNull, reason: 'délai non convenu : l\'échéance sera non calculable');
      expect(tiersLireChamps(champs({'type': 'assureur'})).ok, isTrue);
    });

    test('une pièce lit la version EN VIGUEUR à SA date', () {
      final vs = [
        tiers(nom: 'Ancien nom', dateEffet: '2026-01-01')..['dateFin'] = '2026-06-30',
        {...tiers(nom: 'Nouveau nom', dateEffet: '2026-07-01'), 'version': 2, 'id': 'V2'},
      ];
      expect(tiersALaDate(vs, 'TP-001', '2026-03-01')!['nom'], 'Ancien nom');
      expect(tiersALaDate(vs, 'TP-001', '2026-07-01')!['nom'], 'Nouveau nom');
      expect(tiersALaDate(vs, 'TP-001', '2025-12-31'), isNull);
    });
  });

  group('RG-09 : la carte d\'assurance valide À LA DATE DE FACTURATION n\'est pas touchée', () {
    test('carteValide se lit toujours à la date (le jour d\'expiration reste valide, le lendemain non)', () {
      final patient = {'id': 'P1', 'assureur': 'NSIA', 'carteExpiration': '2026-08-16'};
      expect(carteValide(patient, const [], '2026-08-16'), isTrue);
      expect(carteValide(patient, const [], '2026-08-17'), isFalse);
      expect(carteValide(null, const [], '2026-08-16'), isFalse);
    });

    test('le module des tiers n\'importe ni ne lit la couverture : un tiers de type assureur n\'ouvre aucun droit de plus à un patient', () {
      final src = File('lib/src/comptabilite/tiers_payeurs.dart').readAsStringSync();
      expect(src.contains('prise_en_charge'), isFalse);
      expect(src.contains('carteValide'), isFalse);
      expect(src.contains('couvertureALaDate'), isFalse);
    });
  });
}
