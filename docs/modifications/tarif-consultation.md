# Tarif de consultation par spécialité (21/11/2026)

Demande de la Direction : un écran de tarifs de consultation ; dans « Nouvelle consultation », le tarif est une sélection (plus une saisie) et le champ « Type de consultation » liste aussi les consultations des spécialités.

## Constat de départ
- Le formulaire « Nouvelle consultation » (`m2/cs_consultations.dart`) avait un champ « Type » à quatre valeurs écrites en dur (Consultation, Contrôle, Urgence, Domicile) et un champ « Tarif (FCFA) » libre, prérempli à 3000.
- Le moteur des prix (`TarifsPoste`, `ReferentielTarifs`) porte neuf prestations de la famille `CONSULTATION` (MG01, CH01, MA01, MT01 à MT03, CONS-DOM-GEN, CONS-DOM-SPE, CONS-SPE-SRV) ; une spécialité se rattache à sa prestation par `acteConsultation` (CH01 pour dix d'entre elles ; aucune pour médecine du travail, santé publique, imagerie).

## Fichiers
- `apps/poste/lib/modules/m2/cs_tarifs_consultation.dart` (nouveau) : `typesConsultation` (prestations CONSULTATION actives + une entrée par spécialité active, tout tiré des données), `prixDuType` (prix du moteur à un jour), `optionsTarifDuPrix`, `refusSansPrixConsultation` (code `TARIF_CONSULTATION_ABSENT`, motif, geste) et l'écran `EcranTarifsConsultation` (`m2-tarifs-consultation`) : tableau type / origine / code de prix / prix non assuré / prix assuré / état / depuis, « à valider » sans prix, commande « Proposer / Modifier le prix » (absente sans le geste `tarif_decider`).
- `apps/poste/lib/modules/cfg/cft_tarifs.dart` : `ouvrirPrixPrestation` (déjà ajoutée par la branche principale) reçoit un paramètre `tarifs` (le poste de prix de l'appelant, donc ses droits).
- `apps/poste/lib/modules/cfg/tarifs_ecran.dart` : `tarifsDeLEcran(..., peutEditerEcran:)`.
- `apps/poste/lib/modules/m2/cs_consultations.dart` : champ « Type de consultation » (liste tirée des données, « — tarif à valider » en suffixe quand le prix manque, ancien type conservé à la modification) ; un champ « Tarif (FCFA) » de SÉLECTION par type (colonnes non assuré / assuré du prix en vigueur), qui paraît selon le type choisi ; à l'enregistrement, prix relu à la DATE de la consultation ; sans prix : refus nommé renvoyant à « Tarifs de consultation ». Enregistre `type` (libellé), `typeValeur`, `tarifCode`, `tarifColonne`, `tarif`, et `specialite` pour un type de spécialité. Type et colonne inchangés à la modification : le tarif déjà porté est conservé.
- `apps/poste/lib/core/donnees_navigation.dart` : `adapterManifeste` ajoute l'écran au ruban (rangée « RDV, Visites & Consultations » et rangée « Configuration Clinique »), sans toucher à `manifeste.json` ; `avecTarifsConsultation` (appelée par `aChaud`) lui donne ses droits de lecture : ceux de « Consultations » et de « Tarifs et prix ».
- `apps/poste/lib/modules/m2/registre_m2.dart` : `m2-tarifs-consultation`.
- `apps/poste/lib/modules/m1/fiche.dart`, `fiche_impression.dart` : une consultation « à domicile » se reconnaît aussi à son libellé de type (les types tarifés ne s'appellent plus « Domicile »).
- `apps/poste/test/m2_tarifs_consultation_test.dart` (nouveau, 10 tests).

## Décisions
- Proposer / modifier un prix depuis cet écran = le geste réservé « décider un prix » (jamais le droit d'éditer l'écran, que la matrice ne donne pas ici). Lecture : profils de « Consultations » et de « Tarifs et prix » (la DAF y accède par ce dernier).
- Aucun écart aux textes de parité : `m2-consultations.json` ne porte ni « Type » ni « Tarif (FCFA) » de formulaire ; aucune attente modifiée.
- Pas de code de prix inventé : une spécialité sans prestation rattachée ouvre « Nouvelle prestation » préremplie (famille et libellé), le code reste à saisir.

## Tests
- `m2_tarifs_consultation_test.dart` : 10/10.
- Relancés et verts : `m2_consultation_test.dart`, `m2_accueil_test.dart`, `specialites_test.dart`, `cfg_tarifs_test.dart` (79 tests), `adaptations_navigation_test.dart`, `coque_droits_test.dart`.
- `parite_hubs_test.dart` : 4 tests échouent sur `hub-imp` (carte « imp-accueil » absente, état vide non dit), à cause de l'adaptation « Importation de données » de la branche principale, sans lien avec ce sujet (le hub de M2 passe).
- `controle-identite.mjs` : 0. Cliquet des valeurs en dur : un écart dans `cfb_notifications.dart` (« 125 »), qui ne vient pas de ce sujet.
- Fusion : la branche principale a été fusionnée dans ce dossier avant la consigne d'annulation ; le conflit de `cft_tarifs.dart` est résolu en gardant sa `ouvrirPrixPrestation` (paramètre `tarifs` ajouté).

## Limites et reste à faire
- Après création de la prestation d'une spécialité sans prix, il faut la rattacher dans le répertoire des spécialités (champ « Acte de consultation ») : non automatique.
- Le prix proposé par colonne (assuré / non assuré) est choisi à la main ; il n'est pas déduit de la carte du patient.
- Les formulaires de rendez-vous (`ag_*`) gardent leur champ « Tarif » : hors périmètre de la demande.
- Types « Contrôle » et « Urgence » : n'existent plus que si une prestation de la famille consultation les porte.
- Non vérifié à l'écran (tests de widgets seulement).
