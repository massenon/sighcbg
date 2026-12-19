// LES POSTES FILEULS PAR LE RELAIS (ADR-0010, décision de la Direction du 24/11/2026). Chaîne RÉELLE : une vraie mère (ce paquet, base sur disque), le VRAI relais Laravel
// (`php -S`, SQLite jetable), de vrais fileuls. Un mandataire HTTP s'intercale devant la mère (réseau local, qu'on coupe) et devant le relais (qu'on coupe ou qu'on RALENTIT).
// Ignoré, avec sa raison, quand PHP ou `apps/web/vendor` manquent.
@Timeout(Duration(minutes: 8))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart' show cheminFileulLesDeux, cheminFileulLocal, cheminFileulRelais, docSha256;
import 'package:sigh_sync/src/fichiers.dart' show ClientFichiers, tailleBloc;
import 'package:sigh_sync/src/fileul.dart';
import 'package:sigh_sync/src/mere.dart';
import 'package:test/test.dart';

import 'appairage_e2e_relais_test.dart' show RelaisPhp, appeler, secretMere;

/// Un mandataire HTTP qu'on peut COUPER (la connexion est fermée net, comme un câble débranché) ou RALENTIR (chaque requête attend [delaiMs] avant de partir).
class Mandataire {
  Mandataire._(this._serveur, this.cible);
  final HttpServer _serveur;
  final String cible;
  bool coupe = false;
  int delaiMs = 0;
  int requetes = 0;
  final HttpClient _c = HttpClient();
  String get url => 'http://127.0.0.1:${_serveur.port}';

  static Future<Mandataire> lancer(String cible) async {
    final s = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final m = Mandataire._(s, cible);
    s.listen(m._servir);
    return m;
  }

  Future<void> _servir(HttpRequest req) async {
    requetes++;
    if (coupe) {
      try {
        (await req.response.detachSocket()).destroy();
      } catch (_) {}
      return;
    }
    if (delaiMs > 0) await Future<void>.delayed(Duration(milliseconds: delaiMs));
    try {
      final corps = await req.fold<List<int>>(<int>[], (a, b) => a..addAll(b));
      final r = await _c.openUrl(req.method, Uri.parse('$cible${req.uri}'));
      for (final h in ['content-type', 'authorization', 'x-mere', 'x-signature', 'x-sigh-schema', 'x-admin']) {
        final v = req.headers.value(h);
        if (v != null) r.headers.set(h, v);
      }
      r.add(corps);
      final rep = await r.close();
      req.response.statusCode = rep.statusCode;
      req.response.headers.contentType = ContentType.json;
      await req.response.addStream(rep);
      await req.response.close();
    } catch (_) {
      try {
        (await req.response.detachSocket()).destroy();
      } catch (_) {}
    }
  }

  Future<void> arreter() async {
    await _serveur.close(force: true);
    _c.close(force: true);
  }
}

void main() {
  final raison = RelaisPhp.indisponible();
  RelaisPhp? relais;
  late Mandataire versRelais;
  late Mandataire versMere;
  late Mere mere;
  late Directory dossier;
  late String dbMere;
  final cle = base64.encode(List.filled(32, 7));
  final cleHex = '07' * 32; // la même clé de clinique, telle que le poste la détient (scans)

  Future<Mere> lancerMere() async {
    final m = await Mere.creer(ConfigMere(
        port: 0, dbChemin: dbMere, admin: 'adm-essai', relais: versRelais.url, secretRelais: secretMere, cleBase64: cle,
        // Tout dans le dossier de L'ESSAI (scans et leurs copies), jamais un dossier relatif partagé avec un autre essai.
        dossierFichiers: '${dossier.path}${Platform.pathSeparator}scans', dossierSauvegardes: '${dossier.path}${Platform.pathSeparator}sauvegardes'));
    await m.demarrer();
    return m;
  }

  Future<Map<String, Object?>> chez(String methode, String chemin, [Object? corps]) =>
      appeler(methode, 'http://127.0.0.1:${mere.portEcoute}$chemin', entetes: {'x-admin': 'adm-essai'}, corps: corps);

  /// Attend une CONDITION (jamais une pause fixe), en faisant tourner les fileuls donnés ; échoue avec [raison] au-delà du délai.
  Future<void> attendre(bool Function() ok, List<Fileul> postes, String pourquoi, {int secondes = 90}) async {
    final fin = DateTime.now().add(Duration(seconds: secondes));
    while (!ok()) {
      if (DateTime.now().isAfter(fin)) fail('délai dépassé : $pourquoi');
      for (final f in postes) {
        await f.cycle();
      }
      await Future<void>.delayed(const Duration(milliseconds: 120));
    }
  }

  Future<Fileul> appairerPoste(String etiquette, {String? chemin = cheminFileulRelais, int sondageMereMs = 60000, String cleClinique = ''}) async {
    final code = await chez('POST', '/admin/code', {'etiquette': etiquette, 'role': 'fileul', 'profil': 'caissier'});
    expect(code['statut'], 200, reason: '$code');
    final f = Fileul(ConfigFileul(port: 0, mere: versMere.url, dbChemin: ':memory:', nom: etiquette, chemin: chemin, sondageMereMs: sondageMereMs, cleClinique: cleClinique));
    final (st, j) = await f.commande('POST /appairer', {'code': code['code']}, const {});
    expect(st, 200, reason: '$j');
    expect(f.relie, isTrue, reason: 'le poste se relie au relais dans la foulée de l’appairage (erreur : ${f.etat.relaisErreur})');
    return f;
  }

  // AUCUN ÉTAT PARTAGÉ ENTRE ESSAIS (24/11/2026) : chaque essai a SON relais (base, caches et port à lui), sa mère, ses mandataires et son dossier temporaire.
  setUp(() async {
    if (raison != null) return;
    relais = await RelaisPhp.lancer();
    dossier = Directory.systemTemp.createTempSync('fileul-relais-');
    dbMere = '${dossier.path}${Platform.pathSeparator}mere.db';
    versRelais = await Mandataire.lancer(relais!.url);
    // Le mandataire du réseau local vise la mère ; la mère est lancée ensuite, le mandataire apprend son port.
    mere = await lancerMere();
    versMere = await Mandataire.lancer('http://127.0.0.1:${mere.portEcoute}');
  });
  tearDown(() async {
    if (raison != null) return;
    await mere.arreter();
    await versMere.arreter();
    await versRelais.arreter();
    await relais?.arreter();
    try {
      dossier.deleteSync(recursive: true);
    } catch (_) {/* fichier tenu par Windows */}
  });

  group('relais réel', skip: raison, () {
    test('TRANSPORT : appairé en local, puis réseau local COUPÉ, le fileul télécharge la configuration PAR TRANCHES par le relais, remonte sa saisie, reçoit son accusé et une plage', () async {
      // Plus d'opérations qu'une tranche (300 par défaut) : le premier téléchargement part en plusieurs enveloppes, compressées.
      await mere.journaliser({'id': 'cfg-u', 'collection': 'utilisateurs', 'fiche': 'USR002', 'type': 'creer', 'hlc': 1}, {'nomComplet': 'Awa Caisse', 'role': 'caissier', 'statut': 'actif'}, 'mere');
      for (var i = 0; i < 650; i++) {
        await mere.journaliser({'id': 'cfg-$i', 'collection': 'specialites', 'fiche': 'S$i', 'type': 'creer', 'hlc': 1}, {'nom': 'Spécialité $i'}, 'mere');
      }
      final seqMax = await mere.seqMax();
      final f = await appairerPoste('Caisse relais');
      versMere.coupe = true; // plus de réseau local : seul le relais reste
      await attendre(() => f.base.metaInt('curseur') >= seqMax, [f], 'le fileul doit atteindre le seq de la mère ($seqMax) par le relais (curseur=${f.base.metaInt('curseur')}, erreur=${f.etat.derniereErreur}, alertes=${mere.pont.alertes})');
      expect(f.etat.chemin, cheminFileulRelais);
      final recus = {for (final r in f.base.select('SELECT collection FROM confirme')) r['collection']};
      // Depuis le 24/11/2026 (utilisateur attribué) les COMPTES ne voyagent plus par le flux d'opérations : ils arrivent dans l'instantané de comptes filtré pour le poste (`poste.comptes`).
      expect(recus, contains('specialites'));
      expect(recus, isNot(contains('utilisateurs')));
      expect(f.base.select("SELECT COUNT(*) AS n FROM confirme WHERE collection='specialites'").first['n'], 650);
      expect(f.base.metaInt('relais_recu_n'), greaterThan(2), reason: 'plusieurs tranches');
      // OPACITÉ : le relais ne détient que du chiffré ; ni le nom d'un compte ni une collection ne s'y lisent, même décodés du base64.
      final tout = await appeler('GET', '${relais!.url}/banc/tout');
      if (tout['statut'] == 200) {
        for (final l in (tout['lignes'] as List)) {
          final ct = utf8.decode(base64.decode('${(l as Map)['ct']}'), allowMalformed: true);
          expect(ct.contains('Awa') || ct.contains('specialites') || ct.contains('utilisateurs'), isFalse, reason: 'aucun clair au relais');
        }
      }
      // SAISIE remontée par le relais, accusée.
      final w = f.ecrire({'type': 'creer', 'collection': 'patients', 'fiche': 'p-relais-1', 'champs': {'nom': 'PATIENT RELAIS', 'dateCreation': '2026-11-24'}});
      String etatOp() => '${f.base.select('SELECT etat FROM file WHERE id=?', [w['id']]).first['etat']}';
      await attendre(() => etatOp() == 'acceptee', [f], 'la saisie doit être acceptée par la mère via le relais (etat=${etatOp()}, alertes=${mere.pont.alertes})');
      expect(await mere.lire('patients', 'p-relais-1'), isNotNull, reason: 'la mère a appliqué la saisie');
      // PLAGE de numéros par le relais.
      final (stP, plage) = await f.commande('POST /plage', {'nom': 'patients', 'taille': 10}, const {});
      expect(stP, 200, reason: '$plage');
      expect((plage as Map)['debut'], isA<int>());
      expect(f.base.select("SELECT fin FROM plage WHERE nom='patients'"), isNotEmpty);
    });

    test('LES DEUX CHEMINS : une saisie partie par le relais ET par le réseau local n’est appliquée qu’UNE fois ; la mère ne republie pas au relais ce que le poste a tiré en local', () async {
      final f = await appairerPoste('Accueil deux chemins', chemin: cheminFileulLesDeux);
      await attendre(() => f.etat.chemin != null && f.base.metaInt('relais_recu_n') >= 0 && f.etat.derniereErreur == null, [f], 'premier tour');
      final w = f.ecrire({'type': 'creer', 'collection': 'patients', 'fiche': 'p-double', 'champs': {'nom': 'DOUBLE', 'dateCreation': '2026-11-24'}});
      // Le dépôt part par le relais d'abord (tour relais seul), puis le même poste pousse en local.
      await f.cycleRelais();
      await f.echangerMaintenant(pousser: true);
      await attendre(() => f.base.select('SELECT 1 FROM relais_ops').isEmpty, [f], 'l’accusé du relais revient aussi');
      final lignes = await mere.base.select("SELECT COUNT(*) AS n FROM operations WHERE id=?", [w['id']]);
      expect(lignes.first['n'], 1, reason: 'une seule application, quel que soit le nombre de chemins');
      expect('${f.base.select('SELECT etat FROM file WHERE id=?', [w['id']]).first['etat']}', 'acceptee');
    });

    test('BASCULE (défaut `les_deux`, décision du 24/11/2026) : réseau local d’abord ; réseau local coupé, le relais prend le relais ; rétabli, retour au local, même au milieu d’un échange ; zéro perte, zéro doublon ; la mère dit le chemin', () async {
      final f = await appairerPoste('Accueil bascule', chemin: null); // aucune surcharge : le réglage de la clinique, défaut `les_deux`
      expect(f.chemin, cheminFileulLesDeux);
      String etatOp(Map<String, Object?> w) => '${f.base.select('SELECT etat FROM file WHERE id=?', [w['id']]).first['etat']}';
      Map<String, Object?> saisie(String fiche) => f.ecrire({'type': 'creer', 'collection': 'patients', 'fiche': fiche, 'champs': {'nom': fiche.toUpperCase(), 'dateCreation': '2026-11-24'}});
      final w1 = saisie('p-b1');
      await attendre(() => etatOp(w1) == 'acceptee' && f.etat.chemin == cheminFileulLocal, [f], 'réseau local d’abord (chemin=${f.etat.chemin})');
      expect((await chez('GET', '/admin/etat'))['chemins'], containsPair(f.uuid, 'local'));
      versMere.coupe = true;
      final w2 = saisie('p-b2');
      await attendre(() => etatOp(w2) == 'acceptee' && f.etat.chemin == cheminFileulRelais, [f], 'le relais en secours (chemin=${f.etat.chemin}, erreur=${f.etat.derniereErreur})');
      expect(f.etat.horsLigne, isFalse, reason: 'le relais porte le poste : il n’est pas hors ligne');
      expect((await chez('GET', '/admin/etat'))['chemins'], containsPair(f.uuid, 'relais'));
      // Une saisie déposée au relais, pas encore accusée ; le réseau local revient AU MILIEU de l'échange.
      final w3 = saisie('p-b3');
      await f.cycleRelais();
      versMere.coupe = false;
      await attendre(() => etatOp(w3) == 'acceptee' && f.etat.chemin == cheminFileulLocal, [f], 'retour au réseau local sans intervention (chemin=${f.etat.chemin})');
      final w4 = saisie('p-b4');
      await attendre(() => etatOp(w4) == 'acceptee' && f.base.select('SELECT 1 FROM relais_ops').isEmpty, [f], 'dernière saisie par le réseau local');
      for (final w in [w1, w2, w3, w4]) {
        final n = (await mere.base.select('SELECT COUNT(*) AS n FROM operations WHERE id=?', [w['id']])).first['n'];
        expect(n, 1, reason: 'une seule application de ${w['id']}, quel que soit le chemin');
      }
      for (final p in ['p-b1', 'p-b2', 'p-b3', 'p-b4']) {
        expect(await mere.lire('patients', p), isNotNull, reason: 'aucune perte : $p');
      }
      expect(f.base.select("SELECT 1 FROM file WHERE etat='en_attente'"), isEmpty);
    });

    test('ROTATION de la clé d’appareil puis RÉVOCATION : la synchronisation continue sous la clé neuve ; révoqué, le poste se suspend', () async {
      final f = await appairerPoste('Labo rotation');
      versMere.coupe = true;
      await attendre(() => f.base.meta('relais_abonne') == '1' && f.base.select('SELECT 1 FROM relais_envois WHERE depose=0').isEmpty, [f], 'abonnement déposé');
      final avant = f.base.meta('relais_cle');
      final t = await chez('POST', '/admin/appareil/tourner-cle', {'uuid': f.uuid, 'par': 'admin'});
      expect(t['statut'], 200, reason: '$t');
      await attendre(() => f.base.meta('relais_cle') != avant, [f], 'la clé neuve arrive dans la boîte');
      final w = f.ecrire({'type': 'creer', 'collection': 'patients', 'fiche': 'p-rot', 'champs': {'nom': 'ROTATION', 'dateCreation': '2026-11-24'}});
      await attendre(() => '${f.base.select('SELECT etat FROM file WHERE id=?', [w['id']]).first['etat']}' == 'acceptee', [f], 'saisie acceptée sous la clé neuve (alertes=${mere.pont.alertes})');
      final r = await chez('POST', '/admin/appareil/revoquer', {'uuid': f.uuid, 'motif': 'poste volé (essai)', 'par': 'admin'});
      expect(r['statut'], 200, reason: '$r');
      await attendre(() => f.etat.suspendu, [f], 'le relais coupe l’appareil révoqué : 401 appareil_revoque, le poste se suspend');
    });

    test('DÉPLACEMENT DU RELAIS : « Changer de relais » à la mère (ancien relais toujours en ligne), le poste garde ses données, se relie seul au nouveau, redépose ce qui attendait ; aucun doublon, aucune perte', () async {
      final relaisB = await RelaisPhp.lancer();
      addTearDown(relaisB.arreter);
      final versB = await Mandataire.lancer(relaisB.url);
      addTearDown(versB.arreter);
      await mere.journaliser({'id': 'cfg-dep', 'collection': 'specialites', 'fiche': 'SD', 'type': 'creer', 'hlc': 1}, {'nom': 'Avant déplacement'}, 'mere');
      final f = await appairerPoste('Poste déplacé', sondageMereMs: 400);
      final w1 = f.ecrire({'type': 'creer', 'collection': 'patients', 'fiche': 'p-dep-1', 'champs': {'nom': 'AVANT', 'dateCreation': '2026-11-24'}});
      String etatDe(Object? id) => '${f.base.select('SELECT etat FROM file WHERE id=?', [id]).first['etat']}';
      await attendre(() => etatDe(w1['id']) == 'acceptee' && f.base.select("SELECT 1 FROM confirme WHERE id='SD'").isNotEmpty, [f], 'avant le déplacement, tout passe par le relais A');
      final ancienRelais = f.base.meta('relais');
      // Un refus nommé si le nouveau relais refuse le secret : rien ne change.
      final refus = await chez('POST', '/admin/relais/changer', {'adresse': versB.url, 'secret': 'faux-secret'});
      expect(refus['statut'], 409, reason: '$refus');
      expect((await chez('GET', '/admin/etat'))['relais_adresse'], versRelais.url);
      // Le changement : nouveau relais vide, même clé de clinique.
      final ch = await chez('POST', '/admin/relais/changer', {'adresse': versB.url, 'secret': secretMere, 'uuid': 'mere-essai'});
      expect(ch['statut'], 200, reason: '$ch');
      expect(ch['a_reappairer'], greaterThanOrEqualTo(1));
      expect((await chez('GET', '/admin/etat'))['a_reappairer'], contains(f.uuid), reason: 'la mère montre le poste « À réappairer »');
      // Une saisie faite pendant la bascule : elle part d'abord vers l'ANCIEN relais (que plus personne ne lit), puis repart par le nouveau.
      final w2 = f.ecrire({'type': 'creer', 'collection': 'patients', 'fiche': 'p-dep-2', 'champs': {'nom': 'PENDANT', 'dateCreation': '2026-11-24'}});
      await attendre(() => f.relie && f.base.meta('relais') != ancienRelais, [f], 'le poste se relie seul au nouveau relais (erreur=${f.etat.relaisErreur})');
      expect(f.base.meta('relais'), versB.url);
      await mere.journaliser({'id': 'cfg-dep2', 'collection': 'specialites', 'fiche': 'SD2', 'type': 'creer', 'hlc': 1}, {'nom': 'Après déplacement'}, 'mere');
      await attendre(() => etatDe(w2['id']) == 'acceptee' && f.base.select("SELECT 1 FROM confirme WHERE id='SD2'").isNotEmpty, [f], 'après le déplacement, la saisie et le journal passent par le relais B (alertes=${mere.pont.alertes})');
      expect(f.base.select("SELECT 1 FROM confirme WHERE id='SD'"), isNotEmpty, reason: 'les données locales du poste sont gardées');
      for (final id in [w1['id'], w2['id']]) {
        expect((await mere.base.select('SELECT COUNT(*) AS n FROM operations WHERE id=?', [id])).first['n'], 1, reason: 'aucun doublon');
      }
      expect((await chez('GET', '/admin/etat'))['a_reappairer'], isNot(contains(f.uuid)), reason: 'relié de nouveau : plus « À réappairer »');
      // La mère republie son journal chiffré au nouveau relais (la clé de clinique ne change pas).
      final fin = DateTime.now().add(const Duration(seconds: 60));
      while (true) {
        final e = await chez('GET', '/admin/etat');
        if (e['rep_seq'] == e['seq_max']) break;
        if (DateTime.now().isAfter(fin)) fail('la réplication au nouveau relais n’a pas rattrapé le journal (${e['rep_seq']} / ${e['seq_max']})');
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      // Redémarrée, la mère garde le nouveau relais.
      await mere.arreter();
      mere = await lancerMere();
      expect(mere.adresseRelais, versB.url);
    });

    test('FILEUL-RELAIS : deux fileuls par le relais seul (relais LENT), relais coupé puis revenu, mère coupée puis revenue : zéro perte, zéro doublon, convergence', () async {
      versRelais.delaiMs = 150; // un hébergement mutualisé lent
      final a = await appairerPoste('Poste A');
      final b = await appairerPoste('Poste B');
      versMere.coupe = true;
      // 1. Relais coupé : chacun travaille seul.
      versRelais.coupe = true;
      final ecrits = <String>[];
      for (var i = 0; i < 3; i++) {
        ecrits.add('${a.ecrire({'type': 'creer', 'collection': 'patients', 'fiche': 'pa-$i', 'champs': {'nom': 'A$i', 'dateCreation': '2026-11-24'}})['id']}');
        ecrits.add('${b.ecrire({'type': 'creer', 'collection': 'patients', 'fiche': 'pb-$i', 'champs': {'nom': 'B$i', 'dateCreation': '2026-11-24'}})['id']}');
      }
      await a.cycle();
      await b.cycle();
      expect(a.etat.horsLigne && b.etat.horsLigne, isTrue, reason: 'relais coupé : les postes le savent et gardent leur file');
      // 2. Relais revenu, MÈRE COUPÉE : les dépôts attendent au relais.
      versRelais.coupe = false;
      await mere.arreter();
      await attendre(() => a.base.select('SELECT 1 FROM relais_envois WHERE depose=0').isEmpty && b.base.select('SELECT 1 FROM relais_envois WHERE depose=0').isEmpty, [a, b], 'dépôts au relais, mère éteinte');
      expect(a.base.select("SELECT 1 FROM file WHERE etat='en_attente'"), isNotEmpty, reason: 'sans mère, rien n’est encore accepté');
      // 3. La mère revient (même base) : elle relève, applique, publie.
      mere = await lancerMere();
      bool converge() {
        for (final f in [a, b]) {
          for (final id in ['pa-0', 'pa-1', 'pa-2', 'pb-0', 'pb-1', 'pb-2']) {
            if (f.base.select("SELECT 1 FROM confirme WHERE collection='patients' AND id=?", [id]).isEmpty) return false;
          }
          if (f.base.select("SELECT 1 FROM file WHERE etat='en_attente'").isNotEmpty) return false;
        }
        return true;
      }

      await attendre(converge, [a, b], 'les deux postes convergent (A curseur=${a.base.metaInt('curseur')} B curseur=${b.base.metaInt('curseur')} alertes=${mere.pont.alertes})', secondes: 180);
      for (final id in ecrits) {
        final n = (await mere.base.select('SELECT COUNT(*) AS n FROM operations WHERE id=?', [id])).first['n'];
        expect(n, 1, reason: 'opération $id appliquée exactement une fois');
      }
      // Chaque essai a son propre relais (24/11/2026) : aucune alerte de trou ni d'authentification, pour aucun appareil.
      expect(mere.pont.alertes.where((x) => x['type'] == 'trou' || x['type'] == 'authentification'), isEmpty);
    });

    test('SCANS ET BAUX DE STOCK PAR LE RELAIS (limites corrigées le 24/11/2026) : réseau local coupé, un bail de stock accordé par le relais est rangé une fois (RG-03 : jamais plus que le disponible, refus nommé d’un article inconnu) ; un scan de trois blocs part par le relais, reprend après une coupure au milieu, se relit à l’identique ; au chemin `local`, refus nommé', () async {
      expect((await chez('POST', '/admin/stock', {'article': 'ART-PARA', 'qte': 40}))['statut'], 'acceptee'); // le statut de l'opération (il couvre celui de la réponse HTTP)
      final f = await appairerPoste('Pharmacie relais', chemin: null, cleClinique: cleHex); // défaut `les_deux`
      expect(f.chemin, cheminFileulLesDeux);
      versMere.coupe = true; // plus de réseau local : le relais en secours
      await attendre(() => f.base.meta('relais_abonne') == '1' && f.base.select('SELECT 1 FROM relais_envois WHERE depose=0').isEmpty, [f], 'abonnement déposé');

      // 1. BAUX DE STOCK.
      final (st1, b1) = await f.commande('POST /bail', {'article': 'ART-PARA', 'qte': 15}, const {});
      expect(st1, 200, reason: '$b1');
      expect((b1 as Map)['accorde'], 15);
      int resteLocal() => (f.base.select("SELECT reste FROM baux WHERE article='ART-PARA'").first['reste'] as num).toInt();
      expect(resteLocal(), 15, reason: 'la part accordée est rangée au poste, une fois');
      final (st2, b2) = await f.commande('POST /bail', {'article': 'ART-PARA', 'qte': 100}, const {});
      expect(st2, 200, reason: '$b2');
      expect((b2 as Map)['accorde'], 25, reason: 'RG-03 : jamais plus que le disponible de la mère (40 - 15 déjà réservés)');
      expect(resteLocal(), 40);
      final (st3, b3) = await f.commande('POST /bail', {'article': 'ART-INCONNU', 'qte': 1}, const {});
      expect(st3, 409);
      expect((b3 as Map)['code'], 'fiche_inconnue', reason: 'refus de la mère nommé, porté par le relais');
      expect(b3['motif'], isNotEmpty);
      expect(b3['geste'], isNotEmpty);
      final reserve = await mere.base.select("SELECT reste FROM baux WHERE appareil=? AND article='ART-PARA'", [f.uuid]);
      expect(reserve.first['reste'], 40, reason: 'la mère a réservé la même part : aucun double comptage');
      // Une vente sous bail, hors ligne, consomme la part locale.
      final vente = f.ecrire({'type': 'sortie', 'collection': 'stock', 'fiche': 'ART-PARA', 'champs': {'qte': 5}, 'bail': true});
      expect(vente['refus'], isNull, reason: '$vente');
      expect(resteLocal(), 35);

      // 2. SCANS : trois blocs (plus de deux fois la taille d'un bloc), coupure au milieu, reprise.
      // Un « PDF » (la mère contrôle le format par ses premiers octets) de plus de deux blocs.
      final octets = [...utf8.encode('%PDF-1.4\n'), ...List<int>.generate(2 * tailleBloc + 1000, (i) => (i * 31 + 7) % 251)];
      final sha = docSha256(octets);
      final cf = f.clientFichiers();
      var blocsEnvoyes = 0;
      String? premierRefus;
      final coupeApresUn = ClientFichiers(
          famille: cf.famille, prefixe: cf.prefixe, scelle: cf.scelle,
          appeler: (m, c, b) async {
            if (m == 'POST' && c.endsWith('/bloc')) {
              if (blocsEnvoyes >= 1) return (503, <String, Object?>{'code': 'coupure_essai', 'motif': 'coupure simulée', 'geste': 'reprendre'});
              blocsEnvoyes++;
            }
            final r = await f.appelFichiers(m, c, b);
            if (r.$1 != 200) premierRefus ??= '$m $c → ${r.$1} ${r.$2}';
            return r;
          });
      await expectLater(coupeApresUn.deposer(octets: octets, sha256: sha, nomNormalise: '2026-11-24_CBG-12-26_ordonnance_007.pdf', nomOrigine: 'scan'), throwsA(anything));
      expect(mere.stockFichiers!.blocsRecus(sha), 1, reason: 'un bloc est arrivé à la mère par le relais avant la coupure (refus : $premierRefus)');
      var blocsReprise = 0;
      final compte = ClientFichiers(
          famille: cf.famille, prefixe: cf.prefixe, scelle: cf.scelle,
          appeler: (m, c, b) async {
            if (m == 'POST' && c.endsWith('/bloc')) blocsReprise++;
            final r = await f.appelFichiers(m, c, b);
            if (r.$1 != 200) fail('reprise refusée : $m $c → ${r.$1} ${r.$2}');
            return r;
          });
      await compte.deposer(octets: octets, sha256: sha, nomNormalise: '2026-11-24_CBG-12-26_ordonnance_007.pdf', nomOrigine: 'scan');
      expect(blocsReprise, 2, reason: 'REPRISE : seuls les deux blocs manquants repartent');
      expect(mere.stockFichiers!.existe(sha), isTrue, reason: 'la mère range le scan complet');
      final (stL, lu) = await f.commande('GET /fichier/lire', const {}, {'sha': sha});
      expect(stL, 200, reason: '$lu');
      expect(base64.decode('${(lu as Map)['b64']}'), octets, reason: 'relu à l’identique par le relais (empreinte recalculée)');
      // OPACITÉ : rien du scan ni du stock ne se lit au relais, même décodé du base64.
      final tout = await appeler('GET', '${relais!.url}/banc/tout');
      if (tout['statut'] == 200) {
        for (final l in (tout['lignes'] as List)) {
          final ct = utf8.decode(base64.decode('${(l as Map)['ct']}'), allowMalformed: true);
          expect(ct.contains('ordonnance') || ct.contains('ART-PARA') || ct.contains('Paracetamol'), isFalse, reason: 'aucun clair au relais');
        }
      }

      // 3. Chemin `local` : pas de relais pour les scans, refus nommé.
      versMere.coupe = false;
      final codeG = await chez('POST', '/admin/code', {'etiquette': 'Poste local seul', 'role': 'fileul', 'profil': 'caissier'});
      final g = Fileul(ConfigFileul(port: 0, mere: versMere.url, dbChemin: ':memory:', nom: 'Poste local seul', chemin: cheminFileulLocal, cleClinique: cleHex));
      expect((await g.commande('POST /appairer', {'code': codeG['code']}, const {})).$1, 200);
      versMere.coupe = true;
      final (stG, rg) = await g.commande('GET /fichier/info', const {}, const {});
      expect(stG, 422);
      expect((rg as Map)['code'], 'mere_injoignable');
      expect(rg['geste'], isNotEmpty);
    });
  });
}
