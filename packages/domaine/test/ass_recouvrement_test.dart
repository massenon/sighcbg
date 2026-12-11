// Le recouvrement des créances d'assurance (Direction, 06/12/2026) : bordereau par patient et par passage, dépôt, règlement global, lettrage ligne par ligne (accordé + rejeté = bordereau),
// motif de rejet normalisé, les trois issues (recours, report sur le patient, perte sur créance), écritures équilibrées, indicateurs. Vecteurs : test/vecteurs/ass_recouvrement.json.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

typedef M = Map<String, Object?>;

M copie(M m) => {
      for (final e in m.entries)
        e.key: e.value is List ? [for (final x in e.value as List) x is Map ? copie(x.cast<String, Object?>()) : x] : (e.value is Map ? copie((e.value as Map).cast<String, Object?>()) : e.value)
    };

double debit(List<M> l) => l.fold(0.0, (n, x) => n + (x['debit'] as num));
double credit(List<M> l) => l.fold(0.0, (n, x) => n + (x['credit'] as num));

void main() {
  sousLeSigleDeLaMaquette();
  final v = lireVecteurs('ass_recouvrement');
  M bordereau() => copie((v['bordereau'] as Map).cast<String, Object?>());
  final exemple = (v['exemple'] as Map).cast<String, Object?>();
  final attendu = (exemple['attendu'] as Map).cast<String, Object?>();
  M att(String k) => (attendu[k] as Map).cast<String, Object?>();

  VerdictFactureCompagnie lettrer(M mere, List<M> contestations, {String role = 'comptable'}) =>
      assLettrerBordereau(mere, factures: const [], contestations: contestations, role: role, date: '2026-11-25', auteur: 'Le comptable');

  test('la liste normalisée des motifs de rejet : les cinq motifs cités par la Direction, plus « Absence de signature » et « Autre motif » (08/12/2026), marqués à valider', () {
    expect([for (final e in assMotifsRejet) e.code], ['plafond_annuel', 'acte_non_couvert', 'erreur_taux', 'bon_absent', 'carte_expiree', 'signature_absente', 'autre']);
    expect([for (final e in assMotifsRejet) e.libelle], [
      'Plafond annuel atteint',
      'Acte non couvert / hors nomenclature',
      'Erreur de taux appliqué par la caisse',
      'Bon de prise en charge absent ou illisible',
      'Carte expirée à la date des soins',
      'Absence de signature',
      'Autre motif (précision obligatoire)'
    ]);
    // Validations du 08/12/2026 (registre VD-16) : la liste est validée par la Direction.
    expect(definitionDeParametre(assCleMotifsRejet)!.source, contains('validée par la Direction'));
    // Décision de la Direction du 08/12/2026 : assureurs et tiers = virement, chèque, Mobile Money par opérateur (liste paramétrée par type de payeur).
    expect([for (final e in assModesReglementAssureur) e.code], ['virement', 'cheque', 'mtn', 'moov', 'celtiis']);
    // ADAPTÉ (RD-N77) : la date de la décision est une donnée de la version (`adopteLe`), lue par la mention.
    final dModes = definitionDeParametre(assCleModesReglement)!;
    // ADAPTÉ (10/12/2026) : la définition porte la MARQUE d'adoption ; la date est celle de l'installation, écrite dans la version 0 au semis (ici, une installation d'essai).
    expect(mentionAvecDateAdoption(dModes.source!, Parametres.semer(dModes, installeLe: '2026-12-08').adopteLe), contains('08/12/2026'));
    expect(modeAdmisPour(payeurTiers, 'mtn'), isTrue);
    expect(modeAdmisPour(payeurPatient, 'cheque'), isFalse);
    expect([for (final e in modesAdmisPour(payeurPatient)) e.code], ['especes', 'mobile_money', 'tpe', 'credit_patient']);
  });

  group('le bordereau par patient et par passage', () {
    M facture(String numero, String patient, String date, num ttc, num part, {String? bon, String? police}) => {
          'id': 'ID-$numero',
          'numero': numero,
          'patientId': 'P-$numero',
          'patient': patient,
          'patientCode': 'C/$numero',
          'date': date,
          'type': 'Consultation',
          'assureur': 'ASSUR',
          'souscripteur': 'Société A',
          if (police != null) 'numeroPolice': police,
          if (bon != null) 'bonPriseEnCharge': bon,
          'lignes': [
            {'id': 'L1', 'designation': 'Acte', 'montant': ttc, 'partAssureur': part, 'partPatient': ttc - part, 'taux': 80, 'payePar': 'CAISSIER A'}
          ],
          'montantTTC': ttc,
          'partAssurance': part,
          'partPatient': ttc - part,
          'statut': 'actif',
        };
    final f1 = facture('FN-2026-00001', 'ZED Awa', '2026-10-09', 10000, 8000, bon: 'BON-7', police: 'POL-9');
    final f2 = facture('FN-2026-00002', 'ALPHA Bio', '2026-10-03', 5000, 4000);
    final filles = assFillesMere([f1, f2], 'ASSUR', 'COMPAGNIE D’ESSAI', '2026-10-01');

    test('une ligne par facture patient : date des soins, patient, police, bon s’il existe, total, part patient, net à payer', () {
      final p = assPassagesMere(filles);
      expect(p.length, 2);
      expect(p.first['factureNumero'], 'FN-2026-00002', reason: 'trié par date des soins');
      final l = p.last;
      expect(l['date'], '2026-10-09');
      expect(l['patientNom'], 'ZED Awa');
      expect(l['numeroPolice'], 'POL-9');
      expect(l.containsKey('numeroMecef'), isFalse, reason: 'pièce sans code MECeF : rien n’est inventé');
      final signee = assPassagesMere(assFillesMere([{...f1, 'numeroMecef': 'MECEF123'}], 'ASSUR', 'COMPAGNIE D’ESSAI', '2026-10-01'));
      expect(signee.single['numeroMecef'], 'MECEF123', reason: 'le relevé porte le code MECeF de la facture individuelle');
      expect(l['bonPriseEnCharge'], 'BON-7');
      expect(l['montantTotal'], 10000);
      expect(l['partPatient'], 2000);
      expect(l['net'], 8000);
      expect(l['encaissePar'], 'CAISSIER A');
      expect(l['service'], 'Consultation');
      expect(p.first.containsKey('bonPriseEnCharge'), isFalse, reason: 'aucun bon sur la pièce : rien n’est inventé');
      expect(p.first['numeroPolice'], '');
    });

    test('le brouillon fige les passages ; leur total est le montant réclamé', () {
      final b = assProposerBrouillonMere(code: 'ASSUR', nom: 'COMPAGNIE D’ESSAI', periode: 'mois', filles: filles, rap: assRapprocher(filles), depuis: '2026-10-01', auj: DateTime(2026, 11, 2), auteur: 'Comptable');
      expect(b.ok, isTrue);
      final passages = (b.donnees!['passages'] as List).cast<M>();
      expect(passages.fold<num>(0, (n, l) => n + (l['net'] as num)), b.donnees!['montantReclame']);
      expect(b.donnees!['reprises'], isEmpty);
      expect(assLignesBordereau(b.donnees!, const []).length, 2);
    });

    test('une pièce d’avant le 06/12/2026 (sans passages figés) se relit depuis ses factures patients', () {
      final ancienne = <String, Object?>{'id': 'A', 'numero': 'FM-2026-0001', 'montantReclame': 12000, 'etat': 'transmise', 'piecesFilles': ['FN-2026-00001', 'FN-2026-00002']};
      final l = assLignesBordereau(ancienne, [f1, f2]);
      expect(l.length, 2);
      expect(l.fold<num>(0, (n, x) => n + (x['net'] as num)), 12000);
    });
  });

  group('le dépôt', () {
    test('la date du dépôt est posée une fois ; refus nommés', () {
      final m = bordereau();
      final d = assDeposerBordereau(m, date: '2026-11-04', auteur: 'Comptable', reference: 'AR-1');
      expect(d.donnees, {'deposeeLe': '2026-11-04', 'deposeePar': 'Comptable', 'depotReference': 'AR-1'});
      expect(assStatutRecouvrement(m), 'generee');
      expect(assStatutRecouvrement({...m, ...d.donnees!}), 'deposee');
      expect(assDeposerBordereau({...m, ...d.donnees!}, date: '2026-11-05', auteur: 'C').refus!.code, 'DEPOT_DEJA_FAIT');
      expect(assDeposerBordereau(m, date: '', auteur: 'C').refus!.code, 'DEPOT_DATE_OBLIGATOIRE');
      expect(assDeposerBordereau(m, date: '2026-11-01', auteur: 'C').refus!.code, 'DEPOT_AVANT_EMISSION');
      expect(assDeposerBordereau({...m, 'etat': 'brouillon'}, date: '2026-11-04', auteur: 'C').refus!.code, 'MERE_BROUILLON');
      expect(assDeposerBordereau(null, date: '2026-11-04', auteur: 'C').refus!.code, 'MERE_INTROUVABLE');
      expect(assStatutRecouvrement({...m, 'etat': 'brouillon'}), 'brouillon');
    });
  });

  group('le lettrage ligne par ligne', () {
    for (final cas in liste(v['lettrages'])) {
      test('${cas['nom']}', () {
        final m = bordereau();
        if (cas['montantReclame'] != null) m['montantReclame'] = cas['montantReclame'];
        if (cas['dejaRegle'] != null) {
          m['reglements'] = [
            {'id': 'RGL001', 'date': '2026-11-20', 'montant': cas['dejaRegle'], 'reference': 'V'}
          ];
        }
        final r = lettrer(m, liste(cas['contestations']));
        if (cas['refus'] != null) {
          expect(r.refus?.code, cas['refus']);
          expect(r.refus!.motif, isNotEmpty);
          expect(r.refus!.geste, isNotEmpty);
          return;
        }
        expect(r.refus?.code, isNull);
        final a = (cas['attendu'] as Map).cast<String, Object?>();
        final apres = {...m, ...r.donnees!};
        expect(assTotalAccorde(apres), a['totalAccorde']);
        expect(assTotalRejete(apres), a['totalRejete']);
        expect(assTotalAccorde(apres) + assTotalRejete(apres), m['montantReclame'], reason: 'accordé + rejeté = bordereau');
        expect(assEstLettree(apres), isTrue);
      });
    }

    test('le lettrage est un geste réservé (comptable, Direction, administrateur) ; un brouillon ne se lettre pas', () {
      expect(lettrer(bordereau(), const [], role: 'caissier').refus!.code, 'LETTRAGE_RESERVE');
      expect(lettrer(bordereau(), const [], role: '').refus!.code, 'LETTRAGE_RESERVE');
      expect(lettrer(bordereau(), const [], role: 'da').ok, isTrue);
      expect(lettrer({...bordereau(), 'etat': 'brouillon'}, const []).refus!.code, 'MERE_BROUILLON');
      expect(lettrer({...bordereau(), 'statut': 'archive'}, const []).refus!.code, 'MERE_INTROUVABLE');
    });

    test('le lettrage vit à part : la ligne contestée garde la copie de la ligne, son motif en clair, sa date et son auteur', () {
      final m = bordereau();
      final r = lettrer(m, liste(exemple['contestations']));
      final rejet = assRejetDe({...m, ...r.donnees!}, 'FN-2026-00102')!;
      expect(rejet['motifLibelle'], 'Plafond annuel atteint');
      expect(rejet['patientId'], 'PAT2');
      expect(rejet['lettreLe'], '2026-11-25');
      expect(rejet['lettrePar'], 'Le comptable');
      expect(m.containsKey('lettrage'), isFalse, reason: 'la fonction est pure');
    });

    test('relettrer remet à 100 % une ligne qui n’est plus contestée, mais ne touche pas une ligne dont l’issue est prise', () {
      var m = bordereau();
      m = {...m, ...lettrer(m, liste(exemple['contestations'])).donnees!};
      final rec = assIssuePrendreRecours(m, 'FN-2026-00103', role: 'comptable', date: '2026-11-26', auteur: 'C', pieceJointe: 'Bon retrouvé');
      m = {...m, ...rec.patch!};
      // La ligne 102 n'est plus citée : elle redevient accordée ; la 103 (issue prise) reste.
      final r = lettrer(m, const []);
      expect(r.ok, isTrue);
      final apres = {...m, ...r.donnees!};
      expect(assRejetDe(apres, 'FN-2026-00102'), isNull);
      expect(assRejetDe(apres, 'FN-2026-00103')!['issue'], 'recours');
      expect(assTotalRejete(apres), 12000);
      expect(lettrer(m, [
        {'cle': 'FN-2026-00103', 'accorde': 5000, 'motifCode': 'bon_absent'}
      ]).refus!.code, 'LETTRAGE_ISSUE_DEJA_PRISE');
    });
  });

  group('le règlement global reçu de l’assureur', () {
    test('le mode est obligatoire et pris dans la liste ; il est porté sur la ligne de règlement', () {
      final m = bordereau();
      expect(assReglerBordereau(m, date: '2026-11-24', montant: 1000, mode: '', reference: 'V').refus!.code, 'REGLEMENT_MODE_OBLIGATOIRE');
      expect(assReglerBordereau(m, date: '2026-11-24', montant: 1000, mode: 'troc', reference: 'V').refus!.code, 'REGLEMENT_MODE_INCONNU');
      expect(assReglerBordereau(m, date: '2026-11-24', montant: 1000, mode: 'cheque', reference: '').refus!.code, 'REGLEMENT_REFUSE');
      final r = assReglerBordereau(m, date: '2026-11-24', montant: 1000, mode: 'cheque', reference: 'CHQ-1');
      expect(r.ok, isTrue);
      expect(r.reglement!.reglement['mode'], 'cheque');
      expect(r.reglement!.reglement['modeLibelle'], 'Chèque de l’assureur');
      expect((r.reglement!.patch['reglements'] as List).single['mode'], 'cheque');
      expect(debit(r.reglement!.ecritures), credit(r.reglement!.ecritures));
    });

    test('la retenue d’AIB est conservée (avec ou sans), écritures équilibrées', () {
      final r = assReglerBordereau(bordereau(), date: '2026-11-24', montant: 20000, mode: 'virement', reference: 'V', aibTaux: '2,5', compteAibSubi: '449200');
      expect(r.ok, isTrue);
      expect(r.reglement!.reglement['aibRetenu'], 500);
      expect(r.reglement!.reglement['netRecu'], 19500);
      expect(debit(r.reglement!.ecritures), credit(r.reglement!.ecritures));
    });

    test('après lettrage, la compagnie ne verse jamais plus que l’accordé ; l’accordé encaissé et les rejets traités soldent la pièce', () {
      var m = bordereau();
      m = {...m, ...lettrer(m, liste(exemple['contestations'])).donnees!};
      final trop = assReglerBordereau(m, date: '2026-11-24', montant: 30000, mode: 'virement', reference: 'V');
      expect(trop.refus!.code, 'REGLEMENT_DEPASSE_ACCORDE');
      final r = assReglerBordereau(m, date: '2026-11-24', montant: 29000, mode: 'virement', reference: 'V');
      expect(r.ok, isTrue);
      expect(r.reglement!.patch['etat'], 'transmise', reason: 'deux rejets attendent leur issue');
      expect(r.reglement!.patch['reliquat'], 27000);
      expect(r.reglement!.solde, isFalse);
    });
  });

  group('l’exemple de la Direction : bordereau de 56 000, 29 000 payés, 15 000 reportés sur le patient (plafond), 12 000 à re-soumettre (bon manquant)', () {
    late M m;
    late ResultatIssue report;
    final ecritures = <M>[];
    final factures = <M>[
      {'id': 'F103', 'numero': 'FN-2026-00103', 'statut': 'actif'}
    ];

    setUp(() {
      ecritures.clear();
      m = bordereau();
      final dep = (exemple['depot'] as Map).cast<String, Object?>();
      m = {...m, ...assDeposerBordereau(m, date: '${dep['date']}', auteur: 'C').donnees!};
      final rg = (exemple['reglement'] as Map).cast<String, Object?>();
      final r = assReglerBordereau(m, date: '${rg['date']}', montant: rg['montant'] as num, mode: rg['mode'], reference: '${rg['reference']}');
      ecritures.addAll(r.reglement!.ecritures);
      m = {...m, ...r.reglement!.patch};
    });

    void lettrerEtTraiter() {
      m = {...m, ...lettrer(m, liste(exemple['contestations'])).donnees!};
      for (final i in liste(exemple['issues'])) {
        if (i['issue'] == 'patient') {
          report = assIssueReporterSurPatient(m, i['cle'], role: 'comptable', date: '2026-11-26', auteur: 'C', factures: factures, ecritures: ecritures);
          expect(report.refus?.code, isNull);
          ecritures.addAll(report.ecritures);
          m = {...m, ...report.patch!};
        } else {
          final r = assIssuePrendreRecours(m, i['cle'], role: 'comptable', date: '2026-11-26', auteur: 'C', pieceJointe: '${i['pieceJointe']}');
          expect(r.refus?.code, isNull);
          m = {...m, ...r.patch!};
        }
      }
    }

    test('après le règlement de 29 000 : partiellement réglée, 27 000 ouverts', () {
      final a = att('apresReglement');
      expect(m['montantRegle'], a['montantRegle']);
      expect(m['reliquat'], a['reliquat']);
      expect(m['etat'], a['etat']);
      expect(assStatutRecouvrement(m), a['statut']);
    });

    test('après le lettrage : 29 000 accordés + 27 000 rejetés = 56 000 ; la pièce est en litige tant que les rejets attendent leur issue', () {
      m = {...m, ...lettrer(m, liste(exemple['contestations'])).donnees!};
      final a = att('apresLettrage');
      expect(assTotalAccorde(m), a['totalAccorde']);
      expect(assTotalRejete(m), a['totalRejete']);
      expect(assTotalAccorde(m) + assTotalRejete(m), 56000);
      expect(assResteARecouvrer(m), a['resteARecouvrer']);
      expect(m['reliquat'], a['reliquat']);
      expect(m['etat'], a['etat']);
      expect(assStatutRecouvrement(m), a['statut']);
    });

    test('issue B : la facture complémentaire de 15 000 au nom du patient, qui devient débiteur ; écriture équilibrée ; la facture d’origine n’est pas touchée', () {
      lettrerEtTraiter();
      final a = att('report');
      final f = report.facture!;
      expect(f['montantTTC'], a['montant']);
      expect(f['partPatient'], a['montant']);
      expect(f['partAssurance'], 0);
      expect(f['reliquat'], a['montant']);
      expect(f['statutPaiement'], 'impayee');
      expect(f['patientId'], a['patientId']);
      expect(f['numero'], 'FN-2026-00104', reason: 'le rang suivant de la série des factures');
      expect((f['regularisationAssurance'] as Map)['factureOrigine'], 'FN-2026-00102');
      expect((f['regularisationAssurance'] as Map)['motifCode'], 'plafond_annuel');
      expect('${(f['lignes'] as List).single['designation']}', contains('Plafond annuel atteint'));
      memes([for (final e in report.ecritures) {'compte': e['compte'], 'debit': e['debit'], 'credit': e['credit']}], a['ecritures'], 'report.ecritures');
      expect(debit(report.ecritures), credit(report.ecritures));
      expect(report.ecritures.every((e) => e['journal'] == 'OD' && e['statut'] == 'brouillon' && '${e['numero']}'.startsWith('RCA-2026-')), isTrue);
      // Le patient est débiteur tant que la facture complémentaire n'est pas réglée.
      final toutes = [...factures, {...f, 'id': 'F104'}];
      expect(assDettePatient('PAT2', toutes).montant, 15000);
      expect(assAlerteDebiteur('PAT2', toutes), allOf(contains('DÉBITEUR'), contains('FN-2026-00104')));
      expect(assAlerteDebiteur('PAT1', toutes), isNull);
      expect(assAlerteDebiteur('PAT2', [{...f, 'id': 'F104', 'reliquat': 0}]), isNull, reason: 'réglée : il ne doit plus rien');
      expect(assRejetDe(m, 'FN-2026-00102')!['factureRegularisation'], 'FN-2026-00104');
      expect(factures.single, {'id': 'F103', 'numero': 'FN-2026-00103', 'statut': 'actif'});
    });

    test('issue A : la ligne de 12 000 entre dans la file « Créances à re-soumettre » avec sa pièce ; le recours exige la pièce', () {
      m = {...m, ...lettrer(m, liste(exemple['contestations'])).donnees!};
      expect(assIssuePrendreRecours(m, 'FN-2026-00103', role: 'comptable', date: '2026-11-26', auteur: 'C', pieceJointe: ' ').refus!.code, 'RECOURS_SANS_PIECE');
      final r = assIssuePrendreRecours(m, 'FN-2026-00103', role: 'comptable', date: '2026-11-26', auteur: 'C', pieceJointe: 'Bon retrouvé');
      // Référentiel SYSCOHADA (07/12/2026, à valider par le comptable) : la créance reste due par la compagnie mais devient LITIGIEUSE (4161) — reclassement équilibré.
      expect([for (final e in r.ecritures) {'compte': e['compte'], 'debit': e['debit'], 'credit': e['credit']}], [
        {'compte': cpaCompteCreanceLitigieuseGraine, 'debit': 12000.0, 'credit': 0},
        {'compte': cpaCompteCreanceCompagnieGraine, 'debit': 0, 'credit': 12000.0},
      ]);
      expect(r.ecritures.every((e) => e['origine'] == assOrigineReclassementLitige && e['litigeCle'] == 'FN-2026-00103'), isTrue);
      expect(assCreancesAResoumettre([{...m, ...r.patch!}]).single['montant'], 12000);
    });

    test('au bout du compte : plus rien d’ouvert sur le bordereau, 12 000 en litige, 15 000 reportés, taux de rejet et délai de paiement', () {
      lettrerEtTraiter();
      final a = att('final');
      expect(m['reliquat'], a['reliquat']);
      expect(m['etat'], a['etat']);
      expect(assStatutRecouvrement(m, meres: [m]), a['statut']);
      final file = assCreancesAResoumettre([m]);
      memes([for (final e in file) {'origineCle': e['origineCle'], 'montant': e['montant'], 'motifCode': e['motifCode']}], attendu['file'], 'file');
      expect(file.single['pieceJointe'], 'Bon de prise en charge retrouvé (copie)');
      final rec = assRecouvrement(meres: [m], factures: const []);
      final e = att('encours');
      expect(rec.encours.attente, e['attente']);
      expect(rec.encours.litige, e['litige']);
      expect(rec.encours.irrecouvrable, e['irrecouvrable']);
      expect(rec.encours.reportePatients, e['reportePatients']);
      final tc = att('tauxRejetCompagnie');
      expect(rec.parCompagnie.single.base, tc['base']);
      expect(rec.parCompagnie.single.rejete, tc['rejete']);
      expect(rec.parCompagnie.single.taux, closeTo(27000 / 56000 * 100, 1e-9));
      for (final x in att('tauxRejetParCaissier').entries) {
        final t = rec.parCaissier.firstWhere((y) => y.cle == x.key);
        expect(t.base, (x.value as Map)['base'], reason: x.key);
        expect(t.rejete, (x.value as Map)['rejete'], reason: x.key);
      }
      for (final x in att('tauxRejetParService').entries) {
        final t = rec.parService.firstWhere((y) => y.cle == x.key);
        expect(t.base, (x.value as Map)['base'], reason: x.key);
        expect(t.rejete, (x.value as Map)['rejete'], reason: x.key);
      }
      expect([for (final x in rec.parMotif) (x.cle, x.rejete)], [('plafond_annuel', 15000.0), ('bon_absent', 12000.0)]);
      expect(rec.delais.single.joursMoyens, attendu['delaiMoyenJours']);
      expect(rec.bordereaux.single['statutLibelle'], 'En litige');
      // Filtres : statut, motif, compagnie, période.
      expect(assRecouvrement(meres: [m], factures: const [], statut: 'soldee').bordereaux, isEmpty);
      expect(assRecouvrement(meres: [m], factures: const [], motif: 'bon_absent').bordereaux.length, 1);
      expect(assRecouvrement(meres: [m], factures: const [], motif: 'carte_expiree').bordereaux, isEmpty);
      expect(assRecouvrement(meres: [m], factures: const [], compagnie: 'AUTRE').bordereaux, isEmpty);
      expect(assRecouvrement(meres: [m], factures: const [], du: '2026-12-01').bordereaux, isEmpty);
      expect(assRecouvrement(meres: [m], factures: const [], du: '2026-11-01', au: '2026-11-30').bordereaux.length, 1);
    });

    test('la créance re-soumise entre dans le bordereau suivant ; validé, il la réclame et le bordereau d’origine est soldé', () {
      lettrerEtTraiter();
      final a = att('apresReprise');
      final reprises = assReprisesPour('ASSUR', [m]);
      expect(reprises.single['net'], 12000);
      expect(reprises.single['cle'], 'R:FM-2026-0007:FN-2026-00103');
      expect(assReprisesPour('AUTRE', [m]), isEmpty);
      final vide = assRapprocher(const []);
      final b = assProposerBrouillonMere(code: 'ASSUR', nom: 'COMPAGNIE D’ESSAI', periode: 'mois', filles: const [], rap: vide, depuis: '2026-11-03', auj: DateTime(2026, 12, 2), auteur: 'C', reprises: reprises);
      expect(b.refus?.code, isNull, reason: 'un bordereau qui ne porte que des créances re-soumises est permis');
      expect(b.donnees!['montantReclame'], a['montantReclameSuivant']);
      final brouillon = <String, Object?>{...b.donnees!, 'id': 'FMR2', 'statut': 'actif'};
      // Réservée par le brouillon : elle sort de la file, mais reste en litige tant que le bordereau n'est pas validé.
      expect(assCreancesAResoumettre([m, brouillon]), isEmpty);
      expect(assStatutRecouvrement(m, meres: [m, brouillon]), 'litige');
      expect(assReprisesPour('ASSUR', [m, brouillon], saufId: 'FMR2').length, 1, reason: 'le brouillon relit sa propre file');
      // Archiver le brouillon rend la créance à la file.
      expect(assCreancesAResoumettre([m, {...brouillon, 'statut': 'archive'}]).length, 1);
      final val = assValiderBrouillonMere(brouillon, filles: const [], rap: vide, auj: DateTime(2026, 12, 2), existantes: [m], validePar: 'C');
      expect(val.refus?.code, isNull);
      final suivant = <String, Object?>{...brouillon, ...val.donnees!};
      expect(assStatutRecouvrement(m, meres: [m, suivant]), a['statutOrigine']);
      final rec = assRecouvrement(meres: [m, suivant], factures: const []);
      expect(rec.encours.litige, a['litige']);
      expect(rec.encours.attente, a['attente']);
      // La ligne re-soumise se lettre comme une autre (elle peut être payée, ou rejetée de nouveau).
      expect(assLignesBordereau(suivant, const []).single['genre'], 'reprise');
      final paye = assReglerBordereau(suivant, date: '2026-12-20', montant: 12000, mode: 'mtn', reference: 'MM-1');
      expect(paye.reglement!.solde, isTrue);
      expect(paye.reglement!.patch['etat'], 'reglee');
    });

    test('une issue ne se prend qu’une fois, sur une ligne rejetée, par un rôle qui détient le geste', () {
      lettrerEtTraiter();
      expect(assIssuePasserEnPerte(m, 'FN-2026-00102', role: 'comptable', date: '2026-11-27', auteur: 'C', ecritures: ecritures).refus!.code, 'ISSUE_DEJA_PRISE');
      expect(assIssuePasserEnPerte(m, 'FN-2026-00101', role: 'comptable', date: '2026-11-27', auteur: 'C', ecritures: ecritures).refus!.code, 'ISSUE_LIGNE_NON_REJETEE');
      expect(assIssuePasserEnPerte(m, 'FN-2026-00103', role: 'caissier', date: '2026-11-27', auteur: 'C', ecritures: ecritures).refus!.code, 'ISSUE_RESERVEE');
      expect(assIssueReporterSurPatient({...m, 'statut': 'archive'}, 'FN-2026-00103', role: 'comptable', date: '2026-11-27', auteur: 'C', factures: factures, ecritures: ecritures).refus!.code, 'MERE_INTROUVABLE');
    });
  });

  group('issue C : la perte sur créance irrécouvrable', () {
    final p = (v['perte'] as Map).cast<String, Object?>();
    final a = (p['attendu'] as Map).cast<String, Object?>();

    test('écriture équilibrée « perte sur créance » (jamais une remise), la ligne est soldée', () {
      var m = bordereau();
      m = {...m, ...lettrer(m, liste(p['contestations'])).donnees!};
      // Décision du 07/12/2026 : sans seuil réglé, la perte passe par la Direction (son geste, ici accordé).
      final r = assIssuePasserEnPerte(m, 'FN-2026-00103', role: 'comptable', date: '2026-11-27', auteur: 'C', ecritures: const [], autoriseAuDela: true);
      expect(r.refus?.code, isNull);
      memes([for (final e in r.ecritures) {'compte': e['compte'], 'debit': e['debit'], 'credit': e['credit']}], a['ecritures'], 'perte.ecritures');
      expect(debit(r.ecritures), credit(r.ecritures));
      expect(debit(r.ecritures), a['montant']);
      expect(r.ecritures.every((e) => '${e['libelle']}'.startsWith('Perte sur créance irrécouvrable') && !'${e['libelle']}'.toLowerCase().contains('remise')), isTrue);
      expect(r.facture, isNull);
      m = {...m, ...r.patch!};
      expect(assRejetDe(m, 'FN-2026-00103')!['issue'], 'perte');
      expect(assResteARecouvrer(m), a['resteARecouvrer']);
      expect(assRejetsParIssue(m, ''), 0);
      expect(assStatutRecouvrement(m), 'partielle');
      expect(assRecouvrement(meres: [m], factures: const []).encours.irrecouvrable, a['irrecouvrable']);
      // Le reste accordé encaissé, la pièce est soldée.
      final paye = assReglerBordereau(m, date: '2026-12-01', montant: 48000, mode: 'virement', reference: 'V');
      expect(paye.reglement!.patch['etat'], 'reglee');
      expect(assStatutRecouvrement({...m, ...paye.reglement!.patch}), 'soldee');
    });

    test('le report sur le patient est refusé sans dossier patient sur la ligne', () {
      var m = bordereau();
      (m['passages'] as List).last.remove('patientId');
      m = {...m, ...lettrer(m, liste(p['contestations'])).donnees!};
      expect(assIssueReporterSurPatient(m, 'FN-2026-00103', role: 'comptable', date: '2026-11-27', auteur: 'C', factures: const [], ecritures: const []).refus!.code, 'REPORT_PATIENT_INCONNU');
    });
  });

  test('taux de rejet « non calculable » (jamais zéro) sans facture instruite ; délai non calculable sans règlement', () {
    final rec = assRecouvrement(meres: [bordereau()], factures: const []);
    expect(rec.parCompagnie, isEmpty);
    expect(rec.delais, isEmpty);
    expect(const AssTauxRejet('x', 'x', 0, 0).taux, isNull);
    expect(rec.encours.attente, 56000);
    expect(rec.bordereaux.single['statutRecouvrement'], 'generee');
  });
}
