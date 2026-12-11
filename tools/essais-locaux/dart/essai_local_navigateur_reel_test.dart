// ESSAI LOCAL (jamais la production) : relais PHP jetable + mère de test, pilotés par tools/essais-locaux/satisfaction_navigateur.py.
// Protocole par fichiers dans le dossier $ESSAI_DIR :
//   1. publie un questionnaire (lien JET00001) par la mère, attend `lienPublic`, écrit info.json {relais, jeton, base, dossier} ;
//   2. attend `navigateur-fini` (créé par le script Python après le dépôt par le vrai navigateur) ;
//   3. force la relève, vérifie le déchiffrement, écrit releve.json (réponses en clair côté mère) et termine.
// Copié par le lanceur dans packages/sync_dart/test/ (il importe le relais d'essai de ce paquet), puis retiré.
@Timeout(Duration(minutes: 8))
library;

import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart' show iso, qualNouveauJetonEnLigne;
import 'package:sigh_sync/src/mere.dart';
import 'package:sigh_sync/src/satisfaction_en_ligne.dart';
import 'package:test/test.dart';

import 'appairage_e2e_relais_test.dart' show RelaisPhp, appeler, secretMere;

void main() {
  final raison = RelaisPhp.indisponible();
  final sortie = Platform.environment['ESSAI_DIR'];
  test('questionnaire publié, réponse déposée par un vrai navigateur, relevée et déchiffrée par la mère', skip: raison ?? (sortie == null ? 'ESSAI_DIR non défini' : null), () async {
    final dir = Directory(sortie!)..createSync(recursive: true);
    SatisfactionEnLigne.intervalleReleveMs = 3600 * 1000; // aucune relève avant notre ordre
    final relais = await RelaisPhp.lancer();
    final tmp = Directory.systemTemp.createTempSync('essai-mere-');
    final mere = await Mere.creer(ConfigMere(
        port: 0, dbChemin: '${tmp.path}${Platform.pathSeparator}mere.db', admin: 'adm-essai', relais: relais.url, secretRelais: secretMere,
        cleBase64: base64.encode(List.filled(32, 7)),
        dossierFichiers: '${tmp.path}${Platform.pathSeparator}scans', dossierSauvegardes: '${tmp.path}${Platform.pathSeparator}sauvegardes'));
    await mere.demarrer();
    try {
      const code = 'essailocalnavigateur2026ab';
      final enquete = <String, Object?>{
        'reference': 'ENQ-SAT', 'statut': 'actif', 'titre': 'Votre avis compte', 'description': 'Quelques questions sur votre passage.',
        'questions': [
          {'code': 'Q_ACCUEIL', 'libelle': 'Qualité de l’accueil', 'type': 'note'},
          {'code': 'Q_RECO', 'libelle': 'Recommanderiez-vous la clinique ?', 'type': 'choix', 'options': ['Oui', 'Plutôt oui', 'Non']},
          {'code': 'Q_COM', 'libelle': 'Un commentaire ?', 'type': 'texte'},
        ],
      };
      await mere.verrou.executer(() => mere.base.tx(() => mere.traiter({'id': 'enq-1', 'collection': 'enquetes', 'fiche': 'ENQ00001', 'type': 'creer', 'champs': enquete, 'hlc': 1, 'vu': <String, Object?>{}}, Appareil('mere', 'mere'))));
      final lien = qualNouveauJetonEnLigne(enquete: {...enquete, 'id': 'ENQ00001'}, jeton: code, expireLe: iso(DateTime.now().add(const Duration(days: 30))), aujourdhui: DateTime.now(), ouvertPar: 'Compte d’essai');
      await mere.verrou.executer(() => mere.base.tx(() => mere.traiter({'id': 'jet-1', 'collection': 'jetonsEnquete', 'fiche': 'JET00001', 'type': 'creer', 'champs': lien, 'hlc': 2, 'vu': <String, Object?>{}}, Appareil('mere', 'mere'))));
      final admin = {'x-admin': 'adm-essai'};
      final sync = 'http://127.0.0.1:${mere.portEcoute}/admin/satisfaction/synchroniser';
      Future<Map<String, Object?>> ficheLien() async => (await mere.lire('jetonsEnquete', 'JET00001'))!.data;
      for (var i = 0; i < 40 && '${(await ficheLien())['lienPublic'] ?? ''}'.isEmpty; i++) {
        await appeler('POST', sync, entetes: admin, corps: {'forcer': true});
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      expect('${(await ficheLien())['lienPublic']}', '${relais.url}/satisfaction/$code');
      File('${dir.path}/info.json').writeAsStringSync(jsonEncode({'relais': relais.url, 'jeton': code, 'base': '${relais.dossier.path}${Platform.pathSeparator}relais.sqlite'}));

      final fin = File('${dir.path}/navigateur-fini');
      final limite = DateTime.now().add(const Duration(minutes: 6));
      while (!fin.existsSync()) {
        if (DateTime.now().isAfter(limite)) fail('le script du navigateur n\'a pas rendu la main');
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
      for (var i = 0; i < 20; i++) {
        await appeler('POST', sync, entetes: admin, corps: {'forcer': true});
        final n = (await mere.base.select("SELECT data FROM fiches WHERE collection='reponsesEnquetes' AND archive=0")).length;
        if (n > 0) break;
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
      final reps = [
        for (final r in await mere.base.select("SELECT data FROM fiches WHERE collection='reponsesEnquetes' AND archive=0")) jsonDecode(r['data'] as String)
      ];
      File('${dir.path}/releve.json').writeAsStringSync(jsonEncode(reps));
      expect(reps, isNotEmpty, reason: 'la mère doit avoir relevé et déchiffré la réponse du navigateur');
    } finally {
      await mere.arreter();
      await relais.arreter();
      try {
        tmp.deleteSync(recursive: true);
      } catch (_) {}
    }
  });
}
