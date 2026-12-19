# PRD — Signatures des états imprimés, téléchargements, présentation des états (06/12/2026)

## 1. Objet et lecteurs
Fixer ce que portent les signatures des états imprimés, où vont les états et rapports téléchargés, et le dossier de présentation des états. Lecteurs : Direction (arbitre), équipe de développement (réalise), recette.

## 2. Sources
| Source | Nature | Autorité |
|---|---|---|
| Demande de la Direction, conversation du 06/12/2026 | arbitrage oral écrit | fait foi |
| `docs/prd/DECISIONS-2026-11-21.md` (« Direction » remplace « DAF » et « DA », 25/11/2026) | décision datée | fait foi, confirmée ici |
| Code des pièces (`apps/poste/lib/impression/`, appels `Signature(...)`) | existant mesuré | — |

## 3. Existant mesuré (06/12/2026)
- Aucune signature d'état n'imprime « DAF » : la qualité `daf` s'imprime « La Direction » ; l'intitulé de l'organigramme est volontairement écarté pour elle (`piece.dart`, `avecSignatures`). « DAF » ne subsiste que dans des commentaires du code et dans le libellé court du rôle `da` du jeu de rôles de CBG (affiché à l'écran des rôles, jamais imprimé).
- « Le Secrétaire Médical » signait trois états de la fiche patient : dossier complet (`m1/fiche_impression.dart`), documents du dossier (`m1/documents.dart`), situation du patient (`dash/tbb_patient.dart`).
- Le nom du signataire s'imprimait SOUS l'intitulé, AU-DESSUS de l'espace de signature.
- Le PDF d'un état s'enregistrait par « Enregistrer sous » ouvert sur le dernier dossier utilisé ; les fichiers d'archive de clôture allaient au dossier temporaire ; les exports de tableaux allaient déjà dans « Téléchargements ».

## 4. Périmètre / hors périmètre
- Périmètre : poste (CBG et CNT, même code) ; aperçu à l'écran ET PDF.
- Hors périmètre : les tickets de caisse 80 mm (pas de signature) ; le mobile ; les libellés des rôles à l'écran (pas des impressions).

## 5. Invariants (renvoi)
Une source, jamais deux (CLAUDE.md §1) ; le nom d'un signataire n'est jamais écrit dans le code (`Signature`, `paiSignataire`) ; un téléchargement annulé n'écrit rien et le dit.

## 6. Exigences
EX-1 — Aucune signature d'état imprimé ne porte « DAF » ; la qualité administrative signe « La Direction », à CBG comme à CNT.
  Source : Direction 06/12/2026 ; décision du 25/11/2026. Statut : ARBITRÉ. État : vérifié dans le code (aucune occurrence imprimée).

EX-2 — « Le Secrétaire Médical » ne signe plus les états de la fiche patient (dossier complet, documents du dossier, situation du patient).
  Source : Direction 06/12/2026. Statut : ARBITRÉ. État : fait. La « situation du patient » n'a plus de signature.

EX-3 — Le NOM du signataire s'imprime EN BAS du bloc de signature, sous la ligne, en gras ; sans titulaire au personnel, la ligne reste sans nom (signée à la main).
  Source : Direction 06/12/2026. Statut : ARBITRÉ. État : fait (aperçu `feuilles.dart` et PDF `pdf.dart`).

EX-4 — Télécharger un état ou un rapport ouvre la fenêtre Windows « Enregistrer sous » SUR le dossier « Téléchargements », avec le nom proposé ; l'agent garde ou change le dossier, garde ou change le nom ; Annuler n'écrit rien.
  Source : Direction 06/12/2026 (précision : « afficher la fenêtre Windows de sélection du dossier… et donner le choix de renommer »). Statut : ARBITRÉ. État : fait pour le PDF des états, les fichiers d'archive de clôture et les modèles de rapports. Les exports de tableaux (CSV/Excel) restent écrits directement dans « Téléchargements ».

EX-5 — Un dossier de présentation des états imprimés de CNT, dans `C:\Projects\sighcnt\livraison-clone\etats-imprimes` : un PDF par écran qui imprime une fiche, sur données fictives, avec un sommaire.
  Source : Direction 06/12/2026. Statut : ARBITRÉ. Outil : `apps/poste/test/presentation_etats_test.dart` (`SIGH_ETATS=<dossier>`).

## 7. Rôles
Inchangés : imprimer et exporter restent soumis aux gestes réservés `imprimer_tableau` et `exporter`.

## 8. Critères de recette
1. Fiche patient → Imprimer le dossier complet → aucune ligne « Le Secrétaire Médical » ; « Le Directeur Médical » porte le nom de l'agent qui tient ce poste, sous la ligne de signature.
2. Bulletin, état RH ou comptable signé par la Direction → « La Direction » + nom sous la ligne ; aucune mention « DAF ».
3. Aperçu → Télécharger PDF → la fenêtre s'ouvre sur « Téléchargements » avec le nom de la pièce ; renommer → le fichier porte le nouveau nom ; Annuler → toast « Téléchargement annulé », aucun fichier.

## 9. Questions ouvertes
- La « situation du patient » doit-elle porter une autre signature (Directeur Médical ?) — **Direction**.
- Faut-il aussi ouvrir « Enregistrer sous » pour les exports CSV/Excel des tableaux (aujourd'hui écrits directement dans « Téléchargements ») ? — **Direction**.

## 10. Journal des arbitrages
| Date | Décision | Auteur |
|---|---|---|
| 25/11/2026 | « Direction » remplace « DAF » et « DA » | Direction |
| 06/12/2026 | EX-1 à EX-5 | Direction |
