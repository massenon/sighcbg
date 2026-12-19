// CONFIGURATION, FINITIONS DU CHANTIER 9 (07/12/2026) : caractéristiques versionnées des fiches acte et analyse, classement des notifications, historique des connexions,
// usage des modules, douchette.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  final auj = DateTime(2026, 12, 7);

  group('caractéristiques versionnées du catalogue', () {
    test('rien n’est semé : sans version, aucune caractéristique', () {
      expect(caracteristiquesEnVigueur(const [], cibleCatalogueActe, 'C01', '2026-12-07'), isNull);
      expect(champsEnVigueur(const [], cibleCatalogueActe, 'C01', '2026-12-07'), isEmpty);
    });

    test('une modification est une NOUVELLE version datée ; la précédente reste lisible', () {
      final fiches = <Map<String, Object?>>[];
      final r1 = nouvelleVersionCaracteristiques(
          fiches: fiches, cible: cibleCatalogueActe, code: 'C01', champs: {'dureeMinutes': '20', 'categorieCascade': 'consultation'}, dateEffet: '2026-12-07', auteur: 'a', motif: 'm', aujourdhui: auj);
      expect(r1.refus, isNull);
      expect(r1.fiche!['version'], 1);
      expect(r1.fiche!['champs'], {'dureeMinutes': 20, 'categorieCascade': 'consultation'});
      fiches.add(r1.fiche!);
      final r2 = nouvelleVersionCaracteristiques(
          fiches: fiches, cible: cibleCatalogueActe, code: 'C01', champs: {'dureeMinutes': 30, 'categorieCascade': 'consultation'}, dateEffet: '2026-12-20', auteur: 'a', motif: 'm', aujourdhui: auj);
      expect(r2.fiche!['version'], 2);
      fiches.add(r2.fiche!);
      expect(champsEnVigueur(fiches, cibleCatalogueActe, 'C01', '2026-12-10')['dureeMinutes'], 20);
      expect(champsEnVigueur(fiches, cibleCatalogueActe, 'C01', '2026-12-20')['dureeMinutes'], 30);
      expect(versionsCaracteristiques(fiches, cibleCatalogueActe, 'C01').length, 2);
    });

    test('refus nommés : date passée, motif absent, durée invalide, catégorie inconnue, rien de changé', () {
      String? code(Map<String, Object?> ch, {String date = '2026-12-07', String motif = 'm', List<Map<String, Object?>> f = const []}) => nouvelleVersionCaracteristiques(
              fiches: f, cible: cibleCatalogueActe, code: 'C01', champs: ch, dateEffet: date, auteur: 'a', motif: motif, aujourdhui: auj)
          .refus
          ?.code;
      expect(code({'dureeMinutes': 10}, date: '2026-12-06'), 'DATE_EFFET_PASSEE');
      expect(code({'dureeMinutes': 10}, motif: ' '), 'MOTIF_OBLIGATOIRE');
      expect(code({'dureeMinutes': 0}), 'DUREE_INVALIDE');
      expect(code({'dureeMinutes': 12.5}), 'DUREE_INVALIDE');
      expect(code({'categorieCascade': 'inventee'}), 'CATEGORIE_INCONNUE');
      expect(code(const {}), 'CARACTERISTIQUES_INCHANGEES');
    });

    test('la catégorie se choisit parmi les catégories de garantie existantes', () {
      for (final (k, _) in assCategoriesGarantie) {
        expect(controlerCaracteristiques(cibleCatalogueActe, {'categorieCascade': k}), isNull, reason: k);
      }
      expect(libelleCategorieCascade('analyse'), isNotEmpty);
    });

    test('analyse : une borne absente reste VIDE et se dit « à valider par le biologiste »', () {
      final r = nouvelleVersionCaracteristiques(
          fiches: const [],
          cible: cibleCatalogueAnalyse,
          code: 'L10',
          champs: {
            'paillasse': 'Hématologie',
            'reactifs': [
              {'produitId': 'PRD0121', 'quantiteParTest': '0,5'}
            ],
            'valeursReference': [
              {'variable': 'HB', 'sexe': 'F', 'ageMin': 18, 'basse': '', 'haute': ''},
            ],
          },
          dateEffet: '2026-12-07',
          auteur: 'a',
          motif: 'm',
          aujourdhui: auj);
      expect(r.refus, isNull);
      final l = ((r.fiche!['champs'] as Map)['valeursReference'] as List).first as Map<String, Object?>;
      expect(l['basse'], isNull);
      expect(l['haute'], isNull);
      expect(borneManquante(l), isTrue);
      expect(texteBorne(l['basse']), borneAValiderBiologiste);
      expect(((r.fiche!['champs'] as Map)['reactifs'] as List).first, {'produitId': 'PRD0121', 'quantiteParTest': 0.5});
    });

    test('analyse : refus des bornes inversées, des tranches qui se chevauchent, d’une quantité nulle', () {
      RefusCaracteristiques? c(Map<String, Object?> ch) => controlerCaracteristiques(cibleCatalogueAnalyse, ch);
      expect(c({
        'valeursReference': [
          {'variable': 'HB', 'basse': 12, 'haute': 10}
        ]
      })!.code, 'BORNES_INVERSEES');
      expect(c({
        'valeursReference': [
          {'variable': 'HB', 'sexe': 'M', 'ageMin': 0, 'ageMax': 10},
          {'variable': 'HB', 'sexe': 'M', 'ageMin': 5, 'ageMax': 18},
        ]
      })!.code, 'TRANCHES_CHEVAUCHANTES');
      expect(c({
        'valeursReference': [
          {'variable': 'HB', 'sexe': 'M', 'ageMin': 0, 'ageMax': 10},
          {'variable': 'HB', 'sexe': 'M', 'ageMin': 10},
          {'variable': 'HB', 'sexe': 'F', 'ageMin': 5},
        ]
      }), isNull);
      expect(c({
        'valeursReference': [
          {'variable': 'HB', 'ageMin': 10, 'ageMax': 5}
        ]
      })!.code, 'TRANCHE_INVALIDE');
      expect(c({
        'reactifs': [
          {'produitId': 'P', 'quantiteParTest': 0}
        ]
      })!.code, 'REACTIF_QUANTITE_INVALIDE');
    });

    test('la ligne qui s’applique : le sexe exact l’emporte sur « Tous », l’âge maximal est exclu', () {
      final lignes = [
        {'variable': 'HB', 'sexe': 'tous', 'ageMin': 0, 'ageMax': 18, 'basse': 11},
        {'variable': 'HB', 'sexe': 'F', 'ageMin': 18, 'basse': 12},
        {'variable': 'HB', 'sexe': 'M', 'ageMin': 18, 'basse': 13},
      ];
      expect(valeurReferencePour(lignes, variable: 'HB', sexe: 'F', ageAnnees: 30)!['basse'], 12);
      expect(valeurReferencePour(lignes, variable: 'HB', sexe: 'M', ageAnnees: 18)!['basse'], 13);
      expect(valeurReferencePour(lignes, variable: 'HB', sexe: 'M', ageAnnees: 17)!['basse'], 11);
      expect(valeurReferencePour(lignes, variable: 'GB', sexe: 'M', ageAnnees: 17), isNull);
      expect(texteTrancheAge(18, null), '18 ans et plus');
      expect(texteTrancheAge(null, null), 'tout âge');
    });
  });

  group('classement des notifications', () {
    test('module et niveau datés, ajoutés à l’historique ; vide = la source décide', () {
      expect(classementNotification(null, 'rupture', '2026-12-07'), isEmpty);
      expect(prioriteDuNiveau(''), isNull);
      final r = classerNotification(null, 'rupture', module: 'M6', niveau: 'bloquante', dateEffet: '2026-12-07', auteur: 'a');
      expect(r.refus, isNull);
      expect(classementNotification(r.historique, 'rupture', '2026-12-07')['niveau'], 'bloquante');
      expect(prioriteDuNiveau('bloquante'), 'critique');
      final r2 = classerNotification(r.historique, 'rupture', module: 'M6', niveau: 'info', dateEffet: '2026-12-09', auteur: 'a');
      expect((r2.historique!['rupture'] as List).length, 2, reason: 'ajout seul');
      expect(classementNotification(r2.historique, 'rupture', '2026-12-08')['niveau'], 'bloquante');
      expect(classerNotification(r.historique, 'rupture', module: 'M6', niveau: 'bloquante', dateEffet: '2026-12-08', auteur: 'a').refus!.code, 'CLASSEMENT_INCHANGE');
      expect(classerNotification(null, 'rupture', niveau: 'urgent', dateEffet: '2026-12-08', auteur: 'a').refus!.code, 'NIVEAU_INCONNU');
    });
  });

  group('historique des connexions', () {
    test('sessions, tentatives refusées et journal, sans doublon ni secret, le plus récent d’abord', () {
      final h = historiqueConnexions(identifiant: 'k.agent', sessions: [
        {'identifiant': 'k.agent', 'debut': '2026-12-07T08:00:10', 'poste': 'PC-ACCUEIL'},
        {'identifiant': 'autre', 'debut': '2026-12-07T09:00:00', 'poste': 'PC-X'},
      ], tentatives: [
        {'identifiant': 'k.agent', 'horodatage': '2026-12-07T07:59:00', 'poste': 'Écran de connexion', 'motif': 'MOT_DE_PASSE_ERRONE', 'motDePasse': 'secret'},
      ], audit: [
        {'action': 'Connexion', 'reference': 'k.agent', 'dateHeure': '2026-12-07T08:00:30', 'poste': 'PC-ACCUEIL'},
        {'action': 'Connexion refusée', 'reference': 'k.agent', 'dateHeure': '2026-12-06T10:00:00', 'poste': 'PC-CAISSE', 'apres': {'motif': 'rôle archivé'}},
      ]);
      expect(h.length, 3);
      expect(h.first.reussie, isTrue);
      expect(h.first.poste, 'PC-ACCUEIL');
      expect(h[1].reussie, isFalse);
      expect(h[2].motif, 'rôle archivé');
      expect(h.any((x) => x.motif.contains('secret')), isFalse);
    });
  });

  group('usage des modules', () {
    test('pièces créées par module sur la période', () {
      final audit = [
        {'action': 'Création', 'module': 'M8', 'dateHeure': '2026-12-05T10:00:00'},
        {'action': 'Création', 'module': 'M8', 'dateHeure': '2026-12-07T10:00:00'},
        {'action': 'Modification', 'module': 'M8', 'dateHeure': '2026-12-07T10:00:00'},
        {'action': 'Création', 'module': 'M6', 'dateHeure': '2026-11-01T10:00:00'},
      ];
      expect(piecesCreeesParModule(audit, du: '2026-12-01', au: '2026-12-07'), {'M8': 2});
      expect(debutDuJournal(audit), '2026-11-01');
    });
  });

  group('douchette', () {
    test('préfixe et suffixe retirés ; leur absence est un refus nommé', () {
      expect(lireDouchette('#ABC123\$', prefixe: '#', suffixe: '\$').code, 'ABC123');
      expect(lireDouchette('ABC123\r\n').code, 'ABC123');
      expect(lireDouchette('ABC123', prefixe: '#').refus!.code, 'PREFIXE_ABSENT');
      expect(lireDouchette('#ABC', prefixe: '#', suffixe: '*').refus!.code, 'SUFFIXE_ABSENT');
      expect(lireDouchette('##', prefixe: '#', suffixe: '#').refus!.code, 'LECTURE_VIDE');
    });
  });

  group('branchements', () {
    final caract = [
      nouvelleVersionCaracteristiques(
              fiches: const [],
              cible: cibleCatalogueAnalyse,
              code: 'L10',
              champs: {
                'valeursReference': [
                  {'variable': 'HB', 'sexe': 'F', 'ageMin': 18, 'basse': 12, 'haute': ''},
                ],
              },
              dateEffet: '2026-12-07',
              auteur: 'a',
              motif: 'm',
              aujourdhui: auj)
          .fiche!,
      nouvelleVersionCaracteristiques(
              fiches: const [], cible: cibleCatalogueActe, code: 'C01', champs: {'categorieCascade': 'chirurgie'}, dateEffet: '2026-12-10', auteur: 'a', motif: 'm', aujourdhui: auj)
          .fiche!,
    ];
    final hb = {'code': 'HB', 'type': 'numerique', 'min': 11, 'max': 16, 'regle': '11 - 16'};

    test('résultat : la borne réglée pour le sexe et l’âge remplace l’ancienne ; la borne vide garde l’ancienne et se dit à valider', () {
      final r = variableAuPatient(hb, caracteristiques: caract, analyseCode: 'L10', sexe: 'F', ageAnnees: 30, jour: '2026-12-07');
      expect(r.ajustee, isTrue);
      expect(r.aValider, isTrue);
      expect(r.variable['min'], 12);
      expect(r.variable['max'], 16, reason: 'borne haute non réglée : l’ancienne reste');
      expect(ecart(r.variable, 11.5), 'bas');
      expect(ecart(hb, 11.5), isNull, reason: 'l’ancienne borne ne l’aurait pas signalé');
      expect(libelleReference(r.variable), '12 - 16');
    });

    test('résultat : autre sexe, autre âge, autre analyse, date antérieure : l’ancienne référence reste intacte', () {
      for (final r in [
        variableAuPatient(hb, caracteristiques: caract, analyseCode: 'L10', sexe: 'M', ageAnnees: 30, jour: '2026-12-07'),
        variableAuPatient(hb, caracteristiques: caract, analyseCode: 'L10', sexe: 'F', ageAnnees: 10, jour: '2026-12-07'),
        variableAuPatient(hb, caracteristiques: caract, analyseCode: 'L99', sexe: 'F', ageAnnees: 30, jour: '2026-12-07'),
        variableAuPatient(hb, caracteristiques: caract, analyseCode: 'L10', sexe: 'F', ageAnnees: 30, jour: '2026-12-06'),
      ]) {
        expect(r.ajustee, isFalse);
        expect(identical(r.variable, hb) || r.variable == hb, isTrue);
      }
    });

    test('caisse : la catégorie réglée l’emporte à la date de la pièce ; sinon la déduction par le secteur reste', () {
      expect(categorieCascadeReglee(caract, 'C01', '2026-12-09'), isNull, reason: 'pas encore en vigueur');
      expect(categorieCascadeReglee(caract, 'C01', '2026-12-10'), 'chirurgie');
      final deduite = ligneSaisie(nature: 'acte', designation: 'Consultation générale', quantite: 1, prixUnitaire: 5000, secteur: 'Médecine générale');
      expect(deduite['categorie'], 'consultation');
      final reglee = ligneSaisie(
          nature: 'acte', designation: 'Consultation générale', quantite: 1, prixUnitaire: 5000, secteur: 'Médecine générale', categorieCascade: categorieCascadeReglee(caract, 'C01', '2026-12-10'));
      expect(reglee['categorie'], 'chirurgie');
      final sans = ligneSaisie(nature: 'acte', designation: 'Consultation générale', quantite: 1, prixUnitaire: 5000, secteur: 'Médecine générale', categorieCascade: null);
      expect(sans['categorie'], 'consultation');
    });
  });

  test('la nouvelle collection voyage avec la configuration de la mère', () {
    expect(cfbConfigurationMereVague2, contains(colCaracteristiquesCatalogue));
    expect(cfbLibellesCollections[colCaracteristiquesCatalogue], isNotNull);
  });
}
