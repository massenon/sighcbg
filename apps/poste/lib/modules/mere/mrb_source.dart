import 'package:sigh_domaine/sigh_domaine.dart';

import '../../mere/client_mere.dart';

/// SOURCE DES ÉCRANS DE LA CONSOLE MÈRE, LOT (b). Les écrans n'appellent jamais le réseau : ils lisent cette interface, injectable, comme
/// `ClientMere` pour la console et `SourceEtatSync` pour la pastille. Elle ne porte que ce que le moteur de la mère (`packages/sync_dart`)
/// expose réellement ; tout le reste a une implémentation par défaut qui dit « non disponible » (lecture : `null`, geste : [MrbIndisponible]).
/// Une capacité qui apparaît dans le moteur se branche ici, sans toucher aux écrans.

/// Refus nommé d'un geste que le service de la mère ne propose pas (encore). Le motif est affiché tel quel.
class MrbIndisponible implements Exception {
  MrbIndisponible(this.motif);
  final String motif;
  @override
  String toString() => motif;
}

class MrbControle {
  const MrbControle({required this.nom, required this.etat, required this.detail, this.valeur});
  final String nom;

  /// `ok`, `attention`, `alerte` ou `inconnu` : « inconnu » ne rassure jamais.
  final String etat;
  final String detail;

  /// La mesure brute quand le moteur la donne (horodatage de la dernière sauvegarde, retard en opérations…).
  final Object? valeur;
}

class MrbSante {
  const MrbSante({required this.etat, required this.depot, required this.controles});
  final String etat;
  final String depot;
  final List<MrbControle> controles;

  MrbControle? controle(String nom) {
    for (final c in controles) {
      if (c.nom == nom) return c;
    }
    return null;
  }
}

class MrbAppareil {
  const MrbAppareil({required this.uuid, required this.etiquette, required this.role, required this.etat});
  final String uuid;
  final String etiquette;
  final String role;
  final String etat;
  String get nom => etiquette.isEmpty ? uuid : etiquette;
}

/// `GET /admin/etat` : uniquement les champs que le moteur renvoie. `nbOperations`, `repN` et `depot` peuvent manquer (ancienne mère) : `null`.
class MrbEtat {
  const MrbEtat({
    required this.epoch,
    required this.seqMax,
    required this.repSeq,
    required this.reinitOuverte,
    required this.alertes,
    required this.bloques,
    required this.derives,
    required this.appareils,
    this.nbOperations,
    this.repN,
    this.depot,
    this.restauration,
  });
  final int epoch;
  final int seqMax;
  final int repSeq;
  final int? nbOperations;
  final int? repN;
  final String? depot;
  final String? restauration;
  final bool reinitOuverte;
  final List<Map<String, Object?>> alertes;
  final List<String> bloques;
  final List<String> derives;
  final List<MrbAppareil> appareils;

  /// Opérations de la mère pas encore répliquées (chiffrées) vers le relais.
  int get retardRelais => seqMax - repSeq;

  MrbAppareil? appareil(String uuid) {
    for (final a in appareils) {
      if (a.uuid == uuid) return a;
    }
    return null;
  }
}

class MrbSauvegarde {
  const MrbSauvegarde({required this.date, required this.nature, this.tailleOctets, this.verification});
  final DateTime date;
  final String nature;
  final int? tailleOctets;

  /// `null` : jamais vérifiée, ou le service ne le dit pas.
  final String? verification;
}

class MrbEchangeRelais {
  const MrbEchangeRelais({required this.quand, required this.sens, required this.contenu, required this.resultat});
  final DateTime quand;
  final String sens;

  /// Une description des MÉTADONNÉES de l'échange (rang, taille), jamais son contenu : le relais est opaque.
  final String contenu;
  final String resultat;
}

class MrbCodeMobile {
  const MrbCodeMobile({required this.code, required this.payloadQr, this.validiteSecondes});
  final String code;

  /// La durée de validité QUE LA MÈRE ANNONCE avec le code (`null` : elle n'annonce rien, l'écran le dit) ; jamais un nombre écrit dans l'écran.
  final int? validiteSecondes;

  /// Ce que le QR encode (code + clé de clinique). Réservé au QR : l'écran ne l'affiche JAMAIS en texte.
  final String payloadQr;
}

class MrbResultatReinit {
  const MrbResultatReinit({required this.sauvegarde, this.epoch, this.mode = mrbModeArchiver, this.archivees = const {}, this.brouillons = const {}});
  final String sauvegarde;
  final int? epoch;

  /// `archiver` (défaut, RG-14) ou `supprimer` (suppression physique).
  final String mode;

  /// Le bilan d'un ARCHIVAGE : par collection, les fiches archivées et, à part, les brouillons.
  final Map<String, int> archivees;
  final Map<String, int> brouillons;
  int get totalArchivees => archivees.values.fold(0, (a, n) => a + n);
  int get totalBrouillons => brouillons.values.fold(0, (a, n) => a + n);
}

/// Les réglages et le dernier envoi des indicateurs agrégés non nominatifs (ADR-0007) tels que le service de la mère les annonce.
class MrbIndicateursClinique {
  MrbIndicateursClinique({
    required this.publier,
    required this.intervalleS,
    required this.joursPeremption,
    required this.relaisConfigure,
    this.defautIntervalleS = 900,
    int? defautJoursPeremption,
    this.dernier,
    this.envoyeLe,
    this.derniereTentative,
    this.erreur,
  }) : defautJoursPeremption = defautJoursPeremption ?? preavisPeremptionSeme;

  /// L'interrupteur : OUVERT par défaut (Direction, 10/11/2026), fermable aux Paramètres ; fermé, rien ne part.
  final bool publier;
  final int intervalleS;
  final int joursPeremption;
  final int defautIntervalleS;
  final int defautJoursPeremption;
  final bool relaisConfigure;

  /// Le contenu EXACT du dernier instantané réellement envoyé ; `null` : aucun n'est jamais parti.
  final Map<String, Object?>? dernier;
  final DateTime? envoyeLe;
  final DateTime? derniereTentative;
  final String? erreur;
}

/// La passerelle SMS (ADR-0009) telle que le service de la mère l'annonce : l'interrupteur (fermé par défaut), l'état lu au relais (plafond du jour, envoyés,
/// attente, nom du pilote ; `null` quand le relais ne répond pas ou n'est pas configuré) et le journal des envois (numéro MASQUÉ, longueur, modèle, statut).
class MrbSms {
  const MrbSms({required this.actif, required this.relaisConfigure, this.relais, this.erreurRelais, this.journal = const [], this.statutMotsInterdits = '', this.automatiques});
  final bool actif;
  final bool relaisConfigure;
  final Map<String, Object?>? relais;
  final String? erreurRelais;

  /// Du plus récent au plus ancien.
  final List<Map<String, Object?>> journal;
  final String statutMotsInterdits;

  /// Les envois automatiques (E5200) : réglages en vigueur, dernier jour fait, bilan du dernier tour (compteurs seulement). `null` : la mère ne les annonce pas.
  final Map<String, Object?>? automatiques;

  int? get plafondJour => relais?['plafond_jour'] is num ? (relais!['plafond_jour'] as num).toInt() : null;
  int? get envoyesAujourdhui => relais?['envoyes_aujourdhui'] is num ? (relais!['envoyes_aujourdhui'] as num).toInt() : null;
  /// La durée de validité (heures) d'un SMS en attente, réglée au relais : au-delà, il est abandonné (E5204).
  int? get validiteHeures => relais?['validite_heures'] is num ? (relais!['validite_heures'] as num).toInt() : null;
  int? get enAttenteRelais => relais?['en_attente'] is num ? (relais!['en_attente'] as num).toInt() : null;
  String? get pilote => relais?['pilote'] as String?;

  /// Les NOMS des variables du `.env` du relais encore vides pour son pilote (jamais des valeurs) ; vide si le relais ne les annonce pas.
  List<String> get parametresManquants => relais?['parametres_manquants'] is List ? [for (final p in relais!['parametres_manquants'] as List) '$p'] : const [];
}

abstract class MrbSource {
  const MrbSource();

  // --- ce que le moteur expose ---------------------------------------------------------------------------------------------------------------
  Future<MrbEtat> etat();
  Future<MrbSante> supervision();

  /// Les `limite` évènements les plus récents, du plus récent au plus ancien (le moteur plafonne à 500).
  Future<List<MrbLigneJournal>> journal({int limite = 500});

  /// Fiches `patients` actives : le seul décompte que la mère publie au relais.
  Future<int?> patientsActifs();

  /// Rend le chemin du fichier chiffré écrit par la mère.
  Future<String> sauvegarderMaintenant();
  Future<void> debloquer(String uuid);
  Future<void> revoquer(String uuid);
  Future<void> ouvrirFenetreReinit(bool ouvrir);
  Future<MrbResultatReinit> reinitialiser({required String confirmation, required String second, String motif = '', bool supprimer = false});
  Future<MrbCodeMobile> codeMobile(String etiquette, {required String profil, String? fonction, String? service});

  /// Le nom de la clinique que le moteur exige en confirmation (`_clinique` dans `mere.dart`).
  String get nomClinique => IdentiteClinique.confirmationReinit;

  // --- ce que le moteur n'expose pas encore : « non disponible » par défaut -----------------------------------------------------------------
  /// Le catalogue des fichiers de sauvegarde. `null` : le moteur ne les liste pas.
  Future<List<MrbSauvegarde>?> sauvegardes() async => null;

  /// Empreinte SHA-256 de la clé de clinique (64 hexadécimaux). `null` : le moteur ne la publie pas.
  Future<String?> empreinteCle() async => null;
  Future<DateTime?> cleCreeeLe() async => null;

  /// Derniers échanges avec le relais (métadonnées seulement). `null` : le moteur ne tient pas ce journal.
  Future<List<MrbEchangeRelais>?> echanges() async => null;

  /// Dernier battement réussi vers le relais. `null` : le moteur ne l'annonce pas (il le garde dans sa base).
  Future<DateTime?> dernierBattement() async => null;

  /// L'état de santé de la synchronisation rassemblé par la mère (décision U 12) : fileuls, téléphones, battement, boîte du relais, publication, historique. `null` : le service ne le propose pas.
  Future<Map<String, Object?>?> synchronisation() async => null;

  /// Réglages et dernier instantané des indicateurs agrégés. `null` : le service ne propose pas cette publication.
  Future<MrbIndicateursClinique?> indicateursClinique() async => null;

  /// Ce que la mère enverrait MAINTENANT (calculé, rien n'est envoyé). `null` : non disponible.
  Future<Map<String, Object?>?> apercuIndicateursClinique() async => null;

  Future<void> reglerIndicateursClinique({bool? publier, int? intervalleS, int? joursPeremption}) async =>
      throw MrbIndisponible('Le service de la mère ne propose pas la publication des indicateurs agrégés.');

  /// Publie tout de suite (interrupteur ouvert seulement) ; rend la raison d'un non-envoi, `null` si l'instantané est parti.
  Future<String?> publierIndicateursClinique() async =>
      throw MrbIndisponible('Le service de la mère ne propose pas la publication des indicateurs agrégés.');

  /// Satisfaction en ligne (16/11/2026) : l'état de la publication et de la relève (identifiant de la clé publique, compteurs, dernière erreur ; jamais la
  /// clé privée). `null` : le service de la mère ne la propose pas.
  Future<Map<String, Object?>?> etatSatisfaction() async => null;

  /// Publie les liens en attente et relève les réponses MAINTENANT (sans attendre le tour du pont). Rend le bilan du service.
  Future<Map<String, Object?>> synchroniserSatisfaction() async =>
      throw MrbIndisponible('Le service de la mère ne propose pas la satisfaction en ligne.');
  /// La passerelle SMS (ADR-0009). `null` : le service ne la propose pas.
  Future<MrbSms?> sms() async => null;

  Future<void> reglerSms({required bool actif}) async => throw MrbIndisponible('Le service de la mère ne propose pas la passerelle SMS.');

  /// Dépose au relais un SMS DÉJÀ COMPOSÉ (le service de la mère le recontrôle, et relit le consentement du patient [patientId], obligatoire hors essai). Rend l'identifiant du SMS.
  Future<String> envoyerSms({required String numero, required String texte, String? modele, String? auteur, bool essai = false, String? patientId}) async =>
      throw MrbIndisponible('Le service de la mère ne propose pas la passerelle SMS.');

  /// Relève au relais le statut des SMS en attente ; rend le nombre de statuts changés.
  Future<int> suivreSms() async => throw MrbIndisponible('Le service de la mère ne propose pas la passerelle SMS.');

  Future<void> verifierDerniereSauvegarde() async =>
      throw MrbIndisponible('La vérification de restauration (test à blanc) n’est pas proposée par le service de la mère : '
          'elle exige le fichier chiffré et la clé de clinique, que la console n’a pas.');
  Future<void> imprimerCopiePapier() async =>
      throw MrbIndisponible('La copie papier de la clé ne peut pas être produite depuis la console : le service de la mère n’expose pas la clé. '
          'Elle se fait à l’installation de la mère, devant le détenteur désigné (spec §12).');
  Future<void> tournerCle() async =>
      throw MrbIndisponible('La rotation de la clé n’est pas disponible : elle impose de rechiffrer le relais et de redistribuer la clé à tous les mobiles (spec §12).');
  Future<void> tournerSecretMere() async =>
      throw MrbIndisponible('La rotation du secret de la mère n’est pas disponible dans le service actuel : elle se fait côté relais et côté mère ensemble.');
  Future<void> testerLiaison() async =>
      throw MrbIndisponible('Le test de liaison n’est pas proposé par le service de la mère : la liaison se lit au contrôle « Relais en ligne » de la supervision.');
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Adaptateur sur le service réel (HTTP d'administration)
// ---------------------------------------------------------------------------------------------------------------------------------------------

int _entier(Object? v) => v is num ? v.toInt() : 0;

class MrbSourceClient extends MrbSource {
  const MrbSourceClient(this.client);
  final ClientMere client;

  Future<Map<String, Object?>> _get(String chemin) => client.brut('GET', chemin);

  @override
  Future<Map<String, Object?>?> synchronisation() => _get('/admin/synchronisation');

  @override
  Future<MrbEtat> etat() async {
    final j = await _get('/admin/etat');
    if (j['epoch'] is! num || j['seq_max'] is! num) {
      throw ErreurMere(502, 'reponse_inattendue', 'Le service de la mère a répondu sans époque ni rang : réponse ignorée.');
    }
    List<Map<String, Object?>> liste(Object? o) => [for (final x in (o as List? ?? const [])) (x as Map).cast<String, Object?>()];
    return MrbEtat(
      epoch: _entier(j['epoch']),
      seqMax: _entier(j['seq_max']),
      repSeq: _entier(j['rep_seq']),
      nbOperations: j['nb_operations'] is num ? _entier(j['nb_operations']) : null,
      repN: j['rep_n'] is num ? _entier(j['rep_n']) : null,
      depot: j['depot'] as String?,
      restauration: j['restauration'] as String?,
      reinitOuverte: j['reinit_ouverte'] == true,
      alertes: liste(j['alertes']),
      bloques: [for (final b in (j['bloques'] as List? ?? const [])) '$b'],
      derives: [for (final b in (j['derives'] as List? ?? const [])) '$b'],
      appareils: [
        for (final a in liste(j['appareils']))
          MrbAppareil(uuid: '${a['uuid']}', etiquette: '${a['etiquette'] ?? ''}', role: '${a['role'] ?? ''}', etat: '${a['etat'] ?? ''}')
      ],
    );
  }

  @override
  Future<MrbSante> supervision() async {
    final j = await _get('/admin/supervision');
    if (j['controles'] is! List) {
      throw ErreurMere(502, 'reponse_inattendue', 'Le service de la mère a répondu sans contrôles de santé : réponse ignorée.');
    }
    return MrbSante(
      etat: '${j['etat']}',
      depot: '${j['depot'] ?? ''}',
      controles: [
        for (final x in (j['controles'] as List))
          MrbControle(
              nom: '${(x as Map)['nom']}', etat: '${x['etat']}', detail: '${x['detail'] ?? ''}', valeur: x['valeur'])
      ],
    );
  }

  @override
  Future<List<MrbLigneJournal>> journal({int limite = 500}) async {
    final j = await _get('/admin/journal?limite=$limite');
    return [
      for (final x in (j['liste'] as List? ?? const []))
        MrbLigneJournal(
            quand: _entier((x as Map)['quand']),
            niveau: '${x['niveau']}',
            source: '${x['source']}',
            message: '${x['message']}')
    ];
  }

  @override
  Future<int?> patientsActifs() async {
    final j = await _get('/admin/compte?collection=patients');
    return j['n'] is num ? _entier(j['n']) : null;
  }

  @override
  Future<MrbIndicateursClinique?> indicateursClinique() async {
    final j = await _get('/admin/indicateurs-clinique');
    final r = j['reglages'];
    if (r is! Map || r['publier'] is! bool) {
      throw ErreurMere(502, 'reponse_inattendue', 'Le service de la mère a répondu sans réglages de publication : réponse ignorée.');
    }
    final d = (r['defauts'] as Map?) ?? const {};
    final dernier = j['dernier'] is Map ? (j['dernier'] as Map).cast<String, Object?>() : null;
    DateTime? ms(Object? v) => v is num ? DateTime.fromMillisecondsSinceEpoch(v.toInt()) : null;
    return MrbIndicateursClinique(
      publier: r['publier'] as bool,
      intervalleS: _entier(r['intervalle_s']),
      joursPeremption: _entier(r['jours_peremption']),
      defautIntervalleS: d['intervalle_s'] is num ? _entier(d['intervalle_s']) : 900,
      defautJoursPeremption: d['jours_peremption'] is num ? _entier(d['jours_peremption']) : preavisPeremptionSeme,
      relaisConfigure: j['relais_configure'] == true,
      dernier: dernier == null || dernier['instantane'] is! Map ? null : (dernier['instantane'] as Map).cast<String, Object?>(),
      envoyeLe: dernier == null ? null : ms(dernier['envoye_le']),
      derniereTentative: ms(j['derniere_tentative_ms']),
      erreur: j['erreur'] as String?,
    );
  }

  @override
  Future<Map<String, Object?>?> apercuIndicateursClinique() async {
    final j = await _get('/admin/indicateurs-clinique/apercu');
    return j['instantane'] is Map ? (j['instantane'] as Map).cast<String, Object?>() : null;
  }

  @override
  Future<void> reglerIndicateursClinique({bool? publier, int? intervalleS, int? joursPeremption}) async {
    await client.brut('POST', '/admin/indicateurs-clinique/reglages', {
      if (publier != null) 'publier': publier,
      if (intervalleS != null) 'intervalle_s': intervalleS,
      if (joursPeremption != null) 'jours_peremption': joursPeremption,
    });
  }

  @override
  Future<String?> publierIndicateursClinique() async {
    final j = await client.brut('POST', '/admin/indicateurs-clinique/publier');
    return j['publie'] == true ? null : '${j['raison'] ?? 'inconnue'}';
  }

  @override
  Future<Map<String, Object?>?> etatSatisfaction() => _get('/admin/satisfaction/etat');

  @override
  Future<Map<String, Object?>> synchroniserSatisfaction() => client.brut('POST', '/admin/satisfaction/synchroniser');
  Future<MrbSms?> sms() async {
    final j = await _get('/admin/sms');
    final r = j['reglages'];
    if (r is! Map || r['actif'] is! bool) {
      throw ErreurMere(502, 'reponse_inattendue', 'Le service de la mère a répondu sans réglage de la passerelle SMS : réponse ignorée.');
    }
    return MrbSms(
      actif: r['actif'] as bool,
      relaisConfigure: j['relais_configure'] == true,
      relais: j['relais'] is Map ? (j['relais'] as Map).cast<String, Object?>() : null,
      erreurRelais: j['erreur_relais'] as String?,
      journal: [for (final x in (j['journal'] as List? ?? const [])) (x as Map).cast<String, Object?>()],
      statutMotsInterdits: '${j['mots_interdits_statut'] ?? ''}',
      automatiques: j['automatiques'] is Map ? (j['automatiques'] as Map).cast<String, Object?>() : null,
    );
  }

  @override
  Future<void> reglerSms({required bool actif}) async => client.brut('POST', '/admin/sms/reglages', {'actif': actif});

  @override
  Future<String> envoyerSms({required String numero, required String texte, String? modele, String? auteur, bool essai = false, String? patientId}) async {
    final j = await client.brut('POST', '/admin/sms/envoyer', {
      'numero': numero,
      'texte': texte,
      if (patientId != null) 'patient_id': patientId,
      if (modele != null) 'modele': modele,
      if (auteur != null) 'auteur': auteur,
      if (essai) 'essai': true,
    });
    return '${j['id']}';
  }

  @override
  Future<int> suivreSms() async => _entier((await client.brut('POST', '/admin/sms/suivre'))['changes']);

  @override
  Future<String> sauvegarderMaintenant() async => '${(await client.brut('POST', '/admin/sauvegarder'))['fichier']}';

  @override
  Future<void> debloquer(String uuid) => client.debloquer(uuid);

  @override
  Future<void> revoquer(String uuid) => client.revoquer(uuid);

  @override
  Future<void> ouvrirFenetreReinit(bool ouvrir) => client.ouvrirFenetreReinit(ouvrir);

  @override
  Future<MrbResultatReinit> reinitialiser({required String confirmation, required String second, String motif = '', bool supprimer = false}) async {
    final j = await client.brut('POST', '/admin/reinitialiser', {
      'confirmation': confirmation,
      'second': second,
      'mode': supprimer ? mrbModeSupprimer : mrbModeArchiver,
      if (motif.isNotEmpty) 'motif': motif,
      if (supprimer) 'suppression_physique': true,
    });
    Map<String, int> comptes(Object? o) => {for (final e in ((o as Map?) ?? const {}).entries) '${e.key}': _entier(e.value)};
    return MrbResultatReinit(
        sauvegarde: '${j['sauvegarde']}',
        epoch: j['epoch'] is num ? _entier(j['epoch']) : null,
        mode: '${j['mode'] ?? (supprimer ? mrbModeSupprimer : mrbModeArchiver)}',
        archivees: comptes(j['archivees']),
        brouillons: comptes(j['brouillons']));
  }

  @override
  Future<MrbCodeMobile> codeMobile(String etiquette, {required String profil, String? fonction, String? service}) async {
    final r = await client.codeMobileEmis(etiquette, profil: profil, fonction: fonction, service: service);
    return MrbCodeMobile(code: r.code, payloadQr: mrbPayloadQrMobile(code: r.code, cleBase64: r.cle), validiteSecondes: r.validiteSecondes);
  }

  // ESSAIS DE PARCOURS DU 25/11/2026 : trois lectures que le service de la mère sait rendre, et que la console disait « non disponible ».

  /// L'empreinte SHA-256 de la clé de clinique (jamais la clé). Un service d'une version antérieure, sans cette route : `null` (« non disponible »).
  @override
  Future<String?> empreinteCle() async {
    try {
      final e = '${(await _get('/admin/cle/empreinte'))['empreinte'] ?? ''}';
      return e.isEmpty ? null : e;
    } on ErreurMere catch (e) {
      if (e.statut == 404) return null;
      rethrow;
    }
  }

  /// Le dernier échange réussi avec le relais (battement, relève ou dépôt), tel que la barre supérieure le lit.
  @override
  Future<DateTime?> dernierBattement() async {
    try {
      final j = await _get('/admin/synchro/liaison');
      return j['dernierEchange'] is num ? DateTime.fromMillisecondsSinceEpoch(_entier(j['dernierEchange'])) : null;
    } on ErreurMere catch (e) {
      if (e.statut == 404) return null; // service d'une version antérieure : « non disponible »
      rethrow;
    }
  }

  /// « Tester la liaison » : la mère bat MAINTENANT au relais puis lui remet ce qui attend (`POST /admin/synchro/envoyer`). Un relais injoignable, muet ou qui refuse le secret
  /// lève un refus NOMMÉ (code, motif, geste) que l'écran affiche.
  @override
  Future<void> testerLiaison() async {
    await client.brut('POST', '/admin/synchro/envoyer');
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Résolution : la source que les écrans lisent
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Posé par `ecransPortes` (registre.dart) quand le poste est mère : le client du service local.
ClientMere? mrbClientMere;

/// Posé par les tests : une source sans réseau. Prioritaire.
MrbSource? mrbSourceInjectee;

/// Cadence d'actualisation des écrans (la console de la mère sonde toutes les 3 s). Les tests la rallongent pour ne laisser aucun minuteur actif.
Duration mrbIntervalle = const Duration(seconds: 5);

MrbSource? mrbSourceCourante() {
  final i = mrbSourceInjectee;
  if (i != null) return i;
  final c = mrbClientMere;
  return c == null ? null : MrbSourceClient(c);
}
