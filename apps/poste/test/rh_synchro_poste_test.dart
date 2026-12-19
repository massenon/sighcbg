import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/affectations_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/remunerations_poste.dart';
import 'package:sigh_poste/sync/configuration_sync.dart' show collectionsConfiguration;
import 'package:sigh_poste/sync/pont_activite.dart';
import 'package:sigh_poste/sync/service_validations_deposees.dart';
import 'package:sigh_poste/sync/transcription_mobile.dart' show PieceSync;
import 'package:sigh_sync/sigh_sync.dart';
// ignore: implementation_imports
import 'package:sigh_sync/src/mere.dart' show Appareil;

import 'aide_nettoyage.dart';

/// LE MODULE RH À TRAVERS LES POSTES (lot 6, Direction, 24/11/2026) contre la VRAIE mère Dart, avec deux postes fileuls et le poste de la mère :
///  * affectations : la même affectation saisie sur deux postes hors ligne = UNE fiche ; un chevauchement né hors ligne est NOMMÉ, rien n'est perdu ; deux clôtures concurrentes : la plus récente
///    l'emporte, l'ancienne en historique, une clôture n'est jamais défaite ; un rôle sans le geste est refusé, rien n'est écrit à la mère ; mère coupée puis revenue ;
///  * rémunération : un fileul DÉPOSE sa proposition ; la mère relit le droit paie et le geste dans SA matrice, l'applique sous le nom de l'auteur ; la validation par l'auteur est refusée à la mère,
///    celle d'un second agent appliquée ; un rôle sans droit paie est refusé, rien n'est écrit.
/// Données fictives (agents et postes inventés pour le test).
typedef M = Map<String, Object?>;

class _Liaison {
  _Liaison(this.mere);
  final Mere mere;
  int n = 0;
  bool coupee = false;
}

class _Transport implements TransportPont {
  _Transport(this.l, this.app);
  final _Liaison l;
  final Appareil app;
  @override
  Future<List<PieceSync>> liste(String c) async {
    if (l.coupee && app.role != 'mere') throw StateError('mère injoignable');
    final rows = await l.mere.base.select('SELECT id,data,archive FROM fiches WHERE collection=?', [c]);
    return [for (final r in rows) PieceSync('${r['id']}', (jsonDecode(r['data'] as String) as Map).cast<String, Object?>(), archive: (r['archive'] as int) != 0)];
  }

  @override
  Future<void> ecrire(String c, String fiche, {required bool existe, required Map<String, Object?> champs}) async {
    if (l.coupee && app.role != 'mere') throw StateError('mère injoignable');
    final f = await l.mere.lire(c, fiche);
    final vu = <String, Object?>{for (final k in champs.keys) if (f != null && f.fieldseq[k] != null) k: f.fieldseq[k]};
    final r = await l.mere.traiter({'id': 'op${l.n++}', 'type': existe ? 'modifier' : 'creer', 'collection': c, 'fiche': fiche, 'champs': jsonDecode(jsonEncode(champs)), 'hlc': 1000 + l.n, 'vu': vu}, app);
    if (r['statut'] == 'refusee') throw StateError('${r['code']} : ${r['motif']}');
  }

  @override
  Future<void> restaurer(String collection, String fiche) async => throw StateError('non porté');
}

List<M> _jeu(String nom) => [for (final f in (jsonDecode(File('assets/donnees/jeu/$nom.json').readAsStringSync()) as List)) (f as Map).cast<String, Object?>()];

void main() {
  final jour = DateTime.utc(2026, 11, 24, 9);
  final rbacJeu = _jeu('rbac');

  Magasin poste(String etiquette) => Magasin({
        'personnel': [
          {'id': 'AG1', 'statut': 'actif', 'nomComplet': 'Agent Fictif Un', 'service': 'SRV1', 'dateEmbauche': '2020-01-01', 'salaireBase': 100000},
          {'id': 'AG2', 'statut': 'actif', 'nomComplet': 'Agent Fictif Deux', 'service': 'SRV1', 'dateEmbauche': '2021-01-01'},
        ],
        'postes': [
          {'id': 'PO1', 'statut': 'actif', 'poste': 'Poste fictif', 'effectifCible': 2},
        ],
        for (final n in ['affectations', 'lignesRemuneration', 'grillesSalariales', 'bulletins', 'notifications', 'validationsDeposees', 'parametres', 'audit', 'utilisateurs']) n: <M>[],
        'rbac': [for (final f in rbacJeu) {...f}],
      }, 'POSTE')
        ..horloge = (() => jour)
        ..etiquettePoste = etiquette;

  late Mere mere;
  late _Liaison liaison;
  late Magasin f1, f2, mm;
  late PontActivite p1, p2, pm;
  var r1 = 'rh', r2 = 'rh';

  Future<void> tour([int fois = 3]) async {
    for (var i = 0; i < fois; i++) {
      for (final p in [p1, p2, pm]) {
        await p.cycle();
      }
    }
  }

  setUp(() async {
    final dir = Directory.systemTemp.createTempSync('rh-pont');
    addTearDown(() => supprimerTemp(dir));
    mere = await Mere.creer(ConfigMere(port: 0, dbChemin: '${dir.path}/mere.db', admin: 'secret-test', dossierSauvegardes: '${dir.path}/sauvegardes'));
    // La mère connaît la matrice de la clinique (les fiches de rôle du jeu) : c'est SA matrice qui décide.
    for (final f in rbacJeu) {
      await mere.traiter({'id': 'rbac-${f['id']}', 'type': 'creer', 'collection': 'rbac', 'fiche': '${f['id']}', 'champs': f, 'hlc': 1}, Appareil('MERE', 'mere'));
    }
    liaison = _Liaison(mere);
    f1 = poste('F1');
    f2 = poste('F2');
    mm = poste('M');
    r1 = r2 = 'rh';
    p1 = PontActivite(f1, _Transport(liaison, Appareil('F1', 'fileul')), etiquette: 'F1', enLectureSeule: collectionsDeLaMereSeule, reservesAuMere: true, roleAuteur: () => r1);
    p2 = PontActivite(f2, _Transport(liaison, Appareil('F2', 'fileul')), etiquette: 'F2', enLectureSeule: collectionsDeLaMereSeule, reservesAuMere: true, roleAuteur: () => r2);
    pm = PontActivite(mm, _Transport(liaison, Appareil('MERE', 'mere')), etiquette: 'M', surveillerLesAutres: false);
  });

  Future<int> chezMere(String c) async => (await mere.base.select('SELECT COUNT(*) AS n FROM fiches WHERE collection=?', [c])).first['n'] as int;

  test('les affectations quittent la configuration ; lignes et grille y restent (la mère seule les écrit)', () {
    expect(collectionsConfiguration(), isNot(contains(colAffectations)));
    expect(collectionsConfiguration(), containsAll(rhCollectionsDeposees));
    expect(collectionsActivite, contains(colAffectations));
  });

  test('(a) la même affectation saisie sur deux postes hors ligne est UNE fiche partout, la seconde saisie gardée à part', () async {
    liaison.coupee = true;
    for (final (m, qui) in [(f1, 'Agent A'), (f2, 'Agent B')]) {
      final r = AffectationsPoste(m).affecter(peut: true, agentId: 'AG1', posteId: 'PO1', type: TypeAffectation.principale, debut: DateTime.utc(2026, 11, 1), motif: 'recrutement ($qui)', auteur: qui);
      expect(r.ok, isTrue, reason: '${r.refus}');
    }
    await tour();
    liaison.coupee = false;
    await tour(4);
    expect(await chezMere(colAffectations), 1, reason: 'une seule fiche à la mère');
    for (final m in [f1, f2, mm]) {
      expect(m.collection(colAffectations).actives.length, 1, reason: 'une seule fiche sur chaque poste');
    }
    final f = (await mere.lire(colAffectations, f1.collection(colAffectations).actives.single['id'] as String))!;
    expect(f.data['motif'], 'recrutement (Agent A)', reason: 'la première reçue est gardée');
    expect(((f.data['saisiesConcurrentes'] as List).single as Map)['champs'], containsPair('motif', 'recrutement (Agent B)'), reason: 'rien n’est perdu');
    expect(p1.motifsRefus, isEmpty);
    expect(p2.motifsRefus, isEmpty);
  });

  test('(d) un chevauchement né hors ligne est NOMMÉ (AFFECTATION_CHEVAUCHANTE), les deux affectations sont gardées partout', () async {
    liaison.coupee = true;
    expect(AffectationsPoste(f1).affecter(peut: true, agentId: 'AG1', posteId: 'PO1', type: TypeAffectation.principale, debut: DateTime.utc(2026, 11, 1), motif: 'embauche', auteur: 'Agent A').ok, isTrue);
    expect(AffectationsPoste(f2).affecter(peut: true, agentId: 'AG1', posteId: 'PO1', type: TypeAffectation.interim, debut: DateTime.utc(2026, 11, 15), fin: DateTime.utc(2026, 11, 30), motif: 'renfort', auteur: 'Agent B').ok, isTrue);
    await tour();
    liaison.coupee = false;
    await tour(4);
    expect(await chezMere(colAffectations), 2);
    for (final m in [f1, f2, mm]) {
      expect(m.collection(colAffectations).actives.length, 2, reason: 'aucune perdue');
      final c = rhAffectationsEnConflit(m.collection(colAffectations).actives);
      expect(c.length, 1, reason: 'le conflit est porté par la seconde arrivée, sur chaque poste');
      expect((c.single['conflitAffectation'] as Map)['code'], rhCodeChevauchante);
    }
  });

  test('(b, c) deux clôtures concurrentes : la plus récente l’emporte, l’ancienne en historique ; une clôture ne se défait pas', () async {
    final a = AffectationsPoste(f1).affecter(peut: true, agentId: 'AG1', posteId: 'PO1', type: TypeAffectation.principale, debut: DateTime.utc(2026, 11, 1), motif: 'embauche', auteur: 'Agent A');
    await tour(4);
    final lignee = a.ecrites.single.lignee;
    expect(f2.collection(colAffectations).parId(lignee), isNotNull, reason: 'la lignée est arrivée sur F2');
    liaison.coupee = true;
    expect(AffectationsPoste(f1).cloturer(peut: true, lignee: lignee, fin: DateTime.utc(2026, 12, 31), motif: 'fin de contrat', auteur: 'Agent A').ok, isTrue);
    expect(AffectationsPoste(f2).cloturer(peut: true, lignee: lignee, fin: DateTime.utc(2026, 12, 15), motif: 'départ', auteur: 'Agent B').ok, isTrue);
    await tour();
    liaison.coupee = false;
    await tour(4);
    final v2 = (await mere.lire(colAffectations, '$lignee#v2'))!;
    expect(v2.data['fin'], '2026-12-15', reason: 'la dernière reçue (F2) l’emporte');
    expect(((v2.data['historique'] as List).single as Map)['champs'], containsPair('fin', '2026-12-31'));
    for (final m in [f1, f2, mm]) {
      expect(m.collection(colAffectations).parId('$lignee#v2')?['fin'], '2026-12-15', reason: 'convergence');
    }
  });

  test('(e) un rôle sans le geste : refus nommé de la mère, RIEN n’est écrit chez elle', () async {
    r1 = 'infirmier';
    // Le poste lui-même aurait refusé le geste ; ici on force l'écriture locale pour sonder la mère (une demande forgée).
    expect(AffectationsPoste(f1).affecter(peut: true, agentId: 'AG1', posteId: 'PO1', type: TypeAffectation.principale, debut: DateTime.utc(2026, 11, 1), motif: 'forgée', auteur: 'X').ok, isTrue);
    await tour(3);
    expect(await chezMere(colAffectations), 0);
    expect(p1.motifsRefus.values.join(' '), contains(rhCodeDroitAffectation));
    expect(f2.collection(colAffectations).actives, isEmpty, reason: 'rien n’a voyagé');
  });

  group('rémunération déposée par un fileul, appliquée par la mère', () {
    late ServiceValidationsDeposees s1, s2, sm;
    setUp(() {
      MatriceDroits matrice(Magasin m) => DonneesNavigation.depuisDossier().aChaud(m).matrice;
      sm = ServiceValidationsDeposees.de(mm)
        ..etiquette = 'M'
        ..horloge = (() => jour)
        ..exigerCompteInscrit = false
        ..matrice = () => matrice(mm);
      s1 = ServiceValidationsDeposees.de(f1)
        ..etiquette = 'F1'
        ..horloge = () => jour;
      s2 = ServiceValidationsDeposees.de(f2)
        ..etiquette = 'F2'
        ..horloge = () => jour;
    });

    /// La configuration diffusée par la mère (famille R) : ici, recopiée de la mère vers les fileuls.
    void diffuser() {
      for (final c in rhCollectionsDeposees) {
        for (final f in mm.collection(c).toutes) {
          for (final m in [f1, f2]) {
            if (m.collection(c).parId(f['id']) == null) {
              m.collection(c).ajouterSansJournal({...f});
            } else {
              m.collection(c).appliquerDistante({...f});
            }
          }
        }
      }
    }

    String etat(Magasin m) => '${m.collection(valCollectionDepots).toutes.first['etat']}';

    test('proposée sur F1 (RH), refusée à son auteur, validée par un second agent (F2, DAF) : appliquée à la mère, jamais écrite sur un fileul', () async {
      final rem1 = RemunerationsPoste(f1, deposer: s1.deposeurRemuneration(role: 'rh', acteur: 'Agent A'));
      final p = rem1.proposer(peut: true, agentId: 'AG1', nouveauMontant: 120000, motif: motifRemMerite, dateEffet: '2026-12-01', auteur: 'Agent A', roleAuteur: 'rh', aujourdhui: jour);
      expect(p.ok, isTrue, reason: '${p.refus?.code} ${p.refus?.motif}');
      expect(p.depose, isTrue);
      expect(f1.collection(colLignesRemuneration).toutes, isEmpty, reason: 'rien n’est écrit sur le fileul');
      expect(jsonEncode(f1.collection('audit').toutes), isNot(contains('120000')), reason: 'aucun montant au journal');
      await tour();
      expect(sm.traiter(), 1);
      expect(mm.collection(colLignesRemuneration).toutes.single['statut'], statutRemProposee);
      expect(mm.collection(colLignesRemuneration).toutes.single['auteur'], 'Agent A');
      await tour();
      expect(etat(f1), valDepotAppliquee, reason: 'le verdict revient au fileul');
      diffuser();
      final ligne = '${mm.collection(colLignesRemuneration).toutes.single['id']}';
      expect(ligne, p.ligne!.id, reason: 'la ligne garde l’identifiant donné par le fileul');

      // L'auteur tente de valider sa propre proposition depuis F1 : refusé dès le poste (à blanc), et la mère refuserait de même.
      final auto = RemunerationsPoste(f1, deposer: s1.deposeurRemuneration(role: 'rh', acteur: 'Agent A'))
          .decider(peut: true, ligneId: ligne, valider: true, valideur: 'Agent A', aujourdhui: jour);
      expect(auto.refus?.code, 'VALIDATEUR_EST_AUTEUR');
      // Une demande FORGÉE qui contourne le contrôle du poste : la mère la refuse.
      f1.collection(valCollectionDepots).ajouterSansJournal({
        ...rhRemunerationDeposer(
                action: rhActionDecider, cible: ligne, libelle: 'forgée', role: 'rh', acteur: 'Agent A', poste: 'F1', maintenant: jour, depots: const [], nouvelId: () => 'VDP-FORGE', valeurs: {'valider': true})
            .fiche!
      });
      await tour();
      sm.traiter();
      final forge = mm.collection(valCollectionDepots).toutes.firstWhere((d) => d['libelle'] == 'forgée');
      expect(forge['etat'], valDepotRefusee);
      expect(forge['resultatCode'], 'VALIDATEUR_EST_AUTEUR', reason: 'jamais l’auteur, contrôlé à la mère');
      expect(mm.collection(colLignesRemuneration).toutes.single['statut'], statutRemProposee);

      // Un second agent (la DAF, sur F2) valide : appliqué à la mère.
      final v = RemunerationsPoste(f2, deposer: s2.deposeurRemuneration(role: 'da', acteur: 'Agent B'))
          .decider(peut: true, ligneId: ligne, valider: true, valideur: 'Agent B', aujourdhui: jour);
      expect(v.depose, isTrue, reason: '${v.refus?.code}');
      await tour();
      sm.traiter();
      final l = mm.collection(colLignesRemuneration).parId(ligne)!;
      expect(l['statut'], statutRemValidee);
      expect(l['validateur'], 'Agent B');
      diffuser();
      expect(f1.collection(colLignesRemuneration).parId(ligne)?['statut'], statutRemValidee, reason: 'diffusée par la mère');
    });

    test('un rôle sans DROIT PAIE (relu sur la matrice de la mère) : refus nommé, rien n’est écrit', () async {
      // Un poste qui croit pouvoir (fiche de rôle locale modifiée, ou demande forgée) : la mère relit SA matrice.
      final rem = RemunerationsPoste(f1, deposer: s1.deposeurRemuneration(role: 'infirmier', acteur: 'Agent C'));
      expect(rem.proposer(peut: true, agentId: 'AG1', nouveauMontant: 110000, motif: motifRemMerite, dateEffet: '2026-12-01', auteur: 'Agent C', roleAuteur: 'infirmier', aujourdhui: jour).depose, isTrue);
      await tour();
      sm.traiter();
      final d = mm.collection(valCollectionDepots).toutes.single;
      expect(d['etat'], valDepotRefusee);
      expect(d['resultatCode'], rhCodeDroitPaie);
      expect(mm.collection(colLignesRemuneration).toutes, isEmpty);
    });

    test('une version de la grille déposée par la RH : appliquée par la mère (version datée, motif, auteur)', () async {
      final rem = RemunerationsPoste(f1, deposer: s1.deposeurRemuneration(role: 'rh', acteur: 'Agent A'));
      final g = grilleParDefaut();
      final refus = rem.enregistrerVersionGrille(
          peut: true, grille: GrilleSalariale.depuisFiche({...g.toFiche(), 'dateEffet': '2027-01-01'}), motif: 'nouvelle version', auteur: 'Agent A');
      expect(refus, isEmpty);
      expect(f1.collection(colGrillesSalariales).toutes, isEmpty);
      await tour();
      sm.traiter();
      final v = mm.collection(colGrillesSalariales).toutes.single;
      expect(v['auteur'], 'Agent A');
      expect('${v['dateEffet']}', startsWith('2027-01-01'));
    });

    test('25/11/2026 : la DÉCISION d’une version proposée de la grille se dépose ; la mère refuse l’auteur et applique la validation d’un second agent', () async {
      final rem = RemunerationsPoste(f1, deposer: s1.deposeurRemuneration(role: 'rh', acteur: 'Agent A'));
      expect(rem.enregistrerVersionGrille(peut: true, grille: GrilleSalariale.depuisFiche({...grilleParDefaut().toFiche(), 'dateEffet': '2027-01-01'}), motif: 'proposée', auteur: 'Agent A'), isEmpty);
      await tour();
      sm.traiter();
      await tour();
      diffuser();
      final id = '${mm.collection(colGrillesSalariales).toutes.single['id']}';
      expect(grilleEstProposition(mm.collection(colGrillesSalariales).parId(id)!), isTrue);
      // Demande FORGÉE par l'auteur : refusée à la mère.
      f1.collection(valCollectionDepots).ajouterSansJournal({
        ...rhRemunerationDeposer(
                action: rhActionDeciderGrille, cible: id, libelle: 'forgée', role: 'rh', acteur: 'Agent A', poste: 'F1', maintenant: jour, depots: const [], nouvelId: () => 'VDP-FORGE-G', valeurs: {'valider': true})
            .fiche!
      });
      await tour();
      sm.traiter();
      final forge = mm.collection(valCollectionDepots).toutes.firstWhere((d) => d['libelle'] == 'forgée');
      expect(forge['resultatCode'], 'VALIDATEUR_EST_AUTEUR');
      expect(forge['collection'], colGrillesSalariales);
      // La DAF (F2) valide : appliqué à la mère, rien d'écrit sur le fileul.
      final r = RemunerationsPoste(f2, deposer: s2.deposeurRemuneration(role: 'da', acteur: 'Agent B'))
          .deciderVersionGrille(peut: true, ficheId: id, valider: true, valideur: 'Agent B', aujourdhui: jour);
      expect(r, isEmpty);
      expect(f2.collection(colGrillesSalariales).parId(id)!['decision'], isNull, reason: 'rien n’est écrit sur le fileul');
      await tour();
      sm.traiter();
      final g = mm.collection(colGrillesSalariales).parId(id)!;
      expect(g['decision'], decisionGrilleValidee);
      expect(g['validateur'], 'Agent B');
      expect(g['aValider'], isFalse);
    });
  });
}
