# Module RH, lot 1 : affectation de poste, ancienneté unique, gestes, rôle RH (24/11/2026)

Domaine Dart pur et vecteurs JSON. Ni écrans, ni magasin, ni synchronisation (lots suivants). Les réponses de la Direction du 24/11/2026 font foi sur le PRD.

## Fait

- **Affectation** (`packages/domaine/lib/src/rh/affectation_poste.dart`) : agent, poste, service, début, fin facultative, type (principale, intérim, mutation, promotion, détachement), motif, motif de clôture, auteur, pièce, statut, lignée et version. Une affectation ne se supprime ni ne se réécrit : clôturer, archiver (RG-14) et corriger rendent une NOUVELLE VERSION de la lignée.
- Plusieurs affectations principales simultanées sont permises ; une même paire agent + poste ne se chevauche pas (bornes incluses). Les titulaires d'un poste sont les affectations principale, mutation et promotion en cours (un intérim ou un détachement n'est pas un titulaire).
- Fonctions pures : `affecter`, `cloturer`, `archiverAffectation`, `corrigerAffectation`, `muter`, `promouvoir`, `ouvrirInterim`, `postesOccupesParAgent`, `titulairesDuPoste`, `historiqueAgent` (frise), `vacanceDesPostes`, `tauxOccupationGlobalPct`. Muter et promouvoir clôturent à la veille et ouvrent d'un seul geste : rien n'est écrit si l'un des deux est refusé.
- Refus nommés (code, motif, geste) : `AFFECTATION_CHEVAUCHANTE`, `AFFECTATION_DEJA_CLOTUREE`, `POSTE_INCONNU`, `AGENT_INCONNU`, `DATE_INCOHERENTE`, `MOTIF_REQUIS`, `EFFECTIF_CIBLE_ATTEINT` (signalé, bloquant seulement si `rh.effectifCibleBloquant`, défaut non).
- **Ancienneté** (`anciennete.dart`) : une formule, années, mois et jours révolus par anniversaire de dates ; un anniversaire absent du mois tombe sur le dernier jour du mois ; la date de référence est un paramètre ; sans date d'embauche : `null` (non calculable), jamais zéro ; date provisoire marquée. Dans la clinique, dans le poste, dans la fonction. `rhaAnciennete`, `rhbAnciennete` et `paiAnciennete` l'appellent.
- **Paramètres** (base, défaut daté, « à valider ») : `rh.primeAnciennetePlafondAns` (0 : aucun plafond), `rh.congesAncienneteJours` sous la clé `rh.congesAnciennete` (paires « années:jours », vide), `rh.effectifCibleBloquant`. Le taux et le seuil de la prime d'ancienneté existent déjà (`taux_fiscaux.primeAncienneteTaux`, 2 % par année ; `taux_fiscaux.primeAncienneteSeuilAns`, 2 ans : valeurs de la maquette, « à valider ») et ne sont pas dupliqués. Aucun taux inventé.
- **Sept gestes réservés** : `rh_affecter_poste`, `rh_cloturer_affectation` (RH, DAF, Direction), `rh_proposer_remuneration` (RH, DAF), `rh_valider_remuneration` (RH, DAF, Direction ; jamais l'auteur, règle à porter au lot 2), `rh_consulter_remuneration` (DAF, Direction : un seul droit), `rh_consulter_carriere` (RH, DAF, Direction), `rh_statistiques` (Direction, DAF, RH, administrateur). Origines proposées, à valider. `gestes_reserves_test` (ordre du code) et `roles_en_dur_global_test` (+20 sites, motif daté) ajustés.
- **Rôle RH rouvert** par le générateur du jeu (`_rouvrirLeRh`, fiche `RBAC05` datée 24/11/2026, `rolesBase`) : M10 en entier, contrats et tableau de bord RH en lecture ; M1, M11, rapports et tableaux de bord fermés explicitement ; primes, frais de participation et coût de l'agent fermés. Jeu régénéré, copie mobile `rbac.livre.json` (et `modulesActifs.livre.json`) recopiée, build sans jeu vérifié (`role_rh_rouvert_test`).
- Vecteurs : `test/vecteurs/rh_affectation.json`, `rh_anciennete.json`, rejoués par `test/affectation_poste_test.dart`.

## Écart daté (ancienneté)

L'ancienneté de la paie passe de « jours / 365,25 » à l'anniversaire de dates : à l'anniversaire exact (par exemple deux ans pile, 730 jours), le résultat était 1 an, il est 2 ans. Aucun test validé n'a changé de résultat. Les bulletins déjà générés gardent leur valeur ; un recalcul à l'anniversaire exact peut différer d'un an de prime.

## Limites et non fait

- Le plafond de la prime et les congés d'ancienneté sont déclarés (non branchés : lot 2 pour la paie, lot 3 pour les congés). `rh_valider_remuneration` : séparation de l'auteur au lot 2.
- Aucun écran « Affectation de poste » ni « Carrière » (les gestes ne portent pas d'écran) ; la reprise initiale des affectations est au lot 3.
- `INTERIM_SANS_FIN` du plan n'est pas porté (hors des refus demandés).
- Échecs de suite hors périmètre constatés au domaine : `cfb_regles_test` (essentielles), `mecef_imprimante_modes_test`, `pat_certificat_variables_test` (écran `m14-soignant-fiche`) ; côté poste `generer_jeu_baguidi_test` (172 fichiers de référence contre 171 attendus) : non causés par ce lot.
