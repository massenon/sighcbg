import 'package:sigh_domaine/sigh_domaine.dart' show synchroAJour, synchroEnRetard, synchroJamaisVu, synchroJamaisVuDepasse, synchroSilencieux;
import 'package:sigh_sync/src/commun.dart';
import 'package:sigh_sync/src/mere.dart';
import 'package:sigh_sync/src/synchro_sante.dart';
import 'package:test/test.dart';

/// L'écran « Synchronisation » côté mère (décision U 12) : un état rassemblé, des jugements nommés, un historique des changements d'état.
void main() {
  late Mere m;
  const min = 60 * 1000, h = 60 * min, j = 24 * h;
  final t = DateTime(2026, 11, 23, 12).millisecondsSinceEpoch;

  setUp(() async => m = await Mere.creer(ConfigMere(port: 0, dbChemin: ':memory:')));

  Future<void> poste(String uuid, String? etiquette, {int? contact, int seq = 0, String role = 'fileul', int? appaire}) => m.base.exec(
      "INSERT INTO appareils(uuid,etiquette,role,etat,dernier_contact,dernier_seq,appaire_le) VALUES(?,?,?,'actif',?,?,?)", [uuid, etiquette, role, contact, seq, appaire]);

  Map<String, Object?> ligne(Map<String, Object?> e, String liste, String uuid) => ((e[liste] as List).cast<Map>().firstWhere((x) => x['uuid'] == uuid)).cast<String, Object?>();

  test('l\'état rassemble les fileuls et les téléphones avec leurs jugements, sans relais configuré la mère dit « non publié »', () async {
    await poste('f1', 'Caisse', contact: t - 5 * min, seq: 0, appaire: t - 10 * j);
    await poste('f2', 'Réception', contact: t - 31 * min, appaire: t - 10 * j);
    await poste('f3', 'Pharmacie', contact: t - 300 * min, appaire: t - 10 * j);
    await poste('f4', 'Neuf', appaire: t - 2 * h);
    await poste('f5', 'Oublié', appaire: t - 25 * h);
    await poste('mo1', 'Téléphone A', role: 'mobile', contact: t - 13 * h, appaire: t - 10 * j);
    await poste('mo2', 'Téléphone B', role: 'mobile', appaire: t - 10 * j);
    final e = await etatSynchronisationMere(m, maintenant: t);
    expect(ligne(e, 'fileuls', 'f1')['etat'], synchroAJour);
    expect(ligne(e, 'fileuls', 'f2')['etat'], synchroEnRetard);
    expect(ligne(e, 'fileuls', 'f3')['etat'], synchroSilencieux);
    expect(ligne(e, 'fileuls', 'f4')['etat'], synchroJamaisVu);
    expect(ligne(e, 'fileuls', 'f4')['niveau'], 'inconnu');
    expect(ligne(e, 'fileuls', 'f5')['etat'], synchroJamaisVuDepasse);
    expect(ligne(e, 'fileuls', 'f5')['niveau'], 'alerte');
    expect(ligne(e, 'mobiles', 'mo1')['etat'], synchroEnRetard);
    expect(ligne(e, 'mobiles', 'mo2')['etat'], synchroJamaisVu);
    expect(e['niveau'], 'alerte');
    expect(e['protocole'], versionProtocole);
    expect((e['relais'] as Map)['actif'], isFalse);
    expect((e['relais'] as Map)['mereEtat'], 'non_publie', reason: 'sans relais, aucun battement : ni vert ni zéro');
    expect((e['relais'] as Map)['boiteMesuree'], isFalse);
    expect(ligne(e, 'fileuls', 'f1')['boite'], isNull, reason: 'boîte non mesurée : null, jamais zéro');
    expect((e['seuils'] as Map)['fileulJamaisVuJours'], 1);
  });

  test('un poste jamais vu et sans date d\'appairage reçoit celle de la première lecture : le délai d\'un jour court à partir de là', () async {
    await poste('f6', 'Ancien');
    var e = await etatSynchronisationMere(m, maintenant: t);
    expect(ligne(e, 'fileuls', 'f6')['etat'], synchroJamaisVu);
    expect(ligne(e, 'fileuls', 'f6')['appaireLe'], t);
    e = await etatSynchronisationMere(m, maintenant: t + 25 * h);
    expect(ligne(e, 'fileuls', 'f6')['etat'], synchroJamaisVuDepasse);
  });

  test('le retard de journal et les conflits ouverts viennent des compteurs de la mère', () async {
    await poste('f1', 'Caisse', contact: t - min, seq: 0, appaire: t - j);
    for (var i = 1; i <= 3; i++) {
      await m.base.exec('INSERT INTO operations(id,appareil,epoch,hlc,collection,fiche,type,champs,famille) VALUES(?,?,?,?,?,?,?,?,?)', ['op$i', 'f1', 1, i, 'patients', 'x$i', 'creer', '{}', 'A']);
    }
    await m.base.exec("INSERT INTO conflits(collection,fiche,champ,a,b,appareil,etat) VALUES('patients','x','nom','1','2','f1','ouvert')");
    final e = await etatSynchronisationMere(m, maintenant: t);
    final f = ligne(e, 'fileuls', 'f1');
    expect(f['retardJournal'], 3);
    expect(f['conflitsOuverts'], 1);
  });

  test('le relevé inscrit les changements d\'état à l\'historique, au plus un par intervalle réglé, et purge au-delà de la conservation', () async {
    await poste('f1', 'Caisse', contact: t - 5 * min, appaire: t - 10 * j);
    expect(await releverSynchronisation(m, maintenant: t), 0, reason: 'premier relevé : un poste à jour ne laisse rien');
    expect(await releverSynchronisation(m, maintenant: t + 5 * min), isNull, reason: 'moins de 10 minutes : pas dû');
    final plus = t + 60 * min;
    final n = await releverSynchronisation(m, maintenant: plus);
    expect(n, 1, reason: 'le poste a glissé de « à jour » à « en retard »');
    final e = await etatSynchronisationMere(m, maintenant: plus);
    final hist = (e['historique'] as List).cast<Map>();
    expect(hist, hasLength(1));
    expect(hist.single['message'], allOf(contains('Caisse'), contains('à jour'), contains('en retard')));
    expect(e['dernierReleve'], plus);
    // 91 jours plus tard : le changement a dépassé la conservation de 90 jours.
    await releverSynchronisation(m, maintenant: plus + 91 * j);
    final apres = await etatSynchronisationMere(m, maintenant: plus + 91 * j);
    expect((apres['historique'] as List).where((x) => '${(x as Map)['message']}'.contains('à jour → en retard')), isEmpty);
  });

  test('la date d\'appairage est inscrite à l\'appairage d\'un poste', () async {
    // Le chemin d'appairage réel est couvert par validite_code_appairage_test ; ici, la colonne existe et se lit.
    await poste('f1', 'Caisse', appaire: t);
    final r = await m.base.select("SELECT appaire_le FROM appareils WHERE uuid='f1'");
    expect((r.first['appaire_le'] as num).toInt(), t);
  });
}
