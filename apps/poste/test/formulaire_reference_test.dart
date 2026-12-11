import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/impression/pdf.dart';
import 'package:sigh_poste/impression/piece.dart';
import 'package:sigh_poste/modules/m1/releves.dart';

import 'aide_polices.dart';

/// LA FICHE DE RÉFÉRENCE ET DE CONTRE-RÉFÉRENCE AU FORMAT DU FORMULAIRE (Direction, 27/11/2026) : la grille du formulaire papier, les cases cochées d'après la fiche,
/// des pointillés là où la fiche ne dit rien. Le PDF se produit et porte les deux fiches.
void main() {
  setUpAll(chargerPolices);

  final fiche = <String, Object?>{
    'numero': 'REF-00001',
    'urgent': true,
    'formationSanitaire': 'Clinique d’essai',
    'centreAlerte': true,
    'patient': 'WABI Kadidja',
    'age': 41,
    'sexe': 'F',
    'adresse': 'Dépôt, Parakou',
    'pouls': 98,
    'temperature': 38.4,
    'tension': '12/8',
    'abordVeineux': true,
    'symptomes': 'Fièvre persistante',
    'traitements': 'Perfusion, antipyrétiques',
    'motifs': ['Absence de moyens de diagnostic', 'Autre (à préciser)'],
    'motifAutre': 'Plateau technique insuffisant',
    'centreDestination': 'Centre de référence',
    'dateReference': '2026-10-30',
    'heureReference': '19h30',
    'moyen': 'Ambulance',
    'agentReferent': 'Agent d’essai — Infirmier',
  };
  final contre = <String, Object?>{
    'centreAccueil': 'Centre de référence',
    'dateArrivee': '2026-10-30',
    'concordance': true,
    'justifiee': true,
    'evolution': 'Guéri(e)',
    'diagnosticEntree': 'Paludisme grave',
    'diagnosticSortie': 'Paludisme grave',
  };

  test('le formulaire de référence porte la grille du papier et coche ce que la fiche dit', () {
    final b = BlocFormulaire(EcranReference.rangeesReference(fiche));
    final textes = b.textes.join('\n');
    for (final attendu in ['URGENT', 'Motif de référence', 'Observations (décrire une situation pertinente dans le traitement ou la référence)', 'Moyen utilisé : ', 'Signature et nom de l’ambulancier ']) {
      expect(textes, contains(attendu));
    }
    final cases = b.cellules.expand((c) => c.lignes.expand((l) => l)).whereType<CaseForm>().toList();
    bool cochee(String lib) => cases.firstWhere((c) => c.libelle == lib).cochee;
    expect(cochee('Absence de moyens de diagnostic'), isTrue);
    expect(cochee('Absence de médicaments'), isFalse);
    expect(cochee('Ambulance'), isTrue);
    expect(cochee('Taxi'), isFalse);
    expect(cases.where((c) => c.libelle == 'F').single.cochee, isTrue);
    expect(cases.where((c) => c.libelle == 'M').single.cochee, isFalse);
  });

  test('la contre-référence sans fiche reçue reste à remplir (aucune case cochée)', () {
    final b = BlocFormulaire(EcranReference.rangeesContreReference(fiche, null));
    expect(b.cellules.expand((c) => c.lignes.expand((l) => l)).whereType<CaseForm>().where((c) => c.cochee), isEmpty);
    final remplie = BlocFormulaire(EcranReference.rangeesContreReference(fiche, contre));
    final cochees = [for (final c in remplie.cellules.expand((c) => c.lignes.expand((l) => l)).whereType<CaseForm>()) if (c.cochee) c.libelle];
    expect(cochees, containsAll(['Oui', 'Guéri(e)']));
  });

  testWidgets('le PDF de la fiche et de la contre-référence se produit', (t) async {
    final piece = PieceA4(
        titre: 'FICHE DE RÉFÉRENCE',
        reference: 'R',
        utilisateur: 'T',
        edite: DateTime(2026, 11, 27, 10),
        blocs: [
          const BlocTexte('À REMPLIR AU CENTRE QUI FAIT LA RÉFÉRENCE', gras: true),
          BlocFormulaire(EcranReference.rangeesReference(fiche)),
          const SautDePage(),
          const BlocTexte('FICHE DE CONTRE RÉFÉRENCE', gras: true),
          BlocFormulaire(EcranReference.rangeesContreReference(fiche, contre)),
        ]);
    final octets = await t.runAsync(() async => pdfA4(piece, await PolicesPdf.charger()));
    expect(octets, isNotNull);
    expect(octets!.length, greaterThan(2000));
    final sortie = Platform.environment['SIGH_FORM_SORTIE'];
    if (sortie != null) File('$sortie/reference.pdf').writeAsBytesSync(octets);
  });
}
