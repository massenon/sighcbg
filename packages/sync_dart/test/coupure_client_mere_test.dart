import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:sigh_sync/src/mere.dart';
import 'package:test/test.dart';

/// ROBUSTESSE DU SERVICE (10/12/2026) : la lecture du corps d'une requête était faite AVANT le `try` du gestionnaire HTTP. Un client qui coupe pendant l'envoi du corps faisait échouer
/// cette lecture hors de toute garde : l'erreur remontait jusqu'à la zone du serveur et tuait le processus — la mère. Ici, un client annonce un corps de 5 000 octets, en envoie
/// quelques-uns et coupe ; la mère doit continuer de répondre (et, dans ce test, une erreur non rattrapée ferait échouer le test lui-même : c'est la mutation qui le prouve).
Future<int?> _statut(int port, {String methode = 'GET', String chemin = '/', Object? corps}) async {
  final c = HttpClient()..connectionTimeout = const Duration(seconds: 3);
  try {
    final req = await c.openUrl(methode, Uri(scheme: 'http', host: '127.0.0.1', port: port, path: chemin));
    if (corps != null) {
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(corps));
    }
    final r = await req.close().timeout(const Duration(seconds: 5));
    await r.drain<void>();
    return r.statusCode;
  } on SocketException {
    return null;
  } on TimeoutException {
    return null;
  } finally {
    c.close(force: true);
  }
}

Future<void> _couperPendantLeCorps(int port, String chemin) async {
  final s = await Socket.connect(InternetAddress.loopbackIPv4, port);
  s.write('POST $chemin HTTP/1.1\r\nHost: 127.0.0.1\r\nContent-Type: application/json\r\nContent-Length: 5000\r\n\r\n{"ops":[{"id":"x",');
  await s.flush();
  await Future<void>.delayed(const Duration(milliseconds: 100));
  s.destroy();
}

void main() {
  test('un client qui coupe pendant l\'envoi du corps ne tue pas la mère : elle répond encore, y compris à un envoi complet', () async {
    final mere = await Mere.creer(ConfigMere(port: 0, dbChemin: ':memory:'));
    await mere.demarrer();
    addTearDown(mere.arreter);
    final port = mere.portEcoute;
    expect(await _statut(port), isNotNull, reason: 'la mère répond avant la coupure');

    // Plusieurs coupures, sur une route d'administration et sur une route de synchronisation.
    for (final chemin in const ['/sync/push', '/admin/referentiel', '/acces/demande']) {
      await _couperPendantLeCorps(port, chemin);
    }
    await Future<void>.delayed(const Duration(milliseconds: 400));

    expect(await _statut(port), isNotNull, reason: 'la mère répond encore après trois coupures en cours de corps');
    // Un envoi complet est toujours traité (refus nommé d'un appareil inconnu : la mère a lu le corps et répondu, elle n'est pas tombée).
    final st = await _statut(port, methode: 'POST', chemin: '/sync/push', corps: {'ops': <Object>[]});
    expect(st, isNotNull, reason: 'un envoi complet reçoit toujours une réponse');
    expect(st, isNot(500), reason: 'aucune erreur interne laissée par les coupures');
  });
}
