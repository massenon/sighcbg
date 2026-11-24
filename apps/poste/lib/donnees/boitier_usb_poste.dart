import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart' as d;

import '../core/service_parametres.dart';
import 'magasin.dart';

/// LA LIAISON USB DU BOÎTIER MECeF au poste (décision de la Direction du 24/11/2026 : le CC300 se branche en USB). Les réglages se LISENT au registre (famille
/// `mecef`, versionnés par date) ; la sonde réelle n'interroge que l'adresse locale réglée (un GET sur la route de contrôle) ou la liste des ports série du
/// système. Elle n'écrit RIEN sur un port série : aucun jeu de commandes du CC300 n'est publié. Les essais sont gardés au journal (`audit`, entité [entiteEssaiBoitier]).

/// L'entité du journal des essais du boîtier.
const String entiteEssaiBoitier = 'BoitierMecef';
const String actionEssaiBoitier = 'Test du boîtier';

/// Les réglages de la liaison en vigueur à [maintenant], lus en base.
d.ReglagesBoitierUsb reglagesBoitierDuPoste(Magasin m, DateTime maintenant) {
  final service = serviceParametres(m, auteur: () => m.utilisateur, horloge: () => maintenant);
  final jour = d.parametreDateIso(maintenant);
  return d.ReglagesBoitierUsb.depuisValeurs(
    voie: service.valeur(d.cleBoitierVoie, jour),
    adresse: service.valeur(d.cleBoitierAdresseLocale, jour),
    chemin: service.valeur(d.cleBoitierCheminTest, jour),
    port: service.valeur(d.cleBoitierPortSerie, jour),
    delai: service.valeur(d.cleBoitierDelaiSecondes, jour),
  );
}

/// La sonde du poste. [sondePourTests] : un faux boîtier injecté par les essais (jamais réglé en production).
d.SondeBoitier sondeBoitierDuPoste() => sondePourTests ?? const SondeBoitierPoste();
d.SondeBoitier? sondePourTests;

/// La sonde réelle : `dart:io`, sans dépendance. Une connexion refusée est « introuvable », un délai dépassé « pas de réponse », le reste « illisible ».
class SondeBoitierPoste implements d.SondeBoitier {
  const SondeBoitierPoste({this.lanceur});

  /// Lance une commande du système (injectable pour les essais de la détection des ports sous Windows).
  final Future<ProcessResult> Function(String exe, List<String> args)? lanceur;

  @override
  Future<d.ReponseHttpMecef> obtenir(Uri url, Duration delai) async {
    final client = HttpClient()..connectionTimeout = delai;
    try {
      final req = await client.getUrl(url).timeout(delai);
      final rep = await req.close().timeout(delai);
      final octets = <int>[];
      await for (final b in rep.timeout(delai)) {
        octets.addAll(b);
        if (octets.length > 4096) break;
      }
      return d.ReponseHttpMecef(rep.statusCode, utf8.decode(octets, allowMalformed: true));
    } on TimeoutException {
      rethrow;
    } on SocketException catch (e) {
      if ('${e.message} ${e.osError?.message ?? ''}'.toLowerCase().contains('timed out')) throw TimeoutException(e.message, delai);
      throw d.BoitierInjoignable(e.message);
    } on HttpException catch (e) {
      throw d.BoitierReponseIllisible(e.message);
    } on FormatException catch (e) {
      throw d.BoitierReponseIllisible(e.message);
    } finally {
      client.close(force: true);
    }
  }

  /// Les ports série du poste : sous Windows, la table `SERIALCOMM` du registre (lecture seule) ; sous Linux, les périphériques USB série (`ttyACM*`, `ttyUSB*`).
  @override
  Future<List<String>> listerPorts() async {
    if (Platform.isWindows) {
      final lancer = lanceur ?? (String exe, List<String> args) => Process.run(exe, args);
      final r = await lancer('reg', ['query', r'HKLM\HARDWARE\DEVICEMAP\SERIALCOMM']);
      // Une table absente (aucun port) rend un code non nul : c'est une liste vide, pas une panne.
      return r.exitCode == 0 ? portsDepuisRegistre('${r.stdout}') : const [];
    }
    final dev = Directory('/dev');
    if (!dev.existsSync()) return const [];
    final ports = [
      for (final f in dev.listSync())
        if (RegExp(r'^/dev/tty(ACM|USB)\d+$').hasMatch(f.path)) f.path
    ]..sort();
    return ports;
  }
}

/// Les ports lus de la sortie de `reg query ...\SERIALCOMM` (une ligne par port : nom, type, valeur).
List<String> portsDepuisRegistre(String sortie) {
  final ports = <String>{
    for (final l in const LineSplitter().convert(sortie))
      if (RegExp(r'\bREG_SZ\b').hasMatch(l)) l.trim().split(RegExp(r'\s+')).last
  }.where((p) => RegExp(r'^COM\d+$', caseSensitive: false).hasMatch(p)).toList()
    ..sort((a, b) => (int.tryParse(a.substring(3)) ?? 0).compareTo(int.tryParse(b.substring(3)) ?? 0));
  return ports;
}

/// TESTER LE BOÎTIER : l'essai, puis sa trace au journal (RG-12 : l'auteur et le poste y sont). Rien n'est émis, aucune pièce n'est touchée.
Future<d.ResultatTestBoitier> essayerBoitier(Magasin m, DateTime maintenant, {d.SondeBoitier? sonde}) async {
  final r = reglagesBoitierDuPoste(m, maintenant);
  final t = await d.testerBoitier(r, sonde ?? sondeBoitierDuPoste());
  m.journaliser(actionEssaiBoitier, 'MECEF', entiteEssaiBoitier, t.code, null, {...t.versJournal(), 'libelle': t.libelle}, succes: t.repond);
  return t;
}

/// Les essais gardés au journal (le plus récent d'abord ; le journal lui-même est plafonné).
List<Fiche> essaisBoitier(Magasin m) =>
    m.collection('audit').toutes.where((e) => e['entite'] == entiteEssaiBoitier && e['action'] == actionEssaiBoitier).toList().reversed.toList();
