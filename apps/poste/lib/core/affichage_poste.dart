import 'package:flutter/material.dart';

import '../donnees/magasin.dart';
import 'service_installation.dart';

/// Les thèmes offerts. Pas de thème sombre : les couleurs du poste sont des CONSTANTES (`JetonsShell`, plus de 2 600 emplois dans plus de 300 fichiers, contre une dizaine de lectures
/// de `Theme.of`), pas un `ColorScheme` ; un thème sombre demanderait de réécrire chaque écran et d'engendrer une seconde palette de jetons. Il n'est donc pas offert à moitié.
enum ThemePoste {
  clair('clair', 'Clair'),

  /// Le CONTRASTE RENFORCÉ assombrit tout ce qui n'est pas blanc (textes gris, bordures, aplats), uniformément, sur TOUS les écrans et toutes les modales : un filtre de couleur posé
  /// sur l'application entière, sans toucher aux jetons engendrés.
  contraste('contraste', 'Contraste renforcé');

  const ThemePoste(this.id, this.libelle);
  final String id;
  final String libelle;

  static ThemePoste depuis(String? id) => values.where((t) => t.id == id).firstOrNull ?? parDefaut;

  /// Le thème d'un poste neuf : le CONTRASTE RENFORCÉ (Direction, 01/12/2026). Chacun peut revenir au thème clair dans « Affichage ».
  static const ThemePoste parDefaut = contraste;
}

/// L'AFFICHAGE DE CE POSTE (Direction, 01/12/2026) : la taille de l'interface (zoom) et le thème. Réglé par tout utilisateur connecté, sur la mère comme sur un fileul ; rangé dans les
/// paramètres persistants de CE poste (`ParametresPoste.zoom`, `.theme`, fichier local), jamais dans le magasin : il ne voyage vers aucune mère et ne remonte nulle part.
class AffichagePoste extends ChangeNotifier {
  AffichagePoste._(this._magasin) {
    final m = _magasin;
    if (m != null) {
      _zoom = ServiceInstallation.de(m).zoomAffichage;
      _theme = ThemePoste.depuis(ServiceInstallation.de(m).themeAffichage);
      // Le service relit le fichier (attachement, activation) : l'affichage suit, sans se reconstruire pour les autres changements du service.
      ServiceInstallation.de(m).addListener(_relire);
    }
  }
  final Magasin? _magasin;

  static final Expando<AffichagePoste> _parMagasin = Expando<AffichagePoste>('AffichagePoste');
  static AffichagePoste? _sansMagasin;

  /// L'affichage du poste qui tient [m] ; sans magasin (écrans d'essai), un affichage en mémoire.
  static AffichagePoste de(Magasin? m) => m == null ? (_sansMagasin ??= AffichagePoste._(null)) : (_parMagasin[m] ??= AffichagePoste._(m));

  /// Les PALIERS de zoom offerts (facteur d'échelle de toute l'interface).
  static const List<double> paliers = [0.9, 1.0, 1.1, 1.25, 1.5];

  static String libelleZoom(double z) => '${(z * 100).round()} %';

  double _zoom = 1.0;
  ThemePoste _theme = ThemePoste.parDefaut;

  /// Le facteur d'échelle EN FORCE (un palier ; une valeur lue hors paliers retombe sur 100 %).
  double get zoom => paliers.contains(_zoom) ? _zoom : 1.0;
  ThemePoste get theme => _theme;

  void _relire() {
    final s = ServiceInstallation.de(_magasin!);
    final z = s.zoomAffichage;
    final t = ThemePoste.depuis(s.themeAffichage);
    if (z == _zoom && t == _theme) return;
    _zoom = z;
    _theme = t;
    notifyListeners();
  }

  /// Règle l'affichage de ce poste : appliqué aussitôt, rangé dans les paramètres persistants du poste.
  Future<void> regler({double? zoom, ThemePoste? theme}) async {
    if (zoom != null && !paliers.contains(zoom)) throw ArgumentError.value(zoom, 'zoom', 'palier inconnu');
    final avant = {'zoom': libelleZoom(_zoom), 'theme': _theme.libelle};
    _zoom = zoom ?? _zoom;
    _theme = theme ?? _theme;
    notifyListeners();
    final m = _magasin;
    if (m != null) {
      await ServiceInstallation.de(m).poserAffichage(zoom: _zoom, theme: _theme.id);
      // JOURNALISÉ (Direction, 01/12/2026) : qui a changé l'affichage de ce poste, l'ancien et le nouveau réglage (RG-12). Un clic sur le réglage déjà en place n'écrit rien.
      final apres = {'zoom': libelleZoom(_zoom), 'theme': _theme.libelle};
      if (avant['zoom'] != apres['zoom'] || avant['theme'] != apres['theme']) {
        m.journaliser('Affichage de ce poste', 'CFG', 'Poste', 'affichage', avant, apres);
      }
    }
  }

  /// Le facteur du contraste renforcé : chaque composante devient `1 − k·(1 − c)` (le blanc reste blanc, tout le reste s'assombrit d'autant). 1,4 : le gris le plus clair des textes
  /// (slate-400) passe d'un rapport de contraste de 2,6:1 à plus de 3:1 sur blanc ; le gris des textes secondaires (slate-500), de 4,8:1 à plus de 8:1.
  static const double facteurContraste = 1.4;

  /// La matrice du filtre (format `ColorFilter.matrix`, translation en 0..255).
  static List<double> get matriceContraste {
    const k = facteurContraste;
    const t = (1 - k) * 255;
    return const [k, 0, 0, 0, t, 0, k, 0, 0, t, 0, 0, k, 0, t, 0, 0, 0, 1, 0];
  }

  /// La couleur telle que le contraste renforcé la rend (pour les essais).
  static Color contrastee(Color c) {
    double f(double v) => (1 - facteurContraste * (1 - v)).clamp(0.0, 1.0);
    return Color.from(alpha: c.a, red: f(c.r), green: f(c.g), blue: f(c.b));
  }
}

/// Applique l'affichage du poste à TOUTE l'application (à poser dans `MaterialApp.builder` : il enveloppe le navigateur, donc les pages, les modales, les menus et les bulles).
///
/// ZOOM : un FACTEUR D'ÉCHELLE GLOBAL, et non `textScaler` (qui ne grossit que le texte et casse les gabarits : marges, icônes et hauteurs de lignes restent petites). L'application est
/// disposée dans une surface de `taille / zoom` (le `MediaQuery` le dit, `devicePixelRatio` multiplié d'autant pour que les images restent nettes), puis agrandie d'un seul `FittedBox` :
/// la mise en page voit simplement une fenêtre plus petite, que la coque et les formulaires savent déjà occuper (ils sont essayés à 150 %). Les clics et la saisie passent par la même
/// transformation. THÈME : le contraste renforcé est un `ColorFiltered`. L'arbre de l'application garde sa CLÉ GLOBALE quand on change de réglage : la session et l'écran ouverts ne
/// sont jamais reconstruits.
class AffichageApplique extends StatefulWidget {
  const AffichageApplique({super.key, required this.affichage, required this.child});
  final AffichagePoste affichage;
  final Widget child;

  @override
  State<AffichageApplique> createState() => _EtatAffichageApplique();
}

class _EtatAffichageApplique extends State<AffichageApplique> {
  final GlobalKey _cle = GlobalKey(debugLabel: 'application');

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: widget.affichage,
      builder: (context, _) {
        final z = widget.affichage.zoom;
        final app = KeyedSubtree(key: _cle, child: widget.child);
        Widget w = app;
        if (z != 1.0) {
          // La taille de la FENÊTRE (le `MediaQuery` de la vue), non une contrainte de mise en page : la clé globale ne change ainsi de parent que pendant la construction.
          final mq = MediaQuery.of(context);
          final taille = mq.size / z;
          w = SizedBox(
              width: mq.size.width,
              height: mq.size.height,
              child: FittedBox(
                  key: const Key('affichage:zoom'),
                  fit: BoxFit.fill,
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                      width: taille.width,
                      height: taille.height,
                      child: MediaQuery(
                          data: mq.copyWith(
                              size: taille,
                              devicePixelRatio: mq.devicePixelRatio * z,
                              padding: mq.padding / z,
                              viewPadding: mq.viewPadding / z,
                              viewInsets: mq.viewInsets / z),
                          child: app))));
        }
        if (widget.affichage.theme == ThemePoste.contraste) {
          w = ColorFiltered(key: const Key('affichage:contraste'), colorFilter: ColorFilter.matrix(AffichagePoste.matriceContraste), child: w);
        }
        return w;
      });
}
