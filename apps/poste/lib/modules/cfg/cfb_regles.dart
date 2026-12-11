import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'cfa_commun.dart';
import 'cfb_commun.dart';
import 'cfg_regles_versionnees.dart';

/// `cfg-regles` — « Règles métier versionnées » : la matrice de traçabilité (chaque règle du système est rattachée au document de cadrage qui la fonde),
/// les règles de gestion RG-01 → RG-14, et le PARAMÈTRE de valorisation des sorties de stock (prix de vente ou CUMP) avec la mesure de ce qu'il change.
///
/// La méthode vit dans la collection `reglages` (fiche `valorisationSortie`) : une décision de la clinique, pas une préférence d'écran. Prix de vente par
/// défaut, comme l'annotation manuscrite du 30/12/2024 le demandait.
class EcranRegles extends StatelessWidget with EcranMaquette {
  const EcranRegles({super.key});
  @override
  String get titre => 'Règles métier versionnées';
  @override
  String get description => 'Matrice de traçabilité : chaque règle du système est rattachée au document de cadrage qui la fonde.';
  @override
  String get regle =>
      'Chaque donnée issue d’un document de cadrage est reliée à sa source. Une nouvelle note de service crée une nouvelle version : l’historique antérieur demeure intact.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return ListenableBuilder(
        listenable: Listenable.merge([c.magasin.collection('analyses'), c.magasin.collection('produits'), c.magasin.collection('comptes'), c.magasin.collection('documentsFiscaux')]),
        builder: (ctx, _) => cfaPile([
              cfaLectureSeule(c),
              const _CarteValorisation(),
              _carteFamilles(c),
              cfaKpis(cfbKpisRegles(statuts: _statuts(c))),
              _tableMatrice(context, c),
              _tableRegles(context, c),
              // Configuration v2 (07/12/2026) : les règles versionnées se LISENT dans les paramètres réels (statut, date d'effet, auteur, historique), plus dans un tableau figé.
              const CarteReglesVersionnees(),
            ]));
  }

  /// Le nombre de lignes en base du document source [s] (`null` : document non dérivé d'une collection) : un catalogue ou un plan comptable lit sa collection, la baseline financière
  /// lit le classeur importé ([cpcClasseurImporte]).
  static int? _lignes(CfbSource s, ContexteEcran c) {
    final col = cfbCollectionDeSource(s);
    if (col == null) return null;
    if (col == 'documentsFiscaux') return cpcClasseurImporte ? 1 : 0;
    return c.magasin.collection(col).actives.length;
  }

  /// Les statuts effectifs des documents sources, DÉRIVÉS des données présentes en base (Direction, 02/12/2026) : « Intégré » quand les lignes sont là, « À importer » quand la base est vide.
  static List<String> _statuts(ContexteEcran c) => [for (final s in cfbSourcesVerite) cfbStatutDeriveDesDonnees(s, lignes: _lignes(s, c))];

  /// Le nom d'un document source : le nombre de lignes d'un catalogue tarifaire est celui de la base, pas un nombre écrit au registre ([cfbNomDocument]).
  static String _nomDocument(CfbSource s, ContexteEcran c) => cfbNomDocument(s, lignes: s.module == 'M5' ? c.magasin.collection('analyses').actives.length : c.magasin.collection('produits').actives.length);

  Widget _carteFamilles(ContexteEcran c) => ListenableBuilder(
      listenable: c.magasin.collection('produits'),
      builder: (ctx, _) => CarteSigh(
          titre: 'Groupes et familles d’articles',
          child: cfaPile([
            // Retiré (Direction, 24/11/2026, image 142) : note « Les familles viennent du document… » (groupes = proposition soumise à la Direction).
            MiniTableauSigh(colonnes: [
              ColonneMini('Groupe', (r) => '${r['groupe']}'),
              ColonneMini('Famille', (r) => '${r['famille']}'),
              ColonneMini('Articles', (r) => nombre(r['articles']), droite: true),
              ColonneMini('Quantité en stock', (r) => nombre(r['quantite']), droite: true),
              ColonneMini('Valeur', (r) => money(r['valeur'], avecDevise: false), droite: true),
            ], lignes: [
              for (final l in cfbParFamille(c.magasin.collection('produits').actives))
                {'groupe': l.groupe, 'famille': l.famille, 'articles': l.articles, 'quantite': l.quantite, 'valeur': l.valeur}
            ]),
          ], espace: 12)));

  Widget _tableMatrice(BuildContext context, ContexteEcran c) => TableauSigh(
        titre: 'Matrice « document collecté → rôle dans le logiciel »',
        lignes: [
          for (final (i, s) in cfbSourcesVerite.indexed)
            {'document': sansMentionNoteService(_nomDocument(s, c), siVide: 'Note de service'), 'devient': s.devient, 'module': s.module, 'ecran': s.ecran, 'statut': _statuts(c)[i]}
        ],
        taillePage: 20,
        nomExport: 'sources-verite',
        colonnes: [
          const ColonneTableau(cle: 'document', libelle: 'Document collecté'),
          const ColonneTableau(cle: 'devient', libelle: 'Devient dans le logiciel'),
          ColonneTableau(cle: 'module', libelle: 'Module', rendu: (_, s) => BadgeSigh('${s['module']}', ton: TonSigh.navy)),
          ColonneTableau(
              cle: 'ecran',
              libelle: 'Écran',
              texte: (s) => cfaVrai(s['ecran']) ? 'Ouvrir' : '—',
              rendu: (_, s) => cfaVrai(s['ecran'])
                  ? BoutonSigh(libelle: 'Ouvrir', variante: VarianteBouton.secondaire, taille: TailleBouton.sm, onPressed: () => c.aller('${s['ecran']}'))
                  : const Text('—', style: TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate400))),
          ColonneTableau(cle: 'statut', libelle: 'Statut', rendu: (_, s) => BadgeSigh('${s['statut']}', ton: cfaTon(cfbTonStatutSource('${s['statut']}')))),
        ],
      );

  Widget _tableRegles(BuildContext context, ContexteEcran c) => TableauSigh(
        titre: 'Règles de gestion transversales',
        lignes: [
          for (final r in cfbReglesGestion) {'code': r.code.replaceFirst('RG-', ''), 'regle': r.regle, 'module': r.module, 'ecran': r.ecran}
        ],
        taillePage: 20,
        nomExport: 'regles-gestion',
        colonnes: [
          ColonneTableau(
              cle: 'code',
              libelle: 'Code',
              sansCoupure: true,
              rendu: (_, r) => Text('${r['code']}',
                  style: const TextStyle(fontFamily: 'LiberationMono', fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w600, color: JetonsShell.navy800))),
          const ColonneTableau(cle: 'regle', libelle: 'Règle appliquée'),
          ColonneTableau(cle: 'module', libelle: 'Module', rendu: (_, r) => BadgeSigh('${r['module']}', ton: TonSigh.navy)),
          ColonneTableau(
              cle: 'ecran',
              libelle: 'Écran d’application',
              texte: (r) => 'Voir',
              rendu: (_, r) => BoutonSigh(libelle: 'Voir', variante: VarianteBouton.secondaire, taille: TailleBouton.sm, onPressed: () => c.aller('${r['ecran']}'))),
        ],
        actions: [
          BoutonSigh(
              libelle: 'Imprimer la matrice',
              icone: LucideIcons.printer,
              variante: VarianteBouton.secondaire,
              taille: TailleBouton.sm,
              onPressed: () => _imprimer(context, c)),
        ],
      );

  void _imprimer(BuildContext context, ContexteEcran c) => cfaImprimer(context,
      titre: 'Matrice de traçabilité des règles métier',
      sousTitre: 'Documents de cadrage et règles de gestion appliquées',
      cartouche: [
        ('Documents sources', nombre(cfbSourcesVerite.length)),
        ('Règles de gestion', nombre(cfbReglesGestion.length)),
        ('Date d’édition', dateFR(c.aujourdhui)),
        ('Établi par', acteur(c).nom),
      ],
      blocs: [
        BlocTableau(
            TableauEtat(colonnes: [
              ColonneEtat(libelle: 'Document collecté', valeur: (l) => l['document']),
              ColonneEtat(libelle: 'Devient dans le logiciel', valeur: (l) => l['devient']),
              ColonneEtat(libelle: 'Module', valeur: (l) => l['module']),
              ColonneEtat(libelle: 'Statut', valeur: (l) => l['statut']),
            ], lignes: [
              for (final (i, s) in cfbSourcesVerite.indexed)
                {'document': sansMentionNoteService(_nomDocument(s, c), siVide: 'Note de service'), 'devient': s.devient, 'module': s.module, 'statut': _statuts(c)[i]}
            ]),
            titre: 'Documents collectés et leur rôle dans le logiciel'),
        BlocTableau(
            TableauEtat(colonnes: [
              ColonneEtat(libelle: 'Code', valeur: (l) => l['code']),
              ColonneEtat(libelle: 'Règle appliquée', valeur: (l) => l['regle']),
              ColonneEtat(libelle: 'Module', valeur: (l) => l['module']),
            ], lignes: [
              for (final r in cfbReglesGestion) {'code': r.code.replaceFirst('RG-', ''), 'regle': r.regle, 'module': r.module}
            ]),
            titre: 'Règles de gestion transversales'),
      ],
      signatures: const [cfaSignDa, cfaSignDm]);
}

/// La carte « Valorisation des sorties de stock » : deux méthodes, celle en vigueur, la MESURE de ce qu'elle change sur le stock détenu.
class _CarteValorisation extends StatelessWidget {
  const _CarteValorisation();

  Future<void> _basculer(BuildContext ctx, ContexteEcran c, (String, String, String) o, String courante) async {
    if (o.$1 == courante || !c.droit.editer) return;
    final (titre, message) = cfbConfirmationValorisation(o);
    final ok = await confirmerSigh(ctx, titre: titre, message: message, libelleOk: 'Appliquer');
    if (!ok || !ctx.mounted) return;
    cfbPoserReglage(c.magasin, 'valorisationSortie', o.$1);
    c.magasin.journaliser('Paramétrage', 'M6', 'Valorisation des sorties', o.$1, {'methode': courante}, {'methode': o.$1});
    ToastsSigh.afficher(ctx, 'Sorties valorisées au ${o.$2.toLowerCase()}.', type: TypeToast.succes, detail: 'Applicable aux prochaines sorties de stock.');
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final produits = c.magasin.collection('produits');
    return ListenableBuilder(
        listenable: Listenable.merge([c.magasin.collection('reglages'), produits]),
        builder: (ctx, _) {
          final methode = '${cfbReglage(c.magasin, 'valorisationSortie', cfbValorisationDefaut)}';
          final actifs = produits.actives;
          final (p1, p2) = cfbTextesEffet(cfbEffetValorisation(actifs), actifs.length);
          return CarteSigh(
              titre: 'Valorisation des sorties de stock',
              child: cfaPile([
                cfbNote(
                    'Annotation manuscrite de la réunion du 30/12/2024 : « Paramétrer pour que les produits sortent au Prix de Vente et non au CUMP ». La Direction demandait un paramètre — le voici, avec la mesure de ce qu’il change.',
                    icone: LucideIcons.fileCheck2),
                cfaPile([
                  for (final o in cfbOptionsValorisation) _ligneOption(ctx, c, o, methode),
                ], espace: 8),
                Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: JetonsShell.slate50, borderRadius: BorderRadius.circular(8), border: Border.all(color: JetonsShell.slate200)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('EFFET MESURÉ SUR LE STOCK DÉTENU',
                          style: TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w600, letterSpacing: 0.6, color: JetonsShell.slate500)),
                      const SizedBox(height: 4),
                      Text(p1, style: const TextStyle(fontSize: 14, height: 20 / 14, color: JetonsShell.slate700)),
                      const SizedBox(height: 4),
                      Text(p2, style: const TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate500)),
                    ])),
              ], espace: 12));
        });
  }

  Widget _ligneOption(BuildContext ctx, ContexteEcran c, (String, String, String) o, String methode) {
    final actif = o.$1 == methode;
    return InkWell(
        key: Key('cfb:valo:${o.$1}'),
        borderRadius: BorderRadius.circular(8),
        // Sans le droit d'écrire, la méthode se LIT mais ne se bascule pas : la commande est absente (la maquette, elle, laisse tout profil la changer — E884).
        onTap: c.droit.editer ? () => _basculer(ctx, c, o, methode) : null,
        child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: actif ? JetonsShell.navy50 : Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: actif ? JetonsShell.navy400 : JetonsShell.slate200)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                  width: 20,
                  height: 20,
                  margin: const EdgeInsets.only(top: 2),
                  decoration: BoxDecoration(shape: BoxShape.circle, color: actif ? JetonsShell.navy700 : Colors.transparent, border: Border.all(color: actif ? JetonsShell.navy700 : JetonsShell.slate300, width: 2)),
                  child: actif ? const Icon(LucideIcons.check, size: 12, color: Colors.white) : null),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(o.$2, style: const TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600, color: JetonsShell.slate800)),
                const SizedBox(height: 2),
                Text(o.$3, style: const TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate500)),
              ])),
              if (actif) ...[const SizedBox(width: 12), const BadgeSigh('En vigueur', ton: TonSigh.succes)],
            ])));
  }
}
