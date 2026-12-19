import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../documents/panneau_scan.dart';
import '../../documents/service_fichiers.dart';
import '../../donnees/magasin.dart';
import '../cfg/cfb_livraison.dart' show LivraisonJeu;
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../m4/mat_commun.dart';
import '../m2/sp_commun.dart' show emettrePiece;
import '../m4/mat_crud.dart';
import 'adm_commun.dart';

/// Les quatre registres de M13 construits sur `K.crud` : courriers, réunions, interventions d'ambulance, parc technique. Règles et références dans
/// `packages/domaine/lib/src/administration` ; la mise en page est celle de `CrudMat` (copie fidèle de `K.crud`).

const _signDa = Signature('La Direction', qualite: PaiQualite.daf);

num _entier(num n) => n == n.roundToDouble() ? n.toInt() : n;

// ---------------------------------------------------------------------------------------------------------------------------------------------
// m13-courriers
// ---------------------------------------------------------------------------------------------------------------------------------------------

class EcranCourriers extends StatelessWidget with EcranMaquette {
  const EcranCourriers({super.key});
  @override
  String get titre => 'Courriers (départ / arrivée)';
  @override
  String get description => 'Registre numérisé du courrier administratif, avec suivi des réponses et des accusés de réception.';

  @override
  List<Widget> actionsEntete(BuildContext context) => [
        ...actionsImporter(context, 'courriers'),
        BoutonSigh(
            libelle: 'Imprimer le registre',
            icone: LucideIcons.printer,
            variante: VarianteBouton.secondaire,
            onPressed: () {
              final c = ContexteEcran.of(context);
              final rows = trierPar(c.magasin.collection('courriers').actives, (x) => x['date'], descendant: true);
              matImprimer(context,
                  titre: 'Registre du courrier',
                  sousTitre: 'Arrivées et départs, exercice ${admExercicesCourriers(rows, c.aujourdhui.year)}',
                  cartouche: [
                    ('Courriers enregistrés', nombre(rows.length)),
                    ('Arrivées', nombre(rows.where((x) => x['sens'] == 'arrivee').length)),
                    ('Départs', nombre(rows.where((x) => x['sens'] == 'depart').length)),
                    ('Date d’édition', dateFR(c.aujourdhui)),
                  ],
                  blocs: [
                    BlocTableau(TableauEtat(colonnes: [
                      ColonneEtat(libelle: 'N° d’ordre', valeur: (l) => l['reference']),
                      ColonneEtat(libelle: 'Sens', valeur: (l) => admLibelleSens(l['sens'])),
                      ColonneEtat(libelle: 'Date', valeur: (l) => admDateFR(l['date'])),
                      ColonneEtat(libelle: 'Correspondant', valeur: (l) => l['correspondant']),
                      ColonneEtat(libelle: 'Objet', valeur: (l) => l['objet']),
                      ColonneEtat(libelle: 'Affecté à', valeur: (l) => l['affecteA']),
                      ColonneEtat(libelle: 'Traitement', valeur: (l) => admTraitementCourrier(l['traitement']).$1),
                    ], lignes: rows.take(80).toList())),
                  ],
                  signatures: const [Signature('L’Agent administratif'), _signDa]);
            }),
      ];

  /// IMPUTER (vague 2) : le service qui traite, l'agent s'il est désigné, la consigne ; un courrier reçu passe « en cours ». La trace d'imputation reste sur la fiche.
  void _imputer(BuildContext ctx, ContexteEcran c, CollectionMagasin col, Fiche r) {
    final ctl = ControleurFormulaire([
      ChampDef(nom: 'service', libelle: 'Service imputé', type: TypeChamp.select, requis: true, col: ColChamp.plein, options: optionsServices()),
      ChampDef(nom: 'agent', libelle: 'Agent chargé du traitement', type: TypeChamp.select, col: ColChamp.plein, options: admOptionsAgents(c.magasin)),
      const ChampDef(nom: 'consigne', libelle: 'Consigne', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein),
    ], {'service': r['affecteA']});
    afficherModale<void>(ctx,
        titre: 'Imputer le courrier ${r['reference']}',
        taille: TailleModale.sm,
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  libelle: 'Imputer',
                  icone: LucideIcons.forward,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    final refus = admRefusImputation(r, service: '${v['service'] ?? ''}');
                    if (refus != null) {
                      ToastsSigh.afficher(ctx, refus.motif, type: TypeToast.erreur, detail: refus.geste);
                      return;
                    }
                    final annuler = col.mettreAJour(
                        r['id'], admImputer(r, service: '${v['service']}', agent: v['agent'] as String?, consigne: v['consigne'] as String?, par: acteur(c).nom, le: c.aujourdhui));
                    fermer();
                    ToastsSigh.afficher(ctx, 'Courrier imputé.', type: TypeToast.succes, detail: '${r['reference']} — ${v['service']}', annuler: annuler);
                  }),
            ]);
  }

  void _statut(BuildContext ctx, ContexteEcran c, CollectionMagasin col, Fiche r, String cible) {
    final refus = admRefusStatutCourrier(r, cible);
    if (refus != null) {
      ToastsSigh.afficher(ctx, refus.motif, type: TypeToast.erreur, detail: refus.geste);
      return;
    }
    final annuler = col.mettreAJour(r['id'], admChangerStatutCourrier(r, cible, par: acteur(c).nom, le: c.aujourdhui));
    ToastsSigh.afficher(ctx, 'Courrier « ${admStatutsCourrier[cible]!.$1} ».', type: TypeToast.succes, detail: '${r['reference']}', annuler: annuler);
  }

  /// Le BORDEREAU DE TRANSMISSION (PDF) : le pli, le service imputé, l'historique des imputations ; signé par l'émetteur et le destinataire.
  void _bordereau(BuildContext ctx, ContexteEcran c, Fiche r) {
    final lisible = admCourrierLisible(r, peutLireConfidentiel: c.droit.editer);
    final imputations = [
      if (r['imputations'] is List)
        for (final x in r['imputations'] as List)
          if (x is Map) x.cast<String, Object?>()
    ];
    matImprimer(ctx,
        titre: 'Bordereau de transmission',
        sousTitre: '${r['reference']}',
        cartouche: [
          ('Référence', '${r['reference']}'),
          ('Sens', admLibelleSens(r['sens'])),
          ('Date', admDateFR(r['date'])),
          ('Correspondant', '${r['correspondant'] ?? ''}'),
          ('Objet', lisible ? '${r['objet'] ?? ''}' : 'Pli confidentiel'),
          ('Confidentialité', admLibelleConfidentialite(admCourrierMedical(r) ? 'medical' : r['confidentialite'])),
          ('Service imputé', '${r['affecteA'] ?? '—'}'),
          ('Agent chargé', '${r['imputeA'] ?? '—'}'),
          ('Statut', admStatutCourrier(r).$1),
        ],
        blocs: [
          if (imputations.isEmpty)
            const BlocTexte('Aucune imputation consignée : le pli est transmis au service destinataire.', italique: true)
          else
            BlocTableau(TableauEtat(colonnes: [
              ColonneEtat(libelle: 'Date', valeur: (l) => matDateHeure(l['quand'])),
              ColonneEtat(libelle: 'Imputé par', valeur: (l) => l['par']),
              ColonneEtat(libelle: 'Service', valeur: (l) => l['service']),
              ColonneEtat(libelle: 'Agent', valeur: (l) => l['agent'] ?? '—'),
              ColonneEtat(libelle: 'Consigne', valeur: (l) => l['consigne'] ?? '—'),
            ], lignes: imputations)),
        ],
        signatures: const [Signature('L’Agent administratif'), Signature('Le Service destinataire', mention: 'Reçu le, signature')]);
  }

  /// La LETTRE D'ORIENTATION d'un courrier médical rattaché à un patient (secret médical : réservée à qui lit les plis confidentiels).
  void _lettreOrientation(BuildContext ctx, ContexteEcran c, Fiche r) {
    final refus = admRefusLettreOrientation(r);
    if (refus != null) {
      ToastsSigh.afficher(ctx, refus.motif, type: TypeToast.erreur, detail: refus.geste);
      return;
    }
    final p = matPatientDe(c.magasin, r['patientCode']);
    matImprimer(ctx,
        titre: 'Lettre d’orientation',
        sousTitre: '${r['patient'] ?? ''} — ${r['patientCode'] ?? ''}',
        cartouche: [
          ('Patient', p == null ? '${r['patient'] ?? ''}' : '${p['nom']} ${p['prenom']}'),
          ('Dossier', '${r['patientCode'] ?? ''}'),
          if (p != null && matVrai(p['dateNaissance'])) ('Né(e) le', admDateFR(p['dateNaissance'])),
          ('Adressé à', '${r['correspondant'] ?? ''}'),
          ('Courrier', '${r['reference']} du ${admDateFR(r['date'])}'),
        ],
        blocs: [
          BlocTexte('Objet : ${r['objet'] ?? ''}', gras: true),
          const BlocTexte('Cher Confrère, chère Consœur,'),
          BlocTexte(matVrai(r['observations'])
              ? '${r['observations']}'
              : 'Je vous adresse le patient ci-dessus pour avis et prise en charge. Les éléments du dossier utiles sont joints au présent courrier.'),
          const BlocTexte('Confraternellement.'),
        ],
        signatures: [Signature('Le Médecin', nom: matVrai(r['imputeA']) ? '${r['imputeA']}' : null)]);
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('courriers');
    // Un pli confidentiel ou médical se LIT par qui tient le registre (droit d'écrire) ; les autres en voient la ligne, objet masqué.
    final lireConfidentiel = c.droit.editer;
    Fiche fiche(BuildContext ctx, Fiche v, Fiche? e) {
      // E530 : à la modification la référence est GARDÉE (le formulaire ne la porte pas).
      v['reference'] = e?['reference'] ?? admReferenceCourrier(v['sens'], v['date'], col.toutes);
      // Vague 2 : le STATUT (reçu, en cours, traité) tient l'ancien champ `traitement` que les états lisent encore ; le lien au patient fait le courrier médical.
      // Le champ du formulaire garde son identifiant (`traitement`, valeurs d'origine) ; ses libellés sont ceux du statut, qui en découle.
      v['statutCourrier'] = switch ('${v['traitement'] ?? ''}') { 'traite' => 'traite', 'en_cours' => 'en_cours', _ => 'recu' };
      final p = matPatientDe(c.magasin, v['patientCode']);
      v['patient'] = p == null ? null : '${p['nom']} ${p['prenom']}';
      v['patientId'] = p?['id'];
      if (p != null) v['confidentialite'] = 'medical';
      return matSansNuls(v);
    }

    return CrudMat(
      collection: col,
      entite: 'courrier',
      entiteP: 'courriers',
      prefixeId: 'COU',
      triInitial: 'date',
      sensInitial: 'desc',
      taillePage: 15,
      colonnes: [
        ColonneTableau(cle: 'reference', libelle: 'N° d’ordre', sansCoupure: true, rendu: (_, r) => matRef(r['reference'])),
        ColonneTableau(
            cle: 'sens',
            libelle: 'Sens',
            texte: (r) => admLibelleSens(r['sens']),
            rendu: (_, r) => r['sens'] == 'arrivee' ? const BadgeSigh('Arrivée', ton: TonSigh.info) : const BadgeSigh('Départ', ton: TonSigh.succes)),
        ColonneTableau(cle: 'date', libelle: 'Date', sansCoupure: true, texte: (r) => admDateFR(r['date'])),
        const ColonneTableau(cle: 'correspondant', libelle: 'Correspondant'),
        ColonneTableau(cle: 'objet', libelle: 'Objet', texte: (r) => admCourrierLisible(r, peutLireConfidentiel: lireConfidentiel) ? '${r['objet'] ?? ''}' : 'Pli confidentiel'),
        ColonneTableau(cle: 'nature', libelle: 'Nature', rendu: (_, r) => BadgeSigh('${r['nature'] ?? ''}', ton: TonSigh.neutre)),
        ColonneTableau(
            cle: 'confidentialite',
            libelle: 'Confidentialité',
            texte: (r) => admLibelleConfidentialite(admCourrierMedical(r) ? 'medical' : r['confidentialite']),
            rendu: (_, r) {
              final code = admCourrierMedical(r) ? 'medical' : '${r['confidentialite'] ?? 'ordinaire'}';
              return BadgeSigh(admLibelleConfidentialite(code), ton: code == 'ordinaire' ? TonSigh.neutre : TonSigh.danger);
            }),
        const ColonneTableau(cle: 'affecteA', libelle: 'Affecté à'),
        ColonneTableau(
            cle: 'traitement',
            libelle: 'Statut',
            texte: (r) => admStatutCourrier(r).$1,
            rendu: (_, r) {
              final t = admStatutCourrier(r);
              return BadgeSigh(t.$1, ton: matTon(t.$2));
            }),
        // « Numérisé » est DÉRIVÉ de la présence d'un fichier (jamais saisi) : un scan déposé, ou « À scanner ». Le texte indexé ou non se dit sur la ligne.
        ColonneTableau(
            cle: 'scan',
            libelle: 'Numérisé',
            texte: (r) => docNumerise(r) ? 'Oui — ${ServiceFichiers.de(c.magasin).libelleIndexation(r)}' : 'À scanner',
            valeur: (r) => docNumerise(r) ? 1 : 0,
            rendu: (_, r) => docNumerise(r)
                ? Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    const BadgeSigh('Oui', ton: TonSigh.succes),
                    Text(ServiceFichiers.de(c.magasin).libelleIndexation(r), style: const TextStyle(color: JetonsShell.slate500, fontSize: 10, height: 15 / 10)),
                  ])
                : const BadgeSigh('À scanner', ton: TonSigh.attention)),
      ],
      champs: (m) => [
        const ChampDef(nom: 'sens', libelle: 'Sens', type: TypeChamp.select, requis: true, options: [OptionChamp('arrivee', 'Courrier arrivée'), OptionChamp('depart', 'Courrier départ')]),
        const ChampDef(nom: 'date', libelle: 'Date', type: TypeChamp.date, requis: true),
        const ChampDef(nom: 'correspondant', libelle: 'Correspondant', requis: true, col: ColChamp.plein),
        const ChampDef(nom: 'objet', libelle: 'Objet', requis: true, col: ColChamp.plein),
        ChampDef(nom: 'nature', libelle: 'Nature', type: TypeChamp.select, requis: true, options: admOptions(admNaturesCourrier)),
        ChampDef(nom: 'affecteA', libelle: 'Service destinataire', type: TypeChamp.select, requis: optionsServices().isNotEmpty, aide: optionsServices().isEmpty ? 'Aucun service n’est encore défini à l’Organisation : le courrier s’enregistre sans destinataire.' : null, options: optionsServices()),
        const ChampDef(nom: 'traitement', libelle: 'Statut', type: TypeChamp.select, requis: true, options: [
          OptionChamp('en_attente', 'Reçu'),
          OptionChamp('en_cours', 'En cours'),
          OptionChamp('traite', 'Traité'),
        ]),
        ChampDef(nom: 'confidentialite', libelle: 'Confidentialité', type: TypeChamp.select, requis: true, options: [for (final x in admConfidentialites) OptionChamp(x.$1, x.$2)]),
        ChampDef(
            nom: 'patientCode',
            libelle: 'Patient concerné (courrier médical)',
            type: TypeChamp.select,
            col: ColChamp.plein,
            aide: 'Un courrier rattaché à un patient est médical : il rejoint le secret médical et permet la lettre d’orientation.',
            options: matOptionsPatients(m)),
        const ChampDef(nom: 'accuseReception', libelle: 'Accusé de réception', type: TypeChamp.case_),
        const ChampDef(nom: 'observations', libelle: 'Observations', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein),
      ],
      valeursInitiales: () => {'date': iso(c.aujourdhui), 'sens': 'arrivee', 'traitement': 'en_attente', 'confidentialite': 'ordinaire', 'nature': 'Lettre'},
      valeursEdition: (f) => {for (final e in f.entries) e.key: e.value is num ? '${e.value}' : e.value, 'traitement': admTraitementDuStatut(admStatutCourrierCode(f)), 'confidentialite': f['confidentialite'] ?? 'ordinaire'},
      refuserFiche: (v, e) => e != null && admStatutCourrierCode(e) == 'archive' ? 'Ce courrier est archivé : son registre est clos. Enregistrer un nouveau courrier si l’affaire reprend.' : null,
      transformer: (ctx, v) => fiche(ctx, v, null),
      transformerExistante: fiche,
      referenceToast: (f) => '${f['reference'] ?? ''}',
      plageChamp: 'date',
      rechercheExtra: (r) => ServiceFichiers.de(c.magasin).texteDe(r, famille: docFamilleCourrier),
      actionsSup: (ctx, r) => [
        if (c.droit.editer && admStatutCourrierCode(r) != 'archive') BoutonIcone(icone: LucideIcons.forward, libelle: 'Imputer', onPressed: () => _imputer(ctx, c, col, r)),
        if (c.droit.editer && admStatutCourrierCode(r) == 'en_cours' || c.droit.editer && admStatutCourrierCode(r) == 'recu')
          BoutonIcone(icone: LucideIcons.circleCheck, libelle: 'Marquer traité', onPressed: () => _statut(ctx, c, col, r, 'traite')),
        if (c.droit.editer && admStatutCourrierCode(r) == 'traite') BoutonIcone(icone: LucideIcons.archive, libelle: 'Classer aux archives', onPressed: () => _statut(ctx, c, col, r, 'archive')),
        BoutonIcone(icone: LucideIcons.fileOutput, libelle: 'Bordereau de transmission', onPressed: () => _bordereau(ctx, c, r)),
        if (admRefusLettreOrientation(r) == null && lireConfidentiel)
          BoutonIcone(icone: LucideIcons.stethoscope, libelle: 'Lettre d’orientation', onPressed: () => _lettreOrientation(ctx, c, r)),
        if (admCourrierLisible(r, peutLireConfidentiel: lireConfidentiel))
        BoutonIcone(
            icone: LucideIcons.scanLine,
            libelle: docNumerise(r) ? 'Voir le scan' : (c.droit.editer ? 'Déposer un scan' : 'Scan du courrier'),
            onPressed: () => afficherTiroir<void>(ctx,
                titre: 'Scan du courrier',
                sousTitre: '${r['reference']} — ${r['objet'] ?? ''}',
                largeurMax: 768,
                corps: PanneauScan(famille: docFamilleCourrier, ficheId: r['id'], peutDeposer: c.droit.editer, peutRetirer: c.droit.annuler)))
      ],
      detailSup: (ctx, r) => !admCourrierLisible(r, peutLireConfidentiel: lireConfidentiel)
          ? const NoteSigh('Pli confidentiel : le scan et l’objet se lisent par qui tient le registre du courrier.', ton: TonSigh.attention)
          : PanneauScan(famille: docFamilleCourrier, ficheId: r['id'], peutDeposer: c.droit.editer, peutRetirer: c.droit.annuler),
      filtres: [
        FiltreTableau(
            nom: 'scan',
            libelle: 'Numérisation',
            options: const [OptionChamp('oui', 'Numérisé'), OptionChamp('non', 'À scanner'), OptionChamp('nonindexe', 'Texte non indexé')],
            correspond: (r, v) => switch (v) { 'oui' => docNumerise(r), 'non' => !docNumerise(r), _ => ServiceFichiers.de(c.magasin).sansTexte(r) }),
        const FiltreTableau(nom: 'sens', libelle: 'Sens', options: [OptionChamp('arrivee', 'Arrivée'), OptionChamp('depart', 'Départ')]),
        const FiltreTableau(nom: 'traitement', libelle: 'Traitement', options: [
          OptionChamp('traite', 'Traité'),
          OptionChamp('en_cours', 'En cours'),
          OptionChamp('en_attente', 'En attente'),
        ]),
        filtreService(nom: 'affecteA'),
      ],
      kpis: (ctx, rows) => [for (final k in admKpisCourriers(rows)) admKpi(k)],
      etat: (ctx, r) => matImprimer(ctx,
          titre: 'Fiche de courrier',
          sousTitre: '${r['reference']}',
          cartouche: [
            ('Référence', '${r['reference']}'),
            ('Sens', admLibelleSens(r['sens'])),
            ('Date', admDateFR(r['date'])),
            ('Correspondant', '${r['correspondant'] ?? ''}'),
            ('Nature', '${r['nature'] ?? ''}'),
            ('Service destinataire', '${r['affecteA'] ?? ''}'),
          ],
          blocs: [
            matBlocRubriques([
              ('Objet', '${r['objet'] ?? ''}'),
              ('État du traitement', admTraitementCourrier(r['traitement']).$1),
              ('Accusé de réception', matOuiNon(r['accuseReception'])),
              ('Document numérisé', docNumerise(r) ? 'Oui' : 'Non'),
              if (docNumerise(r)) ('Fichier (nom normalisé)', '${docScan(r)!['nomNormalise']}'),
              if (docNumerise(r)) ('Empreinte SHA-256 (8 premiers caractères)', docEmpreinteAbregee('${docScan(r)!['sha256']}')),
              ('Observations', matVrai(r['observations']) ? '${r['observations']}' : '—'),
            ]),
          ],
          signatures: const [Signature('L’Agent administratif'), _signDa]),
    );
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// m13-reunions
// ---------------------------------------------------------------------------------------------------------------------------------------------

class EcranReunions extends StatelessWidget with EcranMaquette {
  const EcranReunions({super.key});

  /// Le PLAN D'ACTIONS décidé en séance (vague 2) : une action, un responsable lu au personnel, une échéance, un état ; tenu sur la fiche de la réunion.
  void _ajouterAction(BuildContext ctx, ContexteEcran c, CollectionMagasin col, Fiche r) {
    final ctl = ControleurFormulaire([
      const ChampDef(nom: 'action', libelle: 'Action décidée', requis: true, col: ColChamp.plein),
      ChampDef(nom: 'responsable', libelle: 'Responsable', type: TypeChamp.select, requis: true, options: admOptionsAgents(c.magasin)),
      const ChampDef(nom: 'echeance', libelle: 'Échéance', type: TypeChamp.date),
    ]);
    afficherModale<void>(ctx,
        titre: 'Plan d’actions — ${r['reference']}',
        taille: TailleModale.sm,
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  libelle: 'Ajouter',
                  icone: LucideIcons.plus,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    final plan = [...admPlanActions(r), {...v, 'etat': 'a_faire', 'id': 'ACT${admPlanActions(r).length + 1}'}];
                    final annuler = col.mettreAJour(r['id'], {'planActions': plan});
                    fermer();
                    ToastsSigh.afficher(ctx, 'Action ajoutée au plan.', type: TypeToast.succes, detail: '${v['action']}', annuler: annuler);
                  }),
            ]);
  }

  Widget _planActions(BuildContext ctx, ContexteEcran c, CollectionMagasin col, Fiche r) {
    final plan = admPlanActions(r);
    final participants = admParticipants(r);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (participants.isNotEmpty) ...[
        Text('Participants (${participants.length})', style: const TextStyle(color: JetonsShell.slate900, fontSize: 14, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text(participants.join(', '), style: const TextStyle(color: JetonsShell.slate600, fontSize: 14, height: 20 / 14)),
        const SizedBox(height: 16),
      ],
      const Text('Plan d’actions', style: TextStyle(color: JetonsShell.slate900, fontSize: 14, fontWeight: FontWeight.w600)),
      const SizedBox(height: 4),
      MiniTableauSigh(vide: 'Aucune action décidée.', colonnes: [
        ColonneMini('Action', (x) => '${x['action']}'),
        ColonneMini('Responsable', (x) => '${x['responsable'] ?? '—'}'),
        ColonneMini('Échéance', (x) => matVrai(x['echeance']) ? admDateFR(x['echeance']) : '—'),
        ColonneMini('État', (x) => admEtatsAction['${x['etat']}']?.$1 ?? 'À faire', rendu: (x) {
          final e = admEtatsAction['${x['etat']}'] ?? admEtatsAction['a_faire']!;
          final retard = admActionEnRetard(x, c.aujourdhui);
          final badge = BadgeSigh(retard ? '${e.$1} — en retard' : e.$1, ton: retard ? TonSigh.danger : matTon(e.$2));
          if (!c.droit.editer || x['etat'] == 'faite') return badge;
          return Row(mainAxisSize: MainAxisSize.min, children: [
            badge,
            BoutonIcone(
                icone: LucideIcons.check,
                libelle: x['etat'] == 'en_cours' ? 'Marquer faite' : 'Marquer en cours',
                onPressed: () {
                  final suivant = x['etat'] == 'en_cours' ? 'faite' : 'en_cours';
                  col.mettreAJour(r['id'], {
                    'planActions': [for (final a in plan) a['id'] == x['id'] ? {...a, 'etat': suivant} : a]
                  });
                }),
          ]);
        }),
      ], lignes: plan),
    ]);
  }
  @override
  String get titre => 'Réunions';
  @override
  String get description => 'Planification des réunions, convocations, ordres du jour et comptes rendus.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('reunions');
    Fiche fiche(BuildContext ctx, Fiche v, Fiche? e) {
      // E531 : série du registre (archivés compris), gardée à la modification.
      v['reference'] = e?['reference'] ?? numeroSuivant('adm.reunions', date: v['date'], existants: col.toutes);
      // Vague 2 : la liste NOMINATIVE des participants (personnel) fait le nombre ; sans liste, le nombre saisi reste.
      final noms = v['participantsNoms'] is List ? [for (final x in v['participantsNoms'] as List) '$x'] : <String>[];
      v['participantsNoms'] = noms.isEmpty ? null : noms;
      v['participants'] = noms.isNotEmpty ? noms.length : admNombre(v['participants']);
      v['heure'] = admHeure(v['heure']);
      if (e != null && e['planActions'] != null) v['planActions'] = e['planActions'];
      return matSansNuls(v);
    }

    return CrudMat(
      collection: col,
      entite: 'réunion',
      entiteP: 'réunions',
      prefixeId: 'REU',
      triInitial: 'date',
      sensInitial: 'desc',
      taillePage: 12,
      colonnes: [
        ColonneTableau(cle: 'reference', libelle: 'N°', sansCoupure: true, rendu: (_, r) => matRef(r['reference'])),
        ColonneTableau(cle: 'date', libelle: 'Date', sansCoupure: true, texte: (r) => admDateFR(r['date'])),
        const ColonneTableau(cle: 'heure', libelle: 'Heure', sansCoupure: true),
        ColonneTableau(cle: 'type', libelle: 'Type', rendu: (_, r) => BadgeSigh('${r['type'] ?? ''}', ton: TonSigh.navy)),
        const ColonneTableau(cle: 'lieu', libelle: 'Lieu'),
        const ColonneTableau(cle: 'president', libelle: 'Présidée par'),
        ColonneTableau(cle: 'participants', libelle: 'Participants', droite: true, valeur: (r) => r['participants'], texte: (r) => matTexteNombre(r['participants'])),
        ColonneTableau(
            cle: 'statutReunion',
            libelle: 'Statut',
            triable: false,
            valeur: (r) => admReunionAVenir(r, c.aujourdhui) ? 'À venir' : 'Tenue',
            texte: (r) => admReunionAVenir(r, c.aujourdhui) ? 'À venir' : 'Tenue',
            rendu: (_, r) => admReunionAVenir(r, c.aujourdhui) ? const BadgeSigh('À venir', ton: TonSigh.info) : const BadgeSigh('Tenue', ton: TonSigh.succes)),
        ColonneTableau(
            cle: 'compteRendu',
            libelle: 'Compte rendu',
            texte: (r) => matVrai(r['compteRendu']) ? 'Rédigé' : 'À rédiger',
            rendu: (_, r) => matVrai(r['compteRendu']) ? const BadgeSigh('Rédigé', ton: TonSigh.succes) : const BadgeSigh('À rédiger', ton: TonSigh.attention)),
      ],
      champs: (m) => [
        ChampDef(nom: 'type', libelle: 'Type de réunion', type: TypeChamp.select, requis: true, options: admOptions(admTypesReunion)),
        const ChampDef(nom: 'date', libelle: 'Date', type: TypeChamp.date, requis: true),
        admChampHeure('heure', 'Heure'),
        ChampDef(nom: 'lieu', libelle: 'Lieu', type: TypeChamp.select, options: admOptions(admLieuxReunion)),
        ChampDef(nom: 'president', libelle: 'Présidée par', type: TypeChamp.select, requis: true, options: admOptionsAgents(m)),
        ChampDef(nom: 'participantsNoms', libelle: 'Participants (personnel)', type: TypeChamp.multiselect, col: ColChamp.plein, options: admOptionsAgents(m)),
        const ChampDef(nom: 'participants', libelle: 'Nombre de participants (sans liste nominative)', type: TypeChamp.nombre),
        const ChampDef(nom: 'ordreDuJour', libelle: 'Ordre du jour', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 3, requis: true, col: ColChamp.plein),
        const ChampDef(nom: 'compteRendu', libelle: 'Compte rendu rédigé', type: TypeChamp.case_),
        const ChampDef(nom: 'resolutions', libelle: 'Résolutions adoptées', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 3, col: ColChamp.plein),
      ],
      valeursInitiales: () => {'date': iso(c.aujourdhui), 'heure': '09:00', 'lieu': 'Salle de réunion', 'participants': '8'},
      transformer: (ctx, v) => fiche(ctx, v, null),
      transformerExistante: fiche,
      referenceToast: (f) => '${f['reference'] ?? ''}',
      filtres: [FiltreTableau(nom: 'type', libelle: 'Type', options: admOptions(admTypesReunion))],
      actionsSup: (ctx, r) => [
        if (c.droit.editer) BoutonIcone(icone: LucideIcons.listPlus, libelle: 'Ajouter une action au plan', onPressed: () => _ajouterAction(ctx, c, col, r)),
      ],
      detailSup: (ctx, r) => _planActions(ctx, c, col, r),
      kpis: (ctx, rows) => [for (final k in admKpisReunions(rows, c.aujourdhui)) admKpi(k)],
      etat: (ctx, r) {
        final futur = admReunionAVenir(r, c.aujourdhui);
        matImprimer(ctx,
            titre: futur ? 'Convocation à une réunion' : 'Compte rendu de réunion',
            sousTitre: '${r['type']} — ${admDateFR(r['date'])}',
            cartouche: [
              ('Référence', '${r['reference']}'),
              ('Type', '${r['type']}'),
              ('Date', admDateFR(r['date'])),
              ('Heure', '${r['heure'] ?? ''}'),
              ('Lieu', '${r['lieu'] ?? ''}'),
              ('Présidée par', '${r['president'] ?? ''}'),
            ],
            blocs: [
              const BlocTexte('Ordre du jour', gras: true),
              // Le procès-verbal est un document rédigé (éditeur riche, 25/11/2026) : imprimé avec sa mise en forme, sinon son texte brut.
              blocTexteOuRiche(r, 'ordreDuJour', vide: ''),
              if (futur)
                const BlocTexte('Les personnes concernées sont priées de bien vouloir prendre toutes dispositions utiles pour prendre part à cette réunion.')
              else ...[
                const BlocTexte('Résolutions adoptées', gras: true),
                blocTexteOuRiche(r, 'resolutions', vide: 'Aucune résolution consignée.'),
                BlocTexte('Nombre de participants : ${matTexteNombre(r['participants'])}'),
                if (admParticipants(r).isNotEmpty) BlocTexte('Participants : ${admParticipants(r).join(', ')}.'),
                if (admPlanActions(r).isNotEmpty) ...[
                  const BlocTexte('Plan d’actions', gras: true),
                  BlocTableau(TableauEtat(colonnes: [
                    ColonneEtat(libelle: 'Action', valeur: (l) => l['action']),
                    ColonneEtat(libelle: 'Responsable', valeur: (l) => l['responsable'] ?? '—'),
                    ColonneEtat(libelle: 'Échéance', valeur: (l) => matVrai(l['echeance']) ? admDateFR(l['echeance']) : '—'),
                    ColonneEtat(libelle: 'État', valeur: (l) => admEtatsAction['${l['etat']}']?.$1 ?? 'À faire'),
                  ], lignes: admPlanActions(r))),
                ],
              ],
            ],
            signatures: futur ? const [_signDa] : [const Signature('Le Secrétaire de séance'), Signature('Le Président de séance', nom: '${r['president'] ?? ''}')]);
      },
    );
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// m13-ambulance
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les MISSIONS d'ambulance (vague 2, Direction, 06/12/2026) : type de course, véhicule du répertoire, équipage lu au personnel, compteurs au départ et au retour,
/// clôture, puis FACTURATION par le moteur unique de la caisse au tarif EN VIGUEUR (forfait + kilomètres, paramètres versionnés par date) — plus aucun montant
/// saisi — ou imputation au personnel (soins du personnel : gratuits, hors comptabilité, traçables). La disponibilité du véhicule suit la mission.
class EcranAmbulance extends StatelessWidget with EcranMaquette {
  const EcranAmbulance({super.key});
  @override
  String get titre => 'Interventions ambulance';
  @override
  String get description => 'Registre des sorties d’ambulance : transports sanitaires, urgences et évacuations.';
  @override
  String get regle =>
      'Le montant d’une mission n’est jamais saisi : à la clôture, le kilométrage (compteur au retour moins compteur au départ) et le tarif en vigueur (forfait + prix au kilomètre, paramètres « à valider ») donnent la facture, émise par la caisse. Une mission d’un agent s’impute au personnel. Le véhicule passe « en course » au départ et redevient disponible à la clôture.';

  static ({int forfait, int parKm}) _tarif(Magasin m, Fiche a, DateTime auj) =>
      tarifAmbulanceA(m.collection(parCollectionParametres).toutes, '${a['dateHeure'] ?? ''}'.length >= 10 ? '${a['dateHeure']}'.substring(0, 10) : iso(auj));

  static void _majVehicule(Magasin m, Object? vehiculeId, String etat) {
    final d = admDisponibiliteParMission(etat);
    if (d == null || vehiculeId == null || '$vehiculeId'.isEmpty) return;
    final v = m.collection('ambulances').parId(vehiculeId);
    if (v != null && v['disponibilite'] != d) m.collection('ambulances').mettreAJour(vehiculeId, {'disponibilite': d});
  }

  static String _facturation(Fiche a) => '${a['imputation'] ?? ''}' == 'personnel'
      ? 'Imputée au personnel'
      : ('${a['factureNumero'] ?? ''}'.isNotEmpty ? 'Facturée ${a['factureNumero']}' : (matVrai(a['facture']) ? 'Facturée' : 'À facturer'));

  void _cloturer(BuildContext ctx, ContexteEcran c, CollectionMagasin col, Fiche a) {
    final ctl = ControleurFormulaire([
      const ChampDef(nom: 'kmDepart', libelle: 'Compteur au départ (km)', type: TypeChamp.nombre, requis: true),
      const ChampDef(nom: 'kmRetour', libelle: 'Compteur au retour (km)', type: TypeChamp.nombre, requis: true),
      // DOCUMENT MIS EN FORME (Direction, 08/12/2026) : le compte rendu de mission passe à l'éditeur riche rétro-compatible (texte brut sous `compteRendu`, Delta sous `compteRenduRiche`).
      const ChampDef(nom: 'compteRendu', libelle: 'Compte rendu de mission', type: TypeChamp.texteRiche, stockageTexte: true, lignes: 6, col: ColChamp.plein),
    ], {
      'kmDepart': a['kmDepart'] == null ? null : '${a['kmDepart']}',
      'kmRetour': a['kmRetour'] == null ? null : '${a['kmRetour']}',
      'compteRendu': a['compteRendu'],
      'compteRenduRiche': a['compteRenduRiche'],
    });
    afficherModale<void>(ctx,
        titre: 'Clôturer la mission ${a['reference']}',
        sousTitre: 'Les deux relevés du compteur donnent le kilométrage facturé.',
        taille: TailleModale.md,
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  libelle: 'Clôturer',
                  icone: LucideIcons.flagTriangleRight,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    final refus = admRefusCompteurs(v['kmDepart'], v['kmRetour'], cloture: true);
                    if (refus != null) {
                      ToastsSigh.afficher(ctx, refus.motif, type: TypeToast.erreur, detail: refus.geste);
                      return;
                    }
                    final d = admNombre(v['kmDepart'])!, r = admNombre(v['kmRetour'])!;
                    final annuler = col.mettreAJour(a['id'], {
                      'kmDepart': d,
                      'kmRetour': r,
                      'kilometrage': r - d,
                      'etat': 'terminee',
                      'clotureLe': c.aujourdhui.toIso8601String(),
                      'cloturePar': acteur(c).nom,
                      if ('${v['compteRendu'] ?? ''}'.trim().isNotEmpty) ...{'compteRendu': '${v['compteRendu']}'.trim(), 'compteRenduRiche': v['compteRenduRiche']},
                    });
                    _majVehicule(c.magasin, a['vehiculeId'], 'terminee');
                    fermer();
                    ToastsSigh.afficher(ctx, 'Mission clôturée.', type: TypeToast.succes, detail: '${a['reference']} — ${matTexteNombre(r - d)} km', annuler: annuler);
                  }),
            ]);
  }

  void _facturer(BuildContext ctx, ContexteEcran c, CollectionMagasin col, Fiche a) {
    final refus = admRefusFacturationMission(a);
    if (refus != null) {
      ToastsSigh.afficher(ctx, refus.motif, type: TypeToast.erreur, detail: refus.geste);
      return;
    }
    final patient = matPatientDe(c.magasin, a['patientCode']) ?? c.magasin.collection('patients').parId(a['patientId']);
    if (patient == null) {
      ToastsSigh.afficher(ctx, 'Le dossier du patient de la mission est introuvable.', type: TypeToast.erreur, detail: 'Vérifier le patient de la mission.');
      return;
    }
    final km = admKmParcourus(a)!;
    final t = _tarif(c.magasin, a, c.aujourdhui);
    final prix = admTarifMission(km, forfait: t.forfait, parKm: t.parKm);
    try {
      final lignes = [
        ligneSaisie(nature: 'acte', designation: 'Transport en ambulance — forfait (${a['motif'] ?? 'course'})', quantite: 1, prixUnitaire: prix.forfait),
        if (km > 0) ligneSaisie(nature: 'acte', designation: 'Transport en ambulance — kilomètres parcourus', quantite: km, prixUnitaire: prix.parKm),
      ];
      final em = emettrePiece(c, patient, lignes, 'Ambulance', complement: {'missionAmbulanceId': a['id'], 'missionAmbulance': a['reference']});
      final f = em.factures.firstOrNull;
      final annulerMaj = col.mettreAJour(a['id'], {
        'facture': true,
        'factureId': f?['id'],
        'factureNumero': f?['numero'],
        'tarif': _entier(prix.total),
        'tarifForfait': prix.forfait,
        'tarifParKm': prix.parKm,
        'factureLe': c.aujourdhui.toIso8601String(),
      });
      ToastsSigh.afficher(ctx, 'Mission facturée : la pièce attend son règlement à la caisse.',
          type: TypeToast.succes,
          detail: '${f?['numero'] ?? ''} — ${money(prix.total)} (forfait ${money(prix.forfait)} + ${matTexteNombre(km)} km × ${money(prix.parKm)})',
          annuler: () {
            annulerMaj();
            em.annuler();
          });
    } on RefusEmission catch (e) {
      ToastsSigh.afficher(ctx, e.motif, type: TypeToast.erreur, detail: e.geste);
    }
  }

  void _imputerPersonnel(BuildContext ctx, ContexteEcran c, CollectionMagasin col, Fiche a) {
    if (a['etat'] != 'terminee' || matVrai(a['facture']) || '${a['imputation'] ?? ''}' == 'personnel') {
      final r = admRefusFacturationMission(a);
      ToastsSigh.afficher(ctx, r?.motif ?? 'Mission non imputable.', type: TypeToast.erreur, detail: r?.geste);
      return;
    }
    final ctl = ControleurFormulaire([
      ChampDef(nom: 'agentImpute', libelle: 'Agent transporté', type: TypeChamp.select, requis: true, col: ColChamp.plein, options: admOptionsAgents(c.magasin)),
      const ChampDef(nom: 'motifImputation', libelle: 'Motif', requis: true, col: ColChamp.plein),
    ]);
    afficherModale<void>(ctx,
        titre: 'Imputer la mission au personnel',
        sousTitre: 'Soins du personnel : gratuits, hors comptabilité, traçables (état des soins du personnel).',
        taille: TailleModale.sm,
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  libelle: 'Imputer',
                  icone: LucideIcons.userCheck,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    final km = admKmParcourus(a) ?? 0;
                    final t = _tarif(c.magasin, a, c.aujourdhui);
                    final annuler = col.mettreAJour(a['id'], {
                      'imputation': 'personnel',
                      'agentImpute': v['agentImpute'],
                      'motifImputation': v['motifImputation'],
                      // La VALEUR AU TARIF reste traçable (jamais imputée en comptabilité).
                      'valeurAuTarif': _entier(admTarifMission(km, forfait: t.forfait, parKm: t.parKm).total),
                      'imputeLe': c.aujourdhui.toIso8601String(),
                      'imputePar': acteur(c).nom,
                    });
                    fermer();
                    ToastsSigh.afficher(ctx, 'Mission imputée au personnel.', type: TypeToast.succes, detail: '${v['agentImpute']}', annuler: annuler);
                  }),
            ]);
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('ambulance');
    final vehicules = c.magasin.collection('ambulances');
    Fiche fiche(BuildContext ctx, Fiche v, Fiche? e) {
      matRecomposerDateHeure(v, 'dateHeure');
      final p = matPatientDe(c.magasin, v['patientCode']);
      if (p != null) {
        v['patientId'] = p['id'];
        v['patient'] = '${p['nom']} ${p['prenom']}';
      }
      final ve = vehicules.parId(v['vehiculeId']);
      v['vehicule'] = ve?['libelle'];
      v['kmDepart'] = admNombre(v['kmDepart']);
      v['kmRetour'] = admNombre(v['kmRetour']);
      v['kilometrage'] = admKmParcourus(v);
      // Plus aucun montant saisi (vague 2) : le montant naît à la facturation, au tarif en vigueur.
      v.remove('tarif');
      v.remove('facture');
      // E534 : série du registre (archivés compris), gardée à la modification.
      v['reference'] = e?['reference'] ?? numeroSuivant('adm.ambulance', date: v['dateHeure'], existants: col.toutes);
      _majVehicule(c.magasin, v['vehiculeId'], '${v['etat']}');
      return matSansNuls(v);
    }

    return CrudMat(
      collection: col,
      entite: 'intervention',
      entiteP: 'interventions',
      prefixeId: 'AMB',
      triInitial: 'dateHeure',
      sensInitial: 'desc',
      taillePage: 15,
      colonnes: [
        ColonneTableau(cle: 'reference', libelle: 'N°', sansCoupure: true, rendu: (_, r) => matRef(r['reference'])),
        ColonneTableau(cle: 'dateHeure', libelle: 'Date et heure', sansCoupure: true, valeur: (r) => matMs(r['dateHeure']), texte: (r) => matDateHeure(r['dateHeure'])),
        ColonneTableau(
            cle: 'patient',
            libelle: 'Patient',
            texte: (r) => '${r['patient'] ?? ''} ${r['patientCode'] ?? ''}',
            rendu: (_, r) => matCelPatient('${r['patient'] ?? ''}', '${r['patientCode'] ?? ''}')),
        ColonneTableau(cle: 'motif', libelle: 'Motif', rendu: (_, r) => BadgeSigh('${r['motif'] ?? ''}', ton: admEstUrgente(r) ? TonSigh.danger : TonSigh.navy)),
        const ColonneTableau(cle: 'destination', libelle: 'Destination'),
        ColonneTableau(cle: 'vehicule', libelle: 'Véhicule', texte: (r) => matVrai(r['vehicule']) ? '${r['vehicule']}' : '—'),
        ColonneTableau(cle: 'kilometrage', libelle: 'Km', droite: true, valeur: (r) => admKmParcourus(r), texte: (r) => matTexteNombre(admKmParcourus(r))),
        const ColonneTableau(cle: 'chauffeur', libelle: 'Chauffeur'),
        const ColonneTableau(cle: 'accompagnant', libelle: 'Accompagnant'),
        ColonneTableau(cle: 'tarif', libelle: 'Montant', droite: true, texte: (r) => r['tarif'] == null ? '—' : money(r['tarif'], avecDevise: false)),
        ColonneTableau(
            cle: 'etat',
            libelle: 'État',
            texte: (r) => admEtatsIntervention['${r['etat']}']?.$1 ?? '—',
            rendu: (_, r) {
              final x = admEtatsIntervention['${r['etat']}'] ?? ('—', 'neutral');
              return BadgeSigh(x.$1, ton: matTon(x.$2));
            }),
        ColonneTableau(
            cle: 'facture',
            libelle: 'Facturation',
            texte: _facturation,
            rendu: (_, r) {
              final t = _facturation(r);
              return BadgeSigh(t, ton: t == 'À facturer' ? TonSigh.attention : (t == 'Imputée au personnel' ? TonSigh.info : TonSigh.succes));
            }),
      ],
      champs: (m) {
        final agents = admOptionsAgents(m);
        return [
          ChampDef(nom: 'patientCode', libelle: 'Patient', type: TypeChamp.select, requis: true, col: ColChamp.plein, options: matOptionsPatients(m)),
          ...matChampsDateHeure('dateHeure', 'Date et heure'),
          ChampDef(nom: 'motif', libelle: 'Type de course', type: TypeChamp.select, requis: true, options: admOptions(admMotifsIntervention)),
          const ChampDef(nom: 'destination', libelle: 'Destination', requis: true, col: ColChamp.demi),
          ChampDef(
              nom: 'vehiculeId',
              libelle: 'Véhicule',
              type: TypeChamp.select,
              aide: m.collection('ambulances').actives.isEmpty ? 'Aucun véhicule au répertoire des ambulances : la mission s’enregistre sans véhicule.' : null,
              options: [
                for (final x in admOrdreAppelRapide(m.collection('ambulances').actives))
                  OptionChamp('${x['id']}', '${x['libelle']} — ${admDisponibilite(x['disponibilite']).libelle}')
              ]),
          const ChampDef(nom: 'etat', libelle: 'État de la mission', type: TypeChamp.select, requis: true, aide: 'La clôture se fait par « Clôturer la mission », avec les deux compteurs.', options: [
            OptionChamp('demandee', 'Demandée'),
            OptionChamp('en_cours', 'En cours'),
            OptionChamp('terminee', 'Terminée'),
          ]),
          ChampDef(nom: 'chauffeur', libelle: 'Chauffeur', type: TypeChamp.select, options: agents),
          ChampDef(nom: 'accompagnant', libelle: 'Accompagnant médical', type: TypeChamp.select, options: agents),
          const ChampDef(nom: 'kmDepart', libelle: 'Compteur au départ (km)', type: TypeChamp.nombre),
          const ChampDef(nom: 'observations', libelle: 'Observations', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein),
        ];
      },
      valeursInitiales: () => {
        // Le chauffeur par défaut se LIT au personnel (le poste « chauffeur ») ; sans titulaire, le champ reste à choisir.
        ...() {
          final ch = c.magasin.collection('personnel').actives.where((e) => '${e['poste']}'.toLowerCase().contains('chauffeur')).firstOrNull;
          return ch == null ? const <String, Object?>{} : {'chauffeur': '${ch['nomComplet']}'};
        }(),
        'etat': 'demandee',
      },
      valeursEdition: (f) => matValeursEdition(f, ['dateHeure']),
      refuserFiche: (v, e) {
        if (e != null && _facturation(e) != 'À facturer') return 'Une mission facturée ou imputée au personnel ne se modifie plus : la pièce émise fait foi.';
        if (v['etat'] == 'terminee' && e?['etat'] != 'terminee') return 'La clôture se fait par « Clôturer la mission », avec les compteurs au départ et au retour.';
        final r = admRefusCompteurs(v['kmDepart'], null) ?? admRefusVehicule(vehicules.parId(v['vehiculeId']), col.actives, missionId: e?['id']);
        return r == null ? null : '${r.motif} ${r.geste}';
      },
      transformer: (ctx, v) => fiche(ctx, v, null),
      transformerExistante: fiche,
      referenceToast: (f) => '${f['reference'] ?? ''}',
      actionsSup: (ctx, a) => [
        if (c.droit.editer && a['etat'] != 'terminee')
          BoutonIcone(icone: LucideIcons.flagTriangleRight, libelle: 'Clôturer la mission', onPressed: () => _cloturer(ctx, c, col, a)),
        if (c.droit.editer && a['etat'] == 'terminee' && _facturation(a) == 'À facturer') ...[
          BoutonIcone(icone: LucideIcons.receipt, libelle: 'Facturer à la caisse', onPressed: () => _facturer(ctx, c, col, a)),
          BoutonIcone(icone: LucideIcons.userCheck, libelle: 'Imputer au personnel', onPressed: () => _imputerPersonnel(ctx, c, col, a)),
        ],
      ],
      filtres: [
        const FiltreTableau(nom: 'etat', libelle: 'État', options: [OptionChamp('demandee', 'Demandée'), OptionChamp('en_cours', 'En cours'), OptionChamp('terminee', 'Terminée')]),
        FiltreTableau(nom: 'motif', libelle: 'Type de course', options: admOptions(admMotifsIntervention)),
        FiltreTableau(
            nom: 'facture',
            libelle: 'Facturation',
            options: const [OptionChamp('oui', 'Facturées'), OptionChamp('non', 'À facturer'), OptionChamp('personnel', 'Imputées au personnel')],
            correspond: (a, v) => switch (v) {
                  'oui' => _facturation(a).startsWith('Facturée'),
                  'personnel' => _facturation(a) == 'Imputée au personnel',
                  _ => _facturation(a) == 'À facturer',
                }),
      ],
      kpis: (ctx, rows) => [for (final k in admKpisInterventions(rows, c.aujourdhui)) admKpi(k)],
      etat: (ctx, a) => matImprimer(ctx,
          titre: 'Fiche d’intervention — ambulance',
          sousTitre: '${a['reference']}',
          cartouche: [
            ('Référence', '${a['reference']}'),
            ('Date et heure', matDateHeure(a['dateHeure'])),
            ('Patient', '${a['patient'] ?? ''}'),
            ('Dossier', '${a['patientCode'] ?? ''}'),
            ('Motif', '${a['motif'] ?? ''}'),
            ('Destination', '${a['destination'] ?? ''}'),
          ],
          blocs: [
            matBlocRubriques([
              ('Véhicule', matVrai(a['vehicule']) ? '${a['vehicule']}' : '—'),
              ('Compteur au départ', a['kmDepart'] == null ? '—' : '${matTexteNombre(a['kmDepart'])} km'),
              ('Compteur au retour', a['kmRetour'] == null ? '—' : '${matTexteNombre(a['kmRetour'])} km'),
              ('Kilométrage parcouru', admKmParcourus(a) == null ? '—' : '${matTexteNombre(admKmParcourus(a))} km'),
              ('Chauffeur', '${a['chauffeur'] ?? ''}'),
              ('Accompagnant médical', '${a['accompagnant'] ?? ''}'),
              ('État', admEtatsIntervention['${a['etat']}']?.$1 ?? '—'),
              ('Montant', a['tarif'] == null ? 'non facturée' : money(a['tarif'])),
              ('Facturation', _facturation(a)),
            ]),
            // Le compte rendu de mission est un document mis en forme (08/12/2026) : imprimé avec sa mise en forme, sinon son texte brut d'avant.
            if (matVrai(a['compteRendu'])) ...[const BlocTexte('Compte rendu de mission', gras: true), blocTexteOuRiche(a, 'compteRendu')],
          ],
          signatures: [Signature('Le Chauffeur', nom: '${a['chauffeur'] ?? ''}'), Signature('L’Accompagnant médical', nom: '${a['accompagnant'] ?? ''}'), _signDa]),
    );
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// m13-maintenance — parc technique
// ---------------------------------------------------------------------------------------------------------------------------------------------

class EcranMaintenance extends StatefulWidget with EcranMaquette {
  const EcranMaintenance({super.key});
  @override
  String get titre => 'Parc technique & maintenance';
  @override
  String get description => 'Équipements de la clinique, état de marche, entretiens périodiques et pannes signalées.';
  @override
  String get regle =>
      'Un automate en panne arrête le laboratoire : l’état de marche prime sur tout le reste, et c’est la première colonne. Le parc amorcé ici est une proposition à compléter — aucun document de cadrage n’inventorie les équipements. Les fiches non vérifiées sont signalées, jamais présentées comme relevées.';

  @override
  State<EcranMaintenance> createState() => _EcranMaintenanceState();
}

class _EcranMaintenanceState extends State<EcranMaintenance> {
  bool _amorce = false;

  /// Une entrée au CARNET D'ENTRETIEN (vague 2) : maintenance préventive, ticket de panne, réparation, avec son coût ; un ticket ouvert met l'équipement en panne.
  void _ajouterCarnet(BuildContext ctx, ContexteEcran c, CollectionMagasin col, Fiche r) {
    final ctl = ControleurFormulaire([
      ChampDef(nom: 'type', libelle: 'Type', type: TypeChamp.select, requis: true, options: [for (final e in admTypesCarnet.entries) OptionChamp(e.key, e.value)]),
      const ChampDef(nom: 'date', libelle: 'Date', type: TypeChamp.date, requis: true),
      const ChampDef(nom: 'description', libelle: 'Description', type: TypeChamp.textarea, lignes: 2, requis: true, col: ColChamp.plein),
      const ChampDef(nom: 'intervenant', libelle: 'Intervenant (technicien, prestataire)'),
      const ChampDef(nom: 'cout', libelle: 'Coût (FCFA)', type: TypeChamp.nombre),
    ], {'type': 'panne', 'date': iso(c.aujourdhui)});
    afficherModale<void>(ctx,
        titre: 'Carnet d’entretien — ${r['libelle']}',
        taille: TailleModale.sm,
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  libelle: 'Enregistrer',
                  icone: LucideIcons.save,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    final e = {...v, 'cout': admNombre(v['cout'])}..removeWhere((k, x) => x == null || x == '');
                    final refus = admRefusEntreeCarnet(e);
                    if (refus != null) {
                      ToastsSigh.afficher(ctx, refus.motif, type: TypeToast.erreur, detail: refus.geste);
                      return;
                    }
                    final annuler = col.mettreAJour(r['id'], admAjouterAuCarnet(r, e, par: acteur(c).nom, le: c.aujourdhui));
                    fermer();
                    ToastsSigh.afficher(ctx, '${admTypesCarnet[e['type']]} enregistré(e).', type: TypeToast.succes, detail: '${r['libelle']}', annuler: annuler);
                  }),
            ]);
  }

  Widget _carnet(BuildContext ctx, ContexteEcran c, CollectionMagasin col, Fiche r) {
    final carnet = admCarnet(r);
    final cout = admCoutCarnet(r);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Carnet d’entretien — coût cumulé ${money(cout.total)}${cout.sansCout > 0 ? ' (${cout.sansCout} intervention(s) sans coût renseigné)' : ''}',
          style: const TextStyle(color: JetonsShell.slate900, fontSize: 14, fontWeight: FontWeight.w600)),
      if (matVrai(r['immobilisation']))
        Padding(padding: const EdgeInsets.only(top: 4), child: Text('Immobilisation : ${r['immobilisation']}', style: const TextStyle(color: JetonsShell.slate500, fontSize: 12))),
      const SizedBox(height: 8),
      MiniTableauSigh(vide: 'Aucune intervention consignée.', colonnes: [
        ColonneMini('Date', (x) => admDateFR(x['date'])),
        ColonneMini('Type', (x) => admTypesCarnet['${x['type']}'] ?? '—'),
        ColonneMini('Description', (x) => '${x['description'] ?? ''}'),
        ColonneMini('Coût', (x) => x['cout'] == null ? '—' : money(x['cout']), droite: true),
        ColonneMini('Ticket', (x) => x['type'] == 'panne' ? (admStatutsTicket['${x['statutTicket']}']?.$1 ?? '—') : '—', rendu: (x) {
          if (x['type'] != 'panne') return const Text('—');
          final s = admStatutsTicket['${x['statutTicket']}'] ?? admStatutsTicket['ouvert']!;
          final badge = BadgeSigh(s.$1, ton: matTon(s.$2));
          if (!c.droit.editer || x['statutTicket'] == 'resolu') return badge;
          final suivant = x['statutTicket'] == 'en_cours' ? 'resolu' : 'en_cours';
          return Row(mainAxisSize: MainAxisSize.min, children: [
            badge,
            BoutonIcone(
                icone: LucideIcons.check,
                libelle: suivant == 'resolu' ? 'Marquer résolu' : 'Prendre en charge',
                onPressed: () => col.mettreAJour(r['id'], admStatutTicket(r, '${x['id']}', suivant, par: acteur(c).nom, le: c.aujourdhui))),
          ]);
        }),
      ], lignes: carnet.reversed.toList()),
    ]);
  }

  void _imprimerCarnet(BuildContext ctx, Fiche r) {
    final cout = admCoutCarnet(r);
    matImprimer(ctx,
        titre: 'Carnet d’entretien',
        sousTitre: '${r['libelle']} — ${r['reference']}',
        cartouche: [
          ('Équipement', '${r['libelle']}'),
          ('Référence', '${r['reference']}'),
          ('Localisation', '${r['localisation'] ?? ''}'),
          ('Marque et modèle', matVrai(r['marque']) ? '${r['marque']}' : 'non relevé'),
          ('N° de série', matVrai(r['numeroSerie']) ? '${r['numeroSerie']}' : 'non relevé'),
          ('Immobilisation', matVrai(r['immobilisation']) ? '${r['immobilisation']}' : 'non rattachée'),
          ('État', admEtatMateriel(r['etat']).$2),
          ('Coût cumulé', money(cout.total)),
        ],
        blocs: [
          if (admCarnet(r).isEmpty)
            const BlocTexte('Aucune intervention consignée.', italique: true)
          else
            BlocTableau(TableauEtat(colonnes: [
              ColonneEtat(libelle: 'Date', valeur: (l) => admDateFR(l['date'])),
              ColonneEtat(libelle: 'Type', valeur: (l) => admTypesCarnet['${l['type']}']),
              ColonneEtat(libelle: 'Description', valeur: (l) => l['description']),
              ColonneEtat(libelle: 'Intervenant', valeur: (l) => l['intervenant'] ?? '—'),
              ColonneEtat(libelle: 'Ticket', valeur: (l) => l['type'] == 'panne' ? admStatutsTicket['${l['statutTicket']}']?.$1 : '—'),
              ColonneEtat(libelle: 'Coût', droite: true, valeur: (l) => l['cout'] == null ? '—' : money(l['cout']), somme: (l) => num.tryParse('${l['cout'] ?? ''}') ?? 0),
            ], lignes: admCarnet(r))),
        ],
        signatures: const [Signature('L’Ingénieur biomédical'), _signDa]);
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final col = c.magasin.collection('materiel');
    // Amorçage à l'ouverture, comme la maquette : le parc que les documents laissent DÉDUIRE (rien de plus), jamais sur un jeu vidé.
    if (!_amorce) {
      _amorce = true;
      // Jamais dans un build sans jeu (Direction, 24/11/2026) : le parc proposé est exporté (`docs/donnees-livrees/parc-technique.xlsx`), l'écran démarre vide.
      if (col.toutes.isEmpty && LivraisonJeu.avecJeu) {
        for (final f in admAmorcerMateriel(c.aujourdhui).reversed) {
          col.inserer(f);
        }
      }
    }
    Fiche fiche(BuildContext ctx, Fiche v, Fiche? e) {
      v['reference'] = e?['reference'] ?? numeroSuivant('adm.materiel', date: c.aujourdhui, existants: col.toutes);
      v['periodiciteMois'] = admNombre(v['periodiciteMois']);
      // Une fiche renseignée cesse d'être « à compléter » : le marquage disparaît par la SAISIE.
      v['aCompleter'] = admMaterielACompleter(v);
      // Le carnet d'entretien ne passe pas par le formulaire : il se garde à la modification.
      if (e != null && e['carnet'] != null) v['carnet'] = e['carnet'];
      final im = c.magasin.collection('immobilisations').parId(v['immobilisationId']);
      v['immobilisation'] = im == null ? null : '${im['reference']} — ${im['designation']}';
      return matSansNuls(v);
    }

    return CrudMat(
      collection: col,
      entite: 'équipement',
      entiteP: 'équipements',
      prefixeId: 'MAT',
      triInitial: 'libelle',
      taillePage: 14,
      colonnes: [
        ColonneTableau(cle: 'reference', libelle: 'N°', sansCoupure: true, rendu: (_, r) => matRef(r['reference'])),
        ColonneTableau(
            cle: 'etat',
            libelle: 'État',
            sansCoupure: true,
            texte: (r) => admEtatMateriel(r['etat']).$2,
            rendu: (_, r) {
              final e = admEtatMateriel(r['etat']);
              return BadgeSigh(e.$2, ton: e.$3 == 'danger' ? TonSigh.danger : (e.$3 == 'success' ? TonSigh.succes : TonSigh.neutre));
            }),
        const ColonneTableau(cle: 'libelle', libelle: 'Équipement'),
        ColonneTableau(cle: 'categorie', libelle: 'Catégorie', rendu: (_, r) => BadgeSigh('${r['categorie'] ?? ''}', ton: TonSigh.navy)),
        const ColonneTableau(cle: 'localisation', libelle: 'Localisation'),
        ColonneTableau(
            cle: 'marque',
            libelle: 'Marque',
            texte: (r) => matVrai(r['marque']) ? '${r['marque']}' : '—',
            rendu: (_, r) => matVrai(r['marque'])
                ? Text('${r['marque']}', style: const TextStyle(color: JetonsShell.slate700, fontSize: 14, height: 20 / 14))
                : const Text('à compléter', style: TextStyle(color: JetonsShell.slate400, fontSize: 12, height: 16 / 12, fontStyle: FontStyle.italic))),
        ColonneTableau(
            cle: 'dernierEntretien',
            libelle: 'Dernier entretien',
            sansCoupure: true,
            texte: (r) => matVrai(r['dernierEntretien']) ? admDateFR(r['dernierEntretien']) : '—',
            rendu: (_, r) {
              if (!matVrai(r['dernierEntretien'])) {
                return const Text('jamais', style: TextStyle(color: JetonsShell.slate400, fontSize: 12, height: 16 / 12, fontStyle: FontStyle.italic));
              }
              final t = Text(admDateFR(r['dernierEntretien']), style: const TextStyle(color: JetonsShell.slate700, fontSize: 14, height: 20 / 14));
              if (!admEntretienEchu(r, c.aujourdhui)) return t;
              return Row(mainAxisSize: MainAxisSize.min, children: [t, const SizedBox(width: 6), const BadgeSigh('échu', ton: TonSigh.attention)]);
            }),
        ColonneTableau(
            cle: 'periodiciteMois',
            libelle: 'Périodicité',
            droite: true,
            texte: (r) => matVrai(r['periodiciteMois']) ? '${matTexteNombre(r['periodiciteMois'])} mois' : '—'),
      ],
      champs: (m) => [
        const ChampDef(nom: 'libelle', libelle: 'Équipement', requis: true, col: ColChamp.plein),
        ChampDef(nom: 'categorie', libelle: 'Catégorie', type: TypeChamp.select, requis: true, options: admOptions(admCategoriesMateriel)),
        ChampDef(nom: 'localisation', libelle: 'Localisation', type: TypeChamp.select, requis: true, options: admOptions(admLocalisationsMateriel)),
        ChampDef(nom: 'etat', libelle: 'État de marche', type: TypeChamp.select, requis: true, options: [for (final e in admEtatsMateriel) OptionChamp(e.$1, e.$2)]),
        const ChampDef(nom: 'marque', libelle: 'Marque et modèle'),
        const ChampDef(nom: 'numeroSerie', libelle: 'Numéro de série'),
        const ChampDef(nom: 'miseEnService', libelle: 'Mise en service', type: TypeChamp.date),
        const ChampDef(nom: 'periodiciteMois', libelle: 'Périodicité d’entretien (mois)', type: TypeChamp.nombre),
        const ChampDef(nom: 'dernierEntretien', libelle: 'Dernier entretien', type: TypeChamp.date),
        // Vague 2 : le lien à l'immobilisation (lecture du registre des immobilisations de M12 ; rien n'y est écrit).
        ChampDef(
            nom: 'immobilisationId',
            libelle: 'Immobilisation (registre comptable)',
            type: TypeChamp.select,
            col: ColChamp.plein,
            aide: m.collection('immobilisations').actives.isEmpty ? 'Le registre des immobilisations est vide : le lien se fera quand le bien y sera inscrit.' : null,
            options: [for (final im in m.collection('immobilisations').actives) OptionChamp('${im['id']}', '${im['reference']} — ${im['designation']}')]),
        const ChampDef(nom: 'observation', libelle: 'Observation', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein),
      ],
      valeursInitiales: () => {'etat': 'service', 'periodiciteMois': '12', 'dernierEntretien': iso(c.aujourdhui)},
      transformer: (ctx, v) => fiche(ctx, v, null),
      transformerExistante: fiche,
      referenceToast: (f) => '${f['reference'] ?? ''}',
      filtres: [
        // Trois lectures d'une même population, pas trois populations : un filtre, et non des onglets.
        FiltreTableau(
            nom: 'suivi',
            libelle: 'Suivi',
            options: const [OptionChamp('panne', 'En panne'), OptionChamp('echu', 'Entretien échu'), OptionChamp('acompleter', 'Fiche à compléter')],
            correspond: (r, v) => admSuiviMateriel(r, v, c.aujourdhui)),
        FiltreTableau(nom: 'categorie', libelle: 'Catégorie', options: admOptions(admCategoriesMateriel)),
        FiltreTableau(nom: 'localisation', libelle: 'Localisation', options: admOptions(admLocalisationsMateriel)),
      ],
      kpis: (ctx, rows) => [for (final k in admKpisMateriel(rows, c.aujourdhui)) admKpi(k)],
      actionsSup: (ctx, r) => [
        if (c.droit.editer) BoutonIcone(icone: LucideIcons.wrench, libelle: 'Ajouter au carnet (entretien, panne)', onPressed: () => _ajouterCarnet(ctx, c, col, r)),
        BoutonIcone(icone: LucideIcons.bookOpen, libelle: 'Carnet d’entretien (PDF)', onPressed: () => _imprimerCarnet(ctx, r)),
      ],
      detailSup: (ctx, r) => _carnet(ctx, c, col, r),
      etat: (ctx, r) => matImprimer(ctx,
          titre: 'Fiche d’équipement',
          sousTitre: '${r['libelle']} — ${r['reference']}',
          cartouche: [
            ('Référence', '${r['reference']}'),
            ('Catégorie', '${r['categorie'] ?? ''}'),
            ('Localisation', '${r['localisation'] ?? ''}'),
            ('État', admEtatMateriel(r['etat']).$2),
            ('Marque et modèle', matVrai(r['marque']) ? '${r['marque']}' : 'non relevé'),
            ('N° de série', matVrai(r['numeroSerie']) ? '${r['numeroSerie']}' : 'non relevé'),
            ('Mise en service', matVrai(r['miseEnService']) ? admDateFR(r['miseEnService']) : 'non relevée'),
            ('Périodicité d’entretien', matVrai(r['periodiciteMois']) ? '${matTexteNombre(r['periodiciteMois'])} mois' : 'non définie'),
            ('Dernier entretien', matVrai(r['dernierEntretien']) ? admDateFR(r['dernierEntretien']) : 'jamais'),
          ],
          blocs: [
            const BlocTexte('Observation', gras: true),
            BlocTexte(matVrai(r['observation']) ? '${r['observation']}' : 'Aucune observation consignée.'),
            if (matVrai(r['aCompleter']))
              const BlocTexte('Fiche à compléter : marque, numéro de série ou date de mise en service non relevés sur la machine.', italique: true),
          ],
          signatures: const [Signature('L’Ingénieur biomédical'), _signDa]),
    );
  }
}
