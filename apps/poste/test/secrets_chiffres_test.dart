import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show ConfigEmecef, mecefColSecrets, mecefIdJetonClinique, rhColSecretsBadges, rhcBadgeQR;
import 'package:sigh_poste/donnees/emecef_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/secrets_clinique.dart';
import 'package:sigh_poste/modules/m10/rhe_complements.dart' show rheCleBadges, rheColSecrets, rheQrBadgeSigne, rheVerifierQrBadge;
import 'package:sigh_poste/sync/configuration_sync.dart';
import 'package:sigh_sync/src/mere.dart';

/// LES SECRETS DE LA CLINIQUE CHIFFRÉS PARTOUT (décision de l'utilisateur du 10/12/2026) : le jeton e-MECeF et la clé de signature des badges ne sont jamais écrits en clair — ni au
/// magasin, ni dans la base de la mère, ni dans son journal d'opérations, ni dans ses sauvegardes. Le poste qui s'en sert les déchiffre au moment de l'usage : la caisse fileul
/// transmet toujours avec le jeton, la signature des badges marche toujours.
const jeton = 'JETON-SECRET-EMECEF-0123456789';
final cle = List<int>.generate(32, (i) => (i * 7 + 3) % 256);

Magasin poste() => Magasin({'secretsEmecef': [], 'secretsRh': [], 'audit': []}, 'POSTE');

/// Ce que la mère diffuse au fileul (la fiche telle quelle, `ApplicateurConfiguration` l'applique ainsi).
void diffuser(Magasin de, Magasin vers, String collection) {
  for (final f in de.collection(collection).toutes) {
    vers.collection(collection).appliquerDistante({...f});
  }
}

void main() {
  setUp(() => SecretsClinique.cleClinique = () => cle);
  tearDown(() => SecretsClinique.cleClinique = null);

  test('la saisie du jeton à la mère : la fiche ne porte que le chiffré ; le magasin entier ne contient pas le jeton', () {
    final m = poste();
    expect(ecrireJetonClinique(m, jeton, maintenant: DateTime(2026, 12, 10)), isNull);
    final f = m.collection(mecefColSecrets).parId(mecefIdJetonClinique)!;
    expect('${f[SecretsClinique.champ]}', isNotEmpty);
    expect(f['jeton'], isNull, reason: 'le champ clair n’est jamais écrit');
    expect(jsonEncode(m.collection(mecefColSecrets).toutes), isNot(contains(jeton)));
    expect(jsonEncode(m.collection('audit').toutes), isNot(contains(jeton)), reason: 'le journal d’audit ne porte que le geste');
    expect(jetonCliniqueDuPoste(m), jeton, reason: 'déchiffré en mémoire au moment de l’usage');
  });

  test('la caisse FILEUL reçoit la fiche chiffrée et transmet avec le jeton (faux serveur e-MECeF) ; sans la clé de la clinique, elle ne le lit pas', () async {
    final mere = poste();
    ecrireJetonClinique(mere, jeton, maintenant: DateTime(2026, 12, 10));
    final fileul = poste();
    diffuser(mere, fileul, mecefColSecrets);
    expect(jetonCliniqueDuPoste(fileul), jeton);
    String? recu;
    final faux = MockClient((req) async {
      recu = req.headers['Authorization'];
      return http.Response('{"status":true,"version":"1.0","ifu":"0000000000000","nim":"ED0000000","tokenValid":"2099-01-01T00:00:00"}', 200, headers: {'content-type': 'application/json'});
    });
    final config = configEmecefDuPoste(fileul, DateTime(2026, 12, 10));
    expect(config.jeton, jeton);
    final r = await transportHttpEmecef(ConfigEmecef(adresseApi: 'https://emecef.essai.local', jeton: config.jeton), client: faux, delai: const Duration(seconds: 5))('GET', '/api/info/status', null);
    expect(r.statut, 200);
    expect(recu, 'Bearer $jeton', reason: 'le serveur e-MECeF reçoit le jeton de la clinique');
    SecretsClinique.cleClinique = () => List<int>.filled(32, 9);
    expect(jetonCliniqueDuPoste(fileul), isEmpty, reason: 'une autre clé ne le lit pas : jamais deviné');
  });

  test('la clé des badges : rangée chiffrée, la signature marche à la mère et se vérifie sur un fileul qui a reçu la fiche', () {
    final mere = poste();
    final k = rheCleBadges(mere)!;
    final f = mere.collection(rheColSecrets).toutes.single;
    expect(f['cle'], isNull);
    expect(jsonEncode(f), isNot(contains(k)));
    final badge = <String, Object?>{'id': 'B1', 'numero': 'BDG-0001', 'matricule': 'MAT-0001', 'agentId': 'PER001', 'statut': 'actif'};
    final qr = rheQrBadgeSigne(mere, badge);
    expect(qr, isNot(rhcBadgeQR(badge)), reason: 'le QR est signé');
    expect(rheVerifierQrBadge(mere, qr).verdict, 'valide');
    final fileul = poste();
    diffuser(mere, fileul, rheColSecrets);
    expect(rheVerifierQrBadge(fileul, qr).verdict, 'valide', reason: 'le fileul vérifie avec la clé reçue, déchiffrée en mémoire');
  });

  test('migration : une fiche en clair d’avant le 10/12/2026 est rechiffrée UNE fois, son champ clair vidé, la valeur intacte', () {
    final m = poste();
    m.collection(mecefColSecrets).ajouterSansJournal({'id': mecefIdJetonClinique, 'statut': 'actif', 'jeton': jeton});
    m.collection(rhColSecretsBadges).ajouterSansJournal({'id': 'CLE-BADGES', 'statut': 'actif', 'cle': 'ab' * 32});
    expect(SecretsClinique.migrerSecretsEnClair(m), 2);
    expect(SecretsClinique.migrerSecretsEnClair(m), 0, reason: 'une seule fois');
    expect(jsonEncode([...m.collection(mecefColSecrets).toutes, ...m.collection(rhColSecretsBadges).toutes]), allOf(isNot(contains(jeton)), isNot(contains('ab' * 32))));
    expect(jetonCliniqueDuPoste(m), jeton);
    expect(rheCleBadges(m, creer: false), 'ab' * 32);
  });

  test('de bout en bout : publiés à une VRAIE mère (base en clair, le pire cas), ni sa base, ni son journal, ni sa sauvegarde ne contiennent un secret', () async {
    final d = Directory.systemTemp.createTempSync('sigh-secrets-');
    addTearDown(() {
      try {
        d.deleteSync(recursive: true);
      } catch (_) {}
    });
    final service = await Mere.creer(ConfigMere(port: 0, dbChemin: '${d.path}/mere.db', admin: 'adm', dossierSauvegardes: '${d.path}/s'));
    await service.demarrer();
    addTearDown(service.arreter);
    SecretsClinique.cleClinique = () => base64.decode(service.pont.cleBase64);
    final m = poste();
    ecrireJetonClinique(m, jeton, maintenant: DateTime(2026, 12, 10));
    final cleBadges = rheCleBadges(m)!;
    final pub = PublicateurConfiguration(m, publierVersMereLocale(port: service.portEcoute, admin: 'adm'), delai: Duration.zero, collections: {mecefColSecrets, rhColSecretsBadges});
    expect(await pub.pousser(), 2);
    bool porte(List<int> octets, String s) => latin1.decode(octets, allowInvalid: true).contains(s) || utf8.decode(octets, allowMalformed: true).contains(s);
    for (final f in d.listSync().whereType<File>()) {
      final o = f.readAsBytesSync();
      expect(porte(o, jeton) || porte(o, cleBadges), isFalse, reason: '${f.path} (base ou journal de la mère)');
    }
    final ops = await service.base.select("SELECT champs FROM operations WHERE collection IN ('secretsEmecef','secretsRh')");
    expect(ops, hasLength(2));
    expect(jsonEncode(ops), allOf(isNot(contains(jeton)), isNot(contains(cleBadges)), contains(SecretsClinique.champ)), reason: 'le journal d’opérations ne porte que le chiffré');
    final sauvegarde = await service.sauvegarderChiffre(prefixe: 'essai');
    final clair = await service.pont.env.dechiffrerOctets(File(sauvegarde).readAsBytesSync(), 'sauvegarde-mere');
    expect(porte(clair, jeton) || porte(clair, cleBadges), isFalse, reason: 'même déchiffrée, la sauvegarde ne porte que le chiffré');
  });
}
