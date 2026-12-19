// PRÉPARE LES AGENTS DE LA CLINIQUE ET LEURS COMPTES (Direction, 25/11/2026 : « voici les agents, créer les comptes système avec un mot de passe et un identifiant, et les mettre dans un fichier Excel »).
//
//   flutter test tool/preparer_agents.dart
//
// ENTRÉE : le fichier PRIVÉ `%USERPROFILE%\.sigh-cbg\agents.json` (ou la variable SIGH_AGENTS), HORS dépôt : les noms réels ne vont jamais dans git. Forme : {"agents": [{nom, prenom,
// fonction (code), poste, service, role, sexe (facultatif : F ou M)}]}.
// SORTIE (dossier `livraison/agents/`, ignoré par git ; SIGH_SORTIE pour un autre) :
//   donnees-agents.json   le dossier du personnel, le compte et l'EMPREINTE Argon2id (jamais le mot de passe) de chaque agent : l'installateur le pose à côté de l'exécutable, la mère
//                         l'écrit une seule fois à son premier démarrage (`GraineAgentsPoste`).
//   comptes-agents.json   identifiant et mot de passe provisoire EN CLAIR, pour le classeur Excel confidentiel (`tools/baguidi/classeur-comptes-agents.py` le lit puis le SUPPRIME).
// Le mot de passe est provisoire : changement obligatoire à la première connexion (doitChanger).
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';

String _sansAccents(String s) {
  const de = 'àâäáãåçéèêëíìîïñóòôöõúùûüýÿœæ';
  const vers = 'aaaaaaceeeeiiiinooooouuuuyyoa';
  final b = StringBuffer();
  for (final c in s.toLowerCase().runes) {
    final ch = String.fromCharCode(c);
    final i = de.indexOf(ch);
    b.write(i >= 0 ? vers[i] : ch);
  }
  return b.toString();
}

String _mot(String s) => _sansAccents(s).replaceAll(RegExp(r'[^a-z0-9]+'), '');

void main() {
  test('agents et comptes', () async {
    final env = Platform.environment;
    final home = env['USERPROFILE'] ?? env['HOME'] ?? '';
    final entree = File(env['SIGH_AGENTS'] ?? '$home/.sigh-cbg/agents.json');
    if (!entree.existsSync()) fail('fichier privé absent : ${entree.path}');
    var texte = entree.readAsStringSync();
    if (texte.startsWith('﻿')) texte = texte.substring(1);
    final agents = ((jsonDecode(texte) as Map)['agents'] as List).cast<Map>();
    final sortie = Directory(env['SIGH_SORTIE'] ?? '../../livraison/agents')..createSync(recursive: true);
    final maintenant = DateTime.now().toUtc();
    final jour = maintenant.toIso8601String().substring(0, 10);
    final alea = math.Random.secure();
    final p = AccParametresHachage.production;
    final algo = Argon2id(parallelism: p.parallelisme, memory: p.memoireKio, iterations: p.iterations, hashLength: p.longueur);

    final personnel = <Map<String, Object?>>[];
    final utilisateurs = <Map<String, Object?>>[];
    final identifiants = <Map<String, Object?>>[];
    final clair = <Map<String, Object?>>[];
    final pris = <String>{};
    // LE MATRICULE (Direction, 03/12/2026) : `<SIGLE>/PERS/NNNN`, le sigle venant de l'identité de la clinique (SIGH_SIGLE pour un essai), jamais écrit en dur.
    final sigle = (env['SIGH_SIGLE'] ?? IdentiteClinique.sigle).trim();
    if (sigle.isEmpty) fail('sigle de la clinique introuvable (identité non chargée) : définir SIGH_SIGLE');
    for (final (i, a) in agents.indexed) {
      final n = (i + 1).toString().padLeft(3, '0');
      final nom = '${a['nom']}'.trim();
      final prenom = '${a['prenom']}'.trim();
      final pid = 'AGT$n';
      final uid = 'USR1$n';
      var login = '${_mot(prenom.split(' ').first)}.${_mot(nom)}';
      if (!pris.add(login)) login = '$login$n';
      final fiche = <String, Object?>{
        'id': pid,
        'matricule': '$sigle/PERS/${(i + 1).toString().padLeft(4, '0')}',
        'matriculeProvisoire': true,
        'nom': nom,
        'prenom': prenom,
        'nomComplet': '$nom $prenom',
        'fonction': '${a['fonction']}',
        'poste': '${a['poste']}',
        'service': '${a['service']}',
        // LE SEXE (constat du 06/12/2026) : repris de la colonne `sexe` du fichier privé QUAND elle existe et qu'elle se lit (F, M, Féminin, Masculin…). Absent ou illisible, le
        // champ n'est PAS écrit (jamais déduit d'un prénom) : la fiche reste « sexe non renseigné », à compléter à l'écran Personnel.
        if (rh2SexeLu(a['sexe']) != null) 'sexe': rh2SexeLu(a['sexe']),
        'statut': 'actif',
        'source': 'Liste du personnel remise par la Direction le 25/11/2026 : matricule, date d’embauche et rémunération à renseigner',
      };
      personnel.add(fiche);
      // Rôle vide : fiche du personnel SANS compte (poste sans rôle évident dans la matrice ; on ne devine pas).
      if ('${a['role']}'.trim().isEmpty) continue;
      var mot = '';
      do {
        mot = accGenererMotDePasseProvisoire(alea, longueur: 12);
      } while (accRegleManquantes(mot, identifiant: login).isNotEmpty);
      final compte = secTransformerCompte(
          {'identifiant': login, 'role': '${a['role']}', 'actif': true, 'mfa': false, 'employeId': pid, 'motDePasse': 'x'},
          agent: fiche, utilisateur: 'Mise en service', maintenant: maintenant, jour: jour);
      compte['id'] = uid;
      compte['statut'] = 'actif';
      compte['creeLe'] = jour;
      utilisateurs.add(compte);
      final sel = [for (var k = 0; k < accLongueurSel; k++) alea.nextInt(256)];
      final cle = await algo.deriveKeyFromPassword(password: mot, nonce: sel);
      identifiants.add(accFicheIdentifiant(
          utilisateurId: uid, hash: base64.encode(await cle.extractBytes()), sel: base64.encode(sel), parametres: p, maintenant: maintenant, definiPar: 'Mise en service', doitChanger: true));
      clair.add({'n': i + 1, 'nomComplet': '$nom $prenom', 'poste': '${a['poste']}', 'service': '${a['service']}', 'role': '${a['role']}', 'identifiant': login, 'motDePasse': mot});
    }
    const enc = JsonEncoder.withIndent(' ');
    File('${sortie.path}/donnees-agents.json').writeAsStringSync(enc.convert({'version': 1, 'personnel': personnel, 'utilisateurs': utilisateurs, 'identifiants': identifiants}));
    File('${sortie.path}/comptes-agents.json').writeAsStringSync(enc.convert(clair));
    // ignore: avoid_print
    print('${agents.length} agents, comptes et empreintes écrits dans ${sortie.path} (valeurs non affichées)');
  }, timeout: const Timeout(Duration(minutes: 5)));
}
