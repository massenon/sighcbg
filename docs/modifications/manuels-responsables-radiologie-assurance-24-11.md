# Manuels du Responsable Radiologie et du Responsable Assurance (24/11/2026)

## Demande

Écrire le manuel d'utilisation du **Responsable Radiologie** (`responsable_radiologie`, accueil `dash-responsable-radiologie`, poste d'organigramme `RR`) et celui du **Responsable Assurance** (`responsable_assurance`, accueil `dash-responsable-assurance`, poste `RA`), en PDF à plat dans `docs/manuels/`. Ces deux rôles existent déjà. **Aucun rôle « Agent Radiologie » ni « Agent Assurance » n'est créé** (correction du 24/11/2026 dans `docs/prd/DECISIONS-2026-11-21.md`) : ce chantier n'ajoute aucun rôle, aucun droit, aucun geste.

## Ce qui est livré

| Manuel | Fichier (à plat et dans `profils/`) | Pages |
|---|---|---|
| Responsable Radiologie | `Manuel-Responsable-Radiologie-SIGH-CBG.pdf` | 37 |
| Responsable Assurance | `Manuel-Responsable-Assurance-SIGH-CBG.pdf` | 42 |

- Les deux profils sont ajoutés à `docs/manuels/profils.json` (ids `radiologie` et `assurance`) ; le texte propre est dans `docs/manuels/src/profils/radiologie/profil.html` et `docs/manuels/src/profils/assurance/profil.html`. Aucun identifiant de rôle n'est écrit dans le générateur.
- Les droits, écrans et gestes sont **lus** de `packages/rbac/data/rbac.json`, du manifeste et de `references.json` : le tableau « Vos écrans » (61 écrans pour la radiologie dont 17 en saisie ; 34 pour l'assurance dont 18 en saisie) et le tableau des gestes réservés sont engendrés.
- Captures **réelles** de chaque profil (rôle du profil, jeu de démonstration) : `SIGH_PROFILS=radiologie,assurance` avec `apps/poste/test/capture_manuel_test.dart`, 66 fichiers dans `docs/manuels/src/profils/captures/` (`radiologie--*`, `assurance--*`). `plan-captures.json` a été régénéré pour tous les profils (ajouts seulement).
- Page de garde **neutre** (`--neutre`), jamais la couverture réelle. Contrôles du générateur passés : aucune page blanche, aucune image manquante, polices de la page de garde à 12 pt au moins, sommaire complet.
- Le **Guide général simplifié** est régénéré (34 à 36 pages, plafond 100) parce qu'il reprend la journée type de chaque métier : deux pages métier s'y ajoutent. Les autres PDF ne sont pas régénérés.
- `docs/manuels/LISEZ-MOI.md`, `docs/manuels/profils/LISEZ-MOI.md` (engendré), `docs/manuels/pages.json` et les commentaires de `generer-tous.mjs` passent à 16 manuels.

## Contenu

- **Radiologie** : journée type ; poste d'imagerie ; examen, compte rendu et rendu au prescripteur (section reprise du manuel complet) ; cas du « Saisir le CR » verrouillé ; tableaux par modalité (échographie, radiographie, mammographie, scanner, IRM) ; galerie des clichés ; statistiques et catalogue de l'imagerie (lecture, geste « Valider le catalogue de l'imagerie ») ; notifications du poste d'imagerie ; lecture du dossier patient ; besoins ; ce que le profil ne peut pas faire (pas de « Nouvelle demande », pas de prescription, pas de caisse) ; messages rencontrés ; aide-mémoire.
- **Assurance** : journée type ; tableau de bord ; contrôle de la carte et mise à jour de la couverture ; compagnies, conventions et garanties ; prises en charge ; relevé, facture mensuelle, facture mère et enregistrement du règlement d'une compagnie ; créances par ancienneté ; relances ; répertoire des patients et factures en lecture ; besoins ; ce que le profil ne peut pas faire ; messages rencontrés ; aide-mémoire.

## Manques constatés (non décrits dans les manuels)

- **Assurance : pas d'écran « Factures à un tiers »** (tiers payeur, règlements reçus, lettrage). Il est réservé au geste `emettre_facture_tiers` (défaut : administrateur, caissier, DAF, comptable), que le Responsable Assurance n'a pas. De même la commande « Émettre la facture à l'entreprise » (onglet Factures à une entreprise de la facture mère) est absente pour lui, l'onglet se consulte. Si la Direction veut que le Responsable Assurance émette les factures à un tiers payeur, c'est une décision de droits (matrice et gestes), pas de documentation.
- **Assurance : aucun accès à la caisse ni à la comptabilité** : les règlements de compagnies qu'il enregistre sur la facture mère produisent des écritures en brouillon, validées par le comptable.
- **Radiologie : l'écran de saisie du compte rendu (`m2-imagerie-cr`) n'a pas de capture dédiée** : ouvert à froid il renvoie au tableau (l'en-tête est tenu en mémoire) ; la saisie est illustrée par la capture des demandes d'imagerie.
- **Radiologie : tarifs de l'imagerie** : les examens sans tarif sont refusés en les nommant (voir `ECARTS-MAQUETTE.md`, E109) ; les manuels le disent sans donner de prix.
- La galerie ne lit pas les formats d'origine des appareils (ni DICOM ni archivage d'images médicales), comme la maquette.

## Vérifications

`node tools/baguidi/controle-identite.mjs` : 0. Aucune mention RG-xx, SAGE ou « décision de la Direction du JJ/MM » dans les deux PDF (contrôle sur le texte extrait). Le fichier des plafonds de `inventaire-en-dur` n'est pas modifié.
