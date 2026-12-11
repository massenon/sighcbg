import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

import '../donnees/magasin.dart';
import '../donnees/service_droits.dart';
import '../mere/activation.dart' show ActivationRefusee;
import 'config_poste.dart';
import 'etat_installation.dart';
import 'identifiants.dart';
import 'parametres_poste.dart';
import 'profil_poste.dart';

/// L'ASSISTANT DE PREMIÈRE INSTALLATION (PRD-POSTE-premiere-installation, PLAN étapes 2 à 8). Tient l'état d'installation du poste, le range dans ses
/// paramètres persistants, et fait les deux gestes qui touchent aux comptes : créer le premier administrateur, clore l'assistant.
///
/// Un service par magasin, comme [ServiceIdentifiants]. TANT QU'IL N'EST PAS ATTACHÉ à un stockage ([attacher]), il est inactif et le poste garde son chemin
/// d'avant (écran de connexion) : les tests et `SIGH_ASSISTANT=non` n'en sont pas détournés.
class ServiceInstallation extends ChangeNotifier {
  ServiceInstallation._(this._magasin);
  final Magasin _magasin;
  static final Expando<ServiceInstallation> _services = Expando<ServiceInstallation>('ServiceInstallation');

  static ServiceInstallation de(Magasin m) => _services[m] ??= ServiceInstallation._(m);

  /// Ce poste a été lancé en mode FILEUL (rattaché ou non). Posé par `main`. Un fileul jamais rattaché n'attribue aucun numéro de pièce définitif (rang provisoire seulement ; Direction, 23/11/2026).
  bool modeFileul = false;

  /// L'étiquette du poste quand il n'attribue que des références PROVISOIRES (un fileul, rattaché ou non) ; `null` pour la mère et le poste autonome, qui tiennent le rang définitif.
  String? get posteProvisoire => modeFileul || ServiceDroits.de(_magasin).estFileul ? _magasin.etiquettePoste : null;

  StockageParametres? _stockage;
  ParametresPoste? _parametres;
  EtatInstallation _etat = EtatInstallation.vide;

  /// L'état courant de l'assistant sur CE poste.
  EtatInstallation get etat => _etat;

  /// Les paramètres du poste tels que le service les a lus (mode, relais…), `null` tant qu'il n'est pas attaché.
  ParametresPoste? get parametres => _parametres;

  bool get actif => _stockage != null;

  /// Branche le stockage des paramètres et relit l'état d'installation.
  Future<void> attacher(StockageParametres stockage, ParametresPoste parametres) async {
    _stockage = stockage;
    _parametres = parametres;
    _etat = parametres.installation;
    // Après la clôture, un administrateur ne s'archive pas s'il laisse moins de deux administrateurs actifs : le moteur le refuse, pas seulement l'écran.
    if (!_gardePosee) {
      _gardePosee = true;
      final refus = 'laisserait %d administrateur actif : il en faut au moins ${ServiceInstallation.administrateursRequis}. Créez ou restaurez un autre administrateur d’abord.';
      String? motif(String idCompte) {
        final restants = administrateursActifs(sauf: idCompte);
        return restants >= administrateursRequis ? null : refus.replaceFirst('%d', '$restants');
      }

      // Après la clôture, un administrateur ne PERD pas son rôle, son activité ni son mot de passe s'il laisse moins de deux administrateurs actifs : le moteur
      // le refuse (archivage, changement de rôle, désactivation, blocage), pas seulement l'écran.
      _magasin.collection('utilisateurs').garder((op, f) {
        if (_etat.phase != PhaseInstallation.cloturee) return null;
        final ancien = _magasin.collection('utilisateurs').parId(f['id']) ?? f;
        if ('${ancien['role']}' != 'admin') return null;
        final quitte = switch (op) {
          'archiver' => true,
          'modifier' => '${f['role']}' != 'admin' || '${f['statut'] ?? 'actif'}' != 'actif' || f['actif'] == false || f['bloque'] == true,
          _ => false,
        };
        if (!quitte) return null;
        final m = motif('${ancien['id']}');
        return m == null ? null : 'Cette opération $m';
      });
      // Retirer son mot de passe (archiver son haché) revient à fermer le compte.
      _magasin.collection('identifiants').garder((op, f) {
        if (op != 'archiver' || _etat.phase != PhaseInstallation.cloturee) return null;
        final compte = _magasin.collection('utilisateurs').parId(f['utilisateurId'] ?? f['id']);
        if (compte == null || '${compte['role']}' != 'admin') return null;
        final m = motif('${compte['id']}');
        return m == null ? null : 'Retirer ce mot de passe $m';
      });
    }
    _suivreMagasin();
    notifyListeners();
  }

  bool _gardePosee = false;
  bool _suiviPose = false;
  bool _detectionPrevue = false;

  /// Les collections dont une écriture peut faire avancer l'assistant : le JOURNAL (toute configuration enregistrée y écrit, validation comprise), les comptes et les paramètres datés
  /// (coordonnées de l'éditeur). Aucune collection n'est créée pour l'écoute : celles-ci existent sur tout poste.
  static const Set<String> collectionsSuivies = {'audit', 'utilisateurs', 'identifiants', parCollectionParametres};

  /// ESSAI PILOTÉ DU 25/11/2026 : l'assistant « Configurations à faire » ne se mettait pas à jour quand un écran était réglé (la détection ne tournait que modale ouverte). Il écoute
  /// désormais le MAGASIN : chaque écriture d'une collection suivie relance la détection (une fois par tour, regroupée), tant que l'assistant est en cours. La pastille de la barre et
  /// la modale, qui écoutent ce service, se recalculent d'elles-mêmes.
  void _suivreMagasin() {
    if (_suiviPose) return;
    _suiviPose = true;
    for (final n in collectionsSuivies) {
      _magasin.collection(n).addListener(_changementMagasin);
    }
  }

  void _changementMagasin() {
    if (!enCours || _detectionPrevue) return;
    _detectionPrevue = true;
    scheduleMicrotask(() {
      _detectionPrevue = false;
      unawaited(detecter().catchError((Object _) {}));
    });
  }

  /// Le geste réel d'activation de la mère (posé par `main`, qui détient le contrôleur du poste). `null` : l'activation n'est pas disponible sur ce poste.
  Future<void> Function({required String relais, required String secretMere, required String cleClinique, String? nomPoste, bool remplacer, String? confirmation})? activerMere;

  /// Le geste réel de rattachement (posé par `main`, qui détient le moteur de synchronisation) : redirige vers la mère et consomme le code d'appairage.
  ///
  /// Rend ce que la mère rapporte d'une REPRISE d'identité (`{de, plages, baux}`) ou `null` (appairage ordinaire).
  Future<Object?> Function({required String adresse, required String code})? rattacherMoteur;

  /// LOT F (ADR-0010) : le geste réel de rattachement PAR LE RELAIS SEUL (posé par `main`) : adresse du relais, code et clé d'appairage. Rend `true` (la mère a validé) ou
  /// `false` (en attente : la mère n'a pas encore relevé le relais).
  Future<bool> Function({required String adresse, required String code, required String cle})? rattacherParRelaisMoteur;

  /// Le texte rendu par [rejoindre] quand l'appairage par le relais attend la mère : ce n'est pas un refus, l'écran le dit comme une attente.
  static const attenteMere = 'Le relais a accepté le code : la mère validera l’appairage à sa prochaine relève. Laissez ce poste allumé et relié à Internet, puis « Vérifier de nouveau ».';

  /// Le profil du poste que la mère a fixé à l'appairage (posé par `main`, qui détient le moteur) ; `null` : aucun, le poste n'est pas borné.
  String? Function()? lireProfilPoste;

  /// L'utilisateur système que la mère a attribué au poste (posé par `main`) ; `null` : poste partagé.
  String? Function()? lireUtilisateurPoste;

  /// L'EMPREINTE du code de première connexion qu'une RÉATTRIBUTION a émise (posé par `main`, qui détient le moteur) ; `null` : aucune.
  Map<String, Object?>? Function()? lireCodePremiereConnexion;

  /// Appelé quand l'utilisateur attribué CHANGE (réattribution) : `main` y ferme la session de l'ancien utilisateur, avec un message clair.
  void Function(String ancien, String nouveau)? surReattribution;

  /// RÉATTRIBUTION (Direction, 24/11/2026) : range l'empreinte du code de première connexion du nouvel utilisateur, reçue de la mère au dernier tirage. Rend vrai si elle vient d'être rangée.
  bool appliquerCodePremiereConnexion({DateTime? maintenant}) {
    final e = lireCodePremiereConnexion?.call();
    final u = UtilisateurPosteCourant.valeur.value;
    if (e == null || u == null || '${e['utilisateurId']}' != u) return false;
    return ServiceIdentifiants.de(_magasin).poserEmpreinteCodeAppairage(e, maintenant: maintenant ?? DateTime.now());
  }

  /// L'ATTRIBUTION reçue de la mère à un tirage (profil, utilisateur) : rangée dans les réglages du poste si elle a changé, et appliquée (bornes des écrans, connexion).
  Future<void> appliquerAttribution({required String profil, required String utilisateur}) async {
    final st = _stockage;
    final p = _parametres;
    if (st == null || p == null || !p.rejoint) return;
    if (p.profilPoste == profil && p.utilisateurPoste == utilisateur) return;
    final ancien = p.utilisateurPoste;
    _parametres = p.avec(profilPoste: profil, utilisateurPoste: utilisateur);
    await st.ecrire(_parametres!);
    ProfilPosteCourant.valeur.value = profil.isEmpty ? null : profil;
    UtilisateurPosteCourant.valeur.value = utilisateur.isEmpty ? null : utilisateur;
    _magasin.journaliser('Attribution du poste reçue de la mère', 'M14', 'Poste', utilisateur.isEmpty ? 'poste partagé' : utilisateur, null, {'profil': profil});
    // Un poste attribué ne garde que le compte de son utilisateur : l'ancien compte (fiche, empreinte, code) quitte le poste (Direction, 24/11/2026).
    ServiceIdentifiants.de(_magasin).retirerComptesEtrangers(utilisateur);
    // RÉATTRIBUTION : le nouvel utilisateur se connecte avec le code de première connexion (empreinte reçue de la mère) ; la session de l'ancien est fermée.
    appliquerCodePremiereConnexion();
    if (ancien != utilisateur && ancien.isNotEmpty) surReattribution?.call(ancien, utilisateur);
    notifyListeners();
  }

  /// Ce que la mère a repris au dernier rattachement, si le code était un code de REPRISE (le poste remplacé, les plages et les baux passés) ; `null` sinon.
  RepRepriseFaite? derniereReprise;

  /// Appelé une fois le poste rattaché : `main` y démarre l'application de la configuration reçue.
  void Function(String adresse)? surRattache;

  static final RegExp _adresse = RegExp(r'^https?://[^\s/:]+(:\d{1,5})?(/.*)?$');

  /// Les règles de l'adresse de la mère : `http://hôte:port` (ex. `http://192.168.1.10:9000`).
  static String? controlerAdresse(String saisie) {
    final a = saisie.trim();
    if (a.isEmpty) return 'L’adresse de la mère est obligatoire.';
    if (!_adresse.hasMatch(a)) return 'Adresse invalide : saisissez http://adresse:port, avec le port de la mère (9000 par défaut ; ex. http://192.168.1.10:9000).';
    return null;
  }

  /// Les règles de l'adresse du RELAIS (lot F) : `https://hôte` (ex. `https://relais.exemple.bj`) ; `http://` n'est admis que pour un essai.
  static String? controlerAdresseRelais(String saisie) {
    final a = saisie.trim();
    if (a.isEmpty) return 'L’adresse du relais est obligatoire.';
    if (!_adresse.hasMatch(a)) return 'Adresse invalide : saisissez l’adresse du relais, https://… (ex. https://relais.exemple.bj).';
    return null;
  }

  /// REJOINDRE UNE CLINIQUE : redirige le moteur vers la mère, consomme le code d'appairage, range l'adresse et marque le poste RATTACHÉ. L'assistant n'a
  /// plus rien à proposer sur un poste rattaché : il est clos d'office. Rend le refus NOMMÉ (code expiré, déjà utilisé, mère injoignable…), ou `null`.
  ///
  /// [cle] non vide : appairage PAR LE RELAIS SEUL (lot F, poste hors du bâtiment) ; [adresse] est alors celle du RELAIS. En attente de la mère : rend [attenteMere].
  /// [parDemande] : le code vient de l'APPROBATION d'une demande d'accès (24/11/2026) ; l'utilisateur a déjà choisi son mot de passe, le code n'est donc pas gardé comme premier
  /// secret (il a servi une fois, au rattachement, sans être saisi).
  Future<String?> rejoindre({required String adresse, required String code, required DateTime maintenant, String cle = '', bool parDemande = false}) async {
    final parRelais = cle.trim().isNotEmpty;
    final refusAdresse = parRelais ? controlerAdresseRelais(adresse) : controlerAdresse(adresse);
    if (refusAdresse != null) return refusAdresse;
    if (code.trim().isEmpty) return 'Le code d’appairage est obligatoire.';
    final geste = rattacherMoteur;
    final gesteRelais = rattacherParRelaisMoteur;
    if ((parRelais ? gesteRelais : geste) == null) return 'Le rattachement à une clinique n’est pas disponible sur ce poste.';
    final a = adresse.trim().replaceAll(RegExp(r'/+$'), '');
    derniereReprise = null;
    try {
      if (parRelais) {
        final valide = await gesteRelais!(adresse: a, code: code.trim().toUpperCase(), cle: cle.trim());
        if (!valide) return attenteMere;
      } else {
        derniereReprise = repLireRepriseFaite(await geste!(adresse: a, code: code.trim().toUpperCase()));
      }
    } on StateError catch (e) {
      return _motifAppairage(e.message);
    } catch (e) {
      return parRelais
          ? 'Le relais n’a pas répondu à $a (${e.runtimeType}). Vérifiez l’adresse et la connexion Internet de ce poste.'
          : 'La mère n’a pas répondu à $a (${e.runtimeType}). Vérifiez l’adresse, le réseau et que la mère est démarrée.';
    }
    final st = _stockage;
    if (st != null) {
      final courant = (await st.lire()) ?? _parametres!;
      final clos = EtatInstallation.vide.creer(maintenant: maintenant, par: 'Rattachement').cloturer(maintenant: maintenant, par: 'Rattachement');
      final profil = lireProfilPoste?.call() ?? '';
      final utilisateur = lireUtilisateurPoste?.call() ?? '';
      // Par le relais, l'adresse de la MÈRE n'est pas connue de ce poste : on garde celle qu'il avait (le chemin local reste un accélérateur facultatif).
      _parametres = courant.avec(adresseMere: parRelais ? courant.adresseMere : a, rejoint: true, installation: clos, profilPoste: profil, utilisateurPoste: utilisateur);
      await st.ecrire(_parametres!);
      _etat = clos;
      ProfilPosteCourant.valeur.value = profil.isEmpty ? null : profil;
      UtilisateurPosteCourant.valeur.value = utilisateur.isEmpty ? null : utilisateur;
    }
    // L'UTILISATEUR ATTRIBUÉ (Direction, 24/11/2026) : le code d'appairage devient son PREMIER secret, gardé sous forme d'empreinte seulement ; les comptes d'autres utilisateurs
    // que le poste détiendrait (jeu d'origine, ancienne configuration) le quittent.
    final attribue = lireUtilisateurPoste?.call() ?? '';
    if (attribue.isNotEmpty) {
      final ident = ServiceIdentifiants.de(_magasin);
      ident.retirerComptesEtrangers(attribue);
      if (!parDemande) await ident.poserCodeAppairage(attribue, code, maintenant: maintenant);
    }
    _magasin.journaliser('Poste rattaché à la clinique', 'M14', 'Poste', a, null, null);
    surRattache?.call(a);
    notifyListeners();
    return null;
  }

  static String _motifAppairage(String brut) {
    final code = brut.split(' — ').first.trim();
    final motifMere = brut.contains(' — ') ? brut.substring(brut.indexOf(' — ') + 3) : '';
    return switch (code) {
      // La durée de validité est celle de la mère : ce poste ne la connaît pas et ne la cite jamais.
      'code_expire' => 'Ce code d’appairage a expiré. Demandez-en un nouveau sur la mère (un code de reprise : écran « Reprise d’un poste »).',
      'code_utilise' => 'Ce code d’appairage a déjà servi. Demandez-en un nouveau sur la mère.',
      'appareil_deja_appaire' => 'Cet appareil est déjà appairé : demandez à la mère de le révoquer, puis de générer un nouveau code.',
      'code_invalide' || 'code_inconnu' => 'Code d’appairage inconnu. Vérifiez-le ou demandez-en un nouveau sur la mère.',
      // Lot F : refus de l'appairage par le relais (relais, clé, mère qui relève).
      'code_annule' => 'Ce code a été annulé sur la mère. Demandez-en un nouveau.',
      'code_coupe' => 'Ce code a été coupé au panneau du relais. Demandez un nouveau code à la console de la mère.',
      'cle_appairage_invalide' => 'La clé d’appairage saisie n’est pas complète : recopiez-la telle que la console de la mère l’affiche avec le code.',
      'adresse_relais_invalide' => 'L’adresse du relais n’est pas valide : saisissez https://… telle que l’administrateur l’a donnée.',
      'relais_injoignable' => 'Le relais ne répond pas. Vérifiez l’adresse et la connexion Internet de ce poste.',
      'deja_appaire' => 'Ce poste est déjà appairé à une clinique.',
      // Un code de REPRISE refusé : le poste à remplacer est inconnu de la mère, ou a déjà été repris (règles du domaine, mêmes mots que la console de la mère).
      'appareil_inconnu' || 'deja_repris' => '${repRefus(code, motifMere: motifMere).motif} ${repRefus(code, motifMere: motifMere).geste}',
      _ => 'La mère a refusé l’appairage : $brut',
    };
  }

  /// Le profil (rôle de la matrice) fixé par le code d'appairage de la mère ; `null` : aucun, le poste n'est pas borné.
  String? get profilPoste => (_parametres?.profilPoste ?? '').isEmpty ? null : _parametres!.profilPoste;

  /// Ce poste a-t-il rejoint une clinique ? (fileul rattaché : ses configurations sont reprises de la mère, en lecture seule.)
  bool get rattache => _parametres?.rejoint ?? false;

  /// Nombre d'administrateurs que la clôture exige (arbitrage de la Direction, 02/11/2026).
  static const int administrateursRequis = 2;

  /// Les administrateurs ACTIFS qui peuvent se connecter (un mot de passe défini), hors [sauf].
  int administrateursActifs({String? sauf}) {
    final ident = ServiceIdentifiants.de(_magasin);
    return _magasin
        .collection('utilisateurs')
        .actives
        .where((u) => '${u['role']}' == 'admin' && '${u['statut'] ?? 'actif'}' == 'actif' && '${u['id']}' != sauf && ident.possede('${u['id']}'))
        .length;
  }

  /// Pourquoi l'assistant ne peut pas encore être clos, ou `null` s'il peut l'être.
  String? motifRefusCloture() {
    final n = administrateursActifs();
    if (n < administrateursRequis) {
      return 'Un second administrateur est obligatoire : $n administrateur actif pour l’instant. Créez-le à « Utilisateurs », puis définissez-lui un mot de passe.';
    }
    if (!toutesFaites) return 'Il reste des étapes à faire ($nombreFaites sur ${etapesInstallation.length}).';
    return null;
  }

  /// Clôt l'assistant : refusé en nommant tant qu'il manque une étape ou un second administrateur. Journalisé (RG-12).
  Future<String?> cloturer({required String par, required DateTime maintenant}) async {
    final refus = motifRefusCloture();
    if (refus != null) return refus;
    _magasin.journaliser('Assistant d’installation clos', 'M14', 'Poste', par, null, {'administrateurs': administrateursActifs()});
    await _poserSur((e) => e.cloturer(maintenant: maintenant, par: par));
    return null;
  }

  /// Active la mère (étape A) par le geste réel du poste, puis range le résultat. Rend le refus NOMMÉ, ou `null` si c'est fait. Un relais injoignable laisse
  /// l'étape ouverte : l'appelant propose alors de la REPORTER ([reporterMere]).
  Future<ActivationRefusee?> activer({required String relais, required String secretMere, required String cleClinique, String? nomPoste, bool remplacer = false, String? confirmation}) async {
    final geste = activerMere;
    if (geste == null) return ActivationRefusee('activation_indisponible', 'L’activation de la mère n’est pas disponible sur ce poste.');
    try {
      await geste(relais: relais, secretMere: secretMere, cleClinique: cleClinique, nomPoste: nomPoste, remplacer: remplacer, confirmation: confirmation);
    } on ActivationRefusee catch (e) {
      return e;
    }
    _magasin.journaliser(remplacer ? 'Mère remplacée (reprise après réinstallation)' : 'Mère activée', 'M14', 'Poste', _parametres?.uuidPoste ?? '', null, {'relais': relais, if (remplacer) 'ancienne': confirmation});
    await relire();
    await _poserSur((e) => e.marquer('mere', EtapeEtat.faite));
    return null;
  }

  /// Reporte l'étape A : le poste travaille en autonome, rien n'est diffusé tant que la mère n'est pas activée.
  Future<void> reporterMere() async {
    _magasin.journaliser('Activation de la mère reportée', 'M14', 'Poste', _parametres?.uuidPoste ?? '', null, null);
    await _poserSur((e) => e.marquer('mere', EtapeEtat.reportee));
  }


  /// Combien d'appareils (postes fileuls, mobiles) sont APPAIRÉS à la mère (un code utilisé, un appareil non révoqué) : posé par `main` (la console de la mère le sait). `null` : non disponible.
  /// Un code émis et pas encore saisi n'est PAS un appareil appairé ([compterCodesEnAttente]).
  Future<int> Function()? compterAppareils;

  /// Combien de codes d'appairage sont émis et pas encore utilisés (ni annulés) : posé par `main`. Affiché à côté du nombre d'appareils appairés, jamais compté avec eux.
  Future<int> Function()? compterCodesEnAttente;

  /// Le dernier nombre d'appareils appairés relevé par la détection (`null` : jamais relevé).
  int? appareilsAppaires;

  /// Le dernier nombre de codes en attente d'utilisation relevé par la détection (`null` : jamais relevé).
  int? codesEnAttente;

  /// Les collections que chaque écran de configuration écrit : l'`entite` de ses entrées de journal. Une configuration est « faite » quand une écriture
  /// la concerne depuis l'installation, ou quand l'administrateur l'a vérifiée sans rien y changer. EXCEPTION ([configurationsAValider]) : l'identité
  /// légale et les obligations fiscales se VALIDENT (Direction, 06/11/2026) ; leur ligne n'est faite que si TOUTES leurs fiches actives portent `valideLe`.
  static const Map<String, Set<String>> collectionsDesConfigurations = {
    'cfg-entetes': {'ressources'},
    'cfg-fiscalite': {'identiteLegale'},
    'cfg-modules': {'modulesActifs'},
    'cfg-tarifs': {'actes', 'analyses', 'catalogueTarifs', 'tarifs', 'versionsTarif', 'prix', 'produits', 'typesPiece'},
    'cfg-natures-facture': {'naturesFacture', 'typesVersement', 'modalitesVersement'},
    'cfg-comptabilite': {'obligationsFiscales'},
    'mecef-config': {'reglages'},
    'm14-roles': {'rbac'},
  };

  /// L'écran où se saisissent les COORDONNÉES DE L'ÉDITEUR du logiciel (Direction, 24/11/2026 : « saisir à l'installation », jamais dans le dépôt public) : réglages datés de la famille `support`
  /// sous le geste `reglage_editeur`. Sa ligne n'est faite que quand le NOM et un moyen de contact (courriel ou téléphone) sont saisis ([accEditeurRenseigne]) ; « Rien à changer » ne la coche pas.
  static const String ecranEditeur = 'cfg-systeme';

  /// Les écrans dont la ligne se coche PAR VALIDATION seulement : ni une écriture au journal, ni la case « vérifié » ne comptent.
  static const Set<String> configurationsAValider = {'cfg-fiscalite', 'cfg-comptabilite'};

  /// La configuration d'un écran à valider est-elle validée ? Toutes les fiches actives de sa collection portent `valideLe` (une fiche sans validation,
  /// ou une collection vide, rend faux : rien n'a été vérifié par la Direction, la DAF ou l'administrateur).
  bool configurationValidee(String ecran) {
    final cols = collectionsDesConfigurations[ecran] ?? const <String>{};
    for (final n in cols) {
      final actives = _magasin.collection(n).actives;
      if (actives.isEmpty) return false;
      if (actives.any((f) => f['valideLe'] == null || '${f['valideLe']}'.trim().isEmpty)) return false;
    }
    return cols.isNotEmpty;
  }

  /// Pour chaque écran de configuration : a-t-il été configuré (écriture au journal depuis l'installation) ou vérifié ? Pour un écran à valider, `ecrit`
  /// vaut « validé » et `verifie` reste faux quoi qu'ait coché l'administrateur.
  Map<String, ({bool ecrit, bool verifie})> lignesConfiguration() {
    final depuis = _etat.creeLe;
    final ecrites = <String>{};
    for (final a in _magasin.collection('audit').toutes) {
      if (!const {'Création', 'Modification', 'Archivage', 'Restauration'}.contains('${a['action']}')) continue;
      final d = DateTime.tryParse('${a['dateHeure']}');
      if (depuis != null && d != null && d.isBefore(depuis)) continue;
      ecrites.add('${a['entite']}');
    }
    return {
      for (final e in collectionsDesConfigurations.entries)
        e.key: configurationsAValider.contains(e.key)
            ? (ecrit: configurationValidee(e.key), verifie: false)
            : (ecrit: e.value.any(ecrites.contains), verifie: _etat.lignesVerifiees.contains(e.key)),
      ecranEditeur: (ecrit: accEditeurRenseigne, verifie: false),
    };
  }

  /// L'ÉTAT D'UNE ÉTAPE tel que l'assistant l'affiche : ce que la détection a rangé, OU ce que la règle dit vrai MAINTENANT. Une étape dont toutes les conditions sont réunies est « Faite »
  /// sans attendre un tour de détection (03/12/2026 : l'étape « Configurer la clinique » restait « À faire » alors que toutes ses lignes étaient vertes) ; la détection ne fait que
  /// RANGER ce constat.
  EtapeEtat etatEtape(String etape) {
    final range = _etat.etat(etape);
    if (range == EtapeEtat.faite || _etat.phase != PhaseInstallation.enCours || !_etat.mereReglee) return range;
    return _etapeVraieMaintenant(etape) ? EtapeEtat.faite : range;
  }

  /// La règle de chaque étape (hors activation de la mère, qui se fait par son geste) :
  ///  - `configurations` : TOUTES les lignes de configuration sont dans un état terminé (configurée, validée, vérifiée, saisie) ;
  ///  - `comptes` : deux administrateurs actifs qui peuvent se connecter ;
  ///  - `appairages` : au moins un appareil réellement APPAIRÉ (un code émis et pas encore saisi n'en est pas un). Aucun geste « aucun appareil à appairer » n'existe : l'étape n'est donc faite que par un appairage.
  bool _etapeVraieMaintenant(String etape) => switch (etape) {
        'configurations' => lignesConfiguration().values.every((l) => l.ecrit || l.verifie),
        'comptes' => administrateursActifs() >= administrateursRequis,
        'appairages' => (appareilsAppaires ?? 0) > 0,
        _ => false,
      };

  /// Toutes les étapes sont-elles faites ? (La clôture exige en plus deux administrateurs.)
  bool get toutesFaites => etapesInstallation.every((e) => etatEtape(e) == EtapeEtat.faite);

  /// Combien d'étapes sont faites, sur quatre (la progression affichée).
  int get nombreFaites => etapesInstallation.where((e) => etatEtape(e) == EtapeEtat.faite).length;

  /// DÉTECTE les étapes faites, sans que l'administrateur les coche : configurations (toutes écrites ou vérifiées), comptes (deux administrateurs ou plus),
  /// appairages (au moins un appareil appairé à la mère). Une détection ne fait que MARQUER « faite » : une étape rouverte à la main reste rouverte jusqu'à
  /// ce que la détection la revoie vraie. Rien n'est détecté tant que la mère n'est pas réglée (les autres étapes sont verrouillées).
  ///
  /// Chaque marque s'applique à l'état COURANT (jamais à une copie périmée : le minuteur de la modale et les écritures du magasin appelaient la détection en parallèle, un tour lent
  /// pouvait écraser l'état rangé par un tour plus récent). Le constat des configurations et des comptes est rangé AVANT la question au réseau (la mère peut tarder à répondre).
  Future<void> detecter() => _unTourDetection();

  Future<void> _unTourDetection() async {
    if (!enCours || !_etat.mereReglee) return;
    final avant = _etat.etapes.toString();
    var change = false;
    final lignes = lignesConfiguration();
    final configOk = lignes.values.every((l) => l.ecrit || l.verifie);
    final comptesOk = administrateursActifs() >= administrateursRequis;
    if (configOk || comptesOk) {
      await _poserSur((e) => e.marquer('configurations', configOk ? EtapeEtat.faite : e.etat('configurations')).marquer('comptes', comptesOk ? EtapeEtat.faite : e.etat('comptes')));
      change = true;
    }
    final compter = compterAppareils;
    if (compter != null) {
      try {
        appareilsAppaires = await compter();
        if (appareilsAppaires! > 0) {
          await _poserSur((e) => e.marquer('appairages', EtapeEtat.faite));
          change = true;
        }
      } catch (_) {
        // La console de la mère ne répond pas : l'étape reste ce qu'elle était.
      }
    }
    final enAttente = compterCodesEnAttente;
    if (enAttente != null) {
      try {
        codesEnAttente = await enAttente();
      } catch (_) {
        // Même réserve : le nombre de codes en attente reste le dernier connu.
      }
    }
    if (!change || _etat.etapes.toString() == avant) notifyListeners();
  }

  /// L'administrateur a ouvert un écran de configuration et n'a rien à y changer.
  Future<void> verifierConfiguration(String ecran) async {
    await _poserSur((e) => e.verifierLigne(ecran));
    await detecter();
  }

  /// Marque une étape comme faite (ou la rouvre).
  Future<void> marquer(String etape, EtapeEtat valeur) => _poserSur((e) => e.marquer(etape, valeur));

  /// Nombre de comptes qui PEUVENT se connecter : ceux dont un mot de passe est défini. Les fiches `utilisateurs` du jeu de démonstration, sans mot de passe,
  /// ne comptent pas : elles ne permettent aucune connexion.
  int comptesConnectables() {
    final n = _magasin.collection('identifiants').toutes.length;
    // Un poste attribué dont l'utilisateur n'a pas encore de mot de passe est connectable par son CODE D'APPAIRAGE dès que sa fiche de compte est arrivée (24/11/2026).
    final u = UtilisateurPosteCourant.valeur.value ?? (_parametres?.utilisateurPoste ?? '');
    if (u.isNotEmpty && _magasin.collection('identifiants').parId(u) == null && _magasin.collection('utilisateurs').parId(u) != null && ServiceIdentifiants.de(_magasin).codeAppairageEnAttente(u)) {
      return n + 1;
    }
    return n;
  }

  /// Faut-il proposer l'assistant au démarrage ? Oui si le service est actif, que le poste n'a jamais été installé et qu'aucun compte ne peut se connecter.
  bool propose() => actif && posteVide(_etat, nombreComptes: comptesConnectables());

  /// La modale « Configurations à faire » doit-elle s'offrir ? Oui tant que l'assistant est en cours.
  bool get enCours => actif && _etat.phase == PhaseInstallation.enCours;

  /// Mémorise sur CE poste le choix replié / déplié du bloc « Validations » (préférence locale, jamais synchronisée ; décision du 10/12/2026). Sans stockage attaché
  /// (essai nu), le choix vit en mémoire le temps de la session.
  Future<void> poserValidationsDepliees(bool depliees) async {
    if (_stockage == null) {
      _etat = _etat.avecValidationsDepliees(depliees);
      notifyListeners();
      return;
    }
    await _poserSur((e) => e.avecValidationsDepliees(depliees));
  }

  /// Range le nouvel état dans les paramètres du poste. Relit d'abord le fichier : l'activation de la mère y écrit aussi (mode, relais), on ne l'écrase pas.
  Future<void> poser(EtatInstallation e) => _poserSur((_) => e);

  /// Applique [f] à l'état COURANT et le range : l'état est calculé et posé sans attente entre les deux, aucun geste ne part d'un état périmé.
  Future<void> _poserSur(EtatInstallation Function(EtatInstallation) f) async {
    final st = _stockage;
    if (st == null) throw StateError('L’assistant d’installation n’est pas attaché à un stockage.');
    final courant = (await st.lire()) ?? _parametres!;
    final e = f(_etat);
    _etat = e;
    _parametres = courant.avec(installation: e);
    await st.ecrire(_parametres!);
    notifyListeners();
  }

  bool _posteSecoursMemoire = false;

  /// Ce poste est-il désigné POSTE DE SECOURS (lot ORG2, P3) ? Rangé dans les paramètres persistants du poste ; sans stockage attaché (tests, `SIGH_ASSISTANT=non`),
  /// la désignation vit en mémoire le temps de la session du poste.
  bool get posteDeSecours => _parametres?.posteSecours ?? _posteSecoursMemoire;

  /// Désigne (ou retire la désignation de) CE poste comme poste de secours. Relit d'abord le fichier : l'activation de la mère y écrit aussi, on ne l'écrase pas.
  Future<void> designerPosteDeSecours(bool oui) async {
    final st = _stockage;
    if (st == null || _parametres == null) {
      _posteSecoursMemoire = oui;
    } else {
      final courant = (await st.lire()) ?? _parametres!;
      _parametres = courant.avec(posteSecours: oui);
      await st.ecrire(_parametres!);
    }
    notifyListeners();
  }

  /// Ce poste est-il la MÈRE ? Posé par la coque (mode de la configuration en cours) ; le fichier des paramètres le dit aussi. Sur la mère, aucune surcharge de poste ne s'applique.
  bool posteMere = false;
  bool get estMere => posteMere || _parametres?.mode == ModePoste.mere;

  /// Les réglages LOCAUX sans stockage attaché (tests, `SIGH_ASSISTANT=non`) : ils vivent en mémoire le temps de la session du poste, comme la désignation de secours.
  ParametresPoste _locauxMemoire = const ParametresPoste(uuidPoste: '');
  ParametresPoste get _locaux => _parametres ?? _locauxMemoire;

  /// Les SURCHARGES PROPRES À CE POSTE telles que rangées (sans filtre du mode : lire par `SurchargesPoste`, qui les ignore sur la mère).
  Map<String, Object?> get surchargesPoste => _locaux.surcharges;

  /// L'affichage de ce poste : facteur d'échelle et thème.
  double get zoomAffichage => _locaux.zoom;
  String get themeAffichage => _locaux.theme;

  /// Modifie les réglages LOCAUX de ce poste. Relit d'abord le fichier : l'activation de la mère y écrit aussi, on ne l'écrase pas.
  Future<void> _modifierLocaux(ParametresPoste Function(ParametresPoste) f) async {
    final st = _stockage;
    if (st == null || _parametres == null) {
      _locauxMemoire = f(_locauxMemoire);
    } else {
      final courant = (await st.lire()) ?? _parametres!;
      _parametres = f(courant);
      await st.ecrire(_parametres!);
    }
    notifyListeners();
  }

  /// Pose (ou retire, [valeur] `null`) la surcharge de [cle] POUR CE POSTE. Aucun contrôle ici : `SurchargesPoste` contrôle, refuse en nommant et journalise.
  Future<void> poserSurchargePoste(String cle, Object? valeur) => _modifierLocaux((p) {
        final s = {...p.surcharges};
        if (valeur == null) {
          s.remove(cle);
        } else {
          s[cle] = valeur;
        }
        return p.avec(surcharges: s);
      });

  /// Range l'affichage de ce poste (facteur d'échelle, thème).
  Future<void> poserAffichage({double? zoom, String? theme}) => _modifierLocaux((p) => p.avec(zoom: zoom, theme: theme));

  /// Relit les paramètres (après une activation de la mère qui a écrit le fichier) pour que le service voie le mode et le relais réels.
  Future<void> relire() async {
    final st = _stockage;
    if (st == null) return;
    final p = await st.lire();
    if (p != null) {
      _parametres = p;
      _etat = p.installation;
      notifyListeners();
    }
  }

  static final RegExp _identifiantValide = RegExp(r'^[a-z0-9][a-z0-9._-]{2,}$');

  /// Les règles de l'identifiant d'un compte : trois caractères au moins, minuscules, chiffres, point, tiret ; le refus est nommé.
  static String? controlerIdentifiant(String saisie) {
    final id = saisie.trim();
    if (id.isEmpty) return 'L’identifiant est obligatoire.';
    if (!_identifiantValide.hasMatch(id)) return 'Identifiant invalide : trois caractères au moins, minuscules, chiffres, point, tiret ou tiret bas (ex. prenom.nom).';
    return null;
  }

  /// Crée le PREMIER administrateur : la fiche du compte, le haché de son mot de passe (choisi par la personne, aucun mot de passe provisoire) et son code de
  /// secours. Refuse en nommant : identifiant invalide ou déjà pris, nom vide, mot de passe non conforme ou deux saisies différentes. Rien n'est écrit en cas
  /// de refus.
  Future<ResultatCreationAdmin> creerPremierAdministrateur({
    required String identifiant,
    required String nom,
    required String motDePasse,
    required String confirmation,
    required DateTime maintenant,
  }) async {
    final id = identifiant.trim();
    final refusId = controlerIdentifiant(id);
    if (refusId != null) return ResultatCreationAdmin.refus(refusId);
    if (nom.trim().isEmpty) return const ResultatCreationAdmin.refus('Le nom complet est obligatoire.');
    final utilisateurs = _magasin.collection('utilisateurs');
    if (utilisateurs.toutes.any((u) => '${u['identifiant']}' == id)) {
      return const ResultatCreationAdmin.refus('Cet identifiant existe déjà. Choisissez-en un autre.');
    }
    final refusMdp = accControlerNouveauMotDePasse(motDePasse, confirmation, identifiant: id);
    if (refusMdp != null) return ResultatCreationAdmin.refus(refusMdp);

    var rang = 0;
    for (final u in utilisateurs.toutes) {
      final n = int.tryParse('${u['id']}'.replaceFirst('USR', ''));
      if (n != null && n > rang) rang = n;
    }
    final cle = 'USR${(rang + 1).toString().padLeft(3, '0')}';
    // Le journal ne connaît jamais d'action anonyme (RG-12) : le geste est écrit au nom de la personne qui s'installe.
    _magasin.utilisateur = nom.trim();
    utilisateurs.inserer({
      'id': cle,
      'statut': 'actif',
      'identifiant': id,
      'nomComplet': nom.trim(),
      'role': 'admin',
      'service': 'Administration',
      'poste': 'Administrateur système',
      'actif': true,
      'mfa': false,
      'echecs': 0,
      'creeLe': maintenant.toIso8601String().substring(0, 10),
      'source': 'installation',
    }, prefixe: 'USR');
    final ident = ServiceIdentifiants.de(_magasin);
    await ident.definir(cle, motDePasse, par: nom.trim(), doitChanger: false, maintenant: maintenant);
    final code = await ident.genererCodeSecours(cle, par: 'Installation initiale', maintenant: maintenant);
    _magasin.journaliser('Installation initiale', 'M14', 'Poste', cle, null, {'identifiant': id});
    await poser(_etat.creer(maintenant: maintenant, par: id));
    final decision = accEvaluer(
        identifiant: id,
        utilisateurs: utilisateurs.toutes,
        rolesArchives: const {},
        libelleRole: (r) => r,
        personnel: _magasin.collection('personnel').actives,
        soignants: _magasin.collection('soignants').actives);
    return ResultatCreationAdmin.ok(decision.compte!, code);
  }
}

/// Le résultat de la création du premier administrateur : le compte et son code de secours (affiché UNE fois), ou un refus nommé.
class ResultatCreationAdmin {
  const ResultatCreationAdmin.ok(AccCompte this.compte, String this.codeSecours) : message = null;
  const ResultatCreationAdmin.refus(String this.message)
      : compte = null,
        codeSecours = null;
  final AccCompte? compte;
  final String? codeSecours;
  final String? message;
  bool get ok => compte != null;
}
