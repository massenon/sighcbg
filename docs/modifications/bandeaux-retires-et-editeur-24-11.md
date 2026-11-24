# Bandeaux retirés et coordonnées de l'éditeur (24/11/2026, suite, images 134 à 139)

Source : `docs/prd/DECISIONS-2026-11-21.md`, section « Demandes du 24/11/2026 (suite, images 134 à 139) ». On retire le texte affiché, jamais la règle de gestion.

## 1. Bandeau de la facture d'un patient (image 134) et mentions « Direction du 16/11/2026 »

- Bandeau « Facture d'un patient : normalisée MECeF sans acheteur ni AIB… » retiré des trois écrans qui le portaient (`m8/caisse.dart`, `m8/facturation.dart`, `m8/paiements.dart`). La règle (E3770 : facture patient normalisée sans acheteur ni AIB) reste au domaine. La mention reste imprimée sur la pièce (`mecef/commun.dart`) mais sans date ni décision : `mecefMentionFacturePatient` = « Facture d'un patient : normalisée MECeF sans acheteur ni AIB. »
- Les mentions visibles « Décision / Note de la Direction du 16/11/2026 » sont retirées des textes affichés : sources des réglages (écran Paramètres, ligne « Source : »), motif du type de pièce CAP, source et motif de la prestation CERT-APT-2, source du mois d'ouverture de l'exercice. Les commentaires du code gardent la référence.
- Test : `messages_supprimes_test` (`_supprimesLe24112026Suite`) interdit le bandeau et toute chaîne « Direction du 16/11/2026 » dans les littéraux de `lib/` et du domaine.

### Autres mentions « décision de la Direction du JJ/MM/AAAA » rencontrées, NON retirées (la Direction décidera)

- Sources de réglages (`packages/domaine/lib/src/parametres/definitions.dart`) : décisions des 15/11, 17/11 et 23/11/2026 (sauvegarde, délais, qualité, caisse, numérotation PA, etc.) ; « Modèle proposé le 16/11/2026, à valider » (ligne ~933).
- `apps/poste/lib/modules/cfg/cfg_parametres.dart` (« décisions de la Direction du 09/11/2026 »), `cfg/cfb_fiscal.dart` (note du prélèvement annuel), `m13/pta_vues.dart` et `pta.dart` (« Modèle proposé par la Direction (16/11/2026) »), `m1/pieces.dart` (journal).
- Domaine : `comptabilite/aib.dart` (09/11), `configuration/cfb_donnees.dart` (09/11), `caisse/parametres_caisse.dart` (23/11), `patients/pat_trames.dart` (23/11), `tableaux_de_bord/tba_regles.dart` (24/08), `droits/gestes_reserves.dart` (aides de gestes citant des décisions datées), `tarifs/tarifs_decisions.dart` (`decidePar` « note du 16/11/2026 »), `tarifs_produits.dart`.
- Réponses de l'assistant : `assistant/ast_catalogue.dart`, `ast_executeurs.dart` (« décision du 16/11/2026 »), `numerotation/semences_numerotation.dart` (« Format repris du code au 16/11/2026 »), `apps/poste/lib/donnees/tarifs_poste.dart` (« décision du 16/11/2026 »).

## 2. Bandeaux des images 138 et 139

- Session de caisse : `regle` de `EcranSessionsCaisse` (« Le caissier ouvre sa session en déclarant le fond de caisse reporté par coupure… ») supprimé. Crédits patients : `regle` de `EcranCreditsPatients` (« Le crédit d'un patient naît d'un avoir… ») supprimé. Les règles restent appliquées (refus nommés `CREDIT_INSUFFISANT`, `CREDIT_AUTRE_PATIENT`, fond attendu « à confirmer », etc.).
- Les manuels sources (`docs/manuels/src`) ne reprenaient pas ces deux textes : rien à retirer, les procédures restent.
- Test : `messages_supprimes_test`.

## 3. Coordonnées de l'éditeur (image 135 et 137)

- Source unique : les réglages datés de la famille `support` (`definitions.dart`), lus par `accEditeur` (`acc_support.dart`) pour **Contactez l'éditeur** ET **Aide & À propos**. Graine de livraison (donnée de l'éditeur, pas de la clinique d'origine) : nom « Dr MASSENON Rhodes », fonction « Éditeur du logiciel SIGH-CBG » (nouveau réglage `support.editeurFonction`), courriels `rarhodes06@gmail.com` et `contact@massenonrhodes.com` (le premier reçoit le message d'aide), téléphone « +229 01 51 33 50 40 ». Initiales de l'avatar : DM.
- **Horaires** : non donnés, graine vide, la ligne est ABSENTE (`accEditeurLignes`), jamais « Non renseigné ».
- Versionné par date, synchronisé du poste vers le relais (`branche: true`). Geste réservé nouveau `reglage_editeur` (« Régler les coordonnées de l'éditeur »), défaut `admin`, porté par chaque réglage (`geste:`). Un réglage vidé retombe sur la graine (le défaut).
- Cliquets : `roles_en_dur_global_test` +1 site (origine du geste, motif consigné) ; `inventaire-en-dur` inchangé pour ces valeurs (seul écart signalé : `mecef/adaptateur_dgi.dart`, famille D, étranger à ce lot) ; `controle-identite.mjs` : le nom de famille de l'éditeur coïncide avec une empreinte de la liste des noms d'origine, la forme complète « Dr MASSENON Rhodes » est donc écartée de la détection (constante `IDENTITE_EDITEUR`), le nom seul reste signalé ; le contrôle dit 0.
- Tests : `packages/domaine/test/acces_test.dart`, `apps/poste/test/acces_test.dart`, `cfg_smtp_test.dart` (le cas « adresse non renseignée » n'existe plus : une valeur vidée retombe sur la graine).

## 4. Manuels sources (PDF non régénérés)

- Administrateur : `ch-annexes.html` (réglages de contact, nouveau geste), `ch-configuration-clinique.html` (Aide & À propos), `references.json` (extraction régénérée par `extraire_references.dart`).
- Utilisateur : `manuel.html` (légende de la capture 202, ligne de dépannage). Les captures `202-contact-editeur` sont à refaire avec les PDF.
