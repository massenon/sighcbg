import '../m6/flux_commun.dart' show ecrireDelivrance;
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/magasin.dart';
import '../../donnees/lecture_factures_poste.dart';
import '../../donnees/parcours_caisse.dart';
import '../../donnees/reglages_clinique_poste.dart';
import '../../donnees/session_caisse_poste.dart';
import '../../donnees/tarifs_poste.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'annonce_normalisation.dart';
import 'commun.dart';
import '../../shell/gestes_ecran.dart';
import 'session_ecrans.dart';
import 'factures_tiers.dart';
import 'impression.dart';
import 'saisie_versements.dart';
import 'recap_assurance.dart';

const _categories = {
  'analyse': 'Analyse',
  'medicament': 'Médicament',
  'acte': 'Acte',
  'consultation': 'Consultation',
  'hospitalisation': 'Hospitalisation',
  'imagerie': 'Imagerie',
};

/// `m8-caisse` — « État de caisse journalier » : l'arrêté est un ÉTAT CALCULÉ (il ne se saisit pas) ; la FILE D'ATTENTE, elle, se traite ici :
/// chaque prescription encaissée débloque aussitôt la délivrance des médicaments et le prélèvement au laboratoire.
/// LA FENÊTRE « PRESCRIPTIONS À ENCAISSER » d'une tâche d'encaissement (lignes, récapitulatif, versements), ouverte aussi par la « File d'encaissement » (Direction,
/// 08/12/2026, nuit) : une seule fenêtre, aucune règle d'encaissement nouvelle.
void ouvrirPrescriptionsAEncaisser(BuildContext ctx, Fiche tache) => _EcranCaisseState._encaisser(ctx, tache);

/// LE TIROIR D'UNE PIÈCE DE CAISSE (utilisateur, 11/12/2026 : « Voir la pièce » de la File d'encaissement ne détaillait pas les services et prestations rattachés au
/// paiement). Une seule présentation pour l'état de caisse, la File d'encaissement et les Factures : la synthèse en quatre chiffres, l'identification, puis TOUTES les
/// prestations rattachées à la pièce, groupées par service (nature), avec quantité, prix unitaire, part assureur, part patient et statut (réglée ou à régler).
/// Le tiroir LIT la pièce : il ne calcule aucun montant (les parts sont celles portées par chaque ligne).
/// [actions] : les commandes du pied (encaisser, réimprimer…), déjà filtrées par les droits de l'appelant.
void afficherDetailPieceCaisse(BuildContext ctx, Fiche f, {List<Widget> Function(VoidCallback fermer)? actions, String? sousTitre}) {
  final l = lignesDe(f).where((x) => x['id'] != null || x['designation'] != null).toList();
  final dues = [for (final x in l) if (x['statutPaiement'] != 'paye') x];
  final services = <String, List<Fiche>>{};
  for (final x in l) {
    services.putIfAbsent(_categories['${x['categorie']}'] ?? (x['categorie'] == null ? 'Autres prestations' : '${x['categorie']}'), () => []).add(x);
  }
  String part(Fiche x, String cle) => ligneAValoriser(x) ? libelleLigneSansMontant(x, montant: money) : (n(x[cle]) > 0 ? money(x[cle]) : '—');
  Widget statut(Fiche x) => x['statutPaiement'] == 'paye'
      ? const BadgeSigh('Réglée', ton: TonSigh.succes)
      : const BadgeSigh('À régler', ton: TonSigh.attention);
  Widget titreSection(String t, {String? detail}) => Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Row(children: [
        Expanded(child: Text(t, style: const TextStyle(color: JetonsShell.slate900, fontSize: 14, fontWeight: FontWeight.w600))),
        if (detail != null) Text(detail, style: const TextStyle(color: JetonsShell.slate500, fontSize: 12)),
      ]));
  final assure = n(f['partAssurance']) > 0;
  afficherTiroir<void>(ctx,
      titre: '${f['numero']} — ${f['patient'] ?? ''}',
      sousTitre: sousTitre ?? '${dateDe(f['date'])} · ${f['type'] ?? ''}',
      largeurMax: 680,
      corps: Column(key: const Key('caisse:piece-detail'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // 1. LA SYNTHÈSE : ce que le caissier regarde d'abord.
        RangeesEgalesSigh(colonnes: 2, enfants: [
          KpiSigh(libelle: 'Total de la pièce', valeur: '${money(f['montantTTC'])}${mentionAValoriser(f)}', icone: LucideIcons.receipt, ton: TonSigh.navy),
          KpiSigh(libelle: 'Reste à payer', valeur: '${money(f['reliquat'])}${mentionAValoriser(f)}', icone: LucideIcons.coins, ton: n(f['reliquat']) > 0 ? TonSigh.attention : TonSigh.succes),
          KpiSigh(libelle: 'Part patient', valeur: money(f['partPatient']), icone: LucideIcons.user, ton: TonSigh.info),
          KpiSigh(libelle: 'Part assureur', valeur: assure ? money(f['partAssurance']) : '—', icone: LucideIcons.shieldCheck, ton: TonSigh.info),
        ]),
        // 2. L'IDENTIFICATION.
        titreSection('Identification'),
        DescListeSigh([
          ('Pièce', f['numero']),
          ('Patient', '${f['patient'] ?? ''} — ${f['patientCode'] ?? ''}'),
          ('Date', dateDe(f['date'])),
          ('Nature', f['type'] ?? '—'),
          if (assure) ('Assureur', '${f['assureur'] ?? '—'}${f['tauxPriseEnCharge'] != null ? ' (${f['tauxPriseEnCharge']} %)' : ''}'),
          ('Déjà encaissé', money(f['montantPaye'])),
          if (f['baseMecef'] != null || f['statutMecef'] != null)
            ('Base MECeF', f['baseMecef'] != null ? money(f['baseMecef']) : money(f['montantPaye'])),
        ]),
        // 3. LES PRESTATIONS, par service.
        titreSection('Services et prestations rattachés', detail: '${l.length} prestation(s) · ${dues.length} à régler'),
        if (l.isEmpty)
          const Text('Aucune prestation détaillée sur cette pièce.', style: TextStyle(color: JetonsShell.slate400, fontSize: 14, fontStyle: FontStyle.italic))
        else
          for (final e in services.entries) ...[
            Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 4),
                child: Text('${e.key} (${e.value.length})', key: Key('caisse:piece-service:${e.key}'), style: const TextStyle(color: JetonsShell.navy700, fontSize: 13, fontWeight: FontWeight.w600))),
            MiniTableauSigh(colonnes: [
              ColonneMini('Prestation', (x) => '${x['designation'] ?? x['libelle'] ?? '—'}'),
              ColonneMini('Qté', (x) => nombre(x['quantite'] ?? 1), droite: true),
              ColonneMini('P.U.', (x) => ligneAValoriser(x) ? libelleLigneSansMontant(x, montant: money) : (x['prixUnitaire'] != null ? money(x['prixUnitaire']) : '—'), droite: true),
              ColonneMini('Assureur', (x) => part(x, 'partAssureur'), droite: true),
              ColonneMini('Patient', (x) => ligneAValoriser(x) ? libelleLigneSansMontant(x, montant: money) : money(x['partPatient']), droite: true),
              ColonneMini('Statut', (x) => x['statutPaiement'] == 'paye' ? 'Réglée' : 'À régler', rendu: statut),
            ], lignes: e.value),
          ],
        if (dues.isNotEmpty) ...[
          const SizedBox(height: 16),
          const NoteSigh(
              'Les prestations « à régler » ne sont pas exécutées tant qu’elles ne sont pas réglées : le laboratoire et la pharmacie ne les voient pas. Le patient peut revenir les acquitter — le reçu en fait foi.',
              ton: TonSigh.attention,
              icone: LucideIcons.lock),
        ],
      ]),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Réimprimer le reçu', icone: LucideIcons.printer, variante: VarianteBouton.secondaire, onPressed: () => imprimerRecu(ctx, f)),
            ...?actions?.call(fermer),
          ]);
}

class EcranCaisse extends StatefulWidget with EcranMaquette {
  const EcranCaisse({super.key});

  @override
  String get titre => 'État de caisse journalier';

  @override
  String get description =>
      'Arrêté de caisse : encaissements du jour ventilés par mode de règlement et par nature de prestation.';

  @override
  String get regle =>
      'L’arrêté journalier est un état calculé : il découle des paiements et ne se saisit pas. La file d’attente, en revanche, se traite ici : chaque prescription encaissée débloque aussitôt la délivrance des médicaments et le prélèvement au laboratoire.';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [
      BoutonSigh(
          libelle: 'Ordonnances',
          icone: LucideIcons.fileText,
          variante: VarianteBouton.secondaire,
          onPressed: () => c.aller('m2-ordonnances')),
      if (c.droit.editer)
        BoutonSigh(
            libelle: 'Nouvelle facture',
            icone: LucideIcons.plus,
            onPressed: () => c.aller('m8-facturation')),
    ];
  }

  @override
  State<EcranCaisse> createState() => _EcranCaisseState();
}

class _EcranCaisseState extends State<EcranCaisse> {
  ControleurFormulaire? _f;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _f ??= ControleurFormulaire(const [
      ChampDef(
          nom: 'jour',
          libelle: 'Journée de caisse',
          type: TypeChamp.date,
          col: ColChamp.tiers)
    ], {
      'jour': iso(ContexteEcran.of(context).aujourdhui)
    })
      ..addListener(() => setState(() {}));
  }

  String get _jour => '${_f!['jour']}';

  /// La caisse par sessions (23/11/2026) : sans session OUVERTE, aucune commande (voir `GardeSessionCaisse`).
  @override
  Widget build(BuildContext context) => GardeSessionCaisse(enfant: _corps);

  Widget _corps(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('factures');
    return ListenableBuilder(
      listenable: Listenable.merge([col, c.magasin.collection(colVersements), c.magasin.collection(colMouvementsCaisse), c.magasin.collection(colSessionsCaisse)]),
      builder: (context, _) {
        // L'ÉTAT DU JOUR (06/12/2026) : solde d'ouverture, encaissements, décaissements, solde théorique ; ventilations par caissier, service et modalité. Tout vient
        // du domaine ([etatCaisseJournalier]) : l'écran n'additionne rien.
        final etat = etatCaisseJournalier(
            jour: _jour,
            factures: col.actives,
            versements: c.magasin.collection(colVersements).toutes,
            mouvements: c.magasin.collection(colMouvementsCaisse).toutes,
            sessions: c.magasin.collection(colSessionsCaisse).toutes,
            typesFiches: c.magasin.collection(colTypesVersement).toutes,
            lecteur: lecteurFactures(c.magasin),
            libelleRepli: modeLabel);
        final f = [
          for (final x in col.actives)
            if ('${x['date']}'.startsWith(_jour)) x
        ];
        num som(Iterable<Fiche> r, String k) =>
            r.fold<num>(0, (a, x) => a + n(x[k]));
        // L'ARRÊTÉ PAR MODE lit les VERSEMENTS (Direction, 20/11/2026) : un règlement 5 000 Mobile Money + 3 000 espèces compte 5 000 d'un côté et 3 000 de l'autre ; une facture
        // d'avant les versements compte pour son mode unique. Un type archivé depuis garde sa ligne tant qu'il porte un montant.
        final versementsCol = c.magasin.collection(colVersements).toutes;
        final typesFiches = c.magasin.collection(colTypesVersement).toutes;
        final parTypeJour = repartitionParType(f, versementsCol);
        final codesType = [
          for (final t in typesVersementEnService(typesFiches)) t.code,
          for (final k in parTypeJour.keys)
            if (!typesVersementEnService(typesFiches).any((t) => t.code == k)) k
        ];
        final parMode = [
          for (final code in codesType)
            () {
              final nb = f
                  .where((x) => versementsDeFacture(x, versementsCol)
                      .any((v) => v.type == code))
                  .length;
              return <String, Object?>{
                'mode': libelleDeType(typesFiches, code, repli: modeLabel),
                'nb': nb,
                'montant': parTypeJour[code] ?? 0,
                // Le statut du type (Direction, 21/11/2026) : un type encore « à confirmer » se dit à l'écran et sur l'arrêté imprimé.
                'statut': () {
                  final t = typeVersementDe(typesFiches, code);
                  return t == null
                      ? '—'
                      : (t.aConfirmer ? 'À confirmer' : 'Confirmé');
                }(),
              };
            }()
        ];
        final parNature = <String, List<Fiche>>{};
        for (final x in f) {
          parNature.putIfAbsent('${x['type']}', () => []).add(x);
        }
        final jourLisible = () {
          final d = DateTime.tryParse(_jour);
          return d == null ? _jour : dateFR(d);
        }();
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FileAttenteSigh(
                  type: 'encaissement',
                  titre: 'Prescriptions à encaisser',
                  vide: 'Aucune prescription en attente de règlement.',
                  icone: LucideIcons.coins,
                  action: 'Encaisser',
                  surAction: (ctx, t) => _encaisser(ctx, t)),
              const SizedBox(height: 16),
              CarteSigh(
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                    Expanded(child: FormulaireSigh(controleur: _f!)),
                    const SizedBox(width: 12),
                    BoutonSigh(
                        libelle: 'Éditer l’arrêté de caisse',
                        icone: LucideIcons.printer,
                        onPressed: () =>
                            _arrete(context, f, parMode, etat)),
                  ])),
              const SizedBox(height: 16),
              CarteSigh(
                  key: const Key('caisse:etat-journalier'),
                  titre: 'Solde de caisse du $jourLisible (espèces)',
                  sansRemplissage: true,
                  child: MiniTableauSigh(colonnes: [
                    ColonneMini('Rubrique', (r) => '${r['k']}'),
                    ColonneMini('Montant', (r) => '${r['v']}', droite: true),
                  ], lignes: _rubriquesEtat(etat))),
              const SizedBox(height: 16),
              LayoutBuilder(builder: (_, cs) {
                Widget axe(String titre, String entete, List<LigneVentilation> l, String cle) => CarteSigh(
                    key: Key('caisse:ventilation:$cle'),
                    titre: titre,
                    sansRemplissage: true,
                    child: MiniTableauSigh(vide: 'Aucun encaissement ce jour.', colonnes: [
                      ColonneMini(entete, (r) => '${r['k']}'),
                      ColonneMini('Transactions', (r) => '${r['nb']}', droite: true),
                      ColonneMini('Encaissé', (r) => m(r['v']), droite: true),
                    ], lignes: [
                      for (final x in l) {'k': x.cle == cleAxeNonRenseigne ? libelleAxeNonRenseigne : x.cle, 'nb': x.nombre, 'v': x.montant}
                    ]));
                final cartes = [
                  axe('Encaissements par caissier', 'Caissier', etat.recettes.parCaissier, 'caissier'),
                  axe('Encaissements par service', 'Service', etat.recettes.parService, 'service'),
                  axe('Encaissements par modalité', 'Modalité', etat.recettes.parModalite, 'modalite'),
                ];
                if (cs.maxWidth < 1100) {
                  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    for (final (i, x) in cartes.indexed) ...[if (i > 0) const SizedBox(height: 16), x]
                  ]);
                }
                return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (final (i, x) in cartes.indexed) ...[if (i > 0) const SizedBox(width: 16), Expanded(child: x)]
                ]);
              }),
              const SizedBox(height: 16),
              KpiGrilleSigh(kpis: [
                KpiSigh(
                    libelle: 'Factures émises',
                    valeur: nombre(f.length),
                    icone: LucideIcons.receipt),
                KpiSigh(
                    libelle: 'Chiffre d’affaires',
                    valeur: money(chiffreAffairesImpute(f)),
                    icone: LucideIcons.trendingUp,
                    ton: TonSigh.info),
                KpiSigh(
                    libelle: 'Total encaissé',
                    valeur: money(som(f, 'montantPaye')),
                    icone: LucideIcons.banknote,
                    ton: TonSigh.succes),
                KpiSigh(
                    libelle: 'Reliquats du jour',
                    valeur: money(som(f, 'reliquat')),
                    icone: LucideIcons.handCoins,
                    ton: TonSigh.attention),
              ]),
              const SizedBox(height: 16),
              LayoutBuilder(builder: (_, cs) {
                final cMode = CarteSigh(
                    titre: 'Ventilation par mode de règlement',
                    sansRemplissage: true,
                    child: MiniTableauSigh(colonnes: [
                      ColonneMini('Mode de règlement', (r) => '${r['mode']}'),
                      ColonneMini('Opérations', (r) => '${r['nb']}',
                          droite: true),
                      ColonneMini('Montant encaissé', (r) => m(r['montant']),
                          droite: true),
                      ColonneMini('Statut du type', (r) => '${r['statut']}'),
                    ], lignes: parMode));
                final cNature = CarteSigh(
                    titre: 'Ventilation par nature de prestation',
                    sansRemplissage: true,
                    child: MiniTableauSigh(
                        vide: 'Aucune facture pour cette journée.',
                        colonnes: [
                          ColonneMini('Nature', (r) => '${r['nature']}'),
                          ColonneMini('Factures', (r) => '${r['nb']}',
                              droite: true),
                          ColonneMini('Facturé', (r) => m(r['facture']),
                              droite: true),
                          ColonneMini('Encaissé', (r) => m(r['encaisse']),
                              droite: true),
                        ],
                        lignes: [
                          for (final e in parNature.entries)
                            {
                              'nature': e.key,
                              'nb': e.value.length,
                              'facture': chiffreAffairesImpute(e.value),
                              'encaisse': som(e.value, 'montantPaye')
                            }
                        ]));
                if (cs.maxWidth < 900) {
                  return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [cMode, const SizedBox(height: 16), cNature]);
                }
                return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: cMode),
                      const SizedBox(width: 16),
                      Expanded(child: cNature)
                    ]);
              }),
              const SizedBox(height: 16),
              const SizedBox(height: 16),
              // Registre des pièces du jour : le patient revient avec son reçu, la caisse retrouve sa pièce et REPREND l'encaissement là où il s'était arrêté.
              CarteSigh(
                  titre: 'Pièces du $jourLisible — reçus et reliquats',
                  sansRemplissage: true,
                  child: TableauSigh(
                    nomExport: 'caisse-$_jour',
                    lignes: f,
                    taillePage: 15,
                    messageVide: 'Aucune pièce émise sur cette journée.',
                    // « Imprimer la sélection » : le reçu détaillé COMPLET de chaque pièce cochée, un par page (le même que « Réimprimer le reçu détaillé »).
                    documentLigne: (ctx, r) => pieceRecuDe(ctx, r),
                    colonnes: [
                      const ColonneTableau(cle: 'numero', libelle: 'Pièce'),
                      ColonneTableau(
                          cle: 'patient',
                          libelle: 'Patient',
                          texte: (r) =>
                              '${r['patient']} — ${r['patientCode']}'),
                      const ColonneTableau(cle: 'type', libelle: 'Nature'),
                      ColonneTableau(
                          cle: 'detail',
                          libelle: 'Prestations',
                          triable: false,
                          texte: (r) {
                            final l = (r['lignes'] as List?) ?? const [];
                            if (l.isEmpty) return 'sans détail';
                            return '${l.where((x) => (x as Map)['statutPaiement'] == 'paye').length} réglée(s) sur ${l.length}';
                          }),
                      ColonneTableau(
                          cle: 'montantTTC',
                          libelle: 'Total',
                          droite: true,
                          texte: (r) => money(r['montantTTC']),
                          valeurExport: (r) =>
                              valeurExportNombre(r['montantTTC'])),
                      ColonneTableau(
                          cle: 'modePaiement',
                          libelle: 'Mode',
                          texte: (x) => modeDeFacture(c.magasin, x),
                          rendu: (_, x) => BadgeSigh(
                              modeDeFacture(c.magasin, x),
                              ton: TonSigh.navy)),
                      ColonneTableau(
                          cle: 'montantPaye',
                          libelle: 'Encaissé',
                          droite: true,
                          texte: (r) => money(r['montantPaye']),
                          valeurExport: (r) =>
                              valeurExportNombre(r['montantPaye'])),
                      ColonneTableau(
                          cle: 'reliquat',
                          libelle: 'Reste dû',
                          droite: true,
                          texte: (r) => n(r['reliquat']) > 0
                              ? money(r['reliquat'])
                              : 'soldée',
                          valeurExport: (r) =>
                              valeurExportNombre(r['reliquat']),
                          rendu: (_, r) => n(r['reliquat']) > 0
                              ? Text(money(r['reliquat']),
                                  style: const TextStyle(
                                      color: JetonsShell.warning700,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 14))
                              : const BadgeSigh('soldée', ton: TonSigh.succes)),
                    ],
                    actionsLigne: (ctx, r) => [
                      BoutonIcone(
                          icone: LucideIcons.printer,
                          libelle: 'Réimprimer le reçu détaillé',
                          onPressed: () => imprimerRecu(ctx, r)),
                      // Reprendre l'encaissement : la demande exacte de la Direction pour le patient qui revient.
                      if (n(r['reliquat']) > 0 && c.droit.editer)
                        BoutonSigh(
                            libelle: 'Encaisser le reste',
                            icone: LucideIcons.coins,
                            taille: TailleBouton.sm,
                            onPressed: () => _encaisser(ctx, {
                                  'factureId': r['id'],
                                  'reference': r['numero']
                                })),
                      BoutonIcone(
                          icone: LucideIcons.eye,
                          libelle: 'Voir le détail des prestations',
                          onPressed: () => _detailPiece(ctx, r)),
                    ],
                  )),
              const SizedBox(height: 16)
            ]);
      },
    );
  }

  /// Détail d'une pièce, prestation par prestation : « quel examen a été payé, on doit savoir ».
  void _detailPiece(BuildContext ctx, Fiche f) => afficherDetailPieceCaisse(ctx, f);

  /// Le caissier COCHE les prestations que le patient règle ; le total suit la sélection, et non l'inverse : c'est ce renversement qui fait qu'un
  /// paiement partiel libère exactement les examens payés.
  static void _encaisser(BuildContext ctx, Fiche tache) {
    final c = ContexteEcran.of(ctx);
    final col = c.magasin.collection('factures');
    final fac = col.parId(tache['factureId']);
    if (fac == null) {
      ToastsSigh.afficher(ctx, 'Facture introuvable.', type: TypeToast.erreur);
      return;
    }
    final toutes = [
      for (final l in (fac['lignes'] as List? ?? const []))
        (l as Map).cast<String, Object?>()
    ];
    final lignes = [
      for (final l in toutes)
        if (l['statutPaiement'] != 'paye') l
    ];
    final deja = [
      for (final l in toutes)
        if (l['statutPaiement'] == 'paye') l
    ];
    // « PRIX À VALORISER » (Direction, 16/11/2026) : une ligne sans prix d'achat ne compte pour RIEN (jamais 0) ; si le prix est désormais fixé, la ligne PROJETÉE dit ce qu'elle
    // vaudra — c'est l'encaissement qui la valorise en place, au même prix (`tarPrixValorisation`). Sans prix : visible, nommée, et refusée à l'encaissement.
    final projetees = <String, Fiche>{};
    if (lignes.any(ligneAValoriser)) {
      final h = TarifsPoste.lire(c.magasin);
      final jour = tarIso(c.aujourdhui);
      final jourPiece = tarJourDe(fac['date'], jour);
      for (final l in lignes.where(ligneAValoriser)) {
        final prix = tarPrixValorisationLigne(h, l,
            c.magasin.collection('produits').parId(l['produitId']), jourPiece,
            aujourdhui: jour);
        if (prix == null) continue;
        final r = valoriserLigne(fac, '${l['id']}', prix,
            utilisateur: '', maintenant: c.aujourdhui.toIso8601String());
        if (!r.ok) continue;
        projetees['${l['id']}'] = ((r.facture!['lignes'] as List).cast<Map>())
            .map((x) => x.cast<String, Object?>())
            .firstWhere((x) => '${x['id']}' == '${l['id']}');
      }
    }
    Fiche vue(Fiche l) => projetees['${l['id']}'] ?? l;
    // LIGNE SANS PRIX (16/11/2026, §7) : le réglage de clinique, lu au jour du geste. Non (défaut) : une ligne encore sans prix suspend TOUTE la facture.
    final resteOuvert =
        ReglagesClinique.encaisserResteSansPrix(c.magasin, c.aujourdhui);
    final jourPieceCaisse = tarJourDe(fac['date'], tarIso(c.aujourdhui));
    final choisies = {for (final l in lignes) '${l['id']}'};
    final version = ValueNotifier(0);
    // LES VERSEMENTS (Direction, 20/11/2026) : la somme à répartir est celle des prestations cochées ; le caissier ajoute autant de versements (types, modalités, références) qu'il faut.
    num totalCoche() => lignes
        .where((l) => choisies.contains('${l['id']}'))
        .fold<num>(0, (a, l) => a + n(vue(l)['partPatient']));
    final sv = SaisieVersements(
        magasin: c.magasin,
        aRepartir: () => lignes.isEmpty ? n(fac['reliquat']) : totalCoche(),
        creditPatient: SessionCaissePoste.creditDuPatient(
            c.magasin, '${fac['patientId'] ?? ''}'),
        // LA CAUTION D'HOSPITALISATION SE DÉDUIT AU RÈGLEMENT (décision de l'utilisateur du 10/12/2026, maternité comprise) : proposée d'office pour une pièce de séjour.
        cautionDisponible: SaisieVersements.cautionPourFacture(c.magasin, fac),
        // Guichet d'un PATIENT (Direction, 06/12/2026) : chèque et virement ABSENTS (réservés aux assureurs et aux tiers).
        guichetPatient: true,
        // RL-CL-05 : un client libre n'a ni crédit patient ni avance.
        clientLibre: pieceDeClientLibre(fac),
        toast: (titre, detail) => ToastsSigh.afficher(ctx, titre,
            type: TypeToast.erreur, detail: detail));
    afficherModale<void>(ctx,
        titre: 'Encaisser ${tache['reference']}',
        sousTitre: '${fac['numero']}',
        taille: TailleModale.xl,
        corps: ValueListenableBuilder<int>(
            valueListenable: version,
            builder: (context, _, __) =>
                StatefulBuilder(builder: (context, maj) {
                  final total = lignes
                      .where((l) => choisies.contains('${l['id']}'))
                      .fold<num>(0, (a, l) => a + n(vue(l)['partPatient']));
                  final reste = lignes.fold<num>(
                          0, (a, l) => a + n(vue(l)['partPatient'])) -
                      total;
                  final sansPrix = [
                    for (final l in lignes)
                      if (ligneAValoriser(vue(l)) &&
                          !ligneAssureADefinir(vue(l)))
                        l
                  ];
                  // AJ (16/11/2026) : un acte assurable sans prix ASSURÉ dans la grille : la ligne de l'assuré attend son prix assuré, jamais facturée au prix non assuré.
                  final sansPrixAssure = [
                    for (final l in lignes)
                      if (ligneAssureADefinir(vue(l))) l
                  ];
                  return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        DescListeSigh([
                          ('Patient', fac['patient']),
                          ('Dossier', fac['patientCode']),
                          ('Prescription', tache['reference']),
                          (
                            'Montant total',
                            '${money(fac['montantTTC'])}${mentionAValoriser(fac)}'
                          ),
                          (
                            'Part assureur',
                            fac['assureur'] != null
                                ? '${money(fac['partAssurance'])} — ${fac['assureur']}'
                                : 'Sans assurance'
                          ),
                          (
                            'Déjà réglé',
                            deja.isNotEmpty
                                ? '${money(deja.fold<num>(0, (a, l) => a + n(l['partPatient'])))} — ${nombre(deja.length)} prestation(s)'
                                : 'Rien'
                          ),
                        ]),
                        const SizedBox(height: 12),
                        // LE RÉCAP DE L'ASSURANCE (Direction, 08/12/2026) : couverture du patient, éditable par les modales de « Assurés et cartes » ; les parts de la pièce émise.
                        if (fac['patientId'] != null && !pieceDeClientLibre(fac)) ...[
                          RecapAssuranceCaisse(patientId: fac['patientId'], lignes: toutes, pieceEmise: true),
                          const SizedBox(height: 12),
                        ],
                        if (!resteOuvert &&
                            (sansPrix.isNotEmpty ||
                                sansPrixAssure.isNotEmpty)) ...[
                          NoteSigh(
                              'Rien de cette facture ne s’encaisse tant qu’une ligne attend son prix ($codeFactureEnAttenteDePrix) : ${[
                                ...sansPrix,
                                ...sansPrixAssure
                              ].map((l) => '« ${l['designation']} »').join(', ')}. '
                              '${guidePrixALaDate(jourPieceCaisse, ecran: [
                                    if (sansPrix.isNotEmpty)
                                      'Référentiel produits',
                                    if (sansPrixAssure.isNotEmpty)
                                      'Tarifs et prix'
                                  ].join('» ou à «'))} '
                              'Les personnes qui fixent ces prix sont prévenues. Le réglage « Encaisser le reste d’une facture qui a une ligne sans prix » (Paramètres système, geste réservé) permet d’encaisser les autres lignes en attendant.',
                              key: const Key(
                                  'caisse:facture-en-attente-de-prix'),
                              ton: TonSigh.danger,
                              icone: LucideIcons.lock),
                          const SizedBox(height: 12),
                        ],
                        if (sansPrix.isNotEmpty) ...[
                          NoteSigh(
                              '${nombre(sansPrix.length)} prestation(s) au prix à valoriser (${sansPrix.map((l) => l['designation']).join(', ')}) : le prix d’achat n’est pas en vigueur à la date de la pièce, la ligne ne s’encaisse pas ($codePrixAValoriser). ${resteOuvert ? 'Les autres prestations s’encaissent (réglage de clinique ouvert)' : 'La facture attend ce prix'} ; la personne qui fixe les prix d’achat est prévenue.',
                              key: const Key('caisse:a-valoriser'),
                              ton: TonSigh.attention,
                              icone: LucideIcons.tag),
                          const SizedBox(height: 12),
                        ],
                        if (sansPrixAssure.isNotEmpty) ...[
                          NoteSigh(
                              '${nombre(sansPrixAssure.length)} acte(s) au prix assuré à définir (${sansPrixAssure.map((l) => '${l['designation']}${l['prixNonAssureInfo'] is num ? ' — non assuré : ${money(l['prixNonAssureInfo'])}, pour information' : ''}').join(' ; ')}) : la grille ne porte pas de prix assuré, la ligne ne s’encaisse pas ($codePrixAssureADefinir) et n’est jamais facturée au prix non assuré. ${resteOuvert ? 'Les autres prestations s’encaissent (réglage de clinique ouvert).' : 'La facture attend ce prix.'}',
                              key: const Key('caisse:prix-assure-a-definir'),
                              ton: TonSigh.attention,
                              icone: LucideIcons.tag),
                          const SizedBox(height: 12),
                        ],
                        if (lignes.isNotEmpty) ...[
                          const NoteSigh(
                              'Cocher les prestations que le patient règle. Seules les prestations réglées passent au laboratoire et à la pharmacie — un examen non payé reste en attente, nommément, et le patient pourra revenir l’acquitter.',
                              icone: LucideIcons.listChecks),
                          const SizedBox(height: 12),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 288),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                  border:
                                      Border.all(color: JetonsShell.slate200),
                                  borderRadius: BorderRadius.circular(8)),
                              child: SingleChildScrollView(
                                child: Column(children: [
                                  Container(
                                      color: JetonsShell.slate50,
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 12, vertical: 10),
                                      child: const Row(children: [
                                        SizedBox(width: 40),
                                        Expanded(
                                            child: Text('PRESTATION',
                                                style: TextStyle(
                                                    color: JetonsShell.slate500,
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                    letterSpacing: 0.6))),
                                        SizedBox(
                                            width: 110,
                                            child: Text('PART ASSUREUR',
                                                textAlign: TextAlign.right,
                                                style: TextStyle(
                                                    color: JetonsShell.slate500,
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                    letterSpacing: 0.6))),
                                        SizedBox(
                                            width: 110,
                                            child: Text('À PAYER',
                                                textAlign: TextAlign.right,
                                                style: TextStyle(
                                                    color: JetonsShell.slate500,
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                    letterSpacing: 0.6))),
                                      ])),
                                  for (final l in lignes)
                                    InkWell(
                                      onTap: () => maj(() =>
                                          choisies.contains('${l['id']}')
                                              ? choisies.remove('${l['id']}')
                                              : choisies.add('${l['id']}')),
                                      child: Semantics(
                                        checked:
                                            choisies.contains('${l['id']}'),
                                        label: '${l['designation']}',
                                        excludeSemantics: true,
                                        child: Container(
                                          key: Key('caisse:ligne:${l['id']}'),
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 12, vertical: 8),
                                          decoration: const BoxDecoration(
                                              border: Border(
                                                  top: BorderSide(
                                                      color: JetonsShell
                                                          .slate100))),
                                          child: Row(children: [
                                            SizedBox(
                                                width: 40,
                                                child: Container(
                                                    width: 16,
                                                    height: 16,
                                                    decoration: BoxDecoration(
                                                        color: choisies.contains(
                                                                '${l['id']}')
                                                            ? JetonsShell
                                                                .navy900
                                                            : Colors.white,
                                                        border: Border.all(
                                                            color: choisies.contains(
                                                                    '${l['id']}')
                                                                ? JetonsShell
                                                                    .navy900
                                                                : JetonsShell
                                                                    .slate300),
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                                4)),
                                                    child: choisies.contains('${l['id']}')
                                                        ? const Icon(
                                                            LucideIcons.check,
                                                            size: 12,
                                                            color: Colors.white)
                                                        : null)),
                                            Expanded(
                                                child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                  Text(mentionTauxSaisi(l) == null ? '${l['designation']}' : '${l['designation']} — ${mentionTauxSaisi(l)}',
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                          color: JetonsShell
                                                              .slate800,
                                                          fontSize: 14,
                                                          fontWeight:
                                                              FontWeight.w500)),
                                                  Text(
                                                      '${_categories['${l['categorie']}'] ?? l['categorie']}${n(l['quantite']) > 1 ? ' · ${nombre(l['quantite'])} × ${mLigne(vue(l), 'prixUnitaire')}' : ''}${projetees.containsKey('${l['id']}') ? ' · prix d’achat fixé, valorisé à l’encaissement' : ''}${n(vue(l)['partAssureur']) > 0 && vue(l)['taux'] is num ? ' · prise en charge ${texteTaux(vue(l)['taux'] as num)} %' : ''}',
                                                      style: const TextStyle(
                                                          color: JetonsShell
                                                              .slate400,
                                                          fontSize: 12)),
                                                ])),
                                            SizedBox(
                                                width: 110,
                                                child: Text(
                                                    ligneAValoriser(vue(l))
                                                        ? '—'
                                                        : n(vue(l)['partAssureur']) >
                                                                0
                                                            ? m(vue(l)[
                                                                'partAssureur'])
                                                            : '—',
                                                    textAlign: TextAlign.right,
                                                    style: const TextStyle(
                                                        color: JetonsShell
                                                            .slate500,
                                                        fontSize: 12))),
                                            SizedBox(
                                                width: 110,
                                                child: Text(
                                                    mLigne(
                                                        vue(l), 'partPatient'),
                                                    key: Key(
                                                        'caisse:ligne:${l['id']}:montant'),
                                                    textAlign: TextAlign.right,
                                                    style: const TextStyle(
                                                        color: JetonsShell
                                                            .slate700,
                                                        fontSize: 14,
                                                        fontWeight:
                                                            FontWeight.w600))),
                                          ]),
                                        ),
                                      ),
                                    ),
                                ]),
                              ),
                            ),
                          ),
                        ] else
                          const NoteSigh(
                              'Cette facture ne porte pas de lignes détaillées — pièce antérieure au règlement par prestation. L’encaissement portera sur le solde global.',
                              ton: TonSigh.attention),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                              color: JetonsShell.slate50,
                              borderRadius: BorderRadius.circular(8)),
                          child: Row(children: [
                            Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('MONTANT À ENCAISSER',
                                      style: TextStyle(
                                          color: JetonsShell.slate500,
                                          fontSize: 12,
                                          letterSpacing: 0.6)),
                                  Text(
                                      money(lignes.isEmpty
                                          ? fac['reliquat']
                                          : total),
                                      key: const Key('caisse:total'),
                                      style: const TextStyle(
                                          color: JetonsShell.navy900,
                                          fontSize: 18,
                                          fontWeight: FontWeight.w700)),
                                ]),
                            const Spacer(),
                            Flexible(
                                child: Text(
                                    reste > 0 || sansPrix.isNotEmpty
                                        ? 'Reste dû après ce règlement : ${money(reste)}${sansPrix.isEmpty ? '' : ' + ${nombre(sansPrix.length)} ligne(s) au prix à valoriser'} — ${nombre(lignes.length - choisies.length + lignes.where((l) => choisies.contains('${l['id']}') && sansPrix.contains(l)).length)} prestation(s) non réglée(s), non exécutable(s).'
                                        : 'La facture sera intégralement soldée.',
                                    key: const Key('caisse:reste'),
                                    textAlign: TextAlign.right,
                                    style: const TextStyle(
                                        color: JetonsShell.slate500,
                                        fontSize: 14))),
                          ]),
                        ),
                        const SizedBox(height: 12),
                        // BE 11 (23/11/2026) : le tiers est facturé AVANT l'encaissement ; la caisse n'encaisse que la part restante du patient (la pièce du tiers a réduit `partPatient`).
                        if (n(fac['partTiers']) > 0)
                          NoteSigh(
                              'Part facturée à un tiers : ${money(fac['partTiers'])} (${((fac['piecesTiers'] as List?) ?? const []).join(', ')}). Le patient ne règle que sa part : ${money(fac['partPatient'])}.',
                              key: const Key('caisse:part-tiers'),
                              icone: LucideIcons.building2),
                        sv.construire(),
                        // Facture d'un PATIENT : normalisée sans acheteur ni AIB (E3770) ; aucun bandeau à l'écran (retiré le 24/11/2026), la mention reste sur la pièce.
                      ]);
                })),
        pied: (fermer) => [
              BoutonSigh(
                  libelle: 'Annuler',
                  variante: VarianteBouton.secondaire,
                  onPressed: fermer),
              if (lignes.isNotEmpty)
                BoutonSigh(
                    libelle: 'Tout cocher',
                    icone: LucideIcons.checkCheck,
                    variante: VarianteBouton.secondaire,
                    onPressed: () {
                      choisies.addAll([for (final l in lignes) '${l['id']}']);
                      version.value++;
                    }),
              // Facturer un tiers (entreprise, assureur, convention) AVANT d'encaisser : le geste d'émission l'autorise (le caissier émet, il ne décide jamais de l'AIB).
              if (gestePeutEcran(c, gesteEmettreFactureTiers) &&
                  fac['numeroMecef'] == null &&
                  n(fac['montantPaye']) == 0)
                BoutonSigh(
                    key: const Key('caisse:facturer-tiers'),
                    libelle: 'Facturer un tiers',
                    icone: LucideIcons.building2,
                    variante: VarianteBouton.secondaire,
                    onPressed: () => ouvrirNouvelleFactureTiers(ctx, c,
                        facturePatient: fac)),
              BoutonSigh(
                  libelle: 'Valider l’encaissement',
                  icone: LucideIcons.check,
                  onPressed: () {
                    if (lignes.isNotEmpty && choisies.isEmpty) {
                      ToastsSigh.afficher(ctx, 'Aucune prestation cochée.',
                          type: TypeToast.erreur,
                          detail: 'Cocher au moins une prestation à régler.');
                      return;
                    }
                    // Les versements saisis (ceux de la liste, plus celui du formulaire s'il reste à répartir) : validés ensemble, d'un seul geste.
                    final saisis = sv.finaliser();
                    if (saisis == null) return;
                    ResultatCaisse res;
                    try {
                      res = encaisserFacture(c.magasin, '${fac['id']}',
                          lignes: lignes.isNotEmpty ? choisies.toList() : null,
                          montant: lignes.isEmpty ? n(fac['reliquat']) : null,
                          versements: saisis,
                          maintenant: c.aujourdhui);
                    } on RefusCaisse catch (e) {
                      if (e.code == codeFactureEnAttenteDePrix) {
                        ToastsSigh.afficher(ctx,
                            'Encaissement refusé : la facture attend le prix d’une ligne.',
                            type: TypeToast.erreur,
                            detail: e.motif,
                            duree: const Duration(seconds: 14));
                        return;
                      }
                      if (e.code == codePrixAValoriser ||
                          e.code == codePrixAssureADefinir) {
                        ToastsSigh.afficher(
                            ctx,
                            e.code == codePrixAssureADefinir
                                ? 'Encaissement refusé : prix assuré à définir.'
                                : 'Encaissement refusé : prix à valoriser.',
                            type: TypeToast.erreur,
                            detail: e.motif,
                            duree: const Duration(seconds: 12));
                        return;
                      }
                      if (e.code == 'VERSEMENT_REFUSE') {
                        ToastsSigh.afficher(ctx, 'Encaissement refusé.',
                            type: TypeToast.erreur,
                            detail: e.motif,
                            duree: const Duration(seconds: 9));
                        return;
                      }
                      ToastsSigh.afficher(
                          ctx, 'Encaissement impossible : ${e.motif}',
                          type: TypeToast.erreur);
                      return;
                    }
                    fermer();
                    annoncerNormalisation(ctx, res.normalisation);
                    // Le profil qui tient la pharmacie à la caisse (droit d'écriture sur la dispensation) : « Délivrer une ordonnance » est validé d'office à « Régler une facture » (Direction, 30/11/2026).
                    var delivree = false;
                    if ((c.donnees?.matrice
                                .droit(c.role, 'm6-dispensation')
                                .editer ??
                            false) &&
                        res.debloquees.contains('dispensation') &&
                        fac['ordonnanceId'] != null) {
                      final ord = c.magasin
                          .collection('ordonnances')
                          .parId(fac['ordonnanceId']);
                      if (ord != null)
                        delivree = ecrireDelivrance(ctx, c, ord) != null;
                    }
                    final detail = [
                      if (delivree) 'ordonnance délivrée',
                      if (res.demandesLiberees.isNotEmpty)
                        '${nombre(res.demandesLiberees.length)} examen(s) transmis au laboratoire',
                      if (res.debloquees.contains('dispensation') && !delivree)
                        'pharmacie débloquée',
                      if (res.restantDu > 0)
                        'reste ${money(res.restantDu)} à régler',
                      if (res.lignesValorisees.isNotEmpty)
                        '${nombre(res.lignesValorisees.length)} ligne(s) valorisée(s) au prix d’achat',
                      if (res.lignesRefusees.isNotEmpty)
                        'NON ENCAISSÉ : ${res.lignesRefusees.map((x) => '${x['designation']} (${x['code'] ?? codePrixAValoriser})').join(', ')}',
                    ];
                    ToastsSigh.afficher(ctx,
                        'Encaissement validé — ${money(res.montantRegle)}.',
                        type: res.lignesRefusees.isEmpty
                            ? TypeToast.succes
                            : TypeToast.attention,
                        detail: detail.isEmpty
                            ? 'Aucune suite à débloquer.'
                            : detail.join(' · '),
                        annuler: res.annuler,
                        duree: const Duration(seconds: 9));
                    // Le reçu est la pièce que le patient emporte : proposé immédiatement, il nomme ce qui est payé et ce qui reste.
                    afficherModale<void>(ctx,
                        titre: 'Reçu de paiement',
                        sousTitre: '${fac['numero']}',
                        corps: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              DescListeSigh([
                                ('Encaissé', money(res.montantRegle)),
                                for (final (i, v) in res.versements.indexed)
                                  (
                                    'Versement ${i + 1}',
                                    '${v['typeLibelle'] ?? v['type']}${v['modaliteLibelle'] == null ? '' : ' — ${v['modaliteLibelle']}'}${'${v['reference'] ?? ''}'.isEmpty ? '' : ' · réf. ${v['reference']}'} : ${money(v['montant'])}'
                                  ),
                                (
                                  'Prestations réglées',
                                  nombre(res.lignesReglees.length)
                                ),
                                ('Reste à payer', money(res.restantDu)),
                                (
                                  'Examens transmis au laboratoire',
                                  nombre(res.demandesLiberees.length)
                                ),
                              ]),
                              if (res.restantDu > 0) ...[
                                const SizedBox(height: 12),
                                const NoteSigh(
                                    'Le patient conserve ce reçu : il nomme les prestations restant dues, et lui permet de revenir les acquitter sans reprendre toute la facture.',
                                    ton: TonSigh.attention),
                              ],
                            ]),
                        pied: (f2) => [
                              BoutonSigh(
                                  libelle: 'Fermer',
                                  variante: VarianteBouton.secondaire,
                                  onPressed: f2),
                              BoutonSigh(
                                  libelle: 'Imprimer le reçu',
                                  icone: LucideIcons.printer,
                                  onPressed: () =>
                                      imprimerRecu(ctx, col.parId(fac['id'])!)),
                            ]);
                  }),
            ]);
  }

  /// Les rubriques du solde de caisse du jour : ouverture, encaissements, entrées, décaissements, solde théorique des espèces.
  static List<Map<String, Object?>> _rubriquesEtat(EtatCaisseJournalier e) => [
        {'k': 'Solde d’ouverture (${nombre(e.nombreSessions)} session(s) ouverte(s) ce jour)', 'v': m(e.soldeOuverture)},
        {'k': 'Encaissements en espèces (contre-passations déduites)', 'v': m(e.encaissementsEspeces)},
        {'k': 'Encaissements hors espèces (Mobile Money, TPE) — hors tiroir', 'v': m(e.encaissementsDigital)},
        if (e.creditImpute != 0) {'k': 'Crédit patient imputé (aucune entrée d’argent)', 'v': m(e.creditImpute)},
        {'k': 'Entrées (approvisionnements, cautions, trop-perçus conservés)', 'v': m(e.entrees)},
        {'k': 'Décaissements (remboursements, dépenses, remises en banque, versements au coffre)', 'v': m(e.decaissements)},
        {'k': 'SOLDE THÉORIQUE DES ESPÈCES', 'v': m(e.soldeTheorique)},
      ];

  void _arrete(
      BuildContext ctx, List<Fiche> f, List<Map<String, Object?>> parMode, EtatCaisseJournalier etat) {
    final c = ContexteEcran.of(ctx);
    num som(Iterable<Fiche> r, String k) =>
        r.fold<num>(0, (a, x) => a + n(x[k]));
    final d = DateTime.tryParse(_jour) ?? c.aujourdhui;
    afficherApercu(
        ctx,
        PieceA4(
          titre: 'État de caisse journalier',
          sousTitre: 'Journée du ${dateFR(d)}',
          reference: PieceA4.reference_(
              c.aujourdhui, ImpressionPoste.prochainNumero()),
          utilisateur: acteur(c).nom,
          edite: c.aujourdhui,
          cartouche: [
            ('Date', dateFR(d)),
            ('Factures émises', nombre(f.length)),
            ('Chiffre d’affaires', money(chiffreAffairesImpute(f))),
            ('Total encaissé', money(som(f, 'montantPaye'))),
            ('Reliquats', money(som(f, 'reliquat'))),
            ('Caissier', acteur(c).nom),
          ],
          blocs: [
            BlocTableau(
                TableauEtat(colonnes: [
                  ColonneEtat(libelle: 'Rubrique', valeur: (r) => r['k']),
                  ColonneEtat(libelle: 'Montant', valeur: (r) => r['v'], droite: true),
                ], lignes: _rubriquesEtat(etat)),
                titre: 'Solde de caisse (espèces)'),
            for (final (titre, entete, l) in [
              ('Encaissements par caissier', 'Caissier', etat.recettes.parCaissier),
              ('Encaissements par service', 'Service', etat.recettes.parService),
              ('Encaissements par modalité', 'Modalité', etat.recettes.parModalite),
            ])
              if (l.isNotEmpty)
                BlocTableau(
                    TableauEtat(colonnes: [
                      ColonneEtat(libelle: entete, valeur: (r) => r['k']),
                      ColonneEtat(libelle: 'Transactions', valeur: (r) => r['nb'], droite: true),
                      ColonneEtat(libelle: 'Encaissé', valeur: (r) => m(r['v']), droite: true, somme: (r) => n(r['v'])),
                    ], lignes: [
                      for (final x in l) {'k': x.cle == cleAxeNonRenseigne ? libelleAxeNonRenseigne : x.cle, 'nb': x.nombre, 'v': x.montant}
                    ]),
                    titre: titre),
            BlocTableau(
                TableauEtat(colonnes: [
                  ColonneEtat(
                      libelle: 'Mode de règlement', valeur: (r) => r['mode']),
                  ColonneEtat(
                      libelle: 'Opérations',
                      valeur: (r) => r['nb'],
                      droite: true),
                  ColonneEtat(
                      libelle: 'Montant',
                      valeur: (r) => m(r['montant']),
                      droite: true,
                      somme: (r) => n(r['montant'])),
                  ColonneEtat(
                      libelle: 'Statut du type', valeur: (r) => r['statut']),
                ], lignes: parMode),
                titre: 'Ventilation par mode de règlement'),
            BlocTableau(
                TableauEtat(colonnes: [
                  ColonneEtat(
                      libelle: 'N° facture', valeur: (r) => r['numero']),
                  ColonneEtat(libelle: 'Patient', valeur: (r) => r['patient']),
                  ColonneEtat(libelle: 'Nature', valeur: (r) => r['type']),
                  ColonneEtat(
                      libelle: 'Montant',
                      valeur: (r) => m(montantImputeDeLaPiece(r)),
                      droite: true,
                      somme: (r) => montantImputeDeLaPiece(r)),
                  ColonneEtat(
                      libelle: 'Encaissé',
                      valeur: (r) => m(r['montantPaye']),
                      droite: true,
                      somme: (r) => n(r['montantPaye'])),
                  ColonneEtat(
                      libelle: 'Reste',
                      valeur: (r) => m(r['reliquat']),
                      droite: true,
                      somme: (r) => n(r['reliquat'])),
                ], lignes: f),
                titre: 'Détail des factures'),
          ],
          signatures: [
            Signature('Le Caissier', nom: acteur(c).nom),
            const Signature('Le Comptable', qualite: PaiQualite.comptable),
            const Signature('La Direction', qualite: PaiQualite.daf)
          ],
        ));
  }
}
