import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../core/jetons_shell.dart';
import '../../donnees/lecture_factures_poste.dart' show avecServiceDesLignes;
import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import '../m10/rhc_assurance_service.dart' show AssurancePersonnelPoste;
import '../m5/dem_commun.dart' show libellePraticien, praticiensImagerie, praticiensPrescripteurs;
import 'cr_commun.dart' show AdresseCompteRendu, detailCR, imprimerCR, messageVerrouCR, modaliteDe, refusCRVerrouille, saisirCR, telechargerCR;
import 'cr_saisie.dart' show aideAucunRealisateur;
import 'img_commun.dart';
import 'img_parcours.dart';

bool _vrai(Object? v) => v != null && v != '' && v != 0 && v != false;

/// L'écran de la page de compte rendu (une page pour les cinq modalités).
const _ecranCompteRendu = 'm2-imagerie-cr';

/// « Saisir le CR » / « Poursuivre le CR » d'une DEMANDE (écart E108 levé le 06/12/2026 : la commande disait « pas encore portée », le parcours demande → caisse → compte rendu
/// s'arrêtait là). Un compte rendu déjà ouvert pour la demande se POURSUIT ; sinon l'examen, le patient, l'indication et le prescripteur viennent de la demande (on ne les
/// ressaisit pas : deux saisies, deux vérités) et une courte modale ne demande que ce que la demande ignore — qui réalise, la DDR en échographie, la provenance, la condition.
/// Rien n'est écrit ici : la fiche naît à l'enregistrement de la page, liée à la demande, qui passe alors « exécutée ».
Future<void> saisirCompteRendu(BuildContext ctx, Fiche demande) async {
  final c = ContexteEcran.of(ctx);
  final m = c.magasin;
  if (!c.droit.editer) return;
  if (demande['statut'] == 'demandee') {
    ToastsSigh.afficher(ctx, 'Saisie impossible : examen non réglé.',
        type: TypeToast.erreur, detail: 'La caisse doit encaisser la pièce ${demande['factureNumero'] ?? ''} d’abord.');
    return;
  }
  if (c.ouvre != null && !c.ouvre!(_ecranCompteRendu)) {
    ToastsSigh.afficher(ctx, 'La page du compte rendu d’imagerie n’est pas ouverte à votre profil.',
        type: TypeToast.erreur, detail: 'Les droits se règlent dans la matrice des rôles (Sécurité > Rôles).', duree: const Duration(seconds: 8));
    return;
  }
  final cr = compteRenduDeDemande(demande, m.collection('resultatsImagerie').actives);
  // IRM : les contre-indications se vérifient AVANT l'examen (Direction, 06/12/2026) — pas de compte rendu tant que le contrôle n'est pas fait (« Démarrer l'examen »).
  if (cr == null && demande['controleIrm'] == null && modaliteDe(m, demande['examenCode']) == 'irm') {
    await demarrerExamen(ctx, demande);
    return;
  }
  if (cr != null) {
    // Rendu au prescripteur, ou SIGNÉ par le radiologue (08/12/2026) : verrouillé.
    if (crVerrouille(cr)) {
      ToastsSigh.afficher(ctx, messageVerrouCR(cr) ?? refusCRVerrouille, type: TypeToast.attention, detail: '${cr['reference']}');
      return;
    }
    saisirCR(c, cr, retour: c.ecranId);
    return;
  }
  final mod = modaliteOuInconnue(modaliteDe(m, demande['examenCode']));
  final realisateurs = praticiensImagerie(m);
  // Le contexte de la LIGNE du tableau ne survit pas à l'ouverture de la modale (la ligne se reconstruit) : les messages de la modale passent par le contexte de l'ÉCRAN,
  // stable et sous l'overlay racine.
  final BuildContext racine = ctx.getElementForInheritedWidgetOfExactType<ContexteEcran>() ?? ctx;
  final ctl = ControleurFormulaire([
    ChampDef(
        nom: 'realisateurId',
        libelle: 'Réalisé par',
        type: TypeChamp.select,
        requis: true,
        // Qui a réalisé l'examen se CHOISIT : aucune présélection (la première entrée de la liste signerait à la place d'un autre).
        sansPreselection: true,
        aide: realisateurs.isEmpty ? aideAucunRealisateur : null,
        options: [for (final p in realisateurs) OptionChamp(p.id, libellePraticien(p))]),
    if (mod.code == 'echographie')
      const ChampDef(
          nom: 'ddr',
          libelle: 'DDR — date des dernières règles',
          aide: 'Laisser « inconnue » si la patiente ne la connaît pas — c’est le cas sur les pièces réelles.'),
    if (mod.provenance) const ChampDef(nom: 'provenance', libelle: 'Provenance', aide: 'Service ou établissement d’où vient le patient.'),
    ChampDef(
        nom: 'condition',
        libelle: 'Condition de l’examen',
        type: TypeChamp.select,
        options: [for (final x in ListesReference.valeurs('listes.m2.conditionsExamen')) OptionChamp(x)]),
  ], {
    'ddr': 'inconnue',
    'condition': 'Bonne'
  });
  await afficherModale<void>(ctx,
      titre: 'Compte rendu — ${demande['examen']}',
      sousTitre: '${demande['patient']} — demande ${demande['reference']}. L’examen, le patient et le prescripteur viennent de la demande.',
      taille: TailleModale.lg,
      corps: FormulaireSigh(controleur: ctl),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                libelle: 'Continuer vers la saisie',
                icone: LucideIcons.arrowRight,
                onPressed: () {
                  final v = ctl.valider();
                  if (v == null) {
                    ToastsSigh.afficher(racine, 'L’en-tête comporte des erreurs.', type: TypeToast.erreur);
                    return;
                  }
                  AdresseCompteRendu.enAttente = AdresseCompteRendu(nouveau: true, modalite: mod.code, retour: c.ecranId, entete: {
                    ...v,
                    'examenCode': demande['examenCode'],
                    'patientCode': demande['patientCode'],
                    'patientId': demande['patientId'],
                    'indication': demande['indication'],
                    'prescripteurNom': demande['prescripteur'],
                    'demandeImagerieId': demande['id'],
                  });
                  fermer();
                  c.aller(_ecranCompteRendu);
                }),
          ]);
}

/// `rendreCR(r, apres)` : la conclusion est obligatoire ; la confirmation précède l'écriture ; la demande passe à « validée », le poste du
/// prescripteur est notifié.
Future<void> rendreCompteRenduEcran(BuildContext ctx, Fiche cr) async {
  final c = ContexteEcran.of(ctx);
  final m = c.magasin;
  final maintenant = c.aujourdhui.toIso8601String();
  final RenduImagerie r;
  try {
    r = rendreCompteRendu(cr, maintenant: maintenant);
  } on RefusImagerie catch (e) {
    ToastsSigh.afficher(ctx, e.message, type: TypeToast.erreur);
    return;
  }
  // K2 (Direction, 09/12/2026) : comme « Remettre », le rendu au prescripteur exige la SIGNATURE du radiologue (refus nommé `CR_RENDU_NON_SIGNE`).
  final refusSignature = crRefusRendre(cr);
  if (refusSignature != null) {
    ToastsSigh.afficher(ctx, refusSignature.motif, type: TypeToast.erreur, detail: refusSignature.geste);
    return;
  }
  final ok = await confirmerSigh(ctx,
      titre: 'Rendre le compte rendu au prescripteur ?',
      message:
          'Le compte rendu ${cr['reference']} sera transmis à ${cr['prescripteur']}. Une correction ultérieure devra être signalée comme telle.',
      libelleOk: 'Rendre');
  if (!ok || !ctx.mounted) return;
  m.collection('resultatsImagerie').mettreAJour(cr['id'], r.patchCompteRendu);
  if (r.patchDemande != null) {
    m.collection('demandesImagerie')
        .mettreAJour(cr['demandeImagerieId'], r.patchDemande!);
  }
  m
      .collection('notifications')
      .inserer({'id': nouvelIdImagerie('NOT'), ...r.notification}, prefixe: 'NOT');
  ToastsSigh.afficher(ctx, 'Compte rendu rendu au prescripteur.',
      type: TypeToast.succes, detail: '${cr['reference']}');
}

/// `m2-imagerie-demandes` — « Demandes d’imagerie médicale » : le registre des examens demandés, aux mêmes états que le laboratoire
/// (demandé, payé, exécuté, validé). Toute la décision vit dans `packages/domaine` (`img_demandes_*`), rejouée sur les vecteurs de l'écran réel.
class EcranDemandesImagerie extends StatelessWidget with EcranMaquette {
  const EcranDemandesImagerie({super.key});

  @override
  String get titre => 'Demandes d’imagerie médicale';

  @override
  String get description =>
      'Le registre des examens demandés, aux mêmes états que le laboratoire : demandé, payé, exécuté, validé.';

  @override
  String get regle =>
      'La demande naît bloquée par le paiement : c’est l’encaissement de SA ligne qui la rend exécutable — la caisse encaisse des examens nommés. Le compte rendu ne se saisit que sur une demande payée, et sa validation (rendu au prescripteur) clôt le circuit. Un examen sans tarif validé est refusé en le nommant — un tiret n’est pas un zéro.';

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final dems = m.collection('demandesImagerie');
    final crs = m.collection('resultatsImagerie');
    return ListenableBuilder(
      listenable: Listenable.merge([dems, crs, m.collection('examensImagerie')]),
      builder: (context, _) {
        final catalogue = catalogueExamens(m);
        final actives = dems.actives;
        final comptes = comptesParEtat(actives);
        const icones = {
          'demandee': LucideIcons.wallet,
          'payee': LucideIcons.scanLine,
          'executee': LucideIcons.pencil,
          'validee': LucideIcons.fileCheck2,
        };
        // La modalité se lit au catalogue ; posée sur la ligne affichée pour que le filtre la trouve, jamais écrite au magasin.
        final lignes = [
          for (final d in actives)
            {
              ...d,
              'modalite': _vrai(d['modalite'])
                  ? d['modalite']
                  : modaliteDemandeDeExamen(catalogue, d['examenCode'])
            }
        ];
        String modLibelle(Fiche r) =>
            modaliteDemandeImagerie(modaliteDemandeDeExamen(catalogue, r['examenCode']))
                .libelle;
        // OUVRIR une demande est un acte de PRESCRIPTION : l'échographiste et le Responsable Radiologie exécutent et saisissent le CR, mais ne prescrit pas.
        final peutOuvrir = c.droit.editer && !gestePeutEcran(c, gesteImagerieExecuter);
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KpiGrilleSigh(kpis: [
                for (final e in etatsImagerie)
                  KpiSigh(
                      libelle: e.libelle,
                      valeur: nombre(comptes[e.id]!),
                      icone: icones[e.id],
                      ton: comptes[e.id]! > 0
                          ? tonImagerie(e.ton)
                          : TonSigh.neutre),
              ]),
              const SizedBox(height: 16),
              TableauSigh(
                titre: 'Registre des demandes',
                taillePage: 12,
                triInitial: 'dateHeure',
                sensInitial: 'desc',
                nomExport: 'demandes-imagerie',
                messageVide:
                    'Aucune demande d’imagerie. Une demande s’ouvre ici ou naît d’une consultation.',
                lignes: lignes,
                filtres: [
                  FiltreTableau(nom: 'modalite', libelle: 'Modalité', options: [
                    for (final x in modalitesDemandeImagerie)
                      OptionChamp(x.code, x.libelle)
                  ]),
                  FiltreTableau(nom: 'statut', libelle: 'État', options: [
                    for (final e in etatsImagerie)
                      OptionChamp(e.id, e.libelle),
                    OptionChamp(etatImagerieAnnulee.id, etatImagerieAnnulee.libelle),
                  ]),
                ],
                colonnes: [
                  ColonneTableau(
                      cle: 'reference',
                      libelle: 'N°',
                      texte: (r) =>
                          '${r['reference']} ${r['factureNumero'] ?? ''} ${_vrai(r['bonM10Numero']) ? 'Bon M10 ${r['bonM10Numero']}' : ''}'.trim(),
                      rendu: (_, r) => Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text('${r['reference']}', style: styleMono),
                                if (_vrai(r['bonM10Numero']))
                                  Text('Bon M10 ${r['bonM10Numero']}',
                                      style: const TextStyle(
                                          fontFamily: 'LiberationMono',
                                          fontSize: 10,
                                          color: JetonsShell.navy700)),
                                if (_vrai(r['factureNumero']))
                                  Text('${r['factureNumero']}',
                                      style: const TextStyle(
                                          fontFamily: 'LiberationMono',
                                          fontSize: 10,
                                          color: JetonsShell.slate400)),
                              ])),
                  ColonneTableau(
                      cle: 'dateHeure',
                      libelle: 'Date',
                      texte: (r) => texteDate(r['dateHeure'])),
                  ColonneTableau(
                      cle: 'patient',
                      libelle: 'Patient',
                      texte: (r) =>
                          '${r['patient']} — ${_vrai(r['patientCode']) ? r['patientCode'] : '—'}'),
                  const ColonneTableau(cle: 'examen', libelle: 'Examen'),
                  ColonneTableau(
                      cle: 'modalite',
                      libelle: 'Modalité',
                      valeur: modLibelle,
                      texte: modLibelle,
                      rendu: (_, r) =>
                          BadgeSigh(modLibelle(r), ton: TonSigh.navy)),
                  const ColonneTableau(
                      cle: 'prescripteur', libelle: 'Prescripteur'),
                  ColonneTableau(
                      cle: 'prix',
                      libelle: 'Tarif',
                      droite: true,
                      texte: (r) => money(r['prix'], avecDevise: false)),
                  ColonneTableau(
                      cle: 'statut',
                      libelle: 'État',
                      valeur: (r) => imgEtatAffiche(r['statut']).libelle,
                      texte: (r) => imgEtatAffiche(r['statut']).libelle,
                      rendu: (_, r) {
                        final e = imgEtatAffiche(r['statut']);
                        return BadgeSigh(e.libelle, ton: tonImagerie(e.ton));
                      }),
                ],
                alClicLigne: (r) => _consulter(context, c, r),
                actionsLigne: (ctx, r) {
                  final cr = compteRenduDeDemande(r, crs.actives);
                  return [
                    if (r['statut'] == 'demandee')
                      // Verrouillé et non masqué : la balle est à la caisse.
                      Opacity(
                          opacity: 0.5,
                          child: BoutonSigh(
                              libelle: 'Saisir le CR',
                              icone: LucideIcons.lock,
                              taille: TailleBouton.sm,
                              variante: VarianteBouton.secondaire,
                              onPressed: () => ToastsSigh.afficher(
                                  ctx, 'Saisie impossible : examen non réglé.',
                                  type: TypeToast.erreur,
                                  detail:
                                      'La caisse doit encaisser la pièce ${r['factureNumero'] ?? ''} d’abord.'))),
                    if ((r['statut'] == 'payee' || r['statut'] == 'executee') &&
                        c.droit.editer)
                      BoutonSigh(
                          libelle: r['statut'] == 'payee'
                              ? 'Saisir le CR'
                              : 'Poursuivre le CR',
                          icone: LucideIcons.filePenLine,
                          taille: TailleBouton.sm,
                          onPressed: () => saisirCompteRendu(ctx, r)),
                    if (r['statut'] == 'executee' && cr != null && c.droit.editer)
                      BoutonSigh(
                          libelle: 'Rendre',
                          icone: LucideIcons.send,
                          taille: TailleBouton.sm,
                          variante: VarianteBouton.secondaire,
                          onPressed: () => rendreCompteRenduEcran(ctx, cr)),
                    // La pièce imprimée du compte rendu (E108 levé) : aperçu, impression et téléchargement (« Enregistrer sous », ouvert sur Téléchargements).
                    if (cr != null)
                      BoutonIcone(icone: LucideIcons.printer, libelle: 'Imprimer le compte rendu', onPressed: () => imprimerCR(ctx, cr)),
                    if (cr != null)
                      BoutonIcone(icone: LucideIcons.fileDown, libelle: 'Télécharger le compte rendu (PDF)', onPressed: () => telechargerCR(ctx, cr)),
                    // ANNULER une demande non réglée avec sa pièce (Direction, 06/12/2026) : le circuit de la caisse (avoir si normalisée, « Sans objet » sinon). ABSENT sans le droit d'annuler.
                    if (r['statut'] == 'demandee' && c.droit.annuler)
                      BoutonIcone(
                          key: Key('img:annuler:${r['id']}'),
                          icone: LucideIcons.ban,
                          libelle: 'Annuler la demande et sa pièce',
                          onPressed: () => annulerDemandeImagerie(ctx, r)),
                  ];
                },
                actions: [
                  if (peutOuvrir)
                    BoutonSigh(
                        libelle: 'Nouvelle demande',
                        icone: LucideIcons.plus,
                        taille: TailleBouton.sm,
                        onPressed: () => _ouvrirDemande(context, c)),
                ],
              ),
            ]);
      },
    );
  }

  void _consulter(
      BuildContext ctx, ContexteEcran c, Fiche r) {
    final cr = compteRenduDeDemande(r, c.magasin.collection('resultatsImagerie').actives);
    afficherTiroir<void>(ctx,
        titre: '${r['examen']}',
        sousTitre: '${r['patient']} — ${r['reference']}',
        // Le compte rendu ENTIER : en-tête, tableau des variables de l'examen, rubriques rédigées (E108 levé le 06/12/2026).
        corps: cr != null
            ? detailCR(c.magasin, cr)
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                DescListeSigh([
                  ('Référence', r['reference']),
                  ('Date', texteDate(r['dateHeure'])),
                  ('Patient', r['patient']),
                  ('Examen', r['examen']),
                  ('Prescripteur', r['prescripteur']),
                  ('Indication', _vrai(r['indication']) ? r['indication'] : '—'),
                  ('Tarif', money(r['prix'])),
                  ('Facture', _vrai(r['factureNumero']) ? r['factureNumero'] : '—'),
                  if (_vrai(r['bonM10Numero'])) ('Bon M10', '${r['bonM10Numero']} — prise en charge du personnel, non fiscalisée'),
                  ('État', imgEtatAffiche(r['statut']).libelle),
                  if (r['statut'] == imgEtatAnnulee) ('Annulation', '${r['motifAnnulation'] ?? ''} — ${r['annuleePar'] ?? ''}'),
                ]),
                if (r['statut'] == 'demandee') ...[
                  const SizedBox(height: 16),
                  NoteSigh(
                      'L’examen attend son règlement : la balle est à la caisse (${_vrai(r['factureNumero']) ? r['factureNumero'] : 'pièce à émettre'}).',
                      ton: TonSigh.attention,
                      icone: LucideIcons.wallet),
                ],
              ]));
  }

  void _ouvrirDemande(BuildContext ctx, ContexteEcran c) => afficherModale<void>(
      ctx,
      titre: 'Nouvelle demande d’imagerie',
      taille: TailleModale.lg,
      // Catalogue vide : l'écran le DIT et montre où le créer, au lieu d'une liste « Examens demandés » muette (Direction, 06/12/2026).
      corps: catalogueExamens(c.magasin).isEmpty
          ? Builder(
              builder: (m) => AvisCatalogueImagerieVide(contexte: c, avantOuverture: () => Navigator.of(m, rootNavigator: true).pop()))
          : _ModaleDemande(contexte: c, ecran: ctx),
      pied: null);
}

class _ModaleDemande extends StatefulWidget {
  const _ModaleDemande({required this.contexte, required this.ecran});
  final ContexteEcran contexte;

  /// Le contexte de l'ÉCRAN : une modale vit au-dessus de la coque, hors du `ContexteEcran` — les messages passent par lui.
  final BuildContext ecran;
  @override
  State<_ModaleDemande> createState() => _EtatModaleDemande();
}

class _EtatModaleDemande extends State<_ModaleDemande> {
  late final ControleurFormulaire _f;

  @override
  void initState() {
    super.initState();
    final m = widget.contexte.magasin;
    // Soignants habilités à prescrire ET personnel saisi en RH (médecin, infirmier, sage-femme), sans doublon (Direction, 06/12/2026) ; la demande porte le NOM.
    final prescripteurs = [for (final p in praticiensPrescripteurs(m)) OptionChamp(p.nom, libellePraticien(p))];
    // Patient du répertoire OU adressé de l'extérieur : une échographie prescrite ailleurs se pratique ici comme une analyse prescrite ailleurs.
    _f = ControleurFormulaire([
      ChampDef(
          nom: 'patientCode',
          libelle: 'Patient (dossier du répertoire)',
          type: TypeChamp.select,
          col: ColChamp.plein,
          options: optionsPatientsImagerie(m),
          aide:
              'Laisser vide pour un patient ADRESSÉ DE L’EXTÉRIEUR — renseigner alors son identité ci-dessous.'),
      const ChampDef.section('Ou patient adressé de l’extérieur (dossier créé ici)'),
      const ChampDef(nom: 'nom', libelle: 'Nom', col: ColChamp.tiers),
      const ChampDef(nom: 'prenom', libelle: 'Prénom(s)', col: ColChamp.tiers),
      const ChampDef(
          nom: 'sexe',
          libelle: 'Sexe',
          type: TypeChamp.select,
          col: ColChamp.tiers,
          options: [OptionChamp('F', 'Féminin'), OptionChamp('M', 'Masculin')]),
      const ChampDef(
          nom: 'naissanceConnue',
          libelle: 'Date de naissance',
          type: TypeChamp.select,
          requis: true,
          recherche: false,
          options: [
            OptionChamp('date', 'Connue — la saisir'),
            OptionChamp('age', 'Inconnue — indiquer l’âge déclaré')
          ]),
      ChampDef(
          nom: 'dateNaissance',
          libelle: 'Date de naissance',
          type: TypeChamp.date,
          condition: (controle: 'naissanceConnue', quand: ['date']),
          valider: (v, _) {
            final d = DateTime.tryParse('$v');
            return d != null && d.isAfter(widget.contexte.aujourdhui)
                ? 'La date ne peut pas être dans le futur.'
                : null;
          }),
      ChampDef(
          nom: 'age',
          libelle: 'Âge déclaré (ans)',
          type: TypeChamp.nombre,
          condition: (controle: 'naissanceConnue', quand: ['age']),
          valider: (v, _) {
            final n = num.tryParse('$v');
            return n == null || n < 0 || n > 120
                ? 'Âge compris entre 0 et 120 ans.'
                : null;
          }),
      const ChampDef(nom: 'telephone', libelle: 'Téléphone', type: TypeChamp.tel),
      const ChampDef(nom: 'residence', libelle: 'Quartier / résidence'),
      const ChampDef.section('L’examen demandé'),
      ChampDef(
          nom: 'examens',
          libelle: 'Examens demandés',
          type: TypeChamp.multiselect,
          requis: true,
          col: ColChamp.tiers,
          options: [
            for (final x in catalogueExamens(m))
              OptionChamp('${x['code']}', '${x['label']}')
          ]),
      ChampDef(
          nom: 'prescripteur',
          libelle: 'Prescripteur',
          type: TypeChamp.select,
          requis: true,
          col: ColChamp.tiers,
          options: [
            ...prescripteurs,
            const OptionChamp(prescripteurExterneImagerie,
                '— Prescripteur extérieur à la clinique —')
          ]),
      const ChampDef(
          nom: 'prescripteurExterne',
          libelle: 'Prescripteur extérieur — nom, qualification et structure',
          col: ColChamp.tiers,
          condition: (controle: 'prescripteur', quand: [prescripteurExterneImagerie])),
      const ChampDef(
          nom: 'indication',
          libelle: 'Indication',
          type: TypeChamp.textarea,
          requis: true,
          col: ColChamp.plein,
          lignes: 2),
      const ChampDef(
          nom: 'urgent',
          libelle: 'Examen urgent',
          type: TypeChamp.case_,
          col: ColChamp.plein),
      // ENVOI PAR BON M10 (Direction, 06/12/2026) : un agent ou un ayant droit muni d'un bon de prise en charge du personnel ne passe pas par la caisse ; le bon (NON
      // FISCALISÉ) est vérifié par le module M10 et la demande naît réglée, sans facture.
      const ChampDef.section('Prise en charge'),
      const ChampDef(
          nom: 'priseEnCharge',
          libelle: 'Règlement',
          type: TypeChamp.select,
          requis: true,
          recherche: false,
          col: ColChamp.demi,
          options: [
            OptionChamp('caisse', 'Facture à la caisse (patient ou tiers payant)'),
            OptionChamp('bon', 'Bon M10 du personnel (non fiscalisé)'),
          ]),
      const ChampDef(
          nom: 'bonM10',
          libelle: 'Bon M10 — contenu du QR interne ou numéro',
          col: ColChamp.demi,
          aide: 'Le bon émis par l’assurance du personnel pour ce patient et cet examen.',
          condition: (controle: 'priseEnCharge', quand: ['bon'])),
    ], {
      'naissanceConnue': 'date',
      'priseEnCharge': 'caisse',
    });
  }

  @override
  void dispose() {
    _f.dispose();
    super.dispose();
  }

  void _emettre() {
    final c = widget.contexte;
    final m = c.magasin;
    final v = _f.valider();
    if (v == null) {
      ToastsSigh.afficher(widget.ecran, 'Le formulaire comporte des erreurs.',
          type: TypeToast.erreur);
      return;
    }
    final code = '${v['patientCode'] ?? ''}';
    final pt = code.isEmpty
        ? null
        : m
            .collection('patients')
            .actives
            .where((x) => x['code'] == code)
            .firstOrNull;
    if (code.isNotEmpty && pt == null) {
      ToastsSigh.afficher(widget.ecran, 'Patient introuvable.',
          type: TypeToast.erreur);
      return;
    }
    if (pt == null &&
        ('${v['nom'] ?? ''}'.trim().isEmpty ||
            '${v['prenom'] ?? ''}'.trim().isEmpty)) {
      // Un refus qui NOMME ce qui manque : sans identité, le compte rendu ne peut être ni remis ni retrouvé.
      ToastsSigh.afficher(widget.ecran, refusIdentiteImagerie,
          type: TypeToast.erreur);
      return;
    }
    final patients = m.collection('patients');
    final demandes = m.collection('demandesImagerie');
    final maintenant = c.aujourdhui.toIso8601String();
    if (v['priseEnCharge'] == 'bon') {
      _emettreParBon(v, pt);
      return;
    }
    final OuvertureImagerie r;
    try {
      r = ouvrirDemandeImagerie(
        examens: [for (final x in (v['examens'] as List)) '$x'],
        catalogue: catalogueExamens(m),
        patients: patients.toutes,
        couvertures: m.collection('couverturesAssurance').actives,
        demandesExistantes: demandes.toutes,
        facturesExistantes: m.collection('factures').toutes,
        prixDe: prixDepuisMagasin(m, c.aujourdhui),
        nouvelId: nouvelIdImagerie,
        date: maintenant,
        maintenant: maintenant,
        patientId: pt == null ? null : '${pt['id']}',
        nom: v['nom'] as String?,
        prenom: v['prenom'] as String?,
        sexe: v['sexe'] as String?,
        dateNaissance: v['naissanceConnue'] == 'date' ? v['dateNaissance'] as String? : null,
        age: v['naissanceConnue'] == 'age' ? v['age'] : null,
        telephone: v['telephone'] as String?,
        residence: v['residence'] as String?,
        prescripteur: nomPrescripteurImagerie(v['prescripteur'], v['prescripteurExterne']),
        indication: v['indication'] as String?,
        urgent: v['urgent'] == true,
        origine: pt != null ? 'consultation' : 'externe',
      );
    } on RefusImagerie catch (e) {
      // Les demandes déjà créées sont écrites puis ARCHIVÉES (RG-14) : le numéro qu'elles ont consommé ne se réutilise pas.
      for (final a in e.archivees) {
        demandes.inserer({...a, 'statut': 'actif'}, prefixe: 'IME');
        demandes.archiver(a['id']);
      }
      ToastsSigh.afficher(widget.ecran, e.message, type: TypeToast.erreur);
      return;
    }
    if (r.dossierCree) patients.inserer(r.patient, prefixe: 'PAT');
    for (final d in r.demandes) {
      demandes.inserer(d, prefixe: 'IME');
    }
    m.collection('factures').inserer(avecServiceDesLignes(m, r.facture), prefixe: 'FAC');
    m.collection('taches').inserer(r.tacheEncaissement, prefixe: 'TCH');
    m.collection('taches').inserer(r.tacheExamen, prefixe: 'TCH');
    m.collection('notifications').inserer(r.notification, prefixe: 'NOT');
    final t = messageDemandeEmise(
        examens: r.demandes.length,
        facture: '${r.facture['numero']}',
        dossier: pt == null ? '${r.patient['code']}' : null);
    Navigator.of(context).pop();
    ToastsSigh.afficher(widget.ecran, t.message,
        type: TypeToast.succes,
        detail: t.detail,
        duree: const Duration(seconds: 8));
  }

  /// La voie du BON M10 : un patient du répertoire (le bénéficiaire du bon), chaque examen porté par le bon, vérifié par le module M10 ; aucune facture, aucune tâche de caisse.
  void _emettreParBon(Map<String, Object?> v, Fiche? pt) {
    final c = widget.contexte;
    final m = c.magasin;
    if (pt == null) {
      ToastsSigh.afficher(widget.ecran, 'IMG_BON_PATIENT_REQUIS : un bon M10 couvre un agent ou un ayant droit qui a son dossier.', type: TypeToast.erreur,
          detail: 'Choisir le dossier du bénéficiaire du bon dans le répertoire.');
      return;
    }
    final saisie = '${v['bonM10'] ?? ''}'.trim();
    if (saisie.isEmpty) {
      ToastsSigh.afficher(widget.ecran, 'IMG_BON_REQUIS : le numéro du bon M10 (ou le contenu de son QR) est obligatoire.', type: TypeToast.erreur,
          detail: 'Lire le QR du ticket du bon, ou saisir son numéro.');
      return;
    }
    final catalogue = catalogueExamens(m);
    final codes = [for (final x in (v['examens'] as List)) '$x'];
    // Tout est contrôlé AVANT d'écrire : un examen que le bon ne porte pas refuse l'envoi entier (refus nommé), rien n'est écrit.
    final examens = [for (final code in codes) catalogue.where((x) => x['code'] == code).firstOrNull];
    final bon = AssurancePersonnelPoste(m).bonParQr(saisie);
    final prises = [...m.collection('demandesImagerie').actives];
    for (final ex in examens) {
      final refus = ex == null
          ? const RefusParcoursImagerie('EXAMEN_INCONNU', 'Examen absent du catalogue d’imagerie.', 'Choisir un examen du catalogue.')
          : imgRefusBonPourExamen(bon: bon, patientId: '${pt['id']}', examen: ex, demandes: prises);
      if (refus != null) {
        ToastsSigh.afficher(widget.ecran, '${refus.code} : ${refus.motif}', type: TypeToast.erreur, detail: refus.geste, duree: const Duration(seconds: 10));
        return;
      }
    }
    final emises = <Fiche>[];
    for (final ex in examens) {
      final r = bonPourExamen(widget.ecran, c, saisie: saisie, patientId: '${pt['id']}', examen: ex!);
      if (r == null) break;
      emises.add(ecrireDemandeParBon(c,
          bon: r.bon,
          ligne: r.ligne,
          examen: ex,
          patient: pt,
          prescripteur: nomPrescripteurImagerie(v['prescripteur'], v['prescripteurExterne']),
          indication: v['indication'] as String?,
          urgent: v['urgent'] == true));
    }
    if (emises.isEmpty) return;
    Navigator.of(context).pop();
    ToastsSigh.afficher(widget.ecran, 'Demande émise par bon M10 — ${emises.length} examen(s).',
        type: TypeToast.succes, detail: 'Bon ${emises.first['bonM10Numero']} : examen exécutable sans passage en caisse (non fiscalisé).', duree: const Duration(seconds: 8));
  }

  @override
  Widget build(BuildContext context) =>
      Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        FormulaireSigh(controleur: _f),
        const SizedBox(height: 16),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          BoutonSigh(
              libelle: 'Annuler',
              variante: VarianteBouton.secondaire,
              onPressed: () => Navigator.of(context).pop()),
          const SizedBox(width: 8),
          BoutonSigh(
              libelle: 'Émettre la demande',
              icone: LucideIcons.send,
              onPressed: _emettre),
        ]),
      ]);
}
