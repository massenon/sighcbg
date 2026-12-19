# Sigles uniques et son de test (23/11/2026)

Demandes de la Direction du 23/11/2026, branche `tr-col`.

## 1. Collisions de sigles : une seule règle, branchée partout

Question de la Direction : « comment éviter les collisions ? ». Réponse : un sigle ou un code court n'est plus jamais enregistré sans comparaison avec
l'existant, **actif et archivé** (un sigle ne se réutilise pas : la série du registre papier lui appartient, RG-14).

### La règle (domaine, `packages/domaine/lib/src/sigles/sigle_unique.dart`)

| Cas | Verdict | Effet |
|---|---|---|
| Aucun élément ne porte ce sigle | libre | enregistré tel quel |
| Même sigle (ou `SIGLE-n`) ET même nom ET même sens (direction, secteur, type… quand l'écran en a un) | **doublon** | refus nommé : code `SIGLE_DOUBLON`, motif en français courant, geste « Modifiez la fiche existante ou archivez-la. » ; rien n'est écrit, le refus est journalisé |
| Même sigle, élément différent (nom différent, ou même nom mais sens différent) | **collision** | l'enregistrement ne bloque pas ; l'utilisateur est informé (« Le sigle CMA est déjà utilisé par « … » ; ce nouvel élément recevra le sigle CMA-1 ») ; le sigle suivant libre `SIGLE-n` est attribué (n = 1, 2, 3… premier libre, archivés compris) et enregistré ; journalisé |

Comparaison normalisée : casse, accents, espaces (sigle) ; casse, accents, ponctuation et apostrophes, espaces (libellé).
Fonctions : `sigleUnique` (enregistrement), `sigleSuivantLibre`, `sigleResoudre` (collisions déjà présentes), `sigleNormalise`, `sigleLibelleNormalise`.
Aucun écran ne réécrit la règle : le branchement d'écran est `SigleUnique` + `appliquerSigleUnique` (`apps/poste/lib/kit/sigle_unique.dart`), appelé par les
deux moteurs de saisie (`CfaTableau` / `cfaSaisir`, `CrudFormulaireSigh` / `ouvrirFormulaireFiche`).

À la modification, un sigle **inchangé** n'est pas ré-examiné (les collisions déjà présentes se traitent par « Résoudre les collisions ») ; un sigle changé l'est.

### Les collisions déjà présentes (types de pièces certifiantes)

* La pastille « collision » est conservée ; le détail du type explique la collision, nomme l'autre type et propose le sigle libre suivant.
* Bouton **« Résoudre les collisions »** (écran `cfg-types-piece`), absent sans le droit d'écrire sur l'écran (jamais grisé), absent quand il n'y a plus de collision :
  confirmation (liste « ancien devient nouveau »), un journal par sigle plus un journal d'ensemble, annulable. Dans un groupe de même sigle : un type **déjà utilisé**
  par une pièce délivrée (archivée comprise) garde son sigle ; s'il n'y en a aucun, le premier garde le sien ; les autres reçoivent `SIGLE-n`. Si plusieurs types
  utilisés se partagent un sigle, on n'y touche pas et on informe. **Aucune pièce déjà délivrée n'est renumérotée.**
* Sur le jeu livré : CMA (accouchement / aptitude) et CMD (décès / genre de mort) donnent CMA-1 et CMD-1 pour les types non utilisés.
* Le geste n'est pas un nouveau « geste réservé » de la matrice (cela aurait modifié la source engendrée des droits) : il suit le droit d'écrire de l'écran, comme
  « Nouveau type de pièce ». À arbitrer par la Direction si elle veut un geste distinct.

### Écrans traités

| Écran | Champ comparé | Nom comparé | Sens |
|---|---|---|---|
| Types de pièces certifiantes (`cfg-types-piece`) | `sigle` | `libelle` | `direction` |
| Natures de facture (`cfg-natures-facture`) | `code` (saisi ou attribué par défaut) | `libelle` | `secteur` |
| Secteurs de la clinique (`cfg-organisation`) | `code` (saisi ou attribué par défaut) | `libelle` | — |
| Centres d'analyse (`cfg-centres`) | `code` (saisi ou attribué par défaut) | `libelle` | `type` |
| Compagnies d'assurance (M9) | `code` | `nom` | — |
| Fournisseurs (M7) | `code` | `nom` | — |

### Écrans laissés, avec la raison

* Types de versement (`cfa_versements`) : le code est un identifiant technique (minuscules, `_`), non modifiable, déjà refusé en doublon « archivé compris » ; un suffixe `-n` n'y est pas valide.
* Modalités de versement, opérateurs GSM, situations AIB (`cpd_aib`), rôles : identifiant ou libellé unique déjà refusé par l'écran avec son message ; pas de sigle court à suffixer.
* Codes de tarifs et de prestations (`cft_tarifs`), catalogue d'examens (`cat_catalogue`), imagerie (`cfa_imagerie`), variables de laboratoire : codes du référentiel tarifaire officiel, alignés entre écrans et jamais renumérotés ; les doublons de prix ont déjà leur arbitrage (`qual_arbitrages`).
* Code article (`stock_produits`) : clé de rapprochement avec la valorisation externe ; l'écran le valide déjà.
* Préfixes de numérotation (`cfb_numerotation`), sigle de la clinique (`cfa_identite`), code d'appairage (`cfg_pair`), code de lettrage (`cpc_cloture`), code immuable des vues (`pta_vues`), journaux comptables (`cpa_journaux`, plan fixe) : ce ne sont pas des sigles d'éléments saisis à unicité renumérotable (identité, séries, clés techniques).
* Spécialités, services, familles, banques : n'ont pas de champ sigle saisi à l'écran (rien à brancher).

### Tests

* Domaine : `packages/domaine/test/sigle_unique_test.dart` (doublon, collision, sens différent, suffixes consécutifs, archivés compris, doublon sous sigle suffixé, normalisation, modification, résolution).
* Écran : `apps/poste/test/cfg_sigles_test.dart` (information à l'enregistrement et CMA-1, CMA-2 avec un archivé, doublon refusé et nommé, « Résoudre les collisions », type utilisé conservé, droits).

## 2. Son de test sans son

### Cause trouvée

Le test de la sonorisation lançait PowerShell en `ProcessStartMode.detached` et **rendait `true` dès le lancement**, sans jamais attendre la lecture ni lire le code
retour : « Son de test émis » s'affichait donc que le son soit joué ou non. Toute erreur (fichier WAV absent ou tronqué, `SoundPlayer` en échec, périphérique
indisponible) était invisible. Reproduit ici : le même `SoundPlayer` lancé depuis Dart avec un fichier absent rend le code 1 (« Please be sure a sound file exists »),
alors que l'ancien code aurait annoncé le succès.
Lecture directe de `C:\Windows\Media\Windows Notify.wav` et du WAV du poste par `SoundPlayer` : code 0 sur ce poste (le WAV est engendré par le poste, il ne dépend pas
du thème « Aucun son », contrairement à `SystemSounds`).

### Correction (`apps/poste/lib/modules/cfg/cfb_notifications.dart`)

* `CfbAudio.jouerDetail` : écrit le WAV s'il manque ou si sa taille diffère, lance PowerShell **sans** mode détaché (`$ErrorActionPreference='Stop'`, `SoundPlayer.PlaySync`), attend la fin avec un **délai maximal** (`delaiMax`, 20 s, processus tué au-delà), lit le **code retour** ; asynchrone, l'interface n'est pas bloquée.
* Succès (code 0) : « Son de test émis. Aucune alerte n'a été créée… ». Sinon refus : « Le son n'a pas pu être joué sur ce poste (raison courte) : vérifiez le volume et le périphérique de sortie de Windows. » (code `SON_NON_JOUE`, constante `CfbAudio.codeRefus`).
* Le lanceur de processus (`CfbAudio.lanceur`) est injectable ; `jouer` (alertes réelles) passe par la même fonction.
* Tests : `apps/poste/test/cfg_son_test.dart` (faux lanceur : code 0, code 1, délai dépassé, canal indisponible) et une lecture **réelle** (`SIGH_SON_REEL=1`) : simple et grave rendent succès en 4,9 s au total sur le poste de développement.

### Limite

Un code retour 0 prouve que Windows a accepté et joué le flux ; il ne prouve pas que le haut-parleur est branché ou le volume audible (le périphérique de sortie
peut être muet). Si l'utilisateur n'entend rien malgré « émis », vérifier le volume et le périphérique de sortie par défaut de Windows.
