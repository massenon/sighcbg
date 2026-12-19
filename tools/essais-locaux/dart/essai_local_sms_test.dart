// ESSAI LOCAL SMS (ADR-0009) : mère de test -> VRAI relais PHP jetable (pilote `http`) -> FAUSSE passerelle HTTP locale (aucun envoi réel).
// Éprouve : rappel de rendez-vous automatique (patient consentant), envoi manuel, « résultat disponible » (refus nommé : contenu médical),
// gabarit {{nom}} {{clinique}} {{rdv}}, passage du cron `relais:sms-envoyer`, effacement du numéro et du texte, journal d'audit du relais.
// Sortie : $ESSAI_DIR/sms.json. Copié par le lanceur dans packages/sync_dart/test/ puis retiré.
@Timeout(Duration(minutes: 5))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_sync/src/commun.dart' show Err;
import 'package:sigh_sync/src/mere.dart';
import 'package:sigh_sync/src/sms_mere.dart';
import 'package:test/test.dart';

import 'appairage_e2e_relais_test.dart' show RelaisPhp, secretMere;

void main() {
  final raison = RelaisPhp.indisponible();
  final sortie = Platform.environment['ESSAI_DIR'];
  test('SMS : mère -> relais -> pilote HTTP -> fausse passerelle', skip: raison ?? (sortie == null ? 'ESSAI_DIR non défini' : null), () async {
    final dir = Directory(sortie!)..createSync(recursive: true);
    final recus = <Map<String, Object?>>[];
    final gw = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    unawaited(gw.forEach((req) async {
      final corps = await utf8.decoder.bind(req).join();
      recus.add({'chemin': req.uri.path, 'methode': req.method, 'auth': req.headers.value('authorization'), 'corps': jsonDecode(corps)});
      req.response.statusCode = 200;
      req.response.headers.contentType = ContentType.json;
      req.response.write('{"ok":true}');
      await req.response.close();
    }));
    final relais = await RelaisPhp.lancer(plus: {
      'RELAIS_SMS_PILOTE': 'http',
      'RELAIS_SMS_HTTP_URL': 'http://127.0.0.1:${gw.port}/sms',
      'RELAIS_SMS_HTTP_CLE': 'cle-essai-locale',
      'RELAIS_SMS_EXPEDITEUR': 'CBG',
    });
    final tmp = Directory.systemTemp.createTempSync('essai-sms-');
    final mere = await Mere.creer(ConfigMere(
        port: 0, dbChemin: '${tmp.path}${Platform.pathSeparator}mere.db', admin: 'adm-essai', relais: relais.url, secretRelais: secretMere,
        cleBase64: base64.encode(List.filled(32, 7)),
        dossierFichiers: '${tmp.path}${Platform.pathSeparator}scans', dossierSauvegardes: '${tmp.path}${Platform.pathSeparator}sauvegardes'));
    await mere.demarrer();
    final bilan = <String, Object?>{'identite': {'nom': IdentiteClinique.nom, 'telephoneRdv': IdentiteClinique.telephoneRdv}};
    try {
      Future<void> fiche(String col, String id, Map<String, Object?> data) =>
          mere.base.exec('INSERT INTO fiches(collection,id,data,fieldseq,archive) VALUES(?,?,?,?,0) ON CONFLICT(collection,id) DO UPDATE SET data=excluded.data', [col, id, jsonEncode(data), '{}']);
      Future<String> php(String code) async {
        final r = await Process.run('php', ['-r', code], runInShell: false);
        return '${r.stdout}'.trim();
      }
      String requete(String sql) => 'try{\$p=new PDO("sqlite:${relais.dossier.path.replaceAll('\\', '/')}/relais.sqlite");echo json_encode(\$p->query("$sql")->fetchAll(PDO::FETCH_ASSOC));}catch(Throwable \$e){echo json_encode(["err"=>\$e->getMessage()]);}';

      final demain = DateTime.now().add(const Duration(days: 1));
      String d2(int n) => n.toString().padLeft(2, '0');
      final dateRdv = '${demain.year}-${d2(demain.month)}-${d2(demain.day)}T09:00';
      await fiche('patients', 'P-OUI', {'id': 'P-OUI', 'nom': 'ESSAIA', 'prenom': 'Koffi', 'telephone': '0100000001', 'consentementSms': true});
      await fiche('patients', 'P-NON', {'id': 'P-NON', 'nom': 'ESSAIB', 'prenom': 'Ama', 'telephone': '0100000002', 'consentementSms': false});
      await fiche('rendezvous', 'R1', {'id': 'R1', 'patientId': 'P-OUI', 'date': dateRdv, 'statut': 'planifiee'});
      await fiche('rendezvous', 'R2', {'id': 'R2', 'patientId': 'P-NON', 'date': dateRdv, 'statut': 'planifiee'});
      await fiche('parametres', 'v-rdv', {'cle': cleSmsRappelRdvActif, 'famille': 'sms', 'type': 'booleen', 'valeur': true, 'defaut': null, 'dateEffet': null, 'version': 1, 'auteur': 'U-1', 'statut': 'actif'});
      for (final x in smsModelesProposes) {
        await fiche('modelesMessage', 'M-${x.$1}', {'id': 'M-${x.$1}', 'occasion': x.$1, 'libelle': x.$2, 'texte': x.$3, 'actif': true});
      }
      await mere.pont.sms.regler({'actif': true});

      // 1. rappel de rendez-vous automatique
      final auto = await mere.pont.sms.executerAutomatiques();
      bilan['auto'] = auto;
      // 2. envoi manuel d'un rappel composé par le gabarit {{nom}} {{clinique}} {{rdv}}
      final modeleRdv = smsModelesProposes.firstWhere((x) => x.$1 == 'rdv').$3;
      final c = smsComposer(modele: modeleRdv, numero: '0100000001', clinique: IdentiteClinique.nom, telephone: IdentiteClinique.telephoneRdv, rdv: '03/12/2026 à 14h30');
      bilan['gabarit_rdv'] = {'modele': modeleRdv, 'texte': c.texte, 'nomRetire': c.nomRetire, 'refus': c.refus?.code};
      final man = await mere.pont.sms.envoyer({'numero': c.numero, 'texte': c.texte, 'modele': 'Rappel de rendez-vous', 'auteur': 'U-1', 'patient_id': 'P-OUI'});
      bilan['manuel'] = man;
      // 3. « résultat disponible » : le modèle de la maquette est refusé par le contrôle (contenu médical)
      final modeleRes = cfaModelesProposes.firstWhere((x) => x.$1 == 'resultat').$3;
      final r = smsComposer(modele: modeleRes, numero: '0100000001', clinique: IdentiteClinique.nom);
      bilan['resultat_disponible'] = {'modele': modeleRes, 'refus': r.refus?.code, 'motif': r.refus?.motif};
      Object? refusMere;
      try {
        await mere.pont.sms.envoyer({'numero': '+2290100000001', 'texte': 'Bonjour, votre résultat est disponible à ${IdentiteClinique.nom}.', 'patient_id': 'P-OUI'});
      } on Err catch (e) {
        refusMere = {'code': e.code, 'motif': e.motif};
      }
      bilan['resultat_refus_mere'] = refusMere;
      bilan['relais_file_avant_cron'] = jsonDecode(await php(requete('select uid,statut,tentatives,length(numero) ln,length(texte) lt from sms_sortants')));
      // 4. le cron du relais : un passage de relais:sms-envoyer
      final cron = await relais.artisan(['relais:sms-envoyer', '--no-interaction']);
      bilan['cron'] = '${cron.stdout}${cron.stderr}'.trim();
      bilan['passerelle_recu'] = recus;
      await mere.pont.sms.suivre();
      bilan['journal_mere'] = await mere.pont.sms.journal();
      bilan['relais_file_apres_cron'] = jsonDecode(await php(requete('select uid,statut,tentatives,numero,texte from sms_sortants')));
      bilan['relais_audit'] = jsonDecode(await php(requete('select acteur,action,detail from relais_audit order by rowid')));
      File('${dir.path}/sms.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert(bilan));
      // vérifications
      expect(recus.length, 2, reason: 'deux SMS (automatique + manuel) arrivent à la passerelle');
      for (final x in recus) {
        final cor = (x['corps'] as Map);
        expect(x['auth'], 'Bearer cle-essai-locale');
        expect('${cor['text']}', contains(IdentiteClinique.nom));
        expect('${cor['text']}', isNot(contains('ESSAIA')));
        expect('${cor['text']}', isNot(contains('{{')));
      }
      expect(bilan['resultat_refus_mere'], isNotNull);
      expect((bilan['relais_file_apres_cron'] as List).every((l) => (l as Map)['numero'] == null || l['numero'] == ''), isTrue, reason: 'numéro et texte effacés');
    } finally {
      File('${dir.path}/sms.json').existsSync() ? null : File('${dir.path}/sms.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert(bilan));
      await gw.close(force: true);
      await mere.arreter();
      await relais.arreter();
      try {
        tmp.deleteSync(recursive: true);
      } catch (_) {}
    }
  });
}
