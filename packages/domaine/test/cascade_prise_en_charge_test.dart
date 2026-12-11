// LA CASCADE DES TAUX ET LE CONTRAT HISTORISÉ (Direction, 06/12/2026). Les vecteurs (`test/vecteurs/cascade_prise_en_charge.json`) couvrent chaque niveau de la cascade, le plafond par
// acte et par jour, le changement de compagnie (la pièce d'avant reste à l'ancienne) et le barème modifié ; ce fichier éprouve en plus la ligne FIGÉE à l'émission, le bon de prise en
// charge, le geste « Changer d'assurance » et le refus d'écraser une couverture.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

typedef F = Map<String, Object?>;

List<F> liste(Object? v) => [for (final x in (v ?? const []) as List) (x as Map).cast<String, Object?>()];

void main() {
  final doc = jsonDecode(File('test/vecteurs/cascade_prise_en_charge.json').readAsStringSync()) as Map;
  final cas = liste(doc['cas']);

  Repartition rejouer(F e) => repartir(
      patient: (e['patient'] as Map).cast<String, Object?>(),
      lignes: liste(e['lignes']),
      date: '${e['date']}',
      couvertures: liste(e['couvertures']),
      souscripteurs: liste(e['souscripteurs']),
      garanties: liste(e['garanties']));

  group('vecteurs de la cascade', () {
    test('les cinq niveaux, l’absence de règle, les plafonds et le changement de compagnie sont couverts', () {
      final regles = {for (final c in cas) for (final l in liste((c['sortie'] as Map)['lignes'])) l['regle']};
      expect(regles, containsAll(['prestation', 'categorie', 'regime', 'service', 'defaut', null]));
      expect(cas.length, greaterThanOrEqualTo(18));
    });
    for (final c in cas) {
      test('${c['nom']}', () {
        final r = rejouer((c['entree'] as Map).cast<String, Object?>());
        final s = (c['sortie'] as Map).cast<String, Object?>();
        expect(r.couvertureId, s['couvertureId'], reason: 'couverture');
        expect(r.assureur, s['assureur'], reason: 'compagnie');
        expect(r.souscripteurId, s['souscripteurId'], reason: 'souscripteur');
        expect(r.total, (s['total'] as num).toDouble());
        expect(r.partAssureur, (s['partAssureur'] as num).toDouble());
        expect(r.partPatient, (s['partPatient'] as num).toDouble());
        final attendues = liste(s['lignes']);
        expect(r.lignes.length, attendues.length);
        expect(r.regles.length, attendues.length);
        for (var i = 0; i < attendues.length; i++) {
          final a = attendues[i], l = r.lignes[i];
          expect(r.regles[i]?.niveau.code, a['regle'], reason: 'ligne $i : règle appliquée');
          expect((l['taux'] as num).toDouble(), (a['taux'] as num).toDouble(), reason: 'ligne $i : taux');
          expect((l['partAssureur'] as num).toDouble(), (a['partAssureur'] as num).toDouble(), reason: 'ligne $i : part assurance');
          expect((l['partPatient'] as num).toDouble(), (a['partPatient'] as num).toDouble(), reason: 'ligne $i : part patient');
          // Part patient = montant − part assurance, toujours.
          expect((l['partAssureur'] as num) + (l['partPatient'] as num), l['montant'], reason: 'ligne $i : aucun franc perdu');
          expect(l['motif'], isNotNull, reason: 'ligne $i : une part se justifie toujours');
        }
      });
    }
    test('les niveaux se lisent du plus précis (1) au plus général (5)', () {
      expect([for (final n in niveauxCascade) n.code], ['prestation', 'categorie', 'regime', 'service', 'defaut']);
      expect([for (final n in niveauxCascade) n.rang], [1, 2, 3, 4, 5]);
    });
  });

  // --- la ligne figée à l'émission ---------------------------------------------------------------------------------------------
  final patient = <String, Object?>{'id': 'P2', 'nom': 'ESSAI', 'prenom': 'Deux', 'code': 'ESSAI/2/26', 'assureur': 'BBB', 'souscripteurId': 'S2', 'carteExpiration': '2027-06-30'};
  final souscripteurs = <F>[
    {'id': 'S1', 'nom': 'Souscripteur Un', 'assureur': 'AAA', 'police': 'POL-1'},
    {'id': 'S2', 'nom': 'Souscripteur Deux', 'assureur': 'BBB', 'police': 'POL-2'},
  ];
  final couvertures = <F>[
    {'id': 'COU-1', 'patientId': 'P2', 'assureur': 'AAA', 'souscripteurId': 'S1', 'carteExpiration': '2026-12-31', 'debut': null, 'fin': '2026-06-30'},
    {'id': 'COU-2', 'patientId': 'P2', 'assureur': 'BBB', 'souscripteurId': 'S2', 'carteExpiration': '2027-06-30', 'debut': '2026-07-01', 'fin': null},
  ];
  final garanties = <F>[
    {'id': 'G3', 'souscripteurId': 'S1', 'assureur': 'AAA', 'categorie': 'analyse', 'libelle': 'Analyses de laboratoire', 'taux': 80, 'plafond': null},
    {'id': 'G5', 'souscripteurId': 'S1', 'assureur': 'AAA', 'categorie': porteeCascadeRegime, 'libelle': 'VIP', 'taux': 80, 'plafond': 10000, 'unitePlafond': 'jour'},
    {'id': 'G9', 'souscripteurId': 'S2', 'assureur': 'BBB', 'categorie': 'analyse', 'libelle': 'Analyses', 'taux': 50, 'plafond': null},
  ];
  ResultatEmission emettre(String date, {List<F>? lignes, List<F> assureurs = const [], String? bon, bool proforma = false, List<F>? grille}) => emettreFacture(
      patient: patient,
      lignes: lignes ?? [ligneSaisie(nature: 'analyse', designation: 'NFS', quantite: 1, prixUnitaire: 5000)],
      dateRepartition: date,
      dateFacture: date,
      type: 'externe',
      mode: 'especes',
      rangDebut: 0,
      proforma: proforma,
      couvertures: couvertures,
      souscripteurs: souscripteurs,
      garanties: grille ?? garanties,
      assureurs: assureurs,
      bonPriseEnCharge: bon);

  group('la ligne de facture est FIGÉE à l’émission', () {
    test('elle porte le taux, la règle appliquée, les deux parts, le plafond, la garantie et la couverture', () {
      final p = emettre('2026-05-15').pieces.single;
      final l = (p['lignes'] as List).single as Map;
      expect(l['taux'], 80);
      expect(l['regle'], 'categorie');
      expect(l['regleNiveau'], 2);
      expect(l['regleLibelle'], 'Famille de prestation : Analyses de laboratoire');
      expect(l['partAssureur'], 4000);
      expect(l['partPatient'], 1000);
      expect(l['garantieId'], 'G3');
      expect(l['couvertureId'], 'COU-1');
      expect(p['couvertureId'], 'COU-1');
    });
    test('la pièce de mai reste à l’ancienne compagnie et à son souscripteur, celle de juillet va à la nouvelle — le profil du jour ne décide pas', () {
      final mai = emettre('2026-05-15').pieces.single, juillet = emettre('2026-07-10').pieces.single;
      expect(mai['assureur'], 'AAA');
      expect(mai['souscripteurId'], 'S1');
      expect(mai['souscripteur'], 'Souscripteur Un');
      expect(juillet['assureur'], 'BBB');
      expect(juillet['souscripteurId'], 'S2');
      expect(juillet['couvertureId'], 'COU-2');
      expect(juillet['partAssurance'], 2500);
    });
    test('un barème modifié APRÈS l’émission ne change pas la pièce émise : ses champs sont des valeurs, pas des renvois', () {
      final p = emettre('2026-05-15').pieces.single;
      final avant = jsonEncode(p);
      garanties[0]['taux'] = 10;
      expect(jsonEncode(p), avant);
      garanties[0]['taux'] = 80;
    });
    test('le régime et le service voyagent sur la ligne saisie ; le plafond par jour compte les nuits', () {
      final l = ligneSaisie(nature: 'hospitalisation', designation: 'Journée — chambre VIP', quantite: 3, prixUnitaire: 20000, regime: 'VIP');
      expect(l['regime'], 'VIP');
      expect(ligneSaisie(nature: 'acte', designation: 'Échographie', quantite: 1, prixUnitaire: 1000, secteur: 'Imagerie')['secteur'], 'Imagerie');
      expect(ligneSaisie(nature: 'analyse', designation: 'NFS', quantite: 1, prixUnitaire: 1000).containsKey('regime'), isFalse);
      final p = emettre('2026-05-15', lignes: [l]).pieces.single;
      final f = (p['lignes'] as List).single as Map;
      expect(f['regle'], 'regime');
      expect(f['plafond'], 10000);
      expect(f['unitePlafond'], 'jour');
      expect(f['partAssureur'], 30000);
      expect(f['partPatient'], 30000);
      expect(p['montantPaye'], 30000, reason: 'la caisse n’encaisse que la part patient');
      expect(p['baseMecef'], 60000, reason: 'MECeF normalise la facture ENTIÈRE (Direction, 06/12/2026) : part de l’assureur comprise');
    });
    test('une ligne non couverte ne porte ni règle ni couverture', () {
      final p = emettre('2026-05-15', lignes: [ligneSaisie(nature: 'libre', designation: 'Divers', quantite: 1, prixUnitaire: 700)]).pieces.single;
      final l = (p['lignes'] as List).single as Map;
      expect(l.containsKey('regle'), isFalse);
      expect(l.containsKey('couvertureId'), isFalse);
      expect(l['partPatient'], 700);
      expect(p['assureur'], isNull);
    });
  });

  group('le bon de prise en charge', () {
    final exige = <F>[
      {'code': 'AAA', 'nom': 'Compagnie A', 'bonExige': true},
      {'code': 'BBB', 'nom': 'Compagnie B'},
    ];
    test('exigé par la convention de la compagnie : sans numéro, l’émission est refusée et le refus se nomme', () {
      expect(bonPriseEnChargeExige(exige, 'AAA'), isTrue);
      expect(bonPriseEnChargeExige(exige, 'BBB'), isFalse);
      expect(bonPriseEnChargeExige(exige, null), isFalse);
      expect(
          () => emettre('2026-05-15', assureurs: exige),
          throwsA(isA<RefusEmission>()
              .having((r) => r.code, 'code', codeBonPriseEnChargeRequis)
              .having((r) => r.motif, 'motif', contains('bon'))
              .having((r) => r.geste, 'geste', isNotNull)));
      expect(() => emettre('2026-05-15', assureurs: exige, bon: '   '), throwsA(isA<RefusEmission>()));
    });
    test('saisi, il est porté par la pièce et par chaque ligne couverte', () {
      final p = emettre('2026-05-15', assureurs: exige, bon: ' BPC-0042 ').pieces.single;
      expect(p['bonPriseEnCharge'], 'BPC-0042');
      expect(((p['lignes'] as List).single as Map)['bonPriseEnCharge'], 'BPC-0042');
    });
    test('il n’est exigé ni d’une autre compagnie, ni d’une pro-forma, ni d’une pièce sans part assurance', () {
      expect(emettre('2026-07-10', assureurs: exige).pieces.single['assureur'], 'BBB');
      expect(emettre('2026-05-15', assureurs: exige, proforma: true).pieces, isNotEmpty);
      expect(emettre('2026-05-15', assureurs: exige, grille: const []).pieces.single['partAssurance'], 0);
    });
    test('le relevé mensuel reprend les bons et range la pièce sous le souscripteur de la DATE DU SOIN', () {
      final mai = {...emettre('2026-05-15', assureurs: exige, bon: 'BPC-0042').pieces.single, 'statut': 'actif'};
      final groupes = assReleveSouscripteurs(facturesAssurance: [mai], patients: [patient], souscripteurs: souscripteurs, code: 'AAA', mois: 4, annee: 2026);
      expect(groupes.single.id, 'S1', reason: 'le dossier dit S2 aujourd’hui ; la pièce de mai dit S1');
      expect(groupes.single.patients.single.bons, ['BPC-0042']);
    });
  });

  group('le contrat du patient est historisé', () {
    final p = <String, Object?>{
      'id': 'P1',
      'code': 'ESSAI/1/26',
      'nom': 'ESSAI',
      'prenom': 'Un',
      'assureur': 'AAA',
      'assureurNom': 'Compagnie A',
      'numeroPolice': 'POL-1',
      'tauxPriseEnCharge': 80,
      'carteExpiration': '2026-12-31',
      'souscripteurId': 'S1'
    };
    final v = <String, Object?>{
      'dateEffet': '2026-07-01',
      'motif': 'Changement d’employeur',
      'statutCloture': 'resiliee',
      'assureur': 'BBB',
      'assureurNom': 'Compagnie B',
      'numeroPolice': 'POL-2',
      'matricule': 'MAT-77',
      'tauxPriseEnCharge': 50,
      'carteExpiration': '2027-06-30',
      'souscripteurId': 'S2'
    };
    final quand = DateTime(2026, 7, 3, 10, 30);
    test('changer d’assurance : l’ancienne est close (fin, statut, motif, auteur, date), la nouvelle ouverte (début, police, matricule) — rien n’est écrasé', () {
      final r = assChangerCouverture(p, const [], v, quand, auteur: 'Agent d’essai');
      expect(r.ok, isTrue);
      expect(r.reprise!['assureur'], 'AAA');
      expect(r.reprise!['fin'], '2026-06-30');
      expect(r.reprise!['statutCouverture'], 'resiliee');
      expect(r.reprise!['motifCloture'], 'Changement d’employeur');
      expect(r.reprise!['closPar'], 'Agent d’essai');
      expect(r.reprise!['closLe'], quand.toIso8601String());
      expect(r.cloture!['fin'], '2026-06-30');
      expect(r.nouvelle!['debut'], '2026-07-01');
      expect(r.nouvelle!['assureur'], 'BBB');
      expect(r.nouvelle!['numeroPolice'], 'POL-2');
      expect(r.nouvelle!['matricule'], 'MAT-77');
      expect(r.nouvelle!['creePar'], 'Agent d’essai');
      expect(assEtatCouverture(r.reprise!), 'Résiliée');
      expect(assEtatCouverture(r.nouvelle!), 'En cours');
      // La facture d'avant le changement lit l'ancienne couverture, celle d'après la nouvelle.
      final hist = [
        {...r.reprise!, 'id': 'COU-A'},
        {...r.nouvelle!, 'id': 'COU-B'}
      ];
      final apres = {...p, ...r.majPatient!};
      expect(couvertureALaDate(apres, hist, '2026-05-15')!['id'], 'COU-A');
      expect(couvertureALaDate(apres, hist, '2026-07-10')!['id'], 'COU-B');
    });
    test('une couverture déjà écrite reçoit sa clôture par un correctif (`cloture`), sans toucher ses autres champs', () {
      final hist = <F>[
        {'id': 'COU-A', 'patientId': 'P1', 'assureur': 'AAA', 'debut': '2026-01-01', 'fin': null}
      ];
      final r = assChangerCouverture(p, hist, {...v, 'statutCloture': 'expiree'}, quand, auteur: 'Agent d’essai');
      expect(r.reprise, isNull);
      expect(r.fermer!.id, 'COU-A');
      expect(r.cloture, {'fin': '2026-06-30', 'statutCouverture': 'expiree', 'motifCloture': 'Changement d’employeur', 'closPar': 'Agent d’essai', 'closLe': quand.toIso8601String()});
    });
    test('refus nommés : sans motif, sans date d’effet, statut inconnu', () {
      expect(assChangerCouverture(p, const [], {...v, 'motif': ''}, quand).ok, isFalse);
      expect(assChangerCouverture(p, const [], {...v, 'dateEffet': ''}, quand).ok, isFalse);
      final r = assChangerCouverture(p, const [], {...v, 'statutCloture': 'perdue'}, quand);
      expect(r.ok, isFalse);
      expect(r.motif, contains('Résiliée'));
    });
    test('une couverture close avant le mécanisme se dit « Clôturée »', () {
      expect(assEtatCouverture({'fin': '2026-06-30'}), 'Clôturée');
      expect(assStatutsCloture.keys, ['cloturee', 'expiree', 'resiliee']);
    });
    test('modifier le dossier ne peut pas écraser la couverture : refus nommé (code, motif, geste)', () {
      final r = assRefusEcrasementCouverture(p, {'assureur': 'BBB', 'numeroPolice': 'POL-1', 'tauxPriseEnCharge': '80', 'carteExpiration': '2026-12-31'});
      expect(r!.code, codeCouvertureEcrasee);
      expect(r.geste, contains('Changer d’assurance'));
      expect(assRefusEcrasementCouverture(p, {'assureur': 'AAA', 'numeroPolice': 'POL-1', 'tauxPriseEnCharge': '80', 'carteExpiration': '2026-12-31', 'telephone': '0'}), isNull,
          reason: 'saisie inchangée');
      expect(assRefusEcrasementCouverture(p, {'telephone': '0'}), isNull, reason: 'champs de couverture absents du formulaire');
      expect(assRefusEcrasementCouverture(p, {'assureur': 'AAA', 'numeroPolice': 'POL-1', 'tauxPriseEnCharge': 80, 'carteExpiration': '2027-01-31'}), isNotNull,
          reason: 'un renouvellement de carte est aussi un changement daté');
      expect(assRefusEcrasementCouverture({'id': 'P9'}, {'assureur': 'AAA'}), isNull, reason: 'un dossier non assuré reçoit sa première couverture');
      expect(assRefusEcrasementCouverture(null, {'assureur': 'AAA'}), isNull, reason: 'création');
    });
  });

  group('une règle de la cascade est une garantie datée', () {
    F spec(String portee, String libelle, {Object? taux = 70, String? date}) =>
        {'souscripteurId': 'S1', 'categorie': portee, 'libelle': libelle, 'taux': taux, 'plafond': null, 'dateEffet': date, 'sansDate': date == null};
    AssPoseGarantie poser(F s, [List<F> g = const []]) =>
        assPoserGarantie(s, souscripteurs: souscripteurs, garanties: g, factures: const [], patients: const [], couvertures: const []);
    test('les quatre portées hors famille se posent par le même moteur, avec leur rang de version', () {
      for (final portee in [porteeCascadePrestation, porteeCascadeRegime, porteeCascadeService]) {
        final r = poser(spec(portee, 'Cible d’essai'));
        expect(r.ok, isTrue, reason: portee);
        expect(r.fiche!['categorie'], portee);
        expect(r.fiche!['version'], 1);
        expect(niveauCascadeDe(r.fiche!).portee, portee);
      }
      final d = poser(spec(porteeCascadeDefaut, ''));
      expect(d.ok, isTrue);
      expect(d.fiche!['libelle'], 'Taux par défaut du contrat');
      expect(niveauCascadeDe({'categorie': 'analyse'}).code, 'categorie');
    });
    test('une règle sans cible est refusée ; un taux n’est jamais supposé', () {
      expect(poser(spec(porteeCascadeService, '  ')).code, 'REGLE_SANS_CIBLE');
      expect(poser(spec(porteeCascadeDefaut, '', taux: '')).code, 'TAUX_INVALIDE');
      expect(poser(spec('@inconnue', 'x')).code, 'CATEGORIE_INCONNUE');
    });
    test('changer le taux d’une règle AJOUTE une version ; l’identifiant de l’article visé suit la série', () {
      final v1 = {...poser({...spec(porteeCascadePrestation, 'Amoxicilline 500 mg'), 'cibleId': 'PRD-1'}).fiche!, 'id': 'G1'};
      expect(v1['cibleId'], 'PRD-1');
      final v2 = poser(spec(porteeCascadePrestation, 'Amoxicilline 500 mg', taux: 40, date: '2026-07-01'), [v1]);
      expect(v2.ok, isTrue);
      expect(v2.fiche!['version'], 2);
      expect(v2.fiche!['cibleId'], 'PRD-1');
      expect(v2.ancienne!['id'], 'G1');
    });
    test('le libellé d’une portée est celui de son niveau', () {
      expect(assLibelleCategorie(porteeCascadeRegime), 'Régime d’hospitalisation');
      expect(assLibelleCategorie(porteeCascadeDefaut), 'Taux par défaut du contrat');
    });
  });
}
