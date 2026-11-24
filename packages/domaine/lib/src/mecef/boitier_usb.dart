/// MECeF : LA LIAISON USB DU BOÎTIER (décision de la Direction du 24/11/2026 : le boîtier ELTRADE CC300 se branche en USB ; l'adresse ou le port se règlent à
/// l'installation, jamais en dur).
///
/// Ce qui est SOURCÉ (docs/guides/MECEF-ELTRADE-CC300-RECHERCHES-24-11.md, § 1.2) : aucune spécification officielle du CC300 n'est publique ; un pilote NON officiel
/// (2021) expose un boîtier en HTTP local et répond à une route de contrôle par 200 (« Ready ») ou 503 (« DeviceNotConnected »). Rien d'autre : ni identifiants USB,
/// ni débit, ni jeu de commandes, ni trame. Ce fichier n'en contient donc AUCUN.
///
/// Deux VOIES de liaison, au choix de l'installateur (réglage [cleBoitierVoie]) :
/// - `pilote_local` : un pilote installé sur le poste expose le boîtier USB en HTTP LOCAL. L'adresse ([cleBoitierAdresseLocale]) et la route de contrôle
///   ([cleBoitierCheminTest]) sont des réglages semés « à valider » ; seule une adresse de BOUCLE LOCALE est acceptée (le boîtier est branché à ce poste).
/// - `port_serie` : le pilote USB du constructeur crée un port série virtuel (COM). Le port ([cleBoitierPortSerie]) se règle ; le test vérifie qu'il est
///   PRÉSENT, mais n'écrit rien dessus : sans jeu de commandes publié, interroger le boîtier serait inventer une trame.
///
/// Dans les deux voies, l'ÉMISSION d'une facture n'est pas branchée (jeu de commandes ou contrat du pilote non publiés) : l'adaptateur ne fabrique jamais de
/// numéro, et la vente reste « en attente de certification » quel que soit l'état du boîtier. Pur Dart : la sonde (HTTP local, liste des ports) est injectée.
library;

import 'dart:async';

import 'montants.dart' show RefusMecef;
import 'mode.dart';
import 'adaptateur_dgi.dart' show ReponseHttpMecef;

/// Les clés des réglages (registre `definitionsParametres`, famille `mecef`, geste `reglage_mecef`). Les défauts sont SEMÉS par le registre, lus en base.
const String cleBoitierVoie = 'mecef.boitier.voie';
const String cleBoitierAdresseLocale = 'mecef.boitier.adresseLocale';
const String cleBoitierCheminTest = 'mecef.boitier.cheminTest';
const String cleBoitierPortSerie = 'mecef.boitier.portSerie';
const String cleBoitierDelaiSecondes = 'mecef.boitier.delaiReponseSecondes';

/// Les voies (identifiants STOCKÉS : on ne les renomme pas). `non_reglee` : rien n'est tenté (comportement d'avant le 24/11/2026).
const String boitierVoieNonReglee = 'non_reglee';
const String boitierVoiePiloteLocal = 'pilote_local';
const String boitierVoiePortSerie = 'port_serie';
const List<String> boitierVoies = [boitierVoieNonReglee, boitierVoiePiloteLocal, boitierVoiePortSerie];
const String boitierVoieDefaut = boitierVoieNonReglee;
const Map<String, String> boitierLibellesVoies = {
  boitierVoieNonReglee: 'Non réglée',
  boitierVoiePiloteLocal: 'USB par pilote local (adresse HTTP du poste)',
  boitierVoiePortSerie: 'USB par port série virtuel (COM)',
};

/// Semences du registre (valeurs d'ATTENTE, à valider sur le boîtier réel). L'adresse et la route sont celles du pilote NON officiel relevé le 24/11/2026.
const String boitierAdresseLocaleDefaut = 'http://localhost:38917';
const String boitierCheminTestDefaut = '/check';
const String boitierPortSerieDefaut = '';
const int boitierDelaiDefautSecondes = 10;
const int boitierDelaiMinSecondes = 1;

/// Les codes des états nommés du test et des refus de réglage.
const String boitierCodeBranche = 'BOITIER_BRANCHE';
const String boitierCodeDebranche = 'BOITIER_DEBRANCHE';
const String boitierCodeIntrouvable = 'BOITIER_PORT_INTROUVABLE';
const String boitierCodeSansReponse = 'BOITIER_SANS_REPONSE';
const String boitierCodeReponse = 'BOITIER_REPONSE_INATTENDUE';
const String boitierCodeProtocole = 'BOITIER_PROTOCOLE_NON_DOCUMENTE';
const String boitierCodeNonReglee = 'BOITIER_LIAISON_NON_REGLEE';
const String boitierCodeReglage = 'BOITIER_REGLAGE_INVALIDE';

/// L'état rendu par « Tester le boîtier ».
enum EtatBoitier {
  /// Le pilote local répond et dit le boîtier prêt.
  branche,

  /// Le pilote local répond mais dit le boîtier non branché (ou éteint).
  debranche,

  /// L'adresse locale ne répond pas (pilote absent ou arrêté), ou le port COM réglé n'existe pas sur ce poste.
  introuvable,

  /// Rien dans le délai réglé.
  sansReponse,

  /// Une réponse, mais ni « prêt » ni « non branché » : ce n'est peut-être pas le pilote attendu.
  reponseInattendue,

  /// Le port COM est présent ; le boîtier n'est pas interrogé (jeu de commandes non publié).
  protocoleNonDocumente,

  /// La liaison n'est pas réglée, ou son réglage est invalide.
  nonReglee,
}

/// Une sonde levée quand l'adresse locale refuse la connexion (rien n'écoute) : distincte d'un délai dépassé.
class BoitierInjoignable implements Exception {
  const BoitierInjoignable(this.detail);
  final String detail;
  @override
  String toString() => detail;
}

/// Une réponse qui n'est pas du HTTP lisible.
class BoitierReponseIllisible implements Exception {
  const BoitierReponseIllisible(this.detail);
  final String detail;
  @override
  String toString() => detail;
}

/// LA SONDE injectée (le poste la réalise avec `dart:io` ; les essais avec un faux boîtier). Elle ne connaît aucune commande du boîtier.
abstract class SondeBoitier {
  /// Un GET sur l'adresse locale. Lève [BoitierInjoignable], [BoitierReponseIllisible] ou [TimeoutException].
  Future<ReponseHttpMecef> obtenir(Uri url, Duration delai);

  /// Les ports série présents sur ce poste (noms tels que le système les donne).
  Future<List<String>> listerPorts();
}

/// Les réglages de la liaison, LUS en base (jamais ici). Un délai hors bornes retombe sur la semence, et le dit ([delaiIgnore]).
class ReglagesBoitierUsb {
  const ReglagesBoitierUsb({
    required this.voie,
    required this.adresseLocale,
    required this.cheminTest,
    required this.portSerie,
    required this.delaiSecondes,
    this.delaiIgnore = false,
  });

  /// Construit les réglages des valeurs lues au registre ; une voie inconnue retombe sur `non_reglee` (une valeur inconnue ne casse pas la caisse).
  factory ReglagesBoitierUsb.depuisValeurs({Object? voie, Object? adresse, Object? chemin, Object? port, Object? delai}) {
    final v = voie is String && boitierVoies.contains(voie) ? voie : boitierVoieDefaut;
    final d = delai is num && delai == delai.roundToDouble() ? delai.toInt() : int.tryParse('${delai ?? ''}'.trim());
    final ok = d != null && d >= boitierDelaiMinSecondes;
    return ReglagesBoitierUsb(
      voie: v,
      adresseLocale: '${adresse ?? ''}'.trim(),
      cheminTest: '${chemin ?? ''}'.trim(),
      portSerie: '${port ?? ''}'.trim(),
      delaiSecondes: ok ? d : boitierDelaiDefautSecondes,
      delaiIgnore: !ok,
    );
  }

  final String voie;
  final String adresseLocale;
  final String cheminTest;
  final String portSerie;
  final int delaiSecondes;
  final bool delaiIgnore;

  Duration get delai => Duration(seconds: delaiSecondes);
  bool get reglee => voie != boitierVoieNonReglee;

  /// La cible lisible (adresse ou port), pour l'écran et le journal.
  String get cible => switch (voie) {
        boitierVoiePiloteLocal => adresseLocale,
        boitierVoiePortSerie => portSerie,
        _ => '',
      };

  /// L'URL de contrôle du pilote local, ou `null` si le réglage ne la donne pas.
  Uri? get urlTest {
    final base = Uri.tryParse(adresseLocale);
    if (base == null || !base.hasScheme || base.host.isEmpty || !cheminTest.startsWith('/')) return null;
    final racine = base.path.endsWith('/') ? base.path.substring(0, base.path.length - 1) : base.path;
    return base.replace(path: '$racine$cheminTest', query: null);
  }

  /// Le refus nommé du réglage, ou `null` s'il permet un test.
  RefusMecef? get refus {
    RefusMecef r(String motif, String geste) => RefusMecef(boitierCodeReglage, motif, geste);
    switch (voie) {
      case boitierVoiePiloteLocal:
        if (adresseLocale.isEmpty) return r('Adresse locale du pilote non renseignée.', 'Saisir l’adresse du pilote du boîtier (relevée à l’installation).');
        final u = Uri.tryParse(adresseLocale);
        if (u == null || !(u.scheme == 'http' || u.scheme == 'https') || u.host.isEmpty) {
          return r('Adresse locale illisible : « $adresseLocale ».', 'Saisir l’adresse complète du pilote (schéma, hôte et port).');
        }
        if (!_boucleLocale(u.host)) {
          return r('L’adresse « $adresseLocale » n’est pas locale : le boîtier est branché en USB à ce poste.', 'Saisir l’adresse locale du pilote (localhost ou 127.0.0.1).');
        }
        if (!cheminTest.startsWith('/')) return r('Route de contrôle du pilote invalide : « $cheminTest ».', 'Saisir une route qui commence par « / » (à relever dans la documentation du pilote).');
        return null;
      case boitierVoiePortSerie:
        if (portSerie.isEmpty) return r('Port série du boîtier non renseigné.', 'Détecter les ports du poste et choisir celui que le pilote du boîtier a créé.');
        if (!RegExp(r'^(COM[1-9][0-9]*|/dev/[A-Za-z0-9._/-]+)$', caseSensitive: false).hasMatch(portSerie)) {
          return r('Nom de port série illisible : « $portSerie ».', 'Choisir un port de la liste détectée (COMn sous Windows, /dev/… sous Linux).');
        }
        return null;
      default:
        return const RefusMecef(boitierCodeNonReglee, 'La liaison USB du boîtier n’est pas réglée.',
            'Choisir la voie (pilote local ou port série) à « Configuration fiscale », puis tester le boîtier.');
    }
  }
}

bool _boucleLocale(String hote) {
  final h = hote.toLowerCase();
  return h == 'localhost' || h == '::1' || h == '[::1]' || RegExp(r'^127\.\d{1,3}\.\d{1,3}\.\d{1,3}$').hasMatch(h);
}

/// Le résultat d'un essai : un état NOMMÉ (code, libellé, motif, geste), la cible, la durée et le détail brut (tronqué), tels que le journal les garde.
class ResultatTestBoitier {
  const ResultatTestBoitier({
    required this.etat,
    required this.code,
    required this.libelle,
    required this.motif,
    required this.geste,
    required this.voie,
    required this.cible,
    required this.dureeMs,
    this.detail = '',
  });
  final EtatBoitier etat;
  final String code;
  final String libelle;
  final String motif;
  final String geste;
  final String voie;
  final String cible;
  final int dureeMs;
  final String detail;

  /// Vrai seulement quand le boîtier est branché et répond.
  bool get repond => etat == EtatBoitier.branche;

  /// Ce que l'essai écrit au journal (aucune donnée de patient ni de facture).
  Map<String, Object?> versJournal() => {
        'etat': etat.name,
        'code': code,
        'voie': voie,
        'cible': cible,
        'dureeMs': dureeMs,
        if (detail.isNotEmpty) 'detail': detail,
      };

  /// Le refus nommé qu'une vente porte quand le boîtier ne répond pas.
  RefusMecef get refus => RefusMecef(code, motif, geste);
}

String _tronquer(Object? v) {
  final t = '${v ?? ''}'.replaceAll(RegExp(r'\s+'), ' ').trim();
  return t.length <= 160 ? t : '${t.substring(0, 160)}…';
}

/// TESTER LE BOÎTIER : rend un état nommé, sans jamais rien émettre. [chrono] : la mesure de durée (injectée par les essais).
Future<ResultatTestBoitier> testerBoitier(ReglagesBoitierUsb r, SondeBoitier sonde, {Stopwatch? chrono}) async {
  final sw = (chrono ?? Stopwatch())..start();
  ResultatTestBoitier res(EtatBoitier e, String code, String libelle, String motif, String geste, [Object? detail]) => ResultatTestBoitier(
      etat: e, code: code, libelle: libelle, motif: motif, geste: geste, voie: r.voie, cible: r.cible, dureeMs: sw.elapsedMilliseconds, detail: _tronquer(detail));
  final refus = r.refus;
  if (refus != null) return res(EtatBoitier.nonReglee, refus.code, 'Liaison non réglée', refus.motif, refus.geste);
  const attente = 'La vente reste en attente de certification.';
  if (r.voie == boitierVoiePortSerie) {
    final List<String> ports;
    try {
      ports = await sonde.listerPorts().timeout(r.delai);
    } catch (e) {
      return res(EtatBoitier.introuvable, boitierCodeIntrouvable, 'Port introuvable', 'La liste des ports série de ce poste n’a pas pu être lue.',
          'Vérifier que le pilote USB du constructeur est installé, puis réessayer. $attente', e);
    }
    final vu = ports.any((p) => p.toUpperCase() == r.portSerie.toUpperCase());
    if (!vu) {
      return res(EtatBoitier.introuvable, boitierCodeIntrouvable, 'Port introuvable', 'Le port ${r.portSerie} n’existe pas sur ce poste.',
          'Brancher le boîtier en USB, vérifier le pilote du constructeur, puis « Détecter les ports ». $attente', 'ports vus : ${ports.isEmpty ? 'aucun' : ports.join(', ')}');
    }
    return res(EtatBoitier.protocoleNonDocumente, boitierCodeProtocole, 'Port présent, boîtier non interrogé',
        'Le port ${r.portSerie} est présent, mais le jeu de commandes du boîtier n’est pas publié : le logiciel ne lui envoie rien.',
        'Obtenir du distributeur le manuel d’intégration du boîtier. $attente', 'ports vus : ${ports.join(', ')}');
  }
  final url = r.urlTest!;
  final ReponseHttpMecef rep;
  try {
    rep = await sonde.obtenir(url, r.delai).timeout(r.delai);
  } on TimeoutException {
    return res(EtatBoitier.sansReponse, boitierCodeSansReponse, 'Pas de réponse', 'Le pilote du boîtier n’a pas répondu en ${r.delaiSecondes} s ($url).',
        'Vérifier que le boîtier est allumé et branché, relancer le pilote, puis réessayer. $attente');
  } on BoitierInjoignable catch (e) {
    return res(EtatBoitier.introuvable, boitierCodeIntrouvable, 'Port introuvable', 'Rien n’écoute à l’adresse locale ${r.adresseLocale} : le pilote du boîtier n’est pas lancé, ou l’adresse est fausse.',
        'Lancer le pilote du boîtier, vérifier l’adresse réglée, puis réessayer. $attente', e);
  } catch (e) {
    return res(EtatBoitier.reponseInattendue, boitierCodeReponse, 'Réponse inattendue', 'La réponse reçue de ${r.adresseLocale} n’est pas lisible.',
        'Vérifier que l’adresse est bien celle du pilote du boîtier. $attente', e);
  }
  if (rep.statut == 200) {
    return res(EtatBoitier.branche, boitierCodeBranche, 'Boîtier branché et répond', 'Le pilote local répond et dit le boîtier prêt.',
        'Rien à faire. L’émission des factures n’est pas branchée tant que l’intégration du constructeur n’est pas fournie : les ventes restent en attente de certification.', rep.corps);
  }
  if (rep.statut == 503) {
    return res(EtatBoitier.debranche, boitierCodeDebranche, 'Boîtier non branché', 'Le pilote local répond, mais le boîtier n’est pas branché (ou il est éteint).',
        'Brancher le câble USB du boîtier et l’allumer, puis réessayer. $attente', rep.corps);
  }
  return res(EtatBoitier.reponseInattendue, boitierCodeReponse, 'Réponse inattendue', 'Le pilote local a répondu HTTP ${rep.statut}, ni « prêt » ni « non branché ».',
      'Vérifier l’adresse et la route de contrôle réglées (à relever dans la documentation du pilote). $attente', rep.corps);
}

/// L'ADAPTATEUR du mode boîtier quand une liaison USB est réglée. Il reste NON CONFIGURÉ pour l'émission (aucun jeu de commandes publié) : synchrone, il
/// refuse `MECEF_NON_CONFIGURE` en nommant la liaison ; [emettre] interroge d'abord le boîtier et rend l'état nommé s'il ne répond pas. Jamais un numéro.
class AdaptateurBoitierUsb extends AdaptateurNonConfigure {
  const AdaptateurBoitierUsb({required this.reglages, required this.sonde, String? modeleBoitier}) : super('boitier', modeleBoitier: modeleBoitier);
  final ReglagesBoitierUsb reglages;
  final SondeBoitier sonde;

  @override
  RefusMecef get refus => RefusMecef(
      mecefCodeNonConfigure,
      'Boîtier relié par ${boitierLibellesVoies[reglages.voie]}${reglages.cible.isEmpty ? '' : ' (${reglages.cible})'} : l’émission des factures n’est pas branchée '
          '(${mecefMentionAdaptateurBoitier(modeleBoitier)} ; jeu de commandes non publié).',
      'La vente reste en attente de certification. Tester le boîtier à « Configuration fiscale » ; elle se retransmettra quand l’adaptateur sera livré.');

  @override
  Future<ReponseCertification> emettre(DemandeCertification demande) async {
    final t = await testerBoitier(reglages, sonde);
    return ReponseCertification.refus(t.repond ? refus : t.refus);
  }
}

/// L'adaptateur du mode en vigueur, liaison USB comprise : sans liaison réglée, c'est l'adaptateur d'avant (`adaptateurPourMode`).
AdaptateurMecef adaptateurPourModeEtLiaison(Object? valeurMode, {Object? modeleBoitier, required ReglagesBoitierUsb reglages, required SondeBoitier sonde}) {
  final mode = mecefModeEnVigueur(valeurMode);
  if (mode != 'boitier' || !reglages.reglee) return adaptateurPourMode(valeurMode, modeleBoitier: modeleBoitier);
  return AdaptateurBoitierUsb(reglages: reglages, sonde: sonde, modeleBoitier: mecefModeleBoitierEnVigueur(modeleBoitier));
}
