import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/identifiants.dart';
import 'package:sigh_poste/core/parametres_poste.dart';
import 'package:sigh_poste/core/profil_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';

/// LA SESSION SUR UN POSTE ATTRIBUÉ (Direction, 24/11/2026) : un poste fileul dont le code d'appairage a été attribué à un utilisateur système n'ouvre de session QUE pour
/// ce compte ; un poste partagé (sans attribution) ouvre celle de tout compte actif. L'attribution est rangée dans les réglages du poste.
void main() {
  setUp(() => ServiceIdentifiants.parametres = AccParametresHachage.tests);
  tearDown(() {
    ServiceIdentifiants.parametres = AccParametresHachage.production;
    UtilisateurPosteCourant.valeur.value = null;
  });

  Future<Magasin> magasin(DateTime auj) async {
    final m = Magasin({
      'utilisateurs': [
        {'id': 'USR002', 'identifiant': 'awa', 'nomComplet': 'Awa Caisse', 'role': 'caissier', 'statut': 'actif'},
        {'id': 'USR003', 'identifiant': 'bio', 'nomComplet': 'Bio Labo', 'role': 'laborantin', 'statut': 'actif'},
      ],
    });
    for (final id in ['USR002', 'USR003']) {
      await ServiceIdentifiants.de(m).definir(id, 'Secret-de-test-2026!', par: 'test', doitChanger: false, maintenant: auj);
    }
    return m;
  }

  test('poste attribué à USR002 : Awa ouvre sa session, Bio est refusé en le nommant (tentative écrite) ; poste partagé : les deux', () async {
    final auj = DateTime(2026, 11, 24, 9);
    final m = await magasin(auj);
    final ident = ServiceIdentifiants.de(m);
    Future<AccDecision> essayer(String id) async =>
        (await ident.verifier(identifiant: id, motDePasse: 'Secret-de-test-2026!', rolesArchives: const {}, libelleRole: (r) => r, maintenant: auj)).decision;

    UtilisateurPosteCourant.valeur.value = 'USR002';
    expect((await essayer('awa')).accepte, isTrue);
    final refus = await essayer('bio');
    expect(refus.accepte, isFalse);
    expect(refus.message, contains('attribué à un autre utilisateur système'));
    expect(refus.message, contains('Appareils et appairage'));
    expect(m.collection('tentativesConnexion').toutes.where((x) => '${x['motif']}'.contains('Poste attribué')), isNotEmpty, reason: 'RG-12 : la tentative est écrite');

    UtilisateurPosteCourant.valeur.value = null;
    expect((await essayer('bio')).accepte, isTrue, reason: 'poste partagé');
  });

  test('l’utilisateur attribué est rangé dans les réglages du poste (relu au démarrage)', () {
    final p = ParametresPoste(uuidPoste: 'p').avec(rejoint: true, profilPoste: 'caissier', utilisateurPoste: 'USR002');
    final relu = ParametresPoste.depuisJson(p.toJson());
    expect(relu.utilisateurPoste, 'USR002');
    expect(relu.profilPoste, 'caissier');
  });
}
