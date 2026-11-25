// CLIQUET « UN DOCUMENT RÉDIGÉ PASSE À L'ÉDITEUR RICHE » (décision de la Direction du 25/11/2026, DECISIONS-2026-11-21, « Validations et décisions du 25/11/2026 ») : tous les documents
// rédigés, cliniques (anesthésie, consultation pré-anesthésique, laboratoire, TOUTES les spécialités) et administratifs (procès-verbaux, fiches de poste…), passent à l'éditeur riche ;
// les champs courts, motifs et libellés restent simples. Détail et décisions champ par champ : `docs/modifications/audit-textarea-editeur-riche-25-11.md`.
//
// 1. Chaque fichier de `lib/` porte un nombre FERMÉ de `TypeChamp.textarea`, avec son MOTIF (« court : simple ») : le cliquet échoue si un champ multiligne apparaît (le décider : document
//    rédigé → `TypeChamp.texteRiche, stockageTexte: true` ; champ court → l'ajouter ici avec son motif) ET si un champ disparaît sans que la liste soit abaissée.
// 2. Les champs REMPLACÉS sont bien à l'éditeur riche rétro-compatible (`stockageTexte`) : leur nom et leur texte brut restent, la mise en forme va sous `<nom>Riche`.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

typedef Tolerance = ({int champs, String motif});

const _motifs = 'court : simple — motif consigné au journal (une phrase), jamais imprimé comme document';
const _gestion = 'court : simple — observation de gestion d’une ou deux lignes';

/// LES CHAMPS MULTILIGNES GARDÉS SIMPLES, fichier par fichier. Liste fermée.
const Map<String, Tolerance> _tolerances = {
  'kit/formulaire.dart': (champs: 1, motif: 'le rendu du type lui-même (pas un champ)'),
  'modules/auth/acc_support.dart': (champs: 3, motif: 'court : simple — demande au support de l’éditeur, envoyée en texte brut (message, description, étapes)'),
  'modules/cfg/cfa_pieces.dart': (champs: 1, motif: _motifs),
  'modules/cfg/cfa_rappels.dart': (champs: 1, motif: 'court : simple — texte d’un SMS (texte brut)'),
  'modules/cfg/cfa_texte_vigueur.dart': (champs: 1, motif: _motifs),
  'modules/cfg/cfa_versements.dart': (champs: 1, motif: _motifs),
  'modules/cfg/cfb_configuration_fiscale.dart': (champs: 1, motif: _motifs),
  'modules/cfg/cfb_confirmations.dart': (champs: 3, motif: 'court : simple — motifs, et tranches du barème (format lu ligne à ligne)'),
  'modules/cfg/cfb_fiscal.dart': (champs: 1, motif: 'court : simple — note de règle'),
  'modules/cfg/cfb_modules.dart': (champs: 1, motif: _motifs),
  'modules/cfg/cfb_numerotation.dart': (champs: 1, motif: _motifs),
  'modules/cfg/cfg_fiches_aide.dart': (champs: 3, motif: 'court : simple — mots-clés, pas à pas (une étape par ligne) et définition, lus tels quels par l’assistant'),
  'modules/cfg/cfg_parametres.dart': (champs: 1, motif: _motifs),
  'modules/cfg/cfg_validations_aib.dart': (champs: 1, motif: _motifs),
  'modules/cfg/cft_tarifs.dart': (champs: 3, motif: _motifs),
  'modules/m1/pieces.dart': (champs: 4, motif: 'court : simple — motif de correction ; corps d’un certificat SANS texte riche, composé avec la trame (`patComposerContenu`) et figé à la délivrance (les types à texte riche passent déjà par l’éditeur)'),
  'modules/m1/releves.dart': (champs: 2, motif: 'court : simple — diagnostics d’entrée et de sortie de la contre-référence'),
  'modules/m10/rha_affectations.dart': (champs: 3, motif: _motifs),
  'modules/m10/rha_conges.dart': (champs: 1, motif: _motifs),
  'modules/m10/rha_fiche_employe.dart': (champs: 1, motif: _gestion),
  // 25/11/2026 : deux motifs de version (régler la grille, poser la valeur de référence), ajoutés par le lot de la grille (commandes Modifier, Valider) sans mise à jour de cette liste.
  'modules/m10/rha_grille_salariale.dart': (champs: 2, motif: _motifs),
  'modules/m10/rha_missions.dart': (champs: 3, motif: 'court : simple — objet d’une mission (libellé long), observation, motif'),
  'modules/m10/rha_planning_individuel.dart': (champs: 1, motif: _motifs),
  'modules/m10/rha_planning_perso.dart': (champs: 1, motif: _motifs),
  'modules/m10/rha_remuneration.dart': (champs: 1, motif: _motifs),
  'modules/m10/rhb_evaluations.dart': (champs: 2, motif: 'court : simple — observation de l’évaluateur (deux lignes), manquements (un par ligne, format lu ligne à ligne)'),
  'modules/m10/rhb_planning.dart': (champs: 2, motif: 'court : simple — motif, règle appliquée'),
  'modules/m10/rhb_presences.dart': (champs: 1, motif: _motifs),
  'modules/m10/rhb_primes.dart': (champs: 1, motif: _motifs),
  'modules/m10/rhb_propositions.dart': (champs: 1, motif: _motifs),
  'modules/m10/rhc_badges.dart': (champs: 1, motif: _gestion),
  'modules/m10/rhc_badges_modeles.dart': (champs: 1, motif: 'court : simple — mentions du verso, une par ligne (format lu ligne à ligne)'),
  'modules/m10/rhc_evenements.dart': (champs: 1, motif: _gestion),
  'modules/m12/cpc_cloture.dart': (champs: 3, motif: _motifs),
  'modules/m12/cpc_echeances.dart': (champs: 1, motif: _gestion),
  'modules/m12/cpd_aib.dart': (champs: 3, motif: 'court : simple — source du taux, motif, description (libellés)'),
  'modules/m13/adm_registres.dart': (champs: 2, motif: _gestion),
  'modules/m13/adm_vues.dart': (champs: 2, motif: _gestion),
  'modules/m13/pta_vues.dart': (champs: 1, motif: _gestion),
  'modules/m13/qual_commun.dart': (champs: 1, motif: 'court : simple — réponse d’un usager à une enquête de satisfaction (guichet et page publique), lue par les rapports'),
  'modules/m14/roles.dart': (champs: 1, motif: 'court : simple — raison d’être d’un rôle (libellé long)'),
  'modules/m14/securite_utilisateurs.dart': (champs: 1, motif: _motifs),
  'modules/m2/ag_commun.dart': (champs: 1, motif: 'court : simple — diagnostic, lu par les registres et les statistiques'),
  'modules/m2/ag_registres.dart': (champs: 2, motif: 'court : simple — diagnostic et observation de registre'),
  'modules/m2/cs_consultations.dart': (champs: 1, motif: 'court : simple — diagnostic, lu par les registres et les statistiques'),
  'modules/m2/cs_dossiers.dart': (champs: 4, motif: 'court : simple — antécédents par catégorie, antécédents du procréateur, temps d’examen par appareil et examen obstétrical (relevés de deux lignes, structurés)'),
  'modules/m2/cs_fiche.dart': (champs: 1, motif: 'court : simple — diagnostic retenu, lu par les statistiques'),
  'modules/m2/cs_prescriptions.dart': (champs: 2, motif: 'court : simple — indication (une ligne lue par le service exécutant), observation'),
  'modules/m2/img_demandes.dart': (champs: 1, motif: 'court : simple — indication (une ligne lue par le service exécutant)'),
  'modules/m2/sp_commun.dart': (champs: 1, motif: 'court : simple — champ engendré court d’une spécialité (antécédents de deux lignes) ; les questions rédigées et la conduite à tenir sont riches (`SpecChamp.riche`)'),
  'modules/m2/sp_repertoire.dart': (champs: 1, motif: 'court : simple — description d’une spécialité (libellé)'),
  'modules/m2/sp_travail.dart': (champs: 1, motif: _gestion),
  'modules/m3/bloc_avis_medical.dart': (champs: 1, motif: 'court : simple — motif invoqué par le patient'),
  'modules/m3/bloc_cro.dart': (champs: 3, motif: 'court : simple — diagnostic peropératoire, intitulé de l’intervention, type d’anesthésie (libellés de deux lignes) ; le compte rendu proprement dit est riche'),
  'modules/m3/bloc_demande_examen.dart': (champs: 1, motif: 'court : simple — indication clinique (une ligne)'),
  'modules/m3/bloc_pansements.dart': (champs: 1, motif: 'court : simple — indication (une ligne)'),
  'modules/m3/bloc_programmation.dart': (champs: 2, motif: 'court : simple — remarques de programmation'),
  'modules/m3/bloc_sorties.dart': (champs: 1, motif: 'court : simple — dérogation motivée'),
  'modules/m3/hos_admissions.dart': (champs: 1, motif: 'court : simple — symptômes constatés à l’admission, lus par les registres'),
  'modules/m3/hos_soins.dart': (champs: 1, motif: 'court : simple — observation d’un soin'),
  'modules/m3/surv_administrations.dart': (champs: 1, motif: 'court : simple — observation d’une administration'),
  'modules/m3/surv_glasgow.dart': (champs: 1, motif: 'court : simple — observation d’un score'),
  'modules/m3/surv_rapport.dart': (champs: 1, motif: 'court : simple — motif et diagnostics (`_zone` sans `riche`) ; les rubriques rédigées sont riches'),
  'modules/m4/mat_registres.dart': (champs: 3, motif: 'court : simple — observation de registre'),
  'modules/m5/cat_seuils.dart': (champs: 1, motif: 'court : simple — note de seuil'),
  'modules/m5/dem_prelevement.dart': (champs: 1, motif: _gestion),
  'modules/m5/res_resultats.dart': (champs: 1, motif: _motifs),
  'modules/m5/sang_banque.dart': (champs: 1, motif: _gestion),
  'modules/m6/flux_etiquetage.dart': (champs: 1, motif: _gestion),
  'modules/m6/flux_reprise.dart': (champs: 1, motif: _gestion),
  'modules/m6/mvt_pertes.dart': (champs: 1, motif: _gestion),
  'modules/m6/stock_prix_achat.dart': (champs: 1, motif: _motifs),
  'modules/m7/besoins_commandes.dart': (champs: 1, motif: _gestion),
  'modules/m7/besoins_expression.dart': (champs: 2, motif: _motifs),
  'modules/m7/besoins_receptions.dart': (champs: 1, motif: _gestion),
  'modules/m7/pv_reception.dart': (champs: 1, motif: 'court : simple — réserves à la réception'),
  'modules/m8/avoirs.dart': (champs: 1, motif: _gestion),
  'modules/m8/credits_patients.dart': (champs: 1, motif: _motifs),
  'modules/m8/factures_tiers.dart': (champs: 5, motif: _motifs),
  'modules/m8/operations.dart': (champs: 1, motif: _gestion),
  'modules/m8/paiements.dart': (champs: 2, motif: _motifs),
  'modules/m8/parametres_caisse.dart': (champs: 1, motif: _motifs),
  'modules/m8/rapprochement_mobile_money.dart': (champs: 1, motif: 'court : simple — relevé de l’opérateur, une ligne par transaction (format lu par une machine)'),
  'modules/m8/reliquats.dart': (champs: 1, motif: _gestion),
  'modules/m8/remboursements.dart': (champs: 1, motif: _motifs),
  'modules/m8/session_ecrans.dart': (champs: 7, motif: _motifs),
  'modules/m9/compagnies.dart': (champs: 1, motif: _gestion),
  'modules/m9/facture_tiers.dart': (champs: 2, motif: _motifs),
  'modules/m9/prises_en_charge.dart': (champs: 1, motif: _gestion),
  'modules/m9/relances.dart': (champs: 1, motif: _gestion),
  'modules/mecef/ecrans.dart': (champs: 1, motif: _gestion),
  'modules/mere/mra_affectation.dart': (champs: 1, motif: 'court : simple — motif (console de la mère)'),
  'modules/mere/mrd_demandes_acces.dart': (champs: 1, motif: 'court : simple — motif (console de la mère)'),
};

/// LES CHAMPS REMPLACÉS par l'éditeur riche rétro-compatible (fichier → noms des champs). Lot du 25/11/2026 (audit) puis décision de la Direction du même jour.
const Map<String, List<String>> _remplaces = {
  'modules/m3/bloc_cra.dart': ['agents', 'incidents', 'surveillancePerop', 'etatReveil'],
  'modules/m3/bloc_cpa.dart': ['antecedentsAnesthesiques', 'observations'],
  'modules/m3/bloc_cro.dart': ['cro'],
  'modules/m3/bloc_avis_medical.dart': ['risques'],
  'modules/m3/surv_transfusion.dart': ['conclusion'],
  'modules/m2/cs_fiche.dart': ['hypotheses', 'traitementEmblee'],
  'modules/m2/cs_dossiers.dart': ['histoire', 'traitementEnCours', 'enqueteSociale'],
  'modules/m4/mat_suivis.dart': ['examen', 'etatNouveauNe', 'symptomes'],
  'modules/m1/releves.dart': ['symptomes', 'traitements', 'observations'],
  'modules/m13/adm_registres.dart': ['ordreDuJour', 'resolutions'],
  'modules/m10/rha_fiches_poste.dart': ['textes', 'resume', 'relationsInternes', 'relationsExternes', 'environnement', 'diplomes', 'savoirFaire', 'savoirEtre'],
};

/// Les champs ENGENDRÉS passés à l'éditeur riche : le fichier doit porter le texte qui les rend riches.
const Map<String, String> _engendres = {
  'modules/m2/sp_commun.dart': "'textarea' => f.riche ? TypeChamp.texteRiche : TypeChamp.textarea",
  'modules/m2/cr_saisie.dart': 'GenreChampCR.zone => TypeChamp.texteRiche',
  'modules/m4/mat_comptes_rendus.dart': 'type: TypeChamp.texteRiche, stockageTexte: true',
  'modules/m3/surv_rapport.dart': "_zone('traitementSortie', 'Traitement de sortie', 3, riche: true)",
  'modules/m5/res_resultats.dart': '_generalRiche = d;',
};

String _norm(String p) => p.replaceAll('\\', '/').replaceFirst(RegExp(r'^lib/'), '');

/// Le bloc `ChampDef(...)` qui déclare le champ [nom], ou `null`.
String? _blocDuChamp(String src, String nom) {
  for (final m in RegExp(r'ChampDef\(').allMatches(src)) {
    var prof = 0;
    String? dans;
    for (var j = m.end - 1; j < src.length; j++) {
      final ch = src[j];
      if (dans != null) {
        if (ch == '\\') {
          j++;
        } else if (ch == dans) {
          dans = null;
        }
        continue;
      }
      if (ch == "'" || ch == '"') {
        dans = ch;
      } else if (ch == '(') {
        prof++;
      } else if (ch == ')') {
        prof--;
        if (prof == 0) {
          final bloc = src.substring(m.start, j + 1);
          if (RegExp("nom:\\s*'${RegExp.escape(nom)}'\\s*,").hasMatch(bloc)) return bloc;
          break;
        }
      }
    }
  }
  return null;
}

void main() {
  test('aucun document rédigé ne reste en `TypeChamp.textarea` : la liste des champs simples est FERMÉE et motivée (elle ne fait que décroître)', () {
    final trouves = <String, int>{};
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final n = RegExp(r'TypeChamp\.textarea').allMatches(f.readAsStringSync()).length;
      if (n > 0) trouves[_norm(f.path)] = n;
    }
    final fautes = <String>[];
    for (final e in trouves.entries) {
      final t = _tolerances[e.key];
      if (t == null) {
        fautes.add('${e.key} : ${e.value} champ(s) multiligne(s) simple(s) NON décidé(s) — document rédigé : `TypeChamp.texteRiche, stockageTexte: true` ; champ court : l’ajouter à la liste avec son motif');
      } else if (t.champs != e.value) {
        fautes.add('${e.key} : ${e.value} champ(s), la liste en tolère ${t.champs} (${e.value > t.champs ? 'un champ apparu : le décider' : 'un champ passé à l’éditeur riche : abaisser la liste'})');
      }
    }
    for (final k in _tolerances.keys) {
      if (!trouves.containsKey(k)) fautes.add('$k : plus aucun champ simple, retirer la ligne de la liste');
    }
    expect(fautes, isEmpty, reason: fautes.join('\n'));
    for (final t in _tolerances.values) {
      expect(t.motif.trim(), isNotEmpty);
    }
  });

  test('les champs remplacés sont à l’éditeur riche RÉTRO-COMPATIBLE (nom et texte brut gardés, mise en forme sous `<nom>Riche`)', () {
    final fautes = <String>[];
    for (final e in _remplaces.entries) {
      final src = File('lib/${e.key}').readAsStringSync();
      for (final nom in e.value) {
        final bloc = _blocDuChamp(src, nom);
        if (bloc == null) {
          fautes.add('${e.key} · $nom : champ introuvable');
        } else if (!bloc.contains('TypeChamp.texteRiche') || !bloc.contains('stockageTexte: true')) {
          fautes.add('${e.key} · $nom : pas à l’éditeur riche rétro-compatible');
        }
      }
    }
    for (final e in _engendres.entries) {
      if (!File('lib/${e.key}').readAsStringSync().contains(e.value)) fautes.add('${e.key} : le champ engendré n’est plus riche (« ${e.value} » absent)');
    }
    expect(fautes, isEmpty, reason: fautes.join('\n'));
  });
}
