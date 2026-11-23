import 'package:flutter/foundation.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

/// La fiche qu'une recherche veut ouvrir : un TYPE et un IDENTIFIANT (jamais une liste filtrée).
class CibleFiche {
  const CibleFiche(this.type, this.id, {this.ecran});
  final TypeFiche type;
  final String id;

  /// L'écran de la fiche visé, quand un type en a plusieurs (la facture d'un patient, la facture d'un fournisseur) ; `null` : n'importe quel écran de ce type.
  final String? ecran;

  bool vise(TypeFiche t, String? e) => type == t && (ecran == null || e == null || ecran == e);

  @override
  bool operator ==(Object other) => other is CibleFiche && other.type == type && other.id == id && other.ecran == ecran;

  @override
  int get hashCode => Object.hash(type, id, ecran);
}

/// LA PASSERELLE ENTRE LA RECHERCHE ET LES FICHES (Direction, 23/11/2026). La recherche dépose la cible, la coque ouvre l'écran de la fiche, et l'écran de la fiche la PREND : il s'ouvre sur
/// l'élément demandé par son identifiant. Un écran déjà ouvert la reçoit par l'écoute ([abonner]). Une cible qu'aucun écran ne prend (écran fermé au rôle) est jetée à la prochaine
/// demande : elle ne survit pas à un autre geste.
class CiblesFiches {
  const CiblesFiches._();

  static final ValueNotifier<CibleFiche?> _demande = ValueNotifier<CibleFiche?>(null);

  /// Dépose la cible : l'écran de la fiche la prendra à son ouverture (ou tout de suite, s'il est déjà ouvert).
  static void deposer(CibleFiche c) {
    _demande.value = null;
    _demande.value = c;
  }

  /// L'identifiant en attente pour ce type, retiré de la passerelle ; `null` si la demande vise un autre type ou si rien n'attend.
  static String? prendre(TypeFiche type, {String? ecran}) {
    final d = _demande.value;
    if (d == null || !d.vise(type, ecran)) return null;
    _demande.value = null;
    return d.id;
  }

  /// Écoute les demandes de ce type pour un écran DÉJÀ ouvert ; rend la fonction qui se désabonne. [alAbonnement] reçoit l'identifiant et le retire de la passerelle.
  static VoidCallback abonner(TypeFiche type, void Function(String id) alAbonnement, {String? ecran}) {
    void ecoute() {
      final d = _demande.value;
      if (d == null || !d.vise(type, ecran)) return;
      _demande.value = null;
      alAbonnement(d.id);
    }

    _demande.addListener(ecoute);
    return () => _demande.removeListener(ecoute);
  }

  /// Pour les tests : vide la passerelle.
  @visibleForTesting
  static void vider() => _demande.value = null;
}
