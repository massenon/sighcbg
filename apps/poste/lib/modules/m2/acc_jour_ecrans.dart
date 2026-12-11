import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../../donnees/magasin.dart';
import '../../kit/kit.dart';
import '../../shell/contexte_ecran.dart';
import '../fiches/blocs_fiche.dart' show ouvrirFiche;
import '../m5/dem_commun.dart' show optionsPatients;
import '../pil/filtres_tableau_bord.dart';
import '../pil/liste_filtree.dart';
import 'cr_commun.dart' show dateHeureDe;
import 'cs_modale.dart' show modaleFormulaire;

/// ACCUEIL › « ACCUEIL DU JOUR » (Direction, 08/12/2026, nuit, arbitré) : « Venues du jour » et « Tri à l'arrivée ». Règles : `acc_jour.dart` du domaine.

const String colTrisArrivee = 'trisArrivee';

/// L'heure d'arrivée, à l'heure près (« 08 ») : l'axe du filtre ne propose que les heures présentes, aucune tranche n'est écrite ici.
String _tranche(String heure) => heure.length >= 2 ? heure.substring(0, 2) : '';

// =============================================================================================================================================
// 1. VENUES DU JOUR (lecture seule)
// =============================================================================================================================================

class EcranVenuesJour extends StatelessWidget with EcranMaquette {
  const EcranVenuesJour({super.key});
  @override
  String get titre => 'Venues du jour';
  @override
  String get description => 'Les patients arrivés aujourd’hui et leur étape : arrivé, constantes, consultation, examen, caisse, sorti.';
  @override
  String get regle =>
      'Lecture seule : l’étape se lit de la file d’attente, des constantes, des rendez-vous, des tâches de caisse et des demandes d’examen du jour. Rien ne se saisit ici.';

  static List<Fiche> lignes(ContexteEcran c) {
    final m = c.magasin;
    final l = accVenuesDuJour(
      tickets: m.collection('fileAttente').actives,
      constantes: m.collection('constantes').actives,
      consultations: m.collection('rendezvous').actives,
      taches: m.collection('taches').actives,
      demandes: [...m.collection('demandesAnalyses').actives, ...m.collection('demandesImagerie').actives],
      couvertures: m.collection('couverturesAssurance').actives,
      jour: iso(c.aujourdhui),
    );
    return [
      for (final v in l)
        {
          'id': v.ticket['id'],
          'numero': v.ticket['numero'],
          'patient': v.ticket['patient'],
          'patientCode': v.ticket['patientCode'],
          'patientId': v.ticket['patientId'],
          'service': '${v.ticket['posteLabel'] ?? v.ticket['poste'] ?? ''}',
          'praticien': '${v.ticket['praticien'] ?? ''}',
          'heure': v.heure,
          'tranche': _tranche(v.heure),
          'etape': v.etape,
          'assure': v.assure ? 'oui' : 'non',
        }
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    int nb(List<Fiche> rows, Set<String> etapes) => rows.where((r) => etapes.contains(r['etape'])).length;
    return ListeFiltreeSigh(
      nom: 'venues-du-jour',
      titre: 'Venues du jour',
      ecoute: Listenable.merge([for (final x in ['fileAttente', 'constantes', 'rendezvous', 'taches', 'demandesAnalyses', 'demandesImagerie', 'couverturesAssurance']) m.collection(x)]),
      lignes: lignes,
      axes: (c) {
        final l = lignes(c);
        return [
          tbChoix('etape', 'Étape', 'Toutes les étapes', [for (final e in accEtapesVenue) e.code], etiquette: accLibelleEtape),
          tbChoix('service', 'Service', 'Tous les services', [for (final r in l) '${r['service']}']),
          tbChoix('praticien', 'Médecin', 'Tous les médecins', [for (final r in l) '${r['praticien']}']),
          tbChoix('assure', 'Assuré', 'Assurés ou non', const ['oui', 'non'], etiquette: (v) => v == 'oui' ? 'Assuré' : 'Non assuré'),
          tbChoix('tranche', 'Heure d’arrivée', 'Toute la journée', [for (final r in l) '${r['tranche']}'], etiquette: (v) => '$v h'),
        ];
      },
      champsAxes: const ['etape', 'service', 'praticien', 'assure', 'tranche'],
      resume: (r) => '${r['heure']} — ${r['numero'] ?? ''} — ${accLibelleEtape('${r['etape']}')}',
      kpis: (rows) => [
        KpiSigh(libelle: 'Arrivés', valeur: nombre(rows.length), icone: LucideIcons.users, ton: TonSigh.navy),
        KpiSigh(libelle: 'En attente', valeur: nombre(nb(rows, {accEtapeArrive, accEtapeConstantes})), icone: LucideIcons.clock, ton: TonSigh.attention),
        KpiSigh(libelle: 'En consultation', valeur: nombre(nb(rows, {accEtapeConsultation})), icone: LucideIcons.stethoscope, ton: TonSigh.info),
        KpiSigh(libelle: 'Sortis', valeur: nombre(nb(rows, {accEtapeSorti})), icone: LucideIcons.logOut, ton: TonSigh.succes),
      ],
      messageVide: 'Aucune venue enregistrée aujourd’hui.',
      triInitial: 'heure',
      sensInitial: 'asc',
      colonnes: [
        ColonneTableau(cle: 'heure', libelle: 'Arrivée'),
        ColonneTableau(cle: 'numero', libelle: 'N°', texte: (r) => '${r['numero'] ?? ''}'),
        ColonneTableau(cle: 'patient', libelle: 'Patient', texte: (r) => '${r['patient'] ?? ''} — ${r['patientCode'] ?? ''}'),
        ColonneTableau(cle: 'service', libelle: 'Service'),
        ColonneTableau(cle: 'praticien', libelle: 'Médecin', texte: (r) => '${r['praticien']}'.isEmpty ? '—' : '${r['praticien']}'),
        ColonneTableau(cle: 'assure', libelle: 'Assuré', texte: (r) => r['assure'] == 'oui' ? 'Oui' : 'Non'),
        ColonneTableau(cle: 'etape', libelle: 'Étape', texte: (r) => accLibelleEtape('${r['etape']}'), rendu: (_, r) => BadgeSigh(accLibelleEtape('${r['etape']}'), ton: TonSigh.navy)),
      ],
      actionsLigne: (ctx, r) => [
        BoutonIcone(key: Key('venues:dossier:${r['id']}'), icone: LucideIcons.folderOpen, libelle: 'Ouvrir le dossier',
            // Relecture des manuels (09/12/2026) : le dossier s'ouvre SUR le patient de la ligne (passerelle des fiches), pas sur la liste.
            onPressed: () => '${r['patientId'] ?? ''}'.isEmpty ? c.aller('m1-patient-profil') : ouvrirFiche(c, TypeFiche.patient, r['patientId'], 'm1-patient-profil')),
        BoutonIcone(
            key: Key('venues:suivante:${r['id']}'),
            icone: LucideIcons.arrowRight,
            libelle: 'Voir l’étape suivante',
            onPressed: () => afficherTiroir<void>(ctx,
                titre: '${r['patient'] ?? ''}',
                sousTitre: 'Arrivé à ${r['heure']}',
                corps: DescListeSigh([('Étape', accLibelleEtape('${r['etape']}')), ('Étape suivante', accEtapeSuivante('${r['etape']}'))]))),
      ],
    );
  }
}

// =============================================================================================================================================
// 2. TRI À L'ARRIVÉE
// =============================================================================================================================================

List<String> _signesVitaux() => ListesReference.valeurs(cleAccTriSignesVitaux);
List<String> _signesUrgents() => ListesReference.valeurs(cleAccTriSignesUrgents);

String _prioriteDe(Map<String, Object?> v) =>
    accPrioriteTri([for (final x in (v['signes'] as List? ?? const [])) '$x'], signesVitaux: _signesVitaux(), signesUrgents: _signesUrgents());

List<ChampDef> _champsTri(Magasin m, {bool avecPatient = true}) => [
      if (avecPatient) ...[
        ChampDef(nom: 'patientCode', libelle: 'Patient (si son dossier existe)', type: TypeChamp.select, recherche: true, sansPreselection: true, col: ColChamp.plein, options: [
          const OptionChamp('', 'Dossier à ouvrir plus tard'),
          for (final p in m.collection('patients').actives) OptionChamp('${p['code']}', '${p['code']} — ${p['nom']} ${p['prenom']}')
        ]),
        const ChampDef(nom: 'motif', libelle: 'Motif de l’arrivée', requis: true, col: ColChamp.plein),
      ],
      ChampDef(nom: 'signes', libelle: 'Signes constatés (grille de tri)', type: TypeChamp.multiselect, col: ColChamp.plein, options: [
        for (final s in _signesVitaux()) OptionChamp(s, 'Urgence vitale — $s'),
        for (final s in _signesUrgents()) OptionChamp(s, 'Urgent — $s'),
      ]),
      const ChampDef(nom: 'grossesse', libelle: 'Grossesse connue', type: TypeChamp.case_),
      ChampDef(
          nom: 'priorite',
          libelle: 'Priorité',
          type: TypeChamp.select,
          requis: true,
          options: optionsCodes(accPrioritesTri),
          proposition: _prioriteDe,
          propositionDepend: 'signes',
          aide: 'Proposée par la grille ; l’abaisser exige une justification.'),
      const ChampDef(nom: 'justification', libelle: 'Justification (priorité abaissée)', col: ColChamp.demi),
    ];

class EcranTriArrivee extends StatelessWidget with EcranMaquette {
  const EcranTriArrivee({super.key});
  @override
  String get titre => 'Tri à l’arrivée';
  @override
  String get description => 'Priorité d’une arrivée non programmée et orientation : urgences, Maternité ou file d’attente.';
  @override
  String get regle =>
      'La priorité se déduit des signes cochés selon la grille de tri (liste réglable, à valider par le médecin chef) ; l’abaisser exige une justification. Une réévaluation s’ajoute au tri, rien ne s’efface.';

  @override
  List<Widget> actionsEntete(BuildContext context) {
    final c = ContexteEcran.of(context);
    return [if (c.droit.editer) BoutonSigh(key: const Key('tri:nouveau'), libelle: 'Nouveau tri', icone: LucideIcons.plus, onPressed: () => nouveauTri(context, c))];
  }

  @override
  VoidCallback? commandeNouveau(BuildContext context) {
    final c = ContexteEcran.of(context);
    return c.droit.editer ? () => nouveauTri(context, c) : null;
  }

  static Future<void> nouveauTri(BuildContext ctx, ContexteEcran c) {
    final m = c.magasin;
    return modaleFormulaire(ctx,
        titre: 'Nouveau tri à l’arrivée',
        sousTitre: 'Grille de tri : à valider par le médecin chef',
        champs: [
          ..._champsTri(m),
          ChampDef(nom: 'orientation', libelle: 'Orientation proposée', type: TypeChamp.select, options: [const OptionChamp('', 'À décider'), ...optionsCodes(accOrientationsTri)]),
        ],
        initial: {'priorite': accPrioriteNonUrgent, 'orientation': ''},
        libelleOk: 'Enregistrer le tri',
        valider: (v) {
          final grille = _prioriteDe(v);
          final refus = accRefusTri(
              motif: '${v['motif'] ?? ''}', priorite: '${v['priorite'] ?? ''}', prioriteGrille: grille, orientation: '${v['orientation'] ?? ''}', justification: '${v['justification'] ?? ''}');
          if (refus != null) return '${refus.code} : ${refus.motif} ${refus.geste}';
          final p = m.collection('patients').actives.where((x) => '${x['code']}' == '${v['patientCode'] ?? ''}').firstOrNull;
          final col = m.collection(colTrisArrivee);
          col.inserer({
            'numero': 'TRI-${iso(c.aujourdhui)}-${col.toutes.length + 1}',
            'dateHeure': c.aujourdhui.toIso8601String(),
            if (p != null) ...{'patientId': p['id'], 'patientCode': p['code'], 'patient': '${p['nom']} ${p['prenom']}'},
            'motif': '${v['motif']}'.trim(),
            'signes': [for (final x in (v['signes'] as List? ?? const [])) '$x'],
            'grossesse': v['grossesse'] == true,
            'priorite': v['priorite'],
            'prioriteGrille': grille,
            if ('${v['justification'] ?? ''}'.trim().isNotEmpty) 'justification': '${v['justification']}'.trim(),
            'orientationProposee': '${v['orientation'] ?? ''}'.isEmpty ? accOrientationProposee('${v['priorite']}', grossesse: v['grossesse'] == true) : v['orientation'],
            'statut': 'en_attente',
            'agent': acteur(c).nom,
            'reevaluations': <Object?>[],
          }, prefixe: 'TRI');
          return null;
        });
  }

  static List<Fiche> lignes(ContexteEcran c) {
    final m = c.magasin;
    final minutes = reglageEntierPoste(m, cleAccTriReevaluationMinutes, c.aujourdhui);
    return [
      for (final t in m.collection(colTrisArrivee).actives)
        {
          ...t,
          'prioriteEnVigueur': accPrioriteEnVigueur(t),
          'orientationAffichee': '${t['orientation'] ?? t['orientationProposee'] ?? ''}',
          'reevaluationDue': accReevaluationDue(t, c.aujourdhui, minutes) ? 'oui' : 'non',
          'etat': t['statut'] == 'oriente' ? 'oriente' : 'en_attente',
        }
    ];
  }

  Future<void> _orienter(BuildContext ctx, ContexteEcran c, Fiche r) => modaleFormulaire(ctx,
      titre: 'Orienter l’arrivée',
      sousTitre: '${r['numero']} — ${accLibellePriorite('${r['prioriteEnVigueur']}')}',
      champs: [
        ChampDef(nom: 'orientation', libelle: 'Orientation', type: TypeChamp.select, requis: true, options: optionsCodes(accOrientationsTri)),
        // ÉCART RELEVÉ PAR LES MANUELS (09/12/2026) : orienter vers la file CRÉE le ticket, au poste choisi (le dossier est demandé si le tri n'en a pas).
        ChampDef(
            nom: 'poste',
            libelle: 'Poste de la file',
            type: TypeChamp.select,
            condition: (controle: 'orientation', quand: [accOrientationFile]),
            options: [for (final (code, libelle) in agPostes) OptionChamp(code, libelle)]),
        if ('${r['patientCode'] ?? ''}'.isEmpty)
          ChampDef(nom: 'patientCode', libelle: 'Dossier du patient', type: TypeChamp.select, sansPreselection: true, condition: (controle: 'orientation', quand: [accOrientationFile]), options: optionsPatients(c.magasin)),
      ],
      initial: {'orientation': r['orientationProposee'], 'poste': 'consultation'},
      libelleOk: 'Orienter',
      valider: (v) {
        final m = c.magasin;
        final t = m.collection(colTrisArrivee).parId(r['id'])!;
        final orientation = '${v['orientation'] ?? ''}';
        final refus = accRefusOrienter(t, orientation);
        if (refus != null) return '${refus.code} : ${refus.motif} ${refus.geste}';
        final file = m.collection('fileAttente');
        final patientCode = '${t['patientCode'] ?? ''}'.isNotEmpty ? '${t['patientCode']}' : '${v['patientCode'] ?? ''}';
        final refusTicket = accRefusTicketDepuisTri(t,
            orientation: orientation, poste: '${v['poste'] ?? ''}', postes: [for (final p in agPostes) p.$1], patientCode: patientCode, tickets: file.toutes);
        if (refusTicket != null) return '${refusTicket.code} : ${refusTicket.motif} ${refusTicket.geste}';
        Fiche? ticket;
        if (orientation == accOrientationFile) {
          ticket = file
              .inserer(accTicketDepuisTri({...t, 'prioriteEnVigueur': accPrioriteEnVigueur(t)},
                  poste: '${v['poste']}', patientCode: patientCode, patients: m.collection('patients').actives, tous: file.toutes, maintenant: c.aujourdhui), prefixe: 'FIL')
              .fiche;
        }
        m.collection(colTrisArrivee).mettreAJour(r['id'], {
          'statut': 'oriente',
          'orientation': orientation,
          'orienteLe': c.aujourdhui.toIso8601String(),
          'orientePar': acteur(c).nom,
          if (ticket != null) ...{'ticketId': ticket['id'], 'ticketNumero': ticket['numero']},
        });
        if (ticket != null) ToastsSigh.afficher(ctx, 'Ticket ${ticket['numero']} créé dans la file — ${ticket['posteLabel']}.', type: TypeToast.succes);
        return null;
      });

  Future<void> _reevaluer(BuildContext ctx, ContexteEcran c, Fiche r) => modaleFormulaire(ctx,
      titre: 'Réévaluer le tri',
      sousTitre: '${r['numero']} — priorité en vigueur : ${accLibellePriorite('${r['prioriteEnVigueur']}')}',
      champs: _champsTri(c.magasin, avecPatient: false),
      // Écart relevé par les manuels (09/12/2026) : la case « Grossesse connue » est relue à la réévaluation et enregistrée avec elle.
      initial: {'priorite': r['prioriteEnVigueur'], 'grossesse': r['grossesse'] == true},
      libelleOk: 'Enregistrer la réévaluation',
      valider: (v) {
        final grille = _prioriteDe(v);
        final refus = accRefusTri(motif: '${r['motif'] ?? 'réévaluation'}', priorite: '${v['priorite'] ?? ''}', prioriteGrille: grille, orientation: '', justification: '${v['justification'] ?? ''}');
        if (refus != null) return '${refus.code} : ${refus.motif} ${refus.geste}';
        final t = c.magasin.collection(colTrisArrivee).parId(r['id'])!;
        c.magasin.collection(colTrisArrivee).mettreAJour(r['id'], {
          'reevaluations': [
            ...((t['reevaluations'] as List?) ?? const []),
            {
              'dateHeure': c.aujourdhui.toIso8601String(),
              'signes': [for (final x in (v['signes'] as List? ?? const [])) '$x'],
              'priorite': v['priorite'],
              'prioriteGrille': grille,
              'grossesse': v['grossesse'] == true,
              if ('${v['justification'] ?? ''}'.trim().isNotEmpty) 'justification': '${v['justification']}'.trim(),
              'agent': acteur(c).nom,
            }
          ],
          'grossesse': v['grossesse'] == true,
        });
        return null;
      });

  @override
  Widget build(BuildContext context) {
    final c = ContexteEcran.of(context);
    final m = c.magasin;
    final col = m.collection(colTrisArrivee);
    return ListeFiltreeSigh(
      nom: 'tri-arrivee',
      collectionArchivage: col,
      titre: 'Tri à l’arrivée',
      ecoute: Listenable.merge([col, m.collection(parCollectionParametres)]),
      lignes: lignes,
      champDate: 'dateHeure',
      axes: (c) => [
        tbChoix('prioriteEnVigueur', 'Priorité', 'Toutes les priorités', [for (final p in accPrioritesTri) p.code], etiquette: accLibellePriorite),
        tbChoix('orientationAffichee', 'Orientation', 'Toutes les orientations', [for (final o in accOrientationsTri) o.code], etiquette: accLibelleOrientation),
        tbChoix('etat', 'Statut', 'Tous', const ['en_attente', 'oriente'], etiquette: (v) => v == 'oriente' ? 'Orienté' : 'En attente d’orientation'),
      ],
      champsAxes: const ['prioriteEnVigueur', 'orientationAffichee', 'etat'],
      resume: (r) => '${r['numero']} — ${accLibellePriorite('${r['prioriteEnVigueur']}')} — ${accLibelleOrientation('${r['orientationAffichee']}')}',
      // L1 (Direction, 09/12/2026, complément) : la mention lit l'état de validation (adoptée, à contresigner, puis « Validé par … »).
      avant: (ctx, _) => const MentionAdoptee('Grille de tri et délai de réévaluation', [cleAccTriSignesVitaux, cleAccTriSignesUrgents, cleAccTriReevaluationMinutes]),
      messageVide: 'Aucune arrivée triée.',
      triInitial: 'dateHeure',
      colonnes: [
        ColonneTableau(cle: 'dateHeure', libelle: 'Heure', texte: (r) => dateHeureDe(r['dateHeure'])),
        ColonneTableau(cle: 'numero', libelle: 'N°'),
        ColonneTableau(cle: 'patient', libelle: 'Patient', texte: (r) => '${r['patient'] ?? 'Dossier à ouvrir'}'),
        ColonneTableau(cle: 'motif', libelle: 'Motif'),
        ColonneTableau(
            cle: 'prioriteEnVigueur',
            libelle: 'Priorité',
            texte: (r) => accLibellePriorite('${r['prioriteEnVigueur']}'),
            rendu: (_, r) => BadgeSigh(accLibellePriorite('${r['prioriteEnVigueur']}'),
                ton: r['prioriteEnVigueur'] == accPrioriteVitale ? TonSigh.danger : (r['prioriteEnVigueur'] == accPrioriteUrgent ? TonSigh.attention : TonSigh.neutre))),
        ColonneTableau(cle: 'orientationAffichee', libelle: 'Orientation', texte: (r) => accLibelleOrientation('${r['orientationAffichee']}')),
        ColonneTableau(cle: 'reevaluationDue', libelle: 'Réévaluation', texte: (r) => r['reevaluationDue'] == 'oui' ? 'Due' : '—'),
      ],
      actionsLigne: (ctx, r) => [
        BoutonIcone(
            key: Key('tri:voir:${r['id']}'),
            icone: LucideIcons.eye,
            libelle: 'Voir',
            onPressed: () => afficherTiroir<void>(ctx,
                titre: '${r['numero']}',
                corps: DescListeSigh([
                  ('Motif', '${r['motif'] ?? ''}'),
                  ('Signes', [for (final s in (r['signes'] as List? ?? const [])) '$s'].join(', ')),
                  ('Grossesse connue', r['grossesse'] == true ? 'Oui' : 'Non'),
                  ('Priorité de la grille', accLibellePriorite('${r['prioriteGrille'] ?? ''}')),
                  ('Priorité en vigueur', accLibellePriorite('${r['prioriteEnVigueur']}')),
                  ('Justification', '${r['justification'] ?? ''}'),
                  ('Réévaluations', '${(r['reevaluations'] as List? ?? const []).length}'),
                ]))),
        if (c.droit.editer && r['statut'] != 'oriente')
          BoutonIcone(key: Key('tri:orienter:${r['id']}'), icone: LucideIcons.signpost, libelle: 'Orienter', onPressed: () => _orienter(ctx, c, r)),
        if (c.droit.editer && r['statut'] != 'oriente')
          BoutonIcone(key: Key('tri:reevaluer:${r['id']}'), icone: LucideIcons.refreshCw, libelle: 'Réévaluer', onPressed: () => _reevaluer(ctx, c, r)),
        ...boutonArchiverSigh(ctx, c, col, r, cle: 'tri'),
      ],
    );
  }
}
