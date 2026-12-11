# Imagerie et laboratoire : catalogues livrés, prescripteurs du personnel, parcours repris (06/12/2026)

Signalements de la Direction du 06/12/2026, sur un poste installé (livraison sans jeu) :

1. la liste « Examen » de « Nouveau compte rendu » est vide (échographie, radiographie, mammographie, scanner, IRM) ;
2. la liste « Prescripteur » n'offre que « Prescripteur extérieur à la clinique » ;
3. au laboratoire, la liste « Analyse demandée » est vide ;
4. l'aide du champ « Prescripteur extérieur » cite un nom de personne en exemple.

## Causes

| Signalement | Cause |
|---|---|
| Examens d'imagerie vides | `cfbCollectionsLivreesVides` vidait `examensImagerie` et `variablesImagerie` (décision du 24/11/2026), alors que l'exception du 02/12/2026 livrait déjà leurs tarifs. |
| Prescripteur réduit à l'extérieur | `champsEnteteCR` et la modale « Nouvelle demande » ne lisaient que la collection `soignants` (`prescrit`), vide sur un poste neuf ; le personnel saisi en RH n'était jamais lu. |
| Analyses vides | Le formulaire de `m5-demandes` lisait le référentiel statique `analyses` de `referentiels.json`, vidé à la livraison, et non la collection `analyses`, qui est livrée. `examensLabo`, `variablesLabo` et `plagesReactif` étaient vidés. |
| Parcours interrompu | « Saisir le CR » d'une demande réglée (registre et file du poste) affichait « pas encore portée » (écart E108) : la demande ne menait à aucun compte rendu. |

## Correctifs

- **Livraison** (`packages/domaine/lib/src/configuration/cfb_donnees.dart`) : `examensImagerie`, `variablesImagerie`, `examensLabo`, `variablesLabo`, `plagesReactif` sortent de la table vidée. `LivraisonJeu.epurer` et `tool/preparer_jeu_livraison.dart` lisent cette seule table : ils les gardent sans autre changement. Rien n'est inventé : ce sont les fiches du jeu.
- **Praticiens** (`apps/poste/lib/modules/m5/dem_commun.dart`) : `praticiensPrescripteurs` (soignants habilités à prescrire et personnel actif médecin, infirmier ou sage-femme, sans doublon, la fiche de soignant l'emporte), `praticiensImagerie` (soignants habilités à l'imagerie ou médecins, médecins du personnel, agents dont la fonction ou le poste dit l'échographie, la radiologie ou l'imagerie), `nomPraticien`. Utilisées par le compte rendu d'imagerie, la demande d'imagerie et la demande d'analyse. Le prescripteur extérieur reste en dernier.
- **Catalogue vide dit à l'écran** : `AvisCatalogueImagerieVide` (tableaux des cinq modalités, « Nouveau compte rendu », « Nouvelle demande ») et l'avis de `m5-demandes`, avec le lien vers la configuration, absent pour un profil auquel cet écran est fermé. « Réalisé par » sans praticien le dit aussi.
- **Demande vers compte rendu** (`img_demandes.dart`, `cr_saisie.dart`) : « Saisir le CR » ouvre le compte rendu de la demande (examen, patient, indication et prescripteur repris ; réalisateur, DDR, provenance et condition demandés), « Poursuivre le CR » rouvre le brouillon ; la fiche naît liée à la demande, qui passe « exécutée », puis « validée » au rendu. Le tiroir d'une demande montre le compte rendu entier et la pièce s'imprime depuis le registre.
- **Laboratoire** (`dem_registre.dart`, `cat_catalogue.dart`) : « Analyse demandée », le filtre « Catégorie » et les listes du catalogue lisent la collection livrée.
- **Comparaison des résultats** (`packages/domaine/lib/src/labo/res_comparatif.dart`) : `codeExamenDe` retrouve l'examen par les mêmes règles que la saisie (code de l'analyse du catalogue, désignation commençant par le code de l'examen). Sans ce repli, un résultat saisi et validé ne pouvait pas être comparé.
- **Validateurs du laboratoire** (`validateursLabo`) : technicien, biologiste et médecins du personnel.
- **« Réalisé par » d'un compte rendu ouvert depuis une demande** : aucun praticien présélectionné, le choix est explicite.
- **Aide retirée** : l'exemple nominatif du champ « Prescripteur extérieur » est supprimé des quatre formulaires (compte rendu, demande d'imagerie, demande d'analyse, demande d'examen du bloc).

## Tests

`apps/poste/test/m2_imagerie_livraison_test.dart` et `apps/poste/test/m5_labo_livraison_test.dart` construisent le magasin d'un poste installé (`LivraisonJeu.collectionsLivrees()` et épuration), y saisissent des agents en RH et un patient, puis pilotent chaque parcours à l’écran (imagerie : de la demande au PDF du compte rendu ; laboratoire : deux demandes jusqu’à la comparaison et au PDF du résultat). Les tests de livraison (`livraison_sans_jeu_test.dart`, `classeurs_rechargement_test.dart`) et le cliquet des rôles (`roles_en_dur_global_test.dart`) sont adaptés.

## Les huit écrans d'imagerie face à la spécification du 06/12/2026

| Écran | État | Ce qui existe | Ce qui manque |
|---|---|---|---|
| 7. Poste d'imagerie (`m2-dashboard-imagerie`) | PARTIEL | Indicateurs (payés à exécuter, attente de caisse, comptes rendus en rédaction, rendus du mois), file des examens réglés, activité par modalité, « Saisir le CR » qui démarre l'examen (06/12), filtres modalité et priorité (06/12), export. | Indicateurs « du jour » par modalité ; filtres statut de paiement (MECeF, tiers payant M9, bon M10) et statut d'examen ; « Vérifier un bon M10 » ; file unifiée avec les bons M10. |
| 8. Demandes (`m2-imagerie-demandes`) | PARTIEL | Recherche (n°, patient, prescripteur), filtres modalité et état, nouvelle demande facturée d'office au prix du catalogue, compte rendu entier, impression et téléchargement (06/12). | Envoi par bon M10 ; annulation d'une demande non réglée (avec sa facture). |
| 9 à 13. Tableaux des cinq modalités | PARTIEL | Compte rendu par gabarit de variables, « Réalisé par », filtres examen, état et réalisateur (06/12), recherche, valider = verrouiller (06/12 : la page refuse), PDF par « Enregistrer sous » (06/12), rendu au prescripteur. Radiographie : incidences. Mammographie : densité et classification ACR par sein (listes du catalogue). Scanner : injection, produit, volume, créatininémie, allergie, réaction. IRM : contre-indications vérifiées, séquences, gadolinium. | Filtre par période ; import des clichés depuis le tableau (il se fait à la galerie) ; constantes techniques de radiographie ; lot du produit de contraste ; contrôle des contre-indications IRM AVANT l'examen (aujourd'hui une variable du compte rendu). |
| 14. Galerie (`m2-echographie-galerie`) | PARTIEL | Indicateurs, cartes des clichés, ajout d'un cliché lié à un patient et à un compte rendu, archivage. | Filtres (patient, modalité, examen, date, réalisateur) ; visionneuse plein écran (zoom, contraste) ; comparaison de deux clichés ; téléchargement de l'image ou de l'archive ; ouverture du compte rendu. |

## Écarts non corrigés

- L'aperçu A4 d'une pièce (compte rendu d'imagerie, résultat d'analyse) enregistre son PDF par `ImpressionPoste.enregistrer` (dossier temporaire, chemin annoncé à l'écran), pas par la fenêtre « Enregistrer sous » ouverte sur Téléchargements (`ImpressionPoste.telecharger`) ; `impression/apercu.dart` n'est pas de ce lot.
- `m3/hos_observation.dart`, `dash/tba_laborantin.dart` et `m10/rhc_assurance_personnel.dart` lisent encore le référentiel statique des analyses (vide sur un poste installé).
- Une demande d'analyse saisie à la main à `m5-demandes` porte son prix mais n'ouvre pas de facture : elle n'est pas bloquée par la caisse (comportement antérieur, non modifié).
- Le message « Ce tableau n'est pas ouvert à votre profil » de l'activité par modalité (E104) et l'action de la file d'attente du poste (E105) restent en l'état.

## Seconde passe du 06/12/2026 : spécification des écrans 7 à 14 et laboratoire

| Point | Fait | Où |
|---|---|---|
| Aperçu A4 | « Enregistrer en PDF » de l'aperçu d'une pièce (comptes rendus, résultat du laboratoire, tous les états), de la fiche paysage et du lot passe par la fenêtre « Enregistrer sous » ouverte sur Téléchargements (`ImpressionPoste.telecharger`). Annuler n'écrit rien et le dit ; un lot s'interrompt à la première annulation et dit combien de fichiers sont écrits. `ImpressionPoste.enregistrer` (dossier temporaire) ne sert plus qu'à l'impression du ticket. | `impression/apercu.dart` |
| Poste d'imagerie | File unifiée : examens réglés (caisse, tiers payant), comptes rendus en rédaction, validés du jour, examens portés par un bon M10 valide sans demande. Filtres « Paiement » (payé à la caisse / MECeF, tiers payant M9, bon M10) et « Examen » (à réaliser, clichés acquis, CR en rédaction, validé). Colonnes « Demandes du jour », « Démarrés du jour », « Rendus du jour » par modalité. « Démarrer l'examen » (heure et agent tracés). « Vérifier un bon M10 » appelle la modale du module M10 (`apOuvrirVerification`, lieu « Imagerie »), posée aussi à la salle de prélèvement et aux demandes d'analyses (lieu « Laboratoire »). | `m2/img_poste.dart`, `m2/img_parcours.dart`, `m5/dem_prelevement.dart`, `m5/dem_registre.dart`, domaine `imagerie/img_parcours.dart` |
| Demandes | Envoi par bon M10 : le bon (QR ou numéro) est vérifié par le service M10 (exécution enregistrée), doit être celui du patient et porter l'examen (refus `IMG_BON_*`) ; la demande naît réglée, sans facture ni tâche de caisse. Annulation d'une demande non réglée avec sa pièce par le moteur de la caisse (`enregistrerOperation`, nature « Annulation ») : avoir transmis si la pièce est normalisée, « Sans objet » sinon ; toutes les demandes de la pièce passent « Annulée », les tâches se ferment, motif obligatoire, journal. | `m2/img_demandes.dart`, `m2/img_parcours.dart` |
| Tableaux par modalité | Filtre « Période » ; « Importer des clichés » sur chaque compte rendu (patient, examen, compte rendu et demande repris). Radiographie : constantes techniques (kV, mAs, distance, produit dose × surface). Scanner : lot et péremption du produit de contraste, lot exigé quand une injection est portée (`IMG_LOT_CONTRASTE_REQUIS`). IRM : contrôle des contre-indications AVANT l'examen (« Démarrer l'examen », « Saisir le CR » d'une demande, « Nouveau compte rendu ») ; liste en réglage daté `listes.m2.contreIndicationsIrm` (graine reprise du catalogue livré, à valider par le radiologue) ; une contre-indication cochée bloque (`IRM_CONTRE_INDICATION`, tentative journalisée), levée par un médecin du personnel nommé avec motif, tracée sur la demande et le compte rendu. | `m2/modalites_tableau.dart`, `m2/cr_saisie.dart`, `m2/cr_commun.dart` |
| Galerie | Filtres patient, modalité, examen, date (période), réalisateur ; visionneuse (zoom, contraste) ; comparaison de deux clichés côte à côte ; téléchargement de l'image et de l'archive ZIP de l'examen (clichés, compte rendu en PDF, sommaire) par « Enregistrer sous » ; ouverture du compte rendu lié. | `m2/img_galerie.dart` |
| Laboratoire | Une demande saisie à la main à `m5-demandes` ouvre sa pièce par le circuit de l'accueil externe (ligne payable `analyse`, demande bloquée par le paiement, tâche d'encaissement ; RG-09) ; sans prix, aucune pièce et le refus `DEM_PRIX_A_DEFINIR` est dit. Un lot de réactifs saisi dans une variable « lot » dont le PV de réception n'a pas le visa du biologiste est refusé à la saisie, à la validation technique et à la validation biologique (`achRefusUtilisationReactifs`, via `resRefusLotsReactifs`). | `m5/dem_registre.dart`, `m5/res_resultats.dart`, `m5/res_commun.dart`, domaine `labo/dem_facture.dart`, `labo/res_reactifs.dart` |
| Référentiel des analyses | Le tableau de bord du laborantin lit la collection `analyses` livrée. | `dash/tba_laborantin.dart` |

### Restes et hunks hors de ce lot

- Moteur de la caisse (`packages/domaine/lib/src/caisse/remboursement.dart`, nature « Annulation » d'une pièce jamais normalisée) : remplacer `'statutMecef': 'rejete'` par `'statutMecef': 'sans_objet'` (décision du 06/12/2026). L'imagerie le corrige en attendant sur son propre appel.
- `m3/hos_observation.dart` l. 380 : `for (final a in m.referentiel('analyses'))` → `for (final a in m.collection('analyses').actives)`.
- `m10/rhc_assurance_personnel.dart` l. 75 : `c.magasin.referentiel('analyses')` → `c.magasin.collection('analyses').actives`.
- Le lien « Catalogue des 48 analyses » du tableau de bord du laborantin garde son libellé de la maquette (contrôle de parité) : le nombre est faux sur un poste installé.
- L'« Annuler » du message de création d'une demande d'analyse ne retire que la demande, pas sa pièce (limite de `CrudStock`, hors lot).
- Un lot de réactifs qu'aucun bon de livraison ne porte (stock d'ouverture) n'est pas jugé : aucun PV ne le couvre.
