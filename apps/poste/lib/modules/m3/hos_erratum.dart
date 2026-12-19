import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';

/// L'ERRATUM DATÉ d'un document VALIDÉ (Spécification Hospitalisation & Bloc, Direction, 08/12/2026) : compte rendu opératoire, rapport médical (CRH). Le document verrouillé ne
/// change pas (règle du 07/12/2026) : l'erratum s'y AJOUTE (texte, motif, auteur, instant), se lit à la fiche et s'imprime à la suite. Règle : `hosAjouterErratum`.
/// La commande est ABSENTE sans le droit d'écrire, et sur un document qui n'est pas validé (il se corrige alors directement).
Widget? boutonErratum(BuildContext ctx, ContexteEcran c, String collection, Fiche r, String libelle) => c.droit.editer && hosDocumentVerrouille(r)
    ? BoutonIcone(key: Key('erratum:${r['id']}'), icone: LucideIcons.filePen, libelle: 'Ajouter un erratum daté', onPressed: () => ajouterErratum(ctx, c, collection, r, libelle))
    : null;

/// La modale de l'erratum : texte de la correction et motif, obligatoires.
void ajouterErratum(BuildContext ctx, ContexteEcran c, String collection, Fiche r, String libelle) {
  final ctl = ControleurFormulaire(const [
    ChampDef(nom: 'texte', libelle: 'Correction', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 4, requis: true, col: ColChamp.plein),
    ChampDef(nom: 'motif', libelle: 'Motif de l’erratum', requis: true, col: ColChamp.plein),
  ], const {});
  afficherModale<void>(ctx,
      titre: 'Erratum au $libelle',
      sousTitre: '${r['reference'] ?? r['id']} — le document validé ne change pas : l’erratum s’y ajoute, daté et signé de votre nom.',
      corps: FormulaireSigh(controleur: ctl),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('erratum:ok'),
                libelle: 'Ajouter l’erratum',
                icone: LucideIcons.check,
                onPressed: () {
                  final v = ctl.valider();
                  if (v == null) return;
                  final x = hosAjouterErratum(r, texte: '${v['texte'] ?? ''}', motif: '${v['motif'] ?? ''}', agent: acteur(c).nom, maintenant: c.aujourdhui, texteRiche: '${v['texteRiche'] ?? ''}');
                  if (x.refus != null) {
                    ToastsSigh.afficher(ctx, x.refus!.motif, type: TypeToast.erreur, detail: '${x.refus!.geste} (${x.refus!.code})');
                    return;
                  }
                  final annuler = c.magasin.collection(collection).mettreAJour(r['id'], x.patch!);
                  c.magasin.journaliser('Erratum au $libelle', 'M3', libelle, '${r['reference'] ?? r['id']}', null, (x.patch!['errata'] as List).last as Map<String, Object?>);
                  fermer();
                  ToastsSigh.afficher(ctx, 'Erratum ajouté.', type: TypeToast.succes, detail: '${r['reference'] ?? ''}', annuler: annuler);
                }),
          ]);
}

/// Les errata d'un document, à la fiche (vide : rien).
Widget errataDetail(Fiche r) {
  final e = hosErrata(r);
  if (e.isEmpty) return const SizedBox.shrink();
  return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(key: const Key('erratum:liste'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final x in e)
          NoteSigh('Erratum du ${_quandErratum(x['le'])} par ${x['par']} (${x['motif']}) : ${x['texte']}', ton: TonSigh.attention, icone: LucideIcons.filePen),
      ]));
}

/// Les errata en lignes de texte (impression, à la suite du document).
List<String> errataTexte(Fiche r) => [for (final x in hosErrata(r)) 'Erratum du ${_quandErratum(x['le'])} par ${x['par']} (${x['motif']}) : ${x['texte']}'];

/// Les errata en blocs d'impression : la correction rédigée à l'éditeur riche (RD-N76, 09/12/2026) s'imprime mise en forme sous sa ligne datée ; un erratum d'avant, en texte brut.
List<BlocPiece> errataBlocs(Fiche r) => [
      for (final x in hosErrata(r))
        if (!texteRicheVide('${x['texteRiche'] ?? ''}'))
          ...[BlocTexte('Erratum du ${_quandErratum(x['le'])} par ${x['par']} (${x['motif']}) :'), BlocRiche(texteRicheLignes('${x['texteRiche']}'))]
        else
          BlocTexte('Erratum du ${_quandErratum(x['le'])} par ${x['par']} (${x['motif']}) : ${x['texte']}'),
    ];

/// « 08/12/2026 à 14:05 » depuis un instant ISO (vide si illisible).
String _quandErratum(Object? v) {
  final d = DateTime.tryParse('${v ?? ''}')?.toLocal();
  if (d == null) return '';
  String p(int n) => n.toString().padLeft(2, '0');
  return '${p(d.day)}/${p(d.month)}/${d.year} à ${p(d.hour)}:${p(d.minute)}';
}
