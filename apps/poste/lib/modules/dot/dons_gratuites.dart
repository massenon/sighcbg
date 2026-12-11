import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/dotations_poste.dart';
import '../../donnees/magasin.dart' show Fiche;
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import 'commun_dot.dart';

/// `m8-dons-gratuites` — « Dons & gratuités » (Direction, 08/12/2026) : les DOTATIONS SORTANTES. Les demandes de prise en charge sociale (enquête, taux, enveloppe source), leur
/// approbation (au-delà du seuil : la Direction), le journal des soins et médicaments offerts (coût pour la clinique, part laissée au patient), les campagnes gratuites, la remise
/// gratuite d'un médicament donné. Le règlement lui-même se fait EN CAISSE, par le versement « Dotation / Fonds social » : la facture est émise au tarif, la dotation la paie (jamais une
/// remise). Les soins du PERSONNEL n'entrent pas ici (prise en charge du personnel, gratuite et non comptabilisée). Aucune règle ici (`dot_regles.dart`).
class EcranDonsGratuites extends StatelessWidget with EcranMaquette {
  const EcranDonsGratuites({super.key});

  @override
  String get titre => 'Dons & gratuités';

  @override
  String get description => 'Prises en charge sociales, soins et médicaments offerts, campagnes gratuites.';

  @override
  String get regle =>
      'Une prise en charge sociale n’est pas une remise : la facture est émise au tarif et réglée en caisse par la dotation (versement « Dotation / Fonds social »). Au-delà du seuil réglé, seule la Direction approuve. Les soins du personnel relèvent de la prise en charge du personnel, pas d’un don.';

  static bool _peut(ContexteEcran c, String geste) => peutGeste(c.magasin, c.role, geste);

  static List<Fiche> _enveloppesUtilisables(ContexteEcran c) {
    final jour = iso(c.aujourdhui);
    final v = actives(c, colVersements);
    return [for (final e in actives(c, dotColEnveloppes)) if (dotStatutEnveloppe(e, versements: v, jour: jour) == dotEnvActive) e];
  }

  void _demander(BuildContext ctx, ContexteEcran c) {
    final envs = _enveloppesUtilisables(c);
    if (envs.isEmpty) {
      ToastsSigh.afficher(ctx, 'Aucune enveloppe active.', type: TypeToast.attention, detail: 'Une enveloppe se reçoit et se valide à « Fonds & donateurs » (fonds social de la clinique compris).');
      return;
    }
    final patients = actives(c, 'patients');
    final seuil = seuilValidationDotation(c.magasin, c.aujourdhui);
    final ctl = ControleurFormulaire([
      ChampDef(nom: 'patientId', libelle: 'Patient', type: TypeChamp.select, requis: true, recherche: true, sansPreselection: true, col: ColChamp.plein, options: [
        for (final p in patients) OptionChamp('${p['id']}', '${codePatientDot(p)} — ${nomPatientDot(p)}'),
      ]),
      ChampDef(nom: 'motif', libelle: 'Motif', type: TypeChamp.select, requis: true, options: optionsDot(dotMotifs)),
      ChampDef(nom: 'service', libelle: 'Service concerné', type: TypeChamp.select, options: optionsDot(dotSecteurs)),
      const ChampDef.section('Enquête sociale rapide'),
      const ChampDef(nom: 'revenus', libelle: 'Revenus déclarés'),
      const ChampDef(nom: 'situationFamiliale', libelle: 'Situation familiale'),
      const ChampDef(nom: 'justificatif', libelle: 'Justificatif (pièce, référence)', col: ColChamp.plein, aide: 'Obligatoire pour une indigence.'),
      const ChampDef.section('Prise en charge'),
      const ChampDef(nom: 'taux', libelle: 'Taux accordé (%)', type: TypeChamp.nombre, requis: true, col: ColChamp.tiers),
      ChampDef(nom: 'montantEstime', libelle: 'Montant estimé (FCFA)', type: TypeChamp.nombre, requis: true, col: ColChamp.tiers, aide: 'Au-delà de ${money(seuil)} : validation de la Direction.'),
      ChampDef(nom: 'enveloppeId', libelle: 'Enveloppe source imputée', type: TypeChamp.select, requis: true, col: ColChamp.tiers, options: [
        for (final e in envs) OptionChamp('${e['id']}', '${e['numero']} — ${e['donateur']} (${dotLibelle(dotTypes, e['type'])})'),
      ]),
      const ChampDef(nom: 'bonSocial', libelle: 'N° de bon d’exonération ou code de campagne'),
    ], const {
      'motif': dotMotifIndigence,
      'taux': '100'
    });
    afficherModale<void>(ctx,
        titre: 'Accorder une prise en charge sociale',
        sousTitre: 'La demande naît « demandée » ; elle règle en caisse une fois approuvée.',
        taille: TailleModale.lg,
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('dot:pec:enregistrer'),
                  libelle: 'Enregistrer la demande',
                  icone: LucideIcons.check,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    final r = demanderPriseEnCharge(
                        c.magasin,
                        {
                          'patientId': v['patientId'],
                          'motif': v['motif'],
                          'service': v['service'],
                          'enquete': {'revenus': v['revenus'], 'situationFamiliale': v['situationFamiliale'], 'justificatif': v['justificatif']},
                          'taux': n(v['taux']),
                          'montantEstime': n(v['montantEstime']),
                          'enveloppeId': v['enveloppeId'],
                          'bonSocial': v['bonSocial'],
                        },
                        maintenant: c.aujourdhui);
                    if (r.ok) fermer();
                    direResultatDot(ctx, r, succes: 'Prise en charge ${r.fiche?['numero'] ?? ''} demandée.', titreRefus: 'Demande refusée');
                  }),
            ]);
  }

  void _rejeter(BuildContext ctx, ContexteEcran c, Fiche p) {
    final ctl = ControleurFormulaire([const ChampDef(nom: 'motif', libelle: 'Motif du rejet', type: TypeChamp.textarea, lignes: 2, requis: true, col: ColChamp.plein)], const {});
    afficherModale<void>(ctx,
        titre: 'Rejeter la demande ${p['numero']}',
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('dot:pec:rejeter:ok'),
                  libelle: 'Rejeter',
                  icone: LucideIcons.x,
                  variante: VarianteBouton.danger,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    final r = deciderPriseEnCharge(c.magasin, '${p['id']}', approuver: false, motif: '${v['motif']}', role: c.role, maintenant: c.aujourdhui);
                    if (r.ok) fermer();
                    direResultatDot(ctx, r, succes: 'Demande ${p['numero']} rejetée.');
                  }),
            ]);
  }

  void _campagne(BuildContext ctx, ContexteEcran c) {
    final envs = _enveloppesUtilisables(c);
    if (envs.isEmpty) {
      ToastsSigh.afficher(ctx, 'Aucune enveloppe active.', type: TypeToast.attention, detail: 'Une campagne s’impute sur une enveloppe validée (fonds social de la clinique compris).');
      return;
    }
    final ctl = ControleurFormulaire([
      const ChampDef(nom: 'libelle', libelle: 'Intitulé (par exemple : journée de dépistage)', requis: true, col: ColChamp.plein),
      const ChampDef(nom: 'dateDebut', libelle: 'Du', type: TypeChamp.date, requis: true),
      const ChampDef(nom: 'dateFin', libelle: 'Au', type: TypeChamp.date, requis: true),
      ChampDef(nom: 'enveloppeId', libelle: 'Enveloppe imputée', type: TypeChamp.select, requis: true, col: ColChamp.plein, options: [for (final e in envs) OptionChamp('${e['id']}', '${e['numero']} — ${e['donateur']}')]),
      ChampDef(nom: 'perimetre', libelle: 'Actes exonérés (secteurs ; vide : ceux de l’enveloppe)', type: TypeChamp.multiselect, col: ColChamp.plein, options: optionsDot(dotSecteurs)),
    ], {
      'dateDebut': iso(c.aujourdhui),
      'dateFin': iso(c.aujourdhui)
    });
    afficherModale<void>(ctx,
        titre: 'Nouvelle campagne gratuite',
        sousTitre: 'Pendant la campagne, les actes de son périmètre se règlent en caisse par l’enveloppe, sans demande individuelle.',
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('dot:campagne:enregistrer'),
                  libelle: 'Ouvrir la campagne',
                  icone: LucideIcons.check,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    final r = ouvrirCampagne(c.magasin,
                        libelle: '${v['libelle']}',
                        enveloppeId: '${v['enveloppeId']}',
                        dateDebut: '${v['dateDebut']}',
                        dateFin: '${v['dateFin']}',
                        perimetre: [for (final x in (v['perimetre'] as List? ?? const [])) '$x'],
                        maintenant: c.aujourdhui);
                    if (r.ok) fermer();
                    direResultatDot(ctx, r, succes: 'Campagne ${r.fiche?['numero'] ?? ''} ouverte.', titreRefus: 'Campagne refusée');
                  }),
            ]);
  }

  /// « Délivrer sur stock don » : la remise GRATUITE d'un médicament donné à un bénéficiaire (prise en charge approuvée).
  void _remettre(BuildContext ctx, ContexteEcran c, {Fiche? pec}) {
    final jour = iso(c.aujourdhui);
    final lots = actives(c, 'lots');
    final produits = [for (final p in actives(c, 'produits')) if (dotLotsDonSortables(p['id'], lots, jour).isNotEmpty) p];
    if (produits.isEmpty) {
      ToastsSigh.afficher(ctx, 'Aucun lot issu d’un don n’est disponible.', type: TypeToast.attention, detail: 'Un don en nature entre au stock à « Fonds & donateurs » (Intégrer le don en stock pharmacie).');
      return;
    }
    final pecs = [for (final p in actives(c, dotColPrisesEnCharge)) if (p['statutPec'] == dotPecApprouvee) p];
    final ctl = ControleurFormulaire([
      ChampDef(nom: 'pec', libelle: 'Bénéficiaire (prise en charge approuvée)', type: TypeChamp.select, requis: true, recherche: true, col: ColChamp.plein, options: [
        for (final p in pecs) OptionChamp('${p['id']}', '${p['numero']} — ${p['patientCode'] ?? ''} ${p['patient'] ?? ''}'),
      ]),
      ChampDef(nom: 'produit', libelle: 'Médicament donné', type: TypeChamp.select, requis: true, recherche: true, options: [
        for (final p in produits) OptionChamp('${p['id']}', '${p['designation']} — ${nombre(dotLotsDonSortables(p['id'], lots, jour).fold<num>(0, (a, l) => a + n(l['quantiteRestante'])))} en lots donnés'),
      ]),
      const ChampDef(nom: 'quantite', libelle: 'Quantité', type: TypeChamp.nombre, requis: true),
    ], {
      if (pec != null) 'pec': '${pec['id']}'
    });
    afficherModale<void>(ctx,
        titre: 'Délivrer sur stock don (gratuit)',
        sousTitre: 'La sortie prend UNIQUEMENT les lots donnés, du premier à périmer au dernier ; elle alimente le rapport du donateur.',
        corps: FormulaireSigh(controleur: ctl),
        pied: (fermer) => [
              BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
              BoutonSigh(
                  key: const Key('dot:don:remettre'),
                  libelle: 'Délivrer gratuitement',
                  icone: LucideIcons.pill,
                  onPressed: () {
                    final v = ctl.valider();
                    if (v == null) return;
                    final r = remettreDon(c.magasin, pecId: '${v['pec']}', produitId: '${v['produit']}', quantite: n(v['quantite']), role: c.role, maintenant: c.aujourdhui);
                    if (r.ok) fermer();
                    direResultatDot(ctx, r, succes: 'Médicament donné délivré.', titreRefus: 'Délivrance refusée');
                  }),
            ]);
  }

  /// Le BILAN SOCIAL imprimable (l'export Excel/CSV est celui des tableaux).
  void _bilan(BuildContext ctx, ContexteEcran c, List<Fiche> pecs) {
    afficherApercu(
        ctx,
        pieceM9(c,
            titre: 'Bilan social — dons & gratuités',
            sousTitre: 'Au ${dateDe(iso(c.aujourdhui))}',
            cartouche: [
              ('Prises en charge', '${pecs.length}'),
              ('Approuvées', '${pecs.where((p) => p['statutPec'] == dotPecApprouvee || p['statutPec'] == dotPecCloturee).length}'),
              ('Montant accordé', money(pecs.where((p) => p['statutPec'] == dotPecApprouvee || p['statutPec'] == dotPecCloturee).fold<num>(0, (a, p) => a + n(p['montantEstime'])))),
            ],
            tableaux: [
              TableauEtat(colonnes: [
                ColonneEtat(libelle: 'N°', valeur: (r) => r['numero']),
                ColonneEtat(libelle: 'Date', valeur: (r) => dateDe(r['date'])),
                ColonneEtat(libelle: 'Dossier', valeur: (r) => r['patientCode']),
                ColonneEtat(libelle: 'Motif', valeur: (r) => dotLibelle(dotMotifs, r['motif'])),
                ColonneEtat(libelle: 'Fonds', valeur: (r) => r['enveloppeNumero']),
                ColonneEtat(libelle: 'Taux', valeur: (r) => '${nombre(r['taux'])} %', droite: true),
                ColonneEtat(libelle: 'Montant', valeur: (r) => m(r['montantEstime']), droite: true, somme: (r) => n(r['montantEstime'])),
                ColonneEtat(libelle: 'Statut', valeur: (r) => dotLibelle(dotStatutsPec, r['statutPec'])),
                ColonneEtat(libelle: 'Validateur', valeur: (r) => r['validateur'] ?? '—'),
              ], lignes: pecs),
            ],
            signatures: const [Signature('La Direction', mention: 'Signature')]));
  }

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [
      if (c.droit.editer)
        BoutonSigh(key: const Key('dot:campagne:nouvelle'), libelle: 'Campagne gratuite', icone: LucideIcons.megaphone, variante: VarianteBouton.secondaire, onPressed: () => _campagne(context, c)),
      if (_peut(c, gesteDotationStock))
        BoutonSigh(key: const Key('dot:don:delivrer'), libelle: 'Délivrer sur stock don', icone: LucideIcons.pill, variante: VarianteBouton.secondaire, onPressed: () => _remettre(context, c)),
      if (c.droit.editer)
        BoutonSigh(key: const Key('dot:pec:nouvelle'), libelle: 'Accorder une prise en charge sociale', icone: LucideIcons.plus, onPressed: () => _demander(context, c)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    return ListenableBuilder(
        listenable: ecoute(c, [dotColPrisesEnCharge, dotColCampagnes, dotColEnveloppes, colVersements, 'mouvements', 'patients', 'rbac', 'parametres']),
        builder: (context, _) {
          final pecs = actives(c, dotColPrisesEnCharge);
          final envs = actives(c, dotColEnveloppes);
          final versements = actives(c, colVersements);
          final factures = {for (final f in actives(c, 'factures')) '${f['id']}': f};
          final journal = <Fiche>[];
          for (final e in envs) {
            for (final v in dotVersementsEnveloppe(e, versements)) {
              final f = factures['${v['factureId']}'];
              final dot = dotVersementsEnveloppe(e, versements).where((x) => x['factureId'] == v['factureId']).fold<num>(0, (a, x) => a + n(x['montant']));
              journal.add({
                'id': 'V${v['id']}',
                'date': v['date'],
                'dossier': v['patientCode'] ?? f?['patientCode'],
                'patient': v['patient'],
                'nature': 'Soin réglé par la dotation',
                'piece': v['factureNumero'],
                'enveloppe': '${e['numero']} — ${e['donateur']}',
                'enveloppeId': e['id'],
                'coutClinique': f == null ? n(v['montant']) : n(f['montantTTC']),
                'partDotation': n(v['montant']),
                'factureAuPatient': f == null ? null : (n(f['partPatient']) - dot < 0 ? 0 : n(f['partPatient']) - dot),
              });
            }
          }
          for (final mv in actives(c, 'mouvements')) {
            if (mv['circuit'] != 'don_social') continue;
            final e = envs.where((x) => x['id'] == mv['enveloppeId']).firstOrNull;
            journal.add({
              'id': 'M${mv['id'] ?? mv['reference']}',
              'date': mv['date'],
              'dossier': mv['patientCode'],
              'patient': mv['destination'],
              'nature': 'Médicament donné : ${mv['produit']} × ${nombre(mv['quantite'])}',
              'piece': mv['justificatif'],
              'enveloppe': e == null ? '—' : '${e['numero']} — ${e['donateur']}',
              'enveloppeId': mv['enveloppeId'],
              'coutClinique': mv['valeurEstimee'],
              'partDotation': mv['valeurEstimee'],
              'factureAuPatient': 0,
            });
          }
          final campagnes = actives(c, dotColCampagnes);
          final enAttente = pecs.where((p) => p['statutPec'] == dotPecDemandee).length;
          final accorde = pecs.where((p) => p['statutPec'] == dotPecApprouvee).fold<num>(0, (a, p) => a + n(p['montantEstime']));
          final soins = journal.where((j) => '${j['id']}'.startsWith('V')).fold<num>(0, (a, j) => a + n(j['partDotation']));
          final meds = journal.where((j) => '${j['id']}'.startsWith('M')).length;
          final validateurs = {for (final p in pecs) if ('${p['validateur'] ?? ''}'.isNotEmpty) '${p['validateur']}'}.toList()..sort();
          final mois = {for (final p in pecs) if ('${p['date'] ?? ''}'.length >= 7) '${p['date']}'.substring(0, 7)}.toList()..sort();
          final accorder = _peut(c, gesteDotationAccorder);
          final stock = _peut(c, gesteDotationStock);
          final patients = c.magasin.collection('patients');
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            KpiGrilleSigh(kpis: [
              KpiSigh(libelle: 'Demandes en attente', valeur: '$enAttente', icone: LucideIcons.hourglass, ton: enAttente > 0 ? TonSigh.attention : TonSigh.neutre),
              KpiSigh(libelle: 'Accordé (en cours)', valeur: money(accorde), indice: 'prises en charge approuvées', icone: LucideIcons.badgeCheck, ton: TonSigh.succes),
              KpiSigh(libelle: 'Soins réglés par les dotations', valeur: money(soins), icone: LucideIcons.heartHandshake, ton: TonSigh.info),
              KpiSigh(libelle: 'Remises de médicaments donnés', valeur: '$meds', icone: LucideIcons.pill, ton: TonSigh.neutre),
            ]),
            const SizedBox(height: 8),
            Text(
                'Seuil de validation de la Direction : ${money(seuilValidationDotation(c.magasin, c.aujourdhui))} (validé par la Direction). MECeF : ${mecefPrestationOfferte(c.magasin, c.aujourdhui) == dotMecefNormaliser ? 'facture normalisée au montant, réglée par la dotation (décidé par la Direction, à contresigner par le comptable)' : 'choix non branché'}.',
                key: const Key('dot:mentions'),
                style: const TextStyle(color: JetonsShell.slate500, fontSize: 11)),
            const SizedBox(height: 16),
            OngletsSigh(onglets: [
              OngletDef(
                  id: 'pec',
                  libelle: 'Prises en charge sociales',
                  compte: pecs.length,
                  construire: (ctx) => TableauSigh(
                        key: const Key('dot:tableau:pec'),
                        titre: 'Demandes d’exonération et d’indigence',
                        lignes: [for (final p in pecs) {...p, 'mois': '${p['date'] ?? ''}'.length >= 7 ? '${p['date']}'.substring(0, 7) : ''}],
                        taillePage: 15,
                        nomExport: 'bilan-social-prises-en-charge',
                        proposerImport: false,
                        triInitial: 'date',
                        sensInitial: 'desc',
                        messageVide: 'Aucune prise en charge sociale.',
                        indiceVide: '« Accorder une prise en charge sociale » : le patient, l’enquête, le taux, l’enveloppe source.',
                        filtres: [
                          FiltreTableau(nom: 'motif', libelle: 'Motif', options: optionsDot(dotMotifs)),
                          FiltreTableau(nom: 'enveloppeId', libelle: 'Fonds imputé', options: [for (final e in envs) OptionChamp('${e['id']}', '${e['numero']} — ${e['donateur']}')]),
                          FiltreTableau(nom: 'service', libelle: 'Service', options: optionsDot(dotSecteurs)),
                          FiltreTableau(nom: 'validateur', libelle: 'Validateur', options: [for (final v in validateurs) OptionChamp(v, v)]),
                          FiltreTableau(nom: 'statutPec', libelle: 'Statut', options: optionsDot(dotStatutsPec)),
                          FiltreTableau(nom: 'mois', libelle: 'Période', options: [for (final x in mois) OptionChamp(x, '${x.substring(5)}/${x.substring(0, 4)}')]),
                        ],
                        colonnes: [
                          ColonneTableau(cle: 'numero', libelle: 'N°', texte: (r) => '${r['numero']}', rendu: (_, r) => monoTexte(r['numero'])),
                          ColonneTableau(cle: 'date', libelle: 'Date', sansCoupure: true, texte: (r) => dateDe(r['date'])),
                          ColonneTableau(
                              cle: 'patient',
                              libelle: 'Patient',
                              texte: (r) => '${r['patientCode'] ?? ''} ${r['patient'] ?? ''}',
                              rendu: (_, r) => Row(children: [
                                    Flexible(child: Text('${r['patientCode'] ?? ''} ${r['patient'] ?? ''}', overflow: TextOverflow.ellipsis)),
                                    if (dotBeneficiaire(patients.parId(r['patientId']), pecs)) ...[const SizedBox(width: 6), const BadgeSigh('Prise en charge sociale', ton: TonSigh.succes)],
                                  ])),
                          ColonneTableau(cle: 'motif', libelle: 'Motif', texte: (r) => dotLibelle(dotMotifs, r['motif'])),
                          ColonneTableau(cle: 'enveloppeNumero', libelle: 'Fonds', texte: (r) => '${r['enveloppeNumero'] ?? ''} ${r['donateur'] ?? ''}'),
                          ColonneTableau(cle: 'taux', libelle: 'Taux', droite: true, texte: (r) => '${nombre(r['taux'])} %'),
                          ColonneTableau(cle: 'montantEstime', libelle: 'Montant estimé', droite: true, texte: (r) => m(r['montantEstime'])),
                          ColonneTableau(cle: 'statutPec', libelle: 'Statut', texte: (r) => dotLibelle(dotStatutsPec, r['statutPec']), rendu: (_, r) => BadgeSigh(dotLibelle(dotStatutsPec, r['statutPec']), ton: tonPec(r['statutPec']))),
                          ColonneTableau(cle: 'validateur', libelle: 'Validateur', texte: (r) => '${r['validateur'] ?? '—'}'),
                        ],
                        actionsLigne: (ctx, r) => [
                          if (c.droit.editer && r['statutPec'] == dotPecDemandee)
                            BoutonIcone(
                                key: Key('dot:pec:approuver:${r['id']}'),
                                icone: LucideIcons.badgeCheck,
                                libelle: accorder ? 'Approuver (Direction)' : 'Approuver',
                                onPressed: () => direResultatDot(ctx, deciderPriseEnCharge(c.magasin, '${r['id']}', approuver: true, role: c.role, maintenant: c.aujourdhui),
                                    succes: 'Prise en charge ${r['numero']} approuvée.', titreRefus: 'Approbation refusée')),
                          if (c.droit.editer && r['statutPec'] == dotPecDemandee)
                            BoutonIcone(key: Key('dot:pec:rejeter:${r['id']}'), icone: LucideIcons.x, libelle: 'Rejeter', onPressed: () => _rejeter(ctx, c, r)),
                          if (stock && r['statutPec'] == dotPecApprouvee)
                            BoutonIcone(key: Key('dot:pec:remettre:${r['id']}'), icone: LucideIcons.pill, libelle: 'Délivrer sur stock don', onPressed: () => _remettre(ctx, c, pec: r)),
                          if (c.droit.editer && r['statutPec'] == dotPecApprouvee)
                            BoutonIcone(
                                key: Key('dot:pec:indigent:${r['id']}'),
                                icone: LucideIcons.userCheck,
                                libelle: 'Marquer le dossier « indigent / bénéficiaire »',
                                onPressed: () => direResultatDot(ctx, marquerIndigent(c.magasin, '${r['patientId']}', indigent: true, reference: '${r['bonSocial'] ?? r['numero']}', maintenant: c.aujourdhui),
                                    succes: 'Dossier marqué « bénéficiaire d’un don ».')),
                          if (c.droit.editer && r['statutPec'] == dotPecApprouvee)
                            BoutonIcone(
                                key: Key('dot:pec:cloturer:${r['id']}'),
                                icone: LucideIcons.lock,
                                libelle: 'Clôturer la prise en charge',
                                onPressed: () => direResultatDot(ctx, cloturerPriseEnCharge(c.magasin, '${r['id']}', maintenant: c.aujourdhui), succes: 'Prise en charge ${r['numero']} clôturée.')),
                        ],
                      )),
              OngletDef(
                  id: 'journal',
                  libelle: 'Journal des soins & médicaments offerts',
                  compte: journal.length,
                  construire: (_) => TableauSigh(
                        key: const Key('dot:tableau:journal'),
                        titre: 'Soins et médicaments offerts',
                        lignes: journal,
                        taillePage: 15,
                        nomExport: 'journal-dons-gratuites',
                        proposerImport: false,
                        triInitial: 'date',
                        sensInitial: 'desc',
                        messageVide: 'Aucun soin ni médicament offert.',
                        indiceVide: 'Un soin offert se règle en caisse par le versement « Dotation / Fonds social » ; un médicament donné se délivre par « Délivrer sur stock don ».',
                        filtres: [FiltreTableau(nom: 'enveloppeId', libelle: 'Fonds imputé', options: [for (final e in envs) OptionChamp('${e['id']}', '${e['numero']} — ${e['donateur']}')])],
                        colonnes: [
                          ColonneTableau(cle: 'date', libelle: 'Date', sansCoupure: true, texte: (r) => dateDe(r['date'])),
                          ColonneTableau(cle: 'dossier', libelle: 'Dossier', texte: (r) => '${r['dossier'] ?? '—'}'),
                          const ColonneTableau(cle: 'patient', libelle: 'Bénéficiaire'),
                          const ColonneTableau(cle: 'nature', libelle: 'Acte / produit'),
                          const ColonneTableau(cle: 'enveloppe', libelle: 'Fonds'),
                          ColonneTableau(cle: 'coutClinique', libelle: 'Coût pour la clinique', droite: true, texte: (r) => r['coutClinique'] == null ? 'non calculable' : m(r['coutClinique'])),
                          ColonneTableau(cle: 'partDotation', libelle: 'Part de la dotation', droite: true, texte: (r) => r['partDotation'] == null ? 'non calculable' : m(r['partDotation'])),
                          ColonneTableau(cle: 'factureAuPatient', libelle: 'Laissé au patient', droite: true, texte: (r) => r['factureAuPatient'] == null ? '—' : m(r['factureAuPatient'])),
                        ],
                      )),
              OngletDef(
                  id: 'campagnes',
                  libelle: 'Campagnes gratuites',
                  compte: campagnes.length,
                  construire: (_) => TableauSigh(
                        key: const Key('dot:tableau:campagnes'),
                        titre: 'Campagnes gratuites',
                        lignes: [for (final x in campagnes) {...x, 'perimetreLibelle': dotLibellePerimetre(x['perimetre'])}],
                        taillePage: 15,
                        nomExport: 'campagnes-gratuites',
                        proposerImport: false,
                        messageVide: 'Aucune campagne gratuite.',
                        filtres: [FiltreTableau(nom: 'statutCampagne', libelle: 'Statut', options: const [OptionChamp('ouverte', 'Ouverte'), OptionChamp('cloturee', 'Clôturée')])],
                        colonnes: [
                          ColonneTableau(cle: 'numero', libelle: 'N°', texte: (r) => '${r['numero']}', rendu: (_, r) => monoTexte(r['numero'])),
                          const ColonneTableau(cle: 'libelle', libelle: 'Campagne'),
                          ColonneTableau(cle: 'dateDebut', libelle: 'Du', sansCoupure: true, texte: (r) => dateDe(r['dateDebut'])),
                          ColonneTableau(cle: 'dateFin', libelle: 'Au', sansCoupure: true, texte: (r) => dateDe(r['dateFin'])),
                          ColonneTableau(cle: 'enveloppeNumero', libelle: 'Fonds', texte: (r) => '${r['enveloppeNumero'] ?? ''} ${r['donateur'] ?? ''}'),
                          const ColonneTableau(cle: 'perimetreLibelle', libelle: 'Actes exonérés'),
                          ColonneTableau(
                              cle: 'statutCampagne',
                              libelle: 'Statut',
                              texte: (r) => r['statutCampagne'] == 'cloturee' ? 'Clôturée' : 'Ouverte',
                              rendu: (_, r) => BadgeSigh(r['statutCampagne'] == 'cloturee' ? 'Clôturée' : 'Ouverte', ton: r['statutCampagne'] == 'cloturee' ? TonSigh.neutre : TonSigh.succes)),
                        ],
                        actionsLigne: (ctx, r) => [
                          if (accorder && r['statutCampagne'] != 'cloturee')
                            BoutonIcone(
                                key: Key('dot:campagne:cloturer:${r['id']}'),
                                icone: LucideIcons.lock,
                                libelle: 'Clôturer la campagne',
                                onPressed: () => direResultatDot(ctx, cloturerCampagne(c.magasin, '${r['id']}', role: c.role, maintenant: c.aujourdhui), succes: 'Campagne ${r['numero']} clôturée.')),
                        ],
                      )),
            ]),
            const SizedBox(height: 12),
            Align(
                alignment: Alignment.centerRight,
                child: BoutonSigh(key: const Key('dot:bilan'), libelle: 'Bilan social (PDF)', icone: LucideIcons.printer, variante: VarianteBouton.secondaire, onPressed: () => _bilan(context, c, pecs))),
          ]);
        });
  }
}
