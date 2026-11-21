# Vidage du jeu de démonstration : ce qui ne se vidait pas, et la correction

Date : 21/11/2026. Branche `tr-reset`. Quatre défauts signalés par la Direction ; chacun est expliqué, corrigé, puis testé.

## 1. Les prestataires externes survivaient au vidage

**Cause.** La collection `prestataires` (écran M10 « Prestataires externes », références PE-0001 à PE-0012, mention « vacataire (fictif de démonstration) ») est dans `cfbEssentielles` depuis la décision du 14/11/2026 (les prestataires voyagent comme de la configuration de la mère, jeu d'import « direct et demande »). Le vidage et l'archivage conservent donc toute la collection, fiches fictives du jeu livré comprises. Il n'existe pas de collection liée : les « 30 actes du mois » (champ `actesRealises`), le montant dû et la « facture normalisée » sont des champs de la fiche prestataire, pas des collections.

**Correction (donnée, pas code d'écran).** `cfbFichesDuJeuConservees` (domaine, `cfb_donnees.dart`) : `{'prestataires': 'fictif'}`. Une fiche d'une collection conservée dont ce champ vaut `true` est une fiche du jeu :
- archivage (défaut) : archivée avec le motif du jeu (RG-14), restaurable depuis la Corbeille, invisible aux écrans ;
- suppression physique : effacée, archivée ou non ;
- un prestataire réel (importé ou saisi, sans le marquage) n'est jamais touché.

Ajouter une collection à cette table suffit à l'étendre : aucun écran n'en tient la liste.

## 2. « Régénérer le jeu de démonstration complet » ne vide rien

**Constat.** Ce bouton est `S.reset()` : il REMET le jeu livré (`cfbRegenererJeu` relit `assets/donnees/jeu/*.json` et remplace toutes les collections). Les données de test visibles après sont donc le résultat normal et attendu : ce n'est pas un cache d'écran, un archivage sans masquage ou une persistance non vidée (les écrans écoutent les collections, `remplacerContenu` notifie). Le libellé et le message laissaient croire à une purge.

**Correction.**
- La confirmation dit maintenant : « cette commande REMET LES DONNÉES DE TEST ; elle ne vide rien », et renvoie vers « Archiver le jeu de démonstration » (mise en production) ou la suppression physique (poste d'essai). Le toast dit « Les données de test sont de retour ».
- La régénération couvre aussi les collections d'activité créées à l'usage (elles reviennent vides) ; sans cela elle aurait échoué sur elles (pas de fichier de jeu).
- Le libellé du bouton est inchangé (les tests le visent).
- Pour retirer les données de test sans redémarrage : l'archivage retire les fiches actives des écrans (`CollectionMagasin.archivees` ne montre pas celles du jeu), et désormais les prestataires fictifs aussi.

## 3. La suppression physique vide TOUT

**Poste (`cfb_systeme.dart`, `cfbViderActivite`).**
- Toutes les fiches des collections d'activité, actives et archivées (par l'utilisateur ou par la mise en production), la Corbeille, le journal d'audit (une seule ligne de trace : qui, quand, combien de fiches, second profil, sauvegarde préalable : RG-12), les prestataires fictifs.
- Collections d'activité créées à l'usage et absentes du jeu livré : `cfbActiviteHorsJeu` (donnée du domaine) : archivesExercice, clotures, comptagesInventaire, facturesTiers, avoirsTiers, lotsImport, demandesImport, piecesMisesDeCote, piecesMobile, propositionsPlanning, sortiesAvisMedical. Elles échappaient à l'archivage ET au vidage (`cfbNomsCollections` ne lisait que `Magasin.collectionsDuJeu`).
- Garde-fous tenus par `cfbSupprimerJeuPhysiquement` (et non seulement par le bouton) : bascule « autoriser la réinitialisation » ouverte, confirmation explicite, nom de la clinique saisi à l'identique, second profil renseigné ET différent de l'auteur, motif obligatoire (mêmes règles et mêmes codes que la mère : `mrbRefusReinit`). Le formulaire affiche le refus nommé. Une sauvegarde JSON de toutes les collections est écrite AVANT (`CfbExport.ecrire`) ; si elle échoue, rien n'est supprimé.
- Conservés : référentiels, paramétrage, tarifs, modules actifs, droits (`rbac`, `rolesBase`), comptes avec mot de passe ou d'installation, calendrier fiscal (remis sans règlement).
- Mode archivage (défaut) : inchangé, sauf les prestataires fictifs et les collections hors jeu.

**Mère (`packages/sync_dart/lib/src/mere.dart`, `Mere.reinitialiser`, miroir `packages/sync/banc/mere.js`).** Défaut constaté et corrigé : la suppression physique ne gardait que `essentielles` du moteur (`tarifs`, `versionsTarif`, `chambres`) et effaçait aussi les référentiels et la configuration que la mère diffuse. Elle garde désormais exactement ce que garde l'archivage (`collectionsConserveesParArchivage`). Elle efface en plus :
- les fiches ARCHIVÉES comprises et leur journal d'opérations ; les prestataires fictifs (et leurs opérations) ;
- le journal technique (`evenements`), remplacé par une seule ligne : « Réinitialisation des données : SUPPRESSION PHYSIQUE du jeu de test : N fiche(s) supprimée(s) (dont M archivée(s)), K fichier(s) numérisé(s) effacé(s) ; second profil ; sauvegarde préalable » ;
- les documents numérisés (`StockFichiers.purger`, nouveau) : fiches et fichiers partent ensemble, jamais d'orphelin qui garderait une donnée de patient.

Le changement d'époque (existant) fait purger chaque fileul, qui retire ensuite de la mère la configuration conservée : les fileuls reçoivent donc la suppression par la synchronisation. La réponse du service porte `fiches`, `archiveesSupprimees`, `fichiers`. Garde-fous inchangés : fenêtre ouverte, nom de la clinique, second profil, `suppression_physique: true`, sauvegarde chiffrée préalable non désactivable. La console (`mrb_reinit.dart`) dit désormais ce qui est supprimé et conservé.

## 4. Inventaire

Le magasin compte 170 collections au jeu livré (109 d'activité, 53 essentielles, 8 techniques) plus les collections créées à l'usage. Le nombre de fiches est celui du jeu livré (`assets/donnees/jeu`) : 4 685 fiches d'activité, aucune archivée.

**Mal classées, corrigées dans la donnée.**
1. `prestataires` (essentielle, 12 fiches fictives) : fiches fictives retirées (`cfbFichesDuJeuConservees`).
2. Onze collections d'activité absentes de la liste du jeu (`cfbActiviteHorsJeu`).
3. Mère : suppression physique qui effaçait la configuration diffusée (voir 3).

**Signalées, NON modifiées (décision de la Direction).** Essentielles qui portent des fiches marquées `fictif: true` : `produits` (150), `fournisseurs` (5), `souscripteurs` (6), `ambulances` (8). Ce sont des référentiels que la clinique adapte ; les ajouter à `cfbFichesDuJeuConservees` les traiterait comme les prestataires (une ligne de donnée). Les collections techniques et de session (`identifiants`, `sessionsUtilisateur`, `codesSecours`, `etatSecours`, `pontEtat`, `postesClinique`, `politiqueSecurite`, `regimesIndividuels`, `seuilsDelta`, `miseEnService`, `seriesNumerotation`, `fichesAide`) ne sont ni vidées ni archivées : vider les sessions fermerait celle de l'agent qui lance le geste, les compteurs de série ne reculent jamais (RG-01). Les cinq essentielles créées à l'usage hors jeu livré (`comptesResultat`, `politiqueSecurite`, `beneficiairesPrimes`, `installationClinique`, `confirmationsFiscales`) sont conservées.

### Tableau des collections

| Collection | Classement | Fiches du jeu livré | dont fictives | À l'archivage (défaut) | À la suppression physique |
|---|---|---:|---:|---|---|
| accouchements | Activité | 3 | 3 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| actes | Essentielle | 78 | 0 | conservée | conservée |
| administrations | Activité | 48 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| admissions | Activité | 2 | 2 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| ambulance | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| ambulances | Essentielle (fiches fictives conservées : à décider) | 9 | 8 | conservée | conservée |
| analyses | Essentielle | 48 | 0 | conservée | conservée |
| antecedents | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| appels | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| assurancesPersonnel | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| assureurs | Essentielle | 13 | 0 | conservée | conservée |
| audit | Essentielle (journal d'audit) | 0 | 0 | conservé et enrichi | vidé, une ligne de trace reste |
| avances | Activité | 1 | 1 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| avoirs | Activité | 3 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| badges | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| banques | Essentielle | 1 | 0 | conservée | conservée |
| baremeAib | Essentielle | 5 | 0 | conservée | conservée |
| baremeNS131 | Essentielle | 4 | 0 | conservée | conservée |
| besoins | Activité | 12 | 12 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| budgets | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| bulletins | Activité | 24 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| catalogueTarifs | Essentielle | 152 | 0 | conservée | conservée |
| centresCouts | Essentielle | 7 | 0 | conservée | conservée |
| certificats | Essentielle | 0 | 0 | conservée | conservée |
| chambres | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| checklistsBloc | Activité | 10 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| clichesImagerie | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| commandes | Activité | 8 | 8 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| comptes | Essentielle | 1454 | 0 | conservée | conservée |
| conges | Activité | 3 | 3 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| constantes | Activité | 115 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| consultations | Activité | 200 | 110 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| contrats | Activité | 8 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| contreReferences | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| conventionsVisites | Activité | 6 | 6 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| courriers | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| couverturesAssurance | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| cpa | Activité | 3 | 3 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| cpon | Activité | 6 | 6 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| crAnesthesie | Activité | 3 | 3 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| crMaternite | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| crOperatoires | Activité | 5 | 5 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| deces | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| demandesAnalyses | Activité | 80 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| demandesImagerie | Activité | 25 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| depenses | Activité | 30 | 30 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| dispensations | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| documents | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| documentsFiscaux | Activité | 2 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| documentsPatient | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| donneurs | Activité | 15 | 15 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| dossiersConsultation | Activité | 40 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| dossiersObstetricaux | Activité | 6 | 6 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| echeancesFiscales | Activité | 75 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| ecritures | Activité | 1211 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| emplacements | Essentielle | 15 | 0 | conservée | conservée |
| enquetes | Essentielle | 1 | 0 | conservée | conservée |
| evaluations | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| evenements | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| evenementsEtablissement | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| examensImagerie | Essentielle | 24 | 0 | conservée | conservée |
| examensLabo | Essentielle | 70 | 0 | conservée | conservée |
| executionsTaches | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| exercices | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| factures | Activité | 391 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| facturesFournisseurs | Activité | 6 | 6 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| facturesMere | Activité | 9 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| fichesDocumentaires | Essentielle | 1 | 0 | conservée | conservée |
| fichesPoste | Activité | 6 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| fichesReference | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| fichiers | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| fichiersSauvegarde | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| fileAttente | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| fournisseurs | Essentielle (fiches fictives conservées : à décider) | 5 | 5 | conservée | conservée |
| garanties | Essentielle | 54 | 0 | conservée | conservée |
| grillePrimes | Essentielle | 11 | 0 | conservée | conservée |
| grossesses | Activité | 6 | 6 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| heuresSup | Activité | 2 | 2 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| historiqueBareme | Essentielle | 0 | 0 | conservée | conservée |
| historiqueObligations | Essentielle | 0 | 0 | conservée | conservée |
| historiquePrimes | Essentielle | 0 | 0 | conservée | conservée |
| identiteLegale | Essentielle | 1 | 0 | conservée | conservée |
| immobilisations | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| inventaires | Activité | 2 | 2 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| jetonsEnquete | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| lits | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| livraisons | Activité | 6 | 6 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| lots | Activité | 180 | 180 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| materiel | Essentielle | 0 | 0 | conservée | conservée |
| missions | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| modalitesVersement | Essentielle | 3 | 0 | conservée | conservée |
| modelesBadge | Essentielle | 1 | 0 | conservée | conservée |
| modelesMessage | Essentielle | 6 | 0 | conservée | conservée |
| modulesActifs | Essentielle | 0 | 0 | conservée | conservée |
| modulesManifeste | Technique | 33 | 0 | conservée | conservée |
| mouvements | Activité | 830 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| naissances | Activité | 3 | 3 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| naturesFacture | Essentielle | 14 | 0 | conservée | conservée |
| notifications | Activité | 71 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| objectifsPilotage | Essentielle | 8 | 0 | conservée | conservée |
| obligationsFiscales | Essentielle | 21 | 0 | conservée | conservée |
| observations | Activité | 6 | 6 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| ordonnances | Activité | 76 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| parametresAib | Essentielle | 3 | 0 | conservée | conservée |
| participations | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| partogrammes | Activité | 3 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| pathologies | Essentielle | 55 | 0 | conservée | conservée |
| patients | Activité | 120 | 120 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| personnel | Essentielle | 8 | 0 | conservée | conservée |
| pieces | Activité | 49 | 49 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| plagesReactif | Essentielle | 0 | 0 | conservée | conservée |
| planAnnuel | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| planificationFamiliale | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| planning | Activité | 95 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| plansTravail | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| poches | Activité | 20 | 20 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| postes | Essentielle | 19 | 0 | conservée | conservée |
| prescriptions | Activité | 19 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| presences | Activité | 524 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| prestataires | Essentielle, sauf fiches fictives (corrigé) | 12 | 12 | fiches fictives archivées, réelles conservées | fiches fictives supprimées, réelles conservées |
| pretsEtudes | Activité | 1 | 1 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| produits | Essentielle (fiches fictives conservées : à décider) | 150 | 150 | conservée | conservée |
| ptaAxes | Technique | 8 | 0 | conservée | conservée |
| ptaEtats | Technique | 5 | 0 | conservée | conservée |
| ptaFinancements | Technique | 5 | 0 | conservée | conservée |
| ptme | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| pvReceptions | Activité | 6 | 6 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| rappels | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| rapportsMedicaux | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| rapprochements | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| rbac | Essentielle | 25 | 0 | conservée | conservée |
| regimesTravail | Essentielle | 8 | 0 | conservée | conservée |
| registreSONU | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| relances | Activité | 3 | 3 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| releves | Activité | 14 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| remboursements | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| rendezvous | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| reponsesEnquetes | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| ressources | Essentielle | 0 | 0 | conservée | conservée |
| resultatsImagerie | Activité | 17 | 17 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| reunions | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| rolesBase | Technique | 25 | 0 | conservée | conservée |
| scoresGlasgow | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| secteurs | Essentielle | 6 | 0 | conservée | conservée |
| situationsAib | Essentielle | 5 | 0 | conservée | conservée |
| soignants | Essentielle | 2 | 0 | conservée | conservée |
| soins | Activité | 8 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| soinsCuratifsMaternite | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| souscripteurs | Essentielle (fiches fictives conservées : à décider) | 6 | 6 | conservée | conservée |
| specialites | Activité | 14 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| suiviMaternite | Activité | 6 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| support | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| surveillancesTransfusion | Activité | 4 | 4 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| taches | Activité | 219 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| tachesPlanifiees | Activité | 6 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| tarifs | Technique | 206 | 0 | conservée | conservée |
| tentativesConnexion | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| transferts | Activité | 15 | 15 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| typesPiece | Essentielle | 15 | 0 | conservée | conservée |
| typesVersement | Essentielle | 3 | 0 | conservée | conservée |
| unitesLabo | Essentielle | 23 | 0 | conservée | conservée |
| utilisateurs | Essentielle | 9 | 0 | conservée | conservée, comptes de démonstration sans mot de passe retirés |
| validationsReferentiels | Technique | 0 | 0 | conservée | conservée |
| valorisationsSage | Essentielle | 0 | 0 | conservée | conservée |
| variablesImagerie | Essentielle | 280 | 0 | conservée | conservée |
| variablesLabo | Essentielle | 163 | 0 | conservée | conservée |
| versements | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| versionsTarif | Technique | 0 | 0 | conservée | conservée |
| visites | Activité | 0 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| visitesHospi | Activité | 4 | 0 | vidée : fiches actives archivées | vidée : toutes les fiches, archives comprises |
| archivesExercice | Activité créée à l'usage (corrigé) | 0 (pas de fichier de jeu) | 0 | vidée : fiches actives archivées | vidée : toutes les fiches |
| clotures | Activité créée à l'usage (corrigé) | 0 (pas de fichier de jeu) | 0 | vidée : fiches actives archivées | vidée : toutes les fiches |
| comptagesInventaire | Activité créée à l'usage (corrigé) | 0 (pas de fichier de jeu) | 0 | vidée : fiches actives archivées | vidée : toutes les fiches |
| facturesTiers | Activité créée à l'usage (corrigé) | 0 (pas de fichier de jeu) | 0 | vidée : fiches actives archivées | vidée : toutes les fiches |
| avoirsTiers | Activité créée à l'usage (corrigé) | 0 (pas de fichier de jeu) | 0 | vidée : fiches actives archivées | vidée : toutes les fiches |
| lotsImport | Activité créée à l'usage (corrigé) | 0 (pas de fichier de jeu) | 0 | vidée : fiches actives archivées | vidée : toutes les fiches |
| demandesImport | Activité créée à l'usage (corrigé) | 0 (pas de fichier de jeu) | 0 | vidée : fiches actives archivées | vidée : toutes les fiches |
| piecesMisesDeCote | Activité créée à l'usage (corrigé) | 0 (pas de fichier de jeu) | 0 | vidée : fiches actives archivées | vidée : toutes les fiches |
| piecesMobile | Activité créée à l'usage (corrigé) | 0 (pas de fichier de jeu) | 0 | vidée : fiches actives archivées | vidée : toutes les fiches |
| propositionsPlanning | Activité créée à l'usage (corrigé) | 0 (pas de fichier de jeu) | 0 | vidée : fiches actives archivées | vidée : toutes les fiches |
| sortiesAvisMedical | Activité créée à l'usage (corrigé) | 0 (pas de fichier de jeu) | 0 | vidée : fiches actives archivées | vidée : toutes les fiches |

## Fichier par fichier

- `packages/domaine/lib/src/configuration/cfb_donnees.dart` : `cfbFichesDuJeuConservees`, `cfbActiviteHorsJeu`, `cfbEstFicheDuJeuConservee`.
- `apps/poste/lib/donnees/magasin.dart` : `archiverTout(filtre:)`.
- `apps/poste/lib/modules/cfg/cfb_systeme.dart` : `cfbNomsCollections` (jeu + hors jeu), archivage et vidage des fiches fictives, `cfbRefusSuppressionPhysique`, `cfbSupprimerJeuPhysiquement`, formulaire de suppression (nom, second profil, motif, sauvegarde), message et toast de la régénération, `cfbRegenererJeu`.
- `apps/poste/lib/modules/mere/mrb_reinit.dart` : texte de la confirmation.
- `packages/sync_dart/lib/src/mere.dart`, `fichiers.dart` : suppression physique alignée sur l'archivage, prestataires fictifs, journal technique, scans (`purger`).
- `packages/sync/banc/mere.js` : miroir du banc.

## Tests

- Nouveaux : `apps/poste/test/vidage_jeu_complet_test.dart` (6 tests : jeu livré, archivage puis suppression physique, aucune fiche d'activité ne subsiste, prestataires fictifs et archives compris, corbeille et journal vidés sauf la trace, référentiels conservés, refus nommés ; écran « Prestataires externes » après le vidage : liste vide, KPI à zéro, « Archivés 0 » ; mode archivage restaurable) ; `packages/domaine/test/cfb_vidage_donnees_test.dart` (3 tests).
- Adaptés : `cfg_systeme_test.dart` (nouveau formulaire de suppression), `archivage_jeu_test.dart` (prestataires fictifs archivés), `cfb_regles_test.dart` (la liste des essentielles ne portait pas `installationClinique` : échec antérieur, corrigé).

## Limites

- Non vérifié à l'écran ni sur une vraie mère avec relais ; la suppression physique de la mère est testée par `mere_b_service_test` (service réel local) et le banc (R8, R8a), pas avec des fichiers numérisés réels : `StockFichiers.purger` n'a pas de test dédié, ni la suppression des prestataires fictifs côté mère.
- Sur un poste fileul, la suppression physique est LOCALE : elle ne se propage pas (le pont ne transporte que l'archivage). Pour que les fileuls la reçoivent, la lancer depuis la mère (changement d'époque).
- La sauvegarde préalable du poste est un export JSON non chiffré (comme « Générer une sauvegarde ») ; celle de la mère est chiffrée.
- Les restes du jeu dans les essentielles marquées fictives (produits, fournisseurs, souscripteurs, ambulances) restent : décision à prendre.
- Banc : 676/679 lors d'un passage en charge parallèle (SYNC-R5, deux vérifications, passe seul ; IMPORT-IMP1 échoue déjà : `spawn dart ENOENT`).
- Garde-fou « valeurs en dur » : un écart `cfb_notifications.dart:63` (« 125 ») n'est pas de ce travail.
