import 'dart:io';

import 'package:sigh_sync/src/mere.dart';
import 'package:test/test.dart';

/// L'ÉCOUTE DE LA MÈRE (Direction, 21/11/2026) : la mère n'écoutait que `127.0.0.1`, donc aucun fileul d'une AUTRE machine ne pouvait la joindre alors que le manuel parle du réseau local.
/// Réglage explicite `ecouteReseau` : faux (défaut des bancs et des tests) = cette machine seulement ; vrai = toutes les interfaces du réseau local.
Future<InternetAddress?> _adresseReseau() async {
  for (final i in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
    for (final a in i.addresses) {
      if (!a.isLoopback && !a.isLinkLocal) return a;
    }
  }
  return null;
}

Future<int?> _statut(InternetAddress hote, int port) async {
  final c = HttpClient()..connectionTimeout = const Duration(seconds: 3);
  try {
    final r = await (await c.getUrl(Uri(scheme: 'http', host: hote.address, port: port, path: '/'))).close();
    await r.drain<void>();
    return r.statusCode;
  } on SocketException {
    return null;
  } finally {
    c.close(force: true);
  }
}

void main() {
  test('écoute réseau : la mère répond sur l\'adresse du réseau local ; sans le réglage, seule cette machine la joint', () async {
    final reseau = await _adresseReseau();
    if (reseau == null) {
      markTestSkipped('aucune interface réseau non locale sur cette machine');
      return;
    }
    final fermee = await Mere.creer(ConfigMere(port: 0, dbChemin: ':memory:'));
    await fermee.demarrer();
    addTearDown(fermee.arreter);
    expect(await _statut(InternetAddress.loopbackIPv4, fermee.portEcoute), isNotNull, reason: 'cette machine la joint toujours');
    expect(await _statut(reseau, fermee.portEcoute), isNull, reason: 'par défaut : jamais exposée au réseau');

    final ouverte = await Mere.creer(ConfigMere(port: 0, dbChemin: ':memory:', ecouteReseau: true));
    await ouverte.demarrer();
    addTearDown(ouverte.arreter);
    expect(await _statut(reseau, ouverte.portEcoute), isNotNull, reason: 'réglage « écouter le réseau local » : un fileul d\'une autre machine la joint');
    expect(await _statut(InternetAddress.loopbackIPv4, ouverte.portEcoute), isNotNull);
  });
}
