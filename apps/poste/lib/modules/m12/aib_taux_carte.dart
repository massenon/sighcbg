import 'package:flutter/material.dart';

import '../../core/service_installation.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import '../cfg/cfg_parametres.dart' show PanneauParametres;

/// LES TAUX GÉNÉRAUX DE L'AIB, RÉGLÉS LÀ OÙ L'ON TRAVAILLE (décision du 01/12/2026) : la RH règle celui des salaires depuis les bulletins, le comptable celui des prestations
/// depuis les factures fournisseurs, la caisse et l'assurance celui des parts assurées depuis les factures aux tiers payeurs. Chaque taux est un paramètre DATÉ (une version de
/// plus à une date d'effet, motif obligatoire, journalisé). Le droit est celui d'ÉCRIRE l'écran qui l'embarque ; un fileul rattaché lit (la mère tient la configuration).
class CarteTauxAib extends StatelessWidget {
  const CarteTauxAib({super.key, required this.cles, this.titre = 'Taux général de l’AIB', this.geste});
  final Set<String> cles;
  final String titre;

  /// Un geste réservé qui, en plus du droit d'écrire l'écran, permet de régler ces taux (le Responsable Assurance lit les factures mais émet celles des tiers payeurs).
  final String? geste;

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return CarteSigh(
        key: Key('aib:taux-general:${cles.join(',')}'),
        titre: titre,
        child: PanneauParametres(
            c: c,
            estMere: !ServiceInstallation.de(c.magasin).rattache,
            seulementCles: cles,
            droitEcriture: c.droit.editer || (geste != null && gestePeutEcran(c, geste!))));
  }
}
