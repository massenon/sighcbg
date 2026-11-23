import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart' as d;
import 'package:sigh_poste/donnees/bloc_programmation_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/sync/pont_activite.dart';
import 'package:sigh_poste/sync/transcription_mobile.dart' show PieceSync;
import 'package:sigh_sync/sigh_sync.dart';
// ignore: implementation_imports
import 'package:sigh_sync/src/mere.dart' show Appareil;

import 'aide_nettoyage.dart';

/// LA PROGRAMMATION DU BLOC À TRAVERS LES POSTES (23/11/2026) contre la VRAIE mère Dart : les salles, les textes de consentement, les interventions et les consentements signés voyagent (famille A) ; la signature
/// reste INTÈGRE (l'empreinte se recalcule chez le fileul) ; deux fileuls qui programment la même salle hors ligne ne le savent qu'à la synchronisation, et l'écran le SIGNALE ; rien de tout cela ne part vers un
/// téléphone. Données fictives.
typedef M = Map<String, Object?>;

class _Liaison {
  _Liaison(this.mere);
  final Mere mere;
  int n = 0;
}

class _Transport implements TransportPont {
  _Transport(this.l, this.app);
  final _Liaison l;
  final Appareil app;
  @override
  Future<List<PieceSync>> liste(String c) async {
    final rows = await l.mere.base.select('SELECT id,data,archive FROM fiches WHERE collection=?', [c]);
    return [for (final r in rows) PieceSync('${r['id']}', (jsonDecode(r['data'] as String) as Map).cast<String, Object?>(), archive: (r['archive'] as int) != 0)];
  }

  @override
  Future<void> ecrire(String c, String fiche, {required bool existe, required Map<String, Object?> champs}) async {
    final f = await l.mere.lire(c, fiche);
    final vu = <String, Object?>{for (final k in champs.keys) if (f != null && f.fieldseq[k] != null) k: f.fieldseq[k]};
    final r = await l.mere.traiter({'id': 'op${l.n++}', 'type': existe ? 'modifier' : 'creer', 'collection': c, 'fiche': fiche, 'champs': jsonDecode(jsonEncode(champs)), 'hlc': 1000 + l.n, 'vu': vu}, app);
    if (r['statut'] == 'refusee') throw StateError('${r['code']} : ${r['motif']}');
  }

  @override
  Future<void> restaurer(String collection, String fiche) async => throw StateError('non porté');
}

void main() {
  final jour = DateTime(2031, 3, 10, 9);

  Magasin poste(String etiquette) {
    final m = Magasin({
      'patients': [
        {'id': 'PAT1', 'statut': 'actif', 'code': 'CBG/1/31', 'nom': 'UN', 'prenom': 'Patient'}
      ],
      'personnel': [
        {'id': 'm-1', 'statut': 'actif', 'nomComplet': 'Chirurgien Un', 'poste': 'Chirurgien'},
        {'id': 'm-2', 'statut': 'actif', 'nomComplet': 'Chirurgien Deux', 'poste': 'Chirurgien'},
      ],
      for (final n in [d.colSallesBloc, d.colInterventionsBloc, d.colConsentementsBloc, d.colTextesConsentementBloc, 'rbac', 'audit']) n: <M>[],
    }, 'POSTE')
      ..horloge = (() => jour)
      ..etiquettePoste = etiquette;
    return m;
  }

  M saisie(String salleId, String chirurgien, String patientCode) => {
        'patientCode': patientCode,
        'acte': 'Cure de hernie',
        'salleId': salleId,
        'date': '2031-03-11',
        'heure': '09:00',
        'dureeMinutes': 60,
        'equipe': [
          {'personnelId': chirurgien, 'poste': d.blocPosteOperateur}
        ],
      };

  test('salles, textes, interventions et consentements voyagent ; la signature reste intègre ; un chevauchement né hors ligne se SIGNALE à la synchronisation', () async {
    final dir = Directory.systemTemp.createTempSync('bloc-pont');
    addTearDown(() => supprimerTemp(dir));
    final mere = await Mere.creer(ConfigMere(port: 19597, dbChemin: '${dir.path}/mere.db', admin: 'secret-test', dossierSauvegardes: '${dir.path}/sauvegardes'));
    final liaison = _Liaison(mere);
    final f1 = poste('F1'), f2 = poste('F2');
    final p1 = PontActivite(f1, _Transport(liaison, Appareil('F1', 'fileul')), etiquette: 'F1', enLectureSeule: collectionsDeLaMereSeule, reservesAuMere: true);
    final p2 = PontActivite(f2, _Transport(liaison, Appareil('F2', 'fileul')), etiquette: 'F2', enLectureSeule: collectionsDeLaMereSeule, reservesAuMere: true);
    Future<void> tour() async {
      for (var i = 0; i < 3; i++) {
        for (final p in [p1, p2]) {
          await p.cycle();
        }
      }
    }

    // F1 crée la salle et le texte ; les deux postes les lisent.
    final salle = f1.collection(d.colSallesBloc).inserer({'statut': 'actif', 'code': 'B1', 'libelle': 'Bloc 1', 'ouvertureDebut': '08:00', 'ouvertureFin': '16:00'}, prefixe: 'SAL').fiche;
    f1.collection(d.colTextesConsentementBloc).inserer({'statut': 'actif', 'code': 'CONS-GEN', 'version': 1, 'dateEffet': '2031-01-01', 'texte': 'Texte d’essai.', 'validation': 'valide'}, prefixe: 'TCB');
    await tour();
    for (final m in [f1, f2]) {
      expect(m.collection(d.colSallesBloc).toutes.single['libelle'], 'Bloc 1');
      expect(m.collection(d.colTextesConsentementBloc).toutes.single['code'], 'CONS-GEN');
    }
    final salleId = '${f2.collection(d.colSallesBloc).toutes.single['id']}';

    // Hors ligne, chacun programme la MÊME salle au MÊME moment, avec un chirurgien différent : aucun ne voit l'autre.
    final r1 = BlocProgrammationPoste.programmer(f1, role: 'admin', saisie: saisie(salleId, 'm-1', 'CBG/1/31'));
    final r2 = BlocProgrammationPoste.programmer(f2, role: 'admin', saisie: saisie(salleId, 'm-2', 'CBG/1/31'));
    expect(r1.refus, isEmpty, reason: '${r1.refus}');
    expect(r2.refus, isEmpty, reason: '${r2.refus}');
    // F1 fait signer le consentement de SON intervention.
    final c = BlocProgrammationPoste.signer(f1, r1.fiche!, role: 'chirurgien', signataire: 'Patient UN', qualite: d.blocQualitePatient);
    expect(c.refus, isNull);
    await tour();

    // Les deux postes ont les deux interventions et le consentement ; la signature est INTÈGRE chez F2 (l'empreinte se recalcule).
    for (final m in [f1, f2]) {
      expect(m.collection(d.colInterventionsBloc).toutes, hasLength(2), reason: 'les deux interventions voyagent');
    }
    final recu = f2.collection(d.colConsentementsBloc).toutes.single;
    expect(d.blocConsentementIntegre(recu), isTrue);
    expect(recu['empreinte'], c.fiche!['empreinte']);
    expect(BlocProgrammationPoste.consentementValable(f2, recu['interventionId']), isNotNull);

    // Le chevauchement né hors ligne est DÉTECTÉ après coup, nommé (salle, puis personne n'est pas en cause ici).
    final conflits = d.blocConflitsExistants(f2.collection(d.colInterventionsBloc).actives);
    expect(conflits.map((x) => x.cause), [d.codeBlocSalleOccupee]);

    // Et la salle occupée est refusée à qui programme APRÈS la synchronisation.
    final apres = BlocProgrammationPoste.programmer(f2, role: 'admin', saisie: saisie(salleId, 'm-2', 'CBG/1/31')..['heure'] = '09:30');
    expect(apres.refus.map((r) => r.code), contains(d.codeBlocSalleOccupee));
    expect(salle['id'], isNotNull);
  });

  test('rien de la programmation ne part vers un téléphone : la mère Dart et le banc Node nomment les quatre collections', () {
    final dart = File('../../packages/sync_dart/lib/src/mere.dart').readAsStringSync();
    expect(dart, contains("collectionsBlocJamaisMobile = {'sallesBloc', 'interventionsBloc', 'consentementsBloc', 'textesConsentementBloc'}"));
    expect(dart, contains('...collectionsBlocJamaisMobile'), reason: 'l’exclusion est branchée au chemin de lecture du mobile');
    final js = File('../../packages/sync/banc/mere.js').readAsStringSync();
    final jamais = RegExp(r'const MOBILE_JAMAIS = \[([^\]]*)\]').firstMatch(js)!.group(1)!;
    for (final n in ['sallesBloc', 'interventionsBloc', 'consentementsBloc', 'textesConsentementBloc']) {
      expect(jamais, contains("'$n'"));
      expect(js, contains('$n: \'A\''), reason: 'famille A au banc Node comme à la mère Dart');
      expect(dart, contains("'$n': 'A'"));
    }
  });
}
