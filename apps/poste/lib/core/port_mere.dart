import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// LE PORT DU SERVICE DE LA MÈRE (décisions de la Direction du 25/11/2026, « réseau : port réglable ») : il n'est plus écrit en dur. Il se lit, dans l'ordre :
///  1. de `config-clinique.json`, clé `port` (écrite par l'installateur, page « Port du service de la mère » ou `/PORT=` en silencieux), avec la même lecture sûre que
///     `relais`, `mere` et `empreinte` : une valeur invalide est IGNORÉE (jamais un refus au démarrage) mais le refus `PORT_INVALIDE` le dit à l'écran et au journal ;
///  2. sinon du défaut [portMereParDefaut] (GRAINE déclarée, dite « par défaut, à valider » à l'écran « Réseau local »).
/// Un port déjà pris au démarrage de la mère donne le refus nommé `PORT_OCCUPE` : le poste reste utilisable (en autonome), le service est relancé chaque minute.
/// Les postes fileuls n'ont rien à régler : l'adresse de la mère qu'ils saisissent ou lisent contient le port (`http://ip:port`).
const int portMereParDefaut = 9000;

/// Les bornes acceptées : au-dessous de 1024, les ports sont réservés au système ; 65535 est le dernier port TCP.
const int portMerePlancher = 1024;
const int portMerePlafond = 65535;

/// Les refus nommés du port de la mère.
const String refusPortInvalide = 'PORT_INVALIDE';
const String refusPortOccupe = 'PORT_OCCUPE';

/// D'où vient le port en service.
enum SourcePortMere { installation, defaut }

/// Un refus nommé du port : un code stable, un motif lisible, un geste de correction. Jamais un échec muet.
class RefusPortMere implements Exception {
  const RefusPortMere(this.code, this.motif, this.geste);
  final String code, motif, geste;

  /// La ligne écrite à l'écran et au journal technique.
  String get texte => '$code : $motif $geste';
  @override
  String toString() => texte;
}

/// La lecture SÛRE d'un port : un entier (ou une chaîne de chiffres) entre [portMerePlancher] et [portMerePlafond] ; sinon `null` (valeur ignorée).
int? portMereLu(Object? v) {
  int? n;
  if (v is int) n = v;
  if (v is String && RegExp(r'^\d{1,5}$').hasMatch(v.trim())) n = int.parse(v.trim());
  return n != null && n >= portMerePlancher && n <= portMerePlafond ? n : null;
}

/// Le refus `PORT_INVALIDE` d'une valeur lue et ignorée.
RefusPortMere refusPortInvalideDe(Object? brut) => RefusPortMere(
    refusPortInvalide,
    'la valeur « $brut » de la clé « port » de config-clinique.json n’est pas un port entre $portMerePlancher et $portMerePlafond ; elle est ignorée, le service écoute le port par défaut ($portMereParDefaut).',
    'Corriger la clé « port » de config-clinique.json (ou réinstaller en saisissant le port), puis redémarrer le logiciel.');

/// Le refus `PORT_OCCUPE` : un autre programme (ou une autre instance du logiciel) tient déjà le port.
RefusPortMere refusPortOccupeDe(int port, [Object? erreur]) => RefusPortMere(
    refusPortOccupe,
    'le port $port est déjà pris par un autre programme (ou par une autre fenêtre du logiciel) : le service de la mère n’a pas démarré${erreur == null ? '' : ' (${erreur is SocketException ? erreur.osError?.message.trim() ?? erreur.message : erreur})'}. Ce poste reste utilisable en autonome ; un nouvel essai a lieu chaque minute.',
    'Fermer l’autre programme (netstat -ano | findstr :$port donne son numéro de processus), ou réinstaller en choisissant un autre port de la mère.');

/// Le port en service : sa valeur, sa source, et l'éventuel refus nommé (port invalide ignoré, port occupé).
@immutable
class PortMere {
  const PortMere({required this.port, required this.source, this.refus});
  final int port;
  final SourcePortMere source;
  final RefusPortMere? refus;

  /// La source dite à l'écran « Réseau local ».
  String get libelleSource => source == SourcePortMere.installation ? 'réglé par l’installation' : 'par défaut, à valider';

  /// L'adresse du service sur CETTE machine (boucle locale) : console, transports et clients de la mère.
  String get adresseLocale => 'http://127.0.0.1:$port';

  PortMere avecRefus(RefusPortMere? r) => PortMere(port: port, source: source, refus: r);
}

/// Résout le port depuis la clé `port` lue de `config-clinique.json` ([lu] : la valeur valide, `null` sinon ; [brutIgnore] : la valeur présente mais invalide).
PortMere resoudrePortMere({int? lu, Object? brutIgnore}) => lu != null
    ? PortMere(port: lu, source: SourcePortMere.installation)
    : PortMere(port: portMereParDefaut, source: SourcePortMere.defaut, refus: brutIgnore == null ? null : refusPortInvalideDe(brutIgnore));

/// Traduit l'échec du démarrage du service en refus nommé : une erreur de socket (port pris, réservé ou interdit) est `PORT_OCCUPE` ; le reste n'est pas un refus du port.
RefusPortMere? refusDemarrageDe(Object erreur, int port) => erreur is SocketException ? refusPortOccupeDe(port, erreur) : null;

/// Le port de la mère EN SERVICE sur ce poste (résolu au démarrage par `main`, après la lecture de `config-clinique.json`).
class PortMerePoste {
  PortMerePoste._();

  static final ValueNotifier<PortMere> valeur = ValueNotifier<PortMere>(const PortMere(port: portMereParDefaut, source: SourcePortMere.defaut));

  static int get port => valeur.value.port;
  static String get adresseLocale => valeur.value.adresseLocale;

  /// Un refus survenu au démarrage du service (port occupé) : dit à l'écran.
  static void signaler(RefusPortMere r) => valeur.value = valeur.value.avecRefus(r);

  /// Le service a fini par démarrer : le refus `PORT_OCCUPE` se lève (un `PORT_INVALIDE` reste dit, la valeur est toujours ignorée).
  static void serviceDemarre() {
    if (valeur.value.refus?.code == refusPortOccupe) valeur.value = valeur.value.avecRefus(null);
  }
}

/// LA RELANCE DU SERVICE APRÈS UN REFUS (port encore tenu par une instance qui se ferme, coupure) : un essai toutes les [intervalle], jusqu'au succès.
/// [demarrer] lève en cas d'échec ; [surSucces] est appelé une fois le service en marche. Rend la minuterie (annulable).
Timer relancerServiceMere(Future<void> Function() demarrer, {Duration intervalle = const Duration(minutes: 1), void Function()? surSucces, void Function(Object)? surEchec}) {
  var enCours = false;
  late final Timer t;
  t = Timer.periodic(intervalle, (_) async {
    if (enCours) return;
    enCours = true;
    try {
      await demarrer();
      t.cancel();
      surSucces?.call();
    } catch (e) {
      surEchec?.call(e);
    } finally {
      enCours = false;
    }
  });
  return t;
}

/// LA GARDE D'ERREURS DE LA ZONE DU POSTE (10/12/2026) : la mère EMBARQUÉE sert les fileuls dans le même processus que l'écran. Une erreur asynchrone qu'aucun gestionnaire ne
/// rattrape (un client qui coupe pendant l'envoi d'un corps, une socket qui se ferme sous une réponse) ne doit pas faire tomber le poste ni son service : elle est DITE (journal
/// technique, [dire]) et gardée. Rend `true` (« traitée ») pour `PlatformDispatcher.instance.onError`. Les erreurs de rendu restent celles de `FlutterError`.
bool garderErreurNonRattrapee(Object erreur, StackTrace pile, {void Function(String)? dire}) {
  (dire ?? debugPrint)('Erreur non rattrapée, gardée (le poste et son service continuent) : $erreur\n${pile.toString().split('\n').take(4).join('\n')}');
  return true;
}
