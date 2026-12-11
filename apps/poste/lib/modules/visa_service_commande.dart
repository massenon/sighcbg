import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../donnees/visa_service_poste.dart';
import '../kit/kit.dart';
import '../shell/contexte_ecran.dart';
import '../shell/gestes_ecran.dart';

/// LA COMMANDE « VISER » DU CHEF DE SERVICE (Direction, 07/12/2026), commune aux écrans des expressions de besoins (achats), des propositions de planning, des heures
/// supplémentaires et des congés (RH). Rend `null` — la commande est ABSENTE, jamais grisée — quand le visa n'est pas actif, que la pièce est déjà visée, ou que l'agent connecté
/// n'est pas le chef du service de la pièce (avec le geste réservé `viser_service`). La règle est celle du domaine (`visa_service.dart`), lue par `visa_service_poste.dart`.
Widget? commandeViserService(BuildContext ctx, ContexteEcran c, String collection, Map<String, Object?> piece, {VoidCallback? apres}) {
  final gestes = gestesEcran(c);
  final agent = acteur(c).nom;
  if (!visaOffert(c.magasin, collection, piece, role: c.role, agent: agent, gestes: gestes, date: c.aujourdhui)) return null;
  return BoutonIcone(
      icone: LucideIcons.stamp,
      libelle: 'Viser au titre du service',
      onPressed: () async {
        final ok = await confirmerSigh(ctx,
            titre: 'Viser cette pièce ?',
            message: 'Le visa du chef du service « ${visaServiceDe(c.magasin, piece)} » est consigné au journal. La pièce attend ensuite la validation finale.',
            libelleOk: 'Viser');
        if (!ok || !ctx.mounted) return;
        final r = viserPieceService(c.magasin, collection, piece['id'], role: c.role, agent: agent, gestes: gestes, maintenant: c.aujourdhui);
        if (r.refus != null) {
          ToastsSigh.afficher(ctx, 'Visa refusé (${r.refus!.code}).', type: TypeToast.erreur, detail: '${r.refus!.motif} ${r.refus!.geste}');
          return;
        }
        apres?.call();
        ToastsSigh.afficher(ctx, 'Pièce visée.', type: TypeToast.succes, detail: 'Elle attend la validation finale.', annuler: r.annuler);
      });
}
