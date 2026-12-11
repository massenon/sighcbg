import 'package:sigh_domaine/sigh_domaine.dart';

import '../core/service_parametres.dart';
import '../donnees/magasin.dart';

/// LE PAPIER À EN-TÊTE PAR FORMAT, LU PAR L'IMPRESSION (Configuration v2, 07/12/2026) : branche [PapierClinique.lecteur] sur le paramètre daté `impression.papier.<format>` de la
/// base du poste, à la date de l'impression. Sans branchement (un test, un outil), la graine s'applique. Idempotent : un nouveau magasin remplace l'ancien.
void brancherPapier(Magasin m) {
  PapierClinique.lecteur = (format) => lireReglagePapier(format, serviceParametres(m, auteur: () => 'lecture').valeur(clePapier(format), parametreDateIso(DateTime.now())));
}
