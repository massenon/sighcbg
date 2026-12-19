import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/donnees/imprimantes_poste.dart';

void main() {
  const json = '[{"Name":"Microsoft Print to PDF","PortName":"PORTPROMPT:","DriverName":"Microsoft Print To PDF","Default":false,"WorkOffline":false},'
      '{"Name":"EPSON TM-T20II Receipt","PortName":"USB001","DriverName":"EPSON TM-T20II Receipt5","Default":true,"WorkOffline":false},'
      '{"Name":"HP LaserJet","PortName":"IP_192.168.1.20","DriverName":"HP Universal","Default":false,"WorkOffline":true}]';

  test('Windows : la sortie de Get-CimInstance se lit, les tickets d’abord, les virtuelles en dernier', () async {
    final l = await detecterImprimantes(lanceur: (exe, args) async => ProcessResult(0, 0, json, ''));
    // Sous flutter test, un lanceur injecté est exécuté (Platform.isWindows décide de la commande lancée).
    expect(l, isNotEmpty);
    expect(l.first.nom, 'EPSON TM-T20II Receipt');
    expect(l.last.nom, 'Microsoft Print to PDF');
  }, skip: !Platform.isWindows);

  test('lecture du JSON : un objet seul, une liste, un texte vide ou illisible', () {
    expect(imprimantesDepuisPowerShell('{"Name":"Star TSP100","PortName":"USB002","DriverName":"Star TSP143","Default":false,"WorkOffline":false}').single.ticketProbable, isTrue);
    expect(imprimantesDepuisPowerShell(json), hasLength(3));
    expect(imprimantesDepuisPowerShell(''), isEmpty);
    expect(imprimantesDepuisPowerShell('pas du json'), isEmpty);
  });

  test('chaque imprimante dit son interface, sa nature et son état', () {
    final l = imprimantesDepuisPowerShell(json);
    final epson = l.firstWhere((i) => i.nom.startsWith('EPSON'));
    final hp = l.firstWhere((i) => i.nom.startsWith('HP'));
    final pdf = l.firstWhere((i) => i.nom.contains('PDF'));
    expect([epson.ticketProbable, epson.virtuelle, epson.parDefaut], [true, false, true]);
    expect(epson.interface, 'USB (USB001)');
    expect(epson.libelle, 'EPSON TM-T20II Receipt — USB (USB001) — ticket probable, par défaut');
    expect([hp.interface, hp.horsLigne, hp.ticketProbable], ['réseau (IP_192.168.1.20)', true, false]);
    expect(hp.libelle, contains('hors ligne'));
    expect([pdf.virtuelle, pdf.ticketProbable], [true, false]);
    expect(const ImprimanteSysteme(nom: 'Étiquettes', port: 'COM3').interface, 'série (COM3)');
    expect(const ImprimanteSysteme(nom: 'Ancienne', port: 'LPT1:').interface, 'parallèle (LPT1:)');
  });

  test('CUPS (Linux, macOS) : « device for » et la destination par défaut', () {
    final l = imprimantesDepuisLpstat('device for TM-m30: usb://EPSON/TM-m30\ndevice for Bureau: ipp://10.0.0.5/ipp/print\nsystem default destination: TM-m30\n');
    expect(l.map((i) => i.nom), ['TM-m30', 'Bureau']);
    expect(l.first.parDefaut, isTrue);
    expect(l.first.interface, startsWith('USB'));
    expect(l.first.ticketProbable, isTrue);
  });

  test('une panne du système donne une liste vide, jamais une exception', () async {
    final l = await detecterImprimantes(lanceur: (exe, args) async => throw const ProcessException('x', []));
    expect(l, isEmpty);
  });

  test('sous flutter test sans lanceur, rien n’est lancé', () async {
    expect(await detecterImprimantes(), isEmpty);
  });
}
