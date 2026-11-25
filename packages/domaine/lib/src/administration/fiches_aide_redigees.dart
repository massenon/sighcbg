/// LE CONTENU DES NEUF FICHES D'AIDE ATTENDUES (Direction de Baguidi, 24/11/2026 : « il faut qu'on valide les 9 fiches d'aide de l'assistant »).
///
/// Ces fiches sont RÉDIGÉES avec le logiciel, avec un auteur qui n'est aucun compte. La Direction a VALIDÉ le 25/11/2026, telles quelles, huit d'entre elles (Q4, Q29, Q58, Q64, Q68, Q80, Q84,
/// Q99 : [fichesAideValideesParLaDirection]) : le poste les charge à l'état `validee` (validée par : Direction, le 25/11/2026) et l'assistant les cite. La fiche Q94 (check-liste du bloc) reste
/// `proposee` (« écrite, en attente de validation ») : seule la validation du professionnel nommé la rend citable ; jusque-là, l'assistant répond « pas de fiche validée » ([ficheAideCitable]).
///
/// Chaque fiche dit ce que le logiciel fait AUJOURD'HUI : les noms des rubans, modules, écrans et boutons sont ceux de l'interface (l'écran « Notes de service », par exemple, ne permet pas de
/// créer une note : la fiche le dit au lieu d'inventer un bouton). Aucun nom de rôle n'est écrit : le droit nécessaire se dit en droit (écrire l'écran, geste réservé). Rien n'est supprimé :
/// « supprimer » veut dire archiver. Un test relit chaque écran cité au manifeste.
library;

import 'fiches_aide.dart';

/// Une fiche rédigée : le contenu que l'écran des fiches d'aide porte, rattaché à la question attendue [numero].
class FicheAideRedigee {
  const FicheAideRedigee({required this.numero, required this.type, required this.titre, required this.motsCles, required this.ecrans, this.etapes = const [], this.definition, this.domainePro});
  final int numero;
  final String type;
  final String titre;
  final List<String> motsCles;
  final List<String> ecrans;
  final List<String> etapes;
  final String? definition;
  final String? domainePro;

  /// L'identifiant stable de la fiche chargée (jamais deux fois la même fiche, même chargée sur deux postes).
  String get id => 'FAI-Q$numero';

  /// Le contenu saisi, tel que l'écran l'enregistrerait ([contenuFicheAide] le normalise).
  Map<String, Object?> get saisie => {
        'type': type,
        'titre': titre,
        'motsCles': motsCles,
        'roles': const <String>[],
        'ecrans': ecrans,
        if (type == ficheAideTypeAide) 'etapes': etapes,
        if (type == ficheAideTypeDefinition) 'definition': definition,
        if (domainePro != null) 'domainePro': domainePro,
        'questionAttendue': numero,
      };
}

/// Les neuf fiches, dans l'ordre des questions du document des 100 questions.
const List<FicheAideRedigee> fichesAideRedigees = [
  FicheAideRedigee(
    numero: 4,
    type: ficheAideTypeAide,
    titre: 'Créer un nouvel utilisateur et lui donner un rôle',
    motsCles: ['nouvel utilisateur', 'creer un utilisateur', 'ajouter un utilisateur', 'creer un compte', 'donne un role', 'donner un role', 'compte utilisateur'],
    ecrans: ['m14-utilisateurs'],
    etapes: [
      'Ouvrez le ruban « Système », le module « Sécurité & Utilisateurs », puis l’écran « Utilisateurs ».',
      'Cliquez sur « Nouveau » (le bouton n’existe pas si vous n’avez pas le droit d’écrire cet écran).',
      'Remplissez « Identifiant de connexion » (l’initiale du prénom, un point, le nom), choisissez l’« Agent rattaché » dans la liste du personnel, puis le « Rôle (RBAC) » : c’est le rôle qui décide de tout ce que la personne verra et pourra faire. Indiquez le « Service ».',
      'Laissez « Compte actif » coché. Cochez « Authentification à deux facteurs » si la personne doit l’avoir (certains rôles l’imposent).',
      'Saisissez le « Mot de passe » et sa confirmation (8 caractères au moins, avec une majuscule, une minuscule, un chiffre et un caractère spécial) et gardez « Changement obligatoire à la première connexion » coché : la personne choisira son propre mot de passe.',
      'Cliquez sur « Créer ». Ouvrez ensuite la ligne du compte : la carte « Périmètre d’accès (RBAC) » liste les modules que ce rôle ouvre.',
      'Pour changer le rôle plus tard : ouvrez la ligne, « Modifier », changez le « Rôle (RBAC) », « Enregistrer ». Mot de passe oublié : « Réinitialiser le mot de passe » (un mot de passe temporaire s’affiche une seule fois, valable 24 heures).',
      'À ne jamais faire : partager un compte entre deux personnes, ni supprimer un compte. Quand une personne part, décochez « Compte actif » ou « Archiver » : le compte reste dans la corbeille et son historique est conservé.',
      'Droit nécessaire : le droit d’écrire l’écran « Utilisateurs ». Les droits de chaque rôle se règlent dans « Rôles & permissions (RBAC) », même module.',
    ],
  ),
  FicheAideRedigee(
    numero: 29,
    type: ficheAideTypeAide,
    titre: 'Noter la sortie d’un patient hospitalisé',
    motsCles: ['sortie d un patient', 'sortie du patient', 'sortie patient', 'sortie hospitalisation', 'noter la sortie', 'faire sortir un patient', 'patient hospitalise'],
    ecrans: ['m3-sorties'],
    etapes: [
      'Ouvrez le ruban « Soins », le module « Hospitalisation », puis l’écran « Sorties d’hospitalisation ».',
      'Dans « Patients en cours d’hospitalisation », trouvez le patient (lit, patient, entrée, séjour, solde) et cliquez sur « Préparer la sortie ».',
      'Lisez la vérification financière. Si un solde reste dû, la sortie demande soit l’encaissement du solde à la caisse, soit une dérogation motivée de la Direction, à noter dans « Dérogation de la Direction (si solde non apuré) » : elle est tracée au journal.',
      'Renseignez la « Date de sortie », l’« État à la sortie » et les « Consignes de sortie et suivi ».',
      'Cochez les trois points obligatoires : « Signature du patient recueillie », « Signature de l’infirmier traitant » et « Constat du gardien effectué ».',
      'Si besoin, cliquez sur « Éditer le bon de sortie » pour l’aperçu à imprimer.',
      'Cliquez sur « Finaliser la sortie » : le lit est libéré et un message le confirme (le geste peut être annulé depuis ce message). Si le refus nomme une raison, corrigez-la puis recommencez.',
      'À ne jamais faire : libérer le lit à la main ni supprimer l’admission : une sortie faite par erreur s’annule depuis le message de confirmation, l’admission n’est jamais effacée. Un patient qui part contre l’avis du médecin se traite dans l’écran « Sortie contre avis médical », même module.',
      'Droit nécessaire : le droit d’écrire l’écran « Sorties d’hospitalisation » (« Finaliser la sortie » n’existe pas sans lui) et l’accès aux données d’hospitalisation.',
    ],
  ),
  FicheAideRedigee(
    numero: 58,
    type: ficheAideTypeAide,
    titre: 'Enregistrer un courrier entrant',
    motsCles: ['courrier entrant', 'enregistrer un courrier', 'courrier arrivee', 'courrier recu', 'registre du courrier'],
    ecrans: ['m13-courriers'],
    etapes: [
      'Ouvrez le ruban « Administration », le module « Administration & Ambulance », puis l’écran « Courriers (départ / arrivée) » (on y accède aussi par le ruban « Accueil », module « Courriers & orientation »).',
      'Cliquez sur « Nouveau » (absent sans le droit d’écrire l’écran).',
      'Choisissez le « Sens » : « Courrier arrivée ». Saisissez la « Date », le « Correspondant » (qui l’envoie), l’« Objet », la « Nature » et le « Service destinataire ».',
      'Réglez l’« État du traitement », cochez « Accusé de réception » si vous l’avez remis, et notez vos « Observations » au besoin.',
      'Cliquez sur « Créer » : le logiciel donne lui-même le « N° d’ordre » du registre, il ne se saisit pas et ne change plus.',
      'Pour garder la pièce, cliquez sur l’icône du scan dans la ligne (« Déposer un scan ») et joignez le courrier numérisé.',
      'À ne jamais faire : effacer ni écraser un courrier enregistré. Une erreur se corrige par « Modifier » ; un courrier à retirer du registre s’archive (« Archiver ») et reste retrouvable dans « Archivés ».',
      'Droit nécessaire : le droit d’écrire l’écran « Courriers (départ / arrivée) » ; archiver demande en plus le droit d’archiver.',
    ],
  ),
  FicheAideRedigee(
    numero: 64,
    type: ficheAideTypeAide,
    titre: 'Remplir la fiche de transport (intervention d’ambulance)',
    motsCles: ['fiche de transport', 'fiche d intervention', 'intervention ambulance', 'remplir la fiche', 'transport patient', 'ambulance'],
    ecrans: ['m13-ambulance'],
    etapes: [
      'Ouvrez le ruban « Administration », le module « Administration & Ambulance », puis l’écran « Interventions ambulance ».',
      'Cliquez sur « Nouveau » (absent sans le droit d’écrire l’écran).',
      'Choisissez le « Patient », la « Date et heure », le « Motif » et saisissez la « Destination ».',
      'Notez le « Kilométrage parcouru », l’« État de l’intervention » (Demandée, En cours ou Terminée), le « Chauffeur » et l’« Accompagnant médical ».',
      'Renseignez le « Montant facturé (FCFA) » seulement s’il est connu (le champ n’est pas obligatoire : ne mettez jamais un montant inventé) et cochez « Intervention facturée » quand c’est fait.',
      'Cliquez sur « Créer ». À l’arrivée, rouvrez la ligne, « Modifier », passez l’état à « Terminée », corrigez le kilométrage réel, « Enregistrer ».',
      'Pour la fiche papier, ouvrez la ligne et cliquez sur « Imprimer » : « Fiche d’intervention — ambulance », avec les signatures du chauffeur et de l’accompagnant.',
      'À ne jamais faire : supprimer une intervention. Une fiche saisie par erreur s’archive (« Archiver »).',
      'Droit nécessaire : le droit d’écrire l’écran « Interventions ambulance » ; l’impression est ouverte à qui lit l’écran.',
    ],
  ),
  FicheAideRedigee(
    numero: 68,
    type: ficheAideTypeAide,
    titre: 'Noter les constantes d’un patient',
    motsCles: ['constantes', 'noter les constantes', 'releve de constantes', 'temperature du patient', 'tension du patient', 'feuille de temperature', 'prendre la tension'],
    ecrans: ['m1-constantes', 'm3-feuille-temperature'],
    etapes: [
      'Patient qui arrive (accueil) : ouvrez le ruban « Accueil », le module « Patients & constantes », puis l’écran « Constantes à l’accueil ». Cliquez sur « Nouveau relevé » (« Relever les constantes »).',
      'Choisissez le « Patient », la « Date du relevé », l’« Heure du relevé (hh:mm) » et le « Moment » (matin, midi ou soir). Saisissez ce que vous avez mesuré : température, tension, pouls, fréquence respiratoire, SpO₂, poids, taille, puis « Relevé par ». Cliquez sur « Créer ».',
      'Patient hospitalisé : ouvrez le ruban « Soins », le module « Hospitalisation », puis l’écran « Feuille de température ». Choisissez le « Patient hospitalisé », cliquez sur « Nouveau relevé » (« Nouveau relevé de constantes »), saisissez date, heure, température, tension, fréquence cardiaque, SpO₂ (et les autres mesures prises), puis « Enregistrer ».',
      'Une valeur impossible est refusée avec la plage admise : corrigez-la. L’écran « Constantes à l’accueil » signale à part les « Constantes hors bornes ».',
      'Les relevés des deux écrans alimentent la même feuille de température du patient : « Imprimer la feuille » donne la feuille complète.',
      'À ne jamais faire : recopier de mémoire ni arrondir une mesure, ni effacer un relevé. Un relevé faux ne s’efface pas : il se corrige ou s’archive par un profil qui en a le droit ; l’accueil relève, il n’interprète pas.',
      'Droit nécessaire : le droit d’écrire l’écran concerné (« Nouveau relevé » n’existe pas sans lui).',
    ],
  ),
  FicheAideRedigee(
    numero: 80,
    type: ficheAideTypeAide,
    titre: 'Valider une proposition de planning',
    motsCles: ['proposition de planning', 'valider une proposition', 'valider le planning', 'echange de garde', 'modification de planning'],
    ecrans: ['m10-propositions-planning'],
    etapes: [
      'Ouvrez le ruban « RH » (Ressources humaines), le module « Ressources humaines », puis l’écran « Propositions de planning ».',
      'Repérez les lignes à l’état « À valider » : agent, demande, vacation visée, proposition et motif.',
      'Cliquez sur « Valider cette proposition » : le logiciel demande « Valider cette proposition ? » ; confirmez avec « Valider ». Le contrôle du repos est refait à ce moment : s’il refuse, un refus nommé s’affiche.',
      'Pour refuser, cliquez sur « Refuser cette proposition » et notez le motif : l’agent le lira sur sa ligne.',
      'Le planning validé ne change qu’à la validation, jamais à la proposition. L’agent peut « Retirer ma proposition » tant qu’elle n’est pas tranchée.',
      'À ne jamais faire : modifier le planning à la main pour contourner une proposition refusée, ni valider une proposition sans l’avoir lue. Rien n’est supprimé : une proposition validée, refusée ou retirée reste dans la liste.',
      'Droit nécessaire : le geste réservé « Encadrer le planning du personnel ». Sans lui, les boutons « Valider » et « Refuser » n’existent pas ; chaque agent ne voit que ses propres propositions.',
    ],
  ),
  FicheAideRedigee(
    numero: 84,
    type: ficheAideTypeAide,
    titre: 'Faire une note de service',
    motsCles: ['note de service', 'notes de service', 'faire une note', 'rediger une note', 'note interne'],
    ecrans: ['m13-notes-service', 'm13-courriers'],
    etapes: [
      'Ouvrez le ruban « Administration », le module « Administration & Ambulance », puis l’écran « Notes de service » : il affiche les notes en vigueur (référence, objet, date de signature, date d’effet, signataire, statut, version).',
      'Le logiciel ne rédige pas le texte d’une note de service et ne la signe pas : cet écran ne comporte aucun bouton de création. La note se rédige et se signe en dehors du logiciel, par la Direction.',
      'Pour garder la trace de la note diffusée, ouvrez l’écran « Courriers (départ / arrivée) », cliquez sur « Nouveau », choisissez le « Sens » « Courrier départ », la « Nature » qui convient dans la liste de la clinique, l’« Objet » et le « Service destinataire », puis « Créer ».',
      'Dans la ligne du courrier, cliquez sur l’icône du scan (« Déposer un scan ») et joignez la note signée.',
      'Quand une note change une règle suivie par le logiciel (évaluations, primes), la nouvelle note a sa propre date d’effet et l’ancienne reste dans l’historique : les évaluations et paies déjà faites gardent le barème qui s’appliquait.',
      'À ne jamais faire : effacer ni réécrire une note déjà diffusée : l’ancienne reste dans l’historique.',
      'Droit nécessaire : lire l’écran « Notes de service » ; enregistrer le courrier demande le droit d’écrire l’écran « Courriers (départ / arrivée) ».',
    ],
  ),
  FicheAideRedigee(
    numero: 94,
    type: ficheAideTypeAide,
    titre: 'Remplir la check-liste du bloc',
    motsCles: ['check list du bloc', 'checklist du bloc', 'check liste du bloc', 'check list', 'checklist', 'securite du bloc', 'consentement'],
    ecrans: ['m3-bloc-checklist', 'm3-bloc-programmation'],
    domainePro: 'bloc',
    etapes: [
      'Ouvrez le ruban « Soins », le module « Hospitalisation », puis l’écran « Check-listes du bloc ». Il porte deux onglets, deux moments distincts : « Check-liste d’entrée » (avant l’incision) et « Check-liste de sortie » (avant la sortie de salle).',
      'Choisissez l’onglet du moment, puis cliquez sur « Remplir la check-liste » (absent sans le droit d’écrire l’écran).',
      'Choisissez le « Patient » et le « Responsable de la vérification ».',
      'Cochez chaque point à mesure qu’il est RÉELLEMENT vérifié. Les points proposés sont ceux que les praticiens du bloc ont arrêtés ; on ne les modifie pas ici.',
      'Cliquez sur « Enregistrer ». Une liste incomplète n’est pas refusée, elle est signalée (point à « NON » dans la fiche, compteur « Incomplètes ») : à vous de la reprendre avec l’équipe avant de continuer.',
      'Consentement : avant l’intervention, ouvrez l’écran « Programmation du bloc » (même module), cliquez sur « Dossier opératoire » dans la ligne de l’intervention, puis « Faire signer le consentement ». Le texte signé est celui que le médecin responsable a validé (onglet « Textes de consentement ») ; sans consentement signé, l’intervention ne démarre pas, sauf urgence, qui est signalée.',
      'À ne jamais faire : cocher un point par habitude, remplir la liste après l’intervention pour celle d’avant, ni supprimer une check-liste. Une liste enregistrée ne se réécrit pas ; une erreur s’annule (la fiche est archivée) et se refait.',
      'Droit nécessaire : le droit d’écrire l’écran « Check-listes du bloc » ; faire signer le consentement est le geste réservé « Faire signer le consentement éclairé d’une intervention ».',
    ],
  ),
  FicheAideRedigee(
    numero: 99,
    type: ficheAideTypeDefinition,
    titre: 'C’est quoi un avoir ?',
    motsCles: ['un avoir', 'avoir', 'facture d avoir', 'facture avoir'],
    ecrans: ['m8-facture-avoir'],
    definition: 'Un avoir est une pièce qui annule ou réduit une facture déjà émise : remboursement au client, correction d’une erreur, retour, interruption de soins. '
        'Il n’efface jamais la facture : la facture d’origine reste intacte, et l’avoir la contre-passe avec son propre numéro, ses lignes et son motif. '
        'Dans le logiciel, il se fait dans l’écran « Factures d’avoir » (ruban « Financier », module « Facturation & Caisse ») : bouton « Émettre un avoir », choix de la « Facture à rectifier », des lignes contre-passées, du « Motif de l’avoir » et de la « Suite donnée » '
        '(rembourser en espèces, ou réduire la créance du client). Une pièce émise ne se modifie ni ne se supprime : la correction passe toujours par un avoir. '
        'Droit nécessaire : le droit d’écrire l’écran « Factures d’avoir » ; sans lui, le bouton « Émettre un avoir » n’existe pas.',
  ),
];

/// La fiche rédigée pour la question [numero], ou `null`.
FicheAideRedigee? ficheAideRedigeePour(int numero) {
  for (final f in fichesAideRedigees) {
    if (f.numero == numero) return f;
  }
  return null;
}

/// La fiche est-elle livrée VALIDÉE par la Direction (25/11/2026) ?
bool ficheAideRedigeeValideeParLaDirection(int numero) => fichesAideValideesParLaDirection.contains(numero);

/// Les fiches à CHARGER au poste : celles dont ni l'identifiant ni la question attendue ne figurent déjà dans [existantes] (une fiche archivée compte : ce que la Direction a archivé ne revient pas).
/// Idempotent : rejoué sur un poste déjà chargé, il ne rend rien. Les huit fiches validées par la Direction le 25/11/2026 sont rendues `validee` avec la validation livrée
/// ([ficheAideValidationLivree] : validateur nommé « Direction », date du 25/11/2026) ; la check-liste du bloc (Q94) est rendue `proposee`.
List<Map<String, Object?>> fichesAideRedigeesACharger({required Iterable<Map<String, Object?>> existantes}) {
  final ids = {for (final f in existantes) '${f['id']}'};
  final questions = {for (final f in existantes) '${f['questionAttendue']}'};
  return [
    for (final r in fichesAideRedigees)
      if (!ids.contains(r.id) && !questions.contains('${r.numero}'))
        {
          'id': r.id,
          ...contenuFicheAide(r.saisie),
          'statut': ficheAideProposee,
          'auteurId': ficheAideRedigeeAuteurId,
          'auteurNom': ficheAideRedigeeAuteurNom,
          if (ficheAideRedigeeValideeParLaDirection(r.numero)) ...ficheAideValidationLivree,
        }
  ];
}

/// LA MIGRATION NON DESTRUCTIVE de la validation livrée : sur un poste déjà chargé, les fiches livrées « proposées » des huit questions validées par la Direction PASSENT à « validée ». Rend, par
/// identifiant, le patch à écrire ([ficheAideValidationLivree]). Une fiche n'est touchée que si elle est EXACTEMENT celle que la Direction a relue : identifiant livré, auteur = la rédaction
/// livrée, statut `proposee`, jamais modifiée, contenu identique au texte livré. Une fiche archivée, déjà validée, modifiée, ou une révision (qui porte `remplace`) n'est jamais touchée.
/// Idempotent : rejoué, il ne rend rien.
Map<String, Map<String, Object?>> fichesAideRedigeesAValider({required Iterable<Map<String, Object?>> existantes}) {
  String forme(Map<String, Object?> c) => [for (final k in ficheAideChampsContenu) '$k=${c[k]}'].join(' ¦ ');
  final patchs = <String, Map<String, Object?>>{};
  for (final f in existantes) {
    final r = fichesAideRedigees.where((x) => x.id == '${f['id']}').firstOrNull;
    if (r == null || !ficheAideRedigeeValideeParLaDirection(r.numero)) continue;
    if (f['statut'] != ficheAideProposee || '${f['auteurId']}' != ficheAideRedigeeAuteurId) continue;
    if (f.containsKey('modifieLe') || '${f['remplace'] ?? ''}'.isNotEmpty) continue;
    if (forme(contenuFicheAide(f)) != forme(contenuFicheAide(r.saisie))) continue;
    patchs[r.id] = {...ficheAideValidationLivree};
  }
  return patchs;
}
