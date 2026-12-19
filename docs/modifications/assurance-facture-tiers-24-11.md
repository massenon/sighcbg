# Responsable Assurance : geste `emettre_facture_tiers` (24/11/2026)

Branche `tr-t59`. Source : `docs/prd/DECISIONS-2026-11-21.md`, « Validations du 24/11/2026 » (ligne « Responsable Assurance ») : VALIDÉ, avec l'écran « Factures à un tiers » (règlements, lettrage) et la commande « Émettre la facture à l'entreprise ».

## Ce qui change

- **Origine du geste** (`packages/domaine/lib/src/droits/gestes_reserves.dart`) : `emettre_facture_tiers` = administrateur, caissier, DAF, comptable, **responsable_assurance**. Réglable par la fiche de rôle (« Rôles et permissions »). Aucune fiche RBAC ajoutée : le jeu livré, `rbac.livre.json` et les fixtures ne changent pas (ils ne portent pas ce geste ; l'origine suffit).
- **Écran** : `m8-factures-tiers` était déjà LU par ce rôle (droits de « Factures ») ; il y était en consultation (note « ce profil consulte »). Avec le geste : « Nouvelle facture à un tiers », « Émettre », « Abandonner le brouillon », « Nouveau tiers payeur », « Nouvelle version datée », « Enregistrer un règlement reçu » ; onglet « Factures à une entreprise » de la facture mère : « Émettre la facture à l'entreprise ». La note de refus de cet onglet ne liste plus les rôles en dur.
- **Rien d'autre** : restent ABSENTS (jamais grisés) « Décider de l'AIB » (`aib_tenir`), « Émettre un avoir », « Lettrer » et « Défaire le lettrage » (`corriger_facture_tiers`), la caisse, la comptabilité générale, la paie, les paramètres. Le lettrage se LIT seulement. Cloisonnement RG-13 inchangé.

## Tests

- `packages/domaine/test/facture_tiers_payeur_test.dart` (origine : cinq rôles), `roles_en_dur_global_test` (318 à 319 sites, motif daté), `gestes_reserves_test` (ordre du code inchangé, aucun geste ajouté).
- `apps/poste/test/tiers_responsable_assurance_test.dart` (nouveau) : origine sans autre geste sensible ; l'écran est lu, caisse/paie/comptabilité/rôles fermés, un soignant ne le voit pas ; le Responsable Assurance propose et émet (refus nommé `TIERS_AIB_DECISION_ABSENTE` tant que le comptable n'a pas décidé de l'AIB, décision de l'AIB refusée), la Direction et le médecin reçoivent `FACTURE_TIERS_RESERVEE` ; à l'écran, commandes présentes pour lui, absentes (note « ce profil consulte ») pour la Direction.
- Cliquets : `controle-identite` 0, `inventaire-en-dur` conforme (fichier des plafonds non touché), `tiers_ecran_test`, `tiers_poste_test`, `droits_rh_par_role_test`, `role_rh_rouvert_test` verts.

## Manuel

`Manuel-Responsable-Assurance-SIGH-CBG.pdf` : **45 pages** (42 avant), couverture neutre, captures réelles du rôle (`SIGH_PROFILS=assurance`, nouvelle capture `assurance--ecran-m8-factures-tiers`). Nouveau « Scénario 6 » (tiers payeur, facture, règlement, lecture du lettrage, créances, émission depuis la facture mère), messages `TIERS_AIB_DECISION_ABSENTE`, `IFU_ACHETEUR_REQUIS`, `FILLE_DEJA_FACTUREE`, aide-mémoire, tableau « ce que votre profil ne peut pas faire » corrigé. `references.json` : seule l'entrée du geste est corrigée à la main (le fichier complet est en retard sur d'autres lots, sa régénération est hors périmètre). `pages.json` et LISEZ-MOI à 45. Seul ce PDF est régénéré (à plat et dans `profils/`).

## Limites

Le lettrage et l'avoir restent au comptable : le rôle ne lettre pas lui-même les règlements qu'il enregistre. Si la Direction veut aussi le lettrage, cocher `corriger_facture_tiers` dans la fiche de rôle. Suite complète du poste non lancée. Le Guide général (journée type par métier) n'est pas régénéré.
