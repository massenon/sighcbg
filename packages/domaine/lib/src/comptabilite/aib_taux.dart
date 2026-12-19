/// LE TAUX DE L'AIB SE SAISIT (décision du 01/12/2026) : plus de barème, plus de taux semé, plus de validation. L'AIB ne s'applique qu'au PAIEMENT DES SALAIRES, au
/// PAIEMENT DES PRESTATIONS DE SERVICE EXTERNES (fournisseurs, prestataires) et au RÈGLEMENT DES PARTS ASSURÉES par une compagnie d'assurance ; JAMAIS à un patient
/// (interne ou externe), à qui l'on ne demande ni IFU ni AIB.
///
/// Deux TAUX GÉNÉRAUX, des paramètres datés (registre `parametres`, famille « AIB ») qu'un agent habilité règle : celui des salaires et celui des prestations de
/// service. Ils s'appliquent D'OFFICE à chaque opération du flux, et l'agent peut les modifier sur une opération (un bulletin, un paiement de prestataire). Sans taux
/// réglé, le taux vaut 0 (aucune AIB) — jamais un taux inventé. Pour une compagnie d'assurance, l'agent saisit le taux à chaque facture : la clinique l'ajoute à sa
/// facture, ou l'assureur le retient au règlement (tous ne la retiennent pas).
///
/// Un taux est un POURCENTAGE de 0 à 100, DÉCIMAL permis (« 2,5 »), deux décimales au plus.
library;

/// Le taux général de l'AIB sur les salaires (appliqué à chaque bulletin, modifiable sur un bulletin à valider).
const String aibCleTauxSalaires = 'aib.tauxSalaires';

/// Le taux général de l'AIB sur les prestations de service externes (appliqué à chaque retenue, modifiable à l'opération).
const String aibCleTauxPrestations = 'aib.tauxPrestations';

/// Le taux général de l'AIB sur les parts assurées réglées par une compagnie d'assurance (proposé à chaque facture à un assureur, modifiable).
const String aibCleTauxAssurances = 'aib.tauxAssurances';

/// Lit un taux saisi (« 2,5 », « 2.5 », 2.5) ; `null` s'il est illisible.
num? aibLireTaux(Object? v) {
  if (v is num) return v.isFinite ? v : null;
  final s = '${v ?? ''}'.trim().replaceAll(',', '.').replaceAll('%', '').trim();
  if (s.isEmpty) return null;
  return num.tryParse(s);
}

/// Le refus nommé d'un taux saisi, ou `null` : un pourcentage de 0 à 100, deux décimales au plus.
String? aibControlerTaux(Object? v) {
  final t = aibLireTaux(v);
  if (t == null) return 'AIB_TAUX_INVALIDE : le taux de l’AIB (« ${v ?? ''} ») doit être un nombre, en pourcentage (exemple : 2,5).';
  if (t < 0 || t > 100) return 'AIB_TAUX_INVALIDE : le taux de l’AIB doit être compris entre 0 et 100 %.';
  if ((t * 100).roundToDouble() != t * 100) return 'AIB_TAUX_INVALIDE : le taux de l’AIB porte au plus deux décimales.';
  return null;
}

/// Le montant de l'AIB sur [base] au [taux] (en %), arrondi au franc.
int aibMontant(num base, num taux) => (base * taux / 100).round();

/// Le libellé d'un taux : « 2,5 % », « 5 % ».
String aibLibelleTaux(num t) => '${t == t.roundToDouble() ? t.toInt() : '$t'.replaceAll('.', ',')} %';
