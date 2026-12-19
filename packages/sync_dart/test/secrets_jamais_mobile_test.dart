import 'package:sigh_domaine/sigh_domaine.dart' show mecefColSecrets, rhColSecretsBadges;
import 'package:sigh_sync/src/mere.dart';
import 'package:test/test.dart';

/// LES SECRETS DE LA CLINIQUE NE DESCENDENT JAMAIS VERS UN TÉLÉPHONE (10/12/2026) : la clé de signature des badges (`secretsRh`) et le jeton e-MECeF (`secretsEmecef`), écrits par la
/// mère (famille R), arrivent aux postes desktop et JAMAIS à un téléphone — au chemin de lecture du mobile (`tirerPour`) comme à la diffusion par le relais (`Pont.diffuser`, garde
/// explicite `collectionsSecretsJamaisMobile`).
void main() {
  var n = 0;
  Map<String, Object?> op(String collection, String fiche, Map<String, Object?> champs) =>
      {'id': 'op-${n++}', 'collection': collection, 'fiche': fiche, 'type': 'creer', 'hlc': DateTime(2026, 12, 10, 9).millisecondsSinceEpoch, 'champs': champs, 'vu': <String, Object?>{}};

  test('les deux collections de secrets sont de la configuration de la mère, jamais vers un téléphone (garde explicite)', () {
    for (final c in [mecefColSecrets, rhColSecretsBadges]) {
      expect(familles[c], 'R', reason: c);
      expect(collectionsSecretsJamaisMobile, contains(c), reason: c);
      expect(collectionsPosteSeulement, contains(c), reason: c);
    }
  });

  test('écrits par la mère : un poste les reçoit, un téléphone (de tout profil) n’en reçoit RIEN', () async {
    final m = await Mere.creer(ConfigMere(port: 0, dbChemin: ':memory:'));
    final mere = Appareil('MERE', 'mere');
    expect((await m.traiter(op(mecefColSecrets, 'JETON-EMECEF', {'jeton': 'JETON-SECRET-ESSAI'}), mere))['statut'], 'acceptee');
    expect((await m.traiter(op(rhColSecretsBadges, 'CLE-BADGES', {'cle': 'CLE-SECRETE-ESSAI'}), mere))['statut'], 'acceptee');
    final pourPoste = (await m.tirerPour(Appareil('M0', 'mere'), 0, 1000))['ops'] as List;
    expect({for (final o in pourPoste) (o as Map)['collection']}, containsAll([mecefColSecrets, rhColSecretsBadges]), reason: 'les postes desktop les reçoivent');
    for (final profil in ['soignant', 'reception', 'direction']) {
      final pourTel = (await m.tirerPour(Appareil('T-$profil', 'mobile', profil), 0, 1000))['ops'] as List;
      final vus = {for (final o in pourTel) (o as Map)['collection']};
      expect(vus.intersection({mecefColSecrets, rhColSecretsBadges}), isEmpty, reason: 'profil $profil : $vus');
      expect('$pourTel', isNot(contains('SECRET')), reason: 'aucune valeur secrète dans ce qui descend au téléphone ($profil)');
    }
  });

  test('un téléphone ne peut pas écrire un secret (la mère refuse)', () async {
    final m = await Mere.creer(ConfigMere(port: 0, dbChemin: ':memory:'));
    final r = await m.traiter(op(mecefColSecrets, 'JETON-EMECEF', {'jeton': 'FAUX'}), Appareil('T1', 'mobile', 'soignant'));
    expect(r['statut'], 'refusee', reason: '$r');
  });
}
