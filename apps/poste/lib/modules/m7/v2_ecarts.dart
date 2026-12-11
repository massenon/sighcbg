import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'besoins_commun.dart';
import 'v2_commandes.dart';
import 'v2_commun.dart';

/// ÉCARTS DE LIVRAISON, DEUXIÈME VAGUE (Direction, 06/12/2026) : un écart est OUVERT par la réception (manquant, endommagé, péremption trop courte, erreur de
/// référence) et se TRAITE : avoir du fournisseur reçu, relivraison du reliquat, clôture. Il vit sur son bon de livraison (`ecarts`) ; les règles sont dans
/// `packages/domaine` (`achats/achats_v2.dart`). Tant qu'il est ouvert, la facture n'est payable qu'à hauteur de ce qui est reçu.

/// L'état des écarts imprimé : le total de la valeur est refait depuis les lignes imprimées.
PieceA4 pieceEtatEcarts(List<Fiche> rows, {required String utilisateur, required DateTime edite, required String reference}) => PieceA4(
      titre: 'État des écarts de livraison',
      sousTitre: 'Réclamations ouvertes, avoirs reçus, relivraisons attendues',
      reference: reference,
      utilisateur: utilisateur,
      edite: edite,
      cartouche: [
        ('Écarts', nombre(rows.length)),
        ('Valeur totale', money(rows.fold<num>(0, (a, r) => a + n(r['valeur'])))),
        ('Date d’édition', dateFR(edite)),
        ('Établi par', utilisateur),
      ],
      blocs: [
        BlocTableau(TableauEtat(colonnes: [
          ColonneEtat(libelle: 'N° BL', valeur: (r) => r['bl']),
          ColonneEtat(libelle: 'Fournisseur', valeur: (r) => r['fournisseur']),
          ColonneEtat(libelle: 'Article', valeur: (r) => r['produit']),
          ColonneEtat(libelle: 'Type', valeur: (r) => r['typeLibelle']),
          ColonneEtat(libelle: 'Quantité', valeur: (r) => qte(r['quantite']), droite: true),
          ColonneEtat(libelle: 'Valeur', valeur: (r) => m(r['valeur']), droite: true, somme: (r) => n(r['valeur'])),
          ColonneEtat(libelle: 'Statut', valeur: (r) => r['statutLibelle']),
        ], lignes: rows)),
      ],
      signatures: const [
        Signature('Le Gestionnaire de Stock', qualite: PaiQualite.gestionnaireStock),
        Signature('La Direction', qualite: PaiQualite.daf),
      ],
    );

/// LA FICHE DE NON-CONFORMITÉ d'un écart : ce qui a été commandé et constaté, à remettre au fournisseur. Signatures lues à l'organigramme.
PieceA4 pieceNonConformite(Fiche e, {required String utilisateur, required DateTime edite, required String reference}) => PieceA4(
      titre: 'FICHE DE NON-CONFORMITÉ',
      sousTitre: 'Écart de livraison — ${e['typeLibelle']}',
      reference: reference,
      utilisateur: utilisateur,
      edite: edite,
      cartouche: [
        ('Fournisseur', '${e['fournisseur'] ?? ''}'),
        ('Bon de livraison', '${e['bl'] ?? ''}'),
        ('Commande', '${e['commande'] ?? '—'}'),
        ('Date de réception', dateDe(e['date'])),
        ('Nature de l’écart', '${e['typeLibelle']}'),
        ('Statut', '${e['statutLibelle']}'),
      ],
      blocs: [
        BlocTableau(TableauEtat(colonnes: [
          ColonneEtat(libelle: 'Article', valeur: (r) => r['produit']),
          ColonneEtat(libelle: 'Unité', valeur: (r) => r['unite'] ?? '—'),
          ColonneEtat(libelle: 'Quantité en écart', valeur: (r) => qte(r['quantite']), droite: true),
          ColonneEtat(libelle: 'Prix d’achat unitaire', valeur: (r) => m(r['prixUnitaire']), droite: true),
          ColonneEtat(libelle: 'Valeur', valeur: (r) => m(r['valeur']), droite: true),
        ], lignes: [
          e
        ])),
        if ('${e['observation'] ?? ''}'.isNotEmpty) BlocTexte('Constat : ${e['observation']}'),
        if ('${e['avoirRef'] ?? ''}'.isNotEmpty) BlocTexte('Avoir du fournisseur : ${e['avoirRef']}'),
        if ('${e['relivraisonRef'] ?? ''}'.isNotEmpty) BlocTexte('Relivraison : bon ${e['relivraisonRef']}'),
        if ('${e['issue'] ?? ''}'.isNotEmpty) BlocTexte('Issue : ${e['issue']}'),
        const BlocTexte('La clinique demande au fournisseur, au choix, un avoir du montant de l’écart ou la relivraison des quantités manquantes ou refusées.', italique: true),
      ],
      signatures: const [
        Signature('Le Gestionnaire de Stock', qualite: PaiQualite.gestionnaireStock),
        Signature('La Direction', qualite: PaiQualite.daf),
        Signature('Le représentant du fournisseur', mention: 'Reçu le'),
      ],
    );

/// Le corps de l'écran `m7-ecarts`.
class CorpsEcarts extends StatelessWidget {
  const CorpsEcarts({super.key});

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('livraisons');
    return ListenableBuilder(
      listenable: col,
      builder: (context, _) {
        final rows = achRegistreEcarts(col.actives);
        final k = achIndicateursEcarts(rows);
        final fournisseurs = ({for (final l in rows) '${l['fournisseur']}'}.toList()..sort());
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // Les quatre indicateurs d'origine, relus sur les écarts de cette vague : « constatés » compte tous les écarts, la « valeur des manquants » ce qui est
          // encore réclamé (ni avoir reçu, ni reliquat livré).
          KpiGrilleSigh(kpis: [
            KpiSigh(libelle: 'Écarts constatés', valeur: nombre(rows.length), icone: LucideIcons.triangleAlert, ton: TonSigh.danger),
            KpiSigh(libelle: 'Livraisons concernées', valeur: nombre({for (final l in rows) '${l['blId']}'}.length), icone: LucideIcons.packageX, ton: TonSigh.attention),
            KpiSigh(libelle: 'Valeur des manquants', valeur: money(k.valeurOuverte), icone: LucideIcons.wallet, ton: TonSigh.danger),
            KpiSigh(libelle: 'Fournisseurs concernés', valeur: nombre(fournisseurs.length), icone: LucideIcons.truck, ton: TonSigh.neutre),
          ]),
          const SizedBox(height: 12),
          Text(
              'Ouverts : ${nombre(k.ouverts)} — relivraisons attendues : ${nombre(k.relivraisons)} — avoirs reçus : ${nombre(k.avoirs)} — clôturés : ${nombre(k.clotures)}',
              key: const Key('ecarts:par-statut'),
              style: const TextStyle(color: JetonsShell.slate500, fontSize: 12)),
          const SizedBox(height: 16),
          const NoteSigh(
              'Un écart ouvert suspend le paiement de sa valeur : la facture du fournisseur n’est payable qu’à hauteur de ce qui est reçu, jusqu’à l’avoir ou la relivraison du reliquat.',
              ton: TonSigh.attention,
              icone: LucideIcons.scale),
          const SizedBox(height: 16),
          TableauSigh(
            titre: 'Écarts entre commande et livraison',
            lignes: rows,
            taillePage: 15,
            nomExport: 'ecarts-livraison',
            proposerImport: false,
            messageVide: 'Aucun écart de livraison constaté.',
            filtres: [
              FiltreTableau(nom: 'fournisseur', libelle: 'Fournisseur', options: [for (final f in fournisseurs) OptionChamp(f)]),
              FiltreTableau(nom: 'type', libelle: 'Type', options: [for (final t in achTypesEcart) OptionChamp(t.$1, t.$2)]),
              FiltreTableau(nom: 'statutEcart', libelle: 'Statut', options: [for (final s in achStatutsEcart) OptionChamp(s.$1, s.$2)]),
              filtrePeriodeAchats(c),
            ],
            actions: [
              BoutonSigh(
                  libelle: 'Éditer l’état des manquants',
                  icone: LucideIcons.printer,
                  taille: TailleBouton.sm,
                  onPressed: () => imprimerPiece(context, (c) => pieceEtatEcarts(rows, utilisateur: acteur(c).nom, edite: c.aujourdhui, reference: refEtat(c)))),
            ],
            colonnes: [
              ColonneTableau(cle: 'bl', libelle: 'N° BL', sansCoupure: true, texte: (x) => '${x['bl']}', rendu: (_, x) => refMono(x['bl'], gras: false)),
              ColonneTableau(
                  cle: 'commande',
                  libelle: 'Commande',
                  sansCoupure: true,
                  texte: (x) => '${x['commande'] ?? ''}',
                  rendu: (_, x) => refMono(x['commande'], gras: false, couleur: JetonsShell.slate500)),
              ColonneTableau(cle: 'date', libelle: 'Date', sansCoupure: true, texte: (x) => dateDe(x['date'])),
              const ColonneTableau(cle: 'fournisseur', libelle: 'Fournisseur'),
              const ColonneTableau(cle: 'produit', libelle: 'Article'),
              ColonneTableau(cle: 'type', libelle: 'Type', texte: (x) => '${x['typeLibelle']}'),
              ColonneTableau(cle: 'commandee', libelle: 'Commandé', droite: true, texte: (x) => x['commandee'] == null ? '—' : qte(x['commandee'])),
              ColonneTableau(cle: 'livree', libelle: 'Livré', droite: true, texte: (x) => x['livree'] == null ? '—' : qte(x['livree'])),
              ColonneTableau(
                  cle: 'quantite',
                  libelle: 'Écart',
                  droite: true,
                  texte: (x) => qte(x['quantite']),
                  rendu: (_, x) => Text(qte(x['quantite']), style: const TextStyle(color: JetonsShell.danger600, fontSize: 14, fontWeight: FontWeight.w600))),
              ColonneTableau(cle: 'valeur', libelle: 'Valeur', droite: true, texte: (x) => m(x['valeur'])),
              ColonneTableau(
                  cle: 'statutEcart',
                  libelle: 'Statut',
                  texte: (x) => '${x['statutLibelle']}',
                  rendu: (_, x) => BadgeSigh('${x['statutLibelle']}', ton: tonStatutEcart(x['statutEcart']))),
            ],
            alClicLigne: (x) => _consulter(context, x),
            // Une commande interdite est ABSENTE : les traitements écrivent, ils demandent le droit d'éditer ; chacun n'existe que dans l'état où il a un sens.
            actionsLigne: (ctx, x) => [
              BoutonIcone(
                  icone: LucideIcons.fileWarning,
                  libelle: 'Fiche de non-conformité',
                  onPressed: () => imprimerPiece(context, (c) => pieceNonConformite(x, utilisateur: acteur(c).nom, edite: c.aujourdhui, reference: refEtat(c)))),
              if (c.droit.editer && const ['ouvert', 'relivraison'].contains(x['statutEcart']))
                BoutonIcone(icone: LucideIcons.receiptText, libelle: 'Avoir reçu', onPressed: () => _avoir(context, x)),
              if (c.droit.editer && x['statutEcart'] == 'ouvert' && '${x['commande'] ?? ''}'.isNotEmpty)
                BoutonIcone(icone: LucideIcons.repeat, libelle: 'Relivraison du reliquat', onPressed: () => _relivraison(context, x)),
              if (c.droit.editer && x['statutEcart'] != 'cloture')
                BoutonIcone(icone: LucideIcons.circleCheck, libelle: 'Clôturer l’écart', onPressed: () => _cloturer(context, x)),
            ],
          ),
        ]);
      },
    );
  }
}

void _consulter(BuildContext ecran, Fiche e) => afficherTiroir<void>(ecran,
    titre: 'Écart — ${e['produit']}',
    sousTitre: '${e['bl']} — ${e['fournisseur'] ?? ''}',
    corps: DescListeSigh([
      ('Bon de livraison', e['bl']),
      ('Commande', e['commande'] ?? '—'),
      ('Date de réception', dateDe(e['date'])),
      ('Fournisseur', e['fournisseur']),
      ('Article', e['produit']),
      ('Type', e['typeLibelle']),
      ('Quantité', qte(e['quantite'])),
      ('Valeur', money(e['valeur'])),
      ('Statut', BadgeSigh('${e['statutLibelle']}', ton: tonStatutEcart(e['statutEcart']))),
      if ('${e['observation'] ?? ''}'.isNotEmpty) ('Constat', e['observation']),
      if ('${e['avoirRef'] ?? ''}'.isNotEmpty) ('Avoir du fournisseur', e['avoirRef']),
      if ('${e['relivraisonRef'] ?? ''}'.isNotEmpty) ('Bon du reliquat', e['relivraisonRef']),
      if ('${e['issue'] ?? ''}'.isNotEmpty) ('Issue', e['issue']),
    ]),
    pied: (_) => [
          BoutonSigh(
              libelle: 'Fiche de non-conformité',
              icone: LucideIcons.printer,
              variante: VarianteBouton.secondaire,
              onPressed: () => imprimerPiece(ecran, (c) => pieceNonConformite(e, utilisateur: acteur(c).nom, edite: c.aujourdhui, reference: refEtat(c)))),
        ]);

/// Applique un traitement à l'écart [e] du registre : le bon est relu VIVANT (il a pu changer), le correctif écrit, le statut de la commande remis d'après ce qui
/// lui reste à livrer. Rend de quoi tout annuler, ou `null` quand le refus a été dit.
VoidCallback? _traiter(BuildContext ecran, Fiche e, String action, {Object? avoirRef, Object? relivraisonRef, Object? motif}) {
  final c = ContexteEcran.of(ecran);
  final col = c.magasin.collection('livraisons');
  final bl = col.parId(e['blId']);
  if (bl == null) {
    dire(ecran, 'Le bon ${e['bl']} n’est plus au registre (archivé) : son écart ne se traite plus.', type: TypeToast.erreur);
    return null;
  }
  final Fiche patch;
  try {
    patch = achTraiterEcart(
        livraison: bl, ecartId: e['ecartId'], action: action, avoirRef: avoirRef, relivraisonRef: relivraisonRef, motif: motif, par: acteur(c).nom, le: iso(c.aujourdhui));
  } on AchRefus catch (x) {
    refuserAch(ecran, x);
    return null;
  }
  final annulerBon = col.mettreAJour(bl['id'], patch);
  final annulerCommande = rafraichirStatutCommande(c.magasin, bl['commandeRef']);
  c.magasin.journaliser('Traitement d’un écart de livraison', 'M7', 'Livraison', '${bl['reference']}', null,
      {'article': e['produit'], 'action': action, if (avoirRef != null) 'avoir': '$avoirRef', if (relivraisonRef != null) 'relivraison': '$relivraisonRef'});
  return () {
    annulerCommande?.call();
    annulerBon();
  };
}

/// « Avoir reçu » : le numéro de l'avoir du fournisseur. Quand une facture du même bon (ou de la même commande) est au registre, l'avoir s'y ENREGISTRE aussi
/// pour la valeur de l'écart (au plus ce qui reste dû) — le lien entre l'écart et l'avoir est le numéro.
void _avoir(BuildContext ecran, Fiche e) {
  final c = ContexteEcran.of(ecran);
  final factures = c.magasin.collection('facturesFournisseurs');
  final liees = [
    for (final f in factures.actives)
      if (('${f['blRef'] ?? ''}'.isNotEmpty && f['blRef'] == e['bl']) || ('${e['commande'] ?? ''}'.isNotEmpty && f['commandeRef'] == e['commande'])) f
  ];
  final ctl = ControleurFormulaire([
    const ChampDef(nom: 'numero', libelle: 'N° de l’avoir du fournisseur', requis: true),
    const ChampDef(nom: 'date', libelle: 'Date de l’avoir', type: TypeChamp.date, requis: true),
    if (liees.isNotEmpty)
      ChampDef(
          nom: 'facture',
          libelle: 'Facture qui reçoit l’avoir',
          type: TypeChamp.select,
          col: ColChamp.plein,
          aide: 'Facultatif : l’avoir de ${money(e['valeur'])} est porté sur la facture choisie et réduit son net à payer.',
          options: [for (final f in liees) OptionChamp('${f['id']}', '${f['reference']} — ${f['numeroFournisseur'] ?? ''} (${money(achTotauxFacture(f).reste)} restent dus)')]),
  ], {
    'date': iso(c.aujourdhui),
    if (liees.length == 1) 'facture': '${liees.single['id']}'
  });
  afficherModale<void>(ecran,
      titre: 'Avoir reçu — ${e['produit']}',
      sousTitre: '${e['bl']} : ${qte(e['quantite'])} ${e['unite'] ?? ''} en écart, ${money(e['valeur'])}',
      corps: FormulaireSigh(controleur: ctl),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                libelle: 'Enregistrer l’avoir',
                icone: LucideIcons.check,
                onPressed: () {
                  final v = ctl.valider();
                  if (v == null) {
                    dire(ecran, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
                    return;
                  }
                  final annulations = <VoidCallback>[];
                  final f = '${v['facture'] ?? ''}'.isEmpty ? null : factures.parId(v['facture']);
                  if (f != null) {
                    final ({Fiche patch, Fiche avoir, List<Fiche> ecritures}) av;
                    try {
                      av = achEnregistrerAvoir(
                          facture: f,
                          saisie: {'numero': v['numero'], 'date': v['date'], 'montant': e['valeur'], 'motif': '${e['typeLibelle']} — ${e['produit']} (${e['bl']})', 'ecart': e['id']},
                          ecritures: c.magasin.collection('ecritures').toutes,
                          exercices: c.magasin.collection('exercices').toutes,
                          compteFournisseur: compteFournisseurAchats(c, v['date']),
                          par: acteur(c).nom);
                    } on AchRefus catch (x) {
                      refuserAch(ecran, x);
                      return;
                    }
                    final posees = poserEcritures(ecran, c, av.ecritures);
                    if (posees == null) return;
                    annulations.add(posees.annuler);
                    annulations.add(factures.mettreAJour(f['id'], av.patch));
                  }
                  final u = _traiter(ecran, e, 'avoir', avoirRef: v['numero']);
                  if (u == null) {
                    for (final a in annulations.reversed) {
                      a();
                    }
                    return;
                  }
                  annulations.add(u);
                  fermer();
                  dire(ecran, 'Avoir ${v['numero']} rattaché à l’écart sur ${e['produit']}.',
                      type: TypeToast.succes,
                      detail: f == null ? 'L’avoir reste à enregistrer sur la facture du fournisseur.' : 'Porté sur la facture ${f['reference']} : ${money(e['valeur'])}.',
                      annuler: () {
                        for (final a in annulations.reversed) {
                          a();
                        }
                      });
                }),
          ]);
}

/// « Relivraison du reliquat » : le fournisseur relivre. Le bon du reliquat s'ANNONCE sur la commande (numéro du bon du fournisseur, date, dépôt) ; l'écart passe
/// « relivraison attendue » et se clôt de lui-même quand ce bon est contrôlé.
void _relivraison(BuildContext ecran, Fiche e) {
  final c = ContexteEcran.of(ecran);
  final cmd = commandeDeRef(c.magasin, e['commande']);
  if (cmd == null) {
    dire(ecran, 'La commande ${e['commande']} est introuvable ou archivée : le reliquat ne s’y annonce pas.', type: TypeToast.erreur);
    return;
  }
  genererReception(ecran, cmd, apres: (bl) {
    final u = _traiter(ecran, e, 'relivraison', relivraisonRef: bl['reference']);
    if (u == null) {
      c.magasin.collection('livraisons').archiver(bl['id']);
      return;
    }
    dire(ecran, 'Relivraison annoncée : bon ${bl['reference']} en attente de contrôle.',
        type: TypeToast.succes, detail: 'L’écart se clôturera à la réception du reliquat (écran « Réceptions & contrôles »).', annuler: () {
      u();
      c.magasin.collection('livraisons').archiver(bl['id']);
    });
  });
}

/// « Clôturer » : sans avoir ni relivraison, le motif est exigé (ce qui a été convenu avec le fournisseur).
Future<void> _cloturer(BuildContext ecran, Fiche e) async {
  final ouvert = e['statutEcart'] == 'ouvert';
  final motif = await confirmerAvecMotif(ecran,
      titre: 'Clôturer l’écart sur ${e['produit']} ?',
      message: ouvert
          ? 'Aucun avoir ni relivraison n’est rattaché à cet écart : écrire ce qui a été convenu avec le fournisseur. La quantité ne sera plus attendue sur la commande.'
          : 'L’écart est ${'${e['statutLibelle']}'.toLowerCase()} : il se clôt. Une observation est facultative.',
      libelleOk: 'Clôturer',
      motifObligatoire: ouvert);
  if (motif == null || !ecran.mounted) return;
  final u = _traiter(ecran, e, 'cloturer', motif: motif);
  if (u == null) return;
  dire(ecran, 'Écart sur ${e['produit']} clôturé.', type: TypeToast.succes, annuler: u);
}
