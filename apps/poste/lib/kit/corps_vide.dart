import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/jetons_shell.dart';
import 'carte.dart';

/// ÉTAT VIDE DU CORPS DE PAGE (Direction, 01/12/2026 : « c'est l'espace vide sous la carte, son design body est à revoir »).
///
/// Une carte blanche (bordure et ombre standard de [decorationCarte]) qui OCCUPE LA HAUTEUR RESTANTE de la page sous les cartes de sélection ou d'outils :
/// icône, titre, phrase d'aide courte et, s'il y a une commande, le bouton PRINCIPAL ([action]) DANS la carte, centré sous le texte. Le corps ne laisse
/// donc plus d'espace nu. Les commandes absentes (droit manquant) ne sont pas passées : [action] reste nul, jamais grisé.
///
/// Hauteur : dans une colonne défilante la hauteur est infinie ; on mesure alors, après la mise en page, ce qui reste sous la carte jusqu'au bas de la fenêtre
/// de défilement (plancher [hauteurMin]), sans jamais provoquer de défilement supplémentaire. Dans un parent à hauteur bornée, la carte la remplit.
class CorpsVideSigh extends StatefulWidget {
  const CorpsVideSigh(this.titre,
      {super.key, this.indice, this.icone = LucideIcons.inbox, this.action, this.hauteurMin = 240, this.margeBasse = 0});

  final String titre;
  final String? indice;
  final IconData icone;

  /// Le bouton principal (ou un groupe de boutons), placé dans la carte, centré.
  final Widget? action;

  /// Plancher de la hauteur de la carte (fenêtre très basse).
  final double hauteurMin;

  /// Marge entre le bas de la carte et le bas de la zone de défilement (0 : le gabarit de page place déjà son remplissage hors de la zone de défilement).
  final double margeBasse;

  @override
  State<CorpsVideSigh> createState() => _EtatCorpsVide();
}

class _EtatCorpsVide extends State<CorpsVideSigh> {
  double _restant = 0;

  void _mesurer() {
    if (!mounted) return;
    final ro = context.findRenderObject();
    final defil = Scrollable.maybeOf(context);
    if (ro is! RenderBox || !ro.attached || defil == null) return;
    final fenetre = defil.context.findRenderObject();
    if (fenetre is! RenderBox || !fenetre.hasSize) return;
    final haut = ro.localToGlobal(Offset.zero, ancestor: fenetre).dy;
    final reste = fenetre.size.height - haut - widget.margeBasse;
    if ((reste - _restant).abs() > 1) setState(() => _restant = reste);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, k) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _mesurer());
      final borne = k.hasBoundedHeight;
      final h = borne ? k.maxHeight : (_restant > widget.hauteurMin ? _restant : widget.hauteurMin);
      return SizedBox(
        height: borne ? null : h,
        child: Container(
          key: const Key('kit:corps-vide'),
          constraints: BoxConstraints(minHeight: borne ? (k.maxHeight < widget.hauteurMin ? k.maxHeight : widget.hauteurMin) : 0),
          decoration: decorationCarte(),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                  key: const Key('kit:corps-vide-icone'),
                  width: 64,
                  height: 64,
                  decoration: const BoxDecoration(color: JetonsShell.slate100, shape: BoxShape.circle),
                  child: Icon(widget.icone, size: 28, color: JetonsShell.slate400)),
              const SizedBox(height: 16),
              Text(widget.titre,
                  key: const Key('kit:corps-vide-titre'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: JetonsShell.slate700, fontSize: 16, height: 24 / 16, fontWeight: FontWeight.w600)),
              if (widget.indice != null) ...[
                const SizedBox(height: 8),
                ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Text(widget.indice!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: JetonsShell.slate500, fontSize: 14, height: 20 / 14))),
              ],
              if (widget.action != null) ...[const SizedBox(height: 20), widget.action!],
            ]),
          ),
        ),
      );
    });
  }
}
