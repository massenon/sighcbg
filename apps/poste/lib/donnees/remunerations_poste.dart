import 'package:sigh_domaine/sigh_domaine.dart';

import 'magasin.dart';

/// LES LIGNES DE RÉMUNÉRATION ET LA GRILLE SALARIALE AU MAGASIN DU POSTE (module RH, lot 4, Direction, 24/11/2026). Les règles sont celles du domaine (`remuneration.dart`, `grille_salariale.dart`) :
/// ce service lit le magasin, appelle la fonction pure et écrit ce qu'elle rend. Une ligne ne se réécrit jamais (seule sa décision s'y inscrit, jamais par son auteur) ; une version de grille est
/// figée (RG-14). Un geste sans le droit est refusé en le nommant (`GESTE_RESERVE`), avant toute écriture.
///
/// NOTIFICATIONS (cloche) : chaque proposition prévient les rôles qui détiennent le geste de validation ; chaque décision prévient le rôle de l'auteur. Le texte ne porte JAMAIS de montant
/// (RG-13) : l'agent, la date d'effet, l'auteur ou la décision.

/// L'écran « Propositions à valider » (rangée « Affectations et carrière » du ruban RH) et l'écran « Grille salariale ».
const String ecranRemunerationsAValider = 'm10-remunerations-a-valider';

/// Le filtre du tableau « Propositions à valider » que pose « Voir » d'une notification (VD-17, 08/12/2026) : la proposition, par son identifiant.
const String filtrePropositionRemuneration = 'proposition';
const String ecranGrilleSalariale = 'm10-grille-salariale';

/// Les lignes du magasin (celles que la mise en production a archivées avec le jeu de démonstration n'y sont plus).
List<LigneRemuneration> lignesRemunerationDuMagasin(Magasin m) => <LigneRemuneration?>[
      for (final f in m.collection(colLignesRemuneration).toutes)
        if (!CollectionMagasin.archiveeParLeJeu(f)) LigneRemuneration.depuisFiche(f),
    ].whereType<LigneRemuneration>().toList();

/// Les lignes PROPOSÉES en attente de décision, de la plus ancienne proposition à la plus récente.
List<LigneRemuneration> lignesAValider(Magasin m) => [for (final l in lignesRemunerationDuMagasin(m)) if (l.statut == statutRemProposee) l]
  ..sort((a, b) {
    final c = (a.dateProposition ?? '').compareTo(b.dateProposition ?? '');
    return c != 0 ? c : a.id.compareTo(b.id);
  });

/// La dernière période de paie validée de l'agent (`AAAA-MM`), lue aux bulletins.
String? dernierePeriodeValideeAgent(Magasin m, String agentId) => dernierePeriodePaieValidee(m.collection('bulletins').toutes, agentId: agentId);

/// Le salaire du dossier de l'agent (repli de l'ancien montant quand aucune ligne validée n'est en vigueur).
num? salaireDossier(Magasin m, String agentId) {
  final v = m.collection('personnel').parId(agentId)?['salaireBase'];
  return v is num && v > 0 ? v : null;
}

String _iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Le résultat d'un geste : refusé (nommé) ou écrit.
class ResultatRemunerationPoste {
  const ResultatRemunerationPoste({this.refus, this.ligne, this.depose = false});
  final RefusRh? refus;
  final LigneRemuneration? ligne;

  /// Vrai sur un poste FILEUL : le geste est transmis à la mère (dépôt), il n'est pas encore appliqué ; l'écran dit « transmis à la mère, en attente ».
  final bool depose;
  bool get ok => refus == null;
}

/// Le rappel qui DÉPOSE un geste de rémunération à la mère (fileul rattaché, module RH lot 6) : il rend `{ok, code, motif, geste}`.
typedef DeposeurRemuneration = Map<String, Object?> Function(Map<String, Object?> demande);

RefusRh? _refusDepot(Map<String, Object?> r) =>
    r['ok'] == true ? null : RefusRh('${r['code'] ?? 'DEPOT_REFUSE'}', '${r['motif'] ?? ''}', '${r['geste'] ?? 'Refaire le geste.'}');

/// Le service des rémunérations d'UN magasin.
///
/// SYNCHRONISATION (module RH, lot 6, Direction, 24/11/2026) : lignes et grille sont écrites par la MÈRE SEULE (famille R). Sur un poste FILEUL rattaché, [deposer] est branché : le geste est
/// contrôlé ici à blanc (mêmes règles du domaine), puis DÉPOSÉ à la mère (`validationsDeposees`, genre `rh_remuneration`) qui relit le droit paie et le geste de l'auteur dans SA matrice, refait
/// les contrôles (jamais la validation par l'auteur) et écrit sous le nom de l'auteur. Rien n'est écrit sur le fileul ; la ligne lui revient par la configuration.
class RemunerationsPoste {
  RemunerationsPoste(this.m, {this.deposer});
  final Magasin m;

  /// Le dépôt à la mère (fileul rattaché) ; `null` : ce poste écrit lui-même (la mère, un poste autonome).
  final DeposeurRemuneration? deposer;

  CollectionMagasin get _col => m.collection(colLignesRemuneration);

  /// Un identifiant neuf préfixé par l'étiquette du poste (`F1-REM00003`).
  String nouvelId() {
    final poste = m.etiquettePoste;
    final ids = {for (final f in _col.toutes) '${f['id']}'};
    var n = ids.length + 1;
    String id() => '${poste.isEmpty ? '' : '$poste-'}$prefixeLigneRemuneration${n.toString().padLeft(5, '0')}';
    while (ids.contains(id())) {
      n++;
    }
    return id();
  }

  String _nomAgent(String id) => '${m.collection('personnel').parId(id)?['nomComplet'] ?? id}';

  /// Une notification de la cloche, sans montant. [poste] : `geste:<id>` (les rôles qui détiennent le geste) ou l'identifiant d'un rôle.
  void _notifier({required String poste, required String libelle, required String detail, required String ecran, required String reference, required String type, (String, String)? filtre}) {
    m.collection('notifications').inserer({
      // Le filtre que « Voir » pose sur le tableau de l'écran (VD-17, 08/12/2026) : la notification dit un compte, la liste filtrée dit qui.
      if (filtre != null) 'filtreLien': {'nom': filtre.$1, 'valeur': filtre.$2},
      'type': type,
      'poste': poste,
      'destinataire': null,
      'libelle': libelle,
      'detail': detail,
      'priorite': 'normale',
      'reference': reference,
      'ecran': ecran,
      'lue': false,
      'creeLe': m.horloge().toIso8601String(),
      'statut': 'actif',
    }, prefixe: 'NOT');
  }

  /// PROPOSER une ligne (augmentation, embauche, baisse motivée) : le domaine contrôle (`proposerRemuneration`), la ligne naît PROPOSÉE. [roleAuteur] : le rôle de la session, gardé sur la
  /// fiche pour que la décision prévienne l'auteur. Les rôles valideurs sont prévenus à la cloche.
  ResultatRemunerationPoste proposer({
    required bool peut,
    required String agentId,
    required num? nouveauMontant,
    required String? motif,
    required String? dateEffet,
    required String auteur,
    required String roleAuteur,
    required DateTime aujourdhui,
    String? precision,
    String? categorie,
    int? echelon,
    String? piece,
    String? id,
  }) {
    final agent = m.collection('personnel').parId(agentId);
    final r = proposerRemuneration(
      id: id != null && id.isNotEmpty && _col.parId(id) == null ? id : nouvelId(),
      agentId: agentId,
      lignes: lignesRemunerationDuMagasin(m),
      nouveauMontant: nouveauMontant,
      motif: motif,
      dateEffet: dateEffet,
      auteur: auteur,
      peutProposer: peut,
      aujourdhui: _iso(aujourdhui),
      precision: precision,
      categorie: categorie,
      echelon: echelon,
      piece: piece,
      dateEmbauche: agent?['dateEmbaucheProvisoire'] == true ? null : '${agent?['dateEmbauche'] ?? ''}',
      montantDossier: salaireDossier(m, agentId),
      dernierePeriodeValidee: dernierePeriodeValideeAgent(m, agentId),
    );
    if (!r.ok) return ResultatRemunerationPoste(refus: r.refus);
    final l = r.ligne!;
    final dep = deposer;
    if (dep != null) {
      final refus = _refusDepot(dep({
        'action': rhActionProposer,
        'cible': l.id,
        'libelle': 'Proposition de rémunération : ${_nomAgent(agentId)}',
        'valeurs': {
          'id': l.id,
          'agentId': agentId,
          'nouveauMontant': nouveauMontant,
          'motif': motif,
          'dateEffet': dateEffet,
          if (precision != null) 'precision': precision,
          if (categorie != null) 'categorie': categorie,
          if (echelon != null) 'echelon': echelon,
          if (piece != null) 'piece': piece,
        },
      }));
      return refus == null ? ResultatRemunerationPoste(ligne: l, depose: true) : ResultatRemunerationPoste(refus: refus);
    }
    try {
      _col.inserer({...l.toFiche(), 'roleAuteur': roleAuteur}, prefixe: prefixeLigneRemuneration);
    } on EcritureRefusee catch (e) {
      return ResultatRemunerationPoste(refus: RefusRh('ECRITURE_REFUSEE', e.motif, 'Corriger la saisie.'));
    }
    // VD-17 (Direction, 08/12/2026) : une notification ne NOMME aucun agent, même seul (ni l'agent concerné, ni l'auteur) ; « Voir » ouvre les propositions filtrées sur
    // celle-ci, où le nom se lit.
    _notifier(
        type: 'remuneration_a_valider',
        poste: '$prefixePosteGeste$gesteRhValiderRemuneration',
        libelle: 'Rémunération à valider : 1 agent',
        detail: 'Effet au ${dateFR(DateTime.parse(l.dateEffet))}. À valider par une autre personne habilitée que l’auteur de la proposition.',
        ecran: ecranRemunerationsAValider,
        reference: l.id,
        filtre: (filtrePropositionRemuneration, l.id));
    return ResultatRemunerationPoste(ligne: l);
  }

  /// DÉCIDER d'une ligne proposée : valider, ou refuser avec un motif. Jamais par son auteur (`VALIDATEUR_EST_AUTEUR`). Une validation qui touche une paie validée entre-temps est refusée
  /// (`PAIE_DEJA_VALIDEE`). L'auteur est prévenu à la cloche (le rôle qu'il tenait à la proposition).
  ResultatRemunerationPoste decider({required bool peut, required String ligneId, required bool valider, required String valideur, required DateTime aujourdhui, String? motif}) {
    final fiche = _col.parId(ligneId);
    final ligne = fiche == null ? null : LigneRemuneration.depuisFiche(fiche);
    if (ligne == null) return const ResultatRemunerationPoste(refus: RefusRh('LIGNE_INTROUVABLE', 'Cette ligne de rémunération n’existe pas.', 'Choisir une ligne de la liste.'));
    final r = deciderRemuneration(
        ligne: ligne, valider: valider, valideur: valideur, peutValider: peut, aujourdhui: _iso(aujourdhui), motif: motif, dernierePeriodeValidee: dernierePeriodeValideeAgent(m, ligne.agentId));
    if (!r.ok) return ResultatRemunerationPoste(refus: r.refus);
    final d = r.ligne!;
    final dep = deposer;
    if (dep != null) {
      final refus = _refusDepot(dep({
        'action': rhActionDecider,
        'cible': ligneId,
        'libelle': '${valider ? 'Validation' : 'Refus'} de la rémunération : ${_nomAgent(ligne.agentId)}',
        'valeurs': {'valider': valider, if (motif != null) 'motif': motif},
      }));
      return refus == null ? ResultatRemunerationPoste(ligne: d, depose: true) : ResultatRemunerationPoste(refus: refus);
    }
    try {
      _col.mettreAJour(ligneId, {
        'statut': d.statut,
        'validateur': d.validateur,
        'dateValidation': d.dateValidation,
        if (d.motifDecision != null) 'motifDecision': d.motifDecision,
      });
    } on EcritureRefusee catch (e) {
      return ResultatRemunerationPoste(refus: RefusRh('ECRITURE_REFUSEE', e.motif, 'Corriger la saisie.'));
    }
    final roleAuteur = '${fiche!['roleAuteur'] ?? ''}'.trim();
    _notifier(
        type: 'remuneration_decidee',
        poste: roleAuteur.isEmpty ? '$prefixePosteGeste$gesteRhProposerRemuneration' : roleAuteur,
        // VD-17 (08/12/2026) : ni l'agent ni le valideur ne sont nommés ; la fiche de l'agent les dit.
        libelle: valider ? 'Rémunération validée : 1 agent' : 'Rémunération refusée : 1 agent',
        detail: valider
            ? 'Votre proposition (effet au ${dateFR(DateTime.parse(ligne.dateEffet))}) a été validée.'
            : 'Votre proposition (effet au ${dateFR(DateTime.parse(ligne.dateEffet))}) a été refusée. Le motif figure à la fiche de l’agent.',
        ecran: 'm10-personnel',
        reference: ligneId);
    return ResultatRemunerationPoste(ligne: d);
  }

  // --- La grille salariale ------------------------------------------------------------------------------------------------------------------------

  /// Les versions de la grille au magasin (fiches).
  List<Map<String, Object?>> versionsGrille() => [for (final f in m.collection(colGrillesSalariales).toutes) if (!CollectionMagasin.archiveeParLeJeu(f) && f['statut'] != 'archive') f];

  /// La grille EN VIGUEUR à [date] ; sans aucune version au magasin, la structure proposée (« à valider », sans valeur de référence : non calculable).
  ({GrilleSalariale grille, bool proposition, Map<String, Object?>? fiche}) grilleALaDate(DateTime date) {
    final versions = versionsGrille();
    final iso = _iso(date);
    final enVigueur = [
      for (final v in versions)
        // Une version REJETÉE reste lisible (onglet « Versions datées ») mais n'est jamais en vigueur (25/11/2026).
        if (!grilleRejetee(v) && ('${v['dateEffet'] ?? ''}'.isEmpty || '${v['dateEffet']}'.substring(0, 10).compareTo(iso) <= 0)) v
    ]..sort((a, b) => '${a['dateEffet'] ?? ''}'.compareTo('${b['dateEffet'] ?? ''}'));
    if (enVigueur.isEmpty) return (grille: grilleParDefaut(), proposition: true, fiche: null);
    return (grille: GrilleSalariale.depuisFiche(enVigueur.last), proposition: false, fiche: enVigueur.last);
  }

  /// ENREGISTRER une nouvelle version datée de la grille (jamais un écrasement). Refus : `GESTE_RESERVE`, `MOTIF_REQUIS`, `VERSION_DEJA_TENUE`, puis les anomalies de [controlerGrille].
  List<RefusRh> enregistrerVersionGrille({required bool peut, required GrilleSalariale grille, required String motif, required String auteur}) {
    if (!peut) {
      return const [RefusRh('GESTE_RESERVE', 'Régler la grille salariale est réservé aux rôles qui détiennent ce droit.', 'Demander à la Direction le geste « $gesteRhReglerGrille ».')];
    }
    if (motif.trim().isEmpty) return const [RefusRh('MOTIF_REQUIS', 'Une nouvelle version de la grille se motive.', 'Écrire le motif de la version.')];
    final d = grille.dateEffet ?? '';
    if (d.isEmpty) return const [RefusRh('DATE_INVALIDE', 'La version porte une date d’effet.', 'Saisir la date d’effet de la version.')];
    if (versionsGrille().any((v) => '${v['dateEffet'] ?? ''}'.startsWith(d))) {
      return [RefusRh('VERSION_DEJA_TENUE', 'Une version de la grille porte déjà la date d’effet du ${dateFR(DateTime.parse(d))}.', 'Choisir une date d’effet postérieure : une version tenue ne se réécrit jamais.')];
    }
    final anomalies = controlerGrille(grille);
    if (anomalies.isNotEmpty) return anomalies;
    final dep = deposer;
    if (dep != null) {
      final refus = _refusDepot(dep({
        'action': rhActionGrille,
        'cible': d,
        'libelle': 'Nouvelle version de la grille salariale (effet au ${dateFR(DateTime.parse(d))})',
        'valeurs': {'grille': grille.toFiche(), 'motif': motif.trim()},
      }));
      return refus == null ? const [] : [refus];
    }
    try {
      m.collection(colGrillesSalariales).inserer({...grille.toFiche(), 'motif': motif.trim(), 'auteur': auteur, 'statut': 'actif'}, prefixe: prefixeGrilleSalariale);
    } on EcritureRefusee catch (e) {
      return [RefusRh('ECRITURE_REFUSEE', e.motif, 'Corriger la saisie.')];
    }
    return const [];
  }

  /// DÉCIDER d'une version PROPOSÉE de la grille (Direction, 25/11/2026) : valider, ou rejeter avec un motif ; jamais par son auteur. Contrôles du domaine ([controlerDecisionGrille]) ;
  /// sur un fileul rattaché, le geste est DÉPOSÉ à la mère (action [rhActionDeciderGrille]). L'auteur est prévenu à la cloche, sans montant.
  List<RefusRh> deciderVersionGrille({required bool peut, required String ficheId, required bool valider, required String valideur, required DateTime aujourdhui, String? motif}) {
    final fiche = m.collection(colGrillesSalariales).parId(ficheId);
    final refus = controlerDecisionGrille(fiche: fiche, peutValider: peut, valider: valider, valideur: valideur, motif: motif);
    if (refus.isNotEmpty) return refus;
    final effet = '${fiche!['dateEffet'] ?? ''}';
    final libelleEffet = effet.length >= 10 ? dateFR(DateTime.parse(effet.substring(0, 10))) : '—';
    final dep = deposer;
    if (dep != null) {
      final r = _refusDepot(dep({
        'action': rhActionDeciderGrille,
        'cible': ficheId,
        'libelle': '${valider ? 'Validation' : 'Rejet'} de la version de la grille salariale (effet au $libelleEffet)',
        'valeurs': {'valider': valider, if (motif != null && motif.trim().isNotEmpty) 'motif': motif.trim()},
      }));
      return r == null ? const [] : [r];
    }
    try {
      m.collection(colGrillesSalariales).mettreAJour(ficheId, champsDecisionGrilleDe(valider: valider, valideur: valideur, date: _iso(aujourdhui), motif: motif));
    } on EcritureRefusee catch (e) {
      return [RefusRh('ECRITURE_REFUSEE', e.motif, 'Corriger la saisie.')];
    }
    _notifier(
        type: 'grille_decidee',
        poste: '$prefixePosteGeste$gesteRhReglerGrille',
        libelle: valider ? 'Grille salariale validée (effet au $libelleEffet)' : 'Grille salariale rejetée (effet au $libelleEffet)',
        // VD-17 (08/12/2026) : ni l'auteur ni le valideur ne sont nommés ; l'onglet « Versions datées » les dit.
        detail: valider ? 'La version proposée a été validée.' : 'La version proposée a été rejetée. Le motif figure à l’onglet « Versions datées ».',
        ecran: ecranGrilleSalariale,
        reference: ficheId);
    return const [];
  }
}
