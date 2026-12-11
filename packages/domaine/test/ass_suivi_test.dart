// Le suivi des assurances (Direction, 06/12/2026) : reste dû réel, lignes ouvertes et balance âgée (tranche « non échu »), règlement global réparti sur plusieurs relevés, extrait de compte
// (grand livre), bon de prise en charge, plafond par séjour, suspension d'une couverture, file et journal des relances, réglages du recouvrement. Vecteurs : test/vecteurs/ass_suivi.json.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

typedef M = Map<String, Object?>;

M m(Object? x) => (x as Map).cast<String, Object?>();
List<M> lm(Object? x) => [for (final y in (x as List? ?? const [])) m(y)];

void main() {
  sousLeSigleDeLaMaquette();
  final v = lireVecteurs('ass_suivi');
  final auj = DateTime.parse('${v['auj']}T00:00:00Z');
  final bornes = (borne1: (m(v['bornes'])['borne1'] as num).toInt(), borne2: (m(v['bornes'])['borne2'] as num).toInt());
  final assureurs = lm(v['assureurs']), factures = lm(v['factures']), meres = lm(v['meres']);
  List<M> lignes([List<M>? ms]) => assLignesOuvertes(factures: factures, meres: ms ?? meres, assureurs: assureurs, auj: auj, bornes: bornes);

  test('reste dû réel : réclamé − encaissé − rejets clôturés ; le recours reste dans l’encours', () {
    final attendu = m(v['resteDu']);
    for (final mere in meres) {
      if (attendu.containsKey(mere['id'])) expect(assResteDuMere(mere), attendu[mere['id']], reason: '${mere['id']}');
    }
    final fm1 = meres.firstWhere((x) => x['id'] == 'FM1');
    expect(assRejetsCloturesMere(fm1), 15000);
    // Le même rejet passé en perte est clôturé lui aussi ; sans issue, il reste dû.
    M avecIssue(String issue) => {...fm1, 'lettrage': {...m(fm1['lettrage']), 'lignes': [for (final l in lm(m(fm1['lettrage'])['lignes'])) l['cle'] == 'FN-2' ? {...l, 'issue': issue} : l]}};
    expect(assResteDuMere(avecIssue('perte')), 0);
    expect(assResteDuMere(avecIssue('')), 12000);
    expect(assResteDuMere({'montantReclame': 500, 'montantRegle': 200, 'dateReglement': '2026-01-01'}), 300, reason: 'sans lettrage : comme avant');
  });

  test('balance âgée sur les lignes ouvertes : non échu, tranches, hors pertes et reports patient', () {
    final b = assBalanceAgeeOuverte(lignes: lignes());
    final attendu = lm(v['balance']);
    expect([for (final r in b) r.code]..sort(), [for (final a in attendu) a['code']]..sort());
    for (final a in attendu) {
      final r = b.firstWhere((x) => x.code == a['code']);
      expect([r.nbLignes, r.nonEchu, r.tranche1, r.tranche2, r.tranche3, r.total], [a['nb'], a['nonEchu'], a['tranche1'], a['tranche2'], a['tranche3'], a['total']], reason: '${a['code']}');
    }
    expect(assBalanceAgeeOuverte(lignes: lignes(), anciennete: assTrancheNonEchu).map((r) => r.code), ['ALPHA']);
    expect(assBalanceAgeeOuverte(lignes: lignes(), seuil: 20000).map((r) => r.code), ['BETA']);
    expect(assBalanceAgeeOuverte(lignes: lignes(), compagnie: 'BETA', du: '2026-08-01').single.total, 6000);
    final e = assEncoursCompagnie(assureurs.first, lignes()), ae = m(v['encoursAlpha']);
    expect([e.encours, e.plafond, e.depasse], [ae['encours'], ae['plafond'], ae['depasse']]);
    expect(assEncoursCompagnie(assureurs.last, lignes()).plafond, isNull, reason: 'plafond non réglé : rien n’est supposé');
    expect([for (final r in assRelevesAGenerer(lignes(), meres)) {'code': r.code, 'nb': r.nb, 'montant': r.montant}], v['relevesAGenerer']);
    expect([for (final r in assCreancesAuDela(lignes(), bornes: bornes)) {'jours': r.jours, 'montant': r.montant}], v['auDela']);
  });

  test('un recours repris par un relevé validé se compte une seule fois, sur la ligne re-soumise', () {
    final rep = m(v['reprise']);
    final b = assBalanceAgeeOuverte(lignes: lignes([...meres, m(rep['mere'])]), compagnie: 'ALPHA').single, a = m(rep['balanceAlpha']);
    expect([b.nbLignes, b.nonEchu, b.tranche1, b.tranche2, b.tranche3, b.total], [a['nb'], a['nonEchu'], a['tranche1'], a['tranche2'], a['tranche3'], a['total']]);
  });

  test('extrait de compte : débit, crédit, solde progressif ; son solde final est la somme des lignes ouvertes', () {
    for (final cas in lm(v['extraits'])) {
      final code = '${cas['code']}';
      final x = assExtraitCompte(code: code, meres: meres, factures: factures, du: '${cas['du']}');
      expect([x.soldeInitial, x.totalDebit, x.totalCredit, x.soldeFinal], [cas['soldeInitial'], cas['totalDebit'], cas['totalCredit'], cas['soldeFinal']], reason: '$code ${cas['du']}');
      expect([for (final l in x.lignes) {for (final k in const ['date', 'type', 'reference', 'debit', 'credit', 'solde']) k: l[k]}], cas['lignes'], reason: '$code ${cas['du']}');
      expect(x.soldeFinal, lignes().where((l) => l['compagnieCode'] == code).fold<double>(0, (n, l) => n + (l['montant'] as double)));
    }
  });

  test('règlement global : répartition du plus ancien au plus récent, refus nommés', () {
    final g = m(v['reglementGlobal']);
    final ms = lm(g['meres']);
    for (final cas in lm(g['repartitions'])) {
      final r = assRepartirVirement(ms, 'ALPHA', cas['montant'] as num);
      expect({for (final p in r.parts) '${p.mere['id']}': p.part}, cas['parts']);
      expect(r.nonImpute, cas['nonImpute']);
    }
    for (final cas in lm(g['controles'])) {
      final r = assRefusReglementGlobal(compagnieCode: 'ALPHA', montant: cas['montant'] as num, parts: m(cas['parts']).cast<String, num>(), meres: ms);
      expect(r?.code, cas['code'], reason: '${cas['parts']}');
      if (r != null) expect([r.motif, r.geste], everyElement(isNotEmpty));
    }
  });

  test('réglages du recouvrement : dépôt obligatoire, comptes de trésorerie par mode, plafond de perte, étiquette de la régularisation', () {
    const modes = [EntreeReference('virement', 'Virement', ''), EntreeReference('especes', 'Espèces', '')];
    final mere = <String, Object?>{'id': 'X1', 'numero': 'FM-X', 'compagnieCode': 'ALPHA', 'compagnie': 'Assurance Alpha', 'etat': 'transmise', 'dateEmission': '2026-08-01', 'montantReclame': 10000};
    ResultatReglementBordereau regler(M x, {bool depot = false, String mode = 'virement', Map<String, String> comptes = const {}}) =>
        assReglerBordereau(x, date: '2026-08-10', montant: 4000, mode: mode, reference: 'V1', modes: modes, depotObligatoire: depot, comptesTresorerie: comptes);
    expect(regler(mere).ok, isTrue, reason: 'non bloquant par défaut');
    expect(regler(mere, depot: true).refus!.code, 'REGLEMENT_AVANT_DEPOT');
    expect(regler({...mere, 'deposeeLe': '2026-08-02'}, depot: true).refus!.code, 'REGLEMENT_AVANT_DEPOT', reason: 'date sans accusé');
    expect(regler({...mere, 'deposeeLe': '2026-08-02', 'depotReference': 'AR-1'}, depot: true).ok, isTrue);
    expect(assDeposerBordereau({...mere, 'deposeeLe': '2026-08-02'}, date: '2026-08-03', auteur: 'x', reference: 'AR-1').donnees, {'depotReference': 'AR-1'});
    expect(regler(mere).reglement!.ecritures.first['compte'], '521100');
    final esp = regler(mere, mode: 'especes', comptes: {'especes': '571100'}).reglement!.ecritures;
    expect(esp.first['compte'], '571100');
    expect(esp.fold<double>(0, (n, e) => n + (e['debit'] as num) - (e['credit'] as num)), 0, reason: 'RG-10');

    final rejetee = <String, Object?>{
      ...mere,
      'lettrage': {
        'lignes': [
          {'cle': 'FN-1', 'factureNumero': 'FN-1', 'patientId': 'P1', 'patientNom': 'Patient Un', 'net': 10000, 'accorde': 4000, 'rejete': 6000, 'motifCode': 'm', 'motifLibelle': 'Motif'}
        ]
      }
    };
    ResultatIssue perte({num? plafond, bool auDela = false}) =>
        assIssuePasserEnPerte(rejetee, 'FN-1', role: 'comptable', date: '2026-08-12', auteur: 'x', ecritures: const [], plafondPerte: plafond, autoriseAuDela: auDela);
    // Décision de la Direction du 07/12/2026 : sans seuil réglé, TOUTE perte passe par la Direction (refus nommé) ; avec la validation de la Direction, elle passe.
    expect(perte().refus!.code, 'PERTE_SEUIL_NON_REGLE', reason: 'sans seuil réglé : la Direction décide');
    expect(perte(auDela: true).ok, isTrue);
    expect(perte(plafond: 6000).ok, isTrue);
    expect(perte(plafond: 5000).refus!.code, 'PERTE_AU_DELA_DU_PLAFOND');
    expect(perte(plafond: 5000, auDela: true).ok, isTrue);
    ResultatIssue report(bool normaliser) =>
        assIssueReporterSurPatient(rejetee, 'FN-1', role: 'comptable', date: '2026-08-12', auteur: 'x', factures: const [], ecritures: const [], normaliser: normaliser);
    expect([report(true).facture!['libellePiece'], report(true).facture!['statutMecef']], ['Facture de régularisation', 'en_attente']);
    expect([report(false).facture!['libellePiece'], report(false).facture!.containsKey('statutMecef'), report(false).facture!['avisRegularisation']], ['Avis de régularisation', false, true]);
    for (final cle in const ['recouvrement.depotObligatoireAvantReglement', 'recouvrement.normaliserFactureRegularisation']) {
      expect(definitionDeParametre(cle)!.source, contains('À valider'), reason: cle);
    }
    // VD-10 (Direction, nuit du 08 au 09/12/2026) : le seuil de perte sur créance est DÉCIDÉ, 50 000 FCFA.
    expect(definitionDeParametre('recouvrement.seuilAutorisationPerte')!.source, contains('50 000 FCFA'));
    expect([definitionDeParametre('recouvrement.seuilAutorisationPerte')!.defaut, definitionDeParametre('recouvrement.depotObligatoireAvantReglement')!.defaut], ['50000', false]);

    ResultatIssue recours({String piece = 'Bon retrouvé', bool? numerisee}) =>
        assIssuePrendreRecours(rejetee, 'FN-1', role: 'comptable', date: '2026-08-12', auteur: 'x', pieceJointe: piece, pieceJointeId: 'DCN1', pieceNumerisee: numerisee);
    expect(recours(piece: '').refus!.code, 'RECOURS_SANS_PIECE');
    expect(recours(numerisee: false).refus!.code, 'RECOURS_PIECE_NON_NUMERISEE');
    expect(assRejetDe({...rejetee, ...recours(numerisee: true).patch!}, 'FN-1')!['pieceJointeId'], 'DCN1');
  });

  test('bon de prise en charge : enregistrement, décision, statut « facturée » dérivé, contrôle à la facturation', () {
    final saisie = <String, Object?>{'numeroBon': 'B-100', 'assureur': 'ALPHA', 'patientId': 'P1', 'patient': 'Patient Un', 'validiteDu': '2026-09-01', 'validiteAu': '2026-09-30', 'montantEstime': '45000', 'tauxValide': ''};
    VerdictFactureCompagnie enr(M s, {List<M> existants = const [], M? avant}) => assBonEnregistrer(s, existants: existants, avant: avant, auteur: 'Agent', date: '2026-09-02');
    final ok = enr(saisie);
    expect([ok.donnees!['statutBon'], ok.donnees!['montantEstime'], ok.donnees!['tauxValide'], ok.donnees!['creePar']], ['en_attente', 45000, null, 'Agent']);
    final bon = <String, Object?>{'id': 'BON1', ...ok.donnees!};
    expect(enr({...saisie, 'numeroBon': ' '}).refus!.code, 'BON_SANS_NUMERO');
    expect(enr({...saisie, 'assureur': ''}).refus!.code, 'BON_SANS_COMPAGNIE');
    expect(enr({...saisie, 'patientId': null}).refus!.code, 'BON_SANS_PATIENT');
    expect(enr(saisie, existants: [bon]).refus!.code, 'BON_EN_DOUBLE');
    expect(enr(saisie, existants: [bon], avant: bon).ok, isTrue, reason: 'la correction du même bon n’est pas un doublon');
    expect(enr({...saisie, 'validiteAu': '2026-08-01'}).refus!.code, 'BON_VALIDITE_INVALIDE');
    expect(enr({...saisie, 'montantEstime': -1}).refus!.code, 'BON_MONTANT_INVALIDE');
    expect(enr({...saisie, 'tauxValide': 120}).refus!.code, 'BON_TAUX_INVALIDE');

    VerdictFactureCompagnie decider(M? b, String d, {String motif = '', Object? taux}) => assBonDecider(b, d, auteur: 'Agent', date: '2026-09-03', motif: motif, tauxValide: taux);
    expect(decider(null, 'validee').refus!.code, 'BON_INTROUVABLE');
    expect(decider(bon, 'autre').refus!.code, 'BON_DECISION_INCONNUE');
    expect(decider(bon, 'refusee').refus!.code, 'BON_REFUS_SANS_MOTIF');
    final valide = {...bon, ...decider(bon, 'validee', taux: 80).donnees!};
    expect([valide['statutBon'], valide['tauxValide'], valide['decidePar']], ['validee', 80, 'Agent']);
    expect(decider(valide, 'refusee', motif: 'x').refus!.code, 'BON_DEJA_DECIDE');
    expect(enr(saisie, avant: valide).refus!.code, 'BON_DEJA_DECIDE');
    final refuse = {...bon, ...decider(bon, 'refusee', motif: 'Acte exclu').donnees!};

    final facture = <String, Object?>{'id': 'F', 'numero': 'FN-10', 'assureur': 'ALPHA', 'lignes': [{'bonPriseEnCharge': 'B-100'}]};
    expect(assStatutBon(bon, [facture]), 'en_attente', reason: 'un bon en attente ne devient pas « facturé »');
    expect(assStatutBon(valide, const []), 'validee');
    expect(assStatutBon(valide, [facture]), 'facturee');
    expect(assFacturesDuBon(valide, [{...facture, 'assureur': 'BETA'}, {...facture, 'statut': 'archive'}]), isEmpty);
    expect(assLibelleStatutBon('facturee'), 'Facturée');

    String? code(M b, String date) => assRefusBonALaFacturation('B-100', 'ALPHA', date, [b])?.code;
    expect(code(bon, '2026-09-10'), 'BON_EN_ATTENTE');
    expect(code(refuse, '2026-09-10'), 'BON_REFUSE');
    expect(code(valide, '2026-10-02'), 'BON_HORS_VALIDITE');
    expect(code(valide, '2026-09-10'), isNull);
    expect(assRefusBonALaFacturation('INCONNU', 'ALPHA', '2026-09-10', [valide]), isNull, reason: 'la fiche du bon n’est pas obligatoire');
  });

  test('plafond par séjour : cumulé sur les pièces du séjour, l’excédent bascule en part patient', () {
    final p = m(v['plafondSejour']);
    expect(assUnitesPlafond[assUniteSejour], 'par séjour');
    final r = assPlafonnerParSejour(lm(p['lignes']), dejaConsomme: m(p['deja']).map((k, x) => MapEntry(k, (x as num).toDouble())));
    expect([for (final l in r) {'partAssureur': l['partAssureur'], 'partPatient': l['partPatient']}], p['attendu']);
    expect('${r[1]['motifCouverture']}', contains('plafond par séjour'));
    expect(identical(r[2], lm(p['lignes'])[2]) || r[2]['motifCouverture'] == null, isTrue, reason: 'une ligne sans plafond par séjour ressort inchangée');
    final deja = assConsommeParSejour('ADM1', [
      {'id': 'A', 'admissionId': 'ADM1', 'lignes': [{'garantieId': 'G1', 'unitePlafond': 'sejour', 'partAssureur': 4000}, {'garantieId': 'G2', 'unitePlafond': 'jour', 'partAssureur': 900}]},
      {'id': 'B', 'admissionId': 'ADM2', 'lignes': [{'garantieId': 'G1', 'unitePlafond': 'sejour', 'partAssureur': 7000}]},
      {'id': 'C', 'admissionId': 'ADM1', 'statut': 'archive', 'lignes': [{'garantieId': 'G1', 'unitePlafond': 'sejour', 'partAssureur': 1}]},
      {'id': 'D', 'lignes': [{'admissionId': 'ADM1', 'garantieId': 'G1', 'unitePlafond': 'sejour', 'partAssureur': 6000}]},
    ]);
    expect(deja, {'G1': 10000});
  });

  test('consommation annuelle d’un assuré : par garantie plafonnée par an', () {
    final c = assConsommationAnnuelle('P1', [
      {'patientId': 'P1', 'date': '2026-02-01', 'partAssurance': 30000, 'lignes': [{'garantieId': 'G9', 'regleLibelle': 'Optique', 'unitePlafond': 'an', 'plafond': 50000, 'partAssureur': 30000}]},
      {'patientId': 'P1', 'date': '2026-05-01', 'partAssurance': 25000, 'lignes': [{'garantieId': 'G9', 'regleLibelle': 'Optique', 'unitePlafond': 'an', 'plafond': 50000, 'partAssureur': 20000}, {'garantieId': 'G1', 'unitePlafond': 'acte', 'plafond': 5000, 'partAssureur': 5000}]},
      {'patientId': 'P1', 'date': '2025-05-01', 'partAssurance': 9000, 'lignes': [{'garantieId': 'G9', 'unitePlafond': 'an', 'plafond': 50000, 'partAssureur': 9000}]},
      {'patientId': 'P2', 'date': '2026-05-01', 'partAssurance': 1000},
    ], 2026);
    expect(c.totalPartAssurance, 55000);
    expect([c.garanties.single['libelle'], c.garanties.single['consomme'], c.garanties.single['plafond'], c.garanties.single['reste'], c.garanties.single['atteint']], ['Optique', 50000, 50000, 0, true]);
  });

  test('suspension d’une couverture : rien n’est clos, la trace reste', () {
    final c = <String, Object?>{'id': 'COU1', 'patientId': 'P1', 'assureur': 'ALPHA', 'debut': '2026-01-01', 'fin': null};
    VerdictFactureCompagnie susp(M? x, [String motif = 'Prime impayée']) => assSuspendreCouverture(x, motif: motif, date: '2026-09-01', auteur: 'Agent');
    expect(susp(null).refus!.code, 'COUVERTURE_INTROUVABLE');
    expect(susp({...c, 'fin': '2026-06-30'}).refus!.code, 'COUVERTURE_CLOSE');
    expect(susp(c, ' ').refus!.code, 'SUSPENSION_SANS_MOTIF');
    final s = {...c, ...susp(c).donnees!};
    expect([assEtatCouverture(c), assEtatCouverture(s), assCouvertureSuspendue(s)], ['En cours', 'Suspendue', true]);
    expect(susp(s).refus!.code, 'COUVERTURE_DEJA_SUSPENDUE');
    expect(assLeverSuspension(c, date: '2026-09-05', auteur: 'Agent').refus!.code, 'COUVERTURE_NON_SUSPENDUE');
    final l = {...s, ...assLeverSuspension(s, date: '2026-09-05', auteur: 'Agent').donnees!};
    expect([assEtatCouverture(l), l['suspendueMotif'], l['suspensionLeveeLe']], ['En cours', 'Prime impayée', '2026-09-05']);
    expect(assCouvertureEnCours('P1', [c, {...c, 'id': 'COU0', 'debut': '2025-01-01', 'fin': '2025-12-31'}, {...c, 'id': 'COU2', 'rang': 2}])!['id'], 'COU1');
  });

  test('relances : file des relevés échus non soldés, niveau du prochain courrier, journal, suivis', () {
    final r = m(v['relances']);
    final registre = lm(r['registre']);
    final file = assFileRelances(meres: meres, assureurs: assureurs, relances: registre, auj: auj, niveaux: [for (final x in r['niveaux'] as List) '$x']);
    expect([for (final e in file) {for (final k in const ['numero', 'retard', 'reste', 'nbCourriers', 'rangProchain', 'niveauProchain']) k: e[k]}], r['file']);
    expect('${file.first['promesse']}', contains('30/09/2026'));
    expect(assFileRelances(meres: meres, assureurs: assureurs, relances: registre, auj: auj, niveaux: const ['N'], compagnie: 'ALPHA').single['rangProchain'], 1);
    expect([for (final s in assSuivisRelance(registre, auj)) s['id']], r['suivis']);
    expect([for (final s in assSuivisRelance(registre, auj, soldes: {'FM1'})) s['id']], ['REL3']);

    VerdictFactureCompagnie action(M s) => assActionRelance({'assureur': 'BETA', 'date': '2026-09-20', ...s}, auteur: 'Agent');
    expect(action({'genre': 'courrier'}).refus!.code, 'RELANCE_GENRE_INCONNU');
    expect(action({'genre': 'appel', 'assureur': ''}).refus!.code, 'RELANCE_SANS_COMPAGNIE');
    expect(action({'genre': 'appel', 'date': ''}).refus!.code, 'RELANCE_SANS_DATE');
    expect(action({'genre': 'appel'}).refus!.code, 'APPEL_SANS_COMPTE_RENDU');
    expect(action({'genre': 'appel', 'observations': 'x', 'dateSuivi': '2026-09-01'}).refus!.code, 'RELANCE_SUIVI_ANTERIEUR');
    expect(action({'genre': 'promesse'}).refus!.code, 'PROMESSE_SANS_DATE');
    expect(action({'genre': 'promesse', 'datePromesse': '2026-09-01', 'montantPromis': 1}).refus!.code, 'PROMESSE_DATE_PASSEE');
    expect(action({'genre': 'promesse', 'datePromesse': '2026-09-30'}).refus!.code, 'PROMESSE_SANS_MONTANT');
    final p = action({'genre': 'promesse', 'datePromesse': '2026-09-30', 'montantPromis': '30000', 'dateSuivi': '2026-10-01', 'mereId': 'FM4'}).donnees!;
    expect([p['genre'], p['montantPromis'], p['charge'], p['dateSuivi'], p['mereId'], assGenreRelance(p)], ['promesse', 30000, 'Agent', '2026-10-01', 'FM4', 'promesse']);
    expect(assGenreRelance({'niveau': '1re relance'}), 'courrier', reason: 'une relance d’avant le journal est un courrier');

    // Le courrier : la lettre d'avant est inchangée ; avec un relevé joint ou au niveau 2, elle le dit.
    final base = <String, Object?>{'niveau': '1re relance', 'montant': 1, 'periode': 'x', 'observations': ''};
    expect(assLettreRelance(base).length, 4);
    final l2 = assLettreRelance({...base, 'mereNumero': 'FM-2026-0002', 'mereDate': '2026-04-10', 'rangRelance': 2});
    expect(l2.length, 6);
    expect(l2[1], contains('FM-2026-0002'));
  });

  test('tableau de bord : part des assurés encaissée, encaissements et rejets par mois, ventilation', () {
    expect(assPartAssureEncaissee(factures), 3000 + 1000 + 7000 + 1000 + 0 + 0 + 2000);
    final s = assEncaissementsRejetsParMois(meres, auj, nb: 6);
    expect(s.mois, ['2026-04', '2026-05', '2026-06', '2026-07', '2026-08', '2026-09']);
    expect(s.encaisse, [0, 20000, 0, 0, 29000, 0]);
    expect(s.rejete, [0, 0, 0, 0, 27000, 0]);
    final rec = assRecouvrement(meres: meres, factures: factures);
    expect(assTauxRejetGlobal(rec), closeTo(27000 / 56000 * 100, 1e-9));
    expect(assTauxRejetGlobal(assRecouvrement(meres: const [], factures: const [])), isNull, reason: 'non calculable, jamais zéro');
    final vt = assVentilationHistorique(factures.where((f) => f['assureur'] == 'ALPHA'));
    expect([for (final x in vt.parService) (x.libelle, x.nb, x.partAssurance)], [('Hospitalisation', 1, 33000.0), ('Laboratoire', 1, 16000.0), ('Consultation', 2, 11000.0)]);
    expect([for (final x in vt.parMois) (x.cle, x.montant)], [('2026-06', 10000.0), ('2026-07', 60000.0), ('2026-09', 5000.0)]);
    expect(vt.parMois.first.libelle.toLowerCase(), contains('2026'));
    expect([for (final x in assReglementsCompagnie('ALPHA', meres)) x['mereNumero']], ['FM-2026-0001']);
    expect([for (final x in assRejetsCompagnie('ALPHA', meres)) x['issueLibelle']], ['Recours — à re-soumettre', 'Reporté sur le patient']);
  });

  test('ayant droit externe : rattaché à la police du parent, basculé avec lui, nommé sur le relevé ; client libre et personnel hors assurances', () {
    final parent = <String, Object?>{'id': 'P1', 'code': 'D-1', 'nom': 'PARENT', 'prenom': 'Un', 'assureur': 'ALPHA', 'numeroPolice': 'POL-1', 'souscripteurId': 'S1'};
    final enfant = <String, Object?>{'id': 'P2', 'code': 'D-2', 'nom': 'ENFANT', 'prenom': 'Deux', 'assureur': 'ALPHA'};
    final couParent = <String, Object?>{'id': 'C1', 'patientId': 'P1', 'assureur': 'ALPHA', 'numeroPolice': 'POL-1', 'souscripteurId': 'S1', 'debut': '2026-01-01', 'fin': null};
    final couEnfant = <String, Object?>{'id': 'C2', 'patientId': 'P2', 'assureur': 'ALPHA', 'debut': '2026-02-01', 'fin': null};
    VerdictFactureCompagnie rattacher(M? c, {M? adherent, M? couAdh, String nom = '', Object? lien = 'enfant'}) =>
        assRattacherAyantDroit(c, adherent: adherent, couvertureAdherent: couAdh, adherentNom: nom, lien: lien, police: 'CARTE-9', auteur: 'Agent', date: '2026-03-01');
    expect(rattacher(null, adherent: parent).refus!.code, 'COUVERTURE_INTROUVABLE');
    expect(rattacher({...couEnfant, 'fin': '2026-02-28'}, adherent: parent).refus!.code, 'COUVERTURE_CLOSE');
    expect(rattacher(couEnfant).refus!.code, 'AYANT_DROIT_SANS_ADHERENT');
    expect(rattacher(couEnfant, adherent: parent, lien: '').refus!.code, 'AYANT_DROIT_SANS_LIEN');
    expect(rattacher(couParent, adherent: parent).refus!.code, 'AYANT_DROIT_DE_SOI_MEME');
    expect(rattacher(couEnfant, adherent: {...parent, 'assureur': null}).refus!.code, 'ADHERENT_NON_ASSURE');
    expect(rattacher(couEnfant, adherent: parent, couAdh: {...couParent, 'qualite': 'ayant_droit'}).refus!.code, 'ADHERENT_AYANT_DROIT');
    final r = rattacher(couEnfant, adherent: parent, couAdh: couParent).donnees!;
    expect([r['qualite'], r['adherentPatientId'], r['adherentNom'], r['lienParente'], r['assureur'], r['numeroPolice'], r['souscripteurId']], ['ayant_droit', 'P1', 'PARENT Un', 'enfant', 'ALPHA', 'POL-1', 'S1'],
        reason: 'la police et le souscripteur sont ceux du parent : la cascade appliquée est la sienne');
    final libre = rattacher(couEnfant, nom: 'Mme Externe', lien: 'conjoint').donnees!;
    expect([libre['adherentNom'], libre['numeroPolice'], libre.containsKey('adherentPatientId')], ['Mme Externe', 'CARTE-9', false]);

    final rattachee = {...couEnfant, ...r};
    expect(assAyantsDroitDe('P1', [couParent, rattachee]).single['id'], 'C2');
    // Le parent change de compagnie le 01/07 : la couverture de l'enfant est close la veille et rouverte le même jour, sur la nouvelle police, toujours ayant droit.
    final ch = assChangementsAyantsDroit(parent, {'dateEffet': '2026-07-01', 'motif': 'Changement d’employeur', 'assureur': 'BETA', 'numeroPolice': 'POL-2', 'souscripteurId': 'S2', 'statutCloture': 'cloturee'},
        couvertures: [couParent, rattachee], patients: [parent, enfant], maintenant: DateTime.utc(2026, 7, 1), auteur: 'Agent').single;
    expect(ch.patient['id'], 'P2');
    expect(ch.changement.ok, isTrue);
    expect([ch.changement.fermer!.id, ch.changement.fermer!.fin], ['C2', '2026-06-30']);
    final n = ch.changement.nouvelle!;
    expect([n['assureur'], n['numeroPolice'], n['souscripteurId'], n['debut'], n['qualite'], n['adherentPatientId'], n['lienParente']], ['BETA', 'POL-2', 'S2', '2026-07-01', 'ayant_droit', 'P1', 'enfant']);
    // Une date d'effet antérieure au début de sa couverture : refus nommé pour cet ayant droit, rien pour lui.
    expect(assChangementsAyantsDroit(parent, {'dateEffet': '2026-01-15', 'motif': 'x', 'assureur': 'BETA'}, couvertures: [couParent, rattachee], patients: [parent, enfant], maintenant: DateTime.utc(2026, 7, 1)).single.changement.ok, isFalse);

    // Le relevé nomme l'adhérent, la police du parent et le bénéficiaire.
    final facture = <String, Object?>{'id': 'F', 'numero': 'FN-50', 'patientId': 'P2', 'patient': 'ENFANT Deux', 'date': '2026-03-10', 'assureur': 'ALPHA', 'partAssurance': 4000, 'couvertureId': 'C2'};
    final passage = <String, Object?>{'cle': 'FN-50', 'factureNumero': 'FN-50', 'patientNom': 'ENFANT Deux', 'net': 4000};
    final l = assNommerAdherents([passage, {'cle': 'X', 'factureNumero': 'FN-AUTRE', 'net': 1}], factures: [facture], couvertures: [couParent, rattachee]);
    expect([l[0]['adherentNom'], l[0]['lienParente'], l[0]['policeAdherent'], l[0]['beneficiaire']], ['PARENT Un', 'enfant', 'POL-1', 'ENFANT Deux']);
    expect(assMentionAdherent(l[0]), 'adhérent : PARENT Un (enfant)');
    expect([l[1].containsKey('adherentNom'), assMentionAdherent(l[1])], [false, '']);
    expect(assNommerAdherents([{...facture, 'couvertureId': null}], factures: const [], couvertures: [rattachee]).single['adherentNom'], 'PARENT Un', reason: 'sans couverture figée : celle de l’ayant droit à la date de la pièce');

    // Un client libre n'apparaît jamais aux assurances ; une facture du personnel n'entre dans aucun bordereau.
    final base = <String, Object?>{'statut': 'actif', 'numero': 'FN-60', 'assureur': 'ALPHA', 'date': '2026-09-01', 'montantTTC': 1000, 'partAssurance': 800, 'partPatient': 200};
    expect(assFacturesAssurance([base, {...base, 'clientLibre': true}]).length, 1);
    expect(assFillesMere([base, {...base, 'numero': 'FN-61', 'priseEnChargePersonnel': true}, {...base, 'numero': 'FN-62', 'clientLibre': true}], 'ALPHA', 'Assurance Alpha', '2026-01-01').single.factures.single['numero'], 'FN-60');
    final ouvertes = assLignesOuvertes(factures: [base, {...base, 'numero': 'FN-61', 'priseEnChargePersonnel': true}], meres: const [], assureurs: assureurs, auj: auj, bornes: bornes);
    expect([for (final x in ouvertes) x['factureNumero']], ['FN-60']);
    expect(assExtraitCompte(code: 'ALPHA', meres: const [], factures: [base, {...base, 'numero': 'FN-61', 'priseEnChargePersonnel': true}]).totalDebit, 800);
  });
}
