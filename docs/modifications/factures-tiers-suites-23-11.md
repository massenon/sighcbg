# Factures à un tiers : suites des réponses de la Direction (23/11/2026, nuit)

Applique les arbitrages des lignes « Tiers » et « BB 1-3 » de `docs/prd/DECISIONS-2026-11-21.md` aux sept points laissés ouverts par `factures-tiers-23-11.md`.

| Arbitrage | Réalisation | Où |
|---|---|---|
| Numéro à 4 chiffres (`FT-AAAA-nnnn`) | Largeur de la série `caisse.factures-tiers` : 5 à 4 (semence ; une version datée peut encore la changer). Un numéro déjà émis à 5 chiffres garde son rang et n'est jamais réécrit : le rang se lit sur les chiffres, la suite continue après lui (`FT-2026-00012` puis `FT-2026-0013`). Banc Node aligné. | `semences_numerotation.dart`, `mere.js` |
| Fileul jamais rattaché | Un poste lancé en mode fileul, rattaché OU PAS ENCORE, n'attribue que des rangs PROVISOIRES (`FT-AAAA-PROV-<poste>-nnnn`) ; seuls la mère et le poste autonome tiennent le rang définitif, que la mère donne au rattachement / à la synchronisation. Le mode est posé par `main` (`ServiceInstallation.modeFileul`). | `tiers_poste.dart` (`rangProvisoireSeulement`), `service_installation.dart`, `main.dart` |
| Sortie d'hospitalisation, part de tiers | La pièce du tiers réduit déjà `partPatient` et `reliquat` : le solde de RG-06 ne compte que le reste à charge du patient, la part du tiers ne bloque pas la sortie, elle est versée en créance du tiers par sa pièce. RG-06 n'est pas contournée (un reliquat du patient exige toujours l'apurement ou la dérogation). Refus nommé `SORTIE_PART_TIERS_SANS_PIECE` (code, motif, geste) quand une part de tiers est annoncée sans pièce de tiers émise (numéro absent ou ne désignant aucune pièce émise). | `bloc_regles.dart` (`blocPartTiersPatient`, `blocRefusSortiePartTiers`), `m3/bloc_sorties.dart` |
| Tiers facturé après l'encaissement | Refusé (`FACTURE_TIERS_APRES_ENCAISSEMENT`), déjà le cas ; test au poste ajouté. | `tiers_suites_test.dart` |
| Avoir partiel | Ne rétablit pas la part du patient ; seul l'avoir total (cumul des avoirs couvrant la pièce) le fait. Déjà le cas ; test ajouté. | `tiers_suites_test.dart` |
| Défaut du montant dû et D4 | `base_plus_aib` par défaut, D4 gardé (aucune écriture d'AIB subi en mode « AIB soustrait »). Tests ajoutés. | `tiers_suites_test.dart` |
| Commande de stock gros (BB 1-3) | La mère numérote aussi par le service : une commande créée avec une référence provisoire (`BC-AAAA-PROV-…`, plage épuisée hors ligne) reçoit à la création son rang DÉFINITIF, tiré du carnet `commandes` de la mère et au-dessus du plus grand rang écrit (jamais dans une plage déjà allouée à un poste) : unique par construction, plus de simple marquage. La référence définitive d'une plage ne se réécrit jamais. Mère Dart et banc Node. | `mere.dart`, `mere.js`, `achats/commandes.dart` |

## Preuves

`dart test` du domaine (`commande_rang_definitif_test`, `tiers_payeurs_test`, `numerotation_test`, `bloc_regles_test`...) ; poste : `tiers_suites_test` (4 chiffres et migration, fileul jamais rattaché, après encaissement, avoir partiel, D4, sortie, VRAIE mère Dart pour les commandes), `tiers_poste_test`, `tiers_sync_poste_test`, `facture_tiers_sync_test` ; banc Node.

## Limites et écarts à dire

- **Identité de la commande par le contenu (fournisseur, jour, lignes)** et **format `BC-<année>-P<poste>-nnnn`** : ni l'un ni l'autre n'existent dans cette réplique (la commande y est identifiée par son identifiant de fiche, et la référence provisoire est `BC-AAAA-PROV-<instant>`). Rien n'est inventé : la décision « gardée » vise le projet d'origine. Seule la partie « la mère numérote par le service » est portée. À cadrer si la Direction veut aussi le format `P<poste>-nnnn` et le dédoublonnage par le contenu.
- Le fileul reçoit la référence définitive par le retour de l'opération (`champNumero`), comme pour la facture à un tiers ; un bon de besoins garde sa référence provisoire.
- La sortie : le rapprochement `piecesTiers` / `facturesTiers` suppose la collection `facturesTiers` synchronisée sur le poste (famille A, c'est le cas).
- Le manuel PDF n'est pas régénéré. PostgreSQL n'est pas éprouvé ; le banc `banc:dart` / `banc:cible` dépend du binaire `mere_bundle` (voir `factures-tiers-23-11.md`).
