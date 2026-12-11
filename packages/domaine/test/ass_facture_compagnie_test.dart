// La facture à la compagnie d'assurance (Direction, 05/12/2026) : brouillon, validation, normalisation en choix, détail complet, règlement avec ou sans retenue d'AIB.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

typedef M = Map<String, Object?>;

M ligne(String id, String nature, String categorie, String designation, num montant, num part, num taux) => {
      'id': id,
      'nature': nature,
      'categorie': categorie,
      'designation': designation,
      'quantite': 1,
      'montant': montant,
      'partAssureur': part,
      'partPatient': montant - part,
      'taux': taux,
    };

M facture(String numero, String patient, String date, List<M> lignes, {String assureur = 'NSIA', String souscripteur = 'Société A'}) {
  final ttc = lignes.fold<num>(0, (n, l) => n + (l['montant'] as num));
  final part = lignes.fold<num>(0, (n, l) => n + (l['partAssureur'] as num));
  return {
    'id': 'ID-$numero',
    'numero': numero,
    'patient': patient,
    'patientCode': 'P/$numero',
    'date': date,
    'assureur': assureur,
    'souscripteur': souscripteur,
    'lignes': lignes,
    'montantTTC': ttc,
    'partAssurance': part,
    'partPatient': ttc - part,
    'statut': 'actif',
  };
}

void main() {
  sousLeSigleDeLaMaquette();
  final auj = DateTime(2026, 12, 5);
  final f1 = facture('FN-1', 'PATIENT Un', '2026-12-01', [
    ligne('L1', 'acte', 'consultation', 'Consultation', 5000, 3500, 70),
    ligne('L2', 'acte', 'analyse', 'NFS', 4000, 2800, 70),
    ligne('L3', 'produit', 'medicament', 'Amoxicilline', 3000, 2100, 70),
  ]);
  final f2 = facture('FN-2', 'BELLO Awa', '2026-12-02', [
    ligne('L1', 'acte', 'imagerie', 'Échographie', 10000, 7000, 70),
    ligne('L2', 'acte', 'hospitalisation', 'Chambre, 2 nuits', 20000, 14000, 70),
    ligne('L3', 'acte', 'soin', 'Pansement', 1000, 0, 0),
  ], souscripteur: 'Société B');
  final factures = [f1, f2];
  List<AssFilleMere> filles([List<M>? fs]) => assFillesMere(fs ?? factures, 'NSIA', 'NSIA ASSURANCE', '2026-11-01');

  VerdictFactureCompagnie brouillon({Map<String, String> reclamees = const {}, List<AssFilleMere>? f}) {
    final ff = f ?? filles();
    return assProposerBrouillonMere(code: 'NSIA', nom: 'NSIA ASSURANCE', periode: 'mois', filles: ff, rap: assRapprocher(ff), depuis: '2026-11-05', auj: auj, auteur: 'Comptable', reclamees: reclamees);
  }

  test('le détail liste TOUTES les catégories prises en charge, avec patient, facture, date, montant, taux et part', () {
    final d = assDetailMere(filles());
    expect(d.map((r) => r['categorie']).toSet(), {'consultation', 'analyse', 'medicament', 'imagerie', 'hospitalisation'});
    expect(d.length, 5, reason: 'la ligne sans part assureur n’y figure pas');
    expect(assTotalDetailMere(d), 29400);
    final r = d.firstWhere((x) => x['categorie'] == 'hospitalisation');
    expect(r['patientNom'], 'BELLO Awa');
    expect(r['factureNumero'], 'FN-2');
    expect(r['date'], '2026-12-02');
    expect(r['montant'], 20000);
    expect(r['taux'], 70);
    expect(r['partAssureur'], 14000);
    expect(assTotalDetailMere(d), assRapprocher(filles()).totalLignes);
  });

  test('le brouillon n’a ni numéro ni date d’émission, porte le détail figé, et ne se règle pas', () {
    final v = brouillon();
    expect(v.ok, isTrue);
    final b = v.donnees!;
    expect(b['etat'], 'brouillon');
    expect(b['numero'], isNull);
    expect(b.containsKey('dateEmission'), isFalse);
    expect(b['montantReclame'], 29400);
    expect((b['detail'] as List).length, 5);
    expect(() => assReglerMere({...b, 'id': 'M1'}, date: '2026-12-06', montant: 1000, reference: 'V1'), throwsA(isA<RefusReglementMere>()));
  });

  test('refus nommés : relevé vide, facture patient déjà réclamée', () {
    final vide = assProposerBrouillonMere(code: 'NSIA', nom: 'N', periode: 'mois', filles: const [], rap: assRapprocher(const []), depuis: '2026-11-05', auj: auj, auteur: 'C');
    expect(vide.refus!.code, 'MERE_RELEVE_VIDE');
    final deja = brouillon(reclamees: assReclameesParAutres(facturesMere: [
      {'id': 'M0', 'numero': 'FM-2026-0001', 'statut': 'actif', 'piecesFilles': ['FN-1']}
    ]));
    expect(deja.refus!.code, 'FILLE_DEJA_FACTUREE');
    expect(deja.refus!.motif, contains('FM-2026-0001'));
  });

  test('un brouillon RÉSERVE ses factures patients : elles ne sont plus libres pour une autre facture', () {
    final b = {...brouillon().donnees!, 'id': 'M1', 'statut': 'actif'};
    final libres = assFacturesLibresMere(factures, facturesMere: [b]);
    expect(libres, isEmpty);
    expect(assFacturesLibresMere(factures, facturesMere: [b], saufId: 'M1').length, 2, reason: 'le brouillon lui-même peut se relire');
  });

  test('actualiser le brouillon relit le relevé ; une facture validée ne se modifie plus', () {
    final b = {...brouillon().donnees!, 'id': 'M1', 'statut': 'actif'};
    final f3 = facture('FN-3', 'TEST Trois', '2026-12-03', [ligne('L1', 'acte', 'soin', 'Soin', 2000, 1400, 70)]);
    final ff = filles([...factures, f3]);
    final a = assActualiserBrouillonMere(b, periode: 'mois', filles: ff, rap: assRapprocher(ff), depuis: '2026-11-05', auj: auj, note: 'ajout');
    expect(a.ok, isTrue);
    expect(a.donnees!['montantReclame'], 30800);
    expect(a.donnees!['note'], 'ajout');
    final v = {...b, 'etat': 'transmise', 'numero': 'FM-2026-0001'};
    final r = assActualiserBrouillonMere(v, periode: 'mois', filles: ff, rap: assRapprocher(ff), depuis: '2026-11-05', auj: auj);
    expect(r.refus!.code, 'MERE_DEJA_VALIDEE');
  });

  test('valider donne le numéro et la date ; un brouillon périmé est refusé', () {
    final b = {...brouillon().donnees!, 'id': 'M1', 'statut': 'actif'};
    final ff = filles();
    final ok = assValiderBrouillonMere(b, filles: ff, rap: assRapprocher(ff), auj: auj, existantes: [b], validePar: 'Comptable');
    expect(ok.ok, isTrue);
    expect(ok.donnees!['etat'], 'transmise');
    expect('${ok.donnees!['numero']}', startsWith('FM'));
    expect(ok.donnees!['dateEmission'], '2026-12-05');
    final f3 = facture('FN-3', 'TEST Trois', '2026-12-03', [ligne('L1', 'acte', 'soin', 'Soin', 2000, 1400, 70)]);
    final plus = filles([...factures, f3]);
    final peri = assValiderBrouillonMere(b, filles: plus, rap: assRapprocher(plus), auj: auj, existantes: [b], validePar: 'Comptable');
    expect(peri.refus!.code, 'BROUILLON_PERIME');
  });

  group('normalisation (MECeF) : fermée le 06/12/2026 (la facture à la compagnie est un relevé de créances)', () {
    final valide = {...brouillon().donnees!, 'id': 'M1', 'statut': 'actif', 'numero': 'FM-2026-0001', 'etat': 'transmise', 'dateEmission': '2026-12-05'};
    const ifu = '3201912345678';

    test('la facture à la compagnie ne se normalise plus (Direction, 06/12/2026) : refus nommé, quel que soit le rôle, l’IFU ou l’état', () {
      final g = gestesOrigine();
      final role = [for (final r in ['comptable', 'direction', 'daf']) if (g.peut(r, gesteEmettreFactureTiers)) r].first;
      RefusFactureCompagnie? refus(Map<String, Object?>? m, {Object? i = ifu, String r = '', bool fileul = false}) => assRefusNormalisationMere(m, role: r.isEmpty ? role : r, ifu: i, fileul: fileul);
      expect(assNormalisationMereOuverte, isFalse);
      for (final r in [refus(valide), refus({...valide, 'etat': 'brouillon'}), refus(valide, i: ''), refus(valide, r: 'medecin'), refus(valide, fileul: true), refus({...valide, 'numeroMecef': 'MECEF1', 'statutMecef': 'valide'})]) {
        expect(r!.code, codeMereNonNormalisee);
        expect(r.motif, contains('relevé récapitulatif'));
        expect(r.geste, isNotEmpty);
      }
      // Une pièce normalisée avant la décision reste lisible : rien n'est réécrit.
      expect(assMereNormalisee({...valide, 'numeroMecef': 'MECEF1', 'statutMecef': 'valide'}), isTrue);
    });

    test('la fiche fiscale porte la compagnie comme acheteur, sans AIB à la facture, et la préparation MECeF l’accepte', () {
      final f = assFicheFiscaleMere(valide, ifu: ' 3201 9123 45678 ');
      expect(f['acheteurIfu'], ifu);
      expect(f['acheteurNom'], 'NSIA ASSURANCE');
      expect(f['aibTaux'], 0);
      final prep = preparerCertificationFactureTiers(f);
      expect(prep.ok, isTrue, reason: prep.refus?.motif);
      expect(prep.demande!.total, 29400);
      expect(prep.demande!.ifuAcheteur, ifu);
    });
  });

  group('règlement par la compagnie, avec ou sans retenue d’AIB', () {
    final mere = {'id': 'M1', 'numero': 'FM-2026-0001', 'compagnie': 'NSIA ASSURANCE', 'montantReclame': 100000, 'etat': 'transmise'};

    test('sans retenue : deux écritures, équilibrées', () {
      final r = assReglerMere(mere, date: '2026-12-10', montant: 40000, reference: 'VIR-1');
      expect(r.ecritures.length, 2);
      expect(r.reglement.containsKey('aibRetenu'), isFalse);
      expect(r.patch['reliquat'], 60000);
    });

    test('avec retenue : la compagnie verse le net, l’AIB est écrite en AIB subi, la facture baisse du brut', () {
      final r = assReglerMere(mere, date: '2026-12-10', montant: 40000, reference: 'VIR-2', aibTaux: 5, compteAibSubi: '449200');
      expect(r.reglement['aibRetenu'], 2000);
      expect(r.reglement['netRecu'], 38000);
      expect(r.patch['reliquat'], 60000);
      final deb = r.ecritures.fold<num>(0, (n, e) => n + (e['debit'] as num));
      final cre = r.ecritures.fold<num>(0, (n, e) => n + (e['credit'] as num));
      expect(deb, cre);
      expect(r.ecritures.firstWhere((e) => e['compte'] == '521100')['debit'], 38000);
      expect(r.ecritures.firstWhere((e) => e['compte'] == '449200')['debit'], 2000);
      expect(r.ecritures.firstWhere((e) => e['compte'] == cpaCompteCreanceCompagnieGraine)['credit'], 40000, reason: 'référentiel SYSCOHADA (07/12/2026) : créance de la compagnie');
    });

    test('taux décimal permis ; taux invalide ou compte non réglé : refus nommé', () {
      final r = assReglerMere(mere, date: '2026-12-10', montant: 10000, reference: 'VIR-3', aibTaux: '2,5', compteAibSubi: '449200');
      expect(r.reglement['aibRetenu'], 250);
      expect(() => assReglerMere(mere, date: '2026-12-10', montant: 10000, reference: 'V', aibTaux: 120, compteAibSubi: '449200'), throwsA(isA<RefusReglementMere>()));
      expect(() => assReglerMere(mere, date: '2026-12-10', montant: 10000, reference: 'V', aibTaux: 5), throwsA(isA<RefusReglementMere>()));
    });

    test('la facture normalisée se règle comme la facture validée', () {
      final n = {...mere, 'numeroMecef': 'MECEF9', 'statutMecef': 'valide'};
      final r = assReglerMere(n, date: '2026-12-10', montant: 100000, reference: 'VIR-4');
      expect(r.solde, isTrue);
    });
  });
}
