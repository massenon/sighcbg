import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:sigh_domaine/sigh_domaine.dart';

import 'magasin.dart';

/// L'AVENANT AUTOMATIQUE À LA FACTURE MENSUELLE DE L'ASSUREUR (décision de l'utilisateur du 10/12/2026). La règle est au domaine (`ass_avenant_mere.dart`, vecteurs
/// `ass_avenant_mere.json`) ; ici, la colle : lire les factures mensuelles, appeler la règle, écrire l'avenant (ou compléter celui qui est encore en brouillon) et journaliser (RG-12).
///
/// [ancienne] : la facture patient régularisée ; [avoir] : la fiche de l'avoir émis sur elle ; [nouvelles] : les nouvelles factures (vide pour un avoir seul). Sans facture mensuelle
/// ÉMISE qui réclame [ancienne], rien n'est écrit (`avenant` nul, pas de refus). Aucune écriture comptable : l'avoir et la nouvelle facture portent les leurs (RG-10).
({String? refus, Fiche? avenant, VoidCallback? annuler}) ecrireAvenantMere(Magasin m,
    {required Fiche ancienne, required Fiche avoir, List<Fiche> nouvelles = const [], required String auteur, required DateTime maintenant}) {
  final col = m.collection('facturesMere');
  final cible = assCibleAvenant(ancienne['numero'], col.toutes);
  if (cible == null) return (refus: null, avenant: null, annuler: null);
  final v = assAvenantMere(
      mere: cible.mere,
      avenantOuvert: cible.avenantOuvert,
      ancienne: ancienne,
      avoir: avoir,
      nouvelles: nouvelles,
      auteur: auteur,
      jour: iso(maintenant),
      facturesMere: col.toutes);
  if (v.refus != null) return (refus: '${v.refus!.code} : ${v.refus!.motif} ${v.refus!.geste}', avenant: null, annuler: null);
  final VoidCallback annuler;
  final Fiche fiche;
  if (cible.avenantOuvert != null) {
    annuler = col.mettreAJour(cible.avenantOuvert!['id'], v.donnees!);
    fiche = col.parId(cible.avenantOuvert!['id']) ?? {...cible.avenantOuvert!, ...v.donnees!};
  } else {
    final r = col.inserer(v.donnees!, prefixe: 'FM');
    annuler = r.annuler;
    fiche = r.fiche;
  }
  m.journaliser('Avenant à la facture mensuelle de l’assureur', 'M9', 'FactureMere', '${cible.mere['numero']}', null, {
    'avenant': fiche['id'],
    'avoir': avoir['reference'],
    'factureOrigine': ancienne['numero'],
    'nouvelles': [for (final f in nouvelles) f['numero']],
    'ecart': fiche['ecart'],
    'par': auteur,
  });
  return (refus: null, avenant: fiche, annuler: annuler);
}

/// Le code MECeF d'une ligne d'avenant, ou « pro-forma » (règle pro-forma du 10/12/2026) : la pièce telle qu'elle est AUJOURD'HUI (une pièce normalisée après l'avenant porte
/// alors son code). [mecefEnService] : l'état du module.
String codeLigneAvenant(Magasin m, Map<String, Object?> ligne, {required bool mecefEnService}) {
  final piece = '${ligne['piece'] ?? ''}';
  if (ligne['sens'] == assLigneAvenantAvoir) {
    final a = m.collection('avoirs').toutes.where((x) => '${x['reference']}' == piece).firstOrNull;
    final code = '${a?['numeroMecef'] ?? a?['codeMecefDgi'] ?? ligne['numeroMecef'] ?? ''}';
    return code.isEmpty ? 'pro-forma' : code;
  }
  final f = m.collection('factures').toutes.where((x) => '${x['numero']}' == piece).firstOrNull;
  if (f == null) return '${ligne['numeroMecef'] ?? ''}'.isEmpty ? 'pro-forma' : '${ligne['numeroMecef']}';
  if (natureFactureImprimee(f, mecefEnService: mecefEnService) == NatureFactureImprimee.proFormaNonNormalisee) return 'pro-forma';
  return '${f['numeroMecef'] ?? ligne['numeroMecef'] ?? ''}';
}
