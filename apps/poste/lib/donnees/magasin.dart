import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:sigh_domaine/sigh_domaine.dart' show collectionInstantanesStock;
import 'package:sigh_domaine/sigh_domaine.dart' as dom show metaMigree;
import 'package:sigh_domaine/sigh_domaine.dart' as d show colAvoirsTiersAncienne, typeAvoirFactureTiers, tiersCollectionsAPrefixe, natureFactureConsommablesSemence, blocCollectionsAPrefixe, cmGardeEcriture;
import 'tiers_poste.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show ServicesClinique, FonctionsClinique, TypesVacation, cfbMotifArchivageJeuDemo;
import 'package:sigh_domaine/sigh_domaine.dart' as vers show colModalitesVersement, colTypesVersement, migrerTypesOperateurs, migrerModalitesSansType, motifArchivageModaliteSansType, motifArchivageTypeOperateur, MigrationTypesOperateurs, versementsSemesAValider, sourceValidationVersements;
import 'package:sigh_domaine/sigh_domaine.dart' show Agent, cfaModelesSemesAReformuler, cfaModelesSemesAValider, cfaCorrectionModeleSeme, ElementsReference, colElementsReference, colVersements, gardeVersement, colRapprochementsVersement, gardeRapprochement, DocumentsFiscaux, colDocumentsFiscaux, gardeFicheAide, AssMigrationGaranties, RapportMigrationConstantes, assGardeGarantie, assFactureSousGrille, assMigrerGaranties, hosMigrerConstantes, cpaDoublonsDuPlan, cpcGardeArchives, cpcGardeClotures, cpcGardeEcritures, cpcGardeJournalReserve, cpaGardeEcritureValidee, gardePresenceValideeRh, gardeRegimeIndividuelRh, gardePlanningPersonnaliseRh, gardeSeuil, tarChampsPrixLecture, tarGardeLecture, tarGardeProduitRg02, tarGardeVersion, cpcGardeBudgets, ptaCollectionActions, ptaCollectionPlans, ptaGardeAction, ptaGardePlan, planningCollectionsSync, DroitsGestes, ContenuDonnees, migrerDonnees, schemaCleMeta, ErreurSchemaDonnees, refusMigrationALancer, blocGardeConsentement, blocGardeTexteConsentement, blocGardeIntervention;

import 'package:sigh_domaine/sigh_domaine.dart' show colMouvementsCaisse, gardeMouvementCaisse, colSessionsCaisse, colBonsRetour, colModelesCertificat, patGardePiece, patGardeModele, stkGardeMouvement;
import 'package:sigh_domaine/sigh_domaine.dart' show colModelesRapports, gardeModeleRapport;
import 'package:sigh_domaine/sigh_domaine.dart' show colGarantiesAssure, assGardeGrilleAssure;
import 'package:sigh_domaine/sigh_domaine.dart' show colAffectations, colLignesRemuneration, colGrillesSalariales, collectionsRhCarriere, gardeAffectationRh, gardeLigneRemunerationRh, gardeGrilleSalarialeRh;

import 'affectations_poste.dart' show contexteAffectations;
import 'persistance.dart';

typedef Fiche = Map<String, Object?>;

/// Refus NOMMÉ d'une écriture par une GARDE posée sur la collection (`S.garder` de la maquette) : un exercice clos refuse toute écriture, d'où
/// qu'elle vienne. Rien n'a été écrit ; le refus est journalisé (RG-12).
class EcritureRefusee implements Exception {
  const EcritureRefusee(this.collection, this.operation, this.motif);
  final String collection;
  final String operation;
  final String motif;
  @override
  String toString() => motif;
}

/// Une collection du magasin (`S.collection(nom)` de la maquette) : fiches actives / archivées, archivage LOGIQUE annulable (RG-14 : jamais de
/// suppression physique). Lecture SYNCHRONE — c'est ce qui permet aux écrans de se composer comme ceux de la maquette.
///
/// C'est la COUTURE vers la persistance : ce magasin est en mémoire, hydraté depuis le jeu de démonstration ; la base locale et le journal
/// d'opérations (plan S4) viendront derrière la même interface sans toucher aux écrans.
class CollectionMagasin extends ChangeNotifier {
  CollectionMagasin(this.nom, Iterable<Fiche> fiches,
      {this.journal, this.module = '—', this.entite})
      : _fiches = [
          for (final f in fiches) {...f}
        ];
  final String nom;
  final List<Fiche> _fiches;

  /// QUI a provoqué chaque insertion faite sur CE poste (clé d'identité de l'acteur de la session, en mémoire seulement : jamais écrite dans la fiche ni synchronisée).
  /// La modale de notification s'en sert pour ne pas ouvrir une alerte que l'utilisateur vient de provoquer lui-même.
  final Map<String, String> auteursLocaux = {};
  String? Function()? auteurCourant;

  /// L'étiquette du poste qui préfixe les identifiants créés ici (`null` ou vide : identifiant sans préfixe, comme avant).
  String Function()? prefixePoste;

  /// HORODATAGE DE CRÉATION (décision AD du 23/11/2026) : quand elle est posée, chaque fiche insérée reçoit `_creeLe` (l'instant de sa création, en UTC, ISO 8601) si elle n'en porte pas déjà un.
  /// Écrit UNE fois : la garde de la collection refuse ensuite de le modifier ([gardeHorodatageCreation]). Il voyage avec la fiche (synchronisé).
  DateTime Function()? horlogeCreation;

  /// RG-12 : toute écriture est journalisée (qui, quand, quoi, valeurs avant / après) — aucune action anonyme. `null` : collection de journal.
  final void Function(String action, String module, String entite,
      String reference, Object? avant, Object? apres)? journal;
  final String module;
  final String? entite;

  /// POINT D'EXTENSION (additif) : des gardes de lecture seule posées SUR la collection — `garde(operation, fiche)` rend le motif du refus ou
  /// `null`. Opérations : `inserer`, `modifier` (la fiche telle qu'elle serait après la mise à jour), `archiver`. Une garde refusée journalise et lève
  /// [EcritureRefusee] AVANT toute écriture : masquer un bouton ne protège rien.
  final List<String? Function(String operation, Fiche fiche)> _gardes = [];
  void garder(String? Function(String operation, Fiche fiche) garde) =>
      _gardes.add(garde);

  /// Les gardes sont LEVÉES le temps d'un geste précis ([sansGardes]) : un compteur, pour qu'un geste imbriqué ne les rétablisse pas trop tôt.
  int _gardesLevees = 0;

  /// Exécute [f] avec les gardes de cette collection levées. RÉSERVÉ à un geste que le domaine a déjà contrôlé de bout en bout et qui a sa propre raison de passer outre :
  /// l'écriture directe d'un import de configuration à un FILEUL (« option c » de la Direction, lot IMP-C), dont la mère reste l'autorité par la demande qui la double.
  /// Jamais pour l'écriture d'un agent ordinaire : la garde protège précisément contre elle.
  T sansGardes<T>(T Function() f) {
    _gardesLevees++;
    try {
      return f();
    } finally {
      _gardesLevees--;
    }
  }

  void _controler(String operation, Fiche fiche) {
    if (_gardesLevees > 0) return;
    for (final g in _gardes) {
      final motif = g(operation, fiche);
      if (motif != null) {
        journal?.call('Écriture refusée', '—', nom,
            '${fiche['id'] ?? fiche['numero'] ?? ''}', null, {'op': operation, 'motif': motif});
        throw EcritureRefusee(nom, operation, motif);
      }
    }
  }

  static String _ref(Fiche f) =>
      '${f['numero'] ?? f['reference'] ?? f['code'] ?? f['id']}';

  /// Insère une fiche (`col.insert`) : un identifiant `<PREFIXE><rang>` est attribué s'il manque ; rend la fiche et la fonction qui l'ARCHIVE
  /// (une insertion ne se défait pas par suppression physique, RG-14).
  ({Fiche fiche, VoidCallback annuler}) inserer(Fiche f,
      {String prefixe = 'ID'}) {
    final nouvelle = {...f};
    final horloge = horlogeCreation;
    if (horloge != null && '${nouvelle[champCreation] ?? ''}'.isEmpty) nouvelle[champCreation] = horloge().toUtc().toIso8601String();
    if (_gardes.isNotEmpty) _controler('inserer', nouvelle);
    // Une collection qui voyage entre postes avec des identifiants PROPRES au poste (le planning) préfixe l'identifiant de l'étiquette du poste : `F1-PLN00005`. Deux postes hors ligne ne
    // forment alors jamais deux fiches du même identifiant, et un renvoi d'une fiche à une autre (proposition → vacation) désigne la même fiche partout.
    final poste = prefixePoste?.call() ?? '';
    nouvelle['id'] ??= '${poste.isEmpty ? '' : '$poste-'}$prefixe${(_fiches.length + 1).toString().padLeft(5, '0')}';
    // La maquette insère EN TÊTE (`db[name].unshift`) : l'ordre d'une collection se voit (tris à égalité, ordre d'un lot transmis à la MECeF).
    _fiches.insert(0, nouvelle);
    final auteur = auteurCourant?.call();
    if (auteur != null) auteursLocaux['${nouvelle['id']}'] = auteur;
    journal?.call(
        'Création', module, entite ?? nom, _ref(nouvelle), null, null);
    notifyListeners();
    return (fiche: nouvelle, annuler: () => archiver(nouvelle['id']));
  }

  /// Ajoute une fiche À LA FIN, sans journal : l'amorçage de démonstration d'un écran (`db[nom].push` de la maquette, sans `log`). Jamais pour une écriture
  /// de l'agent : celle-là passe par [inserer] et se journalise (RG-12).
  void ajouterSansJournal(Fiche f, {bool enTete = false, bool notifier = true}) {
    if (enTete) {
      _fiches.insert(0, {...f});
    } else {
      _fiches.add({...f});
    }
    if (notifier) notifyListeners();
  }

  /// Annonce aux écouteurs un changement fait SANS notification ([ajouterSansJournal] avec `notifier: false`) : l'amorçage d'un écran, posé pendant sa
  /// construction, ne peut pas réveiller les écouteurs d'autres widgets en pleine construction ; il les prévient à la fin de l'image.
  void signaler() => notifyListeners();

  /// Applique une fiche REÇUE d'un autre poste (la mère) : insérée si elle manque, remplacée sinon. Sans journal local (la mère l'a déjà écrit), sans garde
  /// (la garde protège contre l'écriture de l'agent, pas contre la mère) et sans prendre la tête de la collection. Rend vrai si quelque chose a changé.
  bool appliquerDistante(Fiche f) {
    final id = f['id'];
    final i = _fiches.indexWhere((x) => x['id'] == id);
    if (i < 0) {
      _fiches.add({...f});
    } else {
      if (_memeContenu(_fiches[i], f)) return false;
      _fiches[i]
        ..clear()
        ..addAll(f);
    }
    notifyListeners();
    return true;
  }

  static bool _memeContenu(Fiche a, Fiche b) => jsonEncode(a) == jsonEncode(b);

  static bool estArchivee(Fiche f) => f['statut'] == 'archive';

  /// SUPPRIMÉE DÉFINITIVEMENT (Direction, 29/11/2026) : la « pierre tombale » d'une fiche archivée que l'administrateur a supprimée. Elle ne garde que son identité (`id`, `idSync`, `_creeLe`) et les marques
  /// de la suppression (date, auteur, motif) : toutes les données ont été effacées. Elle reste dans la collection pour VOYAGER par la synchronisation (sans elle, un autre poste rendrait la fiche à
  /// la mère) et pour ne jamais réattribuer son identifiant ; aucune liste, aucun compteur ni aucune recherche ne la voit ([actives], [archivees], [toutes], [parId]).
  static const statutSupprime = 'supprime';
  static bool estSupprimee(Fiche f) => f['statut'] == statutSupprime;

  List<Fiche> get actives => [
        for (final f in _fiches)
          if (!estArchivee(f) && !estSupprimee(f)) f
      ];
  /// Une fiche archivée par la MISE EN PRODUCTION (archivage du jeu de démonstration) : elle n'est plus une donnée de la clinique, elle ne se lit que dans la Corbeille de « Système ».
  static bool archiveeParLeJeu(Fiche f) => estArchivee(f) && f['_motifArchivage'] == cfbMotifArchivageJeuDemo;

  /// Les fiches archivées PAR L'UTILISATEUR (les sections « archivés » des écrans). Celles que la mise en production a archivées avec le jeu de démonstration n'y paraissent plus : un poste mis
  /// en production montre des écrans vides, pas les restes du jeu (Direction, 21/11/2026). Tout reste restaurable depuis la Corbeille : voir [archiveesAvecJeu].
  List<Fiche> get archivees => [
        for (final f in _fiches)
          if (estArchivee(f) && !archiveeParLeJeu(f)) f
      ];

  /// TOUTES les fiches archivées, celles du jeu de démonstration comprises (la Corbeille et les bilans de vidage).
  List<Fiche> get archiveesAvecJeu => [
        for (final f in _fiches)
          if (estArchivee(f)) f
      ];
  /// Toutes les fiches que les écrans peuvent voir : les pierres tombales des suppressions définitives n'en font pas partie.
  List<Fiche> get toutes => List.unmodifiable([
        for (final f in _fiches)
          if (!estSupprimee(f)) f
      ]);

  /// Toutes les fiches, pierres tombales comprises : RÉSERVÉ à la persistance, à l'export portable et au pont de synchronisation, qui doivent porter une suppression définitive aux autres postes.
  List<Fiche> get toutesAvecSupprimees => List.unmodifiable(_fiches);
  Fiche? parId(Object? id) => _fiches.where((f) => f['id'] == id && !estSupprimee(f)).firstOrNull;

  /// Plafonne le tampon : seules les `max` fiches les plus RÉCENTES (en tête) sont gardées (réservé au journal d'audit, dont le plafond est celui de la maquette).
  void plafonner(int max) {
    if (_fiches.length > max) _fiches.removeRange(max, _fiches.length);
  }

  /// Remplace TOUT le contenu de la collection (CFG › « Jeux de test » : vider les données d'activité, régénérer le jeu de démonstration). Aucun journal ici :
  /// l'appelant inscrit le geste dans le journal conservé (RG-12). Les gardes de la collection ne jouent pas — c'est une remise à neuf, non une écriture de fiche.
  void remplacerContenu(Iterable<Fiche> fiches) {
    _fiches
      ..clear()
      ..addAll([
        for (final f in fiches) {...f}
      ]);
    notifyListeners();
  }

  /// Met à jour des champs de la fiche (`col.update`) et rend la fonction qui RESTITUE l'état d'avant. Rien n'est supprimé : un champ ajouté
  /// par la mise à jour est retiré à l'annulation.
  VoidCallback mettreAJour(Object? id, Fiche patch, {bool journaliser = true}) {
    final f = parId(id);
    if (f == null) return () {};
    if (_gardes.isNotEmpty) _controler('modifier', {...f, ...patch});
    final avant = <String, Object?>{for (final k in patch.keys) k: f[k]};
    final existait = {for (final k in patch.keys) k: f.containsKey(k)};
    f.addAll(patch);
    if (journaliser) {
      journal?.call('Modification', module, entite ?? nom, _ref(f), avant, {for (final k in patch.keys) k: patch[k]});
    }
    notifyListeners();
    return () {
      for (final k in patch.keys) {
        existait[k]! ? f[k] = avant[k] : f.remove(k);
      }
      journal?.call('Annulation', module, entite ?? nom, _ref(f), null, null);
      notifyListeners();
    };
  }

  /// Retire un CHAMP d'une fiche sans passer par les gardes ni le journal : l'entretien d'un marquage posé par le poste lui-même (le « en attente de la mère » de l'import d'un fileul,
  /// lots IMP-D et IMP-E). Jamais pour une donnée métier : [mettreAJour] est le geste qui se journalise.
  void retirerChamp(Object? id, String champ) {
    final f = parId(id);
    if (f == null || !f.containsKey(champ)) return;
    f.remove(champ);
    notifyListeners();
  }

  /// Archive la fiche (`statut: 'archive'`, ancien statut conservé) et rend la fonction qui ANNULE — une annulation doit être possible
  /// et visible (CLAUDE.md, « quatre pièges »).
  VoidCallback archiver(Object? id) {
    final f = parId(id);
    if (f == null || estArchivee(f)) return () {};
    if (_gardes.isNotEmpty) _controler('archiver', f);
    f['statutAvantArchivage'] = f['statut'];
    f['statut'] = 'archive';
    journal?.call('Archivage', module, entite ?? nom, _ref(f),
        {'statut': f['statutAvantArchivage']}, {'statut': 'archive'});
    notifyListeners();
    return () => restaurer(id);
  }

  /// ARCHIVE EN BLOC toutes les fiches actives (mise en production du jeu de démonstration, D6 du 09/11/2026) : même état que [archiver] (`statut: 'archive'`,
  /// ancien statut gardé, donc restaurable depuis la Corbeille), plus les [marques] (date, auteur, motif). Les gardes de la collection ne jouent pas : c'est
  /// une remise du jeu, non l'écriture d'une fiche par un agent (comme [remplacerContenu]). Aucun journal ici — l'appelant écrit une entrée par collection
  /// (RG-12) ; une seule notification pour toute la collection. Une fiche DÉJÀ archivée n'est pas touchée : sa date et son motif d'origine se conservent.
  /// Rend le nombre de fiches archivées et, parmi elles, celui des brouillons ([estBrouillon]).
  /// [filtre] (facultatif) restreint l'archivage aux fiches qu'il accepte : les fiches FICTIVES d'une collection conservée (`cfbFichesDuJeuConservees`) ; absent, toutes.
  ({int archivees, int brouillons}) archiverTout({required Map<String, Object?> marques, bool Function(Fiche)? estBrouillon, bool Function(Fiche)? filtre}) {
    var n = 0, b = 0;
    for (final f in _fiches) {
      if (estArchivee(f)) continue;
      if (filtre != null && !filtre(f)) continue;
      if (estBrouillon != null && estBrouillon(f)) b++;
      f['statutAvantArchivage'] = f['statut'];
      f['statut'] = 'archive';
      f.addAll(marques);
      n++;
    }
    if (n > 0) notifyListeners();
    return (archivees: n, brouillons: b);
  }

  /// SUPPRIME DÉFINITIVEMENT des fiches ARCHIVÉES (Direction, 29/11/2026) : jamais une fiche active. Chaque fiche est remplacée par sa pierre tombale (voir [estSupprimee]) : ses données sont EFFACÉES, seules
  /// l'identité et les marques (`_supprimeLe`, `_supprimePar`, `_motifSuppression`) restent. Le journal (RG-12) garde le motif et l'auteur, jamais les valeurs effacées. Les gardes de la collection ne
  /// jouent pas : le domaine a déjà contrôlé le geste de bout en bout (droit, motif, sauvegarde, références). Rend le nombre de fiches supprimées ; une fiche non archivée est ignorée.
  int supprimerDefinitivement(Iterable<Object?> ids, {required String motif, required String par, required DateTime quand}) {
    var n = 0;
    for (final id in ids.toList()) {
      final i = _fiches.indexWhere((x) => x['id'] == id);
      if (i < 0) continue;
      final f = _fiches[i];
      if (!estArchivee(f)) continue;
      final ref = _ref(f);
      // Chaque champ de la fiche est mis à `null` (et non retiré) : la synchronisation fusionne champ par champ, un champ absent resterait à sa dernière valeur chez les autres postes ; le `null` EFFACE partout.
      final tombale = <String, Object?>{
        for (final k in f.keys)
          if (k != 'id' && k != 'idSync' && k != champCreation) k: null,
        'id': f['id'],
        if ('${f['idSync'] ?? ''}'.isNotEmpty) 'idSync': f['idSync'],
        if ('${f[champCreation] ?? ''}'.isNotEmpty) champCreation: f[champCreation],
        'statut': statutSupprime,
        '_supprimeLe': quand.toUtc().toIso8601String(),
        '_supprimePar': par,
        '_motifSuppression': motif.trim(),
      };
      _fiches[i] = tombale;
      journal?.call('Suppression définitive', module, entite ?? nom, ref, {'statut': 'archive'}, {'statut': statutSupprime, 'motif': motif.trim()});
      n++;
    }
    if (n > 0) notifyListeners();
    return n;
  }

  void restaurer(Object? id) {
    final f = parId(id);
    if (f == null || !estArchivee(f)) return;
    // Les marques posées par l'archivage en bloc ne survivent pas à la restauration : une fiche restaurée n'est plus « archivée le … ».
    f.remove('_archiveLe');
    f.remove('_archivePar');
    f.remove('_motifArchivage');
    final avant = f.remove('statutAvantArchivage');
    if (avant == null) {
      f.remove('statut');
    } else {
      f['statut'] = avant;
    }
    journal?.call('Restauration', module, entite ?? nom, _ref(f),
        {'statut': 'archive'}, {'statut': avant});
    notifyListeners();
  }
}

class Magasin {
  Magasin([
    Map<String, Iterable<Fiche>> jeux = const {},
    this.poste = 'POSTE',
    this.referentiels = const {},
  ])  : _jeux = {for (final e in jeux.entries) e.key: e.value},
        _origine = {for (final e in jeux.entries) e.key: e.value},
        _idsOrigine = {
          for (final e in jeux.entries) e.key: {for (final f in e.value) '${f['id']}'}
        } {
    // La liasse déposée et le classeur de baseline sont des DONNÉES de la base (import daté) : le registre du domaine les lit dans la collection de ce magasin.
    if (jeux.containsKey(colDocumentsFiscaux)) DocumentsFiscaux.brancher(() => collection(colDocumentsFiscaux).toutes);
    // LES SERVICES de la clinique (champs « Service » de tous les écrans) : l'organisation (`secteurs`) et les spécialités actives de CE magasin, sans liste écrite dans le code.
    ServicesClinique.brancher(() => collection('secteurs').actives, () => collection('specialites').actives);
    // LES FONCTIONS des agents : la semence du domaine, complétée par la collection `fonctions` (onglet « Fonctions » de l'Organisation).
    FonctionsClinique.brancher(() => collection('fonctions').toutes);
    // LES TYPES DE VACATION (RH, Direction, 06/12/2026) : la graine du domaine, complétée par la collection `typesVacation` (référentiel réglable depuis le planning).
    TypesVacation.brancher(() => collection(TypesVacation.collection).toutes);
  }

  /// Le jeu d'origine tel que livré (jamais modifié : les collections en tiennent des COPIES) et son index par identifiant, construit à la demande.
  final Map<String, Iterable<Fiche>> _origine;
  final Map<String, Map<String, Fiche>> _indexOrigine = {};

  /// L'étiquette de CE poste dans la clinique (posée par le pont d'activité à sa création) : elle préfixe les identifiants du planning.
  String etiquettePoste = '';

  /// La fiche du jeu d'origine d'identifiant [id], ou `null` (fiche créée depuis). Sert de point de départ commun aux compteurs (stock, règlements).
  Fiche? ficheOrigine(String nom, String id) =>
      (_indexOrigine[nom] ??= {for (final f in (_origine[nom] ?? const <Fiche>[])) '${f['id']}': f})[id];

  /// Les identifiants des fiches du jeu D'ORIGINE livré avec le poste, par collection (avant toute fusion avec le disque). Ces fiches existent à l'identique sur
  /// TOUS les postes : leur identité de synchronisation est leur identifiant même.
  final Map<String, Set<String>> _idsOrigine;
  Set<String> idsOrigine(String nom) => _idsOrigine[nom] ?? const <String>{};

  /// Référentiels STATIQUES de la maquette (`D.ANALYSES`, `D.TYPES_CHAMBRE`…) : ils ne sont pas des collections, on ne les écrit pas.
  final Map<String, Object?> referentiels;

  List<Fiche> referentiel(String nom) => [
        for (final f in (referentiels[nom] as List? ?? const []))
          (f as Map).cast<String, Object?>()
      ];
  final Map<String, Iterable<Fiche>> _jeux;
  final Map<String, CollectionMagasin> _c = {};

  /// Identifiant du poste, porté par chaque entrée du journal.
  final String poste;

  /// Agent connecté, posé par la coque : le journal ne connaît jamais d'action anonyme.
  String utilisateur = 'Système';

  /// L'agent NOMINATIF de la session (A1) : quand il est posé, chaque entrée du journal porte aussi son identifiant de compte et son matricule, pas
  /// seulement un nom. `null` : aucune session nominative (le journal garde alors [utilisateur] seul, comme avant).
  Agent? acteur;

  /// La clé d'identité de l'acteur courant (compte nominatif, sinon nom du journal).
  String get cleActeur => acteur?.utilisateurId.isNotEmpty == true ? acteur!.utilisateurId : utilisateur;

  /// La coque pose l'acteur de la session : le nom du journal en découle. Un seul geste, pour que le nom et l'identifiant ne divergent jamais.
  void poserActeur(Agent a) {
    acteur = a;
    utilisateur = a.nom;
  }

  /// Le COMPTE qui signe une décision déposée (section AI, 16/11/2026) : l'identifiant `utilisateurs.id` de l'agent NOMINATIF de la session ; `null` pour une session de
  /// démonstration ou sans agent (la mère refuse alors la décision, `COMPTE_NON_INSCRIT`).
  String? get compteSignataire {
    final a = acteur;
    if (a == null || a.demonstration || a.utilisateurId.isEmpty) return null;
    return a.utilisateurId;
  }

  // --- Persistance -------------------------------------------------------------------------------------------------------------------------------
  Persistance? _persistance;
  final Set<String> _sales = {};
  Timer? _minuterie;
  Duration _delaiEcriture = const Duration(milliseconds: 400);
  Future<void> _enCours = Future.value();

  /// Les problèmes de relecture du dernier démarrage (fichier illisible mis de côté), à dire à l'écran.
  List<String> get problemesPersistance => _persistance?.problemes ?? const [];

  /// Épure les JEUX DE DÉPART (ceux des assets) SANS ouvrir aucune collection : un build sans jeu garde ainsi son garde-fou avant le branchement de la persistance, qui exige
  /// qu'aucune collection n'ait encore été lue (`brancherPersistance`). Ouvrir les collections ici faisait refuser le démarrage (fenêtre blanche, 24/11/2026).
  void epurerJeuxDeDepart(Map<String, List<Fiche>> Function(Map<String, List<Fiche>>) epurer, Iterable<String> noms) {
    // Magasin déjà lu (tests, outils) : l'épuration passe par les collections ouvertes, comme avant.
    if (_c.isNotEmpty) {
      final epure = epurer({for (final n in noms) n: collection(n).toutesAvecSupprimees});
      epure.forEach((n, l) => collection(n).remplacerContenu(l));
      return;
    }
    final brut = <String, List<Fiche>>{for (final n in noms) if (_jeux.containsKey(n)) n: [for (final f in _jeux[n]!) f]};
    epurer(brut).forEach((n, l) => _jeux[n] = l);
  }

  /// BRANCHE LE DISQUE. Ce qui a été écrit lors d'un démarrage précédent REMPLACE le jeu d'origine, collection par collection ; une collection jamais
  /// écrite reste celle du jeu. Ensuite chaque écriture marque sa collection, et une minuterie (400 ms après le dernier geste) ne réécrit que celles
  /// qui ont changé : sérialiser tout le magasin à chaque geste serait quadratique. À appeler UNE fois, avant la première lecture d'une collection.
  Future<void> brancherPersistance(Persistance p,
      {Duration delai = const Duration(milliseconds: 400), Set<String> fusionnables = const {}, bool migrer = true}) async {
    if (_persistance != null) throw StateError('La persistance est déjà branchée.');
    if (_c.isNotEmpty) throw StateError('La persistance se branche avant la première lecture d\'une collection.');
    _delaiEcriture = delai;
    final ecrit = await p.lireTout();
    final meta = await p.lireMeta();
    // UN JEU D'ORIGINE QUI CHANGE NE SE PERD PAS (Direction, 03/11/2026) : quand le jeu livré avec le poste a changé depuis le dernier lancement, les fiches
    // des collections de [fusionnables] (référentiels, paramétrage) qui MANQUENT au magasin enregistré y sont ajoutées. On n'écrase rien, on ne retire rien :
    // ce que l'agent a saisi ou modifié reste, ce que la nouvelle version apporte arrive. L'activité de démonstration, elle, n'est jamais rajoutée.
    // LA VERSION DU FORMAT DES DONNÉES ET SA CHAÎNE DE MIGRATIONS (décision 12, 17/11/2026). Le schéma écrit en méta est lu AVANT tout geste : un magasin écrit par une version PLUS RÉCENTE du
    // logiciel est REFUSÉ en le nommant (`ErreurSchemaDonnees`, SCHEMA_PLUS_RECENT) : rien n'est lu, rien n'est écrit, jamais d'écrasement silencieux. Sinon la chaîne ordonnée
    // (`migrationsDonnees`, domaine) amène le magasin à la forme courante ; la FORME D'ORIGINE de chaque collection modifiée est rangée à part (`conserverAvantMigration`) AVANT que la forme
    // convertie ne soit écrite : une migration n'est jamais seulement destructive. La migration n°1 est celle des constantes d'avant le lot B (13/11/2026) : tension « 12/8 » en deux nombres,
    // diurèse d'accueil des litres aux millilitres (UNE fois : sans marque sur un poste peuplé, elle date d'avant le lot ; l'ancienne marque `formeConstantes` reste écrite).
    // La migration n° 3 (reprise du dossier du personnel) lit l'organigramme du JEU LIVRÉ quand le poste ne l'a jamais écrit sur le disque (lecture seule).
    final resultat = migrerDonnees(ContenuDonnees(ecrit, meta), horloge: horloge, objet: 'Le magasin de ce poste', reference: referenceMigration());
    // LE DÉMARRAGE NE MIGRE JAMAIS SEUL (Direction, 23/11/2026, BG 4) : avec [migrer] faux (le démarrage de l'application), un magasin d'un format plus ancien n'est PAS ouvert ; la migration se lance
    // explicitement par le parcours « Mise à jour du logiciel » (copie vérifiée récente exigée). Aucun fichier n'a été écrit à ce stade. Les tests de données gardent la valeur par défaut.
    if (!migrer && resultat.aFait) throw ErreurSchemaDonnees(refusMigrationALancer(resultat.schemaAvant, resultat.schemaApres, objet: 'Le magasin de ce poste'));
    var metaMigree = meta;
    if (resultat.aFait || meta[schemaCleMeta] == null || meta['formeConstantes'] != formeConstantes) {
      for (final e in resultat.formesAvant.entries) {
        await p.conserverAvantMigration(e.key, e.value);
      }
      for (final e in resultat.modifiees.entries) {
        ecrit[e.key] = e.value;
        await p.ecrire(e.key, e.value);
      }
      final trace = resultat.journal.where((j) => j['numero'] == 1);
      if (trace.isNotEmpty) {
        final d = trace.first;
        migrationConstantes = RapportMigrationConstantes()
          ..tensionsScindees = (d['tensionsScindees'] as num?)?.toInt() ?? 0
          ..tensionsIllisibles = (d['tensionsIllisibles'] as num?)?.toInt() ?? 0
          ..diuresesConverties = (d['diuresesConverties'] as num?)?.toInt() ?? 0
          ..modifiees.addAll({for (final e in resultat.modifiees.entries) e.key: e.value});
      }
      metaMigree = {...dom.metaMigree(meta, resultat), 'formeConstantes': formeConstantes};
      await p.ecrireMeta(metaMigree);
    }
    schemaDesDonnees = resultat.schemaApres;
    migrationsJouees = resultat.journal;
    final empreinte = _empreinteJeu(fusionnables);
    final fusionnees = <String, List<Fiche>>{};
    if (ecrit.isNotEmpty && meta['jeu'] != empreinte) {
      for (final n in fusionnables) {
        final present = ecrit[n];
        if (present == null) continue;
        final ids = {for (final f in present) f['id']};
        final manquantes = [
          for (final f in (_jeux[n] ?? const <Fiche>[]))
            if (!ids.contains(f['id'])) {...f}
        ];
        if (manquantes.isNotEmpty) fusionnees[n] = [...present, ...manquantes];
      }
    }
    for (final e in ecrit.entries) {
      _jeux[e.key] = fusionnees[e.key] ?? e.value;
    }
    collectionsLuesDuDisque = {...ecrit.keys};
    for (final e in fusionnees.entries) {
      await p.ecrire(e.key, e.value);
    }
    if (meta['jeu'] != empreinte) await p.ecrireMeta({...metaMigree, 'jeu': empreinte});
    jeuxFusionnes = fusionnees.map((k, v) => MapEntry(k, v.length - (ecrit[k]?.length ?? 0)));
    _persistance = p;
  }

  /// Les collections du JEU LIVRÉ que la chaîne de migrations peut LIRE (jamais écrire) quand le disque ne les porte pas : l'organigramme des postes (migration n° 3).
  Map<String, List<Map<String, Object?>>> referenceMigration() => {
        if (_jeux['postes'] != null) 'postes': [for (final f in _jeux['postes']!) Map<String, Object?>.from(f)]
      };

  /// La forme des constantes que ce poste écrit : 2 = tension en deux nombres (cmHg), diurèse en millilitres (lot B). À incrémenter si cette forme change encore.
  static const int formeConstantes = 2;

  /// Les noms de TOUTES les collections du magasin (celles du jeu et celles créées depuis), pour l'export complet.
  Iterable<String> get nomsCollections => {..._jeux.keys, ..._c.keys};

  /// Une COPIE de toutes les collections (fiches complètes, archivées comprises, RG-14) : le contenu de l'export portable. Les collections déjà rangées en mémoire passent par leur
  /// fiche courante ; la lecture n'en crée aucune de vide sans besoin.
  Map<String, List<Map<String, Object?>>> exporterCollections() => {
        for (final n in nomsCollections) n: [for (final f in collection(n).toutesAvecSupprimees) Map<String, Object?>.from(f)]
      };

  /// La méta PERSISTÉE du magasin (schéma, journal des migrations, empreinte du jeu), vide si la persistance n'est pas branchée.
  Future<Map<String, Object?>> metaPersistee() async => await _persistance?.lireMeta() ?? <String, Object?>{};

  /// Le schéma des données du magasin APRÈS la chaîne de migrations de l'ouverture (`null` : persistance non branchée), et les migrations que cette ouverture a jouées (journal sans contenu médical).
  int? schemaDesDonnees;
  List<Map<String, Object?>> migrationsJouees = const [];

  /// Ce que la migration des constantes a fait au dernier démarrage (`null` : poste neuf ou déjà à la bonne forme) : le poste le DIT, il ne change pas la donnée en silence.
  RapportMigrationConstantes? migrationConstantes;

  /// Les collections que ce démarrage a relues DU DISQUE (celles que le poste avait déjà écrites) : c'est ce qui distingue un magasin d'AVANT une nouvelle collection du
  /// jeu livré (reprise des prix : un poste qui avait des actes enregistrés mais pas de référentiel de prix).
  Set<String> collectionsLuesDuDisque = const {};

  /// Le jeu d'origine tel que livré avec le poste, pour une collection (jamais modifié).
  List<Fiche> jeuDOrigine(String nom) => [for (final f in (_origine[nom] ?? const <Fiche>[])) {...f}];

  /// Les collections dont des fiches nouvelles du jeu d'origine ont été ajoutées au démarrage, et combien (vide si le jeu n'a pas changé).
  Map<String, int> jeuxFusionnes = const {};

  /// L'empreinte du jeu d'origine : les identifiants des fiches des collections fusionnables (FNV-1a). Elle change quand une version livre de nouvelles fiches.
  String _empreinteJeu(Set<String> noms) {
    var h = 0x811c9dc5;
    for (final n in (noms.toList()..sort())) {
      for (final c in '$n:'.codeUnits) {
        h = ((h ^ c) * 0x01000193) & 0xffffffff;
      }
      for (final f in (_jeux[n] ?? const <Fiche>[])) {
        for (final c in '${f['id']},'.codeUnits) {
          h = ((h ^ c) * 0x01000193) & 0xffffffff;
        }
      }
    }
    return h.toRadixString(16);
  }

  void _marquerSale(String nom) {
    _sales.add(nom);
    _minuterie ??= Timer(_delaiEcriture, () {
      _minuterie = null;
      ecrireMaintenant();
    });
  }

  /// Écrit tout de suite les collections modifiées (fermeture du poste, perte du focus, test). Rend quand c'est écrit.
  Future<void> ecrireMaintenant() {
    final p = _persistance;
    if (p == null) return Future.value();
    _minuterie?.cancel();
    _minuterie = null;
    final noms = _sales.toList();
    _sales.clear();
    _enCours = _enCours.then((_) async {
      var echec = false;
      for (final n in noms) {
        final col = _c[n];
        if (col == null) continue;
        try {
          await p.ecrire(n, col.toutesAvecSupprimees);
        } catch (e) {
          // Une écriture qui échoue est REPROGRAMMÉE, jamais perdue en silence ; la coque la dit par [erreurPersistance].
          echec = true;
          erreurPersistance.value = 'Écriture de « $n » impossible sur le disque : $e';
          _marquerSale(n);
        }
      }
      if (!echec) erreurPersistance.value = null;
    });
    return _enCours;
  }

  /// Le dernier échec d'écriture sur le disque (`null` : tout va bien). La coque le montre ; un poste qui ne sait plus écrire doit le dire.
  final ValueNotifier<String?> erreurPersistance = ValueNotifier<String?>(null);

  /// Horloge du journal (fixable par un test).
  DateTime Function() horloge = DateTime.now;

  static const _modules = {
    'factures': 'M8',
    'avoirs': 'M8',
    'taches': 'SOCLE',
    'patients': 'M1',
    'ordonnances': 'M2',
    'demandesAnalyses': 'M5',
    'demandesImagerie': 'M2',
    'ecritures': 'M12',
    'naturesFacture': 'CFG',
    'typesVersement': 'CFG',
    'modalitesVersement': 'CFG',
    'versements': 'M8',
    'rapprochementsVersement': 'M8',
    'instantanesStock': 'M6',
    'sessionsCaisse': 'M8',
    'mouvementsCaisse': 'M8',
    'bonsRetour': 'M8',
    'coupuresCaisse': 'CFG',
    // Éléments de référence enrichissables (23/11/2026) : allergies, antécédents, natures de visite de médecine du travail (famille A : fiches descriptives).
    'elementsReference': 'M1',
    'actes': 'CFG',
    'produits': 'M6',
    'mouvements': 'M6',
    'remboursements': 'M8',
    'facturesMere': 'M9',
    'facturesTiers': 'M9',
    // Les fiches d'aide de l'assistant (17/11/2026) : rédigées et validées à l'écran de la configuration.
    'fichesAide': 'CFG',
    'avoirsTiers': 'M9',
    'tiersPayeurs': 'M9',
    'reglementsTiers': 'M9',
    'lettragesTiers': 'M9',
    'dispensations': 'M6',
    'dotations': 'M6',
    'ventesComptoir': 'M6',
    'emplacements': 'M6',
    'inventaires': 'M6',
    'comptagesInventaire': 'M6',
    'lots': 'M6',
    'transferts': 'M6',
    'valorisationsSage': 'M6',
    'besoins': 'M7',
    'commandes': 'M7',
    'facturesFournisseurs': 'M7',
    'fournisseurs': 'M7',
    'livraisons': 'M7',
    'pvReceptions': 'M7',
    'catalogueTarifs': 'M8',
    // Lot T6 : le référentiel de prix unique (famille R : la mère seule écrit) et les demandes d'un fileul (famille B : ajout seul, la mère applique).
    'tarifs': 'CFG',
    'versionsTarif': 'CFG',
    'propositionsTarif': 'CFG',
    'visitesHospi': 'M3',
    'appels': 'M2',
    'reunions': 'M13',
    'courriers': 'M13',
    'evenementsEtablissement': 'M13',
    'planAnnuel': 'M13',
    'plansTravail': 'M13',
    'ptaAxes': 'M13',
    'ptaEtats': 'M13',
    'ptaFinancements': 'M13',
    'ambulance': 'M13',
    'ambulances': 'M13',
    'materiel': 'M13',
    'contreReferences': 'M1',
    'documentsPatient': 'M1',
    // Les documents comptables numérisés (Direction, 01/12/2026, `m12-documents-numerises`) : métadonnées des pièces scannées (le fichier vit chez la mère, comme les scans du dossier patient).
    'documentsComptables': 'M12',
    'fichiers': 'M1',
    // Lots OCR-prep et OCR-C : les versions du texte des scans (lecture machine, correction signée), leur file locale, le réglage décidé à la mère.
    'lecturesOcr': 'M1',
    'fileOcr': 'M1',
    'reglagesOcr': 'CFG',
    // Lot 2 : le référentiel de numérotation des pièces (une fiche par version datée de série, famille R).
    'seriesNumerotation': 'CFG',
    // La liasse fiscale déposée et le classeur de baseline : documents IMPORTÉS en base (source, date de dépôt, auteur), lus par M12.
    'documentsFiscaux': 'M12',
    'fichesReference': 'M1',
    'pieces': 'M1',
    'modelesCertificat': 'CFG',
    'secteurs': 'CFG',
    'fonctions': 'CFG',
    'postes': 'CFG',
    'analyses': 'M5',
    'typesPiece': 'CFG',
    'modelesMessage': 'CFG',
    'rappels': 'CFG',
    'certificats': 'CFG',
    'ressources': 'CFG',
    'fileAttente': 'M2',
    'soins': 'M2',
    'administrations': 'M3',
    'admissions': 'M3',
    'checklistsBloc': 'M3',
    'sallesBloc': 'M3',
    'interventionsBloc': 'M3',
    'consentementsBloc': 'M3',
    'textesConsentementBloc': 'M3',
    'modelesRapports': 'RAP',
    'cpa': 'M3',
    'crOperatoires': 'M3',
    'crAnesthesie': 'M3',
    'observations': 'M3',
    'rapportsMedicaux': 'M3',
    'releves': 'M3',
    'scoresGlasgow': 'M3',
    'surveillancesTransfusion': 'M3',
    'accouchements': 'M4',
    'cpon': 'M4',
    'crMaternite': 'M4',
    'deces': 'M4',
    'dossiersObstetricaux': 'M4',
    'grossesses': 'M4',
    'naissances': 'M4',
    'partogrammes': 'M4',
    'planificationFamiliale': 'M4',
    'ptme': 'M4',
    'registreSONU': 'M4',
    'soinsCuratifsMaternite': 'M4',
    'suiviMaternite': 'M4',
    // Spécification Maternité (08/12/2026) : suites de couches, avortements, soins après avortement, demandes d'imagerie de la maternité.
    'suitesCouches': 'M4',
    'avortements': 'M4',
    'soinsApresAvortement': 'M4',
    'demandesImagerieMaternite': 'M4',
    // Lot 1 des écrans (Direction, 08/12/2026) : vaccination du nouveau-né, tri à l'arrivée, soins infirmiers, transferts entre services.
    'vaccinationsNouveauNe': 'M4',
    'trisArrivee': 'M2',
    'transmissionsInfirmieres': 'M3',
    'evaluationsInfirmieres': 'M3',
    'bilansHydriques': 'M3',
    'transfertsServices': 'M3',
    // Suite du lot 1 des écrans (Direction, 08/12/2026) : urgences et santé publique, contrôle qualité et sous-traitance du laboratoire. Les comptes rendus
    // d'imagerie restent dans `resultatsImagerie` (aucun second registre).
    'passagesUrgences': 'M2',
    'declarationsMdo': 'M2',
    'vaccinations': 'M2',
    'suivisChroniques': 'M2',
    'controlesQualiteLabo': 'M5',
    'bordereauxSousTraitance': 'M5',
    // Lot 2 des écrans (Direction, 08/12/2026) : retours fournisseurs, kits d'urgence, rappels de lots, justifications du rapprochement MECeF, clôtures mensuelles,
    // historique des exports comptables, événements indésirables. Les demandes des services restent dans `dotations`, les accords préalables dans `bonsPriseEnCharge`.
    'retoursFournisseurs': 'M7',
    // Le bon de décaissement (caisse, M8) et le bordereau de déchets biomédicaux (hygiène, M10), 11/12/2026.
    'bonsDecaissement': 'M8',
    'bordereauxDasri': 'M10',
    'kitsUrgence': 'M6',
    'rappelsLots': 'M6',
    'justificationsMecef': 'M12',
    'cloturesMensuelles': 'M12',
    'exportsComptables': 'M12',
    'evenementsIndesirables': 'M13',
    'chambres': 'M3',
    'lits': 'M3',
    'rendezvous': 'M2',
    'visites': 'M2',
    'antecedents': 'M1',
    'documents': 'GED',
    'examensLabo': 'M5',
    'unitesLabo': 'M5',
    'variablesLabo': 'M5',
    'plagesReactif': 'M5',
    // Lot A2 : une fiche par VERSION de seuil de variation brutale (aucun seuil semé).
    'seuilsDelta': 'M5',
    'donneurs': 'M5',
    'poches': 'M5',
    'personnel': 'M10',
    // Module RH, lot 3 (24/11/2026) : versions d'affectation, lignes de rémunération, versions datées de la grille salariale.
    'affectations': 'M10',
    'lignesRemuneration': 'M10',
    'grillesSalariales': 'M10',
    'contrats': 'M10',
    'conges': 'M10',
    'missions': 'M10',
    'prestataires': 'M10',
    'fichesPoste': 'M10',
    'planning': 'M10',
    'presences': 'M10',
    'evaluations': 'M10',
    'assurancesPersonnel': 'M10',
    // Assurance du personnel (M10, Direction, 06/12/2026) : droits des agents, ayants droit, bons de prise en charge (non fiscalisés).
    'droitsAssurancePersonnel': 'M10',
    'ayantsDroitPersonnel': 'M10',
    'bonsPersonnel': 'M10',
    // Passe d'intégration de la vague 2 (07/12/2026) : les collections nées des chantiers du 06/12 et du 07/12, rattachées à leur module au journal.
    'publicationsPlanning': 'M10',
    'lotsPrimes': 'M10',
    'primesVariables': 'M10',
    'lotsBadges': 'M10',
    'piecesPersonnel': 'M10',
    'plagesBloquees': 'M2',
    'notesService': 'M13',
    'reclamations': 'M13',
    'favorisEtats': 'RAP',
    'reglagesEtats': 'RAP',
    // Dotations & action sociale (Direction, 08/12/2026) : donateurs, enveloppes de don, prises en charge sociales, campagnes gratuites (rangée secondaire du module M8).
    'donateurs': 'M8',
    'enveloppesDotation': 'M8',
    'prisesEnChargeSociales': 'M8',
    'campagnesGratuites': 'M8',
    'modelesRequetes': 'RAP',
    'bonsPriseEnCharge': 'M9',
    'guichetsCaisse': 'M8',
    'plafondsDecaissementCaisse': 'M8',
    'demandesRemboursement': 'M8',
    'journalFiscal': 'MECEF',
    // Ressources humaines, écrans hybrides et compléments (Direction, 06/12/2026).
    'typesVacation': 'M10',
    'sanctionsDisciplinaires': 'M10',
    'evenementsCarriere': 'M10',
    'formationsPersonnel': 'M10',
    'operationsHygiene': 'M10',
    'joursFeries': 'M10',
    'droitsConges': 'M10',
    'avenantsContrat': 'M10',
    'campagnesEvaluation': 'M10',
    'vacationsPrestataires': 'M10',
    'grillePrimes': 'M10',
    'historiquePrimes': 'M10',
    'beneficiairesPrimes': 'M10',
    'regimesTravail': 'M10',
    'baremeNS131': 'M10',
    'historiqueBareme': 'M10',
    'examensImagerie': 'M2',
    'variablesImagerie': 'M2',
    'clichesImagerie': 'M2',
    'resultatsImagerie': 'M2',
    'consultations': 'M2',
    'dossiersConsultation': 'M2',
    'prescriptions': 'M2',
    'constantes': 'M1',
    'pathologies': 'M2',
    // Les validations des artefacts que le code porte (check-listes du bloc, répartition des charges, barème de l'ITS, jeu d'import) : une fiche par cible.
    'validationsReferentiels': 'CFG',
    // Lot L0 : une fiche par VERSION de paramètre (immuable) et une ligne par usage d'une valeur par une pièce (ajout seul).
    'parametres': 'CFG',
    'usagesParametres': 'CFG',
    'soignants': 'M2',
    'notifications': 'M14',
    'souscripteurs': 'M9',
    'garanties': 'M9',
    // La grille propre d'un assuré (PRD-M8-M9-grilles-par-patient) : une ligne par version, rattachée à la couverture ; saisie à la caisse ou à « Assurés et cartes ».
    'garantiesAssure': 'M9',
    'couverturesAssurance': 'M9',
    'enquetes': 'M13',
    'reponsesEnquetes': 'M13',
    'jetonsEnquete': 'M13',
    'echeancesFiscales': 'M12',
    'specialites': 'M2',
    'conventionsVisites': 'M2',
    'situationsAib': 'M12',
    'baremeAib': 'M12',
    'parametresAib': 'CFG',
    // Le référentiel e-MCF (types de facture, groupes de taxe, modes de paiement) : versions datées, lu par les adaptateurs MECeF (24/11/2026).
    'referentielsEmcf': 'CFG',
    'confirmationsFiscales': 'CFG',
    'fichesDocumentaires': 'CFG',
    'comptes': 'M12',
    'banques': 'M12',
    'budgets': 'M12',
    'immobilisations': 'M12',
    'rapprochements': 'M12',
    'depenses': 'M12',
    'centresCouts': 'M12',
    'assureurs': 'M9',
    'relances': 'M9',
    'utilisateurs': 'M14',
    'identifiants': 'M14',
    'rbac': 'M14',
    'decisionsDroits': 'M14',
    'validationsDeposees': 'M13',
    // Lot IMP-C : les demandes d'import d'un fileul à la mère (fiche descriptive : le fileul dépose, la mère complète du verdict).
    'demandesImport': 'IMP',
    'tentativesConnexion': 'M14',
    'sessionsUtilisateur': 'M14',
    'politiqueSecurite': 'M14',
    'fichiersSauvegarde': 'M14',
    'tachesPlanifiees': 'M14',
    'executionsTaches': 'M14',
    'rolesBase': 'M14',
    'modulesManifeste': 'M14',
    'participations': 'M10',
    'evenements': 'M10',
    'badges': 'M10',
    'modelesBadge': 'M10',
    'pretsEtudes': 'M11',
    'avances': 'M11',
    'heuresSup': 'M11',
    'bulletins': 'M11',
    'exercices': 'M12',
    'objectifsPilotage': 'M12',
    'modulesActifs': 'CFG',
    'reglages': 'CFG',
    'identiteLegale': 'CFG',
    'obligationsFiscales': 'CFG',
    'historiqueObligations': 'CFG',
    'installationClinique': 'CFG',
    'support': 'SUP',
  };

  /// Une collection absente est VIDE, jamais une erreur : l'écran dit « aucun enregistrement » (état vide), comme la maquette.
  CollectionMagasin collection(String nom) {
    final neuve = !_c.containsKey(nom);
    final col = _collection(nom);
    // La liasse déposée et le classeur sont lus par le registre du domaine : une collection créée À L'USAGE (poste sans jeu, premier import) le branche aussi.
    if (neuve && nom == colDocumentsFiscaux) DocumentsFiscaux.brancher(() => col.toutes);
    // Les listes d'allergies, d'antécédents et de natures de visite se lisent aussi à cette collection (23/11/2026).
    if (neuve && nom == colElementsReference) ElementsReference.brancher(() => col.toutes);
    // E724/E725 : le plan du jeu porte deux fiches au même numéro (244100, 631810). Comme la maquette (`assainirPlan`, une fois au premier accès), on garde la
    // fiche du document et on ARCHIVE le doublon (RG-14). Fait APRÈS la création de la collection : l'archivage journalise, donc ouvre `audit`.
    if (neuve && nom == 'comptes') {
      for (final d in cpaDoublonsDuPlan(col.actives)) {
        col.archiver(d.$1);
      }
    }
    // LA NATURE DE FACTURE « CONSOMMABLES » (Direction, 23/11/2026, nuit) : une graine « à valider », ajoutée à la création de la collection si la clinique n'a ni cette nature ni une nature archivée du même
    // code. Identifiant fixe, aucune opération émise : la mère et chaque fileul aboutissent au même état. La clinique la renomme ou l'archive (RG-14) comme toute nature.
    if (neuve && nom == 'naturesFacture' && !col.toutes.any((f) => '${f['code']}' == 'CSMB' || '${f['libelle']}' == 'Consommables')) {
      col.ajouterSansJournal({'id': 'NATCSMB', 'statut': 'actif', ...d.natureFactureConsommablesSemence(ordre: col.toutes.length + 1)}, notifier: false);
    }
    // BE 12 (Direction, 23/11/2026) : « UNE SEULE collection d'avoirs ». Un poste qui porte encore l'ancienne collection `avoirsTiers` (v33) la verse dans `avoirs` à l'ouverture : chaque avoir est COPIÉ
    // (même identifiant, type `avoir_tiers_payeur`), l'ancienne fiche est ARCHIVÉE (RG-14, jamais supprimée), le journal le dit. Idempotente (un avoir déjà copié n'est pas recopié) et déterministe : la mère
    // et chaque fileul aboutissent au même état sans que la migration voyage.
    if (neuve && nom == 'avoirs' && (_jeux[d.colAvoirsTiersAncienne]?.isNotEmpty ?? false)) {
      final anciens = collection(d.colAvoirsTiersAncienne);
      var n = 0;
      for (final f in anciens.actives) {
        if (col.parId(f['id']) == null) {
          col.ajouterSansJournal({...f, 'type': f['type'] ?? d.typeAvoirFactureTiers, 'migreDe': d.colAvoirsTiersAncienne}, notifier: false);
          n++;
        }
        anciens.archiver(f['id']);
      }
      if (n > 0) journaliser('Migration', 'M9', 'Avoir', 'avoirsTiers vers avoirs', null, {'avoirsVerses': n, 'motif': 'Une seule collection d’avoirs (BE 12, 23/11/2026) ; l’ancienne est archivée.'});
    }
    // T13 : MIGRATION D'UN POSTE DÉJÀ PEUPLÉ. Chaque garantie qui ne porte pas de rang devient la version 1 de sa série, « depuis l'ouverture » : sa date d'effet RESTE vide (une date que personne n'a
    // saisie ne s'invente pas), aucun taux ni plafond ne change. Faite une fois à la création de la collection, idempotente et déterministe : la mère et chaque fileul aboutissent au même état
    // sans que la migration voyage (aucune opération n'est émise : `appliquerDistante` ne passe pas ici).
    if (neuve && nom == 'garanties') {
      final m = assMigrerGaranties(col.toutes);
      if (m.aFait) {
        for (final f in m.fiches) {
          col.mettreAJour(f['id'], {'version': f['version']}, journaliser: false);
        }
        migrationGaranties = m;
        journaliser('Migration', 'M9', 'Garantie', 'rang de version', null,
            {'series': m.series, 'versionsPosees': m.versionsPosees, 'doublonsSansDate': m.doublons, 'doublonsALecturePlusRecente': m.doublonsChangeant, 'dateEffet': 'inchangée : depuis l’ouverture'});
      }
    }
    // 21/11/2026 (Direction) : « un seul type Mobile Money ; MTN, Moov et Celtiis sont des opérateurs ». MIGRATION D'UN POSTE DÉJÀ INSTALLÉ qui a encore les anciens types « mtn » et « moov » à côté de « Mobile Money » :
    // ils sont ARCHIVÉS (RG-14, jamais supprimés, motif nommé sur la fiche et au journal), l'opérateur qu'ils nommaient devient une modalité du type Mobile Money s'il n'y figure pas. Les versements déjà écrits et les
    // factures gardent leur type d'origine, lisible (le libellé se lit sur la fiche archivée). Faite une fois à la création de la collection, idempotente et déterministe (mère et fileuls aboutissent au même état).
    if (neuve && nom == vers.colTypesVersement) {
      final mig = vers.migrerTypesOperateurs(col.toutes, collection(vers.colModalitesVersement).toutes);
      if (mig.aFait) {
        for (final id in mig.aArchiver) {
          col.mettreAJour(id, {'motifArchivage': vers.motifArchivageTypeOperateur, 'archiveLe': horloge().toIso8601String()}, journaliser: false);
          col.archiver(id);
        }
        final mods = collection(vers.colModalitesVersement);
        for (final f in mig.modalitesACreer) {
          mods.inserer(f);
        }
        migrationTypesOperateurs = mig;
        journaliser('Migration', 'CFG', 'Type de versement', 'opérateurs Mobile Money', null,
            {'archives': mig.aArchiver, 'operateursCrees': [for (final f in mig.modalitesACreer) f['libelle']], 'motif': vers.motifArchivageTypeOperateur});
      }
    }
    // 02/12/2026 (Direction) : « tout valider » les modèles de messages. Un poste déjà amorcé porte encore les modèles SEMÉS « à valider » : ils sont validés une fois, à l'ouverture de la collection
    // (trace sur la fiche et au journal) ; un modèle dont le texte a été réécrit garde son état. Idempotent : un modèle validé n'est plus retenu.
    if (neuve && nom == 'modelesMessage') {
      // 02/12/2026 (Direction) : le canal SMS est proposé pour les six modèles. Un poste déjà amorcé porte encore les textes d'origine (« santé », « résultat », « reliquat dû ») : ils sont reformulés une
      // fois, de façon neutre ; un texte que la clinique a réécrit n'est jamais touché. Idempotent.
      final reformules = cfaModelesSemesAReformuler(col.toutes);
      for (final e in reformules.entries) {
        col.mettreAJour(e.key, {'texte': e.value}, journaliser: false);
      }
      if (reformules.isNotEmpty) journaliser('Migration', 'CFG', 'Modèle de message', 'texte neutre pour le SMS', null, {'reformules': reformules.keys.toList(), 'motif': 'Canal SMS proposé pour tous les modèles ; texte rendu neutre (ADR-0009).'});
      final ids = cfaModelesSemesAValider(col.toutes);
      for (final f in col.toutes.where((f) => ids.contains('${f['id']}')).toList()) {
        col.mettreAJour('${f['id']}', cfaCorrectionModeleSeme(f, horloge()), journaliser: false);
      }
      if (ids.isNotEmpty) journaliser('Migration', 'CFG', 'Modèle de message', 'validation de la Direction', null, {'valides': ids, 'motif': 'Modèles de messages proposés validés.'});
    }
    // 02/12/2026 (Direction) : l'écran « Opérateurs GSM » était VIDE sur un poste dont la collection portait d'anciennes modalités sans type. Elles sont archivées (RG-14, motif nommé) et MTN, Moov,
    // Celtiis (validés) sont créés sous « Mobile Money », une fois, à l'ouverture de la collection. Idempotent ; une collection vide ou déjà typée n'est pas touchée.
    if (neuve && nom == vers.colModalitesVersement) {
      final mig = vers.migrerModalitesSansType(col.toutes);
      if (mig.aFait) {
        for (final id in mig.aArchiver) {
          col.mettreAJour(id, {'motifArchivage': vers.motifArchivageModaliteSansType, 'archiveLe': horloge().toIso8601String()}, journaliser: false);
          col.archiver(id);
        }
        for (final f in mig.modalitesACreer) {
          col.inserer(f);
        }
        journaliser('Migration', 'CFG', 'Modalité de versement', 'opérateurs Mobile Money', null,
            {'archives': mig.aArchiver, 'operateursCrees': [for (final f in mig.modalitesACreer) f['libelle']], 'motif': vers.motifArchivageModaliteSansType});
      }
    }
    // 01/12/2026 (Direction) : « je valide » Espèces, TPE, Mobile Money et MTN, Moov, Celtiis. Un poste déjà installé porte encore ces fiches SEMÉES « à confirmer » : elles sont validées une fois,
    // à l'ouverture de la collection (auteur, motif et date tracés sur la fiche et au journal) ; une fiche créée par la clinique garde son statut. Idempotent.
    if (neuve && (nom == vers.colTypesVersement || nom == vers.colModalitesVersement)) {
      final ids = vers.versementsSemesAValider(col.toutes);
      for (final id in ids) {
        col.mettreAJour(id, {'aConfirmer': false, 'confirmePar': 'Direction', 'confirmeMotif': vers.sourceValidationVersements, 'confirmeLe': horloge().toIso8601String()}, journaliser: false);
      }
      if (ids.isNotEmpty) journaliser('Migration', 'CFG', nom == vers.colTypesVersement ? 'Type de versement' : 'Modalité de versement', 'validation de la Direction', null, {'valides': ids, 'motif': vers.sourceValidationVersements});
    }
    return col;
  }

  /// Ce que la migration des types « opérateur » (mtn, moov) a fait à l'ouverture de la collection (`null` : rien à faire, poste neuf ou déjà migré) : le poste le DIT.
  vers.MigrationTypesOperateurs? migrationTypesOperateurs;

  /// Ce que la migration des garanties a fait à l'ouverture de la collection (`null` : rien à faire, poste neuf ou déjà migré) : le poste le DIT, il ne change pas la donnée en silence.
  AssMigrationGaranties? migrationGaranties;

  CollectionMagasin _collection(String nom) => _c.putIfAbsent(nom, () {
        final c = CollectionMagasin(nom, _jeux[nom] ?? const [],
            // `identifiants` (hachés des mots de passe) : le journal inscrit le GESTE et la référence, JAMAIS les valeurs avant / après.
            journal: nom == 'audit'
                ? null
                : (nom == 'identifiants'
                    ? (a, m, e, r, avant, apres) => journaliser(a, m, e, r, null, null)
                    : journaliser),
            module: _modules[nom] ?? '—');
        if (nom == 'notifications') c.auteurCourant = () => acteur?.utilisateurId.isNotEmpty == true ? acteur!.utilisateurId : utilisateur;
        // Une fiche d'aide VALIDÉE ne se réécrit pas, tenu AU MOTEUR (masquer un bouton ne protège rien) ; la réception d'une fiche de la mère ne passe pas par les gardes.
        if (nom == 'fichesAide') c.garder((op, f) => gardeFicheAide(op, f, c.parId(f['id'])));
        // Un versement est une ligne de journal : jamais modifié, jamais archivé (la contre-passation est une autre ligne). Son identifiant porte l'étiquette du poste (deux postes, deux identités).
        if (nom == colVersements) c.garder(gardeVersement);
        // Une facture porte l'horodatage de sa création (23/11/2026, décision AD) : posé à l'insertion, jamais modifié ensuite. Le poste compare cet instant à celui d'un lot d'import au lieu de supposer.
        // Un instantané du stock est FIGÉ : il ne se réécrit jamais (23/11/2026, décision AC) ; l'archivage (RG-14) reste permis.
        if (nom == collectionInstantanesStock) c.garder((op, f) => op == 'modifier' ? 'INSTANTANE_FIGE : un instantané du stock est figé, il ne se modifie pas. Geste : attendre l’instantané du jour suivant.' : null);
        // LE TEXTE D'UN CERTIFICAT (23/11/2026) : une pièce délivrée ne se réécrit pas (texte, signataire, date, destinataire : on corrige par un nouveau certificat qui la référence) et une
        // version de modèle de texte ne se réécrit pas non plus (nouvelle version datée, avec motif). Tenu AU MOTEUR : masquer un bouton ne protège rien ; la réception d'une fiche de la mère ne passe pas par les gardes.
        if (nom == 'pieces') c.garder((op, f) => patGardePiece(op, f, c.parId(f['id'])));
        if (nom == colModelesCertificat) c.garder((op, f) => patGardeModele(op, f, c.parId(f['id'])));
        if (nom == 'factures') {
          c.horlogeCreation = () => horloge();
          c.garder((op, f) => gardeHorodatageCreation(op, f, c.parId(f['id'])));
        }
        // Un rapprochement Mobile Money est lui aussi une ligne de journal (23/11/2026) : ajout seul, jamais modifié ni archivé.
        if (nom == colRapprochementsVersement) c.garder(gardeRapprochement);
        // La caisse par sessions (23/11/2026) : un mouvement de caisse (remboursement, alimentation) est une ligne de journal, ajout seul.
        if (nom == colMouvementsCaisse) c.garder(gardeMouvementCaisse);
        // LE JOURNAL DES MOUVEMENTS DE STOCK EST INALTÉRABLE (Direction, 06/12/2026) : son contenu ne se modifie pas, il ne s'archive pas ; seul le « Annuler » du geste qui vient d'écrire un
        // mouvement sur ce poste le défait (les fiches insérées ici sont reconnues par identité). Une erreur se corrige par un mouvement inverse tracé (`stkCorrigerMouvement`).
        if (nom == 'mouvements') {
          final ici = Set<Fiche>.identity();
          c.garder((op, f) {
            if (op == 'inserer') ici.add(f);
            return stkGardeMouvement(op, f, c.parId(f['id']), annulationDuGeste: op == 'archiver' && ici.contains(f));
          });
        }
        // Les fiches d'aide (17/11/2026) portent, comme le planning, l'étiquette du poste dans leur identifiant. Les documents comptables numérisés aussi (01/12/2026) : deux postes hors ligne
        // n'écrivent jamais la même fiche.
        if (planningCollectionsSync.contains(nom) || nom == 'fichesAide' || nom == 'documentsComptables' || nom == colVersements || nom == colRapprochementsVersement || d.tiersCollectionsAPrefixe.contains(nom) || d.blocCollectionsAPrefixe.contains(nom) || nom == colModelesRapports || nom == colSessionsCaisse || nom == colMouvementsCaisse || nom == colBonsRetour || nom == colGarantiesAssure) c.prefixePoste = () => etiquettePoste;
        // LES FACTURES À UN TIERS (23/11/2026) : une pièce émise née des lignes ne se réécrit jamais ; une version de tiers, un règlement reçu et un lettrage non plus (nouvelle version datée, avoir, délettrage motivé).
        // LA PROGRAMMATION DU BLOC (23/11/2026) : une intervention terminée ou annulée ne se réécrit pas ; un consentement signé non plus (seule la révocation motivée se pose).
        if (nom == 'interventionsBloc') c.garder((op, f) => blocGardeIntervention(op, f, c.parId(f['id'])));
        if (nom == 'consentementsBloc') c.garder((op, f) => blocGardeConsentement(op, f, c.parId(f['id'])));
        // Un texte de consentement VALIDÉ par le médecin responsable (23/11/2026) ne se réécrit pas : une nouvelle version porte la modification.
        if (nom == 'textesConsentementBloc') c.garder((op, f) => blocGardeTexteConsentement(op, f, c.parId(f['id'])));
        if (nom == 'facturesTiers') c.garder((op, f) => gardeFactureTiersLignes(this, op, f));
        if (nom == 'tiersPayeurs') c.garder((op, f) => gardeFigeeTiers(this, nom, op, f, const ['code', 'version', 'dateEffet', 'nom', 'ifu', 'type', 'delaiPaiementJours']));
        if (nom == 'reglementsTiers') c.garder((op, f) => gardeFigeeTiers(this, nom, op, f, const ['numero', 'tiersCode', 'date', 'montant', 'mode', 'referencePaiement']));
        if (nom == 'lettragesTiers') c.garder((op, f) => gardeFigeeTiers(this, nom, op, f, const ['reglementId', 'factureTiersId', 'tiersCode', 'montant']));
        if (_persistance != null) c.addListener(() => _marquerSale(nom));
        // `S.garder('ecritures', …)` de la maquette : la lecture seule d'un exercice clos est tenue AU MOTEUR, sur la collection — masquer un bouton ne
        // protège rien. La garde relit les exercices À CHAQUE écriture (une clôture validée ferme aussitôt).
        if (nom == 'ecritures') {
          c.garder((op, f) => cpcGardeEcritures(collection('exercices').toutes, f['date'],
              op: op, origineCloture: f['origineCloture'], origine: f['origine'], role: acteur?.role ?? '', gestes: DroitsGestes(fiches: collection('rbac').actives)));
          // Lot CLO (décision du 16/11/2026, § 6) : les journaux CL et AN sont RÉSERVÉS AU MOTEUR — seuls les gestes de clôture et d'ouverture les écrivent, quelle que
          // soit la voie (saisie, import, script) : la garde est sur la collection, la liste des journaux de la saisie ne fait que ne pas les proposer.
          c.garder(cpcGardeJournalReserve);
          // Référentiel SYSCOHADA (Direction, 07/12/2026 ; AUDCIF art. 19-20) : une écriture VALIDÉE est intangible — ni archivage, ni changement de compte, montant, date,
          // journal, libellé ou statut ; la correction passe par la contre-passation. La garde est au moteur (l'écran n'offre déjà pas ces commandes).
          c.garder((op, f) => cpaGardeEcritureValidee(op, f, c.parId(f['id'])));
          // CLÔTURE MENSUELLE (lot 2 des écrans, Direction, 08/12/2026) : un mois CLOS ferme la saisie de ses écritures (insertion, archivage, champs comptables, statut) ;
          // le lettrage reste ouvert. Tenu au moteur ; la garde relit les clôtures à chaque écriture.
          c.garder((op, f) => d.cmGardeEcriture(op, f, c.parId(f['id']), collection('cloturesMensuelles').toutes));
        }
        // Un budget d'un exercice CLÔTURÉ est en lecture seule, d'où que l'écriture vienne (écran, importation) : la garde est au moteur, l'écran la subit comme le fichier.
        if (nom == 'budgets') c.garder((op, f) => cpcGardeBudgets(collection('exercices').toutes, f['exercice']));
        // LE PLAN DE TRAVAIL ANNUEL (lot PTA, 17/11/2026) : un plan adopté ne se réécrit pas (programme figé, ni ajout ni retrait d'action ; le suivi reste ouvert), un plan clôturé ou
        // remplacé ne bouge plus, l'état d'un plan n'avance que dans son cycle. Tenu AU MOTEUR : masquer un bouton ne protège rien. La réception d'une fiche d'un autre poste
        // (`appliquerDistante`) ne passe pas par les gardes : c'est la mère qui refait le contrôle (`refusPlanTravail`, `refusActionPta`).
        if (nom == ptaCollectionActions) c.garder((op, f) => ptaGardeAction(op, f, c.parId(f['id']), collection(ptaCollectionPlans).toutes));
        if (nom == ptaCollectionPlans) c.garder((op, f) => ptaGardePlan(op, f, c.parId(f['id'])));
        // L'archive d'une clôture est IMMUABLE et le registre des clôtures est une piste d'audit (arbitrage du 05/11/2026).
        if (nom == 'archivesExercice') c.garder((op, f) => cpcGardeArchives(collection('archivesExercice').toutes, op, f['reference']));
        if (nom == 'clotures') c.garder((op, f) => cpcGardeClotures(op));
        // Lots L4 et L5 (planning individuel, circuit de validation) : une version de régime individuel est FIGÉE (elle explique des vacations déjà posées) et un
        // pointage validé ne se modifie pas directement, il se régularise. Tenus AU MOTEUR (`S.garder` de la maquette) : masquer un bouton ne protège rien.
        // Une version de modèle de rapport (23/11/2026) est figée : une nouvelle version porte tout changement ; l'archivage est une version « archivée » (RG-14).
        if (nom == colModelesRapports) c.garder((op, f) => gardeModeleRapport(op));
        if (nom == 'regimesIndividuels') c.garder((op, f) => gardeRegimeIndividuelRh(op));
        // AW (23/11/2026) : une version de planning personnalisé est figée comme une version de régime (famille B de la mère).
        if (nom == 'planningsPersonnalises') c.garder((op, f) => gardePlanningPersonnaliseRh(op));
        if (nom == 'presences') c.garder((op, f) => gardePresenceValideeRh(op, collection('presences').parId(f['id']), f));
        // MODULE RH, lot 3 (Direction, 24/11/2026) : une affectation ne se réécrit jamais (clôturer, corriger, archiver ajoutent une VERSION) et son insertion repasse le contrôle du domaine
        // (chevauchement, poste, agent, dates, motif, effectif cible s'il bloque) ; une ligne de rémunération ne change que par sa décision, jamais par son auteur ; une version de grille est figée.
        // Tenus AU MOTEUR : masquer un bouton ne protège rien. La réception d'une fiche de la mère (`appliquerDistante`) ne passe pas par les gardes. Identifiants préfixés par l'étiquette du poste.
        if (nom == colAffectations) c.garder((op, f) => gardeAffectationRh(op, f, contexte: () => contexteAffectations(this)));
        if (nom == colLignesRemuneration) c.garder((op, f) => gardeLigneRemunerationRh(op, f, c.parId(f['id'])));
        if (nom == colGrillesSalariales) c.garder((op, f) => gardeGrilleSalarialeRh(op, f, c.parId(f['id'])));
        if (collectionsRhCarriere.contains(nom)) c.prefixePoste = () => etiquettePoste;
        // Lot L0 : une version de paramètre ne se réécrit jamais (on en ajoute une, avec sa date d'effet) et un usage est un journal : seule l'insertion passe, tenue
        // AU MOTEUR (masquer un bouton ne protège rien). La réception d'une fiche de la mère (`appliquerDistante`) ne passe pas par les gardes.
        if (nom == 'parametres' || nom == 'usagesParametres') {
          c.garder((op, f) => op == 'inserer' ? null : 'Une version de paramètre ne se réécrit jamais : ajouter une version avec sa date d’effet (rien n’est supprimé).');
        }
        // Lot A2 : une version de seuil de variation brutale VALIDÉE est immuable (la modifier ajoute une version), tenu AU MOTEUR : masquer un bouton ne protège rien.
        if (nom == 'seuilsDelta') c.garder((op, f) => gardeSeuil(op, f, collection('seuilsDelta').parId(f['id'])));
        // Lot T6 (PRD-TARIFS) : une version de prix est IMMUABLE (une correction AJOUTE une version) et `actes`, `analyses`, `catalogueTarifs` ne s'éditent plus pour un prix :
        // elles reflètent le référentiel (la projection les réécrit par `appliquerDistante`, qui ne passe pas par les gardes). Tenu AU MOTEUR : masquer un bouton ne protège rien.
        // T13 : une version de garantie est IMMUABLE (une correction AJOUTE une version avec sa date d'effet) ; une version ne s'ajoute qu'à la fin de sa série, à une date que ni une version ni une
        // facture émise n'a dépassée ; elle ne s'archive pas sous la suivante ni sous une pièce émise. Tenu AU MOTEUR : masquer un bouton ne protège rien.
        if (nom == 'garanties') {
          c.garder((op, f) => assGardeGarantie(op, f, c.parId(f['id']),
              garanties: c.toutes,
              souscripteur: (id) => collection('souscripteurs').parId(id),
              factureSousGrille: (s, jour) => assFactureSousGrille(s, jour,
                  factures: collection('factures').actives,
                  patients: collection('patients').actives,
                  couvertures: collection('couverturesAssurance').actives,
                  souscripteurs: collection('souscripteurs').actives)));
        }
        // GRILLE PROPRE D'UN ASSURÉ (11/12/2026) : comme une garantie, une ligne est IMMUABLE (une correction AJOUTE une version datée), ne se glisse pas dans le passé de sa série
        // et ne s'archive pas sous la suivante. Tenu AU MOTEUR : masquer un bouton ne protège rien.
        if (nom == colGarantiesAssure) c.garder((op, f) => assGardeGrilleAssure(op, f, c.parId(f['id']), lignes: c.toutes));
        if (nom == 'versionsTarif') c.garder((op, f) => tarGardeVersion(op, f, c.parId(f['id'])));
        // RG-02 : un médicament ne naît ni ne devient jamais avec une marge, tenu AU MOTEUR (import, outil, écran) ; la réception d'une fiche de la mère ne passe pas par les gardes.
        if (nom == 'produits') c.garder((op, f) => tarGardeProduitRg02(op, f, c.parId(f['id'])));
        if (tarChampsPrixLecture.containsKey(nom)) {
          c.garder((op, f) => tarGardeLecture(nom, op, f, c.parId(f['id']), referentielPresent: collection('tarifs').toutes.isNotEmpty || collection('versionsTarif').toutes.isNotEmpty));
        }
        return c;
      });

  /// LES GARANTIES D'UNE RÉPARTITION (11/12/2026) : les grilles de convention et de compagnie (`garanties`, référentiel de la mère) PLUS les grilles propres des assurés
  /// (`garantiesAssure`, saisies à la caisse ou à « Assurés et cartes ») ; le domaine les sépare par `couvertureId` et ne retient la grille de l'assuré que s'il n'existe
  /// aucune autre grille à la date (`grilleAppliqueeDe`).
  List<Fiche> get garantiesRepartition => [...collection('garanties').actives, ...collection(colGarantiesAssure).actives];

  /// Journal d'audit (RG-12), plafonné à 400 entrées comme la maquette ; les anciennes sont écartées du tampon, jamais réécrites.
  void journaliser(String action, String module, String entite,
      String reference, Object? avant, Object? apres,
      {bool succes = true}) {
    final a = collection('audit');
    final n = a.toutes.length + 1;
    a.inserer({
      'id': 'LOG${n.toString().padLeft(5, '0')}',
      'dateHeure': horloge().toIso8601String(),
      'utilisateur': utilisateur,
      if (acteur != null) ...{'utilisateurId': acteur!.utilisateurId, if (acteur!.matricule.isNotEmpty) 'matricule': acteur!.matricule},
      'action': action,
      'module': module,
      'entite': entite,
      'reference': reference,
      'poste': poste,
      'succes': succes,
      if (avant != null) 'avant': avant,
      if (apres != null) 'apres': apres,
    });
    a.plafonner(400);
  }

  static List<Fiche> _lire(String json) => [
        for (final f in jsonDecode(json) as List)
          (f as Map).cast<String, Object?>()
      ];

  static Future<Magasin> depuisAssets(List<String> noms,
          [String dossier = 'assets/donnees/jeu']) async =>
      Magasin({
        for (final n in noms)
          n: _lire(await rootBundle.loadString('$dossier/$n.json'))
      }, 'POSTE', {
        ...(jsonDecode(await rootBundle.loadString('$dossier/referentiels.json'))
                as Map)
            .cast<String, Object?>()
      });

  /// Le dossier du JEU DE TEST (décision J11, 08/11/2026) : copie PSEUDONYMISÉE du jeu qu'a livré la clinique d'origine, sur laquelle les tests de parité
  /// comparent leurs résultats aux vecteurs de la maquette. Le jeu LIVRÉ avec le poste (`assets/donnees/jeu`, engendré par `tool/generer_jeu_baguidi.dart`)
  /// est celui de la clinique Baguidi : il ne sert plus de référence aux tests. Chemin relatif à `apps/poste`, où `flutter test` s'exécute.
  static const dossierJeuDeTest = 'test/fixtures/jeu_reference';

  /// Pour les tests : mêmes fichiers, lus sur le disque. Sans dossier, le jeu de test ([dossierJeuDeTest]) ; le chargement de production, lui, passe par
  /// [depuisAssets] et ne change pas.
  static Magasin depuisDossier(List<String> noms, [String? dossier]) =>
      _depuisDossier(noms, dossier ?? dossierJeuDeTest);

  static Magasin _depuisDossier(List<String> noms, String dossier) =>
      Magasin({
        for (final n in noms)
          n: _lire(File('$dossier/$n.json').readAsStringSync())
      }, 'POSTE', {
        ...(jsonDecode(File('$dossier/referentiels.json').readAsStringSync())
                as Map)
            .cast<String, Object?>()
      });

  /// Collections que les écrans portés lisent (le jeu est engendré par `prototype_html/build/gen-poste-jeu.js`).
  static const collectionsDuJeu = [
    'factures',
    'patients',
    'avoirs',
    'taches',
    'demandesAnalyses',
    'demandesImagerie',
    'ordonnances',
    'ecritures',
    'audit',
    'naturesFacture',
    'actes',
    'produits',
    'souscripteurs',
    'garanties',
    'couverturesAssurance',
    'mouvements',
    'facturesMere',
    'remboursements',
    'dispensations',
    'emplacements',
    'inventaires',
    'lots',
    'transferts',
    'valorisationsSage',
    'besoins',
    'commandes',
    'facturesFournisseurs',
    'fournisseurs',
    'livraisons',
    'pvReceptions',
    'catalogueTarifs',
    'tarifs',
    'versionsTarif',
    'documentsFiscaux',
    'examensLabo',
    'unitesLabo',
    'variablesLabo',
    'plagesReactif',
    'donneurs',
    'poches',
    'personnel',
    'contrats',
    'conges',
    'missions',
    'prestataires',
    'fichesPoste',
    'planning',
    'presences',
    'evaluations',
    'assurancesPersonnel',
    'grillePrimes',
    'historiquePrimes',
    'regimesTravail',
    'baremeNS131',
    'historiqueBareme',
    'examensImagerie',
    'variablesImagerie',
    'clichesImagerie',
    'resultatsImagerie',
    'consultations',
    'dossiersConsultation',
    'prescriptions',
    'constantes',
    'pathologies',
    'validationsReferentiels',
    'soignants',
    'notifications',
    'visitesHospi',
    'appels',
    'reunions',
    'courriers',
    'evenementsEtablissement',
    'planAnnuel',
    // Le plan de travail annuel (lot PTA, 17/11/2026) : en-têtes de plan (par exercice et version) et référentiels semés « à valider ».
    'plansTravail',
    'ptaAxes',
    'ptaEtats',
    'ptaFinancements',
    'ambulance',
    'ambulances',
    'materiel',
    'contreReferences',
    'documentsPatient',
    'fichiers',
    'fichesReference',
    'pieces',
    'secteurs',
    'fonctions',
    'postes',
    'analyses',
    'typesPiece',
    'modelesMessage',
    'rappels',
    'certificats',
    'ressources',
    'fileAttente',
    'soins',
    'administrations',
    'admissions',
    'checklistsBloc',
    'cpa',
    'crOperatoires',
    'crAnesthesie',
    'observations',
    'rapportsMedicaux',
    'releves',
    'scoresGlasgow',
    'surveillancesTransfusion',
    'accouchements',
    'cpon',
    'crMaternite',
    'deces',
    'dossiersObstetricaux',
    'grossesses',
    'naissances',
    'partogrammes',
    'planificationFamiliale',
    'ptme',
    'registreSONU',
    'soinsCuratifsMaternite',
    'suiviMaternite',
    'chambres',
    'lits',
    'rendezvous',
    'visites',
    'antecedents',
    'documents',
    'enquetes',
    'reponsesEnquetes',
    'jetonsEnquete',
    'echeancesFiscales',
    'specialites',
    'conventionsVisites',
    'situationsAib',
    'baremeAib',
    'parametresAib',
    'referentielsEmcf',
    'fichesDocumentaires',
    'comptes',
    'banques',
    'budgets',
    'immobilisations',
    'rapprochements',
    'depenses',
    'centresCouts',
    'assureurs',
    'relances',
    'utilisateurs',
    'rbac',
    'tentativesConnexion',
    'fichiersSauvegarde',
    'tachesPlanifiees',
    'executionsTaches',
    'rolesBase',
    'modulesManifeste',
    'participations',
    'evenements',
    'badges',
    'modelesBadge',
    'pretsEtudes',
    'avances',
    'heuresSup',
    'bulletins',
    'exercices',
    'objectifsPilotage',
    'modulesActifs',
    'identiteLegale',
    'obligationsFiscales',
    'historiqueObligations',
    'support',
    // Le règlement en plusieurs versements (Direction, 20/11/2026) : le journal des versements (famille B) et les deux paramètres (types, modalités).
    'versements',
    'typesVersement',
    'modalitesVersement',
    // MODULE RH, lot 4 (24/11/2026) : le jeu de démonstration livre ses affectations de poste et ses lignes de rémunération (fictives, marquées : le vidage et la livraison sans jeu les retirent).
    'affectations',
    'lignesRemuneration',
  ];
}

/// Le champ de l'horodatage de création d'une fiche (convention du poste : `_creeLe`, instant ISO 8601).
const String champCreation = '_creeLe';

/// La garde de l'horodatage de création (décision AD du 23/11/2026) : une fiche qui porte déjà son instant de création ne peut plus le changer ni le retirer. Refus nommé : le motif dit
/// quoi et le geste (laisser le champ tel quel). [avant] est la fiche telle qu'elle est enregistrée (`null` à l'insertion : rien à protéger).
String? gardeHorodatageCreation(String operation, Map<String, Object?> fiche, Map<String, Object?>? avant) {
  if (operation != 'modifier' || avant == null) return null;
  final ancien = '${avant[champCreation] ?? ''}';
  if (ancien.isEmpty) return null;
  if ('${fiche[champCreation] ?? ''}' == ancien) return null;
  return 'HORODATAGE_FIGE : l’instant de création d’une facture s’écrit une fois et ne se modifie jamais. Geste : laisser le champ « $champCreation » tel qu’il est.';
}
