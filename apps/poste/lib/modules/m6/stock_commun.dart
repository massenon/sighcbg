import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../core/service_parametres.dart';
import '../../donnees/magasin.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';

/// Éléments communs aux écrans de stock de M6 (`stock_*.dart`) : cellules, colonnes, fiche produit, état imprimé. Les RÈGLES (état du stock, seuils,
/// échéances, FEFO, valeur au CUMP) sont dans `packages/domaine/lib/src/stock/` ; ce fichier ne fait que les mettre en page.

const typographieMono = TextStyle(
    fontFamily: 'LiberationMono',
    color: JetonsShell.navy800,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w600);

num qte(Object? v) => nombreOuZero(v);
String mnt(Object? v) => money(v, avecDevise: false);
String dateFiche(Object? v) {
  final d = DateTime.tryParse('${v ?? ''}');
  return d == null ? '' : dateFR(d);
}

/// Libellé du badge d'un état du stock (`U.statut`) : rupture, critique, normal.
String libelleEtat(String etat) => statutsMetier[etat]?.$1 ?? etat;

/// L'icône qui accompagne TOUJOURS un état d'alerte du stock : depuis que le rouge est aussi la couleur d'action
/// (charte Baguidi), rupture, seuil et péremption portent icône + libellé, jamais la couleur seule (PRD P1-1).
IconData? iconeEtatStock(String etat) => switch (etat) {
      'rupture' => LucideIcons.circleX,
      'critique' => LucideIcons.trendingDown,
      'perime' => LucideIcons.calendarX,
      'alerte' => LucideIcons.clock,
      'normal' => LucideIcons.circleCheck,
      _ => null,
    };

Widget badgeEtat(String etat) {
  final s = statutsMetier[etat];
  return s == null
      ? statutBadge(etat)
      : BadgeSigh(s.$1, ton: s.$2, icone: iconeEtatStock(etat));
}

/// Cellule de quantité : rouge à zéro, orange sous le seuil (`colStock`). Sans seuil fixé, seul zéro est signalé.
Widget cellule(String texte,
        {Color couleur = JetonsShell.slate700,
        FontWeight poids = FontWeight.w400,
        bool droite = false}) =>
    Text(texte,
        textAlign: droite ? TextAlign.right : TextAlign.left,
        style: TextStyle(
            color: couleur,
            fontSize: 14,
            height: 20 / 14,
            fontWeight: poids,
            fontFeatures: const [FontFeature.tabularFigures()]));

ColonneTableau colCode() => ColonneTableau(
      cle: 'code',
      libelle: 'Code',
      sansCoupure: true,
      texte: (p) => '${p['code'] ?? ''}',
      rendu: (_, p) => Text('${p['code'] ?? ''}', style: typographieMono),
    );

ColonneTableau colDesignation() => ColonneTableau(
      cle: 'designation',
      libelle: 'Désignation',
      texte: (p) =>
          '${p['designation'] ?? ''} ${libelleCategorie(p['categorie'])} ${p['unite'] ?? ''}',
      rendu: (_, p) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('${p['designation'] ?? ''}',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: JetonsShell.slate800,
                    fontSize: 14,
                    height: 20 / 14,
                    fontWeight: FontWeight.w500)),
            Text('${libelleCategorie(p['categorie'])} — ${p['unite'] ?? ''}',
                style: const TextStyle(
                    color: JetonsShell.slate400,
                    fontSize: 12,
                    height: 16 / 12)),
          ]),
    );

ColonneTableau colStock(String cle, String libelle) => ColonneTableau(
      cle: cle,
      libelle: libelle,
      droite: true,
      texte: (p) => nombre(p[cle]),
      valeur: (p) => nombreOuZero(p[cle]),
      rendu: (_, p) {
        final v = qte(p[cle]);
        final couleur = v == 0
            ? JetonsShell.danger600
            : (sousSeuil(v, p['seuilAlerte'])
                ? JetonsShell.warning600
                : JetonsShell.slate700);
        return cellule(nombre(p[cle]),
            couleur: couleur,
            poids: couleur == JetonsShell.slate700
                ? FontWeight.w400
                : FontWeight.w600,
            droite: true);
      },
    );

/// Le seuil d'alerte : un seuil NON FIXÉ s'affiche « — » (jamais un zéro, qui est un seuil).
ColonneTableau colSeuil() => ColonneTableau(
      cle: 'seuilAlerte',
      libelle: 'Seuil',
      droite: true,
      texte: (p) => seuilFixe(p['seuilAlerte']) ? '${p['seuilAlerte']}' : '—',
      valeur: (p) =>
          seuilFixe(p['seuilAlerte']) ? nombreOuZero(p['seuilAlerte']) : null,
      rendu: (_, p) => cellule(
          seuilFixe(p['seuilAlerte']) ? '${p['seuilAlerte']}' : '—',
          droite: true),
    );

ColonneTableau colMontant(String cle, String libelle) => ColonneTableau(
      cle: cle,
      libelle: libelle,
      droite: true,
      texte: (p) => mnt(p[cle]),
      valeur: (p) => nombreOuZero(p[cle]),
      rendu: (_, p) => cellule(mnt(p[cle]), droite: true),
    );

ColonneTableau colEtat() => ColonneTableau(
      cle: 'etat',
      libelle: 'État',
      valeur: (p) => etatStock(p['stock'], p['seuilAlerte']),
      texte: (p) => libelleEtat(etatStock(p['stock'], p['seuilAlerte'])),
      rendu: (_, p) => badgeEtat(etatStock(p['stock'], p['seuilAlerte'])),
    );

List<OptionChamp> optionsCategories() =>
    [for (final c in categoriesProduit) OptionChamp(c.id, c.label)];

/// Le journal des produits et des lots n'a qu'un seul lecteur : l'écran. Il lit toujours les fiches ACTIVES (RG-14 : archiver, jamais supprimer).
List<Fiche> produitsActifs(Magasin m) => m.collection('produits').actives;
List<Fiche> lotsActifs(Magasin m) => m.collection('lots').actives;
List<Fiche> mouvementsActifs(Magasin m) => m.collection('mouvements').actives;

/// Statut d'un lot À LA DATE DU JOUR (écart E19) : `perime`, `alerte` ou `actif`.
String statutDuLot(Fiche l, DateTime auj, {int? preavis}) =>
    statutLot(joursAvantPeremption(auj, l['datePeremption']), preavis: preavis);

TonSigh tonDeBadge(String badge) => switch (badge) {
      'success' => TonSigh.succes,
      'navy' => TonSigh.navy,
      'info' => TonSigh.info,
      'danger' => TonSigh.danger,
      'warning' => TonSigh.attention,
      _ => TonSigh.neutre,
    };

Widget badgeEcheance(int? jours, String texte, {int? preavis, int? urgent}) {
  final teinte = teinteEcheance(jours, preavis: preavis, urgent: urgent);
  if (teinte == 'neutre') {
    return cellule(texte, couleur: JetonsShell.slate600, droite: true);
  }
  // Icône + libellé, jamais la couleur seule (charte Baguidi : le rouge est aussi la couleur d'action).
  return BadgeSigh(texte,
      ton: teinte == 'danger' ? TonSigh.danger : TonSigh.attention,
      icone: teinte == 'danger' ? LucideIcons.calendarX : LucideIcons.clock);
}

/// Bandeau des articles dont le seuil n'a pas été fixé : sans seuil, aucune alerte n'est possible (hors rupture), et un seuil absent n'est PAS un
/// seuil de zéro. Rien n'est affiché quand tous les seuils sont fixés.
Widget? noteSansSeuil(Iterable<Fiche> produits) {
  final sans = sansSeuilFixe(produits).toList();
  if (sans.isEmpty) return null;
  final noms = sans.take(5).map((p) => '${p['designation']}').join(', ');
  return NoteSigh(
      '${sans.length} article(s) sans seuil d’alerte fixé — aucune alerte de seuil n’est possible pour eux (seule la rupture est signalée) : $noms${sans.length > 5 ? '…' : ''}. Le seuil se fixe dans le référentiel produits.',
      ton: TonSigh.attention,
      icone: LucideIcons.triangleAlert);
}

PieceA4 _piece(BuildContext ctx,
    {required String titre,
    required String sousTitre,
    required List<(String, String)> cartouche,
    required List<BlocPiece> blocs,
    required List<Signature> signatures}) {
  final c = ContexteEcran.of(ctx);
  return PieceA4(
      titre: titre,
      sousTitre: sousTitre,
      cartouche: cartouche,
      blocs: blocs,
      signatures: signatures,
      reference:
          PieceA4.reference_(c.aujourdhui, ImpressionPoste.prochainNumero()),
      utilisateur: acteur(c).nom,
      edite: c.aujourdhui);
}

/// `etat` du référentiel produits : la fiche article, avec ses lots classés FEFO.
Future<void> imprimerFicheArticle(BuildContext ctx, Fiche p) {
  final lots = trierStable([
    for (final l in lotsActifs(ContexteEcran.of(ctx).magasin))
      if (l['produitId'] == p['id']) l
  ], (l) => l['datePeremption']);
  return afficherApercu(
      ctx,
      _piece(ctx,
          titre: 'Fiche article',
          sousTitre: '${p['code']} — ${p['designation']}',
          cartouche: [
            ('Code', '${p['code'] ?? ''}'),
            ('Désignation', '${p['designation'] ?? ''}'),
            ('Catégorie', libelleCategorie(p['categorie'])),
            ('Unité', '${p['unite'] ?? ''}'),
            ('Emplacement', '${p['emplacement'] ?? ''}'),
            ('Fournisseur', '${p['fournisseur'] ?? ''}'),
          ],
          blocs: [
            BlocTableau(TableauEtat(colonnes: [
              ColonneEtat(libelle: 'Rubrique', valeur: (r) => r['k']),
              ColonneEtat(
                  libelle: 'Valeur', valeur: (r) => r['v'], droite: true),
            ], lignes: [
              {'k': 'Prix d’achat', 'v': mnt(p['prixAchat'])},
              {'k': 'Prix de vente', 'v': mnt(p['prixVente'])},
              {'k': 'Coût unitaire moyen pondéré (CUMP)', 'v': mnt(p['cump'])},
              {'k': 'Stock gros', 'v': nombre(p['stockGros'])},
              {'k': 'Stock détail', 'v': nombre(p['stockDetail'])},
              {'k': 'Stock total', 'v': nombre(p['stock'])},
              {
                'k': 'Seuil d’alerte',
                'v': seuilFixe(p['seuilAlerte'])
                    ? nombre(p['seuilAlerte'])
                    : 'Non fixé'
              },
              {
                'k': 'Valeur du stock',
                'v': mnt(qte(p['stock']) * qte(p['cump']))
              },
            ])),
            if (lots.isNotEmpty)
              BlocTableau(
                  TableauEtat(colonnes: [
                    ColonneEtat(
                        libelle: 'N° lot', valeur: (l) => l['numeroLot']),
                    ColonneEtat(
                        libelle: 'Péremption',
                        valeur: (l) => dateFiche(l['datePeremption'])),
                    ColonneEtat(
                        libelle: 'Quantité restante',
                        valeur: (l) => l['quantiteRestante'],
                        droite: true),
                    ColonneEtat(
                        libelle: 'Emplacement',
                        valeur: (l) => l['emplacement']),
                  ], lignes: lots),
                  titre: 'Lots en stock (classement FEFO)'),
          ],
          signatures: const [
            Signature('Le Gestionnaire de Stock', qualite: PaiQualite.gestionnaireStock)
          ]));
}

String _ouNonRenseigne(Object? v) => '${v ?? ''}'.trim().isEmpty ? 'Non renseigné' : '$v'.trim();

/// Détail d'un produit (`detailProduit`) : deux KPI, puis trois onglets — fiche, lots (FEFO), mouvements.
Widget detailProduit(BuildContext ctx, Fiche p) {
  final c = ContexteEcran.of(ctx);
  final auj = c.aujourdhui;
  final preavis = preavisPeremption(c.magasin, auj);
  final lots = trierStable([
    for (final l in lotsActifs(c.magasin))
      if (l['produitId'] == p['id']) l
  ], (l) => l['datePeremption']);
  final mvts = trierStable([
    for (final m in mouvementsActifs(c.magasin))
      if (m['produitId'] == p['id']) m
  ], (m) => m['date'], descendant: true);
  final etat = etatStock(p['stock'], p['seuilAlerte']);
  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    KpiGrilleSigh(colonnes: 2, kpis: [
      KpiSigh(
          libelle: 'Stock total',
          valeur: '${nombre(p['stock'])} ${p['unite'] ?? ''}',
          icone: LucideIcons.package,
          ton: etat == 'normal' ? TonSigh.succes : TonSigh.danger),
      KpiSigh(
          libelle: 'Valeur au CUMP',
          valeur: money(qte(p['stock']) * qte(p['cump'])),
          icone: LucideIcons.wallet),
    ]),
    const SizedBox(height: 16),
    OngletsSigh(onglets: [
      OngletDef(
          id: 'fiche',
          libelle: 'Fiche produit',
          construire: (_) => DescListeSigh([
                (
                  'Code article',
                  Text('${p['code'] ?? ''}', style: typographieMono)
                ),
                ('Désignation', '${p['designation'] ?? ''}'),
                ('Catégorie', libelleCategorie(p['categorie'])),
                ('Unité', '${p['unite'] ?? ''}'),
                ('Prix d’achat', money(p['prixAchat'])),
                (
                  'Prix de vente',
                  Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      children: [
                        cellule(money(p['prixVente']),
                            couleur: JetonsShell.slate800,
                            poids: FontWeight.w500),
                        if (p['categorie'] == 'medicament')
                          const BadgeSigh('Sans marge',
                              ton: TonSigh.info),
                      ])
                ),
                ('CUMP', money(p['cump'])),
                ('Stock gros', '${nombre(p['stockGros'])} ${p['unite'] ?? ''}'),
                (
                  'Stock détail',
                  '${nombre(p['stockDetail'])} ${p['unite'] ?? ''}'
                ),
                (
                  'Seuil d’alerte',
                  seuilFixe(p['seuilAlerte'])
                      ? nombre(p['seuilAlerte'])
                      : 'Non fixé — signalé à part'
                ),
                ('Emplacement', '${p['emplacement'] ?? ''}'),
                ('Fournisseur habituel', '${p['fournisseur'] ?? ''}'),
                // GÉNÉRAL & FISCALITÉ (06/12/2026) : ce que la fiche dit de l'article au-delà du stock. Une information absente se dit, elle ne se suppose pas.
                ('Code-barres', _ouNonRenseigne(p['codeBarres'])),
                ('DCI', _ouNonRenseigne(p['dci'])),
                ('Forme', _ouNonRenseigne(p['forme'])),
                ('Groupe de taxe DGI', _ouNonRenseigne(p['groupeTaxe'])),
                (
                  'Assurance',
                  switch (stkStatutAssurance(p)) {
                    'remboursable' => 'Remboursable (indicatif : la part de l’assureur est décidée par le contrat, à la caisse)',
                    'exclu' => 'Exclu de l’assurance (indicatif : la part de l’assureur est décidée par le contrat, à la caisse)',
                    _ => 'Non renseigné',
                  }
                ),
              ])),
      OngletDef(
          id: 'tarification',
          libelle: 'Tarification',
          construire: (_) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                DescListeSigh([
                  ('Prix d’achat', stkPrixAchat(p) == null ? 'À valoriser : l’article ne se facture pas' : money(p['prixAchat'] ?? p['cump'])),
                  ('Coût moyen pondéré (PAMP)', money(p['cump'])),
                  ('Prix de cession', stkPrixAchat(p) == null ? 'À valoriser' : '${money(p['prixVente'] ?? p['prixAchat'])} — égal au prix d’achat'),
                  ('Valeur du stock au coût moyen', money(qte(p['stock']) * qte(p['cump']))),
                ]),
                const SizedBox(height: 12),
                const NoteSigh(
                    'Un médicament se cède au prix d’achat : aucune marge, aucun prix de vente public distinct, aucune « valeur de vente potentielle » différente de la valeur du stock. '
                    'Le prix d’achat se change par « Changer le prix d’achat » (versionné par date).',
                    ton: TonSigh.info),
              ])),
      OngletDef(
          id: 'lots',
          libelle: 'Lots (FEFO)',
          compte: lots.length,
          construire: (_) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                // STOCKS PAR DÉPÔT (06/12/2026) : le magasin, la pharmacie, ce qui est en route entre les deux, et les seuils.
                DescListeSigh([
                  ('Magasin (stock gros)', '${nombre(p['stockGros'])} ${p['unite'] ?? ''}'),
                  ('Pharmacie (stock détail)', '${nombre(p['stockDetail'])} ${p['unite'] ?? ''}'),
                  ('En transit (expédié, non réceptionné)', '${nombre(stkEnTransit(p['id'], c.magasin.collection('transferts').actives))} ${p['unite'] ?? ''}'),
                  ('Seuil minimum', seuilFixe(p['seuilAlerte']) ? nombre(p['seuilAlerte']) : 'Non fixé'),
                  ('Seuil maximum', seuilFixe(p['seuilMax']) ? nombre(p['seuilMax']) : 'Non fixé'),
                  ('Unités par boîte', seuilFixe(p['unitesParBoite']) ? nombre(p['unitesParBoite']) : 'Non renseigné : le déconditionnement est refusé'),
                ]),
                const SizedBox(height: 12),
                lots.isEmpty
              ? const VideSigh('Aucun lot enregistré pour ce produit.',
                  icone: LucideIcons.boxes)
              : MiniTableauSigh(colonnes: [
                  ColonneMini('N° lot', (l) => '${l['numeroLot']}',
                      rendu: (l) => Text('${l['numeroLot']}',
                          style: const TextStyle(
                              fontFamily: 'LiberationMono', fontSize: 12))),
                  ColonneMini(
                      'Péremption', (l) => dateFiche(l['datePeremption'])),
                  ColonneMini('Reste', (l) => nombre(l['quantiteRestante']),
                      droite: true),
                  ColonneMini('État', (l) => '', rendu: (l) {
                    final j = joursAvantPeremption(auj, l['datePeremption']);
                    return BadgeSigh(texteEtatLotFiche(j, preavis: preavis),
                        ton: j != null && j < 0
                            ? TonSigh.danger
                            : (j != null && j <= preavis
                                ? TonSigh.attention
                                : TonSigh.succes),
                        icone: j != null && j < 0
                            ? LucideIcons.calendarX
                            : (j != null && j <= preavis
                                ? LucideIcons.clock
                                : LucideIcons.circleCheck));
                  }),
                  ColonneMini(
                      'Emplacement', (l) => '${l['emplacement'] ?? ''}'),
                  ColonneMini('Quarantaine', (l) => stkLotBloque(l) ? 'Bloqué' : ''),
                ], lignes: lots),
              ])),
      OngletDef(
          id: 'mouvements',
          libelle: 'Mouvements',
          compte: mvts.length,
          construire: (_) => mvts.isEmpty
              ? const VideSigh('Aucun mouvement enregistré.',
                  icone: LucideIcons.arrowLeftRight)
              : MiniTableauSigh(colonnes: [
                  ColonneMini('Date', (m) => dateFiche(m['date'])),
                  ColonneMini('Type', (m) => '', rendu: (m) {
                    final t = typesMouvement
                        .where((x) => x.id == m['type'])
                        .firstOrNull;
                    return BadgeSigh('${m['typeLabel'] ?? m['type'] ?? ''}',
                        ton: tonDeBadge(t?.badge ?? 'neutral'));
                  }),
                  ColonneMini('Quantité', (m) => '${m['quantite'] ?? ''}',
                      droite: true),
                  ColonneMini(
                      'Justificatif', (m) => '${m['justificatif'] ?? ''}'),
                  ColonneMini('Opérateur', (m) => '${m['utilisateur'] ?? ''}'),
                ], lignes: mvts.take(20).toList())),
    ]),
  ]);
}
