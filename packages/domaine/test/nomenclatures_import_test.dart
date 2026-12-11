// LES NOMENCLATURES NORMÉES (Configuration v2, 07/12/2026) : CIM-10, BI-RADS et tranches d'âge du ministère s'importent du fichier de l'utilisateur, par le moteur
// commun. Aucune nomenclature n'est livrée ; seule la graine ACR 0 à 6 existe, « à valider par le radiologue ».
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'import_test.dart' show MagasinMemoire;

List<List<Object?>> fich(JeuImport j, List<Map<String, Object?>> lignes) => [
      [for (final c in j.colonnes) c.label],
      for (final l in lignes) [for (final c in j.colonnes) l[c.cle] ?? ''],
    ];

void main() {
  test('les trois jeux sont déclarés, avec leurs écrans ajoutés par le poste', () {
    expect(jeuImportParId('pathologies-cim10')?.ecran, ecranImportPathologies);
    expect(jeuImportParId('birads')?.ecran, ecranImportBirads);
    expect(jeuImportParId('tranches-age')?.ecran, ecranImportTranchesAge);
  });

  test('CIM-10 : chaque code importé naît « à valider » ; un code tenu est refusé et nommé', () {
    final port = MagasinMemoire({
      'pathologies': [
        {'id': 'P1', 'code': 'A01', 'libelle': 'Fièvres typhoïde et paratyphoïde', 'statut': 'actif'}
      ],
      'consultations': <Object?>[],
    });
    final a = analyserFichier(jeuPathologiesCim10, fich(jeuPathologiesCim10, [
      {'code': 'A01', 'libelle': 'Fièvres typhoïde et paratyphoïde'},
      {'code': 'B50', 'libelle': 'Paludisme à Plasmodium falciparum', 'notifiable': 'Oui'},
    ]), 'cim10.csv', port);
    expect(a.problemes.any((p) => p.code == 'DOUBLON_MAGASIN' && p.motif.contains('déjà au référentiel')), isTrue);
    final b = analyserFichier(jeuPathologiesCim10, fich(jeuPathologiesCim10, [
      {'code': 'B50', 'libelle': 'Paludisme à Plasmodium falciparum', 'notifiable': 'Oui'},
    ]), 'cim10.csv', port);
    final r = appliquer(jeuPathologiesCim10, b, port);
    expect(r.ok, isTrue, reason: r.motif);
    final f = port.toutes('pathologies').firstWhere((x) => x['code'] == 'B50');
    expect(f['aValider'], isTrue);
    expect(f['notifiable'], isTrue);
    expect(f['chapitre'], 'autres');
  });

  test('BI-RADS : graine ACR 0 à 6 « à valider » tant qu’aucune catégorie n’est tenue ; l’import la remplace', () {
    final graine = biradsCategories(const [], biradsMammographie);
    expect([for (final c in graine) c.code], ['0', '1', '2', '3', '4', '5', '6']);
    expect(graine.every((c) => c.aValider && c.conduite.isEmpty), isTrue);
    expect(graine.first.affichage, contains('adopté par la Direction, à contresigner par le radiologue'), reason: 'validations du 08/12/2026 (VM-16)');

    final port = MagasinMemoire({colCategoriesBirads: <Object?>[]});
    final a = analyserFichier(jeuBirads, fich(jeuBirads, [
      {'modalite': 'Mammographie', 'categorie': '4a', 'libelle': 'Faible suspicion', 'conduite': 'Biopsie'},
      {'modalite': 'Mammographie', 'categorie': '7', 'libelle': 'Inconnue'},
    ]), 'birads.csv', port);
    expect(a.problemes.where((p) => p.niveau == importRefus).length, 1, reason: 'la catégorie 7 n’existe pas');
    final b = analyserFichier(jeuBirads, fich(jeuBirads, [
      {'modalite': 'Mammographie', 'categorie': '4a', 'libelle': 'Faible suspicion', 'conduite': 'Biopsie'},
    ]), 'birads.csv', port);
    expect(appliquer(jeuBirads, b, port).ok, isTrue);
    final tenues = biradsCategories(port.toutes(colCategoriesBirads), biradsMammographie);
    expect([for (final c in tenues) c.code], ['4A']);
    expect(tenues.single.aValider, isFalse);
    // L'échographie mammaire garde la graine tant qu'elle n'a rien.
    expect(biradsCategories(port.toutes(colCategoriesBirads), biradsEchographieMammaire), hasLength(7));
  });

  test('BI-RADS : la modalité du compte rendu', () {
    expect(biradsModaliteDe('mammographie', null), biradsMammographie);
    expect(biradsModaliteDe('echographie', {'code': 'ECHO-SEIN', 'label': 'Échographie mammaire'}), biradsEchographieMammaire);
    expect(biradsModaliteDe('echographie', {'code': 'ECHO-PELV', 'label': 'Échographie pelvienne'}), isNull);
    expect(biradsModaliteDe('radiographie', null), isNull);
    expect(biradsCodeValide('4C'), isTrue);
    expect(biradsCodeValide('7'), isFalse);
  });

  test('tranches d’âge : le fichier devient UNE version datée du réglage, la précédente reste', () {
    final port = MagasinMemoire({parCollectionParametres: <Object?>[]}, jourFixe: '2026-12-07');
    final a = analyserFichier(jeuTranchesAge, fich(jeuTranchesAge, [
      {'debut': 0},
      {'debut': 1},
      {'debut': 5},
      {'debut': 15},
      {'debut': 25},
    ]), 'tranches.csv', port);
    final r = appliquer(jeuTranchesAge, a, port);
    expect(r.ok, isTrue, reason: r.motif);
    final v = port.toutes(parCollectionParametres).single;
    expect(v['cle'], cleTranchesAgeMorbidite);
    expect(v['valeur'], '1; 5; 15; 25');
    expect(v['dateEffet'], '2026-12-07');
    expect(csTranchesAgeMorbidite(v['valeur']), [1, 5, 15, 25]);

    final seul = analyserFichier(jeuTranchesAge, fich(jeuTranchesAge, [
      {'debut': 0, 'libelle': 'Tous âges'}
    ]), 'tranches.csv', MagasinMemoire({parCollectionParametres: <Object?>[]}));
    expect(seul.problemes.any((p) => p.code == 'TRANCHES_INSUFFISANTES'), isTrue, reason: 'aucune tranche n’est inventée');
  });
}
