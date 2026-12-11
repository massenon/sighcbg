import 'dart:async';

import 'package:sigh_domaine/sigh_domaine.dart';

import '../donnees/magasin.dart';

/// LES CARTES À VÉRIFIER PAR L'ASSURANCE, SUR CHAQUE POSTE (décisions de l'utilisateur du 10/12/2026). La marque « à vérifier » est un champ de la COUVERTURE
/// (`couverturesAssurance`, collection synchronisée par le pont) : elle arrive sur le poste de l'Assurance comme sur tous les autres. La collection `notifications`, elle, ne voyage
/// pas : chaque poste écrit donc LUI-MÊME sa notification à partir des couvertures qu'il détient — comme le circuit des achats et l'alerte des décisions de la mère —, UNE seule
/// (référence fixe), mise à jour quand le nombre change, éteinte (marquée lue) quand plus rien n'est à vérifier ; rejouable. Les destinataires sont les rôles qui MODIFIENT
/// « Assurés et cartes » (poste `editeurs:m9-assures`, lu dans la matrice par le centre de notifications : aucun rôle écrit ici). Sans nom (F5) : la règle du domaine.
class AlerteCartesAVerifier {
  AlerteCartesAVerifier._(this.magasin);
  static final Expando<AlerteCartesAVerifier> _instances = Expando('AlerteCartesAVerifier');
  static AlerteCartesAVerifier de(Magasin m) => _instances[m] ??= AlerteCartesAVerifier._(m);

  final Magasin magasin;
  DateTime Function()? horloge;
  DateTime get _maintenant => (horloge ?? magasin.horloge)();
  Timer? _minuterie;
  bool _ecoute = false;

  /// Met la notification de CE poste d'accord avec les couvertures qu'il détient. Rend l'action faite (`inserer`, `maj`, `eteindre`, `rien`).
  String verifier() {
    final nombre = assNombreCartesAVerifier(magasin.collection('couverturesAssurance').toutes);
    final notifs = magasin.collection('notifications');
    final existante = notifs.actives.where((n) => n['type'] == typeNotifCartesAVerifier && n['reference'] == referenceNotifCartesAVerifier && n['lue'] != true).firstOrNull;
    final action = assActionNotifCartes(nombre: nombre, existante: existante);
    final le = _maintenant.toUtc().toIso8601String();
    switch (action) {
      case 'inserer':
        notifs.inserer(assNotificationCartesAVerifier(nombre: nombre, le: le), prefixe: 'NOT');
      case 'maj':
        final n = assNotificationCartesAVerifier(nombre: nombre, le: le);
        notifs.mettreAJour(existante!['id'], {'libelle': n['libelle'], 'nombre': nombre, 'creeLe': le}, journaliser: false);
      case 'eteindre':
        notifs.mettreAJour(existante!['id'], {'lue': true, 'lueLe': le}, journaliser: false);
    }
    return action;
  }

  /// Démarre : à chaque changement des couvertures (une fiche arrivée par le pont compris), puis toutes les minutes.
  void demarrer({Duration intervalle = const Duration(minutes: 1)}) {
    if (!_ecoute) {
      magasin.collection('couverturesAssurance').addListener(_surChangement);
      _ecoute = true;
    }
    _minuterie?.cancel();
    _minuterie = Timer.periodic(intervalle, (_) => verifier());
    verifier();
  }

  void _surChangement() => scheduleMicrotask(verifier);

  void arreter() {
    _minuterie?.cancel();
    _minuterie = null;
    if (_ecoute) magasin.collection('couverturesAssurance').removeListener(_surChangement);
    _ecoute = false;
  }
}
