// Rapports de satisfaction pour la Direction, modération des commentaires, appréciation du personnel (23/11/2026, décision AV).
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

final enquete = <String, Object?>{
  'id': 'ENQ1',
  'reference': 'ENQ-SAT',
  'titre': 'Satisfaction des patients',
  'questions': [
    {'code': 'Q_ACCUEIL', 'libelle': 'Qualité de l’accueil', 'type': 'note'},
    {'code': 'Q_SOINS', 'libelle': 'Qualité des soins', 'type': 'note'},
    {'code': 'Q_RECO', 'libelle': 'Recommanderiez-vous la clinique ?', 'type': 'choix', 'options': ['Oui, sans hésiter', 'Plutôt oui', 'Plutôt non', 'Non']},
    {'code': 'Q_LIBRE', 'libelle': 'Ce que nous pourrions améliorer', 'type': 'texte'},
  ],
};

final points = qualPointsCollecte(null);

Map<String, Object?> rep(String id, String date, String? point, String accueil, String soins, String reco, {String? libre, Map<String, Object?>? moderation}) => {
      'id': id,
      'enqueteId': 'ENQ1',
      'date': date,
      'statut': 'actif',
      'reponses': {
        if (point != null) qualCodePoint: point,
        'Q_ACCUEIL': accueil,
        'Q_SOINS': soins,
        'Q_RECO': reco,
        if (libre != null) 'Q_LIBRE': libre,
      },
      if (moderation != null) 'moderation': moderation,
    };

Map<String, Object?> pub(String par) => {'Q_LIBRE': {'etat': 'publie', 'motif': null, 'par': par, 'le': '2026-11-20'}};

void main() {
  group('les points de collecte lus par l\'écran de collecte', () {
    test('la question du point est ajoutée au questionnaire des patients, ses choix sont les libellés des points en vigueur', () {
      final q = qualQuestionsAvecPoints(enquete, points);
      expect(q.first['code'], qualCodePoint);
      expect(q.first['options'], ['Accueil', 'Consultation', 'Laboratoire', 'Pharmacie', 'Maternité', 'Hospitalisation', 'Sortie']);
      expect(q.length, 5);
      final champs = qualChampsDepuisModele(q);
      expect(champs.first.options.length, 7);
      expect(champs.first.requis, isFalse, reason: 'le point est facultatif : sans réponse, « point non précisé »');
      expect(champs[1].requis, isTrue);
    });

    test('un point réglé en base remplace les sept ; un service rattaché se lit ; une enquête d\'une autre portée reste telle quelle', () {
      final p = qualPointsCollecte('accueil:Accueil;bloc:Bloc opératoire:Chirurgie');
      expect(qualQuestionsAvecPoints(enquete, p).first['options'], ['Accueil', 'Bloc opératoire']);
      expect(p[1].serviceLu, 'Chirurgie');
      expect(p[0].serviceLu, 'Accueil');
      expect(qualQuestionsAvecPoints({...enquete, 'reference': 'ENQ-AUTRE'}, p).length, 4);
      expect(qualQuestionsAvecPoints({...enquete, 'portee': 'personnel'}, p).length, 4);
    });

    test('la publication en ligne porte la question du point ; la réponse en ligne la retient (un point hors liste est écarté)', () {
      final jeton = {'id': 'J1', 'enqueteId': 'ENQ1', 'expireLe': '2026-12-31', 'jeton': 'abc'};
      final pubn = qualPublicationEnLigne(jeton: jeton, enquete: enquete, jetonHash: 'h' * 64, clinique: 'C', clePublique: 'k' * 43, kid: '0123456789abcdef', points: points);
      expect((pubn['champs'] as List).first['nom'], qualCodePoint);
      final r = qualReponseEnLigne(enquete: enquete, jeton: jeton, reponses: {qualCodePoint: 'Pharmacie', 'Q_ACCUEIL': '5'}, recueLe: '2026-11-17', points: points)!;
      expect((r['reponses'] as Map)[qualCodePoint], 'Pharmacie');
      final r2 = qualReponseEnLigne(enquete: enquete, jeton: jeton, reponses: {qualCodePoint: 'Cave', 'Q_ACCUEIL': '5'}, recueLe: '2026-11-17', points: points)!;
      expect((r2['reponses'] as Map).containsKey(qualCodePoint), isFalse);
    });

    test('sans lecture des points (ancienne forme), la publication et la relève restent celles d\'avant', () {
      final jeton = {'id': 'J1', 'enqueteId': 'ENQ1', 'expireLe': '2026-12-31', 'jeton': 'abc'};
      final p = qualPublicationEnLigne(jeton: jeton, enquete: enquete, jetonHash: 'h' * 64, clinique: 'C', clePublique: 'k' * 43, kid: '0123456789abcdef');
      expect((p['champs'] as List).length, 4);
    });
  });

  group('modération', () {
    final r1 = rep('R1', '2026-11-10', 'Accueil', '5', '5', 'Oui, sans hésiter', libre: 'Appelez-moi au +229 97 00 11 22 : trop d’attente');
    test('un commentaire naît « à modérer » ; la file le liste', () {
      final tous = qualCommentairesLibres(enquete, [r1], points: points);
      expect(tous.single.etat, modAModerer);
      expect(tous.single.point?.id, 'accueil');
      expect(qualFileModeration(tous).length, 1);
      expect(qualFileModeration(tous, etat: modPublie), isEmpty);
    });

    test('publier ; masquer exige un motif ; le geste réservé est exigé ; refus nommés', () {
      final ok = qualModerer(role: 'direction', reponse: r1, code: 'Q_LIBRE', decision: modPublie, auteur: 'Dir', date: '2026-11-20');
      expect(ok.refus, isNull);
      expect(((ok.patch!['moderation'] as Map)['Q_LIBRE'] as Map)['etat'], modPublie);
      expect(qualModerer(role: 'direction', reponse: r1, code: 'Q_LIBRE', decision: modMasque, auteur: 'Dir', date: '2026-11-20').refus?.code, 'MOTIF_MASQUAGE_OBLIGATOIRE');
      expect(qualModerer(role: 'direction', reponse: r1, code: 'Q_LIBRE', decision: modMasque, motif: ' ', auteur: 'Dir', date: '2026-11-20').refus?.code, 'MOTIF_MASQUAGE_OBLIGATOIRE');
      final non = qualModerer(role: 'caissier', reponse: r1, code: 'Q_LIBRE', decision: modPublie, auteur: 'X', date: '2026-11-20');
      expect(non.refus?.code, 'MODERATION_RESERVEE');
      expect(non.refus!.motif, contains('Modérer les commentaires de satisfaction'));
      expect(qualModerer(role: 'direction', reponse: r1, code: 'Q_LIBRE', decision: 'autre', auteur: 'D', date: '2026-11-20').refus?.code, 'DECISION_INCONNUE');
      expect(qualModerer(role: 'direction', reponse: null, code: 'Q_LIBRE', decision: modPublie, auteur: 'D', date: '2026-11-20').refus?.code, 'COMMENTAIRE_INCONNU');
      expect(qualModerer(role: 'direction', reponse: r1, code: 'Q_AUTRE', decision: modPublie, auteur: 'D', date: '2026-11-20').refus?.code, 'COMMENTAIRE_INCONNU');
    });

    test('une décision nouvelle garde l\'historique de la précédente ; une fiche de rôle accorde le geste', () {
      final publie = {...r1, 'moderation': pub('Dir')};
      final m = qualModerer(role: 'direction', reponse: publie, code: 'Q_LIBRE', decision: modMasque, motif: 'Donnée nominative', auteur: 'Dir', date: '2026-11-21');
      final fiche = (m.patch!['moderation'] as Map)['Q_LIBRE'] as Map;
      expect(fiche['etat'], modMasque);
      expect(fiche['motif'], 'Donnée nominative');
      expect((fiche['historique'] as List).single['etat'], modPublie);
      final accorde = DroitsGestes(fiches: [
        {'id': 'rbac-caissier', 'role': 'caissier', 'droitsGestes': {gesteQualiteModerer: true}}
      ]);
      expect(qualModerer(role: 'caissier', reponse: r1, code: 'Q_LIBRE', decision: modPublie, auteur: 'C', date: '2026-11-21', gestes: accorde).refus, isNull);
    });

    test('seul un commentaire PUBLIÉ paraît : ni à modérer, ni masqué ; les coordonnées sont masquées', () {
      final a = rep('R1', '2026-11-10', 'Accueil', '5', '5', 'Oui', libre: 'Très bien, appelez le 97 00 11 22 ou a.b@exemple.org');
      final b = rep('R2', '2026-11-11', 'Accueil', '2', '2', 'Non', libre: 'Secret à modérer');
      final c = rep('R3', '2026-11-12', 'Accueil', '2', '2', 'Non', libre: 'Masqué par la Direction', moderation: {'Q_LIBRE': {'etat': modMasque, 'motif': 'Injure'}});
      final d = {...a, 'moderation': pub('Dir')};
      final tous = qualCommentairesLibres(enquete, [d, b, c], points: points);
      final publies = qualCommentairesPublies(tous);
      expect(publies.length, 1);
      expect(publies.single.texte, 'Très bien, appelez le [numéro masqué] ou [adresse masquée]');
      final rapport = qualRapportDirection(enquete: enquete, reponses: [d, b, c], points: points, themes: qualThemes(null));
      final tout = rapport.commentaires.map((x) => x.texte).join(' ');
      expect(tout, isNot(contains('Secret')));
      expect(tout, isNot(contains('Masqué par')));
      expect([rapport.aModerer, rapport.masques], [1, 1], reason: 'des nombres, jamais le texte');
    });
  });

  group('rapport de la Direction', () {
    final reps = [
      rep('R1', '2026-11-02', 'Accueil', '5', '4', 'Oui, sans hésiter', libre: 'Trop d’attente à l’accueil', moderation: pub('D')),
      rep('R2', '2026-11-03', 'Accueil', '2', '3', 'Plutôt non', libre: 'Attente très longue, factures chères', moderation: pub('D')),
      rep('R3', '2026-11-10', 'Pharmacie', '4', '5', 'Plutôt oui', libre: 'Médicament en rupture', moderation: pub('D')),
      rep('R4', '2026-11-17', null, '3', '3', 'Non'),
      rep('R5', '2026-12-01', 'Sortie', '5', '5', 'Oui', libre: 'Non modéré : attente'),
    ];
    final r = qualRapportDirection(enquete: enquete, reponses: reps, points: points, themes: qualThemes(null));

    test('taux de l\'ensemble : satisfaction (notes 4 ou 5), recommandation, réponse non calculable', () {
      expect(r.global.reponses, 5);
      expect(r.global.notesValides, 10);
      expect(r.global.notesSatisfaites, 6);
      expect(r.global.tauxSatisfaction, pourcent(60));
      expect(r.global.recommandent, 3);
      expect(r.global.recommandation, pourcent(60));
      expect(r.tauxReponse, 'Non calculable');
    });

    test('par point : les sept points sont présents (même sans réponse), plus « non précisé » ; « Non calculable » sans note valide', () {
      expect(r.parPoint.map((l) => l.id), [...points.map((p) => p.id), qualPointNonPrecise]);
      final accueil = r.parPoint.firstWhere((l) => l.id == 'accueil');
      expect([accueil.reponses, accueil.notesValides, accueil.notesSatisfaites], [2, 4, 2]);
      expect(r.parPoint.firstWhere((l) => l.id == 'laboratoire').tauxSatisfaction, 'Non calculable');
      expect(r.parPoint.last.reponses, 1);
    });

    test('par service : un point rattaché à un service se regroupe avec les autres', () {
      final p = qualPointsCollecte('accueil:Accueil:Accueil et caisse;sortie:Sortie:Accueil et caisse;pharmacie:Pharmacie');
      final rs = qualRapportDirection(enquete: enquete, reponses: reps, points: p, themes: qualThemes(null));
      expect(rs.parService.map((l) => l.id), ['Accueil et caisse', 'Pharmacie', qualPointNonPrecise]);
      expect(rs.parService.first.reponses, 3);
    });

    test('tendance par mois et par semaine ISO, sur la période demandée', () {
      expect(r.tendance.map((l) => l.id), ['2026-11', '2026-12']);
      expect(r.tendance.first.libelle, 'Novembre 2026');
      final s = qualRapportDirection(enquete: enquete, reponses: reps, points: points, themes: const [], granularite: 'semaine');
      expect(s.tendance.map((l) => l.id), ['2026-S45', '2026-S46', '2026-S47', '2026-S49']);
      expect(qualClePeriode('2026-01-01', 'semaine'), '2026-S01');
      expect(qualClePeriode('2027-01-03', 'semaine'), '2026-S53');
      final borne = qualRapportDirection(enquete: enquete, reponses: reps, points: points, themes: const [], du: '2026-11-01', au: '2026-11-30');
      expect(borne.global.reponses, 4);
      expect(borne.tendance.length, 1);
    });

    test('thèmes : classés par mots-clés du référentiel, sur les seuls commentaires publiés', () {
      final t = {for (final x in r.themes) x.id: x.nombre};
      expect(t['attente'], 2, reason: 'le commentaire non modéré ne compte pas');
      expect(t['cout'], 1);
      expect(t['medicaments'], 1);
      expect(r.themes.first.id, 'attente');
      expect(qualThemes('x:Un:mot').single.libelle, 'Un');
      expect(qualThemes('illisible').length, 8, reason: 'retour à la liste d\'attente');
    });

    test('les commentaires du rapport sont les publiés seulement', () {
      expect(r.commentaires.length, 3);
      expect(r.aModerer, 1);
    });
  });

  group('appréciation du personnel : petit effectif', () {
    final cats = qualCategoriesPersonnel(null);
    final modele = {...qualModeleAppreciationPersonnel([for (final c in cats) c.libelle], qualQuestionsPersonnel(null), aujourdhui: '2026-11-23'), 'id': 'ENQP'};
    Map<String, Object?> r(int i, String cat, String note) => {
          'id': 'P$i',
          'enqueteId': 'ENQP',
          'date': '2026-11-10',
          'reponses': {qualCodeCategorie: cat, 'Q_COURTOISIE': note, 'Q_DISPONIBILITE': note, 'Q_EXPLICATIONS': note, 'Q_CONFIDENTIALITE': note},
        };
    test('le modèle est une collecte distincte, sans question libre', () {
      expect(qualPorteeEnquete(modele), 'personnel');
      expect([for (final q in modele['questions'] as List) (q as Map)['type']], isNot(contains('texte')));
      expect(modele['aValider'], isTrue);
      expect(qualEnqueteSatisfaction([modele, enquete])!['reference'], 'ENQ-SAT');
      expect(qualEnqueteSatisfaction([modele]), isNull);
    });
    test('l\'effectif minimal ne descend jamais sous 5', () {
      expect(qualEffectifMinimal(2), 5);
      expect(qualEffectifMinimal('x'), 5);
      expect(qualEffectifMinimal(8), 8);
      final d = definitionDeParametre(qualCleEffectifMinimal)!;
      expect([d.min, d.max, d.bornesStrictes], [5, 100, isTrue]);
    });
    test('une catégorie de moins de N réponses n\'est jamais détaillée ; le total qui la trahirait n\'est pas donné', () {
      final reps = [for (var i = 0; i < 6; i++) r(i, 'Médecins', '5'), for (var i = 10; i < 13; i++) r(i, 'Laboratoire', '1')];
      final a = qualAppreciationPersonnel(enquete: modele, reponses: reps, categories: cats, effectifMinimal: 3);
      expect(a.effectifMinimal, 5, reason: 'le réglage 3 est relevé au plancher');
      expect(a.lignes.map((l) => l.id), ['medecins']);
      expect(a.lignes.single.reponses, 6);
      expect(a.lignes.single.tauxSatisfaction, pourcent(100));
      expect(a.supprimees, 1);
      expect(a.total, isNull, reason: 'total 9 moins 6 retrouverait l\'effectif du laboratoire');
      expect(a.regle, contains('PETIT_EFFECTIF'));
    });
    test('les catégories masquées dont la somme atteint le minimum sont regroupées ; sans masquée, le total est donné', () {
      final reps = [for (var i = 0; i < 5; i++) r(i, 'Médecins', '4'), for (var i = 10; i < 13; i++) r(i, 'Laboratoire', '2'), for (var i = 20; i < 23; i++) r(i, 'Pharmacie', '2')];
      final a = qualAppreciationPersonnel(enquete: modele, reponses: reps, categories: cats, effectifMinimal: 5);
      expect(a.lignes.map((l) => l.id), ['medecins', 'autres']);
      expect(a.lignes.last.reponses, 6);
      expect(a.total, 11);
      final tous = qualAppreciationPersonnel(enquete: modele, reponses: [for (var i = 0; i < 5; i++) r(i, 'Médecins', '4')], categories: cats, effectifMinimal: 5);
      expect(tous.total, 5);
      expect(tous.supprimees, 0);
    });
  });

  test('les trois réglages de la collecte sont déclarés en base avec une source marquée à valider', () {
    for (final c in [qualClePointsCollecte, qualCleThemesCommentaires, qualCleCategoriesPersonnel]) {
      final d = definitionDeParametre(c)!;
      expect(d.branche, isTrue, reason: c);
    }
    expect(definitionDeParametre(qualCleThemesCommentaires)!.source, contains('valider'));
    expect(gesteReserve(gesteQualiteModerer), isNotNull);
    expect(gesteReserve(gesteRhExporterPointagePaie), isNotNull);
  });
}
