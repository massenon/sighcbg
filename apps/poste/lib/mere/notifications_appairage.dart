import 'dart:async';

import 'package:sigh_domaine/sigh_domaine.dart';

import '../donnees/gestes_magasin.dart';
import '../donnees/magasin.dart';

/// LES NOTIFICATIONS DE L'APPAIRAGE (Direction, 24/11/2026). Le poste de la MÈRE relit le journal d'appairage de son service (`GET /admin/appairage/journal`) et, pour chaque
/// événement (code émis, modifié, annulé, expiré ; appareil appairé, modifié, révoqué ; échec nommé) :
///  * écrit une entrée au journal d'audit du poste (RG-12, collection `audit`) ;
///  * écrit UNE notification par rôle destinataire dans la collection `notifications` (le mécanisme de la cloche, même modale que les autres) : les rôles qui détiennent le
///    geste réservé « gérer l'appairage » (origine du référentiel, puis les décisions des fiches de rôle ; jamais une liste écrite ici).
/// Le texte vient du domaine (`appNotification`) : ni le code, ni la clé, ni un jeton. Rejouable : la référence `appairage:<id>` n'est écrite qu'une fois ; le curseur est le plus
/// grand identifiant déjà noté (rien d'autre à garder).
class NotificationsAppairage {
  NotificationsAppairage({required this.magasin, required this.lireJournal, this.estArchive, this.libelleProfil, DateTime Function()? horloge}) : _horloge = horloge ?? DateTime.now;

  final Magasin magasin;

  /// Le journal de la mère à partir de l'identifiant [depuis] (exclu).
  final Future<List<Map<String, Object?>>> Function(int depuis) lireJournal;

  /// Le rôle est-il archivé dans la matrice en force ? (`null` : non branché.)
  final bool Function(String role)? estArchive;

  /// Libellé d'un profil (rôle de la matrice) pour le texte ; absent : l'identifiant.
  final String Function(String profil)? libelleProfil;
  final DateTime Function() _horloge;
  Timer? _minuterie;
  final Set<int> _audites = {};
  bool _enCours = false;

  static const String prefixeReference = 'appairage:';

  /// Les rôles qui reçoivent les notifications : ceux qui détiennent le geste « gérer l'appairage » (dérivé du droit, jamais recopié).
  List<String> destinataires() {
    final g = gesteReserve(gesteGererAppairage);
    final roles = <String>{...?g?.rolesDefaut};
    for (final f in magasin.collection('rbac').actives) {
      if ((f['droitsGestes'] as Map?)?[gesteGererAppairage] == true) roles.add('${f['role']}');
    }
    final droits = gestesDuMagasin(magasin);
    return [
      for (final r in roles)
        if (r.isNotEmpty && r != 'null' && !(estArchive?.call(r) ?? false) && droits.peut(r, gesteGererAppairage)) r
    ]..sort();
  }

  /// Le plus grand identifiant d'événement déjà noté sur ce poste.
  int dernierNote() {
    var m = 0;
    for (final n in magasin.collection('notifications').toutes) {
      if (n['type'] != appTypeNotification) continue;
      final ref = '${n['reference'] ?? ''}';
      if (!ref.startsWith(prefixeReference)) continue;
      final id = int.tryParse(ref.substring(prefixeReference.length)) ?? 0;
      if (id > m) m = id;
    }
    return m;
  }

  /// Relit le journal et écrit l'audit et les notifications des événements nouveaux. Rend le nombre de notifications écrites.
  Future<int> relever() async {
    if (_enCours) return 0;
    _enCours = true;
    try {
      final evts = await lireJournal(dernierNote());
      if (evts.isEmpty) return 0;
      final notifs = magasin.collection('notifications');
      final deja = {for (final n in notifs.toutes) if (n['type'] == appTypeNotification) '${n['reference']}|${n['poste']}'};
      final roles = destinataires();
      var n = 0;
      for (final e in evts) {
        final id = (e['id'] as num?)?.toInt();
        if (id == null) continue;
        final reference = '$prefixeReference$id';
        final texte = appNotification(e, libelleProfil: libelleProfil);
        // RG-12 : l'événement est écrit au journal d'audit du poste, au nom de son auteur (la mère pour un événement qu'elle constate seule : appairage, échec, expiration).
        if (_audites.add(id)) {
        final auteur = '${e['par'] ?? ''}'.trim();
        final avant = magasin.utilisateur;
        magasin.utilisateur = auteur.isEmpty ? 'Mère (service)' : auteur;
        magasin.journaliser(texte.titre, 'M14', 'Appairage', reference, null, {
          'type': e['type'],
          'appareil': e['etiquette'],
          'role': e['role'],
          if (e['utilisateur_libelle'] != null) 'utilisateur': e['utilisateur_libelle'],
          if (e['profil'] != null) 'profil': e['profil'],
          if (e['motif'] != null) 'motif': e['motif'],
          if (e['motif_code'] != null) 'refus': e['motif_code'],
        });
        magasin.utilisateur = avant;
        }
        for (final poste in roles) {
          if (deja.contains('$reference|$poste')) continue;
          notifs.inserer({
            'type': appTypeNotification,
            'poste': poste,
            'destinataire': null,
            'libelle': texte.titre,
            'detail': texte.detail,
            'priorite': appPrioriteNotification('${e['type']}'),
            'reference': reference,
            // Une demande d'accès d'un fileul (24/11/2026) mène à « Demandes d'accès » ; le reste de l'appairage, à « Appareils et appairage ».
            'ecran': daTypesEvenements.contains('${e['type']}') ? 'mere-demandes-acces' : 'mere-appareils',
            'lue': false,
            'creeLe': _horloge().toUtc().toIso8601String(),
            'statut': 'actif',
            // L'événement et l'appareil (identifiant technique) : le RETOUR d'un appareil silencieux efface sa notification de silence (24/11/2026, lot G).
            'evenement': e['type'],
            if (e['appareil'] != null) 'appareil': e['appareil'],
          }, prefixe: 'NOT');
          n++;
        }
        // ALERTE DE SILENCE PAR POSTE : au retour de l'appareil, la notification de silence encore non lue est marquée lue d'elle-même (aucun geste à faire).
        if (e['type'] == appEvtAppareilDeRetour && e['appareil'] != null) {
          for (final x in notifs.toutes.toList()) {
            if (x['type'] == appTypeNotification && x['evenement'] == appEvtAppareilSilencieux && x['appareil'] == e['appareil'] && x['lue'] != true) {
              notifs.mettreAJour(x['id'], {'lue': true, 'resolueLe': _horloge().toUtc().toIso8601String()}, journaliser: false);
            }
          }
        }
      }
      return n;
    } finally {
      _enCours = false;
    }
  }

  void demarrer({Duration intervalle = const Duration(seconds: 15)}) {
    _minuterie?.cancel();
    _minuterie = Timer.periodic(intervalle, (_) => unawaited(relever().catchError((Object _) => 0)));
    unawaited(relever().catchError((Object _) => 0));
  }

  void arreter() {
    _minuterie?.cancel();
    _minuterie = null;
  }
}
