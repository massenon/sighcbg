/// Ce que le poste FILEUL sait de sa liaison avec la mère, pour l'écran « Synchronisation » (décision U 12 du 23/11/2026) : lien, dernier échange, file d'attente, refus à traiter.
///
/// Rien n'est calculé ici : ce sont les compteurs que le moteur tient déjà (`GET /etat` du fileul, dernier cycle réussi). L'écran juge ces compteurs avec les règles et les seuils du
/// domaine (`synchroJugerLiaisonFileul`), jamais avec des constantes.
library;

/// Un refus de la mère : code, motif lisible et geste de correction (un refus se nomme).
class RefusDeLaMere {
  const RefusDeLaMere({required this.code, required this.motif, required this.geste, this.collection});
  final String code, motif, geste;
  final String? collection;

  factory RefusDeLaMere.depuis(Map<String, Object?> j) => RefusDeLaMere(
        code: '${j['code'] ?? j['refus'] ?? 'refus'}',
        motif: '${j['motif'] ?? ''}',
        geste: '${j['geste'] ?? ''}',
        collection: j['collection'] as String?,
      );
}

class InstantaneSynchroFileul {
  const InstantaneSynchroFileul({
    required this.horsLigne,
    required this.suspendu,
    required this.enAttente,
    required this.refus,
    required this.dernierEchange,
    this.tentatives = 0,
    this.derniereErreur,
    this.curseur,
  });
  final bool horsLigne, suspendu;

  /// Saisies faites ici que la mère n'a pas encore acceptées.
  final int enAttente;

  /// Opérations refusées par la mère, à traiter.
  final List<RefusDeLaMere> refus;

  /// Le dernier cycle de synchronisation réussi ; `null` : aucun depuis le démarrage de ce poste.
  final DateTime? dernierEchange;
  final int tentatives;
  final String? derniereErreur;

  /// Le rang du journal de la mère que ce poste a repris.
  final int? curseur;
}

/// Une lecture du moteur ; posée par `main.dart` quand le poste est un fileul rattaché, par les tests sinon. `null` : le poste n'a pas de moteur de fileul (poste autonome ou mère).
typedef LireSynchroFileul = Future<InstantaneSynchroFileul> Function();
LireSynchroFileul? lireSynchroFileul;
