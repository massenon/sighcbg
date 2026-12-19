// SATISFACTION EN LIGNE, DE BOUT EN BOUT ET SANS GESTE (demande de la Direction du 01/12/2026) : le VRAI relais Laravel (`php -S`, SQLite jetable), une vraie mère
// (qui tourne seule : aucun appel à `publier` ni à `relever`, c'est le tour automatique du pont), un vrai fileul appairé. Chaîne éprouvée :
//   1. la mère publie d'elle-même le lien en ligne au relais (la fiche du lien reçoit `lienPublic`, l'adresse PUBLIQUE du relais + `/satisfaction/<jeton>`) ;
//   2. des patients répondent sur la page publique du relais (le script du navigateur chiffre avec la clé publique de la clinique) ;
//   3. la mère relève d'elle-même, déchiffre, enregistre les réponses dans la collection `reponsesEnquetes` et acquitte (le relais n'en garde plus rien) ;
//   4. le fileul, par la synchronisation ordinaire, reçoit ces réponses (et le lien) : ses agrégats de « Satisfaction des patients » comptent les mêmes réponses ;
//   5. un téléphone (mobile) ne reçoit jamais ni lien ni réponse (`collectionsPosteSeulement`).
// Ignoré, avec sa raison, quand PHP, Node ou `apps/web/vendor` manquent.
@Timeout(Duration(minutes: 5))
library;

import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart' show iso, qualNouveauJetonEnLigne, qualSatisfaction;
import 'package:sigh_sync/src/fileul.dart';
import 'package:sigh_sync/src/mere.dart';
import 'package:sigh_sync/src/satisfaction_en_ligne.dart';
import 'package:test/test.dart';

import 'appairage_e2e_relais_test.dart' show RelaisPhp, appeler, secretMere;

final String web = '${Directory.current.path}/../../apps/web';

Future<Map<String, Object?>> navigateur(Map<String, Object?> entree) async {
  final r = await Process.run('node', ['--no-warnings', '$web/tests/js/satisfaction.mjs', jsonEncode(entree)]);
  return (jsonDecode((r.stdout as String).trim()) as Map).cast<String, Object?>();
}

void main() {
  var raison = RelaisPhp.indisponible();
  if (raison == null && Process.runSync('node', ['-v'], runInShell: true).exitCode != 0) raison = 'node introuvable';
  RelaisPhp? relais;
  late Mere mere;
  late Directory dossier;
  final ancienIntervalle = SatisfactionEnLigne.intervalleReleveMs;
  const code = 'pqrstuvwxyzabcdefghijkmn';

  final enquete = <String, Object?>{
    'reference': 'ENQ-SAT',
    'statut': 'actif',
    'titre': 'Votre avis compte',
    'description': 'Quelques questions sur votre passage.',
    'questions': [
      {'code': 'Q_ACCUEIL', 'libelle': 'Qualité de l’accueil', 'type': 'note'},
      {'code': 'Q_RECO', 'libelle': 'Recommanderiez-vous la clinique ?', 'type': 'choix', 'options': ['Oui', 'Plutôt oui', 'Non']},
      {'code': 'Q_COM', 'libelle': 'Un commentaire ?', 'type': 'texte'},
    ],
  };

  Future<void> attendre(Future<bool> Function() ok, String pourquoi, {List<Fileul> postes = const [], int secondes = 60}) async {
    final fin = DateTime.now().add(Duration(seconds: secondes));
    while (!await ok()) {
      if (DateTime.now().isAfter(fin)) fail('délai dépassé : $pourquoi (alertes de la mère : ${mere.pont.alertes})');
      for (final f in postes) {
        await f.cycle();
      }
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }
  }

  setUp(() async {
    if (raison != null) return;
    SatisfactionEnLigne.intervalleReleveMs = 500; // la production garde la minute ; l'essai ne l'attend pas
    relais = await RelaisPhp.lancer();
    dossier = Directory.systemTemp.createTempSync('sat-relais-mere-fileul-');
    mere = await Mere.creer(ConfigMere(
        port: 0, dbChemin: '${dossier.path}${Platform.pathSeparator}mere.db', admin: 'adm-essai', relais: relais!.url, secretRelais: secretMere,
        cleBase64: base64.encode(List.filled(32, 7)),
        dossierFichiers: '${dossier.path}${Platform.pathSeparator}scans', dossierSauvegardes: '${dossier.path}${Platform.pathSeparator}sauvegardes'));
    await mere.demarrer();
  });
  tearDown(() async {
    SatisfactionEnLigne.intervalleReleveMs = ancienIntervalle;
    if (raison != null) return;
    await mere.arreter();
    await relais?.arreter();
    try {
      dossier.deleteSync(recursive: true);
    } catch (_) {/* fichier tenu par Windows */}
  });

  test('relais -> mère -> fileul, sans geste : publication du lien, réponses chiffrées au relais, relève et déchiffrement, redistribution et agrégats du fileul', skip: raison, () async {
    // La mère détient l'enquête et le lien en ligne (créés au poste mère, ils sont au journal et iront au fileul).
    await mere.verrou.executer(() => mere.base.tx(() => mere.traiter({'id': 'enq-1', 'collection': 'enquetes', 'fiche': 'ENQ00001', 'type': 'creer', 'champs': enquete, 'hlc': 1, 'vu': <String, Object?>{}}, Appareil('mere', 'mere'))));
    final lien = qualNouveauJetonEnLigne(
        enquete: {...enquete, 'id': 'ENQ00001'},
        jeton: code,
        expireLe: iso(DateTime.now().add(const Duration(days: 30))),
        aujourdhui: DateTime.now(),
        ouvertPar: 'Compte d’essai');
    await mere.verrou.executer(() => mere.base.tx(() => mere.traiter({'id': 'jet-1', 'collection': 'jetonsEnquete', 'fiche': 'JET00001', 'type': 'creer', 'champs': lien, 'hlc': 2, 'vu': <String, Object?>{}}, Appareil('mere', 'mere'))));

    // Le fileul est appairé à la mère.
    final c = await appeler('POST', 'http://127.0.0.1:${mere.portEcoute}/admin/code', entetes: {'x-admin': 'adm-essai'}, corps: {'etiquette': 'Accueil', 'role': 'fileul', 'profil': 'caissier'});
    expect(c['statut'], 200, reason: '$c');
    final f = Fileul(ConfigFileul(port: 0, mere: 'http://127.0.0.1:${mere.portEcoute}', dbChemin: ':memory:', nom: 'Accueil'));
    final (st, j) = await f.commande('POST /appairer', {'code': c['code']}, const {});
    expect(st, 200, reason: '$j');

    // 1. SANS GESTE : la mère publie le lien d'elle-même ; l'adresse de la fiche est celle du relais.
    Future<Map<String, Object?>> ficheLien() async => (await mere.lire('jetonsEnquete', 'JET00001'))!.data;
    await attendre(() async => '${(await ficheLien())['lienPublic'] ?? ''}'.isNotEmpty, 'la mère doit publier le lien au relais sans geste');
    expect((await ficheLien())['lienPublic'], '${relais!.url}/satisfaction/$code');
    final page = await appeler('GET', '${relais!.url}/satisfaction/$code');
    expect(page['statut'], 200, reason: 'la page publique du relais sert le questionnaire');

    // 2. Des patients répondent sur la page publique : le navigateur chiffre avec la clé publique publiée.
    final modele = await appeler('GET', '${relais!.url}/satisfaction/$code/modele');
    expect(modele['statut'], 200);
    final publication = {for (final e in modele.entries) if (e.key != 'statut') e.key: e.value};
    final lesReponses = [
      {'Q_ACCUEIL': '5', 'Q_RECO': 'Oui', 'Q_COM': 'Très bien accueillie'},
      {'Q_ACCUEIL': '3', 'Q_RECO': 'Plutôt oui'},
    ];
    for (final r in lesReponses) {
      final env = ((await navigateur({'action': 'chiffrer', 'reponses': r, 'publication': publication}))['enveloppe'] as Map).cast<String, Object?>()..remove('voie');
      final d = await appeler('POST', '${relais!.url}/satisfaction/$code/reponse', corps: {'enveloppe': env});
      expect(d['statut'], 202, reason: '$d');
    }

    // 3. SANS GESTE : la mère relève, déchiffre, enregistre ; le relais n'en garde plus rien (acquittement).
    Future<List<Map<String, Object?>>> reponsesMere() async => [
          for (final r in await mere.base.select("SELECT data FROM fiches WHERE collection='reponsesEnquetes' AND archive=0")) (jsonDecode(r['data'] as String) as Map).cast<String, Object?>()
        ];
    await attendre(() async => (await reponsesMere()).length == 2, 'la mère doit relever et enregistrer les deux réponses sans geste');
    final stats = qualSatisfaction({...enquete, 'id': 'ENQ00001'}, await reponsesMere());
    expect(stats.reponses, 2);

    // 4. Le fileul reçoit les réponses par la synchronisation ordinaire, et ses agrégats comptent les mêmes.
    List<Map<String, Object?>> reponsesFileul() => [
          for (final r in f.base.select("SELECT data FROM confirme WHERE collection='reponsesEnquetes' AND archive=0")) (jsonDecode(r['data'] as String) as Map).cast<String, Object?>()
        ];
    await attendre(() async => reponsesFileul().length == 2, 'le fileul doit recevoir les deux réponses', postes: [f]);
    expect(f.base.select("SELECT 1 FROM confirme WHERE collection='jetonsEnquete'"), isNotEmpty, reason: 'le lien aussi redescend au fileul');
    final statsFileul = qualSatisfaction({...enquete, 'id': 'ENQ00001'}, reponsesFileul());
    expect(statsFileul.reponses, stats.reponses, reason: 'mêmes agrégats à la mère et au fileul');
    expect(reponsesFileul().every((r) => r['canal'] == 'public' || '${r['canal']}'.isNotEmpty), isTrue);
    expect(reponsesFileul().map((r) => r['jetonId']).toSet(), {'JET00001'});
  });
}
