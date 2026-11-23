/// LES COMPTES DE LA CAISSE LUS D'UN PARAMÈTRE (Direction de Baguidi, 23/11/2026, décisions BK) : aucun compte du plan SYSCOHADA n'est écrit dans une règle sans être une GRAINE « à valider »
/// que la clinique (le comptable) remplace par une version datée du paramètre.
///
///  * crédit patient = « clients, avances et acomptes reçus » (4191) : ce que la clinique DOIT au patient (trop-perçu conservé, crédit à imputer ou à rendre) ;
///  * attente d'écart = compte d'attente (471) : l'écart de caisse y repose TANT QU'IL N'EST PAS QUALIFIÉ ;
///  * manquant = charge (658), excédent = produit (758) : la régularisation datée et motivée du comptable ;
///  * produit d'avoir = le compte débité par un avoir ou un retour validé (706 par défaut, ou un compte de rabais/avoir) ;
///  * clients (patients) = 411 : la créance que l'imputation du crédit solde (jamais le 706, déjà constaté).
///
/// Une valeur vide ou absente ramène la graine ; aucune de ces graines n'est présentée comme arrêtée.
library;

const String cleCaisseCompteCreditPatient = 'caisse.compteCreditPatient';
const String cleCaisseCompteAttenteEcart = 'caisse.compteAttenteEcart';
const String cleCaisseCompteEcartManquant = 'caisse.compteEcartManquant';
const String cleCaisseCompteEcartExcedent = 'caisse.compteEcartExcedent';
const String cleCaisseCompteProduitAvoir = 'caisse.compteProduitAvoir';
const String cleCaissePlusieursSessionsParGuichet = 'caisse.plusieursSessionsParGuichet';

/// Les graines (« à valider » par le comptable).
const String compteCreditPatientGraine = '419100';
const String compteAttenteEcartGraine = '471000';
const String compteEcartManquantGraine = '658000';
const String compteEcartExcedentGraine = '758000';
const String compteProduitAvoirGraine = '706000';

/// La créance sur le patient (clients) : le compte que l'imputation d'un crédit patient solde.
const String compteClientsPatients = '411000';

class ComptesCaisse {
  const ComptesCaisse({
    this.creditPatient = compteCreditPatientGraine,
    this.attenteEcart = compteAttenteEcartGraine,
    this.ecartManquant = compteEcartManquantGraine,
    this.ecartExcedent = compteEcartExcedentGraine,
    this.produitAvoir = compteProduitAvoirGraine,
  });

  final String creditPatient;
  final String attenteEcart;
  final String ecartManquant;
  final String ecartExcedent;
  final String produitAvoir;

  /// Les comptes EN VIGUEUR : [valeur] lit un paramètre par sa clé (version datée en vigueur) ; vide, la graine.
  factory ComptesCaisse.depuis(Object? Function(String cle) valeur) {
    String lire(String cle, String graine) {
      final v = '${valeur(cle) ?? ''}'.trim();
      return v.isEmpty ? graine : v;
    }

    return ComptesCaisse(
      creditPatient: lire(cleCaisseCompteCreditPatient, compteCreditPatientGraine),
      attenteEcart: lire(cleCaisseCompteAttenteEcart, compteAttenteEcartGraine),
      ecartManquant: lire(cleCaisseCompteEcartManquant, compteEcartManquantGraine),
      ecartExcedent: lire(cleCaisseCompteEcartExcedent, compteEcartExcedentGraine),
      produitAvoir: lire(cleCaisseCompteProduitAvoir, compteProduitAvoirGraine),
    );
  }
}
