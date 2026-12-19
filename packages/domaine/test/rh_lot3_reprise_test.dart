// MODULE RH, lot 3 (Direction, 24/11/2026) : migration n° 3 (reprise du dossier), poste affiché lu des affectations, organigramme des postes, gardes des collections.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

final t0 = DateTime.utc(2026, 11, 24, 8);
DateTime d(String s) => DateTime.parse('${s}T00:00:00Z');

Map<String, Object?> agent(String id, {String poste = '', String? embauche = '2020-03-01', Object? salaire = 150000, String nom = '', String statut = 'actif', bool fictif = false, bool provisoire = false}) => {
      'id': id,
      'nomComplet': nom.isEmpty ? 'AGENT $id' : nom,
      'poste': poste,
      'service': 'Soins',
      if (embauche != null) 'dateEmbauche': embauche,
      'salaireBase': salaire,
      'statut': statut,
      if (fictif) 'fictif': true,
      if (provisoire) 'salaireProvisoire': true,
    };

final postes = <Map<String, Object?>>[
  {'id': 'PST01', 'poste': 'Infirmier', 'effectif': 2, 'statut': 'actif'},
  {'id': 'PST02', 'poste': 'Directeur Général/ Médecin chef', 'effectif': 1, 'statut': 'actif', 'titulaire': 'KOFFI Ama'},
  {'id': 'PST03', 'poste': 'Comptable', 'effectif': 1, 'statut': 'actif', 'service': 'Comptabilité'},
  {'id': 'PST04', 'poste': 'Ancien poste', 'effectif': 1, 'statut': 'archive'},
];

ContenuDonnees magasinV2({List<Map<String, Object?>>? personnel, bool avecPostes = true}) => ContenuDonnees({
      'personnel': personnel ??
          [
            agent('E1', poste: 'infirmier'),
            agent('E2', poste: 'Directeur', nom: 'KOFFI Ama'),
            agent('E3', poste: 'Plombier'),
            agent('E4', poste: 'Comptable', embauche: null),
            agent('E5', poste: 'Infirmier', salaire: null),
            agent('E6', poste: 'Infirmier', statut: 'archive'),
            agent('E7', poste: 'Infirmier', fictif: true, provisoire: true),
          ],
      if (avecPostes) 'postes': postes,
      'patients': [{'id': 'P1'}],
    }, {'schema': 2});

void main() {
  group('migration n° 3 : reprise du dossier du personnel', () {
    test('un magasin v2 peuplé : première affectation principale et première ligne validée par agent reconnu, rien d’inventé', () {
      final r = migrerDonnees(magasinV2(), horloge: () => t0);
      expect(r.schemaAvant, 2);
      expect(r.schemaApres, 3);
      final aff = r.modifiees[colAffectations]!;
      expect({for (final a in aff) a['agentId']}, {'E1', 'E2', 'E5', 'E7'}, reason: 'E3 (poste inconnu), E4 (sans embauche), E6 (archivé) : aucune affectation');
      final e1 = aff.firstWhere((a) => a['agentId'] == 'E1');
      expect(e1['id'], idRepriseAffectation('E1'));
      expect(e1['posteId'], 'PST01');
      expect(e1['type'], 'principale');
      expect(e1['debut'], '2020-03-01');
      expect(e1['motif'], motifRepriseDossier);
      expect(e1['auteur'], auteurReprise);
      expect(e1.containsValue(null), isFalse);
      expect(aff.firstWhere((a) => a['agentId'] == 'E2')['posteId'], 'PST02', reason: 'reconnu par le titulaire nommé à l’organigramme');
      expect(aff.firstWhere((a) => a['agentId'] == 'E7')['fictif'], isTrue);
      final rem = r.modifiees[colLignesRemuneration]!;
      expect({for (final l in rem) l['agentId']}, {'E1', 'E2', 'E3', 'E7'}, reason: 'E5 sans salaire, E4 sans embauche, E6 archivé : aucune ligne, aucun montant inventé');
      final l1 = LigneRemuneration.depuisFiche(rem.firstWhere((l) => l['agentId'] == 'E1'))!;
      expect(l1.statut, statutRemValidee);
      expect(l1.motif, motifRemReprise);
      expect(l1.validateur, auteurReprise);
      expect(l1.dateEffet, '2020-03-01');
      expect(l1.nouveauMontant, 150000);
      expect(rem.firstWhere((l) => l['agentId'] == 'E7')['salaireProvisoire'], isTrue);
      expect(ligneEnVigueur([for (final f in rem) LigneRemuneration.depuisFiche(f)!], 'E1', '2026-11-01')?.id, idRepriseRemuneration('E1'));
      final j = r.journal.single;
      expect(j['numero'], 3);
      expect(j['affectationsReprises'], 4);
      expect(j['postesSansCorrespondance'], 1);
      expect(j['affectationsSansDateEmbauche'], 1);
      expect(j['lignesReprises'], 4);
      expect(j['agentsSansSalaire'], 1);
      expect(j.toString().contains('AGENT'), isFalse, reason: 'le journal ne porte que des comptes');
      expect(j.toString().contains('150000'), isFalse, reason: 'aucun montant au journal');
    });

    test('NON DESTRUCTIVE : le dossier n’est pas touché, la forme d’avant est rendue', () {
      final c = magasinV2();
      final r = migrerDonnees(c, horloge: () => t0);
      expect(r.modifiees.containsKey('personnel'), isFalse);
      expect(r.formesAvant[3]![colAffectations], isEmpty);
      expect(c.collections.containsKey(colAffectations), isFalse);
    });

    test('IDEMPOTENTE : rejouée sur la sortie, la reprise n’ajoute rien (identifiants déterministes, agents déjà affectés sautés)', () {
      final c = magasinV2();
      final r1 = migrerDonnees(c, horloge: () => t0);
      final aff = repriseAffectations(personnel: c.collections['personnel']!, postes: postes, existantes: r1.modifiees[colAffectations]!);
      final rem = repriseRemunerations(personnel: c.collections['personnel']!, existantes: r1.modifiees[colLignesRemuneration]!);
      expect(aff.fiches, isEmpty);
      expect(rem.fiches, isEmpty);
      final c2 = ContenuDonnees({...c.collections, ...r1.modifiees}, metaMigree(c.meta, r1));
      expect(migrerDonnees(c2, horloge: () => t0).aFait, isFalse);
    });

    test('un magasin NEUF naît au schéma 3 sans migration ; un magasin sans personnel migre sans rien ajouter', () {
      expect(migrerDonnees(ContenuDonnees({}, {}), horloge: () => t0).aFait, isFalse);
      final r = migrerDonnees(ContenuDonnees({'patients': [{'id': 'P1'}]}, {'schema': 2}), horloge: () => t0);
      expect(r.schemaApres, 3);
      expect(r.modifiees, isEmpty);
    });

    test('organigramme jamais écrit sur le disque : il est lu au jeu livré (référence), jamais écrit', () {
      final r = migrerDonnees(magasinV2(avecPostes: false), horloge: () => t0, reference: {'postes': postes});
      expect(r.modifiees[colAffectations]!.length, 4);
      expect(r.modifiees.containsKey('postes'), isFalse);
      expect(r.journal.single['organigrammeLuDuJeu'], isTrue);
      final sans = migrerDonnees(magasinV2(avecPostes: false), horloge: () => t0);
      expect(sans.modifiees.containsKey(colAffectations), isFalse, reason: 'sans organigramme, aucun poste n’est deviné');
    });
  });

  group('poste correspondant', () {
    test('intitulé identique sans casse ni accents, puis titulaire nommé, puis préfixe unique ; sinon rien', () {
      expect(posteCorrespondant({'poste': 'INFIRMIER'}, postes)?['id'], 'PST01');
      expect(posteCorrespondant({'poste': 'Directeur général'}, postes)?['id'], 'PST02', reason: 'seul intitulé qui commence ainsi');
      expect(posteCorrespondant({'poste': 'x', 'nomComplet': 'Koffi Ama'}, postes)?['id'], 'PST02');
      expect(posteCorrespondant({'poste': 'Ancien poste'}, postes), isNull, reason: 'un poste archivé ne reçoit personne');
      expect(posteCorrespondant({'poste': ''}, postes), isNull);
    });
  });

  group('poste affiché et organigramme', () {
    final affs = [
      Affectation(id: 'A1', agentId: 'E1', posteId: 'PST01', debut: d('2020-01-01'), serviceId: 'Soins', motif: 'm'),
      Affectation(id: 'A2', agentId: 'E1', posteId: 'PST03', debut: d('2024-01-01'), type: TypeAffectation.interim, motif: 'm'),
      Affectation(id: 'A3', agentId: 'E2', posteId: 'PST01', debut: d('2021-01-01'), serviceId: 'Soins', motif: 'm'),
      Affectation(id: 'A4', agentId: 'E3', posteId: 'PST02', debut: d('2019-01-01'), motif: 'm', fin: d('2022-12-31')),
    ];
    String nom(String id) => {'PST01': 'Infirmier', 'PST02': 'DG', 'PST03': 'Comptable'}[id] ?? id;

    test('le principal d’abord, les autres ensuite ; sans affectation, le texte du dossier marqué', () {
      final p = posteAfficheAgent(affs, 'E1', d('2026-11-24'), posteDossier: 'ancien texte');
      expect(p.principale!.id, 'A1');
      expect(p.autres.single.id, 'A2');
      expect(p.texte(nom), 'Infirmier (+ Comptable)');
      final e3 = posteAfficheAgent(affs, 'E3', d('2026-11-24'), posteDossier: 'Directeur');
      expect(e3.horsAffectation, isTrue, reason: 'affectation clôturée');
      expect(e3.texte(nom), 'Directeur');
    });

    test('une clôture (nouvelle version) retire l’agent des titulaires ; l’ancienne version reste', () {
      final r = cloturer(affs[0], d('2025-06-30'), 'départ', 'rh');
      final toutes = [...affs, ...r.ecrites];
      expect(posteAfficheAgent(toutes, 'E1', d('2026-11-24')).principale!.id, 'A2');
      expect(toutes.where((a) => a.lignee == 'A1'), hasLength(2));
    });

    test('organigramme par service : titulaires lus des affectations, effectif cible, places vacantes, taux', () {
      final o = organigrammeParService(postes, affs, d('2026-11-24'));
      expect([for (final s in o) s.service], ['Soins', serviceNonRenseigne, 'Comptabilité']);
      final soins = o.first;
      expect(soins.lignes.single.titulaires, ['E1', 'E2']);
      expect(soins.tauxOccupationPct, 100);
      final dg = o[1].lignes.single;
      expect(dg.vacance.vacant, isTrue, reason: 'le titulaire nommé à la configuration ne compte pas : seule l’affectation fait foi');
      expect(o[2].lignes.single.titulaires, isEmpty, reason: 'un intérim n’est pas titulaire');
      expect(o.expand((s) => s.lignes).any((l) => l.posteId == 'PST04'), isFalse);
    });

    test('durée d’une affectation : bornes incluses, à la date pour une affectation en cours', () {
      expect(dureeAffectationJours(affs[3], d('2026-11-24')), d('2022-12-31').difference(d('2019-01-01')).inDays + 1);
      expect(dureeAffectationJours(affs[0], d('2020-01-10')), 10);
      expect(dureeAffectationJours(affs[0], d('2019-12-31')), isNull);
    });
  });

  group('gardes', () {
    ContexteRh ctx(List<Affectation> l) => ContexteRh(postes: [for (final p in postes) posteRhDepuisFiche(p)], agents: {'E1', 'E2'}, existantes: l);
    final a1 = Affectation(id: 'A1', agentId: 'E1', posteId: 'PST01', debut: d('2020-01-01'), motif: 'm');

    test('affectation : jamais modifiée ni archivée sur place ; insertion contrôlée par le domaine', () {
      expect(gardeAffectationRh('modifier', a1.toJson(), contexte: () => ctx([a1])), startsWith('AFFECTATION_IMMUABLE'));
      expect(gardeAffectationRh('archiver', a1.toJson(), contexte: () => ctx([a1])), startsWith('AFFECTATION_IMMUABLE'));
      expect(gardeAffectationRh('inserer', a1.toJson(), contexte: () => ctx([])), isNull);
      final chevauche = Affectation(id: 'A9', agentId: 'E1', posteId: 'PST01', debut: d('2021-01-01'), motif: 'm');
      expect(gardeAffectationRh('inserer', chevauche.toJson(), contexte: () => ctx([a1])), startsWith(affectationChevauchante));
      expect(gardeAffectationRh('inserer', {'id': 'X'}, contexte: () => ctx([])), startsWith('AFFECTATION_INCOMPLETE'));
    });

    test('affectation : une version n suit la n-1, même agent et même poste ; la clôture passe sans recontrôle', () {
      final v2 = cloturer(a1, d('2024-01-01'), 'fin', 'rh').premiere!;
      expect(gardeAffectationRh('inserer', v2.toJson(), contexte: () => ctx([a1])), isNull);
      expect(gardeAffectationRh('inserer', v2.toJson(), contexte: () => ctx([a1, v2])), startsWith('AFFECTATION_VERSION_INVALIDE'), reason: 'la version 2 existe déjà');
      expect(gardeAffectationRh('inserer', v2.toJson(), contexte: () => ctx([])), startsWith('AFFECTATION_VERSION_INVALIDE'));
    });

    test('ligne de rémunération : naît proposée, seule la décision s’y inscrit (jamais par l’auteur), ne s’archive pas', () {
      final p = {'id': 'L1', 'agentId': 'E1', 'dateEffet': '2026-12-01', 'nouveauMontant': 1, 'motif': 'merite', 'auteur': 'A', 'statut': 'proposee'};
      expect(gardeLigneRemunerationRh('inserer', p, null), isNull);
      expect(gardeLigneRemunerationRh('inserer', {...p, 'statut': 'validee'}, null), startsWith('LIGNE_NON_PROPOSEE'));
      expect(gardeLigneRemunerationRh('modifier', {...p, 'statut': 'validee', 'validateur': 'B', 'dateValidation': '2026-11-24'}, p), isNull);
      expect(gardeLigneRemunerationRh('modifier', {...p, 'statut': 'validee', 'validateur': 'a'}, p), startsWith('VALIDATEUR_EST_AUTEUR'));
      expect(gardeLigneRemunerationRh('modifier', {...p, 'nouveauMontant': 2}, p), startsWith('LIGNE_IMMUABLE'));
      final v = {...p, 'statut': 'validee', 'validateur': 'B'};
      expect(gardeLigneRemunerationRh('modifier', {...v, 'statut': 'refusee'}, v), startsWith('LIGNE_IMMUABLE'), reason: 'une ligne décidée ne se redécide pas');
      expect(gardeLigneRemunerationRh('archiver', p, p), startsWith('LIGNE_IMMUABLE'));
    });

    test('grille salariale : version datée immuable', () {
      final g = grilleParDefaut(dateEffet: '2026-12-01').toFiche();
      expect(gardeGrilleSalarialeRh('inserer', g), isNull);
      expect(gardeGrilleSalarialeRh('inserer', {...g, 'dateEffet': null}), startsWith('GRILLE_SANS_DATE'));
      expect(gardeGrilleSalarialeRh('modifier', g), startsWith('GRILLE_VERSION_IMMUABLE'));
      expect(gardeGrilleSalarialeRh('archiver', g), startsWith('GRILLE_VERSION_IMMUABLE'));
    });

    test('grille salariale (25/11/2026) : seule la DÉCISION d’une version proposée s’inscrit, jamais par son auteur ; une version rejetée n’est jamais en vigueur', () {
      final p = {...grilleParDefaut(dateEffet: '2026-12-01').toFiche(), 'id': 'G1', 'auteur': 'Agent RH', 'statut': 'actif'};
      expect(grilleEstProposition(p), isTrue);
      final ok = {...p, ...champsDecisionGrilleDe(valider: true, valideur: 'La Direction', date: '2026-11-25')};
      expect(gardeGrilleSalarialeRh('modifier', ok, p), isNull);
      expect(grilleEstProposition(ok), isFalse);
      expect(ok['aValider'], isFalse);
      expect(gardeGrilleSalarialeRh('modifier', {...p, ...champsDecisionGrilleDe(valider: true, valideur: 'agent rh', date: '2026-11-25')}, p), startsWith('VALIDATEUR_EST_AUTEUR'));
      expect(gardeGrilleSalarialeRh('modifier', {...ok, 'valeurReference': 10}, p), startsWith('GRILLE_VERSION_IMMUABLE'), reason: 'rien d’autre que la décision');
      expect(gardeGrilleSalarialeRh('modifier', {...ok, 'decision': 'rejetee'}, ok), startsWith('GRILLE_VERSION_IMMUABLE'), reason: 'une version décidée ne se redécide pas');
      // Contrôles nommés.
      expect(controlerDecisionGrille(fiche: p, peutValider: false, valider: true, valideur: 'X').single.code, 'GESTE_RESERVE');
      expect(controlerDecisionGrille(fiche: null, peutValider: true, valider: true, valideur: 'X').single.code, 'VERSION_INTROUVABLE');
      expect(controlerDecisionGrille(fiche: p, peutValider: true, valider: true, valideur: 'Agent RH').single.code, 'VALIDATEUR_EST_AUTEUR');
      expect(controlerDecisionGrille(fiche: p, peutValider: true, valider: false, valideur: 'X', motif: ' ').single.code, 'MOTIF_REQUIS');
      expect(controlerDecisionGrille(fiche: ok, peutValider: true, valider: true, valideur: 'X').single.code, 'VERSION_DEJA_DECIDEE');
      expect(controlerDecisionGrille(fiche: p, peutValider: true, valider: false, valideur: 'X', motif: 'Coefficients trop bas'), isEmpty);
      // Rejetée : hors vigueur, la version d'avant s'applique.
      final avant = {...grilleParDefaut(dateEffet: '2026-01-01').toFiche(), 'dureeEchelonMois': 12};
      final rejetee = {...p, ...champsDecisionGrilleDe(valider: false, valideur: 'X', date: '2026-11-25', motif: 'non')};
      expect(grilleRejetee(rejetee), isTrue);
      expect(grilleEnVigueur([avant, rejetee], '2026-12-15')!.dureeEchelonMois, 12);
      // « Modifier » une ligne : nouvelle version proposée, seule la ligne change.
      final g = grilleParDefaut();
      final n = grilleAvecLigne(g, categorie: 'C2', rang: 3, coefficient: 140, libelle: 'Exécution', dateEffet: '2027-01-01');
      expect(n.aValider, isTrue);
      expect(n.dateEffet, '2027-01-01');
      expect(n.categorie('C2')!.echelon(3)!.coefficient, 140);
      expect(n.categorie('C2')!.libelle, 'Exécution');
      expect(n.categorie('C2')!.echelon(2)!.coefficient, g.categorie('C2')!.echelon(2)!.coefficient);
      expect(n.categorie('C1')!.libelle, g.categorie('C1')!.libelle);
    });
  });
}
