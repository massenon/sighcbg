import 'package:flutter/material.dart';

import '../core/affichage_poste.dart';
import '../kit/kit.dart';

/// Le réglage de l'AFFICHAGE DE CE POSTE (taille de l'interface, thème), commun à « Paramètres de ce poste » (fileul) et au menu du profil de la barre supérieure (mère et fileul). Ouvert
/// à tout utilisateur connecté : c'est un confort de lecture du poste, il ne touche à aucune donnée. Appliqué aussitôt, rangé dans les paramètres persistants de CE poste.
class ReglageAffichage extends StatelessWidget {
  const ReglageAffichage({super.key, required this.affichage});
  final AffichagePoste affichage;


  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: affichage,
      builder: (context, _) => Column(key: const Key('affichage:reglage'), crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            const LibelleChamp('Taille de l’interface'),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final z in AffichagePoste.paliers)
                BoutonSigh(
                    key: Key('affichage:zoom:${(z * 100).round()}'),
                    libelle: AffichagePoste.libelleZoom(z),
                    taille: TailleBouton.sm,
                    variante: affichage.zoom == z ? VarianteBouton.primaire : VarianteBouton.secondaire,
                    onPressed: () => affichage.regler(zoom: z)),
            ]),
            const SizedBox(height: 12),
            const LibelleChamp('Thème'),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final t in ThemePoste.values)
                BoutonSigh(
                    key: Key('affichage:theme:${t.id}'),
                    libelle: t.libelle,
                    taille: TailleBouton.sm,
                    variante: affichage.theme == t ? VarianteBouton.primaire : VarianteBouton.secondaire,
                    onPressed: () => affichage.regler(theme: t)),
            ]),
            // Le texte d'aide sous « Thème » est retiré (Direction, 01/12/2026).
          ]));
}
