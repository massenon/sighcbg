// LA GRILLE PROPRE D'UN ASSURÉ (décision de l'utilisateur du 11/12/2026, docs/prd/PRD-M8-M9-grilles-par-patient.md) : elle ne s'applique QUE s'il n'existe aucune autre grille
// (convention du souscripteur, grille de la compagnie) à la date de la pièce, et alors entière ; elle se versionne comme les garanties ; la caisse qui la saisit pose la marque
// « grille à vérifier », que son auteur ne lève pas.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

typedef F = Map<String, Object?>;

void main() {
  const date = '2026-12-11';
  final patient = <String, Object?>{'id': 'P1', 'code': 'CBG/1/26', 'nom': 'ASSURÉ', 'assureur': 'CIE', 'carteExpiration': '2027-12-31'};
  F couverture({Object? souscripteurId}) =>
      {'id': 'COU1', 'patientId': 'P1', 'assureur': 'CIE', 'debut': '2026-01-01', 'carteExpiration': '2027-12-31', if (souscripteurId != null) 'souscripteurId': souscripteurId};
  final sous = <String, Object?>{'id': 'SOU1', 'nom': 'Employeur', 'assureur': 'CIE', 'actesExclus': ['Radiographie']};
  F garantieConvention({String? dateEffet, num taux = 80}) =>
      {'id': 'G1', 'souscripteurId': 'SOU1', 'assureur': 'CIE', 'categorie': 'consultation', 'libelle': 'Consultation', 'taux': taux, 'dateEffet': dateEffet, 'version': 1};
  F lignePropre({String categorie = 'consultation', String libelle = 'Consultation', num taux = 50, String? dateEffet, int version = 1}) =>
      {'id': 'GA$version$categorie', 'couvertureId': 'COU1', 'patientId': 'P1', 'assureur': 'CIE', 'categorie': categorie, 'libelle': libelle, 'taux': taux, 'dateEffet': dateEffet, 'version': version};
  final lignes = [
    {'libelle': 'Consultation', 'categorie': 'consultation', 'montant': 10000},
    {'libelle': 'Radiographie', 'categorie': 'imagerie', 'montant': 20000},
  ];

  Repartition rep(List<F> couvertures, List<F> garanties, {List<F> souscripteurs = const [], String d = date}) =>
      repartir(patient: patient, lignes: lignes, date: d, couvertures: couvertures, souscripteurs: souscripteurs, garanties: garanties);

  group('la grille appliquée', () {
    test('une convention saisie l’emporte : la grille propre est écartée (et dite écartée)', () {
      final cs = [couverture(souscripteurId: 'SOU1')];
      final gs = [garantieConvention(), lignePropre(taux: 50)];
      final r = rep(cs, gs, souscripteurs: [sous]);
      expect(r.provenanceGrille, provenanceGrilleConvention);
      expect(r.lignes.first['partAssureur'], 8000);
      final g = grilleApplicable(patient: patient, date: date, couvertures: cs, souscripteurs: [sous], garanties: gs);
      expect(g.provenance, provenanceGrilleConvention);
      expect(g.lignes.single['id'], 'G1');
      expect([for (final x in g.grilleAssureEcartee) x['id']], ['GA1consultation']);
    });

    test('un souscripteur SANS grille : la grille propre s’applique, entière, sans les exclusions de la convention', () {
      final cs = [couverture(souscripteurId: 'SOU1')];
      final gs = [lignePropre(taux: 50), lignePropre(categorie: 'imagerie', libelle: 'Radiographie', taux: 40)];
      final r = rep(cs, gs, souscripteurs: [sous]);
      expect(r.provenanceGrille, provenanceGrilleAssure);
      expect(r.lignes[0]['partAssureur'], 5000);
      expect(r.lignes[1]['partAssureur'], 8000, reason: 'la radiographie exclue de la convention reste couverte : la grille propre s’applique seule');
      expect(r.lignes[1]['exclu'], isNull);
    });

    test('sans souscripteur : la grille propre tient lieu de convention (« non rattaché » ne vaut plus)', () {
      final r = rep([couverture()], [lignePropre(taux: 70)]);
      expect(r.provenanceGrille, provenanceGrilleAssure);
      expect(r.lignes[0]['partAssureur'], 7000);
      expect(r.lignes[1]['motif'], 'Aucune garantie pour la catégorie « imagerie »');
    });

    test('la convention reçoit sa grille après : la grille propre avant la date d’effet, la convention après', () {
      final cs = [couverture(souscripteurId: 'SOU1')];
      final gs = [garantieConvention(dateEffet: '2026-12-20'), lignePropre(taux: 50)];
      expect(rep(cs, gs, souscripteurs: [sous], d: '2026-12-15').provenanceGrille, provenanceGrilleAssure,
          reason: 'aucune grille de convention EN VIGUEUR ce jour-là : la grille propre s’applique (PRD §4 C bis)');
      expect(rep(cs, gs, souscripteurs: [sous], d: '2026-12-21').provenanceGrille, provenanceGrilleConvention);
    });

    test('la grille propre suit la VERSION de la date de la pièce', () {
      final gs = [lignePropre(taux: 50), lignePropre(taux: 90, dateEffet: '2026-12-10', version: 2)];
      expect(rep([couverture()], gs, d: '2026-12-09').lignes[0]['partAssureur'], 5000);
      expect(rep([couverture()], gs, d: '2026-12-10').lignes[0]['partAssureur'], 9000);
    });

    test('les motifs communs, les mêmes que ceux des lignes', () {
      expect(grilleApplicable(patient: {'id': 'P2'}, date: date).motif, 'Patient non assuré');
      final expiree = {...couverture(), 'carteExpiration': '2026-01-31'};
      expect(grilleApplicable(patient: patient, date: date, couvertures: [expiree], garanties: [lignePropre()]).motif, 'Carte non valide à la date de facturation');
      expect(grilleApplicable(patient: patient, date: date, couvertures: [couverture()]).motif, 'Assuré non rattaché à un souscripteur');
      final g = grilleApplicable(patient: patient, date: date, couvertures: [couverture(souscripteurId: 'SOU1')], souscripteurs: [sous]);
      expect(g.motif, 'Convention non saisie pour Employeur');
      expect(rep([couverture(souscripteurId: 'SOU1')], const [], souscripteurs: [sous]).lignes.first['motif'], g.motif);
    });

    test('la complémentaire (rang 2) ne lit jamais une grille propre', () {
      final c2 = {'id': 'COU2', 'patientId': 'P1', 'assureur': 'MUT', 'rang': 2, 'debut': '2026-01-01', 'carteExpiration': '2027-12-31'};
      final r = repartir(patient: patient, lignes: lignes, date: date, couvertures: [couverture(), c2], garanties: [
        {...lignePropre(taux: 60), 'couvertureId': 'COU2'}
      ], rang: 2);
      expect(r.partAssureur, 0);
    });

    test('la pharmacie lit la même grille', () {
      final d = stkDroitsPharmacie(patient: patient, couvertures: [couverture()], souscripteurs: const [], garanties: [lignePropre(categorie: 'medicament', libelle: 'Médicaments', taux: 65)], jour: date);
      expect(d.couvert, isTrue);
      expect(d.taux, 65);
    });
  });

  group('la pièce émise', () {
    ResultatEmission emettre(List<F> garanties, {List<F> souscripteurs = const []}) => emettreFacture(
        patient: patient,
        lignes: [ligneSaisie(nature: 'acte', designation: 'Consultation', categorieCascade: 'consultation', quantite: 1, prixUnitaire: 10000)],
        dateRepartition: date,
        dateFacture: date,
        type: 'externe',
        mode: 'especes',
        rangDebut: 0,
        couvertures: [couverture(souscripteurId: souscripteurs.isEmpty ? null : 'SOU1')],
        souscripteurs: souscripteurs,
        garanties: garanties);

    test('calculée sur la grille propre : la pièce le dit (grilleAppliquee)', () {
      final p = emettre([lignePropre(taux: 60)]).pieces.first;
      expect(p['partAssurance'], 6000);
      expect(p['grilleAppliquee'], provenanceGrilleAssure);
    });

    test('calculée sur la convention : la pièce ne porte pas le champ (les pièces d’avant ne changent pas)', () {
      final p = emettre([garantieConvention(), lignePropre(taux: 60)], souscripteurs: [sous]).pieces.first;
      expect(p['partAssurance'], 8000);
      expect(p.containsKey('grilleAppliquee'), isFalse);
    });
  });

  group('poser une ligne de la grille d’un assuré', () {
    AssPoseGarantie poser(F spec, {List<F> lignes = const [], List<F> factures = const [], List<F>? couvertures, bool essai = false}) =>
        assPoserGrilleAssure(spec, couvertures: couvertures ?? [couverture()], lignes: lignes, factures: factures, saisiePar: 'Caissier A', saisieLe: '2026-12-11T10:00:00', essai: essai);

    test('la première ligne d’une série vaut « depuis l’ouverture »', () {
      final r = poser({'couvertureId': 'COU1', 'categorie': 'consultation', 'libelle': 'Consultation', 'taux': '72,5', 'sansDate': true, 'source': 'caisse'});
      expect(r.ok, isTrue);
      expect(r.fiche!['couvertureId'], 'COU1');
      expect(r.fiche!['patientId'], 'P1');
      expect(r.fiche!['taux'], 72.5);
      expect(r.fiche!['dateEffet'], isNull);
      expect(r.fiche!['version'], 1);
      expect(r.fiche!['saisiePar'], 'Caissier A');
    });

    test('les refus nommés', () {
      expect(poser({'couvertureId': 'X', 'categorie': 'consultation', 'libelle': 'C', 'taux': 10, 'sansDate': true}).code, 'COUVERTURE_INCONNUE');
      expect(poser({'couvertureId': 'COU1', 'categorie': 'inconnue', 'libelle': 'C', 'taux': 10, 'sansDate': true}).code, 'CATEGORIE_INCONNUE');
      expect(poser({'couvertureId': 'COU1', 'categorie': 'consultation', 'libelle': 'C', 'taux': 120, 'sansDate': true}).code, 'TAUX_INVALIDE');
      expect(poser({'couvertureId': 'COU1', 'categorie': 'consultation', 'libelle': 'C', 'taux': 10, 'plafond': 5000, 'sansDate': true}).code, 'UNITE_PLAFOND_REQUISE');
      expect(poser({'couvertureId': 'COU1', 'categorie': 'consultation', 'libelle': 'C', 'taux': 10}).code, 'DATE_EFFET_REQUISE');
      expect(poser({'couvertureId': 'COU1', 'categorie': 'consultation', 'libelle': 'Consultation', 'taux': 10, 'sansDate': true}, lignes: [lignePropre()]).code, 'SERIE_EXISTANTE');
      expect(poser({'couvertureId': 'COU1', 'categorie': 'consultation', 'libelle': 'Consultation', 'taux': 50, 'dateEffet': '2026-12-12'}, lignes: [lignePropre()]).code, 'GARANTIE_INCHANGEE');
      final c2 = {'id': 'COU2', 'patientId': 'P1', 'assureur': 'MUT', 'rang': 2};
      expect(poser({'couvertureId': 'COU2', 'categorie': 'consultation', 'libelle': 'C', 'taux': 10, 'sansDate': true}, couvertures: [c2]).code, 'GRILLE_COMPLEMENTAIRE');
    });

    test('une date d’effet dépassée par une facture émise avec l’assurance est refusée', () {
      final f = {'id': 'F1', 'numero': 'FAC-1', 'patientId': 'P1', 'assureur': 'CIE', 'date': '2026-12-10'};
      final r = poser({'couvertureId': 'COU1', 'categorie': 'consultation', 'libelle': 'Consultation', 'taux': 60, 'dateEffet': '2026-12-05'}, lignes: [lignePropre()], factures: [f]);
      expect(r.code, 'FACTURE_DEJA_EMISE');
      final ok = poser({'couvertureId': 'COU1', 'categorie': 'consultation', 'libelle': 'Consultation', 'taux': 60, 'dateEffet': '2026-12-11'}, lignes: [lignePropre()], factures: [f]);
      expect(ok.ok, isTrue);
      expect(ok.fiche!['version'], 2);
    });

    test('la garde du magasin : une ligne est immuable, une version ne se glisse pas dans le passé', () {
      final l = lignePropre();
      expect(assGardeGrilleAssure('modifier', {...l, 'taux': 99}, l, lignes: [l]), contains('IMMUABLE'));
      expect(assGardeGrilleAssure('inserer', {...l, 'id': 'N', 'version': 2}, null, lignes: [l]), contains('depuis l’ouverture'));
      final v2 = lignePropre(taux: 70, dateEffet: '2026-12-20', version: 2);
      expect(assGardeGrilleAssure('inserer', {...lignePropre(taux: 60, dateEffet: '2026-12-15', version: 3), 'id': 'N'}, null, lignes: [l, v2]), contains('plus récente'));
      expect(assGardeGrilleAssure('archiver', l, l, lignes: [l, v2]), contains('plus récente'));
      expect(assGardeGrilleAssure('inserer', {...lignePropre(taux: 60, dateEffet: '2026-12-25', version: 3), 'id': 'N'}, null, lignes: [l, v2]), isNull);
    });
  });

  group('la marque « grille à vérifier »', () {
    test('elle compte avec les cartes dans la même notification', () {
      expect(assNombreCartesAVerifier([
        {'id': 'A', 'aVerifier': true},
        {'id': 'B', 'grilleAVerifier': true},
        {'id': 'C', 'aVerifier': true, 'grilleAVerifier': true},
        {'id': 'D', 'grilleAVerifier': true, 'fin': '2026-01-01'},
      ]), 3);
    });

    test('son auteur ne la lève pas', () {
      final c = {...couverture(), ...assMarqueGrilleAVerifier(par: 'Caissier A', le: '2026-12-11', nouvelle: true)};
      expect(assGrilleAVerifier(c), isTrue);
      expect(assRefusConfirmerGrille(c, 'Caissier A')!.code, 'GRILLE_CONFIRMEE_PAR_SON_AUTEUR');
      expect(assRefusConfirmerGrille(c, 'Responsable B'), isNull);
      final apres = {...c, ...assConfirmationGrille(par: 'Responsable B', le: '2026-12-11')};
      expect(assGrilleAVerifier(apres), isFalse);
      expect(assRefusConfirmerGrille(apres, 'Responsable B')!.code, 'GRILLE_DEJA_CONFIRMEE');
    });

    test('le geste de confirmation est réservé, et la caisse ne le détient pas d’origine', () {
      final g = gestesOrigine();
      expect(g.peut('responsable_assurance', gesteConfirmerGrilleAssure), isTrue);
      expect(g.peut('caissier', gesteConfirmerGrilleAssure), isFalse);
    });
  });
}
