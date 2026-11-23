import 'package:flutter/foundation.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show MobTableauDirection;

/// Ce que le téléphone de la Direction détient : le dernier tableau reçu de la mère (jamais recalculé ici), le précédent (pour comparer) et l'heure de réception.
class TableauRecu {
  const TableauRecu({required this.tableau, required this.recuLe, this.avant});
  final MobTableauDirection tableau;
  final MobTableauDirection? avant;

  /// Quand CE téléphone l'a reçu ; la fraîcheur de la donnée est [MobTableauDirection.genereLe] (quand la mère l'a établi).
  final DateTime recuLe;
}

/// Le moteur du téléphone de la Direction (23/11/2026) : la lecture du tableau reçu. Une interface à part pour ne pas changer celle des autres profils.
abstract class ExtensionsDirection {
  /// `null` tant que la mère n'a rien diffusé à ce téléphone (« aucun tableau reçu », refus nommé à l'écran). Se met à jour dès qu'un message arrive, même hors connexion
  /// au moment de l'affichage : la donnée reste lisible, datée.
  ValueListenable<TableauRecu?> get tableauDirection;
}
