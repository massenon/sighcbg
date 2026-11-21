# Champ « Service » unique, spécialités, recherche globale, réinitialisation du mot de passe (24/11/2026)

Trois demandes de la Direction : (A) le champ « Service » (doublons « DIRECTION » / « Direction », valeurs différentes d'un écran à l'autre, spécialités absentes, aucun tarif en dur) ; (B) la recherche qui ne retrouve ni « fournisseur » ni « prescripteur » ; (C) un cadre bleu clair à la clé à retirer de la réinitialisation du mot de passe.

## A. Le champ « Service »

### Inventaire (avant)
| Champ | Écran(s) | Source des valeurs |
|---|---|---|
| Service (RH, planning, présences, primes, stats gardes, badges) | m10-* | réglage `listes.socle.services` (liste d'attente écrite dans `definitions.dart`, casse normale) |
| Service (comptes), filtres paie | m14-utilisateurs, m11 | même réglage `listes.socle.services` |
| Service porteur, responsables | m13 plan d'action | collection `secteurs` (organisation, **capitales** : « DIRECTION ») **fusionnée** avec les services saisis au personnel (casse normale) : d'où les doublons |
| Service destinataire (courrier) | m13-courriers | réglage `listes.m13.servicesCourrier` (autre liste : « Direction Médicale », « Direction Administrative »…) |
| Service demandeur (besoins) | m7-besoins | réglage `listes.m7.servicesDemandeurs` (Laboratoire, Hospitalisation, Entretien…) |
| Service concerné (patient adressé) | m1-externe | réglage `listes.m1.servicesPatientExterne` (3 valeurs) |
| Service demandeur (transfert de stock) | m6-transferts | réglage `listes.m6.destinationsTransfert` |
| Service demandeur (examens) | bloc, m5 stats, pil stats | énumération structurelle `libelles.m5.servicesDemandeurs` (code → libellé) ou valeurs lues des demandes : **inchangé** (limite) |
| Secteur émetteur (natures de facture), direction émettrice (pièces) | cfg | collection `secteurs` / saisie libre : inchangé (autre notion : secteur de la NS 145, segment de numéro) |

Les capitales viennent du jeu livré (`secteurs.json`, généré par `tool/jeu_baguidi/socle.dart` : « DIRECTION », « COMPTABILITÉ »…) ; la casse normale vient des services saisis au personnel et de la liste d'attente.

### Source et fonction uniques
- `packages/domaine/lib/src/organisation/services_clinique.dart` (nouveau) : `servicesDeLaClinique` (fonction pure), `ServicesClinique` (registre branché par le magasin : `secteurs` actifs + `specialites` actives), `cleDeService` (sans casse, accents ni espaces multiples), `libelleDeService` (capitales rabattues en casse normale ; une variante déjà en casse normale l'emporte ; sigle d'un mot de 4 lettres au plus conservé), tri français (`comparerNaturel`), `avecValeurs` (une ancienne valeur portée par une fiche reste lisible), `memeService`.
- `apps/poste/lib/kit/services.dart` (nouveau) : `optionsServices()` et `filtreService()`, utilisées par tous les écrans.
- `apps/poste/lib/donnees/magasin.dart` : le constructeur branche le registre sur `secteurs` et `specialites` de CE magasin.
- Getters du domaine redirigés : `rhaServices`, `rhbServices`, `paiServices`, `secServices`, `admServicesCourrier` (+ filtre : plus « les cinq premiers »), `servicesDemandeurs` (besoins), import du personnel (`jeux_import.dart` ; la constante `importServices` est supprimée).
- Réglages supprimés de `definitions.dart` : `listes.socle.services`, `listes.m13.servicesCourrier`, `listes.m7.servicesDemandeurs`, `listes.m1.servicesPatientExterne`, `listes.m6.destinationsTransfert`.
- Écrans passés à la fonction : m10 (personnel, planning, présences, primes, stats gardes, stats permanences, badges), m11 (bulletins, heures et avances), m14 (comptes), m13 (courriers, plan d'action), m7 (besoins), m1 (externe), m6 (transferts). Les filtres comparent par `memeService` : une fiche ancienne portant « COMPTABILITÉ » correspond au service « Comptabilité » (`rhb_regles.dart`, planning, présences).
- Migration du jeu : `tool/jeu_baguidi/socle.dart` écrit les six secteurs en casse normale ; `secteurs.json` régénéré (seul fichier réellement modifié ; les autres sorties du générateur ne diffèrent que par la fin de ligne et sont remises en CRLF). Un poste installé qui a des doublons n'en voit plus (déduplication à la lecture) ; rien n'est supprimé ni réécrit (RG-14).

### Spécialités ↔ services ↔ tarifs
- Une spécialité active est un service (même fonction, aucun doublon avec l'organisation) ; archivée, elle quitte les choix, les fiches qui la portent gardent leur valeur lisible.
- `assurerConsultationsSpecialites` (`m2/cs_tarifs_consultation.dart`) : chaque spécialité active sans acte de consultation reçoit sa prestation `CONS-<CODE>` (famille CONSULTATION), **sans aucune version de prix** (« à valider », jamais zéro), un lien `codePrixConsultation` sur la spécialité, une notification à la DAF. Rejouable ; la mère seule écrit les prix (appel à la création de la spécialité hors fileul, au démarrage de la mère, au cycle des demandes de tarif). `typesConsultation` lit ce lien (la prestation ne paraît qu'une fois, par la spécialité ; celle d'une spécialité archivée disparaît).
- « Vice versa » : le formulaire « Nouvelle prestation » (`cft_tarifs.dart`) porte, pour la famille CONSULTATION, un champ « Spécialité rattachée » (préremplie depuis l'écran « Tarifs de consultation ») qui écrit le lien sur la spécialité : aucune double saisie au répertoire. Le répertoire affiche la prestation liée.

### Tests
`packages/domaine/test/services_clinique_test.dart` ; `apps/poste/test/services_uniformes_test.dart` (plan d'action, personnel, comptes, courrier : même liste, sans doublon ; création / archivage ; poste ancien) ; `m2_specialite_service_tarif_test.dart` (prestation « sans prix », idempotence, écran de création de spécialité, vice versa) ; cliquet `services_en_dur_test.dart` (champ Service sans `optionsServices`, réglage de liste de services, ligne portant trois noms de services). Tests existants adaptés avec écart voulu daté : `listes_reference`, `adm_regles`, `paie`, `securite`, `import`, `import_ecarts`, `m10`, `m13`, `m14_utilisateurs`, `valeurs_en_dur_d_poste`.

## B. Recherche

### Cause
La recherche globale cherchait dans « libellé + nom du module » puis coupait aux **six premiers** écrans dans l'ordre du manifeste. « fournisseur » ramenait les six premiers écrans du module « Achats & Fournisseurs » (qui ne correspondent que par leur module) et jamais l'écran « Fournisseurs » lui-même. « Prescripteurs & exécutants de soins » (`m14-soignants`) est trouvé par l'administrateur et la Direction ; le rôle de stock ne le voit pas (RG-13, voulu).

### Correction (`shell/recherche_globale.dart`)
Libellé ou titre d'abord, module ensuite, douze résultats ; pluriel indifférent (`correspondRecherche`), casse et accents ignorés, requête à plusieurs mots ; deux familles nouvelles (Fournisseurs, Prescripteurs & exécutants) sous le droit de leur écran. Les autres familles gardent la correspondance de la maquette. Écart voulu déclaré dans `barre_vecteurs_test.dart` (les écrans du vecteur doivent figurer ; ordre et limite libres). Test : `recherche_globale_ecrans_test.dart` (admin, stock, direction).

### Listes sans champ de recherche
Les tableaux (`TableauSigh`, `CfaTableau`, `CrudMat`, `CrudFormulaireSigh`) ont la recherche par défaut, y compris les listes de fournisseurs (m7) et de prescripteurs (m14). `recherche: false` subsiste sur des tableaux de synthèse (cumuls, politiques, périodes, baseline, par modalité…). Listes réelles qui en manquaient et qui en ont maintenant : factures mères émises, lignes d'assurance, souscripteurs (`m9/facture_mere.dart`), factures à l'entreprise (`m9/facture_tiers.dart`). Limite : 164 `MiniTableauSigh` (historiques de fiches, cartes) n'ont pas de recherche.

## C. Réinitialisation du mot de passe
Le « cadre bleu clair pleine largeur à la clé » est le carré d'icône de `SceneAcces` (48 px, fond `sante50`), que la colonne en `stretch` étire sur toute la largeur. Icône retirée de : `auth-forgot` (clé), `auth-reset` (cadenas), « Choisir un nouveau mot de passe » (changement obligatoire, cadenas), `auth-secours` « Mot de passe administrateur perdu » (clé). Le relais web n'a pas d'écran de réinitialisation ; `horssite:cle` porte un texte et n'est pas un écran de réinitialisation : conservé. Tests : `acces_test.dart` (`sansCadreIcone`), `installation_ecrans_test.dart`.

## Limites
- Services en énumération du laboratoire / du bloc, filtre des statistiques d'examens : codes structurels ou valeurs des demandes, inchangés.
- Les fiches anciennes gardent leur texte (« COMPTABILITÉ ») : lisibles, filtrées par `memeService` sur les écrans RH ; d'autres filtres de statistiques comparent encore le texte exact.
- Le jeu livré n'a que six secteurs : les services « Maternité », « Laboratoire »… se créent à l'écran Organisation (ou par une spécialité).
- Le manuel administrateur (`docs/manuels/src/admin`) mentionne encore `listes.socle.services` : à régénérer.
- Non vérifié à l'écran (tests de widgets seulement) ; suite complète du poste non rejouée.
