# Mobile de la Direction, suites (réponses du 23/11/2026, nuit) : validation signée, canal et interrupteur, rôles, ventilations

Suite de `docs/modifications/mobile-direction-23-11.md` (tableau de bord, pilotage, validations en lecture). Décisions de la Direction (`docs/prd/DECISIONS-2026-11-21.md`, lignes « Mobile ») : validation depuis le téléphone OUVERTE (décision signée appliquée par la mère) ; le canal chiffré SUIT l'interrupteur de publication ; `consulter_tableau_mobile` élargi par le RBAC ; ventilations non nominatives à publier.

## 1. Valider depuis le téléphone (décision signée)

Même mécanisme que « valider à distance » du poste (`validation_distance_signee`, `decision_signee.dart`), mêmes refus nommés.

| Étape | Qui | Ce qui se passe |
|---|---|---|
| Commande | téléphone | « Valider (signé) » n'existe QUE pour le détenteur du geste réservé `valider_a_distance` (Direction d'origine, la fiche RBAC règle), relu à chaque affichage : retiré, la commande disparaît à chaud et « à valider au poste » revient. Refusé aussi au geste (`VALIDATION_A_DISTANCE_RESERVEE`). Périmètre : les familles que le téléphone voit, c'est-à-dire celles que le rôle peut valider (dont les prix des actes et des analyses). |
| Signature | téléphone | auteur (nom saisi à l'appairage), rôle (fixé par le code d'appairage), date et heure UTC, motif OBLIGATOIRE (`MOTIF_REQUIS`), empreinte SHA-256 ; la fiche est déposée par le canal chiffré (`validationsDeposees`, genre `referentiel_signe`, `decisionSigneeDeposerMobile`). |
| Contrôle à l'arrivée | mère (`refusDecisionMobile`) | publication ouverte (`PUBLICATION_SUSPENDUE`), rôle signé = rôle fixé à l'appairage, empreinte (`EMPREINTE_INVALIDE`, objet signé = élément déposé), geste `valider_a_distance` et `consulter_tableau_mobile` dans SA matrice, relu à chaque dépôt (`VALIDATION_A_DISTANCE_RESERVEE`). Refus nommé et RIEN d'écrit. Aucun champ de verdict venu du téléphone n'est retenu. |
| Application | poste mère (`ServiceValidationsDeposees.traiter`) | recontrôle signé avec sa matrice, puis `valValiderReferentiel` sous le rôle et le nom de l'auteur, à la date du geste ; journal « décision signée à distance » (RG-12) ; verdict écrit sur la même fiche. Un élément déjà validé rend « sans effet ». |
| Acquittement | téléphone | le verdict revient par la portée du téléphone : « Transmise à la mère, en attente de son acquittement : rien n'est encore validé » tant que la mère n'a rien écrit, puis « Validée : la mère a appliqué votre décision signée », « Déjà validé », ou le refus nommé (code, motif, geste) avec la commande rouverte. |

Le profil `pilotage` n'a la permission d'écrire que cette collection ; il ne fait que des créations (`droit_refuse` sinon). Fichiers : `packages/domaine/lib/src/validation/decision_signee_mobile.dart`, `packages/sync_dart/lib/src/mere.dart` (`refusDecisionMobile`), `apps/poste/lib/sync/service_validations_deposees.dart`, `apps/mobile/lib/moteur/moteur_mobile.dart` (`valider`), `apps/mobile/lib/ui/direction.dart`.

## 2. Le canal suit l'interrupteur de publication

Interrupteur « publier les indicateurs » fermé (Paramètres du poste mère) : plus aucun instantané, ventilation ni validation n'est diffusé aux téléphones de la Direction. La mère envoie UNE notice `publication_suspendue` par téléphone ; il retire ce qu'il détenait et affiche, sur ses trois écrans, le refus nommé `PUBLICATION_SUSPENDUE` (« Publication suspendue : la clinique a coupé la publication vers les téléphones ») avec la date. Les opérations destinées à ces téléphones sont retenues (curseur non avancé) et partent à la réouverture ; un dépôt de validation est refusé. Les téléphones de soins ne sont pas concernés. Un tableau antérieur à la notice ne revient pas à l'écran.

## 3. `consulter_tableau_mobile` élargi par le RBAC

Graine (origine du geste, `gestes_reserves.dart`) : Direction, DAF, **Directeur Médical**, **Comptable**. Choix : les rôles dont le profil a déjà un tableau de bord décisionnel au poste, d'après la matrice (`m12-tableau-decisionnel` : administrateur, Direction, DAF, Comptable ; page d'accueil `dash-direction` : Direction, DAF, Directeur Médical). L'administrateur système n'est pas ajouté (rôle technique) ; la fiche de rôle (« Rôles & permissions ») règle chaque cas dans les deux sens. Chaque onglet du téléphone suit l'écran du poste correspondant : le Directeur Médical (pas de `m12-tableau-decisionnel`) n'a que « Pilotage & analyse » et « Validations » ; le Comptable (pas de `dash-direction`) a « Tableau de bord » et « Validations » (lecture : `adm-validations` en voir seul). Ni l'un ni l'autre ne détient `valider_a_distance` : pas de commande de validation. Le cliquet des rôles en dur passe de 227 à 229 sites (origine du geste).

## 4. Ventilations non nominatives (ADR-0007 amendé)

Quatre ventilations dans le message `tableau_direction` (clé `ventilations`) : recettes par mode de paiement et par catégorie (7 et 30 jours), fréquentation par service (7 et 30 jours), créances par tranche (0-30, 31-60, 61-90, plus de 90 jours), stocks critiques par catégorie (comptes). Affichage : « Tableau de bord » (recettes, créances), « Pilotage & analyse » (fréquentation, stocks critiques), bascule 7 / 30 jours.

**Règle de cloisonnement `RG13_PETIT_EFFECTIF`** : jamais un effectif inférieur à 5 n'est publié ni affiché (`ventSeuilPetitEffectif`) ; les petites lignes sont regroupées dans « autres », masquées si elles restent sous le seuil (« masqué : effectif inférieur à 5 », jamais zéro) ; un montant ne part que si l'effectif qui le compose atteint le seuil ; le validateur (`ventValider`) le refuse à la mère et au téléphone. Aucune chaîne libre : seuls des codes de forme imposée et des entiers.

**Écart à la lettre de la demande, dit** : ces ventilations ne sont PAS ajoutées à l'instantané EN CLAIR du relais (schéma PHP inchangé) mais au message chiffré des téléphones : le flux en clair n'est pas élargi, le relais reste opaque (ADR-0005, 0007) et rien n'a été modifié côté Laravel. L'ADR-0007 est amendé en ce sens. Si la Direction veut les voir aussi au panneau du relais, il faut ajouter le bloc au schéma PHP et à l'exemple partagé.

## 5. Preuves

- `packages/domaine` : `test/mob_validation_distance_test.dart`, `test/ventilations_clinique_test.dart`, `test/mob_direction_test.dart` (rôles élargis), `test/roles_en_dur_global_test.dart`.
- `packages/sync_dart` : `test/validation_mobile_test.dart` (dépôt accepté sous le rôle fixé à l'appairage, verdict écarté, rôle sans le geste, geste retiré par la fiche de rôle, empreinte altérée, objet changé, rôle usurpé, autre collection refusée, acquittement par la portée, interrupteur : une notice, plus de tableau, plus de validation, opérations retenues puis reprises, téléphone de soins non concerné, réception de la notice par le téléphone, ventilations sans donnée nominative et petits effectifs masqués) ; `test/tableau_direction_test.dart` mis à jour.
- `apps/poste` : `test/validation_mobile_mere_test.dart` (la mère applique, refuse sans le geste, refuse une empreinte altérée, rejeu sans effet).
- `apps/mobile` : `test/direction_ecrans_test.dart` (commande présente pour la Direction seule, absente pour la DAF, le Comptable et le Directeur Médical ; motif obligatoire ; « transmise, en attente » jamais « validé » ; acquittement ; geste retiré à chaud ; publication suspendue ; ventilations et masquage).

## 6. Limites et non vérifié

- Le build Android release (clé de signature) n'a pas été lancé ; pas de capture sur téléphone réel.
- `MoteurMobileSync.valider` (écriture en file et lecture des acquittements) n'est prouvé que par ses parties : le faux moteur des écrans compose comme le vrai, la mère et le mobile Dart sont testés sans relais ; le banc `banc:cible` (relais Laravel réel) et le banc Node n'ont pas été étendus à ce scénario.
- L'empreinte est un sceau d'intégrité, pas une signature à clé ; l'auteur est le nom saisi à l'appairage et le rôle celui du code d'appairage (pas de compte de poste sur le téléphone) : la mère contrôle le rôle et le geste, pas l'identité civile.
- Périmètre : les familles de validation de référentiels (`valFamilles`, dont les prix des actes et des analyses). Les versions de prix proposées par un fileul (`propositionsTarif`), les circuits d'achat et les arbitrages ne sont pas dans le message du téléphone et ne se valident pas de là.
- Les recettes par mode comptent le règlement le plus récent de chaque facture (approximation dite à l'ADR) ; la fréquentation compte les consultations par spécialité.
- Opérations retenues pendant une suspension : les téléphones de la Direction ne reçoivent pas non plus les mises à jour de droits tant que la publication est coupée.
- La console de la mère propose, pour le profil « Direction (consultation) », les rôles qui détiennent le geste : le Directeur Médical et le Comptable y apparaissent désormais (non essayé à l'écran).
