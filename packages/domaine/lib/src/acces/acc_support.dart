/// Aide, contact éditeur et plan du site (SUP / AUTH) — règles de `prototype_html/assets/js/modules/support.js` et de l'écran `plan-du-site`, rejouées
/// sur les vecteurs de la maquette (`vecteurs-acces.js`). Le contenu documentaire (résumés de module, questions fréquentes, coordonnées) est EXTRAIT du
/// code de la maquette, mot pour mot : ce sont des textes qu'un agent lit, pas des données qu'on invente.
library;

import 'dart:convert';

import '../documents/doc_regles.dart';
import '../impression/identite.dart';
import '../navigation/manifeste.dart';
import '../parametres/listes_reference.dart' show ListesReference;
import '../numerotation/numerotation.dart';

/// LA GRAINE de l'identité de l'ÉDITEUR du logiciel, semée dans les réglages `support.*` (`definitions.dart`) : les seules à écrire ces coordonnées ; l'écran lit le réglage en vigueur,
/// jamais ces constantes. Ce sont des DONNÉES DE LIVRAISON remises par l'éditeur (Direction, 24/11/2026), pas des données de la clinique : le réglage est daté, réservé au geste
/// `reglage_editeur` (administrateur d'origine) et synchronisé du poste vers le relais. Les HORAIRES ne sont pas donnés : la graine est vide et la ligne est ABSENTE de l'écran
/// (jamais « Non renseigné »). DÉCISION DE LA DIRECTION (24/11/2026, « saisir à l'installation », pas dans le dépôt public) : TOUTES ces graines sont VIDES, le nom, la fonction, les courriels et le
/// téléphone se saisissent à l'installation (étape « Coordonnées de l'éditeur du logiciel » de l'assistant, ou l'écran `cfg-systeme`).
const String accEditeurAuteurSemence = '';
const String accEditeurFonctionSemence = '';
const String accEditeurEmailsSemence = '';
const String accEditeurTelephoneSemence = '';
const String accEditeurHorairesSemence = '';
const String accEditeurVersionSemence = 'Prototype v1.0 — août 2026';

/// Ce que « Contactez l'éditeur » et « Aide & À propos » disent tant que rien n'est saisi (jamais « Non renseigné »).
const String accEditeurAttendu = 'Les coordonnées de l’éditeur seront saisies à l’installation';

/// Coordonnées de l'éditeur : des RÉGLAGES datés (famille `support`), lus par [ListesReference], jamais des littéraux de l'écran. Une coordonnée vide reste VIDE (chaîne ou liste vide) : l'écran
/// l'omet ou dit [accEditeurAttendu] ; on n'écrit pas à une adresse qui n'existe pas, voir [accEditeurAdresseMessage].
Map<String, Object> get accEditeur => {
      'auteur': ListesReference.texte('support.editeurAuteur').trim(),
      'fonction': ListesReference.texte('support.editeurFonction').trim(),
      'emails': ListesReference.decouper(ListesReference.texte('support.editeurEmails')),
      'telephone': ListesReference.texte('support.editeurTelephone').trim(),
      'horaires': ListesReference.texte('support.editeurHoraires').trim(),
      'version': ListesReference.texte('support.versionAffichee'),
    };

/// Les adresses de l'éditeur à l'écran : la liste jointe (vide quand aucune n'est saisie).
String get accEditeurAdressesAffichees => (accEditeur['emails'] as List).join('   ·   ');

/// Les coordonnées de l'éditeur sont-elles saisies ? Le nom ET un moyen de contact (un courriel ou un téléphone) : c'est la condition qui TERMINE l'étape de l'assistant de première installation.
bool get accEditeurRenseigne {
  final e = accEditeur;
  return '${e['auteur']}'.isNotEmpty && ((e['emails'] as List).isNotEmpty || '${e['telephone']}'.isNotEmpty);
}

/// RIEN n'est saisi (ni nom, ni fonction, ni courriel, ni téléphone, ni horaires) : les écrans disent [accEditeurAttendu] au lieu d'une fiche vide.
bool get accEditeurVide {
  final e = accEditeur;
  return '${e['auteur']}'.isEmpty && '${e['fonction']}'.isEmpty && accEditeurLignes.isEmpty;
}

/// Les lignes de coordonnées de l'éditeur à afficher (icône : `mail`, `phone`, `clock`) : toute coordonnée vide ou horaire absent ne donne AUCUNE ligne. Une source unique pour « Contactez l'éditeur »
/// et pour « Aide & À propos ».
List<({String icone, String texte})> get accEditeurLignes {
  final e = accEditeur;
  final m = accEditeurAdressesAffichees;
  final t = '${e['telephone']}';
  final h = '${e['horaires']}';
  return [
    if (m.isNotEmpty) (icone: 'mail', texte: m),
    if (t.isNotEmpty) (icone: 'phone', texte: t),
    if (h.isNotEmpty) (icone: 'clock', texte: h),
  ];
}

/// L'adresse qui reçoit le message d'aide, ou `null` quand aucune n'est renseignée (l'envoi est alors refusé en le disant).
String? get accEditeurAdresseMessage {
  final l = accEditeur['emails'] as List;
  return l.isEmpty ? null : '${l.first}';
}

/// Graines (VIDES) des coordonnées complémentaires : l'éditeur associé et la maîtrise d'œuvre (Direction, 25/11/2026, image 184). Le dépôt public n'en contient rien : les valeurs
/// arrivent par la GRAINE DE L'INSTALLATION ([accFichierGraineEditeur]), écrite à la construction de l'installateur depuis un fichier privé hors dépôt.
const String accEditeurAdditionnelSemence = '';
const String accMaitriseOeuvreNomSemence = '';
const String accMaitriseOeuvreDescriptionSemence = '';
const String accMaitriseOeuvreProjetSemence = '';

/// L'éditeur associé (« avec ») : un nom, vide tant que rien n'est saisi (aucune ligne à l'écran).
String get accEditeurAdditionnel => ListesReference.texte('support.editeurAdditionnel').trim();

/// La maîtrise d'œuvre : nom, description, projet ; chaque champ vide reste vide (aucune ligne à l'écran).
({String nom, String description, String projet}) get accMaitriseOeuvre => (
      nom: ListesReference.texte('support.maitriseOeuvreNom').trim(),
      description: ListesReference.texte('support.maitriseOeuvreDescription').trim(),
      projet: ListesReference.texte('support.maitriseOeuvreProjet').trim(),
    );

/// LA GRAINE DE L'INSTALLATION des coordonnées de l'éditeur (Direction, 25/11/2026) : un fichier posé par l'installateur à côté de l'exécutable, construit par `build_windows.bat` à
/// partir du fichier PRIVÉ `%USERPROFILE%\.sigh-cbg\couverture.json` (jamais dans le dépôt). Le poste le lit au premier démarrage de la mère et en fait des RÉGLAGES DATÉS, modifiables.
const String accFichierGraineEditeur = 'donnees-editeur.json';

/// Le motif des versions écrites depuis la graine (la source dite au registre des paramètres).
const String accMotifGraineEditeur = 'Graine de l’installation';

/// Les réglages `support.*` tirés de la graine [j] (structure du fichier privé : `editeur` {nom, fonction, telephones, courriels}, `editeurAdditionnel` {nom},
/// `maitriseOeuvre` {nom, description, projet}). Une valeur absente ou vide ne donne AUCUN réglage ; les listes se joignent (courriels « ; », téléphones « / »).
Map<String, String> accReglagesDepuisGraineEditeur(Object? j) {
  Map<String, Object?> bloc(String k) => j is Map && j[k] is Map ? Map<String, Object?>.from(j[k] as Map) : const {};
  String texte(Object? v) => v is String ? v.trim() : '';
  String liste(Object? v, String sep) => v is List ? v.map(texte).where((x) => x.isNotEmpty).join(sep) : texte(v);
  final e = bloc('editeur');
  final a = bloc('editeurAdditionnel');
  final mo = bloc('maitriseOeuvre');
  final r = <String, String>{
    'support.editeurAuteur': texte(e['nom']),
    'support.editeurFonction': texte(e['fonction']),
    'support.editeurEmails': liste(e['courriels'], '; '),
    'support.editeurTelephone': liste(e['telephones'], ' / '),
    'support.editeurAdditionnel': texte(a['nom']),
    'support.maitriseOeuvreNom': texte(mo['nom']),
    'support.maitriseOeuvreDescription': texte(mo['description']),
    'support.maitriseOeuvreProjet': texte(mo['projet']),
  };
  r.removeWhere((_, v) => v.isEmpty);
  return r;
}

/// L'ADRESSE DU RELAIS PROPOSÉE PAR LA GRAINE (Direction, 25/11/2026 : le relais est sur l'hébergement de la clinique ; son adresse n'est écrite nulle part dans le dépôt).
/// La clé `relais` de la graine (une adresse https complète, écrite à la construction depuis le fichier privé) devient la valeur PAR DÉFAUT du champ « Adresse du relais web »
/// de « Activer la mère », telle qu'on la tape : le nom d'hôte (et son port), sans « https:// » ni barre finale. `null` : clé absente, vide ou adresse qui n'est pas en https://
/// avec un hôte seul (jamais une adresse douteuse proposée).
String? accRelaisDepuisGraine(Object? j) {
  final v = j is Map && j['relais'] is String ? (j['relais'] as String).trim() : '';
  final m = RegExp(r'^https://([^\s/:?#]+(:\d{1,5})?)/*$', caseSensitive: false).firstMatch(v);
  return m?.group(1);
}

/// Ce que fait chaque module, en une phrase (`RESUMES`).
const Map<String, String> accResumesModules = {
  'DASH': 'Un tableau de bord par profil : indicateurs, alertes et accès rapides propres au poste de travail.',
  'PIL': 'La lecture transversale de l’activité : synthèse de la Direction, statistiques et tableau croisé dynamique.',
  'M1': 'Dossier patient unique : identité, antécédents, allergies, documents numérisés et historique complet.',
  'M2': 'Agenda, rendez-vous, consultations, ordonnances et soins à domicile, en remplacement des registres papier.',
  'M3': 'Admissions, plan des lits, feuilles de température et de soins, sorties avec les signatures exigées.',
  'M4': 'Suivi de grossesse, accouchements, registres officiels des naissances et des décès.',
  'M5': 'Demandes d’analyses, saisie des résultats, réactifs et banque de sang, du prélèvement au compte rendu.',
  'M6': 'Pharmacie et magasin : produits, lots, péremptions FEFO, mouvements, inventaires et dispensation.',
  'M7': 'Expression des besoins, commandes validées par la Direction, livraisons, réceptions et factures fournisseurs.',
  'M8': 'Facturation, encaissements, reliquats et état de caisse journalier.',
  'M9': 'Compagnies partenaires, cartes d’assurés, prises en charge, factures mensuelles et créances.',
  'MECEF': 'Facture normalisée : structure fiscale, transmission, avoirs et journal des transactions certifiées.',
  'M12': 'Comptabilité SYSCOHADA : plan comptable, journaux, écritures équilibrées, balance et états financiers.',
  'M10': 'Personnel, contrats, planning des gardes, présences, congés, évaluations et primes.',
  'M11': 'Calcul de la paie, bulletins, cotisations CNSS / ITS / VPS et validation par la Direction.',
  'M13': 'Courriers, réunions, plan annuel de travail, notes de service et interventions de l’ambulance.',
  'GED': 'Bibliothèque documentaire, circuit de validation et archivage avec durée de conservation.',
  'RAP': 'Bibliothèque des états officiels, générateur de rapports et historique des éditions.',
  'M14': 'Utilisateurs, rôles et permissions, sessions actives, journal d’audit et sauvegardes.',
  'CFG': 'Organigramme, papier à en-tête, référentiel tarifaire, règles métier et paramètres fiscaux.',
};

/// Résumé d'un module ; « Module du système. » quand la maquette n'en a pas.
String accResumeModule(String code) => accResumesModules[code] ?? 'Module du système.';

/// Une question fréquente. `r` porte les balises de la maquette (`<code>`, `<strong>`, `<em>`), que l'écran rend en texte enrichi.
class AccQuestion {
  const AccQuestion(this.q, this.r);
  final String q;
  final String r;
}

/// Les questions fréquentes. Une liste CALCULÉE et non constante : la réponse sur le numéro de dossier cite le sigle de la clinique en vigueur.
List<AccQuestion> get accFaq => [
  AccQuestion('Comment est attribué le numéro de dossier d’un patient ?',
      'Automatiquement, au format <code>${IdentiteClinique.sigle}/[n° d’ordre]/[année]</code> — par exemple <code>${IdentiteClinique.sigle}/530/25</code>. Le champ est verrouillé à la saisie : il ne peut être ni choisi ni modifié après création. C’est cette unicité qui permet de retrouver un dossier partout dans l’application.'),
  AccQuestion('Pourquoi le prix de vente d’un médicament est-il égal à son prix d’achat ?',
      'C’est la règle arrêtée par la clinique : les médicaments sont facturés au prix d’achat, sans marge. Toute exception doit être validée par la Direction et reste tracée. Le référentiel tarifaire signale immédiatement une ligne dont le prix de vente s’écarterait du prix d’achat.'),
  AccQuestion('Un patient présente une carte d’assurance expirée : que fait le système ?',
      'La prise en charge n’est pas appliquée et la facturation devient intégrale au patient. L’écran de facturation affiche un bandeau rouge rappelant la date d’expiration ; il suffit de mettre à jour la validité dans le dossier du patient pour rétablir la couverture.'),
  AccQuestion('Pourquoi une sortie de stock est-elle refusée ?',
      'Parce que la quantité demandée dépasse le stock disponible : le stock ne peut jamais devenir négatif. Vérifier l’état réel du rayon, puis régulariser par un inventaire ou une réception.'),
  AccQuestion('Comment obtenir un document en PDF ?',
      'Chaque état dispose d’un bouton <strong>Imprimer</strong> qui ouvre l’aperçu au papier à en-tête de la clinique, puis la boîte d’impression du navigateur. Y choisir la destination <strong>« Enregistrer au format PDF »</strong>. Le catalogue complet se trouve dans <em>Rapports & Impression → Bibliothèque des états</em>.'),
  AccQuestion('J’ai supprimé un enregistrement par erreur : est-il perdu ?',
      'Non. La suppression physique n’existe pas : l’enregistrement est <strong>archivé</strong>. Il reste consultable dans l’onglet « Archivés » de son écran et peut être restauré. Juste après l’opération, le message de confirmation propose d’ailleurs « Annuler ».'),
  AccQuestion('Pourquoi certains écrans ne proposent-ils pas de modification ?',
      'Parce qu’ils affichent un <strong>état calculé</strong> ou une <strong>preuve</strong> : grand livre, balance, état de caisse, alertes de stock, journal d’audit, journal MECeF. Les modifier reviendrait à falsifier un résultat. Chacun de ces écrans indique où corriger la donnée d’origine.'),
  AccQuestion('Qui a accès à quoi ?',
      'Le périmètre dépend du profil de connexion : le médical est réservé aux soignants habilités, le financier et les ressources humaines aux profils comptables et RH. Le menu lui-même est filtré : un écran interdit n’apparaît pas. Toute action reste journalisée avec son auteur.'),
  AccQuestion('Mes saisies disparaissent après un rechargement de la page.',
      'C’est le comportement du prototype ouvert par double-clic : le navigateur refuse alors l’accès au stockage local et les données ne vivent qu’en mémoire. Servir le dossier (<code>npx serve .</code>) pour les conserver. La version définitive s’appuiera sur une base PostgreSQL installée sur le serveur.'),
];

/// Les balises d'une réponse retirées : ce que l'agent LIT (et ce que les vecteurs de la maquette mesurent par `textContent`).
String accTexteSansBalises(String s) => s.replaceAll(RegExp(r'<[^>]+>'), '').replaceAll('&amp;', '&');

/// Une ligne de la rubrique « Modules du logiciel » et de la liste des modules de l'anomalie : le module d'une rangée du manifeste.
class AccModuleManifeste {
  const AccModuleManifeste(this.domaine, this.code, this.label, this.icone, this.ecrans);
  final String domaine;
  final String code;
  final String label;
  final String? icone;
  final List<EcranNav> ecrans;
}

/// L'écran tel que la RANGÉE le nomme : les rangées alias donnent à un écran un intitulé qui leur est propre (E1083), le plan du site l'affiche.
EcranNav _sousLibelle(EcranNav e, String? libelle) => libelle == null
    ? e
    : EcranNav(
        id: e.id,
        label: libelle,
        icone: e.icone,
        module: e.module,
        moduleLabel: e.moduleLabel,
        domaine: e.domaine,
        hub: e.hub,
        standalone: e.standalone,
        roles: e.roles,
        universel: e.universel,
        servant: e.servant);

/// Les rangées du manifeste dans l'ordre des domaines (`N.NAV`), chacune avec ses écrans. Ni les hubs ni les pages d'accès n'y figurent : ce sont les
/// écrans fonctionnels que la maquette compte.
List<AccModuleManifeste> accModules(Manifeste m) {
  final out = <AccModuleManifeste>[];
  for (final d in m.domaines) {
    for (final r in m.rangees.where((r) => r.domaine == d.nom)) {
      out.add(AccModuleManifeste(d.nom, r.code, r.label, r.icone, [
        for (final id in r.ecrans)
          if (m.ecran(id) != null) _sousLibelle(m.ecran(id)!, r.libellesEcrans[id])
      ]));
    }
  }
  return out;
}

/// Les quatre chiffres de l'aide : modules, écrans, règles de gestion (14, fixe), profils.
({int modules, int ecrans, int regles, int profils}) accChiffresAide(Manifeste m, int profils) {
  final mods = accModules(m);
  return (modules: mods.length, ecrans: mods.fold(0, (n, x) => n + x.ecrans.length), regles: 14, profils: profils);
}

/// Les options de l'anomalie « Module concerné » : « CODE — libellé » de chaque rangée, puis « Autre / je ne sais pas ». Un code peut revenir (M2 sur
/// trois rangées) : la maquette ne dédoublonne pas, le poste non plus.
List<({String code, String libelle})> accOptionsModules(Manifeste m) => [
      for (final x in accModules(m)) (code: x.code, libelle: '${x.code} — ${x.label}'),
      (code: 'AUTRE', libelle: 'AUTRE — Autre / je ne sais pas'),
    ];

// ----------------------------------------------------------------------------------------------------------------------------------------------
// Contact éditeur
// ----------------------------------------------------------------------------------------------------------------------------------------------

/// Les contrôles de la maquette — le refus se nomme.
String? accControlerMessage(String objet, String message) =>
    objet.trim().isEmpty || message.trim().isEmpty ? 'Renseigner l’objet et le message.' : null;
String? accControlerAnomalie(String? module, String description) =>
    module == null || module.isEmpty || description.trim().isEmpty ? 'Indiquer le module et décrire le problème.' : null;

/// La référence suivante d'une demande : `SUP-AAAA-NNNN`. La maquette compte avec un compteur de PAGE (`C.nextRef`) qui repart de 1 à chaque
/// chargement et écrit « 2026 » en dur ; le poste prend le plus grand numéro DÉJÀ ÉCRIT + 1, de l'année courante (écart consigné).
String accReferenceSupport(int annee, Iterable<Object?> existantes) => numeroSuivant('acces.support', date: annee, annee: annee, existants: existantes);

/// La demande « message » : les champs que la maquette écrit (hors référence, date, auteur et état, posés par l'appelant).
Map<String, Object?> accDemandeMessage(String objet, String message, {bool courriel = false}) => {
      'courriel': courriel ? 'demande' : 'non',
      'type': 'message',
      'objet': objet,
      'description': message,
      'module': null,
      'etapes': null,
      'capture': null,
    };

/// La demande « anomalie ». `captureDonnees` est l'image elle-même, conservée avec la fiche et jamais jointe au courriel
/// (la maquette l'écrit depuis le 20/10/2026). Le poste n'embarque pas de sélecteur de fichier : il la laisse à null.
Map<String, Object?> accDemandeAnomalie(String module, String description, String? etapes, String? capture,
        {String? captureDonnees, bool courriel = false}) => {
      'courriel': courriel ? 'demande' : 'non',
      'type': 'anomalie',
      'objet': 'Anomalie — $module',
      'module': module,
      'description': description,
      'etapes': etapes,
      'capture': capture,
      'captureDonnees': captureDonnees,
    };

/// Le toast d'une demande ENREGISTRÉE sans courriel : il ne promet jamais un envoi qui n'a pas eu lieu (la messagerie peut ne pas être configurée).
String accToastDemande(String type) => type == 'anomalie' ? 'Anomalie enregistrée dans le logiciel.' : 'Message enregistré dans le logiciel.';
String accDetailDemande(String reference) => 'Référence $reference. Aucun courriel n’a été envoyé à l’éditeur.';

/// Les toasts quand un courriel a été demandé : parti, ou non parti (la demande reste enregistrée dans tous les cas).
String accToastCourrielParti(String type) => type == 'anomalie' ? 'Anomalie envoyée par courriel à l’éditeur.' : 'Message envoyé par courriel à l’éditeur.';
String accDetailCourrielParti(String reference) => 'Référence $reference.';
const String accToastCourrielNonParti = 'Demande enregistrée, mais le courriel n’est pas parti.';

/// Ce que dit l'écran quand la messagerie n'est pas configurée : une phrase, et où la régler.
const String accNoteSansMessagerie =
    'Cette demande sera seulement enregistrée dans le logiciel : aucun courriel n’est envoyé, la messagerie n’étant pas configurée (Paramètres système, Messagerie).';
const String accNoteMessagerieNonTestee =
    'La messagerie n’a pas été testée avec succès : faire un test d’envoi dans Paramètres système, Messagerie, avant de compter sur le courriel.';

// ----------------------------------------------------------------------------------------------------------------------------------------------
// Contact éditeur PAR LE RELAIS (décision de l'utilisateur du 11/12/2026)
// ----------------------------------------------------------------------------------------------------------------------------------------------
//
// La demande part du poste vers la mère (canal local chiffré, ou boîte chiffrée du relais pour un fileul), puis de la mère au relais (`POST /mere/contact-editeur`,
// secret de la mère + signature du corps, comme les SMS). Le relais la transmet par courriel avec SA messagerie, à l'adresse de SON `.env` (`RELAIS_CONTACT_EDITEUR`) :
// le poste ne choisit jamais le destinataire et l'adresse n'est écrite dans aucun fichier du dépôt. Le relais ne garde rien du contenu (journal : identifiant, taille).

/// Taille maximale de la pièce jointe d'une demande : 2 Mio, PROPOSITION À VALIDER. Elle tient dans une enveloppe du relais (4 Mio, base64 compris) ; le relais a la même
/// borne (`RELAIS_CONTACT_PIECE_OCTETS_MAX`).
const int accContactPieceOctetsMax = 2 * 1024 * 1024;

/// Les formats admis pour la pièce jointe : ceux des courriers numérisés (PDF, JPEG, PNG), reconnus sur les OCTETS.
List<DocFormat> get accContactFormats => [for (final f in docFormats) if (f.familles.contains(docFamilleCourrier)) f];

/// Contrôle d'une pièce jointe AVANT de l'accepter : non vide, format reconnu sur les octets et admis, extension cohérente, taille. Rend le refus nommé, ou `null`.
DocErreur? accControlerPieceJointe(List<int> octets, String nom) {
  if (octets.isEmpty) return const DocErreur('PIECE_VIDE', 'Le fichier choisi est vide.', 'Choisir un autre fichier.');
  final f = docFormatDesOctets(octets);
  final admis = accContactFormats.map((x) => x.libelle).join(', ');
  if (f == null || !accContactFormats.contains(f)) {
    return DocErreur('PIECE_FORMAT_REFUSE', 'Format non admis pour une pièce jointe : seuls $admis sont acceptés.', 'Enregistrer la capture en PNG ou JPEG, ou le document en PDF.');
  }
  final ext = docExtensionDe(nom);
  if (ext.isNotEmpty && !f.extensions.contains(ext)) {
    return DocErreur('PIECE_EXTENSION_INCOHERENTE', 'Le nom du fichier dit « .$ext » mais son contenu est un ${f.libelle}.', 'Renommer le fichier avec la bonne extension.');
  }
  if (octets.length > accContactPieceOctetsMax) {
    return DocErreur('PIECE_TROP_LOURDE', 'Le fichier pèse ${docPoids(octets.length)} ; une pièce jointe ne doit pas dépasser ${docPoids(accContactPieceOctetsMax)} (valeur proposée, à valider).',
        'Réduire la capture (zone utile seulement) ou choisir un fichier plus léger.');
  }
  return null;
}

/// Le type MIME d'une pièce, lu sur les octets (jamais sur le nom).
String? accMimePiece(List<int> octets) => docFormatDesOctets(octets)?.mime;

/// Bornes de longueur des champs de la demande (caractères), reprises par le schéma FERMÉ du relais.
const Map<String, int> accContactLongueursMax = {
  'id': 64,
  'reference': 32,
  'type': 16,
  'objet': 200,
  'description': 10000,
  'etapes': 5000,
  'module': 60,
  'auteur': 120,
  'clinique': 200,
  'logiciel': 60,
  'version': 40,
  'poste': 80,
  'date': 10,
};

/// LA CHARGE d'une demande de contact (schéma fermé, le même que celui du relais). [piece] : `{nom, mime, b64}` ou `null`.
Map<String, Object?> accChargeContact({
  required String id,
  required String reference,
  required String type,
  required String objet,
  required String description,
  String? etapes,
  String? module,
  required String auteur,
  required String clinique,
  required String logiciel,
  required String version,
  required String poste,
  required String date,
  Map<String, Object?>? piece,
}) =>
    {
      'id': id,
      'reference': reference,
      'type': type,
      'objet': objet,
      'description': description,
      'etapes': etapes,
      'module': module,
      'auteur': auteur,
      'clinique': clinique,
      'logiciel': logiciel,
      'version': version,
      'poste': poste,
      'date': date,
      'piece': piece,
    };

/// Contrôle de FORME d'une charge reçue (la mère la rejoue avant de la remettre au relais) : clés exactes, textes bornés, pièce bien formée. Rend le motif du refus, ou `null`.
String? accControlerChargeContact(Object? c) {
  if (c is! Map) return 'La demande n’est pas un objet.';
  const cles = {...accContactCles};
  if (c.keys.toSet().difference(cles).isNotEmpty || cles.difference(c.keys.toSet()).isNotEmpty) return 'La demande ne porte pas exactement les champs attendus.';
  for (final e in accContactLongueursMax.entries) {
    final v = c[e.key];
    final facultatif = e.key == 'etapes' || e.key == 'module';
    if (v == null && facultatif) continue;
    if (v is! String || (!facultatif && v.trim().isEmpty && e.key != 'auteur') || v.length > e.value) return 'Champ « ${e.key} » absent, vide ou trop long.';
  }
  if (!RegExp(r'^[A-Za-z0-9_-]{8,64}$').hasMatch('${c['id']}')) return 'Identifiant de demande illisible.';
  if (c['type'] != 'message' && c['type'] != 'anomalie') return 'Nature de demande inconnue.';
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch('${c['date']}')) return 'Date illisible.';
  final p = c['piece'];
  if (p == null) return null;
  if (p is! Map || p.keys.toSet().difference({'nom', 'mime', 'b64'}).isNotEmpty || p['nom'] is! String || p['mime'] is! String || p['b64'] is! String) return 'Pièce jointe mal formée.';
  if ((p['nom'] as String).isEmpty || (p['nom'] as String).length > 200) return 'Nom de la pièce jointe absent ou trop long.';
  if (!accContactFormats.any((f) => f.mime == p['mime'])) return 'Format de pièce jointe non admis.';
  List<int> octets;
  try {
    octets = base64.decode(p['b64'] as String);
  } catch (_) {
    return 'Pièce jointe illisible.';
  }
  final refus = accControlerPieceJointe(octets, p['nom'] as String);
  if (refus != null) return refus.motif;
  if (accMimePiece(octets) != p['mime']) return 'Le type déclaré de la pièce jointe ne correspond pas à son contenu.';
  return null;
}

/// Les clés de la charge, dans l'ordre.
const List<String> accContactCles = ['id', 'reference', 'type', 'objet', 'description', 'etapes', 'module', 'auteur', 'clinique', 'logiciel', 'version', 'poste', 'date', 'piece'];

/// Ce que l'écran dit de l'envoi d'une demande à l'éditeur, selon l'état de sa file : envoyée, en attente, refusée.
const String accTransmissionEnvoyee = 'Envoyée';
const String accTransmissionEnAttente = 'En attente';
const String accTransmissionRefusee = 'Refusée';
String accToastContactEnvoye(String type) => type == 'anomalie' ? 'Anomalie envoyée à l’éditeur.' : 'Message envoyé à l’éditeur.';
const String accToastContactEnAttente = 'Demande enregistrée, en attente d’envoi à l’éditeur.';
const String accToastContactRefuse = 'Demande enregistrée, mais refusée à l’envoi.';
const String accNoteContactRelais =
    'Les demandes envoyées depuis cet écran sont enregistrées et journalisées comme toute autre opération. Elles partent à l’éditeur par la messagerie du relais de la clinique ; hors ligne, elles attendent sur ce poste et partent au retour du réseau.';

/// Un refus du transport est-il DÉFINITIF (la demande ne repartira pas telle quelle) ou passager (réseau, relais, messagerie : on réessaie) ? Les statuts 4xx sont définitifs, sauf
/// l'attente nommée (408, 409 réglage manquant, 423 poste suspendu, 425, 429 trop de demandes).
bool accRefusContactDefinitif(int statut) => statut >= 400 && statut < 500 && !const {408, 409, 423, 425, 429}.contains(statut);

// ----------------------------------------------------------------------------------------------------------------------------------------------
// À propos
// ----------------------------------------------------------------------------------------------------------------------------------------------

/// La date de construction lisible (`AAAA-MM-JJ` posé par `build_windows.bat`) ; vide : construction de développement, et l'écran le DIT.
String accDateConstructionLisible(String iso) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(iso.trim());
  return m == null ? 'Construction de développement (date non inscrite)' : '${m.group(3)}/${m.group(2)}/${m.group(1)}';
}

/// Les NOUVEAUTÉS PRINCIPALES de la version, de la plus récente à la plus ancienne, telles que les décisions consignées (`docs/prd/DECISIONS-2026-11-21.md`, décembre) les
/// décrivent. Aucun nom de clinique ; aucune date écrite ici (la date est celle de la construction, dite à la ligne « Construction »).
const List<String> accNouveautes = [
  'Contact de l’éditeur par le relais : pièce jointe (PDF, JPEG, PNG), file d’attente hors ligne, état envoyée, en attente ou refusée.',
  'Rapport d’activité par secteur, coût à l’activité filtré et exporté, indicateurs ajoutés à dix-neuf écrans.',
  'Canal chiffré entre la mère et les postes sur le réseau local ; numéros de registre hors ligne par plages de secours.',
  'Avenant automatique à la facture mensuelle d’un assureur déjà émise ; cartes à vérifier par l’assurance.',
  'Bibliothèque documentaire (Word et Excel admis), pièces du dossier des agents, documents comptables numérisés.',
];

/// La licence du logiciel : aucune n'est écrite dans le dépôt ; l'écran le dit (à valider avec l'éditeur).
const String accLicenceLogiciel = 'Licence d’utilisation : selon le contrat entre l’éditeur et l’établissement (à valider).';
const String accLicencesComposants = 'Composants tiers sous licences libres (Flutter, Dart, polices SIL OFL) : liste complète par « Voir les licences ».';

// ----------------------------------------------------------------------------------------------------------------------------------------------
// Plan du site
// ----------------------------------------------------------------------------------------------------------------------------------------------

class AccPlanModule {
  const AccPlanModule(this.label, this.code, this.icone, this.ecrans);
  final String label;
  final String code;
  final String? icone;
  final List<EcranNav> ecrans;
}

class AccPlanSection {
  const AccPlanSection(this.domaine, this.icone, this.modules);
  final String domaine;
  final String? icone;
  final List<AccPlanModule> modules;
}

class AccPlan {
  const AccPlan(this.sections, this.systeme, this.totalEcrans);
  final List<AccPlanSection> sections;

  /// « Accès et pages système » : les pages hors navigation.
  final List<EcranNav> systeme;
  final int totalEcrans;
  String get pied => '$totalEcrans écrans métier recensés au manifeste, plus ${systeme.length} pages d’accès et système.';
}

/// L'inventaire COMPLET des écrans — non filtré par les droits, comme la maquette. Les « pages d'accès et système » sont les entrées hors ruban du
/// manifeste (`N.STANDALONE`), dans l'ordre où le manifeste les déclare.
AccPlan accPlanDuSite(Manifeste m, List<EcranNav> systeme) {
  final mods = accModules(m);
  final sections = [
    for (final d in m.domaines)
      if (mods.any((x) => x.domaine == d.nom))
        AccPlanSection(d.nom, d.icone, [for (final x in mods.where((x) => x.domaine == d.nom)) AccPlanModule(x.label, x.code, x.icone, x.ecrans)]),
  ];
  return AccPlan(sections, systeme, mods.fold(0, (n, x) => n + x.ecrans.length));
}

/// Les pages hors navigation (`N.STANDALONE`) : les écrans autonomes du manifeste, plus les deux écrans d'aide (module SUP, hors ruban, atteints par le
/// menu profil). Dans l'ordre du manifeste.
List<EcranNav> accEcransSysteme(Manifeste m) =>
    [for (final e in m.tousLesEcrans) if (e.standalone || e.module == 'SUP') e];

/// Les écrans servis SANS COQUE par le poste : sans barre, sans ruban, sans page standard. Les écrans d'accès, les pages d'erreur, le plan du site et la
/// page publique d'enquête. Les autres écrans « autonomes » du manifeste (pages de saisie, pages-renvoi) gardent la coque : elles sont atteintes depuis
/// un registre, avec les droits de ce registre.
const Set<String> accEcransPleinEcran = {
  'index',
  'auth-forgot',
  'auth-reset',
  'auth-2fa',
  'auth-lock',
  'error-404',
  'error-403',
  'plan-du-site',
  'enquete-publique',
  // Écrans de la CIBLE uniquement (PRD-POSTE-premiere-installation) : première installation, rejoindre une clinique, récupération administrateur.
  'ins-premiere',
  'ins-rejoindre',
  'auth-secours',
};

/// Les pages PUBLIQUES : elles ne reçoivent ni session, ni navigation, ni manifeste. Une page d'enquête qui afficherait la coquille de l'application serait
/// une porte — on la tend à des inconnus.
const Set<String> accEcransPublics = {'enquete-publique'};
