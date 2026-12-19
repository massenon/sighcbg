// Direction, 23/11/2026 : les types de certificat à trame (repos, initial, guérison, grossesse) ; le terme maximal d'un certificat de grossesse est branché sur la trame. Depuis le 25/11/2026,
// AUCUN type n'est écrit dans le code (le jeu livré est vidé) : la trame d'un type se lit de SA fiche, jamais d'une table par identifiant.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  test('les types ne viennent que de la collection : la fabrique lit les fiches, ignore les archivées, n’invente rien', () {
    expect(patTypesPieceDe(const []), isEmpty, reason: 'un poste neuf n’a aucun type');
    final t = patTypesPieceDe([
      {'id': 'TPC-T1', 'sigle': 'TST', 'libelle': 'Type de test', 'direction': 'DG/DE', 'tarifCode': 'CERT-TST', 'statut': 'actif'},
      {'id': 'TPC-T2', 'sigle': 'ARC', 'libelle': 'Archivé', 'direction': 'DA', 'statut': 'archive'},
      {'id': 'TPC-T3', 'sigle': 'PNU', 'libelle': 'Avec examens', 'direction': 'CN', 'tarifCode': '', 'examens': ['LAB-A', 'LAB-B']},
    ]);
    expect([for (final x in t) x.id], ['TPC-T1', 'TPC-T3']);
    expect(t.first.tarifCode, 'CERT-TST');
    expect(t.last.tarifCode, isNull, reason: 'un code vide n’est pas un tarif');
    expect(t.last.examens, ['LAB-A', 'LAB-B']);
    expect(patSigleLibre('tst', [{'sigle': 'TST'}]), isFalse);
    expect(patSigleLibre('NEW', [{'sigle': 'TST'}]), isTrue);
  });

  test('la trame d\'un type : SEUL le champ de sa fiche la donne ; aucune trame par identifiant ; une trame inconnue n\'en est pas une', () {
    expect(patTrameDuType('TPC01'), isNull, reason: 'plus aucune table de trames par identifiant dans le code');
    expect(patTrameDuType('TPC01', {'trame': 'grossesse'}), 'grossesse');
    expect(patTrameDuType('X', {'trame': 'repos'}), 'repos');
    expect(patTrameDuType('X', {'trame': 'inexistante'}), isNull);
    expect([for (final t in patTramesProposees()) t.$1], [for (final t in cfaTypesCertificat) t.id]);
    expect(patTextePrixType(tarife: true, prix: null), 'prix à valider');
    expect(patTextePrixType(tarife: false, prix: null), 'non tarifé');
  });

  test('reprise des trames d’avant (non destructive) : la fiche TPC01 sans champ trame reçoit « grossesse », une fois ; un choix de la clinique n’est jamais touché', () {
    expect(patTramesAReprendre([{'id': 'TPC01', 'sigle': 'ATG'}]), {'TPC01': {'trame': 'grossesse'}});
    expect(patTramesAReprendre([{'id': 'TPC01', 'trame': ''}]), isEmpty, reason: 'champ présent, même vide : choix de la clinique');
    expect(patTramesAReprendre([{'id': 'TPC01', 'trame': 'repos'}]), isEmpty);
    expect(patTramesAReprendre([{'id': 'TPC02'}]), isEmpty);
    expect(patTramesAReprendre(const []), isEmpty, reason: 'poste neuf : rien');
  });

  test('composer : la trame se remplit des mentions, le texte libre suit', () {
    final c = patComposerContenu('repos', {'duree': '3', 'dateDebut': '2026-10-30'}, praticien: 'Dr X', patient: 'A B', complement: 'Repos strict.');
    expect(c, startsWith('Je soussigné(e), Dr X, certifie avoir examiné ce jour A B'));
    expect(c, contains('repos de 3 jour(s) à compter du 30/10/2026'));
    expect(c, endsWith('\nRepos strict.'));
    expect(patComposerContenu('inconnue', const {}, praticien: 'x', patient: 'y', complement: ' libre '), 'libre');
  });

  test('refus nommés : mention vide, terme hors des bornes du réglage ; le terme maximal est celui qu\'on passe', () {
    expect(patRefusTrame('repos', {'duree': '3'}, termeMax: 45)?.code, 'TRAME_CHAMP_REQUIS');
    expect(patRefusTrame('repos', {'duree': '3', 'dateDebut': '2026-10-30'}, termeMax: 45), isNull);
    final g = {'termeSemaines': '46', 'datePresumee': '2026-12-01'};
    expect(patRefusTrame('grossesse', g, termeMax: 45)?.code, 'TERME_HORS_BORNES');
    expect(patRefusTrame('grossesse', g, termeMax: 50), isNull, reason: 'le réglage daté fait la borne');
    expect(patRefusTrame('grossesse', {...g, 'termeSemaines': '0'}, termeMax: 50)?.code, 'TERME_HORS_BORNES');
    expect(seuilEntierA(const [], cfaCleTermeMaxCertificat, '2026-11-23'), 45, reason: 'valeur d\'attente sans fiche en base');
  });
}
