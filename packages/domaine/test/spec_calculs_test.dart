import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// LES AIDES DE CALCUL DES SPÉCIALITÉS ET LA FACTURE GROUPÉE DE LA MÉDECINE DU TRAVAIL (07/12/2026) : formules publiques (IPSS, DAS28), aide de posologie jamais prescriptive,
/// réfraction, séances, rappels, filtres, campagne, lignes de la facture groupée, import CSV.
void main() {
  group('les fiches livrées', () {
    test('la provenance est neutre : aucun nom de clinique', () {
      for (final f in specFichesDeBase()) {
        expect('${f['source']}'.toLowerCase(), isNot(contains('clinique')));
      }
    });
    test('chaque outil déclaré existe et ses questions sont au modèle', () {
      final fiches = {for (final f in specFichesDeBase()) '${f['code']}': f};
      Set<String> codes(String spec) => {for (final q in specQuestionsPlates(fiches[spec]!['modele'])) '${q['code']}'};
      for (final f in fiches.values) {
        expect(specOutilsDe(f).length, (f['outils'] as List? ?? const []).length, reason: '${f['code']}');
      }
      expect(codes('urologie'), containsAll(specItemsIpss));
      expect(codes('rhumatologie'), containsAll(['das_nad', 'das_nag', 'das_egp', 'das_vs', 'das_crp']));
      expect(codes('ophtalmologie'), containsAll(specChampsRefraction));
      expect(codes('pediatrie'), containsAll(['poids', 'taille', 'pc', 'poso_mgkg']));
      expect(codes('sante-publique'), containsAll(['vaccin', 'vaccin_lot', 'rappel_date']));
      expect(codes('medecine-travail'), containsAll(['audiogramme', 'spiro_vems', 'vision_od']));
      expect(codes('kinesitherapie'), containsAll(['seance', 'seances_prevues']));
      // Aucun seuil d'alerte inventé : le paramètre est vide par défaut.
      expect(fiches.values.where((f) => f['seancesAlerteAvant'] != null), isEmpty);
    });
  });

  group('IPSS', () {
    test('somme des sept items et bandes de sévérité', () {
      final r = {for (final c in specItemsIpss) c: 1};
      expect(specIpss(r).score, 7);
      expect(specIpss(r).severite, 'Symptômes légers');
      expect(specIpss({...r, 'ipss_1': 5, 'ipss_2': 5}).score, 15);
      expect(specIpss({for (final c in specItemsIpss) c: 5}).severite, 'Symptômes sévères');
    });
    test('un item manquant : non calculable, jamais zéro ; un item hors bornes : refus nommé', () {
      expect(specIpss({'ipss_1': 2}).refus!.code, 'IPSS_INCOMPLET');
      expect(specIpss({'ipss_1': 2}).score, isNull);
      expect(specIpss({for (final c in specItemsIpss) c: 6}).refus!.code, 'IPSS_ITEM_INVALIDE');
    });
  });

  group('DAS28', () {
    test('formule VS officielle', () {
      final r = specDas28(nad: 4, nag: 2, egp: 50, vs: 30);
      expect(r.score, 4.60);
      expect(r.formule, 'DAS28-VS');
      expect(r.activite, 'Activité modérée');
    });
    test('formule CRP officielle quand la VS manque', () {
      final r = specDas28(nad: 4, nag: 2, egp: 50, crp: 10);
      expect(r.score, 4.04);
      expect(r.formule, 'DAS28-CRP');
    });
    test('seuils et refus', () {
      expect(specDas28(nad: 0, nag: 0, egp: 0, vs: 5).activite, 'Rémission');
      expect(specDas28(nad: 20, nag: 15, egp: 90, vs: 80).activite, 'Activité élevée');
      expect(specDas28(nad: 30, nag: 0, egp: 0, vs: 5).refus!.code, 'DAS28_NAD_INVALIDE');
      expect(specDas28(nad: 1, nag: 0, egp: 0).refus!.code, 'DAS28_SANS_MARQUEUR');
      expect(specDas28(nad: 1, nag: 0, egp: 0, vs: 0).refus!.code, 'DAS28_VS_INVALIDE');
    });
  });

  group('posologie au poids (aide)', () {
    test('la dose est le produit poids × dose par kilo saisie, répartie en prises', () {
      final r = specPosologie(poidsKg: 12, mgParKg: 50, prises: 3);
      expect(r.doseMg, 600);
      expect(r.parPriseMg, 200);
      expect(r.plafonnee, isFalse);
    });
    test('le plafond saisi est appliqué ET dit', () {
      final r = specPosologie(poidsKg: 40, mgParKg: 100, doseMaxMg: 3000);
      expect(r.doseMg, 3000);
      expect(r.plafonnee, isTrue);
    });
    test('sans dose par kilo, le logiciel ne propose rien', () {
      expect(specPosologie(poidsKg: 12).refus!.code, 'POSOLOGIE_DOSE_ABSENTE');
      expect(specPosologie(poidsKg: 0, mgParKg: 10).refus!.code, 'POSOLOGIE_POIDS_INVALIDE');
      expect(specAvertissementPosologie, contains('pas une prescription'));
    });
  });

  group('réfraction', () {
    test('bornes et pas de 0,25 ; axe obligatoire avec un cylindre', () {
      expect(specRefusRefraction({'sph_od': -1.25, 'cyl_od': -0.5, 'axe_od': 90, 'addition': 2}), isNull);
      expect(specRefusRefraction({'sph_od': -1.3})!.code, 'REFRACTION_SPHERE_INVALIDE');
      expect(specRefusRefraction({'cyl_og': -0.75})!.code, 'REFRACTION_AXE_ABSENT');
      expect(specRefusRefraction({'cyl_og': -0.75, 'axe_og': 190})!.code, 'REFRACTION_AXE_INVALIDE');
      expect(specRefusRefraction({'addition': 5})!.code, 'REFRACTION_ADDITION_INVALIDE');
      expect(specRefusRefraction(const {}), isNull);
    });
    test('formule imprimée du verre', () {
      expect(specFormuleVerre(1.25, -0.5, 90), '+1,25 (−0,50 à 90°)');
      expect(specFormuleVerre(null, null, null), '—');
      expect(specFormuleVerre(0, -1, 180), 'Plan (−1,00 à 180°)');
    });
  });

  group('séances', () {
    Map<String, Object?> s(String id, String date, {int? prevues}) =>
        {'id': id, 'patientCode': 'P1', 'specialite': 'kine', 'statut': 'terminee', 'date': date, 'reponses': {if (prevues != null) 'seances_prevues': prevues}};
    test('numérotation, restantes, alerte au paramètre, épuisement puis renouvellement', () {
      final serie = [s('a', '2026-12-01', prevues: 10), for (var i = 2; i <= 8; i++) s('x$i', '2026-12-${i.toString().padLeft(2, '0')}')];
      final e = specEtatSeances(serie, patientCode: 'P1', specialite: 'kine', alerteAvant: 2);
      expect([e.faites, e.prescrites, e.numeroSuivant, e.restantes, e.statut, e.alerte], [8, 10, 9, 2, 'en_cours', true]);
      expect(specEtatSeances(serie, patientCode: 'P1', specialite: 'kine').alerte, isFalse, reason: 'sans paramètre, l’alerte attend l’épuisement');
      final epuisee = [...serie, s('y9', '2026-12-09'), s('y10', '2026-12-10')];
      final e2 = specEtatSeances(epuisee, patientCode: 'P1', specialite: 'kine');
      expect([e2.statut, e2.alerte], ['a_renouveler', true]);
      expect(specRefusPointage(e2)!.code, 'SEANCES_EPUISEES');
      expect(specRefusPointage(e2, nouvellesPrevues: 6), isNull, reason: 'le renouvellement ouvre une nouvelle série');
      final renouvelee = [...epuisee, s('r', '2026-12-11', prevues: 6)];
      expect(specEtatSeances(renouvelee, patientCode: 'P1', specialite: 'kine').faites, 1);
    });
    test('sans prescription de séances : non calculable', () {
      final e = specEtatSeances([s('a', '2026-12-01')], patientCode: 'P1', specialite: 'kine');
      expect([e.prescrites, e.restantes, e.statut], [null, null, 'sans_prescription']);
    });
  });

  test('rappel de vaccination', () {
    expect(specStatutRappel('2026-12-01', '2026-12-07'), 'en_retard');
    expect(specStatutRappel('2026-12-20', '2026-12-07', delaiAlerteJours: 30), 'proche');
    expect(specStatutRappel('2026-12-20', '2026-12-07'), 'a_jour', reason: 'sans paramètre, aucun délai inventé');
    expect(specStatutRappel('2027-06-01', '2026-12-07'), 'a_jour');
    expect(specStatutRappel(null, '2026-12-07'), 'sans_rappel');
  });

  test('filtre avancé : période, patient, praticien (identifiant ou nom), statut', () {
    final l = [
      {'date': '2026-11-02T10:00', 'patientCode': 'A', 'medecinId': 'PER1', 'medecin': 'X', 'factureId': 'F1'},
      {'date': '2026-12-02T10:00', 'patientCode': 'B', 'medecin': 'Y'},
    ];
    expect(specFiltrer(l, du: '2026-12-01').length, 1);
    expect(specFiltrer(l, praticien: 'PER1').single['patientCode'], 'A');
    expect(specFiltrer(l, praticien: 'Y').single['patientCode'], 'B');
    expect(specFiltrer(l, statut: 'sans_piece').single['patientCode'], 'B');
    expect(specFiltrer(l, patientCode: 'A', au: '2026-11-30').length, 1);
  });

  group('médecine du travail', () {
    test('campagne : un rendez-vous par salarié, jamais deux', () {
      final p = mdtPlanCampagne(
          salaries: [{'code': 'S1'}, {'code': 'S2'}, {'code': 'S3', 'statut': 'archive'}],
          visites: [{'patientCode': 'S2', 'statut': 'planifiee', 'date': '2026-12-10T08:00'}],
          jour: '2026-12-07');
      expect([for (final s in p.aPlanifier) s['code']], ['S1']);
      expect(p.ecartes.single.salarie['code'], 'S2');
    });

    test('facture groupée : les lignes facturables des visites réalisées, jamais deux fois', () {
      final factures = {
        'F1': {'id': 'F1', 'numero': 'FAC-1', 'statut': 'actif', 'montantTTC': 15000, 'lignes': [{'id': 'L1', 'designation': 'Visite', 'montant': 15000}]},
        'F2': {'id': 'F2', 'numero': 'FAC-2', 'statut': 'actif', 'montantTTC': 15000, 'lignes': [{'id': 'L1', 'designation': 'Visite', 'montant': 15000, 'montantRegle': 15000}]},
      };
      final visites = [
        {'id': 'V1', 'statut': 'terminee', 'entrepriseId': 'E1', 'factureId': 'F1', 'campagneId': 'C1'},
        {'id': 'V2', 'statut': 'terminee', 'entrepriseId': 'E1', 'factureId': 'F2', 'campagneId': 'C1'},
        {'id': 'V3', 'statut': 'terminee', 'entrepriseId': 'E1', 'campagneId': 'C1'},
        {'id': 'V4', 'statut': 'terminee', 'entrepriseId': 'E1', 'factureId': 'F1', 'factureTiersId': 'FTP1', 'campagneId': 'C1'},
        {'id': 'V5', 'statut': 'planifiee', 'entrepriseId': 'E1', 'campagneId': 'C1'},
        {'id': 'V6', 'statut': 'terminee', 'entrepriseId': 'E2', 'factureId': 'F1'},
      ];
      final r = mdtLignesFactureGroupee(visites: visites, entrepriseId: 'E1', campagneId: 'C1', facture: (id) => factures[id], piecesTiers: const []);
      expect(r.demandees, [
        {'factureId': 'F1', 'ligneId': 'L1', 'montant': 15000, 'visiteId': 'V1'}
      ]);
      expect({for (final e in r.ecartees) e.visiteId}, {'V2', 'V3', 'V4'});
      // La ligne déjà prise par une pièce à un tiers n'est plus facturable.
      final deja = [
        {'id': 'FTP9', 'type': typeFactureTiersPayeur, 'statut': 'brouillon', 'lignes': [{'factureId': 'F1', 'ligneId': 'L1', 'montant': 15000}]}
      ];
      final r2 = mdtLignesFactureGroupee(visites: visites, entrepriseId: 'E1', facture: (id) => factures[id], piecesTiers: deja);
      expect(r2.demandees, isEmpty);
      expect(mdtStatutVisite(visites[3]), 'facturee_entreprise');
      expect(mdtStatutVisite(visites[4]), 'planifiee');
    });

    test('import CSV des salariés', () {
      final r = mdtLireCsvSalaries('Nom;Prénom;Matricule;Poste\nSALARIE-A;Prenom-A;M1;Soudeur\n;Sans;M2;X\nSALARIE-A;Prenom-A;M1;Soudeur\nSALARIE-B;Prenom-B;M3;Comptable\n');
      expect(r.refus, isNull);
      expect([for (final s in r.salaries) s['matricule']], ['M1', 'M3']);
      expect([for (final x in r.rejets) x.ligne], [3, 4]);
      expect(mdtLireCsvSalaries('a,b\n1,2').refus!.code, 'CSV_SANS_NOM');
    });
  });
}
