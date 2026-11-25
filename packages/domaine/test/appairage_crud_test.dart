import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// L'appairage attribué à un utilisateur système, son CRUD et ses notifications (Direction, 24/11/2026).
void main() {
  group('session sur un poste attribué', () {
    test('un poste attribué n’ouvre de session que pour SON utilisateur ; un poste partagé pour tous', () {
      expect(appRefusSessionPoste(utilisateurAttribue: 'USR004', compteId: 'USR004'), isNull);
      final r = appRefusSessionPoste(utilisateurAttribue: 'USR004', compteId: 'USR001');
      expect(r?.code, 'poste_attribue');
      expect(r!.geste, contains('Appareils et appairage'));
      expect(appRefusSessionPoste(utilisateurAttribue: null, compteId: 'USR001'), isNull);
      expect(appRefusSessionPoste(utilisateurAttribue: '', compteId: 'USR001'), isNull);
    });
  });

  group('utilisateurs proposés', () {
    final comptes = <Map<String, Object?>>[
      {'id': 'USR001', 'nomComplet': 'Admin Système', 'role': 'admin', 'statut': 'actif'},
      {'id': 'USR002', 'nomComplet': 'Awa Caisse', 'role': 'caissier', 'statut': 'actif'},
      {'id': 'USR003', 'nomComplet': 'Ancien', 'role': 'caissier', 'statut': 'archive'},
      {'id': 'USR004', 'nomComplet': 'Rose RH', 'role': 'rh', 'statut': 'actif'},
      {'id': 'USR005', 'nomComplet': 'Sans rôle connu', 'role': 'inconnu', 'statut': 'actif'},
      {'id': 'USR006', 'nomComplet': 'Déjà appairé', 'role': 'caissier', 'statut': 'actif'},
    ];
    String? lib(String r) => const {'admin': 'Administrateur', 'caissier': 'Caissier', 'rh': 'RH'}[r];
    test('comptes actifs, rôle connu et non archivé, sans appairage actif ; libellé nom (rôle) ; triés', () {
      final l = appUtilisateursAppairables(comptes, dejaAttribues: {'USR006'}, libelleRole: lib, roleArchive: (r) => r == 'rh');
      expect(l.map((u) => u.id), ['USR001', 'USR002']);
      expect(l.first.libelle, 'Admin Système (Administrateur)');
      expect(l.last.role, 'caissier');
    });
  });

  group('contrôles', () {
    test('la durée de validité est bornée par la DÉFINITION du réglage (jamais un nombre écrit)', () {
      final d = definitionDeParametre(cleValiditeCodeAppairage)!;
      expect(appRefusValidite(null), isNull);
      expect(appRefusValidite(''), isNull);
      expect(appRefusValidite(d.min!.toInt()), isNull);
      expect(appRefusValidite('${d.max!.toInt()}'), isNull);
      expect(appRefusValidite(d.max!.toInt() + 1)?.code, 'validite_invalide');
      expect(appRefusValidite(0)?.code, 'validite_invalide');
      expect(appRefusValidite('abc')?.code, 'validite_invalide');
      expect(appRefusValidite(2.5)?.code, 'validite_invalide');
    });
    test('le motif d’une révocation est obligatoire', () {
      expect(appRefusMotif('  ')?.code, 'motif_requis');
      expect(appRefusMotif('Poste volé'), isNull);
    });
    test('état d’un code : émis, expiré, annulé', () {
      expect(appEtatCode(annule: false, utilise: false, expireMs: 100, maintenantMs: 50), appEtatCodeEmis);
      expect(appEtatCode(annule: false, utilise: false, expireMs: 100, maintenantMs: 150), appEtatCodeExpire);
      expect(appEtatCode(annule: true, utilise: false, expireMs: 100, maintenantMs: 50), appEtatCodeAnnule);
      expect(appLibelleEtat(appEtatRevoque), 'Révoqué');
    });
  });

  group('notifications', () {
    test('chaque type a un texte, sans le code ni un secret', () {
      for (final t in appTypesEvenements) {
        final n = appNotification({
          'type': t,
          'etiquette': 'Caisse 2',
          'role': 'fileul',
          'utilisateur_libelle': 'Awa Caisse (Caissier)',
          'profil': 'caissier',
          'motif': 'Poste remplacé',
          'motif_code': 'code_expire',
          'code': 'ABCD2345',
          'cle': 'CLE-SECRETE',
          'jeton': 'xyz.secret',
        }, libelleProfil: (p) => p == 'caissier' ? 'Caissier' : p);
        expect(n.titre, startsWith(appLibelleEvenement(t)));
        expect(n.titre, contains('Caisse 2'));
        for (final secret in ['ABCD2345', 'CLE-SECRETE', 'xyz.secret']) {
          expect('${n.titre} ${n.detail}', isNot(contains(secret)), reason: t);
        }
      }
    });
    test('un échec nomme le motif lisible ; une révocation porte son motif ; priorités', () {
      expect(appNotification({'type': appEvtEchec, 'motif_code': 'code_utilise'}).detail, contains('code déjà utilisé'));
      expect(appNotification({'type': appEvtAppareilRevoque, 'etiquette': 'X', 'motif': 'Poste volé'}).detail, contains('Motif : Poste volé'));
      expect(appPrioriteNotification(appEvtAppareilRevoque), 'haute');
      expect(appPrioriteNotification(appEvtCodeEmis), 'normale');
    });

    test('25/11/2026 : la cloche d’un code émis n’invite pas à chercher un code introuvable : elle dit qu’il ne se relit pas et comment en régénérer un', () {
      final d = appNotification({'type': appEvtCodeEmis, 'etiquette': 'Téléphone accueil', 'role': 'mobile'}).detail;
      expect(d, contains('ne se relit nulle part'));
      expect(d, contains('régénérer'));
      expect(d, isNot(contains('affiché qu’une fois')));
    });
  });

  test('le geste « gérer l’appairage » est un geste réservé de l’écran des appareils', () {
    final g = gesteReserve(gesteGererAppairage)!;
    expect(g.ecran, 'mere-appareils');
    expect(g.rolesDefaut, isNotEmpty);
  });
}
