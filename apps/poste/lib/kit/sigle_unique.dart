import 'package:flutter/material.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../donnees/magasin.dart';
import '../shell/contexte_ecran.dart';
import 'toast.dart';

/// Le branchement d'un écran à la règle « sigle unique » du domaine ([sigleUnique]) : quel champ porte le sigle, quel champ porte le nom, quels champs
/// font qu'un même nom n'est pas le même élément (la direction d'une pièce, le secteur d'une nature). L'écran ne décide de rien : il nomme ses champs.
class SigleUnique {
  const SigleUnique({this.champ = 'sigle', this.champLibelle = 'libelle', this.champsSens = const [], this.entite = 'élément'});

  /// Le champ du sigle ou du code court.
  final String champ;

  /// Le champ du nom (libellé, désignation, raison sociale).
  final String champLibelle;

  /// Les champs du « sens » : direction, secteur, type…
  final List<String> champsSens;

  /// « type de pièce », « secteur »… pour les messages.
  final String entite;
}

/// Applique la règle à la fiche [valeurs] sur le point d'être enregistrée (création ou modification de [existante]) et rend la fiche à écrire, ou
/// `null` après avoir NOMMÉ le refus (un doublon : `SIGLE_DOUBLON`, motif, geste). Une collision ne bloque pas : l'utilisateur en est informé et le
/// sigle suivant libre `SIGLE-n` est attribué. À la modification, un sigle inchangé n'est pas ré-examiné (les collisions déjà présentes se résolvent par
/// le geste « Résoudre les collisions »).
Fiche? appliquerSigleUnique(BuildContext ctx, SigleUnique regle, CollectionMagasin col, Fiche valeurs, Fiche? existante) {
  final saisi = '${valeurs[regle.champ] ?? ''}'.trim();
  if (saisi.isEmpty) return valeurs;
  if (existante != null && sigleNormalise(existante[regle.champ]) == sigleNormalise(saisi)) return valeurs;
  final r = sigleUnique(
      fiche: {...?existante, ...valeurs},
      existants: col.toutes,
      champSigle: regle.champ,
      champLibelle: regle.champLibelle,
      champsSens: regle.champsSens,
      idExistant: existante?['id'],
      nouveau: existante == null);
  final c = ContexteEcran.of(ctx);
  switch (r.verdict) {
    case VerdictSigle.libre:
      return valeurs;
    case VerdictSigle.doublon:
      c.magasin.journaliser('Enregistrement refusé', 'CFG', col.entite ?? col.nom, saisi, null, {'code': r.code, 'motif': r.motif}, succes: false);
      ToastsSigh.afficher(ctx, 'Enregistrement refusé : ce ${regle.entite} existe déjà.',
          type: TypeToast.erreur, detail: '${r.code} : ${r.motif} ${r.geste}', duree: const Duration(seconds: 10));
      return null;
    case VerdictSigle.collision:
      c.magasin.journaliser('Collision de sigle', 'CFG', col.entite ?? col.nom, r.sigle, {regle.champ: saisi}, {regle.champ: r.sigle});
      ToastsSigh.afficher(ctx, 'Sigle déjà utilisé : « ${r.sigle} » attribué.',
          type: TypeToast.attention, detail: r.information, duree: const Duration(seconds: 10));
      return {...valeurs, regle.champ: r.sigle};
  }
}
