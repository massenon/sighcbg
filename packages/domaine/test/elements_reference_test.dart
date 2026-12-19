// Les éléments de référence enrichissables (23/11/2026) : allergies, antécédents, natures de visite. La liste en vigueur = la graine du paramètre corrigée par les fiches ;
// une saisie libre l'enrichit ; un doublon est refusé et nommé ; archiver masque, jamais ne supprime.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

Map<String, Object?> f(String id, String liste, String libelle, {String? graine, String statut = 'actif'}) =>
    {'id': id, 'liste': liste, 'libelle': libelle, if (graine != null) 'graine': graine, 'statut': statut};

void main() {
  tearDown(ElementsReference.debrancher);
  const graine = ['Pénicilline', 'Arachide', 'Aucune allergie connue'];

  test('sans fiche : la graine telle quelle ; « Aucune… » reste en dernier', () {
    expect(ElementsReference.valeurs('allergies', graine, enFin: ['Aucune allergie connue'], fiches: const []), graine);
  });

  test('une fiche ajoutée enrichit la liste, avant « Aucune… » ; une fiche archivée masque ; une renommée remplace la valeur d’attente', () {
    final l = ElementsReference.valeurs('allergies', graine, enFin: ['Aucune allergie connue'], fiches: [
      f('E1', 'allergies', 'Latex'),
      f('E2', 'allergies', 'Arachide', graine: 'Arachide', statut: 'archive'),
      f('E3', 'allergies', 'Pénicillines', graine: 'Pénicilline'),
      f('E4', 'antecedents', 'Asthme'),
    ]);
    expect(l, ['Pénicillines', 'Latex', 'Aucune allergie connue']);
  });

  test('refAAmorcer : une fiche par valeur d’attente non portée, sans l’absence d’élément ; idempotent', () {
    final a = refAAmorcer('allergies', graine, const [], exclure: ['Aucune allergie connue']);
    expect(a.map((x) => x['libelle']), ['Pénicilline', 'Arachide']);
    expect(a.every((x) => x['graine'] == x['libelle'] && x['statut'] == 'actif'), isTrue);
    expect(refAAmorcer('allergies', graine, a, exclure: ['Aucune allergie connue']), isEmpty);
  });

  test('doublon refusé et nommé (sans accent ni casse), élément archivé nommé, libellé vide refusé ; la modification ne se refuse pas elle-même', () {
    final ex = [f('E1', 'allergies', 'Latex'), f('E2', 'allergies', 'Iode', statut: 'archive')];
    expect(refRefuser('allergies', ' latex ', ex)?.code, 'ELEMENT_DOUBLON');
    expect(refRefuser('allergies', 'IODE', ex)?.code, 'ELEMENT_ARCHIVE_EXISTANT');
    expect(refRefuser('allergies', 'pénicilline', ex, graine: graine)?.code, 'ELEMENT_DOUBLON', reason: 'la valeur d’attente compte comme présente');
    expect(refRefuser('allergies', '  ', ex)?.code, 'ELEMENT_SANS_LIBELLE');
    expect(refRefuser('allergies', 'Latex', ex, sauf: 'E1'), isNull);
    expect(refRefuser('antecedents', 'Latex', ex), isNull, reason: 'les listes sont indépendantes');
    expect(refRefuser('allergies', 'Gluten', ex)?.geste, isNull);
  });

  test('saisie libre : libellé canonique, doublons écartés, sans accent ni casse', () {
    expect(refNouvelles(['  poisson  fumé', 'POISSON fumé', 'latex', 'Arachide'], ['Latex', 'Arachide']), ['Poisson fumé']);
    expect(refCodeNature('Visite de pré-reprise'), 'autre-visite-de-pre-reprise');
  });

  test('patAllergies et patAntecedents lisent la collection branchée', () {
    ElementsReference.brancher(() => [f('E1', 'allergies', 'Latex'), f('E2', 'antecedents', 'Goutte')]);
    expect(patAllergies, contains('Latex'));
    expect(patAllergies.last, 'Aucune allergie connue');
    expect(patAntecedents, contains('Goutte'));
    expect(patAntecedents.last, 'Aucun antécédent notable');
  });
}
