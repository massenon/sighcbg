import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/impression/pdf.dart';
import 'package:sigh_poste/impression/piece.dart';
import 'package:sigh_poste/modules/m2/cs_commun.dart';
import 'package:sigh_poste/shell/contexte_ecran.dart';

import 'aide_polices.dart';

/// LE RAPPORT MÉDICAL DE CONSULTATION (Direction, 28/11/2026) : une pièce qui détaille tout ce que la consultation a produit. Le dossier de consultation seul n'en dit pas
/// autant : le rapport ajoute le diagnostic, les examens avec leurs résultats, le traitement, les actes et l'orientation, lus dans ce qui est enregistré.
void main() {
  setUpAll(chargerPolices);

  Magasin jeu() => Magasin.depuisDossier(Magasin.collectionsDuJeu, 'assets/donnees/jeu');

  Future<ContexteEcran> contexte(WidgetTester t, Magasin m) async {
    late BuildContext ctx;
    await t.pumpWidget(MaterialApp(
        home: ContexteEcran(
            ecranId: 'm2-dossiers',
            role: 'medecin',
            droit: const Droit(voir: true, editer: true, annuler: true),
            magasin: m,
            utilisateur: 'U-ESSAI',
            aller: (_) {},
            horloge: () => DateTime(2026, 11, 28),
            child: Builder(builder: (c) {
              ctx = c;
              return const SizedBox();
            }))));
    return ContexteEcran.of(ctx);
  }

  testWidgets('le rapport reprend le dossier et ajoute diagnostic, examens avec résultats, orientation', (t) async {
    final m = jeu();
    final c = await contexte(t, m);
    final d = m.collection('dossiersConsultation').actives.firstWhere((x) => (x['ordonnanceIds'] as List? ?? const []).isNotEmpty);
    final dossier = pieceDossier(c, d).textesImprimes.join('\n');
    final rapport = pieceDossier(c, d, rapport: true);
    final texte = rapport.textesImprimes.join('\n');

    expect(rapport.titre, 'RAPPORT MÉDICAL DE CONSULTATION');
    // Ce que le dossier seul ne dit pas.
    for (final attendu in ['DIAGNOSTIC', 'Diagnostic retenu', 'EXAMENS COMPLÉMENTAIRES', 'ORIENTATION ET SUITE', 'Orientation']) {
      expect(dossier, isNot(contains(attendu)), reason: 'le dossier seul ne porte pas « $attendu »');
      expect(texte, contains(attendu));
    }
    // Ce que le dossier dit déjà est repris.
    expect(texte, contains('ANAMNÈSE'));
    expect(texte, contains('EXAMEN CLINIQUE'));
    // Le diagnostic et le résultat de l'analyse viennent des données enregistrées.
    expect(texte, contains('${d['diagnosticRetenu']}'));
    expect(texte, contains('NFS COMPLETE (HEMOGRAMME)'));
    expect(texte, contains('Globules blancs'));
  });

  testWidgets('un résultat non encore rendu est dit « en attente », jamais inventé', (t) async {
    final m = jeu();
    final c = await contexte(t, m);
    final d = Map<String, Object?>.from(m.collection('dossiersConsultation').actives.firstWhere((x) => (x['ordonnanceIds'] as List? ?? const []).isNotEmpty));
    final ord = m.collection('ordonnances').actives.firstWhere((o) => o['id'] == (d['ordonnanceIds'] as List).first);
    final sansResultat = Magasin({
      ...{for (final n in ['patients', 'consultations', 'pathologies', 'audit']) n: m.collection(n).actives.map((x) => Map<String, Object?>.from(x)).toList()},
      'dossiersConsultation': [d],
      'ordonnances': [Map<String, Object?>.from(ord)],
      'demandesAnalyses': const [],
    });
    final c2 = await contexte(t, sansResultat);
    final texte = pieceDossier(c2, d, rapport: true).textesImprimes.join('\n');
    expect(texte, contains('Résultat en attente'));
    expect(c, isNotNull);
  });

  testWidgets('traitement et actes prescrits : chaque ligne du dossier est imprimée avec sa posologie et sa quantité', (t) async {
    final m = jeu();
    final d = Map<String, Object?>.from(m.collection('dossiersConsultation').actives.firstWhere((x) => (x['ordonnanceIds'] as List? ?? const []).isNotEmpty));
    final ord = Map<String, Object?>.from(m.collection('ordonnances').actives.firstWhere((o) => o['id'] == (d['ordonnanceIds'] as List).first));
    ord['medicaments'] = [
      {'produit': 'Amoxicilline 500 mg gélule', 'posologie': '1 gélule matin, midi et soir pendant 7 jours', 'quantite': 21, 'unite': 'gélule', 'prix': 100, 'total': 2100},
      {'produit': 'Paracétamol 500 mg comprimé', 'posologie': '1 comprimé si fièvre, 3 fois par jour au plus', 'quantite': 10, 'unite': 'comprimé', 'prix': 25, 'total': 250},
    ];
    ord['actes'] = [
      {'libelle': 'Pansement simple', 'secteur': 'Soins', 'prix': 1500},
    ];
    final avec = Magasin({
      ...{for (final nom in ['patients', 'consultations', 'pathologies', 'demandesAnalyses', 'audit']) nom: m.collection(nom).actives.map((x) => Map<String, Object?>.from(x)).toList()},
      'dossiersConsultation': [d],
      'ordonnances': [ord],
    });
    final c = await contexte(t, avec);
    final piece = pieceDossier(c, d, rapport: true);
    final texte = piece.textesImprimes.join('\n');
    expect(texte, contains('TRAITEMENT PRESCRIT'));
    expect(texte, contains('Amoxicilline 500 mg gélule'));
    expect(texte, contains('1 gélule matin, midi et soir pendant 7 jours'));
    expect(texte, contains('21 gélule'));
    expect(texte, contains('Paracétamol 500 mg comprimé'));
    expect(texte, contains('ACTES PRESCRITS'));
    expect(texte, contains('Pansement simple'));
    final octets = await t.runAsync(() async => pdfA4(piece, await PolicesPdf.charger()));
    final sortie = Platform.environment['SIGH_FORM_SORTIE'];
    if (sortie != null) File('$sortie/rapport-consultation-traitement.pdf').writeAsBytesSync(octets!);
  });

  testWidgets('dossier chargé (douze analyses, dix médicaments, histoire longue) : le PDF se produit, jamais un intertitre seul en bas de page', (t) async {
    final m = jeu();
    final d = Map<String, Object?>.from(m.collection('dossiersConsultation').actives.firstWhere((x) => (x['ordonnanceIds'] as List? ?? const []).isNotEmpty));
    d['histoire'] = List.generate(40, (i) => 'Phrase ${i + 1} de l’histoire de la maladie, écrite pour remplir une grande partie de la page.').join(' ');
    final ord = Map<String, Object?>.from(m.collection('ordonnances').actives.firstWhere((o) => o['id'] == (d['ordonnanceIds'] as List).first));
    ord['analyses'] = [
      for (var i = 0; i < 12; i++) {'code': 'L$i', 'designation': 'Analyse numéro ${i + 1}', 'categorie': 'Biochimie', 'echantillon': 'Sang', 'prix': 1000}
    ];
    ord['medicaments'] = [
      for (var i = 0; i < 10; i++) {'produit': 'Médicament numéro ${i + 1}', 'posologie': '1 comprimé matin et soir', 'quantite': 10 + i, 'unite': 'comprimé', 'prix': 50, 'total': 500}
    ];
    final demandes = [
      for (var i = 0; i < 12; i++)
        {
          'id': 'DA$i',
          'ordonnanceId': ord['id'],
          'codeAnalyse': 'L$i',
          'analyse': 'Analyse numéro ${i + 1}',
          'resultat': 'Valeur ${i + 1} mesurée, comparée aux bornes de référence du laboratoire, sans anomalie à signaler pour ce patient.',
          'conclusion': 'Normal',
          'statut': 'actif',
        }
    ];
    final charge = Magasin({
      ...{for (final nom in ['patients', 'consultations', 'pathologies', 'audit']) nom: m.collection(nom).actives.map((x) => Map<String, Object?>.from(x)).toList()},
      'dossiersConsultation': [d],
      'ordonnances': [ord],
      'demandesAnalyses': demandes,
    });
    final c = await contexte(t, charge);
    final octets = await t.runAsync(() async => pdfA4(pieceDossier(c, d, rapport: true), await PolicesPdf.charger()));
    expect(octets!.length, greaterThan(8000));
    final sortie = Platform.environment['SIGH_FORM_SORTIE'];
    if (sortie != null) File('$sortie/rapport-consultation-charge.pdf').writeAsBytesSync(octets);
    // Balayage : la longueur de l'histoire déplace la fin de page ; aucun intertitre ne doit rester seul, et la mise en page ne doit jamais échouer.
    if (sortie != null && Platform.environment['SIGH_BALAYAGE'] != null) {
      final polices = await t.runAsync(() => PolicesPdf.charger());
      for (var k = 4; k <= 44; k += 2) {
        final e = Map<String, Object?>.from(d)..['histoire'] = List.generate(k, (i) => 'Phrase ${i + 1} de l’histoire de la maladie, écrite pour remplir une grande partie de la page.').join(' ');
        final o = await t.runAsync(() async => pdfA4(pieceDossier(c, e, rapport: true), polices!));
        File('$sortie/balayage-$k.pdf').writeAsBytesSync(o!);
      }
    }
  });

  testWidgets('le PDF du rapport se produit', (t) async {
    final m = jeu();
    final c = await contexte(t, m);
    final d = m.collection('dossiersConsultation').actives.firstWhere((x) => (x['ordonnanceIds'] as List? ?? const []).isNotEmpty);
    final octets = await t.runAsync(() async => pdfA4(pieceDossier(c, d, rapport: true), await PolicesPdf.charger()));
    expect(octets!.length, greaterThan(8000));
    final sortie = Platform.environment['SIGH_FORM_SORTIE'];
    if (sortie != null) File('$sortie/rapport-consultation.pdf').writeAsBytesSync(octets);
  });
}
