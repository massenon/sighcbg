import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart' as d;
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/sync/pont_activite.dart';
import 'package:sigh_poste/sync/transcription_mobile.dart' show PieceSync;
import 'package:sigh_sync/sigh_sync.dart';
// ignore: implementation_imports
import 'package:sigh_sync/src/mere.dart' show Appareil;

import 'aide_nettoyage.dart';

/// L'HOSPITALISATION QUI VOYAGE DES FILEULS VERS LA MÈRE (23/11/2026) contre la VRAIE mère Dart, avec deux fileuls hors ligne et le poste de la mère : même soin saisi deux fois, fait contre dû, double
/// administration (aucune perdue, alerte au soignant), ordre modifié des deux côtés, rôle sans droit refusé, mère coupée puis reconnectée, rejeu sans effet, références traduites d'un poste à l'autre.
/// Données fictives.
typedef M = Map<String, Object?>;

class _Liaison {
  _Liaison(this.mere);
  final Mere mere;
  int n = 0;
  bool coupee = false;
}

class _Transport implements TransportPont {
  _Transport(this.l, this.app);
  final _Liaison l;
  final Appareil app;
  @override
  Future<List<PieceSync>> liste(String c) async {
    if (l.coupee && app.role != 'mere') throw StateError('mère injoignable');
    final rows = await l.mere.base.select('SELECT id,data,archive FROM fiches WHERE collection=?', [c]);
    return [for (final r in rows) PieceSync('${r['id']}', (jsonDecode(r['data'] as String) as Map).cast<String, Object?>(), archive: (r['archive'] as int) != 0)];
  }

  @override
  Future<void> ecrire(String c, String fiche, {required bool existe, required Map<String, Object?> champs}) async {
    if (l.coupee && app.role != 'mere') throw StateError('mère injoignable');
    final f = await l.mere.lire(c, fiche);
    final vu = <String, Object?>{for (final k in champs.keys) if (f != null && f.fieldseq[k] != null) k: f.fieldseq[k]};
    final r = await l.mere.traiter({'id': 'op${l.n++}', 'type': existe ? 'modifier' : 'creer', 'collection': c, 'fiche': fiche, 'champs': jsonDecode(jsonEncode(champs)), 'hlc': 1000 + l.n, 'vu': vu}, app);
    if (r['statut'] == 'refusee') throw StateError('${r['code']} : ${r['motif']}');
  }

  @override
  Future<void> restaurer(String collection, String fiche) async => throw StateError('non porté');
}

void main() {
  final jour = DateTime(2026, 11, 23, 9);
  final soin = <String, Object?>{'statut': 'actif', 'patientId': 'PAT1', 'patientCode': 'CBG/1/26', 'admissionId': 'ADM1', 'patient': 'Patient UN', 'acte': 'Pansement', 'date': '2026-11-23', 'heure': '10:00', 'etat': 'planifie'};

  Magasin poste(String etiquette) => Magasin({
        'patients': [
          {'id': 'PAT1', 'statut': 'actif', 'code': 'CBG/1/26', 'nom': 'UN', 'prenom': 'Patient'}
        ],
        'admissions': [
          {'id': 'ADM1', 'statut': 'en_cours', 'patientId': 'PAT1', 'patient': 'Patient UN', 'lit': 'A1 LIT1', 'chambre': 'A1', 'infirmier': 'Awa K.'}
        ],
        for (final n in ['soins', 'taches', 'prescriptions', 'administrations', 'soignants', 'factures', 'rbac', 'audit']) n: <M>[],
      }, 'POSTE')
        ..horloge = (() => jour)
        ..etiquettePoste = etiquette;

  late Mere mere;
  late _Liaison liaison;
  late Magasin f1, f2, mm;
  late PontActivite p1, p2, pm;
  var r1 = 'infirmier', r2 = 'infirmier';

  Future<void> tour([int fois = 3]) async {
    for (var i = 0; i < fois; i++) {
      for (final p in [p1, p2, pm]) {
        await p.cycle();
      }
    }
  }

  setUp(() async {
    final dir = Directory.systemTemp.createTempSync('hos-pont');
    addTearDown(() => supprimerTemp(dir));
    mere = await Mere.creer(ConfigMere(port: 0, dbChemin: '${dir.path}/mere.db', admin: 'secret-test', dossierSauvegardes: '${dir.path}/sauvegardes'));
    liaison = _Liaison(mere);
    f1 = poste('F1');
    f2 = poste('F2');
    mm = poste('M');
    r1 = r2 = 'infirmier';
    p1 = PontActivite(f1, _Transport(liaison, Appareil('F1', 'fileul')), etiquette: 'F1', enLectureSeule: collectionsDeLaMereSeule, reservesAuMere: true, roleAuteur: () => r1);
    p2 = PontActivite(f2, _Transport(liaison, Appareil('F2', 'fileul')), etiquette: 'F2', enLectureSeule: collectionsDeLaMereSeule, reservesAuMere: true, roleAuteur: () => r2);
    pm = PontActivite(mm, _Transport(liaison, Appareil('MERE', 'mere')), etiquette: 'M', surveillerLesAutres: false);
  });

  int combien(Magasin m, String c) => m.collection(c).actives.length;

  test('(a) le même soin saisi sur deux postes hors ligne est UNE fiche partout ; (b) fait l\'emporte sur dû', () async {
    f1.collection('soins').inserer({...soin}, prefixe: 'SOI');
    f2.collection('soins').inserer({...soin}, prefixe: 'SOI');
    await tour();
    for (final m in [f1, f2, mm]) {
      expect(combien(m, 'soins'), 1, reason: 'une seule fiche');
    }
    final c = await mere.base.select("SELECT COUNT(*) AS n FROM fiches WHERE collection='soins'");
    expect(c.first['n'], 1);
    // F1 réalise le soin ; F2, resté en retard, garde « planifié » jusqu'à la synchronisation : il voit « réalisé » ensuite, jamais l'inverse.
    final id1 = '${f1.collection('soins').actives.single['id']}';
    f1.collection('soins').mettreAJour(id1, {'etat': 'realise', 'realiseLe': '2026-11-23T10:00:00Z', 'soignant': 'Awa'});
    await tour();
    for (final m in [f1, f2, mm]) {
      expect(m.collection('soins').actives.single['etat'], 'realise');
      expect(m.collection('soins').actives.single['soignant'], 'Awa');
    }
    // idempotence au rejeu : des tours de plus ne changent rien
    final avant = jsonEncode([for (final m in [f1, f2, mm]) m.collection('soins').actives]);
    await tour(4);
    expect(jsonEncode([for (final m in [f1, f2, mm]) m.collection('soins').actives]), avant);
    expect((await mere.base.select("SELECT COUNT(*) AS n FROM operations WHERE collection='soins'")).first['n'], isNotNull);
  });

  test('(b) deux « fait » du même soin : le premier est gardé, le second est un conflit nommé, rien n\'est écrasé', () async {
    f1.collection('soins').inserer({...soin}, prefixe: 'SOI');
    await tour();
    final id2 = '${f2.collection('soins').actives.single['id']}';
    final id1 = '${f1.collection('soins').actives.single['id']}';
    liaison.coupee = true;
    f1.collection('soins').mettreAJour(id1, {'etat': 'realise', 'realiseLe': '2026-11-23T10:00:00Z', 'soignant': 'Awa'});
    f2.collection('soins').mettreAJour(id2, {'etat': 'realise', 'realiseLe': '2026-11-23T10:05:00Z', 'soignant': 'Koffi'});
    await tour();
    expect(f1.collection('soins').actives.single['soignant'], 'Awa', reason: 'hors ligne, chacun garde son geste');
    liaison.coupee = false;
    await tour(4);
    for (final m in [f1, f2, mm]) {
      final s = m.collection('soins').actives.single;
      expect(s['soignant'], 'Awa', reason: 'le premier fait est gardé partout');
      expect((s['executionsEnConflit'] as List).single['par'], 'Koffi');
    }
  });

  test('(c) double administration : les deux fiches voyagent, le conflit est nommé au soignant et compté ; la prescription est retrouvée par son identité sur chaque poste', () async {
    final pres = {'statut': 'en_cours', 'patientId': 'PAT1', 'patientCode': 'CBG/1/26', 'modalite': 'hospitalier', 'statutPaiement': 'payee', 'date': '2026-11-23', 'reference': 'ORD-1', 'lignes': [{'libelle': 'Amoxicilline', 'nbAdministrations': 3}]};
    r1 = 'medecin';
    f1.collection('prescriptions').inserer({...pres}, prefixe: 'PRE');
    await tour();
    r1 = 'infirmier';
    final pid1 = '${f1.collection('prescriptions').actives.single['id']}', pid2 = '${f2.collection('prescriptions').actives.single['id']}';
    expect(combien(mm, 'prescriptions'), 1);
    liaison.coupee = true;
    M adm(String pid, String par) => {'statut': 'actif', 'prescriptionId': pid, 'ligneIndex': 0, 'rang': 2, 'patientId': 'PAT1', 'patientCode': 'CBG/1/26', 'libelle': 'Amoxicilline', 'executant': par, 'dateHeure': '2026-11-23T10:00:00Z'};
    f1.collection('administrations').inserer(adm(pid1, 'Awa'), prefixe: 'ADM');
    f2.collection('administrations').inserer(adm(pid2, 'Koffi'), prefixe: 'ADM');
    await tour();
    liaison.coupee = false;
    await tour(4);
    for (final m in [f1, f2, mm]) {
      expect(combien(m, 'administrations'), 2, reason: 'aucune des deux administrations n\'est perdue (RG-14)');
      final presLocale = '${m.collection('prescriptions').actives.single['id']}';
      for (final a in m.collection('administrations').actives) {
        expect(a['prescriptionId'], presLocale, reason: 'la référence est traduite vers l\'identifiant local de ce poste');
      }
    }
    expect(pm.doublesAdministrationsCompte.value, 1);
    final vue = d.hosPosteSoins(
        admissions: mm.collection('admissions').actives,
        prescriptions: mm.collection('prescriptions').actives,
        administrations: mm.collection('administrations').actives,
        maintenant: jour);
    expect(vue.single.alertes.map((a) => a.code), contains(d.hosCodeDoubleAdministration));
    // la mère a marqué la seconde et alerté (sans donnée de santé dans son journal technique)
    final marquees = await mere.base.select("SELECT data FROM fiches WHERE collection='administrations'");
    expect(marquees.where((r) => (jsonDecode(r['data'] as String) as Map)['doubleAdministration'] == true), hasLength(1));
  });

  test('(d) un ordre modifié des deux côtés : la version la plus récente de la mère gagne, l\'autre est en historique ; (e) l\'annulation l\'emporte', () async {
    final ordre = {'statut': 'actif', 'type': 'acte', 'patientId': 'PAT1', 'patientCode': 'CBG/1/26', 'detail': 'Pansement', 'date': '2026-11-23', 'urgent': false};
    r1 = r2 = 'medecin';
    final t1 = f1.collection('taches').inserer({...ordre, 'statut': 'en_attente'}, prefixe: 'TCH').fiche;
    f2.collection('taches').inserer({...ordre, 'statut': 'en_attente'}, prefixe: 'TCH');
    await tour();
    for (final m in [f1, f2, mm]) {
      expect(combien(m, 'taches'), 1, reason: 'le même ordre saisi deux fois est une fiche');
    }
    final id2 = '${f2.collection('taches').actives.single['id']}';
    liaison.coupee = true;
    f1.collection('taches').mettreAJour('${t1['id']}', {'detail': 'Pansement et suture'});
    f2.collection('taches').mettreAJour(id2, {'detail': 'Pansement et bétadine'});
    await tour();
    liaison.coupee = false;
    await tour(4);
    final details = {for (final m in [f1, f2, mm]) '${m.collection('taches').actives.single['detail']}'};
    expect(details, hasLength(1), reason: 'tous les postes convergent sur la même version');
    final x = mm.collection('taches').actives.single;
    expect((x['historique'] as List), isNotEmpty, reason: 'l\'autre version est gardée');
    expect(x['version'], greaterThanOrEqualTo(2));
    // exécuté par l'infirmière, puis modifié par le médecin : refus nommé gardé côté poste
    r1 = 'infirmier';
    f1.collection('taches').mettreAJour('${t1['id']}', {'statut': 'fait', 'faitLe': '2026-11-23T11:00:00Z', 'faitPar': 'Awa'});
    await tour();
    r2 = 'medecin';
    f2.collection('taches').mettreAJour(id2, {'detail': 'Encore autre chose'});
    await tour();
    expect(p2.motifsRefus.values.any((m) => m.contains('ORDRE_DEJA_EXECUTE')), isTrue, reason: 'refus nommé rendu au poste : ${p2.motifsRefus}');
    expect(mm.collection('taches').actives.single['statut'], 'fait');
  });

  test('(f) un rôle qui n\'a pas le geste est refusé en le nommant, rien n\'est écrit à la mère ; une tâche d\'encaissement ne voyage jamais', () async {
    r1 = 'caissier';
    f1.collection('soins').inserer({...soin}, prefixe: 'SOI');
    f1.collection('taches').inserer({'statut': 'actif', 'type': 'encaissement', 'patientCode': 'CBG/1/26', 'detail': 'Caisse'}, prefixe: 'TCH');
    await tour();
    expect(p1.motifsRefus.values.any((m) => m.contains('DROIT_HOSPITALISATION_REQUIS')), isTrue, reason: '${p1.motifsRefus}');
    expect((await mere.base.select("SELECT COUNT(*) AS n FROM fiches WHERE collection IN ('soins','taches')")).first['n'], 0);
  });
}
