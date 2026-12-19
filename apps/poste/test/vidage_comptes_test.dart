import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show Agent, CfbRefusArchivage;
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/modules/cfg/cfb_commun.dart' show cfbPoserReglage;
import 'package:sigh_poste/modules/cfg/cfb_livraison.dart';
import 'package:sigh_poste/modules/cfg/cfb_systeme.dart';

import '../tool/preparer_jeu_livraison.dart' show fichiersLivraisonSansJeu;

/// LES COMPTES UTILISATEURS DU JEU PARTENT AVEC LUI (Direction, 23/11/2026) : la clinique repart de zéro, le premier compte est celui de l'assistant d'installation. Le geste de vidage
/// retire les comptes fictifs du jeu et leurs agents rattachés, JAMAIS le compte connecté ni un compte d'installation, et refuse de laisser la clinique sans administrateur actif.
Magasin livre() => Magasin.depuisDossier(Magasin.collectionsDuJeu, 'assets/donnees/jeu');

/// Un administrateur créé par l'assistant d'installation (marqué `source: installation`).
void ajouterAdminReel(Magasin m) => m.collection('utilisateurs').inserer({
      'id': 'USR100',
      'statut': 'actif',
      'identifiant': 'directeur@clinique.test',
      'nomComplet': 'Administrateur réel',
      'role': 'admin',
      'actif': true,
      'source': 'installation',
    }, prefixe: 'USR');

void main() {
  test('le jeu livré marque ses comptes, leurs agents rattachés et les soignants dérivés', () {
    final m = livre();
    expect(m.collection('utilisateurs').toutes.length, 9);
    expect(m.collection('utilisateurs').toutes.every((u) => u['fictif'] == true), isTrue);
    expect(m.collection('personnel').toutes.every((u) => u['fictif'] == true), isTrue);
    expect(m.collection('soignants').toutes.every((u) => u['fictif'] == true), isTrue);
  });

  test('build sans jeu : AUCUN compte fictif, aucun agent rattaché, aucune fiche marquée fictive', () {
    final f = fichiersLivraisonSansJeu('assets/donnees/jeu');
    for (final n in ['utilisateurs', 'personnel', 'soignants']) {
      expect(jsonDecode(f['$n.json']!), isEmpty, reason: n);
    }
    for (final e in f.entries) {
      expect(e.value, isNot(contains('"fictif":true')), reason: e.key);
    }
    expect(f.keys, isNot(contains('identifiants.json')));
    expect(f.keys, isNot(contains('tentativesConnexion.json')));
    LivraisonJeu.sansJeu = true;
    addTearDown(() => LivraisonJeu.sansJeu = false);
    final m = Magasin.depuisDossier(LivraisonJeu.collectionsLivrees(), 'assets/donnees/jeu');
    LivraisonJeu.epurerMagasin(m);
    expect(m.collection('utilisateurs').toutes, isEmpty);
    expect(m.collection('personnel').toutes, isEmpty);
    expect(m.collection('soignants').toutes, isEmpty);
  });

  test('refus nommé : la clinique n\'aurait plus d\'administrateur actif (jeu seul), et le geste le dit', () {
    final m = livre();
    for (final heritee in [true, false]) {
      final r = cfbRefusSansAdministrateur(m, regleHeritee: heritee);
      expect(r, isNotNull);
      expect(r!.code, 'sans_administrateur');
      expect(r.geste, contains('administrateur réel'));
    }
    cfbPoserReglage(m, 'reinitAutorisee', true);
    expect(() => cfbArchiverJeuDemo(m, motifDuGeste: 'Mise en service'), throwsA(isA<CfbRefusArchivage>().having((e) => e.code, 'code', 'sans_administrateur')));
    expect(m.collection('utilisateurs').archivees, isEmpty, reason: 'rien n\'est modifié');
    expect(cfbRefusSuppressionPhysique(m, motif: 'x', confirmation: 'x', second: 'x', confirme: true), isNotNull);
    // Un administrateur d'installation lève le refus.
    ajouterAdminReel(m);
    expect(cfbRefusSansAdministrateur(m, regleHeritee: true), isNull);
  });

  test('le vidage retire les 9 comptes du jeu, leurs fiches liées et leurs agents ; garde l\'administrateur d\'installation', () {
    final m = livre();
    ajouterAdminReel(m);
    m.collection('identifiants').inserer({'id': 'USR004', 'utilisateurId': 'USR004', 'hash': 'h', 'sel': 's'});
    m.collection('identifiants').inserer({'id': 'USR100', 'utilisateurId': 'USR100', 'hash': 'h2', 'sel': 's2'});
    final plan = cfbViderActivite(m, 'mise en service');
    expect(plan, isNotNull);
    expect(m.collection('utilisateurs').toutes.map((u) => u['id']), ['USR100']);
    expect(m.collection('identifiants').toutes.map((u) => u['utilisateurId']), ['USR100'], reason: 'les identifiants du compte retiré partent, pas ceux de l\'administrateur réel');
    expect(m.collection('personnel').toutes, isEmpty);
    expect(m.collection('soignants').toutes, isEmpty);
  });

  test('jamais le compte connecté, même marqué fictif ; jamais un administrateur créé par la clinique avec mot de passe', () {
    final m = livre();
    ajouterAdminReel(m);
    m.poserActeur(const Agent(utilisateurId: 'USR004', nom: 'IDOHOU Abraham', role: 'medecin'));
    // Un administrateur créé par la clinique après l'installation : ni marqué fictif, ni source « installation », mais il a un mot de passe.
    m.collection('utilisateurs').inserer({'id': 'USR200', 'statut': 'actif', 'identifiant': 'rh@clinique.test', 'nomComplet': 'Autre administrateur', 'role': 'admin', 'actif': true}, prefixe: 'USR');
    m.collection('identifiants').inserer({'id': 'USR200', 'utilisateurId': 'USR200', 'hash': 'h3', 'sel': 's3'});
    cfbViderActivite(m, 'mise en service');
    final ids = m.collection('utilisateurs').toutes.map((u) => '${u['id']}').toSet();
    expect(ids, {'USR004', 'USR100', 'USR200'});
    expect(m.collection('identifiants').toutes.map((u) => u['utilisateurId']), contains('USR200'));
  });

  test('archivage : les comptes du jeu sont ARCHIVÉS (restaurables), pas l\'administrateur d\'installation', () {
    final m = livre();
    ajouterAdminReel(m);
    cfbPoserReglage(m, 'reinitAutorisee', true);
    cfbArchiverJeuDemo(m, motifDuGeste: 'Mise en service');
    expect(m.collection('utilisateurs').actives.map((u) => u['id']), ['USR100']);
    expect(m.collection('utilisateurs').archivees.length, 0, reason: 'archivées par la mise en production : visibles de la Corbeille seulement');
    expect(m.collection('utilisateurs').archiveesAvecJeu.length, 9);
  });
}
