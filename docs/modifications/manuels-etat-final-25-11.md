# Manuels PDF à l'état final de la branche (25/11/2026)

Source : `docs/prd/DECISIONS-2026-11-21.md`, sections « Demandes du 25/11/2026 » (mentions NS, KPI, manuels : « mettre à jour `Manuel-administrateur-SIGH-CBG.pdf` et `Manuel-utilisateur-SIGH-CBG.pdf` à l'état final », aucune mention « (NS xxx) », légendes de figure à revoir) et règles déjà posées (pages de garde en 12 pt au moins, aucun RG-xx, SAGE ni « décision de la Direction du JJ/MM » dans le texte). Branche `tr-t67`, arbre contenant tous les lots fusionnés (demande d'accès, console de la mère et ses routes, pont du relais, remplacement de la mère, code d'appairage affiché, tableau d'appairage réduit, rôle RH, boîtier en USB, Responsable Assurance, éditeur riche, KPI alignés, mentions NS retirées).

## 1. Captures refaites

Chaque mécanisme a écrit dans un dossier temporaire ; seules les captures dont l'image (pixels, après compaction en palette) ou les repères ont changé sont reprises.

| Mécanisme | Résultat |
|---|---|
| `capture_manuel_mere_test.dart` (chapitre « Poste mère et installation ») | 105 changées, 15 identiques, 5 nouvelles (`mere-121` et `-122` « Demandes d'accès », `mere-123` à `-125` « Remplacer la mère ») |
| `capture_manuel_config_test.dart` (configuration clinique) | 195 changées, 9 identiques, 1 nouvelle (`cfg-205`, « Modifier » d'un type de pièce certifiante avec l'éditeur riche, rôle Direction) |
| `capture_manuel_test.dart` (manuel utilisateur) | 156 changées, 3 identiques |
| `generer-profils.mjs --plan` puis `SIGH_PROFILS=1 capture_manuel_test.dart` | plan régénéré, 214 captures refaites avec le rôle de chaque profil |
| `capture_catalogue_test.dart` puis `generer-catalogue.mjs` | 425 écrans, 425 capturés (dont « Demandes d'accès », nouveau) |

Corrections du mécanisme : les fenêtres d'appairage exigent désormais l'« Utilisateur système » ; sans lui, « Générer le code » ne faisait rien et les captures `mere-60` et `mere-63` montraient encore le formulaire. Le test choisit un compte : la fenêtre « Code d'appairage » (code, validité, Copier, Imprimer, Fermer) est capturée. Les scénarios ajoutés le sont en fin de fichier ou de liste : aucun numéro existant ne bouge.

**cfg-53 et cfg-76** : elles montrent la fenêtre « Fixer le prix » d'un type de pièce et le tableau des tarifs de consultation, pas l'éditeur riche. La fiche du type avec l'éditeur riche est la nouvelle `cfg-205`. Le texte en vigueur du type y est vide : le jeu de démonstration n'en porte pas.

## 2. Sources HTML corrigées

- **Appairage** : l'émission décrit la fenêtre « Code d'appairage », qui reste affichée jusqu'à « Fermer », avec Copier, Imprimer et Fermer, et « Réémettre un code » quand la fenêtre se ferme sans lecture. Le champ « Utilisateur système » (obligatoire) et « Poste partagé » sont décrits. Le tableau d'appairage a sept colonnes par défaut (appareil, type, utilisateur système, profil et fonction, état, dernier échange, retard) ; les autres colonnes s'ajoutent par le bouton « Colonnes ». La révocation demande un motif.
- **Remplacer la mère** : procédure pas à pas, deux captures (refus `mere_deja_active` d'une mère silencieuse, confirmation par le nom recopié).
- **Demandes d'accès** : deux captures (liste avec provenance relais ou réseau local, fenêtre « Approuver ») ; la relance de l'agent est décrite (manuel utilisateur).
- **Textes retirés** : plus de « Horloge à vérifier », de « RG-xx » ni de « décision de la Direction du … » dans les sources des manuels administrateur et RH. Le catalogue ne dit plus « n'existe que sur le poste mère » ni « aucun compte partagé », et ses descriptions sont nettoyées (RG-xx, NS, décision datée, SAGE). Le manuel utilisateur ne reprend plus les deux textes retirés de « Rejoindre une clinique ».
- **Captures du journal, des plages et des lots** : les légendes « antérieure aux routes du 24/11, à régénérer » sont remplacées, car ces écrans lisent maintenant la mère.
- **Recadrages** : les fenêtres agrandies ne sont plus coupées (appairage, révocation, « Fixer le prix », tarifs, « Nouvel agent », code de reprise). Les cibles disparues de l'écran ont été retirées : raccourci « Mon service » d'Admissions, champ salaire hors du cadre, bouton « Confirmer » absent pour l'administrateur.
- **Légendes** : treize légendes de plus de deux lignes (administrateur 4, utilisateur 9) sont raccourcies ; la suite passe dans un paragraphe sous la figure. Le titre C.19 est raccourci pour que son numéro de page soit lu au sommaire.

## 3. Contrôles

- `tools/manuel/controle-textes-interdits.mjs` (nouveau, branché sur le contrôle final de `generer-tous.mjs`) lit le texte extrait de chaque PDF et échoue si l'un de ces textes y figure : « NS 131 », « NS 132 », « (NS », « RG- », « SAGE », « décision de la Direction du », « Horloge à vérifier », « Ce module n'existe que sur le poste mère », « Aucun compte partagé », les cinq textes d'aide d'appairage, les deux textes de « Rejoindre une clinique ». Les anciens PDF échouaient (administrateur, utilisateur, RH, Direction, Comptable) ; les 30 PDF régénérés (16 à plat et 14 dans `profils/`) passent.
- `generer.mjs` nomme maintenant chaque légende de plus de deux lignes, et `CHROMIUM_EXE` désigne un Chromium quand celui de Playwright manque. Résultat : 0 légende de plus de deux lignes, administrateur (400 mesurées) et utilisateur (604).
- Contrôle final : 16 PDF présents, aucune page blanche, aucune image manquante, guide général à 36 pages (plafond 100). `controle-manuel.mjs` (manuel administrateur) : OK.
- Pages de garde (PyMuPDF, page 1 des 16 PDF) : police minimale de 12,0 pt, couverture neutre partout.
- `controle-identite` : 0. `inventaire-en-dur --cliquet` (A à H) : conforme, plafonds inchangés.

## 4. Pages

Administrateur 697, utilisateur 641, Comptable 55, Gestionnaire de stock 36, RH 63, Direction 55, Accueil 36, Caisse-Pharmacie 58, Laboratoire 27, Médecin 42, Sage-femme 34, Infirmier 36, Administration 40, Responsable Radiologie 37, Responsable Assurance 45, guide général 36.

## Limites

- **Non refaites** : les 50 captures du relais web (`relais-*`, `tools/manuel/capturer-relais.mjs`, relais jetable sur un port à part, non lancé) et les captures du téléphone (`m01` à `m…`, tests de capture de `apps/mobile`).
- Les captures de la mère restent celles d'un poste de démonstration (sources simulées). Le journal, les plages et les lots y sont vides.
- La capture `161` (fiche aux valeurs d'attente) ne montre plus le bouton « Confirmer » sous le rôle administrateur du jeu, alors que le texte décrit ce geste.
- Suite complète du poste non lancée. Seuls les tests de capture ont été exécutés, un à la fois.
