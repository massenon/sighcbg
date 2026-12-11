import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/facture_sortie_poste.dart';
import '../../donnees/magasin.dart';
import '../../donnees/prestations_sejour_poste.dart';
import '../../donnees/tarifs_poste.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';

/// LA FACTURE DE SORTIE, côté écran (Direction, 02/12/2026) : ce qui se dit autour de la proposition, commun à « Sorties d'hospitalisation » et aux autres services (bloc, maternité, observation,
/// urgences, ambulatoire). Aucune règle ici : le domaine classe, l'écran dit.

/// Ce qui est DÉJÀ facturé ou réglé (exclu de la facture) et ce qui est SANS PRIX (signalé avec son refus nommé), sous la proposition.
Widget notesPrestations(List<HosPrestationEcartee> dejaFacturees, List<HosPrestationSansPrix> sansPrix) {
  if (dejaFacturees.isEmpty && sansPrix.isEmpty) return const SizedBox.shrink();
  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    if (dejaFacturees.isNotEmpty) ...[
      const SizedBox(height: 8),
      NoteSigh(
          'Non repris (déjà facturé ou réglé) : ${[for (final x in dejaFacturees) '${x.designation} — ${x.motif}'].join(' ; ')}.',
          key: const Key('sortie:deja'),
          ton: TonSigh.info,
          icone: LucideIcons.circleCheck),
    ],
    if (sansPrix.isNotEmpty) ...[
      const SizedBox(height: 8),
      NoteSigh(
          'Sans prix, non facturé automatiquement : ${[for (final x in sansPrix) '${x.designation} — ${x.refus.code}'].join(' ; ')}. ${sansPrix.first.refus.geste}',
          key: const Key('sortie:sansprix'),
          ton: TonSigh.attention,
          icone: LucideIcons.triangleAlert),
    ],
  ]);
}

/// « Établir la facture de sortie » d'un parcours SANS admission (bloc ambulatoire, urgences, observation, consultation) : la facture des prestations non facturées du patient, ou rien quand
/// tout est déjà réglé. [services] borne les services concernés (`null` : tous).
Widget blocFacturePrestations(BuildContext ctx, ContexteEcran c, {required Object? patientId, Set<String>? services, String libelle = 'Établir la facture de sortie', Key? cle}) {
  final r = PrestationsSejourPoste.proposerAmbulatoire(c.magasin, patientId, jour: c.aujourdhui, services: services);
  final peutFacturer = (c.donnees?.matrice.peutVoir(c.role, 'm8-facturation') ?? true) && c.droit.editer;
  if (!r.ok) {
    final x = r.refus!;
    return NoteSigh('Facture de sortie : rien à facturer. ${x.motif} (${x.code}) ${x.geste}', ton: TonSigh.neutre, icone: LucideIcons.receipt);
  }
  final f = r.facture!;
  final cl = f.classement;
  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    NoteSigh('Facture de sortie proposée : ${f.lignes.length} ligne(s), ${money(f.total)}. Chaque ligne est au prix du référentiel à sa date.', icone: LucideIcons.receipt),
    notesPrestations(cl.dejaFacturees, cl.sansPrix),
    if (peutFacturer) ...[
      const SizedBox(height: 8),
      Align(
          alignment: Alignment.centerLeft,
          child: BoutonSigh(
              key: cle ?? const Key('prestations:facture'),
              libelle: libelle,
              icone: LucideIcons.receipt,
              variante: VarianteBouton.secondaire,
              onPressed: () {
                FactureSortiePoste.deposerPrestations(patientId, f);
                Navigator.of(ctx).maybePop();
                c.aller('m8-facturation');
              })),
    ],
  ]);
}

/// La commande de FIN DE PRISE EN CHARGE d'un patient SANS admission (Direction, 03/12/2026) : « Facturer la consultation », « Facturer les urgences », « Facturer les soins ambulatoires ».
/// Même moteur que la facture de sortie (`hosFactureFinPriseEnCharge`) : ce qui a été réellement consommé le jour du parcours et pas encore facturé, au prix du référentiel. Un refus se dit
/// avec son code (SORTIE_DEJA_FACTUREE, AUCUNE_PRESTATION_A_FACTURER, LIGNE_SANS_CODE, LIGNE_SANS_PRIX) et son geste. La commande est ABSENTE (jamais grisée) de qui n'a pas le droit d'écrire
/// ou n'a pas accès à la facturation ; elle l'est aussi quand rien ne se facture (le refus est dit à la place).
Widget blocFactureFinPriseEnCharge(BuildContext ctx, ContexteEcran c,
    {required HosTypePriseEnCharge type, required Object? patientId, DateTime? jour, Key? cle}) {
  final r = PrestationsSejourPoste.proposerFinPriseEnCharge(c.magasin, type, patientId, aujourdhui: c.aujourdhui, jour: jour);
  final peutFacturer = (c.donnees?.matrice.peutVoir(c.role, 'm8-facturation') ?? true) && c.droit.editer;
  if (!r.ok) {
    final x = r.refus!;
    return NoteSigh('${type.libelleCommande} : rien à facturer. ${x.motif} (${x.code}) ${x.geste}',
        key: const Key('fin-prise-en-charge:refus'), ton: TonSigh.neutre, icone: LucideIcons.receipt);
  }
  final f = r.facture!;
  final cl = f.classement;
  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    NoteSigh('Facture proposée : ${f.lignes.length} ligne(s), ${money(f.total)}. Chaque ligne est au prix du référentiel à sa date.', icone: LucideIcons.receipt),
    notesPrestations(cl.dejaFacturees, cl.sansPrix),
    if (peutFacturer) ...[
      const SizedBox(height: 8),
      Align(
          alignment: Alignment.centerLeft,
          child: BoutonSigh(
              key: cle ?? Key('fin-prise-en-charge:${type.code}'),
              libelle: type.libelleCommande,
              icone: LucideIcons.receipt,
              variante: VarianteBouton.secondaire,
              onPressed: () {
                FactureSortiePoste.deposerPrestations(patientId, f, service: type.code);
                Navigator.of(ctx).maybePop();
                c.aller('m8-facturation');
              })),
    ],
  ]);
}

/// Les prestations tarifées du référentiel (actes), pour le champ « Prestation tarifée » des enregistrements d'un séjour (soin, visite, intervention, accouchement). Une première option vide :
/// l'enregistrement sans code n'est pas facturable automatiquement (ligne « sans prix », refus nommé). Le prix n'est pas affiché ici : il se lit au référentiel, à la date de la consommation.
List<OptionChamp> optionsPrestationsTarifees(Magasin m, {DateTime? jour}) => [
      const OptionChamp('', '— aucune (non facturable automatiquement) —'),
      for (final a in TarifsPoste.actes(m, aujourdhui: jour ?? m.horloge())) OptionChamp('${a['code']}', '${a['libelle']} (${a['code']})'),
    ];

/// Le champ « Prestation tarifée » : facultatif, rétro-compatible (absent, la ligne est signalée sans prix).
ChampDef champPrestationTarifee(Magasin m, {String nom = 'codePrestation', String libelle = 'Prestation tarifée (facture de sortie)'}) => ChampDef(
    nom: nom,
    libelle: libelle,
    type: TypeChamp.select,
    col: ColChamp.plein,
    aide: 'Le code de la prestation du référentiel des prix : la facture de sortie la reprend au prix en vigueur à la date. Vide : la ligne est signalée « sans prix », jamais facturée à zéro.',
    options: optionsPrestationsTarifees(m));
