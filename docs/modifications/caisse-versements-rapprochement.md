# Caisse : plafond des versements, état de caisse par modalité, rapprochement Mobile Money (23/11/2026)

Décision de la Direction du 23/11/2026 (validée). Le manuel n'est pas touché ici : un autre agent s'en charge.

## Ce qui existait déjà (rien de refait)

- **Écran « Caisse » à cases à cocher et plusieurs versements** : `m8/caisse.dart` et `m8/paiements.dart` utilisent `SaisieVersements` (`m8/saisie_versements.dart`) : modalité, montant, référence, « reste à répartir » recalculé en direct. Le domaine `reglerParVersements` (`packages/domaine/lib/src/caisse/versements.dart`) exige déjà l'égalité total des versements = total des lignes cochées, une écriture équilibrée par versement au compte de sa modalité, `VERSEMENT_REFERENCE_EXIGEE`, `VERSEMENT_MONTANT_INVALIDE`.
- **Réglage des modalités au poste** : `cfg/cfa_versements.dart` (onglets « Types de versement » et « Modalités de versement » de `cfg-natures-facture`) et `cfg/cfg_operateurs_gsm.dart` : création, modification, archivage annulable (RG-14), restauration, statut « à confirmer / confirmé », commande « Valider ». Libellé, compte de trésorerie, référence exigée et opérateur y sont déjà saisissables. Le droit est le geste existant `versement_regler` (administrateur et DAF d'origine, réattribuable par la fiche RBAC) ; le nom `regler_modalites_versement` du texte d'origine désigne ce geste, rien n'est dupliqué.

## Ce qui est ajouté

1. **Plafond** : `VERSEMENT_SUPERIEUR_AU_DU` (nouveau code) quand les versements dépassent les prestations cochées ; `VERSEMENTS_ECART_LIGNES` reste pour l'insuffisance. Montants entiers strictement positifs (un montant décimal est refusé : `VERSEMENT_MONTANT_INVALIDE`). La référence du **Mobile Money est toujours exigée**, même si la fiche du type décoche la case (`_referenceExigee`). La saisie de la caisse affiche le code dans son refus.
2. **Réglage des modalités** : vérifié, rien à créer (voir ci-dessus).
3. **État de caisse par modalité** (`m8-etat-caisse-modalite`) : rapport pour un jour ou une période : total encaissé par modalité (Mobile Money par opérateur), nombre de versements, contre-passations déduites (au jour où elles sont écrites), total général égal à la somme des lignes, versements « hors jour » repérés. Domaine : `etatCaisseParModalite`.
4. **Rapprochement Mobile Money** (`m8-rapprochement-mm`) : liste des versements Mobile Money en vigueur non rapprochés ; le relevé de l'opérateur est collé (une ligne par transaction, « référence ; montant ») ; concordance de la référence ET du montant : le versement passe « rapproché » (ligne de journal avec date, auteur, rôle ; ligne d'audit RG-12). Écarts refusés avec refus nommés : `RAPPROCHEMENT_REFERENCE_INCONNUE`, `RAPPROCHEMENT_MONTANT_DIFFERENT`, `RAPPROCHEMENT_DEJA_FAIT`, `RAPPROCHEMENT_DOUBLON_RELEVE`, `RAPPROCHEMENT_DOUBLON_VERSEMENTS`, `RAPPROCHEMENT_REFERENCE_VIDE`, `RAPPROCHEMENT_MONTANT_INVALIDE`, `RAPPROCHEMENT_GESTE_RESERVE`. Une ligne en écart n'empêche pas les concordantes. Sans le geste, la saisie du relevé est absente.
5. **Geste réservé `rapprocher_mobile_money`** (`gesteRapprocherMobileMoney`, comptable, DAF, administrateur d'origine ; fiche de rôle accorde ou retire), déclaré dans `gestes_reserves.dart` comme `versement_regler`. Cliquet `roles_en_dur_global_test` : 198 → 201 sites (les trois rôles d'origine).
6. **Synchronisation** : nouvelle collection `rapprochementsVersement`, famille **B** (journal, ajout seul), jamais vers un téléphone, déclarée comme `versements` : `sync_dart/lib/src/mere.dart` (famille et `collectionsFinanceJamaisMobile`), banc `packages/sync/banc/mere.js` (famille et `MOBILE_JAMAIS`), `sync/pont_activite.dart`, `donnees/magasin.dart` (module M8, persistance, garde `gardeRapprochement` : ni modification ni archivage), `configuration/cfb_donnees.dart` (libellé).
7. **Navigation** : les deux écrans entrent dans la rangée « Facturation & Caisse » (domaine Finances), après « Recettes par période », par `DonneesNavigation.adapterManifeste` (mécanisme des Opérateurs GSM : `ecransAjoutes`) ; le manifeste engendré n'est pas modifié. Leurs droits de lecture sont dérivés de `m8-recettes`. Écart voulu déclaré dans `parite_ecrans_test.dart` (`ecransDeLaCible`).

## Fichiers

Domaine : `packages/domaine/lib/src/caisse/etat_caisse_rapprochement.dart` (nouveau), `.../caisse/versements.dart`, `.../droits/gestes_reserves.dart`, `.../configuration/cfb_donnees.dart`, `lib/sigh_domaine.dart`.
Poste : `apps/poste/lib/modules/m8/etat_caisse_modalite.dart`, `.../m8/rapprochement_mobile_money.dart` (nouveaux), `m8/saisie_versements.dart`, `modules/registre.dart`, `core/donnees_navigation.dart`, `donnees/magasin.dart`, `sync/pont_activite.dart`.
Sync : `packages/sync_dart/lib/src/mere.dart`, `packages/sync/banc/mere.js`.

## Tests

- Domaine : `packages/domaine/test/etat_caisse_rapprochement_test.dart` (état par jour/modalité, hors jour, rapprochement et refus nommés, geste, lecture du relevé, égalité total/lignes, trop-perçu, mobile money), `versements_test.dart`, `gestes_reserves_test.dart`, `roles_en_dur_global_test.dart` mis à jour.
- Poste : `apps/poste/test/m8_etat_rapprochement_test.dart` (navigation et droits, saisie de la caisse, écran de l'état, écran du rapprochement avec refus nommés, lecture seule, garde de journal), `budgets_immobilisations_sync_test.dart`, `parite_ecrans_test.dart` mis à jour.

## Limites

- Les écrans ne sont pas essayés dans l'application réelle ; pas de capture ni de manuel (autre agent).
- L'état de caisse lit le journal `versements` : une facture d'avant les versements (versement implicite) n'y figure pas ; « Recettes par période » la couvre.
- « Hors jour » est défini ainsi : contre-passation de la période qui annule un versement d'un autre jour, ou versement dont la date n'est pas celle de son horodatage. Définition à valider par la Direction.
- Un rapprochement ne s'annule pas (journal en ajout seul) : une erreur de rapprochement n'a pas de commande de correction ; à décider.
- Le relevé est collé, jamais lu d'une API d'opérateur ; la référence est comparée sans casse, sans autre normalisation.
- Le banc de synchronisation (`npm run banc:*`) et la suite complète du poste n'ont pas été rejoués ; `jeu` livré inchangé (la collection démarre vide).
