/// LA VALIDATION DEPUIS LE TÉLÉPHONE DE LA DIRECTION (Direction, 23/11/2026) : une DÉCISION SIGNÉE déposée par le canal chiffré, appliquée par la MÈRE.
///
/// C'est le même mécanisme que « valider à distance » du poste (`decision_signee.dart`, geste réservé [gesteValiderADistance]) : le téléphone ne valide rien lui-même. Il DÉPOSE une fiche
/// (collection `validationsDeposees`, genre [valGenreReferentielSigne]) qui porte l'auteur, son rôle, la date et l'heure, le motif (obligatoire) et l'empreinte SHA-256 ; la mère
///  1. la contrôle À L'ARRIVÉE (rôle fixé à l'appairage, empreinte, droit réservé dans SA matrice, publication ouverte) : refus nommé et RIEN d'écrit sinon ;
///  2. l'applique ensuite sous le rôle de l'auteur en refaisant tous les contrôles de la famille (`valValiderReferentiel`), avec ses propres données ;
///  3. écrit le verdict sur la MÊME fiche : il revient au téléphone, qui l'affiche comme acquittement (« appliquée par la mère », ou le refus nommé).
///
/// Le périmètre est celui que le téléphone voit : les familles de validation que le rôle peut valider (`valReferentielsVisiblesPar`, dont les prix des actes et des analyses), jamais une
/// famille que le geste de la famille ne permet pas : la commande est ABSENTE sans le geste, et la mère le refuse de toute façon.
///
/// L'empreinte est un sceau d'intégrité, pas une signature à clé ; l'identité du rôle vient du CODE D'APPAIRAGE (fixé par la mère), celle de l'agent est le nom saisi à l'appairage.
library;

import '../droits/gestes_reserves.dart' show DroitsGestes;
import 'decision_signee.dart';
import 'validation.dart';
import 'validation_deposee.dart';

/// Le genre d'un dépôt de validation signé par un téléphone.
const String valGenreReferentielSigne = 'referentiel_signe';

/// Refus nommés propres au téléphone.
const String codePublicationSuspendue = 'PUBLICATION_SUSPENDUE';

/// L'objet signé : `referentiel:<famille>|<identifiant de l'élément>`.
String decisionSigneeObjetReferentiel(String famille, String id) => 'referentiel:$famille|$id';

/// Le refus d'une publication coupée : la validation depuis un téléphone suit l'interrupteur de publication (Direction, 23/11/2026).
const RefusDecisionSignee decisionRefusPublicationSuspendue = RefusDecisionSignee(
    codePublicationSuspendue,
    'la publication vers les téléphones est suspendue par la clinique : aucune validation ne part d’un téléphone tant qu’elle l’est',
    'Attendre la reprise de la publication, ou valider depuis le poste.');

/// COMPOSE le dépôt signé (téléphone). Refus nommé, ou la fiche à écrire. [peutADistance] : le droit réservé du rôle, lu dans la matrice en force sur le téléphone ; sans lui, refus
/// `VALIDATION_A_DISTANCE_RESERVEE` et rien n'est composé (la mère le refait chez elle).
VerdictDepot decisionSigneeDeposerMobile({
  required String famille,
  required String id,
  required String libelle,
  required String auteur,
  required String role,
  required DateTime maintenant,
  required String motif,
  required bool peutADistance,
  required String nouvelId,
}) {
  if (!peutADistance) {
    return VerdictDepot.refus(RefusValidation(CodeDecisionSignee.reservee, 'le rôle « $role » n’a pas le droit de valider à distance', 'Valider depuis le poste, ou demander ce droit à l’administrateur (« Rôles & permissions »).'));
  }
  final le = maintenant.toUtc().toIso8601String();
  final objet = decisionSigneeObjetReferentiel(famille, id);
  final sig = decisionSigneeComposer(objet: objet, decision: 'oui', auteur: auteur, role: role, le: le, motif: motif);
  if (sig.refus != null) return VerdictDepot.refus(RefusValidation(sig.refus!.code, sig.refus!.motif, sig.refus!.geste));
  return VerdictDepot.ok({
    'id': nouvelId,
    'statut': 'actif',
    'genre': valGenreReferentielSigne,
    'famille': famille,
    'cible': id,
    'libelle': libelle,
    'etat': valDepotDeposee,
    'demandeRole': role,
    'demandePar': auteur.trim(),
    'demandePoste': 'mobile',
    'demandeLe': le,
    'demandeInstant': le,
    'motif': motif.trim(),
    ...sig.champs!,
  });
}

/// Le contrôle de la MÈRE à l'arrivée d'un dépôt de téléphone, et à l'application : refus nommé, ou `null`. [fonctionAppairee] : le rôle FIXÉ par le code d'appairage (jamais celui que le
/// téléphone déclare) ; [peutADistance] : le droit réservé de ce rôle dans la matrice de la mère.
RefusDecisionSignee? decisionSigneeDeposeeControler(Map<String, Object?> d, {required String fonctionAppairee, required bool peutADistance}) {
  if (d['genre'] != valGenreReferentielSigne) {
    return const RefusDecisionSignee('GENRE_INCONNU', 'dépôt d’un genre inconnu de la mère', 'Refaire le geste depuis l’écran des validations.');
  }
  final famille = '${d['famille'] ?? ''}', cible = '${d['cible'] ?? ''}';
  if (famille.isEmpty || cible.isEmpty) {
    return const RefusDecisionSignee(CodeDecisionSignee.incomplete, 'la décision signée ne désigne ni famille ni élément', 'La signer de nouveau depuis le téléphone.');
  }
  if ('${d['signeeObjet'] ?? ''}' != decisionSigneeObjetReferentiel(famille, cible)) {
    return const RefusDecisionSignee(CodeDecisionSignee.empreinteInvalide, 'l’objet signé n’est pas l’élément déposé : la décision a été altérée', 'La signer de nouveau depuis le téléphone.');
  }
  if ('${d['signeeDecision'] ?? ''}' != 'oui') {
    return const RefusDecisionSignee(CodeDecisionSignee.decisionInconnue, 'un téléphone ne dépose que la validation (« oui »)', 'Choisir « Valider ».');
  }
  final roleOk = '${d['signeeRole'] ?? ''}' == fonctionAppairee && '${d['demandeRole'] ?? ''}' == fonctionAppairee;
  return decisionSigneeControler(d, peutADistance: peutADistance && roleOk);
}

/// Ce que la mère retient d'un dépôt de téléphone : les champs du dépôt, sans AUCUN champ de verdict (seule la mère les écrit), avec le rôle FIXÉ à l'appairage et l'état « déposée ».
Map<String, Object?> decisionSigneeNormaliserDepot(Map<String, Object?> champs, {required String fonctionAppairee}) => {
      for (final e in champs.entries)
        if (!valChampsVerdictDepot.contains(e.key) && e.key != 'notifieLe') e.key: e.value,
      'statut': 'actif',
      'etat': valDepotDeposee,
      'demandeRole': fonctionAppairee,
      'demandePoste': 'mobile',
    };

/// APPLIQUE un dépôt de téléphone sur la mère : le contrôle signé d'abord (refus nommé, rien d'écrit), puis les contrôles de la famille sous le rôle de l'auteur, comme tout dépôt.
ApplicationDepot? valAppliquerDepotSigne(
  Map<String, Object?> depot, {
  required LectureValidation lire,
  required Map<String, String> libelles,
  required DateTime maintenant,
  required bool peutADistance,
  DroitsGestes? gestes,
}) {
  if (depot['etat'] != valDepotDeposee || depot['statut'] == 'archive') return null;
  final refus = decisionSigneeDeposeeControler(depot, fonctionAppairee: '${depot['demandeRole'] ?? ''}', peutADistance: peutADistance);
  if (refus != null) return ApplicationDepot(etat: valDepotRefusee, code: refus.code, motif: refus.motif, geste: refus.geste);
  // La date de la validation est celle du GESTE de l'auteur (comme tout dépôt) ; les gestes réservés sont ceux de la matrice de la mère.
  final quand = DateTime.tryParse('${depot['demandeLe'] ?? ''}') ?? maintenant;
  final v = valValiderReferentiel('${depot['famille']}', '${depot['cible']}',
      role: '${depot['demandeRole']}', acteur: '${depot['demandePar']}', maintenant: quand, lire: lire, libelles: libelles, fileul: false, motif: depot['motif'] as String?, appliqueLe: maintenant, gestes: gestes);
  if (v.ok) return ApplicationDepot(etat: valDepotAppliquee, validation: v);
  final r = v.refus!;
  if (r.code == 'DEJA_VALIDE') return ApplicationDepot(etat: valDepotSansEffet, code: r.code, motif: r.motif, geste: r.geste);
  return ApplicationDepot(etat: valDepotRefusee, code: r.code, motif: r.motif, geste: r.geste);
}

/// L'état d'une décision, tel que le téléphone l'affiche (acquittement de la mère).
enum EtatDecisionMobile { transmise, appliquee, dejaFaite, refusee }

class DecisionMobile {
  const DecisionMobile({required this.etat, required this.texte, this.code, this.geste});
  final EtatDecisionMobile etat;
  final String texte;
  final String? code, geste;
}

/// Lit le verdict d'une fiche déposée : tant que la mère n'a rien écrit, « transmise à la mère, en attente » — jamais « validé » avant l'acquittement.
DecisionMobile decisionMobileLire(Map<String, Object?>? fiche) {
  final etat = '${fiche?['etat'] ?? valDepotDeposee}';
  switch (etat) {
    case valDepotAppliquee:
      return const DecisionMobile(etat: EtatDecisionMobile.appliquee, texte: 'Validée : la mère a appliqué votre décision signée.');
    case valDepotSansEffet:
      return DecisionMobile(etat: EtatDecisionMobile.dejaFaite, texte: 'Déjà validé : ${fiche?['resultatMotif'] ?? 'cet élément était déjà validé'}');
    case valDepotRefusee:
      return DecisionMobile(
          etat: EtatDecisionMobile.refusee,
          code: '${fiche?['resultatCode'] ?? ''}',
          geste: '${fiche?['resultatGeste'] ?? ''}',
          texte: 'Refusée par la mère (${fiche?['resultatCode'] ?? 'refus'}) : ${fiche?['resultatMotif'] ?? ''}');
    default:
      return const DecisionMobile(etat: EtatDecisionMobile.transmise, texte: 'Transmise à la mère, en attente de son acquittement : rien n’est encore validé.');
  }
}
