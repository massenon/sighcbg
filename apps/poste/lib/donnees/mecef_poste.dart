import 'package:sigh_domaine/sigh_domaine.dart' as d;

import '../core/service_parametres.dart';
import 'boitier_usb_poste.dart';
import 'magasin.dart';
import 'surcharges_poste.dart';

/// Le MODE de certification MECeF en vigueur à [maintenant] (lot L3, décision de la Direction du 09/11/2026) : le paramètre `mecef.mode` du registre du lot L0,
/// LU en base (défaut `boitier`, versionné par date, synchronisé par le journal), jamais une constante. Une valeur inconnue retombe sur le défaut.
///
/// Le mode ne s'inscrit pas dans `usagesParametres` : il ne fixe aucun contenu de la pièce (la pièce porte le mode sous lequel la tentative a eu lieu,
/// `modeMecef`), et l'inscrire interdirait de le rebasculer le jour même.
String modeMecefDuPoste(Magasin m, DateTime maintenant) {
  final service = serviceParametres(m, auteur: () => m.utilisateur, horloge: () => maintenant);
  return d.mecefModeEnVigueur(service.valeur(d.mecefCleMode, d.parametreDateIso(maintenant)));
}

/// Le MODÈLE du boîtier MECeF en vigueur à [maintenant] (décision de la Direction de Baguidi du 16/11/2026 : un ELTRADE CC300) : le réglage de clinique
/// `mecef.modeleBoitier` du registre, LU en base (semé à « ELTRADE CC300 », versionné par date, synchronisé par le journal). `null` : non renseigné.
String? modeleBoitierDuPoste(Magasin m, DateTime maintenant) {
  final service = serviceParametres(m, auteur: () => m.utilisateur, horloge: () => maintenant);
  return d.mecefModeleBoitierEnVigueur(service.valeur(d.mecefCleModeleBoitier, d.parametreDateIso(maintenant)));
}

/// L'adaptateur du mode en vigueur. Tant qu'aucun adaptateur réel n'existe (lot M3 : l'interface et le protocole du boîtier ELTRADE CC300, et le dossier
/// d'interface e-MECeF de la DGI ne figurent dans aucun document remis), c'est l'adaptateur « non configuré » : il REFUSE en nommant (le modèle compris) et ne
/// fabrique aucun numéro. Depuis le 24/11/2026 (boîtier en USB), une liaison réglée (`mecef.boitier.voie`) rend l'adaptateur du boîtier USB : toujours non
/// configuré pour l'émission (jeu de commandes non publié), il nomme la liaison et sait tester le boîtier ; la vente reste en attente de certification.
d.AdaptateurMecef adaptateurDuPoste(Magasin m, DateTime maintenant) => d.adaptateurPourModeEtLiaison(modeMecefDuPoste(m, maintenant),
    modeleBoitier: modeleBoitierDuPoste(m, maintenant), reglages: reglagesBoitierDuPoste(m, maintenant), sonde: sondeBoitierDuPoste());

/// L'IMPRIMANTE DE CAISSE en vigueur à [maintenant] (décision de la Direction de Baguidi du 16/11/2026, E3761) : les réglages de clinique (modèle,
/// largeur du papier, interface), LUS en base. Depuis le 17/11/2026, le boîtier ELTRADE CC300 est AUSSI l'imprimante de caisse : tant que le réglage
/// « intégrée au boîtier » reste coché (défaut), le modèle est celui du boîtier (`mecef.modeleBoitier`) et l'interface celle du boîtier. Décoché, aucun autre
/// modèle n'est fourni pour Baguidi : modèle et interface restent « à renseigner » tant que la clinique ne les a pas réglés. Seule la largeur est appliquée (aperçu et PDF du ticket de caisse) ; aucun pilote n'est branché.
///
/// Depuis le 01/12/2026, un FILEUL peut tenir pour lui-même une valeur propre de chacun des quatre réglages (`SurchargesPoste`) : elle prime sur celle de la clinique pour CE poste
/// seul. Ce lecteur rend la valeur EFFECTIVE (ce que le poste imprime) ; [imprimanteCaisseDeLaClinique] rend celle de la clinique (l'écran qui la règle).
d.ImprimanteCaisse imprimanteCaisseDuPoste(Magasin m, DateTime maintenant) => _imprimante(m, maintenant, surcharges: true);

/// L'imprimante de caisse de la CLINIQUE (registre des paramètres), sans la valeur propre de ce poste.
d.ImprimanteCaisse imprimanteCaisseDeLaClinique(Magasin m, DateTime maintenant) => _imprimante(m, maintenant, surcharges: false);

d.ImprimanteCaisse _imprimante(Magasin m, DateTime maintenant, {required bool surcharges}) {
  final service = serviceParametres(m, auteur: () => m.utilisateur, horloge: () => maintenant);
  final date = d.parametreDateIso(maintenant);
  Object? lire(String cle) {
    final clinique = service.valeur(cle, date);
    return surcharges ? SurchargesPoste.effective(m, cle, clinique) : clinique;
  }

  return d.imprimanteCaisseEnVigueur(
      integree: lire(d.cleImprimanteIntegree) != false,
      modeleBoitier: service.valeur(d.mecefCleModeleBoitier, date),
      modele: lire(d.cleImprimanteModele),
      largeur: lire(d.cleImprimanteLargeurPapier),
      interface: lire(d.cleImprimanteInterface));
}
