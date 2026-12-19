import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/config_clinique.dart';
import 'package:sigh_poste/core/graine_agents_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/persistance.dart';
import 'package:sigh_poste/modules/cfg/cfb_livraison.dart';

/// LES AGENTS POSÉS PAR L'INSTALLATEUR (Direction, 25/11/2026) : écrits une seule fois, jamais réécrits, jamais sans le fichier. Agent et compte FICTIFS.
void main() {
  mainSansJeu();
  late Directory dossier;
  setUp(() => dossier = Directory.systemTemp.createTempSync('graine-agents-'));
  tearDown(() => dossier.deleteSync(recursive: true));

  Magasin vide() => Magasin({'personnel': const [], 'utilisateurs': const [], 'identifiants': const [], 'audit': const []});

  void poser(Map<String, Object?> j) => File('${dossier.path}/${GraineAgentsPoste.fichier}').writeAsStringSync(jsonEncode(j));

  final graine = {
    'version': 1,
    'personnel': [
      {'id': 'AGT001', 'matricule': 'AGT001', 'nom': 'FICTIF', 'prenom': 'Agent', 'nomComplet': 'FICTIF Agent', 'fonction': 'rh', 'poste': 'Ressources humaines', 'service': 'Ressources humaines', 'statut': 'actif'},
    ],
    'utilisateurs': [
      {'id': 'USR1001', 'identifiant': 'agent.fictif', 'role': 'rh', 'employeId': 'AGT001', 'statut': 'actif', 'actif': true, 'doitChangerMotDePasse': true},
    ],
    'identifiants': [
      {'id': 'USR1001', 'utilisateurId': 'USR1001', 'hash': 'aGFzaA==', 'sel': 'c2Vs', 'doitChanger': true, 'echecs': 0},
    ],
  };

  test('sans le fichier : rien ; avec : le personnel, le compte et l’empreinte sont écrits UNE fois', () {
    final m = vide();
    expect(GraineAgentsPoste.appliquer(m, dossierExecutable: dossier.path), 0);
    poser(graine);
    expect(GraineAgentsPoste.appliquer(m, dossierExecutable: dossier.path), 3);
    expect(m.collection('personnel').parId('AGT001')!['fonction'], 'rh');
    expect(m.collection('utilisateurs').parId('USR1001')!['role'], 'rh');
    expect(m.collection('identifiants').parId('USR1001')!['doitChanger'], true);
    expect(GraineAgentsPoste.appliquer(m, dossierExecutable: dossier.path), 0, reason: 'un second démarrage n’écrit rien de plus');
    expect(m.collection('personnel').toutes.length, 1);
  });

  test('un agent archivé exprès ne revient pas, un compte modifié n’est pas réécrit', () {
    final m = vide();
    poser(graine);
    GraineAgentsPoste.appliquer(m, dossierExecutable: dossier.path);
    m.collection('personnel').archiver('AGT001');
    m.collection('utilisateurs').mettreAJour('USR1001', {'role': 'admin'});
    expect(GraineAgentsPoste.appliquer(m, dossierExecutable: dossier.path), 0);
    expect(m.collection('personnel').actives, isEmpty);
    expect(m.collection('utilisateurs').parId('USR1001')!['role'], 'admin');
  });

  test('un fichier illisible est ignoré sans faire échouer le démarrage, mais il est DIT au journal', () {
    File('${dossier.path}/${GraineAgentsPoste.fichier}').writeAsStringSync('{pas du json');
    final m = vide();
    expect(GraineAgentsPoste.appliquer(m, dossierExecutable: dossier.path), 0);
    expect(m.collection('audit').toutes.any((a) => '${a['action']}'.contains('NON posés')), true);
  });

  test('un compte dont l’identifiant existe déjà (admin) n’est pas réécrit et son empreinte n’est pas posée', () {
    final m = vide();
    m.collection('utilisateurs').inserer({'id': 'USR001', 'identifiant': 'agent.fictif', 'role': 'admin', 'statut': 'actif'}, prefixe: 'USR');
    poser(graine);
    expect(GraineAgentsPoste.appliquer(m, dossierExecutable: dossier.path), 1, reason: 'seule la fiche du personnel');
    expect(m.collection('identifiants').toutes, isEmpty);
    expect(m.collection('utilisateurs').toutes.length, 1);
    expect(m.collection('utilisateurs').parId('USR001')!['role'], 'admin');
  });
}

/// Démarrage d'une installation NEUVE « sans jeu » : le magasin se charge comme `main` (assets, épuration, persistance sur disque), la graine s'applique, le tout s'écrit,
/// et un second démarrage relit les mêmes fiches. Fichier de graine FICTIF.
void mainSansJeu() {
  test('poste neuf sans jeu : les fiches et les comptes sont créés puis relus au démarrage suivant', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final dossier = Directory.systemTemp.createTempSync('graine-neuf-');
    addTearDown(() {
      LivraisonJeu.sansJeu = false;
      dossier.deleteSync(recursive: true);
    });
    File('${dossier.path}/${GraineAgentsPoste.fichier}').writeAsStringSync(jsonEncode({
      'version': 1,
      'personnel': [
        for (var i = 1; i <= 3; i++)
          {'id': 'AGT00$i', 'matricule': 'XXX/PERS/000$i', 'nom': 'FICTIF$i', 'prenom': 'Agent', 'nomComplet': 'FICTIF$i Agent', 'fonction': 'rh', 'poste': 'RH', 'service': 'Ressources humaines', 'statut': 'actif'},
      ],
      'utilisateurs': [
        for (var i = 1; i <= 3; i++)
          {'id': 'USR100$i', 'identifiant': 'agent.fictif$i', 'role': 'rh', 'employeId': 'AGT00$i', 'statut': 'actif', 'actif': true, 'doitChangerMotDePasse': true},
      ],
      'identifiants': [
        for (var i = 1; i <= 3; i++) {'id': 'USR100$i', 'utilisateurId': 'USR100$i', 'hash': 'aGFzaA==', 'sel': 'c2Vs', 'doitChanger': true, 'echecs': 0},
      ],
    }));
    LivraisonJeu.sansJeu = true;
    Future<Magasin> ouvrir() async {
      final m = await Magasin.depuisAssets(LivraisonJeu.collectionsAChargerAuDemarrage());
      LivraisonJeu.epurerMagasin(m);
      await m.brancherPersistance(PersistanceFichiers('${dossier.path}/magasin'), migrer: false);
      return m;
    }

    final m = await ouvrir();
    final avant = m.collection('personnel').toutes.length;
    final avantComptes = m.collection('utilisateurs').toutes.length;
    // Le démarrage d'un poste installé comme mère, activation par le relais pas encore faite (mode encore « fileul », rien rattaché) : c'est le cas de l'installation neuve.
    // Un fileul rattaché, ou un poste installé sans port de mère, ne sème RIEN.
    expect(GraineAgentsPoste.auDemarrage(m, dossierExecutable: dossier.path, mere: false, rattache: true, installeCommeMere: true), 0, reason: 'fileul rattaché : tout vient par la synchronisation');
    expect(GraineAgentsPoste.auDemarrage(m, dossierExecutable: dossier.path, mere: false, rattache: false, installeCommeMere: false), 0, reason: 'poste autonome non installé comme mère');
    expect(m.collection('personnel').toutes.length, avant);
    expect(const ConfigClinique(port: 9000).installeCommeMere, true);
    expect(const ConfigClinique(relais: 'https://x.example').installeCommeMere, false);
    expect(GraineAgentsPoste.auDemarrage(m, dossierExecutable: dossier.path, mere: false, rattache: false, installeCommeMere: true), 9, reason: '3 fiches + 3 comptes + 3 empreintes');
    // Un administrateur déjà là n'est jamais écrasé : une graine qui porterait son identifiant ne pose NI compte NI empreinte.
    await m.ecrireMaintenant();
    expect(m.collection('personnel').toutes.length, avant + 3);
    expect(m.collection('utilisateurs').toutes.length, avantComptes + 3);
    expect(m.collection('identifiants').toutes.where((f) => f['hash'] == 'aGFzaA==').length, 3);

    final m2 = await ouvrir();
    expect(m2.collection('personnel').actives.length, avant + 3, reason: 'relus au démarrage suivant');
    expect(m2.collection('utilisateurs').toutes.length, avantComptes + 3);
    expect(GraineAgentsPoste.auDemarrage(m2, dossierExecutable: dossier.path, mere: true, rattache: false, installeCommeMere: true), 0, reason: 'idempotent');
    expect(m2.collection('audit').toutes.where((a) => '${a['action']}'.contains('Agents posés')).length, greaterThan(0), reason: 'journal');
  });
}
