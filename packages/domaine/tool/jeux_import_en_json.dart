// Écrit le catalogue des jeux d'import (colonnes, drapeaux) en JSON : lu par docs/manuels/src/importexport/engendrer-catalogue.mjs pour le manuel
// « Importation et exportation des données ». Usage : dart run tool/jeux_import_en_json.dart <fichier.json>
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';

void main(List<String> args) {
  final sortie = args.isEmpty ? 'jeux.json' : args.first;
  final jeux = [
    for (final j in jeuxImport)
      {
        'id': j.id,
        'ecran': j.ecran,
        'libelle': j.libelle,
        'description': j.description,
        'source': j.source,
        'limite': j.limite,
        'fichierModele': j.fichierModele,
        'cibles': j.cibles,
        'ignorable': j.ignorable,
        'restreint': j.restreint,
        'reserveMere': j.reserveMere,
        'lotParIdentite': j.lotParIdentite,
        'voyageSiDroitPaie': j.voyageSiDroitPaie,
        'octetsMax': j.octetsMaxDefaut,
        'colonnes': [
          for (final c in j.colonnes) {'cle': c.cle, 'label': c.label, 'type': c.type, 'oblig': c.obligatoire, 'aide': c.aide}
        ],
        'reservees': j.colonnesReservees.toList(),
      }
  ];
  File(sortie).writeAsStringSync(const JsonEncoder.withIndent(' ').convert(jeux));
  stdout.writeln('${jeux.length} jeux écrits dans $sortie');
}
