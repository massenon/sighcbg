import 'package:flutter/foundation.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show DepotServiceLu, MobMonService;

/// Ce que le téléphone du soignant détient de « Mon service » : la dernière vue reçue de la mère (jamais recalculée ici) et l'heure de réception.
class VueServiceRecue {
  const VueServiceRecue({required this.vue, required this.recuLe});
  final MobMonService vue;

  /// Quand CE téléphone l'a reçue ; la fraîcheur de la donnée est [MobMonService.genereLe] (quand la mère l'a établie).
  final DateTime recuLe;
}

/// Le moteur de « Mon service » (23/11/2026) : la lecture de la vue du service et les deux gestes « Fait » et « Administrer » par dépôt signé. Une interface à part pour ne pas changer celle des autres profils.
abstract class ExtensionsService {
  /// `null` tant que la mère n'a rien diffusé à ce téléphone (refus nommé à l'écran).
  ValueListenable<VueServiceRecue?> get monService;

  /// Quand la clinique a SUSPENDU la publication vers les téléphones (`null` : ouverte). Suspendue, le téléphone n'affiche rien du service et le dit : le canal suit l'interrupteur.
  ValueListenable<DateTime?> get publicationSuspendue;

  /// Le service (aile) que la mère a fixé à l'appairage ; vide : aucun (refus nommé `SERVICE_NON_AFFECTE`).
  String get serviceAffecte;

  /// Les dépôts de CE téléphone, par cible (`<identifiant du soin>` ou `<prescription>|<ligne>`) : « transmis, en attente », puis l'acquittement de la mère (appliqué, déjà fait) ou son refus nommé.
  ValueListenable<Map<String, DepotServiceLu>> get depotsService;

  /// Dépose « Fait » (soin) ou « Administrer » (traitement), signé. Refus nommé ([RefusMobile]) sans le droit, publication suspendue, agent inconnu : rien n'est déposé. Un dépôt accepté n'est PAS un
  /// soin fait : il ne l'est qu'à l'acquittement de la mère.
  Future<void> deposerService({required String genre, required String cible, required String libelle, required String patientCode, String observation = ''});
}
