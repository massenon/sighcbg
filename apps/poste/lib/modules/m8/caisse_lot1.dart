import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/lecture_factures_poste.dart';
import '../../donnees/magasin.dart';
import '../../donnees/session_caisse_poste.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m2/cs_modale.dart' show modaleFormulaire;
import '../pil/filtres_tableau_bord.dart';
import '../pil/liste_filtree.dart';
import 'caisse.dart' show ouvrirPrescriptionsAEncaisser, afficherDetailPieceCaisse;
import 'commun.dart' show modeLabel;

/// CAISSE › « ENCAISSEMENTS & CAISSE » : trois écrans décidés le 08/12/2026 (nuit, A quater ; registre RD-A4-1 à RD-A4-3). Règles : `cai_encaissements_lot1.dart`.

String _nomPatient(Magasin m, String id) {
  final p = m.collection('patients').parId(id);
  return p == null ? id : '${p['nom'] ?? ''} ${p['prenom'] ?? ''}'.trim();
}

String _codePatient(Magasin m, String id) => '${m.collection('patients').parId(id)?['code'] ?? ''}';

// =============================================================================================================================================
// 1. FILE D'ENCAISSEMENT
// =============================================================================================================================================

class EcranFileEncaissement extends StatelessWidget with EcranMaquette {
  const EcranFileEncaissement({super.key});
  @override
  String get titre => 'File d’encaissement';
  @override
  String get description => 'Ce qui attend un paiement : ordonnances, examens, actes, sorties d’hospitalisation ; encaisser en un clic.';
  @override
  String get regle =>
      'Aucune règle nouvelle : « Encaisser » ouvre la fenêtre « Prescriptions à encaisser » de l’état de caisse, avec son récapitulatif. Une pièce soldée n’y figure pas ; une ligne libre d’ordonnance n’y figure jamais (le patient se la procure lui-même).';

  /// APPELER le patient d'une ligne : son ticket de caisse du jour en attente, sinon un ticket créé pour lui (`caiAppelEncaissement`), passe « servi » (journalisé, RG-12).
  static void appelerPatientEncaissement(BuildContext ctx, ContexteEcran c, Fiche r) {
    final m = c.magasin;
    final file = m.collection('fileAttente');
    final AppelEncaissement a;
    try {
      a = caiAppelEncaissement(
          patientCode: '${r['patientCode'] ?? ''}',
          reference: '${r['reference'] ?? ''}',
          urgent: r['urgent'] == 'oui',
          postes: [for (final p in agPostes) p.$1],
          tickets: file.toutes,
          patients: m.collection('patients').actives,
          agent: acteur(c).nom,
          maintenant: c.aujourdhui);
    } on RefusAg catch (e) {
      direRefus(ctx, e.code, e.motif, e.geste);
      return;
    }
    final id = a.ticketId ?? file.inserer(a.nouveau!, prefixe: 'FIL').fiche['id'];
    file.mettreAJour(id, a.appel);
    final t = file.parId(id)!;
    ToastsSigh.afficher(ctx, 'Patient appelé — ${t['numero']}.', type: TypeToast.succes, detail: '${r['patient']} — à la caisse');
  }

  static List<Fiche> lignes(ContexteEcran c) {
    final m = c.magasin;
    final taches = m.collection('taches');
    return [
      for (final a in caiFileEncaissement(taches: taches.actives, factures: m.collection('factures').actives, maintenant: c.aujourdhui))
        {
          'id': a.tacheId,
          'factureId': a.factureId,
          'reference': a.reference,
          'patient': a.patient,
          'patientCode': a.patientCode,
          'origine': a.origine,
          'montant': a.montant,
          'depuis': a.depuis,
          'attente': a.minutesAttente,
          'urgent': a.urgent ? 'oui' : 'non',
          'bloque': a.bloque,
        }
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    return ListeFiltreeSigh(
      nom: 'file-encaissement',
      titre: 'File d’encaissement',
      ecoute: Listenable.merge([m.collection('taches'), m.collection('factures')]),
      lignes: lignes,
      champDate: 'depuis',
      axes: (c) => [
        tbChoix('origine', 'Origine', 'Toutes les origines', [for (final o in caiOriginesAttente) o.code], etiquette: caiLibelleOrigine),
        tbChoix('urgent', 'Urgence', 'Toutes', const ['oui', 'non'], etiquette: (v) => v == 'oui' ? 'Urgent' : 'Ordinaire'),
        tbTexte('patient', 'Patient (nom ou dossier)'),
      ],
      champsAxes: const ['origine', 'urgent'],
      retenir: (r, f) => f.contient('patient', [r['patient'], r['patientCode']]),
      resume: (r) => '${r['reference']} — ${caiLibelleOrigine('${r['origine']}')} — ${money(r['montant'])}',
      kpis: (rows) => [
        KpiSigh(libelle: 'En attente', valeur: nombre(rows.length), icone: LucideIcons.listOrdered, ton: TonSigh.navy),
        KpiSigh(libelle: 'Montant à encaisser', valeur: money(rows.fold<num>(0, (a, r) => a + (r['montant'] as num))), icone: LucideIcons.coins, ton: TonSigh.info),
        KpiSigh(libelle: 'Urgentes', valeur: nombre(rows.where((r) => r['urgent'] == 'oui').length), icone: LucideIcons.siren, ton: TonSigh.danger),
        // Indicateur du 11/12/2026 (`kpiEncaisse` du domaine) : les versements VIVANTS du jour (contre-passations déduites), tous modes ; « — » sans versement. Il lit les
        // versements, non la file : les filtres de la file (origine, urgence) ne s'y appliquent pas, ce que l'indice dit.
        KpiSigh(
            libelle: 'Encaissé aujourd’hui',
            valeur: kpiTexteMontant(kpiEncaisse(m.collection(colVersements).toutes, periode: kpiJour(c.aujourdhui))),
            icone: LucideIcons.banknote,
            ton: TonSigh.succes,
            indice: 'tous modes, toute la caisse'),
      ],
      messageVide: 'Rien n’attend un paiement.',
      triInitial: 'depuis',
      sensInitial: 'asc',
      colonnes: [
        ColonneTableau(cle: 'reference', libelle: 'Pièce'),
        ColonneTableau(cle: 'patient', libelle: 'Patient', texte: (r) => '${r['patient']} — ${r['patientCode']}'),
        ColonneTableau(cle: 'origine', libelle: 'Origine', texte: (r) => caiLibelleOrigine('${r['origine']}'), rendu: (_, r) => BadgeSigh(caiLibelleOrigine('${r['origine']}'), ton: TonSigh.navy)),
        ColonneTableau(cle: 'montant', libelle: 'Reste à payer', droite: true, texte: (r) => money(r['montant']), valeurExport: (r) => r['montant']),
        ColonneTableau(cle: 'attente', libelle: 'Attente', droite: true, texte: (r) => matDureeLisible(r['attente'] as int?)),
        ColonneTableau(
            cle: 'urgent',
            libelle: 'Urgence',
            texte: (r) => r['urgent'] == 'oui' ? 'Urgent' : '—',
            rendu: (_, r) => r['urgent'] == 'oui' ? const BadgeSigh('Urgent', ton: TonSigh.danger) : const Text('—')),
      ],
      actionsLigne: (ctx, r) => [
        BoutonIcone(
            key: Key('file:voir:${r['id']}'),
            icone: LucideIcons.eye,
            libelle: 'Voir la pièce',
            // LE DÉTAIL COMPLET (utilisateur, 11/12/2026) : toutes les prestations rattachées au paiement, par service, et « Encaisser » au pied du tiroir.
            onPressed: () {
              final fac = m.collection('factures').parId(r['factureId']);
              if (fac == null) {
                ToastsSigh.afficher(ctx, 'Pièce introuvable : ${r['reference']}.', type: TypeToast.erreur);
                return;
              }
              afficherDetailPieceCaisse(ctx, fac,
                  sousTitre: '${caiLibelleOrigine('${r['origine']}')} · en attente depuis ${matDureeLisible(r['attente'] as int?)}',
                  actions: (fermer) => [
                        if (c.droit.editer)
                          BoutonSigh(
                              key: Key('file:tiroir-encaisser:${r['id']}'),
                              libelle: 'Encaisser',
                              icone: LucideIcons.coins,
                              onPressed: () {
                                final t = m.collection('taches').parId(r['id']);
                                if (t == null) return;
                                fermer();
                                ouvrirPrescriptionsAEncaisser(ctx, t);
                              }),
                      ]);
            }),
        // ÉCART RELEVÉ PAR LES MANUELS (09/12/2026) : APPELER le patient, par l'appel de la file d'attente (poste « Caisse » : numéro à l'écran de salle, jamais un nom).
        if (c.droit.editer && '${r['patientCode'] ?? ''}'.isNotEmpty)
          BoutonIcone(key: Key('file:appeler:${r['id']}'), icone: LucideIcons.megaphone, libelle: 'Appeler le patient', onPressed: () => appelerPatientEncaissement(ctx, c, r)),
        if (c.droit.editer)
          BoutonSigh(
              key: Key('file:encaisser:${r['id']}'),
              libelle: 'Encaisser',
              icone: LucideIcons.coins,
              taille: TailleBouton.sm,
              onPressed: () {
                final t = m.collection('taches').parId(r['id']);
                if (t == null) return;
                // La fenêtre existante garde ses propres contrôles (session ouverte, prix à valoriser, versements) : aucune règle n'est ajoutée ici.
                ouvrirPrescriptionsAEncaisser(ctx, t);
              }),
      ],
    );
  }
}

// =============================================================================================================================================
// 2. CAUTIONS & AVANCES
// =============================================================================================================================================

class EcranCautions extends StatelessWidget with EcranMaquette {
  const EcranCautions({super.key});
  @override
  String get titre => 'Cautions & avances';
  @override
  String get description => 'Cautions des hospitalisés (419100) : versée, consommée, complément demandé, déduite à la sortie, rendue ; solde calculé.';
  @override
  String get regle =>
      'Le registre LIT les opérations de caisse « Caution d’hospitalisation » et les versements qui l’imputent à la facture de sortie : le solde se calcule, il n’est jamais recopié. Encaisser une caution : « Opérations de caisse ». Rendre une caution : une sortie d’espèces de votre session, après la sortie du patient (« Restitution de caution », 419100, plafonnée à la caution restante : validée par la Direction, à contresigner par le comptable).';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [
      if (c.droit.editer)
        BoutonSigh(key: const Key('cautions:nouvelle'), libelle: 'Encaisser une caution', icone: LucideIcons.plus, onPressed: () => c.aller('m8-operations')),
    ];
  }

  @override
  VoidCallback? commandeNouveau(BuildContext context) {
    final c = ContexteEcran.of(context);
    return c.droit.editer ? () => c.aller('m8-operations') : null;
  }

  static List<CaiCaution> registre(Magasin m) =>
      caiRegistreCautions(mouvements: m.collection(colMouvementsCaisse).toutes, versements: m.collection(colVersements).toutes, admissions: m.collection('admissions').actives);

  static List<Fiche> lignes(ContexteEcran c) {
    final m = c.magasin;
    return [
      for (final x in registre(m))
        {
          'id': x.patientId,
          'patient': _nomPatient(m, x.patientId),
          'patientCode': _codePatient(m, x.patientId),
          'versee': x.versee,
          'consommee': x.consommee,
          'rendue': x.rendue,
          'solde': x.solde,
          'complement': x.complementDemande,
          'etat': x.etat,
          'sejour': x.sejourEnCours ? 'en_cours' : 'clos',
          'date': x.derniereOperation,
        }
    ];
  }

  Future<void> _complement(BuildContext ctx, ContexteEcran c, Fiche r) {
    final m = c.magasin;
    final adm = m.collection('admissions').actives.where((a) => a['statut'] == 'en_cours' && '${a['patientId']}' == '${r['id']}').firstOrNull;
    return modaleFormulaire(ctx,
        titre: 'Demander un complément de caution',
        sousTitre: '${r['patient']} — solde ${money(r['solde'])}',
        champs: const [
          ChampDef(nom: 'montant', libelle: 'Complément demandé (FCFA)', type: TypeChamp.nombre, requis: true),
          ChampDef(nom: 'motif', libelle: 'Motif', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, col: ColChamp.plein),
        ],
        libelleOk: 'Demander',
        valider: (v) {
          final montant = num.tryParse('${v['montant'] ?? ''}') ?? 0;
          final refus = caiRefusComplementCaution(sejourEnCours: adm != null, montant: montant);
          if (refus != null) return '${refus.code} : ${refus.motif} ${refus.geste}';
          m.collection('admissions').mettreAJour(adm!['id'], {
            'cautionComplementDemande': montant,
            'cautionComplementLe': iso(c.aujourdhui),
            'cautionComplementPar': acteur(c).nom,
            if ('${v['motif'] ?? ''}'.trim().isNotEmpty) ...{'cautionComplementMotif': '${v['motif']}'.trim(), 'cautionComplementMotifRiche': '${v['motifRiche'] ?? ''}'},
          });
          return null;
        });
  }

  Future<void> _rendre(BuildContext ctx, ContexteEcran c, Fiche r) {
    final m = c.magasin;
    final caution = registre(m).firstWhere((x) => x.patientId == '${r['id']}');
    return modaleFormulaire(ctx,
        titre: 'Rendre la caution',
        sousTitre: '${r['patient']} — solde ${money(caution.solde)}',
        champs: const [
          ChampDef(nom: 'montant', libelle: 'Montant rendu (FCFA)', type: TypeChamp.nombre, requis: true),
          ChampDef(nom: 'motif', libelle: 'Motif', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 2, requis: true, col: ColChamp.plein),
        ],
        initial: {'montant': '${caution.solde}'},
        libelleOk: 'Rendre',
        valider: (v) {
          final montant = num.tryParse('${v['montant'] ?? ''}') ?? 0;
          final refus = caiRefusRestitutionCaution(caution, montant);
          if (refus != null) return '${refus.code} : ${refus.motif} ${refus.geste}';
          final res = SessionCaissePoste.operationLibre(m,
              role: c.role,
              categorie: caiCategorieRestitutionCaution,
              montant: montant,
              motif: '${v['motif']}',
              compteContrepartie: '',
              maintenant: c.aujourdhui,
              patientId: '${r['id']}');
          if (!res.ok) return '${res.refus!.code} : ${res.refus!.motif} ${res.refus!.geste}';
          return null;
        });
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    return ListeFiltreeSigh(
      nom: 'cautions',
      titre: 'Cautions & avances',
      ecoute: Listenable.merge([m.collection(colMouvementsCaisse), m.collection(colVersements), m.collection('admissions'), m.collection('patients')]),
      lignes: lignes,
      champDate: 'date',
      axes: (c) => [
        tbChoix('etat', 'État', 'Tous les états', [for (final e in caiEtatsCaution) e.code], etiquette: caiLibelleEtatCaution),
        tbChoix('sejour', 'Séjour', 'Tous', const ['en_cours', 'clos'], etiquette: (v) => v == 'en_cours' ? 'Séjour en cours' : 'Sorti'),
        tbTexte('patient', 'Patient (nom ou dossier)'),
      ],
      champsAxes: const ['etat', 'sejour'],
      retenir: (r, f) => f.contient('patient', [r['patient'], r['patientCode']]),
      resume: (r) => '${r['patient']} — solde ${money(r['solde'])} — ${caiLibelleEtatCaution('${r['etat']}')}',
      kpis: (rows) => [
        KpiSigh(libelle: 'Cautions détenues', valeur: money(rows.fold<num>(0, (a, r) => a + (r['solde'] as num))), icone: LucideIcons.wallet, ton: TonSigh.navy),
        KpiSigh(libelle: 'Patients concernés', valeur: nombre(rows.length), icone: LucideIcons.users, ton: TonSigh.info),
        KpiSigh(libelle: 'Compléments demandés', valeur: nombre(rows.where((r) => r['etat'] == caiCautionComplement).length), icone: LucideIcons.triangleAlert, ton: TonSigh.attention),
        KpiSigh(
            libelle: 'À rendre',
            valeur: money(rows.where((r) => r['etat'] == caiCautionARendre).fold<num>(0, (a, r) => a + (r['solde'] as num))),
            icone: LucideIcons.handCoins,
            ton: TonSigh.danger),
      ],
      messageVide: 'Aucune caution enregistrée.',
      triInitial: 'date',
      colonnes: [
        ColonneTableau(cle: 'patient', libelle: 'Patient', texte: (r) => '${r['patient']} — ${r['patientCode']}'),
        ColonneTableau(cle: 'versee', libelle: 'Versée', droite: true, texte: (r) => money(r['versee']), valeurExport: (r) => r['versee']),
        ColonneTableau(cle: 'consommee', libelle: 'Consommée', droite: true, texte: (r) => money(r['consommee']), valeurExport: (r) => r['consommee']),
        ColonneTableau(cle: 'rendue', libelle: 'Rendue', droite: true, texte: (r) => money(r['rendue']), valeurExport: (r) => r['rendue']),
        ColonneTableau(cle: 'solde', libelle: 'Solde', droite: true, texte: (r) => money(r['solde']), valeurExport: (r) => r['solde']),
        ColonneTableau(cle: 'complement', libelle: 'Complément dû', droite: true, texte: (r) => (r['complement'] as num) > 0 ? money(r['complement']) : '—'),
        ColonneTableau(cle: 'etat', libelle: 'État', texte: (r) => caiLibelleEtatCaution('${r['etat']}'), rendu: (_, r) => BadgeSigh(caiLibelleEtatCaution('${r['etat']}'), ton: TonSigh.navy)),
      ],
      actionsLigne: (ctx, r) => [
        BoutonIcone(
            key: Key('cautions:voir:${r['id']}'),
            icone: LucideIcons.eye,
            libelle: 'Voir',
            onPressed: () => afficherTiroir<void>(ctx,
                titre: '${r['patient']}',
                sousTitre: caiLibelleEtatCaution('${r['etat']}'),
                corps: DescListeSigh([
                  ('Versée', money(r['versee'])),
                  ('Consommée (imputée à la sortie)', money(r['consommee'])),
                  ('Rendue', money(r['rendue'])),
                  ('Solde (calculé)', money(r['solde'])),
                  ('Complément demandé non couvert', (r['complement'] as num) > 0 ? money(r['complement']) : '—'),
                ]))),
        if (c.droit.editer && r['sejour'] == 'en_cours')
          BoutonIcone(key: Key('cautions:complement:${r['id']}'), icone: LucideIcons.circlePlus, libelle: 'Demander un complément', onPressed: () => _complement(ctx, c, r)),
        if (c.droit.editer && r['etat'] == caiCautionARendre)
          BoutonIcone(key: Key('cautions:rendre:${r['id']}'), icone: LucideIcons.handCoins, libelle: 'Rendre la caution', onPressed: () => _rendre(ctx, c, r)),
      ],
    );
  }
}

// =============================================================================================================================================
// 3. RECETTES PAR CAISSIER
// =============================================================================================================================================

class EcranRecettesCaissiers extends StatelessWidget with EcranMaquette {
  const EcranRecettesCaissiers({super.key});
  @override
  String get titre => 'Recettes par caissier';
  @override
  String get description => 'Recettes par caissier et par service sur la période, écarts de billetage des sessions closes.';
  @override
  String get regle =>
      'Même source que « Recettes par période » (le journal des transactions, une recette est datée du jour où elle entre en caisse) et que « Sessions de caisse » (écart = compté − théorique à la clôture). Les contre-passations se déduisent de leur caissier.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final col = m.collection('factures');
    return FiltresTableauBord(
      nom: 'recettes-caissiers',
      titre: 'Recettes par caissier',
      ecoute: Listenable.merge([col, m.collection(colVersements), m.collection(colSessionsCaisse)]),
      axes: (c) => [tbTexte('caissier', 'Caissier'), tbTexte('service', 'Service')],
      construire: (ctx, fl, sortie) {
        final tx = journalTransactions(
            factures: col.actives,
            versements: m.collection(colVersements).toutes,
            typesFiches: m.collection(colTypesVersement).toutes,
            sessionsCaisse: m.collection(colSessionsCaisse).toutes,
            libelleRepli: modeLabel);
        final l = caiRecettesParCaissier(
            transactions: tx, factures: col.actives, lecteur: lecteurFactures(m), sessions: m.collection(colSessionsCaisse).toutes, du: fl.du, au: fl.au);
        String nom(String k) => k == cleAxeNonRenseigne ? libelleAxeNonRenseigne : k;
        final rows = [
          for (final x in l)
            if (fl.contient('caissier', [nom(x.caissier)]) && fl.contient('service', [for (final s in x.parService) nom(s.cle)]))
              <String, Object?>{
                'id': x.caissier,
                'caissier': nom(x.caissier),
                'nombre': x.nombre,
                'montant': x.montant,
                'services': [for (final s in x.parService) '${nom(s.cle)} : ${money(s.montant)}'].join(' · '),
                'sessions': x.sessions,
                'ecart': x.ecart,
                'avecEcart': x.sessionsAvecEcart,
              }
        ];
        for (final r in rows) {
          sortie.ligne('Caissier', r['caissier'], money(r['montant']));
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          KpiGrilleSigh(
              kpis: sortie.kpis([
            KpiSigh(libelle: 'Total encaissé', valeur: money(rows.fold<num>(0, (a, r) => a + (r['montant'] as num))), icone: LucideIcons.banknote, ton: TonSigh.succes),
            KpiSigh(libelle: 'Caissiers', valeur: nombre(rows.length), icone: LucideIcons.users, ton: TonSigh.info),
            KpiSigh(libelle: 'Écart cumulé', valeur: money(rows.fold<num>(0, (a, r) => a + (r['ecart'] as num))), icone: LucideIcons.scale, ton: TonSigh.attention),
            KpiSigh(libelle: 'Sessions avec écart', valeur: nombre(rows.fold<int>(0, (a, r) => a + (r['avecEcart'] as int))), icone: LucideIcons.triangleAlert, ton: TonSigh.danger),
          ])),
          const SizedBox(height: 16),
          TableauSigh(
            key: const Key('liste:recettes-caissiers'),
            colonnes: [
              const ColonneTableau(cle: 'caissier', libelle: 'Caissier'),
              const ColonneTableau(cle: 'nombre', libelle: 'Transactions', droite: true),
              ColonneTableau(cle: 'montant', libelle: 'Encaissé', droite: true, texte: (r) => money(r['montant']), valeurExport: (r) => r['montant']),
              const ColonneTableau(cle: 'services', libelle: 'Par service', triable: false),
              const ColonneTableau(cle: 'sessions', libelle: 'Sessions closes', droite: true),
              ColonneTableau(cle: 'ecart', libelle: 'Écart de billetage', droite: true, texte: (r) => money(r['ecart']), valeurExport: (r) => r['ecart']),
            ],
            lignes: rows,
            nomExport: 'recettes-caissiers',
            proposerImport: false,
            triInitial: 'montant',
            sensInitial: 'desc',
            messageVide: 'Aucune recette ni session close sur la période.',
            actionsLigne: (ctx, r) => [
              BoutonIcone(
                  key: Key('recettes-caissiers:voir:${r['id']}'),
                  icone: LucideIcons.eye,
                  libelle: 'Voir le détail',
                  onPressed: () => afficherTiroir<void>(ctx,
                      titre: '${r['caissier']}',
                      corps: DescListeSigh([
                        ('Encaissé', money(r['montant'])),
                        ('Par service', '${r['services']}'.isEmpty ? '—' : '${r['services']}'),
                        ('Sessions closes', '${r['sessions']}'),
                        ('Écart de billetage cumulé', money(r['ecart'])),
                      ]))),
              BoutonIcone(key: Key('recettes-caissiers:sessions:${r['id']}'), icone: LucideIcons.clock, libelle: 'Ouvrir les sessions de caisse',
                  // Relecture des manuels (09/12/2026) : les sessions s'ouvrent filtrées sur CE caissier (« Tous les caissiers » les rend toutes).
                  onPressed: () {
                    CiblesFiches.deposer(CibleFiche(TypeFiche.agent, '${r['id']}', ecran: 'm8-sessions-caisse'));
                    c.aller('m8-sessions-caisse');
                  }),
            ],
          ),
        ]);
      },
    );
  }
}
