// L'ALERTE DE SILENCE PAR POSTE À LA MÈRE (Direction, 24/11/2026 ; lot G du plan ADR-0010) : la cloche des rôles qui gèrent l'appairage reçoit « appareil silencieux » (priorité
// haute) ; au RETOUR de l'appareil, la notification de silence se marque lue d'elle-même ; le tableau d'appairage lit les silences en cours (`GET /admin/etat` → `silences`).
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show appEvtAppareilDeRetour, appEvtAppareilSilencieux, appTypeNotification;
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/mere/client_mere.dart';
import 'package:sigh_poste/mere/notifications_appairage.dart';

void main() {
  test('SILENCE puis RETOUR : notification haute aux gestionnaires, puis effacée d’elle-même (lue) au retour ; rejouable', () async {
    final m = Magasin(const {}, 'POSTE');
    final journal = <Map<String, Object?>>[
      {'id': 1, 'type': appEvtAppareilSilencieux, 'appareil': 'u-labo', 'etiquette': 'Poste du laboratoire', 'role': 'fileul', 'motif': 'dernier signe il y a 250 min, délai 240 min'},
    ];
    final svc = NotificationsAppairage(magasin: m, lireJournal: (depuis) async => [for (final e in journal) if ((e['id'] as int) > depuis) e]);
    final roles = svc.destinataires();
    expect(roles, isNotEmpty);
    expect(await svc.relever(), roles.length);
    List<Map<String, Object?>> silences() =>
        [for (final n in m.collection('notifications').toutes) if (n['type'] == appTypeNotification && n['evenement'] == appEvtAppareilSilencieux) n];
    expect(silences(), hasLength(roles.length));
    expect(silences().first['priorite'], 'haute');
    expect('${silences().first['libelle']}', contains('Poste du laboratoire'));
    expect('${silences().first['detail']}', contains('délai 240 min'));
    expect(silences().every((n) => n['lue'] == false), isTrue);

    journal.add({'id': 2, 'type': appEvtAppareilDeRetour, 'appareil': 'u-labo', 'etiquette': 'Poste du laboratoire', 'role': 'fileul'});
    expect(await svc.relever(), roles.length, reason: 'le retour est notifié aussi');
    expect(silences().every((n) => n['lue'] == true), isTrue, reason: 'la notification de silence s’efface d’elle-même au retour');
    expect(await svc.relever(), 0, reason: 'rejouable');
  });

  test('le tableau lit les silences de la mère (délai et dernier signe) ; absent : aucun', () {
    final e = EtatMere.depuis({
      'epoch': 1, 'seq_max': 3,
      'silences': [
        {'appareil': 'u-labo', 'type': 'poste', 'dernier_signe': 1700000000000, 'seuil_min': 240, 'debut': 1700000001000}
      ],
    });
    expect(e.silences.keys, ['u-labo']);
    expect(e.silences['u-labo']!.seuilMin, 240);
    expect(EtatMere.depuis({'epoch': 1, 'seq_max': 3}).silences, isEmpty);
  });
}
