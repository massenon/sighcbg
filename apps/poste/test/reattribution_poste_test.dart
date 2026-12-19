import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/identifiants.dart';
import 'package:sigh_poste/core/profil_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/modules/auth/acc_session.dart';

/// LA RÉATTRIBUTION D'UN POSTE FILEUL, côté POSTE (décision de la Direction du 24/11/2026 : « nouveau code d'appairage à usage unique pour le nouvel utilisateur, qui définit son mot de passe à sa
/// première connexion »). La mère a émis le code (affiché une fois à sa console) et n'en transmet que l'EMPREINTE ; le poste la range, l'ancien utilisateur n'y est plus reconnu, sa session se
/// ferme avec un message clair ; le nouvel utilisateur se connecte avec le code puis définit son mot de passe ; le code ne vaut qu'une fois, et une empreinte déjà rangée n'est jamais reposée.
/// (Le parcours mère + fileul réel : `packages/sync_dart/test/reattribution_poste_mere_test.dart`.) Données fictives.
final _auj = DateTime(2026, 11, 24, 9);
const _code = 'QRST6789';

Magasin _poste() => Magasin({
      'audit': const <Map<String, Object?>>[],
      'utilisateurs': [
        {'id': 'USR002', 'identifiant': 'agent.ancien', 'nomComplet': 'Agent Fictif Ancien', 'role': 'caissier', 'statut': 'actif'},
        {'id': 'USR003', 'identifiant': 'agent.nouveau', 'nomComplet': 'Agent Fictif Nouveau', 'role': 'caissier', 'statut': 'actif'},
      ],
      'tentativesConnexion': const <Map<String, Object?>>[],
    }, 'POSTE');

/// L'empreinte telle que la MÈRE la calcule (Argon2id, sel aléatoire, paramètres portés par la fiche) : ici avec les paramètres de test.
Future<Map<String, Object?>> _empreinteMere(String utilisateur, String code, {String ref = 'R1'}) async {
  const p = AccParametresHachage.tests;
  final sel = List<int>.generate(16, (i) => i * 7 % 256);
  final cle = await Argon2id(parallelism: p.parallelisme, memory: p.memoireKio, iterations: p.iterations, hashLength: p.longueur).deriveKeyFromPassword(password: code, nonce: sel);
  return {
    'ref': ref,
    'utilisateurId': utilisateur,
    'hash': base64.encode(await cle.extractBytes()),
    'sel': base64.encode(sel),
    ...p.toJson()..remove('algorithme'),
    'poseLe': '2026-11-24T08:00:00.000Z',
  };
}

Future<ResultatConnexion> _essayer(Magasin m, String id, String secret) =>
    ServiceIdentifiants.de(m).verifier(identifiant: id, motDePasse: secret, rolesArchives: const {}, libelleRole: (r) => r, maintenant: _auj);

void main() {
  setUpAll(() => ServiceIdentifiants.parametres = AccParametresHachage.tests);
  tearDown(() => UtilisateurPosteCourant.valeur.value = null);

  test('l’ancien utilisateur n’est plus reconnu ; le nouveau se connecte avec le code de la mère, une fois, puis définit son mot de passe', () async {
    final m = _poste();
    final ident = ServiceIdentifiants.de(m);
    await ident.definir('USR002', 'Parakou#Ancien2026', par: 'test', doitChanger: false, maintenant: _auj);
    UtilisateurPosteCourant.valeur.value = 'USR002';
    expect((await _essayer(m, 'agent.ancien', 'Parakou#Ancien2026')).accepte, isTrue);

    // Réattribution reçue de la mère : nouvel utilisateur, ancien compte retiré, empreinte du code rangée.
    UtilisateurPosteCourant.valeur.value = 'USR003';
    ident.retirerComptesEtrangers('USR003');
    expect(ident.poserEmpreinteCodeAppairage(await _empreinteMere('USR003', _code), maintenant: _auj), isTrue);
    expect(ident.codeAppairageEnAttente('USR003'), isTrue);
    expect(jsonEncode(m.exporterCollections()), isNot(contains(_code)), reason: 'jamais le code en clair au poste');
    expect((await _essayer(m, 'agent.ancien', 'Parakou#Ancien2026')).accepte, isFalse, reason: 'l’ancien utilisateur n’est plus reconnu');

    final bon = await _essayer(m, 'agent.nouveau', _code);
    expect(bon.accepte, isTrue);
    expect(bon.premiereConnexion, isTrue);
    expect(bon.doitChanger, isTrue, reason: 'il définit son mot de passe');
    await ident.definir('USR003', 'Parakou#Nouveau2026', par: 'Agent Fictif Nouveau', doitChanger: false, maintenant: _auj);
    ident.consommerCodeAppairage('USR003', maintenant: _auj);
    expect((await _essayer(m, 'agent.nouveau', _code)).accepte, isFalse, reason: 'usage unique');
    // La mère renvoie la MÊME empreinte au tirage suivant (avant d'apprendre la première connexion) : elle n'est pas reposée, le code reste consommé.
    expect(ident.poserEmpreinteCodeAppairage(await _empreinteMere('USR003', _code), maintenant: _auj), isFalse);
    expect(ident.codeAppairageEnAttente('USR003'), isFalse);
    expect((await _essayer(m, 'agent.nouveau', 'Parakou#Nouveau2026')).accepte, isTrue);
  });

  test('la session de l’ancien utilisateur se ferme, et l’écran de connexion le dit', () {
    final s = SessionPoste(exigeConnexion: true, compte: const AccCompte(identifiant: 'agent.ancien', nom: 'Agent Fictif Ancien', role: 'caissier'));
    expect(s.etat, EtatSession.connectee);
    s.fermerParReattribution();
    expect(s.etat, EtatSession.deconnectee);
    expect(s.motifFermeture, 'reattribue');
    expect(uaMessagePosteReattribue, contains('attribué à un autre utilisateur'));
  });
}
