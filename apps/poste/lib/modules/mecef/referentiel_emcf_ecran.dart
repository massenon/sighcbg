import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/referentiel_emcf_poste.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';

/// « MODIFIER LE RÉFÉRENTIEL e-MCF » (décision de l'utilisateur, 10/12/2026) : sur le modèle des listes réglables (`gererListeReglable`), une COPIE DE TRAVAIL de la version en
/// vigueur où l'on AJOUTE une entrée (code et libellé), MODIFIE son libellé, l'ARCHIVE (RG-14 : jamais supprimer) ou la RESTAURE, pour chacune des quatre listes. Rien n'est écrit tant
/// qu'on n'enregistre pas ; l'enregistrement est UNE NOUVELLE VERSION datée (date d'effet, source, motif), écrite par `enregistrerReferentielEmcf` et journalisée. Les règles
/// (refus nommés) sont au domaine (`referentielEmcfAjouter`, `…Modifier`, `…Archiver`, `…Restaurer`, `…NouvelleVersion`).
Future<void> modifierReferentielEmcf(BuildContext ctx, ContexteEcran c, ReferentielEmcf? enVigueur) {
  final base = enVigueur ?? ReferentielEmcf(dateEffet: iso(c.aujourdhui), typesFacture: const [], groupesTaxe: const [], groupesAib: const [], modesPaiement: const []);
  final travail = ValueNotifier<ReferentielEmcf>(base);
  final ctl = ControleurFormulaire(const [
    ChampDef(nom: 'dateEffet', libelle: 'En vigueur à partir du', type: TypeChamp.date, requis: true, col: ColChamp.demi, aide: 'Une nouvelle version datée : la version d’avant reste celle des pièces antérieures.'),
    ChampDef(nom: 'source', libelle: 'Source', requis: true, col: ColChamp.demi),
    ChampDef(nom: 'motif', libelle: 'Motif', type: TypeChamp.textarea, col: ColChamp.plein),
  ], {
    'dateEffet': iso(c.aujourdhui),
    'source': base.source,
  });
  var modifie = false;

  void appliquer(BuildContext x, ResultatReferentielEmcf r) {
    if (!r.ok) {
      ToastsSigh.afficher(x, '${r.refus!.code} : ${r.refus!.motif}', type: TypeToast.erreur, detail: r.refus!.geste);
      return;
    }
    modifie = true;
    travail.value = r.referentiel!;
  }

  Future<void> saisir(BuildContext x, String cle, {EntreeEmcf? entree}) async {
    final f = ControleurFormulaire([
      ChampDef(nom: 'code', libelle: 'Code', requis: entree == null, col: ColChamp.demi, aide: entree == null ? 'Le code échangé avec l’e-MCF.' : 'Le code ne se modifie pas : archiver l’entrée et en ajouter une autre.'),
      const ChampDef(nom: 'libelle', libelle: 'Libellé', col: ColChamp.demi),
      if (cle == 'typesFacture') const ChampDef(nom: 'avoir', libelle: 'Type d’avoir (exige la facture d’origine)', type: TypeChamp.case_, col: ColChamp.plein),
    ], {
      'code': entree?.code ?? '',
      'libelle': entree?.libelle ?? '',
      'avoir': entree?.avoir ?? false,
    });
    await afficherModale<void>(x,
        titre: entree == null ? 'Ajouter : ${mecefListesReferentiel[cle]}' : 'Modifier : ${entree.code}',
        taille: TailleModale.sm,
        corps: FormulaireSigh(controleur: f),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('emcf:saisie:ok'),
                  libelle: entree == null ? 'Ajouter' : 'Modifier',
                  icone: LucideIcons.check,
                  onPressed: () {
                    final v = f.valider();
                    if (v == null) return;
                    final r = entree == null
                        ? referentielEmcfAjouter(travail.value, cle, '${v['code'] ?? ''}', libelle: '${v['libelle'] ?? ''}', avoir: v['avoir'] == true)
                        : referentielEmcfModifier(travail.value, cle, entree.code, libelle: '${v['libelle'] ?? ''}', avoir: v['avoir'] == true);
                    appliquer(x, r);
                    if (r.ok) fermer();
                  }),
            ]);
  }

  Widget ligne(BuildContext x, String cle, EntreeEmcf e) => Padding(
      key: Key('emcf:$cle:${e.code}'),
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(children: [
        SizedBox(
            width: 90,
            child: Text(e.code,
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: e.archive ? JetonsShell.slate400 : JetonsShell.slate800, decoration: e.archive ? TextDecoration.lineThrough : null))),
        Expanded(
            child: Text('${e.libelle}${e.avoir ? ' (avoir)' : ''}',
                style: TextStyle(fontSize: 13, color: e.archive ? JetonsShell.slate400 : JetonsShell.slate700, decoration: e.archive ? TextDecoration.lineThrough : null))),
        if (e.archive) ...[
          const Padding(padding: EdgeInsets.only(right: 8), child: BadgeSigh('Archivé')),
          BoutonIcone(key: Key('emcf:restaurer:$cle:${e.code}'), icone: LucideIcons.archiveRestore, libelle: 'Restaurer', onPressed: () => appliquer(x, referentielEmcfRestaurer(travail.value, cle, e.code))),
        ] else ...[
          BoutonIcone(key: Key('emcf:modifier:$cle:${e.code}'), icone: LucideIcons.pencil, libelle: 'Modifier le libellé', onPressed: () => saisir(x, cle, entree: e)),
          BoutonIcone(key: Key('emcf:archiver:$cle:${e.code}'), icone: LucideIcons.archive, libelle: 'Archiver', onPressed: () => appliquer(x, referentielEmcfArchiver(travail.value, cle, e.code))),
        ],
      ]));

  return afficherModale<void>(ctx,
      titre: 'Modifier le référentiel e-MCF',
      sousTitre: 'Ajouter, modifier, archiver une entrée de chaque liste. L’enregistrement crée une nouvelle version datée, diffusée par la mère ; une entrée archivée n’est plus acceptée.',
      taille: TailleModale.lg,
      corps: ValueListenableBuilder<ReferentielEmcf>(
          valueListenable: travail,
          builder: (x, r, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                for (final cle in mecefListesReferentiel.keys) ...[
                  Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 4),
                      child: Row(children: [
                        Expanded(child: Text(mecefListesReferentiel[cle]!, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: JetonsShell.navy900))),
                        BoutonSigh(
                            key: Key('emcf:ajouter:$cle'),
                            libelle: 'Ajouter',
                            icone: LucideIcons.plus,
                            taille: TailleBouton.sm,
                            variante: VarianteBouton.secondaire,
                            onPressed: () => saisir(x, cle)),
                      ])),
                  for (final e in r.liste(cle)) ligne(x, cle, e),
                  for (final e in r.archivees[cle] ?? const <EntreeEmcf>[]) ligne(x, cle, e),
                  if (r.liste(cle).isEmpty && (r.archivees[cle] ?? const []).isEmpty)
                    const Text('Aucune entrée.', style: TextStyle(fontSize: 13, color: JetonsShell.slate500)),
                ],
                const SizedBox(height: 12),
                FormulaireSigh(controleur: ctl),
              ])),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('emcf:enregistrer'),
                libelle: 'Enregistrer la nouvelle version',
                icone: LucideIcons.save,
                onPressed: () {
                  final v = ctl.valider();
                  if (v == null) return;
                  if (!modifie && '${v['source']}'.trim() == base.source && '${v['dateEffet']}' == base.dateEffet) {
                    ToastsSigh.afficher(ctx, 'REFERENTIEL_INCHANGE : le référentiel n’a pas changé.', type: TypeToast.erreur, detail: 'Ajouter, modifier ou archiver une entrée, ou fermer.');
                    return;
                  }
                  final r = referentielEmcfNouvelleVersion(travail.value, dateEffet: '${v['dateEffet']}', source: '${v['source'] ?? ''}');
                  if (!r.ok) {
                    ToastsSigh.afficher(ctx, '${r.refus!.code} : ${r.refus!.motif}', type: TypeToast.erreur, detail: r.refus!.geste);
                    return;
                  }
                  final annuler = enregistrerReferentielEmcf(c.magasin, r.referentiel!, motif: '${v['motif'] ?? ''}', auteur: acteur(c).nom, maintenant: c.aujourdhui);
                  fermer();
                  ToastsSigh.afficher(ctx, 'Nouvelle version du référentiel e-MCF enregistrée.',
                      type: TypeToast.succes, detail: 'En vigueur à partir du ${dateFR(DateTime.parse(r.referentiel!.dateEffet))}.', annuler: annuler);
                }),
          ]);
}
