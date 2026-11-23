# Décisions de la Direction du 21/11/2026

Source : consignes écrites de la Direction à la session de travail. **Elles font foi.**

| # | Décision | Application |
|---|---|---|
| E1 | « Je valide toutes les décisions, plus de décision ouverte encore. » Toutes les décisions proposées jusqu'ici sont validées en l'état de leur proposition. | Les notes qui disaient « à confirmer par la Direction » pour une décision déjà proposée sont mises à jour (ex. question 65 de l'assistant : lecture des lits ouverte à l'aide-soignante, ambulancier refusé, comme décidé). Les VALEURS officielles (taux, comptes, tarifs, grilles) restent marquées « à valider » jusqu'à ce que l'écran de validation correspondant les confirme, avec auteur, date et motif : une décision ne remplace pas la trace d'une validation. |
| E2 | Aucun prix provisoire ne reste dans le jeu livré ni dans le code ; on peut tous les valider en lot. | Jeu livré sans prix ; « Valider les prix provisoires » (`docs/prd/DECISIONS-2026-11-21-VALIDATION-EN-LOT.md`). |
| E3 | Le régime de TVA de l'identité fiscale est un champ de sélection : exonéré, ou pas d'exonération (TVA incluse, taux lu du paramètre daté). | Écran « Paramètres fiscaux (IFU / RCCM) ». |
| E4 | Les bandeaux explicatifs des écrans « Activité des modules » et « Identité fiscale » sont supprimés ; les textes « non vérifié », « non testé » quittent le manuel ; la police du manuel est agrandie. | Code des deux écrans ; manuel administrateur. |
| E5 | L'administrateur système peut valider les taux fiscaux, l'AIB et les fiches d'aide de l'assistant ; l'auteur d'une fiche ne la valide jamais lui-même. | Gestes `fiscal_confirmer`, `fiches_aide_valider`. |

## Validations du 23/11/2026

| Sujet | Décision de la Direction |
|---|---|
| Régime de TVA | Libellés « Assujetti à la TVA » et « Exonéré de TVA » : VALIDÉS ; exonéré par défaut. |
| Régime d'imposition | Liste réel normal, réel simplifié, synthétique : VALIDÉE. |
| Verrou de session | 10 mots de passe erronés au verrou : déconnexion complète ; réglage unique synchronisé. |
| Caisse | Plusieurs versements, total exactement égal aux lignes cochées ; écran de réglage des modalités, état de caisse par jour et par modalité, rapprochement mobile money par référence : À FAIRE (agent `tr-caisse`). |
