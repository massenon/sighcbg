// MODULE RH, lot 3 (Direction, 24/11/2026) : migration n° 3 du schéma des données sur un magasin v2 réel (explicite, contrôlée, idempotente, reprenable, retour arrière préparé),
// export portable d'un schéma 2, et service des affectations au magasin (gardes, versions, journal avec ancienne et nouvelle valeur, droits).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/affectations_poste.dart';
import 'package:sigh_poste/donnees/base_portable_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/maj_parcours_poste.dart';
import 'package:sigh_poste/donnees/persistance.dart';
import 'package:sigh_sync/sigh_sync.dart';
import 'aide_nettoyage.dart';

typedef F = Map<String, Object?>;

final cle = List<int>.generate(32, (i) => (i * 11 + 3) % 256);

List<F> personnelV2() => [
      {'id': 'E1', 'nomComplet': 'AGENT UN', 'poste': 'Infirmier', 'service': 'Soins', 'dateEmbauche': '2021-02-01', 'salaireBase': 180000, 'statut': 'actif', 'telephone': null},
      {'id': 'E2', 'nomComplet': 'AGENT DEUX', 'poste': 'Comptable', 'service': 'Comptabilité', 'dateEmbauche': '2022-05-01', 'salaireBase': 200000, 'statut': 'actif'},
      {'id': 'E3', 'nomComplet': 'AGENT TROIS', 'poste': 'Inconnu', 'service': 'Soins', 'dateEmbauche': '2023-01-01', 'statut': 'actif'},
    ];

List<F> postesJeu() => [
      {'id': 'PST01', 'poste': 'Infirmier', 'effectif': 2, 'statut': 'actif'},
      {'id': 'PST02', 'poste': 'Comptable', 'effectif': 1, 'statut': 'actif'},
      {'id': 'PST03', 'poste': 'Major', 'effectif': 1, 'statut': 'actif'},
    ];

PersistanceMemoire magasinV2({bool avecPostes = true}) => PersistanceMemoire({
      'personnel': personnelV2(),
      if (avecPostes) 'postes': postesJeu(),
      'patients': [
        {'id': 'P1', 'nom': 'X', 'statut': 'actif'}
      ],
    })
      ..meta = {'schema': 2, 'formeConstantes': Magasin.formeConstantes};

void main() {
  late Directory tmp;
  final maintenant = DateTime(2026, 11, 24, 9);
  setUp(() => tmp = Directory.systemTemp.createTempSync('sigh-rh-schema3-'));
  tearDown(() => supprimerTemp(tmp));

  void copieEtExportFaits() {
    final pr = PreuvesPoste(tmp.path);
    pr.poser('sauvegarde', maintenant.subtract(const Duration(hours: 1)), verifiee: true, detail: 'avant-maj.enc');
    pr.poser('export', maintenant.subtract(const Duration(hours: 1)), verifiee: true, detail: 'sigh-maj.sghx');
  }

  MigrationExplicite migration(PersistanceMemoire p, {List<MigrationDonnees>? chaine, Map<String, List<F>> reference = const {}}) => MigrationExplicite(
      persistance: p, dossierDonnees: tmp.path, ageMaxHeures: () => 24, copieEstExport: false, chaine: chaine, horloge: () => maintenant, reference: reference);

  group('migration n° 3 sur un magasin v2 réel', () {
    test('le démarrage refuse (MIGRATION_A_LANCER) ; la migration explicite reprend le dossier, contrôle conforme malgré les fiches ajoutées, journal sans nom ni montant', () async {
      final p = magasinV2();
      await expectLater(Magasin({'personnel': []}, 'POSTE').brancherPersistance(p, delai: Duration.zero, migrer: false),
          throwsA(isA<ErreurSchemaDonnees>().having((e) => e.code, 'code', 'MIGRATION_A_LANCER')));
      expect(p.ecritures, isEmpty, reason: 'le démarrage ne migre jamais seul');
      copieEtExportFaits();
      final r = await migration(p).migrer(aLeDroit: true);
      expect((r.schemaAvant, r.schemaApres), (2, 3));
      expect(r.pasFaits, [3]);
      expect(r.controleOk, isTrue, reason: 'une hausse dans les collections déclarées par la migration n’est pas un écart');
      expect(p.meta['schema'], 3);
      final aff = p.contenu[colAffectations]!;
      expect({for (final a in aff) a['agentId']}, {'E1', 'E2'}, reason: 'E3 : poste absent de l’organigramme, rien n’est deviné');
      expect(aff.firstWhere((a) => a['agentId'] == 'E1')['debut'], '2021-02-01');
      final rem = p.contenu[colLignesRemuneration]!;
      expect({for (final l in rem) l['agentId']}, {'E1', 'E2'}, reason: 'E3 n’a pas de salaire au dossier : aucune ligne');
      expect(rem.every((l) => l['statut'] == statutRemValidee && l['validateur'] == auteurReprise), isTrue);
      expect(p.contenu['personnel']!.firstWhere((e) => e['id'] == 'E1')['poste'], 'Infirmier', reason: 'non destructive : le dossier reste');
      expect(p.avantMigration[3]![colAffectations], isEmpty, reason: 'forme d’avant rangée (retour arrière)');
      final lignes = JournalMaj(tmp.path).enAttente();
      expect(jsonEncode(lignes), isNot(contains('AGENT')));
      expect(jsonEncode(p.meta['migrations']), isNot(contains('180000')));
      expect(((p.meta['migrations'] as List).last as Map)['postesSansCorrespondance'], 1);
    });

    test('IDEMPOTENTE : relancée, aucun pas ; un magasin NEUF naît en version 3 sans aucune fiche reprise', () async {
      final p = magasinV2();
      copieEtExportFaits();
      await migration(p).migrer(aLeDroit: true);
      final n = p.contenu[colAffectations]!.length;
      final r = await migration(p).migrer(aLeDroit: true);
      expect(r.pasFaits, isEmpty);
      expect(p.contenu[colAffectations]!.length, n);
      final neuf = PersistanceMemoire();
      await Magasin({'personnel': personnelV2()}, 'POSTE').brancherPersistance(neuf, delai: Duration.zero, migrer: false);
      expect(neuf.meta['schema'], 3);
      expect(neuf.contenu[colAffectations], isNull);
    });

    test('REPRENABLE : un pas n° 3 interrompu laisse le schéma 2 ; la relance le joue une fois', () async {
      final p = magasinV2();
      copieEtExportFaits();
      var casse = true;
      final m3 = MigrationDonnees(
          numero: 3,
          nom: migrationsDonnees[2].nom,
          libelle: migrationsDonnees[2].libelle,
          collectionsAjoutees: migrationsDonnees[2].collectionsAjoutees,
          appliquer: (c, ctx) {
            if (casse) throw StateError('coupure de courant');
            return migrationsDonnees[2].appliquer(c, ctx);
          });
      final chaine = [...migrationsDonnees.take(2), m3];
      await expectLater(migration(p, chaine: chaine).migrer(aLeDroit: true), throwsA(isA<StateError>()));
      expect(p.meta['schema'], 2);
      expect(p.contenu[colAffectations], isNull);
      expect(migration(p, chaine: chaine).interrompue, isTrue);
      casse = false;
      final r = await migration(p, chaine: chaine).migrer(aLeDroit: true);
      expect(r.pasFaits, [3]);
      expect(r.controleOk, isTrue);
      expect(p.contenu[colAffectations]!.length, 2);
    });

    test('organigramme jamais écrit sur le disque : la migration le lit au jeu livré (référence) sans l’écrire', () async {
      final p = magasinV2(avecPostes: false);
      copieEtExportFaits();
      final m = Magasin({'postes': postesJeu(), 'personnel': []}, 'POSTE');
      await migration(p, reference: m.referenceMigration()).migrer(aLeDroit: true);
      expect(p.contenu[colAffectations]!.length, 2);
      expect(p.contenu.containsKey('postes'), isFalse);
    });

    test('une migration qui PERD une affectation reste un écart (seule la hausse est admise)', () async {
      final p = magasinV2()..contenu[colAffectations] = [Affectation(id: 'A0', agentId: 'E1', posteId: 'PST01', debut: DateTime.utc(2021, 2, 1), motif: 'm').toJson()];
      copieEtExportFaits();
      final perd = MigrationDonnees(numero: 3, nom: 'perd', libelle: 'x', collectionsAjoutees: const {colAffectations}, appliquer: (c, ctx) => const SortieMigration({colAffectations: []}));
      final r = await migration(p, chaine: [...migrationsDonnees.take(2), perd]).migrer(aLeDroit: true);
      expect(r.controleOk, isFalse);
      expect(r.ecarts[colAffectations], [1, 0]);
    });
  });

  group('jeu de démonstration : 8 agents sur 8 (24/11/2026)', () {
    List<F> lire(String nom) => [for (final x in (jsonDecode(File('assets/donnees/jeu/$nom.json').readAsStringSync()) as List)) (x as Map).cast<String, Object?>()];

    test('la migration n° 3 d’un magasin v2 du jeu reprend les 8 agents ; un agent non fictif au poste non reconnu reste à affecter à la main (compté, listé, rien créé)', () async {
      final personnel = lire('personnel').where((e) => e['statut'] != 'archive').toList();
      final agents = personnel.where((e) => correspondancesPosteDossierJeu.any((c) => c.agentId == e['id'])).toList();
      expect(agents.length, 8);
      final intrus = {'id': 'm-900', 'nomComplet': 'AGENT REEL', 'poste': 'Comptable', 'service': 'Comptabilité', 'dateEmbauche': '2024-01-01', 'statut': 'actif'};
      final p = PersistanceMemoire({'personnel': [...agents, intrus], 'postes': lire('postes')})..meta = {'schema': 2, 'formeConstantes': Magasin.formeConstantes};
      copieEtExportFaits();
      final r = await migration(p).migrer(aLeDroit: true);
      expect(r.controleOk, isTrue);
      final aff = p.contenu[colAffectations]!;
      expect({for (final a in aff) a['agentId']}, {for (final c in correspondancesPosteDossierJeu) c.agentId}, reason: '8 sur 8, d’après la table explicite');
      expect(aff.length, 8);
      expect(r.agentsAAffecter, ['AGENT REEL'], reason: 'la règle prudente tient : « Comptable » seul ne se devine pas pour un agent non fictif');
      expect(((p.meta['migrations'] as List).last as Map)['postesSansCorrespondance'], 1);
      expect(jsonEncode(p.meta['migrations']), isNot(contains('AGENT REEL')), reason: 'le journal ne porte que des comptes');
    });

    test('les deux comptables et les deux agents RH vont à leurs postes de la table ; l’organigramme du jeu porte le poste fictif de la Direction', () {
      final postes = lire('postes');
      final aff = repriseAffectations(personnel: lire('personnel'), postes: postes);
      expect(aff.reprises, 8);
      expect(aff.sansCorrespondance, 0);
      String poste(String agent) => '${postes.firstWhere((p) => p['id'] == aff.fiches.firstWhere((a) => a['agentId'] == agent)['posteId'])['poste']}';
      expect(poste('m-002'), 'Responsable Comptable');
      expect(poste('m-007'), 'Facturation Caisse');
      expect(poste('m-006'), 'Assistant de Direction');
      expect(postes.firstWhere((p) => p['poste'] == 'Assistant de Direction')['fictif'], true);
      expect(lire('affectations').length, 8, reason: 'le générateur lit la même table que la migration');
    });
  });

  group('export portable au schéma 2', () {
    Future<ServiceBasePortable> service(Magasin m) async => ServiceBasePortable(
        magasin: m, dossierDonnees: tmp.path, role: () => 'fileul', cleClinique: () async => cle, peut: (_) => true, rattache: () => false);

    test('importé : la chaîne crée les affectations et les lignes, ÉCRITES dans le magasin neuf ; restauré pour un retour arrière (sans migrer) : il reste au schéma 2', () async {
      final m = Magasin({'patients': []}, 'POSTE');
      await m.brancherPersistance(PersistanceMemoire(), delai: Duration.zero);
      final s = await service(m);
      final octets = await ExportPortable.sceller(
          cle: cle,
          contenu: ContenuExport(collections: {'personnel': personnelV2(), 'postes': postesJeu()}),
          role: epRoleMere,
          clinique: s.identite,
          logicielVersion: '1',
          schema: 2);
      File('${tmp.path}/v2.sghx').writeAsBytesSync(octets);
      final r = await s.importer(chemin: '${tmp.path}/v2.sghx');
      final relu = await PersistanceFichiers('${r.dossierNeuf}/magasin').lireTout();
      expect(relu[colAffectations]!.length, 2, reason: 'une collection créée par la migration est écrite, pas laissée en mémoire');
      expect(relu[colLignesRemuneration]!.length, 2);
      expect((await PersistanceFichiers('${r.dossierNeuf}/magasin').lireMeta())[schemaCleMeta], 3);
      final retour = await s.importer(chemin: '${tmp.path}/v2.sghx', migrer: false);
      expect((await PersistanceFichiers('${retour.dossierNeuf}/magasin').lireMeta())[schemaCleMeta], 2);
      expect((await PersistanceFichiers('${retour.dossierNeuf}/magasin').lireTout()).containsKey(colAffectations), isFalse);
    });
  });

  group('service des affectations au magasin', () {
    Future<Magasin> monter() async {
      final m = Magasin({'personnel': personnelV2(), 'postes': postesJeu(), colAffectations: <F>[]}, 'POSTE')
        ..etiquettePoste = 'F1'
        ..horloge = (() => maintenant);
      return m;
    }

    test('affecter, clôturer, muter : des VERSIONS, jamais une réécriture ; journal avec ancienne et nouvelle valeur ; poste affiché lu de l’affectation', () async {
      final m = await monter();
      final s = AffectationsPoste(m);
      final r = s.affecter(peut: true, agentId: 'E1', posteId: 'PST01', type: TypeAffectation.principale, debut: DateTime(2021, 2, 1), motif: 'embauche', auteur: 'RH Test');
      expect(r.ok, isTrue, reason: '${r.refus}');
      final lignee = r.ecrites.single.lignee;
      // Module RH, lot 6 (24/11/2026) : une NOUVELLE lignée prend l'identité de son contenu (la même sur tous les postes) ; le préfixe du poste ne sert plus qu'en cas de collision.
      expect(lignee, rhIdAffectationContenu('E1', 'PST01', '2021-02-01', TypeAffectation.principale.name), reason: 'identifiant tiré du contenu, le même sur tous les postes');
      expect(lignee, startsWith(prefixeAffectation));
      expect(textePosteAffiche(m, m.collection('personnel').parId('E1')!, maintenant), 'Infirmier');
      final c = s.cloturer(peut: true, lignee: lignee, fin: DateTime(2025, 12, 31), motif: 'fin de contrat', auteur: 'RH Test');
      expect(c.ok, isTrue);
      expect(m.collection(colAffectations).toutes.length, 2, reason: 'la version 1 reste');
      final journal = m.collection('audit').toutes.firstWhere((l) => l['action'] == 'Clôture d’affectation');
      expect((journal['avant'] as Map)['fin'], isNull);
      expect((journal['apres'] as Map)['fin'], '2025-12-31');
      expect(textePosteAffiche(m, m.collection('personnel').parId('E1')!, maintenant), 'Infirmier (hors affectation)');
      final r2 = s.affecter(peut: true, agentId: 'E1', posteId: 'PST01', type: TypeAffectation.principale, debut: DateTime(2026, 1, 1), motif: 'retour', auteur: 'RH Test');
      final mu = s.changer(peutAffecter: true, peutCloturer: true, lignee: r2.ecrites.single.lignee, type: TypeAffectation.mutation, posteId: 'PST03', dateEffet: DateTime(2026, 6, 1), motif: 'réorganisation', auteur: 'RH Test');
      expect(mu.ok, isTrue, reason: '${mu.refus}');
      expect(mu.ecrites, hasLength(2));
      expect(textePosteAffiche(m, m.collection('personnel').parId('E1')!, maintenant), 'Major');
    });

    test('refus nommés : chevauchement, motif, droit ; la garde tient au magasin (modifier, archiver sur place)', () async {
      final m = await monter();
      final s = AffectationsPoste(m);
      expect(s.affecter(peut: false, agentId: 'E1', posteId: 'PST01', type: TypeAffectation.principale, debut: DateTime(2021, 2, 1), motif: 'x', auteur: 'a').refus?.code, 'GESTE_RESERVE');
      expect(m.collection(colAffectations).toutes, isEmpty, reason: 'rien n’est écrit sans le droit');
      final r = s.affecter(peut: true, agentId: 'E1', posteId: 'PST01', type: TypeAffectation.principale, debut: DateTime(2021, 2, 1), motif: 'x', auteur: 'a');
      expect(s.affecter(peut: true, agentId: 'E1', posteId: 'PST01', type: TypeAffectation.principale, debut: DateTime(2022, 1, 1), motif: 'x', auteur: 'a').refus?.code, affectationChevauchante);
      expect(s.affecter(peut: true, agentId: 'E2', posteId: 'PST02', type: TypeAffectation.principale, debut: DateTime(2022, 1, 1), motif: ' ', auteur: 'a').refus?.code, motifRequis);
      expect(s.cloturer(peut: true, lignee: r.ecrites.single.lignee, fin: DateTime(2023, 1, 1), motif: '', auteur: 'a').refus?.code, motifRequis);
      expect(s.cloturer(peut: false, lignee: r.ecrites.single.lignee, fin: DateTime(2023, 1, 1), motif: 'x', auteur: 'a').refus?.code, 'GESTE_RESERVE');
      final col = m.collection(colAffectations);
      expect(() => col.mettreAJour(r.ecrites.single.id, {'posteId': 'PST02'}), throwsA(isA<EcritureRefusee>()));
      expect(() => col.archiver(r.ecrites.single.id), throwsA(isA<EcritureRefusee>()));
      expect(() => col.inserer({'id': 'X1', 'agentId': 'E1', 'posteId': 'PST01', 'debut': '2021-06-01', 'motif': 'm', 'type': 'principale'}), throwsA(isA<EcritureRefusee>()), reason: 'une écriture directe repasse le contrôle du domaine');
    });

    test('effectif cible : signalé, non bloquant par défaut ; bloquant si le réglage daté le demande', () async {
      final m = await monter();
      final s = AffectationsPoste(m);
      s.affecter(peut: true, agentId: 'E2', posteId: 'PST02', type: TypeAffectation.principale, debut: DateTime(2022, 5, 1), motif: 'x', auteur: 'a');
      final r = s.affecter(peut: true, agentId: 'E1', posteId: 'PST02', type: TypeAffectation.principale, debut: DateTime(2023, 1, 1), motif: 'x', auteur: 'a');
      expect(r.ok, isTrue);
      expect(r.signalements.single.code, effectifCibleAtteint);
      m.collection(parCollectionParametres).ajouterSansJournal({'id': 'PAR1', 'cle': cleRhEffectifCibleBloquant, 'famille': 'rh', 'type': 'booleen', 'valeur': true, 'auteur': 'Direction', 'dateEffet': '2026-01-01', 'statut': 'actif', 'version': 1});
      final b = s.affecter(peut: true, agentId: 'E3', posteId: 'PST02', type: TypeAffectation.principale, debut: DateTime(2026, 3, 1), motif: 'x', auteur: 'a');
      expect(b.refus?.code, effectifCibleAtteint);
    });

    test('lignes de rémunération et grille : la garde du magasin refuse la réécriture', () async {
      final m = Magasin({colLignesRemuneration: <F>[], colGrillesSalariales: <F>[]}, 'POSTE');
      final l = m.collection(colLignesRemuneration);
      expect(() => l.inserer({'agentId': 'E1', 'dateEffet': '2026-12-01', 'nouveauMontant': 1, 'statut': 'validee'}), throwsA(isA<EcritureRefusee>()));
      final p = l.inserer({'agentId': 'E1', 'dateEffet': '2026-12-01', 'nouveauMontant': 1, 'motif': 'merite', 'auteur': 'A', 'statut': 'proposee'}, prefixe: prefixeLigneRemuneration).fiche;
      expect(() => l.mettreAJour(p['id'], {'nouveauMontant': 2}), throwsA(isA<EcritureRefusee>()));
      expect(() => l.mettreAJour(p['id'], {'statut': 'validee', 'validateur': 'A'}), throwsA(isA<EcritureRefusee>()));
      l.mettreAJour(p['id'], {'statut': 'validee', 'validateur': 'B', 'dateValidation': '2026-11-24'});
      expect(() => l.archiver(p['id']), throwsA(isA<EcritureRefusee>()));
      final g = m.collection(colGrillesSalariales);
      final v = g.inserer(grilleParDefaut(dateEffet: '2026-12-01').toFiche(), prefixe: prefixeGrilleSalariale).fiche;
      expect(() => g.mettreAJour(v['id'], {'valeurReference': 1000}), throwsA(isA<EcritureRefusee>()));
    });
  });
}
