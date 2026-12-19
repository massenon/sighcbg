// LE MODULE RH À TRAVERS LES POSTES (lot 6 du module RH, Direction de Baguidi, 24/11/2026). Règles PURES partagées par la mère (qui décide à chaque écriture d'un poste), par le pont du poste
// et par le banc Node (miroir `packages/sync/banc/rh-synchro.js`, mêmes vecteurs `test/vecteurs/rh_synchro.json`).
//
// LES AFFECTATIONS suivent le dossier du personnel vers la mère (famille A, une fiche par VERSION de lignée, jamais réécrite) :
//  (a) IDENTITÉ PAR LE CONTENU : agent + poste + début + type (`rhIdAffectationContenu`). La même affectation saisie sur deux postes ne fait qu'UNE lignée ; la seconde saisie est acceptée sans
//      effet, ses champs différents (motif, auteur, pièce) gardés en `saisiesConcurrentes` (sans perte) ;
//  (b) une CLÔTURE ne se défait jamais : une version concurrente qui rouvrirait (fin effacée, archivage levé) n'efface ni la fin ni l'archivage ; elle est gardée en historique ;
//  (c) deux versions concurrentes de la même lignée (même rang, écrites sur deux postes hors ligne) : la PLUS RÉCENTE (horloge de la mère : la dernière reçue) l'emporte, l'ancienne est gardée en
//      `historique` ;
//  (d) un CHEVAUCHEMENT né hors ligne (deux lignées du même agent au même poste qui se recouvrent) n'est jamais refusé à la mère (la saisie est faite) : il est SIGNALÉ en conflit nommé
//      `AFFECTATION_CHEVAUCHANTE` sur la fiche arrivée la seconde, et alerté ; la RH clôture ou archive l'une des deux, rien n'est perdu ;
//  (e) DROIT relu à la mère : l'auteur déclare son rôle (`roleAuteur`) ; la mère relit `rh_affecter_poste` (ouverture, correction) ou `rh_cloturer_affectation` (clôture, archivage) dans SA matrice.
//
// LA RÉMUNÉRATION ET LA GRILLE restent écrites par la MÈRE SEULE (famille R, diffusées chiffrées, jamais vers un téléphone) : un fileul DÉPOSE sa proposition, sa décision ou sa version de grille
// (`validationsDeposees`, genre `rh_remuneration`) ; la mère relit le DROIT PAIE et le geste de l'auteur dans SA matrice, refait les contrôles du domaine (une validation n'est jamais faite par
// l'auteur de la proposition) et écrit sous le nom de l'auteur.
//
// Aucun rôle n'est écrit ici : les gestes viennent de `gestes_reserves.dart`, la matrice décide.
library;

import 'dart:convert';

import '../droits/gestes_reserves.dart' show DroitsGestes, gesteRhAffecterPoste, gesteRhCloturerAffectation;
import '../sync/gestion_synchronisee.dart' show empreinteContenu;
import '../validation/validation.dart' show RefusValidation, valInstant;
import '../validation/validation_deposee.dart' show VerdictDepot, valDepotDeposee;
import 'reprise_rh.dart' show colAffectations, colGrillesSalariales, colLignesRemuneration, prefixeAffectation;

/// Les collections du module RH qui VOYAGENT des postes vers la mère comme de l'activité (famille A, règles de `rhAffectationDecider`).
const List<String> rhCollectionsActivite = [colAffectations];

/// LA CLÉ DE SIGNATURE DES BADGES (Direction, 06/12/2026) : une collection de CONFIGURATION de la mère (famille R), diffusée chiffrée aux postes desktop, jamais vers un téléphone.
const String rhColSecretsBadges = 'secretsRh';

/// Les collections du module RH que la MÈRE SEULE écrit (famille R) : un fileul les DÉPOSE (genre [valGenreRhRemuneration]).
const List<String> rhCollectionsDeposees = [colLignesRemuneration, colGrillesSalariales];

/// Le champ qui déclare le rôle de l'auteur d'une écriture (jamais gardé sur la fiche).
const String rhChampRoleAuteur = 'roleAuteur';

/// Codes nommés.
const String rhCodeRoleAuteurAbsent = 'ROLE_AUTEUR_ABSENT';
const String rhCodeDroitAffectation = 'DROIT_AFFECTATION_REQUIS';
const String rhCodeAffectationImmuable = 'AFFECTATION_IMMUABLE';
const String rhCodeChevauchante = 'AFFECTATION_CHEVAUCHANTE';
const String rhCodeClotureMaintenue = 'CLOTURE_MAINTENUE';
const String rhCodeDroitPaie = 'DROIT_PAIE_REQUIS';

/// Le genre de dépôt de la rémunération et de la grille, et ses actions.
const String valGenreRhRemuneration = 'rh_remuneration';
const String rhActionProposer = 'proposer';
const String rhActionDecider = 'decider';
const String rhActionGrille = 'grille';

/// La décision (valider, rejeter avec motif) d'une version PROPOSÉE de la grille (Direction, 25/11/2026) : la mère la rejoue sous le geste `rh_valider_remuneration` de l'auteur.
const String rhActionDeciderGrille = 'grille_decider';
const List<String> rhActionsRemuneration = [rhActionProposer, rhActionDecider, rhActionGrille, rhActionDeciderGrille];

typedef RefusRhSync = ({String code, String motif, String geste});

String _s(Object? v) => '${v ?? ''}';
String _jour(Object? v) {
  final s = _s(v).trim();
  return s.length >= 10 ? s.substring(0, 10) : s;
}

bool _egal(Object? a, Object? b) => jsonEncode(a) == jsonEncode(b);

/// L'IDENTITÉ par le contenu de la PREMIÈRE version d'une affectation (a) : agent + poste + début + type. Les versions suivantes de la lignée portent `<lignée>#v<n>` (domaine,
/// `affectation_poste.dart`). La même affectation saisie sur deux postes a donc le même identifiant partout.
String rhIdAffectationContenu(String agentId, String posteId, Object? debut, String type) =>
    [prefixeAffectation, empreinteContenu([agentId.trim(), posteId.trim(), _jour(debut), type.trim()])].join('-');

/// Les champs qui FONT l'identité d'une version : changer l'un d'eux n'est pas une correction, c'est une autre affectation (ou une autre version).
const List<String> rhChampsIdentiteAffectation = ['agentId', 'posteId', 'debut', 'type', 'lignee', 'version'];

int _version(Map<String, Object?> f) => (f['version'] is num) ? (f['version'] as num).toInt() : (int.tryParse(_s(f['version'])) ?? 1);
bool _archivee(Map<String, Object?> f) => f['statut'] == 'archive';
bool _close(Map<String, Object?> f) => _jour(f['fin']).isNotEmpty;

/// (e) Le geste qu'exige une version : ouverture ou correction → affecter ; clôture ou archivage → clôturer.
String rhGesteAffectation(Map<String, Object?> champs) => (_version(champs) > 1 && (_close(champs) || _archivee(champs))) ? gesteRhCloturerAffectation : gesteRhAffecterPoste;

/// (e) Le contrôle de DROIT que la mère refait pour un poste : `null` si recevable.
RefusRhSync? rhAffectationRefusDroit(Map<String, Object?> champs, {required DroitsGestes gestes}) {
  final role = _s(champs[rhChampRoleAuteur]).trim();
  if (role.isEmpty) {
    return (
      code: rhCodeRoleAuteurAbsent,
      motif: 'L’affectation ne dit pas le rôle de son auteur : la mère ne peut pas relire le droit.',
      geste: 'Mettre le poste à jour, puis refaire le geste'
    );
  }
  final g = rhGesteAffectation(champs);
  if (!gestes.peut(role, g)) {
    return (
      code: rhCodeDroitAffectation,
      motif: 'Le rôle « $role » ne détient pas le geste réservé « $g » : l’affectation n’est pas écrite.',
      geste: 'Demander à un rôle qui détient le geste, ou à la Direction de l’accorder dans Rôles et permissions › Gestes réservés'
    );
  }
  return null;
}

/// Une alerte nommée posée sur la fiche par la mère.
class AlerteRh {
  const AlerteRh(this.code, this.message);
  final String code;
  final String message;
  Map<String, Object?> versJson() => {'code': code, 'message': message};
}

/// La décision de la mère : un refus nommé (rien n'est écrit), les champs à ÉCRIRE (création ou fusion), les alertes ; [rejeu] : rien ne change.
class DecisionAffectationSync {
  const DecisionAffectationSync({this.refus, this.ecrire = const {}, this.alertes = const [], this.rejeu = false});
  final RefusRhSync? refus;
  final Map<String, Object?> ecrire;
  final List<AlerteRh> alertes;
  final bool rejeu;
}

bool _chevauche(Map<String, Object?> a, Map<String, Object?> b) {
  final d1 = _jour(a['debut']), f1 = _jour(a['fin']), d2 = _jour(b['debut']), f2 = _jour(b['fin']);
  if (d1.isEmpty || d2.isEmpty) return false;
  final finAvant = f1.isNotEmpty && f1.compareTo(d2) < 0;
  final debutApres = f2.isNotEmpty && d1.compareTo(f2) > 0;
  return !(finAvant || debutApres);
}

/// Les versions COURANTES (la plus haute de chaque lignée) parmi [toutes].
List<Map<String, Object?>> _courantes(Iterable<Map<String, Object?>> toutes) {
  final m = <String, Map<String, Object?>>{};
  for (final a in toutes) {
    final l = _s(a['lignee']).isEmpty ? _s(a['id']) : _s(a['lignee']);
    final c = m[l];
    if (c == null || _version(a) >= _version(c)) m[l] = a;
  }
  return m.values.toList();
}

/// LA DÉCISION DE LA MÈRE pour une version d'affectation écrite par un poste (a à d). [type] : `creer`, `modifier` ou `archiver`. [champs] : ce que l'écriture pose (sans le rôle déclaré).
/// [actuel] : la fiche de même identifiant que la mère détient (`null` à la première arrivée). [existantes] : toutes les versions que la mère détient (pour le chevauchement). [maintenant] : l'instant
/// de la MÈRE (ISO UTC), qui ordonne les versions concurrentes.
DecisionAffectationSync rhAffectationDecider({
  required String type,
  required Map<String, Object?> champs,
  Map<String, Object?>? actuel,
  Iterable<Map<String, Object?>> existantes = const [],
  required String maintenant,
}) {
  final metier = {...champs}..remove(rhChampRoleAuteur);
  if (type == 'archiver') {
    return const DecisionAffectationSync(refus: (
      code: rhCodeAffectationImmuable,
      motif: 'Une affectation ne s’archive pas sur place : l’archivage est une nouvelle version de sa lignée.',
      geste: 'Archiver l’affectation depuis l’écran « Affectation de poste » (une version archivée est ajoutée)'
    ));
  }

  if (actuel == null) {
    // Première arrivée de cette version : écrite telle quelle. (d) Chevauchement né hors ligne : signalé, jamais refusé.
    final ecrire = <String, Object?>{};
    final alertes = <AlerteRh>[];
    if (!_archivee(metier)) {
      final lignee = _s(metier['lignee']).isEmpty ? _s(metier['id']) : _s(metier['lignee']);
      for (final a in _courantes(existantes)) {
        final la = _s(a['lignee']).isEmpty ? _s(a['id']) : _s(a['lignee']);
        if (la == lignee || _archivee(a)) continue;
        if (_s(a['agentId']) == _s(metier['agentId']) && _s(a['posteId']) == _s(metier['posteId']) && _chevauche(a, metier)) {
          ecrire['conflitAffectation'] = {'code': rhCodeChevauchante, 'avec': la, 'le': maintenant};
          alertes.add(AlerteRh(rhCodeChevauchante,
              'Deux affectations du même agent au même poste se chevauchent (nées hors ligne sur deux postes) : la RH clôture ou archive l’une des deux. Rien n’est perdu.'));
          break;
        }
      }
    }
    return DecisionAffectationSync(ecrire: ecrire, alertes: alertes);
  }

  // La même version arrive une seconde fois (même identifiant).
  final idChange = {for (final k in rhChampsIdentiteAffectation) if (metier.containsKey(k) && !_egal(actuel[k], metier[k]) && !(k == 'debut' && _jour(actuel[k]) == _jour(metier[k]))) k};
  if (idChange.isNotEmpty) {
    return DecisionAffectationSync(refus: (
      code: rhCodeAffectationImmuable,
      motif: 'Une version d’affectation ne change ni d’agent, ni de poste, ni de date de début, ni de type (${idChange.join(', ')}).',
      geste: 'Ouvrir une nouvelle affectation, ou corriger par une nouvelle version'
    ));
  }
  final differents = {for (final e in metier.entries) if (e.key != 'id' && e.key != 'idSync' && !e.key.startsWith('_') && !_egal(actuel[e.key], e.value)) e.key: e.value};
  if (differents.isEmpty) return const DecisionAffectationSync(rejeu: true);

  // (a) La PREMIÈRE version saisie deux fois (identité par le contenu) : la première reçue est gardée ; les champs différents de la seconde, conservés à part.
  if (_version(actuel) <= 1) {
    final deja = [for (final x in (actuel['saisiesConcurrentes'] as List? ?? const [])) if (x is Map) x.cast<String, Object?>()];
    if (deja.any((x) => _egal(x['champs'], differents))) return const DecisionAffectationSync(rejeu: true);
    return DecisionAffectationSync(ecrire: {
      'saisiesConcurrentes': [
        ...deja,
        {'le': maintenant, 'champs': differents}
      ]
    });
  }

  // (b, c) Une version suivante écrite sur deux postes : la plus récente l'emporte, l'ancienne en historique ; une clôture ou un archivage ne se défait jamais.
  final ecrire = <String, Object?>{...differents};
  final alertes = <AlerteRh>[];
  final precedent = {for (final k in differents.keys) k: actuel[k]};
  if (_close(actuel) && differents.containsKey('fin') && _jour(differents['fin']).isEmpty) {
    ecrire.remove('fin');
    alertes.add(const AlerteRh(rhCodeClotureMaintenue, 'Une version concurrente rouvrait une affectation close : la clôture est maintenue, la version concurrente est gardée en historique.'));
  }
  if (_archivee(actuel) && differents.containsKey('statut') && differents['statut'] != 'archive') {
    ecrire.remove('statut');
    alertes.add(const AlerteRh(rhCodeClotureMaintenue, 'Une version concurrente levait l’archivage d’une affectation : l’archivage est maintenu, la version concurrente est gardée en historique.'));
  }
  final historique = [for (final x in (actuel['historique'] as List? ?? const [])) if (x is Map) x.cast<String, Object?>()];
  ecrire['historique'] = [
    ...historique,
    {'remplaceeLe': maintenant, 'champs': precedent, if (alertes.isNotEmpty) 'versionRefusee': differents}
  ];
  return DecisionAffectationSync(ecrire: ecrire, alertes: alertes);
}

/// Les affectations EN CONFLIT nommé (chevauchement né hors ligne) que le poste affiche : les versions courantes qui portent `conflitAffectation`.
List<Map<String, Object?>> rhAffectationsEnConflit(Iterable<Map<String, Object?>> toutes) =>
    [for (final a in _courantes(toutes)) if (a['conflitAffectation'] is Map && !_archivee(a)) a];

// ---------------------------------------------------------------------------------------------------------------------------------------------
// La rémunération et la grille : déposées par un fileul, appliquées par la mère
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le contrôle du DROIT PAIE relu par la mère (comme le personnel déposé par une demande d'import) : `null` si l'auteur le détient.
RefusRhSync? rhRefusDroitPaie({required bool aLeDroitPaie, required String role}) => aLeDroitPaie
    ? null
    : (
        code: rhCodeDroitPaie,
        motif: 'Le rôle « $role » ne détient pas le droit paie sur la mère : la rémunération déposée n’est pas appliquée, rien n’est écrit.',
        geste: 'Demander à la Direction le droit paie de ce rôle (Rôles et permissions), ou faire le geste depuis un rôle qui le détient'
      );

/// La fiche de DÉPÔT d'un geste de rémunération ([rhActionsRemuneration]) ; dédoublonnée (un même dépôt qui attend la mère n'est pas doublé). [valeurs] : ce que la mère rejoue (jamais un
/// montant dans le libellé ni le journal technique : le dépôt est réservé à la mère et au poste auteur).
VerdictDepot rhRemunerationDeposer({
  required String action,
  required String cible,
  required String libelle,
  required String role,
  required String acteur,
  required String poste,
  required DateTime maintenant,
  required List<Map<String, Object?>> depots,
  required String Function() nouvelId,
  required Map<String, Object?> valeurs,
}) {
  if (!rhActionsRemuneration.contains(action)) {
    return const VerdictDepot.refus(RefusValidation('ACTION_INCONNUE', 'Ce geste de rémunération ne se dépose pas.', 'Choisir proposer, décider ou régler la grille'));
  }
  for (final d in depots) {
    if (d['statut'] != 'archive' && d['etat'] == valDepotDeposee && d['genre'] == valGenreRhRemuneration && d['action'] == action && d['cible'] == cible &&
        d['demandePar'] == acteur && d['demandePoste'] == poste && _egal(d['valeurs'], valeurs)) {
      return VerdictDepot.ok(d, dejaDepose: true);
    }
  }
  return VerdictDepot.ok({
    'id': nouvelId(),
    'statut': 'actif',
    'genre': valGenreRhRemuneration,
    'famille': 'rh_remuneration_$action',
    'action': action,
    'collection': action == rhActionGrille || action == rhActionDeciderGrille ? colGrillesSalariales : colLignesRemuneration,
    'cible': cible,
    'libelle': libelle,
    'etat': valDepotDeposee,
    'demandeRole': role,
    'demandePar': acteur,
    'demandePoste': poste,
    'demandeLe': valInstant(maintenant),
    'valeurs': valeurs,
  });
}

/// Le dépôt de rémunération de CE poste qui attend encore la mère pour [cible] (`null` : aucun) : l'écran dit « transmis à la mère, en attente ».
Map<String, Object?>? rhDepotEnAttente(Iterable<Map<String, Object?>> depots, String action, String cible) {
  for (final d in depots) {
    if (d['statut'] != 'archive' && d['genre'] == valGenreRhRemuneration && d['action'] == action && d['cible'] == cible && d['etat'] == valDepotDeposee) return d;
  }
  return null;
}
