import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../kit/kit.dart';

/// LE CRUD GÉNÉRIQUE DES LISTES RÉGLABLES (Direction, 09/12/2026, point L2) : UN composant pour toutes les listes de `listesReglablesCrud` (box des urgences, maladies à
/// déclaration obligatoire, vaccins et doses, maladies chroniques, automates et niveaux, partenaires, motifs de retour, degrés d'urgence, lieux des kits, sources de rappel,
/// types et gravités des événements indésirables). On AJOUTE, on MODIFIE le libellé, on RÉORDONNE, on ARCHIVE (jamais supprimer, RG-14) ou on RESTAURE ; rien n'est écrit tant
/// qu'on n'enregistre pas, et l'enregistrement est UNE nouvelle version datée du réglage (date d'effet, motif), comme tout paramètre. Les règles sont au domaine
/// (`listes_crud.dart`) ; ce composant ne fait que les mettre en page. [enregistrer] écrit la version et rend le refus nommé éventuel (`null` : écrit).
Future<void> gererListeReglable(
  BuildContext ctx, {
  required DefinitionParametre definition,
  required Object? valeur,
  required String dateDuJour,
  required RefusListe? Function(String texte, String dateEffet, String motif) enregistrer,
}) {
  final travail = ValueNotifier<String>(ecrireListeReglable(lireListeReglable(valeur is String && valeur.trim().isNotEmpty ? valeur : definition.defaut)));
  final initial = travail.value;
  // M (09/12/2026, VM-25) : une COMPOSITION de kit porte une quantité par ligne.
  final avecQuantite = listesAvecQuantite.contains(definition.cle);
  final ctl = ControleurFormulaire([
    const ChampDef(nom: 'nouveau', libelle: 'Nouvel élément', col: ColChamp.demi),
    if (avecQuantite) const ChampDef(nom: 'quantite', libelle: 'Quantité', type: TypeChamp.nombre, col: ColChamp.sixieme),
    const ChampDef(
        nom: 'dateEffet',
        libelle: 'Effective à partir du',
        type: TypeChamp.date,
        requis: true,
        col: ColChamp.demi,
        aide: 'Une nouvelle version datée du réglage : la liste d’avant reste celle des pièces antérieures.'),
    const ChampDef(nom: 'motif', libelle: 'Motif', type: TypeChamp.textarea, col: ColChamp.plein),
  ], {'dateEffet': dateDuJour});
  final peutEtreVide = listesReglablesPouvantEtreVides.contains(definition.cle);

  void appliquer(BuildContext c, ResultatListe r) {
    if (!r.ok) {
      ToastsSigh.afficher(c, '${r.refus!.code} : ${r.refus!.motif}', type: TypeToast.erreur, detail: r.refus!.geste);
      return;
    }
    travail.value = r.texte!;
  }

  Future<void> renommer(BuildContext c, ElementListe e) async {
    final f = ControleurFormulaire(const [ChampDef(nom: 'libelle', libelle: 'Libellé', requis: true, col: ColChamp.plein)], {'libelle': e.libelle});
    await afficherModale<void>(c,
        titre: 'Modifier le libellé',
        sousTitre: listeEstCodee(lireListeReglable(travail.value))
            ? 'Le code « ${e.code} » est gardé : les fiches déjà saisies ne changent pas.'
            : 'Les fiches déjà saisies gardent le texte qu’elles ont reçu.',
        taille: TailleModale.sm,
        corps: FormulaireSigh(controleur: f),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('liste:renommer:ok'),
                  libelle: 'Modifier',
                  icone: LucideIcons.check,
                  onPressed: () {
                    final v = f.valider();
                    if (v == null) return;
                    final r = listeRenommer(travail.value, e.cle, v['libelle']);
                    appliquer(c, r);
                    if (r.ok) fermer();
                  }),
            ]);
  }

  Future<void> changerQuantite(BuildContext c, ElementListe e) async {
    final f = ControleurFormulaire(const [ChampDef(nom: 'nouvelleQuantite', libelle: 'Quantité', type: TypeChamp.nombre, requis: true, col: ColChamp.plein)], {'nouvelleQuantite': e.quantite});
    await afficherModale<void>(c,
        titre: 'Changer la quantité',
        sousTitre: e.libelle,
        taille: TailleModale.sm,
        corps: FormulaireSigh(controleur: f),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('liste:quantite:ok'),
                  libelle: 'Modifier',
                  icone: LucideIcons.check,
                  onPressed: () {
                    final v = f.valider();
                    if (v == null) return;
                    final r = listeChangerQuantite(travail.value, e.cle, v['nouvelleQuantite']);
                    appliquer(c, r);
                    if (r.ok) fermer();
                  }),
            ]);
  }

  return afficherModale<void>(ctx,
      titre: 'Gérer la liste : ${definition.libelle.isEmpty ? definition.cle : definition.libelle}',
      sousTitre: 'Ajouter, modifier, réordonner, archiver. Un élément archivé n’est plus proposé ; il reste lisible sur les fiches qui l’utilisent.',
      taille: TailleModale.lg,
      corps: ValueListenableBuilder<String>(
          valueListenable: travail,
          builder: (c, texte, _) {
            final l = lireListeReglable(texte);
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              for (var i = 0; i < l.length; i++)
                Padding(
                    key: Key('liste:element:${l[i].cle}'),
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(children: [
                      SizedBox(width: 28, child: Text('${i + 1}.', style: const TextStyle(fontSize: 13, color: JetonsShell.slate500))),
                      Expanded(
                          child: Text(l[i].libelle,
                              style: TextStyle(fontSize: 14, color: l[i].archive ? JetonsShell.slate400 : JetonsShell.slate700, decoration: l[i].archive ? TextDecoration.lineThrough : null))),
                      if (l[i].quantite != null)
                        Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: Text('× ${l[i].quantite}', key: Key('liste:quantite:${l[i].cle}'), style: const TextStyle(fontSize: 14, color: JetonsShell.slate700))),
                      if (l[i].archive) const Padding(padding: EdgeInsets.only(right: 8), child: BadgeSigh('Archivé')),
                      if (avecQuantite && !l[i].archive)
                        BoutonIcone(key: Key('liste:changer-quantite:${l[i].cle}'), icone: LucideIcons.hash, libelle: 'Changer la quantité', onPressed: () => changerQuantite(c, l[i])),
                      if (i > 0) BoutonIcone(key: Key('liste:monter:${l[i].cle}'), icone: LucideIcons.arrowUp, libelle: 'Monter', onPressed: () => appliquer(c, listeDeplacer(travail.value, l[i].cle, -1))),
                      if (i < l.length - 1)
                        BoutonIcone(key: Key('liste:descendre:${l[i].cle}'), icone: LucideIcons.arrowDown, libelle: 'Descendre', onPressed: () => appliquer(c, listeDeplacer(travail.value, l[i].cle, 1))),
                      BoutonIcone(key: Key('liste:renommer:${l[i].cle}'), icone: LucideIcons.pencil, libelle: 'Modifier le libellé', onPressed: () => renommer(c, l[i])),
                      if (!l[i].archive)
                        BoutonIcone(
                            key: Key('liste:archiver:${l[i].cle}'),
                            icone: LucideIcons.archive,
                            libelle: 'Archiver',
                            onPressed: () => appliquer(c, listeArchiver(travail.value, l[i].cle, peutEtreVide: peutEtreVide)))
                      else
                        BoutonIcone(
                            key: Key('liste:restaurer:${l[i].cle}'), icone: LucideIcons.archiveRestore, libelle: 'Restaurer', onPressed: () => appliquer(c, listeRestaurer(travail.value, l[i].cle))),
                    ])),
              if (l.isEmpty) const Text('Liste vide : la clinique la renseigne.', style: TextStyle(fontSize: 13, color: JetonsShell.slate500)),
              const SizedBox(height: 12),
              FormulaireSigh(controleur: ctl),
              Align(
                  alignment: Alignment.centerLeft,
                  child: BoutonSigh(
                      key: const Key('liste:ajouter'),
                      libelle: 'Ajouter l’élément',
                      icone: LucideIcons.plus,
                      variante: VarianteBouton.secondaire,
                      taille: TailleBouton.sm,
                      onPressed: () {
                        final r = listeAjouter(travail.value, ctl['nouveau'], avecQuantite: avecQuantite, quantite: avecQuantite ? ctl['quantite'] : null);
                        appliquer(c, r);
                        if (r.ok) {
                          ctl.poser('nouveau', '');
                          if (avecQuantite) ctl.poser('quantite', null);
                        }
                      })),
            ]);
          }),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('liste:enregistrer'),
                libelle: 'Enregistrer la nouvelle version',
                icone: LucideIcons.save,
                onPressed: () {
                  if (travail.value == initial) {
                    ToastsSigh.afficher(ctx, 'LISTE_INCHANGEE : la liste n’a pas changé.', type: TypeToast.erreur, detail: 'Ajouter, modifier, réordonner ou archiver un élément, ou fermer.');
                    return;
                  }
                  final v = ctl.valider();
                  if (v == null) return;
                  final refus = enregistrer(travail.value, '${v['dateEffet']}', '${v['motif'] ?? ''}');
                  if (refus != null) {
                    ToastsSigh.afficher(ctx, refus.motif, type: TypeToast.erreur, detail: refus.geste, duree: const Duration(seconds: 10));
                    return;
                  }
                  fermer();
                  ToastsSigh.afficher(ctx, 'Nouvelle version de la liste enregistrée.', type: TypeToast.succes, detail: 'Effective à partir du ${v['dateEffet']}.');
                }),
          ]);
}
