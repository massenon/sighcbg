import 'dart:async';

import 'package:sigh_domaine/sigh_domaine.dart';

import '../core/service_parametres.dart';
import '../donnees/magasin.dart';

/// LE LOT DU SOIR DE LA MÈRE : l'INSTANTANÉ DATÉ DU STOCK (décision AC du 23/11/2026). Les règles sont au domaine (`instantane_stock.dart`) ; ce service y branche le magasin, l'heure réglée en base
/// (`mere.instantaneStockHeure`, 23 h par défaut, versionnée par date) et l'horloge du poste.
///
/// Une fois par jour, à l'heure réglée ou dès le démarrage si elle est passée, la mère FIGE le stock de chaque article et de chaque lot dans une fiche identifiée par son jour (`AAAA-MM-JJ`) qui ne se réécrit jamais
/// (garde de la collection) et que les fileuls reçoivent par le pont d'activité. Un fileul ne le lance pas : ce service n'est démarré que par la mère.
class ServiceInstantanesStock {
  ServiceInstantanesStock._(this.magasin);
  static final Expando<ServiceInstantanesStock> _instances = Expando('ServiceInstantanesStock');
  static ServiceInstantanesStock de(Magasin m) => _instances[m] ??= ServiceInstantanesStock._(m);

  final Magasin magasin;

  DateTime Function()? horloge;
  DateTime get _maintenant => (horloge ?? magasin.horloge)();

  Timer? _minuterie;

  /// L'heure du figement EN VIGUEUR aujourd'hui, lue de la base ; la valeur d'attente de la définition tant que la fiche n'est pas arrivée ou si elle sort des bornes.
  int heure() {
    final v = serviceParametres(magasin, auteur: () => 'lecture', horloge: () => _maintenant).valeur(cleInstantaneStockHeure, parametreDateIso(_maintenant));
    return seuilEntierDe(cleInstantaneStockHeure, v);
  }

  /// Les instantanés déjà figés (archivés compris : un jour archivé ne se refige pas).
  List<Map<String, Object?>> instantanes() => magasin.collection(collectionInstantanesStock).toutes;

  /// Fige le stock d'AUJOURD'HUI si l'heure est venue et que le jour n'a pas son instantané. Rend la fiche écrite, `null` quand rien n'était dû.
  Map<String, Object?>? figerSiDu() {
    final maintenant = _maintenant;
    if (!instantaneStockDu(instantanes(), maintenant, heure())) return null;
    return figer(maintenant);
  }

  /// Fige le stock MAINTENANT pour le jour de [maintenant] (le geste d'un administrateur, ou le lot du soir). Un jour qui a déjà son instantané n'en reçoit pas un second : rend `null`.
  Map<String, Object?>? figer(DateTime maintenant) {
    final jour = parametreDateIso(maintenant);
    if (instantanes().any((i) => i['id'] == idInstantaneStock(jour))) return null;
    final fiche = construireInstantaneStock(
      produits: magasin.collection('produits').actives,
      lots: magasin.collection('lots').actives,
      jour: jour,
      figeLe: maintenant,
    );
    return magasin.collection(collectionInstantanesStock).inserer(fiche).fiche;
  }

  /// Démarre le lot : un coup d'œil à la minute (le démarrage compte : la mère allumée après l'heure dite fige aussitôt).
  void demarrer() {
    figerSiDu();
    _minuterie?.cancel();
    _minuterie = Timer.periodic(const Duration(minutes: 1), (_) => figerSiDu());
  }

  void arreter() => _minuterie?.cancel();
}
