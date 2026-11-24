part of 'fileul.dart';

/// LE CANAL DU FILEUL PAR LE RELAIS (ADR-0010, décision de la Direction du 24/11/2026 : « les postes fileuls passent par le relais »).
///
/// Le canal chiffré des téléphones, généralisé au poste : un jeton d'appareil au relais, des dépôts chiffrés dans `vers_mere` à rang contigu (réservé et persisté AVANT le dépôt,
/// redéposé à l'identique), la relève de sa boîte privée (sens technique `vers_mobile`). La clé est celle DE L'APPAREIL, remise par la mère, jamais connue du relais.
/// Une seule file d'opérations : la même que le chemin local ; la mère reconnaît une opération déjà reçue (rejeu par id), le poste n'applique du journal que ce qui dépasse son curseur.
///
/// Métadonnées (table `meta` du poste) : `relais` (adresse), `relais_jeton`, `relais_cle`, `relais_cle_prec`, `relais_n` (dernier rang réservé), `relais_recu_n` (dernier rang
/// relevé), `relais_recu_annonce`, `relais_abo` (abonnement en vigueur), `relais_abonne` (`1` : l'abonnement est déposé), `relais_resync` (resynchronisation en cours).
extension CanalRelaisFileul on Fileul {
  /// LOT F : un poste appairé PAR LE RELAIS SEUL attend la bienvenue de la mère (elle valide l'appairage à sa relève). D'ici là, il ne fait que déposer son `hello` et relever.
  bool get attenteBienvenue => base.meta('relais_attente_bienvenue') == '1';

  /// LOT F (ADR-0010) : APPAIRAGE PAR LE RELAIS SEUL (poste hors du bâtiment, qui ne joint jamais la mère en réseau local). L'écran « Rejoindre une clinique existante » donne
  /// l'adresse du RELAIS, le code d'appairage et la clé d'appairage que la console de la mère a montrés avec le code. Le poste échange le code contre un jeton d'appareil au relais,
  /// dépose un `hello` chiffré par la clé d'appairage, puis attend au plus [tours] tours la BIENVENUE de la mère (jetons, époque, profil, utilisateur, clé d'appareil neuve).
  /// Mère éteinte : 202 nommé, l'appairage se terminera seul à la prochaine relève de la mère. Refus nommés (adresse, code, clé, refus du relais ou de la mère).
  Future<(int, Object?)> appairerParRelais(Map<String, Object?> b, {int tours = 40}) async {
    // Déjà en attente de la bienvenue (mère éteinte au premier essai) : on attend de nouveau, sans redemander le code au relais (il est consommé).
    if (attenteBienvenue) return attendreBienvenue(tours: tours);
    final adresse = normaliserAdresseRelais('${b['adresse'] ?? ''}');
    final code = '${b['code'] ?? ''}'.trim();
    final cle = '${b['cle'] ?? ''}'.replaceAll(RegExp(r'\s'), '');
    if (!adresseRelaisValide(adresse)) {
      return (422, {'code': 'adresse_relais_invalide', 'motif': 'L’adresse « $adresse » n’est pas celle d’un relais.', 'geste': 'Saisir l’adresse complète du relais, en https://'});
    }
    if (code.isEmpty) return (422, {'code': 'code_requis', 'motif': 'Le code d’appairage est obligatoire.', 'geste': 'Recopier le code affiché par la console de la mère'});
    List<int>? octets;
    try {
      octets = base64.decode(cle);
    } catch (_) {}
    if (octets == null || octets.length != 32) {
      return (422, {'code': 'cle_appairage_invalide', 'motif': 'La clé d’appairage saisie n’est pas complète.', 'geste': 'Recopier la clé d’appairage affichée avec le code, sans rien omettre'});
    }
    if ((base.meta('jeton') ?? '').isNotEmpty) {
      return (409, {'code': 'deja_appaire', 'motif': 'Ce poste est déjà appairé.', 'geste': 'Pour le rattacher à une autre clinique, le réinstaller'});
    }
    final Map<String, Object?> r;
    try {
      final req = await _client.postUrl(Uri.parse('$adresse/appairage')).timeout(_delaiRelais);
      req.headers.contentType = ContentType.json;
      req.add(utf8.encode(enJson({'code': code, 'uuid': uuid})));
      final rep = await req.close().timeout(_delaiRelais);
      final texte = await utf8.decoder.bind(rep).join().timeout(_delaiRelais);
      r = texte.trim().startsWith('{') ? (jsonDecode(texte) as Map).cast<String, Object?>() : <String, Object?>{};
      if (rep.statusCode >= 400) {
        return (rep.statusCode, {'code': r['code'] ?? 'relais_${rep.statusCode}', 'motif': '${r['motif'] ?? 'Le relais refuse le code.'}', 'geste': '${r['geste'] ?? 'Demander un nouveau code à la console de la mère'}'});
      }
    } catch (_) {
      return (503, {'code': 'relais_injoignable', 'motif': 'Le relais ne répond pas à $adresse.', 'geste': 'Vérifier l’adresse et la connexion Internet de ce poste, puis recommencer'});
    }
    if (r['jeton'] is! String || !(r['jeton'] as String).contains('.')) {
      return (502, {'code': 'relais_reponse_invalide', 'motif': 'Le relais n’a pas rendu de jeton d’appareil.', 'geste': 'Vérifier l’adresse : elle doit être celle du relais de la clinique'});
    }
    base.tx(() {
      base.poserMeta('relais', adresse);
      base.poserMeta('relais_jeton', r['jeton']);
      base.poserMeta('relais_cle', cle);
      base.poserMeta('relais_cle_prec', '');
      base.poserMeta('relais_abonne', '');
      base.poserMeta('relais_attente_bienvenue', '1');
      base.poserMeta('relais_refus', '');
      base.poserMeta('relais_a_reappairer', 0);
      for (final k in const ['relais_n', 'relais_recu_n', 'relais_recu_annonce']) {
        base.poserMeta(k, 0);
      }
    });
    await _verrouEchange.executer(() async {
      await _reserver({'type': 'hello', 'role': 'fileul', 'code': code, 'nom': cfg.nom, 'schema': schemaDonnees?.call() ?? schemaDonneesCourant});
      try {
        await _deposerRelais();
      } catch (_) {/* le dépôt repartira au tour suivant */}
    });
    return attendreBienvenue(tours: tours);
  }

  /// Attend la bienvenue (au plus [tours] tours). 200 : appairé ; 403 : refus nommé de la mère ; 202 : la mère n'a pas encore relevé le relais.
  Future<(int, Object?)> attendreBienvenue({int tours = 40}) async {
    for (var i = 0; i < tours; i++) {
      try {
        await _verrouEchange.executer(() async {
          await _deposerRelais();
          await _releverRelais();
        });
      } catch (_) {/* relais lent ou coupé : on réessaie */}
      final refus = base.meta('relais_refus') ?? '';
      if (refus.isNotEmpty) return (403, (jsonDecode(refus) as Map).cast<String, Object?>());
      if (!attenteBienvenue) {
        return (200, {'uuid': uuid, 'par': 'relais', if ((base.meta('profil') ?? '') != '') 'profil': base.meta('profil'), if ((base.meta('utilisateur') ?? '') != '') 'utilisateur': base.meta('utilisateur')});
      }
      await Future<void>.delayed(Duration(milliseconds: cfg.intervalleMs));
    }
    return (202, {
      'code': 'appairage_en_attente', 'uuid': uuid,
      'motif': 'Le relais a accepté le code ; la mère validera l’appairage à sa prochaine relève du relais.',
      'geste': 'Laisser ce poste allumé et relié à Internet : l’appairage se terminera seul'
    });
  }

  /// Ce poste a-t-il des lettres de créance du relais ?
  bool get relie => (base.meta('relais_jeton') ?? '').isNotEmpty && (base.meta('relais_cle') ?? '').isNotEmpty;

  List<Map<String, Object?>> _fichesParametres() => [
        for (final r in base.select("SELECT data, archive FROM confirme WHERE collection='parametres'"))
          if ((r['archive'] as int) == 0) (jsonDecode(r['data'] as String) as Map).cast<String, Object?>()
      ];

  String _jour() {
    final j = DateTime.fromMillisecondsSinceEpoch(maintenant());
    return '${j.year.toString().padLeft(4, '0')}-${j.month.toString().padLeft(2, '0')}-${j.day.toString().padLeft(2, '0')}';
  }

  /// Le chemin EN VIGUEUR : la surcharge de lancement, sinon le réglage daté `sync.cheminFileul` reçu de la mère (défaut de la définition : `les_deux`, décision du 24/11/2026). Sans lettres de créance du relais :
  /// le réseau local, quelle que soit la valeur (repli).
  String get chemin {
    if (!relie) return cheminFileulLocal;
    final force = cfg.chemin;
    if (force != null) return cheminFileulDe(force, defaut: cheminFileulLesDeux);
    return cheminFileulDe(reglageTexteA(_fichesParametres(), cleCheminFileul, _jour()), defaut: cheminFileulLesDeux);
  }

  /// Le chemin que la clinique a réglé, lettres de créance ou non (pour décider s'il faut se relier au relais).
  String get cheminRegle => cfg.chemin != null
      ? cheminFileulDe(cfg.chemin, defaut: cheminFileulLesDeux)
      : cheminFileulDe(reglageTexteA(_fichesParametres(), cleCheminFileul, _jour()), defaut: cheminFileulLesDeux);

  Duration get _delaiRelais => Duration(milliseconds: seuilEntierA(_fichesParametres(), cleDelaiReponseRelais, _jour()));

  List<Enveloppes> _cles() => [
        for (final k in ['relais_cle', 'relais_cle_prec'])
          if ((base.meta(k) ?? '').isNotEmpty) Enveloppes(base64.decode(base.meta(k)!))
      ];

  // --- se relier au relais --------------------------------------------------------------------------------------------
  /// Demande à la mère (réseau local, jeton de la mère) ses lettres de créance du relais, puis échange le code contre un jeton d'appareil AU RELAIS. Un échec laisse le poste sur le réseau
  /// local (repli) ; il réessaiera plus tard.
  Future<void> lierRelais() async {
    // La mère déclare le code au relais avant de répondre : le délai est celui du relais (un hébergement mutualisé répond lentement au premier appel), pas celui du réseau local.
    final rm = await _client.postUrl(Uri.parse('${cfg.mere}/sync/relais')).timeout(_delaiRelais);
    rm.headers.contentType = ContentType.json;
    rm.headers.set('Authorization', 'Bearer ${base.meta('jeton')}');
    rm.add(utf8.encode('{}'));
    final repM = await rm.close().timeout(_delaiRelais * 2);
    final texteM = await utf8.decoder.bind(repM).join().timeout(_delaiRelais * 2);
    final j = texteM.trim().startsWith('{') ? (jsonDecode(texteM) as Map).cast<String, Object?>() : <String, Object?>{};
    if (repM.statusCode >= 400) throw _ErrHttp(repM.statusCode, '${j['code'] ?? 'http_${repM.statusCode}'}', j);
    final adresse = '${j['adresse'] ?? ''}'.replaceAll(RegExp(r'/+$'), '');
    final req = await _client.postUrl(Uri.parse('$adresse/appairage')).timeout(_delaiRelais);
    req.headers.contentType = ContentType.json;
    req.add(utf8.encode(enJson({'code': j['code'], 'uuid': uuid})));
    final rep = await req.close().timeout(_delaiRelais);
    final texte = await utf8.decoder.bind(rep).join().timeout(_delaiRelais);
    final r = texte.trim().startsWith('{') ? (jsonDecode(texte) as Map).cast<String, Object?>() : <String, Object?>{};
    if (rep.statusCode >= 400) throw _ErrHttp(rep.statusCode, '${r['code'] ?? 'relais_${rep.statusCode}'}', r);
    // Un relais qui répond sans jeton d'appareil (ou une mère sans clé) n'est pas un relais SIGH : rien n'est rangé, le poste reste sur le réseau local.
    if (r['jeton'] is! String || !(r['jeton'] as String).contains('.') || '${j['cle'] ?? ''}'.isEmpty || !adresseRelaisValide(adresse)) {
      throw _ErrHttp(502, 'relais_reponse_invalide', {'motif': 'Le relais n’a pas rendu de jeton d’appareil.'});
    }
    base.tx(() {
      base.poserMeta('relais', adresse);
      base.poserMeta('relais_jeton', r['jeton']);
      base.poserMeta('relais_cle', j['cle']);
      base.poserMeta('relais_cle_prec', '');
      base.poserMeta('relais_abonne', '');
      base.poserMeta('relais_a_reappairer', 0);
    });
  }

  /// Un appel au relais avec le jeton d'appareil. `401 appareil_revoque` : le poste se suspend (comme à la mère).
  Future<Map<String, Object?>> _rel(String methode, String chemin, [Map<String, Object?>? corps]) async {
    final req = await _client.openUrl(methode, Uri.parse('${base.meta('relais')}$chemin')).timeout(_delaiRelais);
    req.headers.contentType = ContentType.json;
    req.headers.set('Authorization', 'Bearer ${base.meta('relais_jeton')}');
    if (corps != null) req.add(utf8.encode(enJson(corps)));
    final rep = await req.close().timeout(_delaiRelais);
    final texte = await utf8.decoder.bind(rep).join().timeout(_delaiRelais);
    final j = texte.trim().startsWith('{') ? (jsonDecode(texte) as Map).cast<String, Object?>() : <String, Object?>{};
    if (rep.statusCode == 401 && j['code'] == 'appareil_revoque') {
      base.poserMeta('suspendu', 1);
      etat.suspendu = true;
      throw _Suspendu();
    }
    if (rep.statusCode >= 400) throw _ErrHttp(rep.statusCode, '${j['code'] ?? 'relais_${rep.statusCode}'}', j);
    return j;
  }

  /// Réserve le rang suivant et range l'enveloppe chiffrée AVANT tout dépôt : elle repartira à l'identique (même id, même rang) après une coupure. Sous transaction de l'appelant.
  Future<int> _reserver(Map<String, Object?> charge, [List<String> ops = const []]) async {
    final n = base.metaInt('relais_n') + 1;
    final corps = {...charge, 'recu_n': base.metaInt('relais_recu_n'), 'curseur': base.metaInt('curseur')};
    final env = await Enveloppes(base64.decode(base.meta('relais_cle')!)).chiffrer(corps, id: 'f-$uuid-$n', appareil: uuid, dir: 'vers_mere', n: n);
    base.tx(() {
      base.poserMeta('relais_n', n);
      base.exec('INSERT INTO relais_envois(n,enveloppe,depose) VALUES(?,?,0)', [n, enJson(env)]);
      for (final id in ops) {
        base.exec('INSERT INTO relais_ops(id,n) VALUES(?,?) ON CONFLICT(id) DO UPDATE SET n=excluded.n', [id, n]);
      }
      base.poserMeta('relais_recu_annonce', base.metaInt('relais_recu_n'));
    });
    return n;
  }

  // --- un tour par le relais ------------------------------------------------------------------------------------------
  /// Relève la boîte, s'abonne si besoin, dépose ce qui attend. Lève `_Suspendu`, `_ErrHttp` (refus nommé du relais) ou une erreur réseau : la boucle les range comme au chemin local.
  Future<void> cycleRelais() async {
    await _releverRelais();
    if (attenteBienvenue) {
      // Lot F : rien d'autre ne part avant la bienvenue de la mère (la mère ne connaît pas encore ce poste).
      await _deposerRelais();
      return;
    }
    if (base.meta('relais_abonne') != '1') {
      final abo = '${base.metaInt('relais_abo') + 1}';
      base.poserMeta('relais_abo', abo);
      await _reserver({'type': 'abonner', 'abo': abo, 'depuis': base.metaInt('curseur'), 'epoch': base.metaInt('epoch')});
      base.poserMeta('relais_abonne', '1');
    }
    final lot = base
        .select("SELECT id, op FROM file WHERE etat='en_attente' AND id NOT IN (SELECT id FROM relais_ops) ORDER BY ordre LIMIT 200")
        .toList();
    if (lot.isNotEmpty) {
      // Pas d'horloge : la mère traite le dépôt plus tard que son heure, elle ne doit pas y lire une dérive.
      await _reserver({'type': 'push', 'epoch': base.metaInt('epoch'), 'ops': [for (final r in lot) jsonDecode(r['op'] as String)]}, [for (final r in lot) r['id'] as String]);
    } else if (base.metaInt('relais_recu_n') > base.metaInt('relais_recu_annonce')) {
      await _reserver({'type': 'recu'});
    }
    await _deposerRelais();
  }

  Future<void> _deposerRelais() async {
    for (final e in base.select('SELECT n, enveloppe FROM relais_envois WHERE depose=0 ORDER BY n').toList()) {
      await _rel('POST', '/depot', {'enveloppe': jsonDecode(e['enveloppe'] as String)});
      base.exec('UPDATE relais_envois SET depose=1 WHERE n=?', [e['n']]);
    }
  }

  Future<void> _releverRelais() async {
    final maxN = ((await _rel('GET', '/compteur'))['max_n'] as num).toInt();
    var dernier = base.metaInt('relais_recu_n');
    while (maxN > dernier) {
      final envs = (await _rel('GET', '/releve?dir=vers_mobile&appareil=$uuid&depuis_n=$dernier&limite=50'))['env'] as List;
      if (envs.isEmpty) break;
      for (final e in envs) {
        final enveloppe = (e as Map).cast<String, Object?>();
        final n = (enveloppe['n'] as num).toInt();
        if (n <= dernier) continue;
        if (n != dernier + 1) {
          // Un TROU (enveloppe perdue ou retirée) : jamais d'application silencieuse ; le poste s'arrête sur ce rang et le dit.
          throw _ErrHttp(409, 'relais_trou', {'motif': 'La boîte du relais saute du rang ${dernier + 1} au rang $n.'});
        }
        Map<String, Object?>? p;
        for (final c in _cles()) {
          try {
            p = await c.dechiffrer(enveloppe);
            break;
          } catch (_) {/* clé suivante */}
        }
        if (p == null) throw _ErrHttp(409, 'relais_authentification', {'motif': 'Une enveloppe de la boîte (rang $n) ne s’authentifie pas : altérée ou mal adressée.'});
        final charge = p;
        base.tx(() {
          _recevoirRelais(charge);
          base.poserMeta('relais_recu_n', n);
        });
        dernier = n;
      }
    }
  }

  /// Un message de la mère. Sous transaction. Idempotent : une tranche déjà reçue (par le réseau local ou par le relais) n'applique rien deux fois.
  void _recevoirRelais(Map<String, Object?> p) {
    switch (p['type']) {
      case 'pull':
        if ('${p['abo']}' != (base.meta('relais_abo') ?? '')) return; // tranche d'un abonnement révolu
        final page = decompresserCharge('${p['z']}');
        if (nb(page['epoch']).toInt() != base.metaInt('epoch')) {
          traiterEpoque(nb(page['epoch']).toInt());
          return;
        }
        final poste = page['poste'];
        if (poste is Map) {
          base.poserMeta('profil', '${poste['profil'] ?? ''}');
          base.poserMeta('utilisateur', '${poste['utilisateur'] ?? ''}');
          base.poserMeta('profil_version', '${poste['profil_version'] ?? ''}');
          base.poserMeta('code_premiere_connexion', poste['code_premiere_connexion'] is Map ? jsonEncode(poste['code_premiere_connexion']) : '');
        }
        final resync = page['resync'] as String?;
        if (resync != null && resync != (base.meta('resync_ack') ?? '') && base.meta('relais_resync') != resync) {
          // RESYNCHRONISATION demandée par la mère : l'état confirmé repart de zéro (la file ne bouge pas), par un abonnement neuf.
          base.exec('DELETE FROM confirme');
          base.poserMeta('curseur', 0);
          base.poserMeta('relais_resync', resync);
          base.poserMeta('relais_abonne', '');
          return;
        }
        final curseur = base.metaInt('curseur');
        if (nb(page['depuis']).toInt() > curseur) {
          base.poserMeta('relais_abonne', ''); // un trou dans le journal : réabonnement au curseur, rien d'appliqué
          return;
        }
        for (final o in (page['ops'] as List)) {
          final op = o as Map;
          final seq = (op['seq'] as num).toInt();
          if (seq <= base.metaInt('curseur')) continue; // déjà reçue (réseau local ou tranche précédente)
          final s = lireConfirme(op['collection'] as String, op['fiche'] as String);
          appliquer(s, op, seq);
          ecrireConfirme(op['collection'] as String, op['fiche'] as String, s);
          base.poserMeta('curseur', seq);
        }
        final enCours = base.meta('relais_resync') ?? '';
        if (page['fin'] == true && enCours.isNotEmpty && enCours == resync) {
          base.poserMeta('resync_ack', enCours);
          base.poserMeta('relais_resync', '');
          base.poserMeta('relais_ack_resync', enCours);
        }
      case 'accuse':
        if (p['erreur'] == 'epoch_inconnue') {
          final em = nb(p['epoch_mere']).toInt();
          if (em != base.metaInt('epoch')) traiterEpoque(em, epochSuppression: nb(p['epoch_suppression']).toInt());
          return;
        }
        for (final r in ((p['resultats'] ?? const []) as List)) {
          final res = r as Map;
          base.exec('UPDATE file SET etat=?, resultat=? WHERE id=?', [res['statut'], enJson(res), res['id']]);
          base.exec('DELETE FROM relais_ops WHERE id=?', [res['id']]);
        }
      case 'plage_rep':
        if (p['erreur'] == null) {
          base.exec('INSERT INTO plage(nom,prochain,fin,annee) VALUES(?,?,?,?) ON CONFLICT(nom) DO UPDATE SET prochain=excluded.prochain, fin=excluded.fin, annee=excluded.annee',
              [p['nom'] ?? 'patients', p['debut'], p['fin'], p['annee']]);
        }
        base.poserMeta('relais_plage:${p['req']}', enJson(p));
      case 'epoch':
        final em = nb(p['epoch_mere']).toInt();
        if (em != base.metaInt('epoch')) traiterEpoque(em, epochSuppression: nb(p['epoch_suppression']).toInt());
        base.poserMeta('relais_abonne', '');
      case 'bienvenue':
        // Lot F : la mère a relevé le `hello` de ce poste. Refus nommé : rangé, affiché, rien d'autre ne part. Sinon : jetons de la mère (le réseau local servira aussi, s'il est
        // joignable), époque, profil, utilisateur attribué et clé d'appareil neuve (l'ancienne, celle d'appairage, reste lisible pour ce qui est déjà en route).
        if (!attenteBienvenue) return;
        if (p['erreur'] != null) {
          base.poserMeta('relais_refus', enJson({'code': p['erreur'], 'motif': p['motif'] ?? 'La mère refuse l’appairage.', 'geste': 'Demander un nouveau code et une nouvelle clé à la console de la mère'}));
          base.poserMeta('relais_attente_bienvenue', '');
          base.poserMeta('relais_jeton', '');
          etat.relaisErreur = '${p['erreur']}';
          return;
        }
        base.poserMeta('jeton', p['jeton']);
        base.poserMeta('renouvellement', p['renouvellement']);
        base.poserMeta('epoch', p['epoch']);
        base.poserMeta('suspendu', 0);
        base.poserMeta('profil', '${p['profil'] ?? ''}');
        base.poserMeta('utilisateur', '${p['utilisateur'] ?? ''}');
        base.poserMeta('comptes_v', '');
        base.poserMeta('relais_cle_prec', base.meta('relais_cle') ?? '');
        base.poserMeta('relais_cle', '${p['cle']}');
        base.poserMeta('relais_attente_bienvenue', '');
        base.poserMeta('relais_abonne', '');
        etat.suspendu = false;
        etat.relaisErreur = null;
      case 'cle':
        // ROTATION : la clé neuve chiffre tout ce qui suit ; l'ancienne reste lisible pour les enveloppes déjà en route.
        base.poserMeta('relais_cle_prec', base.meta('relais_cle') ?? '');
        base.poserMeta('relais_cle', '${p['cle']}');
      case 'bail_rep':
        // BAIL DE STOCK par le relais (24/11/2026) : la part accordée est rangée À LA RÉCEPTION, une seule fois par demande, même si l'écran a cessé d'attendre (rien n'est perdu).
        final req = '${p['req']}';
        if (p['erreur'] == null && base.meta('relais_bail:$req') == null) {
          base.exec('INSERT INTO baux(article,reste) VALUES(?,?) ON CONFLICT(article) DO UPDATE SET reste=reste+excluded.reste', [p['article'], nb(p['accorde'])]);
          base.poserMeta('relais_bail:$req', '1');
        }
        if (base.meta('relais_attend:$req') == '1') {
          base.poserMeta('relais_rep:$req', enJson(p['erreur'] == null
              ? {'statut': 200, 'corps': {'accorde': p['accorde'], 'reste': p['reste']}}
              : {'statut': 409, 'corps': {'code': p['erreur'], 'motif': p['motif'], 'geste': p['geste'] ?? 'Lire le motif et corriger, puis réessayer'}}));
        }
      case 'fichier_rep':
        // SCANS par le relais : la réponse n'est gardée que si une demande l'attend encore (un bloc arrivé trop tard est oublié : la reprise le redemandera).
        final req = '${p['req']}';
        if (base.meta('relais_attend:$req') == '1') base.poserMeta('relais_rep:$req', enJson({'statut': p['statut'], 'corps': p['corps']}));
    }
  }

  /// UNE DEMANDE À LA MÈRE PAR LE RELAIS (scans, baux de stock ; 24/11/2026) : déposée chiffrée par la clé d'appareil à rang réservé (redéposée à l'identique après une
  /// coupure), la réponse arrive dans la boîte du poste. Attend au plus [tours] tours ; sinon refus nommé `relais_reponse_en_attente` (la demande reste partie).
  Future<(int, Map<String, Object?>)> demandeParRelais(Map<String, Object?> charge, {int tours = 60}) async {
    final req = uuid7();
    base.poserMeta('relais_attend:$req', '1');
    try {
      await _verrouEchange.executer(() => _reserver({...charge, 'req': req}));
      for (var i = 0; i < tours; i++) {
        try {
          await _verrouEchange.executer(() async {
            await _deposerRelais();
            await _releverRelais();
          });
        } on _Suspendu {
          return (423, {'code': 'poste_suspendu', 'motif': 'Ce poste est suspendu : rien ne part.', 'geste': 'Demander à l’administrateur de réactiver ce poste'});
        } catch (_) {/* relais lent ou coupé : on réessaie au tour suivant */}
        final r = base.meta('relais_rep:$req');
        if (r != null) {
          final j = (jsonDecode(r) as Map).cast<String, Object?>();
          return ((j['statut'] as num).toInt(), ((j['corps'] ?? const {}) as Map).cast<String, Object?>());
        }
        await Future<void>.delayed(Duration(milliseconds: cfg.intervalleMs));
      }
      return (503, {
        'code': 'relais_reponse_en_attente', 'motif': 'La mère n’a pas encore répondu par le relais (mère éteinte ou relais lent).',
        'geste': 'Réessayer dans un instant : la demande est partie, rien n’est perdu'
      });
    } finally {
      base.exec('DELETE FROM meta WHERE k=? OR k=?', ['relais_attend:$req', 'relais_rep:$req']);
    }
  }

  /// BAIL DE STOCK par le relais : la part accordée est déjà rangée à la réception de la réponse ([_recevoirRelais]).
  Future<(int, Object?)> bailParRelais(Map<String, Object?> b) => demandeParRelais({'type': 'bail', 'article': '${b['article']}', 'qte': b['qte']});

  /// Le transport des SCANS selon le chemin en vigueur : `relais` : par le relais ; `les_deux` : le réseau local d'abord, le relais si la mère n'y répond pas ; `local` : le réseau
  /// local seul (refus nommé `mere_injoignable`).
  Future<(int, Map<String, Object?>)> appelFichiers(String methode, String chemin, Object? corps) async {
    final c = this.chemin;
    final b = corps is Map<String, Object?> ? corps : <String, Object?>{};
    Future<(int, Map<String, Object?>)> parRelais() => demandeParRelais({'type': 'fichier', 'methode': methode, 'chemin': chemin, 'corps': b});
    if (c == cheminFileulRelais) return parRelais();
    try {
      return (200, await http1(methode, chemin, corps is Map<String, Object?> ? corps : null));
    } on _ErrHttp catch (e) {
      return (e.statut, e.corps);
    } on _Suspendu {
      return (423, {'code': 'poste_suspendu', 'motif': 'Ce poste est suspendu : rien ne part.', 'geste': 'Demander à l’administrateur de réactiver ce poste'});
    } catch (e) {
      if (c == cheminFileulLesDeux) return parRelais();
      return (503, {'code': 'mere_injoignable', 'motif': 'La mère ne répond pas sur le réseau de la clinique ($e).', 'geste': 'Réessayer quand la mère est joignable (un dépôt est refusé, jamais gardé à moitié).'});
    }
  }

  /// La resynchronisation reçue par le relais est accusée à la mère au tour suivant (hors de la transaction de relève).
  Future<void> _accuserResync() async {
    final m = base.meta('relais_ack_resync') ?? '';
    if (m.isEmpty) return;
    await _reserver({'type': 'ack_resync', 'marque': m});
    base.poserMeta('relais_ack_resync', '');
  }

  /// Une PLAGE de numéros par le relais : la demande part, la réponse arrive dans la boîte. Attend au plus [tours] tours ; refus nommé sinon (la demande reste valable : la plage arrivera).
  Future<(int, Object?)> plageParRelais(Map<String, Object?> b, {int tours = 40}) async {
    final req = uuid7();
    final nomPlage = '${b['nom'] ?? 'patients'}';
    // Le rang se réserve sous le même verrou que la boucle : jamais deux enveloppes au même rang.
    await _verrouEchange.executer(() => _reserver({
          'type': 'plage', 'req': req, 'nom': nomPlage, 'taille': b['taille'] ?? 50, 'minimum': b['minimum'] ?? 0,
          if (nomPlage == 'patients') 'annee': b['annee'] ?? DateTime.fromMillisecondsSinceEpoch(maintenant()).year else if (b['annee'] != null) 'annee': b['annee'],
        }));
    for (var i = 0; i < tours; i++) {
      await _verrouEchange.executer(() async {
        await _deposerRelais();
        await _releverRelais();
      });
      final r = base.meta('relais_plage:$req');
      if (r != null) {
        final j = (jsonDecode(r) as Map).cast<String, Object?>();
        return j['erreur'] == null ? (200, j) : (409, {'code': j['erreur'], 'motif': j['motif']});
      }
      await Future<void>.delayed(Duration(milliseconds: cfg.intervalleMs));
    }
    return (503, {'code': 'relais_plage_en_attente', 'motif': 'La mère n’a pas encore répondu par le relais.', 'geste': 'Réessayer dans un instant : la demande est partie'});
  }
}
