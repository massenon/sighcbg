// LE TEXTE DU QR D'APPAIRAGE ET LA SOUS-LIGNE DU TÉLÉPHONE ATTRIBUÉ (essai piloté du 25/11/2026, défauts 2 et 5).
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  const cle = 'Il1O0oQ+/xyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123=';

  test('le texte du QR porte le code, la clé exacte et le relais ; le téléphone le relit', () {
    final t = mobTexteQrAppairage(code: 'abcd2345', cle: 'Il1O 0oQ+ /xyz ABCD EFGH IJKL MNOP QRST UVWX YZ01 23=', relais: 'https://relais.exemple.bj');
    expect(t, 'SIGHAPP1|ABCD2345|$cle|https://relais.exemple.bj');
    final l = mobLireTexteQr('  $t\n')!;
    expect((l.code, l.cle, l.relais), ('ABCD2345', cle, 'https://relais.exemple.bj'));
  });

  test('sans relais : le champ reste vide (le téléphone garde le relais de la clinique)', () {
    final l = mobLireTexteQr(mobTexteQrAppairage(code: 'ABCD2345', cle: cle))!;
    expect(l.relais, isNull);
  });

  test('une seule forme : le QR de l’écran « Clé de clinique » est celui de la fenêtre du code ; l’ancienne forme se relit encore', () {
    expect(mrbPayloadQrMobile(code: 'ABCD2345', cleBase64: cle), mobTexteQrAppairage(code: 'ABCD2345', cle: cle));
    final l = mobLireTexteQr('sigh-mobile:1:ABCD2345:$cle')!;
    expect((l.code, l.cle, l.relais), ('ABCD2345', cle, null));
  });

  test('un autre texte n’est pas lu : rien n’est inventé', () {
    expect(mobLireTexteQr(cle), isNull);
    expect(mobLireTexteQr('SIGHAPP2|ABCD2345|$cle|'), isNull);
    expect(mobLireTexteQr('SIGHAPP1||$cle|'), isNull);
    expect(mobLireTexteQr('SIGHAPP1|ABCD2345'), isNull);
  });

  test('la clé en groupes de 4, sans perdre un caractère', () {
    final g = mobGroupesCle(cle);
    expect(g.first, 'Il1O');
    expect(g.every((x) => x.length <= 4), isTrue);
    expect(g.join(), cle);
    expect(mobCleSansEspaces(g.join(' ')), cle);
  });

  test('« Téléphone attribué à » : le nom une fois, la sous-ligne est le rôle', () {
    expect(appSousLigneAttribue(nom: 'ADMIN Essai', libelle: 'ADMIN Essai (Administrateur)', role: 'admin'), 'Administrateur');
    expect(appSousLigneAttribue(nom: 'ADMIN Essai', libelle: 'ADMIN Essai', role: 'admin'), 'admin');
    expect(appSousLigneAttribue(nom: 'ADMIN Essai', libelle: 'ADMIN Essai'), isNull);
    expect(appSousLigneAttribue(nom: 'Inès Soins', libelle: 'Inès Soins (Infirmier)'), 'Infirmier');
    expect(appSousLigneAttribue(nom: 'Inès', role: 'infirmier'), 'infirmier');
  });
}
