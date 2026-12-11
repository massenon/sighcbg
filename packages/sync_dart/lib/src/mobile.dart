/// LE MOBILE — profils « soignant » et « réception de secours » (spec §11). Port Dart de `packages/sync/banc/mobile.js`.
/// Il ne connaît QUE le relais : pas l'adresse de la mère, jamais le réseau local. Tout ce qu'il envoie et reçoit est
/// chiffré de bout en bout (clé de clinique reçue à l'appairage). Base locale, file persistée, rang d'envoi contigu,
/// lot expirant, effacement à la révocation (avec export de ce qui n'est pas parti).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:sigh_domaine/sigh_domaine.dart' show anneeCreationDossier, codePatient, mobValiderMonService, mobValiderTableauDirection;

import 'commun.dart';
import 'mere.dart' show collectionsConfigurationPoste, familles;
import 'pont.dart' show Enveloppes;

class ConfigMobile {
  ConfigMobile({required this.port, required this.relais, required this.dbChemin, this.nom = 'mobile', this.intervalleMs = 150, this.delaiReponseRelaisMs});
  final int port;
  final String relais;
  final String dbChemin;
  final String nom;
  final int intervalleMs;

  /// Le délai d'attente d'une réponse du relais (réglage `relais.delaiReponseMs` injecté par l'application) ; `null` : la valeur d'attente de la définition du domaine.
  final int? delaiReponseRelaisMs;
}

class _Suspendu implements Exception {}

class _ErrRelais implements Exception {
  _ErrRelais(this.statut, this.code);
  final int statut;
  final String? code;
  @override
  String toString() => code ?? 'http_$statut';
}

class _S {
  _S(this.data, this.fieldseq, this.archive, this.dulot, this.existe);
  Map<String, Object?> data;
  Map<String, Object?> fieldseq;
  bool archive;
  bool dulot;
  bool existe;
  Map<String, Object?> json() => {'data': data, 'fieldseq': fieldseq, 'archive': archive, 'dulot': dulot, 'existe': existe};
}

/// Les collections de CONFIGURATION (famille R) qu'un téléphone reçoit sans jamais les écrire : les essentielles du paramétrage, les droits et les activités
/// fermées. La liste est celle de la mère (`collectionsConfigurationPoste`), plus ce que sa table des familles range en R.
Set<String> get collectionsReglees => {...collectionsConfigurationPoste, ...familles.entries.where((e) => e.value == 'R').map((e) => e.key)};

class Mobile {
  /// Le délai d'attente d'une réponse du relais : le réglage injecté, sinon la valeur d'attente de la définition du domaine (jamais un nombre écrit ici).
  Duration get _delaiRelais => Duration(milliseconds: cfg.delaiReponseRelaisMs ?? delaiReponseRelaisDefautMs());

  Mobile(this.cfg) : base = Base(cfg.dbChemin) {
    base.exec('''
      CREATE TABLE IF NOT EXISTS confirme (collection TEXT, id TEXT, data TEXT, fieldseq TEXT, archive INTEGER, dulot INTEGER DEFAULT 0, PRIMARY KEY (collection, id));
      CREATE TABLE IF NOT EXISTS file (ordre INTEGER PRIMARY KEY AUTOINCREMENT, id TEXT UNIQUE, op TEXT, etat TEXT, resultat TEXT);
      CREATE TABLE IF NOT EXISTS envois (n INTEGER PRIMARY KEY, enveloppe TEXT, depose INTEGER DEFAULT 0, ops TEXT);
    ''');
    if (base.meta('uuid') == null) base.poserMeta('uuid', uuid7());
    suspendu = base.meta('suspendu') == '1';
    _http.connectionTimeout = const Duration(milliseconds: 1500);
  }

  final ConfigMobile cfg;
  final Base base;
  final HttpClient _http = HttpClient();
  bool horsLigne = false;
  int tentatives = 0;
  bool suspendu = false;
  final List<String> exports = [];
  final List<Map<String, Object?>> alertes = [];
  int? lotPurgeLe;
  HttpServer? _serveur;

  /// La dernière erreur de synchronisation, par son CODE nommé (`reseau`, `jeton_expire`, `trou`…) ; `null` après un tour réussi. L'écran « Synchronisation » du téléphone la traduit sans jargon.
  String? derniereErreur;

  String get uuid => base.meta('uuid')!;
  Enveloppes get _env => Enveloppes(base64.decode(base.meta('cle')!));

  /// Les clés qui ouvrent la boîte : la clé en vigueur puis la précédente (après une rotation, les enveloppes déjà en route restent lisibles).
  List<Enveloppes> _cles() => [
        for (final k in const ['cle', 'cle_prec'])
          if ((base.meta(k) ?? '').isNotEmpty) Enveloppes(base64.decode(base.meta(k)!))
      ];

  // --- état local --------------------------------------------------------------------------------------------
  void appliquer(_S s, Map op, int seq) {
    bool garde(String k) => seq == 0 || nb(s.fieldseq[k]) < seq; // jamais de régression : un op plus ancien que l'état ne s'applique pas
    final champs = ((op['champs'] ?? {}) as Map).cast<String, Object?>();
    final type = op['type'];
    if (type == 'creer' || type == 'modifier') {
      for (final e in champs.entries) {
        if (garde(e.key)) {
          s.data[e.key] = e.value;
          if (seq != 0) s.fieldseq[e.key] = seq;
        }
      }
    } else if (type == 'archiver') {
      s.archive = true;
    } else if (type == 'restaurer') {
      s.archive = false;
    } else if (type == 'sortie') {
      if (garde('qte')) {
        s.data['qte'] = nb(s.data['qte']) - nb(champs['qte']);
        if (seq != 0) s.fieldseq['qte'] = seq;
      }
    }
  }

  _S lireConfirme(String c, String id) {
    final r = base.select('SELECT * FROM confirme WHERE collection=? AND id=?', [c, id]);
    if (r.isEmpty) return _S({}, {}, false, false, false);
    final x = r.first;
    return _S((jsonDecode(x['data'] as String) as Map).cast<String, Object?>(), (jsonDecode(x['fieldseq'] as String) as Map).cast<String, Object?>(),
        (x['archive'] as int) != 0, (x['dulot'] as int) != 0, true);
  }

  void ecrireConfirme(String c, String id, _S s) => base.exec('''
    INSERT INTO confirme(collection,id,data,fieldseq,archive,dulot) VALUES(?,?,?,?,?,?)
    ON CONFLICT(collection,id) DO UPDATE SET data=excluded.data, fieldseq=excluded.fieldseq, archive=excluded.archive, dulot=excluded.dulot''',
      [c, id, enJson(s.data), enJson(s.fieldseq), s.archive ? 1 : 0, s.dulot ? 1 : 0]);

  List<Map<String, Object?>> enVol() {
    final lignes = base.select('''
      SELECT op, resultat, etat FROM file
      WHERE etat IN ('en_attente','envoyee') OR (etat='acceptee' AND CAST(json_extract(resultat,'\$.seq') AS INTEGER) > ?) ORDER BY ordre''', [base.metaInt('curseur_seq')]);
    return lignes.map((r) {
      final op = (jsonDecode(r['op'] as String) as Map).cast<String, Object?>();
      if (r['etat'] == 'acceptee') {
        final res = jsonDecode(r['resultat'] as String) as Map;
        if (res['numero'] != null) (op['champs'] as Map)['code'] = res['numero'];
      }
      return op;
    }).toList();
  }

  _S vue(String c, String id) {
    final s = lireConfirme(c, id);
    for (final op in enVol()) {
      if (op['collection'] == c && op['fiche'] == id) {
        appliquer(s, op, 0);
        s.existe = true;
      }
    }
    return s;
  }

  List<Map<String, Object?>> liste(String c) {
    final ids = <String>{...base.select('SELECT id FROM confirme WHERE collection=?', [c]).map((r) => r['id'] as String)};
    for (final op in enVol()) {
      if (op['collection'] == c) ids.add(op['fiche'] as String);
    }
    return ids.map((id) => {'id': id, ...vue(c, id).json()}).where((x) => x['existe'] == true).toList();
  }

  /// Le code d'un dossier créé en [annee] (RG-01) : le rang suivant de la plage reçue à l'appairage SI elle est de cette année ; sinon (plage d'une autre année,
  /// ou plage d'avant le lot 0, sans année) un code provisoire, que la mère remplace par un code de la série de l'année de création (E3830).
  String prochainNumero(int annee) {
    final d = base.metaInt('plage_prochain');
    final f = base.metaInt('plage_fin', -1);
    if (d != 0 && d <= f && base.metaInt('plage_annee') == annee) {
      base.poserMeta('plage_prochain', d + 1);
      return codePatient(d, annee);
    }
    return 'PROV-${hexAlea(4)}';
  }

  Map<String, Object?> ecrire(Map<String, Object?> cmd) {
    final champs = {...((cmd['champs'] ?? {}) as Map).cast<String, Object?>()};
    final op = <String, Object?>{
      'id': uuid7(), 'appareil': uuid, 'epoch': base.metaInt('epoch', 1), 'hlc': maintenantMs(),
      'collection': cmd['collection'], 'fiche': cmd['fiche'] ?? uuid7(), 'type': cmd['type'], 'champs': champs, 'vu': <String, Object?>{},
    };
    if (op['type'] == 'modifier') {
      final b = lireConfirme(op['collection'] as String, op['fiche'] as String);
      op['vu'] = <String, Object?>{for (final k in champs.keys) k: b.fieldseq[k] ?? 0};
    }
    if (op['type'] == 'creer' && op['collection'] == 'patients' && (champs['code'] == null || '${champs['code']}'.isEmpty)) {
      champs['code'] = prochainNumero(anneeCreationDossier(champs['dateCreation'], op['hlc'] as int));
    }
    base.exec("INSERT INTO file(id,op,etat) VALUES(?,?,'en_attente')", [op['id'], enJson(op)]);
    return {'id': op['id'], 'fiche': op['fiche'], 'champs': champs};
  }

  // --- relais ---------------------------------------------------------------------------------------------------------
  /// L'adresse du relais en service : celle que l'utilisateur a saisie à l'appairage (rangée dans la base du téléphone), sinon celle de la construction.
  String get adresseRelais {
    final saisie = base.meta('relais') ?? '';
    return saisie.isNotEmpty ? saisie : cfg.relais;
  }

  Future<Map<String, Object?>> rel(String methode, String chemin, [Map<String, Object?>? corps]) async {
    final req = await _http.openUrl(methode, Uri.parse('$adresseRelais$chemin')).timeout(_delaiRelais);
    req.headers.contentType = ContentType.json;
    final jeton = base.meta('jeton');
    if (jeton != null && jeton.isNotEmpty) req.headers.set('Authorization', 'Bearer $jeton');
    if (corps != null) req.add(utf8.encode(enJson(corps)));
    final rep = await req.close().timeout(_delaiRelais);
    final texte = await utf8.decoder.bind(rep).join().timeout(_delaiRelais);
    final j = texte.isEmpty ? <String, Object?>{} : (jsonDecode(texte) as Map).cast<String, Object?>();
    if (rep.statusCode == 401 && j['code'] == 'appareil_revoque') {
      revoque();
      throw _Suspendu();
    }
    if (rep.statusCode >= 400) throw _ErrRelais(rep.statusCode, j['code'] as String?);
    return j;
  }

  /// Révocation : on exporte ce qui n'est pas parti, puis on EFFACE les données de santé de l'appareil (spec §11).
  void revoque() {
    final nonEnvoyees = base.select("SELECT op FROM file WHERE etat IN ('en_attente','envoyee')").map((r) => jsonDecode(r['op'] as String)).toList();
    if (nonEnvoyees.isNotEmpty) {
      final f = '${cfg.dbChemin == ':memory:' ? cfg.nom : cfg.dbChemin}.export-${maintenantMs()}.json';
      File(f).writeAsStringSync(const JsonEncoder.withIndent(' ').convert({'operations': nonEnvoyees}));
      exports.add(f);
    }
    for (final t in ['confirme', 'file', 'envois']) {
      base.exec('DELETE FROM $t');
    }
    // Message dédié (24/11/2026) : le téléphone dit qu'il est RÉVOQUÉ, pas « hors ligne ».
    derniereErreur = 'appareil_revoque';
    // Le tableau de bord de la Direction s'efface avec l'appairage révoqué (donnée de la clinique).
    for (final k in ['tableau_direction', 'tableau_direction_avant', 'mon_service']) {
      base.poserMeta(k, '');
    }
    base.poserMeta('publication_suspendue_le', 0);
    base.poserMeta('suspendu', 1);
    suspendu = true;
  }

  void purgerLotExpire() {
    final exp = base.metaInt('lot_expire');
    if (exp == 0 || maintenantMs() < exp) return;
    final enAttente = base.select("SELECT op FROM file WHERE etat IN ('en_attente','envoyee')").map((r) {
      final o = jsonDecode(r['op'] as String) as Map;
      return '${o['collection']}|${o['fiche']}';
    }).toSet();
    for (final f in base.select('SELECT collection,id FROM confirme WHERE dulot=1').toList()) {
      if (!enAttente.contains('${f['collection']}|${f['id']}')) base.exec('DELETE FROM confirme WHERE collection=? AND id=?', [f['collection'], f['id']]);
    }
    base.poserMeta('lot_expire', 0);
    lotPurgeLe = maintenantMs();
  }

  void _fusionnerInstantane(List fiches) {
    for (final f in fiches) {
      final x = (f as Map);
      final s = lireConfirme(x['collection'] as String, x['id'] as String);
      final data = (x['data'] as Map).cast<String, Object?>(), fs = (x['fieldseq'] as Map).cast<String, Object?>();
      for (final k in data.keys) {
        if (!s.existe || nb(fs[k]) >= nb(s.fieldseq[k])) {
          s.data[k] = data[k];
          s.fieldseq[k] = fs[k] ?? 0;
        }
      }
      s.archive = x['archive'] == true;
      s.existe = true;
      s.dulot = false;
      ecrireConfirme(x['collection'] as String, x['id'] as String, s);
    }
  }

  void recevoir(Map<String, Object?> p) {
    switch (p['type']) {
      case 'bienvenue':
        base.poserMeta('epoch', p['epoch']);
        final plage = (p['plage'] as Map);
        base.poserMeta('plage_prochain', plage['debut']);
        base.poserMeta('plage_fin', plage['fin']);
        base.poserMeta('plage_annee', plage['annee'] ?? 0);
        base.poserMeta('profil', p['profil'] ?? '');
        base.poserMeta('fonction', p['fonction'] ?? '');
        base.poserMeta('service', p['service'] ?? '');
        // L'UTILISATEUR ATTRIBUÉ (24/11/2026) : l'identité que la mère a attribuée au téléphone (nom, rôle, agent, fonction ; jamais une empreinte). Vide : téléphone non attribué.
        base.poserMeta('utilisateur', p['utilisateur'] is Map ? enJson(p['utilisateur']) : '');
        base.poserMeta('bienvenu', 1);
      case 'lot':
        base.poserMeta('lot_expire', p['expire']);
        for (final f in (p['fiches'] as List)) {
          final x = (f as Map);
          ecrireConfirme(x['collection'] as String, x['id'] as String,
              _S((x['data'] as Map).cast<String, Object?>(), (x['fieldseq'] as Map).cast<String, Object?>(), x['archive'] == true, true, true));
        }
      case 'attribution':
        // L'utilisateur attribué a changé à la console de la mère : la nouvelle identité remplace l'ancienne (le téléphone signe désormais en son nom).
        base.poserMeta('utilisateur', p['utilisateur'] is Map ? enJson(p['utilisateur']) : '');
      case 'droits':
        // L'instantané de configuration de la mère : les droits (`rbac`, `modulesActifs`) et les réglages de la liste blanche mobile (`parametres`). Jamais du lot, donc jamais purgé
        // à l'expiration de la tournée. Une fiche déjà connue se fusionne champ par champ (le plus récent l'emporte) : une opération reçue avant l'instantané ne régresse pas.
        _fusionnerInstantane(p['fiches'] as List);
        base.poserMeta('droits_maj_le', maintenantMs());
      case 'ops':
        for (final o in (p['ops'] as List)) {
          final op = (o as Map);
          final s = lireConfirme(op['collection'] as String, op['fiche'] as String);
          appliquer(s, op, (op['seq'] as num).toInt());
          ecrireConfirme(op['collection'] as String, op['fiche'] as String, s);
          final cs = base.metaInt('curseur_seq');
          if ((op['seq'] as num) > cs) base.poserMeta('curseur_seq', op['seq']);
          if (op['collection'] == 'rbac' || op['collection'] == 'modulesActifs') base.poserMeta('droits_maj_le', maintenantMs());
        }
      case 'tableau_direction':
        // Le tableau de bord de la Direction (23/11/2026) : un instantané d'agrégats non nominatifs et les éléments à valider. Il est RE-VÉRIFIÉ ici (schéma fermé) : un message non
        // conforme n'est jamais rangé. L'instantané précédent est gardé pour la comparaison du pilotage ; un message plus ancien que celui que le téléphone détient est ignoré.
        final tableau = p['tableau'];
        if (mobValiderTableauDirection(tableau).isNotEmpty) {
          alertes.add({'type': 'tableau_non_conforme'});
          break;
        }
        // Un tableau postérieur à la notice « publication suspendue » est la REPRISE de la publication ; un tableau antérieur à la notice ne revient pas à l'écran.
        final suspendueLe = base.metaInt('publication_suspendue_le');
        if (suspendueLe > 0) {
          if (((tableau as Map)['genere_le'] as int) <= suspendueLe) break;
          base.poserMeta('publication_suspendue_le', 0);
        }
        final actuel = base.meta('tableau_direction') ?? '';
        if (actuel.isNotEmpty) {
          final avant = (jsonDecode(actuel) as Map).cast<String, Object?>();
          if ((avant['genere_le'] as int) > ((tableau as Map)['genere_le'] as int)) break;
          base.poserMeta('tableau_direction_avant', actuel);
        }
        base.poserMeta('tableau_direction', enJson(tableau));
        base.poserMeta('tableau_direction_recu_le', maintenantMs());
      case 'mon_service':
        // « Mon service » (23/11/2026) : la vue des seuls patients du service du soignant, établie par la mère. RE-VÉRIFIÉE ici (schéma fermé) : un message non conforme n'est jamais rangé. Un message
        // plus ancien que celui que le téléphone détient est ignoré ; un message antérieur à la notice « publication suspendue » ne revient pas à l'écran.
        final vue = p['vue'];
        if (mobValiderMonService(vue).isNotEmpty) {
          alertes.add({'type': 'mon_service_non_conforme'});
          break;
        }
        final suspendueService = base.metaInt('publication_suspendue_le');
        if (suspendueService > 0) {
          if (((vue as Map)['genere_le'] as int) <= suspendueService) break;
          base.poserMeta('publication_suspendue_le', 0);
        }
        final actuelleVue = base.meta('mon_service') ?? '';
        if (actuelleVue.isNotEmpty && ((jsonDecode(actuelleVue) as Map)['genere_le'] as int) > ((vue as Map)['genere_le'] as int)) break;
        base.poserMeta('mon_service', enJson(vue));
        base.poserMeta('mon_service_recu_le', maintenantMs());
      case 'publication_suspendue':
        // La clinique a coupé la publication (23/11/2026) : le téléphone retire ce qu'il détenait (instantané, ventilations, éléments à valider) et le dit à l'écran. La reprise est le prochain tableau.
        final le = p['genere_le'];
        if (le is! int || le <= 0) {
          alertes.add({'type': 'publication_suspendue_non_conforme'});
          break;
        }
        base.poserMeta('publication_suspendue_le', le);
        for (final k in ['tableau_direction', 'tableau_direction_avant', 'mon_service']) {
          base.poserMeta(k, '');
        }
        base.poserMeta('tableau_direction_recu_le', maintenantMs());
        base.poserMeta('mon_service_recu_le', maintenantMs());
      case 'cle':
        // ROTATION DE LA CLÉ du téléphone (« Tourner la clé » à la mère, 24/11/2026) : la clé neuve, reçue chiffrée sous l'ancienne, chiffre tout ce qui suit ; l'ancienne reste lisible
        // pour les enveloppes déjà en route. Le téléphone suit SEUL : rien à faire pour la personne (l'écran le dit, sans alarme).
        base.poserMeta('cle_prec', base.meta('cle') ?? '');
        base.poserMeta('cle', '${p['cle']}');
        base.poserMeta('cle_tournee_le', maintenantMs());
      case 'a_reappairer':
        // « Changer de relais » à la mère (24/11/2026) : la mère l'annonce dans la boîte de l'ANCIEN relais avant de partir ; le téléphone le dit (message dédié) et garde l'adresse
        // du nouveau relais pour la saisie du nouveau code. Rien n'est effacé.
        base.poserMeta('a_reappairer', 1);
        base.poserMeta('nouveau_relais', '${p['adresse'] ?? ''}');
      case 'accuse':
        if (p['erreur'] == 'epoch_inconnue') {
          revoque();
          base.poserMeta('suspendu', 0);
          suspendu = false;
          base.poserMeta('epoch', p['epoch_mere']);
          return;
        }
        for (final r in (p['resultats'] as List)) {
          final res = (r as Map);
          base.exec('UPDATE file SET etat=?, resultat=? WHERE id=?', [res['statut'], enJson(res), res['id']]);
        }
        base.exec('UPDATE envois SET depose=2 WHERE depose=1');
    }
  }

  Future<void>? _cycleEnCours;

  /// Un tour de synchronisation. Jamais deux à la fois : le bouton « Synchroniser maintenant » du téléphone et la boucle rejoignent le même tour (un rang n'est alloué qu'une fois).
  Future<void> cycle() => _cycleEnCours ??= _cycleReel().whenComplete(() => _cycleEnCours = null);

  Future<void> _cycleReel() async {
    if (suspendu || (base.meta('jeton') ?? '').isEmpty) return;
    try {
      purgerLotExpire();
      // 1. ma boîte
      final compteur = await rel('GET', '/compteur');
      final maxN = compteur['max_n'] as int;
      // Le relais dit, sans rien d'autre, si la MÈRE ne donne plus signe au-delà de SON seuil réglé (24/11/2026) : message dédié « mère coupée ».
      final mereSilencieuse = compteur['mere_silencieuse'] == true;
      var dernier = base.metaInt('curseur_n');
      while (maxN > dernier) {
        final envs = (await rel('GET', '/releve?dir=vers_mobile&appareil=$uuid&depuis_n=$dernier&limite=50'))['env'] as List;
        if (envs.isEmpty) break;
        for (final e in envs) {
          final enveloppe = e as Map;
          final n = enveloppe['n'] as int;
          if (n != dernier + 1) {
            alertes.add({'type': 'trou', 'attendu': dernier + 1, 'recu': n});
            derniereErreur = 'trou';
            return;
          }
          Map<String, Object?>? p;
          for (final c in _cles()) {
            try {
              p = await c.dechiffrer(enveloppe);
              break;
            } catch (_) {/* clé suivante */}
          }
          if (p == null) {
            // Aucune des clés du téléphone n'ouvre l'enveloppe : clé changée sans qu'il la reçoive, ou message altéré. Message dédié, le téléphone s'arrête sur ce rang.
            alertes.add({'type': 'authentification', 'n': n});
            derniereErreur = 'cle_tournee';
            return;
          }
          final charge = p;
          base.tx(() {
            recevoir(charge);
            base.poserMeta('curseur_n', n);
          });
          dernier = n;
        }
      }
      // 2. envoyer : un rang n'est alloué qu'UNE fois et persisté avant le dépôt ; il se redépose à l'identique
      if (base.select('SELECT 1 FROM envois WHERE depose=0').isEmpty) {
        final lot = base.select("SELECT id,op FROM file WHERE etat='en_attente' ORDER BY ordre LIMIT 100").toList();
        if (lot.isNotEmpty) {
          final n = base.metaInt('sortie_n') + 1;
          base.poserMeta('sortie_n', n);
          final ops = lot.map((r) => jsonDecode(r['op'] as String)).toList();
          final env = await _env.chiffrer({'type': 'push', 'epoch': base.metaInt('epoch', 1), 'ops': ops}, id: '$uuid-$n', appareil: uuid, dir: 'vers_mere', n: n);
          base.exec('INSERT INTO envois(n,enveloppe,ops) VALUES(?,?,?)', [n, enJson(env), enJson(lot.map((r) => r['id']).toList())]);
        }
      }
      for (final e in base.select('SELECT * FROM envois WHERE depose=0 ORDER BY n').toList()) {
        await rel('POST', '/depot', {'enveloppe': jsonDecode(e['enveloppe'] as String)});
        base.exec('UPDATE envois SET depose=1 WHERE n=?', [e['n']]);
        for (final id in (jsonDecode(e['ops'] as String) as List)) {
          base.exec("UPDATE file SET etat='envoyee' WHERE id=? AND etat='en_attente'", [id]);
        }
      }
      horsLigne = false;
      tentatives = 0;
      // Le relais répond : restent deux cas DÉDIÉS (24/11/2026) que l'écran dit avec leur geste : la mère annonce un changement de relais, ou elle ne donne plus signe.
      derniereErreur = base.meta('a_reappairer') == '1' ? 'a_reappairer' : (mereSilencieuse ? 'mere_silencieuse' : null);
      base.poserMeta('sync_ok_le', maintenantMs());
    } on _Suspendu {
      return;
    } catch (e) {
      horsLigne = true;
      tentatives++;
      // Le relais ne répond pas (réseau du téléphone, relais en panne) : `relais_injoignable`, distinct d'un refus nommé du relais.
      derniereErreur = e is _ErrRelais ? (e.code ?? 'http_${e.statut}') : 'relais_injoignable';
    }
  }

  Future<void> boucle() async {
    for (;;) {
      await cycle();
      await Future<void>.delayed(Duration(milliseconds: min(cfg.intervalleMs * (1 << min(tentatives, 3)), 1000)));
    }
  }

  // --- commande ---------------------------------------------------------------------------------------------------
  Future<(int, Object?)> commande(String cle, Map<String, Object?> b, Map<String, String> q) async {
    switch (cle) {
      case 'POST /appairer':
        // E1600 : le profil et la fonction ne sont PAS déclarés ici, ils arrivent par la bienvenue de la mère (ils viennent du code qu'elle a émis).
        // L'adresse du relais peut être saisie sur le téléphone (essai en réseau local : `http://10.0.2.2:8100`) ; sinon celle de la construction.
        final saisie = normaliserAdresseRelais('${b['relais'] ?? ''}');
        final adresse = saisie.isNotEmpty ? saisie : adresseRelais;
        if (!adresseRelaisValide(adresse)) {
          return (422, {'code': 'adresse_relais_invalide', 'motif': 'L’adresse du relais « $adresse » n’est pas valide.', 'geste': 'Saisir l’adresse du relais, par exemple https://relais.exemple.bj ou http://192.168.1.10:8100'});
        }
        base.poserMeta('cle', b['cle']);
        final Map<String, Object?> j;
        final int statut;
        try {
          final req = await _http.postUrl(Uri.parse('$adresse/appairage')).timeout(_delaiRelais);
          req.headers.contentType = ContentType.json;
          req.add(utf8.encode(enJson({'code': b['code'], 'uuid': uuid})));
          final rep = await req.close().timeout(_delaiRelais);
          final texte = await utf8.decoder.bind(rep).join().timeout(_delaiRelais);
          statut = rep.statusCode;
          try {
            j = texte.trim().startsWith('{') ? (jsonDecode(texte) as Map).cast<String, Object?>() : <String, Object?>{};
          } catch (_) {
            return (502, {'code': 'relais_reponse_invalide', 'motif': 'Le relais à $adresse a répondu autre chose qu’un relais SIGH.', 'geste': 'Vérifier l’adresse du relais'});
          }
        } catch (_) {
          return (503, {'code': 'relais_injoignable', 'motif': 'Le relais à $adresse ne répond pas.', 'geste': 'Vérifier l’adresse du relais et la connexion Internet du téléphone'});
        }
        if (statut >= 400) return (statut, j.isEmpty ? {'code': 'relais_reponse_invalide', 'motif': 'Le relais à $adresse a répondu une erreur $statut sans la nommer.', 'geste': 'Vérifier l’adresse du relais'} : j);
        base.poserMeta('relais', adresse);
        base.poserMeta('jeton', j['jeton']);
        base.poserMeta('epoch', 1);
        base.poserMeta('suspendu', 0);
        suspendu = false;
        base.poserMeta('sortie_n', 1);
        base.poserMeta('premiere_connexion_signalee', 0);
        final env = await _env.chiffrer({'type': 'hello', 'code': b['code'], 'plateforme': 'banc'}, id: '$uuid-1', appareil: uuid, dir: 'vers_mere', n: 1);
        base.exec('INSERT INTO envois(n,enveloppe,ops) VALUES(?,?,?)', [1, enJson(env), '[]']);
        return (200, {'uuid': uuid});
      case 'POST /premiere-connexion':
        // La PREMIÈRE CONNEXION de l'utilisateur attribué (code d'appairage consommé, mot de passe local défini) : un message chiffré à la mère, qui la date et la notifie. Il ne porte
        // AUCUN secret (ni le code, ni le mot de passe, ni son empreinte) : sa date seule. Envoyé une fois.
        if ((base.meta('utilisateur') ?? '').isEmpty) return (409, {'code': 'telephone_non_attribue', 'motif': 'Ce téléphone n’est attribué à aucun utilisateur.', 'geste': 'Utiliser le code PIN'});
        if (base.meta('premiere_connexion_signalee') == '1') return (200, {'deja': true});
        final np = base.metaInt('sortie_n') + 1;
        base.poserMeta('sortie_n', np);
        final envp = await _env.chiffrer({'type': 'premiere_connexion', 'le': maintenantMs()}, id: '$uuid-$np', appareil: uuid, dir: 'vers_mere', n: np);
        base.exec('INSERT INTO envois(n,enveloppe,ops) VALUES(?,?,?)', [np, enJson(envp), '[]']);
        base.poserMeta('premiere_connexion_signalee', 1);
        return (200, {'ok': true});
      case 'GET /secret':
        return (200, {'jeton': base.meta('jeton')});
      case 'POST /synchroniser':
        // « Synchroniser maintenant » (23/11/2026) : un tour, tout de suite (ou celui qui est déjà en cours). Le résultat se lit dans l'état : date de la dernière réussite, erreur nommée.
        await cycle();
        return (200, {'hors_ligne': horsLigne, 'derniere_erreur': derniereErreur, 'derniere_sync_le': base.metaInt('sync_ok_le') == 0 ? null : base.metaInt('sync_ok_le')});
      case 'POST /reappairer':
        return reappairer(b);
      case 'POST /ecrire':
        // Famille R : la configuration (droits, activités fermées, référentiels) est RÉGLÉE SUR LA MÈRE. Le téléphone la reçoit, il ne l'écrit pas : refus nommé,
        // rien n'est mis en file (la mère le refuserait aussi, `droit_refuse`).
        if (collectionsReglees.contains('${b['collection']}')) {
          return (403, {'code': 'regle_sur_la_mere', 'motif': 'Cette donnée est réglée sur la mère de la clinique : un téléphone la reçoit, il ne l’écrit pas.', 'geste': 'Demander la modification à l’administrateur, à la console de la mère'});
        }
        return (200, ecrire(b));
      case 'GET /vue':
        return (200, vue(q['collection'] ?? '', q['id'] ?? '').json());
      case 'GET /liste':
        return (200, liste(q['collection'] ?? ''));
      case 'GET /tableau':
        // Le tableau de bord de la Direction : ce que la mère a diffusé (jamais recalculé ici), l'instantané précédent et l'heure de réception. `null` : rien reçu.
        final t = base.meta('tableau_direction') ?? '', a = base.meta('tableau_direction_avant') ?? '';
        return (200, {
          'tableau': t.isEmpty ? null : jsonDecode(t),
          'avant': a.isEmpty ? null : jsonDecode(a),
          'recu_le': base.metaInt('tableau_direction_recu_le'),
          'suspendue_le': base.metaInt('publication_suspendue_le') == 0 ? null : base.metaInt('publication_suspendue_le'),
        });
      case 'GET /mon-service':
        // « Mon service » : ce que la mère a diffusé (jamais recalculé ici) et l'heure de réception. `null` : rien reçu.
        final v = base.meta('mon_service') ?? '';
        return (200, {
          'vue': v.isEmpty ? null : jsonDecode(v),
          'recu_le': base.metaInt('mon_service_recu_le'),
          'suspendue_le': base.metaInt('publication_suspendue_le') == 0 ? null : base.metaInt('publication_suspendue_le'),
        });
      case 'GET /etat':
        return (200, {
          'hors_ligne': horsLigne, 'tentatives': tentatives, 'suspendu': suspendu, 'exports': exports, 'alertes': alertes,
          'uuid': uuid, 'bienvenu': base.meta('bienvenu') == '1', 'profil': (base.meta('profil') ?? '').isEmpty ? null : base.meta('profil'), 'fonction': (base.meta('fonction') ?? '').isEmpty ? null : base.meta('fonction'), 'service': (base.meta('service') ?? '').isEmpty ? null : base.meta('service'), 'epoch': base.metaInt('epoch', 1), 'curseur_n': base.metaInt('curseur_n'),
          'utilisateur': (base.meta('utilisateur') ?? '').isEmpty ? null : jsonDecode(base.meta('utilisateur')!),
          'lot_expire': base.metaInt('lot_expire'), 'droits_maj_le': base.metaInt('droits_maj_le'),
          'derniere_sync_le': base.metaInt('sync_ok_le') == 0 ? null : base.metaInt('sync_ok_le'), 'derniere_erreur': derniereErreur, 'protocole': versionProtocole,
          'suspendue_le': base.metaInt('publication_suspendue_le') == 0 ? null : base.metaInt('publication_suspendue_le'),
          // 24/11/2026 : l'annonce d'un changement de relais (et la nouvelle adresse, pour la saisie du nouveau code) et la date de la dernière rotation de clé suivie.
          'a_reappairer': base.meta('a_reappairer') == '1', 'nouveau_relais': (base.meta('nouveau_relais') ?? '').isEmpty ? null : base.meta('nouveau_relais'),
          'cle_tournee_le': base.metaInt('cle_tournee_le') == 0 ? null : base.metaInt('cle_tournee_le'),
          'en_attente': base.select("SELECT COUNT(*) AS n FROM file WHERE etat IN ('en_attente','envoyee')").first['n'],
          'a_traiter': base.select("SELECT resultat FROM file WHERE etat='refusee'").map((r) => jsonDecode(r['resultat'] as String)).toList(),
          'resultats': base.select('SELECT id,etat,resultat FROM file ORDER BY ordre').map((r) => {
                'id': r['id'], 'etat': r['etat'], ...(r['resultat'] == null ? {} : (jsonDecode(r['resultat'] as String) as Map).cast<String, Object?>()),
              }).toList(),
          'plage': {'prochain': base.metaInt('plage_prochain'), 'fin': base.metaInt('plage_fin', -1), 'annee': base.metaInt('plage_annee')},
          if (lotPurgeLe != null) 'lot_purge_le': lotPurgeLe,
        });
    }
    return (404, {'code': 'commande_inconnue'});
  }

  /// Les réglages de session que le RÉAPPAIRAGE remplace (identité de l'appareil comprise) : sauvegardés avant, rendus si le nouveau code est refusé.
  static const List<String> _metaSession = [
    'uuid', 'cle', 'jeton', 'epoch', 'suspendu', 'sortie_n', 'curseur_n', 'profil', 'fonction', 'service', 'utilisateur', 'premiere_connexion_signalee', 'bienvenu', 'plage_prochain', 'plage_fin', 'plage_annee', 'droits_maj_le', 'lot_expire',
    'mon_service', 'mon_service_recu_le', 'tableau_direction', 'tableau_direction_avant', 'tableau_direction_recu_le', 'publication_suspendue_le', 'sync_ok_le',
    // 24/11/2026 : la clé précédente (rotation) et l'annonce d'un changement de relais appartiennent à la session : un réappairage réussi les efface.
    'cle_prec', 'cle_tournee_le', 'a_reappairer', 'nouveau_relais',
  ];

  /// RÉAPPAIRAGE (Direction, 23/11/2026) : un téléphone déjà appairé sans service reprend un NOUVEAU code qui nomme son service. Le relais refuse qu'un appareil déjà appairé reprenne un code (il faut un
  /// nouvel appareil) : le téléphone prend donc une NOUVELLE identité, garde ses saisies non envoyées (elles repartent sous la nouvelle identité, rejouables) et abandonne l'ancienne session. Si le nouveau
  /// code est refusé, RIEN ne change : l'ancienne session est rendue telle quelle (jamais un téléphone laissé sans appairage par une faute de frappe).
  Future<(int, Object?)> reappairer(Map<String, Object?> b) async {
    final avant = {for (final k in _metaSession) k: base.meta(k)};
    final enveloppes = base.select('SELECT n, enveloppe, depose, ops FROM envois').map((r) => {...r}).toList();
    void rendre() {
      for (final e in avant.entries) {
        if (e.value == null) {
          base.exec('DELETE FROM meta WHERE k=?', [e.key]);
        } else {
          base.poserMeta(e.key, e.value);
        }
      }
      base.exec('DELETE FROM envois');
      for (final r in enveloppes) {
        base.exec('INSERT INTO envois(n,enveloppe,depose,ops) VALUES(?,?,?,?)', [r['n'], r['enveloppe'], r['depose'], r['ops']]);
      }
      suspendu = base.meta('suspendu') == '1';
    }

    for (final k in _metaSession) {
      base.exec('DELETE FROM meta WHERE k=?', [k]);
    }
    base.exec('DELETE FROM envois');
    base.poserMeta('uuid', uuid7());
    try {
      final r = await commande('POST /appairer', b, const {});
      if (r.$1 >= 400) {
        rendre();
        return r;
      }
      // La session précédente est abandonnée : les envois déjà partis sous l'ancienne identité mais pas acquittés repartent sous la nouvelle.
      base.exec("UPDATE file SET etat='en_attente' WHERE etat='envoyee'");
      for (final k in const ['mon_service', 'tableau_direction', 'tableau_direction_avant']) {
        base.exec('DELETE FROM meta WHERE k=?', [k]);
      }
      derniereErreur = null;
      horsLigne = false;
      tentatives = 0;
      return r;
    } catch (_) {
      rendre();
      rethrow;
    }
  }

  Future<void> demarrer() async {
    _serveur = await HttpServer.bind(InternetAddress.loopbackIPv4, cfg.port);
    unawaited(boucle());
    // ROBUSTESSE (10/12/2026) : le corps se lit DANS le `try` : un client qui coupe pendant l'envoi reçoit un refus nommé, le processus continue.
    _serveur!.listen((req) async {
      int st;
      Object? out;
      try {
        final b = await corpsJson(req);
        (st, out) = await commande('${req.method} ${req.uri.path}', b, req.uri.queryParameters);
      } on Err catch (e) {
        st = e.statut;
        out = e.corps;
      } catch (e) {
        st = 500;
        out = {'code': e is _ErrRelais ? e.code : 'erreur', 'motif': '$e'};
      }
      try {
        await repondre(req, st, out);
      } catch (_) {/* le client est parti */}
    });
    annoncerPret(_serveur!.port);
  }
}
