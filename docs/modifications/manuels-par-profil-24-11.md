# Manuels d'utilisation par profil (24/11/2026)

Demande de la Direction (24/11/2026, suite des images 134 à 139) : un manuel d'utilisation PAR PROFIL, pour un agent qui n'a jamais vu le logiciel. Onze profils : Comptable, Gestionnaire de stock, RH, Direction, Accueil, Caisse-Pharmacie (avec sa session de caisse), Laborantin et biologiste, Médecin, Sage-femme, Infirmier, Administration.

## Ce qui a été fait

| Élément | Fichier |
|---|---|
| Table profil -> rôle(s) (seule source ; aucun rôle codé dans le générateur) | `docs/manuels/profils.json` |
| Générateur (assemblage, captures, PDF, comptage de pages, contrôle, index) | `docs/manuels/generer-profils.mjs` (rend par `docs/manuels/generer.mjs`) |
| Texte propre à chaque profil (journée type, scénarios, aide-mémoire) | `docs/manuels/src/profils/<profil>/profil.html` |
| Chapitres COMMUNS (bienvenue, première connexion, recherche et notifications, synchronisation, refus, « ce qu'on ne fait jamais », gestes communs) | `docs/manuels/src/profils/commun/*.html` |
| Captures refaites avec le rôle du profil | `docs/manuels/src/profils/captures/<profil>--<capture>.png/.json` |
| Plan des captures à refaire (engendré) | `docs/manuels/src/profils/plan-captures.json` |
| Les 11 PDF, l'index et le nombre de pages | `docs/manuels/profils/` (`LISEZ-MOI.md`, `pages.json`) |
| Contrôle du manuel adapté aux profils | `tools/manuel/controle-manuel.mjs --profil` |
| Capture des écrans du profil | `apps/poste/test/capture_manuel_test.dart` (`SIGH_PROFILS=1`) |

## Le manuel général simplifié (complément du 24/11/2026)

`docs/manuels/profils/Manuel-general-simplifie-SIGH-CBG.pdf` : 100 pages au plus, pour l'agent qui découvre le logiciel. Plan : bienvenue, démarrage et connexion, se repérer (ruban, recherche, notifications), synchronisation, UNE page par métier (journée type lue du `profil.html` de chaque profil, avec le renvoi vers son manuel détaillé : directive `JOURNEES`), gestes de base (créer, modifier, archiver : on ne supprime jamais), refus fréquents, ce qu'on ne fait jamais, aide et contact de l'éditeur, glossaire, aide-mémoire. Les chapitres sont les MÊMES fichiers `commun/` que ceux des manuels détaillés. Les coordonnées de l'éditeur ne sont écrites nulle part : le texte renvoie à l'écran « Contactez l'éditeur », qui les lit du réglage de la clinique. Source : `docs/manuels/src/profils/general/profil.html` ; entrée `general` de `profils.json` (`maxPages: 100`) : le générateur ÉCHOUE si le PDF dépasse ce plafond. Il échoue aussi si le mot SAGE paraît dans un texte repris, et les aides de gestes citant une décision datée en sont dépouillées.

## Comment c'est fait (une source, jamais deux)

- **Écrans et droits** : le chapitre « Vos écrans et vos droits » est ENGENDRÉ de `packages/rbac/data/rbac.json` (matrice `parRole` : lecture ou écriture) et de `packages/referentiels/data/manifeste.json` (domaine, module, libellé). Le chapitre « Vos gestes réservés » est lu de `docs/manuels/src/admin/references.json` (gestes dont le rôle est détenteur par défaut). Les identifiants de rôle ne figurent que dans `profils.json`.
- **Scénarios** : chaque scénario reprend, par identifiant, des sections du manuel complet (`docs/manuels/src/utilisateur/manuel.html`) ; le texte n'est pas copié. Le générateur ARRÊTE la génération si une section reprise montre un écran que le rôle n'ouvre pas (directive `SECTION id`), ou omet la section (`SECTION id?`), ou n'en retire que les figures (`SECTION id~`). Un manuel ne décrit donc que ce que son rôle voit.
- **Captures** : une capture du manuel complet prise avec un autre rôle est REFAITE avec le rôle du profil et le MÊME geste (`--plan` écrit la liste ; `capture_manuel_test.dart` avec `SIGH_PROFILS=1` la produit). Les flèches dont le bouton n'existe pas pour ce rôle sont écartées (un bouton absent n'est pas montré) ; le tableau de bord, le ruban, la recherche, les notifications et le profil sont repris du tableau de bord du profil.
- **Refus** : la table « refus les plus fréquents » est lue des encadrés « Refus nommés » des sections reprises (code, motif, geste).
- **Texte d'origine** : les aides de gestes qui citent une décision datée ou un numéro de règle sont dépouillées de cette mention.

## Commandes

```bash
node docs/manuels/generer-profils.mjs --plan                  # liste des captures à refaire
cd apps/poste && SIGH_PROFILS=1 SIGH_CAPTURES=../../docs/manuels/src/profils/captures flutter test test/capture_manuel_test.dart
node docs/manuels/generer-profils.mjs [profil…]               # PDF + pages + contrôles
cd apps/poste && flutter test test/controle_noms_manuel_test.dart
```

Options du générateur : `--sans-pdf` (assemble seulement), `--garder` (garde le dossier `.build-<profil>`), `--sans-controle`.

## Limites

- Les captures sont à REFAIRE (même commande) quand les écrans changent : d'autres chantiers du 24/11/2026 (pièces certifiantes, bandeaux) modifient encore des écrans.
- Le chapitre « Travailler hors ligne » décrit la pastille et l'icône de synchronisation de la livraison du 24/11/2026 (`78e19d16`, branche `tr-t19`), sans capture de la fenêtre.
- Le profil RH s'appuie sur les rôles `rh` (fermé, sans droit dans la matrice) et `da` : ses écrans sont ceux de la DAF restreints aux modules RH et paie. Si la clinique rouvre le rôle RH, ses droits s'ajouteront sans changer le générateur.
- Le sage-femme s'appuie sur le rôle « Responsable Maternité (sage-femme) » ; le rôle « Infirmier / Sage-femme » est couvert par le manuel Infirmier.
