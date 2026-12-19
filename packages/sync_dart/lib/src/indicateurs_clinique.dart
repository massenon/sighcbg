/// LA PUBLICATION DES INDICATEURS AGRÉGÉS AU RELAIS (Direction, 09/11/2026, ADR-0007).
///
/// La mère calcule, avec le calculateur PUR du domaine (`ikCalculer`), un instantané de NOMBRES (aucun nom, aucun code patient, aucun libellé libre), le SIGNE
/// avec le secret de la mère existant (HMAC-SHA256 du corps exact de la requête, en-tête `x-signature` : le secret lui-même part déjà dans `x-mere`, la
/// signature protège le corps de toute altération en route) et le dépose à `POST /mere/indicateurs-clinique`.
///
/// Trois réglages vivent EN BASE (table `meta` de la mère, avec leur défaut) et se posent aux Paramètres du poste : l'interrupteur « publier les indicateurs
/// au relais » (OUVERT par défaut depuis la décision de la Direction du 10/11/2026, FERMABLE aux Paramètres : fermé, RIEN ne part ; sans relais configuré, rien ne part non plus), l'intervalle de publication, et le nombre de jours qui
/// fait qu'un lot est « proche de la péremption ». Le dernier instantané réellement envoyé est conservé tel quel : la Direction voit CE QUI PART.
library;

import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart' as c;
import 'package:sigh_domaine/sigh_domaine.dart';

import 'commun.dart';
import 'mere.dart';

class PublicationIndicateurs {
  PublicationIndicateurs(this.mere);
  final Mere mere;

  static const cleActif = 'indicateurs_clinique:publier';
  static const cleIntervalle = 'indicateurs_clinique:intervalle_s';
  static const cleJours = 'indicateurs_clinique:jours_peremption';
  static const cleDernier = 'indicateurs_clinique:dernier';
  static const cleTentative = 'indicateurs_clinique:tentative_ms';
  static const cleErreur = 'indicateurs_clinique:erreur';

  /// Les collections lues, et rien d'autre : le calculateur n'a pas besoin du reste.
  static const collectionsLues = ['patients', 'consultations', 'visites', 'rendezvous', 'admissions', 'lits', 'factures', 'produits', 'lots', 'echeancesFiscales', 'ecritures', 'utilisateurs'];

  bool _enCours = false;

  /// HMAC-SHA256 du corps exact de la requête, en hexadécimal.
  static String signer(String secret, List<int> corps) => c.Hmac(c.sha256, utf8.encode(secret)).convert(corps).toString();

  Future<Map<String, Object?>> reglages() async => {
        'publier': await mere.base.metaInt(cleActif, ikPublierDefaut ? 1 : 0) == 1,
        'intervalle_s': await mere.base.metaInt(cleIntervalle, ikIntervalleDefautSecondes),
        'jours_peremption': await joursPeremptionEnVigueur(),
        'defauts': {'publier': ikPublierDefaut, 'intervalle_s': ikIntervalleDefautSecondes, 'jours_peremption': ikJoursPeremptionDefaut},
        'bornes': {'intervalle_min_s': ikIntervalleMinSecondes, 'intervalle_max_s': ikIntervalleMaxSecondes},
      };

  /// Pose un ou plusieurs réglages. Une valeur hors bornes est REFUSÉE en le disant : on ne la rabote pas en silence.
  Future<Map<String, Object?>> regler(Map<String, Object?> b) async {
    final iv = b['intervalle_s'];
    final jours = b['jours_peremption'];
    if (iv != null && (iv is! int || iv < ikIntervalleMinSecondes || iv > ikIntervalleMaxSecondes)) {
      throw Err(422, 'intervalle_invalide', 'L’intervalle doit être un nombre entier de secondes entre $ikIntervalleMinSecondes et $ikIntervalleMaxSecondes.');
    }
    if (jours != null && (jours is! int || jours < 1 || jours > 730)) {
      throw Err(422, 'jours_invalides', 'Le nombre de jours de péremption doit être un entier entre 1 et 730.');
    }
    if (b['publier'] != null && b['publier'] is! bool) throw Err(422, 'interrupteur_invalide', 'L’interrupteur est ouvert (vrai) ou fermé (faux).');
    await mere.verrou.executer(() async {
      if (b['publier'] != null) await mere.base.poserMeta(cleActif, b['publier'] == true ? 1 : 0);
      if (iv != null) await mere.base.poserMeta(cleIntervalle, iv);
      if (jours != null) await mere.base.poserMeta(cleJours, jours);
      // Un interrupteur qu'on ouvre fait partir un instantané au prochain tour, sans attendre l'intervalle.
      if (b['publier'] == true) await mere.base.poserMeta(cleTentative, 0);
      mere.evenementAsync('info', 'indicateurs', 'Publication des indicateurs au relais : ${b['publier'] == null ? 'réglages modifiés' : (b['publier'] == true ? 'ouverte' : 'fermée')}');
    });
    return reglages();
  }

  /// Le préavis de péremption de l'instantané : le réglage PROPRE de la publication s'il a été posé aux Paramètres, sinon le PARAMÈTRE DE CLINIQUE `stock.delaiPreavisPeremptionJours`
  /// (Q10, versionné par date, 90 semés) — la constante n'est plus qu'un repli ultime. Ainsi l'instantané publié et les écrans du poste comptent les mêmes lots.
  Future<int> joursPeremptionEnVigueur() async {
    if (await mere.base.meta(cleJours) != null) return mere.base.metaInt(cleJours, ikJoursPeremptionDefaut);
    final fiches = [
      for (final r in await mere.base.select("SELECT data FROM fiches WHERE collection='parametres' AND archive=0")) (jsonDecode(r['data'] as String) as Map).cast<String, Object?>()
    ];
    final n = DateTime.now();
    return delaiPreavisPeremptionA(fiches, '${n.year.toString().padLeft(4, '0')}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}');
  }

  /// Calcule l'instantané à partir des fiches que la mère détient. Rien n'est envoyé.
  Future<Map<String, Object?>> instantane() async => ikCalculer(await _entree());

  /// L'interrupteur « publier les indicateurs » est-il ouvert ? Il gouverne le flux EN CLAIR vers le relais ET le canal chiffré des téléphones de la Direction (23/11/2026) : coupé, plus d'instantané
  /// ni de validation n'est diffusé à un téléphone.
  Future<bool> publicationOuverte() async => await mere.base.metaInt(cleActif, ikPublierDefaut ? 1 : 0) == 1;

  /// Ce que le calculateur lit : les fiches actives reçues par la mère et les postes connus.
  Future<IkEntree> _entree() async {
    final jours = await joursPeremptionEnVigueur();
    final collections = <String, List<Map<String, Object?>>>{};
    List<IkAppareil> postes = [];
    await mere.verrou.executer(() async {
      final presentes = {for (final r in await mere.base.select('SELECT collection, COUNT(*) AS n FROM fiches GROUP BY collection')) '${r['collection']}'};
      for (final nom in collectionsLues) {
        if (!presentes.contains(nom)) continue; // jamais reçue : « non disponible », pas zéro
        collections[nom] = [
          for (final r in await mere.base.select('SELECT data FROM fiches WHERE collection=? AND archive=0', [nom])) (jsonDecode(r['data'] as String) as Map).cast<String, Object?>()
        ];
      }
      postes = [
        // Le dernier signe de vie : contact direct ou dépôt relevé au relais (un téléphone n'a que le second), le plus récent des deux.
        for (final r in await mere.base.select("SELECT uuid, dernier_contact, dernier_releve FROM appareils WHERE etat <> 'revoque' ORDER BY uuid"))
          IkAppareil(
              identifiant: '${r['uuid']}',
              dernierContactMs: [r['dernier_contact'], r['dernier_releve']].whereType<num>().fold<int>(0, (a, b) => b.toInt() > a ? b.toInt() : a))
      ];
    });
    return IkEntree(
      collections: collections,
      maintenant: DateTime.now(),
      appareils: postes,
      versionApplication: mere.cfg.versionApplication,
      joursPeremption: jours,
    );
  }

  /// Ce que la Direction voit aux Paramètres : réglages, dernier instantané réellement envoyé (contenu exact), dernière tentative et son erreur.
  Future<Map<String, Object?>> etat() async {
    final brut = await mere.base.meta(cleDernier);
    final erreur = await mere.base.meta(cleErreur);
    final tentative = await mere.base.metaInt(cleTentative);
    return {
      'reglages': await reglages(),
      'relais_configure': mere.pont.actif,
      'dernier': brut == null || brut.isEmpty ? null : jsonDecode(brut),
      'derniere_tentative_ms': tentative == 0 ? null : tentative,
      'erreur': erreur == null || erreur.isEmpty ? null : erreur,
    };
  }

  /// Publie maintenant. Interrupteur fermé ou relais non configuré : RIEN ne part, et la réponse le dit.
  Future<Map<String, Object?>> publier() async {
    if (await mere.base.metaInt(cleActif, ikPublierDefaut ? 1 : 0) != 1) return {'publie': false, 'raison': 'interrupteur_ferme'};
    if (!mere.pont.actif) return {'publie': false, 'raison': 'relais_non_configure'};
    if (_enCours) return {'publie': false, 'raison': 'deja_en_cours'};
    _enCours = true;
    try {
      final inst = await instantane();
      final defauts = ikValider(inst);
      // Garde-fou : un instantané non conforme au schéma ne part JAMAIS, même si le calculateur est fautif.
      if (defauts.isNotEmpty) {
        await mere.verrou.executer(() => mere.base.poserMeta(cleErreur, 'Instantané non conforme, rien envoyé : ${defauts.take(3).join(' ; ')}'));
        return {'publie': false, 'raison': 'instantane_non_conforme', 'defauts': defauts};
      }
      await mere.verrou.executer(() => mere.base.poserMeta(cleTentative, maintenantMs()));
      try {
        await mere.pont.rel('POST', '/mere/indicateurs-clinique', {'instantane': inst}, true);
      } catch (e) {
        await mere.verrou.executer(() => mere.base.poserMeta(cleErreur, e is Err ? '${e.code} — ${e.motif}' : 'Relais injoignable : le prochain essai suit l’intervalle.'));
        return {'publie': false, 'raison': 'echec_relais'};
      }
      await mere.verrou.executer(() async {
        await mere.base.poserMeta(cleDernier, enJson({'envoye_le': maintenantMs(), 'instantane': inst}));
        await mere.base.poserMeta(cleErreur, '');
      });
      return {'publie': true, 'envoye_le': maintenantMs()};
    } finally {
      _enCours = false;
    }
  }

  /// LE TÉLÉPHONE DE LA DIRECTION (23/11/2026) : la mère diffuse, par le canal des téléphones (enveloppe CHIFFRÉE de bout en bout, jamais en clair), le MÊME instantané d'agrégats non
  /// nominatifs que celui du relais, plus les éléments de référentiel à valider que le RÔLE du téléphone peut voir (`valReferentielsVisiblesPar`, lu dans les fiches `rbac` de la mère).
  /// Seuls les appareils de profil `direction` actifs, de fonction `direction` ou `da`, le reçoivent : le profil vient du code d'appairage, jamais du téléphone (RG-13).
  /// L'interrupteur « publier » gouverne aussi ce canal (23/11/2026, Direction) : fermé, rien ne part (voir plus bas). Même intervalle que la publication. Un message non conforme ne part jamais.
  Future<int> diffuserTableauDirection({bool forcer = false}) async {
    // Les droits de la clinique (fiches `rbac` de la mère) : relus à CHAQUE diffusion. Un rôle qui perd le geste de consultation cesse de recevoir, sans réappairage.
    var rbac = <Map<String, Object?>>[];
    var candidats = <({String uuid, String fonction})>[];
    await mere.verrou.executer(() async {
      rbac = [for (final r in await mere.base.select("SELECT data FROM fiches WHERE collection='rbac' AND archive=0")) (jsonDecode(r['data'] as String) as Map).cast<String, Object?>()];
      candidats = [
        for (final r in await mere.base.select("SELECT uuid, fonction FROM appareils WHERE role='mobile' AND etat='actif' AND profil=?", [mobProfilDirection]))
          (uuid: '${r['uuid']}', fonction: '${r['fonction'] ?? ''}')
      ];
    });
    final gestes = DroitsGestes(fiches: rbac);
    final cibles = [for (final c in candidats) if (gestes.peut(c.fonction, gesteConsulterTableauMobile)) c];
    if (cibles.isEmpty) return 0;
    // LE CANAL SUIT L'INTERRUPTEUR (23/11/2026) : publication coupée, plus aucun instantané ni validation n'est diffusé. Chaque téléphone reçoit UNE FOIS la notice « publication suspendue » (il retire alors
    // ce qu'il détenait et le dit à l'écran) ; à la réouverture le tableau repart au tour suivant. Rend le nombre de notices envoyées.
    if (!await publicationOuverte()) {
      var k = 0;
      for (final c in cibles) {
        if (await mere.base.metaInt('tableau_suspendu:${c.uuid}') == 1) continue;
        await mere.verrou.executer(() async {
          await mere.pont.publier(c.uuid, {'type': 'publication_suspendue', 'genere_le': maintenantMs()});
          await mere.base.poserMeta('tableau_suspendu:${c.uuid}', 1);
          await mere.base.poserMeta('tableau_direction:${c.uuid}', 0);
        });
        k++;
      }
      return k;
    }
    final iv = await mere.base.metaInt(cleIntervalle, ikIntervalleDefautSecondes);
    final dues = <({String uuid, String fonction})>[];
    for (final c in cibles) {
      if (forcer || maintenantMs() - await mere.base.metaInt('tableau_direction:${c.uuid}') >= iv * 1000) dues.add(c);
    }
    if (dues.isEmpty) return 0;
    final entree = await _entree();
    final inst = ikCalculer(entree);
    // Les ventilations non nominatives (ADR-0007, amendement du 23/11/2026) : petits effectifs masqués (RG13_PETIT_EFFECTIF) ; non conformes, elles ne partent pas (le reste du message part).
    var vent = ventCalculer(entree);
    final defautsVent = ventValider(vent);
    if (defautsVent.isNotEmpty) {
      await mere.verrou.executer(() => mere.base.poserMeta(cleErreur, 'Ventilations non conformes, non envoyées : ${defautsVent.take(3).join(' ; ')}'));
      vent = const {};
    }
    final defautsInst = ikValider(inst);
    if (defautsInst.isNotEmpty) {
      await mere.verrou.executer(() => mere.base.poserMeta(cleErreur, 'Tableau de la Direction non conforme, rien envoyé : ${defautsInst.take(3).join(' ; ')}'));
      return 0;
    }
    // Les collections des familles de validation et les droits : lus d'un coup, sous le verrou (aucun réseau).
    final lues = <String, List<Map<String, Object?>>>{};
    await mere.verrou.executer(() async {
      for (final nom in valCollectionsLues()) {
        lues[nom] = [for (final r in await mere.base.select('SELECT data FROM fiches WHERE collection=? AND archive=0', [nom])) (jsonDecode(r['data'] as String) as Map).cast<String, Object?>()];
      }
    });
    List<Map<String, Object?>> lire(String nom) => lues[nom] ?? const [];
    final maintenant = DateTime.now();
    var n = 0;
    for (final c in dues) {
      final comptes = valReferentielsVisiblesPar(c.fonction, lire, const {}, gestes: gestes);
      final libelles = <String, String>{};
      for (final cf in comptes.where((x) => (x.enAttente ?? 0) > 0)) {
        final f = valFamille(cf.famille);
        if (f == null) continue;
        for (final a in valArtefactsDe(f, lire)) {
          if (a.enAttente) libelles['${cf.famille}|${a.id}'] = a.libelle;
        }
      }
      final msg = mobConstruireTableauDirection(instantane: inst, comptes: comptes, libellesElements: libelles, maintenant: maintenant, ventilations: vent.isEmpty ? null : vent);
      final defauts = mobValiderTableauDirection(msg);
      if (defauts.isNotEmpty) {
        await mere.verrou.executer(() => mere.base.poserMeta(cleErreur, 'Tableau de la Direction non conforme, rien envoyé : ${defauts.take(3).join(' ; ')}'));
        continue;
      }
      await mere.verrou.executer(() async {
        await mere.pont.publier(c.uuid, {'type': 'tableau_direction', 'tableau': msg});
        await mere.base.poserMeta('tableau_direction:${c.uuid}', maintenantMs());
        await mere.base.poserMeta('tableau_suspendu:${c.uuid}', 0);
      });
      n++;
    }
    return n;
  }

  /// « MON SERVICE » SUR LE TÉLÉPHONE DU SOIGNANT (23/11/2026) : le poste de la mère établit, par service (aile), la vue des seuls patients de ce service ([parService] : nom du service → message
  /// `mobConstruireMonService`) ; la mère la LIVRE, par le canal des téléphones (enveloppe CHIFFRÉE de bout en bout, jamais en clair), aux seuls appareils de profil `soignant` actifs dont le rôle
  /// détient le geste réservé `consulter_service_mobile` (fiches `rbac` de la mère, relues à CHAQUE diffusion) ET dont le service, FIXÉ à l'appairage, est celui du message : un téléphone ne reçoit jamais
  /// la vue d'un autre service (RG-13). Le message est re-vérifié (schéma fermé) ; non conforme, il ne part pas. Le canal SUIT l'interrupteur de publication : fermé, chaque téléphone reçoit UNE FOIS la notice
  /// « publication suspendue » (il retire alors sa vue) et rien ne part jusqu'à la reprise. Rend le nombre de messages (ou de notices) envoyés.
  Future<int> diffuserMonService(Map<String, Object?> parService, {bool forcer = false}) async {
    var rbac = <Map<String, Object?>>[];
    var candidats = <({String uuid, String fonction, String service})>[];
    await mere.verrou.executer(() async {
      rbac = [for (final r in await mere.base.select("SELECT data FROM fiches WHERE collection='rbac' AND archive=0")) (jsonDecode(r['data'] as String) as Map).cast<String, Object?>()];
      candidats = [
        for (final r in await mere.base.select("SELECT uuid, fonction, service FROM appareils WHERE role='mobile' AND etat='actif' AND profil='soignant'"))
          (uuid: '${r['uuid']}', fonction: '${r['fonction'] ?? ''}', service: '${r['service'] ?? ''}')
      ];
    });
    final gestes = DroitsGestes(fiches: rbac);
    // Un téléphone sans service affecté ne reçoit rien (il le dit : SERVICE_NON_AFFECTE) ; un rôle qui perd le geste cesse de recevoir, sans réappairage.
    final cibles = [for (final c in candidats) if (c.service.isNotEmpty && gestes.peut(c.fonction, gesteConsulterServiceMobile)) c];
    if (cibles.isEmpty) return 0;
    if (!await publicationOuverte()) {
      var k = 0;
      for (final c in cibles) {
        if (await mere.base.metaInt('service_suspendu:${c.uuid}') == 1) continue;
        await mere.verrou.executer(() async {
          await mere.pont.publier(c.uuid, {'type': 'publication_suspendue', 'genere_le': maintenantMs()});
          await mere.base.poserMeta('service_suspendu:${c.uuid}', 1);
          await mere.base.poserMeta('mon_service:${c.uuid}', 0);
        });
        k++;
      }
      return k;
    }
    final iv = await mere.base.metaInt(cleIntervalle, ikIntervalleDefautSecondes);
    var n = 0;
    for (final c in cibles) {
      if (!forcer && maintenantMs() - await mere.base.metaInt('mon_service:${c.uuid}') < iv * 1000) continue;
      final vue = parService[c.service];
      if (vue is! Map) continue;
      final msg = vue.cast<String, Object?>();
      // Cloisonnement (RG-13) : le message d'un service ne part qu'à un téléphone de CE service.
      if (msg['service'] != c.service) continue;
      final defauts = mobValiderMonService(msg);
      if (defauts.isNotEmpty) {
        await mere.verrou.executer(() => mere.base.poserMeta(cleErreur, 'Vue « Mon service » non conforme, rien envoyé : ${defauts.take(3).join(' ; ')}'));
        continue;
      }
      await mere.verrou.executer(() async {
        await mere.pont.publier(c.uuid, {'type': 'mon_service', 'vue': msg});
        await mere.base.poserMeta('mon_service:${c.uuid}', maintenantMs());
        await mere.base.poserMeta('service_suspendu:${c.uuid}', 0);
      });
      n++;
    }
    return n;
  }

  /// Un tour de boucle (toutes les quelques secondes) : publie si l'interrupteur est ouvert ET que l'intervalle est écoulé.
  Future<void> tour() async {
    if (await mere.base.metaInt(cleActif, ikPublierDefaut ? 1 : 0) != 1) return;
    final iv = await mere.base.metaInt(cleIntervalle, ikIntervalleDefautSecondes);
    if (maintenantMs() - await mere.base.metaInt(cleTentative) < iv * 1000) return;
    await publier();
  }
}
