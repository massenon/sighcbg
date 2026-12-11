import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/import/selecteurs_import.dart' show FichierChoisi;
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/cfg/cfg_sonorisation.dart';
import 'package:sigh_poste/sonorisation/branchements_sonorisation.dart';
import 'package:sigh_poste/sonorisation/sonorisation_poste.dart';

import 'aide_polices.dart';
import 'm14_aide.dart';

/// Un WAV PCM 16 bits mono minimal (rampe), pour les essais : aucune voix réelle n'est lue ici.
Uint8List wavDeTest({int echantillons = 800, int frequence = 22050}) {
  final n = echantillons * 2;
  final b = BytesBuilder();
  void u32(int v) => b.add([v & 255, (v >> 8) & 255, (v >> 16) & 255, (v >> 24) & 255]);
  void u16(int v) => b.add([v & 255, (v >> 8) & 255]);
  b.add('RIFF'.codeUnits);
  u32(36 + n);
  b.add('WAVEfmt '.codeUnits);
  u32(16);
  u16(1);
  u16(1);
  u32(frequence);
  u32(frequence * 2);
  u16(2);
  u16(16);
  b.add('data'.codeUnits);
  u32(n);
  for (var i = 0; i < echantillons; i++) {
    u16(1000 + i * 10);
  }
  return b.toBytes();
}

typedef Appel = ({String exe, List<String> args});

class Banc {
  Banc({this.nom = 'Clinique Exemple', this.codeRetour = 0, this.avecClip = true, DateTime? t0}) : maintenant = t0 ?? DateTime(2026, 12, 2, 10, 0) {
    dossier = Directory.systemTemp.createTempSync('sigh_son_');
    s = SonorisationPoste(
      dossier: dossier.path,
      dossierTemporaire: dossier.path,
      horloge: () => maintenant,
      nomClinique: () => nom,
      windows: true,
      linux: false,
      lanceur: (exe, args, d) async {
        appels.add((exe: exe, args: args));
        return (code: codeRetour, sortie: '');
      },
      chargerLivre: (code) async => avecClip ? wavDeTest() : null,
      chargerManifeste: () async => jsonEncode({
            'clips': {'accueil_bienvenue': 'Soyez les bienvenus à la Clinique Exemple.', 'stock_rupture': 'Attention, un produit est en rupture de stock.'}
          }),
    );
  }
  late final Directory dossier;
  late final SonorisationPoste s;
  final String nom;
  final int codeRetour;
  final bool avecClip;
  DateTime maintenant;
  final List<Appel> appels = [];
  void fin() => dossier.deleteSync(recursive: true);
}

void main() {
  setUpAll(chargerPolices);
  final choisirWavInitial = EcranSonorisation.choisirWav;
  tearDown(() {
    ToastsSigh.viderPourTests();
    SonorisationPoste.courant = null;
    EcranSonorisation.choisirWav = choisirWavInitial;
  });

  group('service : ordre de résolution des voix', () {
    test('clip livré lu par SoundPlayer quand sa phrase est celle d’aujourd’hui', () async {
      final b = Banc();
      addTearDown(b.fin);
      final r = await b.s.dire('stock_rupture');
      expect(r.jouee, isTrue);
      expect(r.source, 'livre');
      expect(b.appels.single.exe, 'powershell');
      expect(b.appels.single.args.last, contains('SoundPlayer'));
      expect(File('${b.dossier.path}${Platform.pathSeparator}sigh_voix_stock_rupture.wav').existsSync(), isTrue);
    });

    test('le nom de la clinique a changé : le clip de bienvenue est périmé, la synthèse parle avec le NOUVEAU nom', () async {
      final b = Banc(nom: 'Clinique Autre');
      addTearDown(b.fin);
      final r = await b.s.dire('accueil_bienvenue');
      expect(r.source, 'synthese');
      expect(b.appels.single.args.last, contains('System.Speech'));
      expect(b.appels.single.args.last, contains('Soyez les bienvenus à la Clinique Autre.'));
      expect(await b.s.sourceDe('stock_rupture'), 'livre', reason: 'une phrase sans identité garde son clip');
    });

    test('un événement sans clip livré (absent du manifeste) est dit en synthèse', () async {
      final b = Banc();
      addTearDown(b.fin);
      expect((await b.s.dire('sync_terminee')).source, 'synthese');
    });

    test('un enregistrement personnalisé PREND LE PAS ; « rétablir » rend la voix livrée', () async {
      final b = Banc();
      addTearDown(b.fin);
      expect(b.s.importer('stock_rupture', wavDeTest(echantillons: 1200)), isNull);
      expect(b.s.aEnregistrementPersonnalise('stock_rupture'), isTrue);
      expect(await b.s.sourceDe('stock_rupture'), 'enregistrement');
      expect((await b.s.dire('stock_rupture')).source, 'enregistrement');
      expect(b.s.retablir('stock_rupture'), isTrue);
      expect(await b.s.sourceDe('stock_rupture'), 'livre');
    });

    test('import refusé en nommant : pas un WAV, événement inconnu', () {
      final b = Banc();
      addTearDown(b.fin);
      expect(b.s.importer('stock_rupture', Uint8List.fromList(utf8.encode('pas un wav')))!.code, 'SON_WAV_ILLISIBLE');
      expect(b.s.importer('code_inconnu', wavDeTest())!.code, sonRefusEvenement);
      expect(b.s.aEnregistrementPersonnalise('stock_rupture'), isFalse);
      expect(b.s.fichierPersonnalise('../evasion'), isNull, reason: 'un code ne sort jamais du dossier des voix');
    });

    test('sans moteur ni périphérique : silence, journal, JAMAIS d’exception', () async {
      final b = Banc(codeRetour: 1);
      addTearDown(b.fin);
      final r = await b.s.dire('stock_rupture');
      expect(r.jouee, isFalse);
      expect(r.source, 'aucune');
      expect(b.s.journal.any((l) => l.contains('silencieuse')), isTrue);
    });

    test('un lanceur qui lève une exception ne remonte rien', () async {
      final s = SonorisationPoste(
          dossier: null, windows: true, linux: false, lanceur: (e, a, d) async => throw StateError('boom'), chargerLivre: (c) async => null, chargerManifeste: () async => null, nomClinique: () => 'X');
      expect((await s.dire('stock_rupture')).jouee, isFalse);
    });
  });

  group('service : règles du domaine appliquées', () {
    test('anti-rafale : la deuxième annonce identique en 10 s est tue, une autre passe, et la première repasse après le délai', () async {
      final b = Banc();
      addTearDown(b.fin);
      expect((await b.s.dire('caisse_alerte')).jouee, isTrue);
      b.maintenant = b.maintenant.add(const Duration(seconds: 10));
      expect((await b.s.dire('caisse_alerte')).raison, RaisonSon.antiRafale);
      expect((await b.s.dire('sync_terminee')).jouee, isTrue);
      b.maintenant = b.maintenant.add(const Duration(seconds: 25));
      expect((await b.s.dire('caisse_alerte')).jouee, isTrue);
      expect(b.appels.length, 3);
    });

    test('plage silencieuse (22:00–06:00 par défaut), sourdine, événement désactivé : aucun processus lancé', () async {
      final b = Banc(t0: DateTime(2026, 12, 2, 23, 30));
      addTearDown(b.fin);
      expect((await b.s.dire('caisse_alerte')).raison, RaisonSon.plageSilencieuse);
      b.maintenant = DateTime(2026, 12, 3, 7, 0);
      expect(b.s.enregistrer(b.s.reglages.avec(sourdine: true)), isEmpty);
      expect((await b.s.dire('caisse_alerte')).raison, RaisonSon.sourdine);
      expect(b.s.enregistrer(const ReglagesSonorisation().avecEvenement('caisse_alerte', false)), isEmpty);
      expect((await b.s.dire('caisse_alerte')).raison, RaisonSon.evenementDesactive);
      expect(b.appels, isEmpty);
    });

    test('critique : l’annonce passe malgré la plage silencieuse, la sourdine et la rafale ; l’événement désactivé la tait encore', () async {
      final b = Banc(t0: DateTime(2026, 12, 2, 23, 30));
      addTearDown(b.fin);
      expect((await b.s.dire('stock_rupture')).jouee, isTrue, reason: 'nuit');
      expect(b.s.enregistrer(b.s.reglages.avec(sourdine: true)), isEmpty);
      b.maintenant = b.maintenant.add(const Duration(seconds: 2));
      expect((await b.s.dire('stock_rupture')).jouee, isTrue, reason: 'sourdine et rafale');
      expect(b.appels.length, 2);
      expect(b.s.enregistrer(b.s.reglages.avecEvenement('stock_rupture', false)), isEmpty);
      expect((await b.s.dire('stock_rupture')).raison, RaisonSon.evenementDesactive);
    });

    test('plancher de volume des critiques (03/12/2026) : une critique réglée à 20 % se dit à 50 %, une alerte importante reste à 20 %', () async {
      final b = Banc(avecClip: false, t0: DateTime(2026, 12, 2, 10, 0));
      addTearDown(b.fin);
      expect(b.s.enregistrer(const ReglagesSonorisation(volume: 20)), isEmpty);
      expect((await b.s.dire('stock_rupture')).jouee, isTrue);
      expect(b.appels.last.args.last, contains(r'$s.Volume = 50'));
      expect((await b.s.dire('caisse_alerte')).jouee, isTrue);
      expect(b.appels.last.args.last, contains(r'$s.Volume = 20'));
      expect(b.s.enregistrer(const ReglagesSonorisation(volume: 0)), isEmpty);
      b.maintenant = b.maintenant.add(const Duration(minutes: 5));
      expect((await b.s.dire('stock_rupture')).jouee, isTrue, reason: 'volume 0 : relevé au plancher pour une critique');
      expect(b.appels.last.args.last, contains(r'$s.Volume = 50'));
    });

    test('« Écouter » joue malgré la sourdine et la plage silencieuse', () async {
      final b = Banc(t0: DateTime(2026, 12, 2, 23, 30));
      addTearDown(b.fin);
      b.s.enregistrer(const ReglagesSonorisation(sourdine: true));
      expect((await b.s.ecouter('stock_rupture')).jouee, isTrue);
    });

    test('les réglages sont versionnés par date, écrits au dossier du poste, relus par un autre service ; volume hors bornes refusé', () async {
      final b = Banc();
      addTearDown(b.fin);
      expect(b.s.reglages.volume, 70);
      expect(b.s.enregistrer(const ReglagesSonorisation(volume: 120)).single.code, sonRefusVolume);
      expect(b.s.versions, isEmpty);
      expect(b.s.enregistrer(const ReglagesSonorisation(volume: 40), auteur: 'admin'), isEmpty);
      b.maintenant = b.maintenant.add(const Duration(days: 1));
      expect(b.s.enregistrer(const ReglagesSonorisation(volume: 90)), isEmpty);
      expect(b.s.versions.length, 2, reason: 'on ajoute, on n’écrase pas');
      final relu = SonorisationPoste(dossier: b.dossier.path, horloge: () => b.maintenant);
      expect(relu.reglages.volume, 90);
      expect(SonorisationPoste(dossier: b.dossier.path, horloge: () => DateTime(2026, 12, 2, 11)).reglages.volume, 40, reason: 'la version du jour, pas celle de demain');
    });

    test('le volume est appliqué aux échantillons du WAV (copie), 100 % laisse le fichier tel quel', () {
      final wav = wavDeTest();
      final moitie = appliquerVolume(wav, 50);
      final i = lireEnteteWav(wav)!;
      final a = ByteData.sublistView(wav).getInt16(i.debut + 20, Endian.little);
      final c = ByteData.sublistView(moitie).getInt16(i.debut + 20, Endian.little);
      expect(c, (a * 0.5).round());
      expect(identical(appliquerVolume(wav, 100), wav), isTrue);
      expect(ByteData.sublistView(wav).getInt16(i.debut + 20, Endian.little), a, reason: 'l’original n’est pas modifié');
    });
  });

  group('branchements', () {
    test('une alerte du centre devient un événement générique, jamais un détail', () {
      String e(String source, String priorite, [String cle = 'x']) => evenementSonoreDeAlerte(source: source, cle: cle, priorite: priorite);
      expect(e('stock_seuil', 'critique'), 'stock_rupture');
      expect(e('stock_seuil', 'important'), 'stock_seuil');
      expect(e('lots_peremption', 'important'), 'stock_peremption');
      expect(e('mecef_rejet', 'important'), 'facture_rejetee');
      expect(e('labo_a_traiter', 'important'), 'labo_nouvelle_demande');
      expect(e('pta_retard', 'information'), 'notification_recue');
      expect(e('echeance_fiscale', 'critique'), 'alerte_critique');
      for (final src in ['stock_seuil', 'lots_peremption', 'mecef_rejet', 'labo_a_traiter', 'labo_a_saisir', 'sync_a_arbitrer']) {
        for (final p in ['information', 'important', 'critique']) {
          expect(evenementSonore(e(src, p)), isNotNull, reason: '$src/$p');
        }
      }
    });

    test('annoncerAlertes : la rupture passe avant la notification et rien ne dit le nom d’un produit', () async {
      final b = Banc();
      addTearDown(b.fin);
      annoncerAlertes([(source: 'pta_retard', cle: 'a', priorite: 'information'), (source: 'stock_seuil', cle: 'stock:P-1', priorite: 'critique')], service: b.s);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(b.appels.length, 2);
      final tout = b.appels.map((a) => a.args.last).join(' ');
      expect(tout, isNot(contains('P-1')));
      expect(b.s.journal.where((l) => l.contains('inconnu')), isEmpty);
    });

    test('sortie finalisée : annoncée après l’amorçage seulement, et seulement au profil qui facture', () async {
      final b = Banc();
      addTearDown(b.fin);
      final m = Magasin({
        'admissions': [
          {'id': 'A1', 'statut': 'sortie'},
          {'id': 'A2', 'statut': 'hospitalise'},
        ],
        'rendezvous': <Map<String, Object?>>[],
      });
      var facture = true;
      final br = BrancheSonorisation(m, b.s, horloge: () => b.maintenant, peutFacturer: () => facture, peutVoirRendezVous: () => true)..demarrer(minuteur: false);
      addTearDown(br.arreter);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(b.appels, isEmpty, reason: 'ce qui existe à l’ouverture n’est pas annoncé');
      m.collection('admissions').mettreAJour('A2', {'statut': 'sortie'});
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(b.appels.length, 1);
      expect(b.appels.single.args.last, contains('Une sortie de patient est à facturer.'));
      facture = false;
      b.maintenant = b.maintenant.add(const Duration(minutes: 5));
      m.collection('admissions').inserer({'id': 'A3', 'statut': 'sortie'});
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(b.appels.length, 1, reason: 'un poste qui ne facture pas n’entend pas cette annonce');
    });

    test('rappel de rendez-vous : une seule annonce dans la fenêtre, jamais pour un rendez-vous annulé ou lointain', () async {
      final b = Banc();
      addTearDown(b.fin);
      final m = Magasin({
        'admissions': <Map<String, Object?>>[],
        'rendezvous': [
          {'id': 'R1', 'statut': 'actif', 'date': b.maintenant.add(const Duration(minutes: 10)).toIso8601String()},
          {'id': 'R2', 'statut': 'annule', 'date': b.maintenant.add(const Duration(minutes: 5)).toIso8601String()},
          {'id': 'R3', 'statut': 'actif', 'date': b.maintenant.add(const Duration(hours: 3)).toIso8601String()},
        ],
      });
      final br = BrancheSonorisation(m, b.s, horloge: () => b.maintenant, peutFacturer: () => true, peutVoirRendezVous: () => true)..demarrer(minuteur: false);
      addTearDown(br.arreter);
      br.verifierRendezVous();
      br.verifierRendezVous();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(b.appels.length, 1);
      expect(b.appels.single.args.last, isNot(contains('R1')));
      // L'avance est un réglage du poste : à 0, aucun rappel.
      b.s.enregistrer(const ReglagesSonorisation(rappelRendezVousMinutes: 0));
      b.maintenant = b.maintenant.add(const Duration(minutes: 5));
      m.collection('rendezvous').inserer({'id': 'R4', 'statut': 'actif', 'date': b.maintenant.add(const Duration(minutes: 3)).toIso8601String()});
      br.verifierRendezVous();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(b.appels.length, 1);
    });
  });

  group('écran « Sonorisation »', () {
    test('droits : administrateur système et Direction ; absent pour un médecin', () {
      expect(donneesNav.matrice.peutVoir('admin', DonneesNavigation.ecranSonorisation), isTrue);
      expect(donneesNav.matrice.peutVoir('direction', DonneesNavigation.ecranSonorisation), isTrue);
      expect(donneesNav.matrice.peutVoir('medecin', DonneesNavigation.ecranSonorisation), isFalse);
      expect(donneesNav.manifeste.ecran(DonneesNavigation.ecranSonorisation)!.label, 'Sonorisation');
    });

    casM14('liste les événements, écoute, importe un WAV, rétablit, enregistre les réglages (versionnés)', (t) async {
      final b = Banc();
      addTearDown(b.fin);
      SonorisationPoste.courant = b.s;
      EcranSonorisation.choisirWav = () async => FichierChoisi('prise.wav', wavDeTest());
      await ouvrirM14(t, Magasin({}), 'cfg-sonorisation');
      expect(find.byKey(const Key('sonorisation:note-voix')), findsOneWidget);
      for (final e in catalogueSonore) {
        expect(find.byKey(Key('sonorisation:ligne-${e.code}')), findsOneWidget, reason: e.code);
      }
      expect(find.textContaining('Soyez les bienvenus à la Clinique Exemple.'), findsOneWidget);
      expect(find.byKey(const Key('sonorisation:retablir-stock_rupture')), findsNothing);
      expect(find.text('Critique : passe toujours'), findsNWidgets(2), reason: 'alerte_critique et stock_rupture'); expect(find.byKey(const Key('sonorisation:critique-notification_recue')), findsNothing);
      expect(find.byKey(const Key('sonorisation:actif-stock_rupture')), findsOneWidget, reason: 'l’activation par événement reste');
      expect(find.text('Alertes critiques : volume minimum 50 %'), findsOneWidget, reason: 'le plancher des critiques est dit à l’écran');

      await toucherM14(t, find.byKey(const Key('sonorisation:ecouter-stock_rupture')));
      await t.pump(const Duration(milliseconds: 100));
      expect(b.appels.length, 1);

      await toucherM14(t, find.byKey(const Key('sonorisation:importer-stock_rupture')));
      await t.pump(const Duration(milliseconds: 100));
      expect(b.s.aEnregistrementPersonnalise('stock_rupture'), isTrue);
      expect(find.byKey(const Key('sonorisation:retablir-stock_rupture')), findsOneWidget);
      expect(find.text('Enregistrement du poste'), findsOneWidget);

      await toucherM14(t, find.byKey(const Key('sonorisation:retablir-stock_rupture')));
      await t.pump(const Duration(milliseconds: 100));
      expect(b.s.aEnregistrementPersonnalise('stock_rupture'), isFalse);

      await toucherM14(t, find.byKey(const Key('sonorisation:actif-notification_recue')));
      await toucherM14(t, find.byKey(const Key('sonorisation:sourdine')));
      await toucherM14(t, find.byKey(const Key('sonorisation:enregistrer')));
      expect(b.s.reglages.actif('notification_recue'), isFalse);
      expect(b.s.reglages.sourdine, isTrue);
      expect(b.s.versions.length, 1);
    });

    casM14('une plage illisible est refusée en nommant, rien n’est enregistré', (t) async {
      final b = Banc();
      addTearDown(b.fin);
      SonorisationPoste.courant = b.s;
      await ouvrirM14(t, Magasin({}), 'cfg-sonorisation');
      await t.enterText(find.byKey(const Key('sonorisation:plage-0-debut')), '25:99');
      await t.pump();
      await toucherM14(t, find.byKey(const Key('sonorisation:enregistrer')));
      expect(b.s.versions, isEmpty);
      expect(find.textContaining('SON_PLAGE_INVALIDE'), findsWidgets);
    });
  });
}
