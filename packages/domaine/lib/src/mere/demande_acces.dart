/// LA DEMANDE D'ACCÈS D'UN POSTE FILEUL (décision de la Direction du 24/11/2026, `docs/prd/DECISIONS-2026-11-21.md`, « Décision du 24/11/2026 (demande d'accès d'un fileul) »).
///
/// Un poste fileul installé AVANT la mère (ou avant son appairage) peut, au lieu de saisir un code, DEMANDER L'ACCÈS : nom complet, rôle souhaité (rôles actifs de la matrice), identifiant
/// et mot de passe. Le mot de passe est haché (Argon2id) sur le poste : la demande ne transporte que l'EMPREINTE. La demande attend l'approbation d'un gestionnaire de l'appairage à la mère,
/// qui peut changer le rôle, rattacher la personne à un agent du personnel ou refuser (motif obligatoire). À l'approbation, le compte est créé avec l'empreinte reçue, le poste est appairé et
/// attribué à ce compte, sans saisie de code. Jamais d'inscription libre ; le premier administrateur de la clinique n'est jamais créé par ce canal.
///
/// Ce fichier porte les RÈGLES (Dart pur, aucune horloge, aucun réseau) : refus nommés, rôles proposés, rôles à privilèges élevés, état d'une demande, textes de notification.
library;

import '../droits/gestes_reserves.dart' show DroitsGestes, gesteApprouverAccesEleve, gesteGererAppairage, gesteSystemeAdministrer;
import 'appairage_crud.dart' show RefusAppairage, appRefusMotif;

// --- Les réglages ------------------------------------------------------------------------------------------------------------------------------

/// La durée de validité d'une demande d'accès (HEURES) : au-delà, une demande non tranchée est EXPIRÉE (`DEMANDE_EXPIREE`). Réglage daté de la clinique (famille « mere »), défaut
/// proposé, à valider.
const String daCleValiditeHeures = 'mere.validiteDemandeAccesHeures';

/// 0 = SANS EXPIRATION (Direction, 29/11/2026, comme le code d'appairage) : la demande reste à l'approbation tant que la Direction ne l'a pas tranchée. Une demande sans expiration est portée à cent ans,
/// en heures, pour le relais (qui exige un entier d'au moins 1) et pour le calcul d'échéance de la mère.
const int daSansExpirationHeures = 100 * 365 * 24;

/// La durée de validité effective, en heures, d'après le réglage : 0 (ou moins) = sans expiration.
int daValiditeEffectiveHeures(int reglage) => reglage <= 0 ? daSansExpirationHeures : reglage;

/// Le nombre maximal de demandes EN ATTENTE à la mère, tous postes confondus : au-delà, une nouvelle demande est refusée (protection contre l'envoi en masse). Réglage daté.
const String daCleMaxEnAttente = 'mere.demandesAccesMaxEnAttente';

/// La cadence maximale des enveloppes de demande d'accès reçues d'une même adresse, par minute (protection contre l'envoi en masse). Réglage daté.
const String daCleCadenceParMinute = 'mere.demandesAccesParMinute';

/// Le délai minimal (MINUTES) entre deux relances d'une même demande par le poste demandeur (« Relancer l'administrateur ») : plus tôt, refus nommé `RELANCE_TROP_RAPPROCHEE`.
/// Réglage daté de la clinique (famille « mere »), défaut proposé, à valider ; la mère le rend au poste avec l'état de la demande.
const String daCleRelanceDelaiMinutes = 'mere.relanceDemandeAccesMinutes';

/// L'intervalle (MINUTES) de l'alerte de rappel « N demandes d'accès attendent votre décision » à la mère, tant qu'il en reste en attente. Réglage daté, défaut proposé, à valider.
const String daCleRappelIntervalleMinutes = 'mere.rappelDemandesAccesMinutes';

/// Le report (MINUTES) du bouton « Plus tard » de l'alerte de rappel. Réglage daté, défaut proposé, à valider.
const String daCleRappelReportMinutes = 'mere.rappelDemandesAccesReportMinutes';

// --- Les refus nommés --------------------------------------------------------------------------------------------------------------------------

const String daDemandeDejaEnAttente = 'DEMANDE_DEJA_EN_ATTENTE';
const String daIdentifiantDejaPris = 'IDENTIFIANT_DEJA_PRIS';
const String daRoleNonPropose = 'ROLE_NON_PROPOSE';
const String daDemandeRefusee = 'DEMANDE_REFUSEE';
const String daCliniqueInjoignable = 'CLINIQUE_INJOIGNABLE';
const String daMotDePasseFaible = 'MOT_DE_PASSE_FAIBLE';
const String daDemandeExpiree = 'DEMANDE_EXPIREE';
const String daNomRequis = 'NOM_REQUIS';
const String daIdentifiantInvalide = 'IDENTIFIANT_INVALIDE';
const String daTropDeDemandes = 'TROP_DE_DEMANDES';
const String daExpediteurBloque = 'EXPEDITEUR_BLOQUE';
const String daConfirmationRenforcee = 'CONFIRMATION_RENFORCEE_REQUISE';
const String daApprobationEleveeReservee = 'APPROBATION_ELEVEE_RESERVEE';
const String daPremierAdministrateurLocal = 'PREMIER_ADMINISTRATEUR_LOCAL';
const String daDemandeClose = 'DEMANDE_CLOSE';
const String daCliniqueNonReconnue = 'CLINIQUE_NON_RECONNUE';
const String daRelanceTropRapprochee = 'RELANCE_TROP_RAPPROCHEE';
const String daAdresseCliniqueAbsente = 'ADRESSE_CLINIQUE_ABSENTE';

/// Le refus nommé d'un code (motif lisible et geste de correction). [detail] précise le motif quand l'appelant le connaît (règles de mot de passe manquantes, motif d'un refus).
RefusAppairage daRefus(String code, {String? detail}) {
  final d = (detail ?? '').trim();
  return switch (code) {
    daDemandeDejaEnAttente => const RefusAppairage(daDemandeDejaEnAttente, 'Ce poste a déjà une demande d’accès en attente.',
        'Attendre la réponse de l’administrateur, ou annuler la demande en cours avant d’en déposer une autre'),
    daIdentifiantDejaPris => const RefusAppairage(daIdentifiantDejaPris, 'Cet identifiant est déjà pris dans la clinique (compte existant ou autre demande en attente).',
        'Choisir un autre identifiant'),
    daRoleNonPropose => const RefusAppairage(daRoleNonPropose, 'Ce rôle n’est pas proposé : il n’existe pas dans la matrice des droits de la clinique, ou il est archivé.',
        'Choisir le rôle dans la liste'),
    daDemandeRefusee => RefusAppairage(daDemandeRefusee, d.isEmpty ? 'La demande d’accès a été refusée.' : 'La demande d’accès a été refusée. Motif : $d',
        'Voir avec l’administrateur de la clinique ; une nouvelle demande peut être déposée'),
    daCliniqueInjoignable => RefusAppairage(daCliniqueInjoignable,
        d.isEmpty ? 'La clinique ne répond pas à cette adresse.' : 'La clinique ne répond pas à cette adresse ($d).',
        'Vérifier l’adresse et le réseau ; la demande reste sur ce poste et repart d’elle-même'),
    daMotDePasseFaible => RefusAppairage(daMotDePasseFaible, d.isEmpty ? 'Mot de passe non conforme à la politique.' : d, 'Choisir un mot de passe qui respecte les règles affichées'),
    daDemandeExpiree => const RefusAppairage(daDemandeExpiree, 'La demande d’accès a expiré sans réponse.', 'Déposer une nouvelle demande'),
    daNomRequis => const RefusAppairage(daNomRequis, 'Le nom complet est obligatoire.', 'Saisir le nom et le prénom'),
    daIdentifiantInvalide => const RefusAppairage(daIdentifiantInvalide,
        'Identifiant invalide : trois caractères au moins, minuscules, chiffres, point, tiret ou tiret bas (ex. prenom.nom).', 'Corriger l’identifiant'),
    daTropDeDemandes => const RefusAppairage(daTropDeDemandes, 'La clinique a trop de demandes d’accès en attente : elle n’en reçoit plus pour l’instant.',
        'Prévenir l’administrateur de la clinique, puis renvoyer plus tard'),
    daExpediteurBloque => const RefusAppairage(daExpediteurBloque, 'Les demandes d’accès de ce poste sont bloquées par la clinique.', 'Voir avec l’administrateur de la clinique'),
    daConfirmationRenforcee => const RefusAppairage(daConfirmationRenforcee,
        'Ce rôle a des privilèges élevés : l’approbation demande une confirmation renforcée (ressaisir l’identifiant du demandeur).', 'Ressaisir l’identifiant, puis approuver'),
    daApprobationEleveeReservee => const RefusAppairage(daApprobationEleveeReservee,
        'Accorder un rôle à privilèges élevés est réservé aux rôles qui détiennent ce geste.', 'Faire approuver par un rôle habilité, ou accorder un autre rôle'),
    daPremierAdministrateurLocal => const RefusAppairage(daPremierAdministrateurLocal,
        'Le premier administrateur de la clinique se crée sur le poste mère, à l’installation : jamais par une demande d’accès.', 'Créer l’administrateur à l’installation de la mère'),
    daDemandeClose => const RefusAppairage(daDemandeClose, 'Cette demande n’est plus en attente : elle a déjà été tranchée, annulée ou a expiré.', 'Actualiser la liste'),
    daCliniqueNonReconnue => const RefusAppairage(daCliniqueNonReconnue,
        'L’empreinte de la clinique ne correspond pas à celle connue de ce poste : ce n’est peut-être pas la bonne clinique.', 'Vérifier l’adresse de la clinique avec l’administrateur'),
    daRelanceTropRapprochee => RefusAppairage(daRelanceTropRapprochee,
        d.isEmpty ? 'L’administrateur vient d’être relancé.' : 'L’administrateur vient d’être relancé : prochaine relance possible $d.', 'Patienter avant de relancer'),
    daAdresseCliniqueAbsente => const RefusAppairage(daAdresseCliniqueAbsente, 'Ce poste n’a pas encore l’adresse de la clinique.',
        'Demander l’adresse à l’administrateur, ou utiliser un code d’appairage'),
    _ => RefusAppairage(code, d.isEmpty ? 'Demande d’accès refusée.' : d, 'Voir avec l’administrateur de la clinique'),
  };
}

// --- Les rôles ---------------------------------------------------------------------------------------------------------------------------------

/// Un rôle proposé à la demande : identifiant de la matrice et libellé.
typedef DaRole = ({String id, String libelle});

/// LES RÔLES PROPOSÉS au champ « Rôle souhaité » : les rôles NON ARCHIVÉS de la matrice, dans son ordre, avec leur libellé. [roles] : la liste `roles` de la matrice (`id`, `label`,
/// `archive`) ; [archives] : les rôles archivés par la clinique (décisions de la matrice en force). Aucun rôle n'est écrit ici.
List<DaRole> daRolesProposes(Iterable<Map<String, Object?>> roles, {Set<String> archives = const {}}) => [
      for (final r in roles)
        if ('${r['id'] ?? ''}'.trim().isNotEmpty && r['archive'] != true && !archives.contains('${r['id']}'))
          (id: '${r['id']}'.trim(), libelle: '${r['label'] ?? r['libelle'] ?? r['id']}'.trim()),
    ];

/// Un rôle à PRIVILÈGES ÉLEVÉS : il détient (matrice en force) le geste réservé d'approbation des accès élevés ou celui de la gestion de l'appairage. La liste se DÉRIVE des droits ;
/// d'origine : l'administrateur système, la Direction et la DAF.
bool daRoleEleve(String role, DroitsGestes gestes) => gestes.peut(role, gesteApprouverAccesEleve) || gestes.peut(role, gesteGererAppairage);

/// Un rôle qui GÈRE LE SYSTÈME : il détient (matrice en force) la gestion de l'appairage ou l'administration du système. Un tel rôle n'est JAMAIS proposé à une demande d'accès
/// (Direction, 24/11/2026, image 161) ; il s'accorde à la mère, par l'approbation (geste réservé et confirmation renforcée) ou par l'écran des utilisateurs. Dérivé des droits, jamais
/// d'une liste de noms.
bool daRoleReserveSysteme(String role, DroitsGestes gestes) => gestes.peut(role, gesteGererAppairage) || gestes.peut(role, gesteSystemeAdministrer);

/// LES RÔLES DEMANDABLES depuis un poste fileul : les rôles proposés ([daRolesProposes]) moins ceux qui gèrent le système ([daRoleReserveSysteme]).
List<DaRole> daRolesDemandables(Iterable<Map<String, Object?>> roles, {Set<String> archives = const {}, required DroitsGestes gestes}) =>
    [for (final r in daRolesProposes(roles, archives: archives)) if (!daRoleReserveSysteme(r.id, gestes)) r];

// --- La saisie du poste ------------------------------------------------------------------------------------------------------------------------

final RegExp _identifiant = RegExp(r'^[a-z0-9][a-z0-9._-]{2,}$');

/// L'identifiant au format usuel (celui de la création d'un compte) : trois caractères au moins, minuscules, chiffres, point, tiret, tiret bas.
bool daIdentifiantValide(String saisie) => _identifiant.hasMatch(saisie.trim());

/// Le contrôle de la SAISIE sur le poste, avant le hachage : nom, identifiant, rôle proposé. Le mot de passe est contrôlé par la politique de la clinique (le poste passe le refus en
/// [refusMotDePasse]). `null` : la demande peut partir.
RefusAppairage? daControlerSaisie({required String nom, required String identifiant, required String role, required Iterable<DaRole> roles, String? refusMotDePasse}) {
  if (nom.trim().isEmpty) return daRefus(daNomRequis);
  if (!daIdentifiantValide(identifiant)) return daRefus(daIdentifiantInvalide);
  if (!roles.any((r) => r.id == role.trim())) return daRefus(daRoleNonPropose);
  if (refusMotDePasse != null && refusMotDePasse.trim().isNotEmpty) return daRefus(daMotDePasseFaible, detail: refusMotDePasse);
  return null;
}

/// L'empreinte transportée est-elle exploitable (Argon2id, sel et haché encodés, paramètres entiers) ? Jamais un mot de passe en clair : une empreinte sans sel, sans haché ou d'un autre
/// algorithme est refusée.
bool daEmpreinteValide(Map<String, Object?>? e) {
  if (e == null) return false;
  if ('${e['algorithme'] ?? ''}' != 'argon2id') return false;
  for (final k in const ['hash', 'sel']) {
    final v = '${e[k] ?? ''}';
    if (v.length < 16 || v.length > 128 || !RegExp(r'^[A-Za-z0-9+/=]+$').hasMatch(v)) return false;
  }
  for (final k in const ['memoireKio', 'iterations', 'parallelisme', 'longueur']) {
    if (e[k] is! num || (e[k] as num) <= 0) return false;
  }
  return true;
}

// --- Le dépôt à la mère ------------------------------------------------------------------------------------------------------------------------

/// LE CONTRÔLE DU DÉPÔT À LA MÈRE (ordre : expéditeur bloqué, une seule demande en attente par poste, saturation, rôle, identifiant). [identifiantsPris] : identifiants des comptes de
/// la clinique (archivés compris : un identifiant ne se réattribue pas) et des autres demandes en attente. `null` : la demande est enregistrée.
RefusAppairage? daControlerDepot({
  required String identifiant,
  required String role,
  required Iterable<DaRole> roles,
  required Set<String> identifiantsPris,
  required bool dejaEnAttentePourCePoste,
  required int enAttente,
  required int maxEnAttente,
  required bool bloque,
  String nom = '-',
  Map<String, Object?>? empreinte,
}) {
  if (bloque) return daRefus(daExpediteurBloque);
  if (dejaEnAttentePourCePoste) return daRefus(daDemandeDejaEnAttente);
  if (enAttente >= maxEnAttente) return daRefus(daTropDeDemandes);
  final s = daControlerSaisie(nom: nom, identifiant: identifiant, role: role, roles: roles);
  if (s != null) return s;
  if (!daEmpreinteValide(empreinte)) return daRefus(daMotDePasseFaible, detail: 'L’empreinte du mot de passe est absente ou illisible : le mot de passe n’est jamais transmis en clair.');
  if (identifiantsPris.contains(identifiant.trim())) return daRefus(daIdentifiantDejaPris);
  return null;
}

// --- L'état d'une demande ----------------------------------------------------------------------------------------------------------------------

const String daEtatEnAttente = 'en_attente';
const String daEtatApprouvee = 'approuvee';
const String daEtatRefusee = 'refusee';
const String daEtatAnnulee = 'annulee';
const String daEtatExpiree = 'expiree';
const String daEtatBloquee = 'bloquee';

/// Sur le POSTE seulement : la demande est saisie mais n'a pas encore atteint la mère (clinique injoignable) ; elle repart d'elle-même.
const String daEtatNonEnvoyee = 'non_envoyee';

/// Sur le POSTE seulement : approuvée et le poste est appairé.
const String daEtatRattache = 'rattache';

String daLibelleEtat(String etat) => switch (etat) {
      daEtatEnAttente => 'En attente',
      daEtatApprouvee => 'Approuvée',
      daEtatRefusee => 'Refusée',
      daEtatAnnulee => 'Annulée',
      daEtatExpiree => 'Expirée',
      daEtatBloquee => 'Expéditeur bloqué',
      daEtatNonEnvoyee => 'Pas encore envoyée',
      daEtatRattache => 'Rattaché',
      _ => 'Inconnu',
    };

/// L'état d'une demande à la mère, à l'instant [maintenantMs] : une demande en attente dont l'échéance est passée est EXPIRÉE (la ligne reste au registre, RG-14).
String daEtat({required String etat, required int creeLeMs, required int validiteMs, required int maintenantMs}) {
  if (etat == daEtatEnAttente && maintenantMs > creeLeMs + validiteMs) return daEtatExpiree;
  return etat;
}

// --- L'approbation et le refus -----------------------------------------------------------------------------------------------------------------

/// LE CONTRÔLE DE L'APPROBATION à la mère. [eleve] : le rôle ACCORDÉ est à privilèges élevés ([daRoleEleve]) ; il exige alors que l'approbateur détienne le geste réservé
/// ([approbateurPeutEleve]) ET la confirmation renforcée (l'identifiant du demandeur ressaisi, [confirmation]). [administrateursActifs] : le premier administrateur ne naît jamais d'une demande.
RefusAppairage? daControlerApprobation({
  required String etat,
  required String roleAccorde,
  required Iterable<DaRole> roles,
  required bool eleve,
  required bool approbateurPeutEleve,
  required String? confirmation,
  required String identifiant,
  required Set<String> identifiantsPris,
  required int administrateursActifs,
}) {
  if (etat == daEtatExpiree) return daRefus(daDemandeExpiree);
  if (etat != daEtatEnAttente) return daRefus(daDemandeClose);
  if (administrateursActifs < 1) return daRefus(daPremierAdministrateurLocal);
  if (!roles.any((r) => r.id == roleAccorde.trim())) return daRefus(daRoleNonPropose);
  if (identifiantsPris.contains(identifiant.trim())) return daRefus(daIdentifiantDejaPris);
  if (eleve) {
    if (!approbateurPeutEleve) return daRefus(daApprobationEleveeReservee);
    if ((confirmation ?? '').trim() != identifiant.trim()) return daRefus(daConfirmationRenforcee);
  }
  return null;
}

/// Le refus d'une demande : motif OBLIGATOIRE (il est rendu au poste et écrit au journal).
RefusAppairage? daControlerRefus(String? motif) => appRefusMotif(motif);

/// LA FICHE DU COMPTE créé à l'approbation (collection `utilisateurs`). Aucun secret : l'empreinte va dans la fiche `identifiants`, construite par `accFicheIdentifiant`.
Map<String, Object?> daFicheCompte({required String id, required String nom, required String identifiant, required String role, String? agent, required String jour, String? par}) => {
      'id': id,
      'statut': 'actif',
      'identifiant': identifiant.trim(),
      'nomComplet': nom.trim(),
      'role': role.trim(),
      'actif': true,
      'mfa': false,
      'echecs': 0,
      'creeLe': jour,
      'source': 'demande_acces',
      if ((agent ?? '').trim().isNotEmpty) 'employeId': agent!.trim(),
      if ((par ?? '').trim().isNotEmpty) 'creePar': par!.trim(),
    };

// --- Le journal et les notifications ----------------------------------------------------------------------------------------------------------

const String daEvtRecue = 'demande_acces_recue';
const String daEvtApprouvee = 'demande_acces_approuvee';
const String daEvtRefusee = 'demande_acces_refusee';
const String daEvtBloquee = 'demande_acces_bloquee';
const String daEvtAnnulee = 'demande_acces_annulee';
const String daEvtRelancee = 'demande_acces_relancee';

const List<String> daTypesEvenements = [daEvtRecue, daEvtApprouvee, daEvtRefusee, daEvtBloquee, daEvtAnnulee, daEvtRelancee];

String daLibelleEvenement(String type) => switch (type) {
      daEvtRecue => 'Demande d’accès reçue',
      daEvtApprouvee => 'Demande d’accès approuvée',
      daEvtRefusee => 'Demande d’accès refusée',
      daEvtBloquee => 'Expéditeur bloqué',
      daEvtAnnulee => 'Demande d’accès annulée',
      daEvtRelancee => 'Demande d’accès relancée',
      _ => 'Demande d’accès',
    };

/// Le détail d'une notification de demande d'accès : le nom du demandeur et le rôle (libellé), jamais le mot de passe, son empreinte, ni un code.
String daDetailNotification(String type, {required String demandeur, required String role, String motif = '', String par = ''}) {
  final m = motif.trim().isEmpty ? '' : ' Motif : ${motif.trim()}.';
  final p = par.trim().isEmpty ? '' : ' Par : ${par.trim()}.';
  return switch (type) {
    daEvtRecue => '$demandeur demande l’accès à la clinique depuis un poste fileul, rôle souhaité : $role. À approuver ou refuser à « Demandes d’accès ».',
    daEvtApprouvee => 'L’accès de $demandeur est approuvé (rôle : $role) : le compte est créé, le poste est appairé et reçoit sa configuration.$m$p',
    daEvtRefusee => 'La demande d’accès de $demandeur est refusée.$m$p',
    daEvtBloquee => 'Les demandes du poste de $demandeur sont bloquées.$m$p',
    daEvtAnnulee => 'Le poste a annulé la demande d’accès de $demandeur.',
    daEvtRelancee => '$demandeur relance sa demande d’accès (rôle souhaité : $role). À approuver ou refuser à « Demandes d’accès ».',
    _ => 'Demande d’accès.$p',
  };
}

/// La phrase d'état que le POSTE affiche (écran « En attente de rattachement »).
String daPhraseEtatPoste(String etat, {String motif = ''}) => switch (etat) {
      daEtatNonEnvoyee => 'La demande est prête mais la clinique n’a pas encore été jointe : elle repart d’elle-même dès que la clinique répond.',
      daEtatEnAttente => 'La demande est arrivée à la clinique : elle attend l’approbation de l’administrateur.',
      daEtatApprouvee => 'La demande est approuvée : le poste se rattache à la clinique.',
      daEtatRattache => 'Le poste est rattaché : vous pouvez vous connecter avec votre identifiant et votre mot de passe.',
      daEtatRefusee => daRefus(daDemandeRefusee, detail: motif).motif,
      daEtatExpiree => daRefus(daDemandeExpiree).motif,
      daEtatAnnulee => 'La demande a été annulée.',
      daEtatBloquee => daRefus(daExpediteurBloque).motif,
      _ => 'État de la demande inconnu.',
    };

// --- La relance ----------------------------------------------------------------------------------------------------------------------------------

/// LA RELANCE d'une demande par le poste demandeur (« Relancer l'administrateur ») : au plus une par [delaiMs] (réglage [daCleRelanceDelaiMinutes]). [derniereMs] : la relance
/// précédente, ou le dépôt (`null` : jamais). `null` : la relance peut partir ; sinon le refus nommé `RELANCE_TROP_RAPPROCHEE`, qui dit quand relancer.
RefusAppairage? daControlerRelance({required String etat, int? derniereMs, required int maintenantMs, required int delaiMs}) {
  if (etat != daEtatEnAttente && etat != daEtatNonEnvoyee) return daRefus(daDemandeClose);
  if (derniereMs == null || maintenantMs >= derniereMs + delaiMs) return null;
  final reste = ((derniereMs + delaiMs - maintenantMs) / 60000).ceil();
  return daRefus(daRelanceTropRapprochee, detail: 'dans $reste min');
}

/// LE RAPPEL À LA MÈRE (« N demandes d'accès attendent votre décision ») : dû s'il reste des demandes en attente, que le report « Plus tard » est échu et que le dernier rappel date
/// d'au moins [intervalleMs] (`null` : jamais montré, à l'ouverture de session).
bool daRappelDu({required int enAttente, int? dernierMs, int? reporteJusquaMs, required int maintenantMs, required int intervalleMs}) {
  if (enAttente <= 0) return false;
  if (reporteJusquaMs != null && maintenantMs < reporteJusquaMs) return false;
  return dernierMs == null || maintenantMs >= dernierMs + intervalleMs;
}

/// Le titre de l'alerte de rappel.
String daTexteRappel(int enAttente) => enAttente <= 1 ? '1 demande d’accès attend votre décision' : '$enAttente demandes d’accès attendent votre décision';
