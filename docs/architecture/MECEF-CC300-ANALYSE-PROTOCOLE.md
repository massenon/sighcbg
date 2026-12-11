# Boîtier MECeF ELTRADE CC300 : analyse du protocole et état de l'intégration

Établi le 04/12/2026 à partir des documents reçus de la Direction et de recherches sur le web. Ce document dit ce qui est **prouvé**, ce qui est **proposé** et ce qui se **contredit**. Il ne remplace pas le manuel d'intégration du fabricant, que nous n'avons pas.

Statuts : **DOCUMENTÉ** (une source écrite le porte, citée), **PROPOSÉ** (aucune source fiable, à valider par une personne nommée), **ÉCART** (deux sources se contredisent : conservé, non corrigé).

## 1. Conclusion

- La liaison physique est établie : sur le PC de la Direction, le boîtier apparaît en **COM5** (pilote Windows standard `usbser.sys`). Le test de liaison du poste répond « Port présent, boîtier non interrogé (BOITIER_PROTOCOLE_NON_DOCUMENTE) ».
- Le logiciel **n'envoie rien** au boîtier. C'est voulu : aucune source officielle ne donne le jeu de commandes du CC300, et une trame erronée pourrait être prise pour une vraie vente certifiée.
- **Aucun document reçu ne décrit le protocole du CC300 lui-même.** Les documents décrivent soit les imprimantes fiscales ELTRADE (autre jeu de commandes), soit le CC300 à l'extérieur (ports, réglages), soit un driver communautaire non officiel. Les trois s'accordent sur le cadre de la trame, mais **se contredisent sur les commandes, les formats de données et les codes de paiement** (§5).
- La seule preuve possible est un échange réel avec le boîtier, en lecture seule (§7), puis l'obtention du document officiel (§8).

## 2. Sources et autorité

| Réf. | Source | Nature | Autorité | Lue ? |
|---|---|---|---|---|
| S1 | Manuel d'utilisation ELTRADE CC300, Rev. 1.0.1 du 25/05/2025 (12 p.) et captures de la version 02/10/2019 | Fabricant, manuel d'utilisateur | Élevée pour les ports, le matériel, les codes d'erreur, les types de facture | Oui (PDF `f969caa4…` et captures) |
| S2 | « ELTRADE Communication Protocol », ver. 1.3.2 (28 p.) | Fabricant, protocole des **imprimantes fiscales** (FP) | Élevée pour le cadre de trame et le FP ; **ne mentionne ni le CC300, ni le MCF, ni la DGI** | Oui (PDF `1665b2e8…`) |
| S3 | Dépôt `issotina/eltrade-cc300-driver` (Go, v0.1.3) | Code communautaire, non officiel, jamais vérifié ici sur un boîtier | Indicative ; défauts connus (§6) | Oui (code lu par un agent) |
| S4 | Swagger e-MCF de la DGI (`developper.impots.bj/sygmef-emcf`), v1.0 | DGI, **API HTTP de la plateforme e-MECeF** | Élevée, mais c'est une autre voie que le port série | Oui (JSON reçu) |
| S5 | Guide de facturation normalisée, DGI, avril 2022 (24 p.), lu deux fois : texte extrait du PDF, puis les 20 captures remises par la Direction (`guide-facture-benin/`) | DGI | Élevée ; **l'annexe « UF ELTRADE » n'est pas dans ce guide** (renvoi seul, §3.2) | Oui |
| S6 | SangoCompta (facturation électronique, TVA, déclarations, Bénin) | Éditeur de logiciel, secondaire | Faible : contredit ou précise sans citer le texte officiel | Oui |
| S7 | Texte « Étape 1 à 5 » et textes sur le protocole série, le tiers-payant et le pilote Flutter, collés par la Direction | Origine non citée (type assistant), aucun renvoi à un document | **Aucune** tant qu'il n'est pas recoupé ; voir §5 | Oui |
| S9 | Texte du 04/12/2026 « Protocole MCF–SFE v2 » (commandes C1, C3, C0, 31, 36, 33, 35, 38) et classe Dart associée, collés par la Direction ; il cite un PDF « Mise à jour et homologation des SFE » (pages 30 à 32) | Origine non citée ; **le PDF cité est introuvable** (deux recherches, 04/12/2026) | **Aucune** tant qu'il n'est pas recoupé ; voir E-12 à E-16 | Oui |
| S8 | `MECeF_MCF_SFE_Protocole_v2.pdf` (cité dans le code de S3), annexe « UF ELTRADE » du guide DGI | Probablement officiels | Probablement la source de vérité | **Non lus, non disponibles** |

## 3. Ce qui est DOCUMENTÉ

### 3.1 Le matériel et la liaison (S1)

- DOC-01. Le CC300 est un module de contrôle de facturation (MCF) sans imprimante : il reçoit la commande du logiciel de caisse (SFE), génère les éléments de sécurité, enregistre la transaction et la transmet à la DGI par réseau mobile 4G.
- DOC-02. Port A (micro-USB et/ou RS232 sur mini-USB) : communication avec le SFE, vu comme un **port COM virtuel**. Réglages fixés : **115 200 bauds, 8 bits, 1 bit d'arrêt, aucune parité**. Port B : carte micro-SD pour l'audit local, données chiffrées.
- DOC-03. Procédure : le MCF reçoit la commande, vérifie l'avoir s'il y a lieu, renvoie la réponse, génère les éléments de sécurité et écrit la transaction en mémoire.
- DOC-04. Éléments de sécurité : signature de 24 caractères alphanumériques en 6 groupes, identifiant de facture, numéro de série unique du boîtier (NIM), compteur, date et heure, QR code (NIM, signature, date et heure, IFU).
- DOC-05. Types de facture : FV vente, FA avoir, CV et CA copies, EV et EA exportation, EC et ER copies d'exportation. Compteur au format `(CPIT)/(FDOC) ITL` : CPIT par type de facture, FDOC nombre total de transactions, ITL étiquette du type.
- DOC-06. Contenu d'une facture : IFU, raison sociale, adresse, téléphone du contribuable ; IFU, nom, téléphone du client ; nom du vendeur ; quantité, prix unitaire et désignation des articles ; total, total hors taxe, taxes ; mode de paiement ; NIM et compteurs.
- DOC-07. Voyants et codes d'erreur (S1) : voyant rouge allumé = MCF planté (bouton reset à l'arrière) ; erreurs 129 à 225 (module GSM, serveur, socket, carte SIM).

### 3.2 Les règles de facturation normalisée (S5, S4)

- DOC-08. Une clinique facture la consultation et les soins médicaux en **groupe de taxation A**, paiement en espèces (guide DGI 2022, §3.4.1, p. 12).
- DOC-09. Les modalités propres aux unités ELTRADE sont renvoyées à « l'annexe UF ELTRADE » (§3.2 du guide), **absente du PDF reçu**.
- DOC-10. L'API e-MCF de la plateforme (S4) expose : `GET /api/info/status`, `taxGroups`, `invoiceTypes`, `paymentTypes` ; `POST /api/invoice` (demande), `PUT /api/invoice/{uid}/confirm` (confirmation, qui renvoie `codeMECeFDGI`, `qrCode`, `counters`, `nim`, `dateTime`), `PUT …/cancel`. Groupes de taxe A à F, groupes AIB A et B. Authentification par jeton (Bearer) propre à l'IFU. Modes de paiement de l'API : ESPECES, VIREMENT, CARTEBANCAIRE, MOBILEMONEY, CHEQUES, CREDIT, AUTRE. Une facture d'avoir porte une `reference`.
- DOC-11. Les taux ne figurent pas dans le Swagger (entiers sans description) : ils se lisent sur l'appareil ou la plateforme (`taxGroups`).

### 3.3 Le cadre de trame série (S2 et S3 concordent)

- DOC-12. Échange maître/esclave, un seul message en cours : le logiciel envoie, le boîtier répond ; le logiciel attend la réponse avant d'envoyer la suivante.
- DOC-13. Trame logiciel vers boîtier : `<01><LEN><SEQ><CMD><DATA><05><BCC><03>`. Réponse : `<01><LEN><SEQ><CMD><DATA><04><STATUS 6 octets><05><BCC><03>`.
- DOC-14. `LEN` = nombre d'octets de `LEN` à `05` inclus, plus 0x20, c'est-à-dire **0x24 + longueur de DATA** (S2 et S3 concordent). Le boîtier recopie `SEQ` et `CMD`.
- DOC-15. `BCC` : somme des octets de `LEN` à `05` inclus (16 bits), écrite en 4 caractères dont chacun est un quartet **plus 0x30** (S2 : 0x1AE3 s'écrit 31 3A 3E 33). Exemple calculé : état sans données, `SEQ` 0x20 : `01 24 20 C1 05 30 31 30 3A 03` (S3, recoupé par calcul).
- DOC-16. Octets hors trame : `NAK` 0x15 (somme ou forme erronée : renvoyer avec le même `SEQ`), `SYN` 0x16 (traitement long : attendre, toutes les 60 ms). Délais (S2) : réponse sous 60 ms ; **le logiciel attend 500 ms**, puis retransmet à l'identique (même `SEQ`, même commande) ; après plusieurs échecs, il signale l'absence de liaison. Un message reçu avec le même `SEQ` que le précédent n'est pas réexécuté : le boîtier répète sa dernière réponse.
- DOC-17. Octets d'état (S2, 6 octets, bit 7 toujours à 1). Octet 0 : bit 0 erreur de syntaxe, bit 1 code de commande invalide, bit 5 erreur générale. Octet 1 : bit 1 commande impossible dans le mode fiscal courant, bit 0 débordement. Octet 2 : bit 3 ticket fiscal ouvert, bit 0 plus de papier (sans objet pour un MCF). Octets 4 et 5 : mémoire fiscale. Une commande inexistante renvoie une réponse sans données avec le bit correspondant.
- DOC-18. Caractères de contrôle (code < 0x20) dans les données : à faire précéder de 0x10 avec 0x40 ajouté (S2).

### 3.4 Ce que le guide DGI de 2022 établit en plus (S5, lu en entier)

- DOC-19. **Groupes de taxation** (guide §2.3, p. 9 et 10) : **A** exonéré (opération non soumise à la TVA d'une entreprise assujettie, art. 229 du CGI, TVA non facturée) ; **B** taxable, TVA facturée à **18 %** (art. 224 et 225) ; **C** exportation, TVA à 0 % (art. 230) ; **D** régime d'exception, TVA à 18 % payée par crédit d'impôt (art. 231) ; **E** régime TPS (art. 178), TVA non facturée, sauf facture adressée à une structure de l'État avec retenue à la source de 100 %, où le groupe B s'emploie ; **F** réservé, TVA et autres taxes (taxe de séjour, art. 291 à 293 ; contribution sur les communications électroniques, art. 273). Ceci confirme le tableau remis par la Direction (A à F) et réduit E-10 : il reste à dire **quel acte va dans quel groupe** (E-11).
- DOC-20. **Obligations du contribuable** (arrêté n° 711 du 05/03/2018, guide §1.4) : installer la MECeF en lieu visible des clients ; émettre une facture normalisée **pour chaque transaction, même si le client la refuse** ; donner accès aux agents ; maintenance à ses frais ; signaler tout dysfonctionnement à la DGI et au fournisseur pour une solution de remplacement ; désactivation dans les **7 jours ouvrables** en cas de fermeture, l'appareil désactivé étant **conservé 10 ans** ; abonnement Internet permanent et transmission permanente des données.
- DOC-21. **Réductions** (§2.2) : rabais, remise, ristourne (réductions commerciales, calculées en cascade sur le prix brut) et escompte (réduction financière, calculée sur le prix net).
- DOC-22. **Contenu d'une facture normalisée** (§1.3) : numéro d'ordre et date ; nom, IFU et adresse du vendeur ; nom, adresse et IFU de l'acheteur ; quantité, dénomination, prix unitaire et global ; montant TVA comprise ; NIM ; signature et code électronique.
- DOC-23. **Modèle de ticket d'une clinique** (§3.4.1, p. 12) : IFU de l'acheteur, nom, adresses 1 et 2, téléphone ; « FACTURE N° » ; objet ; lignes `libellé [A-EX]` avec quantité et prix ; `TOTAL EXONERES [A]` ; mode de paiement (« ESPECES ») ; « NBR d'articles » ; `CODE MECeF/DGI` (24 caractères en 6 groupes de 4 séparés par des tirets) ; NIM (10 caractères) ; compteurs (`218/302 FV`) ; heure ; QR code. Pour les groupes taxables, le ticket ajoute `H.T. [B]` et `TVA [B] 18%`. D'autres exemples (§3.4.2 à 3.4.6) montrent les règlements « chèques » et « vente à terme ».
- DOC-24. **Rapports** (§3.5) : Z (clôture quotidienne obligatoire, manuelle ou automatique toutes les 24 heures), X (situation provisoire de la journée), A (ventes par article sur une période : quantité, prix moyen, quantité remboursée, réduction commerciale, chiffre d'affaires), Journal (chronologique, par date ou par numéro, factures et rapports réédités).

## 4. Ce que dit le driver S3 sur le CC300 (INDICATIF, jamais vérifié ici)

- IND-01. Identifiant USB du boîtier : VID 03EB, PID 6119.
- IND-02. Commandes propres au CC300 : `C1` état (NIM, IFU, date `AAAAMMJJhhmmss`, compteurs, taux A à D), `C2` état de la liaison serveur (documents envoyés, documents en mémoire, dernière connexion), `2B` avec `I0` à `I5` infos du contribuable, `C0` ouverture de facture, `31` ajout d'article, `35` paiement, `38` clôture avec renvoi du QR (`F;NIM;signature;compteur;date`).
- IND-03. Données de `C0` : vendeur, nom du vendeur, IFU, taux A à D, type de facture, référence d'avoir, IFU et nom de l'acheteur, AIB. Données de `31` : libellé, tabulation, groupe de taxe, prix, `*` quantité, taxe spécifique, prix d'origine. Données de `35` : mode de paiement et montant (modes `V C M D E A`).
- IND-04. Le driver sert l'ensemble en HTTP local sur le port 38917 (`/check`, `/info`, `/bill`).

## 5. ÉCARTS conservés entre les sources

| # | Point | Ce que dit chaque source | Qui tranche |
|---|---|---|---|
| E-01 | **Commande d'ouverture de facture** | S2 (protocole des imprimantes) : la commande 0x30 est citée mais **aucune spécification n'en est donnée** ; la commande décrite est 0x90 (`OperName,UNP[,Type…]`). S3 (CC300) : `C0`. S7 : `0x30` avec `1,0000,1,FV,IFU,Nom,Réf`. Ce format de S7 **n'apparaît dans aucun document**. | Le fabricant (S8) |
| E-02 | **Codes de paiement** | S2 : `P` espèces, `N` chèque, `C` **coupons**, `D` coupons externes, `L` cartes, `M` virement. S3 : `V C M D E A`. S7 : `P` espèces, `N` chèque/carte/mobile money, `C` « crédit/tiers-payant ». **S7 est faux sur `C` d'après S2.** Une erreur ici classe mal un règlement. | Le fabricant (S8) |
| E-03 | **Réponse de clôture** | S2 (0x38) : `Allreceipt,FiscReceipt[,QRString,CS]` avec SHA-1. S3 : au moins 7 champs, QR `F;…`. S7 : NIM, compteurs, date, signature de 24 caractères, QR. | Le fabricant (S8) |
| E-04 | **Annulation d'un ticket ouvert** | S2 : commande **0x3C**. S7 : « 0x39 ou selon firmware ». Or 0x39 est l'impression des informations du client (S2). | S2 fait foi ; confirmer sur le CC300 |
| E-05 | **Lecture d'état** | S2 : 0x4A lit les options d'état, 0x4C l'état de la transaction fiscale, 0x5A le diagnostic. S3 : `C1`. S7 : 0x4A pour « la version du firmware et un ticket resté ouvert ». | Le fabricant (S8) |
| E-06 | **Plage de `LEN`** | S2 : valeurs 0x20 à 0x7F, mais données jusqu'à 213 octets (donc `LEN` > 0x7F). S3 : jusqu'à 0xFF. | Le fabricant (S8) |
| E-07 | **Plage de `SEQ`** | S2 : 0x20 à 0xFF. S3 : 0x20 à 0xFF. S7 : 0x20 à 0x7F. | Le fabricant (S8) |
| E-08 | **Séparateur des données** | S2 : virgule et/ou longueur fixe selon la commande, tabulation (0x09) pour les lignes d'articles et de paiement. S7 : « tabulation ou virgule selon la commande ». | Se règle commande par commande avec S8 |
| E-09 | **Lettres de groupe de taxe** | S2 (0x31) : lettres `А`, `Б`, `В`… (alphabet cyrillique, imprimante bulgare). CC300 (S4, S5) : `A` à `F` latins. | Le fabricant (S8) |
| E-10 | **Groupes de taxe et taux** | Texte collé de la Direction : A exonéré, B 18 %, C exportation 0 %, D régime d'exception 18 %, E TPS, F autres taxes. S6 : A exonéré, E TPS, le reste non décrit. S4 : taux non publiés. S5 : clinique en A (consultation, soins). | La DGI (annexe) et le comptable de la clinique |
| E-11 | **Valeur de S7 « actes médicaux, médicaments essentiels et analyses exonérés »** | Aucune source ne la porte (S5 ne cite que consultation et soins). | Le comptable de la clinique |
| E-12 | **Séquence de commandes MCF–SFE v2** | S9 : `C1` état, `C3` infos client, `C0` début de facture, `31` article, `36` commentaire, `33` sous-total, `35` paiement, `38` clôture ; groupes de taxation « A à S ». S3 (pilote, code lu) : `C1`, `C2`, `2B`, `C0`, `31`, `35`, `38` ; **aucun `C3`, `36` ni `33`** ; les infos du client voyagent dans `C0`. S4 et S5 : groupes **A à F**. | Le fabricant (S8) ; la DGI |
| E-13 | **Contenu de `C0`** | S9 : `opérateur,motdepasse,caisse,type,référence` (puis client dans `C3`). S3 : vendeur, nom du vendeur, IFU, taux A à D, type, référence d'avoir, IFU et nom de l'acheteur, AIB. Les deux ne se recoupent pas (E-01 élargi). | Le fabricant (S8) |
| E-14 | **Champs de la réponse de clôture** | S9 : NIM, compteurs, date, code, QR, dans cet ordre. S3 : le QR est reconstruit avec les champs 4, 6, 5, 3 de la réponse ; l'ordre n'est pas celui de S9. | Le fabricant (S8) |
| E-15 | **Annexe « UF ELTRADE »** | S9 affirme qu'elle ne concerne pas le CC300 mais les caisses autonomes (A1, A3). S5 la cite pour « les UF ELTRADE dispositif E-MECeF » sans plus. Non vérifiable ici. | La cellule MECeF de la DGI |
| E-16 | **Mode de paiement d'une vente à terme** | S5 montre « VENTE A TERME » comme ligne de règlement d'une UF ; S4 offre `CREDIT` ; S2 : `C` = coupons ; S3 : `C` sans libellé ; S9 : `C` « crédit/tiers-payant ». Aucun code n'est prouvé pour le CC300. | Le fabricant (S8) |

## 6. Problèmes de S7 (texte collé) à ne pas reproduire sans preuve

- Le code Dart proposé suppose que le CC300 comprend les commandes des imprimantes (0x30, 0x31, 0x35, 0x38) et le format d'E-01 : **non démontré**.
- Il envoie `0x35` « C » pour la part de l'assurance : c'est « coupons » selon S2 (E-02), donc **faux tel quel**.
- Il ne gère pas le cas où la dernière facture reste ouverte sans commande d'annulation correcte (E-04).
- Les règles fiscales qu'il énonce sur le tiers-payant (une facture unique à 100 %, aucune facture au paiement de l'assurance, répartition en deux règlements) **ne sont citées d'aucun texte de la DGI**. Elles s'accordent avec la doctrine du projet (facture de l'acte entier) mais restent **PROPOSÉES** jusqu'à confirmation par le comptable (voir §9).
- Le driver S3 a des défauts : le BCC de la réponse n'est pas vérifié, l'erreur de création de facture est ignorée (réponse 200 avec QR vide), les articles s'accumulent entre les appels, il ne gère pas `SYN` ni `NAK`, et l'état du `SYN` est comparé au mauvais octet. **Il ne doit pas servir de référence d'implémentation, seulement d'indice.**

Le second texte collé (S9) reprend ces défauts et en ajoute : la commande d'annulation `0x39` (E-04), le mode `C` pour le tiers-payant (E-02), un `0xC0` avec mot de passe d'opérateur dont aucune source ne parle (E-13), l'ordre des champs de réponse deviné (E-14), et un assainissement des accents « parce que le firmware attend de l'ASCII » qui n'est établi par aucune source pour le CC300 (PROPOSÉ). Cet assainissement reste utile à titre de précaution, mais il se décide après l'essai réel.

## 7. Ce que le logiciel fait aujourd'hui, et le plan de preuve

Constat dans le code (`apps/poste/lib/donnees/boitier_usb_poste.dart`, `packages/domaine/lib/src/mecef/boitier_usb.dart`) : la sonde ne fait que (1) lister les ports COM ou (2) interroger une adresse HTTP locale. Elle n'écrit rien sur un port série. Le code d'état `BOITIER_PROTOCOLE_NON_DOCUMENTE` est le bon verdict tant que S8 manque.

Plan, dans l'ordre :

1. **Sonde de lecture seule** (`tools/mecef/sonde-cc300.ps1`, ce lot) : ouvre le port en 115 200 8N1, envoie uniquement `C1` puis `C2` (états), affiche la réponse en hexadécimal et en texte, ne modifie rien dans le boîtier. À lancer **sur le PC où le boîtier est branché**. Elle valide ou infirme DOC-13 à DOC-17 et IND-02. Aucune facture n'est émise.
2. **Document officiel** (S8) : à obtenir du distributeur agréé. Sans lui, E-01 à E-09 restent ouverts.
3. **Codec de trame en Dart : FAIT le 04/12/2026** (`packages/domaine/lib/src/mecef/eltrade_trame.dart`, essais `test/mecef_eltrade_trame_test.dart`, 14 essais verts). Il construit la trame, calcule le BCC (vecteur du document ELTRADE : 0x1AE3 donne `31 3A 3E 33`), décode la réponse et ses 6 octets d'état, vérifie la somme de contrôle, lit le flux (NAK, SYN, trame par morceaux). Il ne contient **aucune commande de facturation** ni aucun format de données. Les réponses des essais sont **synthétiques** : aucune capture d'un boîtier réel n'existe. Le cadre reste à confirmer par la sonde (étape 1).
4. **Adaptateur série** avec le transport (paquet série ou accès natif Windows, à choisir) et les commandes de facturation, **uniquement** après S8 et une validation sur un boîtier de test.
5. **Homologation DGI** (batterie de tests : facture simple, multi-taux, avoir, coupure réseau). Obligatoire avant toute mise en service. Elle est faite par la clinique avec la DGI, pas par le logiciel.

Rien n'est branché sur les ventes tant que les étapes 2 et 4 ne sont pas faites : une vente reste « en attente de certification ».

## 8. Documents à demander au distributeur ELTRADE ou à la DGI

- Le protocole d'interface MCF-SFE du CC300 (version 2 ou plus récente), avec les formats de chaque commande, les codes de paiement et les codes d'erreur.
- L'annexe « UF ELTRADE » du guide de facturation normalisée.
- Un boîtier ou un simulateur de test, et le cahier de scénarios d'homologation.
- Le numéro de version du firmware du boîtier de la clinique.

## 9. Questions ouvertes

| Question | Qui tranche |
|---|---|
| ~~Quelle voie : port série direct ou driver HTTP local ?~~ **ARBITRÉ le 04/12/2026 : faire les deux.** Reste ouverte la plateforme e-MECeF (API S4, sans boîtier) comme troisième voie. | La Direction |
| Les actes, analyses, hospitalisations et médicaments sont-ils tous en groupe A ? Quels articles sont en B ? | Le comptable de la clinique, avec la DGI |
| Tiers-payant : une facture à 100 % réglée en deux règlements (patient et assurance), sans nouvelle facture au paiement de l'assurance, est-elle bien la règle de la DGI ? Quel mode de paiement code la part de l'assurance ? | La DGI ou le comptable, sur texte écrit |
| Avoir : référence à la facture d'origine, nature des motifs, délai. | La DGI (annexe) |
| Fonctionnement hors ligne du boîtier (coupure de réseau), délais de transmission. | Le distributeur et la DGI |
| ~~Quelle imprimante édite le reçu, le CC300 n'en ayant pas (S1) ?~~ **ARBITRÉ le 04/12/2026 : une imprimante thermique de tickets de caisse de marque Epson** (série TM-T20 ou TM-m30 citée en exemple). Cela remplace la décision du 17/11/2026 (« le boîtier est aussi l'imprimante de caisse ») : le réglage `mecef.imprimanteCaisse.integreeAuBoitier` (« oui » par défaut) est à revoir. **Précisé le 04/12/2026 par la Direction : aucun modèle imposé, le logiciel détecte les imprimantes connectées, papier de 80 mm.** FAIT au poste : le réglage « intégrée au boîtier » est décoché par défaut ; l'écran « Configuration fiscale » liste les imprimantes installées sur le poste (lues au système, rien n'est écrit), les imprimantes de tickets probables d'abord et les virtuelles (PDF, XPS…) en dernier ; la clinique en choisit une, l'interface se déduit de son port, le papier est à 80 mm validé ; « Détecter les imprimantes » relit la liste quand on branche une autre imprimante. **Pas encore fait** : envoyer le ticket à l'imprimante choisie (le poste ne produit aujourd'hui que l'aperçu et le PDF) ; il restera à l'écrire (pilote Windows ou commandes ESC/POS) et à l'essayer sur une vraie imprimante. | La Direction (essai sur l'imprimante réelle) |
| Où récupérer le protocole MCF–SFE v2 : portail développeurs de la DGI (`developper.impots.bj`), espace d'homologation, ou cellule MECeF (`mecefbenin@finances.bj`) ? Le PDF « Mise à jour et homologation des SFE » cité par S9 n'a pas été trouvé. | La Direction (compte éditeur auprès de la DGI) |

## 10. Journal

| Date | Fait |
|---|---|
| 03/12/2026 | Essai de liaison sur COM5 : port présent, boîtier non interrogé. |
| 04/12/2026 | Réception de S1, S2, du Swagger S4 et de textes S7. Recherche S3, S5, S6. Constat : S2 décrit les imprimantes, pas le CC300 ; écarts E-01 à E-11 conservés ; aucune trame envoyée. |
| 04/12/2026 | Lecture des 20 captures du guide DGI (S5 complet : groupes A à F, obligations, tickets, rapports) et du texte « MCF–SFE v2 » (S9) : écarts E-12 à E-16 ajoutés. Décisions de la Direction : imprimante thermique Epson ; faire les deux voies (port série direct et driver HTTP local). Codec de trame livré et testé (domaine, CBG et clone CNT). Aucune trame n'est encore envoyée à un boîtier. |
| 04/12/2026 | Imprimante de caisse : détection des imprimantes connectées au poste, choix dans une liste, interface déduite du port, papier de 80 mm, réglage « intégrée au boîtier » décoché par défaut (essais verts, CBG et clone CNT). L'envoi du ticket à l'imprimante n'est pas branché. |
