# Pointage rapproché des vacations et rapports de satisfaction (23/11/2026)

Branche `tr-w3`. Source : `docs/modifications/analyse-modules-hospitaliers-23-11.md` (lignes « Retours des patients » et « Gestion des présences », relues et confirmées au code), `docs/modifications/reglages-portes-23-11.md` section 8 (AV), décisions de la Direction du 23/11/2026 (OUI). Aucun écran ni identifiant technique n'a été ajouté au manifeste ni à la matrice (ils sont engendrés) : les vues nouvelles prennent place dans des écrans existants.

## Confirmé au code avant d'agir

| Point de l'analyse | Constat |
|---|---|
| `m10-presences`, `m10-stats-presence`, badges, régime individuel, planning personnalisé | Existent. Le calendrier de l'agent (`calendrierAgentRh`) résout déjà catégorie, dérogation, remplacement et planning personnalisé appliqué ; il n'était relié à aucun pointage. |
| Pointage rapproché de la vacation, export paie | **Absents** (le badge n'inférait même pas le retard). Faits ici. |
| Biométrie | Aucune intégration, matériel inconnu : **hors code**, point d'entrée documenté (§1.4). |
| Satisfaction : sept points, écran de collecte | Les sept points existaient en base mais l'écran de collecte ne les lisait pas : **branchés** (§2.1). |
| Modération | Absente : faite (§3). |
| Page en ligne : WebCrypto X25519 | La page gardait un repli BigInt : **retiré de la page** (§5). |

## 1. Pointage rapproché des vacations

Domaine : `packages/domaine/lib/src/rh/pointage_vacation.dart` (fonctions pures, testées par `test/pointage_vacation_test.dart`). Poste : `apps/poste/lib/donnees/pointage_vacation_poste.dart`. Écran : carte « Écarts de pointage » de `m10-stats-presence` (`modules/m10/rhb_ecarts_pointage.dart`), ouverte par le bouton du même nom (les tests de l'écran des taux la supposent absente), sur la période de l'écran, avec filtre par service.

1. **Rapprochement** : pour chaque agent et chaque jour de la période, la vacation VALIDÉE du planning (horaires et durée du régime en vigueur ce jour) est comparée aux pointages : retard, départ anticipé, absence non justifiée (jour écoulé, ni pointage, ni congé validé, ni motif codé), pointage incomplet, présence hors vacation, pointage à valider. Un pointage non validé est visible mais ne compte pas (RG-11). La fin prévue est le début plus la durée (une garde de 24 h finit le lendemain). Heures effectuées = arrivée à départ ; heures supplémentaires = temps après la fin prévue, au-delà du seuil (l'arrivée en avance n'en crée pas).
2. **Règles en base** (famille `planning`, versionnées par date, bornées strictement, tous « à valider par la Direction ») : `planning.pointageToleranceRetardMinutes` (10), `planning.pointageToleranceDepartMinutes` (10), `planning.pointageSeuilHeuresSupMinutes` (30), `planning.pointageMajorationHeuresSup` (25, valeur que le registre des heures prend déjà). Aucune n'est dans le code que comme graine.
3. **Export vers la paie** : réutilise le registre `heuresSup` et `paiHeuresSupTransform` (taux horaire, montant, référence) ; rien n'est dupliqué. Une déclaration NON validée par agent payé et par mois, au quart d'heure inférieur, marquée `origine: pointage` avec une clé d'idempotence `pointageCle` : relancer l'export met à jour la déclaration non validée, ne double jamais, et ne touche plus une déclaration déjà validée par la paie (motif nommé `HEURES_DEJA_VALIDEES`). Agent sans salaire : ignoré avec son motif (`SALAIRE_NON_RENSEIGNE`). La validation reste celle de l'écran des heures supplémentaires de la paie.
4. **Geste réservé** `rh_exporter_pointage_paie` (origine proposée : surveillant, RH, DAF, administrateur ; réglable par la fiche de rôle) ; sans lui, la commande est absente et le domaine refuse (`EXPORT_PAIE_RESERVE`). Le périmètre « services du surveillant » n'est pas appliqué à l'export (non demandé) : à confirmer.
5. **Biométrie : point d'entrée seulement.** `lignePointageDeLecteur` valide la ligne qu'un lecteur déposerait (`source: biometrie`, agent, date, heures) et la rend sous forme d'une présence « à valider » (`origine` et `source` = `biometrie`) qui suit le circuit comme toute présence. Sources admises : `manuel`, `badge`, `biometrie` ; refus nommés (`SOURCE_POINTAGE_INCONNUE`, `AGENT_INTROUVABLE`, `DATE_POINTAGE_INVALIDE`, `POINTAGE_FUTUR`, `HEURE_POINTAGE_INVALIDE`). Le logiciel ne lit aucun lecteur ; marque, protocole et dépôt (poste ou relais) restent à décider avec le matériel.

## 2. Rapports de satisfaction pour la Direction

Domaine : `packages/domaine/lib/src/qualite/qual_rapports.dart` et `qual_points_collecte.dart` (testés par `test/qual_rapports_test.dart`). Écran : onglet « Rapport de la Direction » de `adm-satisfaction` (`modules/m13/qual_rapports_ecrans.dart`).

1. **Les sept points lus par l'écran de collecte.** Le paramètre `qualite.pointsCollecteSatisfaction` (désormais branché) accepte « identifiant:libellé » et, en option, « identifiant:libellé:service ». La question facultative « Où avez-vous été reçu ? » (`Q_POINT`) est ajoutée au formulaire de la satisfaction des patients au moment de le bâtir : saisie au guichet, page publique du poste, lien en ligne (la mère lit les points en base à la publication et à la relève). Elle n'est pas écrite dans le modèle ; sans réponse, la clé n'est pas stockée (« point non précisé »). Les enquêtes d'une autre portée ne sont pas touchées (champ `portee` : `patients`, `personnel`, `autre`).
2. **Rapport** : par point et par service (tous les points, même sans réponse), tendance par semaine ISO ou par mois, taux de satisfaction (notes 4 ou 5 sur les valides, « Non calculable » sans note), de recommandation, de réponse (« Non calculable » : les passages ne sont pas comptés), thèmes récurrents.
3. **Thèmes** : référentiel de mots-clés en base `qualite.themesCommentaires` (« identifiant:Libellé:mot,mot »), huit thèmes d'attente « à valider ». Seuls les commentaires publiés sont classés ; sur ces commentaires, téléphones et adresses électroniques sont encore masqués.
4. **Impression** : pièce A4 par l'aperçu habituel ; les commentaires imprimés sont les seuls publiés, les autres ne figurent qu'en nombre.
5. L'ancienne carte « Derniers commentaires » de la vue d'ensemble n'affiche plus que les commentaires PUBLIÉS (écart daté du vecteur de la maquette, test adapté).

## 3. Modération des commentaires (priorité 1 de la Direction)

Statuts `a_moderer` (état d'un commentaire sans décision), `publie`, `masque` (motif obligatoire), écrits sur la réponse (champ `moderation` par question libre, historique des décisions conservé, aucune suppression : RG-14), journalisés. Geste réservé `qualite_moderer_commentaires` (origine proposée : Direction, DAF, administrateur ; réglable). Refus nommés : `MODERATION_RESERVEE`, `DECISION_INCONNUE`, `COMMENTAIRE_INCONNU`, `MOTIF_MASQUAGE_OBLIGATOIRE`. Onglet « Modération » de `adm-satisfaction` : file par état, commandes absentes sans le geste.

## 4. Appréciation du personnel

Collecte DISTINCTE (portée `personnel`) : questionnaire `ENQ-PERS` créé à la demande, marqué « à valider » (quatre notes, aucune question libre : un texte libre sur un agent l'identifierait ; aucun nom). Catégories en base `qualite.categoriesPersonnelAppreciation` (valeurs d'attente). Rapport agrégé par catégorie. **Règle de petit effectif `PETIT_EFFECTIF`** : une catégorie de moins de N réponses n'est jamais détaillée ; N est le réglage `qualite.effectifMinimalAppreciation` (5 à 100, écriture hors bornes refusée), jamais moins de 5. Les catégories masquées dont la somme atteint N sont regroupées en « Autres catégories » ; sinon elles disparaissent et le total n'est pas donné (il permettrait de retrouver leur effectif).

## 5. Collecte en ligne

`apps/web/public/js/satisfaction.js` : la page EXIGE Web Crypto X25519. Sans lui, elle le dit dès le chargement (« Votre navigateur ne peut pas chiffrer votre réponse… »), ferme le bouton et ne se rabat jamais sur l'échelle BigInt (conservée pour les seuls essais, option `forcerRepli`). Le refus `lien_revoque` (réponse un jour après la révocation, republication d'un lien révoqué) était déjà en place et testé : vérifié. Le relais reste opaque (aucune règle ajoutée, il ne lit ni modération ni point).

## Reste à faire / à décider

- Matériel biométrique (marque, protocole, dépôt) ; périmètre « services du surveillant » pour l'export ; validation par la Direction des valeurs d'attente (tolérances, seuil, thèmes, catégories, questionnaire du personnel, droits d'origine).
- Le taux de réponse reste « Non calculable » tant que les passages à l'accueil ne sont pas comptés.
- Mobile : non touché (les collections concernées sont poste seul, hors téléphone).

## Vérifications

Domaine : `pointage_vacation_test`, `qual_rapports_test`, suite complète (le seul échec de la suite complète, un test de temps de l'assistant, passe seul). Sync Dart : `satisfaction_en_ligne_test` (points lus en base, publiés et retenus). Poste : `pointage_satisfaction_poste_test`, `qualite_m13_test` (adapté, écart daté : seuls les commentaires publiés paraissent). La suite complète du poste (environ 25 minutes) n'a pas été relancée ; les manuels PDF (`docs/manuels`, références des gestes extraites du code) ne sont pas régénérés. Relais : test JS de la page (`satisfaction.test.mjs`) et `php artisan test`. RBAC : `packages/rbac` (aucune fiche de droits modifiée : les deux gestes vivent dans `gestes_reserves.dart`). Cliquets : contrôle d'identité, inventaire en dur, rôles en dur global (site toléré de `gestes_reserves.dart` porté à 238, motif écrit).
