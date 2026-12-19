/// L'ŒIL « afficher / masquer le mot de passe » (Direction, 21/11/2026) : UN SEUL composant pour tous les champs secrets du poste.
///
/// Le champ est MASQUÉ par défaut. Le bouton (œil / œil barré) bascule l'affichage ; il porte l'infobulle ET le libellé accessible « Afficher le mot de passe » /
/// « Masquer le mot de passe » et reste atteignable au clavier (focus). L'état d'affichage vit dans le State de ce widget : il disparaît avec l'écran (session
/// verrouillée, navigation, réouverture) et le champ redevient masqué. Aucune valeur saisie n'est lue, journalisée ni placée dans une infobulle.
library;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/jetons_shell.dart';

/// La clé stable de l'œil d'un champ : `<clé du champ>:oeil` (ex. `acces:motdepasse:oeil`). Nulle si le champ n'a pas de clé textuelle.
Key? cleOeilDe(Key? cleChamp) => cleChamp is ValueKey<String> ? Key('${cleChamp.value}:oeil') : null;

/// Enveloppe un champ secret : [constructeur] reçoit l'état courant (`masque`) et le bouton [oeil] à poser en `suffixIcon` du champ.
class BasculeMotDePasse extends StatefulWidget {
  const BasculeMotDePasse({super.key, required this.constructeur, this.cleOeil});

  /// `(contexte, masque, oeil)` : poser `obscureText: masque` et `suffixIcon: oeil` sur le champ.
  final Widget Function(BuildContext contexte, bool masque, Widget oeil) constructeur;

  /// La clé du bouton (tests, accessibilité) ; par convention `<clé du champ>:oeil` ([cleOeilDe]).
  final Key? cleOeil;

  @override
  State<BasculeMotDePasse> createState() => _BasculeMotDePasseState();
}

class _BasculeMotDePasseState extends State<BasculeMotDePasse> {
  bool _visible = false;

  @override
  Widget build(BuildContext context) {
    final libelle = _visible ? 'Masquer le mot de passe' : 'Afficher le mot de passe';
    final oeil = IconButton(
      key: widget.cleOeil,
      tooltip: libelle,
      visualDensity: VisualDensity.compact,
      icon: Icon(_visible ? LucideIcons.eyeOff : LucideIcons.eye, size: 16, color: JetonsShell.slate400),
      onPressed: () => setState(() => _visible = !_visible),
    );
    return widget.constructeur(context, !_visible, oeil);
  }
}
