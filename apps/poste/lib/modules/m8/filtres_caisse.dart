import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../pil/filtres_tableau_bord.dart';
import '../pil/pil_filtres_stats.dart' show pilChampChoix;
import 'commun.dart';

/// LES FILTRES AVANCÉS DES ÉCRANS DE LA CAISSE (Direction, 08/12/2026 : « Fiche facture », « Factures pro-forma », « Paiements », « Reliquats de factures »,
/// « Remboursements & annulations »). Un seul composant, celui des tableaux de bord (`FiltresTableauBord`) : la période, puis les axes propres à l'écran ; ce fichier ne
/// porte que ce que ces écrans partagent (la fourchette de montant, le mode de règlement lu sur les types de versement EN SERVICE, la lecture d'un montant saisi).

/// La fourchette de montant : deux champs de texte (un montant se saisit avec ou sans espace de milliers, virgule ou point).
List<ChampDef> axesMontantCaisse() => [tbTexte('montantMin', 'Montant minimum (FCFA)'), tbTexte('montantMax', 'Montant maximum (FCFA)')];

/// Le montant saisi dans l'axe [cle], ou `null` (vide ou illisible : l'axe ne borne rien).
num? montantDuFiltre(FiltreTb fl, String cle) {
  final v = fl[cle];
  if (v.isEmpty) return null;
  return num.tryParse(v.replaceAll(RegExp(r'[\s  ]'), '').replaceAll(',', '.'));
}

/// Le montant [v] tombe-t-il dans la fourchette posée ? Sans borne : toujours.
bool dansFourchetteMontant(FiltreTb fl, Object? v) {
  final min = montantDuFiltre(fl, 'montantMin'), max = montantDuFiltre(fl, 'montantMax');
  if (min == null && max == null) return true;
  final x = v is num ? v : (num.tryParse('${v ?? ''}') ?? 0);
  return (min == null || x >= min) && (max == null || x <= max);
}

/// L'axe « Mode de règlement » : les types de versement EN SERVICE (paramètres de la caisse) et ceux qu'ont portés les règlements des [factures] ; jamais une liste
/// écrite ici. `null` quand aucun type n'existe (l'axe n'est pas offert).
ChampDef? axeModeCaisse(Magasin mg, Iterable<Fiche> factures, {String nom = 'mode'}) {
  final modes = typesParMode(mg, factures);
  return modes.isEmpty ? null : pilChampChoix(nom, 'Mode de règlement', 'Tous les modes', [for (final x in modes) x.$1], etiquette: (v) => modes.firstWhere((x) => x.$1 == v).$2);
}

/// Le nom de la compagnie d'un code (« Particulier (sans assurance) » pour [filtreParticulier]).
String Function(String) nomCompagnieCaisse(Magasin mg) {
  final assureurs = mg.collection('assureurs').toutes;
  return (code) {
    if (code == filtreParticulier) return 'Particulier (sans assurance)';
    for (final a in assureurs) {
      if ('${a['code']}' == code) return '${a['nom'] ?? code}';
    }
    return code;
  };
}

/// L'axe « Assureur / couverture » sur les [factures] : chaque compagnie portée, et « Particulier » s'il y en a.
ChampDef? axeAssureurCaisse(Magasin mg, Iterable<Fiche> factures, {String nom = 'assureur'}) => tbChoix(
    nom, 'Assureur / couverture', 'Tous les assureurs et les particuliers', [if (factures.any((f) => f['assureur'] == null)) filtreParticulier, ...tbDistincts(factures, 'assureur')],
    etiquette: nomCompagnieCaisse(mg));
