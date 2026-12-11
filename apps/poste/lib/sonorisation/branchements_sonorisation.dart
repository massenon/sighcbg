import 'dart:async';

import 'package:sigh_domaine/sigh_domaine.dart';

import '../donnees/magasin.dart';
import 'sonorisation_poste.dart';

/// L'événement sonore d'une ALERTE du centre de notifications (`source`, `cle`, `priorite` de `AlerteNotif`) : le son est un canal, il ne décide d'aucune alerte. Une alerte sans
/// correspondance précise dit « notification reçue » (ou « alerte critique » si elle est critique). Jamais un détail de l'alerte : la phrase est générique (S-1).
String evenementSonoreDeAlerte({required String source, required String cle, required String priorite}) {
  switch (source) {
    case 'stock_seuil':
      return priorite == 'critique' ? 'stock_rupture' : 'stock_seuil';
    case 'lots_peremption':
      return 'stock_peremption';
    case 'mecef_rejet':
      return 'facture_rejetee';
    case 'labo_a_traiter':
      return 'labo_nouvelle_demande';
    case 'labo_a_saisir':
      return 'notification_recue';
  }
  return priorite == 'critique' ? 'alerte_critique' : 'notification_recue';
}

/// Annonce les alertes NOUVELLES (celles que `SonAlertes` vient de sonner) : un événement par code, l'anti-rafale du domaine évite le doublon. [service] : celui du poste.
void annoncerAlertes(Iterable<({String source, String cle, String priorite})> alertes, {SonorisationPoste? service}) {
  final s = service ?? SonorisationPoste.courant;
  final codes = <String>{for (final a in alertes) evenementSonoreDeAlerte(source: a.source, cle: a.cle, priorite: a.priorite)};
  // Le plus grave d'abord : une rupture passe avant une simple notification, et une annonce ne couvre pas l'autre.
  final ordre = [for (final c in codes) c]..sort((a, b) => (evenementSonore(b)?.gravite.index ?? 0).compareTo(evenementSonore(a)?.gravite.index ?? 0));
  for (final c in ordre.take(2)) {
    unawaited(s.dire(c));
  }
}

/// Les événements du MAGASIN qui ne passent pas par une alerte : une sortie de patient finalisée (à facturer) et les rendez-vous qui approchent.
/// Le premier passage ne fait que RETENIR l'état existant (rien n'est annoncé à l'ouverture du poste). [peutFacturer] / [peutVoirRendezVous] : le profil connecté a-t-il l'écran
/// (la matrice en force décide, aucun rôle n'est écrit ici) ; sans ce droit, l'annonce ne concerne pas ce poste.
class BrancheSonorisation {
  BrancheSonorisation(this.magasin, this.service, {required this.peutFacturer, required this.peutVoirRendezVous, DateTime Function()? horloge})
      : _horloge = horloge ?? DateTime.now;
  final Magasin magasin;
  final SonorisationPoste service;
  final bool Function() peutFacturer;
  final bool Function() peutVoirRendezVous;
  final DateTime Function() _horloge;

  CollectionMagasin? _admissions;
  final Set<Object?> _sortiesVues = {};
  final Set<Object?> _rappelsFaits = {};
  Timer? _minuteur;
  bool _amorce = false;

  void demarrer({bool minuteur = true}) {
    _admissions = magasin.collection('admissions')..addListener(_surAdmissions);
    _surAdmissions();
    _amorce = true;
    if (minuteur) {
      _minuteur = Timer.periodic(const Duration(seconds: 60), (_) => verifierRendezVous());
    }
  }

  void arreter() {
    _admissions?.removeListener(_surAdmissions);
    _minuteur?.cancel();
  }

  void _surAdmissions() {
    final nouvelles = <Object?>[];
    for (final a in magasin.collection('admissions').actives) {
      if ('${a['statut']}' != 'sortie') continue;
      if (_sortiesVues.add(a['id'])) nouvelles.add(a['id']);
    }
    if (_amorce && nouvelles.isNotEmpty && peutFacturer()) unawaited(service.dire('sortie_a_facturer'));
  }

  /// Un rendez-vous à venir dans la fenêtre de rappel : une seule annonce par rendez-vous.
  void verifierRendezVous() {
    if (!peutVoirRendezVous()) return;
    // L'avance du rappel est un RÉGLAGE du poste (écran « Sonorisation »), 0 : pas de rappel.
    final avance = Duration(minutes: service.reglages.rappelRendezVousMinutes);
    if (avance <= Duration.zero) return;
    final maintenant = _horloge();
    for (final r in magasin.collection('rendezvous').actives) {
      final statut = '${r['statut'] ?? ''}'.toLowerCase();
      if (statut.contains('annul') || statut.contains('honor') || statut.contains('termin') || statut.contains('absent')) continue;
      final quand = agDate(r['date']);
      if (quand == null) continue;
      final reste = quand.difference(maintenant);
      if (reste.isNegative || reste > avance) continue;
      if (_rappelsFaits.add(r['id'])) {
        unawaited(service.dire('rdv_rappel'));
        return;
      }
    }
  }
}
