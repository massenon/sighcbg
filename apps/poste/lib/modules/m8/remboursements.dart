import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/emecef_poste.dart' show transmettreAvoirEmecef;
import '../../donnees/lecture_factures_poste.dart';
import '../../donnees/magasin.dart';
import '../../donnees/session_caisse_poste.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../pil/filtres_tableau_bord.dart';
import 'commun.dart';
import 'factures.dart' show libelleAxeFacture;
import 'filtres_caisse.dart';

/// L'état imprimé d'une opération : avis d'annulation ou attestation de remboursement.
PieceA4 pieceOperation(Fiche r,
    {required String utilisateur,
    required DateTime edite,
    required String reference}) {
  final annulation = r['nature'] == 'Annulation';
  return PieceA4(
    titre: annulation ? 'Avis d’annulation de facture' : 'Attestation de remboursement',
    sousTitre: '${r['reference']}',
    reference: reference,
    utilisateur: utilisateur,
    edite: edite,
    cartouche: [
      ('Référence', '${r['reference']}'),
      ('Date', dateDe(r['date'])),
      ('Facture concernée', '${r['factureNumero'] ?? ''}'),
      ('Patient', '${r['patient'] ?? ''}'),
      ('Montant', money(r['montant'])),
      ('Autorisé par', '${r['autorisePar'] ?? ''}'),
    ],
    blocs: [
      BlocTableau(TableauEtat(colonnes: [
        ColonneEtat(libelle: 'Rubrique', valeur: (x) => x['k']),
        ColonneEtat(libelle: 'Information', valeur: (x) => x['v']),
      ], lignes: [
        {'k': 'Nature de l’opération', 'v': r['nature']},
        {'k': 'Facture concernée', 'v': r['factureNumero']},
        {'k': 'Montant', 'v': money(r['montant'])},
        {'k': 'Motif', 'v': r['motif']},
      ])),
      // L'avis ne dit que ce que le moteur a FAIT : l'avoir n'est cité que s'il a été émis (facture normalisée) ; sinon l'annulation n'en porte pas.
      if (annulation && r['avoirNumero'] != null)
        BlocTexte('Cette annulation a donné lieu à la facture d’avoir ${r['avoirNumero']}, transmise au dispositif MECeF.', italique: true),
    ],
    signatures: [
      const Signature('Le Caissier'),
      Signature('La Direction',
          nom: '${r['autorisePar'] ?? ''}', nomFige: true, qualite: PaiQualite.daf),
    ],
  );
}

/// `m8-remboursements` — « Remboursements & annulations » : trois natures, trois effets, tous motivés et journalisés (RG-12). L'annulation ne supprime
/// jamais la facture (RG-14) : elle la repasse impayée, MECeF « rejeté ». Le moteur est dans `packages/domaine` (`enregistrerOperation`).
class EcranRemboursements extends StatelessWidget with EcranMaquette {
  const EcranRemboursements({super.key});

  @override
  String get titre => 'Remboursements & annulations';

  @override
  String get description =>
      'Traitement des remboursements de trop-perçus et des annulations de factures, avec motif obligatoire.';

  @override
  String get regle =>
      'Toute annulation ou tout remboursement est motivé, validé par un superviseur (droit réservé) et journalisé. L’annulation d’une facture normalisée passe par une facture d’avoir.';

  /// La facture d'une opération (par son identifiant, à défaut son numéro), ou `null`.
  static Fiche? _factureDe(Fiche r, Map<String, Fiche> parId, Map<String, Fiche> parNumero) => parId['${r['factureId']}'] ?? parNumero['${r['factureNumero']}'];

  static const _libellesCas = {
    'erreur': 'Erreur de facturation',
    'non_rendu': 'Service facturé mais non rendu',
    'remboursement': 'Remboursement au patient',
    'annulation': 'Annulation de la prestation',
  };

  /// FILTRES AVANCÉS (Direction, 08/12/2026) : période, patient, agent (qui a saisi ou autorisé), nature de l'opération, cas de figure et texte du motif, mode de règlement,
  /// statut du règlement, assureur et service de la facture concernée, fourchette de montant. Les noms des axes ne reprennent pas ceux du formulaire de saisie (une
  /// fenêtre ouverte au-dessus du bandeau ne doit pas trouver deux champs du même nom).
  List<ChampDef?> _axes(ContexteEcran c) {
    final mg = c.magasin;
    final ops = mg.collection('remboursements').actives;
    final factures = mg.collection('factures').toutes;
    final parId = {for (final f in factures) '${f['id']}': f}, parNumero = {for (final f in factures) '${f['numero']}': f};
    final concernees = [for (final r in ops) if (_factureDe(r, parId, parNumero) case final f?) f];
    final lecteur = lecteurFactures(mg);
    return [
      tbTexte('patient', 'Patient (nom ou dossier)'),
      tbChoix('agent', 'Agent (saisi ou autorisé par)', 'Tous les agents', [for (final r in ops) ...['${r['_creePar'] ?? ''}'.trim(), '${r['autorisePar'] ?? ''}'.trim()]]),
      tbChoix('opNature', 'Nature de l’opération', 'Toutes les natures', tbDistincts(ops, 'nature')),
      tbChoix('motifCas', 'Motif (cas de figure)', 'Tous les motifs', tbDistincts(ops, 'motifAvoir'), etiquette: (v) => _libellesCas[v] ?? tbLibelleCode(v)),
      tbTexte('motifTexte', 'Motif contient'),
      axeModeCaisse(mg, concernees),
      tbChoix('statutFacture', 'Statut du règlement de la facture', 'Tous les statuts', [for (final f in concernees) statutReglementDeFacture(f)],
          etiquette: (v) => statutsReglementFacture.where((s) => s.$1 == v).map((s) => s.$2).firstOrNull ?? tbLibelleCode(v)),
      axeAssureurCaisse(mg, concernees),
      tbChoix('service', 'Service', 'Tous les services', [for (final f in concernees) ...lecteur.servicesDeFacture(f)], etiquette: libelleAxeFacture),
      ...axesMontantCaisse(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('remboursements');
    final demandesCol = c.magasin.collection(colDemandesRemboursement);
    return FiltresTableauBord(
      nom: 'remboursements',
      titre: 'Remboursements & annulations',
      ecoute: Listenable.merge([col, demandesCol]),
      axes: _axes,
      construire: (context, fl, sortie) => ListenableBuilder(
      listenable: Listenable.merge([col, demandesCol]),
      builder: (context, _) {
        final factures = c.magasin.collection('factures').toutes;
        final parId = {for (final f in factures) '${f['id']}': f}, parNumero = {for (final f in factures) '${f['numero']}': f};
        final lecteur = lecteurFactures(c.magasin);
        bool retient(Fiche r) {
          final f = _factureDe(r, parId, parNumero);
          if (!fl.dansPeriode(r['date']) || !fl.contient('patient', [r['patient'], r['patientCode']])) return false;
          if (fl['agent'].isNotEmpty && '${r['_creePar'] ?? ''}'.trim() != fl['agent'] && '${r['autorisePar'] ?? ''}'.trim() != fl['agent']) return false;
          if (!fl.egal('opNature', r['nature']) || !fl.egal('motifCas', r['motifAvoir']) || !fl.contient('motifTexte', [r['motif']])) return false;
          if (!dansFourchetteMontant(fl, r['montant'])) return false;
          // Les axes de la FACTURE concernée : une opération sans facture retrouvée ne passe pas un axe posé.
          if (fl['mode'].isEmpty && fl['statutFacture'].isEmpty && fl['assureur'].isEmpty && fl['service'].isEmpty) return true;
          if (f == null) return false;
          return (fl['mode'].isEmpty || lecteur.modesDeFacture(f).contains(fl['mode'])) &&
              fl.egal('statutFacture', statutReglementDeFacture(f)) &&
              (fl['assureur'].isEmpty || (fl['assureur'] == filtreParticulier ? f['assureur'] == null : '${f['assureur']}' == fl['assureur'])) &&
              (fl['service'].isEmpty || lecteur.servicesDeFacture(f).contains(fl['service']));
        }

        final rows = [for (final r in col.actives) if (retient(r)) r];
        // LA VALIDATION PAR UN SUPERVISEUR (06/12/2026) : sans le droit « annuler » de l'écran (matrice des droits : le caissier ne l'a pas), l'agent PROPOSE ; le superviseur valide (l'opération s'exécute alors) ou refuse (motif).
        final superviseur = c.droit.annuler;
        final demandes = [...demandesCol.actives]..sort((a, b) => '${b['demandeLe']}'.compareTo('${a['demandeLe']}'));
        final enAttente = demandes.where((d) => d['etat'] == statutDemandeProposee).length;
        int nb(String nature) => rows.where((r) => r['nature'] == nature).length;
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KpiGrilleSigh(kpis: sortie.kpis([
                KpiSigh(
                    libelle: 'Opérations enregistrées',
                    valeur: nombre(rows.length),
                    icone: LucideIcons.undo2),
                KpiSigh(
                    libelle: 'Remboursements',
                    valeur: nombre(nb('Remboursement')),
                    icone: LucideIcons.banknote,
                    ton: TonSigh.attention),
                KpiSigh(
                    libelle: 'Annulations',
                    valeur: nombre(nb('Annulation')),
                    icone: LucideIcons.fileX,
                    ton: TonSigh.danger),
                KpiSigh(
                    libelle: 'Montant total',
                    valeur: money(rows.fold<num>(0, (a, r) => a + n(r['montant']))),
                    icone: LucideIcons.wallet,
                    ton: TonSigh.info),
              ])),
              const SizedBox(height: 16),
              if (demandes.isNotEmpty) ...[
                TableauSigh(
                  key: const Key('remboursements:demandes'),
                  titre: 'Demandes soumises au superviseur (${nombre(enAttente)} en attente)',
                  taillePage: 8,
                  triInitial: 'demandeLe',
                  sensInitial: 'desc',
                  nomExport: 'demandes-remboursement',
                  messageVide: 'Aucune demande.',
                  selectionnable: false,
                  lignes: demandes,
                  colonnes: [
                    ColonneTableau(cle: 'demandeLe', libelle: 'Demandée le', sansCoupure: true, texte: (d) => dateDe(d['date'])),
                    const ColonneTableau(cle: 'factureNumero', libelle: 'Facture', sansCoupure: true),
                    const ColonneTableau(cle: 'patient', libelle: 'Patient'),
                    const ColonneTableau(cle: 'nature', libelle: 'Nature'),
                    ColonneTableau(cle: 'montant', libelle: 'Montant', droite: true, texte: (d) => m(d['montant'])),
                    const ColonneTableau(cle: 'motif', libelle: 'Motif'),
                    const ColonneTableau(cle: 'demandePar', libelle: 'Demandée par'),
                    ColonneTableau(
                        cle: 'etat',
                        libelle: 'État',
                        texte: (d) => switch ('${d['etat']}') {
                              statutDemandeProposee => 'En attente du superviseur',
                              statutDemandeValidee => 'Validée par ${d['decidePar'] ?? '—'}',
                              _ => 'Refusée par ${d['decidePar'] ?? '—'} : ${d['motifRefus'] ?? ''}',
                            }),
                  ],
                  actionsLigne: (ctx, d) => [
                    // Décider est RÉSERVÉ au superviseur (droit « annuler » de l'écran) : sans lui, les deux commandes sont ABSENTES.
                    if (superviseur && d['etat'] == statutDemandeProposee) ...[
                      BoutonSigh(key: Key('remboursements:valider:${d['id']}'), libelle: 'Valider', icone: LucideIcons.circleCheck, taille: TailleBouton.sm, onPressed: () => _decider(ctx, d)),
                      BoutonSigh(
                          key: Key('remboursements:refuser:${d['id']}'),
                          libelle: 'Refuser',
                          icone: LucideIcons.x,
                          taille: TailleBouton.sm,
                          variante: VarianteBouton.secondaire,
                          onPressed: () => _decider(ctx, d, refuser: true)),
                    ],
                  ],
                ),
                const SizedBox(height: 16),
              ],
              TableauSigh(
                titre: 'Remboursements et annulations',
                taillePage: 12,
                triInitial: 'date',
                sensInitial: 'desc',
                nomExport: 'remboursements-annulations',
                messageVide: 'Aucun remboursement ni annulation enregistré.',
                lignes: rows,
                filtres: const [
                  FiltreTableau(nom: 'nature', libelle: 'Nature', options: [
                    OptionChamp('Remboursement'),
                    OptionChamp('Annulation'),
                  ])
                ],
                colonnes: [
                  ColonneTableau(
                      cle: 'reference',
                      libelle: 'N°',
                      sansCoupure: true,
                      texte: (r) => '${r['reference']}',
                      rendu: (_, r) => Text('${r['reference']}',
                          style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12,
                              color: JetonsShell.slate900))),
                  ColonneTableau(
                      cle: 'date',
                      libelle: 'Date',
                      sansCoupure: true,
                      texte: (r) => dateDe(r['date'])),
                  ColonneTableau(
                      cle: 'factureNumero',
                      libelle: 'Facture',
                      sansCoupure: true,
                      texte: (r) => '${r['factureNumero'] ?? ''}',
                      rendu: (_, r) => Text('${r['factureNumero'] ?? ''}',
                          style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12,
                              color: JetonsShell.slate500))),
                  const ColonneTableau(cle: 'patient', libelle: 'Patient'),
                  ColonneTableau(
                      cle: 'nature',
                      libelle: 'Nature',
                      texte: (r) => '${r['nature']}',
                      rendu: (_, r) => BadgeSigh('${r['nature']}',
                          ton: r['nature'] == 'Annulation'
                              ? TonSigh.danger
                              : TonSigh.attention)),
                  ColonneTableau(
                      cle: 'montant',
                      libelle: 'Montant',
                      droite: true,
                      texte: (r) => m(r['montant']),
                      rendu: (_, r) => Text(m(r['montant']),
                          style: const TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w600))),
                  const ColonneTableau(cle: 'motif', libelle: 'Motif'),
                  const ColonneTableau(
                      cle: 'autorisePar', libelle: 'Autorisé par'),
                ],
                actionsLigne: (ctx, r) => [
                  BoutonIcone(
                      icone: LucideIcons.printer,
                      libelle: 'Imprimer',
                      onPressed: () => _imprimer(ctx, r)),
                ],
                actions: [
                  if (c.droit.editer)
                    BoutonSigh(
                        libelle: 'Nouvelle opération',
                        icone: LucideIcons.plus,
                        taille: TailleBouton.sm,
                        onPressed: () => _ouvrir(context)),
                ],
              ),
            ]);
      },
    ),
    );
  }

  void _imprimer(BuildContext ctx, Fiche r) {
    final c = ContexteEcran.of(ctx);
    afficherApercu(
        ctx,
        pieceOperation(r,
            utilisateur: acteur(c).nom,
            edite: c.aujourdhui,
            reference: PieceA4.reference_(
                c.aujourdhui, ImpressionPoste.prochainNumero())));
  }

  void _ouvrir(BuildContext ctx) {
    final c = ContexteEcran.of(ctx);
    final m = c.magasin;
    final factures = facturesConcernables(m.collection('factures').actives);
    final superviseur = c.droit.annuler;
    final f = ControleurFormulaire([
      ChampDef(
          nom: 'factureId',
          libelle: 'Facture concernée',
          type: TypeChamp.select,
          requis: true,
          col: ColChamp.plein,
          recherche: true,
          options: [
            for (final x in factures)
              OptionChamp('${x['id']}',
                  '${x['numero']} — ${x['patient']} — ${money(x['montantTTC'])}')
          ]),
      ChampDef(
          nom: 'nature',
          libelle: 'Nature de l’opération',
          type: TypeChamp.select,
          requis: true,
          aide:
              'L’avoir corrige une facture déjà émise ; le remboursement rend un trop-perçu ; l’annulation retire la pièce.',
          options: [for (final x in naturesOperation) OptionChamp(x)]),
      const ChampDef(
          nom: 'motifAvoir',
          libelle: 'Cas de figure',
          type: TypeChamp.select,
          aide: 'Les quatre situations relevées par la Direction.',
          options: [
            OptionChamp('erreur', 'Erreur de facturation'),
            OptionChamp('non_rendu', 'Service facturé mais non rendu'),
            OptionChamp('remboursement', 'Remboursement au patient'),
            OptionChamp('annulation', 'Annulation de la prestation'),
          ]),
      const ChampDef(
          nom: 'refacturation',
          libelle: 'Suite donnée',
          type: TypeChamp.select,
          aide:
              'Un service non rendu peut être refait puis refacturé, ou ne donner lieu à rien.',
          options: [
            OptionChamp('aucune',
                'Aucune refacturation — le service n’est pas exécuté'),
            OptionChamp('refaire', 'Le service est refait et refacturé'),
          ]),
      const ChampDef(
          nom: 'date', libelle: 'Date', type: TypeChamp.date, requis: true),
      const ChampDef(
          nom: 'montant',
          libelle: 'Montant (FCFA)',
          type: TypeChamp.nombre,
          requis: true),
      const ChampDef(
          nom: 'motif',
          libelle: 'Motif',
          type: TypeChamp.textarea,
          requis: true,
          col: ColChamp.plein,
          lignes: 2,
          aide: 'Obligatoire — consigné au journal d’audit.'),
      // « Autorisé par » : le superviseur l'écrit en validant ; un agent qui PROPOSE ne le renseigne pas (il sera celui qui valide).
      if (superviseur) const ChampDef(nom: 'autorisePar', libelle: 'Autorisé par', requis: true),
    ], {
      'date': iso(c.aujourdhui),
      'autorisePar': paiSignataire(c.magasin.collection('personnel').actives, PaiQualite.daf) ?? '',
    });
    afficherModale<void>(ctx,
        titre: 'Remboursement ou annulation',
        taille: TailleModale.lg,
        corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          if (!superviseur) ...[
            const NoteSigh('Un remboursement ou une annulation est validé par un superviseur (droit « annuler » de cet écran) : votre demande lui est transmise, rien n’est exécuté avant sa validation.',
                key: Key('remboursements:proposition'), icone: LucideIcons.shieldCheck),
            const SizedBox(height: 12),
          ],
          FormulaireSigh(controleur: f),
        ]),
        pied: (fermer) => [
              BoutonSigh(
                  libelle: 'Annuler',
                  variante: VarianteBouton.secondaire,
                  onPressed: fermer),
              BoutonSigh(
                  key: const Key('remboursements:enregistrer'),
                  libelle: superviseur ? 'Enregistrer' : 'Proposer au superviseur',
                  icone: LucideIcons.undo2,
                  onPressed: () {
                    final v = f.valider();
                    if (v == null) {
                      ToastsSigh.afficher(
                          ctx, 'Le formulaire comporte des erreurs.',
                          type: TypeToast.erreur);
                      return;
                    }
                    // Sans le droit du superviseur, l'agent PROPOSE : la saisie est gardée, rien n'est exécuté tant que le superviseur n'a pas validé.
                    if (!superviseur) {
                      final d = proposerDemandeRemboursement(saisie: v, facture: m.collection('factures').parId(v['factureId']), demandeur: acteur(c).nom, maintenant: m.horloge().toIso8601String());
                      if (d.refus != null) {
                        ToastsSigh.afficher(ctx, '${d.refus!.code} : ${d.refus!.motif}', type: TypeToast.erreur, detail: d.refus!.geste);
                        return;
                      }
                      final ins = m.collection(colDemandesRemboursement).inserer(d.fiche!, prefixe: 'DRB');
                      m.journaliser('Demande de remboursement ou d’annulation', 'M8', 'Demande', '${d.fiche!['factureNumero']}', null, {'nature': v['nature'], 'montant': v['montant'], 'motif': v['motif']});
                      fermer();
                      ToastsSigh.afficher(ctx, 'Demande transmise au superviseur.', type: TypeToast.succes, detail: 'Rien n’est exécuté tant qu’elle n’est pas validée.', annuler: ins.annuler);
                      return;
                    }
                    final res = _executer(ctx, v);
                    if (res == null) return;
                    final (op, annulations) = res;
                    fermer();
                    ToastsSigh.afficher(
                        ctx,
                        '${v['nature']} de ${money(op.remboursement['montant'])} enregistré(e).',
                        type: TypeToast.succes, annuler: () {
                      for (final u in annulations.reversed) {
                        u();
                      }
                    });
                  }),
            ]);
  }

  /// EXÉCUTE une opération par le MOTEUR (`enregistrerOperation`) et écrit ce qu'il rend. Une facture normalisée passe par l'AVOIR : c'est le moteur qui le décide et qui
  /// le fait, l'écran n'ajoute rien. Refus du moteur : toast nommé, `null`, rien n'est écrit.
  (OperationEnregistree, List<VoidCallback>)? _executer(BuildContext ctx, Map<String, Object?> v) {
    final c = ContexteEcran.of(ctx);
    final m = c.magasin;
    final fac = m.collection('factures').parId(v['factureId']);
    final OperationEnregistree op;
    try {
      op = enregistrerOperation(
          saisie: v,
          facture: fac,
          remboursements:
              m.collection('remboursements').actives,
          avoirs: m.collection('avoirs').actives,
          facturesMere: m.collection('facturesMere').actives,
          idAvoir: idAvoirSuivant(m),
          jour: iso(c.aujourdhui),
          utilisateur: acteur(c).nom,
          // MECeF fermé (bascule P0-5) : ni statut fiscal sur l'avoir, ni passage en « rejeté » à l'annulation.
          mecefActif: mecefEnService(m),
          compteCreance: SessionCaissePoste.comptes(m, c.aujourdhui).creditPatient);
    } on RefusOperation catch (e) {
      ToastsSigh.afficher(ctx, e.motif, type: TypeToast.erreur);
      return null;
    }
    // RL-CL-06 (Direction, 06/12/2026) : sur la pièce d'un CLIENT LIBRE, l'avoir ne bascule jamais en crédit patient. Refus nommé, rien n'est écrit.
    if (op.avoir != null && op.avoir!.avoir['remboursement'] == 'creance') {
      final refus = refusCreditClientLibre(fac);
      if (refus != null) {
        ToastsSigh.afficher(ctx, '${refus.code} : ${refus.motif}', type: TypeToast.erreur, detail: refus.geste, duree: const Duration(seconds: 10));
        return null;
      }
    }
    final annulations = <VoidCallback>[];
    // B10 : la nature « Facture avoir » n'écrit plus une pièce négative dans `factures` ; elle passe par le MOTEUR UNIQUE
    // (collection `avoirs`, contre-passation en brouillon, cumul porté par la facture). L'opération garde le lien.
    if (op.avoir != null && fac != null) {
      final ecrit = ecrireAvoirEmis(
          m, fac, op.avoir!, '${op.remboursement['avoirId']}');
      annulations.addAll(ecrit.annulations);
      // L'AVOIR FA TRANSMIS DEPUIS TOUS LES POINTS D'ENTRÉE (passe d'intégration, point 1) : le service unique du moteur (`transmettreAvoirEmecef`), comme l'écran « Factures d'avoir » ;
      // il ignore l'avoir d'une pièce jamais normalisée, MECeF fermé ou hors du mode e-MECeF.
      unawaited(transmettreAvoirEmecef(m, '${op.remboursement['avoirId']}', maintenant: ContexteEcran.of(ctx).aujourdhui));
    }
    annulations.add(m
        .collection('remboursements')
        // Écran étendu (BK) : l'opération porte la SESSION de caisse ouverte (rattachement), la fiche reste dans sa collection gardée (RG-14).
        .inserer({...op.remboursement, 'statut': 'actif', if (SessionCaissePoste.ouverte(m) != null) 'sessionId': SessionCaissePoste.ouverte(m)!['id']},
            prefixe: 'RBT')
        .annuler);
    if (op.patchFacture != null && fac != null) {
      annulations.add(m
          .collection('factures')
          .mettreAJour(fac['id'], op.patchFacture!));
    }
    return (op, annulations);
  }

  /// LE SUPERVISEUR DÉCIDE d'une demande : valider exécute la saisie gardée (le moteur peut encore refuser : la demande reste alors proposée) ; refuser se motive.
  Future<void> _decider(BuildContext ctx, Fiche d, {bool refuser = false}) async {
    final c = ContexteEcran.of(ctx);
    final m = c.magasin;
    var motifRefus = '';
    if (refuser) {
      final saisi = await confirmerAvecMotif(ctx,
          titre: 'Refuser la demande ?', message: '${d['nature']} de ${money(d['montant'])} sur ${d['factureNumero']} — motif de l’agent : ${d['motif']}.', libelleOk: 'Refuser la demande', dangereux: true);
      if (saisi == null || !ctx.mounted) return;
      motifRefus = saisi;
    }
    final r = deciderDemandeRemboursement(
        demande: d, droitAnnuler: c.droit.annuler, superviseur: acteur(c).nom, maintenant: m.horloge().toIso8601String(), refuser: refuser, motifRefus: motifRefus);
    if (r.refus != null) {
      ToastsSigh.afficher(ctx, '${r.refus!.code} : ${r.refus!.motif}', type: TypeToast.erreur, detail: r.refus!.geste, duree: const Duration(seconds: 10));
      return;
    }
    if (!refuser) {
      // L'opération s'exécute AU NOM du superviseur qui la valide ; un refus du moteur laisse la demande proposée.
      final res = _executer(ctx, {...(d['saisie'] as Map).cast<String, Object?>(), 'autorisePar': acteur(c).nom});
      if (res == null) return;
    }
    m.collection(colDemandesRemboursement).mettreAJour(d['id'], r.patch!);
    m.journaliser(refuser ? 'Refus d’une demande de remboursement' : 'Validation d’une demande de remboursement', 'M8', 'Demande', '${d['factureNumero']}', null,
        {'nature': d['nature'], 'montant': d['montant'], if (refuser) 'motifRefus': motifRefus});
    if (ctx.mounted) {
      ToastsSigh.afficher(ctx, refuser ? 'Demande refusée.' : '${d['nature']} de ${money(d['montant'])} validé(e) et enregistré(e).', type: refuser ? TypeToast.attention : TypeToast.succes);
    }
  }
}
