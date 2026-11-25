# Manuels PDF de SIGH-CBG (à plat)

Les 17 manuels sont dans ce dossier. Ils sont engendrés avec la page de garde **neutre** (aucune coordonnée personnelle : « Éditeur : voir l'écran Contactez l'éditeur du logiciel »). Les 14 manuels par profil et le guide général sont aussi dans `profils/` (même fichier, copié à plat par le générateur : une seule génération, aucun doublon de source).

| Manuel | Pour qui | Pages | Fichier |
|---|---|---|---|
| Administrateur | Installer, configurer, surveiller (poste mère, postes, configuration, relais web) | 697 | `Manuel-administrateur-SIGH-CBG.pdf` |
| Utilisateur (complet) | Tous les écrans et gestes du poste | 641 | `Manuel-utilisateur-SIGH-CBG.pdf` |
| Comptable | Comptabilité, facturation, assurances, paie | 55 | `Manuel-Comptable-SIGH-CBG.pdf` |
| Gestionnaire de stock | Pharmacie, stocks, achats | 36 | `Manuel-Gestionnaire-de-stock-SIGH-CBG.pdf` |
| Ressources humaines | Personnel, planning, affectations, rémunération, statistiques RH | 63 | `Manuel-RH-SIGH-CBG.pdf` |
| Direction | Pilotage, configuration, RH, hospitalisation, comptabilité | 55 | `Manuel-Direction-SIGH-CBG.pdf` |
| Accueil | Réception, patients, rendez-vous | 36 | `Manuel-Accueil-SIGH-CBG.pdf` |
| Caisse-Pharmacie | Caisse, dispensation, MECeF | 58 | `Manuel-Caisse-Pharmacie-SIGH-CBG.pdf` |
| Laborantin et biologiste | Laboratoire | 27 | `Manuel-Laboratoire-SIGH-CBG.pdf` |
| Médecin | Consultations, hospitalisation, maternité | 42 | `Manuel-Medecin-SIGH-CBG.pdf` |
| Sage-femme | Maternité, suivi, accouchements | 34 | `Manuel-Sage-femme-SIGH-CBG.pdf` |
| Infirmier | Soins, hospitalisation | 36 | `Manuel-Infirmier-SIGH-CBG.pdf` |
| Administration | Courriers, plan annuel, documents | 40 | `Manuel-Administration-SIGH-CBG.pdf` |
| Responsable Radiologie | Poste d'imagerie, comptes rendus, galerie des clichés | 37 | `Manuel-Responsable-Radiologie-SIGH-CBG.pdf` |
| Responsable Assurance | Cartes, prises en charge, factures assureur, créances, relances | 45 | `Manuel-Responsable-Assurance-SIGH-CBG.pdf` |
| Responsable Bloc Opératoire | Programmation du bloc, dossier opératoire, check-listes, consentement éclairé | 41 | `Manuel-Responsable-Bloc-Operatoire-SIGH-CBG.pdf` |
| **Guide général simplifié** | L'agent qui découvre le logiciel (100 pages au plus) | 36 | `Guide-general-simplifie-SIGH-CBG.pdf` |

Le détail par profil (rôles, écrans principaux) est dans `profils/LISEZ-MOI.md` ; les pages courantes sont écrites par le générateur dans `pages.json`.

## Régénérer

```bash
node docs/manuels/generer-tous.mjs --neutre     # les 17 manuels à plat, page de garde neutre
node docs/manuels/generer-tous.mjs --controle   # ne génère rien : contrôle final des PDF présents
node docs/manuels/generer-tous.mjs --livraison  # écrit dans livraison/manuels/ (dossier ignoré par git)
```

Prérequis : Node avec Playwright 1.50.x et son Chromium (sinon `NODE_PATH` vers une installation, et `CHROMIUM_EXE` vers un `chrome.exe` si le Chromium de Playwright manque), `pdftotext` (Poppler) dans le `PATH`, `TZ=UTC`. Un manuel seul : `node docs/manuels/generer.mjs [--neutre] <dossier-source> <pdf>` ; les profils : `node docs/manuels/generer-profils.mjs [--neutre] [profil…]`.

Le **contrôle final** (fin de `generer-tous.mjs`) vérifie pour les 17 PDF : présent, nombre de pages, aucune page blanche, aucune capture ou image absente des sources, guide général de 100 pages au plus, **aucun texte interdit** dans le texte extrait (`tools/manuel/controle-textes-interdits.mjs` : « NS 131 », « NS 132 », « (NS », « RG- », « SAGE », « décision de la Direction du », « Horloge à vérifier », les bandeaux et textes d'aide retirés des écrans) ; le code de sortie est 1 au moindre manquement. Le contrôle seul : `node tools/manuel/controle-textes-interdits.mjs [pdf…]`. À la génération, un élément plus large que la page est nommé (« ATTENTION largeur ») : il ferait réduire tout le manuel ; une légende de figure de plus de deux lignes est nommée aussi (« ATTENTION légendes de plus de deux lignes »).

## Page de garde de livraison (avec l'éditeur et la maîtrise d'œuvre)

La page de garde porte l'éditeur, l'éditeur additionnel, la maîtrise d'œuvre et la version, lus d'un fichier **hors du dépôt** (le dépôt est public) :

1. Copier `couverture.exemple.json` (valeurs fictives) vers `~/.sigh-cbg/couverture.json` (sous Windows `C:\Users\<utilisateur>\.sigh-cbg\couverture.json`) et y mettre les vraies valeurs ; ou désigner le fichier par la variable `SIGH_COUVERTURE`.
2. Générer **sans** `--neutre` et **avec** `--livraison` : `node docs/manuels/generer-tous.mjs --livraison`. Les PDF à couverture réelle sont écrits dans `livraison/manuels/`, jamais dans ce dossier versionné.
3. Sans fichier, ou avec `--neutre`, la couverture est neutre et la console le dit.

Détails : `docs/modifications/manuels-couverture-livraison-24-11.md`, `docs/modifications/rh-etapes-circuit-et-manuels-a-plat-24-11.md` et `docs/modifications/manuels-etat-final-25-11.md` (état final du 25/11/2026). Les pages de garde utilisent des polices de 12 pt au moins (pied de page compris).
