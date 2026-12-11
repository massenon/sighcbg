import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/service_parametres.dart';
import '../../donnees/magasin.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'stock_commun.dart';
import 'v2_lots.dart';
import 'stock_crud.dart';
import 'v4_filtres.dart';

const _libellesStatutLot = {
  'perime': 'Périmé',
  'alerte': 'Péremption proche',
  'actif': 'Normal'
};

/// `m6-lots` — « Lots & péremptions (FEFO) » : suivi des lots par date de péremption (RG-05), ordre de sortie « premier périmé, premier sorti »,
/// état des produits périmés (retour aux fournisseurs habilités, perte valorisée). L'échéance et le statut se calculent À LA DATE DU JOUR (écart E17/E19
/// de `ECARTS-MAQUETTE.md`) ; archiver ne supprime jamais un lot (RG-14).
class EcranLotsStock extends StatelessWidget with EcranMaquette {
  const EcranLotsStock({super.key});

  @override
  String get titre => 'Lots & péremptions (FEFO)';

  @override
  String get description =>
      'Suivi des lots par date de péremption, application du principe « premier périmé, premier sorti ».';

  @override
  String get regle =>
      'Le rangement applique le principe FEFO (premier périmé, premier sorti). Les alertes sont déclenchées automatiquement dans le préavis de péremption réglé aux Paramètres (90 jours semés, versionné par date). Les produits périmés sont retournés aux fournisseurs habilités (CAME, SoBAPS) et la perte est valorisée en comptabilité.';

  @override
  List<Widget> actionsEntete(BuildContext context) => [
        BoutonSigh(
            libelle: 'État des produits périmés',
            icone: LucideIcons.printer,
            onPressed: () => _imprimerPerimes(context)),
      ];

  static void _imprimerPerimes(BuildContext ctx) {
    final c = ContexteEcran.of(ctx);
    final auj = c.aujourdhui;
    final preavis = preavisPeremption(c.magasin, auj);
    final prods = produitsActifs(c.magasin);
    final perimes = trierStable([
      for (final l in lotsActifs(c.magasin))
        if (statutDuLot(l, auj, preavis: preavis) == 'perime') l
    ], (l) => l['datePeremption']);
    afficherApercu(
        ctx,
        PieceA4(
            titre: 'État des produits périmés',
            sousTitre:
                'Situation au ${dateFR(auj)} — retour fournisseur et valorisation de la perte',
            cartouche: [
              ('Lots concernés', nombre(perimes.length)),
              (
                'Unités totales',
                nombre(sommeChamp(perimes, 'quantiteRestante'))
              ),
              ('Date d’édition', dateFR(auj)),
              ('Établi par', acteur(c).nom),
            ],
            blocs: [
              BlocTableau(TableauEtat(colonnes: [
                ColonneEtat(libelle: 'Produit', valeur: (l) => l['produit']),
                ColonneEtat(libelle: 'N° lot', valeur: (l) => l['numeroLot']),
                ColonneEtat(
                    libelle: 'Péremption',
                    valeur: (l) => dateFiche(l['datePeremption'])),
                ColonneEtat(
                    libelle: 'Quantité',
                    valeur: (l) => l['quantiteRestante'],
                    droite: true),
                ColonneEtat(
                    libelle: 'Valeur perdue',
                    valeur: (l) => mnt(valeurPerdue(l, prods)),
                    droite: true,
                    somme: (l) => valeurPerdue(l, prods)),
                ColonneEtat(
                    libelle: 'Emplacement', valeur: (l) => l['emplacement']),
              ], lignes: perimes)),
            ],
            signatures: const [
              Signature('Le Pharmacien', qualite: PaiQualite.pharmacien),
              Signature('Le Gestionnaire de Stock', qualite: PaiQualite.gestionnaireStock),
              Signature('La Direction',
                  qualite: PaiQualite.daf),
            ],
            reference:
                PieceA4.reference_(auj, ImpressionPoste.prochainNumero()),
            utilisateur: acteur(c).nom,
            edite: auj));
  }

  static void _imprimerLot(BuildContext ctx, Fiche l) {
    final c = ContexteEcran.of(ctx);
    final auj = c.aujourdhui;
    final preavis = preavisPeremption(c.magasin, auj);
    final st = statutDuLot(l, auj, preavis: preavis);
    afficherApercu(
        ctx,
        PieceA4(
            titre: 'Fiche de lot',
            sousTitre: '${l['numeroLot']} — ${l['produit']}',
            cartouche: [
              ('Produit', '${l['produit'] ?? ''}'),
              ('N° lot', '${l['numeroLot'] ?? ''}'),
              ('Date de péremption', dateFiche(l['datePeremption'])),
              ('Quantité restante', nombre(l['quantiteRestante'])),
              ('Emplacement', '${l['emplacement'] ?? ''}'),
              (
                'État',
                st == 'perime'
                    ? 'PÉRIMÉ'
                    : (st == 'alerte' ? 'Péremption proche' : 'Valide')
              ),
            ],
            blocs: [
              BlocTexte(st == 'perime'
                  ? 'Ce lot est périmé. Il doit être retiré de la vente, retourné au fournisseur habilité (CAME ou SoBAPS) et la perte valorisée en comptabilité.'
                  : 'Ce lot doit être servi selon le principe FEFO (premier périmé, premier sorti).'),
            ],
            signatures: const [
              Signature('Le Pharmacien', qualite: PaiQualite.pharmacien),
              Signature('Le Gestionnaire de Stock', qualite: PaiQualite.gestionnaireStock),
            ],
            reference:
                PieceA4.reference_(auj, ImpressionPoste.prochainNumero()),
            utilisateur: acteur(c).nom,
            edite: auj));
  }

  Widget _detail(BuildContext ctx, Fiche l) {
    final cc = ContexteEcran.of(ctx);
    final auj = cc.aujourdhui;
    final preavis = preavisPeremption(cc.magasin, auj);
    final j = joursAvantPeremption(auj, l['datePeremption']);
    return DescListeSigh([
      ('N° lot', Text('${l['numeroLot'] ?? ''}', style: typographieMono)),
      ('Produit', '${l['produit'] ?? ''}'),
      ('Péremption', dateFiche(l['datePeremption'])),
      ('Échéance', texteEcheance(j, preavis: preavis)),
      ('Quantité', nombre(l['quantiteRestante'])),
      ('Emplacement', '${l['emplacement'] ?? ''}'),
      ('État FEFO', _libellesStatutLot[statutDuLot(l, auj, preavis: preavis)]),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final auj = c.aujourdhui;
    final preavis = preavisPeremption(c.magasin, auj);
    final cl = c.magasin.collection('lots');
    return ListenableBuilder(
      listenable: c.magasin.collection('produits'),
      builder: (context, _) => CrudStock(
        collection: cl,
        entite: 'lot',
        entiteP: 'lots',
        prefixeId: 'LOT',
        triInitial: 'datePeremption',
        colonnes: [
          ColonneTableau(
              cle: 'numeroLot',
              libelle: 'N° lot',
              sansCoupure: true,
              texte: (l) => '${l['numeroLot'] ?? ''}',
              rendu: (_, l) =>
                  Text('${l['numeroLot'] ?? ''}', style: typographieMono)),
          const ColonneTableau(cle: 'produit', libelle: 'Produit'),
          ColonneTableau(
              cle: 'datePeremption',
              libelle: 'Péremption',
              sansCoupure: true,
              texte: (l) => dateFiche(l['datePeremption']),
              valeur: (l) => l['datePeremption']),
          ColonneTableau(
              cle: 'restant',
              libelle: 'Échéance',
              droite: true,
              valeur: (l) => joursAvantPeremption(auj, l['datePeremption']),
              texte: (l) {
                final j = joursAvantPeremption(auj, l['datePeremption']);
                return j == null ? '—' : '$j j';
              },
              rendu: (_, l) {
                final j = joursAvantPeremption(auj, l['datePeremption']);
                return badgeEcheance(j, texteEcheance(j, preavis: preavis), preavis: preavis, urgent: seuilClinique(c.magasin, 'stock.delaiEcheanceUrgenteJours', auj));
              }),
          ColonneTableau(
              cle: 'quantiteRestante',
              libelle: 'Quantité',
              droite: true,
              texte: (l) => '${l['quantiteRestante'] ?? ''}',
              valeur: (l) => l['quantiteRestante']),
          const ColonneTableau(cle: 'emplacement', libelle: 'Emplacement'),
          ColonneTableau(
              cle: 'statut2',
              libelle: 'État FEFO',
              valeur: (l) => statutDuLot(l, auj, preavis: preavis),
              texte: (l) => _libellesStatutLot[statutDuLot(l, auj, preavis: preavis)]!,
              rendu: (_, l) {
                final s = statutDuLot(l, auj, preavis: preavis);
                return badgeEtat(s == 'actif' ? 'normal' : s);
              }),
        ],
        filtres: [
          FiltreTableau(
              nom: 'statut',
              libelle: 'État',
              options: const [
                OptionChamp('perime', 'Périmés'),
                OptionChamp('alerte', 'Péremption proche'),
                OptionChamp('actif', 'Valides'),
              ],
              correspond: (l, v) => statutDuLot(l, auj, preavis: preavis) == v),
          // ÉCHÉANCES (06/12/2026) : périmés, sous le délai urgent, jusqu'au préavis, au-delà — les deux délais sont ceux de la clinique (paramètres versionnés).
          FiltreTableau(
              nom: 'echeance',
              libelle: 'Échéance',
              options: [
                for (final t in stkTranchesEcheance)
                  OptionChamp(t, stkLibelleTranche(t, urgent: seuilClinique(c.magasin, 'stock.delaiEcheanceUrgenteJours', auj), preavis: preavis))
              ],
              correspond: (l, v) =>
                  stkTrancheEcheance(joursAvantPeremption(auj, l['datePeremption']), urgent: seuilClinique(c.magasin, 'stock.delaiEcheanceUrgenteJours', auj), preavis: preavis) == v),
          FiltreTableau(
              nom: 'quarantaine',
              libelle: 'Quarantaine',
              options: const [OptionChamp('oui', 'Lots bloqués'), OptionChamp('non', 'Lots en circulation')],
              correspond: (l, v) => stkLotBloque(l) == (v == 'oui')),
          // 08/12/2026 : fournisseur du lot (porté par la réception) et emplacement.
          filtreDistinctV4('_fournisseur', 'Fournisseur du lot', c.magasin.collection('lots').actives, champ: 'fournisseur'),
          filtreDistinctV4('_emplacement', 'Emplacement', c.magasin.collection('lots').actives, champ: 'emplacement'),
        ],
        // QUARANTAINE ET PERTES (06/12/2026) : bloquer un lot (il ne sort plus : ni vente, ni dotation), lever le blocage, ou l'envoyer aux pertes. Motif obligatoire.
        actionsLigneSup: (context, l) => [
          if (stkLotBloque(l)) const BadgeSigh('Bloqué', ton: TonSigh.danger, icone: LucideIcons.lock),
          if (c.droit.editer && !stkLotBloque(l)) BoutonIcone(icone: LucideIcons.lock, libelle: 'Bloquer le lot (quarantaine)', onPressed: () => basculerQuarantaine(context, c, l, bloquer: true)),
          if (c.droit.editer && stkLotBloque(l)) BoutonIcone(icone: LucideIcons.lockOpen, libelle: 'Lever la quarantaine', onPressed: () => basculerQuarantaine(context, c, l, bloquer: false)),
          if (c.droit.editer && nombreOuZero(l['quantiteRestante']) > 0)
            BoutonIcone(
                icone: LucideIcons.packageX,
                libelle: 'Vers les pertes',
                onPressed: () {
                  ToastsSigh.afficher(context, 'Déclarer la perte du lot ${l['numeroLot']} — ${l['produit'] ?? ''}.',
                      type: TypeToast.info, detail: 'À « Pertes, casses & rebuts » : motif, quantité (${nombre(l['quantiteRestante'])} en stock) et procès-verbal de destruction.', duree: const Duration(seconds: 10));
                  c.aller('m6-pertes');
                }),
        ],
        kpis: (ctx, rows) {
          final st = {for (final l in rows) l: statutDuLot(l, auj, preavis: preavis)};
          final perimes = rows.where((l) => st[l] == 'perime').toList();
          return [
            KpiSigh(
                libelle: 'Lots suivis',
                valeur: nombre(rows.length),
                icone: LucideIcons.boxes),
            KpiSigh(
                libelle: 'Périmés',
                valeur: nombre(perimes.length),
                icone: LucideIcons.calendarX,
                ton: TonSigh.danger,
                indice:
                    '${nombre(sommeChamp(perimes, 'quantiteRestante'))} unités à retourner'),
            KpiSigh(
                libelle: 'Péremption sous $preavis j',
                valeur: nombre(rows.where((l) => st[l] == 'alerte').length),
                icone: LucideIcons.clock,
                ton: TonSigh.attention,
                indice: 'Prioriser en sortie (FEFO)'),
            KpiSigh(
                libelle: 'Lots valides',
                valeur: nombre(rows.where((l) => st[l] == 'actif').length),
                icone: LucideIcons.circleCheck,
                ton: TonSigh.succes),
          ];
        },
        champs: (m) => [
          ChampDef(
              nom: 'produitId',
              libelle: 'Produit',
              type: TypeChamp.select,
              requis: true,
              col: ColChamp.plein,
              options: [
                for (final p
                    in trierStable(produitsActifs(m), (p) => p['designation']))
                  OptionChamp('${p['id']}', '${p['designation']}')
              ]),
          const ChampDef(
              nom: 'numeroLot', libelle: 'Numéro de lot', requis: true),
          const ChampDef(
              nom: 'datePeremption',
              libelle: 'Date de péremption',
              type: TypeChamp.date,
              requis: true),
          const ChampDef(
              nom: 'quantiteRestante',
              libelle: 'Quantité restante',
              type: TypeChamp.nombre,
              requis: true),
          const ChampDef(
              nom: 'emplacement',
              libelle: 'Emplacement (rayon / casier)',
              col: ColChamp.plein),
        ],
        valeursInitiales: () => const {},
        transformer: (ctx, v) => transformerLot(
            v, ContexteEcran.of(ctx).aujourdhui, produitsActifs(c.magasin),
            preavis: preavisPeremption(c.magasin, ContexteEcran.of(ctx).aujourdhui)),
        detail: _detail,
        titreDetail: (l) => '${l['numeroLot']}',
        sousTitreDetail: (l) => '${l['produit']}',
        etat: _imprimerLot,
        ongletsSup: (ctx) => [
          OngletDef(
              id: 'fefo',
              libelle: 'Ordre de sortie FEFO',
              construire: (_) {
                final actifs = ordreFefo(cl.actives);
                return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const NoteSigh(
                          'Les lots sont présentés dans l’ordre imposé par le principe FEFO : le lot dont la date de péremption est la plus proche doit être servi en premier.'),
                      const SizedBox(height: 12),
                      TableauSigh(
                        lignes: actifs,
                        taillePage: 20,
                        nomExport: 'ordre-fefo',
                        colonnes: [
                          ColonneTableau(
                              cle: 'rang',
                              libelle: 'Rang',
                              droite: true,
                              triable: false,
                              texte: (l) => '${actifs.indexOf(l) + 1}',
                              rendu: (_, l) => cellule(
                                  '${actifs.indexOf(l) + 1}',
                                  droite: true)),
                          const ColonneTableau(
                              cle: 'produit', libelle: 'Produit'),
                          ColonneTableau(
                              cle: 'numeroLot',
                              libelle: 'N° lot',
                              rendu: (_, l) => Text('${l['numeroLot'] ?? ''}',
                                  style: typographieMono),
                              texte: (l) => '${l['numeroLot'] ?? ''}'),
                          ColonneTableau(
                              cle: 'datePeremption',
                              libelle: 'Péremption',
                              texte: (l) => dateFiche(l['datePeremption']),
                              valeur: (l) => l['datePeremption']),
                          ColonneTableau(
                              cle: 'quantiteRestante',
                              libelle: 'Quantité',
                              droite: true,
                              texte: (l) => '${l['quantiteRestante'] ?? ''}'),
                          const ColonneTableau(
                              cle: 'emplacement', libelle: 'Emplacement'),
                        ],
                      ),
                    ]);
              }),
        ],
      ),
    );
  }
}
