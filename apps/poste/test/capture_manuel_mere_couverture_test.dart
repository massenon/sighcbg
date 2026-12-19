import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// COUVERTURE du chapitre « Poste mère et installation » du manuel administrateur : aucun écran de l'inventaire (docs/modifications/manuel-m1-inventaire.md) ne
/// reste sans capture. Les identifiants viennent du manifeste (tous les écrans du domaine « Poste mère », hub compris), complétés par les écrans de
/// l'installation et de la première connexion, qui n'ont pas d'identifiant de menu. Chaque capture porte, dans son JSON, l'écran qu'elle couvre.
/// Les captures sont engendrées par capture_manuel_mere_test.dart (SIGH_CAPTURES=…) et rangées dans docs/manuels/src/admin/captures/.
const _installation = <String>[
  'ins-accueil', // « Installation du poste » : les deux chemins
  'ins-premiere', // créer l'administrateur
  'ins-code-secours', // code de secours, affiché une fois
  'ins-assistant', // « Configurations à faire avant l'utilisation »
  'ins-activation', // fenêtre « Activer la mère »
  'ins-rejoindre', // « Rejoindre une clinique »
  'ins-reception', // « Réception de la configuration » / « Poste rattaché »
  'index', // connexion
  'auth-secours', // mot de passe administrateur perdu
  'auth-lock', // écran verrouillé
  'ruban-poste-mere', // le méga-menu du domaine
];

void main() {
  test('chaque écran de l’inventaire du chapitre « Poste mère » a au moins une capture (PNG et repères)', () {
    final manifeste = jsonDecode(File('assets/donnees/manifeste.json').readAsStringSync()) as Map;
    final ids = <String>{
      for (final e in (manifeste['ecrans'] as List).cast<Map>())
        if ('${e['domaine']}'.startsWith('Poste m')) '${e['id']}',
      ..._installation,
      // Les huit écrans que l'assistant ouvre pour « Configurer la clinique », et les comptes.
      'cfg-entetes', 'cfg-fiscalite', 'cfg-modules', 'cfg-tarifs', 'cfg-natures-facture', 'cfg-comptabilite', 'mecef-config', 'm14-roles', 'm14-utilisateurs',
    };
    expect(ids.length, greaterThan(35), reason: 'le manifeste devrait donner 27 écrans de la mère');
    final dossier = Directory('../../docs/manuels/src/admin/captures');
    final couverts = <String>{};
    final sansImage = <String>[];
    if (dossier.existsSync()) {
      for (final f in dossier.listSync().whereType<File>().where((f) => RegExp(r'mere-\d+-.*\.json$').hasMatch(f.path))) {
        final j = jsonDecode(f.readAsStringSync()) as Map;
        final png = File(f.path.replaceFirst(RegExp(r'\.json$'), '.png'));
        if (png.existsSync() && png.lengthSync() > 1000) {
          couverts.add('${j['ecran']}');
        } else {
          sansImage.add(f.path);
        }
      }
    }
    final manquants = ids.difference(couverts).toList()..sort();
    expect(manquants, isEmpty, reason: 'écran(s) sans capture : ${manquants.join(', ')} (lancer SIGH_CAPTURES=… flutter test test/capture_manuel_mere_test.dart)');
    expect(sansImage, isEmpty, reason: 'repères sans image : ${sansImage.join(', ')}');
  });
}
