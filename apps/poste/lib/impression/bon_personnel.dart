import 'package:flutter/material.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../donnees/mecef_poste.dart';
import '../kit/kit.dart';
import '../shell/contexte_ecran.dart';
import 'apercu.dart';
import 'identite_poste.dart';
import 'pdf.dart';

/// LE BON DE PRISE EN CHARGE DU PERSONNEL au poste (Direction, 06/12/2026) : interne, NON FISCALISÉ. Deux gestes, sur le circuit du ticket de caisse existant : « Imprimer »
/// (l'aperçu du ticket) et « Télécharger PDF » (fenêtre « Enregistrer sous », nom proposé `Bon_M10_<n°>.pdf`). Le rendu est celui du domaine (`lignesBonPersonnel`) : aucun
/// champ fiscal, l'identité de la clinique est lue dans le magasin à la date du bon.

/// « Imprimer » : l'aperçu du bon sur le rouleau.
Future<void> imprimerBonPersonnel(BuildContext context, EntreeBonPersonnel bon) => afficherApercuTicket(context, entreeBonPersonnel(bon), 'Bon M10 ${bon.numero}');

/// « Télécharger PDF » : rend le chemin écrit, ou `null` si l'agent annule. Une écriture impossible se DIT (refus nommé `BON_M10_PDF_IMPOSSIBLE`), jamais en silence.
Future<String?> telechargerBonPersonnelPdf(BuildContext context, EntreeBonPersonnel bon) async {
  final magasin = ContexteEcran.maybeOf(context)?.magasin;
  final identite = magasin == null ? IdentiteImprimee.semence : identiteImprimeeDe(magasin, bon.date);
  final imprimante = magasin == null ? imprimanteCaisseEnVigueur(largeur: imprimanteLargeurDefautMm) : imprimanteCaisseDuPoste(magasin, bon.date);
  try {
    final p = await PolicesPdf.charger();
    final octets = await pdfTicket(entreeBonPersonnel(bon), 'Bon M10 ${bon.numero}', p, identite: identite, largeurMm: imprimante.largeurMm);
    final chemin = await ImpressionPoste.telecharger(octets, nomFichierBonPersonnel(bon.numero));
    if (!context.mounted) return chemin;
    if (chemin == null) {
      ToastsSigh.afficher(context, 'Téléchargement annulé : aucun fichier n’a été écrit.', type: TypeToast.info);
    } else {
      ToastsSigh.afficher(context, 'Bon de prise en charge téléchargé.', type: TypeToast.succes, detail: chemin);
    }
    return chemin;
  } catch (e) {
    if (context.mounted) {
      ToastsSigh.afficher(context, 'BON_M10_PDF_IMPOSSIBLE : le bon n’a pas pu être écrit.', type: TypeToast.erreur, detail: '$e Choisir un autre dossier, puis recommencer.');
    }
    return null;
  }
}
