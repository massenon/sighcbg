import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../core/icones.dart';
import '../kit/bouton.dart';
import '../kit/importer.dart' show BoutonImporter;

String _norm(String x) =>
    normaliser(x).replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

/// `accesRapides()` de la maquette : jusqu'à TROIS raccourcis en tête de page. Dans l'ordre :
///  1. les actions que l'écran DÉCLARE (`actionsEntete`), qui ne sont JAMAIS reproposées sous le même libellé : deux boutons identiques font douter qu'ils fassent la même chose ;
///  2. les boutons de la TABLE du domaine (`boutonsHerosParEcran`, UNE source : écran vers liste ordonnée) : écran visé, « Importer » (écran d'import du jeu), « Nouveau » (commande de l'écran) ;
///  3. à défaut, les voisins du module (dans l'ordre du ruban), puis l'accueil du module.
///
/// Tout est filtré par les droits : l'écran visé doit être au ruban du profil (jamais de lien vers un écran interdit), « Importer » suppose le droit d'importer ([peutImporter]), un geste
/// réservé éventuel est relu ([peutGeste]), « Nouveau » suppose la commande de l'écran ([commandeNouveau]). Un bouton dont le droit manque est ABSENT, jamais grisé.
List<Widget> accesRapides({
  required EcranNav ecran,
  required List<DomaineRuban> ruban,
  required List<Widget> declarees,
  required void Function(String id) aller,
  bool Function(String jeuId)? peutImporter,
  String? Function(String jeuId)? ecranImport,
  bool Function(String geste)? peutGeste,
  VoidCallback? Function()? commandeNouveau,
  EcranNav? Function(String id)? ecranVisible,
}) {
  if (ecran.standalone || ecran.module == 'AUTH') return const [];
  final max = (boutonsHerosMax - declarees.length).clamp(0, boutonsHerosMax);
  if (max == 0) return const [];
  final deja = {
    for (final b in declarees.whereType<BoutonSigh>()) _norm(b.libelle),
    // Le bouton « Importer » que l'écran déclare (fenêtre d'import) tient la place : le héros ne le double pas.
    if (declarees.any((b) => b is BoutonImporter)) _norm('Importer'),
  };
  final rangees = [
    for (final d in ruban)
      for (final r in d.rangees)
        if (r.code == ecran.module) r
  ];
  if (rangees.isEmpty) return const [];
  final tousEcrans = {
    for (final d in ruban)
      for (final r in d.rangees)
        for (final e in r.ecrans) e.id: (e, r)
  };
  final sorties = <Widget>[];

  // 2. LA TABLE du domaine.
  for (final def in boutonsHerosEcran(ecran.id)) {
    if (sorties.length >= max) break;
    if (def.geste != null && !(peutGeste?.call(def.geste!) ?? false)) continue;
    switch (def.type) {
      case TypeBoutonHero.ecran:
        // L'écran visé : celui du manifeste que le rôle VOIT (même hors du ruban : « Paramètres système »), sinon le bouton est ABSENT.
        final vise = ecranVisible != null ? ecranVisible(def.cible!) : tousEcrans[def.cible]?.$1;
        if (vise == null || vise.id == ecran.id) continue;
        final lib = def.libelle ?? vise.label;
        if (deja.contains(_norm(lib))) continue;
        deja.add(_norm(lib));
        sorties.add(BoutonSigh(
            key: Key('heros:${ecran.id}:${vise.id}'),
            libelle: lib,
            icone: icone(vise.icone),
            variante: VarianteBouton.secondaire,
            onPressed: () => aller(vise.id)));
      case TypeBoutonHero.importer:
        final lib = def.libelle ?? 'Importer';
        if (deja.contains(_norm(lib))) continue;
        final cibleEcran = ecranImport?.call(def.cible!);
        if (cibleEcran == null || !(peutImporter?.call(def.cible!) ?? false)) continue;
        deja.add(_norm(lib));
        sorties.add(BoutonSigh(
            key: Key('heros:${ecran.id}:importer'),
            libelle: lib,
            icone: LucideIcons.fileUp,
            variante: VarianteBouton.secondaire,
            onPressed: () => aller(cibleEcran)));
      case TypeBoutonHero.nouveau:
        final lib = def.libelle ?? 'Nouveau';
        if (deja.contains(_norm(lib))) continue;
        final action = commandeNouveau?.call();
        if (action == null) continue;
        deja.add(_norm(lib));
        sorties.add(BoutonSigh(key: Key('heros:${ecran.id}:nouveau'), libelle: lib, icone: LucideIcons.plus, variante: VarianteBouton.secondaire, onPressed: action));
    }
  }

  // 3. Les voisins du module, puis son accueil. LA RANGÉE DE L'ÉCRAN D'ABORD (11/12/2026, doublons relevés sur « Contrats », « Fiche employé », « Fiches de poste »,
  // « Paiements », « File d'encaissement ») : un module rangé sur plusieurs rangées (M10 : « Ressources humaines » et « Assurance du personnel » ; M8 : « Facturation » et
  // « Encaissements & caisse ») proposait les voisins et l'accueil de la PREMIÈRE rangée du ruban, qui n'est pas celle de l'écran — d'où « Assurance du personnel » deux fois
  // (l'écran voisin, puis l'intitulé de sa rangée). Un intitulé déjà proposé, ou qui mène au même endroit qu'un bouton déjà là, n'est jamais reproposé.
  final reste = max - sorties.length;
  if (reste <= 0) return sorties;
  final propre = rangees.firstWhere((r) => r.ecrans.any((e) => e.id == ecran.id), orElse: () => rangees.first);
  final ordre = [propre, for (final r in rangees) if (!identical(r, propre)) r];
  final vus = <String>{};
  final voisins = [
    for (final r in ordre)
      for (final e in r.ecrans)
        if (e.id != ecran.id && !deja.contains(_norm(e.label)) && vus.add(e.id)) (e, r)
  ];
  var ajoutes = 0;
  for (final (e, r) in voisins.take(reste - (reste > 1 ? 1 : 0))) {
    deja.add(_norm(e.label));
    sorties.add(BoutonSigh(
        libelle: e.label,
        icone: icone(e.icone ?? r.icone),
        variante: VarianteBouton.secondaire,
        onPressed: () => aller(e.id)));
    ajoutes++;
  }
  if (ajoutes < reste && !deja.contains(_norm(propre.label)) && propre.hub != ecran.id) {
    sorties.add(BoutonSigh(
        libelle: propre.label,
        icone: icone(propre.icone),
        variante: VarianteBouton.secondaire,
        onPressed: () => aller(propre.hub)));
  }
  return sorties;
}
