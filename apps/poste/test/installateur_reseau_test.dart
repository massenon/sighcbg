import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/lancement_poste.dart';
import 'package:sigh_poste/core/port_mere.dart';
import 'package:sigh_poste/modules/mere/mrc_plateforme.dart' show mrcCommandePareFeu, mrcNomReglePareFeu;

/// L'INSTALLATEUR (Inno Setup) ET LE RÉSEAU DE LA CLINIQUE (décisions de la Direction du 25/11/2026) : analyse du script `installer/sigh_poste.iss`.
/// Le script n'est pas exécuté ici (aucune règle de pare-feu ni tâche planifiée posée sur la machine d'essai) : on vérifie qu'il dit ce que le logiciel attend.
void main() {
  final iss = File('installer/sigh_poste.iss').readAsStringSync();

  /// Le corps d'une fonction ou procédure Pascal (jusqu'au `end;` en début de ligne).
  String corps(String entete) {
    final i = iss.indexOf(entete);
    expect(i, greaterThanOrEqualTo(0), reason: entete);
    final f = iss.indexOf(RegExp(r'\r?\nend;'), i);
    return iss.substring(i, f);
  }

  String? define(String nom) => RegExp('#define $nom "?(\\d+)"?').firstMatch(iss)?.group(1);

  group('port du service de la mère', () {
    test('défaut et bornes : les mêmes que le logiciel (graine déclarée)', () {
      expect(define('PortMereDefaut'), '$portMereParDefaut');
      expect(define('PortMerePlancher'), '$portMerePlancher');
      expect(define('PortMerePlafond'), '$portMerePlafond');
    });

    test('la page « Port du service de la mère » : défaut, /PORT=, validation nommée PORT_INVALIDE', () {
      expect(iss, contains("PagePort := CreateInputQueryPage(PageRole.ID,"));
      expect(iss, contains("'Port du service de la ' + Mere()"));
      expect(iss, contains("{param:PORT|{#PortMereDefaut}}"));
      expect(corps('function NextButtonClick'), contains('PortValide(Trim(PagePort.Values[0]))'));
      expect(corps('function NextButtonClick'), contains('PORT_INVALIDE'));
      // Silencieux : un /PORT= invalide arrête l'installation en le nommant, jamais remplacé en silence.
      expect(corps('function InitializeSetup'), contains('not PortValide(PortSaisi())'));
    });

    test('la validation du script suit la lecture du logiciel (chiffres seulement, de 1024 à 65535)', () {
      final v = corps('function PortValide');
      expect(v, contains("(V[I] < '0') or (V[I] > '9')"));
      expect(v, contains('(Length(V) = 0) or (Length(V) > 5)'));
      expect(v, contains('(N >= {#PortMerePlancher}) and (N <= {#PortMerePlafond})'));
      // Simulation de la règle Pascal en Dart, comparée à portMereLu sur des cas limites.
      bool pascal(String s) => RegExp(r'^\d{1,5}$').hasMatch(s) && int.parse(s) >= portMerePlancher && int.parse(s) <= portMerePlafond;
      for (final s in ['9000', '1024', '1023', '65535', '65536', '', 'abc', '90 00', '0', '99999']) {
        expect(pascal(s), portMereLu(s) != null, reason: s);
      }
    });

    test('le port est écrit dans config-clinique.json (clé port) sur un poste mère seulement, à côté du relais', () {
      final e = corps('procedure EcrireConfigClinique');
      expect(e, contains("if EstMere() and PortValide(PortSaisi()) then"));
      expect(e, contains("'\"port\": ' + PortSaisi()"));
      expect(e, contains("'\"relais\": \"' + A + '\"'"));
      expect(e, contains("{app}\\config-clinique.json"));
    });
  });

  group('rôle de ce poste', () {
    test('page « Rôle de ce poste » : mère ou fileul ; /MERE=1 en silencieux ; les pages de la mère sautées pour un fileul', () {
      expect(iss, contains("'Role de ce poste'"));
      expect(corps('function EstMere'), contains("{param:MERE|0}"));
      final saut = corps('function ShouldSkipPage');
      expect(saut, contains('PagePort.ID'));
      expect(saut, contains('PageOptionsMere.ID'));
      expect(saut, contains('Result := not EstMere();'));
    });
  });

  group('règle du pare-feu', () {
    test('case « Autoriser les autres postes de la clinique à joindre cette mère », cochée, pour un poste mère seulement ; /PAREFEU=0', () {
      expect(iss, contains("'Autoriser les autres postes de la clinique a joindre cette ' + Mere()"));
      expect(iss, contains('PageOptionsMere.Values[0] := True;'));
      final d = corps('function PareFeuDemande');
      expect(d, contains('if not EstMere() then'));
      expect(d, contains("{param:PAREFEU|1}"));
    });

    test('la règle utilise le PORT SAISI, entrante, TCP, profil PRIVÉ seulement, nommée comme à l’écran', () {
      final r = corps('procedure PoserReglePareFeu');
      expect(r, contains('Port := PortSaisi();'));
      expect(r, contains("'advfirewall firewall add rule name=\"' + NomRegleDuPort(Port) + '\" dir=in action=allow protocol=TCP localport=' + Port + ' profile=private'"));
      expect(iss, isNot(contains('profile=public')));
      expect(iss, isNot(contains('profile=any')));
      // Le nom : « SIGH-CBG, poste mère (port N) », accent compris (#$00E8 = è), le même que l'écran « Réseau local ».
      expect(corps('function NomRegleDuPort'), contains("'SIGH-CBG, poste ' + Mere() + ' (port ' + Port + ')'"));
      expect(corps('function Mere'), contains("'m' + #\$00E8 + 're'"));
      expect(mrcNomReglePareFeu('9000'), 'SIGH-CBG, poste mère (port 9000)');
      expect(mrcCommandePareFeu('9123'), 'netsh advfirewall firewall add rule name="SIGH-CBG, poste mère (port 9123)" dir=in action=allow protocol=TCP localport=9123 profile=private');
    });

    test('supprimée à la désinstallation (port saisi substitué) ; un échec de pose n’arrête pas l’installation et se dit à la fin', () {
      expect(iss, contains('[UninstallRun]'));
      expect(iss, contains('Parameters: "advfirewall firewall delete rule name=""{code:NomReglePareFeu}"""'));
      expect(corps('function NomReglePareFeu'), contains('NomRegleDuPort(PortSaisi())'));
      expect(corps('procedure PoserReglePareFeu'), contains('Avertir('));
      final etapes = corps('procedure CurStepChanged');
      expect(etapes, contains('if PareFeuDemande() then'));
      expect(etapes, contains('(CurStep = ssDone) and (AvertissementsReseau <> \'\')'));
    });
  });

  group('démarrage automatique de la mère', () {
    test('tâche planifiée « SIGH-CBG, poste mère » : à l’ouverture de session, relancée chaque minute 3 fois, sans droits d’administration, fenêtre réduite', () {
      final t = corps('procedure PoserTacheMere');
      expect(t, contains('New-ScheduledTaskTrigger -AtLogOn'));
      expect(t, contains('-RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)'));
      expect(t, contains('-RunLevel Limited'));
      expect(t, contains("{app}\\{#AppExeName}"));
      expect(t, contains("-Argument ''${argumentsDemarrageReduit.first}''"));
      expect(t, contains('-ExecutionTimeLimit (New-TimeSpan -Seconds 0)'));
      expect(t, contains('Avertir('));
      expect(corps('function NomTacheMere'), contains("'SIGH-CBG, poste ' + Mere()"));
    });

    test('cochée par défaut sur un poste mère, absente sur un fileul ; /DEMARRAGE=0 ; supprimée à la désinstallation', () {
      expect(iss, contains('PageOptionsMere.Values[1] := True;'));
      final d = corps('function DemarrageDemande');
      expect(d, contains('if not EstMere() then'));
      expect(d, contains("{param:DEMARRAGE|1}"));
      expect(iss, contains('Parameters: "/Delete /TN ""{code:NomTacheMere}"" /F"'));
      expect(corps('procedure CurStepChanged'), contains('if DemarrageDemande() then'));
    });
  });

  test('le script reste en CRLF', () {
    final b = File('installer/sigh_poste.iss').readAsBytesSync();
    var lf = 0, crlf = 0;
    for (var i = 0; i < b.length; i++) {
      if (b[i] == 10) {
        lf++;
        if (i > 0 && b[i - 1] == 13) crlf++;
      }
    }
    expect(crlf, lf);
  });
}
