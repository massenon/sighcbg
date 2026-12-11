// LIBELLÉS DE RÔLE RÉGLABLES (décision du 09/12/2026, point E). Vecteurs : `test/vecteurs/libelles_roles.json`. Le défaut est celui de l'INSTALLATION (`IdentiteClinique.libellesRolesDefaut`) :
// l'essai le lit, il ne cite aucun libellé d'installation.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

List<Map<String, Object?>> _liste(Object? v) => [for (final x in (v as List? ?? const [])) (x as Map).cast<String, Object?>()];
Map<String, String> _table(Object? v) => {for (final e in (v as Map).entries) '${e.key}': '${e.value}'};

void main() {
  final v = lireVecteurs('libelles_roles');
  tearDown(LibellesRoles.reinitialiser);

  group('lecture du réglage', () {
    for (final c in _liste(v['lecture'])) {
      test('${c['cas']}', () => expect(libellesRolesLus(c['valeur']), _table(c['attendu'])));
    }
    test('aller-retour texte', () {
      const t = {'da': 'Gérance', 'agentadmin': 'Secrétariat'};
      expect(libellesRolesLus(libellesRolesTexte(t)), t);
    });
  });

  group('version en vigueur à la date', () {
    for (final c in _liste(v['versions'])) {
      test('${c['cas']}', () {
        final attendu = c['attendu'] == 'defaut' ? libellesRolesLus(IdentiteClinique.libellesRolesDefaut) : _table(c['attendu']);
        expect(libellesRolesA(_liste(c['fiches']), '${c['date']}'), attendu);
      });
    }
  });

  group('gabarits et statuts qui citent un rôle', () {
    for (final c in _liste(v['gabarits'])) {
      test('${c['cas']}', () {
        LibellesRoles.appliquer(_table(c['regles']));
        final obtenu = c['etatBesoin'] != null ? etatBesoin(c['etatBesoin']).libelle : avecLibellesRoles('${c['gabarit']}');
        expect(obtenu, c['attendu']);
      });
    }
  });

  test('le registre déclare le réglage, défaut = celui de l’installation, jamais sur un téléphone', () {
    final d = definitionDeParametre(cleLibellesRoles)!;
    expect(d.type, TypeParametre.texte);
    expect(d.defaut, IdentiteClinique.libellesRolesDefaut);
    expect(d.mobile, isFalse);
    // La graine de l'installation nomme au moins le rôle qui arbitre les besoins et l'agent administratif ; les identifiants ne changent pas.
    expect(libellesRolesLus(IdentiteClinique.libellesRolesDefaut).keys, containsAll([roleArbitreBesoins, 'agentadmin']));
  });

  test('la matrice et les rôles de l’écran M14 affichent le libellé réglé ; l’identifiant ne change pas', () {
    LibellesRoles.appliquer({'da': 'Gérance'});
    final m = MatriceDroits.depuisJson(const {
      'roles': [
        {'id': 'da', 'label': 'Origine'},
        {'id': 'medecin', 'label': 'Médecin'}
      ]
    });
    expect(m.libelle('da'), 'Gérance');
    expect(m.libelle('medecin'), 'Médecin');
    expect(m.libelle('inconnu'), isNull);
    expect(m.roleConnu('da'), isTrue);
    final roles = secRoles(const [
      {'id': 'da', 'label': 'Origine', 'short': 'Or.'}
    ], const {
      'da': {'role': 'da', 'libelle': 'Renommé', 'libelleCourt': 'Ren.'}
    });
    expect(roles.single.id, 'da');
    expect(roles.single.label, 'Gérance');
    expect(roles.single.short, 'Gérance');
    expect(roles.single.labelOrigine, 'Origine');
    // Table vide : aucun rôle réglé, la matrice et le renommage parlent seuls.
    LibellesRoles.appliquer(const {});
    expect(m.libelle('da'), 'Origine');
    expect(secRoles(const [
      {'id': 'da', 'label': 'Origine'}
    ], const {
      'da': {'role': 'da', 'libelle': 'Renommé'}
    }).single.label, 'Renommé');
  });
}
