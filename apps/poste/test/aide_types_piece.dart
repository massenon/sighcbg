import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';

/// LES TYPES DE PIÈCES DE TEST (Direction, 25/11/2026 : le jeu livré n'en porte plus aucun et le code n'en amorce plus) : chaque test qui a besoin de types les FABRIQUE ici, dans son magasin.
/// Trois types à trame (repos, initial, guérison), au sigle libre, et la fiche d'aptitude de la médecine du travail (prestation MT-FAP) si le magasin ne l'a pas. Quand le magasin porte un
/// référentiel de prix, les prestations de grille des trois types y sont ouvertes SANS PRIX (« prix à valider ») si elles n'existent pas. Rien n'est écrasé. Rend le nombre de fiches posées.
int poserTypesPieceDeTest(Magasin m) {
  final col = m.collection('typesPiece');
  final tarifs = m.collection(tarCollectionTarifs);
  final codes = {for (final t in tarifs.toutes) '${t['code']}'};
  var n = 0;
  for (final f in typesPieceDeTest) {
    if (col.parId(f['id']) == null) {
      col.ajouterSansJournal({...f});
      n++;
    }
    final code = '${f['tarifCode']}';
    if (f['trame'] != null && tarifs.toutes.isNotEmpty && !codes.contains(code)) {
      tarifs.ajouterSansJournal({
        'id': code, 'code': code, 'codeGrille': code, 'codesAlias': [code], 'libelle': f['libelle'], 'famille': 'CERTIFICAT', 'statut': 'actif', 'typePieceId': f['id'], 'aValider': true, //
        'source': 'Prestation de test sans prix (prix à valider).',
      });
      n++;
    }
  }
  return n;
}

/// Les fiches posées par [poserTypesPieceDeTest].
const List<Map<String, Object?>> typesPieceDeTest = [
  {'id': 'TPC15', 'sigle': 'FAP', 'libelle': 'Fiche d’aptitude (médecine du travail)', 'direction': 'DM/DA', 'tarifCode': 'MT-FAP', 'statut': 'actif'},
  {'id': 'TPC17', 'sigle': 'CRP', 'libelle': 'Certificat de repos', 'direction': 'DG/DE', 'tarifCode': 'CERT-REP', 'trame': 'repos', 'statut': 'actif'},
  {'id': 'TPC18', 'sigle': 'CIN', 'libelle': 'Certificat initial', 'direction': 'DG/DE', 'tarifCode': 'CERT-INI', 'trame': 'initial', 'statut': 'actif'},
  {'id': 'TPC19', 'sigle': 'CGU', 'libelle': 'Certificat de guérison', 'direction': 'DG/DE', 'tarifCode': 'CERT-GUE', 'trame': 'guerison', 'statut': 'actif'},
];
