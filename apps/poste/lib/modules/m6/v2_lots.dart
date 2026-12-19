import 'package:flutter/material.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'v2_commun.dart';

/// LA QUARANTAINE D'UN LOT (Direction, 06/12/2026) : un lot bloqué ne sort plus — le moteur de délivrance (`lotFefo`) et la dotation (`stkLotsSortables`) l'écartent.
/// Bloquer comme lever exige un motif ; le blocage reste lisible sur la fiche (qui, quand, pourquoi). Rien n'est supprimé (RG-14).
Future<void> basculerQuarantaine(BuildContext ecran, ContexteEcran c, Fiche lot, {required bool bloquer}) async {
  final motif = await demanderMotif(ecran,
      titre: bloquer ? 'Bloquer le lot ${lot['numeroLot']} ?' : 'Lever la quarantaine du lot ${lot['numeroLot']} ?',
      message: bloquer
          ? 'Le lot est mis en quarantaine : il ne sort plus du stock (ni vente, ni dotation) tant que le blocage n’est pas levé.'
          : 'Le lot revient en circulation et reprend sa place dans l’ordre des péremptions.',
      libelleOk: bloquer ? 'Bloquer le lot' : 'Lever la quarantaine',
      dangereux: bloquer);
  if (motif == null || !ecran.mounted) return;
  final col = c.magasin.collection('lots');
  final courant = col.parId(lot['id']) ?? lot;
  try {
    final le = c.aujourdhui.toIso8601String();
    final patch = bloquer ? stkBloquerLot(courant, motif: motif, par: acteur(c).nom, le: le) : stkDebloquerLot(courant, motif: motif, par: acteur(c).nom, le: le);
    final undo = col.mettreAJour(lot['id'], patch);
    c.magasin.journaliser(bloquer ? 'Lot bloqué' : 'Quarantaine levée', 'M6', 'lots', '${lot['numeroLot']}', {'bloque': courant['bloque'] == true}, patch);
    ToastsSigh.afficher(ecran, bloquer ? 'Lot ${lot['numeroLot']} bloqué — il ne sort plus du stock.' : 'Quarantaine levée — le lot ${lot['numeroLot']} circule de nouveau.',
        type: TypeToast.succes, detail: motif, annuler: undo);
  } on StkRefus catch (e) {
    direRefus(ecran, e);
  }
}
