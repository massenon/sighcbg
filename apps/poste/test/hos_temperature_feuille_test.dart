import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/impression/pdf.dart';
import 'package:sigh_poste/impression/piece.dart';
import 'package:sigh_poste/modules/m3/hos_temperature_imprimee.dart';

import 'aide_polices.dart';

/// LA FEUILLE DE TEMPÉRATURE PAPIER (Direction, 29/11/2026) : le cartouche d'identité, la grille de sept jours, les échelles, le report des relevés, une feuille de plus au-delà de sept jours, et un PDF qui se
/// produit. Données d'ESSAI (patient fictif).
final admission = <String, Object?>{'id': 'ADM1', 'patient': 'ESSAI Patient', 'patientCode': 'CBG/9/26', 'chambre': 'A2', 'lit': 'A2 LIT1', 'patientId': 'PAT1'};
final patient = <String, Object?>{'id': 'PAT1', 'nom': 'ESSAI', 'prenom': 'Patient Un', 'sexe': 'F', 'dateNaissance': '1990-05-10'};

List<Map<String, Object?>> releves() => [
      for (var j = 0; j < 9; j++)
        for (final (h, t) in [('08:00', 37.0 + j * 0.2), ('13:00', 38.0), ('19:00', 39.5)])
          <String, Object?>{
            'date': '2026-11-${(10 + j).toString().padLeft(2, '0')}',
            'heure': h,
            'temperature': t,
            'tensionSys': 12,
            'tensionDia': 8,
            'fc': 90 + j,
            'fr': 20,
            'diurese': 1200,
            'poids': 60,
            'taille': 164,
          },
    ];

void main() {
  setUpAll(chargerPolices);

  test('une feuille de sept jours : cartouche, grille, échelles et relevés reportés ; neuf jours donnent deux feuilles', () {
    final blocs = blocsFeuilleTemperature(admission: admission, patient: patient, releves: releves(), auj: DateTime(2026, 11, 29));
    expect(blocs.whereType<BlocDessin>().length, 2, reason: 'neuf jours de relevés : une feuille de sept jours, puis une seconde');
    expect(blocs.whereType<SautDePage>().length, 1);
    final texte = PieceA4(titre: 'FEUILLE DE TEMPÉRATURE', reference: 'R', utilisateur: 'U', edite: DateTime(2026, 11, 29), blocs: blocs).textesImprimes.join('\n');
    for (final attendu in ['NOM : ', 'PRÉNOMS : ', 'ÂGE : ', 'SEXE : ', 'CHAMBRE : ', 'LIT : ', 'POIDS : ', 'TAILLE : ', 'IMC : ', 'MÉDECIN TRAITANT : ', 'SERVICE : ', 'N° DOSSIER : ', 'ANNÉE : ', 'MOIS : ', 'Légende']) {
      expect(texte, contains(attendu));
    }
    expect(texte, contains('ESSAI'));
    expect(texte, contains('Patient Un'));
    expect(texte, contains('CBG/9/26'));
    expect(texte, contains('A2 LIT1'));
    final grille = blocs.whereType<BlocDessin>().first;
    final textes = grille.primitives.whereType<TexteD>().map((t) => t.texte).toList();
    for (final x in ['DATE', 'TA', 'POULS', 'T', 'FR', 'DIUR', 'M', 'Mi', 'S', '41', '36', '180', '60', '2,5 L', '0,5 L', '10/11', '16/11', 'NOM DE L’INFIRMIÈRE/ER']) {
      expect(textes, contains(x), reason: x);
    }
    expect(textes.where((t) => t == 'M').length, 7, reason: 'sept jours, un matin chacun');
    // 7 jours × 3 relevés : 21 températures (points pleins), 21 pouls (croix), 21 diurèses (cercles creux), 21 FR (carrés).
    expect(grille.primitives.whereType<CercleD>().where((c) => c.plein).length, 21);
    expect(grille.primitives.whereType<CroixD>().length, 21);
    expect(grille.primitives.whereType<CercleD>().where((c) => !c.plein).length, 21);
    expect(grille.primitives.whereType<RectD>().where((r) => r.remplissage == 0).length, 21);
    final seconde = blocs.whereType<BlocDessin>().last;
    expect(seconde.primitives.whereType<CercleD>().where((c) => c.plein).length, 6, reason: 'les 17 et 18 novembre : 2 jours × 3 relevés');
    final dateSeconde = seconde.primitives.whereType<TexteD>().map((t) => t.texte);
    expect(dateSeconde, contains('17/11'));
  });

  test('un séjour sans relevé : une feuille vierge, dates à écrire à la main', () {
    final blocs = blocsFeuilleTemperature(admission: admission, patient: null, releves: const [], auj: DateTime(2026, 11, 29));
    expect(blocs.whereType<BlocDessin>().length, 1);
    final grille = blocs.whereType<BlocDessin>().single;
    expect(grille.primitives.whereType<CercleD>(), isEmpty);
    expect(grille.primitives.whereType<TexteD>().map((t) => t.texte).where((t) => RegExp(r'^\d\d/\d\d$').hasMatch(t)), isEmpty);
    final texte = PieceA4(titre: 'T', reference: 'R', utilisateur: 'U', edite: DateTime(2026, 11, 29), blocs: blocs).textesImprimes.join('\n');
    expect(texte, contains('ESSAI Patient'), reason: 'sans fiche patient, le nom de l\'admission');
  });

  testWidgets('le PDF se produit', (t) async {
    final piece = PieceA4(
        titre: 'FEUILLE DE TEMPÉRATURE',
        reference: 'R',
        utilisateur: 'U',
        edite: DateTime(2026, 11, 29, 10),
        lieuDate: false,
        blocs: blocsFeuilleTemperature(admission: admission, patient: patient, releves: releves(), auj: DateTime(2026, 11, 29)));
    final octets = await t.runAsync(() async => pdfA4(piece, await PolicesPdf.charger()));
    expect(octets!.length, greaterThan(8000));
    final sortie = Platform.environment['SIGH_FORM_SORTIE'];
    if (sortie != null) File('$sortie/feuille-temperature.pdf').writeAsBytesSync(octets);
  });
}
