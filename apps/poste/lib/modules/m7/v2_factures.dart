import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'v2_commun.dart';

/// FACTURES FOURNISSEURS, DEUXIÈME VAGUE (Direction, 06/12/2026) : enregistrement d'une facture sur sa commande, rapprochement à trois (bon de commande =
/// réception = facture, écarts de prix et de quantité signalés), totaux, « Valider et comptabiliser » (journal des achats), règlements (virement, chèque,
/// espèces, Mobile Money), avoir du fournisseur, attestation de retenue d'AIB (au TAUX SAISI), scan, impression. Règles : `packages/domaine`.

String _m(Object? v) => money(v, avecDevise: false);
String _date(Object? v) {
  final d = DateTime.tryParse('${v ?? ''}');
  return d == null ? '' : dateFR(d);
}

List<Fiche> _liste(Object? v) => [
      for (final x in (v as List? ?? const []))
        if (x is Map) x.cast<String, Object?>()
    ];

/// Le rapprochement à trois d'une facture, lu au magasin.
({List<Fiche> lignes, num montantCommande, num montantRecu, num montantFacture, num ecart, String statut, int anomalies}) rapprochementDe(ContexteEcran c, Fiche f) =>
    achRapprocher(facture: f, commande: commandeDeRef(c.magasin, f['commandeRef']), livraisons: c.magasin.collection('livraisons').actives);

/// La carte des TOTAUX du registre : hors taxes, TVA, AIB retenu, net à payer, reste à payer.
Widget carteTotauxFactures(List<Fiche> rows) {
  final t = achTotauxFactures(rows);
  return CarteSigh(
      key: const Key('factures:totaux'),
      titre: 'Totaux des factures',
      child: Wrap(spacing: 32, runSpacing: 8, children: [
        Text('Hors taxes : ${money(t.ht)}', key: const Key('factures:total-ht')),
        Text('TVA : ${money(t.tva)}', key: const Key('factures:total-tva')),
        Text('AIB retenu : ${money(t.aibRetenu)}', key: const Key('factures:total-aib')),
        Text('Net à payer : ${money(t.netAPayer)}', key: const Key('factures:total-net'), style: const TextStyle(fontWeight: FontWeight.w600)),
        Text('Reste à payer : ${money(t.reste)}', key: const Key('factures:total-reste'), style: const TextStyle(fontWeight: FontWeight.w600)),
      ]));
}

/// Les filtres et colonnes ajoutés au registre : statut comptable, période ; numéro normalisé, net à payer, reste, statut comptable.
List<FiltreTableau> filtresFacturesV2(ContexteEcran c) => [
      filtreCalcule('statutComptable', 'Comptabilité', achStatutsComptables, achStatutComptable),
      filtrePeriodeAchats(c),
      // 08/12/2026 : échéance dépassée (échéance passée ET reste à payer), règle du domaine `achEcheanceDepassee`.
      filtreCalcule('_echeanceDepassee', 'Échéance dépassée', const [('oui', 'Oui'), ('non', 'Non')],
          (f) => achEcheanceDepassee(f, c.aujourdhui.toIso8601String().substring(0, 10)) ? 'oui' : 'non'),
    ];

List<ColonneTableau> colonnesFacturesV2() => [
      ColonneTableau(cle: 'numeroNormalise', libelle: 'N° normalisé', sansCoupure: true, texte: (r) => '${r['numeroNormalise'] ?? ''}'),
      ColonneTableau(cle: 'netAPayer', libelle: 'Net à payer', droite: true, valeur: (r) => achTotauxFacture(r).netAPayer, texte: (r) => _m(achTotauxFacture(r).netAPayer)),
      ColonneTableau(cle: 'reste', libelle: 'Reste à payer', droite: true, valeur: (r) => achTotauxFacture(r).reste, texte: (r) => _m(achTotauxFacture(r).reste)),
      ColonneTableau(
          cle: 'statutComptable',
          libelle: 'Comptabilité',
          valeur: achStatutComptable,
          texte: (r) => achLibelleStatutComptable(achStatutComptable(r)),
          rendu: (_, r) => BadgeSigh(achLibelleStatutComptable(achStatutComptable(r)), ton: achStatutComptable(r) == 'comptabilisee' ? TonSigh.succes : TonSigh.attention)),
    ];

// ---------------------------------------------------------------------------------------------------------------------------------------------
// NOUVELLE FACTURE : sur une commande, lignes facturées (quantité, prix), TVA à part ; le rapprochement à trois est calculé à l'enregistrement
// ---------------------------------------------------------------------------------------------------------------------------------------------

void nouvelleFactureFournisseur(BuildContext ecran) {
  final c = ContexteEcran.of(ecran);
  // Une facture se saisit sur une commande qui a été validée (envoyée, livrée en partie ou en totalité, soldée) : jamais sur un brouillon ni une commande annulée.
  final commandes = trierPar([
    for (final x in c.magasin.collection('commandes').actives)
      if (const ['validee', 'transmise', 'partielle', 'livree', 'soldee'].contains(x['statutCommande'])) x
  ], (x) => x['date'], descendant: true);
  if (commandes.isEmpty) {
    ToastsSigh.afficher(ecran, 'Aucune commande validée : une facture se saisit sur sa commande.', type: TypeToast.attention);
    return;
  }
  final f = ControleurFormulaire([
    ChampDef(
        nom: 'commande',
        libelle: 'Bon de commande',
        type: TypeChamp.select,
        requis: true,
        col: ColChamp.plein,
        recherche: true,
        options: [for (final x in commandes) OptionChamp('${x['id']}', '${commandeReferenceAffichee(x['reference'])} — ${x['fournisseurNom']} — ${money(x['montant'])}')]),
  ]);
  afficherModale<void>(ecran,
      titre: 'Nouvelle facture fournisseur',
      sousTitre: 'Choisir le bon de commande que la facture règle.',
      corps: FormulaireSigh(controleur: f),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                libelle: 'Saisir la facture',
                icone: LucideIcons.arrowRight,
                onPressed: () {
                  final v = f.valider();
                  if (v == null) return;
                  final cmd = commandes.firstWhere((x) => '${x['id']}' == '${v['commande']}');
                  fermer();
                  afficherModale<void>(ecran,
                      titre: 'Facture sur la commande ${commandeReferenceAffichee(cmd['reference'])}',
                      sousTitre: '${cmd['fournisseurNom']} — commandé : ${money(cmd['montant'])}',
                      taille: TailleModale.xl,
                      corps: _ModaleFacture(contexte: c, ecran: ecran, commande: cmd),
                      pied: null);
                }),
          ]);
}

class _ModaleFacture extends StatefulWidget {
  const _ModaleFacture({required this.contexte, required this.ecran, required this.commande});
  final ContexteEcran contexte;
  final BuildContext ecran;
  final Fiche commande;
  @override
  State<_ModaleFacture> createState() => _EtatModaleFacture();
}

class _EtatModaleFacture extends State<_ModaleFacture> {
  late final ControleurFormulaire _f;
  late final List<Fiche> _lignes;
  late final List<TextEditingController> _qtes, _prix;

  @override
  void initState() {
    super.initState();
    final c = widget.contexte;
    // Par défaut la facture est celle de ce qui est REÇU, au prix du bon de commande : l'agent recopie ce que le fournisseur a réellement facturé.
    _lignes = achResteALivrer(widget.commande, c.magasin.collection('livraisons').actives);
    _qtes = [for (final l in _lignes) TextEditingController(text: '${l['recue']}')];
    _prix = [for (final l in _lignes) TextEditingController(text: '${l['prixUnitaire']}')];
    for (final t in [..._qtes, ..._prix]) {
      t.addListener(() => setState(() {}));
    }
    final bons = achLivraisonsDeCommande(widget.commande['reference'], c.magasin.collection('livraisons').actives);
    _f = ControleurFormulaire([
      const ChampDef(nom: 'numeroFournisseur', libelle: 'N° de la facture du fournisseur', requis: true),
      const ChampDef(nom: 'numeroNormalise', libelle: 'N° normalisé (code de la facture normalisée)', aide: 'Facultatif : le code porté par la facture normalisée du fournisseur.'),
      const ChampDef(nom: 'date', libelle: 'Date de la facture', type: TypeChamp.date, requis: true),
      const ChampDef(nom: 'echeance', libelle: 'Échéance', type: TypeChamp.date, aide: 'Vide : proposée d’après le délai de règlement de la fiche du fournisseur, s’il en porte un.'),
      const ChampDef(nom: 'montantTVA', libelle: 'TVA (FCFA, ligne séparée)', type: TypeChamp.nombre, aide: 'Facultative : le montant de TVA porté par la facture.'),
      if (bons.length > 1)
        ChampDef(
            nom: 'blRef',
            libelle: 'Bon de livraison facturé',
            type: TypeChamp.select,
            aide: 'Vide : la facture se rapproche de TOUS les bons de la commande.',
            options: [for (final b in bons) OptionChamp('${b['reference']}', '${b['reference']} — ${_date(b['date'])}')]),
    ], {
      'date': iso(c.aujourdhui)
    });
  }

  @override
  void dispose() {
    _f.dispose();
    for (final t in [..._qtes, ..._prix]) {
      t.dispose();
    }
    super.dispose();
  }

  num _q(int i) => achNombreSaisi(_qtes[i].text) ?? 0;
  num _p(int i) => achNombreSaisi(_prix[i].text) ?? 0;

  void _enregistrer(VoidCallback fermer) {
    final c = widget.contexte;
    final v = _f.valider();
    if (v == null) {
      ToastsSigh.afficher(widget.ecran, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
      return;
    }
    final col = c.magasin.collection('facturesFournisseurs');
    final code = '${widget.commande['fournisseur']}';
    final Fiche fiche;
    try {
      fiche = achFactureEnregistree(
          saisie: v,
          lignes: [
            for (final (i, l) in _lignes.indexed) {...l, 'quantite': _qtes[i].text, 'prixUnitaire': _prix[i].text}
          ],
          commande: widget.commande,
          fournisseur: c.magasin.collection('fournisseurs').actives.where((x) => '${x['code']}' == code).firstOrNull,
          livraisons: c.magasin.collection('livraisons').actives,
          factures: col.toutes,
          // La série des factures fournisseurs suit celle du registre (plus grand rang de l'année + 1), sur les fiches existantes, archivées comprises.
          referenceSuivante: () {
            final serie = _serieFacture(col.toutes, c.aujourdhui);
            return referenceAchatSuivante(serie.racine, serie.largeur, col.toutes);
          });
    } on AchRefus catch (e) {
      refuserAch(widget.ecran, e);
      return;
    }
    final ins = col.inserer({...fiche, 'saisiPar': acteur(c).nom, 'statut': 'actif'}, prefixe: 'FF');
    fermer();
    ToastsSigh.afficher(widget.ecran, 'Facture ${fiche['reference']} enregistrée.',
        type: fiche['statutRappro'] == 'rapproche' ? TypeToast.succes : TypeToast.attention,
        detail: fiche['statutRappro'] == 'rapproche'
            ? 'Rapprochement conforme : commande, réception et facture concordent. Reste à la valider et à la comptabiliser.'
            : 'Rapprochement en ANOMALIE : la facture diffère de ce qui est commandé ou reçu (écart de ${money(fiche['ecart'])}). Le détail est à sa fiche.',
        duree: const Duration(seconds: 9),
        annuler: ins.annuler);
  }

  @override
  Widget build(BuildContext context) {
    Widget cel(Widget w, {bool droite = false}) =>
        Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8), child: Align(alignment: droite ? Alignment.centerRight : Alignment.centerLeft, child: w));
    Widget tete(String t, {bool droite = false}) =>
        cel(Text(t.toUpperCase(), style: const TextStyle(color: JetonsShell.slate500, fontSize: 12, fontWeight: FontWeight.w600)), droite: droite);
    Widget saisie(String cle, TextEditingController ctl) => SizedBox(
        width: 104,
        child: TextField(key: Key(cle), controller: ctl, textAlign: TextAlign.right, keyboardType: TextInputType.number, style: styleSaisie, decoration: decorationChamp()));
    final ht = [for (final (i, _) in _lignes.indexed) _q(i) * _p(i)].fold<num>(0, (a, x) => a + x);
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const NoteSigh('Recopier ce que le fournisseur a FACTURÉ : la quantité et le prix de chaque ligne. Tout écart avec le bon de commande ou la réception est signalé à l’enregistrement.'),
      const SizedBox(height: 16),
      FormulaireSigh(controleur: _f),
      const SizedBox(height: 16),
      Container(
        decoration: BoxDecoration(border: Border.all(color: JetonsShell.slate200), borderRadius: BorderRadius.circular(8)),
        child: Table(columnWidths: const {
          0: FlexColumnWidth(3),
          1: FlexColumnWidth(1),
          2: FlexColumnWidth(1),
          3: FlexColumnWidth(1.2),
          4: FixedColumnWidth(124),
          5: FixedColumnWidth(124),
          6: FlexColumnWidth(1.3),
        }, children: [
          TableRow(decoration: const BoxDecoration(color: JetonsShell.slate50), children: [
            tete('Article'),
            tete('Commandé', droite: true),
            tete('Reçu', droite: true),
            tete('Prix du BC', droite: true),
            tete('Qté facturée', droite: true),
            tete('Prix facturé', droite: true),
            tete('Montant', droite: true),
          ]),
          for (final (i, l) in _lignes.indexed)
            TableRow(decoration: const BoxDecoration(border: Border(top: BorderSide(color: JetonsShell.slate100))), children: [
              cel(Text('${l['produit']}', style: const TextStyle(color: JetonsShell.slate700, fontSize: 14))),
              cel(Text(qte(l['commandee'])), droite: true),
              cel(Text(qte(l['recue']), style: TextStyle(color: _q(i) != (l['recue'] as num) ? JetonsShell.danger600 : JetonsShell.slate900)), droite: true),
              cel(Text(_m(l['prixUnitaire']), style: TextStyle(color: _p(i) != (l['prixUnitaire'] as num) ? JetonsShell.danger600 : JetonsShell.slate900)), droite: true),
              cel(saisie('facture:qte:$i', _qtes[i]), droite: true),
              cel(saisie('facture:prix:$i', _prix[i]), droite: true),
              cel(Text(_m(_q(i) * _p(i)), style: const TextStyle(fontWeight: FontWeight.w600)), droite: true),
            ]),
          TableRow(decoration: const BoxDecoration(color: JetonsShell.slate50, border: Border(top: BorderSide(color: JetonsShell.slate200))), children: [
            cel(const Text('TOTAL HORS TAXES', style: TextStyle(fontWeight: FontWeight.w600))),
            cel(const SizedBox()),
            cel(const SizedBox()),
            cel(const SizedBox()),
            cel(const SizedBox()),
            cel(const SizedBox()),
            cel(Text(_m(ht), key: const Key('facture:total-ht'), style: const TextStyle(color: JetonsShell.navy900, fontWeight: FontWeight.w700)), droite: true),
          ]),
        ]),
      ),
      const SizedBox(height: 16),
      Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: () => Navigator.of(context).pop()),
        const SizedBox(width: 8),
        BoutonSigh(libelle: 'Enregistrer la facture', icone: LucideIcons.save, onPressed: () => _enregistrer(() => Navigator.of(context).pop())),
      ]),
    ]);
  }
}

/// La série des factures fournisseurs pour l'année de [jour] : la racine et la largeur du rang sont celles des références DÉJÀ au registre (ni préfixe ni largeur
/// ne sont écrits ici). Un registre vide range la référence par année seule, à la largeur de rang de la série des bons de commande (référentiel de numérotation).
({String racine, int largeur}) _serieFacture(Iterable<Fiche> toutes, DateTime jour) {
  final an = '${jour.year}';
  final re = RegExp(r'^(.*?)(\d{4})([^0-9]*)(\d+)$');
  for (final f in toutes) {
    final m = re.firstMatch('${f['reference'] ?? ''}');
    if (m != null) return (racine: '${m.group(1)}$an${m.group(3)}', largeur: m.group(4)!.length);
  }
  return (racine: '$an-', largeur: Numerotation.serie('achats.commandes', date: jour).largeur);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// LA FICHE D'UNE FACTURE : rapprochement à trois, totaux, AIB, ventilation comptable, règlements, avoirs, scan
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Ce que le tiroir ajoute sous la fiche d'origine.
class FicheFactureFournisseur extends StatelessWidget {
  const FicheFactureFournisseur({super.key, required this.factureId});
  final Object? factureId;

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('facturesFournisseurs');
    return ListenableBuilder(
        listenable: Listenable.merge([col, c.magasin.collection('ecritures'), c.magasin.collection('livraisons')]),
        builder: (context, _) {
          final r = col.parId(factureId);
          if (r == null) return const VideSigh('Cette facture n’est plus au registre.', icone: LucideIcons.fileX);
          final t = achTotauxFacture(r);
          final rap = rapprochementDe(c, r);
          final p = achPayable(r, c.magasin.collection('livraisons').actives);
          final ecritures = ecrituresDeLaPiece(c, r);
          final ventilation = ecritures.isEmpty ? achVentilationFacture(r, compteFournisseur: compteFournisseurAchats(c, r['date'])) : ecritures;
          final retenue = r['retenueAib'];
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            intertitre('Rapprochement à trois : bon de commande = réception = facture'),
            if (rap.statut == 'non_rapproche')
              const NoteSigh('Ni bon de commande ni bon de livraison ne se rattache à cette facture : le rapprochement n’est pas possible.', ton: TonSigh.attention, icone: LucideIcons.unlink)
            else if (rap.lignes.isEmpty)
              DescListeSigh([
                ('Montant commandé', money(rap.montantCommande)),
                ('Montant reçu', money(rap.montantRecu)),
                ('Montant facturé (hors taxes)', money(rap.montantFacture)),
                ('Écart', rap.ecart == 0 ? const BadgeSigh('Conforme', ton: TonSigh.succes) : BadgeSigh(money(rap.ecart), ton: TonSigh.danger)),
              ])
            else
              KeyedSubtree(
                  key: const Key('facture:rapprochement'),
                  child: MiniTableauSigh(colonnes: [
                    ColonneMini('Article', (l) => '${l['produit']}'),
                    ColonneMini('Commandé', (l) => qte(l['commandee']), droite: true),
                    ColonneMini('Reçu', (l) => qte(l['recue']), droite: true),
                    ColonneMini('Facturé', (l) => qte(l['facturee']), droite: true),
                    ColonneMini('Prix du BC', (l) => l['prixCommande'] == null ? '—' : _m(l['prixCommande']), droite: true),
                    ColonneMini('Prix facturé', (l) => l['prixFacture'] == null ? '—' : _m(l['prixFacture']), droite: true),
                    ColonneMini('Verdict', (l) => (l['anomalies'] as List).isEmpty ? 'Conforme' : [for (final a in l['anomalies'] as List) achLibelleAnomalie(a)].join(' ; '),
                        rendu: (l) => (l['anomalies'] as List).isEmpty
                            ? const BadgeSigh('Conforme', ton: TonSigh.succes)
                            : Text([for (final a in l['anomalies'] as List) achLibelleAnomalie(a)].join(' ; '),
                                style: const TextStyle(color: JetonsShell.danger600, fontSize: 12, fontWeight: FontWeight.w600))),
                  ], lignes: rap.lignes)),
            intertitre('Totaux'),
            ligneTotal('Hors taxes', t.ht),
            ligneTotal('TVA', t.tva),
            ligneTotal('Toutes taxes', t.ttc, fort: true),
            if (retenue is Map) ligneTotal('AIB retenu à la source (${retenue['taux']} % saisi)', -t.aibRetenu),
            if (t.avoirs > 0) ligneTotal('Avoirs du fournisseur', -t.avoirs),
            ligneTotal('Net à payer', t.netAPayer, fort: true),
            ligneTotal('Réglé', t.regle),
            ligneTotal('Reste à payer', t.reste, fort: true, couleur: t.reste > 0 ? JetonsShell.warning600 : JetonsShell.success600),
            if (p.retenuEcarts > 0)
              KeyedSubtree(
                  key: const Key('facture:payable'),
                  child: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: NoteSigh(
                          'Payable maintenant : ${money(p.payable)}. ${money(p.retenuEcarts)} restent suspendus à un écart de livraison ouvert, jusqu’à l’avoir du fournisseur ou la relivraison du reliquat.',
                          ton: TonSigh.attention,
                          icone: LucideIcons.scale))),
            intertitre('Ventilation comptable'),
            KeyedSubtree(
                key: const Key('facture:ventilation'),
                child: MiniTableauSigh(colonnes: [
                  ColonneMini('Journal', (l) => '${l['journal'] ?? achComptesAchat().journal}'),
                  ColonneMini('Compte', (l) => '${l['compte']}'),
                  ColonneMini('Intitulé', (l) => '${l['compteLibelle'] ?? ''}'),
                  ColonneMini('Débit', (l) => (l['debit'] as num) == 0 ? '' : _m(l['debit']), droite: true),
                  ColonneMini('Crédit', (l) => (l['credit'] as num) == 0 ? '' : _m(l['credit']), droite: true),
                ], lignes: ventilation)),
            Padding(
                padding: const EdgeInsets.only(top: 8),
                child: NoteSigh(
                    ecritures.isEmpty ? achVentilationAValider : 'Écritures passées au journal (brouillon tant que le Comptable ne les a pas validées). $achVentilationAValider',
                    icone: LucideIcons.info)),
            if (_liste(r['reglements']).isNotEmpty) ...[
              intertitre('Règlements'),
              MiniTableauSigh(colonnes: [
                ColonneMini('Date', (x) => _date(x['date'])),
                ColonneMini('Mode', (x) => achLibelleModeReglement(x['mode'])),
                ColonneMini('Référence', (x) => '${x['reference'] ?? '—'}'),
                ColonneMini('Montant', (x) => _m(x['montant']), droite: true),
                ColonneMini('Par', (x) => '${x['par'] ?? ''}'),
              ], lignes: _liste(r['reglements'])),
            ],
            if (_liste(r['avoirs']).isNotEmpty) ...[
              intertitre('Avoirs du fournisseur'),
              MiniTableauSigh(colonnes: [
                ColonneMini('N° avoir', (x) => '${x['numero']}'),
                ColonneMini('Date', (x) => _date(x['date'])),
                ColonneMini('Motif', (x) => '${x['motif'] ?? '—'}'),
                ColonneMini('Montant', (x) => _m(x['montant']), droite: true),
              ], lignes: _liste(r['avoirs'])),
            ],
            intertitre('Scan de la facture'),
            ScanPieceAchat(collection: 'facturesFournisseurs', piece: r, type: 'Facture fournisseur', numero: '${r['numeroFournisseur'] ?? r['reference']}'),
          ]);
        });
  }
}

/// La facture imprimée (fiche de rapprochement et de règlement).
PieceA4 pieceFactureFournisseur(ContexteEcran c, Fiche r, {required String reference}) {
  final t = achTotauxFacture(r);
  final rap = rapprochementDe(c, r);
  final retenue = r['retenueAib'];
  return PieceA4(
    titre: 'Facture fournisseur — fiche de rapprochement',
    sousTitre: '${r['reference']} — ${r['fournisseurNom'] ?? ''}',
    reference: reference,
    utilisateur: acteur(c).nom,
    edite: c.aujourdhui,
    cartouche: [
      ('N° interne', '${r['reference']}'),
      ('N° de la facture', '${r['numeroFournisseur'] ?? ''}'),
      ('N° normalisé', '${r['numeroNormalise'] ?? '—'}'),
      ('Date', _date(r['date'])),
      ('Bon de commande', '${r['commandeRef'] ?? '—'}'),
      ('Échéance', _date(r['echeance']).isEmpty ? '—' : _date(r['echeance'])),
    ],
    blocs: [
      if (rap.lignes.isNotEmpty)
        BlocTableau(
            TableauEtat(colonnes: [
              ColonneEtat(libelle: 'Article', valeur: (l) => l['produit']),
              ColonneEtat(libelle: 'Commandé', valeur: (l) => qte(l['commandee']), droite: true),
              ColonneEtat(libelle: 'Reçu', valeur: (l) => qte(l['recue']), droite: true),
              ColonneEtat(libelle: 'Facturé', valeur: (l) => qte(l['facturee']), droite: true),
              ColonneEtat(libelle: 'Prix du BC', valeur: (l) => l['prixCommande'] == null ? '—' : _m(l['prixCommande']), droite: true),
              ColonneEtat(libelle: 'Prix facturé', valeur: (l) => l['prixFacture'] == null ? '—' : _m(l['prixFacture']), droite: true),
              ColonneEtat(libelle: 'Verdict', valeur: (l) => (l['anomalies'] as List).isEmpty ? 'Conforme' : [for (final a in l['anomalies'] as List) achLibelleAnomalie(a)].join(' ; ')),
            ], lignes: rap.lignes),
            titre: 'Rapprochement à trois'),
      BlocTexte('Hors taxes : ${money(t.ht)} — TVA : ${money(t.tva)} — Toutes taxes : ${money(t.ttc)}', gras: true),
      if (retenue is Map) BlocTexte('AIB retenu à la source : ${money(t.aibRetenu)} (${retenue['taux']} % de ${money(retenue['base'])}, taux saisi).'),
      if (t.avoirs > 0) BlocTexte('Avoirs du fournisseur : ${money(t.avoirs)}'),
      BlocTexte('Net à payer : ${money(t.netAPayer)} — Réglé : ${money(t.regle)} — Reste à payer : ${money(t.reste)}', gras: true),
      for (final x in _liste(r['reglements'])) BlocTexte('Règlement du ${_date(x['date'])} : ${money(x['montant'])} par ${achLibelleModeReglement(x['mode']).toLowerCase()}${x['reference'] == null ? '' : ' (${x['reference']})'}.'),
    ],
    signatures: const [
      Signature('Le Comptable', qualite: PaiQualite.comptable),
      Signature('La Direction', qualite: PaiQualite.daf, mention: 'Bon à payer'),
    ],
  );
}

void imprimerFactureFournisseur(BuildContext ctx, Fiche r) {
  final c = ContexteEcran.of(ctx);
  afficherApercu(ctx, pieceFactureFournisseur(c, r, reference: PieceA4.reference_(c.aujourdhui, ImpressionPoste.prochainNumero())));
}

/// L'ATTESTATION DE RETENUE D'AIB : ce que la clinique a retenu à la source sur la facture, au taux SAISI à la retenue (aucun barème), à remettre au fournisseur.
PieceA4 pieceAttestationAib(ContexteEcran c, Fiche r, {required String reference}) {
  final ret = (r['retenueAib'] as Map).cast<String, Object?>();
  final four = c.magasin.collection('fournisseurs').actives.where((x) => '${x['code']}' == '${r['fournisseur']}').firstOrNull;
  final ifu = '${r['fournisseurIfu'] ?? four?['ifu'] ?? ''}';
  return PieceA4(
    titre: 'ATTESTATION DE RETENUE À LA SOURCE — AIB',
    sousTitre: 'Facture ${r['numeroFournisseur'] ?? r['reference']} — ${r['fournisseurNom'] ?? ''}',
    reference: reference,
    utilisateur: acteur(c).nom,
    edite: c.aujourdhui,
    cartouche: [
      ('Fournisseur', '${r['fournisseurNom'] ?? ''}'),
      ('IFU du fournisseur', ifu.isEmpty ? 'Non renseigné' : ifu),
      ('Facture', '${r['numeroFournisseur'] ?? r['reference']}'),
      ('Date de la facture', _date(r['date'])),
      ('Date de la retenue', _date(ret['date'])),
      ('À reverser à l’État le', _date(ret['reversement'])),
    ],
    blocs: [
      BlocTableau(TableauEtat(colonnes: [
        ColonneEtat(libelle: 'Base de la retenue', valeur: (l) => money(l['base']), droite: true),
        ColonneEtat(libelle: 'Taux saisi', valeur: (l) => '${l['taux']} %', droite: true),
        ColonneEtat(libelle: 'AIB retenu', valeur: (l) => money(l['montant']), droite: true),
      ], lignes: [
        ret
      ])),
      BlocTexte('La clinique atteste avoir retenu à la source, sur la facture ci-dessus, la somme de ${money(ret['montant'])} au titre de l’acompte sur impôt assis sur les bénéfices (AIB), pour reversement à l’État.'),
      BlocTexte('Net réglé au fournisseur : ${money(achTotauxFacture(r).netAPayer)}.', gras: true),
    ],
    signatures: const [
      Signature('Le Comptable', qualite: PaiQualite.comptable),
      Signature('La Direction', qualite: PaiQualite.daf),
    ],
  );
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// LES GESTES : valider et comptabiliser, enregistrer un règlement, enregistrer un avoir
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// « Valider et comptabiliser » : la pièce du journal des achats (brouillon, équilibrée — RG-10), la facture PORTE ses écritures.
Future<void> comptabiliserFacture(BuildContext ctx, Fiche r) async {
  final c = ContexteEcran.of(ctx);
  final compte = compteFournisseurAchats(c, r['date']);
  final ventilation = achVentilationFacture(r, compteFournisseur: compte);
  final ok = await confirmerSigh(ctx,
      titre: 'Valider et comptabiliser la facture ${r['reference']} ?',
      message:
          'Journal des achats : débit ${ventilation.first['compte']} (${ventilation.first['compteLibelle']}), crédit ${ventilation.last['compte']} (${ventilation.last['compteLibelle']}), ${money(achTotauxFacture(r).ttc)}. La pièce naît en brouillon. $achVentilationAValider',
      libelleOk: 'Valider et comptabiliser');
  if (!ok || !ctx.mounted) return;
  final col = c.magasin.collection('facturesFournisseurs');
  final vivante = col.parId(r['id']);
  if (vivante == null) {
    ToastsSigh.afficher(ctx, 'Cette facture n’est plus au registre (archivée).', type: TypeToast.erreur);
    return;
  }
  final List<Fiche> lignes;
  try {
    lignes = achEcrituresFacture(
        facture: vivante,
        ecritures: c.magasin.collection('ecritures').toutes,
        exercices: c.magasin.collection('exercices').toutes,
        compteFournisseur: compte,
        saisiPar: acteur(c).nom);
  } on AchRefus catch (e) {
    refuserAch(ctx, e);
    return;
  }
  final posees = poserEcritures(ctx, c, lignes);
  if (posees == null) return;
  final annuler = col.mettreAJour(vivante['id'], {'ecritureIds': posees.ids, 'comptabiliseePar': acteur(c).nom, 'comptabiliseeLe': iso(c.aujourdhui)});
  c.magasin.journaliser('Comptabilisation d’une facture fournisseur', 'M7', 'FactureFournisseur', '${vivante['reference']}', null, {'montant': achTotauxFacture(vivante).ttc, 'ecritures': posees.ids.length});
  ToastsSigh.afficher(ctx, 'Facture ${vivante['reference']} comptabilisée (brouillon).',
      type: TypeToast.succes, detail: 'Journal des achats : débit ${ventilation.first['compte']}, crédit ${ventilation.last['compte']}.', annuler: () {
    annuler();
    posees.annuler();
  });
}

/// « Enregistrer un règlement » : virement, chèque, espèces ou Mobile Money ; le compte de trésorerie se choisit parmi les fiches de trésorerie de la clinique.
/// Le montant proposé est ce qui est PAYABLE maintenant (un écart de livraison ouvert en suspend la valeur).
void reglerFacture(BuildContext ctx, Fiche r) {
  final c = ContexteEcran.of(ctx);
  final livraisons = c.magasin.collection('livraisons');
  final p = achPayable(r, livraisons.actives);
  final banques = c.magasin.collection('banques').actives;
  final ctl = ControleurFormulaire([
    const ChampDef(nom: 'date', libelle: 'Date du règlement', type: TypeChamp.date, requis: true),
    ChampDef(nom: 'mode', libelle: 'Mode de règlement', type: TypeChamp.select, requis: true, options: [for (final m in achModesReglement) OptionChamp(m.$1, m.$2)]),
    const ChampDef(nom: 'montant', libelle: 'Montant réglé (FCFA)', type: TypeChamp.nombre, requis: true),
    const ChampDef(nom: 'reference', libelle: 'Référence (n° de chèque, de virement, de transaction)'),
    ChampDef(
        nom: 'compteTresorerie',
        libelle: 'Compte de trésorerie débité',
        type: TypeChamp.select,
        requis: true,
        col: ColChamp.plein,
        options: [for (final b in banques) OptionChamp('${b['id']}', '${b['intitule']} (${b['compteComptable']})')]),
  ], {
    'date': iso(c.aujourdhui),
    'montant': '${p.payable}',
    if (banques.length == 1) 'compteTresorerie': '${banques.single['id']}',
  });
  afficherModale<void>(ctx,
      titre: 'Règlement — ${r['reference']}',
      sousTitre: '${r['fournisseurNom']} : reste dû ${money(achTotauxFacture(r).reste)}',
      corps: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (p.retenuEcarts > 0) ...[
          KeyedSubtree(
              key: const Key('reglement:payable'),
              child: NoteSigh(
                  'Payable maintenant : ${money(p.payable)}. ${money(p.retenuEcarts)} restent suspendus à un écart de livraison ouvert, jusqu’à l’avoir du fournisseur ou la relivraison.',
                  ton: TonSigh.attention,
                  icone: LucideIcons.scale)),
          const SizedBox(height: 12),
        ],
        FormulaireSigh(controleur: ctl),
      ]),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                libelle: 'Enregistrer le règlement',
                icone: LucideIcons.check,
                onPressed: () {
                  final v = ctl.valider();
                  if (v == null) {
                    ToastsSigh.afficher(ctx, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
                    return;
                  }
                  final col = c.magasin.collection('facturesFournisseurs');
                  final vivante = col.parId(r['id']) ?? r;
                  final ({Fiche patch, Fiche reglement, List<Fiche> ecritures}) rg;
                  try {
                    rg = achEnregistrerReglement(
                        facture: vivante,
                        livraisons: livraisons.actives,
                        saisie: v,
                        tresorerie: banques.where((b) => '${b['id']}' == '${v['compteTresorerie']}').firstOrNull,
                        ecritures: c.magasin.collection('ecritures').toutes,
                        exercices: c.magasin.collection('exercices').toutes,
                        compteFournisseur: compteFournisseurAchats(c, v['date']),
                        par: acteur(c).nom);
                  } on AchRefus catch (e) {
                    refuserAch(ctx, e);
                    return;
                  }
                  final posees = poserEcritures(ctx, c, rg.ecritures);
                  if (posees == null) return;
                  final annuler = col.mettreAJour(vivante['id'], {
                    ...rg.patch,
                    'ecritureReglementIds': [...((vivante['ecritureReglementIds'] as List?) ?? const []), ...posees.ids]
                  });
                  // Une commande entièrement livrée dont la facture est soldée est SOLDÉE.
                  VoidCallback? annulerCommande;
                  final cmd = commandeDeRef(c.magasin, vivante['commandeRef']);
                  if (rg.patch['statutPaiement'] == reglementPayee && cmd != null && cmd['statutCommande'] == 'livree') {
                    annulerCommande = c.magasin.collection('commandes').mettreAJour(cmd['id'], {'statutCommande': 'soldee'});
                  }
                  c.magasin.journaliser('Règlement d’une facture fournisseur', 'M7', 'FactureFournisseur', '${vivante['reference']}', null,
                      {'montant': rg.reglement['montant'], 'mode': rg.reglement['mode'], 'statut': rg.patch['statutPaiement']});
                  fermer();
                  ToastsSigh.afficher(ctx, 'Règlement de ${money(rg.reglement['montant'])} enregistré.',
                      type: TypeToast.succes,
                      detail: '${achLibelleModeReglement(rg.reglement['mode'])} — facture ${reglementsFournisseur['${rg.patch['statutPaiement']}']?.$1.toLowerCase() ?? ''}.',
                      annuler: () {
                    annulerCommande?.call();
                    annuler();
                    posees.annuler();
                  });
                }),
          ]);
}

/// « Enregistrer un avoir » du fournisseur sur la facture : numéro, date, montant, motif. L'avoir réduit le net à payer ; sur une facture comptabilisée il
/// contre-passe la charge au prorata.
void avoirSurFacture(BuildContext ctx, Fiche r) {
  final c = ContexteEcran.of(ctx);
  final ctl = ControleurFormulaire([
    const ChampDef(nom: 'numero', libelle: 'N° de l’avoir du fournisseur', requis: true),
    const ChampDef(nom: 'date', libelle: 'Date de l’avoir', type: TypeChamp.date, requis: true),
    const ChampDef(nom: 'montant', libelle: 'Montant de l’avoir (FCFA)', type: TypeChamp.nombre, requis: true),
    const ChampDef(nom: 'motif', libelle: 'Motif', col: ColChamp.plein, aide: 'Par exemple : articles endommagés, manquants, erreur de prix.'),
  ], {
    'date': iso(c.aujourdhui)
  });
  afficherModale<void>(ctx,
      titre: 'Avoir du fournisseur — ${r['reference']}',
      sousTitre: '${r['fournisseurNom']} : reste dû ${money(achTotauxFacture(r).reste)}',
      corps: FormulaireSigh(controleur: ctl),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                libelle: 'Enregistrer l’avoir',
                icone: LucideIcons.check,
                onPressed: () {
                  final v = ctl.valider();
                  if (v == null) {
                    ToastsSigh.afficher(ctx, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
                    return;
                  }
                  final col = c.magasin.collection('facturesFournisseurs');
                  final vivante = col.parId(r['id']) ?? r;
                  final ({Fiche patch, Fiche avoir, List<Fiche> ecritures}) av;
                  try {
                    av = achEnregistrerAvoir(
                        facture: vivante,
                        saisie: v,
                        ecritures: c.magasin.collection('ecritures').toutes,
                        exercices: c.magasin.collection('exercices').toutes,
                        compteFournisseur: compteFournisseurAchats(c, v['date']),
                        par: acteur(c).nom);
                  } on AchRefus catch (e) {
                    refuserAch(ctx, e);
                    return;
                  }
                  final posees = poserEcritures(ctx, c, av.ecritures);
                  if (posees == null) return;
                  final annuler = col.mettreAJour(vivante['id'], av.patch);
                  c.magasin.journaliser('Avoir sur une facture fournisseur', 'M7', 'FactureFournisseur', '${vivante['reference']}', null, {'avoir': av.avoir['numero'], 'montant': av.avoir['montant']});
                  fermer();
                  ToastsSigh.afficher(ctx, 'Avoir ${av.avoir['numero']} de ${money(av.avoir['montant'])} enregistré.',
                      type: TypeToast.succes,
                      detail: 'Net à payer ramené à ${money(achTotauxFacture({...vivante, ...av.patch}).netAPayer)}. Un écart de livraison couvert par cet avoir se rattache à l’écran « Écarts de livraison ».',
                      annuler: () {
                    annuler();
                    posees.annuler();
                  });
                }),
          ]);
}

/// Les gestes de ligne d'une facture (chacun absent hors de son état ou sans le droit d'éditer).
List<Widget> actionsFactureV2(BuildContext ctx, ContexteEcran c, Fiche r) {
  final t = achTotauxFacture(r);
  return [
    BoutonIcone(icone: LucideIcons.printer, libelle: 'Imprimer la fiche', onPressed: () => imprimerFactureFournisseur(ctx, r)),
    if (c.droit.editer && achStatutComptable(r) == 'a_comptabiliser') BoutonIcone(icone: LucideIcons.bookCheck, libelle: 'Valider et comptabiliser', onPressed: () => comptabiliserFacture(ctx, r)),
    if (c.droit.editer && achStatutComptable(r) == 'comptabilisee' && t.reste > 0) BoutonIcone(icone: LucideIcons.banknote, libelle: 'Enregistrer un règlement', onPressed: () => reglerFacture(ctx, r)),
    if (c.droit.editer && t.reste > 0) BoutonIcone(icone: LucideIcons.receiptText, libelle: 'Enregistrer un avoir', onPressed: () => avoirSurFacture(ctx, r)),
    if (r['retenueAib'] is Map)
      BoutonIcone(
          icone: LucideIcons.fileBadge,
          libelle: 'Attestation de retenue AIB',
          onPressed: () => afficherApercu(ctx, pieceAttestationAib(c, r, reference: PieceA4.reference_(c.aujourdhui, ImpressionPoste.prochainNumero())))),
  ];
}

/// Le pied du tiroir d'une facture : imprimer, et les gestes d'écriture que son état permet.
List<Widget> actionsPiedFacture(BuildContext ctx, ContexteEcran c, Fiche r) {
  final t = achTotauxFacture(r);
  return [
    BoutonSigh(libelle: 'Imprimer', icone: LucideIcons.printer, variante: VarianteBouton.secondaire, onPressed: () => imprimerFactureFournisseur(ctx, r)),
    if (c.droit.editer && achStatutComptable(r) == 'a_comptabiliser')
      BoutonSigh(libelle: 'Valider et comptabiliser', icone: LucideIcons.bookCheck, onPressed: () => comptabiliserFacture(ctx, r)),
    if (c.droit.editer && achStatutComptable(r) == 'comptabilisee' && t.reste > 0)
      BoutonSigh(libelle: 'Enregistrer un règlement', icone: LucideIcons.banknote, onPressed: () => reglerFacture(ctx, r)),
  ];
}
