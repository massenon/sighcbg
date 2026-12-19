import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/icones.dart';
import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../donnees/parcours_caisse.dart';
import '../../donnees/session_caisse_poste.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import 'annonce_normalisation.dart';
import '../../donnees/lecture_factures_poste.dart';
import '../pil/filtres_tableau_bord.dart';
import 'commun.dart';
import 'session_ecrans.dart';
import 'factures.dart';
import 'factures_tiers.dart';
import 'filtres_caisse.dart';
import 'impression.dart';
import 'saisie_versements.dart';
import 'recap_assurance.dart' show RecapAssuranceCaisse;

/// `m8-paiements` — écran de travail de la caisse : il ne crée pas de facture, il ENCAISSE celles qui sont dues.
class EcranPaiements extends StatefulWidget with EcranMaquette {
  const EcranPaiements({super.key});

  @override
  String get description =>
      'Encaissements par espèces, terminal de paiement électronique, MTN Mobile Money et Moov Money.';

  @override
  String get regle =>
      'Écran de travail de la caisse : il ne crée pas de facture mais encaisse celles qui sont dues. Une facture se corrige depuis l’émission ou par un avoir — jamais par retouche d’un règlement déjà passé.';

  @override
  State<EcranPaiements> createState() => _EcranPaiementsState();
}

class _EcranPaiementsState extends State<EcranPaiements> {
  CollectionMagasin? _col;
  CollectionMagasin? _versements;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final col = ContexteEcran.of(context).magasin.collection('factures');
    if (!identical(col, _col)) {
      _col?.removeListener(_maj);
      _col = col..addListener(_maj);
      _versements?.removeListener(_maj);
      _versements = ContexteEcran.of(context).magasin.collection(colVersements)..addListener(_maj);
    }
  }

  @override
  void dispose() {
    _col?.removeListener(_maj);
    _versements?.removeListener(_maj);
    super.dispose();
  }

  void _maj() => setState(() {});

  /// La caisse par sessions (23/11/2026) : sans session OUVERTE, aucune commande (voir `GardeSessionCaisse`).
  @override
  Widget build(BuildContext context) => GardeSessionCaisse(enfant: _corps);

  /// FILTRES AVANCÉS (Direction, 08/12/2026) : la période, le patient, l'assureur, le type de vente, le statut du règlement, le statut fiscal, le mode de règlement (types de
  /// versement en service), l'agent qui a encaissé, le service, le type de prestation et la fourchette de montant. Les deux premiers onglets filtrent les FACTURES (montant total
  /// de la pièce) ; le journal des transactions filtre ses VERSEMENTS (leur date, leur mode, leur caissier, leur montant) sur les factures retenues par les autres axes.
  Widget _corps(BuildContext context) {
    final c = ContexteEcran.of(context);
    final mg = c.magasin;
    return FiltresTableauBord(
        nom: 'paiements',
        titre: 'Paiements',
        axes: (c) => [...axesFiltreFactures(mg, mg.collection('factures').toutes, lecteurFactures(mg)), ...axesMontantCaisse()],
        construire: (context, fl, sortie) {
          final lecteur = lecteurFactures(mg);
          final actives = [for (final f in lecteur.filtrer(_col!.actives, filtreFacturesDe(fl))) if (dansFourchetteMontant(fl, f['montantTTC'])) f];
          final aRegler = [for (final f in actives) if (n(f['reliquat']) > 0) f];
          final sansVersement = FiltreFactures(
              patient: fl['patient'], assureur: fl['assureur'], typeVente: fl['typeVente'], statut: fl['statut'], fiscal: fl['fiscal'], service: fl['service'], prestation: fl['prestation']);
          final numeros = {for (final f in lecteur.filtrer(_col!.actives, sansVersement)) '${f['numero']}'};
          return _contenu(c, actives, aRegler, fl, numeros);
        });
  }

  Widget _contenu(ContexteEcran c, List<Fiche> actives, List<Fiche> aRegler, FiltreTb fl, Set<String> numeros) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // LES KPI PAR MODE lisent les VERSEMENTS (Direction, 20/11/2026) : un règlement 5 000 Mobile Money + 3 000 espèces compte 5 000 d'un côté et 3 000 de l'autre.
      KpiGrilleSigh(kpis: [
        for (final t in typesParMode(c.magasin, actives))
          () {
            final vs = [for (final f in actives) ...versementsDeFacture(f, c.magasin.collection(colVersements).toutes).where((v) => v.type == t.$1)];
            return KpiSigh(
                libelle: t.$2,
                valeur: money(vs.fold<num>(0, (a, v) => a + v.montant)),
                icone: icone(iconeDeMode(t.$1)),
                indice: '${nombre(vs.length)} versement(s)');
          }(),
        // Indicateur du 11/12/2026 (`kpiSomme` du domaine) : le total encaissé, TOUS MODES, des factures retenues par les filtres (mêmes versements que les cartes par mode) ;
        // « — » sans versement.
        () {
          final tous = [for (final f in actives) ...versementsDeFacture(f, c.magasin.collection(colVersements).toutes)];
          return KpiSigh(
              libelle: 'Total encaissé',
              valeur: kpiTexteMontant(kpiSomme([for (final v in tous) {'montant': v.montant}], champMontant: 'montant')),
              icone: LucideIcons.banknote,
              ton: TonSigh.navy,
              indice: 'période filtrée, tous modes');
        }(),
        // Seconde demande du 11/12/2026 : le NOMBRE de factures retenues qui portent au moins un versement ; « — » sans facture.
        KpiSigh(
            libelle: 'Factures encaissées',
            valeur: kpiTexteNombre(kpiNombre([
              for (final f in actives) {'encaissee': versementsDeFacture(f, c.magasin.collection(colVersements).toutes).isEmpty ? 'non' : 'oui'}
            ], champ: 'encaissee', valeurs: const ['oui'])),
            icone: LucideIcons.receipt,
            ton: TonSigh.info,
            indice: 'au moins un versement'),
      ]),
      const SizedBox(height: 16),
      OngletsSigh(onglets: [
        OngletDef(
            id: 'aregler',
            libelle: 'À encaisser',
            compte: aRegler.length,
            construire: (ctx) => TableauSigh(
                  colonnes: [
                    colNumero,
                    colDate,
                    colPatient,
                    colMontant,
                    ColonneTableau(
                        cle: 'montantPaye',
                        libelle: 'Déjà réglé',
                        droite: true,
                        texte: (f) => m(f['montantPaye']),
                        valeurExport: (f) => valeurExportNombre(f['montantPaye'])),
                    colReliquat,
                    colStatutPaiement,
                  ],
                  lignes: aRegler,
                  triInitial: 'date',
                  sensInitial: 'desc',
                  nomExport: 'factures-a-encaisser',
                  messageVide: 'Aucune facture en attente de règlement.',
                  actionsLigne: (context, f) => [
                    // Encaisser est une ÉCRITURE : la commande est absente sans le droit d'éditer (jamais grisée).
                    if (c.droit.editer)
                      BoutonSigh(
                          libelle: 'Encaisser',
                          icone: LucideIcons.banknote,
                          taille: TailleBouton.sm,
                          onPressed: () => _encaisser(context, f)),
                  ],
                )),
        OngletDef(
            id: 'historique',
            libelle: 'Historique des règlements',
            construire: (ctx) => TableauSigh(
                  colonnes: [
                    colNumero,
                    colDate,
                    colPatient,
                    ColonneTableau(
                        cle: 'modePaiement',
                        libelle: 'Mode de règlement',
                        texte: (f) => modeDeFacture(c.magasin, f),
                        rendu: (_, f) => BadgeSigh(modeDeFacture(c.magasin, f),
                            ton: TonSigh.navy)),
                    ColonneTableau(
                        cle: 'montantPaye',
                        libelle: 'Montant réglé',
                        droite: true,
                        texte: (f) => m(f['montantPaye']),
                        valeurExport: (f) => valeurExportNombre(f['montantPaye']),
                        rendu: (_, f) => Text(m(f['montantPaye']),
                            style: const TextStyle(
                                color: JetonsShell.success700,
                                fontSize: 14,
                                height: 20 / 14,
                                fontWeight: FontWeight.w600))),
                    colReliquat,
                    colStatutPaiement,
                  ],
                  lignes: [
                    for (final f in actives)
                      if (n(f['montantPaye']) > 0) f
                  ],
                  taillePage: 15,
                  triInitial: 'date',
                  sensInitial: 'desc',
                  nomExport: 'paiements',
                  // « Imprimer la sélection » : le reçu COMPLET de chaque règlement coché, un par page (le même que « Reçu de paiement »).
                  documentLigne: (ctx, f) => pieceRecuDe(ctx, f),
                  filtres: [
                    FiltreTableau(
                        nom: 'modePaiement',
                        libelle: 'Mode',
                        options: [
                          for (final t in typesParMode(c.magasin, actives)) OptionChamp(t.$1, t.$2),
                          OptionChamp(modeMixte, modeLabel(modeMixte)),
                        ])
                  ],
                  actionsLigne: (context, f) => [
                    BoutonIcone(
                        icone: LucideIcons.printer,
                        libelle: 'Reçu de paiement',
                        onPressed: () => imprimerRecu(context, f)),
                    // ANNULER UN RÈGLEMENT : un geste RÉSERVÉ (la commande est ABSENTE sans le droit, le caissier n'annule pas) ; le moteur le revérifie.
                    if (gestesEcran(c).peut(c.role, gesteVersementAnnuler) && versementsDeFacture(f, c.magasin.collection(colVersements).toutes).any((v) => !v.implicite))
                      BoutonIcone(icone: LucideIcons.undo2, libelle: 'Annuler un règlement', onPressed: () => _annulerReglement(context, f))
                  ],
                )),
        // LE JOURNAL DES TRANSACTIONS (06/12/2026) : une ligne PAR VERSEMENT ; une facture payée en plusieurs modes porte plusieurs lignes.
        OngletDef(id: 'transactions', libelle: 'Transactions', construire: (ctx) => _transactions(c, fl, numeros)),
      ]),
    ]);
  }

  ControleurFormulaire? _periode;

  Widget _transactions(ContexteEcran c, FiltreTb fl, Set<String> numeros) {
    final periode = _periode ??= ControleurFormulaire(const [
      ChampDef(nom: 'du', libelle: 'Du', type: TypeChamp.date, col: ColChamp.tiers),
      ChampDef(nom: 'au', libelle: 'Au', type: TypeChamp.date, col: ColChamp.tiers),
    ], {'du': '', 'au': ''})
      ..addListener(_maj);
    final du = '${periode['du'] ?? ''}'.trim(), au = '${periode['au'] ?? ''}'.trim();
    final mg = c.magasin;
    final types = mg.collection(colTypesVersement).toutes;
    final toutes = journalTransactions(
        factures: mg.collection('factures').actives,
        versements: mg.collection(colVersements).toutes,
        typesFiches: types,
        sessionsCaisse: mg.collection(colSessionsCaisse).toutes,
        libelleRepli: modeLabel);
    final lignes = [
      for (final t in toutes)
        if ((du.isEmpty || t.date.compareTo(du) >= 0) && (au.isEmpty || t.date.compareTo(au) <= 0) && fl.dansPeriode(t.date)) t.enFiche()
    ]..retainWhere((t) =>
        numeros.contains('${t['factureNumero']}') && fl.egal('mode', t['type']) && fl.egal('encaisseur', t['encaissePar']) && dansFourchetteMontant(fl, t['montant']));
    String caissier(Fiche t) => t['encaissePar'] == cleAxeNonRenseigne ? libelleAxeNonRenseigne : '${t['encaissePar']}';
    String nature(Object? k) => libelleNatureTransaction('$k');
    final net = lignes.fold<num>(0, (a, t) => a + n(t['montant']));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 0), child: FormulaireSigh(controleur: periode)),
      Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Text('${nombre(lignes.length)} transaction(s) — net encaissé ${money(net)}', key: const Key('transactions:total'), style: const TextStyle(color: JetonsShell.slate600, fontSize: 13))),
      TableauSigh(
        key: const Key('transactions:tableau'),
        colonnes: [
          ColonneTableau(cle: 'dateHeure', libelle: 'Date et heure', sansCoupure: true, texte: (t) => '${dateDe(t['date'])}${'${t['heure']}'.isEmpty ? '' : ' ${t['heure']}'}', valeur: (t) => t['dateHeure']),
          ColonneTableau(cle: 'numeroRecu', libelle: 'N° de reçu', sansCoupure: true, texte: (t) => '${t['numeroRecu']}'.isEmpty ? '—' : '${t['numeroRecu']}'),
          const ColonneTableau(cle: 'factureNumero', libelle: 'N° de facture', sansCoupure: true),
          const ColonneTableau(cle: 'patient', libelle: 'Patient'),
          ColonneTableau(cle: 'libelleMode', libelle: 'Mode', texte: (t) => '${t['libelleMode']}${'${t['modalite']}'.isEmpty ? '' : ' — ${t['modalite']}'}'),
          ColonneTableau(cle: 'reference', libelle: 'Référence de la transaction', sansCoupure: true, texte: (t) => '${t['reference']}'.isEmpty ? '—' : '${t['reference']}'),
          ColonneTableau(cle: 'montant', libelle: 'Montant', droite: true, texte: (t) => m(t['montant']), valeurExport: (t) => valeurExportNombre(t['montant'])),
          ColonneTableau(cle: 'encaissePar', libelle: 'Encaissé par', texte: caissier),
          ColonneTableau(
              cle: 'nature',
              libelle: 'Nature',
              texte: (t) => nature(t['nature']),
              rendu: (_, t) => BadgeSigh(nature(t['nature']),
                  ton: t['nature'] == 'versement' ? TonSigh.succes : (t['nature'] == 'ancienne' ? TonSigh.neutre : TonSigh.attention))),
        ],
        lignes: lignes,
        taillePage: 15,
        triInitial: 'dateHeure',
        sensInitial: 'desc',
        nomExport: 'transactions-paiements',
        messageVide: 'Aucune transaction sur la période.',
        filtres: [
          FiltreTableau(nom: 'type', libelle: 'Mode', options: [
            for (final k in {for (final t in lignes) '${t['type']}'}) OptionChamp(k, libelleDeType(types, k, repli: modeLabel))
          ]),
          FiltreTableau(nom: 'encaissePar', libelle: 'Encaissé par', options: [
            for (final k in {for (final t in lignes) '${t['encaissePar']}'}) OptionChamp(k, k == cleAxeNonRenseigne ? libelleAxeNonRenseigne : k)
          ]),
          FiltreTableau(nom: 'nature', libelle: 'Nature', options: [
            for (final k in {for (final t in lignes) '${t['nature']}'}) OptionChamp(k, nature(k))
          ]),
        ],
      ),
    ]);
  }

  /// Annuler un règlement (contre-passation) : le versement choisi et ceux du même règlement reçoivent une contre-passation tracée ; le motif est obligatoire.
  void _annulerReglement(BuildContext ctx, Fiche f) {
    final c = ContexteEcran.of(ctx);
    final vs = [for (final v in versementsDeFacture(f, c.magasin.collection(colVersements).toutes)) if (!v.implicite) v];
    final types = c.magasin.collection(colTypesVersement).toutes;
    final form = ControleurFormulaire([
      ChampDef(
          nom: 'versement',
          libelle: 'Versement à annuler (avec ceux du même règlement)',
          type: TypeChamp.select,
          requis: true,
          col: ColChamp.plein,
          options: [for (final v in vs) OptionChamp('${v.id}', '${libelleDeType(types, v.type, repli: modeLabel)} — ${money(v.montant)} — ${dateDe(v.date)}${v.reference.isEmpty ? '' : ' — réf. ${v.reference}'}')]),
      const ChampDef(nom: 'motif', libelle: 'Motif de l’annulation', type: TypeChamp.textarea, requis: true, lignes: 2, col: ColChamp.plein),
    ]);
    afficherModale<void>(ctx,
        titre: 'Annuler un règlement',
        sousTitre: '${f['numero']} — ${f['patient']}',
        corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          const NoteSigh(
              'Un versement ne se supprime jamais : l’annulation écrit une CONTRE-PASSATION par versement du règlement (motif obligatoire, écriture comptable inverse en brouillon) et remet les prestations en attente de règlement. Refusée si une prestation est déjà exécutée ou si la facture est normalisée.',
              ton: TonSigh.attention),
          const SizedBox(height: 12),
          FormulaireSigh(controleur: form),
        ]),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Fermer', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  libelle: 'Contre-passer le règlement',
                  icone: LucideIcons.undo2,
                  onPressed: () {
                    final v = form.valider();
                    if (v == null) {
                      ToastsSigh.afficher(ctx, 'Le formulaire comporte des erreurs.', type: TypeToast.erreur);
                      return;
                    }
                    try {
                      final r = contrepasserVersement(c.magasin, '${v['versement']}',
                          motif: '${v['motif']}', maintenant: c.aujourdhui, droit: () => gestesEcran(c).peut(c.role, gesteVersementAnnuler));
                      fermer();
                      ToastsSigh.afficher(ctx, 'Règlement annulé : ${nombre(r.contrepassations.length)} contre-passation(s).',
                          type: TypeToast.succes, detail: 'Reste dû ${money(r.facture['reliquat'])}. Écriture inverse posée en brouillon.');
                    } on RefusCaisse catch (e) {
                      ToastsSigh.afficher(ctx, 'Annulation refusée.', type: TypeToast.erreur, detail: e.motif, duree: const Duration(seconds: 10));
                    }
                  }),
            ]);
  }

  void _encaisser(BuildContext ctx, Fiche f) => ouvrirEncaissementFacture(ctx, f);
}

/// LA PORTE D'ENCAISSEMENT d'une facture due (le reste dû, en UN ou PLUSIEURS versements de modes différents) : partagée par « Paiements » et « Reliquats ».
/// Guichet d'un patient : ni chèque ni virement.
void ouvrirEncaissementFacture(BuildContext ctx, Fiche f) {
  {
    final reste = n(f['reliquat']);
    final cx = ContexteEcran.of(ctx);
    // LES VERSEMENTS (Direction, 20/11/2026) : « Montant à encaisser » est la somme que les versements doivent totaliser ; le caissier la répartit en un ou plusieurs versements.
    final form = ControleurFormulaire(const [
      ChampDef(nom: 'montant', libelle: 'Montant à encaisser (FCFA)', type: TypeChamp.nombre, requis: true),
      ChampDef(nom: 'observation', libelle: 'Observation', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein),
    ], {
      'montant': '${reste.round()}',
    });
    num montantSaisi() => n(num.tryParse('${form['montant']}'.replaceAll(RegExp(r'\s'), '').replaceAll(',', '.')) ?? 0);
    final sv = SaisieVersements(
        magasin: cx.magasin,
        aRepartir: montantSaisi,
        creditPatient: SessionCaissePoste.creditDuPatient(cx.magasin, '${f['patientId'] ?? ''}'),
        // LA CAUTION D'HOSPITALISATION SE DÉDUIT AU RÈGLEMENT (décision de l'utilisateur du 10/12/2026, maternité comprise) : proposée d'office pour une pièce de séjour.
        cautionDisponible: SaisieVersements.cautionPourFacture(cx.magasin, f),
        // Guichet d'un PATIENT (Direction, 06/12/2026) : espèces, Mobile Money, TPE, crédit patient ; chèque et virement ABSENTS.
        guichetPatient: true,
        // RL-CL-05 : un client libre n'a ni crédit patient ni avance.
        clientLibre: pieceDeClientLibre(f),
        toast: (titre, detail) => ToastsSigh.afficher(ctx, titre, type: TypeToast.erreur, detail: detail));
    form.addListener(() => sv.version.value++);
    // LA FENÊTRE D'ENCAISSEMENT REVUE (utilisateur, 11/12/2026) : quatre temps, dans l'ordre où le caissier les lit — la synthèse de la pièce, l'ASSURANCE du patient
    // (le récapitulatif de la caisse, avec « Ajouter une couverture » / « Modifier la couverture » / « Changer d'assurance » : les modales de « Assurés et cartes », une seule
    // source, absentes sans le droit d'écrire), les prestations à régler, puis le montant et les versements. Aucune règle d'encaissement nouvelle.
    Widget titreSection(String t, IconData icone, {Key? key}) => Padding(
        key: key,
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Row(children: [
          Icon(icone, size: 16, color: JetonsShell.navy700),
          const SizedBox(width: 8),
          Expanded(child: Text(t, style: const TextStyle(color: JetonsShell.slate900, fontSize: 14, fontWeight: FontWeight.w600))),
        ]));
    final lignesPiece = lignesDe(f).where((x) => x['id'] != null || x['designation'] != null).toList();
    final dues = [for (final x in lignesPiece) if (x['statutPaiement'] != 'paye') x];
    afficherModale<void>(ctx,
        titre: 'Encaissement',
        sousTitre: '${f['numero']} — ${f['patient']}',
        taille: TailleModale.lg,
        corps: Column(
            key: const Key('caisse:encaissement-modale'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              // 1. LA PIÈCE.
              RangeesEgalesSigh(colonnes: 4, enfants: [
                KpiSigh(libelle: 'Montant total', valeur: money(f['montantTTC']), icone: LucideIcons.receipt, ton: TonSigh.navy),
                KpiSigh(libelle: 'Part assurance', valeur: n(f['partAssurance']) > 0 ? money(f['partAssurance']) : '—', icone: LucideIcons.shieldCheck, ton: TonSigh.info),
                KpiSigh(libelle: 'Déjà réglé', valeur: money(f['montantPaye']), icone: LucideIcons.circleCheck, ton: TonSigh.succes),
                KpiSigh(libelle: 'Reste à payer', valeur: money(f['reliquat']), icone: LucideIcons.coins, ton: TonSigh.attention),
              ]),
              // LA GRILLE DE LA PIÈCE (11/12/2026) : la synthèse dit sur quelle grille la pièce a été calculée (une pièce émise ne change pas).
              if (n(f['partAssurance']) > 0)
                Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                        f['grilleAppliquee'] == provenanceGrilleAssure
                            ? 'Prise en charge calculée sur la grille propre de l’assuré.'
                            : 'Prise en charge calculée sur la ${'${f['souscripteur'] ?? ''}'.isEmpty ? 'grille de la compagnie' : 'convention de ${f['souscripteur']}'}.',
                        key: const Key('caisse:encaissement-grille'),
                        style: const TextStyle(color: JetonsShell.slate600, fontSize: 12))),
              // 2. L'ASSURANCE.
              titreSection('Assurance', LucideIcons.shieldCheck, key: const Key('caisse:encaissement-section-assurance')),
              if (f['patientId'] != null && cx.magasin.collection('patients').parId(f['patientId']) != null)
                RecapAssuranceCaisse(patientId: f['patientId'], lignes: lignesPiece, pieceEmise: true)
              else
                const Text('Client sans dossier patient : aucune couverture à appliquer.', style: TextStyle(color: JetonsShell.slate500, fontSize: 13)),
              // 3. LES PRESTATIONS À RÉGLER.
              if (dues.isNotEmpty) ...[
                titreSection('Prestations à régler (${dues.length})', LucideIcons.listChecks),
                MiniTableauSigh(colonnes: [
                  ColonneMini('Prestation', (x) => '${x['designation'] ?? x['libelle'] ?? '—'}'),
                  ColonneMini('Qté', (x) => nombre(x['quantite'] ?? 1), droite: true),
                  ColonneMini('Part assureur', (x) => n(x['partAssureur']) > 0 ? money(x['partAssureur']) : '—', droite: true),
                  ColonneMini('Part patient', (x) => money(x['partPatient']), droite: true),
                ], lignes: dues),
              ],
              // 4. LE RÈGLEMENT.
              titreSection('Règlement', LucideIcons.wallet),
              FormulaireSigh(controleur: form),
              // BE 11 (23/11/2026) : le tiers est facturé AVANT l'encaissement ; la caisse n'encaisse que la part restante du patient.
              if (n(f['partTiers']) > 0)
                Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: NoteSigh('Part facturée à un tiers : ${money(f['partTiers'])} (${((f['piecesTiers'] as List?) ?? const []).join(', ')}). Le patient ne règle que sa part : ${money(f['partPatient'])}.',
                        key: const Key('caisse:part-tiers'), icone: LucideIcons.building2)),
              const SizedBox(height: 12),
              sv.construire(),
              // Facture d'un PATIENT : normalisée sans acheteur ni AIB (E3770) ; aucun bandeau à l'écran (retiré le 24/11/2026).
            ]),
        pied: (fermer) => [
              BoutonSigh(
                  libelle: 'Annuler',
                  variante: VarianteBouton.secondaire,
                  onPressed: fermer),
              if (gestePeutEcran(cx, gesteEmettreFactureTiers) && f['numeroMecef'] == null && n(f['montantPaye']) == 0)
                BoutonSigh(
                    key: const Key('caisse:facturer-tiers'),
                    libelle: 'Facturer un tiers',
                    icone: LucideIcons.building2,
                    variante: VarianteBouton.secondaire,
                    onPressed: () => ouvrirNouvelleFactureTiers(ctx, cx, facturePatient: f)),
              BoutonSigh(
                  libelle: 'Valider l’encaissement',
                  icone: LucideIcons.check,
                  onPressed: () {
                    final v = form.valider();
                    if (v == null) {
                      ToastsSigh.afficher(
                          ctx, 'Le formulaire comporte des erreurs.',
                          type: TypeToast.erreur);
                      return;
                    }
                    final montant = n(v['montant']);
                    if (montant <= 0) {
                      ToastsSigh.afficher(
                          ctx, 'Le montant doit être supérieur à zéro.',
                          type: TypeToast.erreur);
                      return;
                    }
                    // Refus nommé : on n'encaisse jamais plus que le reste dû.
                    if (montant > reste) {
                      ToastsSigh.afficher(ctx,
                          'Le montant dépasse le reste dû (${money(reste)}).',
                          type: TypeToast.erreur);
                      return;
                    }
                    final saisis = sv.finaliser();
                    if (saisis == null) return;
                    // L'encaissement passe par le MOTEUR (E2260) : lignes réglées, analyses et imagerie libérées, tâches d'aval, base MECeF et ÉCRITURE
                    // comptable (571, 411 de la part assureur, 706). Un encaissement ne s'annule pas : remboursement ou avoir.
                    final c = ContexteEcran.of(ctx);
                    final ResultatCaisse res;
                    try {
                      res = encaisserFacture(c.magasin, '${f['id']}',
                          montant: montant,
                          versements: saisis,
                          maintenant: c.aujourdhui);
                    } on RefusCaisse catch (e) {
                      ToastsSigh.afficher(ctx, 'Encaissement refusé.',
                          type: TypeToast.erreur,
                          detail: e.motif,
                          duree: const Duration(seconds: 9));
                      return;
                    }
                    if (!(res.montantRegle > 0)) {
                      ToastsSigh.afficher(ctx,
                          'Ce versement ne couvre entièrement aucune ligne de la pièce : régler une ou plusieurs prestations en entier.',
                          type: TypeToast.erreur);
                      return;
                    }
                    // La référence de la transaction et l'observation s'ÉCRIVENT sur la facture (même champ que m8-caisse) : elles ne
                    // vivaient que sur le reçu imprimé une fois, et la réimpression affichait un tiret.
                    final obs = '${v['observation'] ?? ''}'.trim();
                    if (obs.isNotEmpty) {
                      c.magasin.collection('factures').mettreAJour('${f['id']}', {'observationReglement': obs});
                    }
                    fermer();
                    annoncerNormalisation(ctx, res.normalisation);
                    ToastsSigh.afficher(ctx,
                        'Encaissement de ${money(res.montantRegle)} enregistré.',
                        type: TypeToast.succes,
                        detail: (res.restantDu > 0
                                ? 'Reliquat de ${money(res.restantDu)}.'
                                : 'Facture soldée.') +
                            (res.ecritures.isNotEmpty
                                ? ' Écriture comptable posée en brouillon.'
                                : ''));
                    imprimerRecu(ctx, c.magasin.collection('factures').parId(f['id'])!);
                  }),
            ]);
  }
}
