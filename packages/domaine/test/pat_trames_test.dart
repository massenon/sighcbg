// Direction, 23/11/2026 : trois types de certificat au registre unique (repos, initial, guérison), « à valider », sans prix inventé, avec leur modèle de trame ; le terme maximal d'un certificat de
// grossesse est branché sur la trame de l'attestation de grossesse.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  test('les trois types : sigles libres, aucune collision, prestation de grille propre', () {
    final ids = [for (final t in patTypesPieceCertificatsDirection) t.id];
    expect(ids, ['TPC17', 'TPC18', 'TPC19']);
    final existants = [for (final t in patTypesPiece) {'id': t.id, 'sigle': t.sigle, 'tarifCode': t.tarifCode}];
    for (final t in patTypesPieceCertificatsDirection) {
      expect(patSigleLibre(t.sigle, existants), isTrue, reason: t.sigle);
      expect(patFicheTypeCertificatAAmorcer(t, existants), isNotNull);
    }
    final f = patFicheTypeCertificatAAmorcer(patTypesPieceCertificatsDirection.first, existants)!;
    expect(f['aValider'], isTrue);
    expect(f['trame'], 'repos');
    expect(f['statut'], 'actif');
  });

  test('une fiche déjà présente (même identifiant) n\'est pas recréée ; un sigle pris n\'est jamais dupliqué', () {
    final t = patTypesPieceCertificatsDirection.first;
    expect(patFicheTypeCertificatAAmorcer(t, [{'id': 'TPC17', 'sigle': 'XXX'}]), isNull);
    expect(patFicheTypeCertificatAAmorcer(t, [{'id': 'TPC99', 'sigle': 'crp'}]), isNull);
  });

  test('la prestation de grille est une identité SANS PRIX : jamais tarifée, « à valider »', () {
    for (final t in patTypesPieceCertificatsDirection) {
      final p = patPrestationTypeCertificat(t);
      expect(p['codeGrille'], t.tarifCode);
      expect(p['famille'], 'CERTIFICAT');
      expect(p.keys.where((k) => k.toLowerCase().startsWith('prix')), isEmpty);
      expect(tarMesurerSansPrix(ReferentielTarifs([p], const []), '2026-11-23').nombre('jamais_tarife'), 1);
    }
    expect(patTextePrixType(tarife: true, prix: null), 'prix à valider');
    expect(patTextePrixType(tarife: false, prix: null), 'non tarifé');
  });

  test('la trame d\'un type : le champ de la fiche l\'emporte, sinon le défaut ; une trame inconnue n\'en est pas une', () {
    expect(patTrameDuType('TPC01'), 'grossesse');
    expect(patTrameDuType('TPC18'), 'initial');
    expect(patTrameDuType('TPC02'), isNull);
    expect(patTrameDuType('TPC02', {'trame': 'repos'}), 'repos');
    expect(patTrameDuType('TPC02', {'trame': 'inexistante'}), isNull);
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
