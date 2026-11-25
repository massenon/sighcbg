/// L'APPAIRAGE DES POSTES ET DES MOBILES : CRUD, attribution à un utilisateur système et notifications (Direction, 24/11/2026, images 153 et 154).
///
/// Un code d'appairage est ATTRIBUÉ : un code = un utilisateur système (compte actif) + un profil (le rôle de ce compte). Le poste fileul qui l'a saisi n'ouvre de session
/// QUE pour cet utilisateur ([appRefusSessionPoste]) ; un code sans utilisateur reste possible (« poste partagé ») et borne seulement les écrans au profil. Le changement
/// d'utilisateur ou de profil d'un appareil appairé est poussé au poste par la synchronisation (la mère le rend à chaque tirage), sans nouvel appairage.
///
/// Chaque événement (code émis, modifié, annulé, expiré ; appareil appairé, modifié, révoqué ; échec d'appairage) s'écrit au journal d'appairage de la mère (RG-12) et devient une
/// notification à la cloche des rôles qui détiennent le geste réservé « gérer l'appairage ». Le texte ne contient JAMAIS le code ni un secret ([appNotification]).
library;

import '../parametres/definitions.dart' show definitionDeParametre;
import 'demande_acces.dart' show daTypesEvenements, daLibelleEvenement, daDetailNotification, daEvtRecue, daEvtBloquee, daEvtRelancee;
import 'reprise_poste_regles.dart' show cleValiditeCodeAppairage;

/// Un refus nommé de l'appairage : `code`, `motif`, `geste`.
class RefusAppairage {
  const RefusAppairage(this.code, this.motif, this.geste);
  final String code;
  final String motif;
  final String geste;
  Map<String, Object?> versJson() => {'code': code, 'motif': motif, 'geste': geste};
  @override
  String toString() => '$code : $motif ($geste)';
}

// --- Les événements du journal d'appairage ---------------------------------------------------------------------------------------------------

const String appEvtCodeEmis = 'code_emis';
const String appEvtCodeModifie = 'code_modifie';
const String appEvtCodeAnnule = 'code_annule';
const String appEvtCodeExpire = 'code_expire';
const String appEvtAppareilAppaire = 'appareil_appaire';
const String appEvtAppareilModifie = 'appareil_modifie';
const String appEvtAppareilRevoque = 'appareil_revoque';
const String appEvtEchec = 'appairage_echec';

/// L'UTILISATEUR ATTRIBUÉ a ouvert sa PREMIÈRE session sur son appareil (code d'appairage, puis mot de passe défini au poste ou au téléphone) : Direction, 24/11/2026.
const String appEvtPremiereConnexion = 'premiere_connexion';

/// ALERTE DE SILENCE PAR POSTE (Direction, 24/11/2026 ; lot G du plan ADR-0010) : le relais (tâche planifiée) constate qu'un appareil ne donne plus signe au-delà du délai
/// réglé pour son type (réglage daté du relais) ; la mère le relève et l'écrit au journal d'appairage (cloche des gestionnaires de l'appairage). Au retour de l'appareil, l'alerte
/// s'efface d'elle-même (événement « de retour », la notification de silence est marquée lue).
const String appEvtAppareilSilencieux = 'appareil_silencieux';
const String appEvtAppareilDeRetour = 'appareil_de_retour';

/// Les types d'événements, dans l'ordre du cycle de vie.
const List<String> appTypesEvenements = [
  appEvtCodeEmis,
  appEvtCodeModifie,
  appEvtCodeAnnule,
  appEvtCodeExpire,
  appEvtAppareilAppaire,
  appEvtPremiereConnexion,
  appEvtAppareilModifie,
  appEvtAppareilRevoque,
  appEvtEchec,
  appEvtAppareilSilencieux,
  appEvtAppareilDeRetour,
];

/// Le type de notification écrit au centre des notifications du poste (collection `notifications`, champ `type`).
const String appTypeNotification = 'appairage';

String appLibelleEvenement(String type) => switch (type) {
      appEvtCodeEmis => 'Code d’appairage émis',
      appEvtCodeModifie => 'Code d’appairage modifié',
      appEvtCodeAnnule => 'Code d’appairage annulé',
      appEvtCodeExpire => 'Code d’appairage expiré',
      appEvtAppareilAppaire => 'Appareil appairé',
      appEvtAppareilModifie => 'Appareil modifié',
      appEvtAppareilRevoque => 'Appareil révoqué',
      appEvtEchec => 'Échec d’appairage',
      appEvtPremiereConnexion => 'Première connexion',
      appEvtAppareilSilencieux => 'Appareil silencieux',
      appEvtAppareilDeRetour => 'Appareil de retour',
      _ when daTypesEvenements.contains(type) => daLibelleEvenement(type),
      _ => 'Appairage',
    };

/// Le motif LISIBLE d'un échec d'appairage, à partir du code de refus de la mère (jamais le code saisi).
String appLibelleEchec(String? code) => switch (code) {
      'code_expire' => 'code expiré',
      'code_utilise' => 'code déjà utilisé',
      'code_invalide' || 'code_inconnu' => 'code inconnu',
      'code_annule' => 'code annulé',
      'appareil_deja_appaire' => 'appareil déjà appairé',
      'deja_repris' => 'poste déjà repris',
      null || '' => 'motif non précisé',
      final c => c,
    };

/// « Poste fileul » / « Mobile ».
String appLibelleType(String? role) => switch (role) {
      'fileul' => 'Poste fileul',
      'mobile' => 'Mobile',
      'mere' => 'Mère',
      _ => 'Appareil',
    };

/// LE TEXTE D'UNE NOTIFICATION d'appairage, tiré d'une entrée du journal de la mère. Aucune donnée sensible : ni le code, ni la clé, ni un jeton ; l'appareil est désigné par
/// son NOM (étiquette) et l'utilisateur attribué par le libellé que la console a donné (nom et rôle). [libelleProfil] traduit l'identifiant du profil (la matrice) ; absent : l'identifiant.
({String titre, String detail}) appNotification(Map<String, Object?> e, {String Function(String profil)? libelleProfil}) {
  final type = '${e['type'] ?? ''}';
  String s(String k) => '${e[k] ?? ''}'.trim();
  // LA DEMANDE D'ACCÈS D'UN FILEUL (24/11/2026) : le demandeur (nom saisi) et le rôle, jamais le mot de passe ni son empreinte.
  if (daTypesEvenements.contains(type)) {
    final demandeur = s('utilisateur_libelle').isEmpty ? 'un demandeur' : s('utilisateur_libelle');
    final role = s('profil').isEmpty ? 'non précisé' : (libelleProfil?.call(s('profil')) ?? s('profil'));
    return (
      titre: '${daLibelleEvenement(type)} : $demandeur',
      detail: daDetailNotification(type, demandeur: demandeur, role: role, motif: s('motif'), par: s('par')),
    );
  }
  final nom = s('etiquette').isEmpty ? 'appareil sans nom' : '« ${s('etiquette')} »';
  final genre = appLibelleType(s('role')).toLowerCase();
  final pour = s('utilisateur_libelle').isEmpty ? '' : ', attribué à ${s('utilisateur_libelle')}';
  final profil = s('profil').isEmpty ? '' : ', profil ${libelleProfil?.call(s('profil')) ?? s('profil')}';
  final par = s('par').isEmpty ? '' : ' Par : ${s('par')}.';
  final motif = s('motif').isEmpty ? '' : ' Motif : ${s('motif')}.';
  final titre = '${appLibelleEvenement(type)} : $nom';
  final detail = switch (type) {
    appEvtCodeEmis => 'Un code à usage unique a été émis pour un $genre$pour$profil. Il ne se relit nulle part : s’il n’a pas été noté à son émission, en régénérer un depuis « Appareils et appairage ».$par',
    appEvtCodeModifie => 'L’attribution du code en attente a changé ($genre$pour$profil).$par',
    appEvtCodeAnnule => 'Le code en attente a été annulé avant usage : il ne sert plus ($genre$pour).$motif$par',
    appEvtCodeExpire => 'Le code n’a pas été saisi à temps : il ne sert plus. En émettre un nouveau si l’appareil doit être appairé ($genre$pour).',
    appEvtAppareilAppaire => 'Le $genre a saisi son code et est appairé$pour$profil. Il télécharge ses réglages par la synchronisation.',
    appEvtAppareilModifie => 'L’appareil a été modifié ($genre$pour$profil). La nouvelle version lui parvient à son prochain échange.$par',
    appEvtAppareilRevoque => 'L’appareil est révoqué : il est coupé à son prochain échange, ses données locales sont conservées et la ligne reste au registre.$motif$par',
    appEvtEchec => 'Une tentative d’appairage a été refusée : ${appLibelleEchec(s('motif_code'))}. Aucun appareil n’a été ajouté.',
    appEvtPremiereConnexion =>
      'Première connexion de ${s('utilisateur_libelle').isEmpty ? 'l’utilisateur attribué' : s('utilisateur_libelle')} sur le $genre $nom : le code d’appairage a servi une fois, le mot de passe est défini (jamais transmis en clair).',
    appEvtAppareilSilencieux => 'Le $genre ne donne plus signe au relais (${s('motif').isEmpty ? 'au-delà du délai réglé' : s('motif')}). Vérifier qu’il est allumé et relié (réseau, Internet) ; l’alerte s’efface d’elle-même à son retour.',
    appEvtAppareilDeRetour => 'Le $genre donne de nouveau signe au relais : l’alerte de silence est levée.',
    _ => 'Événement d’appairage.$par',
  };
  return (titre: titre, detail: detail);
}

/// La priorité de la notification : une révocation et un échec se voient (haute), le reste est une information (normale).
String appPrioriteNotification(String type) =>
    type == appEvtAppareilRevoque || type == appEvtEchec || type == appEvtAppareilSilencieux || type == daEvtRecue || type == daEvtBloquee || type == daEvtRelancee ? 'haute' : 'normale';

// --- L'état d'une ligne du tableau ------------------------------------------------------------------------------------------------------------

const String appEtatCodeEmis = 'code_emis';
const String appEtatCodeExpire = 'code_expire';
const String appEtatCodeAnnule = 'code_annule';
const String appEtatAppaire = 'appaire';
const String appEtatRevoque = 'revoque';
const String appEtatBloque = 'bloque';

/// UN TÉLÉPHONE APPAIRÉ AVANT L'UTILISATEUR ATTRIBUÉ (24/11/2026) : son code ne portait aucun utilisateur, il n'a pas l'empreinte du code et garde le code PIN. La console le dit.
const String appEtatAReappairerPin = 'a_reappairer_pin';

/// Le message de la console pour [appEtatAReappairerPin].
const String appMessageAReappairerPin =
    'Ce téléphone a été appairé avant son utilisateur attribué : il garde le code PIN. Pour la première connexion par mot de passe, émettez un code attribué à l’utilisateur et réappairez le téléphone.';

String appLibelleEtat(String etat) => switch (etat) {
      appEtatCodeEmis => 'Code émis',
      appEtatCodeExpire => 'Code expiré',
      appEtatCodeAnnule => 'Code annulé',
      appEtatAppaire => 'Appairé',
      appEtatRevoque => 'Révoqué',
      appEtatBloque => 'Bloqué',
      appEtatAReappairerPin => 'À réappairer (code PIN)',
      _ => 'Inconnu',
    };

/// L'état d'un CODE (ligne du tableau avant l'appairage), à l'instant [maintenantMs].
String appEtatCode({required bool annule, required bool utilise, required int expireMs, required int maintenantMs}) {
  if (annule) return appEtatCodeAnnule;
  if (!utilise && maintenantMs > expireMs) return appEtatCodeExpire;
  return appEtatCodeEmis;
}

// --- Les contrôles -----------------------------------------------------------------------------------------------------------------------------

/// LA DURÉE DE VALIDITÉ CHOISIE à l'émission d'un code (minutes) : bornée par la définition du réglage de la clinique (`mere.validiteCodeAppairageMinutes`, min et max),
/// jamais par un nombre écrit ici. `null` ou vide : la durée réglée de la clinique s'applique.
RefusAppairage? appRefusValidite(Object? minutes) {
  if (minutes == null || '$minutes'.trim().isEmpty) return null;
  final d = definitionDeParametre(cleValiditeCodeAppairage);
  final v = minutes is num ? minutes : num.tryParse('$minutes'.trim());
  final min = d?.min ?? 1, max = d?.max ?? 1;
  if (v == null || v != v.roundToDouble() || v < min || v > max) {
    return RefusAppairage('validite_invalide', 'Durée de validité invalide : un nombre entier de minutes entre ${min.toInt()} et ${max.toInt()} est attendu.',
        'Saisir une durée dans les bornes, ou laisser vide pour la durée réglée de la clinique');
  }
  return null;
}

/// Le motif d'une révocation ou d'une annulation est OBLIGATOIRE (journalisé, RG-12).
RefusAppairage? appRefusMotif(String? motif) => (motif ?? '').trim().isEmpty
    ? const RefusAppairage('motif_requis', 'Un motif est obligatoire : il est écrit au journal d’appairage.', 'Saisir le motif, puis confirmer')
    : null;

/// LA RÈGLE DE SESSION D'UN POSTE ATTRIBUÉ (tranchée le 24/11/2026) : un poste dont le code a été attribué à un utilisateur système n'ouvre de session QUE pour ce compte.
/// Un poste sans utilisateur attribué (« poste partagé ») ouvre la session de tout compte actif, ses écrans bornés au profil du poste. Pour qu'un autre agent travaille sur le
/// poste, la console de la mère change l'utilisateur attribué (« Modifier ») : le poste le reçoit à son prochain échange, sans nouvel appairage.
RefusAppairage? appRefusSessionPoste({required String? utilisateurAttribue, required String compteId}) {
  final a = (utilisateurAttribue ?? '').trim();
  if (a.isEmpty || a == compteId.trim()) return null;
  return const RefusAppairage('poste_attribue', 'Ce poste est attribué à un autre utilisateur système : il n’ouvre de session que pour lui.',
      'Se connecter sur son propre poste, ou demander à l’administrateur de changer l’utilisateur attribué (Appareils et appairage)');
}

/// Un compte proposé à l'appairage : identifiant de la fiche `utilisateurs`, libellé (nom et rôle), rôle.
typedef UtilisateurAppairable = ({String id, String libelle, String role});

/// LA SOUS-LIGNE de « Téléphone attribué à » (essai piloté du 25/11/2026 : le nom s'affichait deux fois, en gras puis dans le libellé « nom (rôle) ») : le RÔLE seul.
/// [libelle] est celui de [appUtilisateursAppairables] (« nom (rôle) ») : le rôle est la parenthèse finale quand le libellé commence par le nom ; sinon un libellé différent du nom
/// est rendu tel quel, et à défaut l'identifiant du rôle. `null` : rien à ajouter sous le nom (jamais le nom répété).
String? appSousLigneAttribue({required String nom, String? libelle, String? role}) {
  final n = nom.trim();
  final l = (libelle ?? '').trim();
  final m = RegExp(r'^(.*)\(([^()]+)\)$').firstMatch(l);
  if (m != null && m.group(1)!.trim() == n) return m.group(2)!.trim();
  if (l.isNotEmpty && l != n) return l;
  final r = (role ?? '').trim();
  return r.isEmpty || r == n ? null : r;
}

/// LES UTILISATEURS SYSTÈME PROPOSÉS au champ « Utilisateur système » : les comptes ACTIFS (fiche non archivée, statut actif), dont le rôle existe et n'est pas archivé, et qui n'ont
/// PAS déjà un appairage actif ou un code en attente ([dejaAttribues] : identifiants des comptes). [libelleRole] rend le libellé du rôle (la matrice) ou `null` s'il est inconnu.
List<UtilisateurAppairable> appUtilisateursAppairables(Iterable<Map<String, Object?>> utilisateurs,
    {required Set<String> dejaAttribues, required String? Function(String role) libelleRole, bool Function(String role)? roleArchive}) {
  final r = <UtilisateurAppairable>[];
  for (final u in utilisateurs) {
    final id = '${u['id'] ?? ''}';
    final role = '${u['role'] ?? ''}';
    if (id.isEmpty || role.isEmpty || u['archive'] == true || u['actif'] == false) continue;
    if ('${u['statut'] ?? 'actif'}' != 'actif') continue;
    if (roleArchive?.call(role) ?? false) continue;
    final lr = libelleRole(role);
    if (lr == null || dejaAttribues.contains(id)) continue;
    final nom = '${u['nomComplet'] ?? u['nom'] ?? u['identifiant'] ?? id}'.trim();
    r.add((id: id, libelle: '$nom ($lr)', role: role));
  }
  r.sort((a, b) => a.libelle.compareTo(b.libelle));
  return r;
}
