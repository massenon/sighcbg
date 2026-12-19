import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/remunerations_poste.dart';
import 'package:sigh_poste/modules/m11/pai_commun.dart' show entreesPaie;

/// MODULE RH, lot 4 (Direction, 24/11/2026) : DE BOUT EN BOUT, au magasin du poste. Une augmentation PROPOSÉE n'est pas payée ; VALIDÉE par une seconde personne (jamais l'auteur), la paie du
/// mois qui suit sa date d'effet la lit ; la paie déjà validée ne bouge pas ; une date d'effet dans une période validée est refusée (`PAIE_DEJA_VALIDEE`, avec la période) ; une proposition
/// et une décision préviennent la cloche sans montant.
void main() {
  final auj = DateTime(2026, 11, 24, 10);
  Magasin jeu() => Magasin.depuisDossier([...Magasin.collectionsDuJeu], 'assets/donnees/jeu')..horloge = (() => auj);

  num salaireDuMois(Magasin m, String agent, int mois) =>
      paiCalculerTous(m.collection('personnel').actives, 2026, mois, entreesPaie(m), auj).firstWhere((x) => '${x.employe['id']}' == agent).salaireBase;

  test('proposée : non payée ; validée par un second agent : la paie du mois suivant l’utilise ; l’auteur ne valide pas', () {
    final m = jeu();
    final s = RemunerationsPoste(m);
    const agent = 'm-004';
    final avant = salaireDuMois(m, agent, 11);
    expect(lignesRemunerationDuMagasin(m).where((l) => l.agentId == agent && l.statut == statutRemValidee), isNotEmpty, reason: 'le jeu livre la ligne reprise du dossier');

    final p = s.proposer(
        peut: true, agentId: agent, nouveauMontant: avant * 1.05, motif: motifRemMerite, dateEffet: '2026-12-01', auteur: 'TOUNGOUH A. Zoulkifouli', roleAuteur: 'rh', aujourdhui: auj);
    expect(p.ok, isTrue, reason: '${p.refus?.code} ${p.refus?.motif}');
    final id = p.ligne!.id;
    expect(salaireDuMois(m, agent, 11), avant, reason: 'une augmentation PROPOSÉE n’est jamais payée');

    // La cloche des valideurs : sans montant.
    final notif = m.collection('notifications').actives.firstWhere((n) => n['reference'] == id);
    expect(notif['poste'], '$prefixePosteGeste$gesteRhValiderRemuneration');
    expect('${notif['libelle']} ${notif['detail']}', isNot(contains(money(avant * 1.05, avecDevise: false))));
    expect('${notif['libelle']} ${notif['detail']}', isNot(matches(RegExp(r'\d{2,3}[  ]\d{3}'))));

    final parAuteur = s.decider(peut: true, ligneId: id, valider: true, valideur: 'toungouh a. zoulkifouli ', aujourdhui: auj);
    expect(parAuteur.refus?.code, 'VALIDATEUR_EST_AUTEUR');
    expect(salaireDuMois(m, agent, 11), avant);

    final sansDroit = s.decider(peut: false, ligneId: id, valider: true, valideur: 'SOKOU Peace', aujourdhui: auj);
    expect(sansDroit.refus?.code, 'GESTE_RESERVE');

    final ok = s.decider(peut: true, ligneId: id, valider: true, valideur: 'SOKOU Peace', aujourdhui: auj);
    expect(ok.ok, isTrue);
    expect(salaireDuMois(m, agent, 11), (avant * 1.05).round(), reason: 'décembre (mois 11) lit la ligne validée en vigueur au 1er');
    expect(salaireDuMois(m, agent, 10), avant, reason: 'novembre reste au salaire d’avant');
    final retour = m.collection('notifications').actives.firstWhere((n) => n['reference'] == id && n['type'] == 'remuneration_decidee');
    expect(retour['poste'], 'rh', reason: 'l’auteur est prévenu (le rôle qu’il tenait à la proposition)');
    expect(s.decider(peut: true, ligneId: id, valider: false, valideur: 'BAGUIDI Rafiou', aujourdhui: auj, motif: 'x').refus?.code, 'LIGNE_DEJA_TRAITEE');
  });

  test('une proposition jamais validée, ou refusée, n’est pas utilisée par la paie ; le refus exige un motif', () {
    final m = jeu();
    final s = RemunerationsPoste(m);
    const agent = 'm-005';
    final avant = salaireDuMois(m, agent, 11);
    final p = s.proposer(peut: true, agentId: agent, nouveauMontant: avant + 10000, motif: motifRemAnciennete, dateEffet: '2026-12-01', auteur: 'MABOUDOU Nawal', roleAuteur: 'rh', aujourdhui: auj);
    expect(p.ok, isTrue);
    expect(salaireDuMois(m, agent, 11), avant);
    expect(s.decider(peut: true, ligneId: p.ligne!.id, valider: false, valideur: 'SOKOU Peace', aujourdhui: auj).refus?.code, 'MOTIF_REQUIS');
    expect(s.decider(peut: true, ligneId: p.ligne!.id, valider: false, valideur: 'SOKOU Peace', aujourdhui: auj, motif: 'budget').ok, isTrue);
    expect(salaireDuMois(m, agent, 11), avant, reason: 'une ligne refusée ne fait pas foi');
  });

  test('refus nommés du domaine au magasin : paie déjà validée (avec la période), montant invalide, motif requis, geste réservé ; rien n’est écrit', () {
    final m = jeu();
    final s = RemunerationsPoste(m);
    final n = m.collection(colLignesRemuneration).toutes.length;
    final paie = s.proposer(peut: true, agentId: 'm-004', nouveauMontant: 300000, motif: motifRemMerite, dateEffet: '2026-09-15', auteur: 'X', roleAuteur: 'rh', aujourdhui: auj);
    expect(paie.refus?.code, 'PAIE_DEJA_VALIDEE');
    expect(paie.refus?.extra['periode'], '2026-09');
    expect(paie.refus?.motif, contains('2026-09'));
    expect(s.proposer(peut: true, agentId: 'm-004', nouveauMontant: 0, motif: motifRemMerite, dateEffet: '2026-12-01', auteur: 'X', roleAuteur: 'rh', aujourdhui: auj).refus?.code, 'MONTANT_INVALIDE');
    expect(s.proposer(peut: true, agentId: 'm-004', nouveauMontant: 1000, motif: null, dateEffet: '2026-12-01', auteur: 'X', roleAuteur: 'rh', aujourdhui: auj).refus?.code, 'MOTIF_REQUIS');
    expect(s.proposer(peut: true, agentId: 'm-004', nouveauMontant: 1000, motif: motifRemAutre, dateEffet: '2026-12-01', auteur: 'X', roleAuteur: 'rh', aujourdhui: auj).refus?.code, 'MOTIF_REQUIS');
    expect(s.proposer(peut: false, agentId: 'm-004', nouveauMontant: 400000, motif: motifRemMerite, dateEffet: '2026-12-01', auteur: 'X', roleAuteur: 'rh', aujourdhui: auj).refus?.code, 'GESTE_RESERVE');
    expect(m.collection(colLignesRemuneration).toutes.length, n);
  });

  test('le magasin garde : une ligne ne se réécrit pas, ne s’archive pas, naît proposée', () {
    final m = jeu();
    final col = m.collection(colLignesRemuneration);
    final f = col.toutes.first;
    expect(() => col.mettreAJour(f['id'], {'nouveauMontant': 1}), throwsA(isA<EcritureRefusee>()));
    expect(() => col.archiver(f['id']), throwsA(isA<EcritureRefusee>()));
    expect(() => col.inserer({'agentId': 'm-001', 'dateEffet': '2026-12-01', 'nouveauMontant': 1, 'statut': statutRemValidee, 'motif': 'merite', 'auteur': 'X'}), throwsA(isA<EcritureRefusee>()));
  });

  test('grille salariale : sans version, la proposition « à valider » sans franc (non calculable) ; une version datée se pose sous le geste, jamais deux à la même date', () {
    final m = jeu();
    final s = RemunerationsPoste(m);
    final g = s.grilleALaDate(auj);
    expect(g.proposition, isTrue);
    expect(g.grille.valeurReference, isNull);
    expect(feuilleCalculGrille(g.grille).every((x) => x['calculable'] == false), isTrue);
    final v = GrilleSalariale(dateEffet: '2027-01-01', categories: g.grille.categories, valeurReference: 1000, dureeEchelonMois: 24);
    expect(s.enregistrerVersionGrille(peut: false, grille: v, motif: 'm', auteur: 'X').first.code, 'GESTE_RESERVE');
    expect(s.enregistrerVersionGrille(peut: true, grille: v, motif: ' ', auteur: 'X').first.code, 'MOTIF_REQUIS');
    expect(s.enregistrerVersionGrille(peut: true, grille: v, motif: 'Valeur du point arrêtée', auteur: 'X'), isEmpty);
    expect(s.enregistrerVersionGrille(peut: true, grille: v, motif: 'encore', auteur: 'X').first.code, 'VERSION_DEJA_TENUE');
    expect(s.grilleALaDate(auj).proposition, isTrue, reason: 'pas encore en vigueur');
    final apres = s.grilleALaDate(DateTime(2027, 1, 2)).grille;
    expect(salaireDeGrille(apres, 'C1', 1).montant, 100000);
  });
}
