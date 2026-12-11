import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../donnees/tarifs_poste.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';

/// LE GROUPE DE TAXE DGI D'UNE PRESTATION (Configuration v2, 07/12/2026) : une SEULE source, la fiche tarifée (`tarifs`, champ `groupeTaxe`), que « Tarifs et prix », la fiche
/// acte, la fiche analyse, le catalogue de l'imagerie, les types de certificats et les tarifs de consultation lisent et règlent par la même modale. Les codes proposés sont ceux
/// du référentiel e-MCF EN VIGUEUR (semé, « à valider ») ; le groupe reste VIDE par défaut, en attente du comptable. À la caisse, il l'emporte sur la table par catégorie
/// (`mecefGroupeTaxeDeLigne`).

/// Le texte d'une cellule « Groupe de taxe » : le code, ou ce qui manque.
const String texteGroupeTaxeVide = 'À régler (comptable)';
String texteGroupeTaxe(Object? g) => '${g ?? ''}'.trim().isEmpty ? texteGroupeTaxeVide : '${g ?? ''}'.trim();

/// La cellule d'un tableau : le code en clair, ou « À régler (comptable) » en italique.
Widget celluleGroupeTaxe(Object? g) => '${g ?? ''}'.trim().isEmpty
    ? const Text(texteGroupeTaxeVide, style: TextStyle(fontSize: 12, height: 16 / 12, fontStyle: FontStyle.italic, color: JetonsShell.slate500))
    : Text('${g ?? ''}'.trim(), style: const TextStyle(fontSize: 13, height: 18 / 13, fontWeight: FontWeight.w600, color: JetonsShell.slate700));

/// Les groupes de taxe du référentiel e-MCF en vigueur au jour (code et libellé) ; vide quand le référentiel n'est pas chargé.
List<EntreeEmcf> groupesTaxeEnVigueur(Magasin m, DateTime jour) =>
    ReferentielEmcf.enVigueur(m.collection(mecefCollectionReferentiel).actives, tarIso(jour))?.groupesTaxe ?? const [];

/// La fiche tarifée d'un code (code canonique, code d'acte, d'analyse, de grille ou alias), `null` sans fiche.
Fiche? ficheTarifDuCode(Magasin m, Object? code) {
  final k = '${code ?? ''}'.trim();
  if (k.isEmpty) return null;
  final h = TarifsPoste.lire(m);
  final f = h.parCode[k] ?? h.parActe[k] ?? h.parAnalyse[k] ?? h.parGrille[k];
  return f == null ? null : Map<String, Object?>.from(f);
}

/// Le groupe de taxe d'un code de prestation, `null` s'il n'est pas réglé (ou si la prestation n'est pas tarifée).
String? groupeTaxeDuCode(Magasin m, Object? code) => mecefGroupeTaxeDePrestation(ficheTarifDuCode(m, code));

/// La commande « Groupe de taxe » d'une ligne : ABSENTE sans le droit d'éditer l'écran ou sans fiche tarifée.
List<Widget> commandeGroupeTaxe(BuildContext ctx, ContexteEcran c, Object? code, {String? titre}) {
  if (!c.droit.editer || ficheTarifDuCode(c.magasin, code) == null) return const [];
  return [
    BoutonIcone(
        key: Key('groupe-taxe:$code'),
        icone: LucideIcons.receipt,
        libelle: 'Groupe de taxe DGI',
        onPressed: () => modaleGroupeTaxe(ctx, c, '$code', titre: titre)),
  ];
}

/// La modale qui règle le groupe de taxe de la prestation [code] : un code du référentiel e-MCF en vigueur, ou « non réglé ». Écrit sur la fiche tarifée (journalisé, RG-12) ;
/// sur un poste qui ne tient pas la configuration, le refus de la mère se dit.
Future<void> modaleGroupeTaxe(BuildContext ctx, ContexteEcran c, String code, {String? titre}) async {
  final fiche = ficheTarifDuCode(c.magasin, code);
  if (fiche == null) {
    ToastsSigh.afficher(ctx, 'Cette prestation n’est pas au référentiel des prix : la tarifer d’abord à « Tarifs et prix ».', type: TypeToast.erreur);
    return;
  }
  final groupes = groupesTaxeEnVigueur(c.magasin, c.aujourdhui);
  final actuel = mecefGroupeTaxeDePrestation(fiche) ?? '';
  final ctl = ControleurFormulaire([
    ChampDef(
        nom: 'groupeTaxe',
        libelle: 'Groupe de taxe DGI',
        type: TypeChamp.select,
        options: [
          const OptionChamp('', '— Non réglé (à régler par le comptable) —'),
          for (final g in groupes) OptionChamp(g.code, g.libelle.isEmpty ? g.code : '${g.code} — ${g.libelle}'),
          if (actuel.isNotEmpty && !groupes.any((g) => g.code == actuel)) OptionChamp(actuel, '$actuel (hors référentiel en vigueur)'),
        ],
        col: ColChamp.plein,
        aide: 'Il l’emporte, à la caisse, sur la correspondance par catégorie et sur le groupe global. Vide : la correspondance par catégorie s’applique.'),
  ], {'groupeTaxe': actuel});
  await afficherModale<void>(ctx,
      titre: titre ?? 'Groupe de taxe — ${fiche['libelle'] ?? code}',
      taille: TailleModale.sm,
      corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        NoteSigh(
            groupes.isEmpty
                ? 'Le référentiel e-MCF n’est pas chargé : aucun groupe ne peut être proposé (Configuration > Fiscalité, MECeF).'
                : 'Les groupes viennent du référentiel e-MCF en vigueur (à valider). Aucun groupe n’est réglé d’office : le choix revient au comptable.',
            ton: TonSigh.attention,
            icone: LucideIcons.info),
        const SizedBox(height: 12),
        FormulaireSigh(controleur: ctl),
      ]),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('groupe-taxe:enregistrer'),
                libelle: 'Enregistrer',
                icone: LucideIcons.check,
                onPressed: () {
                  final g = '${ctl['groupeTaxe'] ?? ''}'.trim().toUpperCase();
                  try {
                    c.magasin.collection(tarCollectionTarifs).mettreAJour(fiche['id'], {'groupeTaxe': g.isEmpty ? null : g});
                  } on EcritureRefusee catch (e) {
                    ToastsSigh.afficher(ctx, e.motif, type: TypeToast.erreur);
                    return;
                  }
                  fermer();
                  ToastsSigh.afficher(ctx, g.isEmpty ? 'Groupe de taxe retiré : la correspondance par catégorie s’applique.' : 'Groupe de taxe $g réglé.', type: TypeToast.succes);
                }),
          ]);
}
