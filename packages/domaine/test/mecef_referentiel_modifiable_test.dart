// Décision de l'utilisateur du 10/12/2026 : le référentiel e-MCF se MODIFIE à l'écran (ajouter, modifier, archiver une entrée ; nouvelle version datée ; RG-14).
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

const base = ReferentielEmcf(
  dateEffet: '2026-11-01',
  typesFacture: [EntreeEmcf('T1', libelle: 'Vente'), EntreeEmcf('T2', libelle: 'Avoir', avoir: true)],
  groupesTaxe: [EntreeEmcf('G1')],
  groupesAib: [],
  modesPaiement: [EntreeEmcf('M1', libelle: 'Espèces')],
  source: 'Source d’essai',
);

void main() {
  test('ajouter une entrée : code obligatoire, sans doublon', () {
    final r = referentielEmcfAjouter(base, 'modesPaiement', 'M2', libelle: 'Mobile');
    expect(r.ok, isTrue);
    expect(r.referentiel!.codesModesPaiement, ['M1', 'M2']);
    expect(referentielEmcfAjouter(base, 'modesPaiement', ' ').refus!.code, 'CODE_ABSENT');
    expect(referentielEmcfAjouter(base, 'modesPaiement', 'M1').refus!.code, 'CODE_EN_DOUBLE');
  });

  test('modifier le libellé : le code est gardé', () {
    final r = referentielEmcfModifier(base, 'typesFacture', 'T1', libelle: 'Vente au comptant');
    expect(r.referentiel!.typesFacture.first.libelle, 'Vente au comptant');
    expect(r.referentiel!.typesFacture.first.code, 'T1');
  });

  test('archiver (RG-14) : l’entrée n’est plus acceptée mais reste écrite ; restaurer ; une liste obligatoire ne se vide pas', () {
    final a = referentielEmcfArchiver(base, 'typesFacture', 'T2').referentiel!;
    expect(a.typeConnu('T2'), isFalse, reason: 'une entrée archivée n’est plus acceptée');
    final fiche = a.toFiche(id: 'X');
    expect((fiche['typesFacture'] as List).any((e) => (e as Map)['code'] == 'T2' && e['archive'] == true), isTrue, reason: 'jamais supprimée');
    final relue = ReferentielEmcf.depuisFiche(fiche)!;
    expect(relue.codesTypesFacture, ['T1']);
    expect(relue.archivees['typesFacture']!.single.code, 'T2');
    expect(referentielEmcfRestaurer(relue, 'typesFacture', 'T2').referentiel!.typeConnu('T2'), isTrue);
    expect(referentielEmcfArchiver(base, 'modesPaiement', 'M1').refus!.code, 'LISTE_VIDE');
    expect(referentielEmcfAjouter(a, 'typesFacture', 'T2').refus!.code, 'CODE_ARCHIVE');
  });

  test('nouvelle version : date d’effet et source obligatoires ; elle s’applique à sa date', () {
    expect(referentielEmcfNouvelleVersion(base, dateEffet: '10/12/2026', source: 'x').refus!.code, 'DATE_EFFET_INVALIDE');
    expect(referentielEmcfNouvelleVersion(base, dateEffet: '2026-12-10', source: ' ').refus!.code, 'SOURCE_ABSENTE');
    final v = referentielEmcfNouvelleVersion(referentielEmcfAjouter(base, 'modesPaiement', 'M2').referentiel!, dateEffet: '2026-12-10', source: 'Saisie de la clinique').referentiel!;
    final fiches = [base.toFiche(id: 'A'), v.toFiche(id: 'B')];
    expect(ReferentielEmcf.enVigueur(fiches, '2026-12-09')!.codesModesPaiement, ['M1']);
    expect(ReferentielEmcf.enVigueur(fiches, '2026-12-10')!.codesModesPaiement, ['M1', 'M2']);
    expect(ReferentielEmcf.enVigueur(fiches, '2026-12-10')!.source, 'Saisie de la clinique');
  });
}
