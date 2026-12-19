// Direction, 23/11/2026 : une prestation d'une spécialité réalisée par un prestataire externe (modèle de M10 réutilisé, aucun second modèle).
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  final prestataires = <Map<String, Object?>>[
    {'id': 'PRE1', 'nom': 'Cardiologue Étienne', 'statut': 'actif', 'tarifActe': 12000, 'tarifAFournir': false},
    {'id': 'PRE2', 'nom': 'Vacataire sans tarif', 'statut': 'actif', 'tarifActe': 0, 'tarifAFournir': true},
    {'id': 'PRE3', 'nom': 'Ancien', 'statut': 'archive', 'tarifActe': 5000},
  ];

  group('le prestataire', () {
    test('un prestataire de la liste ; un archivé ou inconnu est refusé et nommé', () {
      expect(specResoudrePrestataire('PRE1', prestataires: prestataires).prestataire!.nom, 'Cardiologue Étienne');
      expect(specResoudrePrestataire('PRE3', prestataires: prestataires).refus?.code, 'PRESTATAIRE_REQUIS');
      expect(specResoudrePrestataire('', prestataires: prestataires).refus?.geste, contains('Autre prestataire'));
    });

    test('« Autre prestataire… » : nom nouveau à créer (tarif à fournir) ; nom connu sans accent ni casse retrouvé ; nom vide refusé', () {
      final neuf = specResoudrePrestataire(specChoixAutrePrestataire, nomLibre: 'Dr Nouveau', prestataires: prestataires).prestataire!;
      expect([neuf.nouveau, neuf.id, neuf.tarifAFournir], [true, null, true]);
      final connu = specResoudrePrestataire(specChoixAutrePrestataire, nomLibre: ' cardiologue etienne ', prestataires: prestataires).prestataire!;
      expect([connu.nouveau, connu.id], [false, 'PRE1']);
      expect(specResoudrePrestataire(specChoixAutrePrestataire, nomLibre: '  ', prestataires: prestataires).refus?.code, 'PRESTATAIRE_NOM_REQUIS');
      expect(specResoudrePrestataire(specChoixAutrePrestataire, nomLibre: 'Ancien', prestataires: prestataires).prestataire!.nouveau, isTrue, reason: 'un archivé ne se retrouve pas');
    });
  });

  group('la rémunération : tarif par acte de M10, jamais inventée', () {
    SpecPrestataireRetenu p(String id) => specResoudrePrestataire(id, prestataires: prestataires).prestataire!;

    test('vide : le tarif par acte du prestataire ; sans tarif remis : « à valider », jamais zéro', () {
      final a = specRemunerationExterne(p('PRE1'), '');
      expect([a.montant, a.aValider, a.source], [12000, false, 'tarif par acte du prestataire']);
      final b = specRemunerationExterne(p('PRE2'), null);
      expect([b.montant, b.aValider], [null, true]);
    });

    test('un montant saisi l\'emporte ; illisible ou négatif : refus nommé', () {
      expect(specRemunerationExterne(p('PRE1'), '15 000').montant, 15000);
      expect(specRemunerationExterne(p('PRE1'), '0').montant, 0, reason: 'un zéro saisi est une décision, pas un oubli');
      expect(specRemunerationExterne(p('PRE1'), 'abc').refus?.code, 'REMUNERATION_INVALIDE');
      expect(specRemunerationExterne(p('PRE1'), '-3').refus?.code, 'REMUNERATION_INVALIDE');
    });
  });

  test('la fiche d\'un prestataire créé suit le modèle de M10 ; la ligne de lecture dit le prestataire et la rémunération', () {
    final f = specFichePrestataireNouveau('Dr Nouveau', reference: 'PE-0099', specialiteClinique: 'Cardiologie');
    expect([f['tarifAFournir'], f['tarifActe'], f['actesRealises'], f['factureNormalisee'], f['reference']], [true, 0, 0, false, 'PE-0099']);
    expect(specLibelleRealisePar({'realisePar': specRealiseParClinique}), isNull);
    final champs = specChampsPrestationExterne(
        prestataire: SpecPrestataireRetenu('PRE1', 'Cardiologue Étienne'),
        prestataireId: 'PRE1',
        remuneration: specRemunerationExterne(SpecPrestataireRetenu('PRE1', 'X', tarifActe: 12000), ''),
        reference: 'FAC-1');
    expect(champs['realisePar'], 'externe');
    expect(specLibelleRealisePar(champs), allOf(contains('Cardiologue Étienne'), contains('rémunération'), contains('FAC-1')));
    expect(specLibelleRealisePar({...champs, 'remunerationPrestataire': null, 'remunerationAValider': true}), contains('à valider'));
  });
}
