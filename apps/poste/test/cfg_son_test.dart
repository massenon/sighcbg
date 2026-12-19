import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/modules/cfg/cfb_notifications.dart';

/// Le test de la sonorisation ne dit « émis » que si la lecture a RÉELLEMENT réussi (code retour 0 du processus). Le lanceur de processus est injecté :
/// aucun son n'est joué ici. Le test « réel » (SIGH_SON_REEL=1) joue pour de vrai sur le poste de développement.
void main() {
  final lanceurInitial = CfbAudio.lanceur;
  tearDown(() => CfbAudio.lanceur = lanceurInitial);

  final windows = Platform.isWindows;

  test('code retour 0 : le son est joué, avec la commande SoundPlayer et un délai maximal', () async {
    String? exe;
    List<String>? args;
    Duration? delai;
    CfbAudio.disponible = () => true;
    CfbAudio.lanceur = (e, a, d) async {
      exe = e;
      args = a;
      delai = d;
      return (code: 0, sortie: '');
    };
    final r = await CfbAudio.tester();
    expect(r.joue, isTrue);
    expect(r.motif, isNull);
    expect(exe, 'powershell');
    expect(args!.last, contains('SoundPlayer'));
    expect(args!.last, contains('PlaySync'));
    expect(delai, CfbAudio.delaiMax);
  }, skip: !windows);

  test('code retour non nul : refus nommé, raison courte, geste (volume, périphérique)', () async {
    CfbAudio.disponible = () => true;
    CfbAudio.lanceur = (e, a, d) async => (code: 1, sortie: 'Exception calling "PlaySync": Please be sure a sound file exists.\nAt line:1');
    final r = await CfbAudio.tester();
    expect(r.joue, isFalse);
    expect(r.motif, startsWith('Le son n’a pas pu être joué sur ce poste ('));
    expect(r.motif, contains('Please be sure a sound file exists'));
    expect(r.motif, isNot(contains('At line')), reason: 'une seule ligne de raison');
    expect(r.motif, contains('vérifiez le volume et le périphérique de sortie de Windows'));
    expect(CfbAudio.codeRefus, 'SON_NON_JOUE');
  }, skip: !windows);

  test('délai dépassé (code -1) : refus, jamais « émis »', () async {
    CfbAudio.disponible = () => true;
    CfbAudio.lanceur = (e, a, d) async => (code: -1, sortie: 'délai dépassé');
    final r = await CfbAudio.tester();
    expect(r.joue, isFalse);
    expect(r.motif, contains('délai dépassé'));
  }, skip: !windows);

  test('canal indisponible : refus sans lancer de processus', () async {
    var lance = 0;
    CfbAudio.disponible = () => false;
    CfbAudio.lanceur = (e, a, d) async {
      lance++;
      return (code: 0, sortie: '');
    };
    final r = await CfbAudio.tester();
    expect(r.joue, isFalse);
    expect(lance, 0);
  });

  test('lecture RÉELLE sur ce poste (SIGH_SON_REEL=1)', () async {
    CfbAudio.disponible = () => true;
    final sw = Stopwatch()..start();
    final simple = await CfbAudio.jouerDetail();
    final grave = await CfbAudio.jouerDetail(fort: true);
    // ignore: avoid_print
    print('son réel : simple=${simple.joue} grave=${grave.joue} ${sw.elapsedMilliseconds} ms ${simple.motif ?? ''} ${grave.motif ?? ''}');
    expect(simple.joue, isTrue, reason: simple.motif);
    expect(grave.joue, isTrue, reason: grave.motif);
  }, skip: Platform.environment['SIGH_SON_REEL'] != '1' || !windows);
}
