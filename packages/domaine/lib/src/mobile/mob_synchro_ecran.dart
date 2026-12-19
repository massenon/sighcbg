// L'ÉCRAN « SYNCHRONISATION » DU TÉLÉPHONE ET LE RÉAPPAIRAGE (Direction de Baguidi, 23/11/2026, « suites hospitalisation et mobile » : OUI).
//
// Règles pures, partagées par le téléphone (l'écran les lit) et ses tests :
//  * l'écran « Synchronisation » est l'appareil lui-même (`sync` de `mobEcransHorsMatrice` : sans lui le téléphone ne dirait pas ce qui lui arrive) : il dit la dernière synchronisation RÉUSSIE avec sa
//    date, les éléments en attente d'envoi, les erreurs NOMMÉES sans jargon, l'état du canal et de l'interrupteur de publication, la version du protocole ;
//  * un téléphone déjà appairé SANS service (sa fiche d'appairage n'en porte pas) doit être RÉAPPARIÉ : il le dit à l'ouverture et propose de saisir le nouveau code ; tant qu'il ne l'est pas,
//    « Mon service » est ABSENT et les autres fonctions restent ;
//  * l'exécutant d'une administration est retrouvé par le nom d'appairage : sans correspondance, le refus `EXECUTANT_INCONNU` se lit sans jargon.
//
// Rien n'est inventé : les textes marqués « proposition » sont des propositions à valider avec la Direction.
library;

import 'mob_regles.dart' show RefusMobile;

/// Le texte du réappairage (Direction, 23/11/2026) : tel que demandé, sans variante.
const String mobMessageReappairage = 'Cet appareil doit être réapparié : demandez un nouveau code qui nomme votre service';

/// Le geste qui accompagne le message : le bouton de saisie du nouveau code.
const String mobGesteReappairage = 'Demandez à l’administrateur de la clinique un nouveau code d’appairage qui nomme votre service, puis saisissez-le ici.';

/// Le téléphone doit-il être réapparié ? Vrai quand il est appairé, que son profil ouvre « Mon service » (la matrice le permet) et que sa fiche d'appairage ne porte AUCUN service. Un téléphone qui
/// n'ouvre pas « Mon service » (médecin, réception, Direction) n'a pas besoin de service : jamais de message inutile.
bool mobReappairageRequis({required bool appaire, required bool ouvreMonService, required String serviceAffecte}) => appaire && ouvreMonService && serviceAffecte.trim().isEmpty;

/// Le refus `EXECUTANT_INCONNU` de la mère : l'agent du téléphone (nom saisi à l'appairage) ne correspond à aucun soignant qui exécute les soins. Le code reste technique (rien n'est renommé) ;
/// la phrase, elle, se lit sans jargon (demande de la Direction du 23/11/2026).
const String mobCodeExecutantInconnu = 'EXECUTANT_INCONNU';
const String mobTexteExecutantInconnu = 'Votre nom d’appairage ne correspond à aucun agent : contactez l’administrateur';
const String mobGesteExecutantInconnu = 'Contactez l’administrateur : il fera rapprocher votre nom d’appairage de votre fiche d’agent, ou il enregistrera l’administration depuis le poste.';

/// Les codes des cas qui ont un MESSAGE DÉDIÉ (24/11/2026). Ce sont les codes que le moteur du téléphone garde (`derniereErreur`) ; on ne les renomme pas.
const String mobErrRelaisInjoignable = 'relais_injoignable';
const String mobErrMereSilencieuse = 'mere_silencieuse';
const String mobErrCleTournee = 'cle_tournee';
const String mobErrRevoque = 'appareil_revoque';
const String mobErrAReappairer = 'a_reappairer';

/// Le GESTE à faire pour un code d'erreur de synchronisation : ce que la personne qui tient le téléphone peut faire, dit simplement. Vide quand il n'y a pas d'erreur. Propositions à valider.
String mobGesteErreurSync(String? code) {
  switch ((code ?? '').trim()) {
    case '':
      return '';
    case mobErrRelaisInjoignable:
    case 'reseau':
      return 'Vérifiez la connexion Internet du téléphone (données mobiles ou Wi-Fi), puis touchez « Synchroniser maintenant ».';
    case mobErrMereSilencieuse:
      return 'Prévenez l’administrateur : le PC central de la clinique doit être allumé et relié à Internet. Inutile de réappairer ce téléphone.';
    case mobErrCleTournee:
      return 'Demandez à l’administrateur un nouveau code d’appairage et réappairez ce téléphone ; vos saisies non parties sont gardées.';
    case mobErrRevoque:
      return 'Rendez le téléphone à l’administrateur, ou demandez-lui un nouveau code s’il doit resservir.';
    case mobErrAReappairer:
    case 'jeton_invalide':
      return 'Demandez un nouveau code d’appairage à l’administrateur (et l’adresse du nouveau relais), puis saisissez-le : vos saisies non parties sont gardées.';
    case 'jeton_expire':
    case 'code_invalide':
    case 'code_expire':
    case 'code_utilise':
      return 'Demandez un nouveau code d’appairage à l’administrateur.';
    default:
      return 'Touchez « Synchroniser maintenant » ; si cela dure, prévenez l’administrateur.';
  }
}

/// Le texte, SANS JARGON, d'un code d'erreur de synchronisation (clé : le code nommé que le moteur garde ; défaut : une phrase générale qui ne montre jamais un code brut). Propositions à valider.
String mobTexteErreurSync(String? code) {
  switch ((code ?? '').trim()) {
    case '':
      return '';
    // MESSAGES DÉDIÉS (Direction, 24/11/2026 : « message dédié sur le téléphone », jamais un « erreur réseau » générique) : relais injoignable, mère coupée, clé tournée, appareil
    // révoqué, à réappairer. Chacun a son texte ici et son geste dans [mobGesteErreurSync]. Propositions de texte à valider.
    case mobErrRelaisInjoignable:
    case 'reseau': // ancien code du moteur, gardé pour un téléphone pas encore mis à jour
      return 'Le relais de la clinique (Internet) est injoignable : ce téléphone n’arrive pas à le joindre. Vos saisies restent sur le téléphone.';
    case mobErrMereSilencieuse:
      return 'Le relais répond, mais le poste central de la clinique (la mère) ne donne plus signe : il est éteint ou coupé d’Internet. Vos envois attendent au relais, rien n’est perdu.';
    case mobErrCleTournee:
      return 'Ce téléphone ne peut plus lire les messages de la clinique : sa clé a changé (clé tournée ou clinique restaurée) sans qu’il la reçoive, ou un message a été altéré.';
    case mobErrRevoque:
      return 'Ce téléphone a été révoqué par la clinique : ses données de santé ont été effacées et ce qui n’était pas parti a été mis de côté (export).';
    case mobErrAReappairer:
    case 'jeton_invalide':
      return 'La clinique a changé de relais, ou ce téléphone n’y est plus inscrit : il doit être réappairé.';
    case 'jeton_expire':
      return 'Ce téléphone n’est plus reconnu par la clinique. Demandez un nouveau code d’appairage à l’administrateur.';
    case 'epoch_inconnue':
      return 'La clinique a changé de version de ses données. Attendez la prochaine synchronisation ou prévenez l’administrateur.';
    case 'ecart_version':
      return 'Ce téléphone et la clinique ne sont plus à la même version du logiciel. Mettez l’application à jour.';
    case 'trou':
      return 'Un message de la clinique n’est pas arrivé. La synchronisation va le redemander.';
    case 'authentification':
      return 'Un message reçu n’a pas pu être vérifié : il a été ignoré par sécurité. Prévenez l’administrateur si cela se répète.';
    case 'code_invalide':
    case 'code_expire':
    case 'code_utilise':
      return 'Ce code d’appairage n’est pas valable (inconnu, déjà utilisé ou expiré). Demandez-en un nouveau.';
    case 'appareil_deja_appaire':
      return 'Ce téléphone est déjà appairé : l’administrateur doit d’abord le retirer de la clinique avant un nouveau code.';
    default:
      return 'La synchronisation n’a pas abouti. Vos saisies sont gardées sur le téléphone. Réessayez, ou prévenez l’administrateur si cela dure.';
  }
}

/// La phrase de la dernière synchronisation RÉUSSIE : « Dernière synchronisation réussie : 23/11/2026 à 14h05 (il y a 12 min) », ou le dire quand il n'y en a pas encore.
String mobPhraseDerniereSynchro(DateTime? le, DateTime maintenant) {
  if (le == null) return 'Aucune synchronisation réussie depuis l’appairage de ce téléphone.';
  final l = le.toLocal();
  String d2(int n) => n.toString().padLeft(2, '0');
  final age = maintenant.difference(le);
  final min = age.isNegative ? 0 : age.inMinutes;
  final texte = min < 60 ? 'il y a $min min' : (min < 2880 ? 'il y a ${min ~/ 60} h' : 'il y a ${min ~/ 1440} j');
  return 'Dernière synchronisation réussie : ${d2(l.day)}/${d2(l.month)}/${l.year} à ${d2(l.hour)}h${d2(l.minute)} ($texte)';
}

/// L'état du canal, en une phrase.
String mobPhraseCanal({required bool horsLigne, required bool suspendu}) {
  if (suspendu) return 'Téléphone suspendu par la clinique : plus rien ne part ni n’arrive.';
  return horsLigne ? 'Canal : hors ligne (la clinique n’a pas répondu au dernier essai).' : 'Canal : connecté à la clinique.';
}

/// L'interrupteur de publication de la clinique, en une phrase (`suspendueLe` : date de la suspension, `null` : ouverte).
String mobPhrasePublication(DateTime? suspendueLe) {
  if (suspendueLe == null) return 'Publication vers les téléphones : ouverte.';
  final l = suspendueLe.toLocal();
  String d2(int n) => n.toString().padLeft(2, '0');
  return 'Publication vers les téléphones : suspendue par la clinique depuis le ${d2(l.day)}/${d2(l.month)}/${l.year} à ${d2(l.hour)}h${d2(l.minute)} (la vue du service et le tableau sont retirés de l’écran).';
}

/// Le refus nommé d'un réappairage dont le code n'est pas valable : le texte se lit sans jargon, le code reste celui du relais.
RefusMobile mobRefusReappairage(String? code) => RefusMobile(code == null || code.isEmpty ? 'REAPPAIRAGE_REFUSE' : code, mobTexteErreurSync(code), 'Demandez un nouveau code à l’administrateur');
