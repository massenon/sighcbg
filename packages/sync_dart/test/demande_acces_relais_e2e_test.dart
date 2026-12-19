// LA DEMANDE D'ACCÈS PAR LE RELAIS SEUL (Direction, 24/11/2026 : « FAUT CRÉER CES ROUTES »), de bout en bout : une VRAIE mère, le VRAI relais Laravel (`php -S`) et un VRAI fileul
// qui ne voit JAMAIS la mère en réseau local (son adresse de mère est une adresse où personne n'écoute, et la demande ne parle qu'au relais). Demande, approbation puis rattachement
// par le relais (ADR-0010), refus avec motif, refus au dépôt rendu après relève, annulation avant et après relève, relais coupé puis revenu (côté poste et côté mère), rejeu, une
// seule demande en attente, opacité du stockage du relais, code volé refusé. Ignoré, avec sa raison, quand PHP ou `apps/web/vendor` manquent.
@Timeout(Duration(minutes: 8))
library;

import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_sync/src/commun.dart' show uuid7;
import 'package:sigh_sync/src/demande_acces.dart';
import 'package:sigh_sync/src/fileul.dart';
import 'package:sigh_sync/src/mere.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

import 'appairage_e2e_relais_test.dart' show RelaisPhp, appeler, secretMere;
import 'fileul_relais_e2e_test.dart' show Mandataire;

const _mdp = 'Clinique#2026!';
const _p = AccParametresHachage.tests;

Future<Map<String, Object?>> _empreinte(String mdp) async {
  final sel = List<int>.generate(accLongueurSel, (i) => (i * 37 + 11) % 256);
  final k = await Argon2id(parallelism: _p.parallelisme, memory: _p.memoireKio, iterations: _p.iterations, hashLength: _p.longueur).deriveKeyFromPassword(password: mdp, nonce: sel);
  return {..._p.toJson(), 'hash': base64.encode(await k.extractBytes()), 'sel': base64.encode(sel)};
}

/// LES FUITES D'UN TEXTE EN CLAIR dans les lignes stockées par le relais (10/12/2026). Chercher « dm » dans le JSON brut donnait un FAUX POSITIF : du base64 chiffré contient au hasard
/// toute suite de deux lettres (piège connu, skill `sigh-maitre`). On DÉCODE donc d'abord : une valeur en base64 est décodée et c'est son CONTENU qu'on cherche ; un texte court (moins
/// de six caractères) ne se cherche que délimité — comme mot dans une valeur claire, entre guillemets dans un contenu décodé (un JSON en clair l'écrirait ainsi) — car quelques octets
/// aléatoires peuvent le former par hasard. Rend les colonnes où le texte apparaît (vide : aucune fuite).
final _reBase64 = RegExp(r'^[A-Za-z0-9+/_-]{16,}={0,2}$');

/// Les feuilles textuelles d'une valeur stockée : une chaîne qui est elle-même du JSON (objet ou liste) est ouverte, récursivement.
Iterable<String> _feuilles(Object? v) sync* {
  if (v == null) return;
  if (v is Map) {
    for (final x in v.values) {
      yield* _feuilles(x);
    }
  } else if (v is List) {
    for (final x in v) {
      yield* _feuilles(x);
    }
  } else if (v is String) {
    final t = v.trim();
    if (t.startsWith('{') || t.startsWith('[')) {
      try {
        yield* _feuilles(jsonDecode(t));
        return;
      } on FormatException {
        // pas du JSON : une chaîne ordinaire
      }
    }
    yield v;
  } else {
    yield '$v';
  }
}

List<String> _fuites(List<Map<String, Object?>> lignes, String clair) {
  final court = clair.length < 6;
  // Un mot court n'est délimité que par ce qui n'appartient pas au base64 : « +dm/ » au milieu d'un chiffré n'est pas un mot.
  final mot = RegExp('(^|[^A-Za-z0-9+/=_-])${RegExp.escape(clair)}([^A-Za-z0-9+/=_-]|\$)');
  final trouve = <String>[];
  for (final l in lignes) {
    for (final e in l.entries) {
      for (final s in _feuilles(e.value)) {
        // Un texte long se cherche aussi tel quel (une empreinte en base64 recopiée telle quelle serait une fuite, même dans une colonne en base64).
        if (!court && s.contains(clair)) {
          trouve.add(e.key);
          continue;
        }
        String? decode;
        if (_reBase64.hasMatch(s.trim())) {
          try {
            decode = latin1.decode(base64.decode(base64.normalize(s.trim().replaceAll('-', '+').replaceAll('_', '/'))));
          } on FormatException {
            decode = null;
          }
        }
        if (decode != null) {
          final enUtf8 = utf8.decode(latin1.encode(decode), allowMalformed: true);
          final dedans = court ? (enUtf8.contains('"$clair"') || decode.contains('"$clair"')) : (enUtf8.contains(clair) || decode.contains(clair));
          if (dedans) trouve.add('${e.key} (décodé)');
        } else if (court && mot.hasMatch(s)) {
          trouve.add(e.key);
        }
      }
    }
  }
  return trouve;
}

void main() {
  final raison = RelaisPhp.indisponible();
  RelaisPhp? relais;
  // Deux chemins vers le MÊME relais, coupables séparément : celui de la mère et celui du poste.
  late Mandataire cheminMere;
  late Mandataire cheminPoste;
  late Mere mere;
  late Directory dossier;
  final cle = base64.encode(List.filled(32, 7));
  // Le poste ne connaît la mère qu'à une adresse où personne n'écoute : jamais de réseau local.
  const mereInjoignable = 'http://127.0.0.1:9';
  final client = ClientDemandeAcces(delai: const Duration(seconds: 20));
  final roles = daRolesProposes([
    for (final r in ((jsonDecode(File('../rbac/data/rbac.json').readAsStringSync()) as Map)['roles'] as List)) (r as Map).cast<String, Object?>()
  ]);
  final eleve = roles.firstWhere((r) => daRoleEleve(r.id, gestesOrigine())).id;
  final ordinaires = roles.where((r) => !daRoleEleve(r.id, gestesOrigine())).map((r) => r.id).toList();

  Future<Map<String, Object?>> chez(String methode, String chemin, [Object? corps]) =>
      appeler(methode, 'http://127.0.0.1:${mere.portEcoute}$chemin', entetes: {'x-admin': 'adm-essai'}, corps: corps);

  Future<Mere> lancerMere() async {
    final m = await Mere.creer(ConfigMere(port: 0, dbChemin: '${dossier.path}${Platform.pathSeparator}mere.db', admin: 'adm-essai', relais: cheminMere.url, secretRelais: secretMere, cleBase64: cle, delaiReponseRelaisMs: 20000));
    await m.demarrer();
    return m;
  }

  Future<DemandeAccesLocale> nouvelle(Fileul f, {String identifiant = 'awa.caisse', String nom = 'ESSAI Caisse'}) async => DemandeAccesLocale(
      id: uuid7(),
      poste: f.uuid,
      adresse: cheminPoste.url,
      parRelais: true,
      nom: nom,
      identifiant: identifiant,
      role: ordinaires.first,
      paire: await PaireAcces.nouvelle(),
      creeLe: DateTime.now().millisecondsSinceEpoch,
      empreinte: await _empreinte(_mdp),
      posteNom: 'Poste à domicile');

  Fileul posteHorsBatiment(String nom) => Fileul(ConfigFileul(port: 0, mere: mereInjoignable, dbChemin: ':memory:', nom: nom, intervalleMs: 150));

  /// Interroge par le relais jusqu'à la condition (la mère relève et publie à son rythme).
  Future<void> jusqua(DemandeAccesLocale d, bool Function() ok, String pourquoi, {int secondes = 150}) async {
    final fin = DateTime.now().add(Duration(seconds: secondes));
    while (!ok()) {
      if (DateTime.now().isAfter(fin)) fail('délai dépassé : $pourquoi (etat=${d.etat}, erreur=${d.derniereErreur}, alertes=${mere.pont.alertes}, relais=${mere.pont.dernierEchecRelais}, tour=${mere.acces.derniereErreurRelais})');
      try {
        await client.operer(d, d.etat == daEtatNonEnvoyee ? 'deposer' : 'etat');
      } on RefusDemandeAcces {/* relais coupé, canal pas encore ouvert : on réessaie */}
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
  }

  Future<Map> ligneMere(String id) async => ((await chez('GET', '/admin/acces/demandes'))['demandes'] as List).cast<Map>().firstWhere((l) => l['id'] == id, orElse: () => {});

  Future<void> attendreMere(String id, bool Function(Map) ok, String pourquoi) async {
    final fin = DateTime.now().add(const Duration(seconds: 150));
    while (!ok(await ligneMere(id))) {
      if (DateTime.now().isAfter(fin)) fail('délai dépassé : $pourquoi');
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
  }

  setUpAll(() async {
    if (raison != null) return;
    relais = await RelaisPhp.lancer();
  });
  tearDownAll(() async => relais?.arreter());

  setUp(() async {
    if (raison != null) return;
    dossier = Directory.systemTemp.createTempSync('acces-relais-');
    cheminMere = await Mandataire.lancer(relais!.url);
    cheminPoste = await Mandataire.lancer(relais!.url);
    mere = await lancerMere();
    // Le premier administrateur existe à la mère (installation) : il n'est jamais créé par ce canal.
    final r = await chez('POST', '/admin/referentiel',
        {'collection': 'utilisateurs', 'fiche': 'USR001', 'champs': {'id': 'USR001', 'identifiant': 'admin.local', 'nomComplet': 'Admin Local', 'role': eleve, 'statut': 'actif'}});
    expect(r['statut'], 'acceptee', reason: '$r');
    // Le relais est partagé entre les essais : on attend que CETTE mère y ait publié sa clé (une mère réinstallée a une autre clé).
    final kid = (await mere.acces.paire()).kid;
    final fin = DateTime.now().add(const Duration(seconds: 150));
    while ((await appeler('GET', '${relais!.url}/acces/cle'))['kid'] != kid) {
      if (DateTime.now().isAfter(fin)) fail('la mère n’a pas publié sa clé au relais (tour=${mere.acces.derniereErreurRelais})');
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
  });
  tearDown(() async {
    if (raison != null) return;
    await mere.arreter();
    await cheminMere.arreter();
    await cheminPoste.arreter();
    try {
      dossier.deleteSync(recursive: true);
    } catch (_) {/* fichier tenu par Windows */}
  });

  group('relais réel', skip: raison, () {
    test('DEMANDE, APPROBATION, RATTACHEMENT PAR LE RELAIS SEUL : relais coupé puis revenu côté poste et côté mère, rejeu, opacité, le poste ne voit jamais la mère', () async {
      final f = posteHorsBatiment('Poste à domicile');
      final d = await nouvelle(f);
      // RELAIS COUPÉ côté poste : la demande reste sur le poste, refus nommé.
      cheminPoste.coupe = true;
      await expectLater(client.operer(d, 'deposer'), throwsA(isA<RefusDemandeAcces>().having((e) => e.refus.code, 'code', daCliniqueInjoignable)));
      expect(d.etat, daEtatNonEnvoyee);
      cheminPoste.coupe = false;
      // La mère publie sa clé au relais (son tour) ; l'empreinte lue au relais est celle de la console.
      final empreinteConsole = (await chez('GET', '/admin/acces/demandes'))['empreinte'];
      // MÈRE COUPÉE du relais AVANT le dépôt (sans course avec son tour) : le dépôt est gardé par le relais, personne ne le relève.
      cheminMere.coupe = true;
      await jusqua(d, () => d.etat == daEtatEnAttente, 'dépôt accepté par le relais');
      expect(accesEmpreinteLisible(d.kid!), empreinteConsole);
      await client.operer(d, 'deposer'); // rejeu : rien de nouveau
      await Future<void>.delayed(const Duration(seconds: 2));
      expect(await ligneMere(d.id), isEmpty, reason: 'la mère coupée du relais n’a rien relevé');
      expect(d.empreinte, isNotNull, reason: 'l’empreinte reste sur le poste tant que la mère n’a pas répondu');
      cheminMere.coupe = false;
      await jusqua(d, () => d.relevee && d.empreinte == null, 'la mère relève et répond');
      final ligne = await ligneMere(d.id);
      expect(ligne['origine'], accesOrigineRelais, reason: 'la console montre la provenance');
      expect(ligne['etat'], daEtatEnAttente);
      expect(d.code, isNull);

      // Opacité : le relais ne garde ni nom, ni identifiant, ni empreinte, ni jeton en clair.
      final db = sqlite3.open('${relais!.dossier.path}${Platform.pathSeparator}relais.sqlite', mode: OpenMode.readOnly);
      // Le relais écrit dans la même base : une lecture refusée par un verrou est simplement reprise.
      var lignes = <Map<String, Object?>>[];
      for (var essai = 0; essai < 20; essai++) {
        try {
          lignes = db.select('SELECT * FROM relais_demandes_acces').map((r) => Map<String, Object?>.of(r)).toList();
          break;
        } on SqliteException {
          if (essai == 19) rethrow;
          await Future<void>.delayed(const Duration(milliseconds: 250));
        }
      }
      db.dispose();
      for (final clair in ['ESSAI', 'awa.caisse', ordinaires.first, (await _empreinte(_mdp))['hash'] as String, accesJetonSuivi(d), 'Poste à domicile']) {
        expect(_fuites(lignes, clair), isEmpty, reason: 'le relais ne voit jamais « $clair »');
      }

      // APPROBATION (rôle modifié) à la console : la réponse chiffrée porte le code interne ET la clé d'appairage ; le relais n'en voit que l'empreinte du code.
      final change = ordinaires[1];
      final ap = await chez('POST', '/admin/acces/approuver', {'id': d.id, 'role': change, 'par': 'Admin Local', 'agent': 'PER007'});
      expect(ap['statut'], 200, reason: '$ap');
      await jusqua(d, () => d.etat == daEtatApprouvee && d.code != null && d.cleAppairage != null, 'approbation publiée au relais');
      expect(d.roleAccorde, change);

      // RATTACHEMENT PAR LE RELAIS SEUL (ADR-0010).
      final (st, j) = await f.commande('POST /appairer-relais', {'adresse': d.adresse, 'code': d.code, 'cle': d.cleAppairage, 'tours': 400}, const {});
      expect(st, 200, reason: '$j (alertes=${mere.pont.alertes})');
      expect((j as Map)['par'], 'relais');
      expect(f.utilisateurPoste, d.utilisateur);
      expect(f.profilPoste, change);
      final app = await mere.base.select('SELECT role, etat FROM appareils WHERE uuid=?', [f.uuid]);
      expect(app.single['role'], 'fileul');
      expect(f.cfg.mere, mereInjoignable, reason: 'le poste n’a jamais eu d’autre adresse de mère que l’injoignable');
      expect(d.adresse, cheminPoste.url, reason: 'la demande n’a parlé qu’au relais');
    });

    test('REFUS avec motif, REFUS AU DÉPÔT rendu après relève (identifiant pris), UNE seule demande en attente au relais, ANNULATION avant et après relève', () async {
      final f = posteHorsBatiment('Poste A');
      final d = await nouvelle(f);
      await jusqua(d, () => d.relevee, 'relevée');
      // Une seule demande en attente par poste, au relais même.
      final d2 = await nouvelle(f, identifiant: 'autre.ident');
      await expectLater(client.operer(d2, 'deposer'), throwsA(isA<RefusDemandeAcces>().having((e) => e.refus.code, 'code', daDemandeDejaEnAttente)));
      // Refus avec motif.
      expect((await chez('POST', '/admin/acces/refuser', {'id': d.id, 'motif': 'Inconnu du service', 'par': 'Admin Local'}))['statut'], 200);
      await jusqua(d, () => d.etat == daEtatRefusee, 'refus publié');
      expect(d.motif, contains('Inconnu du service'));

      // Refus AU DÉPÔT : l'identifiant est déjà demandé par un autre poste.
      final g = posteHorsBatiment('Poste B');
      final a = await nouvelle(g, identifiant: 'meme.ident');
      await jusqua(a, () => a.relevee, 'relevée');
      final h = posteHorsBatiment('Poste C');
      final b = await nouvelle(h, identifiant: 'meme.ident');
      await jusqua(b, () => b.etat == daEtatRefusee, 'refus au dépôt rendu par la mère');
      expect(b.motif, isNotEmpty);

      // ANNULATION APRÈS relève : la mère l'apprend.
      await client.operer(a, 'annuler');
      await attendreMere(a.id, (l) => l['etat'] == daEtatAnnulee, 'annulation relevée par la mère');

      // ANNULATION AVANT relève : la mère coupée n'en saura jamais rien.
      cheminMere.coupe = true;
      final k = posteHorsBatiment('Poste D');
      final c = await nouvelle(k, identifiant: 'jamais.vue');
      await client.operer(c, 'deposer');
      await client.operer(c, 'annuler');
      expect(c.etat, daEtatAnnulee);
      cheminMere.coupe = false;
      await Future<void>.delayed(const Duration(seconds: 3));
      expect(await ligneMere(c.id), isEmpty, reason: 'annulée avant relève : rien n’atteint la mère');
    });

    test('CODE VOLÉ : un autre poste qui présenterait le code et la clé d’appairage est refusé par la mère (code lié au poste demandeur)', () async {
      final f = posteHorsBatiment('Poste légitime');
      final d = await nouvelle(f);
      await jusqua(d, () => d.relevee, 'relevée');
      expect((await chez('POST', '/admin/acces/approuver', {'id': d.id, 'par': 'Admin Local'}))['statut'], 200);
      await jusqua(d, () => d.code != null && d.cleAppairage != null, 'approbation publiée');
      final intrus = posteHorsBatiment('Intrus');
      final (si, ri) = await intrus.commande('POST /appairer-relais', {'adresse': d.adresse, 'code': d.code, 'cle': d.cleAppairage, 'tours': 400}, const {});
      expect(si, 403, reason: '$ri');
      expect((ri as Map)['code'], 'code_invalide');
      expect(await mere.base.select('SELECT 1 FROM appareils WHERE uuid=?', [intrus.uuid]), isEmpty);
    });
  });
}
