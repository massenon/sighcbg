import 'dart:async';

import 'package:flutter/widgets.dart';

import '../donnees/magasin.dart';
import 'formulaire.dart';

/// LE VERROUILLAGE FERME LES FENÊTRES (Direction, 12/12/2026) : une modale ouverte au moment où la session se verrouille restait au-dessus de l'écran
/// de verrouillage, puisqu'elle est une route du navigateur racine et que l'écran de verrouillage est peint DANS la coque, en dessous. Ce qu'elle
/// montrait se lisait donc par-dessus l'épaule, et l'on pouvait même y continuer la saisie sans s'être identifié.
///
/// Désormais, à l'instant du verrouillage :
/// - toute fenêtre surgissante (modale, tiroir, menu, liste déroulante, calendrier) est retirée, et l'écran de verrouillage est seul à l'écran ;
/// - ce qui avait été saisi dans une modale du kit est MIS DE CÔTÉ dans la base locale chiffrée du poste (collection `brouillonsVerrou`, jamais
///   synchronisée), sans aucun mot de passe ;
/// - au déverrouillage par LA MÊME personne, la modale revient avec sa saisie, et l'écran qui l'avait ouverte reçoit son résultat comme si de rien
///   n'était ;
/// - si une AUTRE personne se connecte, ou si la session se ferme, le brouillon est effacé et la modale est tenue pour annulée.
///
/// La modale de notification fait exception (Direction, 23/11/2026) : elle reste par-dessus le verrou, au texte neutre (un nombre, aucune donnée).
class SuiviModales {
  SuiviModales._();

  /// Collection locale des saisies mises de côté (déclarée « locale au poste » dans `syncV3LocalesAuPoste`).
  static const collectionBrouillons = 'brouillonsVerrou';

  static final List<ModaleSuivie> _ouvertes = [];
  static final List<ModaleSuivie> _suspendues = [];
  static String? _compteSuspendu;

  /// L'observateur du navigateur racine : il tient la pile des routes, pour retirer AUSSI les fenêtres que le kit n'a pas ouvertes (menus, calendriers).
  static final ObservateurRoutes observateur = ObservateurRoutes();

  /// La liste passée au `MaterialApp` (une seule instance : la reconstruire à chaque build réattacherait l'observateur).
  static final List<NavigatorObserver> observateurs = [observateur];

  /// Les modales mises de côté par le dernier verrouillage (lecture seule, pour les essais).
  static List<ModaleSuivie> get suspendues => List.unmodifiable(_suspendues);

  /// Enregistre une modale ouverte par le kit.
  static void _ouvrir(ModaleSuivie m) {
    // Une modale dont l'application a été démontée sans la fermer ne se résout jamais : on cesse de la suivre, faute de quoi elle resterait en mémoire.
    _ouvertes.removeWhere((x) => !x.vivant() || (x.route != null && !x.route!.isActive));
    _ouvertes.add(m);
  }
  static void _fermer(ModaleSuivie m) => _ouvertes.remove(m);

  /// Le verrou vient de tomber : met de côté les saisies et retire toutes les fenêtres surgissantes (sauf celles qui survivent au verrou).
  static void suspendrePourVerrou({Magasin? magasin, String? compte}) {
    // Une modale dont la route n'existe plus (application remontée) n'est plus suivie.
    _ouvertes.removeWhere((m) => !m.vivant() || (m.route != null && !m.route!.isActive));
    observateur.pile.removeWhere((r) => !r.isActive);
    // Une modale déjà suspendue (verrou répété) n'est pas suspendue deux fois.
    final aSuspendre = [for (final m in _ouvertes) if (!m.survitAuVerrou && !m.suspendue) m];
    final aRetirer = <Route<dynamic>>[];
    for (final m in aSuspendre) {
      m.suspendue = true;
      final r = m.route;
      if (r != null) aRetirer.add(r);
    }
    final preservees = {for (final m in _ouvertes) if (m.survitAuVerrou && m.route != null) m.route};
    // Les fenêtres surgissantes que le kit ne suit pas : menus, calendriers, listes à recherche.
    for (final r in observateur.pile.reversed) {
      if (r is PopupRoute && !preservees.contains(r) && !aRetirer.contains(r)) aRetirer.add(r);
    }
    if (aSuspendre.isNotEmpty) {
      _compteSuspendu = compte;
      _suspendues.addAll(aSuspendre);
      if (magasin != null) {
        final col = magasin.collection(collectionBrouillons);
        final date = DateTime.now().toIso8601String();
        var ordre = col.toutes.length;
        for (final m in aSuspendre) {
          final valeurs = {'formulaires': m.valeursSaisies()};
          final id = 'BRV-${DateTime.now().microsecondsSinceEpoch}-${ordre + 1}';
          m.brouillonId = id;
          col.ajouterSansJournal({
            'id': id,
            'statut': 'actif',
            'compte': compte ?? '',
            'titre': m.titre,
            'ordre': ordre++,
            'valeurs': valeurs,
            'date': date,
          }, notifier: false);
        }
        // RG-12 : le geste est journalisé, SANS la saisie (un journal se relit à l'écran et s'exporte).
        magasin.journaliser('Brouillon de saisie mis de côté', 'M14', 'Session', compte ?? '', null,
            {'fenetres': aSuspendre.length, 'motif': 'verrouillage de la session'});
      }
    }
    for (final r in aRetirer) {
      final nav = r.navigator;
      if (nav != null && r.isActive) nav.removeRoute(r);
    }
  }

  /// La même personne a déverrouillé : les modales reviennent, de la plus ancienne à la plus récente, avec leur saisie.
  static void reprendre({Magasin? magasin, String? compte}) {
    if (_suspendues.isEmpty) return;
    if (_compteSuspendu != null && compte != null && _compteSuspendu != compte) {
      abandonner(magasin: magasin);
      return;
    }
    final liste = List<ModaleSuivie>.of(_suspendues);
    _suspendues.clear();
    _compteSuspendu = null;
    final brouillons = magasin == null ? const <Fiche>[] : magasin.collection(collectionBrouillons).toutes;
    for (final m in liste) {
      final b = brouillons.where((f) => f['id'] == m.brouillonId).firstOrNull;
      final v = b?['valeurs'];
      if (v is Map) m.restaurer(v);
      m.suspendue = false;
      if (m.vivant()) {
        m.rouvrir();
      } else {
        m.annuler();
      }
    }
    _effacerBrouillons(magasin, garder: (f) => compte != null && f['compte'] != compte);
  }

  /// Une autre personne, ou la fermeture de la session : les modales sont tenues pour annulées, les brouillons effacés.
  static void abandonner({Magasin? magasin}) {
    final liste = List<ModaleSuivie>.of(_suspendues);
    _suspendues.clear();
    _compteSuspendu = null;
    for (final m in liste) {
      m.suspendue = false;
      m.annuler();
    }
    _effacerBrouillons(magasin);
  }

  /// Retire les brouillons (tous, sauf ceux que [garder] retient). Après un redémarrage de l'application, la modale qui les portait n'existe plus :
  /// ils sont effacés à la connexion suivante.
  static void _effacerBrouillons(Magasin? magasin, {bool Function(Fiche f)? garder}) {
    if (magasin == null) return;
    final col = magasin.collection(collectionBrouillons);
    if (col.toutes.isEmpty) return;
    col.remplacerContenu([for (final f in col.toutes) if (garder != null && garder(f)) f]);
  }

  /// Remise à zéro (essais).
  @visibleForTesting
  static void reinitialiser() {
    _ouvertes.clear();
    _suspendues.clear();
    _compteSuspendu = null;
    observateur.pile.clear();
  }
}

/// Une modale ou un tiroir du kit, suivi pour pouvoir être fermé au verrouillage puis rouvert.
class ModaleSuivie {
  ModaleSuivie({required this.titre, required this.survitAuVerrou});

  final String titre;
  final bool survitAuVerrou;
  final List<ControleurFormulaire> _controleurs = [];
  Route<dynamic>? route;
  bool suspendue = false;
  String? brouillonId;
  late void Function() rouvrir;
  bool Function() vivant = () => true;
  late void Function() annuler;

  /// Un formulaire du kit affiché dans cette modale s'inscrit ici (une fois).
  void inscrire(ControleurFormulaire c) {
    if (!_controleurs.any((x) => identical(x, c))) _controleurs.add(c);
  }

  /// La saisie, champ par champ, SANS les mots de passe (jamais écrits sur le disque).
  List<Map<String, Object?>> valeursSaisies() => [
        for (final c in _controleurs)
          {
            for (final d in c.champs)
              if (d.type != TypeChamp.section && d.type != TypeChamp.motDePasse) d.nom: _serialisable(c[d.nom]),
          }
      ];

  /// Repose la saisie mise de côté (celle du brouillon) dans les formulaires.
  void restaurer(Map v) {
    final l = v['formulaires'];
    if (l is! List) return;
    for (var i = 0; i < l.length && i < _controleurs.length; i++) {
      final f = l[i];
      if (f is! Map) continue;
      final c = _controleurs[i];
      for (final d in c.champs) {
        if (!f.containsKey(d.nom) || d.type == TypeChamp.motDePasse) continue;
        final x = f[d.nom];
        if (d.type == TypeChamp.multiselect && x is List) {
          c.poser(d.nom, [for (final e in x) '$e']);
        } else {
          c.poser(d.nom, x);
        }
      }
    }
  }

  static Object? _serialisable(Object? v) {
    if (v == null || v is String || v is num || v is bool) return v;
    if (v is List) return [for (final e in v) _serialisable(e)];
    if (v is Map) return {for (final e in v.entries) '${e.key}': _serialisable(e.value)};
    if (v is DateTime) return v.toIso8601String();
    return '$v';
  }
}

/// Pose le suivi d'une modale autour de son contenu : un formulaire du kit s'y inscrit.
class PorteeModale extends InheritedWidget {
  const PorteeModale({super.key, required this.suivi, required super.child});
  final ModaleSuivie suivi;

  static ModaleSuivie? de(BuildContext context) => context.getInheritedWidgetOfExactType<PorteeModale>()?.suivi;

  @override
  bool updateShouldNotify(PorteeModale old) => !identical(old.suivi, suivi);
}

/// Tient la pile des routes du navigateur racine.
class ObservateurRoutes extends NavigatorObserver {
  final List<Route<dynamic>> pile = [];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    // Les routes d'un navigateur démonté (application remontée) ne sont jamais retirées par le navigateur lui-même : on les oublie ici.
    pile.removeWhere((r) => r.navigator == null);
    pile.add(route);
  }
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => pile.remove(route);
  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => pile.remove(route);
  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final i = oldRoute == null ? -1 : pile.indexOf(oldRoute);
    if (i >= 0 && newRoute != null) {
      pile[i] = newRoute;
    } else {
      if (oldRoute != null) pile.remove(oldRoute);
      if (newRoute != null) pile.add(newRoute);
    }
  }
}

/// Pousse une route surgissante du kit SOUS SUIVI : le futur rendu à l'appelant survit à une fermeture par le verrou, et ne se résout qu'à la vraie
/// fermeture de la modale (rouverte) ou à son abandon (autre personne : `null`, comme une annulation).
Future<T?> pousserSuivie<T>({
  required BuildContext context,
  required String titre,
  required bool survitAuVerrou,
  required Future<T?> Function(BuildContext context, Widget Function(BuildContext ctx, Widget enfant) envelopper) pousser,
}) {
  final nav = Navigator.of(context, rootNavigator: true);
  final suivi = ModaleSuivie(titre: titre, survitAuVerrou: survitAuVerrou);
  final fin = Completer<T?>();
  Widget envelopper(BuildContext ctx, Widget enfant) {
    suivi.route = ModalRoute.of(ctx);
    return PorteeModale(suivi: suivi, child: enfant);
  }

  void lancer() {
    SuiviModales._ouvrir(suivi);
    final ctx = context.mounted ? context : nav.context;
    pousser(ctx, envelopper).then((r) {
      SuiviModales._fermer(suivi);
      if (suivi.suspendue) return; // fermée par le verrou : l'appelant attend la réouverture.
      if (!fin.isCompleted) fin.complete(r);
    }, onError: (Object e, StackTrace s) {
      SuiviModales._fermer(suivi);
      if (!fin.isCompleted) fin.completeError(e, s);
    });
  }

  suivi.rouvrir = lancer;
  suivi.vivant = () => context.mounted || nav.mounted;
  suivi.annuler = () {
    if (!fin.isCompleted) fin.complete(null);
  };
  lancer();
  return fin.future;
}
