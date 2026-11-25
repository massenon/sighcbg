// LE CLASSEUR DES TYPES DE PIÈCES CERTIFIANTES (Direction, 25/11/2026) : le jeu livré est vidé, le classeur exporté se RECHARGE À L'IDENTIQUE par l'import « types-piece ». Aller-retour sur des
// types FABRIQUÉS ici (le code ne porte plus aucune liste de types) : collision de sigle, trame, examens, signataire, délai, « à valider », texte riche et ancien texte simple ; refus nommés
// (variable inconnue avec la plus proche, geste réservé du texte, pièce déjà tenue).
import 'dart:convert';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'import_test.dart' show MagasinMemoire;

typedef Fiche = Map<String, Object?>;

String _delta(String texte) => jsonEncode([
      {'insert': '$texte\n'}
    ]);

/// Des types de TEST (jamais ceux d'une clinique) qui couvrent chaque champ importable.
final List<Fiche> _types = [
  {'id': 'T-A', 'sigle': 'TSA', 'libelle': 'Attestation de test à trame', 'direction': 'DG/DE', 'tarifCode': 'CERT-TSA', 'trame': 'grossesse', 'statut': 'actif'},
  {'id': 'T-B', 'sigle': 'TSB', 'libelle': 'Certificat de test sans tarif', 'direction': 'DA', 'statut': 'actif'},
  {'id': 'T-C1', 'sigle': 'TSC', 'libelle': 'Premier certificat au sigle partagé', 'direction': 'DG/DE', 'statut': 'actif'},
  {'id': 'T-C2', 'sigle': 'TSC', 'libelle': 'Second certificat au sigle partagé', 'direction': 'DG/DE', 'statut': 'actif'},
  {'id': 'T-D', 'sigle': 'TSD', 'libelle': 'Pièce de test depuis des résultats', 'direction': 'CN', 'examens': ['LAB-X', 'LAB-Y'], 'statut': 'actif'},
  {'id': 'T-E', 'sigle': 'TSE', 'libelle': 'Pièce de test sans signataire', 'direction': 'DM/DA', 'exigeSignataire': false, 'delaiValiditeJours': 30, 'statut': 'actif'},
  {'id': 'T-F', 'sigle': 'TSF', 'libelle': 'Type de test à valider', 'direction': 'DG/DE', 'tarifCode': 'CERT-TSF', 'trame': 'repos', 'aValider': true, 'motifAValider': 'Sigle proposé, à valider.', 'statut': 'actif'},
];

/// Les textes en vigueur de test : un texte riche avec variables pour T-B, un ancien texte simple pour T-E (converti en document riche à l'export).
final Map<String, String> _textes = {
  'T-B': _delta('Je soussigné {{medecin_signataire}} certifie que {{patient_nom_complet}} a été examiné(e) le {{date_examen}}.'),
  'T-E': texteRicheDepuisTexte('Ancien texte simple, sans variable.'),
};

/// Le classeur, comme l'outil d'export l'écrit : l'en-tête du modèle, puis une ligne par type, les choix écrits par leur LIBELLÉ.
List<List<Object?>> _classeur(List<Fiche> types, Map<String, String> textes) {
  final cols = jeuTypesPiece.colonnesPour(const {});
  Object? cellule(ColonneImport c, Map<String, Object?> v) {
    final x = v[c.cle];
    if (x == null) return '';
    if (c.type == 'liste') return c.liste!(null).firstWhere((o) => o.valeur == '$x').label;
    return x;
  }

  return [
    [for (final c in cols) c.label],
    for (final t in types) [for (final c in cols) cellule(c, lignesImportTypePiece(t, texte: textes['${t['id']}']))],
  ];
}

void main() {
  test('les colonnes du classeur sont exactement les champs que l’export écrit (une seule définition)', () {
    expect({for (final c in jeuTypesPiece.colonnes) c.cle}, lignesImportTypePiece(_types.first).keys.toSet());
    expect(jeuImportParId('types-piece'), same(jeuTypesPiece));
    expect(jeuImportParEcran('imp-types-piece'), same(jeuTypesPiece));
    expect(jeuTypesPiece.restreint, isFalse);
    expect(jeuTypesPiece.cibles, ['typesPiece', colModelesCertificat]);
  });

  test('ALLER-RETOUR : le classeur exporté se recharge À L’IDENTIQUE sur un poste sans aucun type (champs et textes en vigueur)', () {
    final port = MagasinMemoire({}, jourFixe: '2026-11-25');
    final a = analyserFichier(jeuTypesPiece, _classeur(_types, _textes), 'types-pieces-certifiantes.xlsx', port);
    expect(a.problemes.where((p) => p.niveau == importRefus).map((p) => '${p.code} ${p.motif}'), isEmpty);
    final r = appliquer(jeuTypesPiece, a, port);
    expect(r.ok, isTrue, reason: '${r.code} ${r.motif}');
    final importes = port.toutes('typesPiece');
    expect(importes.length, _types.length);
    final versions = port.toutes(colModelesCertificat);
    for (final t in _types) {
      final i = importes.firstWhere((x) => x['libelle'] == t['libelle']);
      final textei = patModeleEnVigueur(patCleModele('${i['id']}', patTrameDuType('${i['id']}', i)), versions, '2026-11-25')?['corps'];
      // même ligne de classeur : tous les champs importables, texte compris
      expect(lignesImportTypePiece(i, texte: textei as String?), lignesImportTypePiece(t, texte: _textes['${t['id']}']), reason: '${t['id']}');
    }
    // le texte devient une version datée du jour de l'import, motif dit
    expect(versions.length, 2);
    expect(versions.every((v) => v['dateEffet'] == '2026-11-25' && v['motif'] == motifTexteImporteTypePiece && v['version'] == 1), isTrue);
    // ré-importer le même classeur sur ce poste : chaque pièce est déjà tenue, refus nommé, rien n'est doublé
    final b = analyserFichier(jeuTypesPiece, _classeur(_types, _textes), 'types-pieces-certifiantes.xlsx', port);
    expect(b.accepte, isFalse);
    expect(b.problemes.where((p) => p.code == 'DOUBLON_MAGASIN').length, _types.length);
    // un AUTRE fichier qui reprend une pièce tenue (même sigle, intitulé, direction) : refus nommé
    final c = analyserFichier(jeuTypesPiece, _classeur([{..._types[1], 'motifAValider': 'autre fichier'}], const {}), 'autre.xlsx', port);
    expect(c.accepte, isFalse);
    expect(c.problemes.map((p) => p.code), contains('DOUBLON_MAGASIN'));
  });

  test('le texte en vigueur : une variable inconnue est REFUSÉE nommément, avec la plus proche du moteur ; sans le geste réservé, refus nommé', () {
    final faux = _classeur([_types[1]], {'T-B': _delta('Je soussigné {{medecin_signatair}}.')});
    final a = analyserFichier(jeuTypesPiece, faux, 'f.xlsx', MagasinMemoire({}, jourFixe: '2026-11-25'));
    final p = a.problemes.firstWhere((x) => x.code == codeVariableInconnue);
    expect(p.motif, contains('{{medecin_signatair}} (la plus proche : {{medecin_signataire}}'));
    final sansGeste = MagasinMemoire({}, jourFixe: '2026-11-25', profilFixe: ProfilImport(role: 'x', droitEcran: (_) => const Droit(voir: true, editer: true, annuler: false)));
    final b = analyserFichier(jeuTypesPiece, _classeur([_types[1]], _textes), 'f.xlsx', sansGeste);
    expect(b.problemes.map((x) => x.code), contains('GESTE_RESERVE'));
    // le même type SANS texte s'importe sans le geste
    final c = analyserFichier(jeuTypesPiece, _classeur([_types[1]], const {}), 'f.xlsx', sansGeste);
    expect(c.accepte, isTrue, reason: c.problemes.map((x) => x.code).join(', '));
  });
}
