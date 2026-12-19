import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'mra_commun.dart' show styleMraPetit;

/// L'AFFICHAGE UNIQUE D'UN CODE D'APPAIRAGE DEPUIS UN CONTEXTE STABLE (essai piloté du 25/11/2026, bloquant).
///
/// CAUSE CORRIGÉE : l'affichage du code était gardé par `if (mounted)` sur l'état de l'ÉCRAN et ouvert depuis son contexte. Pendant l'émission (un code de mobile attend que la
/// mère déclare son empreinte au relais), l'écran pouvait être rafraîchi, c'est-à-dire reconstruit avec un état neuf : l'ancien état n'était plus monté et l'affichage était
/// sauté EN SILENCE. Le code était émis (ligne « Code émis », compteur, cloche) mais jamais montré.
///
/// Le remède : le navigateur RACINE et le contexte d'écran sont capturés AVANT l'attente ([capturer]) ; la fenêtre s'ouvre depuis le navigateur racine, qui survit au
/// rafraîchissement de l'écran. Le code reste affiché jusqu'à ce que l'utilisateur le ferme. Une fenêtre retirée SANS geste de l'utilisateur (ni Fermer, ni Copier, ni
/// Imprimer) : le code n'a pas été lu, l'écran propose d'en RÉÉMETTRE un (l'ancien n'est jamais réaffiché : la mère n'en garde que l'empreinte). Un affichage impossible se
/// NOMME (`code_non_affiche`, motif, geste).
class AffichageCodeStable {
  AffichageCodeStable._(this.navigateur, this.contexteEcran);

  /// À appeler tant que l'écran est monté, AVANT toute attente de l'émission.
  factory AffichageCodeStable.capturer(BuildContext context) =>
      AffichageCodeStable._(Navigator.of(context, rootNavigator: true), ContexteEcran.capturer(context));

  final NavigatorState navigateur;
  final ContexteEcran? contexteEcran;

  /// Le contexte stable : celui du navigateur racine (il ne dépend pas de l'écran rafraîchi).
  BuildContext get contexte => navigateur.context;
  bool get disponible => navigateur.mounted;

  /// Ouvre la fenêtre du code. [construire] reçoit `noter` : à appeler quand l'utilisateur a LU le code (Copier, Imprimer, Fermer). Rend `true` si le code a été lu.
  /// Si la fenêtre se ferme sans avoir été lue et que [reemettre] est donné, l'écran propose de réémettre un code ; si elle ne peut pas s'ouvrir, le refus est nommé.
  Future<bool> afficher(
      {required String titre,
      String? sousTitre,
      required Widget corps,
      required List<Widget> Function(void Function() noter) pied,
      Future<void> Function()? reemettre}) async {
    var lu = false;
    try {
      if (!disponible) throw StateError('navigateur racine démonté');
      await afficherModale<void>(contexte,
          titre: titre, sousTitre: sousTitre, taille: TailleModale.sm, contexteEcran: contexteEcran, corps: corps, pied: (_) => pied(() => lu = true));
    } catch (e) {
      await _refus(e, reemettre);
      return false;
    }
    if (!lu && reemettre != null && disponible) await _proposerReemission(reemettre);
    return lu;
  }

  Future<void> _proposerReemission(Future<void> Function() reemettre) async {
    final ok = await afficherModale<bool>(contexte,
        titre: 'Le code n’a pas été lu',
        taille: TailleModale.sm,
        contexteEcran: contexteEcran,
        corps: const NoteSigh(
            'La fenêtre du code s’est fermée avant qu’il soit noté. Il ne se réaffiche pas : la mère n’en garde que l’empreinte. Réémettre un code annule celui-ci et en affiche un nouveau.',
            key: Key('mra-code-non-lu'),
            ton: TonSigh.attention,
            icone: LucideIcons.eyeOff),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Plus tard', variante: VarianteBouton.secondaire, onPressed: fermer),
              Builder(
                  builder: (ctx) => BoutonSigh(
                      key: const Key('mra-reemettre'), libelle: 'Réémettre un code', icone: LucideIcons.refreshCw, onPressed: () => Navigator.of(ctx).pop(true))),
            ]);
    if (ok == true) await reemettre();
  }

  Future<void> _refus(Object e, Future<void> Function()? reemettre) async {
    debugPrint('code_non_affiche : $e');
    if (!disponible) return;
    try {
      final ok = await afficherModale<bool>(contexte,
          titre: 'Le code n’a pas pu s’afficher',
          taille: TailleModale.sm,
          contexteEcran: contexteEcran,
          corps: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const NoteSigh(
                'Le code a été émis par la mère mais sa fenêtre n’a pas pu s’ouvrir. Il ne se relit pas : réémettre un code (celui-ci est annulé).',
                key: Key('mra-code-non-affiche'),
                ton: TonSigh.danger,
                icone: LucideIcons.triangleAlert),
            const SizedBox(height: 8),
            const Text('Code du refus : code_non_affiche', style: styleMraPetit),
          ]),
          pied: (fermer) => [
                BoutonSigh(libelle: 'Fermer', variante: VarianteBouton.secondaire, onPressed: fermer),
                if (reemettre != null)
                  Builder(builder: (ctx) => BoutonSigh(libelle: 'Réémettre un code', icone: LucideIcons.refreshCw, onPressed: () => Navigator.of(ctx).pop(true))),
              ]);
      if (ok == true && reemettre != null) await reemettre();
    } catch (e2) {
      debugPrint('code_non_affiche (refus non affiché) : $e2');
    }
  }
}
