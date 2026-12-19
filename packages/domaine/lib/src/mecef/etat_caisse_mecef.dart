/// L'ÉTAT DE LA CAISSE VU DE LA MECeF (décision AX de la Direction, 23/11/2026, reprise du projet d'origine) : ce qui a été encaissé et n'est pas encore normalisé.
///
///  * une VENTE ENCAISSÉE est une facture, hors pro-forma, dont le montant payé est STRICTEMENT POSITIF (à défaut de montant, le statut de paiement « soldée ») ; elle compte
///    tant que sa facture n'est pas normalisée (`valide`) ni sans objet ;
///  * les AVOIRS en attente de certification se comptent À PART ;
///  * un montant ABSENT rend le total « Non calculable » : `null`, jamais zéro (RG « non calculable n'est pas zéro »). Sans pièce, le total est 0 : il est connu.
///
/// Aucun nom de rôle, aucune donnée de clinique : le domaine ne lit que les champs d'une pièce.
library;

/// Ce que l'état lit d'une facture.
class PieceCaisseMecef {
  const PieceCaisseMecef({required this.numero, this.proforma = false, this.montantPaye, this.statutPaiement, this.statutMecef});
  final String numero;
  final bool proforma;
  final num? montantPaye;
  final String? statutPaiement;
  final String? statutMecef;

  factory PieceCaisseMecef.depuisJson(Map<String, Object?> j) => PieceCaisseMecef(
        numero: '${j['numero']}',
        proforma: j['proforma'] == true,
        montantPaye: j['montantPaye'] is num ? j['montantPaye'] as num : null,
        statutPaiement: j['statutPaiement'] as String?,
        statutMecef: j['statutMecef'] as String?,
      );
}

/// Ce que l'état lit d'un avoir.
class AvoirCaisseMecef {
  const AvoirCaisseMecef({this.reference, this.montant, this.statutMecef});
  final String? reference;
  final num? montant;
  final String? statutMecef;

  factory AvoirCaisseMecef.depuisJson(Map<String, Object?> j) =>
      AvoirCaisseMecef(reference: j['reference'] as String?, montant: j['montant'] is num ? j['montant'] as num : null, statutMecef: j['statutMecef'] as String?);
}

/// L'état : [ventesMontant] et [avoirsMontant] valent `null` quand un montant ne se calcule pas.
class EtatCaisseMecef {
  const EtatCaisseMecef(
      {required this.ventes, required this.parEtat, required this.ventesIncalculables, required this.ventesMontant, required this.avoirs, required this.avoirsIncalculables, required this.avoirsMontant});
  final int ventes;
  final Map<String, int> parEtat;
  final int ventesIncalculables;
  final num? ventesMontant;
  final int avoirs;
  final int avoirsIncalculables;
  final num? avoirsMontant;

  /// Au moins un total ne se calcule pas : l'écran le dit au lieu d'afficher zéro.
  bool get nonCalculable => ventesMontant == null || avoirsMontant == null;
}

/// L'état canonique d'une pièce : les identifiants STOCKÉS ne se renomment pas.
String _etatCanonique(String? stocke) {
  switch (stocke) {
    case 'valide':
      return 'normalisee';
    case 'a_verifier':
      return 'a_verifier';
    case 'rejete':
      return 'refusee';
    case 'expiree':
      return 'expiree';
    default:
      return 'en_attente';
  }
}

EtatCaisseMecef etatCaisseMecef(Iterable<PieceCaisseMecef> factures, Iterable<AvoirCaisseMecef> avoirs) {
  final ventes = factures.where((f) {
    final encaissee = f.montantPaye != null ? f.montantPaye! > 0 : f.statutPaiement == 'soldee';
    return !f.proforma && encaissee && f.statutMecef != 'valide' && f.statutMecef != 'sans_objet';
  }).toList();
  final parEtat = <String, int>{};
  for (final f in ventes) {
    final e = _etatCanonique(f.statutMecef);
    parEtat[e] = (parEtat[e] ?? 0) + 1;
  }
  final inc = ventes.where((f) => f.montantPaye == null).length;
  final enAttente = avoirs.where((a) => a.statutMecef == 'en_attente').toList();
  final avInc = enAttente.where((a) => a.montant == null).length;
  return EtatCaisseMecef(
    ventes: ventes.length,
    parEtat: parEtat,
    ventesIncalculables: inc,
    ventesMontant: ventes.isEmpty ? 0 : (inc > 0 ? null : ventes.fold<num>(0, (t, f) => t + f.montantPaye!)),
    avoirs: enAttente.length,
    avoirsIncalculables: avInc,
    avoirsMontant: enAttente.isEmpty ? 0 : (avInc > 0 ? null : enAttente.fold<num>(0, (t, a) => t + a.montant!)),
  );
}
