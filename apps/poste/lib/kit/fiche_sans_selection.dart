import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'carte.dart';
import 'corps_vide.dart';
import 'tableau.dart';

/// UNE FICHE OUVERTE SANS ÉLÉMENT CHOISI (Direction, 24/11/2026, images 150 et 151) : toutes les écrans « Fiche … » qui s'ouvrent sans sélection (depuis le ruban plutôt que depuis une liste)
/// affichent ce composant au lieu d'un simple « Aucun élément enregistré » :
///  * il y a des éléments : des indicateurs éventuels, puis un SÉLECTEUR (recherche, filtres, tri, pagination courte) dont chaque ligne ouvre la fiche ([alChoisir]) ;
///  * il n'y en a aucun : un état vide UTILE qui dit ce qu'est la fiche et d'où viennent ses éléments ([videMessage], [videIndice]), avec les commandes que le rôle détient ([videActions] :
///    vers la liste ou l'import ; ABSENTES sans le droit, jamais grisées).
class FicheSansSelectionSigh extends StatelessWidget {
  const FicheSansSelectionSigh({
    super.key,
    required this.lignes,
    required this.colonnes,
    required this.alChoisir,
    required this.videMessage,
    required this.videIndice,
    this.videIcone = LucideIcons.fileSearch,
    this.videActions = const [],
    this.kpis = const [],
    this.titre = 'Choisir un élément',
    this.filtres = const [],
    this.libelleRecherche = 'Rechercher…',
    this.triInitial,
    this.sensInitial = 'asc',
    this.taillePage = 8,
    this.nomExport = 'export',
  });

  /// Les éléments, chacun avec un `id`.
  final List<Ligne> lignes;
  final List<ColonneTableau> colonnes;
  final void Function(String id) alChoisir;
  final String videMessage;
  final String videIndice;
  final IconData videIcone;
  final List<Widget> videActions;
  final List<KpiSigh> kpis;
  final String titre;
  final List<FiltreTableau> filtres;
  final String libelleRecherche;
  final String? triInitial;
  final String sensInitial;
  final int taillePage;
  final String nomExport;

  @override
  Widget build(BuildContext context) {
    if (lignes.isEmpty) {
      // Direction, 01/12/2026 : l'état vide remplit la hauteur restante du corps (plus d'espace nu sous la carte).
      return CorpsVideSigh(videMessage,
          key: const Key('fiche-selecteur-vide'),
          indice: videIndice,
          icone: videIcone,
          action: videActions.isEmpty ? null : Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: videActions));
    }
    return Column(key: const Key('fiche-selecteur'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (kpis.isNotEmpty) ...[KpiGrilleSigh(kpis: kpis), const SizedBox(height: 16)],
      TableauSigh(
        titre: titre,
        lignes: lignes,
        colonnes: colonnes,
        selectionnable: false,
        exportable: false,
        taillePage: taillePage,
        nomExport: nomExport,
        libelleRecherche: libelleRecherche,
        messageVide: 'Aucun résultat ne correspond à la recherche.',
        triInitial: triInitial,
        sensInitial: sensInitial,
        filtres: filtres,
        alClicLigne: (r) => alChoisir('${r['id']}'),
      ),
    ]);
  }
}
