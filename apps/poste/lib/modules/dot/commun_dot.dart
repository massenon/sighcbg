import 'package:flutter/material.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/dotations_poste.dart';
import '../../donnees/magasin.dart' show Fiche;
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';

export '../m9/commun.dart' show actives, ecoute, monoTexte, tiret, montantFort, n, m, dateDe, pieceM9;

/// Briques communes aux deux écrans des Dotations & action sociale (Direction, 08/12/2026). Aucune règle ici : elles vivent dans `packages/domaine/lib/src/dotations/dot_regles.dart`.

/// Le refus nommé, dit en toast (code, motif, geste) ; rien n'a été écrit.
void direRefusDot(BuildContext ctx, String titre, DotRefus r) =>
    ToastsSigh.afficher(ctx, '$titre (${r.code}).', type: TypeToast.erreur, detail: '${r.motif} ${r.geste}', duree: const Duration(seconds: 12));

/// Le résultat d'un geste : refus nommé, ou succès annulable.
void direResultatDot(BuildContext ctx, ResultatDotation r, {required String succes, String titreRefus = 'Geste refusé', String annule = 'Geste annulé.'}) {
  if (!r.ok) {
    direRefusDot(ctx, titreRefus, r.refus!);
    return;
  }
  ToastsSigh.afficher(ctx, succes, type: TypeToast.succes, detail: r.message.isEmpty ? null : r.message, annuler: r.annuler, messageAnnulation: annule);
}

/// Les options d'une liste `(code, libellé)` du domaine.
List<OptionChamp> optionsDot(List<(String, String)> l) => [for (final e in l) OptionChamp(e.$1, e.$2)];

/// Le ton d'un état d'enveloppe.
TonSigh tonEnveloppe(String s) => switch (s) {
      dotEnvActive => TonSigh.succes,
      dotEnvEnAttente => TonSigh.attention,
      dotEnvEpuisee || dotEnvExpiree => TonSigh.danger,
      _ => TonSigh.neutre,
    };

/// Le ton d'un état de prise en charge.
TonSigh tonPec(Object? s) => switch (s) {
      dotPecApprouvee => TonSigh.succes,
      dotPecDemandee => TonSigh.attention,
      dotPecRejetee => TonSigh.danger,
      _ => TonSigh.neutre,
    };

/// Le nom d'un patient tel que la fiche le porte.
String nomPatientDot(Fiche p) => '${p['nomComplet'] ?? '${p['nom'] ?? ''} ${p['prenom'] ?? p['prenoms'] ?? ''}'.trim()}';

/// Le code de dossier d'un patient.
String codePatientDot(Fiche p) => '${p['code'] ?? p['codePatient'] ?? p['id']}';

/// Le texte « adopté par la Direction, à contresigner par le comptable » des comptes en vigueur (dit à l'écran, règle 5 ; validations du 08/12/2026, VC-18).
String mentionComptesDot(ContexteEcran c) {
  final k = comptesDotations(c.magasin, c.aujourdhui);
  return 'Comptes adoptés par la Direction, à contresigner par le comptable : fonds d’un donateur ${k.fondsDedies}, dons accordés (fonds social) ${k.donsAccordes}, banque ${k.banque}, équipement '
      '${k.immobilisation} / subvention ${k.subventionInvestissement}. Réglables aux Paramètres (Dotations et action sociale).';
}
