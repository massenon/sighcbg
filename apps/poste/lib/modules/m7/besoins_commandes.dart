import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../donnees/reglages_clinique_poste.dart';
import '../../impression/piece.dart';
import '../../core/service_installation.dart';
import '../../kit/kit.dart';
import '../../sync/service_validations_deposees.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import 'besoins_commun.dart';
import 'besoins_receptions.dart' show receptionnerCommande;
import 'v2_commandes.dart';
import 'v2_commun.dart';

/// Le bon de commande imprimé : le total est celui de SES lignes, refait à l'impression — la commande engage la clinique.
PieceA4 pieceCommande(Fiche cm,
    {required String utilisateur,
    required DateTime edite,
    required String reference}) {
  return PieceA4(
    titre: 'Bon de commande',
    sousTitre: '${cm['reference']}',
    reference: reference,
    utilisateur: utilisateur,
    edite: edite,
    cartouche: [
      ('Référence', commandeReferenceAffichee(cm['reference'])),
      ('Date', dateDe(cm['date'])),
      ('Fournisseur', '${cm['fournisseurNom'] ?? ''}'),
      ('Délai de livraison', '${cm['delaiLivraison'] ?? '—'} jours'),
      ('Statut', libelleCommande(cm['statutCommande'])),
      ('Validée par', '${cm['valideePar'] ?? 'En attente'}'),
    ],
    blocs: [
      BlocTableau(TableauEtat(colonnes: [
        ColonneEtat(libelle: 'Désignation', valeur: (l) => l['produit']),
        ColonneEtat(libelle: 'Unité', valeur: (l) => l['unite']),
        ColonneEtat(libelle: 'Quantité', valeur: (l) => l['quantite'], droite: true),
        ColonneEtat(
            libelle: 'Prix unitaire',
            valeur: (l) => m(l['prixUnitaire']),
            droite: true),
        ColonneEtat(
            libelle: 'Montant',
            valeur: (l) => m(l['montant']),
            droite: true,
            somme: (l) => n(l['montant'])),
      ], lignes: lignesDeBonAchat(cm))),
      // Totaux hors taxes, TVA au taux SAISI sur la commande, toutes taxes (06/12/2026) : écrits quand la commande porte un taux.
      if (achTotauxCommande(cm).taux != null)
        BlocTexte(
            'Total hors taxes : ${money(achTotauxCommande(cm).ht)} — TVA (${nombre(achTotauxCommande(cm).taux)} %) : ${money(achTotauxCommande(cm).tva)} — Total toutes taxes : ${money(achTotauxCommande(cm).ttc)}',
            gras: true),
    ],
    signatures: const [
      Signature('Le Gestionnaire de Stock', qualite: PaiQualite.gestionnaireStock),
      Signature('La Direction',
          qualite: PaiQualite.daf, mention: 'Bon pour commande'),
    ],
  );
}

/// `m7-commandes` — « Bons de commande » : RG-04, toute commande d'achat de stock gros est validée par la Direction AVANT transmission
/// au fournisseur. Les règles sont dans `packages/domaine` (`achats/commandes.dart`).
class EcranCommandes extends StatelessWidget with EcranMaquette {
  const EcranCommandes({super.key});

  @override
  String get titre => 'Bons de commande';

  @override
  String get description =>
      'Commandes fournisseurs, validation par la Direction et transmission.';

  @override
  String get regle =>
      'Toute commande d’achat de stock gros doit être validée par la Direction avant transmission au fournisseur.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('commandes');
    final livraisons = c.magasin.collection('livraisons');
    return ListenableBuilder(
      listenable: Listenable.merge([col, livraisons]),
      builder: (context, _) {
        final actives = col.actives;
        final attente = commandesEnAttente(actives);
        // Totaux du registre (06/12/2026) : hors taxes, TVA au taux saisi, toutes taxes — les commandes annulées n'engagent rien.
        num ht = 0, tva = 0, ttc = 0;
        for (final x in actives) {
          if (x['statutCommande'] == 'annulee') continue;
          final t = achTotauxCommande(x);
          ht += t.ht;
          tva += t.tva;
          ttc += t.ttc;
        }
        final k = indicateursCommandes(actives);
        final fournisseurs = optionsFournisseurs(c.magasin);
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (attente.isNotEmpty) ...[
                NoteSigh(
                    '${attente.length} commande(s) en attente de validation par la Direction. Aucune transmission au fournisseur n’est possible avant cette validation.',
                    ton: TonSigh.attention,
                    icone: LucideIcons.shieldAlert),
                const SizedBox(height: 16),
              ],
              KpiGrilleSigh(kpis: [
                KpiSigh(
                    libelle: 'Commandes enregistrées',
                    valeur: nombre(k.enregistrees),
                    icone: LucideIcons.truck),
                KpiSigh(
                    libelle: 'En attente de validation',
                    valeur: nombre(k.enAttente),
                    icone: LucideIcons.hourglass,
                    ton: TonSigh.attention),
                KpiSigh(
                    libelle: 'Montant commandé',
                    valeur: money(k.montant),
                    icone: LucideIcons.wallet,
                    ton: TonSigh.info),
                KpiSigh(
                    libelle: 'Livrées',
                    valeur: nombre(k.livrees),
                    icone: LucideIcons.circleCheck,
                    ton: TonSigh.succes),
              ]),
              const SizedBox(height: 12),
              CarteSigh(
                  key: const Key('commandes:totaux'),
                  titre: 'Totaux des commandes (hors commandes annulées)',
                  child: Wrap(spacing: 32, runSpacing: 8, children: [
                    Text('Hors taxes : ${money(ht)}', key: const Key('commandes:total-ht')),
                    Text('TVA : ${money(tva)}', key: const Key('commandes:total-tva')),
                    Text('Toutes taxes : ${money(ttc)}', key: const Key('commandes:total-ttc'), style: const TextStyle(fontWeight: FontWeight.w600)),
                  ])),
              const SizedBox(height: 16),
              TableauSigh(
                titre: 'Bons de commande',
                documentLigne: (ctx, x) => _piece(ctx, x),
                lignes: actives,
                taillePage: 12,
                triInitial: 'date',
                sensInitial: 'desc',
                nomExport: 'bons-commande',
                filtres: [
                  FiltreTableau(nom: 'statutCommande', libelle: 'Statut', options: [
                    for (final s in statutsCommande) OptionChamp(s.valeur, s.libelle)
                  ]),
                  FiltreTableau(
                      nom: 'fournisseur',
                      libelle: 'Fournisseur',
                      options: fournisseurs),
                  filtrePeriodeAchats(c),
                  filtreCalcule('origine', 'Origine', achOriginesCommande, achOrigineCommande),
                  filtreDistinct('creePar', 'Auteur', actives),
                ],
                actions: [
                  if (c.droit.editer)
                    BoutonSigh(
                        libelle: 'Depuis les alertes de stock',
                        icone: LucideIcons.bellRing,
                        taille: TailleBouton.sm,
                        variante: VarianteBouton.secondaire,
                        onPressed: () => _depuisAlertes(context)),
                  if (c.droit.editer)
                    BoutonSigh(
                        libelle: 'Nouvelle commande',
                        icone: LucideIcons.plus,
                        taille: TailleBouton.sm,
                        onPressed: () => _ouvrir(context, null)),
                ],
                colonnes: [
                  ColonneTableau(
                      cle: 'reference',
                      libelle: 'N° commande',
                      sansCoupure: true,
                      texte: (x) => commandeReferenceAffichee(x['reference']),
                      rendu: (_, x) => refMono(commandeReferenceAffichee(x['reference']))),
                  ColonneTableau(
                      cle: 'date',
                      libelle: 'Date',
                      sansCoupure: true,
                      texte: (x) => dateDe(x['date'])),
                  const ColonneTableau(cle: 'fournisseurNom', libelle: 'Fournisseur'),
                  ColonneTableau(
                      cle: 'nbLignes',
                      libelle: 'Articles',
                      droite: true,
                      valeur: (x) => lignesDeBonAchat(x).length,
                      texte: (x) => '${lignesDeBonAchat(x).length}'),
                  ColonneTableau(
                      cle: 'montant',
                      libelle: 'Montant',
                      droite: true,
                      texte: (x) => m(x['montant']),
                      rendu: (_, x) => Text(m(x['montant']),
                          style: const TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w600))),
                  ColonneTableau(
                      cle: 'delaiLivraison',
                      libelle: 'Délai',
                      droite: true,
                      texte: (x) => '${x['delaiLivraison'] ?? '—'} j'),
                  ColonneTableau(
                      cle: 'statutCommande',
                      libelle: 'Statut',
                      texte: (x) => libelleCommande(x['statutCommande']),
                      rendu: (_, x) => BadgeSigh(
                          libelleCommande(x['statutCommande']),
                          ton: tonAchat(toneCommande(x['statutCommande'])))),
                  ColonneTableau(
                      cle: 'valideePar',
                      libelle: 'Validée par',
                      texte: (x) => '${x['valideePar'] ?? 'En attente'}',
                      rendu: (_, x) => x['valideePar'] != null
                          ? Text('${x['valideePar']}',
                              style: const TextStyle(fontSize: 14))
                          : const Text('En attente',
                              style: TextStyle(
                                  color: JetonsShell.slate400, fontSize: 12))),
                  ColonneTableau(cle: 'origine', libelle: 'Origine', valeur: achOrigineCommande, texte: (x) => achLibelleOrigine(achOrigineCommande(x))),
                  ColonneTableau(cle: 'ttc', libelle: 'Toutes taxes', droite: true, valeur: (x) => achTotauxCommande(x).ttc, texte: (x) => m(achTotauxCommande(x).ttc)),
                  const ColonneTableau(cle: 'creePar', libelle: 'Auteur'),
                ],
                colonnesMasquees: const ['ttc', 'creePar'],
                alClicLigne: (x) => _consulter(context, x),
                actionsLigne: (ctx, x) => [
                  BoutonIcone(
                      icone: LucideIcons.eye,
                      libelle: 'Consulter',
                      onPressed: () => _consulter(context, x)),
                  // LA VALIDATION RG-04 EST L'ACTE DE LA DIRECTRICE ADMINISTRATIVE — mais la maquette l'offre à tout profil qui écrit dans M7 (E72).
                  if (x['statutCommande'] == 'attente_validation' && c.droit.editer && _estValidateur(c) && ServiceValidationsDeposees.de(c.magasin).depotCircuitEnAttente(circuitCommandeValidation, x) != null)
                    const BadgeSigh('Transmise à la mère, en attente', ton: TonSigh.info)
                  else if (x['statutCommande'] == 'attente_validation' && c.droit.editer && _estValidateur(c))
                    BoutonIcone(
                        icone: LucideIcons.shieldCheck,
                        libelle: 'Valider (${LibellesRoles.libelle(roleArbitreBesoins)})',
                        onPressed: () => _valider(context, x)),
                  BoutonIcone(
                      icone: LucideIcons.printer,
                      libelle: 'Imprimer',
                      onPressed: () => _imprimer(context, x)),
                  // Envoyer, générer la réception, dupliquer, annuler (06/12/2026) : chaque geste n'existe que là où il a un sens — jamais grisé.
                  if (c.droit.editer && x['statutCommande'] == 'validee')
                    BoutonIcone(icone: LucideIcons.send, libelle: 'Envoyer au fournisseur', onPressed: () => envoyerCommande(context, x)),
                  if (c.droit.editer && const ['validee', 'transmise', 'partielle'].contains(x['statutCommande']))
                    BoutonIcone(
                        icone: LucideIcons.packagePlus,
                        libelle: 'Générer la réception',
                        onPressed: () => genererReception(context, x, apres: (bl) => receptionnerCommande(context, x, livraison: bl))),
                  if (c.droit.editer)
                    BoutonIcone(icone: LucideIcons.copy, libelle: 'Dupliquer', onPressed: () => _dupliquer(context, x)),
                  if (c.droit.editer && const ['brouillon', 'attente_validation', 'validee', 'transmise'].contains(x['statutCommande']))
                    BoutonIcone(
                        icone: LucideIcons.pencil,
                        libelle: 'Modifier',
                        onPressed: () => _ouvrir(context, x)),
                  if (c.droit.annuler && const ['brouillon', 'attente_validation', 'validee', 'transmise'].contains(x['statutCommande']))
                    BoutonIcone(icone: LucideIcons.ban, libelle: 'Annuler la commande', onPressed: () => annulerCommande(context, x)),
                ],
              ),
            ]);
      },
    );
  }
}

void _imprimer(BuildContext ctx, Fiche cm) => imprimerPiece(ctx, (_) => _piece(ctx, cm));

/// La pièce complète, telle que « Imprimer » la produit (extraite pour « Imprimer la sélection », une pièce par page, sans rien y changer).
PieceA4 _piece(BuildContext ctx, Fiche cm) {
  final c = ContexteEcran.of(ctx);
  return pieceCommande(cm, utilisateur: acteur(c).nom, edite: c.aujourdhui, reference: refEtat(c));
}

/// RG-04 : valider une commande est le GESTE RÉSERVÉ « Valider les achats » de la fiche RBAC (Direction de Baguidi du 16/11/2026, la Direction seule d'origine), jamais un rôle
/// écrit ici. Le bouton est absent pour les autres rôles.
bool _estValidateur(ContexteEcran c) => estArbitre(c.role, droitsGestesEcran(c));

Future<void> _valider(BuildContext ecran, Fiche cm) async {
  final c = ContexteEcran.of(ecran);
  if (!_estValidateur(c)) {
    dire(ecran, 'La validation d’une commande est le geste réservé « Valider les achats » (d’origine : la Direction) : le rôle « ${c.role} » ne le détient pas.', type: TypeToast.erreur);
    return;
  }
  final ok = await confirmerSigh(ecran,
      titre: 'Valider la commande ${cm['reference']} ?',
      message:
          'Cette validation autorise la transmission au fournisseur ${cm['fournisseurNom']} pour un montant de ${money(cm['montant'])}. L’opération est journalisée.',
      libelleOk: 'Valider la commande');
  if (!ok || !ecran.mounted) return;
  // CONTINUITÉ DES VALIDATIONS (16/11/2026) : sur un fileul rattaché, la validation DA (RG-04) se DÉPOSE ; la mère l'applique sous le rôle de son auteur, contrôles refaits. La commande
  // reste « en attente de validation » jusqu'à la confirmation : elle ne part jamais chez le fournisseur sur un dépôt seul.
  if (ServiceInstallation.de(c.magasin).rattache) {
    final d = ServiceValidationsDeposees.de(c.magasin).deposerCircuit(circuitCommandeValidation, cm, role: c.role, acteur: acteur(c).nom, gestes: droitsGestesEcran(c));
    if (!d.ok) {
      dire(ecran, d.refus!.motif, type: TypeToast.erreur);
      return;
    }
    dire(ecran, 'Validation de la commande ${cm['reference']} transmise à la mère, en attente : la commande ne part pas chez le fournisseur avant la confirmation.', type: TypeToast.info, duree: const Duration(seconds: 8));
    return;
  }
  final annuler = c.magasin
      .collection('commandes')
      .mettreAJour(cm['id'], {...validationCommande(jour: iso(c.aujourdhui), validateur: ReglagesClinique.libelleValidateurAchats(c.magasin, c.aujourdhui)), 'valideeParAgent': acteur(c).nom});
  dire(ecran, 'Commande validée par la Direction.',
      type: TypeToast.succes, annuler: annuler);
}

void _consulter(BuildContext ecran, Fiche cm) {
  final c = ContexteEcran.of(ecran);
  afficherTiroir<void>(ecran,
      titre: 'Commande ${cm['reference']}',
      sousTitre: '${cm['fournisseurNom']} — ${dateDe(cm['date'])}',
      largeurMax: 768,
      corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DescListeSigh([
          ('Référence', commandeReferenceAffichee(cm['reference'])),
          ('Date', dateDe(cm['date'])),
          ('Fournisseur', cm['fournisseurNom']),
          ('Délai de livraison', '${cm['delaiLivraison'] ?? '—'} jours'),
          ('Montant', money(cm['montant'])),
          if (achTotauxCommande(cm).taux != null) ('TVA (${nombre(achTotauxCommande(cm).taux)} %)', money(achTotauxCommande(cm).tva)),
          if (achTotauxCommande(cm).taux != null) ('Total toutes taxes', money(achTotauxCommande(cm).ttc)),
          ('Origine', '${achLibelleOrigine(achOrigineCommande(cm))}${cm['besoinRef'] != null ? ' — ${cm['besoinRef']}' : ''}${cm['dupliqueeDe'] != null ? ' — copie de ${cm['dupliqueeDe']}' : ''}'),
          if ('${cm['creePar'] ?? ''}'.isNotEmpty) ('Auteur', cm['creePar']),
          if (cm['dateEnvoi'] != null) ('Envoyée le', '${dateDe(cm['dateEnvoi'])}${cm['envoyeePar'] != null ? ' par ${cm['envoyeePar']}' : ''}'),
          if (cm['statutCommande'] == 'annulee') ('Motif de l’annulation', cm['motifAnnulation']),
          (
            'Statut',
            BadgeSigh(libelleCommande(cm['statutCommande']),
                ton: tonAchat(toneCommande(cm['statutCommande'])))
          ),
          ('Validée par', cm['valideePar'] ?? 'En attente'),
          (
            'Date de validation',
            cm['dateValidation'] != null ? dateDe(cm['dateValidation']) : '—'
          ),
        ]),
        if (cm['statutCommande'] == 'attente_validation') ...[
          const SizedBox(height: 16),
          const NoteSigh(
              'Cette commande ne peut être transmise au fournisseur tant que la Direction ne l’a pas validée.',
              ton: TonSigh.attention,
              icone: LucideIcons.shieldAlert),
        ],
        const SizedBox(height: 16),
        CarteSigh(
            titre: 'Articles commandés',
            sansRemplissage: true,
            child: MiniTableauSigh(colonnes: [
              ColonneMini('Article', (l) => '${l['produit']}'),
              ColonneMini('Quantité', (l) => '${l['quantite']} ${l['unite']}',
                  droite: true),
              ColonneMini('P.U.', (l) => m(l['prixUnitaire']), droite: true),
              ColonneMini('Montant', (l) => m(l['montant']), droite: true),
            ], lignes: lignesDeBonAchat(cm))),
        // Livraisons de la commande (plusieurs bons possibles) et reste à livrer.
        if (achLivraisonsDeCommande(cm['reference'], c.magasin.collection('livraisons').actives).isNotEmpty) ...[
          const SizedBox(height: 16),
          CarteSigh(
              titre: 'Reste à livrer',
              sansRemplissage: true,
              child: MiniTableauSigh(colonnes: [
                ColonneMini('Article', (l) => '${l['produit']}'),
                ColonneMini('Commandé', (l) => qte(l['commandee']), droite: true),
                ColonneMini('Reçu', (l) => qte(l['recue']), droite: true),
                ColonneMini('Reste', (l) => qte(l['reste']), droite: true),
              ], lignes: achResteALivrer(cm, c.magasin.collection('livraisons').actives))),
          const SizedBox(height: 16),
          CarteSigh(
              titre: 'Bons de livraison',
              sansRemplissage: true,
              child: MiniTableauSigh(colonnes: [
                ColonneMini('N° BL', (l) => '${l['reference']}'),
                ColonneMini('N° BL fournisseur', (l) => '${l['numeroBLFournisseur'] ?? '—'}'),
                ColonneMini('Date', (l) => dateDe(l['date'])),
                ColonneMini('Statut', (l) => achLibelleStatutBL(achStatutBL(l)), rendu: (l) => BadgeSigh(achLibelleStatutBL(achStatutBL(l)), ton: tonStatutBL(achStatutBL(l)))),
              ], lignes: achLivraisonsDeCommande(cm['reference'], c.magasin.collection('livraisons').actives))),
        ],
      ]),
      pied: (fermer) => [
            if (cm['statutCommande'] == 'attente_validation' && c.droit.editer && _estValidateur(c))
              BoutonSigh(
                  libelle: 'Valider (${LibellesRoles.libelle(roleArbitreBesoins)})',
                  icone: LucideIcons.shieldCheck,
                  variante: VarianteBouton.succes,
                  onPressed: () {
                    fermer();
                    _valider(ecran, cm);
                  }),
            BoutonSigh(
                libelle: 'Imprimer',
                icone: LucideIcons.printer,
                onPressed: () => _imprimer(ecran, cm)),
          ]);
}

/// [amorce] : la saisie et les lignes PROPOSÉES d'une commande neuve (duplication, alertes de stock) ; elle s'enregistre comme toute commande neuve.
void _ouvrir(BuildContext ecran, Fiche? record, {({Fiche saisie, List<Fiche> lignes})? amorce, String? titre}) {
  afficherModale<void>(ecran,
      titre: record != null
          ? 'Modifier la commande ${record['reference']}'
          : (titre ?? 'Nouveau bon de commande'),
      taille: TailleModale.xl,
      corps: _ModaleCommande(
          contexte: ContexteEcran.of(ecran), ecran: ecran, record: record, amorce: amorce),
      pied: null);
}

/// DUPLIQUER : un brouillon neuf, prérempli des lignes de la commande, à relire avant de le créer (une copie du même jour à l'identique serait la même commande).
void _dupliquer(BuildContext ecran, Fiche cm) {
  final c = ContexteEcran.of(ecran);
  _ouvrir(ecran, null, amorce: achDupliquerCommande(cm, jour: iso(c.aujourdhui)), titre: 'Dupliquer la commande ${cm['reference']}');
}

/// Une commande née des ALERTES de stock : les propositions du stock pour un fournisseur habituel, à relire avant de la créer.
void _depuisAlertes(BuildContext ecran) {
  final c = ContexteEcran.of(ecran);
  final par = lignesParFournisseurDepuisAlertes(c.magasin);
  if (par.isEmpty) {
    dire(ecran, 'Aucune alerte de stock ne désigne un fournisseur habituel : il n’y a rien à proposer.', type: TypeToast.attention);
    return;
  }
  final options = [for (final o in optionsFournisseurs(c.magasin)) if (par.containsKey(o.valeur)) OptionChamp(o.valeur, '${o.libelle} — ${par[o.valeur]!.length} article(s)')];
  final f = ControleurFormulaire([
    ChampDef(nom: 'fournisseur', libelle: 'Fournisseur', type: TypeChamp.select, requis: true, col: ColChamp.plein, options: options),
  ], {
    'fournisseur': options.first.valeur
  });
  afficherModale<void>(ecran,
      titre: 'Commande depuis les alertes de stock',
      sousTitre: 'Les articles sous leur seuil, par fournisseur habituel.',
      taille: TailleModale.sm,
      corps: FormulaireSigh(controleur: f),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                libelle: 'Préparer la commande',
                icone: LucideIcons.shoppingCart,
                onPressed: () {
                  final code = '${f['fournisseur']}';
                  fermer();
                  _ouvrir(ecran, null,
                      amorce: (saisie: {'date': iso(c.aujourdhui), 'fournisseur': code, 'statutCommande': 'brouillon', 'origine': 'alerte'}, lignes: par[code]!),
                      titre: 'Commande depuis les alertes de stock');
                }),
          ]);
}

class _ModaleCommande extends StatefulWidget {
  const _ModaleCommande(
      {required this.contexte, required this.ecran, required this.record, this.amorce});
  final ContexteEcran contexte;
  final BuildContext ecran;
  final Fiche? record;
  final ({Fiche saisie, List<Fiche> lignes})? amorce;
  @override
  State<_ModaleCommande> createState() => _EtatModaleCommande();
}

class _EtatModaleCommande extends State<_ModaleCommande> {
  late final ControleurFormulaire _f;
  late final List<Fiche> _lignes;
  late final List<Fiche> _produits;

  @override
  void initState() {
    super.initState();
    final c = widget.contexte;
    _lignes = widget.record == null ? [for (final l in widget.amorce?.lignes ?? const <Fiche>[]) {...l}] : lignesDeBonAchat(widget.record!);
    _produits = articlesDuReferentiel(c.magasin);
    final peutValider = _estValidateur(c) || (widget.record?['valideePar'] ?? '') != '';
    _f = ControleurFormulaire([
      const ChampDef(
          nom: 'date',
          libelle: 'Date de la commande',
          type: TypeChamp.date,
          requis: true),
      ChampDef(
          nom: 'fournisseur',
          libelle: 'Fournisseur',
          type: TypeChamp.select,
          requis: true,
          // Un fournisseur SUSPENDU ne reçoit pas de commande neuve (06/12/2026) ; celui d'une commande existante reste lisible.
          options: [
            for (final o in optionsFournisseurs(c.magasin))
              if (o.valeur == '${widget.record?['fournisseur'] ?? ''}' ||
                  !c.magasin.collection('fournisseurs').actives.any((f) => '${f['code']}' == o.valeur && achStatutFournisseur(f) == 'suspendu'))
                o
          ]),
      ChampDef(
          nom: 'statutCommande',
          libelle: 'Statut',
          type: TypeChamp.select,
          requis: true,
          options: [
            // Sur un fileul rattaché, « Validée » ne se choisit pas (RG-04) : elle arrive par le dépôt appliqué par la mère.
            for (final s in statutsCommande)
              // « Partiellement livrée » et « Annulée » ne se CHOISISSENT pas : la première naît d'une réception, la seconde du geste « Annuler la commande ».
              if (!const ['partielle', 'annulee'].contains(s.valeur) || widget.record?['statutCommande'] == s.valeur)
              if ((!ServiceInstallation.de(c.magasin).rattache || !circuitEtatsReserves['commandes']!.contains(s.valeur) || widget.record?['statutCommande'] == s.valeur) &&
                  // RG-04 (E3263) : sans le geste « Valider les achats », un statut qui pose la validation ne se choisit pas sur une commande non encore validée.
                  (peutValider || !statutsCommandeApresValidation.contains(s.valeur) || widget.record?['statutCommande'] == s.valeur))
                OptionChamp(s.valeur, s.libelle)
          ]),
      const ChampDef(
          nom: 'tauxTva',
          libelle: 'Taux de TVA (%)',
          type: TypeChamp.nombre,
          aide: 'Facultatif : le taux que le fournisseur facture. Vide : la commande est sans TVA.'),
      const ChampDef(
          nom: 'observations',
          libelle: 'Observations',
          type: TypeChamp.textarea,
          lignes: 2,
          col: ColChamp.plein),
    ], widget.record ?? widget.amorce?.saisie ?? {'date': iso(c.aujourdhui), 'statutCommande': 'brouillon'});
  }

  @override
  void dispose() {
    _f.dispose();
    super.dispose();
  }

  void _enregistrer(VoidCallback fermer) {
    final c = widget.contexte;
    final v = _f.valider();
    if (v == null) {
      dire(widget.ecran, 'Le formulaire comporte des erreurs.',
          type: TypeToast.erreur);
      return;
    }
    final col = c.magasin.collection('commandes');
    if (widget.record == null) {
      // IDENTITÉ PAR LE CONTENU (Direction, 23/11/2026, BB 1-2) : même fournisseur, même jour, mêmes lignes = UNE commande (`creerCommande`). Ce que l'amorce porte
      // sans champ au formulaire (origine, besoin d'origine, commande dupliquée) reste sur la fiche.
      final fusion = commandeDeMemeContenu(col.toutes, commandeEmpreinte(fournisseur: v['fournisseur'], jour: v['date'] ?? iso(c.aujourdhui), lignes: _lignes)) != null;
      final cree = creerCommande(widget.ecran, c, {...?widget.amorce?.saisie, ...v}, _lignes);
      if (cree == null) {
        // Fusionnée avec la commande identique : la fenêtre se ferme (le message l'a dit) ; un refus la laisse ouverte, à corriger.
        if (fusion) fermer();
        return;
      }
      fermer();
      dire(widget.ecran, 'Commande créée — ${commandeReferenceAffichee(cree.fiche['reference'])}', type: TypeToast.succes, annuler: cree.annuler);
      return;
    }
    final Fiche res;
    try {
      res = commandeEnregistree(
          saisie: v,
          lignes: _lignes,
          existante: widget.record,
          fournisseurs: c.magasin.collection('fournisseurs').actives,
          commandes: col.toutes,
          jour: iso(c.aujourdhui),
          validateur: ReglagesClinique.libelleValidateurAchats(c.magasin, c.aujourdhui),
          peutValider: _estValidateur(c));
    } on RefusAchat catch (e) {
      dire(widget.ecran, e.motif, type: TypeToast.erreur);
      return;
    }
    final annuler = col.mettreAJour(widget.record!['id'], res);
    fermer();
    dire(widget.ecran, 'Commande mise à jour.', type: TypeToast.succes, annuler: annuler);
  }

  @override
  Widget build(BuildContext context) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FormulaireSigh(controleur: _f),
            const SizedBox(height: 16),
            EditeurLignes(
                ecran: widget.ecran,
                produits: _produits,
                lignes: _lignes,
                commande: true,
                alChange: () {}),
            const SizedBox(height: 16),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              BoutonSigh(
                  libelle: 'Annuler',
                  variante: VarianteBouton.secondaire,
                  onPressed: () => Navigator.of(context).pop()),
              const SizedBox(width: 8),
              BoutonSigh(
                  libelle:
                      widget.record != null ? 'Enregistrer' : 'Créer la commande',
                  icone: LucideIcons.save,
                  onPressed: () =>
                      _enregistrer(() => Navigator.of(context).pop())),
            ]),
          ]);
}
