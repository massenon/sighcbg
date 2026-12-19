import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../core/service_parametres.dart';
import '../cfg/tarifs_ecran.dart';
import 'besoins_commun.dart';
import 'v2_commun.dart';

/// `m7-receptions` — « Réceptions & contrôles » : réception physique d'une commande validée, vérification contradictoire par 2 à 3 personnes, entrée en
/// stock gros et CUMP recalculé. Le calcul est dans `packages/domaine` (`achats/reception.dart`) et rejoué sur les vecteurs de la maquette.
class EcranReceptions extends StatelessWidget with EcranMaquette {
  const EcranReceptions({super.key});

  @override
  String get titre => 'Réceptions & contrôles';

  @override
  String get description =>
      'Réception physique des livraisons, vérification contradictoire par 2 à 3 personnes et entrée en stock gros.';

  @override
  String get regle =>
      'La vérification est réalisée par 2 à 3 personnes (processus de la clinique). Le pointage compare le reçu au commandé ; toute quantité acceptée exige son lot, sa péremption et son prix d’achat unitaire. Seul ce qui est accepté entre en stock et recalcule le coût moyen pondéré ; ce qui est refusé ou manquant ouvre un écart de livraison.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('commandes');
    final livraisons = c.magasin.collection('livraisons');
    return ListenableBuilder(
      listenable: Listenable.merge([col, livraisons]),
      builder: (context, _) {
        final actives = col.actives;
        // Les bons ANNONCÉS (« Générer la réception » d'une commande, relivraison d'un reliquat) attendent leur contrôle : c'est par eux que le pointage commence.
        final aControler = [for (final l in livraisons.actives) if (achStatutBL(l) == 'en_attente_controle') l];
        final aRecevoir = commandesAReceptionner(actives);
        final k = indicateursReceptions(actives);
        final ex = ((c.magasin.referentiels['paramFiscal'] as Map?)?['exemple']
                as Map?)
            ?.cast<String, Object?>() ??
            const <String, Object?>{};
        final num_ = (((c.magasin.referentiels['paramFiscal'] as Map?)?['numerotation']
                as Map?)?['modele']) ??
            '';
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KpiGrilleSigh(kpis: [
                KpiSigh(
                    libelle: 'Commandes à réceptionner',
                    valeur: nombre(k.aReceptionner),
                    icone: LucideIcons.packageOpen,
                    ton: TonSigh.attention),
                KpiSigh(
                    libelle: 'Réceptions réalisées',
                    valeur: nombre(k.realisees),
                    icone: LucideIcons.circleCheck,
                    ton: TonSigh.succes),
                KpiSigh(
                    libelle: 'Valeur attendue',
                    valeur: money(k.valeurAttendue),
                    icone: LucideIcons.wallet,
                    ton: TonSigh.info),
                KpiSigh(
                    libelle: 'Fournisseurs concernés',
                    valeur: nombre(k.fournisseurs),
                    icone: LucideIcons.truck,
                    ton: TonSigh.neutre),
              ]),
              const SizedBox(height: 16),
              // Modèle de référence : la liasse SoBAPS analysée lors du cadrage.
              CarteSigh(
                  titre: 'Modèle de référence — liasse SoBAPS du cadrage',
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        MiniTableauSigh(colonnes: [
                          ColonneMini('Étape', (x) => '${x['etape']}'),
                          ColonneMini('Document', (x) => '${x['num']}',
                              rendu: (x) => refMono(x['num'])),
                          ColonneMini('Date', (x) => '${x['date']}'),
                          ColonneMini('Montant', (x) => '${x['montant']}',
                              droite: true),
                        ], lignes: [
                          {
                            'etape': '1. Pro-forma / bon de commande',
                            'num': ex['proforma'],
                            'date': '09/07/2026',
                            'montant': m(ex['totalTTC'])
                          },
                          {
                            'etape': '2. Bordereau de livraison',
                            'num': ex['bonLivraison'],
                            'date': '10/07/2026',
                            'montant': m(ex['totalTTC'])
                          },
                          {
                            'etape': '3. Facture de vente normalisée',
                            'num': ex['facture'],
                            'date': '10/07/2026',
                            'montant': m(ex['totalTTC'])
                          },
                        ]),
                        const SizedBox(height: 12),
                        NoteSigh(
                            'Les trois documents portent le même montant : c’est ce rapprochement que le système contrôle. La convention de numérotation du fournisseur est $num_ — B pour le bon, L pour la livraison, F pour la facture.',
                            icone: LucideIcons.fileCheck2),
                      ])),
              const SizedBox(height: 16),
              if (aControler.isNotEmpty) ...[
                TableauSigh(
                  key: const Key('receptions:bl-a-controler'),
                  titre: 'Bons de livraison en attente de contrôle',
                  lignes: aControler,
                  taillePage: 10,
                  nomExport: 'bons-livraison-a-controler',
                  // 08/12/2026 : fournisseur et période (la conformité d'une réception contrôlée se filtre aux « Bons de livraison », filtre « Réception »).
                  filtres: [filtreDistinct('fournisseurNom', 'Fournisseur', aControler), filtrePeriodeAchats(c)],
                  proposerImport: false,
                  colonnes: [
                    ColonneTableau(cle: 'reference', libelle: 'N° BL', sansCoupure: true, texte: (x) => '${x['reference']}', rendu: (_, x) => refMono(x['reference'])),
                    ColonneTableau(cle: 'numeroBLFournisseur', libelle: 'N° BL fournisseur', sansCoupure: true, texte: (x) => '${x['numeroBLFournisseur'] ?? ''}'),
                    ColonneTableau(cle: 'commandeRef', libelle: 'Commande', sansCoupure: true, texte: (x) => '${x['commandeRef'] ?? ''}'),
                    ColonneTableau(cle: 'date', libelle: 'Date', sansCoupure: true, texte: (x) => dateDe(x['date'])),
                    const ColonneTableau(cle: 'fournisseurNom', libelle: 'Fournisseur'),
                    ColonneTableau(cle: 'depot', libelle: 'Dépôt', texte: (x) => achLibelleDepot(x['depot'])),
                    ColonneTableau(cle: 'nbLignes', libelle: 'Articles', droite: true, valeur: (x) => lignesDeBonAchat(x).length, texte: (x) => '${lignesDeBonAchat(x).length}'),
                  ],
                  actionsLigne: (ctx, x) => [
                    if (c.droit.editer)
                      BoutonSigh(
                          libelle: 'Contrôler',
                          icone: LucideIcons.clipboardCheck,
                          taille: TailleBouton.sm,
                          onPressed: () {
                            final cmd = commandeDeRef(c.magasin, x['commandeRef']);
                            if (cmd == null) {
                              dire(context, 'La commande ${x['commandeRef']} du bon ${x['reference']} est introuvable ou archivée : le bon ne se contrôle pas sans elle.', type: TypeToast.erreur);
                              return;
                            }
                            receptionnerCommande(context, cmd, livraison: x);
                          }),
                  ],
                ),
                const SizedBox(height: 16),
              ],
              TableauSigh(
                titre: 'Commandes en attente de réception',
                lignes: aRecevoir,
                taillePage: 10,
                nomExport: 'receptions-attendues',
                filtres: [filtreDistinct('fournisseurNom', 'Fournisseur', aRecevoir), filtrePeriodeAchats(c)],
                messageVide: 'Aucune commande en attente de réception.',
                colonnes: [
                  ColonneTableau(
                      cle: 'reference',
                      libelle: 'N° commande',
                      sansCoupure: true,
                      texte: (x) => '${x['reference']}',
                      rendu: (_, x) => refMono(x['reference'])),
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
                      texte: (x) => m(x['montant'])),
                  const ColonneTableau(cle: 'valideePar', libelle: 'Validée par'),
                  ColonneTableau(
                      cle: 'statutCommande',
                      libelle: 'Statut',
                      texte: (x) => libelleCommande(x['statutCommande']),
                      rendu: (_, x) => BadgeSigh(libelleCommande(x['statutCommande']), ton: tonAchat(toneCommande(x['statutCommande'])))),
                ],
                // E79 : réceptionner ÉCRIT (bordereau, entrée en stock, CUMP) — absent pour un profil qui lit l'écran.
                actionsLigne: (ctx, x) => [
                  if (c.droit.editer)
                    BoutonSigh(
                        libelle: 'Réceptionner',
                        icone: LucideIcons.packageCheck,
                        taille: TailleBouton.sm,
                        onPressed: () => receptionnerCommande(context, x)),
                ],
              ),
            ]);
      },
    );
  }
}

/// LA RÉCEPTION (Direction, 06/12/2026) : le pointage d'un bon de livraison contre SA commande. [livraison] : le bon annoncé (« en attente de contrôle ») ;
/// absent, la réception est directe (le bon est créé pour ce qui reste à livrer).
void receptionnerCommande(BuildContext ecran, Fiche cmd, {Fiche? livraison}) {
  afficherModale<void>(ecran,
      titre: livraison == null ? 'Réception de la commande ${cmd['reference']}' : 'Contrôle du bon ${livraison['reference']} — commande ${cmd['reference']}',
      sousTitre: '${cmd['fournisseurNom']} — ${money(cmd['montant'])}',
      taille: TailleModale.xl,
      corps: _ModaleReception(contexte: ContexteEcran.of(ecran), ecran: ecran, commande: cmd, livraison: livraison),
      pied: null);
}

class _ModaleReception extends StatefulWidget {
  const _ModaleReception({required this.contexte, required this.ecran, required this.commande, this.livraison});
  final ContexteEcran contexte;
  final BuildContext ecran;
  final Fiche commande;
  final Fiche? livraison;
  @override
  State<_ModaleReception> createState() => _EtatModaleReception();
}

class _EtatModaleReception extends State<_ModaleReception> {
  late final ControleurFormulaire _f;

  /// Les lignes ATTENDUES : celles du bon annoncé, sinon ce qui reste à livrer de la commande (`quantite` = l'attendu).
  late final List<Fiche> _lignes;
  late final List<TextEditingController> _recus, _refuses, _lots, _peremptions, _prix;
  late final List<String> _types;

  @override
  void initState() {
    super.initState();
    final c = widget.contexte;
    final bl = widget.livraison;
    _lignes = bl != null
        ? lignesDeBonAchat(bl)
        : [
            for (final l in achResteALivrer(widget.commande, c.magasin.collection('livraisons').actives))
              if (n(l['reste']) > 0) {...l, 'quantite': l['reste']}
          ];
    // Par défaut, tout ce qui est attendu est accepté ; le lot et la péremption se SAISISSENT (jamais présumés), le prix d'achat est proposé au prix de la commande.
    _recus = [for (final l in _lignes) TextEditingController(text: '${l['quantite']}')];
    _refuses = [for (final _ in _lignes) TextEditingController()];
    _lots = [for (final _ in _lignes) TextEditingController()];
    _peremptions = [for (final _ in _lignes) TextEditingController()];
    _prix = [for (final l in _lignes) TextEditingController(text: n(l['prixUnitaire']) > 0 ? '${n(l['prixUnitaire'])}' : '')];
    _types = [for (final _ in _lignes) ''];
    final personnel = c.magasin.collection('personnel').actives;
    _f = ControleurFormulaire([
      const ChampDef(nom: 'referenceBL', libelle: 'N° du bon de livraison du fournisseur', requis: true, indicatif: 'Numéro porté par le bon signé'),
      const ChampDef(nom: 'date', libelle: 'Date de réception', type: TypeChamp.date, requis: true),
      ChampDef(nom: 'depot', libelle: 'Dépôt de destination', type: TypeChamp.select, requis: true, options: optionsDepots()),
      const ChampDef(nom: 'controleur1', libelle: 'Contrôleur 1', requis: true),
      const ChampDef(nom: 'controleur2', libelle: 'Contrôleur 2', requis: true),
      const ChampDef(nom: 'controleur3', libelle: 'Contrôleur 3 (facultatif)'),
      const ChampDef(nom: 'observations', libelle: 'Observations', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein),
    ], {
      'referenceBL': '${bl?['numeroBLFournisseur'] ?? ''}',
      'date': iso(c.aujourdhui),
      'depot': achDepotDe(bl?['depot']),
      // Les deux contrôleurs se LISENT au personnel (gestionnaire de stock, pharmacien) ; sans titulaire, le champ reste à saisir.
      'controleur1': paiSignataire(personnel, PaiQualite.gestionnaireStock) ?? '',
      'controleur2': paiSignataire(personnel, PaiQualite.pharmacien) ?? '',
      'observations': '${bl?['observations'] ?? ''}',
    });
    for (final r in [..._recus, ..._refuses, ..._peremptions]) {
      r.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    _f.dispose();
    for (final r in [..._recus, ..._refuses, ..._lots, ..._peremptions, ..._prix]) {
      r.dispose();
    }
    super.dispose();
  }

  num _recu(int i) => nombreOuZero(_recus[i].text);
  num _refuse(int i) => nombreOuZero(_refuses[i].text);

  void _valider(VoidCallback fermer) {
    final c = widget.contexte;
    final v = _f.valider();
    if (v == null) {
      dire(widget.ecran, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
      return;
    }
    final m = c.magasin;
    final produitsCol = m.collection('produits');
    final livraisons = m.collection('livraisons');
    final lots = m.collection('lots');
    final mouvements = m.collection('mouvements');
    final AchReception calc;
    try {
      calc = achReceptionner(
          commande: widget.commande,
          livraison: widget.livraison,
          saisies: [
            for (final (i, _) in _lignes.indexed)
              {
                'conforme': _recus[i].text,
                'refusee': _refuses[i].text,
                'typeEcart': _types[i],
                'lot': _lots[i].text,
                'peremption': dateSaisie(_peremptions[i].text),
                'prixAchat': _prix[i].text,
              }
          ],
          entete: {...v, 'numeroBLFournisseur': v['referenceBL']},
          produits: produitsCol.actives,
          lots: lots.actives,
          mouvements: mouvements.toutes,
          livraisons: livraisons.toutes,
          jour: iso(c.aujourdhui));
    } on AchRefus catch (e) {
      refuserAch(widget.ecran, e);
      return;
    }
    final annulations = <VoidCallback>[];
    final String refBL;
    if (calc.livraisonId == null) {
      final bl = livraisons.inserer({...calc.livraison, 'statut': 'actif'}, prefixe: 'LIV');
      annulations.add(bl.annuler);
      refBL = '${bl.fiche['reference']}';
    } else {
      annulations.add(livraisons.mettreAJour(calc.livraisonId, calc.livraison));
      refBL = '${widget.livraison!['reference']}';
    }
    // Entrée en stock (dépôt de destination), coût moyen pondéré recalculé au prix d'achat saisi, un lot et un mouvement par article accepté.
    for (final maj in calc.majProduits) {
      annulations.add(produitsCol.mettreAJour(maj.id, maj.patch));
    }
    for (final l in calc.nouveauxLots) {
      annulations.add(lots.inserer(l, prefixe: 'LOT').annuler);
    }
    for (final maj in calc.majLots) {
      annulations.add(lots.mettreAJour(maj.id, maj.patch));
    }
    for (final mv in calc.mouvements) {
      annulations.add(mouvements.inserer({...mv, 'statut': 'actif'}, prefixe: 'MOU').annuler);
    }
    annulations.add(m.collection('commandes').mettreAJour(widget.commande['id'], calc.patchCommande));
    for (final r in calc.relivraisonsCloses) {
      annulations.add(livraisons.mettreAJour(r.id, r.patch));
    }
    // Une réception à un autre prix OUVRE une proposition de changement du prix d'achat, APRÈS l'entrée en stock et le CUMP (qui ne changent pas), et sans JAMAIS bloquer la réception ni écrire le
    // prix : une seule proposition par produit, aucun prix ne change avant le Oui ; un refus du moteur se DIT, sans rien défaire.
    final tarifs = tarifsDeLEcran(c);
    // RG-02, ZÉRO DÉCALAGE (Direction, 06/12/2026 ; arbitrage de clôture du 07/12/2026) : un article cédé au prix d'achat prend son PAMP recalculé comme prix de cession DÈS cette validation,
    // version datée de la réception et validée par la règle (aucun Oui à attendre) ; les prix passés et les pièces déjà émises ne sont pas réécrits.
    final ouvertes = <IssuePrixReception>[], auPamp = <IssuePrixReception>[], deja = <IssuePrixReception>[], refusees = <IssuePrixReception>[];
    var deposees = 0;
    // La version de prix cite le n° du bon de livraison du FOURNISSEUR (la pièce que l'on retrouve au classeur) ; à défaut, la référence interne de la livraison.
    final blFournisseur = '${v['referenceBL'] ?? ''}'.trim();
    final refPrix = blFournisseur.isEmpty ? refBL : blFournisseur;
    for (final (i, l) in _lignes.indexed) {
      if (_recu(i) <= 0) continue;
      final p = produitsCol.actives.where((x) => x['id'] == l['produitId']).firstOrNull;
      if (p == null) continue;
      final r = tarifs.proposerPrixReception(produit: p, prixRecu: achNombreSaisi(_prix[i].text) ?? l['prixUnitaire'], date: v['date'], reference: refPrix);
      final pamp = r.version?['pampReception'] == true;
      switch (r.issue.etat) {
        case 'ouverte':
          (pamp ? auPamp : ouvertes).add(r.issue);
          if (r.demande != null) {
            deposees++;
          } else if (r.version != null) {
            final id = '${r.version!['id']}';
            if (pamp) {
              annulations.add(() => tarifs.annulerVersionPamp(id, 'Réception $refBL annulée'));
            } else {
              annulations.add(() => tarifs.retirer(id, 'Réception $refBL annulée'));
            }
          }
        case 'deja_ouverte':
          deja.add(r.issue);
        case 'refusee':
          refusees.add(r.issue);
      }
    }
    m.journaliser('Réception d’une livraison', 'M7', 'Livraison', refBL, null,
        {'commande': widget.commande['reference'], 'resultat': calc.resultat, 'ecarts': calc.nbEcarts, 'statutCommande': calc.patchCommande['statutCommande']});
    fermer();
    var detailProp = '';
    if (auPamp.isNotEmpty) {
      detailProp += ' Prix de cession au PAMP de cette réception, en vigueur dès la date de la réception (prix d’achat, sans marge) : ${[
        for (final r in auPamp) '${r.code} : ${r.ancien == null ? 'sans prix' : nombre(r.ancien)} à ${nombre(r.prix)}'
      ].join(' ; ')}. Les factures déjà émises gardent leur prix.${deposees > 0 ? ' Transmis à la mère, qui l’applique.' : ''}';
    }
    if (ouvertes.isNotEmpty) {
      detailProp += ' ${ouvertes.length} proposition(s) de changement du prix d’achat ouverte(s) (${[
        for (final r in ouvertes) '${r.code} : ${r.ancien == null ? 'sans prix' : nombre(r.ancien)} à ${nombre(r.prix)}'
      ].join(' ; ')}) : le prix en vigueur ne change qu’au Oui d’un profil qui décide.${deposees > 0 ? ' Déposée(s) à la mère, qui les applique.' : ''}';
    }
    if (deja.isNotEmpty) {
      detailProp += ' Une proposition attend déjà sa décision pour ${[for (final r in deja) r.code].join(', ')} : aucune seconde n’a été ouverte.';
    }
    if (refusees.isNotEmpty) {
      detailProp += ' Proposition de prix non ouverte (la réception n’est pas bloquée) : ${[for (final r in refusees) '${r.code} (${r.refus!.code})'].join(', ')}.';
    }
    dire(widget.ecran, calc.message,
        type: calc.nbEcarts == 0 ? TypeToast.succes : TypeToast.attention,
        detail:
            'Contrôle : ${achLibelleResultat(calc.resultat).toLowerCase()}. ${achLibelleDepot(calc.livraison['depot'])} mis à jour, CUMP recalculé.${calc.nbEcarts > 0 ? ' Les écarts se traitent à l’écran « Écarts de livraison ».' : ''} Le procès-verbal se dresse à l’écran des PV de réception.$detailProp',
        annuler: () {
          for (final u in annulations.reversed) {
            u();
          }
        });
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.contexte;
    final preavis = preavisPeremption(c.magasin, c.aujourdhui);
    Widget cel(Widget w, {bool droite = false}) =>
        Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8), child: Align(alignment: droite ? Alignment.centerRight : Alignment.centerLeft, child: w));
    Widget tete(String t, {bool droite = false}) =>
        cel(Text(t.toUpperCase(), style: const TextStyle(color: JetonsShell.slate500, fontSize: 12, fontWeight: FontWeight.w600)), droite: droite);
    Widget saisie(String cle, TextEditingController ctl, {bool nombre = true, String? indicatif}) => TextField(
        key: Key(cle),
        controller: ctl,
        textAlign: nombre ? TextAlign.right : TextAlign.left,
        keyboardType: nombre ? TextInputType.number : TextInputType.text,
        style: styleSaisie,
        decoration: decorationChamp(indicatif: indicatif));
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const NoteSigh(
          'Pointer ce qui est réellement reçu. Toute quantité acceptée exige son lot, sa péremption et son prix d’achat unitaire ; une quantité refusée dit pourquoi ; ce qui n’est ni accepté ni refusé est manquant. Seul l’accepté entre en stock.'),
      const SizedBox(height: 16),
      FormulaireSigh(controleur: _f),
      const SizedBox(height: 16),
      Container(
        decoration: BoxDecoration(border: Border.all(color: JetonsShell.slate200), borderRadius: BorderRadius.circular(8)),
        child: Table(columnWidths: const {
          0: FlexColumnWidth(2.4),
          1: FlexColumnWidth(0.9),
          2: FixedColumnWidth(92),
          3: FixedColumnWidth(92),
          4: FlexColumnWidth(1.7),
          5: FlexColumnWidth(1.3),
          6: FlexColumnWidth(1.3),
          7: FixedColumnWidth(104),
          8: FlexColumnWidth(0.8),
        }, children: [
          TableRow(decoration: const BoxDecoration(color: JetonsShell.slate50), children: [
            tete('Article'),
            tete('Attendu', droite: true),
            tete('Accepté', droite: true),
            tete('Refusé', droite: true),
            tete('Motif du refus'),
            tete('Lot'),
            tete('Péremption'),
            tete('Prix d’achat', droite: true),
            tete('Écart', droite: true),
          ]),
          for (final (i, l) in _lignes.indexed)
            TableRow(decoration: const BoxDecoration(border: Border(top: BorderSide(color: JetonsShell.slate100))), children: [
              cel(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${l['produit']}', style: const TextStyle(color: JetonsShell.slate700, fontSize: 14)),
                Text('${l['unite']}', style: const TextStyle(color: JetonsShell.slate400, fontSize: 12)),
                if (dateSaisie(_peremptions[i].text).isNotEmpty && achPeremptionCourte(dateSaisie(_peremptions[i].text), iso(c.aujourdhui), preavis))
                  Text('Péremption sous $preavis jours : à refuser si elle est trop courte.', key: Key('peremption-courte:$i'), style: const TextStyle(color: JetonsShell.warning600, fontSize: 12)),
              ])),
              cel(Text(nombre(l['quantite'])), droite: true),
              cel(saisie('recu:$i', _recus[i]), droite: true),
              cel(saisie('refuse:$i', _refuses[i]), droite: true),
              cel(_refuse(i) > 0
                  // Le sélecteur du kit (jamais un menu natif) : le type d'écart de la quantité refusée.
                  ? SelecteurSigh(
                      key: Key('type:$i'),
                      libelle: 'Type d’écart',
                      valeur: _types[i],
                      options: [
                        const OptionChamp('', 'Choisir'),
                        for (final t in achTypesEcart)
                          if (t.$1 != achEcartManquant) OptionChamp(t.$1, t.$2)
                      ],
                      surChange: (x) => setState(() => _types[i] = x))
                  : const Text('—', style: TextStyle(color: JetonsShell.slate400))),
              cel(saisie('lot:$i', _lots[i], nombre: false, indicatif: 'N° de lot')),
              cel(saisie('peremption:$i', _peremptions[i], nombre: false, indicatif: 'JJ/MM/AAAA')),
              cel(saisie('prix:$i', _prix[i]), droite: true),
              cel(
                  Builder(builder: (_) {
                    final e = ecartLigne(_recu(i), n(l['quantite']));
                    return Text('${e > 0 ? '+' : ''}${nombre(e)}',
                        key: Key('ecart:$i'), style: TextStyle(fontWeight: e == 0 ? FontWeight.w400 : FontWeight.w600, color: e == 0 ? JetonsShell.slate900 : JetonsShell.danger600));
                  }),
                  droite: true),
            ]),
        ]),
      ),
      const SizedBox(height: 16),
      Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: () => Navigator.of(context).pop()),
        const SizedBox(width: 8),
        BoutonSigh(libelle: 'Valider la réception', icone: LucideIcons.packageCheck, onPressed: () => _valider(() => Navigator.of(context).pop())),
      ]),
    ]);
  }
}
