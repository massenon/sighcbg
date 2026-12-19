import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/certificats_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';

/// LES CERTIFICATS ADOPTÉS D'OFFICE À L'INSTALLATION (décision du 10/12/2026) : au démarrage de la mère, les types de pièce sans texte reçoivent le modèle proposé, « à valider par le
/// Directeur Médical » ; rejoué sans doublon ; un texte déjà là ou retiré par la clinique n'est jamais touché. Données d'ESSAI (aucun patient).
Magasin neuf() {
  final m = Magasin.depuisDossier(Magasin.collectionsDuJeu, 'assets/donnees/jeu');
  m.collection('typesPiece').remplacerContenu(const []);
  m.collection(colModelesCertificat).remplacerContenu(const []);
  CertificatsPoste.amorcer(m, horloge: () => DateTime(2026, 12, 10, 9));
  return m;
}

void main() {
  test('premier démarrage : chaque type sans texte qui a un modèle reçoit sa version, datée du jour, à valider par le Directeur Médical', () {
    final m = neuf();
    final n = CertificatsPoste.adopterModelesProposes(m, horloge: () => DateTime(2026, 12, 10, 9));
    final v = m.collection(colModelesCertificat).actives;
    expect(n, greaterThan(0));
    expect(v, hasLength(n));
    for (final x in v) {
      expect(x['aValider'], isTrue);
      expect('${x['motifAValider']}', contains('à valider par le Directeur Médical'));
      expect(x['dateEffet'], '2026-12-10');
      expect('${x['modelePropose'] ?? ''}', isNotEmpty);
    }
    expect(v.map((x) => x['trame']).toSet(), hasLength(n), reason: 'une version par type, jamais deux');
    expect(m.collection('audit').toutes.where((j) => '${j['action']}'.contains('Adoption d’office')), hasLength(1), reason: 'RG-12 : l’adoption est journalisée');
  });

  test('chaque démarrage suivant : rien de plus (aucun doublon) ; un type ajouté depuis reçoit le sien', () {
    final m = neuf();
    final n = CertificatsPoste.adopterModelesProposes(m, horloge: () => DateTime(2026, 12, 10, 9));
    expect(CertificatsPoste.adopterModelesProposes(m, horloge: () => DateTime(2026, 12, 11, 9)), 0);
    expect(m.collection(colModelesCertificat).toutes, hasLength(n));
    m.collection('typesPiece').inserer({'id': 'TPC-ESSAI-DC', 'statut': 'actif', 'sigle': 'CMDX', 'libelle': 'Certificat médical de décès', 'direction': 'DIR'});
    expect(CertificatsPoste.adopterModelesProposes(m, horloge: () => DateTime(2026, 12, 12, 9)), 1);
    expect(m.collection(colModelesCertificat).actives.where((x) => x['trame'] == 'TPC-ESSAI-DC').single['dateEffet'], '2026-12-12');
  });

  test('un texte retiré (archivé) par la clinique ne revient pas ; un texte réglé n’est jamais écrasé', () {
    final m = neuf();
    CertificatsPoste.adopterModelesProposes(m, horloge: () => DateTime(2026, 12, 10, 9));
    final col = m.collection(colModelesCertificat);
    final premiere = col.actives.first;
    col.archiver(premiere['id']);
    final corpsAutre = col.actives.last['corps'];
    expect(CertificatsPoste.adopterModelesProposes(m, horloge: () => DateTime(2026, 12, 11, 9)), 0);
    expect(col.actives.where((x) => x['trame'] == premiere['trame']), isEmpty);
    expect(col.actives.last['corps'], corpsAutre);
  });

  test('branché dans main.dart : à la mère, juste après le semis des paramètres (semerDefauts)', () {
    final src = File('lib/main.dart').readAsStringSync();
    final semis = src.indexOf("serviceParametres(magasin, auteur: () => 'Poste mère')..semerDefauts()");
    final adoption = src.indexOf('CertificatsPoste.adopterModelesProposes(magasin)');
    final publication = src.indexOf('void demarrerPublication()');
    expect(semis, greaterThan(0));
    expect(adoption, greaterThan(semis), reason: 'après semerDefauts()');
    expect(publication, lessThan(semis), reason: 'dans le démarrage de la publication de la mère, jamais sur un fileul');
  });
}
