import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/impression/pdf.dart';
import 'package:sigh_poste/impression/piece.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/m3/hos_temperature_imprimee.dart';
import 'package:sigh_poste/modules/m3/surv_imprimees.dart';

import 'aide_polices.dart';
import 'm14_aide.dart';

/// LES IMPRESSIONS DE SOINS (Direction, 10/12/2026) : la fiche de surveillance (relevés du patient au format du papier), la fiche de surveillance transfusionnelle (remplie ou vierge
/// pré-identifiée, paysage, responsable nommé sous la ligne), et la feuille de température (service, médecin traitant et infirmier du jour reportés). Données d'ESSAI.
final patient = <String, Object?>{'id': 'PAT1', 'code': 'ESSAI/1/26', 'nom': 'ESSAI', 'prenom': 'Patient Un', 'sexe': 'F', 'dateNaissance': '1990-05-10'};

PieceA4 piece(String titre, List<BlocPiece> blocs, {List<Signature> signatures = const [], bool paysage = false}) =>
    PieceA4(titre: titre, reference: 'R', utilisateur: 'U', edite: DateTime(2026, 12, 10, 9), lieuDate: false, blocs: blocs, signatures: signatures, paysage: paysage);

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  group('la fiche de surveillance', () {
    final releves = <Map<String, Object?>>[
      {'date': '2026-12-08', 'heure': '08:00', 'temperature': 37.2, 'tensionSys': 12, 'tensionDia': 8, 'pouls': 88, 'fr': 18, 'diurese': 800},
      {'date': '2026-12-08', 'heure': '18:00', 'temperature': 38.4, 'tensionSys': 13, 'tensionDia': 8, 'pouls': 96, 'fr': 22},
      {'date': '2026-12-09', 'heure': '07:30', 'temperature': 37.0, 'pouls': 80},
    ];

    test('nom, prénoms, colonnes du papier ; relevés reportés, date écrite une fois par jour ; lignes vierges ensuite', () {
      final blocs = blocsFicheSurveillance(patient: patient, releves: releves.reversed.toList());
      final p = piece('FICHE DE SURVEILLANCE', blocs);
      final texte = p.textesImprimes;
      for (final x in ['NOM : ', 'PRÉNOMS : ', 'ESSAI', 'Patient Un', 'DATES', 'HEURES', 'TEMPÉRATURE', 'TA (cmHg)', 'FR', 'POULS', 'DIURÈSE', '37,2 °C', '38,4 °C', '12/8', '800 mL', '08/12/2026', '09/12/2026']) {
        expect(texte.any((t) => t.contains(x)), isTrue, reason: x);
      }
      final tableau = blocs.whereType<BlocTableau>().single.tableau;
      expect(tableau.lignes, hasLength(fsLignesMin));
      expect(tableau.lignes.map((l) => l['date']).where((d) => '$d'.trim().isNotEmpty), ['08/12/2026', '09/12/2026'], reason: 'la date à la première ligne du jour');
      expect(tableau.lignes[0]['heure'], '08:00', reason: 'du plus ancien au plus récent');
      expect(texte.join(' '), isNot(contains('DAF')));
    });

    test('sans relevé : la fiche se remplit à la main, et le dit', () {
      final blocs = blocsFicheSurveillance(patient: patient, releves: const []);
      expect(blocs.whereType<BlocTableau>().single.tableau.lignes.every((l) => '${l['heure']}'.isEmpty), isTrue);
      expect(blocs.whereType<BlocTexte>().single.texte, contains('à la main'));
    });

    testWidgets('le PDF se produit', (t) async {
      final octets = await t.runAsync(() async => pdfA4(piece('FICHE DE SURVEILLANCE', blocsFicheSurveillance(patient: patient, releves: releves)), await PolicesPdf.charger()));
      expect(octets!.length, greaterThan(5000));
      final sortie = Platform.environment['SIGH_FORM_SORTIE'];
      if (sortie != null) File('$sortie/fiche-surveillance.pdf').writeAsBytesSync(octets);
    });
  });

  group('la fiche de surveillance transfusionnelle', () {
    final fiche = <String, Object?>{
      'id': 'TRF1',
      'reference': 'TRF-0001',
      'patientId': 'PAT1',
      'patient': 'ESSAI Patient Un',
      'service': 'Hospitalisation',
      'date': '2026-12-08',
      'pochePSL': 'PSL-ESSAI-1',
      'produit': hosProduitsSanguins.first.code,
      'aboPatient': 'O',
      'rhPatient': 'pos',
      'aboPoche': 'O',
      'rhPoche': 'pos',
      'controleUltime': true,
      'debut': '13h00',
      'responsable': 'INFIRMIER Essai',
      'valeurs': {
        't0': {'temperature': '37.2', 'ta': '11/6', 'fc': '90', 'spo2': '98', 'urines': 'claires', 'conscience': 'normale'},
        't30': {'temperature': '36.9'},
        'h2': {'temperature': '36.7'},
      },
      'incident': false,
      'conclusion': 'Transfusion bien tolérée.',
    };

    test('remplie : identité, poche, heure de début, grille des horaires du papier, conclusion, responsable nommé sous la ligne', () {
      final blocs = blocsFicheTransfusion(fiche: fiche, patient: patient, structure: 'CLINIQUE ESSAI', auj: DateTime(2026, 12, 10));
      final p = piece('FICHE DE SURVEILLANCE TRANSFUSIONNELLE', blocs, signatures: [signatureTransfusion(fiche)], paysage: true);
      final texte = p.textesImprimes.join('\n');
      for (final x in ['STRUCTURE : ', 'CLINIQUE ESSAI', 'SERVICE : ', 'Hospitalisation', 'Date : ', '08/12/2026', 'Nom : ', 'ESSAI', 'Prénoms : ', 'Patient Un', 'Âge / Sexe : ', '36 ans / F', 'Référence de la poche de PSL : ', 'PSL-ESSAI-1', 'Heure du début de la TS : ', '13h00', 'Éléments de surveillance', 'Avant la pose', '15 min', '30 min', '120 min', 'Fin', '1 h après', '2 h après', 'Observations', 'Conclusion : ', 'Transfusion bien tolérée.', 'Personne responsable de la surveillance', 'INFIRMIER Essai', 'validé', 'O Rh+ → O Rh+']) {
        expect(texte, contains(x), reason: x);
      }
      final tableau = blocs.whereType<BlocTableau>().single.tableau;
      expect(tableau.lignes, hasLength(hosElementsTransfusion.length));
      final temperature = tableau.lignes.first;
      expect(temperature['t0'], '37.2');
      expect(temperature['t30'], '36.9');
      expect(temperature['h2'], '36.7');
      expect(temperature['120'], '', reason: 'la quatrième colonne « toutes les 30 minutes » n’est pas relevée par le protocole du logiciel');
      expect(texte, isNot(contains('DAF')));
      expect(blocs.whereType<BlocTexte>().where((b) => b.texte.contains('vierge')), isEmpty);
    });

    test('vierge : pré-identifiée par le patient, aucune valeur, et le dit ; sans patient, entièrement vierge', () {
      final blocs = blocsFicheTransfusion(patient: patient, structure: 'CLINIQUE ESSAI', auj: DateTime(2026, 12, 10));
      final texte = piece('T', blocs).textesImprimes.join('\n');
      expect(texte, contains('ESSAI'));
      expect(texte, contains('36 ans / F'));
      expect(blocs.whereType<BlocTableau>().single.tableau.lignes.every((l) => l.entries.where((e) => e.key != 'element').every((e) => '${e.value}'.isEmpty)), isTrue);
      expect(blocs.whereType<BlocTexte>().single.texte, contains('Fiche vierge'));
      expect(signatureTransfusion(null).nom, isNull, reason: 'la ligne se signe à la main');
      final rien = blocsFicheTransfusion(structure: 'CLINIQUE ESSAI', auj: DateTime(2026, 12, 10));
      expect(rien.whereType<BlocTableau>().single.tableau.lignes, hasLength(hosElementsTransfusion.length));
    });

    testWidgets('le PDF paysage se produit', (t) async {
      final p = piece('FICHE DE SURVEILLANCE TRANSFUSIONNELLE', blocsFicheTransfusion(fiche: fiche, patient: patient, structure: 'CLINIQUE ESSAI', auj: DateTime(2026, 12, 10)),
          signatures: [signatureTransfusion(fiche)], paysage: true);
      final octets = await t.runAsync(() async => pdfA4(p, await PolicesPdf.charger()));
      expect(octets!.length, greaterThan(5000));
      final sortie = Platform.environment['SIGH_FORM_SORTIE'];
      if (sortie != null) File('$sortie/fiche-transfusion.pdf').writeAsBytesSync(octets);
    });
  });

  test('la feuille de température : service et médecin traitant lus du séjour, infirmier(ère) du jour dans sa case', () {
    final admission = <String, Object?>{'id': 'ADM1', 'patient': 'ESSAI Patient', 'patientCode': 'ESSAI/1/26', 'lit': 'L1', 'service': 'Médecine', 'medecin': 'MÉDECIN Essai'};
    final releves = [
      {'date': '2026-12-01', 'heure': '08:00', 'temperature': 37.0, 'saisiPar': 'SOIGNANT Un'},
      {'date': '2026-12-01', 'heure': '19:00', 'temperature': 37.5, 'saisiPar': 'AUTRE Deux'},
      {'date': '2026-12-02', 'heure': '08:00', 'temperature': 37.1, 'saisiPar': 'SOIGNANT Un'},
    ];
    final blocs = blocsFeuilleTemperature(admission: admission, patient: patient, releves: releves, auj: DateTime(2026, 12, 10));
    final texte = piece('FEUILLE DE TEMPÉRATURE', blocs).textesImprimes;
    expect(texte, contains('Médecine'));
    expect(texte, contains('MÉDECIN Essai'));
    final grille = blocs.whereType<BlocDessin>().first.primitives.whereType<TexteD>().map((x) => x.texte).toList();
    expect(grille, contains('SOIGNANT / AUTRE'));
    expect(grille, contains('SOIGNANT'));
  });

  group('les commandes à l’écran', () {
    casM14('« Imprimer la fiche de surveillance » ouvre l’aperçu de la fiche du patient choisi', (t) async {
      final m = magasinM14();
      await ouvrirM14(t, m, 'm3-surveillance', role: 'admin');
      final bouton = find.byKey(const Key('surveillance:imprimer'));
      if (bouton.evaluate().isEmpty) {
        expect(find.text('Aucune constante relevée.'), findsOneWidget, reason: 'sans relevé, l’écran le dit');
        return;
      }
      await toucherM14(t, bouton);
      await t.pump(const Duration(seconds: 1));
      expect(find.textContaining('FICHE DE SURVEILLANCE'), findsWidgets);
    });

    casM14('« Imprimer une fiche vierge » de la surveillance transfusionnelle ouvre l’aperçu', (t) async {
      final m = magasinM14();
      await ouvrirM14(t, m, 'm3-transfusion', role: 'admin');
      await toucherM14(t, find.byKey(const Key('transfusion:fiche-vierge')));
      await toucherM14(t, find.byKey(const Key('transfusion:fiche-vierge:imprimer')));
      await t.pump(const Duration(seconds: 1));
      expect(find.textContaining('FICHE DE SURVEILLANCE TRANSFUSIONNELLE'), findsWidgets);
    });
  });
}
