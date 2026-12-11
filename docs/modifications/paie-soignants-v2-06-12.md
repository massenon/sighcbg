# Personnel de soins et paie v2 (Direction, 06/12/2026, source S18)

Agent paie (zone : `apps/poste/lib/modules/m11/*`, `m14/soignants.dart`, `fiches/fiche_prescripteur.dart`, domaine `paie/*`, paramètres de paie de `definitions.dart`). Mêmes changements dans les deux installations (CBG puis l'autre installation, hunk par hunk).

## 1. Relevé des 11 écrans (avant les travaux)

| # | Écran | Identifiant | État relevé | Manques relevés |
|---|---|---|---|---|
| 1 | Prescripteurs & exécutants | `m14-soignants` | PARTIEL | Lisait la seule collection `soignants` (vidée à la livraison) : ni le personnel RH, ni les externes ; nom obligatoirement tiré d'un agent ; pas de filtres rôle / catégorie / service / origine / statut ; pas d'activation d'habilitation. |
| 2 | Fiche prescripteur / exécutant | `m14-soignant-fiche` | PARTIEL | Habilitations, secteurs, ordonnances, analyses, journal présents ; sélecteur limité aux soignants ; ni spécialité, ni N° d'Ordre, ni signature/cachet, ni fiche imprimée. |
| 3 | Prêts | `m11-prets-etudes` | PARTIEL | Capital, échéancier, solde présents ; ni validation de la Direction, ni suspension, ni report, ni reconnaissance de dette ; commentaire E689 périmé (le calcul retient déjà l'échéance). |
| 4 | Tableau de bord | `m11-dashboard` | PARTIEL | Masse, net, CNSS, ITS, par service, filtres, export présents ; ni VPS ni ORTB en indicateur, ni M contre M-1 ; courbe d'évolution TIRÉE AU HASARD (graine de la maquette). |
| 5 | Calcul | `m11-calcul` | PARTIEL | Moteur complet (salaire de la ligne RH validée, primes, heures sup, avances, prêts, cotisations) ; ni état par agent, ni recalcul d'un agent ; une seconde génération DOUBLAIT les bulletins de la période. |
| 6 | Bulletins | `m11-bulletins` | PARTIEL | Aperçu et impression présents ; ni IFU ni N° employeur CNSS en tête, ni cumul imposable, ni mode de paiement ; ni PDF par « Enregistrer sous » depuis la ligne, ni lot, ni fichier de virement. |
| 7 | Cotisations CNSS / ITS / VPS | `m11-cotisations` | EXISTE (presque) | Taux et barème ITS datés, états PDF, export du tableau ; manquait la transmission aux échéances fiscales. |
| 8 | Heures supplémentaires | `m11-heures-sup` | PARTIEL | Majoration libre pré-remplie de 25 (valeur écrite dans le code) ; ni tranches, ni import du pointage, ni geste de validation. |
| 9 | Avances | `m11-avances` | PARTIEL | Déduction au bulletin présente ; plafond « trois mois de salaire » seulement, pas de contrôle du net acquis. |
| 10 | Redevance ORTB | `m11-ortb` | EXISTE (presque) | Montants et mois datés (fiche `ORTB-PARAMETRES`), état nominatif ; ni assujetti / exonéré par agent. |
| 11 | Validation | `m11-validation` | PARTIEL | Contrôles, séparation des tâches, écriture contrôlée, journal ; validation ANNULABLE (pas de verrouillage), contrôle d'équilibre propre au module, aucune ventilation par service. |

## 2. Fait

- **Domaine** `packages/domaine/lib/src/paie/pai_v2.dart` (exporté) + vecteurs `test/vecteurs/paie_v2.json` + `test/paie_v2_test.dart` : origine et rôle clinique, ordre (personnel puis externes), `numeroOrdreDe(...)`, refus de l'intervenant externe (doublon), refus de l'avance au-delà du net acquis (`AVANCE_SUPERIEURE_AU_NET`), statut/validation/suspension/reprise/report des prêts, état de calcul et recalcul (`BULLETIN_VERROUILLE`), M contre M-1, évolution réelle, tranches d'heures sup et import des présences, cumul imposable, fichier de virement générique, transmission aux échéances fiscales, ventilation analytique.
- **Moteur** (`pai_moteur.dart`) : échéancier avec mois reportés ; un prêt à valider, refusé ou suspendu ne retient rien (`paiPretRetenable`) ; agent exonéré de l'ORTB.
- **Paramètres** (`definitions.dart`, famille `paie`, SANS valeur semée) : `paie.numeroEmployeurCnss`, `paie.majorationHsJour`, `paie.majorationHsNuit`, `paie.majorationHsDimancheFerie`.
- **Écrans** : liste consolidée des soignants (une seule lecture : `praticiens()` de `m2/praticiens_commun.dart`), filtres, « Ajouter un intervenant externe », « Habilitations » (active/désactive, crée la fiche de l'agent RH au besoin) ; fiche : identité professionnelle, N° d'Ordre, signature et cachet numérisés (sélecteur de numérisation existant, PNG/JPEG ≤ 300 Ko), fiche imprimée. Paie : voir le tableau du §3.
- **Tests** : `apps/poste/test/m11_paie_v2_test.dart` (recette de la Direction) ; tests mis à jour : `m11_registres_test` (validation verrouillée et ventilée, avance au net acquis), `m11_calcul_test` (un bulletin par agent et par période), `m14_soignants_test`, `fiche_prescripteur_test`.

## 3. Fait / reste par écran

| # | Fait | Reste |
|---|---|---|
| 1 | Liste consolidée sans doublon, externes en dernier, filtres nom/matricule (recherche), rôle, catégorie, service, origine, statut ; ajout d'un externe ; habilitations activables | — |
| 2 | Identité (lien vers la fiche d'agent), spécialité, N° d'Ordre, signature/cachet, habilitations (dont valider le labo), activité, fiche imprimée | Imprimer l'image de la signature sur les pièces (hors zone, `impression/piece.dart`) |
| 3 | Mensualité, remboursé, solde, statut ; validation Direction (jamais l'auteur) ; refus ; suspendre / reprendre ; reporter ; reconnaissance de dette PDF | — |
| 4 | VPS et ORTB en indicateurs ; M contre M-1 (tableau + export) ; évolution réelle de l'exercice | Évolution sur 12 mois glissants à cheval sur deux exercices |
| 5 | État par agent (à calculer / brouillon / anomalie / verrouillé, filtre) ; « Recalculer cet agent » ; prévisualisation (bulletin depuis la ligne) ; plus de doublon à la génération | — |
| 6 | En-tête employeur (IFU lu de l'identité, N° employeur CNSS lu au paramètre), mode de paiement, cumul imposable ; « Enregistrer le PDF » (fenêtre « Enregistrer sous » sur Téléchargements) ; bulletins du lot en PDF ; fichier de virement CSV générique « à valider par la banque » (bulletins validés seulement) | Une archive unique (zip) du lot : aujourd'hui un fichier par bulletin |
| 7 | N° employeur CNSS sur les états ; « Transmettre aux échéances fiscales » (ITS, VPS, CNSS-VERS ; ORTB au mois de prélèvement), échéance payée refusée | État Excel natif : l'export du tableau sert d'état tableur |
| 8 | Tranches jour / nuit / dimanche-férié en paramètre (« à valider ») ; plus de 25 % pré-rempli ; refus `MAJORATION_NON_REGLEE` ; import des présences validées au-delà de la vacation planifiée ; geste « Valider la déclaration » | Le moteur garde `0 vaut 25 %` (vecteurs de la maquette, `paiTauxHoraire`) pour une saisie à 0 |
| 9 | Refus nommé au-delà du net acquis du mois ; déduction au bulletin inchangée | — |
| 10 | Assujetti / exonéré par agent (motif, journal) ; filtre « Exonéré » | — |
| 11 | Contrôle d'écart affiché avant signature ; verrouillage définitif (`verrouille`, plus d'« Annuler ») ; `cpaRefusEquilibreAuto` ; ventilation des charges par service vers les centres analytiques ; livre de paie avec ventilation | Comptes : voir question Q4 |

## 4. Hunks hors de ma zone (à poser par les agents concernés)

1. `apps/poste/lib/modules/m5/dem_commun.dart`, `_praticiens` : poser `if (vrai(s['personnelId'])) agents.add('${s['personnelId']}');` AVANT le test `if (!soignant(s)) continue;` — sinon une habilitation DÉSACTIVÉE sur la fiche de soignant laisse l'agent reparaître par le personnel. Mettre les soignants `origine: externe` après le personnel (tri : personnel, puis externes). Une biologiste vacataire validant le labo : lire `valideLabo`.
2. `apps/poste/lib/modules/m2/praticiens_commun.dart`, `praticiens()` : sortir les fiches `origine == 'externe'` de la boucle des soignants et les ajouter APRÈS le personnel (« extérieur en dernier »), ou ordonner avec `paiOrdonnerIntervenants`.
3. Impression du N° d'Ordre : `apps/poste/lib/modules/m2/cs_commun.dart` (lignes 600 et 665, ordonnances), `m2/cr_commun.dart` (comptes rendus), `m1/pieces.dart:521` (certificats) : sous la signature, `if (numeroOrdreDe(c.magasin.collection('soignants').actives, nom: '${r['medecin']}') case final n?) BlocTexte('N° d’inscription à l’Ordre : $n')`.
4. `packages/domaine/lib/src/patients/pat_certificat_variables.dart:263` : `medecin_numero_ordre` lit `medecin?['numeroOrdre']`, qui est le numéro de l'agent AU REGISTRE DU PERSONNEL (`rha_personnel.dart:131`), pas l'Ordre des médecins : remplacer par `numeroOrdreDe(soignants, id: medecin?['id'], nom: medecin?['nomComplet'])`.
5. `apps/poste/lib/modules/m10/rha_personnel.dart` : ajouter à la fiche de l'agent `modePaiementSalaire`, `banque`, `numeroCompte` (lus par le bulletin et le fichier de virement ; « Non renseigné » sinon).
6. `apps/poste/lib/impression/piece.dart` : une `Signature` pourrait porter l'image (`signatureImage`, `cachetImage` de la fiche de soignant, base64).

## 5. Questions (qui tranche)

| # | Question | Qui tranche |
|---|---|---|
| Q1 | Taux de majoration des heures supplémentaires : jour ouvrable, nuit, dimanche / jour férié (paramètres vides, « à valider ») | Direction (avec le comptable) |
| Q2 | Numéro d'employeur à la CNSS de la clinique (paramètre vide) | Direction |
| Q3 | Format du fichier de virement (aujourd'hui CSV générique) | Banque, puis comptable |
| Q4 | Charges sociales : la paie écrit 664120 (plan comptable : « Charges sociales sur rémunérations ») mais le tableau « Automatisation des écritures » affiche 641200 (plan : « Patentes, licences ») ; lequel fait foi ? | Comptable |
| Q5 | Le plafond « trois mois de salaire » de l'avance (maquette) reste au domaine, plus large que le net acquis : le retirer ? | Direction |
| Q6 | Clé de ventilation : une masse salariale d'un service non rattaché à un centre analytique va à la Direction (`direction`) ; rattacher chaque service ? | Comptable |
| Q7 | AIB sur salaires : le taux général (`aib.tauxSalaires`, vide par défaut) s'applique encore d'office s'il est réglé, alors que l'aide du 06/12 dit « aucun taux automatique » ; le retirer du calcul ? | Direction |

## 6. Limites (non vérifié)

PDF réel sur une machine Windows (fenêtre système) : vérifié par substitution (`ImpressionPoste.telecharger`) seulement. Fichier de virement : format non validé par une banque. Suites complètes non lancées (consigne : quelques fichiers sous verrou).
