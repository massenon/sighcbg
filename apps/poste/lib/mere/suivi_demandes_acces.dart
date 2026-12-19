import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../donnees/magasin.dart';

/// LES DEMANDES D'ACCÈS EN ATTENTE, VUES DU POSTE MÈRE (demandes de la Direction du 24/11/2026, images 159 à 161 : relance).
///
/// Le service relit à intervalle le nombre de demandes d'accès en attente auprès du service de la mère ([compter], posé par `main` en mode mère ; absent ailleurs : zéro). Il nourrit :
///  * le BOUTON de la barre supérieure (icône et pastille du nombre), absent à zéro et sans le geste réservé « Gérer l'appairage » ;
///  * l'ALERTE DE RAPPEL « N demandes d'accès attendent votre décision » : à l'ouverture de session de qui gère l'appairage, puis à l'intervalle réglé
///    (`mere.rappelDemandesAccesMinutes`) ; « Plus tard » la repousse du report réglé (`mere.rappelDemandesAccesReportMinutes`). Jamais bloquante.
/// Les délais sont des réglages datés lus dans le magasin (défaut proposé, à valider) ; rien n'est écrit en dur ici.
class SuiviDemandesAcces extends ChangeNotifier {
  SuiviDemandesAcces._(this._magasin);
  final Magasin _magasin;
  static final Expando<SuiviDemandesAcces> _suivis = Expando<SuiviDemandesAcces>('SuiviDemandesAcces');
  static SuiviDemandesAcces de(Magasin m) => _suivis[m] ??= SuiviDemandesAcces._(m);

  /// Le nombre de demandes en attente au service de la mère ; `null` : service injoignable (le dernier nombre connu est gardé).
  Future<int?> Function()? compter;

  final ValueNotifier<int> enAttente = ValueNotifier<int>(0);
  Timer? _sonde;

  int? _dernierRappelMs;
  int? _reporteJusquaMs;
  String? _session;

  /// Relit le nombre (au démarrage, à intervalle, après une décision à l'écran « Demandes d'accès »).
  Future<void> actualiser() async {
    final f = compter;
    if (f == null) return;
    int? n;
    try {
      n = await f();
    } catch (_) {
      n = null;
    }
    if (n == null || n == enAttente.value) return;
    enAttente.value = n;
    notifyListeners();
  }

  void demarrer({Duration intervalle = const Duration(seconds: 30)}) {
    _sonde?.cancel();
    unawaited(actualiser());
    _sonde = Timer.periodic(intervalle, (_) => unawaited(actualiser()));
  }

  void arreter() {
    _sonde?.cancel();
    _sonde = null;
  }

  int _minutes(String cle, DateTime maintenant) =>
      seuilEntierA(_magasin.collection(parCollectionParametres).actives, cle, parametreDateIso(maintenant)) * 60000;

  /// Une NOUVELLE session (autre utilisateur, ou la même après une déconnexion) : le rappel est dû dès l'ouverture.
  void ouvrirSession(String utilisateur) {
    if (_session == utilisateur) return;
    _session = utilisateur;
    _dernierRappelMs = null;
    _reporteJusquaMs = null;
  }

  void fermerSession() => _session = null;

  /// Le rappel est-il dû maintenant ?
  bool rappelDu(DateTime maintenant) => daRappelDu(
      enAttente: enAttente.value,
      dernierMs: _dernierRappelMs,
      reporteJusquaMs: _reporteJusquaMs,
      maintenantMs: maintenant.millisecondsSinceEpoch,
      intervalleMs: _minutes(daCleRappelIntervalleMinutes, maintenant));

  /// Le rappel vient d'être montré (« Voir les demandes », fermeture) : le suivant attend l'intervalle réglé.
  void marquerMontre(DateTime maintenant) => _dernierRappelMs = maintenant.millisecondsSinceEpoch;

  /// « Plus tard » : le rappel est repoussé du report réglé.
  void plusTard(DateTime maintenant) {
    _dernierRappelMs = maintenant.millisecondsSinceEpoch;
    _reporteJusquaMs = maintenant.millisecondsSinceEpoch + _minutes(daCleRappelReportMinutes, maintenant);
  }

  /// Pour les essais : remet le nombre et l'état du rappel.
  @visibleForTesting
  void reinitialiser({int nombre = 0}) {
    arreter();
    compter = null;
    enAttente.value = nombre;
    _dernierRappelMs = null;
    _reporteJusquaMs = null;
    _session = null;
    notifyListeners();
  }
}
