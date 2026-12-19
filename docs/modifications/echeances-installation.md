# Échéances fiscales et de paiement recalculées depuis l'installation (21/11/2026)

Demande de la Direction : à l'installation, la liste et le calendrier donnent les échéances FUTURES ; la date d'installation est déterminée par le système ; les échéances alimentent les notifications (aucune date en dur) ; modifier une échéance (l'AIB aux « Validations de l'AIB ») réactualise liste, calendrier et notifications.

## Ce que j'ai compris du mécanisme existant

- Les RÈGLES de périodicité existent déjà en base : `obligationsFiscales` (périodicité, jour, mois, part), versionnées par date d'effet avec `historiqueObligations`, amorcées par la graine `cfbCalendrierFiscal` (code, `cfb_donnees.dart`). Modifier une obligation (`cfbModifierObligation`) archive la version sortante, journalise (RG-12) et RÉGÉNÈRE les échéances non payées à partir de la date d'effet (`cfbRegenererEcheances`) ; une échéance payée ne bouge jamais.
- Les échéances (`echeancesFiscales`) sont engendrées par `cfbGenEcheances` : pour chaque mois, la version en vigueur AU PREMIER DU MOIS fixe l'échéance du mois (donc une date d'effet en milieu de mois ne change que le mois suivant : comportement existant conservé, à savoir).
- L'écran m12 et le calendrier calculent l'état à chaque lecture (`cpcCalculerEtat`). Les notifications lisaient les échéances dépassées seulement.
- La cause du défaut : le jeu portait des échéances de janvier à octobre ; à la mise en production, `cfbArchiverJeuDemo` retire les paiements fictifs (`cfbRetirerPaiementDemo`) : toutes les échéances passées devenaient « en retard ». Aucune date d'installation n'existait en base (`EtatInstallation.creeLe` est local au poste, absent des postes d'avant, non synchronisé).
- « Validations de l'AIB » ne portait aucune échéance : la règle de l'AIB (code AIB, jour 10) vit dans les obligations.

## Ce qui a changé

- `packages/domaine/lib/src/configuration/cfb_installation_echeances.dart` (nouveau) : collection `installationClinique` (une fiche par version) ; `cfbEnregistrerInstallation` (une seule fois, refus `INSTALLATION_DEJA_ENREGISTREE`, `FILEUL_LECTURE_SEULE`), `cfbCorrigerInstallation` (version de plus, motif obligatoire, la précédente reste) ; `cfbEcheanceExiste` / `cfbEcheancesVisibles` (une échéance échue avant l'installation n'existe pas) ; `cfbRappelsEcheances` (retard, proche, déclaration, CALCULÉS) ; constante `cfbFamilleAib`.
- `cfb_fiscal_date.dart` : `cfbGenEcheances` et `cfbRegenererEcheances` reçoivent `depuis` (date d'installation) et n'engendrent aucune échéance antérieure.
- `cfb_donnees.dart` : `installationClinique` dans `cfbEssentielles` (la mère la diffuse, le vidage la conserve ; un fileul la reçoit et n'écrit pas). `magasin.dart` : module CFG.
- `apps/poste/lib/donnees/installation_poste.dart` (nouveau) : lecture/écriture/journal de la date (« Date d'installation enregistrée / corrigée »), `echeancesVisibles`, `amorcerEcheancesPoste` (exercice courant et suivant, sans quittance inventée, sauf si la date n'est pas connue ou sur un fileul), `reinitialiserEcheancesPoste` (mise en production).
- `main.dart` : au démarrage, la mère/poste autonome enregistre la date (une fois) et amorce les échéances.
- `cfb_systeme.dart` (`cfbArchiverJeuDemo`) : la mise en production enregistre ou corrige (version motivée) la date d'installation : les échéances d'avant ne s'affichent plus en retard.
- `cpc_echeances.dart` (liste, calendrier, compteurs, alerte d'ouverture), `pil_direction.dart`, `tbb_postes.dart` : ne lisent que les échéances visibles. `cfb_configuration_fiscale.dart` : génération et régénération passent `depuis`.
- `centre_notifications.dart` : trois sources calculées (`echeance_fiscale` retard, `echeance_proche` paiement sous le délai des Paramètres, `echeance_declaration`) ; aucune date écrite ; elles écoutent la collection, donc se créent, changent de date et disparaissent avec les échéances (obligation modifiée, paiement validé).
- `cfg_validations_aib.dart` : 5e onglet « Échéance de l'AIB » : règle en vigueur, prochaines dates, « Modifier l'échéance » (même geste que « Obligations et règles » : date d'effet et motif obligatoires, version datée, régénération, journal). Absent sans droit ; fileul : la mère décide.

## Tests

- Domaine : `installation_echeances_test.dart` (11 tests : installation une fois, correction, périodes antérieures absentes, passage d'exercice, modification de la règle AIB, paiement qui retire le rappel). Passent, ainsi que `cfb_fiscal_date`, `cfb_archivage`, `cfb_cnss`, `cpc_echeances`, `roles_en_dur_global`, `tbb_regles`, `indicateurs_clinique`.
- Poste : `echeances_installation_test.dart` (5 tests, dont écran « Validations de l'AIB » puis notification à la nouvelle date). Passent. Régression : voir le compte rendu final.

## Limites et reste

- Les périodicités et jours ne sont pas modifiés (aucune source nouvelle) ; le versement CNSS reste « non arrêté / à valider ».
- Un poste sans date enregistrée (fileul pas encore synchronisé, anciens tests) ne filtre rien.
- Une date d'effet en milieu de mois ne change que l'échéance du mois suivant (règle existante du premier du mois).
- Le vidage des jeux de test (`cfbViderActivite`) ne réinitialise pas la date (son journal est vidé aussi).
- Indicateurs de la mère (`indicateurs_clinique.dart`, `sync_dart`) et assistant (I25) lisent encore les échéances brutes : à aligner.
- La description de l'écran « Validations de l'AIB » parle encore de quatre formulaires (texte de parité conservé) ; pas de correction de la date d'installation à l'écran (domaine et poste prêts).
- Aucune vérification à l'écran réel ; la périodicité réelle des échéances n'a pas de nouvelle source (rien à « valider » de plus).
- Mon dossier a reçu par erreur un `git merge` de la branche principale (consigne annulée ensuite) : la fusion est déjà faite, propre.
