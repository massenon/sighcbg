import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'blocs_fiche.dart';

/// L'ONGLET « DOCUMENTS » DE LA FICHE FOURNISSEUR (Direction, 23/11/2026) : les documents de la bibliothèque documentaire de l'établissement (`documents`, GED) rattachés à ce fournisseur
/// (nature « Fournisseur », code du fournisseur). Une liste, l'ouverture de la fiche du document, et « Rattacher un document » : un document déjà déposé à la bibliothèque est rattaché au
/// fournisseur (jamais copié : une seule fiche documentaire). Le rattachement est un geste d'ÉCRITURE : commande absente sans le droit de modifier l'écran.
class DocumentsFournisseur extends StatelessWidget {
  const DocumentsFournisseur({super.key, required this.c, required this.fournisseur});
  final ContexteEcran c;
  final Fiche fournisseur;

  bool _rattache(Fiche d) => d['rattachement'] == 'Fournisseur' && '${d['codeRattachement']}' == '${fournisseur['code']}';

  void _ouvrir(BuildContext ctx, Fiche d) => afficherModale<void>(ctx,
      titre: '${d['libelle'] ?? d['reference']}',
      sousTitre: '${d['reference'] ?? ''}',
      corps: DescListeSigh([
        ('Référence', d['reference']),
        ('Libellé', d['libelle']),
        ('Catégorie', qualGedCategorieLabel(d['categorie'])),
        ('Rattaché à', '${d['rattacheA']} (${d['codeRattachement']})'),
        ('Date du document', d['date']),
        ('Format', d['format']),
        ('Version', d['version'] == null ? null : 'v${d['version']}'),
        ('Déposé par', d['deposePar']),
        ('Validation', qualGedValidations['${d['etatValidation']}']?.$1),
      ]),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Bibliothèque documentaire', variante: VarianteBouton.secondaire, onPressed: () {
              fermer();
              c.aller('ged-bibliotheque');
            }),
            BoutonSigh(libelle: 'Fermer', onPressed: fermer),
          ]);

  void _rattacher(BuildContext ctx) {
    final col = c.magasin.collection('documents');
    final candidats = [for (final d in col.actives) if (!_rattache(d)) d];
    final ctl = ControleurFormulaire([
      ChampDef(
          nom: 'document',
          libelle: 'Document de la bibliothèque',
          type: TypeChamp.select,
          recherche: true,
          requis: true,
          options: [for (final d in candidats) OptionChamp('${d['id']}', '${d['reference'] ?? d['id']} — ${d['libelle'] ?? ''}')]),
    ], const {});
    afficherModale<void>(ctx,
        titre: 'Rattacher un document',
        sousTitre: '${fournisseur['nom']}',
        corps: candidats.isEmpty ? const VideSigh('Aucun autre document dans la bibliothèque.', icone: LucideIcons.files) : FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              if (candidats.isNotEmpty)
                BoutonSigh(
                    libelle: 'Rattacher',
                    icone: LucideIcons.paperclip,
                    onPressed: () {
                      final v = ctl.valider();
                      if (v == null) return;
                      final annuler = col.mettreAJour(v['document'], {
                        'rattachement': 'Fournisseur',
                        'rattacheA': fournisseur['nom'],
                        'codeRattachement': fournisseur['code'],
                      });
                      fermer();
                      ToastsSigh.afficher(ctx, 'Document rattaché au fournisseur.', type: TypeToast.succes, annuler: annuler);
                    }),
            ]);
  }

  @override
  Widget build(BuildContext context) {
    final col = c.magasin.collection('documents');
    return ListenableBuilder(
        listenable: col,
        builder: (context, _) {
          final docs = trierPar<Fiche>([for (final d in col.actives) if (_rattache(d)) d], (d) => d['date'], descendant: true);
          return carteFiche(
              'Documents (${docs.length})',
              docs.isEmpty
                  ? const VideSigh('Aucun document rattaché à ce fournisseur.', icone: LucideIcons.files)
                  : MiniTableauSigh(
                      colonnes: [
                        ColonneMini('Référence', (d) => texteFiche(d['reference'])),
                        ColonneMini('Libellé', (d) => texteFiche(d['libelle'])),
                        ColonneMini('Catégorie', (d) => qualGedCategorieLabel(d['categorie'])),
                        ColonneMini('Date', (d) => texteFiche(d['date'])),
                        ColonneMini('Validation', (d) => qualGedValidations['${d['etatValidation']}']?.$1 ?? '—'),
                        ColonneMini('', (d) => '', rendu: (d) => BoutonIcone(key: Key('fiche-doc-ouvrir:${d['id']}'), icone: LucideIcons.eye, libelle: 'Ouvrir', onPressed: () => _ouvrir(context, d))),
                      ],
                      lignes: docs),
              tableau: docs.isNotEmpty,
              actions: [
                if (c.droit.editer)
                  BoutonSigh(key: const Key('fiche-doc-rattacher'), libelle: 'Rattacher un document', icone: LucideIcons.paperclip, variante: VarianteBouton.secondaire, onPressed: () => _rattacher(context)),
              ]);
        });
  }
}
