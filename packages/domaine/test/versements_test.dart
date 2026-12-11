// LES VERSEMENTS (Direction de Baguidi, 20/11/2026, §13) : allocation, plafond, écriture par type, compatibilité d'une ancienne facture, refus nommés, contre-passation.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

const auj = '2026-11-20';
const maint = '2026-11-20T10:00:00.000';

/// Une facture de deux lignes (5 000 et 3 000) pour un patient non assuré.
Map<String, Object?> facture({num partAssurance = 0}) => {
      'id': 'F1',
      'numero': 'FN-2026-00001',
      'patient': 'PATIENT-TEST',
      'date': auj,
      'montantTTC': 8000 + partAssurance,
      'partPatient': 8000,
      'partAssurance': partAssurance,
      'montantPaye': 0,
      'reliquat': 8000,
      'statutPaiement': 'impayee',
      'lignes': [
        {'id': 'L1', 'designation': 'Analyse', 'categorie': 'analyse', 'quantite': 1, 'prixUnitaire': 5000, 'partPatient': 5000, 'partAssureur': 0, 'statutPaiement': 'du'},
        {'id': 'L2', 'designation': 'Consultation', 'categorie': 'consultation', 'quantite': 1, 'prixUnitaire': 3000, 'partPatient': 3000, 'partAssureur': 0, 'statutPaiement': 'du'},
      ],
    };

ResultatVersements regler(Map<String, Object?> f, List<VersementSaisi> v, {List<String>? lignes, List<Map<String, Object?>> existants = const [], List<Map<String, Object?>> ecritures = const []}) =>
    reglerParVersements(f, v, lignes: lignes, aujourdhui: auj, maintenant: maint, utilisateur: 'caissier1', versementsExistants: existants, ecritures: ecritures);

double som(Iterable<Map<String, Object?>> e, String compte, String sens) => e.where((x) => '${x['compte']}' == compte).fold(0.0, (a, x) => a + (x[sens]! as num));

void main() {
  const momo = VersementSaisi(montant: 5000, type: 'mobile_money', modalite: 'MV01', reference: 'MP2611.1234');
  const cash = VersementSaisi(montant: 3000, type: 'especes');

  test('deux versements de types différents règlent la facture : une ligne par versement, deux écritures plates sur deux comptes de trésorerie', () {
    final r = regler(facture(), [momo, cash], lignes: ['L1', 'L2']);
    expect(r.refus, isNull);
    expect(r.versements.length, 2);
    expect(r.encaissement!.facture['statutPaiement'], 'soldee');
    expect(r.encaissement!.facture['montantPaye'], 8000);
    expect(r.encaissement!.facture['reliquat'], 0);
    expect(r.encaissement!.facture['modePaiement'], modeMixte);
    expect(r.encaissement!.lignesReglees, ['L1', 'L2']);
    // Référentiel SYSCOHADA (07/12/2026, à valider par le comptable) : le Mobile Money MTN va au sous-compte de monnaie électronique de l'opérateur (correspondance par défaut).
    expect(r.versements.map((v) => v['compteTresorerie']), ['552100', compteCaisse]);
    expect(r.versements.first['modaliteLibelle'], 'MTN');
    expect(r.versements.map((v) => v['numero']).toSet().length, 2, reason: 'deux numéros distincts');
    // Une écriture par versement : débit du compte du type, crédit 706 du même montant, équilibrée, brouillon.
    expect(som(r.ecritures, '552100', 'debit'), 5000);
    expect(som(r.ecritures, compteCaisse, 'debit'), 3000);
    expect(som(r.ecritures, comptePrestations, 'credit'), 8000);
    expect(r.ecritures.fold(0.0, (a, x) => a + (x['debit']! as num)), r.ecritures.fold(0.0, (a, x) => a + (x['credit']! as num)));
    expect(r.ecritures.every((x) => x['statut'] == 'brouillon'), isTrue);
    expect({for (final x in r.ecritures) x['numero']}.length, 1, reason: 'une seule pièce de caisse pour la facture');
  });

  test('la part de l\'assureur (411) n\'est constatée qu\'au PREMIER versement, une seule fois', () {
    final r = regler(facture(partAssurance: 2000), [momo, cash], lignes: ['L1', 'L2']);
    expect(r.refus, isNull);
    // Référentiel SYSCOHADA (07/12/2026) : la part assurée va à la créance de la COMPAGNIE (411120 par défaut), marquée.
    expect(som(r.ecritures, cpaCompteCreanceCompagnieGraine, 'debit'), 2000);
    expect(r.ecritures.where((x) => x['compte'] == cpaCompteCreanceCompagnieGraine && x['creanceAssureur'] == true).length, 1);
    expect(som(r.ecritures, comptePrestations, 'credit'), 10000);
    expect(r.ecritures.fold(0.0, (a, x) => a + (x['debit']! as num)), r.ecritures.fold(0.0, (a, x) => a + (x['credit']! as num)));
  });

  test('un seul type : la facture garde ce mode (et non « mixte »)', () {
    final r = regler(facture(), [const VersementSaisi(montant: 8000, type: 'tpe')], lignes: ['L1', 'L2']);
    expect(r.encaissement!.facture['modePaiement'], 'tpe');
  });

  test('prestation bloquée : une ligne n\'est réglée que si elle l\'est entièrement ; le total des versements doit égaler les lignes cochées (refus nommé)', () {
    final r = regler(facture(), [momo, const VersementSaisi(montant: 1000, type: 'especes')], lignes: ['L1', 'L2']);
    expect(r.refusCode, codeVersementsEcartLignes);
    expect(r.refus, contains(money(2000)));
    expect(r.versements, isEmpty);
    expect(r.ecritures, isEmpty);
    // Seule la ligne cochée est réglée : L2 reste due.
    final partiel = regler(facture(), [momo], lignes: ['L1']);
    expect(partiel.encaissement!.lignesReglees, ['L1']);
    expect(partiel.encaissement!.restantDu, 3000);
    expect(partiel.encaissement!.facture['statutPaiement'], 'partielle');
  });

  test('plafond : la somme des versements ne dépasse jamais le dû (refus nommé), avec ou sans prestations cochées', () {
    final trop = regler(facture(), [momo, const VersementSaisi(montant: 4000, type: 'especes')], lignes: ['L1', 'L2']);
    expect(trop.refusCode, codeVersementSuperieurAuDu);
    expect(trop.refusCode, 'VERSEMENT_SUPERIEUR_AU_DU');
    expect(trop.refus, contains('ne dépasse jamais le dû'));
    expect(trop.versements, isEmpty);
    expect(trop.ecritures, isEmpty);
    // Sans lignes cochées : l'allocation suit l'ordre de la pièce, et 5 000 + 3 000 la solde.
    final ordre = regler(facture(), [momo, cash]);
    expect(ordre.refus, isNull);
    expect(ordre.encaissement!.lignesReglees, ['L1', 'L2']);
    // Un montant qui ne couvre aucune ligne entière est refusé : jamais d'argent sans ligne pour le porter.
    final aucune = regler(facture(), [const VersementSaisi(montant: 2000, type: 'especes')]);
    expect(aucune.refusCode, codeVersementsMontantNonAlloue);
  });

  test('refus nommés : liste vide, montant, type inconnu, modalité d\'un autre type, référence exigée, référence déjà utilisée', () {
    expect(regler(facture(), const []).refusCode, codeVersementsVides);
    expect(regler(facture(), [const VersementSaisi(montant: 0, type: 'especes')]).refusCode, codeVersementMontant);
    expect(regler(facture(), [const VersementSaisi(montant: -500, type: 'especes')]).refusCode, codeVersementMontant, reason: 'strictement positif');
    expect(regler(facture(), [const VersementSaisi(montant: 1500.5, type: 'especes')]).refusCode, codeVersementMontant, reason: 'entier');
    expect(regler(facture(), [const VersementSaisi(montant: 8000, type: 'cheque_maison')]).refusCode, codeVersementTypeInconnu);
    expect(regler(facture(), [const VersementSaisi(montant: 8000, type: 'especes', modalite: 'MV01')]).refusCode, codeVersementModaliteInconnue);
    final sansRef = regler(facture(), [const VersementSaisi(montant: 8000, type: 'mobile_money', modalite: 'MV01')]);
    expect(sansRef.refusCode, codeVersementReferenceExigee);
    final ok = regler(facture(), [momo, cash], lignes: ['L1', 'L2']);
    // La même référence sur une autre facture : refusée en nommant.
    final autre = {...facture(), 'id': 'F2', 'numero': 'FN-2026-00002'};
    final dup = regler(autre, [momo, cash], existants: [for (final (i, v) in ok.versements.indexed) {...v, 'id': 'V$i'}]);
    expect(dup.refusCode, codeVersementReferenceUtilisee);
    // Deux fois la même référence dans le même règlement.
    expect(regler(facture(), [momo, const VersementSaisi(montant: 3000, type: 'mobile_money', reference: 'mp2611.1234')], lignes: ['L1', 'L2']).refusCode, codeVersementReferenceUtilisee);
  });

  test('le type est un PARAMÈTRE : un type créé par la clinique est accepté, un type archivé ou inactif est refusé, le compte suit la fiche', () {
    final types = [
      ...typesVersementSemence(),
      {'id': 'TV09', 'code': 'cheque', 'libelle': 'Chèque', 'compteTresorerie': '521100', 'referenceExigee': true, 'actif': true},
      {'id': 'TV10', 'code': 'virement', 'libelle': 'Virement', 'compteTresorerie': '521200', 'actif': false},
    ];
    ResultatVersements avec(String code, {String ref = ''}) =>
        reglerParVersements(facture(), [VersementSaisi(montant: 8000, type: code, reference: ref)], lignes: ['L1', 'L2'], aujourdhui: auj, maintenant: maint, typesFiches: types);
    final c = avec('cheque', ref: 'CH-778');
    expect(c.refus, isNull);
    expect(som(c.ecritures, '521100', 'debit'), 8000);
    expect(avec('cheque').refusCode, codeVersementReferenceExigee);
    expect(avec('virement').refusCode, codeVersementTypeInconnu);
    // Validées par la Direction le 01/12/2026 : plus rien n'est « à confirmer ».
    expect(typesVersementEnService(const []).every((t) => !t.aConfirmer), isTrue);
    expect(modalitesVersementEnService(const [], type: 'mobile_money').map((m) => m.libelle), ['MTN', 'Moov', 'Celtiis']);
  });

  test('compatibilité : une facture ANCIENNE sans versements se lit comme un versement implicite de son mode unique (rien n\'est réécrit)', () {
    final ancienne = {...facture(), 'id': 'F0', 'montantPaye': 8000, 'reliquat': 0, 'statutPaiement': 'soldee', 'modePaiement': 'mtn', 'dernierReglement': {'date': '2026-09-01T09:00:00', 'montant': 8000}};
    final l = versementsDeFacture(ancienne, const []);
    expect(l.length, 1);
    expect(l.first.implicite, isTrue);
    expect(l.first.type, 'mtn');
    expect(l.first.montant, 8000);
    expect(l.first.date, '2026-09-01');
    expect(versementsDeFacture(facture(), const []), isEmpty, reason: 'rien réglé, aucun versement implicite');
    // Les états par type : 5 000 Mobile Money + 3 000 espèces ; l'ancienne facture compte pour son mode.
    final r = regler(facture(), [momo, cash], lignes: ['L1', 'L2']);
    final vers = [for (final (i, v) in r.versements.indexed) {...v, 'id': 'V$i', 'factureId': 'F1'}];
    final par = repartitionParType([r.encaissement!.facture, ancienne], vers);
    expect(par['mobile_money'], 5000);
    expect(par['especes'], 3000);
    expect(par['mtn'], 8000);
    expect(par.values.fold<num>(0, (a, b) => a + b), 16000);
  });

  group('contre-passation', () {
    final r = regler(facture(), [momo, cash], lignes: ['L1', 'L2']);
    final vers = [for (final (i, v) in r.versements.indexed) {...v, 'id': 'V$i'}];
    final f = r.encaissement!.facture;
    test('annuler un règlement : une contre-passation PAR versement, écriture inverse équilibrée, prestations redevenues dues', () {
      final c = contrepasserReglement(f, 'V0', vers, motif: 'Erreur de saisie du montant', aujourdhui: auj, maintenant: maint, utilisateur: 'comptable1', ecritures: r.ecritures);
      expect(c.refus, isNull);
      expect(c.contrepassations.length, 2);
      expect(c.contrepassations.every((x) => x['sens'] == sensContrepassation && x['motif'] == 'Erreur de saisie du montant'), isTrue);
      expect(c.contrepassations.map((x) => x['annule']), ['V0', 'V1']);
      expect(c.facture['montantPaye'], 0);
      expect(c.facture['reliquat'], 8000);
      expect(c.facture['statutPaiement'], 'impayee');
      expect(c.lignesRouvertes, ['L1', 'L2']);
      expect(som(c.ecritures, '552100', 'credit'), 5000, reason: 'la contre-passation reprend le compte du versement');
      expect(som(c.ecritures, compteCaisse, 'credit'), 3000);
      expect(som(c.ecritures, comptePrestations, 'debit'), 8000);
      // Après contre-passation, la facture se lit sans versement en vigueur (la contre-passation compte, jamais une suppression).
      final apres = [...vers, for (final (i, x) in c.contrepassations.indexed) {...x, 'id': 'C$i'}];
      expect(versementsDeFacture({...f, ...c.facture}, apres), isEmpty);
    });
    test('refus nommés : sans motif, déjà annulé, introuvable, facture normalisée', () {
      expect(contrepasserReglement(f, 'V0', vers, motif: ' ', aujourdhui: auj, maintenant: maint).refusCode, codeVersementMotifObligatoire);
      expect(contrepasserReglement(f, 'V9', vers, motif: 'x', aujourdhui: auj, maintenant: maint).refusCode, codeVersementIntrouvable);
      final annule = [...vers, {'id': 'C0', 'factureId': 'F1', 'sens': sensContrepassation, 'annule': 'V0', 'montant': 5000, 'statut': 'actif'}];
      expect(contrepasserReglement(f, 'V0', annule, motif: 'x', aujourdhui: auj, maintenant: maint).refusCode, codeVersementDejaAnnule);
      expect(contrepasserReglement({...f, 'statutMecef': 'valide', 'numeroMecef': 'M1'}, 'V0', vers, motif: 'x', aujourdhui: auj, maintenant: maint).refusCode, codeVersementFactureNormalisee);
    });
  });

  test('règlement saisi à l\'émission : UN versement du type choisi, écriture sur le compte de CE type ; rien réglé ou type inconnu : null (ancienne voie)', () {
    final f = {...facture(), 'montantPaye': 3000, 'reliquat': 5000};
    final v = versementALEmission(f, type: 'tpe', aujourdhui: auj, maintenant: maint, utilisateur: 'caissier1')!;
    expect(v.versement['montant'], 3000);
    expect(v.versement['compteTresorerie'], '515000', reason: 'TPE : cartes de crédit à encaisser (référentiel SYSCOHADA, à valider par le comptable)');
    expect(som(v.ecritures, '515000', 'debit'), 3000);
    expect(som(v.ecritures, comptePrestations, 'credit'), 3000);
    expect(versementALEmission(facture(), type: 'tpe', aujourdhui: auj, maintenant: maint), isNull, reason: 'rien réglé');
    expect(versementALEmission(f, type: 'cheque_maison', aujourdhui: auj, maintenant: maint), isNull, reason: 'type inconnu : ancienne voie');
  });

  group('confirmation des valeurs d\'attente (Direction, 21/11/2026)', () {
    final plan = [
      {'num': '521000', 'libelle': 'Banque', 'classe': '5'},
      {'num': '521100', 'libelle': 'Banque principale', 'classe': '5'},
      {'num': '571000', 'libelle': 'Caisse', 'classe': '5'},
      {'num': '521', 'libelle': 'Banques (compte de regroupement)', 'classe': '5'},
      {'num': '706000', 'libelle': 'Prestations', 'classe': '7'},
      {'num': '521900', 'libelle': 'Compte archivé', 'classe': '5', 'statut': 'archive'},
    ];
    // Une fiche d'un poste installé AVANT la validation du 01/12/2026 (encore « à confirmer ») : le mécanisme de confirmation reste valable pour elle.
    final tpe = {...typesVersementSemence().firstWhere((t) => t['code'] == 'tpe'), 'aConfirmer': true};
    final maintenant = DateTime(2026, 11, 21, 9, 30);
    ResultatConfirmationVersement confirmer(Map<String, Object?>? fiche,
            {bool type = true, String motif = 'Relevé de la banque du 20/11/2026', String? compte = '521100', String role = 'admin'}) =>
        confirmerParametreVersement(
            fiche: fiche, estType: type, motif: motif, compteTresorerie: compte, comptes: plan, gestes: gestesOrigine(), role: role, auteur: 'Admin Baguidi', maintenant: maintenant);

    test('la liste de sélection ne propose que les comptes de trésorerie de détail du plan (classe 5, non archivés)', () {
      expect(comptesTresorerieDuPlan(plan).map((c) => c.num), ['521000', '521100', '571000']);
    });

    test('la confirmation lève « à confirmer », trace auteur, rôle, date et motif, retient le compte choisi et garde le compte d\'avant dans l\'historique', () {
      expect(tpe['aConfirmer'], true);
      final r = confirmer(tpe);
      expect(r.ok, isTrue);
      final p = r.patch!;
      expect(p['aConfirmer'], false);
      expect(p['confirmePar'], 'Admin Baguidi');
      expect(p['confirmeRole'], 'admin');
      expect(p['confirmeMotif'], 'Relevé de la banque du 20/11/2026');
      expect(p['confirmeLe'], '2026-11-21T09:30:00.000');
      expect(p['compteTresorerie'], '521100');
      final h = (p['confirmations'] as List).single as Map;
      expect(h['compteAvant'], '515000');
      expect(h['compteApres'], '521100');
      // La fiche confirmée se lit « Confirmé », et ses lectures par le domaine ne la disent plus à confirmer.
      final apres = {...tpe, ...p};
      expect(libelleStatutConfirmation(tpe), 'À confirmer');
      expect(libelleStatutConfirmation(apres), 'Confirmé');
      expect(typeVersementDe([apres], 'tpe')!.aConfirmer, isFalse);
      expect(typeVersementDe([apres], 'tpe')!.compte, '521100');
      // Une confirmation ne se rejoue pas.
      expect(confirmer(apres).refus!.code, codeConfirmationDeja);
    });

    test('une modalité (opérateur) se confirme sans compte de trésorerie', () {
      final mtn = {...modalitesVersementSemence().first, 'aConfirmer': true};
      final r = confirmer(mtn, type: false, compte: null);
      expect(r.ok, isTrue);
      expect(r.patch!['aConfirmer'], false);
      expect(r.patch!.containsKey('compteTresorerie'), isFalse);
    });

    test('refus nommés : geste non détenu, fiche introuvable ou archivée, motif absent, compte hors plan de trésorerie — avec le geste qui permet de s\'en sortir', () {
      final sansGeste = confirmer(tpe, role: 'caissier');
      expect(sansGeste.refus!.code, codeConfirmationGesteReserve);
      expect(sansGeste.refus!.geste, gesteVersementRegler);
      expect(sansGeste.patch, isNull);
      expect(confirmer(null).refus!.code, codeConfirmationIntrouvable);
      expect(confirmer({...tpe, 'statut': 'archive'}).refus!.code, codeConfirmationArchivee);
      expect(confirmer(tpe, motif: '   ').refus!.code, codeConfirmationMotif);
      expect(confirmer(tpe, compte: '706000').refus!.code, codeConfirmationCompte, reason: 'un compte de produits n\'est pas un compte de trésorerie');
      expect(confirmer(tpe, compte: '521').refus!.code, codeConfirmationCompte, reason: 'un compte de regroupement n\'est pas un compte de détail');
      expect(confirmer(tpe, compte: '521900').refus!.code, codeConfirmationCompte, reason: 'un compte archivé du plan n\'est pas proposé');
      expect(confirmer(tpe, compte: null).refus!.code, codeConfirmationCompte);
      expect(confirmer(tpe, compte: 'saisie libre').refus!.code, codeConfirmationCompte);
    });

    test('l\'avertissement dit ce qui reste à confirmer, et se tait quand tout est confirmé', () {
      final types = [for (final t in typesVersementSemence()) {...t, 'aConfirmer': true}];
      final mods = [for (final m in modalitesVersementSemence()) {...m, 'aConfirmer': true}];
      final a = avertissementAConfirmer(types, mods)!;
      expect(a, contains('TPE (carte bancaire)'));
      expect(a, contains('Celtiis'));
      expect(avertissementAConfirmer(types, mods, codes: {'especes'}), contains('Espèces'));
      final tout = [for (final t in types) {...t, 'aConfirmer': false}];
      final toutM = [for (final m in mods) {...m, 'aConfirmer': false}];
      expect(avertissementAConfirmer(tout, toutM), isNull);
      expect(libelleTypeAvecStatut(typesVersementEnService(types).first), endsWith('(à confirmer)'));
    });
  });

  group('un seul type Mobile Money : MTN, Moov et Celtiis sont des opérateurs (Direction, 21/11/2026)', () {
    test('la semence n\'a plus de type « mtn » ni « moov » : trois types, les opérateurs sont les modalités du type Mobile Money', () {
      expect(typesVersementSemence().map((t) => t['code']), ['especes', 'tpe', codeTypeMobileMoney]);
      expect(modalitesVersementSemence().map((m) => m['libelle']), ['MTN', 'Moov', 'Celtiis']);
      expect(modalitesVersementSemence().every((m) => m['type'] == codeTypeMobileMoney), isTrue);
      expect(typesVersementEnService(const []).map((t) => t.code), isNot(anyOf(contains('mtn'), contains('moov'))));
    });

    final anciens = [
      {'id': 'TV01', 'code': 'especes', 'libelle': 'Espèces', 'actif': true},
      {'id': 'TV03', 'code': 'mtn', 'libelle': 'MTN Mobile Money', 'actif': true},
      {'id': 'TV04', 'code': 'moov', 'libelle': 'Moov Money', 'actif': true},
      {'id': 'TV05', 'code': 'mobile_money', 'libelle': 'Mobile Money', 'actif': true},
    ];

    test('la migration d\'un poste ancien archive « mtn » et « moov » (jamais de suppression) et garde leurs opérateurs offerts', () {
      final m = migrerTypesOperateurs(anciens, const []);
      expect(m.aArchiver, ['TV03', 'TV04']);
      expect(m.modalitesACreer.map((x) => x['libelle']), ['MTN', 'Moov'], reason: 'l\'opérateur de l\'ancien type reste choisissable');
      expect(m.modalitesACreer.every((x) => x['type'] == codeTypeMobileMoney && x['aConfirmer'] == true), isTrue);
      expect(motifArchivageTypeOperateur, contains('Mobile Money'));
      // Les opérateurs déjà présents ne sont pas doublés.
      expect(migrerTypesOperateurs(anciens, modalitesVersementSemence()).modalitesACreer, isEmpty);
      expect(migrerTypesOperateurs(anciens, modalitesVersementSemence()).aArchiver, ['TV03', 'TV04']);
    });

    test('idempotente, et sans type Mobile Money en service on ne retire pas un choix sans lui en laisser un', () {
      final deja = [for (final t in anciens) if (t['code'] == 'mtn' || t['code'] == 'moov') {...t, 'statut': 'archive'} else t];
      expect(migrerTypesOperateurs(deja, modalitesVersementSemence()).aFait, isFalse);
      final sansMm = [for (final t in anciens) if (t['code'] != 'mobile_money') t];
      expect(migrerTypesOperateurs(sansMm, const []).aFait, isFalse);
      final mmArchive = [for (final t in anciens) if (t['code'] == 'mobile_money') {...t, 'statut': 'archive'} else t];
      expect(migrerTypesOperateurs(mmArchive, const []).aFait, isFalse);
    });

    test('un ancien versement garde son type d\'origine lisible, même archivé ou disparu des types', () {
      final archives = [for (final t in anciens) if (t['code'] == 'mtn') {...t, 'statut': 'archive'} else t];
      expect(libelleDeType(archives, 'mtn'), 'MTN Mobile Money');
      expect(libelleDeType(const [], 'mtn'), 'MTN Mobile Money', reason: 'repli sur le libellé du mode du réglage');
      expect(typesVersementEnService(archives).map((t) => t.code), isNot(contains('mtn')));
    });
  });
}
