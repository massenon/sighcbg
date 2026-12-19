# Écrans d'accès et réglages du poste (23/11/2026)

Demandes de la Direction du 23/11/2026.

## 1. Panneau bleu des écrans d'accès

`apps/poste/lib/modules/auth/acc_gabarit.dart`, méthode `_panneau` : le contenu (marque, titre, description, quatre puces, devise, mention légale) est maintenant CENTRÉ verticalement et horizontalement dans le panneau (`Center` dans un `ConstrainedBox(minHeight)`), avec 40 px de marge au moins de chaque côté et un bloc de 560 px au plus (clé `acces:panneau-contenu`). Le cœur en filigrane et les disques décoratifs sont conservés. Le panneau défile toujours si la fenêtre est trop basse. Concerne installation, connexion, verrou, réinitialisation, mot de passe oublié, activation.

## 2. Écran « Ce poste » (`cfg-poste`)

`apps/poste/lib/modules/reglages_poste.dart` : deux cartes côte à côte à partir de 900 px, empilées en dessous (formulaire d'abord).

- Bloc gauche (`reglages:bloc-formulaire`) : formulaire d'activation (adresse du relais, secret, clé, nom, bouton, refus nommés, reprise explicite) ; sur la mère, formulaire de désactivation (secret et bouton, car le secret est requis). Toutes les clés existantes sont conservées.
- Bloc droit (`reglages:bloc-sante`) : état de santé de la synchronisation, lu sur la même source que la pastille (`SourceEtatSync` : lien, « hors ligne depuis », file d'attente d'envoi, refus à traiter), mode actuel, service ; puis état de l'activation de la mère (active depuis, relais déclaré, nom du poste) et rappel « une seule mère par clinique ».
- Rien n'est inventé : port, version du schéma et journal de synchronisation ne sont pas exposés au poste, ils ne sont donc pas affichés.
- Câblage : `ecransPortes(etatSync:)`, `ReglagesPoste(etatSync:)`, `ControleurPoste.relais` (relais déclaré, vide après désactivation).

## Tests

`reglages_poste_test` (deux blocs sur 1200 px, empilés sur 700 px, état de synchronisation présent) et `acces_test` (panneau centré).
