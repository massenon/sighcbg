import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../impression/apercu.dart';
import '../../impression/piece.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../../shell/gestes_ecran.dart';
import 'rhb_commun.dart';
import 'rhc_assurance_service.dart';
import 'rhe_commun.dart';

/// LES QUATRE ÉCRANS HYBRIDES (Direction, 06/12/2026) : l'existant est GARDÉ, ces sections s'y AJOUTENT.
///   • Sanctions            → [RheDiscipline] : saisie disciplinaire (avertissement, blâme, mise à pied), courrier, réponse de l'agent ;
///   • Événements           → [RheCarriere] : promotion, mise à la retraite, fin de contrat, alertes RH ; [rheAjouterAyantDroit] depuis un mariage ou une naissance ;
///   • Frais de participation → [RheFormations] : formations et congrès (demandé, approuvé, payé, pièce) ;
///   • Sécurité & entretien → [RheHygiene] : bionettoyage, DASRI, rondes, liste de contrôle horodatée, incidents.

/// LA CONFIDENTIALITÉ DU REGISTRE DISCIPLINAIRE : il s'ouvre au geste réservé « Consulter la carrière d'un agent » (le dossier disciplinaire fait partie de la carrière). Sans lui,
/// l'onglet est ABSENT. Hors coque (matrice non branchée), rien n'est masqué.
bool rheVoitDiscipline(ContexteEcran c) => c.donnees == null || gestePeutEcran(c, gesteRhConsulterCarriere);

// =====================================================================================================================
// SANCTIONS DISCIPLINAIRES
// =====================================================================================================================

class RheDiscipline extends StatelessWidget {
  const RheDiscipline({super.key});

  @override
  Widget build(BuildContext context) => RhbEcoute(collections: const [rh2ColSanctions, 'personnel'], construire: _corps);

  Widget _corps(BuildContext context, ContexteEcran c) {
    final l = rhbActives(c, rh2ColSanctions);
    return rhbEspace([
      const NoteSigh(
          'Registre confidentiel : il n’est ouvert qu’aux profils habilités à consulter la carrière d’un agent. Une sanction disciplinaire s’ajoute aux retenues d’évaluation, elle ne les remplace pas ; elle n’entraîne ici aucune retenue sur le salaire.',
          ton: TonSigh.attention,
          icone: LucideIcons.lock),
      TableauSigh(
        key: const Key('rhe:discipline'),
        archivage: ArchivageLot(collection: c.magasin.collection(rh2ColSanctions), droit: c.droit.annuler, archiver: effetArchivageAvecMotif(c.magasin.collection(rh2ColSanctions)), entite: 'sanction'),
        titre: 'Sanctions disciplinaires',
        lignes: l,
        taillePage: 15,
        triInitial: 'dateFaits',
        sensInitial: 'desc',
        nomExport: 'sanctions-disciplinaires',
        proposerImport: false,
        messageVide: 'Aucune sanction disciplinaire enregistrée.',
        actions: [
          if (c.droit.editer)
            BoutonSigh(key: const Key('rhe:discipline-nouvelle'), libelle: 'Nouvelle sanction disciplinaire', icone: LucideIcons.plus, taille: TailleBouton.sm, onPressed: () => _saisir(context, c)),
        ],
        actionsLigne: (ctx, s) => [
          BoutonIcone(icone: LucideIcons.printer, libelle: 'Courrier de notification', onPressed: () => afficherApercu(ctx, rheCourrierSanction(c, s))),
          if (c.droit.editer && '${s['reponseLe'] ?? ''}'.isEmpty) BoutonIcone(icone: LucideIcons.messageSquareReply, libelle: 'Joindre la réponse de l’agent', onPressed: () => _reponse(ctx, c, s)),
          if (c.droit.annuler)
            BoutonIcone(icone: LucideIcons.archive, libelle: 'Archiver la sanction', onPressed: () => rheArchiver(ctx, c, rh2ColSanctions, s, entite: 'Sanction disciplinaire', reference: '${s['reference']}')),
        ],
        colonnes: [
          rheCol('reference', 'N°', (s) => '${s['reference']}', mono: true),
          rheCol('dateFaits', 'Date des faits', (s) => rheDate(s['dateFaits'])),
          rheCol('employe', 'Agent', (s) => rheNomAgent(c.magasin, s['employeId'])),
          ColonneTableau(cle: 'type', libelle: 'Sanction', texte: (s) => rh2Libelle(rh2TypesSanction, s['type']), rendu: (_, s) => rheBadge(rh2TypesSanction, s['type'])),
          rheCol('motif', 'Motif', (s) => '${s['motif'] ?? ''}'),
          rheCol('duree', 'Durée', (s) => s['type'] == 'mise_a_pied' ? '${s['dureeJours']} j. dès le ${rheDate(s['dateDebut'])}' : '—'),
          ColonneTableau(
              cle: 'reponse',
              libelle: 'Réponse de l’agent',
              texte: (s) => '${s['reponseLe'] ?? ''}'.isEmpty ? 'Non jointe' : 'Jointe le ${rheDate(s['reponseLe'])}',
              rendu: (_, s) => '${s['reponseLe'] ?? ''}'.isEmpty ? const BadgeSigh('Non jointe', ton: TonSigh.neutre) : BadgeSigh('Jointe le ${rheDate(s['reponseLe'])}', ton: TonSigh.info)),
        ],
      ),
    ]);
  }

  void _saisir(BuildContext ctx, ContexteEcran c) {
    const siMiseAPied = (controle: 'type', quand: ['mise_a_pied']);
    rheSaisir(ctx,
        titre: 'Nouvelle sanction disciplinaire',
        sousTitre: 'Avertissement, blâme ou mise à pied. Le courrier de notification s’imprime ensuite.',
        taille: TailleModale.lg,
        cle: const Key('rhe:discipline-ok'),
        champs: [
          ChampDef(nom: 'employeId', libelle: 'Agent', type: TypeChamp.select, requis: true, recherche: true, col: ColChamp.plein, options: rheOptionsAgents(c.magasin)),
          ChampDef(nom: 'type', libelle: 'Sanction', type: TypeChamp.select, requis: true, options: rheOptions(rh2TypesSanction)),
          const ChampDef(nom: 'dateFaits', libelle: 'Date des faits', type: TypeChamp.date, requis: true),
          const ChampDef(nom: 'motif', libelle: 'Motif (faits reprochés)', type: TypeChamp.textarea, lignes: 3, requis: true, col: ColChamp.plein),
          const ChampDef(nom: 'dureeJours', libelle: 'Durée de la mise à pied (jours)', type: TypeChamp.nombre, condition: siMiseAPied, aide: 'Se saisit : aucune durée n’est proposée.'),
          const ChampDef(nom: 'dateDebut', libelle: 'Début de la mise à pied', type: TypeChamp.date, condition: siMiseAPied),
        ],
        initial: {'employeId': '', 'type': '', 'dateFaits': '', 'motif': '', 'dureeJours': '', 'dateDebut': ''},
        succes: 'Sanction disciplinaire enregistrée.',
        enregistrer: (v) {
          final r = rh2ControlerSanction(v, aujourdhui: rheAujourdhui(c));
          if (r != null) return r;
          final col = c.magasin.collection(rh2ColSanctions);
          final agent = rheAgent(c.magasin, v['employeId']);
          col.inserer({
            'statut': 'actif',
            'reference': rheReference(c, 'rh.sanctions-disciplinaires', col.toutes),
            'employeId': v['employeId'],
            'matricule': agent?['matricule'],
            'service': agent?['service'],
            'type': v['type'],
            'dateFaits': v['dateFaits'],
            'motif': '${v['motif']}'.trim(),
            if (v['type'] == 'mise_a_pied') ...{'dureeJours': rhaNum(v['dureeJours']).toInt(), 'dateDebut': v['dateDebut']},
            'prononceeLe': rheAujourdhui(c),
            'prononceePar': rheAuteur(c),
          }, prefixe: 'SDI');
          return null;
        });
  }

  void _reponse(BuildContext ctx, ContexteEcran c, Fiche s) {
    rheSaisir(ctx,
        titre: 'Réponse de l’agent',
        sousTitre: '${s['reference']} — ${rheNomAgent(c.magasin, s['employeId'])}',
        note: 'La réponse se joint une seule fois : elle ne se réécrit pas. La pièce elle-même se numérise au dossier de l’agent ; sa référence se saisit ici.',
        champs: const [
          ChampDef(nom: 'date', libelle: 'Date de la réponse', type: TypeChamp.date, requis: true),
          ChampDef(nom: 'piece', libelle: 'Référence de la pièce'),
          ChampDef(nom: 'texte', libelle: 'Réponse de l’agent', type: TypeChamp.textarea, lignes: 4, col: ColChamp.plein),
        ],
        initial: {'date': rheAujourdhui(c), 'piece': '', 'texte': ''},
        libelle: 'Joindre la réponse',
        succes: 'Réponse de l’agent jointe.',
        enregistrer: (v) {
          final r = rh2ControlerReponseAgent(s, texte: v['texte'], date: v['date'], piece: v['piece']);
          if (r != null) return r;
          c.magasin.collection(rh2ColSanctions).mettreAJour(s['id'], {'reponseLe': v['date'], 'reponseTexte': '${v['texte'] ?? ''}'.trim(), 'reponsePiece': '${v['piece'] ?? ''}'.trim(), 'reponseJointePar': rheAuteur(c)});
          return null;
        });
  }
}

/// LE COURRIER de notification d'une sanction disciplinaire, signé « La Direction ».
PieceA4 rheCourrierSanction(ContexteEcran c, Fiche s) {
  final nom = rheNomAgent(c.magasin, s['employeId']);
  final type = rh2Libelle(rh2TypesSanction, s['type']);
  return rhbPiece(c,
      titre: 'Notification de sanction disciplinaire',
      sousTitre: '${s['reference']} — $type',
      cartouche: [
        ('Agent', nom),
        ('Matricule', '${s['matricule'] ?? '—'}'),
        ('Service', '${s['service'] ?? '—'}'),
        ('Sanction', type),
        ('Date des faits', rheDate(s['dateFaits'])),
        ('Prononcée le', rheDate(s['prononceeLe'])),
      ],
      blocs: [
        BlocTexte('Il vous est notifié la sanction disciplinaire suivante : $type.', gras: true),
        BlocTexte('Faits reprochés (${rheDate(s['dateFaits'])}) : ${s['motif']}'),
        if (s['type'] == 'mise_a_pied') BlocTexte('La mise à pied est de ${s['dureeJours']} jour(s), à compter du ${rheDate(s['dateDebut'])}.'),
        const BlocTexte('Vous pouvez faire connaître vos observations par écrit à la Direction ; votre réponse sera jointe à votre dossier.', italique: true),
        if ('${s['reponseLe'] ?? ''}'.isNotEmpty)
          BlocTexte('Réponse de l’agent, jointe le ${rheDate(s['reponseLe'])}${'${s['reponsePiece'] ?? ''}'.isEmpty ? '' : ' (pièce ${s['reponsePiece']})'} : ${'${s['reponseTexte'] ?? ''}'.isEmpty ? 'voir la pièce.' : s['reponseTexte']}'),
      ],
      signatures: [Signature('L’Agent', nom: nom, mention: 'Reçu notification le', nomFige: true), rhbSignDaf]);
}

// =====================================================================================================================
// ÉVÉNEMENTS DE CARRIÈRE ET ALERTES RH
// =====================================================================================================================

class RheCarriere extends StatelessWidget {
  const RheCarriere({super.key});

  @override
  Widget build(BuildContext context) => RhbEcoute(collections: const [rh2ColCarriere, 'personnel'], construire: _corps);

  Widget _corps(BuildContext context, ContexteEcran c) {
    final l = rhbActives(c, rh2ColCarriere);
    final alertes = rh2AlertesCarriere(l, aujourdhui: rheAujourdhui(c), horizonJours: rheHorizonsContrat(c).last);
    return rhbEspace([
      if (alertes.isNotEmpty)
        NoteSigh(
            key: const Key('rhe:alertes-rh'),
            'Alerte RH : ${alertes.length} événement(s) de carrière à traiter — ${[
              for (final a in alertes)
                '${rh2Libelle(rh2NaturesCarriere, a.fiche['nature'])} de ${rheNomAgent(c.magasin, a.fiche['beneficiaireId'])} (${a.retard ? 'échu depuis le' : 'le'} ${rheDate(a.fiche['date'])})'
            ].join(' ; ')}.',
            ton: alertes.any((a) => a.retard) ? TonSigh.danger : TonSigh.attention,
            icone: LucideIcons.bellRing),
      TableauSigh(
        key: const Key('rhe:carriere'),
        archivage: ArchivageLot(collection: c.magasin.collection(rh2ColCarriere), droit: c.droit.annuler, archiver: effetArchivageAvecMotif(c.magasin.collection(rh2ColCarriere)), entite: 'événement de carrière'),
        titre: 'Événements de carrière',
        lignes: l,
        taillePage: 10,
        triInitial: 'date',
        sensInitial: 'desc',
        nomExport: 'evenements-carriere',
        proposerImport: false,
        messageVide: 'Aucun événement de carrière enregistré.',
        indiceVide: 'Promotion, mise à la retraite, fin de contrat : ils n’engendrent aucune participation du personnel.',
        actions: [
          if (c.droit.editer)
            BoutonSigh(key: const Key('rhe:carriere-nouveau'), libelle: 'Événement de carrière', icone: LucideIcons.plus, taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => _saisir(context, c)),
        ],
        actionsLigne: (ctx, e) => [
          if (c.droit.editer && '${e['traiteLe'] ?? ''}'.isEmpty)
            BoutonIcone(
                icone: LucideIcons.check,
                libelle: 'Marquer traité',
                onPressed: () {
                  c.magasin.collection(rh2ColCarriere).mettreAJour(e['id'], {'traiteLe': rheAujourdhui(c), 'traitePar': rheAuteur(c)});
                  ToastsSigh.afficher(ctx, 'Événement marqué traité.', type: TypeToast.succes);
                }),
          if (c.droit.annuler)
            BoutonIcone(icone: LucideIcons.archive, libelle: 'Archiver l’événement de carrière', onPressed: () => rheArchiver(ctx, c, rh2ColCarriere, e, entite: 'Événement de carrière', reference: '${e['reference']}')),
        ],
        colonnes: [
          rheCol('reference', 'N°', (e) => '${e['reference']}', mono: true),
          rheCol('date', 'Date d’effet', (e) => rheDate(e['date'])),
          ColonneTableau(cle: 'nature', libelle: 'Nature', texte: (e) => rh2Libelle(rh2NaturesCarriere, e['nature']), rendu: (_, e) => rheBadge(rh2NaturesCarriere, e['nature'])),
          rheCol('agent', 'Agent', (e) => rheNomAgent(c.magasin, e['beneficiaireId'])),
          rheCol('detail', 'Détail', (e) => [if ('${e['nouveauPoste'] ?? ''}'.isNotEmpty) 'Nouveau poste : ${e['nouveauPoste']}', if ('${e['observation'] ?? ''}'.isNotEmpty) '${e['observation']}'].join(' — ')),
          ColonneTableau(
              cle: 'suivi',
              libelle: 'Suivi',
              texte: (e) => '${e['traiteLe'] ?? ''}'.isEmpty ? 'À traiter' : 'Traité le ${rheDate(e['traiteLe'])}',
              rendu: (_, e) => '${e['traiteLe'] ?? ''}'.isEmpty ? const BadgeSigh('À traiter', ton: TonSigh.attention) : BadgeSigh('Traité le ${rheDate(e['traiteLe'])}', ton: TonSigh.succes)),
        ],
      ),
    ]);
  }

  void _saisir(BuildContext ctx, ContexteEcran c) {
    rheSaisir(ctx,
        titre: 'Événement de carrière',
        sousTitre: 'Aucune participation du personnel n’est engendrée ; les Ressources humaines sont alertées jusqu’à ce que l’événement soit marqué traité.',
        cle: const Key('rhe:carriere-ok'),
        champs: [
          ChampDef(nom: 'nature', libelle: 'Nature', type: TypeChamp.select, requis: true, options: rheOptions(rh2NaturesCarriere)),
          const ChampDef(nom: 'date', libelle: 'Date d’effet', type: TypeChamp.date, requis: true),
          ChampDef(nom: 'beneficiaireId', libelle: 'Agent', type: TypeChamp.select, requis: true, recherche: true, col: ColChamp.plein, options: rheOptionsAgents(c.magasin)),
          const ChampDef(nom: 'nouveauPoste', libelle: 'Nouveau poste', col: ColChamp.plein, condition: (controle: 'nature', quand: ['promotion'])),
          const ChampDef(nom: 'observation', libelle: 'Observation', type: TypeChamp.textarea, lignes: 2, col: ColChamp.plein),
        ],
        initial: {'nature': '', 'date': '', 'beneficiaireId': '', 'nouveauPoste': '', 'observation': ''},
        succes: 'Événement de carrière enregistré.',
        enregistrer: (v) {
          final r = rh2ControlerEvenementCarriere(v);
          if (r != null) return r;
          final col = c.magasin.collection(rh2ColCarriere);
          col.inserer({
            'statut': 'actif',
            'reference': rheReference(c, 'rh.evenements-carriere', col.toutes),
            'nature': v['nature'],
            'date': v['date'],
            'beneficiaireId': v['beneficiaireId'],
            if (v['nature'] == 'promotion') 'nouveauPoste': '${v['nouveauPoste']}'.trim(),
            'observation': '${v['observation'] ?? ''}'.trim(),
            '_creePar': rheAuteur(c),
            '_creeLe': rheInstant(c),
          }, prefixe: 'ECA');
          return null;
        });
  }
}

/// « AJOUTER COMME AYANT DROIT M10 » depuis un mariage ou une naissance : le lien est proposé par la nature de l'événement, le dossier patient du membre se choisit, et l'ajout
/// passe PAR LA FONCTION M10 (`AssurancePersonnelPoste.ajouterMembre`) — ses contrôles (quotas, âge, droits clos, doublon) et ses refus sont les siens.
void rheAjouterAyantDroit(BuildContext ctx, ContexteEcran c, Fiche evenement) {
  final lien = rh2LienAyantDroitDe(evenement['nature']);
  final agentId = '${evenement['beneficiaireId'] ?? ''}';
  if (lien == null || agentId.isEmpty) return;
  final patients = c.magasin.collection('patients').actives;
  final ctl = ControleurFormulaire([
    ChampDef(nom: 'patientId', libelle: 'Dossier patient du membre', type: TypeChamp.select, recherche: true, requis: true, col: ColChamp.plein, options: [
      for (final p in patients)
        if ('${p['personnelId'] ?? ''}' != agentId) OptionChamp('${p['id']}', '${p['code']} — ${p['nom']} ${p['prenom'] ?? ''}'),
    ]),
    const ChampDef(nom: 'justificatifIntitule', libelle: 'Justificatif : intitulé de la pièce', col: ColChamp.plein),
  ], {'patientId': '', 'justificatifIntitule': ''});
  afficherModale<void>(ctx,
      titre: 'Ajouter comme ayant droit M10',
      sousTitre: '${rheNomAgent(c.magasin, agentId)} — ${apLibellesLiens[lien] ?? lien}',
      corps: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        const NoteSigh('Le membre doit avoir son propre dossier patient. S’il n’en a pas, le créer à « Assurance du personnel », fiche de l’agent, « Ajouter un ayant droit ».'),
        const SizedBox(height: 12),
        FormulaireSigh(controleur: ctl),
      ]),
      pied: (fermer) => [
            BoutonSigh(libelle: 'Annuler', variante: VarianteBouton.secondaire, onPressed: fermer),
            BoutonSigh(
                key: const Key('rhe:ayant-droit-ok'),
                libelle: 'Ajouter',
                icone: LucideIcons.userPlus,
                onPressed: () {
                  final v = ctl.valider();
                  if (v == null) return;
                  final r = AssurancePersonnelPoste(c.magasin)
                      .ajouterMembre(agentId, {'patientId': v['patientId'], 'lien': lien, 'justificatifIntitule': v['justificatifIntitule']}, date: c.aujourdhui, auteur: rheAuteur(c));
                  if (r.refus != null) return rheRefusM10(ctx, r.refus!);
                  c.magasin.collection('evenements').mettreAJour(evenement['id'], {'ayantDroitAjouteLe': rheAujourdhui(c)}, journaliser: false);
                  fermer();
                  ToastsSigh.afficher(ctx, 'Ayant droit ajouté à l’assurance du personnel.', type: TypeToast.succes);
                  for (final w in r.avertissements) {
                    ToastsSigh.afficher(ctx, 'Justificatif à compléter.', type: TypeToast.attention, detail: w);
                  }
                }),
          ]);
}

// =====================================================================================================================
// FORMATIONS ET CONGRÈS
// =====================================================================================================================

class RheFormations extends StatelessWidget {
  const RheFormations({super.key});

  @override
  Widget build(BuildContext context) => RhbEcoute(collections: const [rh2ColFormations, 'personnel'], construire: _corps);

  Widget _corps(BuildContext context, ContexteEcran c) {
    final l = rhbActives(c, rh2ColFormations);
    final b = rh2BilanFormations(l);
    return rhbEspace([
      KpiGrilleSigh(kpis: [
        KpiSigh(libelle: 'Demandes en attente', valeur: nombre(b.enAttente), icone: LucideIcons.hourglass, ton: TonSigh.attention, indice: money(b.demande)),
        KpiSigh(libelle: 'Approuvé, à payer', valeur: money(b.approuve), icone: LucideIcons.badgeCheck, ton: TonSigh.info),
        KpiSigh(libelle: 'Payé', valeur: money(b.paye), icone: LucideIcons.handCoins, ton: TonSigh.succes),
      ]),
      TableauSigh(
        key: const Key('rhe:formations'),
        archivage: ArchivageLot(
            collection: c.magasin.collection(rh2ColFormations),
            droit: c.droit.annuler,
            archiver: effetArchivageAvecMotif(c.magasin.collection(rh2ColFormations)),
            entite: 'demande de formation',
            // Comme la ligne : une demande déjà payée ne s'archive pas.
            refuser: (f) => f['etat'] == 'paye' ? const RefusArchivage(code: 'FORMATION_PAYEE', motif: 'Une demande déjà payée ne s’archive pas.', geste: 'La garder au registre.') : null),
        titre: 'Formations & congrès',
        lignes: l,
        taillePage: 15,
        triInitial: 'dateDebut',
        sensInitial: 'desc',
        nomExport: 'formations-congres',
        proposerImport: false,
        messageVide: 'Aucune demande de formation ou de congrès.',
        actions: [
          if (c.droit.editer) BoutonSigh(key: const Key('rhe:formation-nouvelle'), libelle: 'Nouvelle demande', icone: LucideIcons.plus, taille: TailleBouton.sm, onPressed: () => _saisir(context, c)),
        ],
        actionsLigne: (ctx, f) {
          final etat = '${f['etat'] ?? 'demande'}';
          return [
            if (c.droit.editer && etat == 'demande') BoutonIcone(icone: LucideIcons.badgeCheck, libelle: 'Approuver la demande', onPressed: () => _approuver(ctx, c, f)),
            if (c.droit.editer && etat == 'demande') BoutonIcone(icone: LucideIcons.ban, libelle: 'Refuser la demande', onPressed: () => _refuser(ctx, c, f)),
            if (c.droit.editer && etat == 'approuve') BoutonIcone(icone: LucideIcons.handCoins, libelle: 'Enregistrer le paiement', onPressed: () => _payer(ctx, c, f)),
            if (c.droit.annuler && etat != 'paye')
              BoutonIcone(icone: LucideIcons.archive, libelle: 'Archiver la demande', onPressed: () => rheArchiver(ctx, c, rh2ColFormations, f, entite: 'Formation ou congrès', reference: '${f['reference']}')),
          ];
        },
        colonnes: [
          rheCol('reference', 'N°', (f) => '${f['reference']}', mono: true),
          rheCol('type', 'Type', (f) => rh2Libelle(rh2TypesFormation, f['type'])),
          rheCol('intitule', 'Intitulé', (f) => '${f['intitule']}'),
          rheCol('agent', 'Agent', (f) => rheNomAgent(c.magasin, f['employeId'])),
          rheCol('dateDebut', 'Dates', (f) => rh2Jour(f['dateFin']).isEmpty ? rheDate(f['dateDebut']) : '${rheDate(f['dateDebut'])} → ${rheDate(f['dateFin'])}'),
          rheCol('montantDemande', 'Demandé', (f) => money(f['montantDemande'], avecDevise: false), droite: true),
          rheCol('montantApprouve', 'Approuvé', (f) => f['montantApprouve'] == null ? '—' : money(f['montantApprouve'], avecDevise: false), droite: true),
          rheCol('montantPaye', 'Payé', (f) => f['montantPaye'] == null ? '—' : money(f['montantPaye'], avecDevise: false), droite: true),
          rheCol('pieceReference', 'Pièce', (f) => '${f['pieceReference'] ?? '—'}'),
          ColonneTableau(cle: 'etat', libelle: 'État', texte: (f) => rh2Libelle(rh2EtatsFormation, f['etat'] ?? 'demande'), rendu: (_, f) => rheBadge(rh2EtatsFormation, f['etat'] ?? 'demande')),
        ],
      ),
      const NoteSigh('Circuit : demandé, approuvé (jamais par l’auteur de la demande), payé sur pièce justificative. Ces frais ne sont pas des cotisations : ils ne transitent pas par les participations du personnel.'),
    ]);
  }

  void _transition(ContexteEcran c, Fiche f, ({RefusRh2? refus, Fiche patch}) r) {
    if (r.refus == null) c.magasin.collection(rh2ColFormations).mettreAJour(f['id'], r.patch);
  }

  void _saisir(BuildContext ctx, ContexteEcran c) {
    rheSaisir(ctx,
        titre: 'Demande de formation ou de congrès',
        taille: TailleModale.lg,
        cle: const Key('rhe:formation-ok'),
        champs: [
          ChampDef(nom: 'employeId', libelle: 'Agent', type: TypeChamp.select, requis: true, recherche: true, col: ColChamp.plein, options: rheOptionsAgents(c.magasin)),
          ChampDef(nom: 'type', libelle: 'Type', type: TypeChamp.select, requis: true, options: rheOptions(rh2TypesFormation)),
          const ChampDef(nom: 'organisme', libelle: 'Organisme'),
          const ChampDef(nom: 'intitule', libelle: 'Intitulé', requis: true, col: ColChamp.plein),
          const ChampDef(nom: 'dateDebut', libelle: 'Début', type: TypeChamp.date, requis: true),
          const ChampDef(nom: 'dateFin', libelle: 'Fin', type: TypeChamp.date),
          const ChampDef(nom: 'montantDemande', libelle: 'Montant demandé (FCFA)', type: TypeChamp.nombre, requis: true),
        ],
        initial: {'employeId': '', 'type': 'formation', 'organisme': '', 'intitule': '', 'dateDebut': '', 'dateFin': '', 'montantDemande': ''},
        succes: 'Demande enregistrée.',
        enregistrer: (v) {
          final r = rh2ControlerFormation(v);
          if (r != null) return r;
          final col = c.magasin.collection(rh2ColFormations);
          col.inserer({
            'statut': 'actif',
            'reference': rheReference(c, 'rh.formations', col.toutes),
            'employeId': v['employeId'],
            'type': v['type'],
            'organisme': '${v['organisme'] ?? ''}'.trim(),
            'intitule': '${v['intitule']}'.trim(),
            'dateDebut': v['dateDebut'],
            'dateFin': v['dateFin'] ?? '',
            'montantDemande': rhaNum(v['montantDemande']),
            'etat': 'demande',
            'demandePar': rheAuteur(c),
            'demandeLe': rheInstant(c),
          }, prefixe: 'FCG');
          return null;
        });
  }

  void _approuver(BuildContext ctx, ContexteEcran c, Fiche f) {
    rheSaisir(ctx,
        titre: 'Approuver la demande',
        sousTitre: '${f['reference']} — ${f['intitule']}',
        champs: const [ChampDef(nom: 'montant', libelle: 'Montant approuvé (FCFA)', type: TypeChamp.nombre, requis: true, col: ColChamp.plein)],
        initial: {'montant': '${f['montantDemande']}'},
        libelle: 'Approuver',
        icone: LucideIcons.badgeCheck,
        succes: 'Demande approuvée.',
        enregistrer: (v) {
          final r = rh2TransitionFormation(f, 'approuve', auteur: rheAuteur(c), instant: rheInstant(c), montant: v['montant']);
          _transition(c, f, r);
          return r.refus;
        });
  }

  void _refuser(BuildContext ctx, ContexteEcran c, Fiche f) {
    rheSaisir(ctx,
        titre: 'Refuser la demande',
        sousTitre: '${f['reference']} — ${f['intitule']}',
        champs: const [ChampDef(nom: 'motif', libelle: 'Motif du refus', type: TypeChamp.textarea, lignes: 2, requis: true, col: ColChamp.plein)],
        initial: {'motif': ''},
        libelle: 'Refuser',
        icone: LucideIcons.ban,
        succes: 'Demande refusée.',
        enregistrer: (v) {
          final r = rh2TransitionFormation(f, 'refuse', auteur: rheAuteur(c), instant: rheInstant(c), motif: v['motif']);
          _transition(c, f, r);
          return r.refus;
        });
  }

  void _payer(BuildContext ctx, ContexteEcran c, Fiche f) {
    rheSaisir(ctx,
        titre: 'Enregistrer le paiement',
        sousTitre: '${f['reference']} — ${f['intitule']}',
        note: 'Le paiement porte la référence de sa pièce justificative (reçu, facture de l’organisme). La pièce elle-même se numérise au dossier de l’agent.',
        cle: const Key('rhe:formation-payer-ok'),
        champs: const [
          ChampDef(nom: 'montant', libelle: 'Montant payé (FCFA)', type: TypeChamp.nombre, requis: true),
          ChampDef(nom: 'piece', libelle: 'Référence de la pièce', requis: true),
        ],
        initial: {'montant': '${f['montantApprouve']}', 'piece': ''},
        libelle: 'Enregistrer le paiement',
        icone: LucideIcons.handCoins,
        succes: 'Paiement enregistré.',
        enregistrer: (v) {
          final r = rh2TransitionFormation(f, 'paye', auteur: rheAuteur(c), instant: rheInstant(c), montant: v['montant'], piece: v['piece']);
          _transition(c, f, r);
          return r.refus;
        });
  }
}

// =====================================================================================================================
// OPÉRATIONS D'HYGIÈNE
// =====================================================================================================================

class RheHygiene extends StatelessWidget {
  const RheHygiene({super.key});

  @override
  Widget build(BuildContext context) => RhbEcoute(collections: const [rh2ColHygiene, 'personnel'], construire: _corps);

  Widget _corps(BuildContext context, ContexteEcran c) {
    final l = rhbActives(c, rh2ColHygiene);
    final operations = [for (final o in l) if (o['type'] != 'incident') o];
    final incidents = [for (final o in l) if (o['type'] == 'incident') o];
    final aFaire = operations.where((o) => o['etat'] != 'faite').length;
    return rhbEspace([
      KpiGrilleSigh(kpis: [
        KpiSigh(libelle: 'Opérations à exécuter', valeur: nombre(aFaire), icone: LucideIcons.listChecks, ton: aFaire > 0 ? TonSigh.attention : TonSigh.succes),
        KpiSigh(libelle: 'Opérations exécutées', valeur: nombre(operations.length - aFaire), icone: LucideIcons.sparkles, ton: TonSigh.succes),
        KpiSigh(libelle: 'Incidents ouverts', valeur: nombre(incidents.where((i) => '${i['closLe'] ?? ''}'.isEmpty).length), icone: LucideIcons.triangleAlert, ton: TonSigh.danger),
      ]),
      TableauSigh(
        key: const Key('rhe:hygiene'),
        archivage: ArchivageLot(
            collection: c.magasin.collection(rh2ColHygiene),
            droit: c.droit.annuler,
            archiver: effetArchivageAvecMotif(c.magasin.collection(rh2ColHygiene)),
            entite: 'opération d’hygiène',
            // Comme la ligne : seule une opération planifiée s'archive.
            refuser: (f) => f['etat'] != 'planifiee' ? const RefusArchivage(code: 'OPERATION_NON_PLANIFIEE', motif: 'Seule une opération planifiée s’archive.', geste: 'La garder au registre.') : null),
        titre: 'Opérations d’hygiène',
        lignes: operations,
        taillePage: 15,
        triInitial: 'date',
        sensInitial: 'desc',
        nomExport: 'operations-hygiene',
        proposerImport: false,
        messageVide: 'Aucune opération d’hygiène enregistrée.',
        indiceVide: 'Bionettoyage d’une chambre libérée ou du bloc, collecte des DASRI, ronde : chaque opération porte sa liste de contrôle.',
        actions: [
          if (c.droit.editer) BoutonSigh(key: const Key('rhe:hygiene-nouvelle'), libelle: 'Nouvelle opération', icone: LucideIcons.plus, taille: TailleBouton.sm, onPressed: () => _saisir(context, c, incident: false)),
          if (c.droit.editer)
            BoutonSigh(key: const Key('rhe:incident-nouveau'), libelle: 'Signaler un incident', icone: LucideIcons.triangleAlert, taille: TailleBouton.sm, variante: VarianteBouton.secondaire, onPressed: () => _saisir(context, c, incident: true)),
        ],
        actionsLigne: (ctx, o) => [
          BoutonIcone(icone: LucideIcons.listChecks, libelle: 'Liste de contrôle', onPressed: () => _checklist(ctx, c, '${o['id']}')),
          if (c.droit.annuler && o['etat'] == 'planifiee')
            BoutonIcone(icone: LucideIcons.archive, libelle: 'Archiver l’opération', onPressed: () => rheArchiver(ctx, c, rh2ColHygiene, o, entite: 'Opération d’hygiène', reference: '${o['reference']}')),
        ],
        colonnes: [
          rheCol('reference', 'N°', (o) => '${o['reference']}', mono: true),
          rheCol('date', 'Date', (o) => rheDate(o['date'])),
          ColonneTableau(cle: 'type', libelle: 'Opération', texte: (o) => rh2Libelle(rh2TypesHygiene, o['type']), rendu: (_, o) => rheBadge(rh2TypesHygiene, o['type'])),
          rheCol('lieu', 'Lieu', (o) => '${o['lieu']}'),
          rheCol('agent', 'Agent chargé', (o) => '${o['employeId'] ?? ''}'.isEmpty ? '—' : rheNomAgent(c.magasin, o['employeId'])),
          rheCol('avancement', 'Liste de contrôle', (o) {
            final a = rh2AvancementHygiene(o);
            return '${a.faits} / ${a.total}';
          }),
          ColonneTableau(cle: 'etat', libelle: 'État', texte: (o) => rh2Libelle(rh2EtatsHygiene, o['etat']), rendu: (_, o) => rheBadge(rh2EtatsHygiene, o['etat'])),
        ],
      ),
      TableauSigh(
        key: const Key('rhe:incidents'),
        titre: 'Incidents',
        lignes: incidents,
        taillePage: 10,
        triInitial: 'date',
        sensInitial: 'desc',
        nomExport: 'incidents-hygiene',
        proposerImport: false,
        messageVide: 'Aucun incident signalé.',
        actionsLigne: (ctx, i) => [
          if (c.droit.editer && '${i['closLe'] ?? ''}'.isEmpty)
            BoutonIcone(
                icone: LucideIcons.check,
                libelle: 'Clore l’incident',
                onPressed: () {
                  c.magasin.collection(rh2ColHygiene).mettreAJour(i['id'], {'closLe': rheInstant(c), 'closPar': rheAuteur(c)});
                  ToastsSigh.afficher(ctx, 'Incident clos.', type: TypeToast.succes);
                }),
        ],
        colonnes: [
          rheCol('reference', 'N°', (i) => '${i['reference']}', mono: true),
          rheCol('date', 'Date', (i) => rheDate(i['date'])),
          rheCol('lieu', 'Lieu', (i) => '${i['lieu']}'),
          rheCol('description', 'Description', (i) => '${i['description']}'),
          rheCol('signalePar', 'Signalé par', (i) => '${i['_creePar'] ?? '—'}'),
          ColonneTableau(
              cle: 'suivi',
              libelle: 'Suivi',
              texte: (i) => '${i['closLe'] ?? ''}'.isEmpty ? 'Ouvert' : 'Clos le ${rheDate(i['closLe'])}',
              rendu: (_, i) => '${i['closLe'] ?? ''}'.isEmpty ? const BadgeSigh('Ouvert', ton: TonSigh.danger) : BadgeSigh('Clos le ${rheDate(i['closLe'])}', ton: TonSigh.succes)),
        ],
      ),
    ]);
  }

  /// Les points de la DERNIÈRE opération du même type (ce que la clinique a elle-même saisi) : proposés à la saisie suivante, jamais inventés.
  static String _pointsPrecedents(ContexteEcran c, Object? type) {
    for (final o in rhbActives(c, rh2ColHygiene)) {
      if (o['type'] == type && '${o['points'] ?? ''}'.trim().isNotEmpty) return '${o['points']}';
    }
    return '';
  }

  void _saisir(BuildContext ctx, ContexteEcran c, {required bool incident}) {
    final types = [for (final t in rh2TypesHygiene) if ((t.id == 'incident') == incident) t];
    rheSaisir(ctx,
        titre: incident ? 'Signaler un incident' : 'Nouvelle opération d’hygiène',
        taille: TailleModale.lg,
        cle: const Key('rhe:hygiene-ok'),
        note: incident
            ? null
            : 'La liste de contrôle se saisit, une ligne par point : le logiciel n’en propose aucune de lui-même. Après une première opération, la liste de la dernière opération du même type est reprise à « Reprendre la dernière liste ».',
        champs: [
          if (!incident) ChampDef(nom: 'type', libelle: 'Opération', type: TypeChamp.select, requis: true, options: rheOptions(types)),
          const ChampDef(nom: 'date', libelle: 'Date', type: TypeChamp.date, requis: true),
          const ChampDef(nom: 'lieu', libelle: 'Lieu', requis: true, aide: 'Chambre, salle, circuit, point de collecte.'),
          if (!incident) ChampDef(nom: 'employeId', libelle: 'Agent chargé', type: TypeChamp.select, recherche: true, options: rheOptionsAgents(c.magasin)),
          if (!incident) const ChampDef(nom: 'reprendre', libelle: 'Reprendre la dernière liste de ce type d’opération', type: TypeChamp.case_, col: ColChamp.plein),
          if (!incident) const ChampDef(nom: 'points', libelle: 'Liste de contrôle', type: TypeChamp.textarea, lignes: 6, col: ColChamp.plein, aide: 'Une ligne par point à exécuter.'),
          if (incident) const ChampDef(nom: 'description', libelle: 'Description de l’incident', type: TypeChamp.textarea, lignes: 4, requis: true, col: ColChamp.plein),
        ],
        initial: {'type': incident ? 'incident' : '', 'date': rheAujourdhui(c), 'lieu': '', 'employeId': '', 'reprendre': false, 'points': '', 'description': ''},
        succes: incident ? 'Incident signalé.' : 'Opération enregistrée.',
        enregistrer: (v0) {
          final v = {...v0, if (incident) 'type': 'incident'};
          if (!incident && v['reprendre'] == true && '${v['points'] ?? ''}'.trim().isEmpty) v['points'] = _pointsPrecedents(c, v['type']);
          final r = rh2ControlerOperationHygiene(v);
          if (r != null) return r;
          final col = c.magasin.collection(rh2ColHygiene);
          col.inserer({
            'statut': 'actif',
            'reference': rheReference(c, incident ? 'rh.incidents-hygiene' : 'rh.operations-hygiene', col.toutes),
            'type': v['type'],
            'date': v['date'],
            'lieu': '${v['lieu']}'.trim(),
            if (!incident) ...{'employeId': v['employeId'] ?? '', 'points': rh2PointsControle(v['points']).join('\n'), 'executions': const <Object?>[], 'etat': 'planifiee'},
            if (incident) 'description': '${v['description']}'.trim(),
            '_creePar': rheAuteur(c),
            '_creeLe': rheInstant(c),
          }, prefixe: 'HYG');
          return null;
        });
  }

  /// LA LISTE DE CONTRÔLE : chaque point se coche UNE fois, horodaté et signé de la session ; un point coché ne se décoche pas.
  void _checklist(BuildContext ctx, ContexteEcran c, String id) {
    afficherModale<void>(ctx,
        titre: 'Liste de contrôle',
        taille: TailleModale.lg,
        corps: ListenableBuilder(
            listenable: c.magasin.collection(rh2ColHygiene),
            builder: (ctx2, _) {
              final o = c.magasin.collection(rh2ColHygiene).parId(id);
              if (o == null) return const VideSigh('Opération introuvable.');
              final faites = {for (final x in (o['executions'] as List? ?? const [])) '${(x as Map)['point']}': x};
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                DescListeSigh([
                  ('Opération', '${o['reference']} — ${rh2Libelle(rh2TypesHygiene, o['type'])}'),
                  ('Lieu', '${o['lieu']}'),
                  ('Date', rheDate(o['date'])),
                  ('État', rheBadge(rh2EtatsHygiene, o['etat'])),
                ]),
                const SizedBox(height: 12),
                for (final p in rh2PointsControle(o['points']))
                  Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(children: [
                        Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(p, style: rhbCorps),
                          if (faites[p] != null) Text('Exécuté le ${rheDate(faites[p]!['le'])} à ${'${faites[p]!['le']}'.length >= 16 ? '${faites[p]!['le']}'.substring(11, 16) : '—'} par ${faites[p]!['par']}', style: rhbPetit),
                        ])),
                        if (faites[p] != null)
                          const BadgeSigh('Exécuté', ton: TonSigh.succes)
                        else if (c.droit.editer)
                          BoutonSigh(
                              key: Key('rhe:cocher:$p'),
                              libelle: 'Exécuté',
                              icone: LucideIcons.check,
                              taille: TailleBouton.sm,
                              variante: VarianteBouton.secondaire,
                              onPressed: () {
                                final r = rh2CocherPoint(o, p, auteur: rheAuteur(c), instant: rheInstant(c));
                                if (r.refus != null) return rheRefus(ctx2, r.refus!);
                                c.magasin.collection(rh2ColHygiene).mettreAJour(id, {'executions': r.executions, 'etat': r.etat, if (r.etat == 'faite') 'faiteLe': rheInstant(c)});
                              })
                        else
                          const BadgeSigh('À exécuter', ton: TonSigh.attention),
                      ])),
              ]);
            }),
        pied: (fermer) => [BoutonSigh(libelle: 'Fermer', variante: VarianteBouton.secondaire, onPressed: fermer)]);
  }
}
