/// L'UTILISATEUR ATTRIBUÉ SUR SON APPAREIL (Direction, 24/11/2026, « Décisions du 24/11/2026 (appairage : utilisateur attribué, relais, vecteurs RH) »).
///
/// Le poste fileul ET l'application mobile tiennent compte de l'utilisateur système auquel la mère a attribué le code d'appairage :
///  * un poste fileul attribué ne reçoit de la mère QUE le compte de son utilisateur (fiche et empreinte du mot de passe) ; un poste PARTAGÉ reçoit les comptes,
///    mais pas l'empreinte d'un compte qui n'ouvre pas de session sur lui ([uaComptesDuPoste]) ; à l'arrivée, le poste refuse toute fiche de compte étrangère
///    ([uaFicheEtrangere]) ;
///  * la PREMIÈRE session de l'utilisateur attribué s'ouvre avec le CODE D'APPAIRAGE (valable une fois, jamais gardé en clair : seule son empreinte l'est) ; l'écran
///    impose alors de DÉFINIR le mot de passe ([uaIssueCode]) ;
///  * le changement de mot de passe voyage vers la mère comme une empreinte ; la mère refuse celle d'un autre compte que l'utilisateur attribué, ou d'un compte révoqué
///    ([uaRefusEmpreinteDuPoste]).
///
/// Aucun secret dans un refus, un journal ni une notification : les textes ne portent ni le code, ni le mot de passe, ni l'empreinte.
library;

import '../acces/acc_identifiants.dart' show accControlerNouveauMotDePasse;
import 'appairage_crud.dart' show RefusAppairage;

const String uaCodeAppairageInvalide = 'CODE_APPAIRAGE_INVALIDE';
const String uaCodeDejaUtilise = 'CODE_DEJA_UTILISE';
const String uaMotDePasseFaible = 'MOT_DE_PASSE_FAIBLE';
const String uaCompteRevoque = 'COMPTE_REVOQUE';
const String uaPosteAttribueAUnAutre = 'POSTE_ATTRIBUE_A_UN_AUTRE';

/// Les collections de COMPTES : la fiche du compte et l'empreinte de son mot de passe. Un poste fileul les reçoit par l'INSTANTANÉ DE COMPTES de la mère (filtré
/// pour lui), plus par le flux d'opérations.
const String uaCollectionComptes = 'utilisateurs';
const String uaCollectionEmpreintes = 'identifiants';
const Set<String> uaCollectionsComptes = {uaCollectionComptes, uaCollectionEmpreintes};

/// Le refus nommé (code, motif, geste) d'un des cinq codes de l'utilisateur attribué.
RefusAppairage uaRefus(String code) => switch (code) {
      uaCodeAppairageInvalide => const RefusAppairage(uaCodeAppairageInvalide, 'Code d’appairage invalide : la première connexion de ce poste se fait avec le code remis par l’administrateur.',
          'Saisir le code d’appairage reçu, ou demander un nouveau code à l’administrateur (Appareils et appairage)'),
      uaCodeDejaUtilise => const RefusAppairage(uaCodeDejaUtilise, 'Ce code d’appairage a déjà servi à la première connexion : il ne vaut plus.',
          'Se connecter avec son mot de passe ; s’il est perdu, demander une réinitialisation à l’administrateur'),
      uaMotDePasseFaible => const RefusAppairage(uaMotDePasseFaible, 'Mot de passe trop faible : il ne respecte pas la politique de la clinique.', 'Choisir un mot de passe conforme à la politique'),
      uaCompteRevoque => const RefusAppairage(uaCompteRevoque, 'Ce compte est révoqué (archivé ou désactivé) : son mot de passe ne se change plus.', 'Demander à l’administrateur de rouvrir le compte'),
      uaPosteAttribueAUnAutre => const RefusAppairage(uaPosteAttribueAUnAutre, 'Ce poste est attribué à un autre utilisateur système : il ne porte que le compte de cet utilisateur.',
          'Se connecter sur son propre poste, ou demander à l’administrateur de changer l’utilisateur attribué (Appareils et appairage)'),
      _ => RefusAppairage(code, 'Refus de la mère.', 'Lire le motif et corriger'),
    };

/// Un compte qui OUVRE une session : fiche présente, non archivée, statut actif, non désactivée.
bool uaCompteActif(Map<String, Object?>? compte, {bool archive = false}) =>
    compte != null && !archive && compte['archive'] != true && '${compte['statut'] ?? 'actif'}' == 'actif' && compte['actif'] != false;

/// À L'ARRIVÉE, CHEZ LA MÈRE, de l'empreinte d'un mot de passe écrite par un POSTE FILEUL ([utilisateurAttribue] : l'utilisateur que la mère a attribué à ce poste ;
/// [compte] : la fiche du compte que la mère détient). Un poste attribué n'écrit que l'empreinte de son utilisateur (`POSTE_ATTRIBUE_A_UN_AUTRE`) ; l'empreinte d'un compte
/// révoqué ne s'accepte de personne (`COMPTE_REVOQUE`). La mère garde la plus récente qu'elle reçoit (ordre de son journal).
RefusAppairage? uaRefusEmpreinteDuPoste({required String? utilisateurAttribue, required String compteId, required Map<String, Object?>? compte, bool compteArchive = false}) {
  final a = (utilisateurAttribue ?? '').trim();
  if (a.isNotEmpty && a != compteId.trim()) return uaRefus(uaPosteAttribueAUnAutre);
  if ((a.isNotEmpty || compte != null) && !uaCompteActif(compte, archive: compteArchive)) return uaRefus(uaCompteRevoque);
  return null;
}

/// À L'ARRIVÉE, CHEZ LE POSTE : une fiche de compte (ou d'empreinte) qui n'est pas celle de l'utilisateur attribué est ÉTRANGÈRE et refusée (jamais rangée).
/// Un poste partagé ([utilisateurAttribue] vide) n'a pas de fiche étrangère.
bool uaFicheEtrangere({required String collection, required String ficheId, required String? utilisateurAttribue}) {
  final a = (utilisateurAttribue ?? '').trim();
  return a.isNotEmpty && uaCollectionsComptes.contains(collection) && ficheId != a;
}

/// Une fiche de compte telle que la mère la détient : identifiant, contenu, drapeau d'archivage du journal.
typedef UaFicheCompte = ({String id, Map<String, Object?> data, bool archive});

/// CE QU'UN POSTE FILEUL REÇOIT DES COMPTES (règle tranchée le 24/11/2026) :
///  * poste ATTRIBUÉ ([utilisateurAttribue]) : la fiche de son utilisateur, et l'empreinte de son mot de passe si le compte est actif ; RIEN des autres comptes ;
///  * poste PARTAGÉ : la liste des comptes (il ouvre la session de tout compte actif, ses écrans bornés au profil), mais l'empreinte des seuls comptes ACTIFS qui ne sont
///    pas attribués à un AUTRE poste fileul ([attribuesAilleurs]) : un compte archivé n'ouvre aucune session, un utilisateur attribué travaille sur son poste.
({Set<String> comptes, Set<String> empreintes}) uaComptesDuPoste({required String? utilisateurAttribue, required Iterable<UaFicheCompte> comptes, required Set<String> attribuesAilleurs}) {
  final a = (utilisateurAttribue ?? '').trim();
  final c = <String>{}, e = <String>{};
  for (final f in comptes) {
    if (a.isNotEmpty) {
      if (f.id != a) continue;
      c.add(f.id);
      if (uaCompteActif(f.data, archive: f.archive)) e.add(f.id);
      continue;
    }
    c.add(f.id);
    if (uaCompteActif(f.data, archive: f.archive) && !attribuesAilleurs.contains(f.id)) e.add(f.id);
  }
  return (comptes: c, empreintes: e);
}

/// Le chemin d'une saisie à la connexion d'un appareil attribué.
enum UaIssueCode {
  /// La saisie est le code d'appairage, encore valable : la première session s'ouvre, le mot de passe est à DÉFINIR.
  premiereConnexion,

  /// La saisie est le code d'appairage, déjà consommé : `CODE_DEJA_UTILISE`.
  dejaUtilise,

  /// Aucun mot de passe n'est encore défini et la saisie n'est pas le code : `CODE_APPAIRAGE_INVALIDE`.
  invalide,

  /// Le chemin ordinaire (mot de passe) s'applique.
  cheminOrdinaire,
}

/// LA PREMIÈRE CONNEXION PAR LE CODE D'APPAIRAGE. [codeConnu] : l'appareil garde l'empreinte d'un code attribué ; [consomme] : le code a déjà servi ; [correspond] : la
/// saisie correspond à l'empreinte du code ; [motDePasseDefini] : le compte a déjà un mot de passe utilisable sur cet appareil.
UaIssueCode uaIssueCode({required bool codeConnu, required bool consomme, required bool correspond, required bool motDePasseDefini}) {
  if (!codeConnu) return UaIssueCode.cheminOrdinaire;
  if (correspond) return consomme ? UaIssueCode.dejaUtilise : UaIssueCode.premiereConnexion;
  if (!consomme && !motDePasseDefini) return UaIssueCode.invalide;
  return UaIssueCode.cheminOrdinaire;
}

/// La politique de mot de passe appliquée au mot de passe DÉFINI à la première connexion ou CHANGÉ ensuite : `MOT_DE_PASSE_FAIBLE` nommé, avec la règle manquante.
RefusAppairage? uaRefusNouveauMotDePasse(String nouveau, String confirmation, {String? identifiant, String? ancien}) {
  final m = accControlerNouveauMotDePasse(nouveau, confirmation, identifiant: identifiant, ancien: ancien);
  if (m == null) return null;
  final r = uaRefus(uaMotDePasseFaible);
  return RefusAppairage(r.code, m, r.geste);
}

/// « Mot de passe défini » au tableau de l'appairage de la mère : oui / non (jamais le secret).
String uaLibelleMotDePasseDefini(Object? defini) => (defini == true || defini == 1 || '$defini' == '1') ? 'Oui' : 'Non';

/// RÉATTRIBUTION DU POSTE (Direction, 24/11/2026) : la session de l'ancien utilisateur se ferme au prochain échange du poste ; l'écran de connexion le dit.
const String uaMessagePosteReattribue =
    'Ce poste a été attribué à un autre utilisateur par la mère : votre session est fermée. Le nouvel utilisateur se connecte avec le code de première connexion remis par l’administrateur, puis définit son mot de passe.';
