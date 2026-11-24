// LOT 2 du module RH (Direction, 24/11/2026) : ligne de rémunération, validation, grille salariale réglable, prime d'ancienneté, frise de carrière et lecture du salaire par la paie.
// Les règles chiffrées sont rejouées depuis `test/vecteurs/rh_remuneration.json`, `rh_grille.json` et `rh_prime_anciennete.json`.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

typedef M = Map<String, Object?>;

M m(Object? x) => (x as Map).cast<String, Object?>();

LigneRemuneration ligne(M f) => LigneRemuneration.depuisFiche(f)!;

void verifier(ResultatRemuneration r, M attendu) {
  if (attendu['ok'] == true) {
    expect(r.refus, isNull, reason: '${r.refus?.toJson()}');
    final l = r.ligne!;
    if (attendu.containsKey('ancien')) expect(l.ancienMontant, attendu['ancien']);
    if (attendu.containsKey('taux')) expect(l.taux, attendu['taux']);
    if (attendu.containsKey('retroactive')) expect(l.retroactive, attendu['retroactive']);
    if (attendu.containsKey('statut')) expect(l.statut, attendu['statut']);
    if (attendu.containsKey('validateur')) expect(l.validateur, attendu['validateur']);
    if (attendu.containsKey('dateValidation')) expect(l.dateValidation, attendu['dateValidation']);
    if (attendu.containsKey('motifDecision')) expect(l.motifDecision, attendu['motifDecision']);
    if (attendu.containsKey('type')) expect(l.type, attendu['type']);
    if (attendu.containsKey('annuleLigneId')) expect(l.annuleLigneId, attendu['annuleLigneId']);
  } else {
    expect(r.refus, isNotNull, reason: 'un refus était attendu : ${attendu['code']}');
    expect(r.refus!.code, attendu['code']);
    expect(r.refus!.motif, isNotEmpty);
    expect(r.refus!.geste, isNotEmpty);
    if (attendu.containsKey('periode')) expect(r.refus!.extra['periode'], attendu['periode']);
  }
}

void main() {
  final vr = lireVecteurs('rh_remuneration');
  final lignes = [for (final f in liste(vr['lignes'])) ligne(f)];
  final auj = '${vr['aujourdhui']}';

  group('la ligne en vigueur : la dernière VALIDÉE dont la date d\'effet est atteinte', () {
    for (final c in liste(vr['enVigueur'])) {
      test('${c['nom']}', () {
        expect(ligneEnVigueur(lignes, '${c['agent']}', '${c['date']}')?.id, c['attendu']);
      });
    }
    test('l\'ordre du magasin n\'y change rien', () {
      final inverse = lignes.reversed.toList();
      for (final c in liste(vr['enVigueur'])) {
        expect(ligneEnVigueur(inverse, '${c['agent']}', '${c['date']}')?.id, c['attendu'], reason: '${c['nom']}');
      }
    });
    test('une augmentation est une nouvelle ligne : aucune ligne n\'est réécrite par la proposition', () {
      final avant = [for (final l in lignes) l.toFiche()];
      proposerRemuneration(
          id: 'N', agentId: 'A1', lignes: lignes, nouveauMontant: 180000, motif: 'merite', dateEffet: '2026-12-01', auteur: 'U1', peutProposer: true, aujourdhui: auj);
      expect([for (final l in lignes) l.toFiche()], avant);
    });
  });

  group('proposer', () {
    for (final c in liste(vr['proposer'])) {
      test('${c['nom']}', () {
        final e = m(c['entree']);
        verifier(
            proposerRemuneration(
              id: 'N1',
              agentId: '${e['agent']}',
              lignes: lignes,
              nouveauMontant: e['montant'] as num?,
              motif: e['motif'] as String?,
              dateEffet: e['dateEffet'] as String?,
              auteur: '${e['auteur']}',
              peutProposer: e['peutProposer'] == true,
              aujourdhui: auj,
              precision: e['precision'] as String?,
              dateEmbauche: e['dateEmbauche'] as String?,
              montantDossier: e['montantDossier'] as num?,
              dernierePeriodeValidee: e['dernierePeriodeValidee'] as String?,
            ),
            m(c['attendu']));
      });
    }
  });

  group('décider : un SECOND agent valide', () {
    for (final c in liste(vr['decider'])) {
      test('${c['nom']}', () {
        final e = m(c['entree']);
        verifier(
            deciderRemuneration(
              ligne: ligne(m(c['ligne'])),
              valider: e['valider'] == true,
              valideur: '${e['valideur']}',
              peutValider: e['peutValider'] == true,
              aujourdhui: auj,
              motif: e['motif'] as String?,
              dernierePeriodeValidee: e['dernierePeriodeValidee'] as String?,
            ),
            m(c['attendu']));
      });
    }
    test('la décision ne change que le statut : montant, date d\'effet et auteur sont conservés', () {
      final p = ligne({'id': 'P1', 'agentId': 'A1', 'dateEffet': '2026-11-01', 'motif': 'merite', 'nouveauMontant': 170000, 'auteur': 'U1', 'statut': 'proposee'});
      final r = deciderRemuneration(ligne: p, valider: true, valideur: 'U2', peutValider: true, aujourdhui: auj).ligne!;
      expect([r.id, r.agentId, r.dateEffet, r.nouveauMontant, r.auteur], [p.id, p.agentId, p.dateEffet, p.nouveauMontant, p.auteur]);
      expect(p.statut, 'proposee', reason: 'la ligne d\'origine n\'est pas modifiée en place');
    });
  });

  group('annuler : une NOUVELLE ligne d\'annulation datée et motivée (RG-14)', () {
    for (final c in liste(vr['annuler'])) {
      test('${c['nom']}', () {
        final e = m(c['entree']);
        verifier(
            proposerAnnulationRemuneration(
              id: 'ANN1',
              ligneId: '${e['ligne']}',
              lignes: lignes,
              motif: e['motif'] as String?,
              auteur: '${e['auteur']}',
              peutProposer: e['peutProposer'] == true,
              aujourdhui: auj,
              dernierePeriodeValidee: e['dernierePeriodeValidee'] as String?,
            ),
            m(c['attendu']));
      });
    }
    test('validée par un second agent, l\'annulation retire la ligne visée de la vigueur ; la ligne reste dans l\'historique', () {
      final ann = proposerAnnulationRemuneration(id: 'ANN1', ligneId: 'L4', lignes: lignes, motif: 'Erreur', auteur: 'U1', peutProposer: true, aujourdhui: auj).ligne!;
      final validee = deciderRemuneration(ligne: ann, valider: true, valideur: 'U2', peutValider: true, aujourdhui: auj).ligne!;
      final apres = [...lignes, validee];
      expect(ligneEnVigueur(apres, 'A1', '2026-10-01')?.id, 'L2');
      expect(statutEffectifRemuneration(apres.firstWhere((l) => l.id == 'L4'), apres), statutRemAnnulee);
      expect(historiqueRemunerationAgent(apres, 'A1').map((l) => l.id), containsAll(['L4', 'ANN1']));
    });
  });

  group('la fiche se relit sans perte', () {
    test('toFiche puis depuisFiche', () {
      for (final l in lignes) {
        final f = l.toFiche();
        expect(LigneRemuneration.depuisFiche(f)!.toFiche(), f);
      }
    });
    test('une fiche incomplète n\'est pas une ligne', () {
      expect(LigneRemuneration.depuisFiche({'id': 'X'}), isNull);
    });
  });

  group('rh_grille.json : la grille réglable, sans aucun montant en francs', () {
    final vg = lireVecteurs('rh_grille');
    final d = m(vg['structureParDefaut']);
    final g = grilleParDefaut();

    test('la structure par défaut est celle des vecteurs, « à valider », sans valeur de référence', () {
      expect(g.categories.length, d['nbCategories']);
      expect(g.categories.every((c) => c.echelons.length == d['nbEchelons']), isTrue);
      expect(g.dureeEchelonMois, d['dureeEchelonMois']);
      expect(g.valeurReference, isNull);
      expect(g.aValider, isTrue);
      for (final e in m(d['coefficients']).entries) {
        expect([for (final x in g.categorie(e.key)!.echelons) x.coefficient], [for (final x in e.value as List) x as num], reason: e.key);
      }
    });
    test('sans valeur de référence, TOUT est « non calculable » : jamais zéro, jamais un montant inventé', () {
      for (final c in g.categories) {
        for (final e in c.echelons) {
          final s = salaireDeGrille(g, c.code, e.rang);
          expect(s.calculable, isFalse);
          expect(s.montant, isNull);
          expect(s.motif, isNotEmpty);
        }
      }
      final feuille = feuilleCalculGrille(g);
      expect(feuille.length, 30);
      expect(feuille.every((r) => r['texte'] == 'non calculable' && r['calculable'] == false), isTrue);
    });
    test('la structure par défaut est cohérente', () => expect(controlerGrille(g), isEmpty));

    for (final c in liste(vg['salaires'])) {
      test('salaire : ${c['nom']}', () {
        final gr = GrilleSalariale(dateEffet: null, categories: g.categories, valeurReference: c['valeurReference'] as num?, uniteReference: '${c['unite']}');
        expect(salaireDeGrille(gr, '${c['categorie']}', c['echelon'] as int).montant, c['montant']);
      });
    }
    test('la feuille de calcul explique chaque ligne (formule et montant)', () {
      final gr = GrilleSalariale(dateEffet: null, categories: g.categories, valeurReference: 1000);
      final f = feuilleCalculGrille(gr);
      expect(f.first['texte'], '100000');
      expect(f.first['formule'], contains('valeur du point'));
      expect(f.every((r) => r['calculable'] == true), isTrue);
    });
    for (final c in liste(vg['passageEchelon'])) {
      test('passage d\'échelon : ${c['nom']}', () {
        final gr = GrilleSalariale(dateEffet: null, categories: g.categories, dureeEchelonMois: c['duree'] as int?);
        expect(echelonAtteint(gr, '${c['categorie']}', c['depart'] as int, '${c['dateDepart']}', '${c['dateRef']}'), c['attendu']);
      });
    }
    for (final c in liste(vg['controle'])) {
      test('contrôle : ${c['nom']}', () {
        final gr = c['grille'] == 'defaut' ? g : GrilleSalariale.depuisFiche(m(c['grille']));
        expect([for (final r in controlerGrille(gr)) r.code]..sort(), ([...(c['codes'] as List).cast<String>()]..sort()));
        for (final r in controlerGrille(gr)) {
          expect(r.motif, isNotEmpty);
          expect(r.geste, isNotEmpty);
        }
      });
    }
    test('versions datées : la plus récente atteinte, jamais une version archivée', () {
      final v = m(vg['versions']);
      for (final c in liste(v['cas'])) {
        expect(grilleEnVigueur(liste(v['fiches']), '${c['date']}')?.valeurReference, c['valeurReference'], reason: '${c['date']}');
      }
      expect(grilleEnVigueur(const [], '2026-01-01'), isNull);
    });
    test('toFiche puis depuisFiche', () {
      final f = g.toFiche();
      expect(GrilleSalariale.depuisFiche(f).toFiche(), f);
    });
  });

  group('rh_prime_anciennete.json : paramètres réglables', () {
    final vp = lireVecteurs('rh_prime_anciennete');
    ParametresPrimeAnciennete params(Object? p) => p == 'graine' ? ParametresPrimeAnciennete.graine : ParametresPrimeAnciennete.depuisFiche(m(p));

    test('la graine est celle de la maquette, « à valider », sans plafond ni congé', () {
      final gr = m(vp['graine']);
      expect(ParametresPrimeAnciennete.graine.tauxParAnPct, gr['tauxParAnPct']);
      expect(ParametresPrimeAnciennete.graine.seuilAns, gr['seuilAns']);
      expect(ParametresPrimeAnciennete.graine.plafondPct, isNull);
      expect(ParametresPrimeAnciennete.graine.paliersConges, isEmpty);
      expect(ParametresPrimeAnciennete.graine.aValider, isTrue);
    });
    for (final c in liste(vp['prime'])) {
      test('prime : ${c['nom']}', () {
        final r = primeAnciennete(c['salaire'] as num?, c['ans'] as int, params(c['params']));
        expect(r.montant, c['montant']);
        expect(r.calculable, c['calculable']);
        if (c.containsKey('plafonnee')) expect(r.plafonnee, c['plafonnee']);
        if (!r.calculable) expect(r.motif, isNotEmpty);
      });
    }
    test('sans plafond, la prime est IDENTIQUE à celle du moteur de paie (une seule règle)', () {
      final p = m(vp['paritePaie']);
      for (final s in (p['salaires'] as List).cast<num>()) {
        for (final a in (p['annees'] as List).cast<int>()) {
          expect(primeAnciennete(s, a, ParametresPrimeAnciennete.graine).montant, paiPrimeAnciennete(s, a), reason: 'salaire $s, $a ans');
        }
      }
    });
    test('la date de référence passe par la formule d\'ancienneté injectée (point de jonction avec le lot 1)', () {
      final r = primeAncienneteALaDate(
          salaireBase: 100000, dateEmbauche: '2016-01-01', dateRef: '2026-01-01', parametres: ParametresPrimeAnciennete.graine, anciennete: (e, ref) => int.parse(ref.substring(0, 4)) - int.parse(e.substring(0, 4)));
      expect(r.montant, 20000);
    });
    for (final c in liste(vp['conges'])) {
      test('congés : ${c['nom']}', () {
        final pr = ParametresPrimeAnciennete(paliersConges: [for (final x in liste(c['paliers'])) PalierCongeAnciennete(x['ans'] as int, x['jours'] as num)]);
        expect(congesAnciennete(c['ans'] as int, pr), c['jours']);
      });
    }
    test('versions datées', () {
      final v = m(vp['versions']);
      for (final c in liste(v['cas'])) {
        final p = parametresPrimeAncienneteALaDate(liste(v['fiches']), '${c['date']}');
        expect([p.tauxParAnPct, p.seuilAns], [c['tauxParAnPct'], c['seuilAns']], reason: '${c['date']}');
      }
    });
    test('toFiche puis depuisFiche', () {
      final f = ParametresPrimeAnciennete.graine.toFiche();
      expect(ParametresPrimeAnciennete.depuisFiche(f).toFiche(), f);
    });
  });

  group('la frise de carrière', () {
    final evals = [
      {'employeId': 'A1', 'periode': 'Octobre 2025', 'prelevementPct': 0},
      {'employeId': 'A1', 'periode': 'Novembre 2025', 'prelevementPct': 5},
      {'employeId': 'A2', 'periode': 'Octobre 2025', 'prelevementPct': 0},
    ];
    List<EvenementCarriere> frise(bool droit) => friseCarriere(
          agentId: 'A1',
          peutVoirRemuneration: droit,
          affectations: const [
            AffectationCarriere(posteLibelle: 'Infirmier', debut: '2025-01-01', fin: '2026-05-31'),
            AffectationCarriere(posteLibelle: 'Surveillant', debut: '2026-06-01'),
          ],
          lignes: lignes,
          evaluations: evals,
          formations: [
            {'agentId': 'A1', 'dateDebut': '2025-06-10', 'libelle': 'Urgences'}
          ],
          missions: [
            {'agentId': 'A1', 'dateDepart': '2026-03-02', 'objet': 'Atelier'},
            {'agentId': 'A2', 'dateDepart': '2026-03-02', 'objet': 'Autre agent'}
          ],
        );

    test('chronologique, sans les lignes proposées, refusées ni annulées', () {
      final f = frise(true);
      final dates = [for (final e in f) e.date];
      expect([...dates]..sort(), dates);
      final remu = f.where((e) => e.type == evtRemuneration || e.type == evtPromotion).toList();
      expect([for (final e in remu) e.date], ['2025-01-01', '2026-01-01', '2026-09-01']);
      expect(remu.last.type, evtPromotion);
      expect(f.where((e) => e.libelle.contains('Autre agent')), isEmpty);
    });
    test('toutes les sources y sont : affectations, fin d\'affectation, évaluations, retenue, formation, mission', () {
      final types = frise(true).map((e) => e.type).toSet();
      expect(types, containsAll([evtAffectation, evtFinAffectation, evtRemuneration, evtPromotion, evtEvaluation, evtSanction, evtFormation, evtMission]));
    });
    test('avec le droit de consultation, le montant et le taux sont lus', () {
      final e = frise(true).firstWhere((e) => e.type == evtPromotion);
      expect(e.montant, 160000);
      expect(e.montantMasque, isFalse);
      expect(e.detail, contains('33.33'));
    });
    test('SANS le droit : montant masqué, ni montant ni taux dans le détail (RG-13)', () {
      for (final e in frise(false)) {
        expect(e.montant, isNull, reason: e.libelle);
        if (e.type == evtRemuneration || e.type == evtPromotion) expect(e.montantMasque, isTrue);
        // La retenue d'une évaluation est un pourcentage de sanction, pas la rémunération : seuls les événements de rémunération ne citent ni taux ni montant.
        if (e.type == evtRemuneration || e.type == evtPromotion) expect(e.detail, isNot(contains('%')), reason: e.libelle);
      }
    });
  });

  group('la paie lit la ligne VALIDÉE en vigueur à la date de la période (jamais l\'horloge)', () {
    final agent = <String, Object?>{
      'id': 'A1',
      'matricule': '001',
      'nomComplet': 'AGENT Test',
      'fonction': 'medecin',
      'salaireBase': 90000,
      'dateEmbauche': '2024-03-01',
      'statut': 'actif'
    };
    final fiches = [for (final l in lignes) l.toFiche()];
    PaiCalcul calc(int annee, int mois, {List<M>? l, DateTime? horloge}) =>
        paiCalculer(agent, annee, mois, PaiEntrees(lignesRemuneration: l ?? fiches), horloge ?? DateTime(2026, 11, 16, 10));

    test('janvier 2026 : L2 (120 000), source ligne validée', () {
      final c = calc(2026, 0);
      expect(c.salaireBase, 120000);
      expect(c.salaireSource, 'ligne_validee');
      expect(c.salaireLigneId, 'L2');
      expect(c.salaireNonValide, isFalse);
    });
    test('septembre 2026 : L4 (160 000) ; octobre : toujours L4 ; décembre : L5 est annulée, L4', () {
      expect(calc(2026, 8).salaireBase, 160000);
      expect(calc(2026, 9).salaireBase, 160000);
      expect(calc(2026, 11).salaireBase, 160000);
    });
    test('juillet 2026 : la ligne proposée L3 n\'est pas lue', () => expect(calc(2026, 6).salaireBase, 120000));
    test('l\'horloge n\'y change rien : la même période, deux « aujourd\'hui »', () {
      expect(calc(2026, 0, horloge: DateTime(2026, 1, 5)).salaireBase, calc(2026, 0, horloge: DateTime(2030, 1, 5)).salaireBase);
    });
    test('REPLI : aucune ligne validée à cette date → le salaire du dossier, signalé « non validé »', () {
      final c = calc(2024, 5);
      expect(c.salaireBase, 90000);
      expect(c.salaireSource, 'dossier_non_valide');
      expect(c.salaireNonValide, isTrue);
      expect(c.salaireLigneId, isNull);
    });
    test('sans aucune ligne : résultat identique à celui d\'avant le lot (non-régression)', () {
      final avant = paiCalculer(agent, 2026, 9, PaiEntrees(), DateTime(2026, 11, 16, 10));
      final c = calc(2026, 9, l: const []);
      expect(c.salaireBase, avant.salaireBase);
      expect(c.brut, avant.brut);
      expect(c.net, avant.net);
      expect(c.salaireSource, 'dossier_non_valide');
    });
    test('une ligne archivée est ignorée', () {
      final c = calc(2026, 0, l: [for (final f in fiches) {...f, 'statut': 'archive'}]);
      expect(c.salaireSource, 'dossier_non_valide');
    });
    test('le brut suit le salaire de la ligne', () {
      final c = calc(2026, 8);
      expect(c.brut, c.salaireBase + c.primeAnciennete + c.totalPrimes + c.heuresSupMontant);
    });
  });

  group('le classeur d\'import de la grille', () {
    final j = jeuGrilleSalariale;
    List<List<Object?>> fich(List<Map<String, Object?>> ls) => [
          [for (final c in j.colonnes) c.label],
          for (final l in ls) [for (final c in j.colonnes) l[c.cle] ?? ''],
        ];
    PortImportMemoire port([List<M> versions = const []]) => PortImportMemoire({collectionGrillesSalariales: versions}, jourFixe: '2026-11-24');
    final bon = [
      {'categorie': 'C1', 'libelleCategorie': 'Appui', 'echelon': 1, 'coefficient': 100, 'dateEffet': '2027-01-01', 'dureeEchelonMois': 24},
      {'categorie': 'C1', 'libelleCategorie': 'Appui', 'echelon': 2, 'coefficient': 103, 'dateEffet': '2027-01-01'},
      {'categorie': 'C2', 'libelleCategorie': 'Exécution', 'echelon': 1, 'coefficient': 125, 'dateEffet': '2027-01-01'},
    ];

    test('jeu restreint : ses lignes (rémunération) ne voyagent jamais dans une demande', () => expect(j.restreint, isTrue));
    test('un fichier correct écrit UNE version datée, reprend la valeur de référence en vigueur et reste « à valider »', () {
      final p = port([
        {'id': 'G0', 'dateEffet': null, 'valeurReference': 1000, 'uniteReference': 'point', 'categories': <Object?>[], 'statut': 'actif'}
      ]);
      final a = analyserLignes(j, fich(bon), 'grille.xlsx', p);
      expect(a.accepte, isTrue, reason: '${a.problemes.map((x) => x.versJson())}');
      appliquer(j, a, p);
      final v = p.actives(collectionGrillesSalariales).where((x) => x['dateEffet'] == '2027-01-01').single;
      expect(v['valeurReference'], 1000);
      expect(v['dureeEchelonMois'], 24);
      expect(v['aValider'], isTrue);
      final g = GrilleSalariale.depuisFiche(v);
      expect(g.categories.length, 2);
      expect(controlerGrille(g), isEmpty);
      expect(p.actives(collectionGrillesSalariales).length, 2, reason: 'la version précédente reste écrite');
    });
    test('sans version précédente, la valeur de référence reste VIDE (jamais inventée)', () {
      final p = port();
      final a = analyserLignes(j, fich(bon), 'grille.xlsx', p);
      appliquer(j, a, p);
      expect(p.actives(collectionGrillesSalariales).single['valeurReference'], isNull);
    });
    test('deux dates d\'effet dans un fichier : refus nommé', () {
      final a = analyserLignes(j, fich([...bon.take(2), {...bon[2], 'dateEffet': '2027-06-01'}]), 'g.xlsx', port());
      expect(a.accepte, isFalse);
      expect(a.problemes.map((x) => x.code), contains('DATES_DIFFERENTES'));
    });
    test('une date d\'effet déjà tenue : refus nommé', () {
      final p = port([
        {'id': 'G1', 'dateEffet': '2027-01-01', 'categories': <Object?>[], 'statut': 'actif'}
      ]);
      expect(analyserLignes(j, fich(bon), 'g.xlsx', p).problemes.map((x) => x.code), contains('VERSION_DEJA_TENUE'));
    });
    test('échelon avec un trou, ou coefficient qui baisse : refus nommés', () {
      final trou = analyserLignes(j, fich([bon[0], {...bon[1], 'echelon': 3}]), 'g.xlsx', port());
      expect(trou.problemes.map((x) => x.code), contains('ECHELONS_NON_CONSECUTIFS'));
      final baisse = analyserLignes(j, fich([bon[0], {...bon[1], 'coefficient': 90}]), 'g.xlsx', port());
      expect(baisse.problemes.map((x) => x.code), contains('COEFFICIENT_DECROISSANT'));
    });
  });

  group('aucune valeur de clinique : les gestes sont référencés par leur identifiant littéral (lot 1)', () {
    test('identifiants des trois gestes', () {
      expect(gesteRemunerationProposer, 'rh_proposer_remuneration');
      expect(gesteRemunerationValider, 'rh_valider_remuneration');
      expect(gesteRemunerationConsulter, 'rh_consulter_remuneration');
    });
  });
}
