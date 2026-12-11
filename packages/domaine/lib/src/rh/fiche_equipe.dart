/// L'ÉQUIPE DU SURVEILLANT (BF 1 à 7, Direction, 23/11/2026, reprise du projet d'origine) : la fiche du personnel de SON ÉQUIPE et le périmètre d'équipe.
///
/// Fonctions PURES : elles reçoivent les fiches, la portée de la session et rendent un résultat ou un refus nommé (code, motif, geste).
///
///  * Trois portées, TIRÉES DES DROITS (jamais d'une liste de rôles) : [PorteePersonnel.complete] (la session lit déjà tout le personnel, rémunération comprise : administrateur,
///    DAF, Direction — aucun périmètre d'équipe, pas de limite, BF 4), [PorteePersonnel.equipe] (elle détient [gesteFicheEquipePersonnel] sans lire tout le personnel),
///    [PorteePersonnel.aucune] (un droit de planning sans lecture complète ni fiche d'équipe est REFUSÉ : `FICHE_EQUIPE_RESERVEE`, BF 5) ;
///  * l'ÉQUIPE d'un Surveillant = les agents de SES services (il peut en avoir plusieurs, BF 2), SANS lui-même ; une session qui n'est pas un agent du personnel, ou sans
///    service, n'a pas d'équipe déterminable (`EQUIPE_INDETERMINEE`, jamais « tout le monde ») ;
///  * il OUVRE la FICHE COMPLÈTE de l'agent (BF 1) : les champs de paie (salaire, catégorie, date d'embauche, CNSS, assurance, primes) sont MASQUÉS ICI, au niveau du
///    domaine, par une LISTE BLANCHE explicite ([champsPersonnelVisiblesEquipeRh]) — jamais « la fiche moins quelques champs » : un champ ajouté demain ne fuit pas tant qu'on ne
///    l'a pas classé, et le test `fiche_equipe_test` échoue dès qu'un champ de la fiche n'est classé nulle part ;
///  * une VALEUR D'ATTENTE (salaire, catégorie, date d'embauche, CNSS) ne se lit ni ne se confirme depuis la portée d'équipe (`VALEUR_ATTENTE_HORS_PORTEE`, BF 6).
library;

import '../droits/gestes_reserves.dart' show gesteFicheEquipePersonnel;
import 'planning_rh.dart' show RefusRh;

/// Le geste réservé qui ouvre la fiche de l'équipe (référentiel des gestes, origine : le surveillant).
const String gesteFicheEquipe = gesteFicheEquipePersonnel;

enum PorteePersonnel { complete, equipe, aucune }

extension PorteePersonnelNom on PorteePersonnel {
  String get nom => name;
}

/// LA LISTE BLANCHE : les champs d'une fiche du personnel qu'une session de portée « équipe » lit (identité, fonction, poste, service, contact, situation de l'agent).
const List<String> champsPersonnelVisiblesEquipeRh = [
  'id',
  'matricule',
  'nom',
  'prenom',
  'nomComplet',
  'sexe',
  'fonction',
  'poste',
  'titreOrganigramme',
  'service',
  'servicesEquipe',
  'telephone',
  'situation',
  'statut',
  // Identité PROFESSIONNELLE du médecin, imprimée sur les certificats (formulaire du personnel, types de pièces en éditeur riche, 24/11/2026) : déjà publique.
  'titreMedical',
  'numeroOrdre',
];

/// LES DONNÉES PERSONNELLES RÉSERVÉES (formulaire du personnel, 24/11/2026) : ni paie ni technique, mais pas de l'identité professionnelle (date de naissance, sortie de
/// l'agent et son motif). MASQUÉES à la portée « équipe » par prudence, comme tout champ hors de la liste blanche ; leur ouverture à l'équipe est une proposition à valider.
const List<String> champsPersonnelReservesRh = [
  'dateNaissance',
  'dateSortie',
  'motifSortie',
];

/// LES CHAMPS DE PAIE ET LEURS MARQUAGES : masqués à la portée « équipe » (salaire, catégorie, date d'embauche, numéro CNSS, assurance, primes, valeurs d'attente et leurs
/// confirmations, retenues). Classés explicitement pour que le test dise « classé » et non « oublié ».
const List<String> champsPersonnelPaieRh = [
  'salaireBase',
  'salaireProvisoire',
  'categorie',
  'categorieProvisoire',
  'dateEmbauche',
  'dateEmbaucheProvisoire',
  'cnss',
  'cnssProvisoire',
  // L'IFU de l'agent (01/12/2026) : facultatif, il sert à l'AIB du salaire ; donnée fiscale, masquée à l'équipe comme le numéro CNSS.
  'ifu',
  'confirmationsValeurs',
  'valeursAttente',
  'assurance',
  'primes',
  'retenues',
  'tarifActe',
  'tarifAFournir',
];

/// LES CHAMPS TECHNIQUES : provenance du jeu, marqueurs de démonstration, métadonnées de synchronisation et de journal. Jamais montrés à la portée « équipe » (ni utiles à la
/// fiche d'un agent), classés pour qu'aucun ne soit « oublié ».
const List<String> champsPersonnelTechniquesRh = [
  'source',
  'fictif',
  'cle',
  'cleSync',
  'creeLe',
  'creePar',
  'modifieLe',
  'modifiePar',
  'statutArchive',
  'archiveLe',
  'archivePar',
  'version',
  'origine',
];

/// `visible`, `paie`, `reserve`, `technique` ou `null` (champ NON CLASSÉ : le test de la fiche échoue, et la projection ne le montre pas).
String? classeChampPersonnelRh(String champ) {
  if (champsPersonnelVisiblesEquipeRh.contains(champ)) return 'visible';
  if (champsPersonnelPaieRh.contains(champ)) return 'paie';
  if (champsPersonnelReservesRh.contains(champ)) return 'reserve';
  if (champsPersonnelTechniquesRh.contains(champ)) return 'technique';
  return null;
}

/// Les champs de [champs] que ni la liste blanche, ni les champs de paie, ni les données réservées, ni les champs techniques ne classent : à classer avant de livrer.
List<String> champsPersonnelNonClassesRh(Iterable<String> champs) => [
      for (final c in champs)
        if (classeChampPersonnelRh(c) == null) c
    ];

/// LE MASQUAGE : la fiche d'un agent telle que la portée « équipe » la lit. Fonction pure ; LISTE BLANCHE (un champ inconnu est masqué, pas montré). Les champs de paie sont
/// absents, jamais vidés : l'écran dit « information réservée » plutôt que de montrer un blanc.
Map<String, Object?> masquerFichePersonnelEquipeRh(Map<String, Object?> agent) => {
      for (final c in champsPersonnelVisiblesEquipeRh)
        if (agent.containsKey(c)) c: agent[c],
    };

/// La fiche d'un agent lue selon la [portee] : complète (portée complète : telle quelle), masquée (équipe), ou `null` (aucune : rien ne se lit).
Map<String, Object?>? ficheSelonPorteeRh(PorteePersonnel portee, Map<String, Object?> agent) => switch (portee) {
      PorteePersonnel.complete => agent,
      PorteePersonnel.equipe => masquerFichePersonnelEquipeRh(agent),
      PorteePersonnel.aucune => null,
    };

/// La portée d'une session : [lectureComplete] (elle lit tout le personnel, rémunération comprise) puis [geste] (elle détient [gesteFicheEquipePersonnel]).
PorteePersonnel porteePersonnelRh({required bool lectureComplete, required bool geste}) =>
    lectureComplete ? PorteePersonnel.complete : (geste ? PorteePersonnel.equipe : PorteePersonnel.aucune);

RefusRh _reserve() => const RefusRh('FICHE_EQUIPE_RESERVEE',
    'La fiche du personnel de l’équipe s’ouvre par un rôle qui détient le droit « Ouvrir la fiche du personnel de son équipe » (fiche de droits du rôle), ou qui lit tout le personnel.',
    'Demander à l’administrateur d’attribuer ce droit au rôle.');

RefusRh _indeterminee() => const RefusRh('EQUIPE_INDETERMINEE', 'La session n’est pas un agent du personnel avec un service : son équipe ne se détermine pas.',
    'Se connecter sous le compte d’un agent du personnel, ou faire rattacher la fiche de l’agent à un service.');

/// Les SERVICES d'une session : son service, puis ceux de `servicesEquipe` (un Surveillant peut en avoir plusieurs), sans doublon ni vide. Vide : équipe indéterminable.
List<String> servicesEquipeRh(Map<String, Object?>? moi) {
  if (moi == null) return const [];
  final vus = <String>[];
  void ajoute(Object? s) {
    final t = '${s ?? ''}'.trim();
    if (t.isNotEmpty && !vus.contains(t)) vus.add(t);
  }

  ajoute(moi['service']);
  final autres = moi['servicesEquipe'];
  if (autres is List) {
    for (final s in autres) {
      ajoute(s);
    }
  }
  return vus;
}

/// Ce que la portée de la session permet pour [agent] : `null` (permis) ou le refus nommé. [moi] : l'agent du personnel qui porte le nom de la session (`null` : aucun).
RefusRh? controlerPerimetreEquipeRh({required PorteePersonnel portee, required Map<String, Object?> agent, required Map<String, Object?>? moi}) {
  if (portee == PorteePersonnel.complete) return null;
  if (portee == PorteePersonnel.aucune) return _reserve();
  final services = servicesEquipeRh(moi);
  if (moi == null || services.isEmpty) return _indeterminee();
  if (agent['id'] == moi['id']) {
    return RefusRh('AGENT_HORS_EQUIPE', 'Nul ne règle son propre planning : ${agent['nomComplet']} est l’agent de la session.', 'Demander à la Directrice Administrative ou à l’administrateur.',
        {'services': services});
  }
  if (!services.contains('${agent['service']}')) {
    return RefusRh('AGENT_HORS_EQUIPE', '${agent['nomComplet']} n’est pas de votre équipe (service${services.length > 1 ? 's' : ''} « ${services.join(' », « ')} »).',
        'Choisir un agent de ${services.length > 1 ? 'vos services' : 'votre service'}.', {'services': services, 'serviceAgent': agent['service']});
  }
  return null;
}

/// L'équipe de la session : `refus` ou la liste des fiches lues selon la portée (complète : toutes, telles quelles ; équipe : les agents de ses services, sans lui-même, masqués).
({RefusRh? refus, List<Map<String, Object?>> agents}) equipeDeLaSessionRh({required PorteePersonnel portee, required List<Map<String, Object?>> personnelActif, required Map<String, Object?>? moi}) {
  if (portee == PorteePersonnel.aucune) return (refus: _reserve(), agents: const []);
  if (portee == PorteePersonnel.complete) return (refus: null, agents: [...personnelActif]);
  final services = servicesEquipeRh(moi);
  if (moi == null || services.isEmpty) return (refus: _indeterminee(), agents: const []);
  return (
    refus: null,
    agents: [
      for (final e in personnelActif)
        if (services.contains('${e['service']}') && e['id'] != moi['id']) masquerFichePersonnelEquipeRh(e)
    ]
  );
}

/// La fiche d'un agent lue selon la portée : [agent] `null` = introuvable (la portée « aucune » est refusée d'abord).
({RefusRh? refus, Map<String, Object?>? fiche}) ficheEquipeRh({required PorteePersonnel portee, required Map<String, Object?>? agent, required Map<String, Object?>? moi}) {
  if (agent == null) {
    return (
      refus: portee == PorteePersonnel.aucune ? _reserve() : const RefusRh('AGENT_INTROUVABLE', 'L’agent désigné n’existe pas au personnel.', 'Choisir un agent du personnel.'),
      fiche: null
    );
  }
  final r = controlerPerimetreEquipeRh(portee: portee, agent: agent, moi: moi);
  if (r != null) return (refus: r, fiche: null);
  return (refus: null, fiche: ficheSelonPorteeRh(portee, agent));
}

/// Confirmer ou lire une valeur d'attente (salaire, catégorie, date d'embauche, CNSS) exige la portée complète (BF 6).
RefusRh? controlerPorteeValeurAttenteRh(PorteePersonnel portee) => portee == PorteePersonnel.complete
    ? null
    : const RefusRh('VALEUR_ATTENTE_HORS_PORTEE', 'Les valeurs d’attente (salaire, catégorie, date d’embauche, numéro CNSS) ne se lisent ni ne se confirment depuis la fiche de l’équipe.',
        'Demander à un rôle qui lit tout le personnel (la Direction ou l’administrateur).');
