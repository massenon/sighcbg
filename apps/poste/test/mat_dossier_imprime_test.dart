import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/impression/pdf.dart';
import 'package:sigh_poste/impression/piece.dart';
import 'package:sigh_poste/modules/m4/mat_dossier_imprime.dart';

import 'aide_polices.dart';

/// LE DOSSIER DE MATERNITÉ IMPRIMÉ (Direction, 27/11/2026) : cinq pages au format du dossier papier (dossier obstétrical, soins préventifs et consultation prénatale, nouveau-né et
/// délivrance, surveillance intégrée, partographie), remplies de ce que le dossier porte ; le PDF se produit.
void main() {
  setUpAll(chargerPolices);

  Magasin jeu() => Magasin.depuisDossier(Magasin.collectionsDuJeu, 'assets/donnees/jeu');

  test('cinq pages : quatre sauts, les cinq formulaires, la grille du partogramme tracée', () {
    final m = jeu();
    final d = m.collection('dossiersObstetricaux').actives.isNotEmpty ? m.collection('dossiersObstetricaux').actives.first : m.collection('dossiers').actives.first;
    final blocs = blocsDossierMaternite(m, d);
    expect(blocs.whereType<SautDePage>().length, 4);
    final textes = PieceA4(titre: 'T', reference: 'R', utilisateur: 'U', edite: DateTime(2026, 11, 27), blocs: blocs).textesImprimes.join('\n');
    for (final attendu in [
      'DOSSIER OBSTÉTRICAL',
      'ANTÉCÉDENTS',
      'FACTEURS DE SURVEILLANCE (Oui / Non)',
      'SOINS PRÉVENTIFS ET PROMOTIONNELS',
      'CONSULTATION PRÉNATALE',
      'ÉTAT DU NOUVEAU-NÉ',
      'DÉLIVRANCE',
      'FICHE DE SURVEILLANCE INTÉGRÉE DE L’ACCOUCHÉE ET DU NOUVEAU-NÉ',
      'PARTOGRAPHIE',
      'RENSEIGNEMENTS GÉNÉRAUX',
      'LÉGENDE',
    ]) {
      expect(textes, contains(attendu));
    }
    final dessin = blocs.whereType<BlocDessin>().single;
    expect(dessin.primitives.whereType<RectD>().length, greaterThan(10));
    expect(dessin.primitives.whereType<TraitD>().length, greaterThan(100));
  });

  testWidgets('le PDF du dossier complet se produit (plusieurs pages)', (t) async {
    final m = jeu();
    final d = m.collection('dossiersObstetricaux').actives.isNotEmpty ? m.collection('dossiersObstetricaux').actives.first : m.collection('dossiers').actives.first;
    final piece = PieceA4(titre: 'Dossier obstétrical', reference: 'R', utilisateur: 'U', edite: DateTime(2026, 11, 27, 10), blocs: blocsDossierMaternite(m, d));
    final octets = await t.runAsync(() async => pdfA4(piece, await PolicesPdf.charger()));
    expect(octets!.length, greaterThan(20000));
    final sortie = Platform.environment['SIGH_FORM_SORTIE'];
    if (sortie != null) File('$sortie/maternite.pdf').writeAsBytesSync(octets);
  });
}
