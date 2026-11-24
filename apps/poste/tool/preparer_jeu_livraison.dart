// LA PRÉPARATION DES ASSETS D'UNE LIVRAISON SANS JEU (Direction, 23/11/2026).
//
// Tourne SOUS FLUTTER (le magasin du poste importe `package:flutter`), depuis `apps/poste` :
//
//   flutter test tool/preparer_jeu_livraison.dart          (avec la variable d'environnement SIGH_JEU_SORTIE=<dossier>)
//
// Lit `assets/donnees/jeu/*.json`, garde les SEULES collections que le vidage du jeu conserve et les épure comme le vidage l'épure
// (`LivraisonJeu.epurer` : fiches fictives des référentiels, valeurs de démonstration, paiements fictifs, journal, comptes sans mot de passe),
// et écrit le résultat dans le dossier de sortie, avec `referentiels.json`. Les collections d'activité (patients, factures, stocks…) n'y sont PAS.
// `build_windows.bat` remplace ensuite le dossier `assets/donnees/jeu` du build par ce dossier : l'installateur ne contient aucune donnée de démonstration.
// Sans SIGH_JEU_SORTIE, ce fichier ne fait rien (il ne touche jamais au dépôt). Le jeu complet reste dans le dépôt pour les tests et les captures.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/modules/cfg/cfb_livraison.dart';

/// Les fichiers à livrer : nom de fichier → contenu. Pure (lit seulement le dossier du jeu).
Map<String, String> fichiersLivraisonSansJeu(String dossierJeu) {
  final brut = <String, List<Fiche>>{};
  for (final n in LivraisonJeu.collectionsLivrees()) {
    final f = File('$dossierJeu/$n.json');
    if (!f.existsSync()) continue;
    brut[n] = [for (final x in jsonDecode(f.readAsStringSync()) as List) (x as Map).cast<String, Object?>()];
  }
  final epure = LivraisonJeu.epurer(brut);
  Fiche sansNuls(Fiche f) => {for (final e in f.entries) if (e.value != null) e.key: e.value};
  return {
    for (final e in epure.entries) '${e.key}.json': e.value.isEmpty ? '[]\n' : '[\n${[for (final f in e.value) jsonEncode(sansNuls(f))].join(',\n')}\n]\n',
    'referentiels.json': '${const JsonEncoder.withIndent('  ').convert(LivraisonJeu.epurerReferentiels((jsonDecode(File('$dossierJeu/referentiels.json').readAsStringSync()) as Map).cast<String, Object?>()))}\n',
  };
}

void main() {
  final sortie = Platform.environment['SIGH_JEU_SORTIE'];
  test('prépare les assets du jeu pour une livraison sans jeu', () {
    final fichiers = fichiersLivraisonSansJeu('assets/donnees/jeu');
    final dossier = Directory(sortie!);
    if (dossier.existsSync()) dossier.deleteSync(recursive: true);
    dossier.createSync(recursive: true);
    fichiers.forEach((nom, contenu) => File('${dossier.path}/$nom').writeAsStringSync(contenu));
    // ignore: avoid_print
    print('Livraison sans jeu : ${fichiers.length} fichier(s) écrits dans ${dossier.path}');
  }, skip: sortie == null || sortie.isEmpty ? 'SIGH_JEU_SORTIE non défini : rien à préparer' : false);
}
