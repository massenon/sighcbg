# Audit des zones de texte libre : éditeur riche ou champ simple (25/11/2026)

Source : `docs/prd/DECISIONS-2026-11-21.md`, section « Demandes du 25/11/2026 », ligne « Types de pièces certifiantes » : « AUDITER les zones de texte libre (consultation, laboratoire, échographie, formulaires modaux) et remplacer par l'éditeur riche celles qui en ont besoin ».

Règle de tri appliquée : passe à l'éditeur riche un champ dont le contenu est un **document rédigé** (compte rendu, conclusion, observation clinique, récit, consignes remises, lettre). Reste un champ simple ce qui est **court ou structuré** : motif, libellé, commentaire d'une ligne, note de caisse ou de stock, format lu par une machine (une ligne par transaction), texte d'un SMS. Un cas qui hésite entre les deux est laissé **à décider** par la Direction.

Recensement : `grep TypeChamp.textarea` dans `apps/poste/lib/modules` (178 champs de formulaire du kit) et les `TextField` multilignes écrits à la main (4). Le mobile et le relais ne sont pas concernés.

## Comment le remplacement garde la compatibilité

- `ChampDef(type: TypeChamp.texteRiche, stockageTexte: true)` (kit, `formulaire.dart`). Le champ garde son nom et son **texte brut** (impressions, exports, recherche, synchronisation, règles du domaine lisent ce qu'elles lisaient). Le document Delta est rangé à côté, sous `<nom>Riche`.
- À l'ouverture : le Delta s'il existe, sinon l'ancien texte brut converti sans perte (`texteRicheDepuisTexte`). L'éditeur lui-même ouvre un texte brut tel quel (il ne l'efface plus).
- À l'impression : `blocTexteOuRiche(fiche, nom)` (`impression/piece.dart`) rend le Delta avec sa mise en forme (titres, listes, gras), sinon le texte brut d'avant. Le texte brut enregistré garde les puces (« • ») et les numéros.
- Limite : un écran qui recompose la fiche champ par champ (au lieu de reprendre toute la saisie) ne transmet pas `<nom>Riche` ; le texte est gardé, la mise en forme se perd à la réouverture. Vu dans les fiches de consultation (`csEnregistrerFiche`) et le dossier de consultation : à vérifier à l'usage.

## 1. Passés à l'éditeur riche (lot du 25/11/2026)

| Écran | Champ | Fichier | Raison |
|---|---|---|---|
| Types de pièces certifiantes (`cfg-types-piece`) | Texte en vigueur, à la création **et à la modification** | `cfg/cfa_pieces.dart` | Correctif (C) : déjà riche à la création, il manquait à la modification |
| Compte rendu opératoire (`m3-bloc-cro`) | Compte rendu opératoire proprement dit (`cro`) | `m3/bloc_cro.dart` | Compte rendu rédigé ; imprimé avec sa mise en forme |
| Observation en hospitalisation (`m3-observation`) | Observation clinique | `m3/hos_observation.dart` | Note clinique rédigée |
| Sorties (`m3-sorties`) | Consignes de sortie et suivi | `m3/bloc_sorties.dart` | Document remis au patient |
| Rapport médical (`m3-rapport`) | Anamnèse, Examen physique, Évolution et traitement des complications | `m3/surv_rapport.dart` | Rubriques rédigées du rapport |
| Fiche de consultation (`m2-consultation-fiche`) | Résumé syndromique, Conduite à tenir | `m2/cs_fiche.dart` | Notes cliniques rédigées |
| Dossier de consultation (`m2-dossier-consultation-nouveau`) | Histoire de la maladie | `m2/cs_dossiers.dart` | Récit clinique |
| Compte rendu d'imagerie / échographie (`m2-imagerie-cr`) | Rubriques rédigées (conclusion, commentaires du modèle) | `m2/cr_saisie.dart` | Rubriques libres du compte rendu |
| Comptes rendus de maternité (`m4-comptes-rendus`) | Zones rédigées des modèles (genre « zone ») | `m4/mat_comptes_rendus.dart` | Comptes rendus |
| Contre-référence (`m1`, écran de contre-référence) | Observations et conseils à l'attention du centre de référence | `m1/releves.dart` | Lettre au centre de référence |

## 2. Décidé par la Direction le 25/11/2026 (ancienne liste « à décider »)

Décision (`docs/prd/DECISIONS-2026-11-21.md`, « Validations et décisions du 25/11/2026 », ligne « Éditeur de texte riche ») : **tous les documents rédigés** passent à l'éditeur riche, cliniques (anesthésie, consultation pré-anesthésique, laboratoire, TOUTES les spécialités) et administratifs (procès-verbaux, fiches de poste, notes de service, etc.) ; **les champs courts, motifs et libellés restent simples**. Même mécanisme que le premier lot (`stockageTexte`, `blocTexteOuRiche`).

| Écran | Champ | Fichier | Décision |
|---|---|---|---|
| Compte rendu opératoire | Diagnostic peropératoire, Intervention chirurgicale, Anesthésie | `m3/bloc_cro.dart` | court : simple (libellés de deux lignes ; le compte rendu proprement dit est riche) |
| Compte rendu d'anesthésie | Agents et produits, Incidents per-opératoires, Surveillance per-opératoire, État au réveil | `m3/bloc_cra.dart` | **remplacé** (impression avec mise en forme) |
| Consultation pré-anesthésique | Antécédents anesthésiques, Observations et réserves | `m3/bloc_cpa.dart` | **remplacé** (impression avec mise en forme) |
| Avis médical (sortie contre avis) | Risques exposés au patient | `m3/bloc_avis_medical.dart` | **remplacé** |
| Avis médical (sortie contre avis) | Motif invoqué | `m3/bloc_avis_medical.dart` | court : simple (motif) |
| Fiche de consultation | Hypothèses diagnostiques, Traitement d'emblée | `m2/cs_fiche.dart` | **remplacé** ; le moteur (`csEnregistrerFiche`) garde désormais `<nom>Riche` des quatre rubriques rédigées (`csRubriquesRedigeesFiche`) : la limite signalée au § « compatibilité » est levée pour la fiche |
| Fiche de consultation | Diagnostic retenu | `m2/cs_fiche.dart` | court : simple (lu par les statistiques) |
| Dossier de consultation | Traitements en cours, Enquête sociale, rubriques du chirurgien | `m2/cs_dossiers.dart` | **remplacé** (impression du dossier avec mise en forme pour l'histoire et les traitements) |
| Dossier de consultation | Antécédents par catégorie, antécédents du procréateur, temps d'examen par appareil, examen obstétrical | `m2/cs_dossiers.dart` | court : simple (relevés de deux lignes, structurés et recomposés par appareil) |
| Rapport médical | Hypothèses, Traitement d'entrée, Examens paracliniques, Traitement réajusté, Traitement de sortie | `m3/surv_rapport.dart` | **remplacé** (toutes les rubriques s'impriment par `blocTexteOuRiche`) |
| Rapport médical | Motif, Diagnostic retenu, Diagnostic de sortie | `m3/surv_rapport.dart` | court : simple |
| Suivi de maternité | Examen clinique (post-partum), État du nouveau-né, Symptômes et signes | `m4/mat_suivis.dart` | **remplacé** |
| Référence | Symptômes dominants / diagnostic, Traitements donnés, Observations | `m1/releves.dart` | **remplacé** (impression avec mise en forme) |
| Contre-référence | Diagnostic d'entrée, Diagnostic de sortie | `m1/releves.dart` | court : simple |
| Transfusion | Conclusion | `m3/surv_transfusion.dart` | **remplacé** (`conclusionRiche` écrit avec la fiche) |
| Certificats délivrés | Texte du certificat corrigé, Mentions portées sur la pièce, mentions de trame | `m1/pieces.dart` | court : simple (toléré) : le corps d'un type à texte riche passe déjà par l'éditeur ; ce champ libre est composé avec la trame (`patComposerContenu`) et figé à la délivrance. À porter avec le circuit des pièces certifiantes |
| Compte rendu d'imagerie | Variables du modèle de genre « zone » | `m2/cr_saisie.dart` | **remplacé** (la mise en forme est retirée des valeurs mesurées et rangée à côté ; relue à la réouverture) |
| Laboratoire, saisie des résultats | Résultat de type « texte », Commentaire général | `m5/res_resultats.dart` | **remplacé** (`EditeurTexteRiche` ; texte brut inchangé dans `valeurs` et `commentaireGeneral`, mise en forme sous `valeursRiche` et `commentaireGeneralRiche`, suivie par la rectification) |
| Toutes les spécialités (ruban Soins : cardiologie, pédiatrie, gynécologie, neurologie, médecine du travail…) | Questions « longtexte » du modèle, Conduite à tenir | `m2/sp_commun.dart`, domaine `spec_moteur.dart` | **remplacé** (`SpecChamp.riche` ; `conduiteRiche` et `reponsesRiche` sur la pièce ; impression de la conduite avec mise en forme) |
| Toutes les spécialités | Antécédents (deux lignes), diagnostic | idem | court : simple |
| Registres administratifs (procès-verbaux) | Ordre du jour, Résolutions adoptées | `m13/adm_registres.dart` | **remplacé** (impression avec mise en forme) |
| Fiches de poste | Textes réglementaires, Résumé, Relations internes et externes, Environnement, Diplômes, Savoir-faire, Savoir-être | `m10/rha_fiches_poste.dart` | **remplacé** (imprimés en tableau : le texte brut garde puces et numéros) |
| Évaluations | Observations de l'évaluateur | `m10/rhb_evaluations.dart` | court : simple (deux lignes) |
| Fiches d'aide | Pas à pas, Définition | `cfg/cfg_fiches_aide.dart` | court : simple (lus tels quels par l'assistant, une étape par ligne) |
| Notes de service | — | `m13` | sans objet : le logiciel ne rédige pas de note de service (écran de consultation, aucune saisie) |

Cliquet : `apps/poste/test/textarea_documents_rediges_test.dart` échoue si un `TypeChamp.textarea` apparaît dans un fichier sans être décidé (liste fermée des champs simples, avec motif, fichier par fichier), ou si un champ remplacé revient en champ simple.

## 3. Gardés en champ simple

| Famille | Champs (exemples) | Raison |
|---|---|---|
| Motifs (environ 70) | « Motif », « Motif de la modification », « Motif de l'annulation », « Motif du refus », « Motif de clôture », « Motif de la rectification », motif du changement de prix | Une phrase consignée au journal ; jamais imprimée comme document |
| Observations de gestion | Caisse (`m8/*`), stock (`m6/*`), achats et réceptions (`m7/*`), assurances (`m9/*`), RH (badges, événements, missions), comptabilité (`m12/*`) | Commentaire d'une ou deux lignes |
| Notes de règle | « Règle appliquée » (fiscal, planning), « Note » (seuils de laboratoire, facture de tiers) | Texte court de référence |
| Formats lus par une machine | Relevé de l'opérateur mobile money (une ligne par transaction), Tranches du barème, Mentions du verso (une par ligne), Mots-clés | La mise en forme casserait la lecture ligne à ligne |
| Messages envoyés | Texte du message de rappel (SMS) | Un SMS est du texte brut |
| Descriptions et sources | Description (spécialité, AIB), Source du taux, Objet détaillé d'une mission, Raison d'être d'un rôle | Libellés longs, pas des documents |
| Indications | Indication (prescription, demande d'imagerie, pansement, demande d'examen) | Une ligne lue par le service exécutant |
| Diagnostic court | Diagnostic (accueil, registres, consultations), Symptômes constatés à l'admission | Lu par les registres et les statistiques |
| Écrans de la mère | `mere/*` | Hors périmètre (autre chantier en cours) |
