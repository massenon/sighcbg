import 'dart:async';

import 'package:flutter/foundation.dart';

import 'etat_sync.dart';

/// Ce que le moteur de synchronisation sait dire de lui à un instant donné (reflet de `Fileul` / `GET /etat`).
/// L'interface ne dépend pas du moteur : en production c'est `sigh_sync`, dans les tests un faux.
class InstantaneSync {
  const InstantaneSync(
      {this.horsLigne = false,
      this.suspendu = false,
      this.enAttente = 0,
      this.aTraiter = 0,
      this.tentatives = 0,
      this.derniereErreur,
      this.autonome = false,
      this.enRetard = false,
      this.liaison,
      this.dernierSucces,
      this.echecs = const [],
      this.detail = '',
      this.chemin});

  /// Le chemin du dernier échange (`local`, `relais`) d'un poste fileul ; `null` : sans objet.
  final String? chemin;

  /// Ce poste n'a aucune liaison à juger (aucune mère rejointe, ou mère sans relais) : « Autonome », jamais « Hors ligne ».
  final bool autonome;
  final LiaisonPoste? liaison;
  final DateTime? dernierSucces;
  final List<EchecSync> echecs;
  final String detail;
  final bool horsLigne;
  final bool suspendu;

  /// Le jugement du domaine dit « en retard » (battement tardif vers le relais, dernier échange ancien).
  final bool enRetard;
  final int enAttente;
  final int aTraiter;
  final int tentatives;
  final String? derniereErreur;

  factory InstantaneSync.depuisEtat(Map<String, Object?> j) => InstantaneSync(
        horsLigne: j['hors_ligne'] == true,
        suspendu: j['suspendu'] == true,
        enAttente: ((j['en_attente'] ?? 0) as num).toInt(),
        aTraiter: ((j['a_traiter'] ?? const []) as List).length,
        tentatives: ((j['tentatives'] ?? 0) as num).toInt(),
        derniereErreur: j['derniere_erreur'] as String?,
      );
}

typedef LireInstantane = Future<InstantaneSync> Function();

/// Règle de lecture, dans l'ordre : suspendu > hors ligne > en retard > en cours (des opérations attendent) > en attente du premier échange (fileul sans échange réussi daté) > synchronisé.
/// Une panne du moteur lui-même se lit « hors ligne » : jamais un voyant resté vert faute de réponse.
EtatSync lireEtat(InstantaneSync i, {DateTime? depuis}) {
  EtatSync fait(NiveauSync n, {bool avecDepuis = true}) => EtatSync(
      niveau: n,
      enAttente: i.enAttente,
      aTraiter: i.aTraiter,
      depuis: avecDepuis ? depuis : null,
      liaison: i.liaison,
      dernierSucces: i.dernierSucces,
      echecs: i.echecs,
      detail: i.detail,
      chemin: i.chemin);
  if (i.autonome) return fait(NiveauSync.autonome, avecDepuis: false);
  if (i.suspendu) return fait(NiveauSync.suspendu);
  if (i.horsLigne) return fait(NiveauSync.horsLigne);
  // La mère se juge au relais : « en retard » vient du jugement du domaine (battement tardif), pas d'un compte d'opérations.
  if (i.enRetard) return fait(NiveauSync.enRetard);
  if (i.enAttente > 0) return fait(NiveauSync.enCours);
  // Décision de la Direction du 24/11/2026 : un fileul appairé sans aucun échange réussi daté n'est pas « Synchronisé », il attend son premier échange.
  // La mère (liaison au relais) et le poste autonome ne passent pas par ici.
  if (i.liaison == LiaisonPoste.fileul && i.dernierSucces == null) return fait(NiveauSync.premierEchange);
  return fait(NiveauSync.synchronise, avecDepuis: false);
}

/// Source d'état alimentée par l'interrogation périodique du moteur. `depuis` ne change que lorsque le NIVEAU change :
/// « hors ligne depuis 12 min » doit compter à partir du début de la coupure, pas du dernier sondage.
class SourceSyncPeriodique extends ValueNotifier<EtatSync> {
  SourceSyncPeriodique(
      {required this.lire,
      this.intervalle = const Duration(seconds: 2),
      DateTime Function()? maintenant})
      : _maintenant = maintenant ?? DateTime.now,
        super(const EtatSync(niveau: NiveauSync.horsLigne)) {
    _minuterie = Timer.periodic(intervalle, (_) => actualiser());
    actualiser();
  }

  final LireInstantane lire;
  final Duration intervalle;
  final DateTime Function() _maintenant;
  Timer? _minuterie;
  bool _fini = false;

  Future<void> actualiser() async {
    InstantaneSync i;
    try {
      i = await lire();
    } catch (_) {
      i = const InstantaneSync(horsLigne: true);
    }
    if (_fini) return;
    var e = lireEtat(i);
    // Hors ligne : la coupure date du DERNIER échange réussi quand il est connu (le moteur vient de démarrer, mais la liaison, elle, est coupée depuis).
    final debut = e.niveau == NiveauSync.horsLigne && i.dernierSucces != null ? i.dernierSucces : null;
    final depuis = e.niveau == NiveauSync.synchronise || e.niveau == NiveauSync.autonome
        ? null
        : (e.niveau == value.niveau && value.depuis != null ? value.depuis : (debut ?? _maintenant()));
    e = EtatSync(
        niveau: e.niveau,
        enAttente: e.enAttente,
        aTraiter: e.aTraiter,
        depuis: depuis,
        liaison: e.liaison,
        dernierSucces: e.dernierSucces,
        echecs: e.echecs,
        detail: e.detail,
        chemin: e.chemin);
    value = e;
  }

  @override
  void dispose() {
    _fini = true;
    _minuterie?.cancel();
    super.dispose();
  }
}
