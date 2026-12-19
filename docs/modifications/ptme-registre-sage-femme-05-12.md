# Registre PTME de la sage-femme (05/12/2026)

Source : deux photographies du registre papier PTME (Prévention de la transmission mère-enfant du VIH), transmises par la Direction pour la sage-femme. Intégré au poste (écran `m4-ptme`, « Registre PTME », module M4 Maternité) dans les deux dépôts.

## 1. Ce que porte le registre papier, et où il se saisit

| Colonne du registre papier | Champ du poste | Saisie |
|---|---|---|
| N° d'ordre (mensuel) | colonne « N° d'ordre », vue latérale | **calculé** : rang de la fiche dans son mois (date, puis ordre de saisie) |
| Date | `date` | saisie, obligatoire |
| Nom et prénoms, code | `patientCode` (mère suivie, du répertoire) | choisie, obligatoire |
| Catégorie N / A | `categorie` | liste N — nouvelle, A — ancienne |
| Tranche d'âge (-15, 15-24, 25-49, 50+) | colonne « Tranche d'âge » | **calculée** depuis la date de naissance du dossier, à la date de la fiche |
| Nationalité, niveau d'étude (NS, P, S, Sup), état matrimonial, profession | `nationalite`, `niveauEtude`, `etatMatrimonial`, `profession` | saisie / listes aux codes du registre |
| Adresse : quartier, carré, maison | quartier du dossier patient ; `carre`, `maison` | quartier repris du dossier |
| Dépistage VIH-syphilis par trimestre (T1 syphilis + VIH, T2 VIH, T3 VIH) | `depT1`, `depT2`, `depT3` | Fait / Non fait |
| Dépistage hépatite B | `depHepB`, `agHbs` | Oui / Non ; résultat |
| Résultat VIH P / N / I | `vihResultat` (+ `vihTrimestre`, `vihType`) | liste aux codes du registre |
| Syphilis et son traitement | `syphilis`, `traitementSyphilis` | |
| Charge virale réalisée, valeur | `chargeViraleFaite`, `chargeViraleValeur` | |
| Signes de la TB recherchés chez les cas positifs (5 questions) | `signesTb` | Oui / Non |
| Inscrite en prise en charge VIH : date, code | `pecVihDate`, `pecVihCode` | |
| Statut VIH du conjoint P / N / I | `statutVihConjoint` | |
| Cession d'ARV, protocole, durée | `cessionArv`, `protocoleARV`, `dureeARV` | |
| Enfant exposé : PCR naissance, PCR-1 (6 sem.), PCR-2 (9 mois), sérologie 18 mois, CTM, hépatite B J0 | `pcrNaissance`, `pcr1`, `pcr2`, `serologie18m`, `ctm`, `hepBJ0` | |
| Dispensation mensuelle des ARV | volet 4 de la vue latérale | tracée mois par mois (servie / MANQUÉE) |

Les fiches créées avant le 05/12/2026 ne portent pas les nouveaux champs : elles s'affichent avec « — », sans erreur.

## 2. Règles

- Fiche **sensible** : derrière les droits de M4, absente des notifications et des annonces sonores.
- Les codes (N/A, NS/P/S/Sup, P/N/I…) sont ceux du formulaire **national** imposé : la sage-femme recopie le registre, ils ne sont pas paramétrables (motif consigné au contrôle des valeurs en dur).
- Rien n'est supprimé : archiver / restaurer (RG-14). CRUD, vue latérale, export CSV/Excel du tableau, synchronisation comme les autres fiches M4.
- Tests : `apps/poste/test/m4_ptme_registre_test.dart` (tranche d'âge, n° d'ordre mensuel, création d'une fiche avec les champs du registre).

## 3. Points à trancher (sage-femme / Direction)

1. **Doublons de saisie** : l'écran garde les anciens champs de la maquette (`vihType`, `syphilis`, `chargeVirale` en texte libre) à côté des colonnes du registre (`vihResultat`, `chargeViraleFaite` / `chargeViraleValeur`). Proposition : ne garder que les colonnes du registre et lire les anciennes fiches en repli. **Qui tranche : la sage-femme.**
2. **Impression du registre mensuel** au format de la page papier (une ligne par fiche, colonnes du registre, totaux du mois) : non faite ; l'export CSV/Excel du tableau tient lieu en attendant. **Qui tranche : la Direction** (faut-il un état imprimé à remettre au programme national ?).
3. **Totaux du rapport mensuel** (dépistées, positives, mises sous ARV, enfants PCR) : à confirmer d'après le canevas du rapport mensuel, non transmis.
