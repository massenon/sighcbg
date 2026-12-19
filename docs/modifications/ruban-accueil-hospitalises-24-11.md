# Ruban Accueil : « Hospitalisés et lits » (24/11/2026, images 153 et 154)

## Déplacement
- « Visites aux hospitalisés » (`m3-visites-patients`), « Sorties d'hospitalisation » (`m3-sorties`), « Sortie contre avis médical » (`m3-sortie-avis-medical`), « Plan des lits » (`m3-plan-lits`) et « Chambres & lits » (`m3-chambres`) quittent le ruban Hospitalisation pour le ruban ACCUEIL, dans une rangée secondaire du module M3 nommée « Hospitalisés et lits » (après « RDV, Visites & Consultations »).
- Mise en oeuvre : `DonneesNavigation.adapterManifesteJson` (étape 6, idempotente, réglage unique `ecransHospitalises`) ; le manifeste engendré n'est pas modifié. Identifiants, module M3, hub `hub-m3` (qui compose toujours le module entier) et droits RBAC inchangés.
- Le ruban Hospitalisation garde ses autres écrans (admissions, observation, feuille de température, soins, administrations, bloc, surveillance, transfusion, Glasgow, rapport, Maternité).

## Règle de visibilité (Direction : le déplacement n'empêche pas le rôle qui fait l'hospitalisation de voir le ruban Accueil avec ses liens)
- Un ruban paraît pour un rôle dès qu'au moins UNE de ses rangées contient un écran que le rôle ouvre (droit d'écran de la matrice) ; chaque lien n'apparaît que si le rôle ouvre SON écran ; une rangée sans écran ouvert est absente. C'est le comportement existant de `Manifeste.ruban`, vérifié par test pour chaque rôle.
- Un rôle qui n'aurait que ces écrans retrouve donc l'accès par Accueil, et le ruban Hospitalisation n'est visible que si un autre de ses écrans est ouvert.

## Suivent le manifeste adapté
Fil d'Ariane (Accueil > Accueil > Hospitalisés et lits > écran), recherche globale, plan du site, hub M3, accès rapides et tableaux de bord (liens par identifiant d'écran, inchangés). Boutons du héros (`boutons_heros.dart`) : aucune entrée n'existe pour ces écrans, rien à déplacer. Manuel utilisateur (`catalogue.html`) : chemins et compteurs corrigés ; la prochaine génération du catalogue (`generer-catalogue.mjs`) déplacera aussi les fiches vers le domaine Accueil.
Écart voulu daté 24/11 noté dans `parite_ecrans_test.dart`.

## Tests et captures
- `apps/poste/test/ruban_accueil_hospitalises_test.dart` : placement, visibilité rôle par rôle (a, b, c), droits inchangés, fil d'Ariane, rendu du ruban. `ruban_services_cliniques_test.dart` mis à jour (M3 : 18 écrans au ruban Hospitalisation).
- Captures : `docs/modifications/captures-direction-2026-11-24/153-avant-ruban-accueil.png`, `153-apres-ruban-accueil.png` (rôle infirmier ; `SIGH_CAPTURES=1`).
