import 'package:sigh_domaine/sigh_domaine.dart';

import 'formulaire.dart';
import 'tableau.dart';

/// UNE SEULE fonction pour tous les champs « Service » du poste (sélection d'un formulaire, filtre d'un tableau) : les services viennent de l'organisation (collection `secteurs`, écran
/// « Organisation ») et des spécialités actives, sans doublon (casse, accents et espaces ignorés), en casse normale, triés (`ServicesClinique` du domaine). [existants] : les valeurs déjà portées
/// par des fiches, qui restent lisibles dans la sélection même quand l'organisation ne les connaît plus. Aucune liste de services n'est écrite dans le code.
List<OptionChamp> optionsServices({Iterable<Object?> existants = const []}) => [for (final s in ServicesClinique.avecValeurs(existants)) OptionChamp(s)];

/// Le filtre « Service » d'un tableau : mêmes options, et une fiche ancienne portant « COMPTABILITÉ » correspond au service « Comptabilité » (comparaison insensible à la casse et aux accents).
FiltreTableau filtreService({String nom = 'service', String libelle = 'Service', Iterable<Object?> existants = const []}) => FiltreTableau(
    nom: nom, libelle: libelle, options: optionsServices(existants: existants), correspond: (r, v) => ServicesClinique.memeService(r[nom], v));
