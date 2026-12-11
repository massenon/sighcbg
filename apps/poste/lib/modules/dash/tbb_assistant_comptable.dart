import 'package:flutter/material.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/installation_poste.dart';
import '../../shell/contexte_ecran.dart';
import 'tbb_commun.dart';

/// Le tableau de bord de l'Assistant de Direction (`dash-assistant-comptable`), dans son propre fichier depuis le 07/12/2026 (il vivait dans `tbb_postes.dart`).
/// Lecture seule : règles dans `packages/domaine/lib/src/tableaux_de_bord/tbb_regles.dart`.

// ---------------------------------------------------------------------------------------------------------------------------------------------
// dash-assistant-comptable (« Assistant de Direction ») — activités 7 et 8 : recouvrer les créances, « SURTOUT les assureurs ».
// ---------------------------------------------------------------------------------------------------------------------------------------------

class EcranDashAssistantDirection extends StatelessWidget with EcranMaquette {
  const EcranDashAssistantDirection({super.key});

  @override
  String get titre => 'Tableau de bord — Assistant de Direction';

  @override
  String get description => 'Créances assureur, obligations fiscales, point de caisse et inventaires.';

  @override
  Widget build(BuildContext context) => TableauTbb(
        collections: const ['factures', 'facturesMere', 'echeancesFiscales', 'ecritures', 'produits'],
        construire: (c) => TbbDisposition(
          releve: tbbAssistantDirection(
              factures: lire(c, 'factures'),
              echeances: echeancesVisibles(c.magasin),
              ecritures: lire(c, 'ecritures'),
              produits: lire(c, 'produits'),
              auj: c.aujourdhui,
              // Relevé du 07/12/2026 : le reste dû RÉEL des compagnies (règlements et rejets clôturés déduits).
              meres: lire(c, 'facturesMere')),
          raccourcis: [
            raccourci('m9-creances', 'hourglass', 'Créances', 'Recouvrement — activités 7 et 8'),
            raccourci('m12-echeances', 'calendar-clock', 'Échéances fiscales', 'Impôts, CNSS, CCIB — activité 13'),
            raccourci('m8-caisse', 'banknote', 'Point de caisse', 'Activité 25 — lecture seule'),
            raccourci('m12-ecritures', 'book-open', 'Écritures comptables', 'Livres de compte — activité 1'),
          ],
          parcours: const [
            ParcoursDef('Recouvrer les créances', 'hourglass', action: 'Créances', detail: 'Activités 7 et 8 de votre description de poste.', [
              EtapeDef('Voir les créances assureur', ecran: 'm9-creances'),
              EtapeDef('Émettre la facture mère', ecran: 'm9-facture-mere', detail: 'Elle n’est émise que si elle se recoupe exactement avec ses filles.'),
              EtapeDef('Relancer les compagnies', ecran: 'm9-relances'),
              EtapeDef('Enregistrer le règlement', ecran: 'm9-facture-mere'),
            ]),
            ParcoursDef('Tenir les obligations', 'calendar-clock', action: 'Échéances', detail: 'Activité 13 — Impôts, CNSS, CCIB.', [
              EtapeDef('Suivre le calendrier fiscal', ecran: 'm12-echeances'),
              EtapeDef('Déclarer à bonne date', ecran: 'm12-echeances'),
              EtapeDef('Payer et classer la quittance', ecran: 'm12-echeances'),
            ]),
            ParcoursDef('Point de caisse et inventaires', 'banknote', action: 'Point de caisse', detail: 'Activités 23 et 25.', [
              EtapeDef('Faire le point journalier de la caisse', ecran: 'm8-caisse', detail: 'En lecture : vous constatez, vous n’encaissez pas.'),
              EtapeDef('Inventorier réactifs et médicaments d’urgence', ecran: 'm5-reactifs'),
              EtapeDef('Rendre compte à la Direction', poste: 'Direction'),
            ]),
          ],
        ),
      );
}
