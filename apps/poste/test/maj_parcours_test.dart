// Le parcours guidé « Mise à jour du logiciel » au poste (Direction, 23/11/2026, BG 1 à BG 16) : un seul droit, copie exigée (COPIE_TROP_ANCIENNE), migration explicite et reprenable,
// le démarrage ne migre jamais seul, retour arrière mesuré, journal sans donnée de santé versé au journal d'audit.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/base_portable_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/maj_parcours_poste.dart';
import 'package:sigh_poste/donnees/maj_poste.dart';
import 'package:sigh_poste/donnees/persistance.dart';
import 'package:sigh_sync/sigh_sync.dart';
import 'aide_nettoyage.dart';

final cle = List<int>.generate(32, (i) => (i * 7 + 1) % 256);
Matcher refus(String code) => throwsA(isA<ErreurExport>().having((e) => e.code, 'code', code));

void main() {
  late Directory tmp;
  late DateTime maintenant;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('sigh-parcours-');
    maintenant = DateTime(2026, 11, 23, 22);
  });
  tearDown(() => supprimerTemp(tmp));

  PersistanceMemoire ancienne() => PersistanceMemoire({
        'patients': [
          {'id': 'P1', 'nom': 'X', 'telephone': null, 'statut': 'actif'},
          {'id': 'P2', 'nom': 'Y', 'email': null, 'statut': 'archive'},
        ],
        'factures': [
          {'id': 'F1', 'montant': 100}
        ],
      })
        ..meta = {'schema': 1, 'formeConstantes': Magasin.formeConstantes};

  MigrationExplicite migration(PersistanceMemoire p, {List<MigrationDonnees>? chaine, bool fileul = false, int heures = 24}) =>
      MigrationExplicite(persistance: p, dossierDonnees: tmp.path, ageMaxHeures: () => heures, copieEstExport: fileul, chaine: chaine ?? chaineAvecM002(), horloge: () => maintenant);

  void copieEtExportFaits({int age = 1}) {
    final pr = PreuvesPoste(tmp.path);
    pr.poser('sauvegarde', maintenant.subtract(Duration(hours: age)), verifiee: true, detail: 'avant-maj-x.enc');
    pr.poser('export', maintenant.subtract(Duration(hours: age)), verifiee: true, detail: 'sigh-maj-x.sghx');
  }

  group('migration explicite, pas à pas', () {
    test('sans le droit : refus nommé, rien n’est écrit', () async {
      final p = ancienne();
      copieEtExportFaits();
      await expectLater(migration(p).migrer(aLeDroit: false), refus('GESTE_RESERVE'));
      expect(p.meta['schema'], 1);
      expect(p.ecritures, isEmpty);
    });

    test('COPIE_TROP_ANCIENNE : plus de 24 h, refus nommé avec le bouton, journalisé, rien n’est migré', () async {
      final p = ancienne();
      copieEtExportFaits(age: 25);
      final e = await migration(p).migrer(aLeDroit: true).then<Object?>((_) => null, onError: (x) => x);
      expect(e, isA<ErreurExport>());
      expect((e as ErreurExport).code, 'COPIE_TROP_ANCIENNE');
      expect(e.refus.geste, majBoutonFaireCopie);
      expect(p.meta['schema'], 1, reason: 'aucun pas n’a eu lieu');
      expect(p.ecritures, isEmpty);
      final l = JournalMaj(tmp.path).enAttente();
      expect(l.single['evenement'], 'refusee');
      expect(l.single['code'], 'COPIE_TROP_ANCIENNE');
    });

    test('le délai est le réglage : 48 h accepte une copie de 30 h', () async {
      final p = ancienne();
      copieEtExportFaits(age: 30);
      final r = await migration(p, heures: 48).migrer(aLeDroit: true);
      expect(r.schemaApres, 2);
    });

    test('copie absente ou export absent : refus nommés', () async {
      await expectLater(migration(ancienne()).migrer(aLeDroit: true), refus('COPIE_ABSENTE'));
      PreuvesPoste(tmp.path).poser('sauvegarde', maintenant, verifiee: true);
      await expectLater(migration(ancienne()).migrer(aLeDroit: true), refus('EXPORT_ABSENT'));
    });

    test('M002 : champs nuls retirés, noms archivés, aucune fiche perdue, forme d’origine rangée, journal sans valeur', () async {
      final p = ancienne();
      copieEtExportFaits();
      final r = await migration(p).migrer(aLeDroit: true);
      expect((r.schemaAvant, r.schemaApres), (1, 2));
      expect(r.pasFaits, [2]);
      expect(r.controleOk, isTrue);
      expect(r.comptesAvant, r.comptesApres);
      expect(p.contenu['patients']![0].containsKey('telephone'), isFalse);
      expect(p.contenu['patients']!, hasLength(2), reason: 'archivées comprises (RG-14)');
      expect(p.avantMigration[2]!['patients']![0].containsKey('telephone'), isTrue, reason: 'non destructive : la forme d’origine est rangée');
      expect(p.meta['schema'], 2);
      final j = (p.meta['migrations'] as List).single as Map;
      expect(j['nomsArchives'], {'patients': ['email', 'telephone']});
      final lignes = JournalMaj(tmp.path).enAttente();
      expect(lignes.map((l) => '${l['etape']}/${l['evenement']}'), ['migration/debut', 'migration/pas', 'controle/conforme']);
      expect(lignes.every(majLigneJournalSure), isTrue);
      expect(jsonEncode(lignes), isNot(contains('"X"')), reason: 'aucune valeur de fiche au journal');
      expect(migration(p).interrompue, isFalse);
    });

    test('ARRÊT MAXIMAL : durée de migration mesurée et comparée au réglage (alerte non bloquante), écrite au journal', () async {
      final p = ancienne();
      copieEtExportFaits();
      var t = maintenant;
      final m = MigrationExplicite(
          persistance: p, dossierDonnees: tmp.path, ageMaxHeures: () => 24, copieEstExport: false, arretMaxMinutes: () => 5, horloge: () {
        t = t.add(const Duration(minutes: 3));
        return t;
      });
      final r = await m.migrer(aLeDroit: true);
      expect(r.controleOk, isTrue);
      expect(r.duree, greaterThan(const Duration(minutes: 5)));
      expect(r.alerteArret?.code, 'ARRET_TROP_LONG');
      expect(JournalMaj(tmp.path).enAttente().any((l) => l['evenement'] == 'duree_trop_longue' && l['code'] == 'ARRET_TROP_LONG'), isTrue);
    });

    // 24/11/2026 (module RH, lot 3) : le schéma courant passe à 3 ; un poste neuf naît en version 3.
    test('un poste en version 1 migre explicitement ; un poste NEUF naît en version courante (3) sans migration', () async {
      expect(schemaDonneesCourant, 3);
      final vieux = ancienne();
      final m = Magasin({'patients': []}, 'POSTE');
      await expectLater(m.brancherPersistance(vieux, delai: Duration.zero, migrer: false), throwsA(isA<ErreurSchemaDonnees>().having((e) => e.code, 'code', 'MIGRATION_A_LANCER')));
      expect(vieux.meta['schema'], 1, reason: 'rien n’est écrit au démarrage');
      final neuf = PersistanceMemoire();
      await Magasin({'patients': []}, 'POSTE').brancherPersistance(neuf, delai: Duration.zero, migrer: false);
      expect(neuf.meta['schema'], 3);
      expect(neuf.avantMigration, isEmpty);
      expect((neuf.meta['migrations'] as List?) ?? const [], isEmpty, reason: 'aucune migration jouée');
    });

    test('idempotente : relancée sur un magasin déjà migré, elle ne fait aucun pas', () async {
      final p = ancienne();
      copieEtExportFaits();
      await migration(p).migrer(aLeDroit: true);
      final ecr = p.ecritures.length;
      final r = await migration(p).migrer(aLeDroit: true);
      expect(r.pasFaits, isEmpty);
      expect(p.ecritures.length, ecr);
    });

    test('REPRENABLE : un pas qui échoue laisse le schéma au dernier pas fait ; la relance reprend là, sans rejouer le pas fini', () async {
      final p = ancienne();
      copieEtExportFaits();
      var casse = true;
      var appels2 = 0;
      final m3 = MigrationDonnees(
          numero: 3,
          nom: 'exemple-3',
          libelle: 'Exemple n° 3',
          appliquer: (c, ctx) {
            if (casse) throw StateError('coupure');
            return const SortieMigration({}, {'ok': 1});
          });
      final m2 = MigrationDonnees(
          numero: 2,
          nom: migrationM002.nom,
          libelle: migrationM002.libelle,
          appliquer: (c, ctx) {
            appels2++;
            return migrationM002.appliquer(c, ctx);
          });
      final chaine = [migrationsDonnees.first, m2, m3];
      await expectLater(migration(p, chaine: chaine).migrer(aLeDroit: true), throwsA(isA<StateError>()));
      expect(p.meta['schema'], 2, reason: 'le pas 2 est acquis, le 3 non');
      expect(migration(p, chaine: chaine).interrompue, isTrue, reason: 'l’écran propose de reprendre');
      casse = false;
      final r = await migration(p, chaine: chaine).migrer(aLeDroit: true);
      expect(r.pasFaits, [3]);
      expect(appels2, 1, reason: 'le pas 2 n’a pas été rejoué');
      expect(r.schemaApres, 3);
      expect(migration(p, chaine: chaine).interrompue, isFalse);
      final lignes = JournalMaj(tmp.path).enAttente();
      expect(lignes.where((l) => l['evenement'] == 'reprise'), hasLength(1));
      expect(lignes.where((l) => l['evenement'] == 'pas' && l['ok'] == false), hasLength(1));
    });

    test('un magasin plus récent que le logiciel est refusé, nommé, rien n’est écrit', () async {
      final p = ancienne()..meta = {'schema': 9};
      copieEtExportFaits();
      await expectLater(migration(p).migrer(aLeDroit: true), throwsA(isA<ErreurSchemaDonnees>().having((e) => e.code, 'code', 'SCHEMA_PLUS_RECENT')));
      expect(p.ecritures, isEmpty);
    });

    test('le contrôle voit une fiche perdue : le rapport nomme l’écart', () async {
      final p = ancienne();
      copieEtExportFaits();
      final destructive = MigrationDonnees(
          numero: 2, nom: 'perd', libelle: 'perd une fiche', appliquer: (c, ctx) => SortieMigration({'factures': <Map<String, Object?>>[]}, const {}));
      final r = await migration(p, chaine: [migrationsDonnees.first, destructive]).migrer(aLeDroit: true);
      expect(r.controleOk, isFalse);
      expect(r.ecarts['factures'], [1, 0]);
      expect(JournalMaj(tmp.path).enAttente().last['code'], 'CONTROLE_MIGRATION_ECART');
      expect(migration(p).interrompue, isTrue, reason: 'le contrôle en écart ne ferme pas la migration');
    });

    test('le format de la mère est posé APRÈS le contrôle, par le rappel', () async {
      final p = ancienne();
      copieEtExportFaits();
      final poses = <int>[];
      final m = MigrationExplicite(
          persistance: p, dossierDonnees: tmp.path, ageMaxHeures: () => 24, copieEstExport: false, chaine: chaineAvecM002(), horloge: () => maintenant, apresMigration: (s) async => poses.add(s));
      await m.migrer(aLeDroit: true);
      expect(poses, [2]);
    });
  });

  group('le démarrage ne migre jamais seul (BG 4)', () {
    test('format plus ancien : MIGRATION_A_LANCER, rien n’est écrit ; format courant : s’ouvre ; test de données : migre par défaut', () async {
      final vieux = PersistanceMemoire({
        'patients': [
          {'id': 'P1', 'nom': 'X'}
        ]
      })
        ..meta = {'schema': 0};
      final m = Magasin({'patients': []}, 'POSTE');
      await expectLater(
          m.brancherPersistance(vieux, delai: Duration.zero, migrer: false), throwsA(isA<ErreurSchemaDonnees>().having((e) => e.code, 'code', 'MIGRATION_A_LANCER')));
      expect(vieux.ecritures, isEmpty);
      expect(vieux.meta['schema'], 0);
      final courant = PersistanceMemoire({
        'patients': [
          {'id': 'P1', 'nom': 'X'}
        ]
      })
        ..meta = {'schema': schemaDonneesCourant, 'formeConstantes': Magasin.formeConstantes};
      await Magasin({'patients': []}, 'POSTE').brancherPersistance(courant, delai: Duration.zero, migrer: false);
      await Magasin({'patients': []}, 'POSTE').brancherPersistance(vieux, delai: Duration.zero);
      expect(vieux.meta['schema'], schemaDonneesCourant, reason: 'les tests de données gardent la migration à l’ouverture');
    });
  });

  group('journal versé au journal d’audit au démarrage suivant (BG 11)', () {
    test('chaque ligne devient une entrée d’audit sans donnée de santé ; le fichier est rangé, jamais supprimé ; une ligne altérée est écartée', () async {
      final j = JournalMaj(tmp.path, horloge: () => maintenant);
      j.evenement('copie', 'faite', copie: 'avant-maj-2026.enc', ok: true);
      j.evenement('migration', 'pas', pas: 2, schemaAvant: 1, schemaApres: 2, comptes: {'patients': 120});
      j.fichier.writeAsStringSync('${jsonEncode({'le': 'x', 'etape': 'x', 'evenement': 'x', 'patient': 'Dupont Marie'})}\n', mode: FileMode.append);
      final m = Magasin({'patients': []}, 'POSTE');
      await m.brancherPersistance(PersistanceMemoire(), delai: Duration.zero);
      expect(j.verser(m), 2);
      final audit = m.collection('audit').toutes;
      expect(audit.where((a) => '${a['action']}'.startsWith('Mise à jour du logiciel : migration')), hasLength(1));
      expect(audit.any((a) => '${a['action']}'.contains('écartées')), isTrue);
      expect(jsonEncode(audit), isNot(contains('Dupont')));
      expect(j.fichier.existsSync(), isFalse);
      expect(Directory('${tmp.path}/maj').listSync().whereType<File>().where((f) => f.path.contains('journal.verse-')), hasLength(1));
      expect(j.verser(m), 0, reason: 'une seconde fois, rien à verser');
    });
  });

  group('parcours dans l’application : un seul droit, copie, export, retour arrière', () {
    Future<(Magasin, ParcoursMiseAJour)> monter({bool Function(String)? peut, String role = 'fileul', Duration pas = Duration.zero, int retourMin = 30, int arretMax = 60}) async {
      final m = Magasin({'patients': [{'id': 'P1', 'statut': 'actif', 'nom': 'X'}]}, 'POSTE');
      await m.brancherPersistance(PersistanceMemoire(), delai: Duration.zero);
      bool p(String g) => peut == null ? true : peut(g);
      var t = maintenant;
      DateTime h() {
        final r = t;
        t = t.add(pas);
        return r;
      }
      final b = ServiceBasePortable(magasin: m, dossierDonnees: tmp.path, role: () => role, cleClinique: () async => cle, peut: p, horloge: h);
      final s = ServiceMiseAJour(magasin: m, dossierDonnees: tmp.path, base: b, role: () => role, peut: p, versionCourante: '0.1.0', horloge: h);
      return (m, ParcoursMiseAJour(magasin: m, dossierDonnees: tmp.path, base: b, prep: s, role: () => role, peut: p, ageMaxHeures: () => 24, retourArriereMinutes: () => retourMin, arretMaxMinutes: () => arretMax, horloge: h));
    }

    test('sans `lancer_mise_a_jour`, tout est refusé, même avec l’ancien droit d’exporter', () async {
      final (_, pa) = await monter(peut: (g) => g != gesteLancerMiseAJour);
      await expectLater(pa.faireCopie(), refus('GESTE_RESERVE'));
      await expectLater(pa.exporter(), refus('GESTE_RESERVE'));
      await expectLater(pa.preparerRetourArriere(), refus('GESTE_RESERVE'));
      await expectLater(pa.basculerRetourArriere(motif: 'retour arrière après essai'), refus('GESTE_RESERVE'));
      expect(pa.etat().peutLancer, isFalse);
    });

    test('UN SEUL droit suffit : `lancer_mise_a_jour` sans `base_exporter` ni `base_importer`', () async {
      final (_, pa) = await monter(peut: (g) => g == gesteLancerMiseAJour);
      await pa.faireCopie();
      final r = await pa.exporter();
      expect(r.verifie, isTrue);
      expect(File(r.chemin).existsSync(), isTrue);
      expect(pa.etat().etapes.take(2).every((e) => e.statut == StatutEtapeMaj.fait), isTrue);
      expect(pa.etat().refusAvant, isEmpty);
    });

    test('l’export est CHIFFRÉ : sans la clé il ne se lit pas, le clair n’y figure pas', () async {
      final (_, pa) = await monter();
      final r = await pa.exporter();
      final octets = File(r.chemin).readAsBytesSync();
      expect(utf8.decode(octets, allowMalformed: true), isNot(contains('"nom":"X"')));
      await expectLater(ExportPortable.ouvrir(octets, List<int>.filled(32, 9)), throwsA(anything));
    });

    test('l’état dit COPIE_TROP_ANCIENNE avec le bouton quand la copie dépasse l’âge réglé', () async {
      final (_, pa) = await monter();
      await pa.faireCopie();
      await pa.exporter();
      maintenant = maintenant.add(const Duration(hours: 26));
      final (_, pa2) = await monter();
      final e = pa2.etat();
      expect(e.etapes.first.statut, StatutEtapeMaj.refuse);
      expect(e.etapes.first.refus?.code, 'COPIE_TROP_ANCIENNE');
      expect(e.etapes.first.refus?.geste, majBoutonFaireCopie);
    });

    test('RETOUR ARRIÈRE : la copie vérifiée est restaurée dans un dossier neuf, durée mesurée, puis bascule guidée programmée', () async {
      final (_, pa) = await monter();
      await pa.exporter();
      final r = await pa.preparerRetourArriere();
      expect(Directory('${r.dossierNeuf}/magasin').existsSync(), isTrue);
      expect(File('${r.dossierNeuf}/IMPORT.json').existsSync(), isTrue);
      expect(r.verdict.dansLeDelai, isTrue);
      expect(pa.etat().retourEnAttente, r.dossierNeuf);
      // L'ancien magasin n'est pas touché tant que la bascule n'est pas lancée.
      expect(File('${tmp.path}/${ServiceBasePortable.fichierMiseEnService}').existsSync(), isFalse);
      await expectLater(pa.basculerRetourArriere(motif: 'court'), refus('MOTIF_OBLIGATOIRE'));
      await pa.basculerRetourArriere(motif: 'la migration a donné un écart de comptes');
      expect(File('${tmp.path}/${ServiceBasePortable.fichierMiseEnService}').existsSync(), isTrue, reason: 'appliquée au démarrage suivant : l’ancien magasin est renommé, jamais supprimé');
      expect(pa.etat().retourEnAttente, isNull);
      final j = pa.journal.enAttente();
      expect(j.map((l) => '${l['etape']}/${l['evenement']}'), containsAll(['export/fait', 'retour/restauree', 'retour/bascule_programmee']));
      expect(j.every(majLigneJournalSure), isTrue);
    });

    test('RETOUR ARRIÈRE trop long : alerte nommée au journal et à l’écran, la restauration reste faite', () async {
      final (_, pa) = await monter(pas: const Duration(minutes: 20), retourMin: 30);
      await pa.exporter();
      final r = await pa.preparerRetourArriere();
      expect(r.verdict.dansLeDelai, isFalse);
      expect(r.verdict.alerte?.code, 'RETOUR_ARRIERE_TROP_LONG');
      expect(pa.journal.enAttente().last['code'], 'RETOUR_ARRIERE_TROP_LONG');
    });

    test('ARRÊT MAXIMAL : le réglage est dit dans l’état ; une restauration plus longue lève ARRET_TROP_LONG (non bloquante)', () async {
      final (_, pa) = await monter(pas: const Duration(minutes: 20), retourMin: 480, arretMax: 5);
      expect(pa.etat().arretMaxMinutes, 5);
      await pa.exporter();
      final r = await pa.preparerRetourArriere();
      expect(r.verdict.dansLeDelai, isTrue);
      expect(r.alerteArret?.code, 'ARRET_TROP_LONG');
      expect(pa.journal.enAttente().last['code'], 'ARRET_TROP_LONG');
      expect(File('${r.dossierNeuf}/IMPORT.json').existsSync(), isTrue, reason: 'la restauration reste faite');
    });

    test('sans copie à restaurer : refus nommé', () async {
      final (_, pa) = await monter();
      await expectLater(pa.preparerRetourArriere(), refus('COPIE_ABSENTE'));
    });
  });
}
