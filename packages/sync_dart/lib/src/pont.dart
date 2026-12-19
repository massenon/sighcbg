/// LE PONT DE LA MÈRE VERS LE RELAIS (P2) ET LES MOBILES (P3).
///
/// Tout ce qui sort est chiffré de bout en bout (AES-256-GCM, clé de clinique) ; la mère relève le relais, il ne la
/// contacte jamais. Port de la partie « pont » de `packages/sync/banc/mere.js` : réplication du journal, relève des
/// enveloppes des mobiles (rang contigu, authentification), boîtes aux lettres par appareil, lots de tournée,
/// restauration depuis le relais, battement de cœur et indicateurs sans nom de patient.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show Parametres, appEvtAppareilAppaire, appEvtEchec, appEvtAppareilSilencieux, appEvtAppareilDeRetour, mobProfilDirection, anneeDeSerie, lireCodePatient, mobPeutPrescrire, parCollectionParametres, synchroAssainirFileuls, synchroFileulPublie, cleFenetreRelaisFileul, cleTrancheRelaisFileul;

import 'commun.dart';
import 'depot.dart';
import 'mere.dart';
import 'copie_mere.dart';
import 'indicateurs_clinique.dart';
import 'synchro_sante.dart';
import 'satisfaction_en_ligne.dart';
import 'sms_mere.dart';
import 'reglages_mere.dart' show seuilMere;
import 'maj_mere.dart' show controlerEcartFileul;

/// Chiffrement des enveloppes : même format que le banc Node (`crypto.js`) — nonce de 12 octets, `ct = chiffré ‖ tag`,
/// métadonnées authentifiées (AAD = `id|appareil|dir|n`). Une enveloppe déplacée, rejouée sous un autre rang ou altérée
/// est rejetée.
class Enveloppes {
  Enveloppes(List<int> cle) : _cle = SecretKey(cle);
  final SecretKey _cle;
  final AesGcm _aes = AesGcm.with256bits();

  Future<Map<String, Object?>> chiffrer(Map<String, Object?> charge, {required String id, required String appareil, required String dir, required int n}) async {
    final boite = await _aes.encrypt(utf8.encode(enJson(charge)), secretKey: _cle, aad: utf8.encode('$id|$appareil|$dir|$n'));
    return {
      'id': id, 'appareil': appareil, 'dir': dir, 'n': n,
      'nonce': base64.encode(boite.nonce),
      'ct': base64.encode([...boite.cipherText, ...boite.mac.bytes]),
    };
  }

  /// Chiffre un fichier entier (sauvegarde) : `nonce (12) ‖ chiffré ‖ tag (16)`, métadonnée authentifiée `aad`.
  Future<List<int>> chiffrerOctets(List<int> clair, String aad) async {
    final b = await _aes.encrypt(clair, secretKey: _cle, aad: utf8.encode(aad));
    return [...b.nonce, ...b.cipherText, ...b.mac.bytes];
  }

  Future<List<int>> dechiffrerOctets(List<int> brut, String aad) =>
      _aes.decrypt(SecretBox(brut.sublist(12, brut.length - 16), nonce: brut.sublist(0, 12), mac: Mac(brut.sublist(brut.length - 16))), secretKey: _cle, aad: utf8.encode(aad));

  /// Lève une exception si l'authentification échoue (altération, mauvaise clé, métadonnées déplacées).
  Future<Map<String, Object?>> dechiffrer(Map env) async {
    final brut = base64.decode(env['ct'] as String);
    final boite = SecretBox(brut.sublist(0, brut.length - 16), nonce: base64.decode(env['nonce'] as String), mac: Mac(brut.sublist(brut.length - 16)));
    final clair = await _aes.decrypt(boite, secretKey: _cle, aad: utf8.encode('${env['id']}|${env['appareil']}|${env['dir']}|${env['n']}'));
    return (jsonDecode(utf8.decode(clair)) as Map).cast<String, Object?>();
  }
}

/// Une charge COMPRESSÉE avant chiffrement (ADR-0010 : tranches du journal publiées à un fileul) : JSON, gzip, base64. La taille reste visible du relais, le contenu jamais.
String compresserCharge(Map<String, Object?> m) => base64.encode(gzip.encode(utf8.encode(enJson(m))));

Map<String, Object?> decompresserCharge(String z) => (jsonDecode(utf8.decode(gzip.decode(base64.decode(z)))) as Map).cast<String, Object?>();

class Pont {
  Pont(this.mere);

  final Mere mere;
  late List<int> _cleOctets;
  late Enveloppes env;
  final List<Map<String, Object?>> alertes = [];
  final HttpClient _http = HttpClient()..connectionTimeout = const Duration(milliseconds: 1500);
  final List<Timer> _minuteries = [];
  late final PublicationIndicateurs indicateurs = PublicationIndicateurs(mere);
  /// Satisfaction en ligne (décision du 16/11/2026) : publication des liens, relève et déchiffrement des réponses ; la clé privée reste dans cette base.
  late final SatisfactionEnLigne satisfaction = SatisfactionEnLigne(mere);
  /// ADR-0009 : la passerelle SMS (fermée par défaut) : dépôt au relais d'un SMS déjà composé, suivi de son statut.
  late final PasserelleSms sms = PasserelleSms(mere);

  String get cleBase64 => base64.encode(_cleOctets);
  bool get actif => mere.adresseRelais.isNotEmpty;
  Depot get base => mere.base;

  /// Lit ou fabrique la clé de clinique. Elle est conservée dans la base de la mère DANS CE BANC ; en production :
  /// coffre du système + copie papier sous scellé (spec §12).
  Future<void> initialiser() async {
    final c = mere.cfg.cleBase64.isNotEmpty ? mere.cfg.cleBase64 : (await base.meta('cle') ?? '');
    _cleOctets = c.isNotEmpty ? base64.decode(c) : List<int>.generate(32, (_) => int.parse(hexAlea(1), radix: 16));
    await base.poserMeta('cle', base64.encode(_cleOctets));
    env = Enveloppes(_cleOctets);
  }

  void alerter(Map<String, Object?> a) {
    alertes.add({'quand': maintenantMs(), ...a});
    mere.evenementAsync('alerte', 'relais', 'Alerte ${a['type']} (appareil ${a['appareil'] ?? '—'})');
  }

  /// `signer` : joint l'en-tête `x-signature` (HMAC-SHA256 du corps exact, clé = secret de la mère) ; réservé aux dépôts en clair (indicateurs agrégés).
  /// Les appels au relais passent UN PAR UN. La mère a cinq tours de relève (250 ms chacun) : lancés ensemble, ils occupaient tout un relais à une requête à la fois (serveur d'essai de PHP)
  /// et les appels des téléphones, derrière eux, dépassaient leur délai : « on n'arrive pas à appairer un mobile » (24/11/2026). Un seul appel de la mère en vol laisse toujours sa place aux autres.
  Future<void> _fileRelais = Future<void>.value();

  Future<Map<String, Object?>> rel(String methode, String chemin, [Map<String, Object?>? corps, bool signer = false]) async {

    final precedent = _fileRelais;
    final fini = Completer<void>();
    _fileRelais = fini.future;
    try {
      await precedent;
      final j = await _relReel(methode, chemin, corps, signer);
      dernierEchecRelais = null;
      return j;
    } on Err catch (e) {
      dernierEchecRelais = {'quand': maintenantMs(), 'code': e.code, 'motif': e.motif.isEmpty ? 'Le relais a refusé la demande (${e.statut}).' : e.motif};
      rethrow;
    } on TimeoutException {
      dernierEchecRelais = {'quand': maintenantMs(), 'code': 'relais_ne_repond_pas', 'motif': 'Le relais n’a pas répondu à temps.'};
      rethrow;
    } catch (e) {
      dernierEchecRelais = {'quand': maintenantMs(), 'code': 'relais_injoignable', 'motif': 'Le relais est injoignable depuis ce poste.'};
      rethrow;
    } finally {
      fini.complete();
    }
  }

  /// Le dernier échec d'un échange avec le relais (code nommé et motif en français courant), ou `null` : le dernier échange a abouti. Lu par la barre supérieure du poste mère.
  Map<String, Object?>? dernierEchecRelais;

  /// L'instant (ms) du dernier échange RÉUSSI avec le relais (battement, dépôt, relève) ; 0 : aucun depuis le démarrage.
  int get dernierEchangeRelaisMs => _dernierOk;

  bool _manuelEnCours = false;

  /// « Envoyer » de la barre supérieure : pousse maintenant ce qui attend vers le relais (diffusion, dépôts pour les téléphones, journal). Refus nommé si le relais n'est pas configuré,
  /// s'il ne répond pas, ou si un envoi manuel est déjà en cours. Rend ce qui reste à répliquer.
  Future<Map<String, Object?>> envoyerMaintenant() => _manuel(() async {
        await rel('POST', '/mere/battement', {}); // éprouve la liaison même quand rien n'attend : un relais muet ne doit jamais répondre « envoyé »
        await diffuser();
        await diffuserFileuls();
        await expedier();
        await repliquer();
        final reste = await _sous(() async => await mere.seqMax() - await base.metaInt('rep_seq'));
        return {'ok': true, 'reste': reste < 0 ? 0 : reste};
      });

  /// « Recevoir » : relève maintenant ce que les téléphones ont déposé au relais.
  Future<Map<String, Object?>> recevoirMaintenant() => _manuel(() async {
        await relever(); // interroge toujours le relais (liste des appareils) : un relais muet lève
        return {'ok': true};
      });

  Future<Map<String, Object?>> _manuel(Future<Map<String, Object?>> Function() f) async {
    if (!actif) {
      throw Err(409, 'relais_non_configure', 'Aucun relais n’est configuré sur ce poste : rien ne part ni ne vient.', {'geste': 'Renseigner l’adresse du relais à l’activation de la mère'});
    }
    if (_manuelEnCours) throw Err(409, 'deja_en_cours', 'Un échange demandé à la main est déjà en cours.', {'geste': 'Attendre quelques secondes puis actualiser'});
    _manuelEnCours = true;
    try {
      return await f();
    } on Err catch (e) {
      // Le relais REFUSE le secret de la mère (`mere_requise`, sans motif) : le refus se nomme comme à l'activation (`secret_invalide`), avec son geste (essai de parcours du 25/11/2026).
      if (e.code == 'mere_requise') {
        throw Err(502, 'secret_invalide', 'Le relais refuse le secret de la mère.', {'geste': 'Vérifier que le secret de la mère est le même que RELAIS_SECRET_MERE du relais, puis réessayer'});
      }
      rethrow;
    } on TimeoutException {
      throw Err(503, 'relais_ne_repond_pas', 'Le relais n’a pas répondu à temps.', {'geste': 'Vérifier que le relais est démarré et joignable, puis réessayer'});
    } catch (_) {
      throw Err(503, 'relais_injoignable', 'Le relais est injoignable depuis ce poste.', {'geste': 'Vérifier la connexion et l’adresse du relais, puis réessayer'});
    } finally {
      _manuelEnCours = false;
    }
  }

  Future<Map<String, Object?>> _relReel(String methode, String chemin, Map<String, Object?>? corps, bool signer) async {
    final req = await _http.openUrl(methode, Uri.parse('${mere.adresseRelais}$chemin')).timeout(Duration(milliseconds: mere.delaiRelaisMs));
    req.headers.contentType = ContentType.json;
    req.headers.set('x-mere', mere.secretRelais);
    final octets = corps == null ? null : utf8.encode(enJson(corps));
    if (signer && octets != null) req.headers.set('x-signature', 'sha256=${PublicationIndicateurs.signer(mere.secretRelais, octets)}');
    if (octets != null) req.add(octets);
    final rep = await req.close().timeout(Duration(milliseconds: mere.delaiRelaisMs));
    final texte = await utf8.decoder.bind(rep).join().timeout(Duration(milliseconds: mere.delaiRelaisMs));
    final j = texte.isEmpty || !texte.trimLeft().startsWith('{') ? <String, Object?>{} : (jsonDecode(texte) as Map).cast<String, Object?>();
    if (rep.statusCode >= 400) throw Err(rep.statusCode, '${j['code'] ?? 'http_${rep.statusCode}'}', '${j['motif'] ?? ''}');
    _dernierOk = maintenantMs();
    return j;
  }

  int _dernierOk = 0;

  // --- côté administration ------------------------------------------------------------------------------
  Future<void> declarerCode(String hash, {String? profil, String? fonction}) async {
    await rel('POST', '/mere/code', {'hash': hash, if (profil != null) 'profil': profil, if (fonction != null) 'fonction': fonction});
  }

  void revoquerAuRelais(String uuid) {
    if (!actif) return;
    unawaited(rel('POST', '/mere/revoquer', {'uuid': uuid}).then((_) {}).catchError((Object _) {
      alerter({'type': 'revocation_relais_differee', 'appareil': uuid});
    }));
  }

  /// Une charge pour un mobile : mise en file PERSISTANTE (rang contigu) ; elle est chiffrée au dépôt.
  /// À appeler sous le verrou du dépôt.
  Future<void> publier(String uuid, Map<String, Object?> charge) async {
    final n = await base.metaInt('sortie_n:$uuid') + 1;
    await base.poserMeta('sortie_n:$uuid', n);
    await base.exec('INSERT INTO sortie(appareil,n,charge) VALUES(?,?,?)', [uuid, n, enJson(charge)]);
  }

  /// Lot de tournée : sous le verrou (appelé par la route d'administration).
  Future<Map<String, Object?>> lot(Map<String, Object?> b) async {
    final fiches = <Map<String, Object?>>[];
    final lot = [...(b['fiches'] as List)];
    // E1600/E1559 : le CATALOGUE des produits (prix d'achat, stock du jour, RG-02) part avec le lot d'un soignant habilité à prescrire des médicaments ;
    // jamais à une infirmière ni à une réception. Ce n'est pas une donnée patient.
    if (b['catalogue'] != false) {
      final dest = await base.select('SELECT profil,fonction FROM appareils WHERE uuid=?', ['${b['uuid']}']);
      if (dest.isNotEmpty && dest.first['profil'] == 'soignant' && mobPeutPrescrire('${dest.first['fonction'] ?? ''}', 'medicament')) {
        for (final x in await base.select("SELECT id FROM fiches WHERE collection='produits' AND archive=0")) {
          lot.add({'collection': 'produits', 'id': x['id']});
        }
      }
    }
    for (final f in lot) {
      final x = await mere.lire('${(f as Map)['collection']}', '${f['id']}');
      if (x == null) continue;
      await base.exec('INSERT INTO portee(appareil,collection,fiche) VALUES(?,?,?) ON CONFLICT DO NOTHING', [b['uuid'], f['collection'], f['id']]);
      fiches.add({'collection': f['collection'], 'id': f['id'], 'data': x.data, 'fieldseq': x.fieldseq, 'archive': x.archive});
    }
    // `le` et `seq` (24/11/2026) : la date du dépôt et la séquence du journal à cet instant, pour que la console dise depuis quand le lot est sur le terrain et ce que le téléphone a
    // fait remonter depuis (`GET /admin/lots`). Le téléphone les ignore.
    await publier('${b['uuid']}', {
      'type': 'lot',
      'expire': maintenantMs() + (nb(b['ttl_ms']) == 0 ? 48 * 3600 * 1000 : nb(b['ttl_ms']).toInt()),
      'le': maintenantMs(),
      'seq': await mere.seqMax(),
      'fiches': fiches,
    });
    return {'fiches': fiches.length};
  }

  // --- tours de boucle : le dépôt sous verrou, le réseau HORS verrou ------------------------------------------------
  Future<T> _sous<T>(Future<T> Function() f) => mere.verrou.executer(f);

  // --- CLÉS PAR APPAREIL (ADR-0010) ---------------------------------------------------------------------------------
  // Un poste fileul relié au relais a SA clé (meta `cle_relais:<uuid>`), jamais transmise au relais ; à une rotation, l'ancienne (`cle_relais_prec`) chiffre encore les enveloppes de rang
  // inférieur ou égal au rang de bascule (`cle_bascule_n`, celui du message `cle`). Un appareil sans clé propre (téléphone) garde la clé de clinique.

  Future<Enveloppes?> _cleMeta(String k) async {
    final c = await base.meta(k) ?? '';
    return c.isEmpty ? null : Enveloppes(base64.decode(c));
  }

  /// La clé qui chiffre l'enveloppe de rang [n] de la boîte de [uuid]. Sous le verrou.
  Future<Enveloppes> envSortie(String uuid, int n) async {
    final cur = await _cleMeta('cle_relais:$uuid');
    if (cur == null) return env;
    if (n <= await base.metaInt('cle_bascule_n:$uuid')) return await _cleMeta('cle_relais_prec:$uuid') ?? cur;
    return cur;
  }

  /// Les clés à essayer, dans l'ordre, pour un dépôt de [uuid] : la sienne puis la précédente ; un appareil inconnu (premier `hello`) : la clé de clinique (téléphone) puis les clés
  /// d'appairage des codes de poste en attente (appairage par le relais seul). Sous le verrou.
  Future<List<Enveloppes>> envEntree(String uuid) async => [for (final (c, _) in await _envEntreeOrigine(uuid)) c];

  /// Les clés d'entrée et leur ORIGINE : `null` pour la clé de l'appareil ou de la clinique, `cle_code:<ref>` pour la clé d'appairage d'un code de poste (lot F : la mère vérifie que le
  /// code présenté dans le `hello` est bien celui dont la clé a ouvert l'enveloppe).
  Future<List<(Enveloppes, String?)>> _envEntreeOrigine(String uuid) async {
    final cur = await _cleMeta('cle_relais:$uuid');
    if (cur != null) return [(cur, null), if (await _cleMeta('cle_relais_prec:$uuid') case final p?) (p, null)];
    return [
      (env, null),
      for (final r in await base.select("SELECT k, v FROM meta WHERE k LIKE 'cle_code:%'"))
        if ('${r['v'] ?? ''}'.isNotEmpty) (Enveloppes(base64.decode('${r['v']}')), '${r['k']}'),
    ];
  }

  Future<(Map<String, Object?>, String?)> _dechiffrerDe(String uuid, Map enveloppe) async {
    final cles = await _sous(() => _envEntreeOrigine(uuid));
    Object? derniere;
    for (final (c, origine) in cles) {
      try {
        return (await c.dechiffrer(enveloppe), origine);
      } catch (e) {
        derniere = e;
      }
    }
    throw derniere ?? StateError('aucune clé');
  }

  Future<void> expedier() async {
    final lignes = await _sous(() => base.select('SELECT * FROM sortie WHERE depose=0 ORDER BY appareil, n'));
    for (final r in lignes) {
      final uuid = r['appareil'] as String;
      final n = r['n'] as int;
      final charge = (jsonDecode(r['charge'] as String) as Map).cast<String, Object?>();
      final cle = await _sous(() => envSortie(uuid, n));
      await rel('POST', '/depot', {'enveloppe': await cle.chiffrer(charge, id: 'm-$uuid-$n', appareil: uuid, dir: 'vers_mobile', n: n)});
      await _sous(() => base.exec('UPDATE sortie SET depose=1 WHERE appareil=? AND n=?', [uuid, n]));
    }
  }

  Future<void> repliquer() async {
    if (await _sous(() => base.meta('restauration')) == 'en_cours') return;
    if ((await _sous(() => base.meta('marqueur_epoch')) ?? '').isNotEmpty) {
      final (n, epoch) = await _sous(() async => (await base.metaInt('rep_n') + 1, await base.metaInt('epoch')));
      await rel('POST', '/depot', {'enveloppe': await env.chiffrer({'type': 'epoch', 'epoch': epoch}, id: 'journal-$n', appareil: 'mere', dir: 'journal', n: n)});
      await _sous(() async {
        await base.poserMeta('rep_n', n);
        await base.poserMeta('marqueur_epoch', '');
      });
    }
    final (ops, n) = await _sous(() async {
      final lignes = (await base.select(
              'SELECT seq,id,appareil,epoch,hlc,collection,fiche,type,champs,famille FROM operations WHERE seq>? ORDER BY seq LIMIT 100', [await base.metaInt('rep_seq')]))
          .map((o) => {...o, 'champs': jsonDecode(o['champs'] as String)})
          .toList();
      return (lignes, await base.metaInt('rep_n') + 1);
    });
    if (ops.isEmpty) return;
    await rel('POST', '/depot', {'enveloppe': await env.chiffrer({'type': 'journal', 'ops': ops}, id: 'journal-$n', appareil: 'mere', dir: 'journal', n: n)});
    await _sous(() async {
      await base.poserMeta('rep_n', n);
      await base.poserMeta('rep_seq', ops.last['seq']);
    });
  }

  /// LES DROITS (10/11/2026) : la fiche de droits d'un rôle (`rbac`) et les activités fermées (`modulesActifs`) sont de la configuration que la mère seule écrit. Un mobile
  /// les reçoit, hors de toute portée de tournée, pour ÉVALUER la matrice comme le poste (il n'a pas d'autre source) : un instantané complet à la première diffusion (un
  /// téléphone appairé AVANT cette règle le reçoit aussi), puis chaque opération de ces deux collections. Aucune donnée de santé n'y figure.
  static const collectionsDroits = {'rbac', 'modulesActifs'};

  Future<List<Map<String, Object?>>> _fichesDroits() async {
    final fiches = <Map<String, Object?>>[];
    for (final x in await base.select("SELECT collection,id FROM fiches WHERE collection IN ('rbac','modulesActifs') ORDER BY collection,id")) {
      final f = await mere.lire('${x['collection']}', '${x['id']}');
      if (f != null) fiches.add({'collection': x['collection'], 'id': x['id'], 'data': f.data, 'fieldseq': f.fieldseq, 'archive': f.archive});
    }
    return fiches;
  }

  /// Ce que la mère publie aux mobiles : les opérations des fiches de LEUR portée, plus les droits. Sous le verrou, sans réseau.
  Future<void> diffuser() => _sous(() async {
        final publicationOuverte = await indicateurs.publicationOuverte();
        for (final a in await base.select("SELECT uuid, profil FROM appareils WHERE role='mobile' AND etat='actif'")) {
          final uuid = a['uuid'] as String;
          // Le canal chiffré des téléphones de la Direction SUIT l'interrupteur de publication (23/11/2026) : coupé, rien ne leur est diffusé (ni droits, ni acquittement de validation) ;
          // le curseur n'avance pas, tout part à la reprise. Les téléphones de soins ne sont pas concernés.
          if (a['profil'] == mobProfilDirection && !publicationOuverte) continue;
          final brut = await base.meta('sortie_seq:$uuid');
          if (brut == null) continue;
          // L'instantané de CONFIGURATION (message `droits`) porte aussi les réglages de la LISTE BLANCHE (bornes de saisie du téléphone) : même message, même fusion côté téléphone,
          // aucun type nouveau (un téléphone plus ancien le range comme les droits, sans le lire). Un téléphone appairé AVANT leur existence les reçoit à la première diffusion qui suit
          // (drapeau `parametres_ok`), puis chaque version nouvelle par le chemin des opérations (filtré ci-dessous) : sans instantané, un téléphone neuf ne verrait que les versions
          // postérieures à son appairage et resterait sur les valeurs d'attente tant que la clinique n'a rien réglé.
          final droitsFaits = await base.meta('droits_ok:$uuid') == '1';
          final parametresFaits = await base.meta('parametres_ok:$uuid') == '1';
          if (!droitsFaits || !parametresFaits) {
            await publier(uuid, {'type': 'droits', 'fiches': [if (!droitsFaits) ...await _fichesDroits(), ...await _fichesParametresMobile()]});
            await base.poserMeta('droits_ok:$uuid', 1);
            await base.poserMeta('parametres_ok:$uuid', 1);
          }
          final ops = await base.select('SELECT seq,id,appareil,collection,fiche,type,champs FROM operations WHERE seq>? ORDER BY seq LIMIT 100', [int.parse(brut)]);
          if (ops.isEmpty) continue;
          final siennes = <Map<String, Object?>>[];
          for (final o in ops) {
            // Les SECRETS de la clinique (clé des badges, jeton e-MECeF) ne partent JAMAIS vers un téléphone, même si une portée les désignait (10/12/2026).
            if (collectionsSecretsJamaisMobile.contains(o['collection'])) continue;
            final champs = jsonDecode(o['champs'] as String);
            if (collectionsDroits.contains(o['collection'])) {
              siennes.add({...o, 'champs': champs});
              continue;
            }
            // L0 : de la configuration, un mobile ne reçoit que les paramètres de la LISTE BLANCHE (déclarés `mobile`, non sensibles, famille non réservée : RG-13).
            if (o['collection'] == parCollectionParametres) {
              if (Parametres.autoriseMobile((champs as Map).cast<String, Object?>())) siennes.add({...o, 'champs': champs});
              continue;
            }
            final dans = await base.select('SELECT 1 FROM portee WHERE appareil=? AND collection=? AND fiche=?', [uuid, o['collection'], o['fiche']]);
            if (dans.isNotEmpty) siennes.add({...o, 'champs': champs});
          }
          await base.poserMeta('sortie_seq:$uuid', ops.last['seq']);
          if (siennes.isNotEmpty) await publier(uuid, {'type': 'ops', 'ops': siennes});
        }
      });

  /// LES RÉGLAGES MOBILES (18/11/2026) : seules les versions de la LISTE BLANCHE (déclarées `mobile`, non sensibles, famille non réservée : `Parametres.autoriseMobile`) partent.
  Future<List<Map<String, Object?>>> _fichesParametresMobile() async {
    final fiches = <Map<String, Object?>>[];
    for (final x in await base.select('SELECT id FROM fiches WHERE collection=? ORDER BY id', [parCollectionParametres])) {
      final f = await mere.lire(parCollectionParametres, '${x['id']}');
      if (f != null && !f.archive && Parametres.autoriseMobile(f.data.cast<String, Object?>())) {
        fiches.add({'collection': parCollectionParametres, 'id': x['id'], 'data': f.data, 'fieldseq': f.fieldseq, 'archive': f.archive});
      }
    }
    return fiches;
  }

  /// Sous le verrou ET dans une transaction (appelée depuis `relever`).
  Future<void> traiterEnveloppe(String uuid, Map<String, Object?> p, {String? cleCode}) async {
    if (p['type'] == 'hello') {
      if ((await base.select('SELECT 1 FROM appareils WHERE uuid=?', [uuid])).isNotEmpty) return;
      final r = await base.select('SELECT * FROM codes WHERE code=?', ['${p['code'] ?? ''}']);
      final c = r.isEmpty ? null : r.first;
      // LOT F (ADR-0010) : un POSTE qui s'appaire par le relais seul (hors du bâtiment). Son `hello` est ouvert par la clé d'appairage de son code.
      if (cleCode != null || p['role'] == 'fileul') {
        await helloPoste(uuid, p, c, cleCode);
        return;
      }
      final annule = c != null && ((c['annule'] ?? 0) as int) != 0;
      if (c == null || c['role'] != 'mobile' || annule || (c['utilise'] as int) != 0) {
        alerter({'type': 'appareil_inconnu', 'appareil': uuid});
        await base.poserMeta('bloque:$uuid', 'inconnu');
        // L'ÉCHEC est nommé au journal d'appairage (sans le code) : la cloche des gestionnaires le dit (24/11/2026).
        final motif = c == null || c['role'] != 'mobile'
            ? 'code_invalide'
            : annule
                ? 'code_annule'
                : 'code_utilise';
        await mere.journalAppairage(appEvtEchec, ref: c?['ref'] as String?, etiquette: c?['etiquette'], role: 'mobile', utilisateurLibelle: c?['utilisateur_libelle'], motifCode: motif);
        return;
      }
      await base.exec('UPDATE codes SET utilise=1, appareil=? WHERE code=?', [uuid, c['code']]);
      // Le profil et la fonction viennent du CODE (table de la mère), jamais du `hello` : un profil déclaré différent est signalé.
      if (p['profil'] != null && p['profil'] != c['profil']) alerter({'type': 'profil_declare_different', 'appareil': uuid, 'declare': '${p['profil']}', 'code': c['profil']});
      await base.exec(
          "INSERT INTO appareils(uuid,etiquette,role,etat,profil,fonction,appaire_le,service,utilisateur,utilisateur_libelle,profil_version,code_ref) VALUES(?,?,'mobile','actif',?,?,?,?,?,?,?,?)",
          [uuid, c['etiquette'], c['profil'] ?? 'soignant', c['fonction'], maintenantMs(), c['service'], c['utilisateur'], c['utilisateur_libelle'], maintenantMs(), c['ref']]);
      await mere.journalAppairage(appEvtAppareilAppaire,
          ref: c['ref'] as String?, appareil: uuid, etiquette: c['etiquette'], role: 'mobile', utilisateur: c['utilisateur'], utilisateurLibelle: c['utilisateur_libelle'], profil: c['profil']);
      // La plage du téléphone est de l'année en cours (séries annuelles, E3830) : elle ne code que les dossiers créés cette année-là.
      final annee = DateTime.now().year;
      final debut = await mere.reserverRangsPatients(annee, 20, 0);
      final fin = debut + 19;
      await base.exec('INSERT INTO plages(appareil,nom,debut,fin,annee) VALUES(?,?,?,?,?)', [uuid, 'patients', debut, fin, annee]);
      await base.poserMeta('sortie_seq:$uuid', await mere.seqMax());
      // L'UTILISATEUR ATTRIBUÉ (24/11/2026) : la bienvenue porte l'identité attribuée (nom, rôle, agent rattaché, fonction ; jamais une empreinte) que le téléphone affiche et sous laquelle
      // il signe ses gestes. Un code non attribué n'en porte aucune (le téléphone garde le nom saisi et son code PIN).
      final identite = await mere.identiteAttribuee(c['utilisateur'] as String?, c['utilisateur_libelle'] as String?);
      await publier(uuid, {'type': 'bienvenue', 'epoch': await base.metaInt('epoch'), 'plage': {'debut': debut, 'fin': fin, 'annee': annee}, 'profil': c['profil'] ?? 'soignant', 'fonction': c['fonction'], 'service': c['service'], 'utilisateur': ?identite});
      return;
    }
    final r = await base.select('SELECT * FROM appareils WHERE uuid=?', [uuid]);
    if (r.isEmpty || r.first['etat'] == 'revoque') return;

    final app = Appareil(uuid, r.first['role'] as String, r.first['profil'] as String?, r.first['fonction'] as String?, r.first['service'] as String?, r.first['utilisateur'] as String?);
    // La PREMIÈRE CONNEXION de l'utilisateur attribué sur son téléphone (code d'appairage consommé, mot de passe local défini) : datée et notifiée à la mère, sans aucun secret
    // (le message ne porte que sa date ; le mot de passe du téléphone ne le quitte jamais).
    if (p['type'] == 'premiere_connexion') {
      await mere.noterPremiereConnexion(uuid);
      return;
    }
    if (app.role == 'fileul' && await traiterEnveloppeFileul(app, p)) return;
    if (p['type'] == 'push') {
      try {
        await publier(uuid, {'type': 'accuse', 'resultats': (await mere.pousser(app, p))['resultats']});
      } on Err catch (e) {
        await publier(uuid, {'type': 'accuse', 'erreur': e.code, 'epoch_mere': e.corps['epoch_mere'], if (e.corps['epoch_suppression'] != null) 'epoch_suppression': e.corps['epoch_suppression']});
      }
    }
  }

  /// LOT F (ADR-0010) : APPAIRAGE D'UN POSTE PAR LE RELAIS SEUL (poste hors du bâtiment, qui ne joint jamais la mère en réseau local). La console a remis avec le code une CLÉ
  /// D'APPAIRAGE (`POST /admin/code-relais`, rangée sous `cle_code:<ref>`) ; le poste a échangé le code contre un jeton au relais puis déposé un `hello` chiffré par cette clé. La mère
  /// le VALIDE à sa relève : le code doit être celui dont la clé a ouvert l'enveloppe, un code de poste, ni annulé, ni utilisé, ni échu, et le format du poste accepté. Elle crée
  /// l'appareil comme l'appairage local (profil, utilisateur attribué, journal), puis publie la BIENVENUE chiffrée par la clé d'appairage : jetons de la mère, époque, profil,
  /// utilisateur et une CLÉ D'APPAREIL NEUVE qui chiffre tout ce qui suit (bascule au rang de la bienvenue). La clé d'appairage est oubliée. Un refus est publié NOMMÉ (le poste le
  /// lit et l'affiche) et journalisé. Sous le verrou ET dans la transaction de [relever].
  Future<void> helloPoste(String uuid, Map<String, Object?> p, Map<String, Object?>? c, String? cleCode) async {
    final cleAppairage = cleCode == null ? '' : (await base.meta(cleCode) ?? '');
    Future<void> refuser(String code, String motif) async {
      alerter({'type': 'appairage_relais_refuse', 'appareil': uuid, 'code': code});
      await mere.journalAppairage(appEvtEchec, ref: c?['ref'] as String?, etiquette: c?['etiquette'], role: 'fileul', utilisateurLibelle: c?['utilisateur_libelle'], motifCode: code);
      if (cleAppairage.isNotEmpty) {
        await base.poserMeta('cle_relais:$uuid', cleAppairage);
        await publier(uuid, {'type': 'bienvenue', 'erreur': code, 'motif': motif});
      }
      await base.poserMeta('bloque:$uuid', 'refuse');
    }

    if (c == null || cleCode == null || cleCode != 'cle_code:${c['ref']}' || c['role'] != 'fileul') {
      return refuser('code_invalide', 'Ce code d’appairage ne correspond pas à la clé saisie, ou n’est pas un code de poste.');
    }
    if (((c['annule'] ?? 0) as int) != 0) return refuser('code_annule', 'Ce code a été annulé sur la mère.');
    if ((c['utilise'] as int) != 0) return refuser('code_utilise', 'Ce code a déjà servi (usage unique).');
    // Un code émis à l'APPROBATION d'une demande d'accès (déposée en réseau local ou par le relais) ne sert qu'au poste qui l'a déposée : présenté par un autre, il est inconnu.
    final pour = '${c['pour_appareil'] ?? ''}';
    if (pour.isNotEmpty && pour != uuid) return refuser('code_invalide', 'Code d’appairage inconnu.');
    try {
      await controlerEcartFileul(base, uuid, p['schema'] == null ? null : '${p['schema']}', DateTime.fromMillisecondsSinceEpoch(maintenantMs()));
    } on Err catch (e) {
      return refuser(e.code, e.motif.isEmpty ? 'Le format des données de ce poste n’est pas accepté par la mère.' : e.motif);
    }
    await base.exec('UPDATE codes SET utilise=1, appareil=? WHERE code=?', [uuid, c['code']]);
    await base.exec('INSERT INTO appareils(uuid,etiquette,role,etat,appaire_le,profil,utilisateur,utilisateur_libelle,profil_version,code_ref,version) VALUES(?,?,?,?,?,?,?,?,?,?,?)', [
      uuid, c['etiquette'], 'fileul', 'actif', maintenantMs(), c['profil'], c['utilisateur'], c['utilisateur_libelle'], maintenantMs(), c['ref'],
      p['schema'] == null ? null : 'format ${p['schema']}'
    ]);
    await mere.journalAppairage(appEvtAppareilAppaire,
        ref: c['ref'] as String?, appareil: uuid, etiquette: c['etiquette'], role: 'fileul', utilisateur: c['utilisateur'], utilisateurLibelle: c['utilisateur_libelle'], profil: c['profil']);
    final jetons = await mere.emettreJetons(uuid);
    final hasard = Random.secure();
    final cleNeuve = base64.encode(List<int>.generate(32, (_) => hasard.nextInt(256)));
    // La bienvenue part chiffrée par la clé d'appairage (la seule que le poste connaisse) ; tout ce qui suit, par la clé neuve.
    await base.poserMeta('cle_relais_prec:$uuid', cleAppairage);
    await base.poserMeta('cle_relais:$uuid', cleNeuve);
    await base.poserMeta('a_reappairer:$uuid', 0);
    await publier(uuid, {
      'type': 'bienvenue', 'uuid': uuid, 'epoch': await base.metaInt('epoch'), ...jetons, 'cle': cleNeuve,
      if (c['profil'] != null) 'profil': c['profil'],
      if (c['utilisateur'] != null) 'utilisateur': c['utilisateur'],
    });
    await base.poserMeta('cle_bascule_n:$uuid', await base.metaInt('sortie_n:$uuid'));
    await base.exec('DELETE FROM meta WHERE k=?', [cleCode]);
  }

  /// LES MESSAGES D'UN POSTE FILEUL PAR LE RELAIS (ADR-0010). Sous le verrou ET dans la transaction de [relever]. Rend `true` si le message est traité ici ; `push` suit le chemin commun
  /// (`Mere.pousser` : rejeu par id d'opération, refus nommés, règles de fusion inchangées).
  Future<bool> traiterEnveloppeFileul(Appareil app, Map<String, Object?> p) async {
    final uuid = app.uuid;
    // Chaque dépôt du fileul dit jusqu'où il a relevé sa boîte (`recu_n`) et où en est son curseur (`curseur`) : la fenêtre d'avance et la supervision le lisent.
    final recu = p['recu_n'];
    if (recu is int && recu > await base.metaInt('fr_ack:$uuid')) await base.poserMeta('fr_ack:$uuid', recu);
    // Un DÉPÔT de saisies ou un abonnement par le relais : le poste est passé par le relais (un simple accusé de relève ne compte pas : le réseau local peut porter le reste).
    if (p['type'] == 'push' || p['type'] == 'abonner') await base.poserMeta('chemin:$uuid', 'relais');
    final curseur = p['curseur'];
    if (curseur is int) await base.exec('UPDATE appareils SET dernier_seq = CASE WHEN dernier_seq > ? THEN dernier_seq ELSE ? END WHERE uuid=?', [curseur, curseur, uuid]);
    switch (p['type']) {
      case 'abonner':
        final epoch = await base.metaInt('epoch');
        if (p['epoch'] != epoch) {
          await publier(uuid, {'type': 'epoch', 'epoch_mere': epoch, 'epoch_suppression': await base.metaInt('epoch_suppression')});
          return true;
        }
        final depuis = nb(p['depuis']).toInt();
        // Le point de départ est CELUI DU FILEUL (son curseur) : après une resynchronisation il repart de zéro, même si un tirage local l'avait mené plus loin.
        await base.exec('UPDATE appareils SET dernier_seq=? WHERE uuid=?', [depuis, uuid]);
        await base.poserMeta('fr_seq:$uuid', depuis);
        await base.poserMeta('fr_abo:$uuid', '${p['abo'] ?? ''}');
        await base.poserMeta('fr_poste:$uuid', '');
        await base.poserMeta('fr_resync:$uuid', '');
        return true;
      case 'plage':
        try {
          final taille = max(1, min(nb(p['taille']).toInt() == 0 ? 50 : nb(p['taille']).toInt(), 1000));
          final r = await mere.allouerPlage(uuid, p['nom'] ?? 'patients', taille, nb(p['minimum']).toInt(), annee: p['annee']);
          await publier(uuid, {'type': 'plage_rep', 'req': p['req'], 'nom': p['nom'] ?? 'patients', ...r});
        } on Err catch (e) {
          await publier(uuid, {'type': 'plage_rep', 'req': p['req'], 'erreur': e.code, 'motif': e.motif});
        }
        return true;
      case 'bail':
        // BAIL DE STOCK par le relais (24/11/2026) : le même calcul que `POST /sync/bail` (RG-03) ; la réponse porte l'identifiant de la demande, le poste l'applique UNE fois.
        try {
          final r = await mere.accorderBail(uuid, '${p['article']}', p['qte']);
          await publier(uuid, {'type': 'bail_rep', 'req': p['req'], 'article': p['article'], ...r});
        } on Err catch (e) {
          await publier(uuid, {'type': 'bail_rep', 'req': p['req'], 'article': p['article'], 'erreur': e.code, 'motif': e.motif, 'geste': e.corps['geste']});
        }
        return true;
      case 'fichier':
        // SCANS par le relais (24/11/2026) : une demande de la liste fermée de `/sync/fichier/*`, servie par les mêmes fonctions qu'en réseau local ; réponse nommée.
        final (st, corps) = await mere.fichierParRelais(app, '${p['methode']}', '${p['chemin']}', ((p['corps'] ?? const {}) as Map).cast<String, Object?>());
        await publier(uuid, {'type': 'fichier_rep', 'req': p['req'], 'statut': st, 'corps': corps});
        return true;
      case 'ack_resync':
        await base.exec('INSERT INTO acks(marque,appareil) VALUES(?,?) ON CONFLICT DO NOTHING', ['${p['marque']}', uuid]);
        return true;
      case 'recu':
        return true;
    }
    return false;
  }

  /// LE JOURNAL PUBLIÉ AUX FILEULS ABONNÉS PAR LE RELAIS (ADR-0010). Pour chaque poste actif abonné : des tranches de `Mere.tirerPour` (le MÊME filtrage que `GET /sync/pull`),
  /// compressées, depuis le plus avancé de son curseur relais et de son dernier tirage en réseau local (ce qu'il a déjà reçu en local ne repart pas au relais), sans dépasser la fenêtre
  /// d'avance au-delà de son dernier accusé. L'attribution (`poste`) et la marque de resynchronisation partent avec chaque tranche, et seules quand elles changent. Sous le verrou.
  Future<void> diffuserFileuls() => _sous(() async {
        final postes = await base.select("SELECT uuid,profil,fonction,service,utilisateur,dernier_seq FROM appareils WHERE role='fileul' AND etat='actif'");
        if (postes.isEmpty) return;
        final maintenant = DateTime.fromMillisecondsSinceEpoch(maintenantMs());
        final fenetre = await seuilMere(base, cleFenetreRelaisFileul, maintenant);
        final tranche = await seuilMere(base, cleTrancheRelaisFileul, maintenant);
        final epoch = await base.metaInt('epoch');
        for (final a in postes) {
          final uuid = a['uuid'] as String;
          final abo = await base.meta('fr_abo:$uuid') ?? '';
          if (abo.isEmpty) continue;
          final app = Appareil(uuid, 'fileul', a['profil'] as String?, a['fonction'] as String?, a['service'] as String?, a['utilisateur'] as String?);
          for (var t = 0; t < 4; t++) {
            if (await base.metaInt('sortie_n:$uuid') - await base.metaInt('fr_ack:$uuid') >= fenetre) break;
            final local = ((await base.select('SELECT dernier_seq FROM appareils WHERE uuid=?', [uuid])).first['dernier_seq'] as num? ?? 0).toInt();
            final depuis = max(await base.metaInt('fr_seq:$uuid'), local);
            final page = await mere.tirerPour(app, depuis, tranche, viaRelais: true);
            final ops = page['ops'] as List;
            final poste = enJson(page['poste']);
            final resync = '${page['resync'] ?? ''}';
            if (ops.isEmpty && poste == (await base.meta('fr_poste:$uuid') ?? '') && resync == (await base.meta('fr_resync:$uuid') ?? '')) break;
            await publier(uuid, {
              'type': 'pull',
              'abo': abo,
              'z': compresserCharge({'depuis': depuis, 'ops': ops, 'fin': page['fin'], 'epoch': epoch, 'resync': page['resync'], 'poste': page['poste']}),
            });
            if (ops.isNotEmpty) await base.poserMeta('fr_seq:$uuid', (ops.last as Map)['seq']);
            await base.poserMeta('fr_poste:$uuid', poste);
            await base.poserMeta('fr_resync:$uuid', resync);
            if (page['fin'] == true) break;
          }
        }
      });

  /// ROTATION DE LA CLÉ D'UN POSTE (ADR-0010) : une clé neuve part dans sa boîte, chiffrée sous l'ancienne ; les enveloppes déjà en file gardent l'ancienne (rang ≤ bascule). Les dépôts
  /// du poste sous l'ancienne clé restent lisibles jusqu'à la rotation suivante. Sous le verrou.
  Future<Map<String, Object?>> tournerCle(String uuid) async {
    final r = await base.select('SELECT role,etat FROM appareils WHERE uuid=?', [uuid]);
    if (r.isEmpty) throw Err(404, 'appareil_inconnu', 'Appareil inconnu de la mère.', {'geste': 'Actualiser le tableau'});
    if (r.first['etat'] == 'revoque') throw Err(409, 'appareil_revoque', 'Un appareil révoqué ne reçoit plus de clé.', {'geste': 'Émettre un nouveau code'});
    var cur = await base.meta('cle_relais:$uuid') ?? '';
    // UN TÉLÉPHONE (24/11/2026) : il chiffre avec la clé de clinique reçue à l'appairage ; sa première rotation lui donne SA clé (la clé de clinique devient la précédente, lisible
    // pour ce qui est déjà en route). Il suit seul (message `cle`) et l'écran du téléphone le dit.
    if (cur.isEmpty && r.first['role'] == 'mobile') cur = cleBase64;
    if (cur.isEmpty) throw Err(409, 'sans_cle_relais', 'Ce poste n’a pas de clé propre au relais (il n’est pas relié au relais).', {'geste': 'Laisser le poste se relier au relais, puis recommencer'});
    final neuve = base64.encode(List<int>.generate(32, (_) => _hasard.nextInt(256)));
    await publier(uuid, {'type': 'cle', 'cle': neuve});
    final n = await base.metaInt('sortie_n:$uuid');
    await base.poserMeta('cle_relais_prec:$uuid', cur);
    await base.poserMeta('cle_relais:$uuid', neuve);
    await base.poserMeta('cle_bascule_n:$uuid', n);
    await mere.evenement('info', 'relais', 'Clé du poste $uuid tournée (rang de bascule $n)');
    return {'ok': true, 'bascule_n': n};
  }

  static final Random _hasard = Random.secure();

  /// Les rangs relevés et accusés des boîtes des fileuls, annoncés au relais (`/mere/accuse`) pour qu'il NETTOIE ce qui n'est plus attendu (ADR-0010). Un relais plus ancien qui ne
  /// connaît pas la route répond 404 : rien n'est perdu, il garde tout.
  Future<void> accuserAuRelais() async {
    final aAnnoncer = await _sous(() async {
      final l = <Map<String, Object?>>[];
      for (final a in await base.select("SELECT uuid FROM appareils WHERE role='fileul'")) {
        final uuid = a['uuid'] as String;
        for (final (dir, k) in [('vers_mere', 'recu_n:$uuid'), ('vers_mobile', 'fr_ack:$uuid')]) {
          final n = await base.metaInt(k);
          if (n > await base.metaInt('accuse_$dir:$uuid')) l.add({'appareil': uuid, 'dir': dir, 'n': n});
        }
      }
      return l;
    });
    for (final x in aAnnoncer) {
      try {
        await rel('POST', '/mere/accuse', x);
        await _sous(() => base.poserMeta('accuse_${x['dir']}:${x['appareil']}', x['n']));
      } on Err catch (e) {
        if (e.statut == 404) return;
        rethrow;
      }
    }
  }

  Future<void> relever() async {
    final liste = (await rel('GET', '/mere/appareils'))['appareils'] as List;
    for (final a in liste) {
      final uuid = (a as Map)['uuid'] as String;
      final (bloque, dernier) = await _sous(() async => ((await base.meta('bloque:$uuid')) ?? '', await base.metaInt('recu_n:$uuid')));
      if (bloque.isNotEmpty || (a['max_n'] as int) <= dernier) continue;
      final rep = await rel('GET', '/releve?dir=vers_mere&appareil=$uuid&depuis_n=$dernier&limite=50');
      final envs = rep['env'] as List;
      // ADR-0010 : sous le PLANCHER que le relais annonce, les enveloppes ont été accusées par la mère puis nettoyées : ce n'est pas un trou (une mère restaurée repart de là).
      final plancher = rep['plancher_n'] is int ? rep['plancher_n'] as int : 0;
      if (plancher > dernier) {
        await _sous(() async {
          if (plancher > await base.metaInt('recu_n:$uuid')) await base.poserMeta('recu_n:$uuid', plancher);
        });
      }
      for (final e in envs) {
        final enveloppe = e as Map;
        final n = enveloppe['n'] as int;
        final attendu = await _sous(() async => await base.metaInt('recu_n:$uuid') + 1);
        if (n < attendu) continue;
        if (n > attendu) {
          alerter({'type': 'trou', 'appareil': uuid, 'attendu': attendu, 'recu': n});
          await _sous(() => base.poserMeta('bloque:$uuid', 'trou'));
          break;
        }
        Map<String, Object?> p;
        String? origine;
        try {
          (p, origine) = await _dechiffrerDe(uuid, enveloppe);
        } catch (_) {
          alerter({'type': 'authentification', 'appareil': uuid, 'n': n});
          await _sous(() => base.poserMeta('bloque:$uuid', 'auth'));
          break;
        }
        await _sous(() => base.tx(() async {
              await traiterEnveloppe(uuid, p, cleCode: origine);
              await base.poserMeta('recu_n:$uuid', n);
              // Un dépôt relevé est un signe de vie (`dernier_releve`) : l'écran « Synchronisation » juge un téléphone sur lui. Le `dernier_contact` est le contact DIRECT
              // (appel authentifié à la mère, P1) : un téléphone ne parle qu'au relais, il n'en a jamais (SYNC-R10). Un poste fileul qui passe par le relais (ADR-0010)
              // synchronise bel et bien avec la mère : son dernier contact suit, comme avant.
              final t = maintenantMs();
              await base.exec("UPDATE appareils SET dernier_releve=?, dernier_contact=CASE WHEN role='mobile' THEN dernier_contact ELSE ? END WHERE uuid=?", [t, t, uuid]);
            }));
      }
    }
  }

  /// Restauration depuis le relais : TOUT est déchiffré et vérifié AVANT la moindre écriture.
  Future<void> restaurer() async {
    await _sous(() => base.poserMeta('restauration', 'en_cours'));
    try {
      final charges = <Map<String, Object?>>[];
      var n = 0;
      for (;;) {
        final rep = await rel('GET', '/releve?dir=journal&appareil=mere&depuis_n=$n&limite=100');
        for (final e in (rep['env'] as List)) {
          final enveloppe = e as Map;
          if (enveloppe['n'] != n + 1) throw 'trou dans le journal au rang ${n + 1}';
          charges.add(await env.dechiffrer(enveloppe));
          n = enveloppe['n'] as int;
        }
        if (rep['fin'] == true) break;
      }
      if (charges.isEmpty) throw 'journal vide';
      await _sous(() => base.tx(() async {
            var maxSeq = 0;
            var maxEpoch = 1;
            for (final p in charges) {
              if (p['type'] == 'epoch') {
                final liste = essentielles.map((c) => "'$c'").join(',');
                await base.exec('DELETE FROM operations WHERE collection NOT IN ($liste)');
                await base.exec('DELETE FROM fiches WHERE collection NOT IN ($liste)');
                maxEpoch = maxEpoch > (p['epoch'] as int) ? maxEpoch : p['epoch'] as int;
                continue;
              }
              for (final o in (p['ops'] as List)) {
                final op = (o as Map).cast<String, Object?>();
                final champs = (op['champs'] as Map).cast<String, Object?>();
                await base.exec('INSERT INTO operations(seq,id,appareil,epoch,hlc,collection,fiche,type,champs,famille) VALUES(?,?,?,?,?,?,?,?,?,?)',
                    [op['seq'], op['id'], op['appareil'], op['epoch'], op['hlc'], op['collection'], op['fiche'], op['type'], enJson(champs), op['famille']]);
                final f = await mere.lire(op['collection'] as String, op['fiche'] as String) ?? Fiche({}, {}, false);
                final seq = op['seq'] as int;
                switch (op['type']) {
                  case 'creer' || 'modifier':
                    f.data.addAll(champs);
                    for (final k in champs.keys) {
                      f.fieldseq[k] = seq;
                    }
                  case 'archiver':
                    f.archive = true;
                  case 'restaurer':
                    f.archive = false;
                  case 'sortie':
                    f.data['qte'] = nb(f.data['qte']) - nb(champs['qte']);
                    f.fieldseq['qte'] = seq;
                }
                await mere.ecrire(op['collection'] as String, op['fiche'] as String, f);
                if (seq > maxSeq) maxSeq = seq;
                if ((op['epoch'] as int) > maxEpoch) maxEpoch = op['epoch'] as int;
              }
            }
            // Les séries ANNUELLES se reconstruisent depuis les codes rejoués : chaque année reprend au-dessus de son plus grand rang (E3830) ; l'année
            // courante, sans aucun code rejoué, repart au premier rang ([rangInitialSeriePatients] : la carte tient le PLUS GRAND rang pris, d'où le « - 1 »).
            final aujourdhui = DateTime.now();
            final series = <int, int>{aujourdhui.year: rangInitialSeriePatients - 1};
            for (final r in await base.select("SELECT ${base.champJson('data', 'code')} AS c FROM fiches WHERE collection='patients'")) {
              final c = lireCodePatient(r['c']);
              if (c == null) continue;
              final a = anneeDeSerie(c.annee, aujourdhui);
              if (c.rang > (series[a] ?? 0)) series[a] = c.rang;
            }
            await base.exec("DELETE FROM meta WHERE k LIKE 'next_patient%'");
            for (final e in series.entries) {
              await base.poserMeta(Mere.cleSeriePatients(e.key), e.value + 1);
            }
            await base.poserMeta('rep_seq', maxSeq);
            await base.poserMeta('rep_n', n);
            await base.poserMeta('epoch', maxEpoch + 1);
            await base.recalerSequence('operations', 'seq', maxSeq);
          }));
      await _sous(() => base.poserMeta('restauration', 'terminee'));
    } catch (e) {
      await _sous(() => base.poserMeta('restauration', 'echec: $e'));
    }
  }

  Future<void> demarrer() async {
    if (!actif) return;
    unawaited(() async {
      final vide = await _sous(() async => (await base.select('SELECT COUNT(*) AS n FROM operations')).first['n'] as int) == 0;
      if (mere.cfg.restaurer && vide) await restaurer();
    }());
    void tour(Future<void> Function() f, int ms) {
      var occupe = false;
      _minuteries.add(Timer.periodic(Duration(milliseconds: ms), (_) async {
        if (occupe) return;
        occupe = true;
        try {
          await f();
        } catch (_) {/* relais injoignable : on réessaie au tour suivant */}
        occupe = false;
      }));
    }

    tour(() async => await _sous(() => base.meta('restauration')) == 'en_cours' ? null : await relever(), 250);
    tour(() async {
      await diffuser();
      await diffuserFileuls();
      await expedier();
    }, 250);
    tour(accuserAuRelais, 5000);
    tour(repliquer, 250);
    tour(() => mere.pair.tour(), 250);
    final copie = CopieMere(mere);
    tour(copie.tour, 500);
    // Indicateurs agrégés non nominatifs (ADR-0007) : interrupteur OUVERT par défaut (10/11/2026), fermable ; le tour ne fait rien quand la Direction l'a fermé ou sans relais configuré.
    tour(indicateurs.tour, 5000);
    // Téléphones de la Direction (23/11/2026) : le tableau de bord part par le canal chiffré des téléphones, à l'intervalle des indicateurs.
    tour(indicateurs.diffuserTableauDirection, 5000);
    // Satisfaction en ligne : rien sans relais configuré ; publication à chaque tour, relève au plus chaque minute.
    tour(satisfaction.tour, 5000);
    tour(sms.tour, 5000);
    // La DEMANDE D'ACCÈS par le relais (24/11/2026) : publier la clé du canal, relever les dépôts des postes non rattachés, publier les réponses et les décisions.
    tour(mere.acces.tourRelais, 1000);
    // ALERTE DE SILENCE PAR POSTE (24/11/2026, lot G) : les silences calculés par la tâche planifiée du relais, relevés pour la cloche et le tableau d'appairage.
    tour(releverSilences, 5000);
    // L'historique de l'écran « Synchronisation » : un relevé par intervalle réglé (10 min par défaut), les changements d'état seuls sont inscrits.
    tour(() async {
      await releverSynchronisation(mere);
    }, 5000);
    tour(() async {
      await mere.verrou.executer(() => base.poserMeta('relais_dernier_ok', _dernierOk));
      await rel('POST', '/mere/battement', {});
      await rel('POST', '/mere/indicateurs', {'indicateurs': await indicateursBattement()});
    }, 300);
  }

  /// L'ALERTE DE SILENCE PAR POSTE (Direction, 24/11/2026 ; lot G du plan ADR-0010). Le relais (tâche planifiée) tient les silences ouverts par appareil (délai daté par type,
  /// réglé au panneau) ; la mère les relève (`GET /mere/silences`) et écrit au journal d'appairage un événement « appareil silencieux » à l'ouverture et « appareil de retour » à la
  /// fermeture : la cloche des rôles qui gèrent l'appairage les reçoit (le poste efface la notification de silence au retour). Le tableau d'appairage lit la liste en cours
  /// (`GET /admin/etat` → `silences`). La ligne de la mère elle-même n'est pas notifiée ici (la mère qui la lit est revenue). Un relais sans cette route : rien (refus avalé).
  Future<void> releverSilences() async {
    final j = await rel('GET', '/mere/silences');
    final liste = [
      for (final s in ((j['silences'] ?? const []) as List))
        if (s is Map && '${s['type']}' != 'mere') s.cast<String, Object?>()
    ];
    await _sous(() async {
      final avant = [for (final s in (jsonDecode(await base.meta('silences_relais') ?? '[]') as List)) (s as Map).cast<String, Object?>()];
      final idsAvant = {for (final s in avant) '${s['appareil']}'};
      final idsMaintenant = {for (final s in liste) '${s['appareil']}'};
      Future<void> noter(Map<String, Object?> s, String type) async {
        final uuid = '${s['appareil']}';
        final a = await base.select('SELECT etiquette, role, utilisateur, utilisateur_libelle, profil FROM appareils WHERE uuid=?', [uuid]);
        final ligne = a.isEmpty ? const <String, Object?>{} : a.first;
        final dernier = s['dernier_signe'];
        final depuisMin = dernier is int ? ((maintenantMs() - dernier) ~/ 60000) : null;
        await mere.journalAppairage(type,
            appareil: uuid, etiquette: ligne['etiquette'] ?? uuid, role: ligne['role'] ?? (s['type'] == 'poste' ? 'fileul' : 'mobile'),
            utilisateur: ligne['utilisateur'], utilisateurLibelle: ligne['utilisateur_libelle'], profil: ligne['profil'],
            motif: type == appEvtAppareilSilencieux ? 'dernier signe il y a ${depuisMin ?? '?'} min, délai ${s['seuil_min']} min' : null);
      }

      for (final s in liste) {
        if (!idsAvant.contains('${s['appareil']}')) await noter(s, appEvtAppareilSilencieux);
      }
      for (final s in avant) {
        if (!idsMaintenant.contains('${s['appareil']}')) await noter(s, appEvtAppareilDeRetour);
      }
      await base.poserMeta('silences_relais', enJson(liste));
    });
  }

  /// Les indicateurs de battement que la mère publie au relais : des compteurs agrégés (jamais un nom), la VERSION DU PROTOCOLE ([versionProtocole], décision U 9) et l'état des fileuls
  /// (lot RLS-SYNC ; illisible, il est OMIS : le relais dit alors « non publié », jamais une liste vide).
  Future<Map<String, Object?>> indicateursBattement() async {
    final (patients, seq, repSeq) = await _sous(() async => (
          (await base.select("SELECT COUNT(*) AS n FROM fiches WHERE collection='patients' AND archive=0")).first['n'],
          await mere.seqMax(),
          await base.metaInt('rep_seq'),
        ));
    final fileuls = await fileulsPublies();
    return {'patients_actifs': patients, 'seq_max': seq, 'retard_replication': seq - repSeq, 'protocole': versionProtocole, 'fileuls': ?fileuls};
  }

  /// Cadence de calcul de l'état des fileuls (le battement part toutes les 300 ms ; l'état d'un poste ne change pas à cette vitesse). Cadence interne, pas un réglage de la clinique.
  static const int intervalleFileulsMs = 2000;
  List<Map<String, Object?>>? _fileuls;
  int _fileulsLe = 0;

  /// LOT RLS-SYNC : ce que la mère publie de ses fileuls à chaque battement, au plus toutes les [intervalleFileulsMs]. Un poste par ligne : son nom technique (l'étiquette de l'appairage), son
  /// dernier contact, son retard de journal (opérations de la mère qu'il n'a pas encore reprises), ses conflits ouverts, ses demandes d'import en attente. JAMAIS un identifiant de patient,
  /// un nom ni un libellé : la liste blanche est celle du domaine (`synchro_fileuls.dart`), appliquée une dernière fois par [synchroAssainirFileuls]. `null` si la lecture échoue.
  Future<List<Map<String, Object?>>?> fileulsPublies() async {
    final maintenant = maintenantMs();
    if (_fileuls != null && maintenant - _fileulsLe < intervalleFileulsMs) return _fileuls;
    try {
      final brut = await _sous(() async {
        final seq = await mere.seqMax();
        final postes = await base.select("SELECT uuid,etiquette,dernier_contact,dernier_seq FROM appareils WHERE etat='actif' AND role<>'mobile' ORDER BY etiquette, uuid");
        final conflits = <String, int>{};
        for (final c in await base.select("SELECT appareil, COUNT(*) AS n FROM conflits WHERE etat='ouvert' GROUP BY appareil")) {
          conflits['${c['appareil']}'] = (c['n'] as num).toInt();
        }
        // Une demande d'import appartient au poste qui l'a déposée : l'appareil de sa PREMIÈRE opération. Le champ `demandePar` est un nom de personne : jamais lu ici.
        final demandes = <String, int>{};
        for (final f in await base.select("SELECT id, data FROM fiches WHERE collection='demandesImport' AND archive=0")) {
          final d = (jsonDecode(f['data'] as String) as Map);
          if (d['statut'] == 'archive' || d['etat'] != 'en_attente') continue;
          final o = await base.select("SELECT appareil FROM operations WHERE collection='demandesImport' AND fiche=? ORDER BY seq LIMIT 1", [f['id']]);
          if (o.isEmpty) continue;
          final a = '${o.first['appareil']}';
          demandes[a] = (demandes[a] ?? 0) + 1;
        }
        return [
          for (final p in postes)
            synchroFileulPublie(
              etiquette: p['etiquette'] as String?,
              uuid: '${p['uuid']}',
              dernierContact: (p['dernier_contact'] as num?)?.toInt(),
              dernierSeq: ((p['dernier_seq'] ?? 0) as num).toInt(),
              seqMax: seq,
              conflitsOuverts: conflits['${p['uuid']}'] ?? 0,
              demandesEnAttente: demandes['${p['uuid']}'] ?? 0,
            ),
        ];
      });
      _fileuls = synchroAssainirFileuls(brut);
      _fileulsLe = maintenant;
      return _fileuls;
    } catch (_) {
      return null;
    }
  }
}
