// NUMÉRO DES CERTIFICATS (Direction, 07/12/2026) : le segment « /DA/ » devient « /DIR/ » pour les numéros FUTURS ; une pièce déjà émise garde sa référence.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  const deces = PatTypePiece('TPC-CMDC', 'CMDC', 'Certificat médical de décès', 'DA', null, null, null);
  const nci = PatTypePiece('TPC-CMNCI', 'CMNCI', 'Certificat de non contre-indication', 'DM/DA', null, null, null);
  const aptitude = PatTypePiece('TPC-CMAP', 'CMAP', 'Certificat médical d’aptitude', 'DG/DE', null, null, null);

  test('un numéro futur porte « DIR » à la place de « DA », jamais « DA »', () {
    final r = patNumeroter(deces, const [], 2026).reference;
    expect(r, contains('/DIR/2026'));
    expect(r.split('/'), isNot(contains('DA')));
    expect(patNumeroter(nci, const [], 2026).reference, contains('/DM/DIR/2026'));
  });

  test('les autres segments ne changent pas', () {
    expect(patNumeroter(aptitude, const [], 2026).reference, contains('/DG/DE/2026'));
    expect(patSegmentDirection('CN'), 'CN');
  });

  test('une pièce déjà émise garde sa référence : seul le rang suivant est calculé, rien n’est réécrit', () {
    final emise = <String, Object?>{'sigle': 'CMDC', 'annee': 2026, 'reference': 'CMDC 001/001/X/DA/2026'};
    final pieces = [emise];
    final r = patNumeroter(deces, pieces, 2026);
    expect(r.numero, 2);
    expect(r.reference, contains('002/002'));
    expect(r.reference, contains('/DIR/2026'));
    expect(emise['reference'], 'CMDC 001/001/X/DA/2026');
  });

  test('le modèle de numérotation affiché suit le même segment', () {
    expect(cfaNumerotationPiece({'sigle': 'CMDC', 'direction': 'DA'}, 2026), endsWith('/DIR/2026'));
  });
}
