import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../kit/validation_poste.dart';
import '../../shell/contexte_ecran.dart';
import '../cfg/tarifs_ecran.dart';
import '../m1/elements_medicaux.dart' show enrichirElementsMedicaux;
import 'stock_commun.dart';
import 'stock_crud.dart';
import 'stock_prix_achat.dart';
import 'v2_commun.dart' show optionsDistinctes;

/// `m6-produits` — « Référentiel produits » : le catalogue de tous les articles gérés. Création et modification en modale (RG-02 : un médicament se
/// vend au prix d'achat, sans marge ; RG-03 : le stock ne devient jamais négatif), archivage annulable (RG-14), fiche en tiroir (fiche, lots FEFO,
/// mouvements), fiche article imprimable. Lecture seule sans le droit d'écrire.
///
/// Le prix d'achat est VERSIONNÉ. À la création il pose la version 1 (`TarifsPoste.creerPrixProduit`) ; à la modification il se LIT (la fiche ne le reçoit plus de ce formulaire) et se change par
/// « Changer le prix d'achat » (date d'effet, motif, Oui ou Non), commande ABSENTE sans le droit d'écrire. La colonne lit la version en vigueur AUJOURD'HUI, jamais la fiche ; un article sans prix en
/// vigueur est « à valoriser » (filtre dédié) et ne se facture pas. Il n'y a pas de prix de vente saisi : il SUIT le prix d'achat d'un médicament (RG-02).
class EcranProduitsStock extends StatelessWidget with EcranMaquette {
  const EcranProduitsStock({super.key});

  @override
  String get titre => 'Référentiel produits';

  @override
  List<Widget> actionsEntete(BuildContext context) => [...actionsImporter(context, 'produits')];

  @override
  String get description =>
      'Catalogue de tous les articles gérés : médicaments, réactifs, consommables, fournitures, entretien, petit matériel et immobilisations.';

  @override
  String get regle =>
      'Le prix de vente des médicaments est égal au prix d’achat : aucune marge bénéficiaire n’est appliquée, sauf exception validée et tracée par la Direction.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    // La valorisation d'une référence SAGE (surcouche `valorisationsSage`) se valide ICI, au produit qu'elle concerne.
    Fiche? valorisationDe(Object? code) =>
        c.magasin.collection('valorisationsSage').actives.where((v) => v['code'] == code).firstOrNull;
    final vp = ValidationPoste(c);
    return ListenableBuilder(
      // la fiche d'un produit lit aussi ses lots et ses mouvements
      listenable: Listenable.merge(
          [
        c.magasin.collection('lots'),
        c.magasin.collection('mouvements'),
        c.magasin.collection('valorisationsSage'),
        c.magasin.collection('tarifs'),
        c.magasin.collection('versionsTarif'),
      ]),
      builder: (context, _) => CrudStock(
        collection: c.magasin.collection('produits'),
        // Modifier le prix d'achat ou le CUMP d'une référence valorisée la remet à valider.
        validation: ValidationCrud('valorisation_sage',
            cible: (p) => valorisationDe(p['code'])?['id'],
            siChange: (avant, apres) => avant['prixAchat'] != apres['prixAchat'] || avant['cump'] != apres['cump']),
        entite: 'produit',
        entiteP: 'produits',
        prefixeId: 'PRD',
        triInitial: 'designation',
        referenceToast: (p) => '${p['code'] ?? ''}',
        colonnes: [
          colCode(),
          colDesignation(),
          const ColonneTableau(cle: 'unite', libelle: 'Unité'),
          // Le prix d'achat EN VIGUEUR aujourd'hui (la version), jamais la fiche ; absent = « à valoriser », jamais zéro.
          ColonneTableau(
              cle: 'prixAchat',
              libelle: 'Prix d’achat',
              droite: true,
              texte: (p) => aValoriser(c, p) ? 'à valoriser' : mnt(achatDuJour(c, p)),
              valeur: (p) => aValoriser(c, p) ? null : nombreOuZero(achatDuJour(c, p)),
              rendu: (_, p) => aValoriser(c, p)
                  ? const Tooltip(message: 'Prix d’achat non renseigné : l’article ne se facture pas.', child: BadgeSigh('à valoriser', ton: TonSigh.attention))
                  : cellule(mnt(achatDuJour(c, p)), droite: true)),
          colMontant('cump', 'CUMP'),
          colStock('stockGros', 'Stock gros'),
          colStock('stockDetail', 'Stock détail'),
          colStock('stock', 'Total'),
          colSeuil(),
          ColonneTableau(
              cle: 'valeur',
              libelle: 'Valeur',
              droite: true,
              valeur: (p) => qte(p['stock']) * qte(p['cump']),
              texte: (p) => mnt(qte(p['stock']) * qte(p['cump'])),
              rendu: (_, p) =>
                  cellule(mnt(qte(p['stock']) * qte(p['cump'])), droite: true)),
          colEtat(),
          ColonneTableau(
              cle: 'valorisation',
              libelle: 'Valorisation',
              triable: false,
              texte: (p) {
                final v = valorisationDe(p['code']);
                return v == null ? '' : (v['aValider'] == true ? 'à valider' : 'validée');
              },
              rendu: (_, p) {
                final v = valorisationDe(p['code']);
                final b = v == null ? null : vp.badge('valorisation_sage', v['id']);
                return b ?? Text('sans objet', style: TextStyle(fontSize: 12, height: 16 / 12, color: JetonsShell.slate300));
              }),
          // DCI et code-barres : une colonne, la DERNIÈRE, pour que la recherche les trouve (06/12/2026).
          ColonneTableau(cle: 'dci', libelle: 'DCI / code-barres', texte: (p) => ['${p['dci'] ?? ''}', '${p['codeBarres'] ?? ''}'].where((x) => x.isNotEmpty).join(' · ')),
        ],
        filtres: [
          FiltreTableau(
              nom: 'categorie',
              libelle: 'Catégorie',
              options: optionsCategories()),
          FiltreTableau(
              nom: 'etat',
              libelle: 'État du stock',
              options: const [
                OptionChamp('rupture', 'En rupture'),
                OptionChamp('critique', 'Sous le seuil'),
                OptionChamp('normal', 'Normal'),
                // 08/12/2026 : le surstock (au-dessus du seuil maximum de la fiche).
                OptionChamp('surstock', 'Surstock (au-dessus du maximum)'),
              ],
              correspond: (p, v) => v == 'surstock' ? stkNiveauStock(p) == 'surstock' : etatStock(p['stock'], p['seuilAlerte']) == v),
          // 08/12/2026 : la conservation (chaîne du froid) de l'article.
          FiltreTableau(
              nom: 'conservation',
              libelle: 'Conservation',
              options: [for (final x in stkConservations) OptionChamp(x.$1, x.$2)],
              correspond: (p, v) => '${p['conservation'] ?? ''}' == v),
          // FILTRES DU 06/12/2026 : forme, groupe de taxe DGI, statut d'assurance. Le code, le code-barres, le nom et la DCI se cherchent dans la barre de recherche
          // (colonnes « Code » et « Désignation », et la colonne « DCI / code-barres »).
          FiltreTableau(nom: 'forme', libelle: 'Forme', options: optionsDistinctes(c.magasin.collection('produits').actives, 'forme')),
          FiltreTableau(nom: 'groupeTaxe', libelle: 'Groupe de taxe DGI', options: optionsDistinctes(c.magasin.collection('produits').actives, 'groupeTaxe')),
          FiltreTableau(
              nom: 'assurance',
              libelle: 'Assurance',
              options: const [OptionChamp('remboursable', 'Remboursable'), OptionChamp('exclu', 'Exclu de l’assurance')],
              correspond: (p, v) => stkStatutAssurance(p) == v),
          // LA LISTE « À VALORISER » : les articles repris avec leur stock mais sans prix d'achat en vigueur.
          FiltreTableau(
              nom: 'valoriser',
              libelle: 'À valoriser',
              options: const [OptionChamp('oui', 'À valoriser (prix d’achat non renseigné)')],
              correspond: (p, v) => aValoriser(c, p)),
        ],
        kpis: (ctx, rows) => [
          KpiSigh(
              libelle: 'Références',
              valeur: nombre(rows.length),
              icone: LucideIcons.package),
          KpiSigh(
              libelle: 'Valeur du stock',
              valeur: money(valeurStock(rows)),
              icone: LucideIcons.wallet,
              ton: TonSigh.info),
          KpiSigh(
              libelle: 'Sous le seuil, hors rupture (stock total)',
              valeur: nombre(rows
                  .where(
                      (p) => sousSeuilHorsRupture(p['stock'], p['seuilAlerte']))
                  .length),
              icone: LucideIcons.trendingDown,
              ton: TonSigh.attention),
          KpiSigh(
              libelle: 'En rupture',
              valeur: nombre(rows.where((p) => qte(p['stock']) == 0).length),
              icone: LucideIcons.circleX,
              ton: TonSigh.danger),
        ],
        champs: (m) => _champs(m, false),
        champsPour: (m, f) => _champs(m, f != null),
        valeursInitiales: () => {
          'categorie': 'medicament',
          'stockGros': '0',
          'stockDetail': '0',
          'seuilAlerte': '10',
          'unite': 'Unité'
        },
        transformer: (_, v) {
          enrichirElementsMedicaux(c.magasin, allergies: patListe(v['allergenes']));
          return _numeriquesV2(transformerProduit(v));
        },
        // À la MODIFICATION la fiche ne reçoit NI prix d'achat NI prix de vente de ce formulaire (ils se proposent : version ajoutée, jamais réécriture). Le calcul du CUMP part du prix tenu.
        transformerExistante: (_, v, existante) {
          enrichirElementsMedicaux(c.magasin, allergies: patListe(v['allergenes']));
          if (existante == null) return _numeriquesV2(transformerProduit(v));
          final f = {..._numeriquesV2(transformerProduit({...v, 'prixAchat': existante['prixAchat'], 'prixVente': existante['prixVente']}))};
          f.remove('prixAchat');
          f.remove('prixVente');
          // INTÉGRITÉ (08/12/2026) : à la modification, les compteurs de stock ne viennent pas du formulaire (ils n'y sont plus) : le stock ne bouge que par un
          // mouvement tracé (réception, transfert, dispensation, perte, inventaire), jamais par la fiche.
          f.remove('stockGros');
          f.remove('stockDetail');
          f.remove('stock');
          return f;
        },
        refuserExistante: (v, existante) => _refuserSeuilsV2(v) ?? _refuserCode(c, v, existante) ?? (existante == null ? _refuserCreation(v) : refuserProduit(v)),
        // La version 1 du prix d'achat naît AVEC la fiche, par la MÊME voie que tout changement de prix.
        apresCreation: (ctx, fiche) {
          final r = tarifsDeLEcran(c).creerPrixProduit(fiche, source: 'Saisi à l’écran « Référentiel produits »');
          return r.ok ? null : 'attention, le prix d’achat n’a pas pu être versionné (${r.refus!.motif})';
        },
        // Deux gestes de ligne : l'HISTORIQUE (une lecture) et le CHANGEMENT du prix d'achat (une écriture, ABSENTE sans le droit de modifier l'écran ET sans le geste réservé « proposer un prix d'achat »).
        actionsLigneSup: (context, p) => [
          BoutonIcone(icone: LucideIcons.history, libelle: 'Historique de prix', onPressed: () => modaleHistoriquePrixAchat(context, c, p)),
          if (c.droit.editer && tarifsDeLEcran(c).peutProposerPrixAchatEcran) BoutonIcone(icone: LucideIcons.banknote, libelle: 'Changer le prix d’achat', onPressed: () => modaleChangerPrixAchat(context, c, p)),
        ],
        detail: detailProduit,
        titreDetail: (p) => '${p['designation']}',
        sousTitreDetail: (p) => '${p['code']}',
        etat: imprimerFicheArticle,
      ),
    );
  }
}

/// Les champs du formulaire : à la création le prix d'achat se saisit (il pose la version 1) ; à la MODIFICATION il est absent (il se propose par « Changer le prix d'achat »).
List<ChampDef> _champs(Magasin m, bool edition) => [
      const ChampDef.section('Identification'),
      const ChampDef(nom: 'code', libelle: 'Code article', requis: true),
      const ChampDef(nom: 'designation', libelle: 'Désignation', requis: true, col: ColChamp.plein),
      ChampDef(nom: 'categorie', libelle: 'Catégorie', type: TypeChamp.select, requis: true, options: optionsCategories()),
      const ChampDef(nom: 'unite', libelle: 'Unité', requis: true, indicatif: 'Comprimé, Flacon, Boîte…'),
      const ChampDef(nom: 'codeBarres', libelle: 'Code-barres', aide: 'Le code lu par la douchette. Facultatif : sans lui, l’étiquette porte le code article.'),
      const ChampDef(nom: 'dci', libelle: 'DCI', indicatif: 'Dénomination commune internationale'),
      ChampDef(nom: 'forme', libelle: 'Forme', indicatif: 'Comprimé, sirop, injectable…', suggestions: [for (final o in optionsDistinctes(m.collection('produits').actives, 'forme')) o.valeur]),
      const ChampDef.section('Fiscalité et assurance'),
      _champGroupeTaxe(m),
      const ChampDef(
          nom: 'assurance',
          libelle: 'Assurance',
          type: TypeChamp.select,
          options: [OptionChamp('', 'Non renseigné'), OptionChamp('remboursable', 'Remboursable'), OptionChamp('exclu', 'Exclu de l’assurance')],
          aide: 'Indicatif : la part de l’assureur d’une pièce est décidée par le contrat (cascade des garanties), à la caisse.'),
      ChampDef.section(edition ? 'Tarification : le prix d’achat se change par « Changer le prix d’achat »' : 'Tarification'),
      if (!edition) ...[
        const ChampDef(
            nom: 'prixAchat',
            libelle: 'Prix d’achat (FCFA)',
            type: TypeChamp.nombre,
            requis: true,
            aide: 'Obligatoire, strictement positif. Sert également de prix de vente pour les médicaments. Un article sans prix d’achat ne se crée pas.'),
        const ChampDef(nom: 'prixVente', libelle: 'Prix de vente (FCFA)', type: TypeChamp.nombre, aide: 'Hors médicament seulement. Vide : égal au prix d’achat.'),
      ],
      const ChampDef(nom: 'cump', libelle: 'CUMP (FCFA)', type: TypeChamp.nombre, aide: 'Calculé automatiquement à chaque entrée en stock.'),
      const ChampDef.section('Stock et rangement'),
      // Le stock de départ se saisit à la création seulement ; ensuite il ne bouge que par un mouvement tracé (08/12/2026).
      if (!edition) ...const [
        ChampDef(nom: 'stockGros', libelle: 'Stock gros', type: TypeChamp.nombre),
        ChampDef(nom: 'stockDetail', libelle: 'Stock détail', type: TypeChamp.nombre),
      ],
      const ChampDef(nom: 'seuilAlerte', libelle: 'Seuil d’alerte', type: TypeChamp.nombre, requis: true),
      const ChampDef(nom: 'seuilMax', libelle: 'Seuil maximum', aide: 'Facultatif. La proposition de commande remonte le stock jusqu’à ce seuil ; vide, elle remonte au seuil d’alerte.'),
      const ChampDef(nom: 'unitesParBoite', libelle: 'Unités par boîte', aide: 'Facultatif. Sans lui, le déconditionnement boîte → unités est refusé.'),
      const ChampDef(nom: 'emplacement', libelle: 'Emplacement (rayon / casier)', col: ColChamp.plein),
      // Conservation (08/12/2026) : un article « Chaîne du froid » rangé hors d'un emplacement froid est signalé à « Étiquetage & emplacements ».
      ChampDef(
          nom: 'conservation',
          libelle: 'Conservation',
          type: TypeChamp.select,
          options: [const OptionChamp('', 'Non renseignée'), for (final x in stkConservations) OptionChamp(x.$1, x.$2)]),
      ChampDef(
          nom: 'allergenes',
          libelle: 'Substances / allergènes concernés',
          type: TypeChamp.multiselect,
          col: ColChamp.plein,
          options: [for (final a in patAllergies) if (a != patAucuneAllergie) OptionChamp(a)],
          saisieLibre: true,
          aide: 'Les allergies du référentiel que ce produit touche : la délivrance est REFUSÉE (ALLERGIE_PATIENT) quand le patient porte l’une d’elles. Une substance saisie ici entre au référentiel des allergies.'),
      ChampDef(
          nom: 'fournisseur',
          libelle: 'Fournisseur habituel',
          type: TypeChamp.select,
          options: [
            for (final f in m.collection('fournisseurs').actives) OptionChamp('${f['code']}', '${f['nom']}')
          ]),
    ];

/// LE GROUPE DE TAXE DGI : choisi parmi les groupes du référentiel de la machine de certification EN VIGUEUR (`referentielsEmcf`) ; sans référentiel chargé, il se
/// saisit en texte libre et l'aide le dit (aucun groupe n'est inventé ici).
ChampDef _champGroupeTaxe(Magasin m) {
  final ref = ReferentielEmcf.enVigueur(m.collection('referentielsEmcf').actives, iso(m.horloge()));
  final groupes = ref?.groupesTaxe ?? const [];
  if (groupes.isEmpty) {
    return const ChampDef(nom: 'groupeTaxe', libelle: 'Groupe de taxe DGI', aide: 'Aucun référentiel de la DGI n’est chargé : le groupe se saisit tel que la DGI le nomme.');
  }
  return ChampDef(nom: 'groupeTaxe', libelle: 'Groupe de taxe DGI', type: TypeChamp.select, options: [
    const OptionChamp('', 'Non renseigné'),
    for (final g in groupes) OptionChamp(g.code, g.libelle.isEmpty ? g.code : '${g.code} — ${g.libelle}')
  ]);
}

/// Les seuils et le conditionnement saisis en texte deviennent des nombres ; vides, ils sont RETIRÉS de la fiche (un seuil vide n'est pas un seuil de zéro).
Map<String, Object?> _numeriquesV2(Map<String, Object?> v) {
  final f = {...v};
  for (final k in const ['seuilMax', 'unitesParBoite']) {
    if (!f.containsKey(k)) continue;
    final n = num.tryParse('${f[k] ?? ''}'.trim().replaceAll(',', '.'));
    f[k] = n;
  }
  return f;
}

/// UN CODE, UN ARTICLE (recette de la spécification du 08/12/2026) : refus NOMMÉ `CODE_PRODUIT_EXISTANT` si un autre article, archivé compris, porte déjà ce code.
String? _refuserCode(ContexteEcran c, Map<String, Object?> v, Fiche? existante) {
  final r = stkRefusCodeProduit(v['code'], c.magasin.collection('produits').toutes.where((f) => !CollectionMagasin.estSupprimee(f)), idCourant: existante?['id']);
  return r == null ? null : '${r.code} : ${r.motif} ${r.geste}';
}

/// Le refus NOMMÉ des seuils (maximum sous le minimum, seuil négatif ou illisible).
String? _refuserSeuilsV2(Map<String, Object?> v) {
  final r = stkRefuserSeuils(v['seuilAlerte'], v['seuilMax'], designation: '${v['designation'] ?? ''}');
  if (r != null) return '${r.code} : ${r.motif} ${r.geste}';
  final u = '${v['unitesParBoite'] ?? ''}'.trim();
  if (u.isNotEmpty && (num.tryParse(u.replaceAll(',', '.')) ?? 0) < 1) return 'CONDITIONNEMENT_ILLISIBLE : « Unités par boîte » est un nombre supérieur ou égal à 1. Corriger la saisie, ou laisser vide.';
  return null;
}

/// À la CRÉATION : le prix d'achat est obligatoire (absent, tiret ou nul : refus NOMMÉ, `PRIX_ACHAT_ABSENT`) et RG-02 s'écrit (un médicament avec un prix de vente différent est refusé en le nommant).
/// Un refus de stock négatif (RG-03) passe avant, comme au registre.
String? _refuserCreation(Map<String, Object?> v) {
  final stock = refuserProduit(v);
  if (stock != null) return stock;
  num? n(Object? x) => x == null || '$x'.trim().isEmpty ? null : num.tryParse('$x'.trim());
  final achat = n(v['prixAchat']), vente = n(v['prixVente']);
  if (achat == null || achat <= 0) {
    final r = tarRefusPrixAchatAbsent(v['code'], v['designation']);
    return '${r.code} : ${r.motif}. ${r.geste}';
  }
  if (v['categorie'] == tarCategorieSansMarge && vente != null && vente != achat) {
    return 'Un médicament se facture au prix d’achat, sans marge : son prix de vente (${nombre(vente)}) ne peut pas différer de son prix d’achat (${nombre(achat)}). Laisser le prix de vente vide.';
  }
  return null;
}
