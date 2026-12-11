import 'package:sigh_domaine/sigh_domaine.dart';

import '../core/service_parametres.dart';
import 'gestes_magasin.dart';
import 'magasin.dart';
import 'visa_service_poste.dart' show visaRefusValidationFinalePoste;

/// Le planning RH au poste (Direction, 09/11/2026, lots L4 à L6) : la colle entre les fonctions pures de `packages/domaine/lib/src/rh/planning_rh.dart`
/// (rejouées sur les vecteurs de la maquette) et le magasin du poste. Aucune règle ici : le régime en vigueur, le contrôle de repos, la décision du circuit et
/// celle sur une proposition sont celles du domaine ; le circuit et « l'agent modifie directement » se LISENT au registre des paramètres
/// (`planning.circuitPresences`, `planning.agentModifieDirectement`, versionnés par date, synchronisés par le journal), jamais une constante. Ce fichier
/// assemble les fiches, écrit ce que le domaine rend, et journalise par les collections (RG-12).
///
/// Les écrans (carte des régimes individuels, filtres avancés, commandes de validation, écran des propositions) sont portés au lot Y (E2339 et suivants) : ils
/// n'appellent que ce fichier et le domaine, jamais une règle écrite à l'écran.
class PlanningRhPoste {
  PlanningRhPoste(this.m,
      {required this.auteur, required this.role, DateTime Function()? horloge, this.deposer, this.appliqueDepot = false, this.gestesEnForce, this.porteeEnForce})
      : _horloge = horloge ?? DateTime.now;
  final Magasin m;

  /// LA PORTÉE de la session sur le personnel (BF 1 à 7, 23/11/2026), tirée des DROITS de la matrice en force par l'écran qui appelle (lecture complète, geste « ouvrir la fiche de son
  /// équipe »). Absente (un test nu, la mère qui applique un dépôt de vacation) : aucune portée n'est opposée, même repli que [gestesOrigine] — le périmètre d'équipe se contrôle
  /// là où la matrice est connue, jamais d'après un nom de rôle.
  final PorteePersonnel Function()? porteeEnForce;

  /// La portée de la session ([PorteePersonnel.complete] sans matrice branchée).
  PorteePersonnel portee() => porteeEnForce?.call() ?? PorteePersonnel.complete;

  /// Le périmètre d'équipe pour [agent] : `null` (permis) ou le refus nommé (`FICHE_EQUIPE_RESERVEE`, `AGENT_HORS_EQUIPE`, `EQUIPE_INDETERMINEE`).
  RefusRh? perimetreEquipe(Fiche? agent) => agent == null ? null : controlerPerimetreEquipeRh(portee: portee(), agent: agent, moi: moi());
  final String Function() auteur;
  final String role;

  /// POSTE RATTACHÉ (fileul, décision 12 du 17/11/2026) : un fileul ne valide pas à la place du validateur. Quand ce rappel est posé, une VALIDATION (trancher une pièce ou une proposition, poser une
  /// vacation, la remplacer, la retirer) se DÉPOSE au lieu de s'écrire : mêmes contrôles à blanc, puis un dépôt `validationsDeposees` (genre `planning_rh`) que la mère applique sous le rôle de
  /// l'auteur, avec sa matrice et son planning. Le rappel rend `{ok, depot, dejaDepose}` ou le refus nommé. Absent (poste mère, poste seul) : le geste s'écrit directement.
  final Map<String, Object?> Function(Map<String, Object?> demande)? deposer;

  /// Vrai quand c'est la MÈRE qui applique un dépôt : le planning qu'elle tient est celui de tous les postes ; seules les vacations VALIDÉES (et celles en attente, mises à part par id) comptent
  /// pour la double affectation (deux vacations en attente sur le même jour ne se refusent pas l'une l'autre : la première appliquée gagne, la seconde est refusée en le disant).
  final bool appliqueDepot;

  /// Les gestes réservés EN FORCE (matrice vive : rôle archivé, activité fermée) quand l'appelant les connaît ; sinon les fiches `rbac` du magasin.
  final DroitsGestes Function()? gestesEnForce;

  /// La clé d'une fiche à travers les postes : son identité de synchronisation (identique partout). Avant le premier tour du pont, elle se DÉDUIT comme lui : l'identifiant s'il est du jeu d'origine ou
  /// déjà préfixé par ce poste, sinon l'identifiant préfixé de l'étiquette du poste.
  String cleDe(String collection, Fiche f) {
    final sync = '${f['idSync'] ?? ''}';
    if (sync.isNotEmpty) return sync;
    final id = '${f['id']}', e = m.etiquettePoste;
    if (e.isEmpty || id.startsWith('$e-') || m.idsOrigine(collection).contains(id)) return id;
    return '$e-$id';
  }

  /// La fiche de la collection désignée par une clé de synchronisation ou un identifiant local.
  Fiche? parCle(String collection, Object? cible) {
    for (final f in m.collection(collection).toutes) {
      if (f['id'] == cible || f['idSync'] == cible) return f;
    }
    return null;
  }

  /// Le résultat d'un geste déposé : rien n'est écrit tant que la mère n'a pas appliqué. `annuler` est présent (les écrans l'appellent) mais sans effet.
  Map<String, Object?> _transmis(Map<String, Object?> dep, Map<String, Object?> extra) =>
      {'ok': true, 'enAttenteMere': true, 'depot': dep['depot'] is Map ? (dep['depot'] as Map)['id'] : null, 'dejaDepose': dep['dejaDepose'] == true, 'annuler': () {}, ...extra};

  Map<String, Object?> _deposer(String action, String collection, Fiche cible, String libelle, {String? decision, String? motif, Map<String, Object?>? valeurs}) => deposer!({
        'action': action, 'collection': collection, 'cible': cleDe(collection, cible), 'libelle': libelle, 'decision': decision, 'motif': motif, 'valeurs': valeurs,
      });

  /// Les gestes réservés en force (fiches `rbac`), relus à chaque appel.
  DroitsGestes get _gestes => gestesEnForce?.call() ?? gestesDuMagasin(m);
  final DateTime Function() _horloge;

  String get aujourdhui => parametreDateIso(_horloge());
  ServiceParametres get service => serviceParametres(m, auteur: auteur, horloge: _horloge);

  /// Le circuit de validation en vigueur AUJOURD'HUI (défaut : surveillant seul).
  String circuit() => circuitRhEnVigueur(service.valeur('planning.circuitPresences', aujourdhui));

  /// Le réglage « l'agent modifie directement » en vigueur aujourd'hui (défaut : non).
  bool agentModifieDirectement() => service.valeur('planning.agentModifieDirectement', aujourdhui) == true;

  /// L'agent de la session, retrouvé par son nom (la session ne porte pas d'identifiant de personnel).
  Fiche? moi() {
    final nom = auteur();
    for (final e in m.collection('personnel').actives) {
      if (e['nomComplet'] == nom) return e;
    }
    return null;
  }

  List<Fiche> _versions(Object? employeId) => [
        for (final v in m.collection('regimesIndividuels').actives)
          if (v['employeId'] == employeId) v
      ];

  /// Le régime en vigueur d'un agent à une date : sa catégorie, puis les champs dérogés de la dernière version à date d'effet atteinte.
  RegimeRhResolu regimeALaDate(Fiche agent, String date) => regimeRhALaDate(
        regimesActifs: m.collection('regimesTravail').actives,
        versions: _versions(agent['id']),
        fonction: agent['fonction'] as String?,
        date: date,
      );

  /// Le planning contre lequel on contrôle : tout le planning actif, sauf quand la mère applique un dépôt (seules les vacations VALIDÉES comptent).
  List<Fiche> _planningControle() => appliqueDepot ? [for (final v in m.collection('planning').actives) if (planningVacationValidee(v)) v] : m.collection('planning').actives;

  /// Le contrôle d'incompatibilité d'une vacation (repos, double affectation), refait à TOUTE saisie quelle que soit la voie. `null` : acceptable.
  RefusRh? controlerVacation(Object? employeId, String date, String type, {String? ignoreId}) {
    Fiche? agent;
    for (final e in m.collection('personnel').actives) {
      if (e['id'] == employeId) agent = e;
    }
    final d = date.length >= 10 ? date.substring(0, 10) : date;
    return controlerVacationRh(
      agent: agent,
      planningActif: _planningControle(),
      regime: agent == null || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(d) ? null : regimeALaDate(agent, d),
      date: date,
      type: type,
      ignoreId: ignoreId,
      // CONGÉ VALIDÉ et AGENT SORTI (Direction, 06/12/2026) : contrôlés au moteur pour TOUTE voie (grille, rotation, planning personnalisé, dépôt).
      conges: m.collection('conges').actives,
    );
  }

  /// LE DOUBLE PAIEMENT (17/11/2026, point 3) : l'honoraire d'une version qui répète une prime de la note de service des primes déjà versée pour la même vacation est REFUSÉ à la pose. Le régime
  /// EFFECTIF à la prise d'effet est résolu AVEC la version proposée (une seule résolution, `regimeRhALaDate`), la grille se lit À LA DATE ; la règle est celle du domaine
  /// (`controlerDoublePaiementPrimeRh`). Les primes de la note fermées dans Paramètres système ne versent rien : rien à répéter.
  RefusRh? _doublePaiementPrime(Fiche agent, String dateEffet, Map<String, Object?> version) {
    if (!paiActivites(m.collection('modulesActifs').toutes).primesNs132) return null;
    final grille = m.collection('grillePrimes').actives, historique = m.collection('historiquePrimes').actives;
    final fonction = '${agent['fonction'] ?? ''}';
    final regime = regimeRhALaDate(
      regimesActifs: m.collection('regimesTravail').actives,
      versions: [..._versions(agent['id']), {'dateEffet': dateEffet, ...version}],
      fonction: fonction,
      date: dateEffet,
    );
    return controlerDoublePaiementPrimeRh(
      regime: regime,
      jour: dateEffet,
      primes: rhbPrimesALaDate(grille, historique),
      montantPrime: (id) => rhbMontantPrime(grille, historique, id, fonction, dateEffet),
    );
  }

  /// POSER UNE DÉROGATION (ou le retour à la catégorie) : contrôlée par le domaine, écrite comme une version immuable. Réservée à l'administrateur et à la DA.
  /// Rend `{'ok': true, 'id': …}` ou le refus nommé.
  Map<String, Object?> deroger({
    required Object? employeId,
    required String? dateEffet,
    required Map<String, Object?> champs,
    required String? motif,
    bool retourCategorie = false,
  }) {
    Fiche? e;
    for (final x in m.collection('personnel').actives) {
      if (x['id'] == employeId) e = x;
    }
    final versions = _versions(employeId);
    if (e != null && _gestes.peut(role, gesteRhPlanningIndividuel)) {
      final hors = perimetreEquipe(e);
      if (hors != null) return hors.toJson();
    }
    final r = validerDerogationRh(
      gestes: _gestes,
      role: role,
      agentExiste: e != null,
      dateEffet: dateEffet,
      motif: motif,
      retourCategorie: retourCategorie,
      champs: champs,
      versions: versions,
      aujourdhui: aujourdhui,
    );
    if (r.refus != null) return r.refus!.toJson();
    final doublon = retourCategorie ? null : _doublePaiementPrime(e!, dateEffet!, {'champs': r.champs, 'retourCategorie': false});
    if (doublon != null) return doublon.toJson();
    final avant = regimeALaDate(e!, dateEffet!);
    // Aucun champ nul (voir `poserRegime`) : la version voyage telle quelle, immuable.
    final res = m.collection('regimesIndividuels').inserer({
      for (final x in {
        'employeId': e['id'], 'employe': e['nomComplet'], 'matricule': e['matricule'], 'fonction': e['fonction'], 'categorie': avant.categorie,
        'champs': r.champs, 'retourCategorie': retourCategorie, 'dateEffet': dateEffet, 'motif': (motif ?? '').trim(), 'version': versions.length + 1,
        'creeLe': aujourdhui, 'creePar': auteur(), 'statut': 'actif',
      }.entries)
        if (x.value != null) x.key: x.value,
    }, prefixe: 'RGI');
    return {'ok': true, 'id': res.fiche['id'], 'version': versions.length + 1, 'derogations': (r.champs ?? const {}).keys.toList(), 'retourCategorie': retourCategorie};
  }

  /// PLANNING INDIVIDUEL (Direction, 16/11/2026, §8) : POSER UNE VERSION du régime individuel — dérogation champ par champ (horaires, durée, jours compris),
  /// REMPLACEMENT entier du régime de la catégorie, ou retour à la catégorie. Contrôlée par le domaine (`validerRegimeIndividuelRh`, refus nommés), écrite comme une
  /// version IMMUABLE et datée (la garde de collection refuse toute réécriture) ; les vacations déjà posées gardent le régime sous lequel elles l'ont été.
  /// Les valeurs d'attente sont portées champ par champ (`aValider`). Rend `{'ok': true, 'id': …, 'version': …}` ou le refus nommé.
  Map<String, Object?> poserRegime({
    required Object? employeId,
    required String? dateEffet,
    required String mode,
    required Map<String, Object?> champs,
    required String? motif,
    String? baseRemplacement,
    String? sourceDocument,
    List<String>? aValider,
  }) {
    final e = _agent(employeId);
    final versions = _versions(employeId);
    // Le droit d'écrire le régime d'abord (refus nommé du domaine), puis le périmètre : le Surveillant ne règle que SON équipe.
    if (e != null && (_gestes.peut(role, gesteRhPlanningIndividuel))) {
      final hors = perimetreEquipe(e);
      if (hors != null) return hors.toJson();
    }
    final r = validerRegimeIndividuelRh(
      gestes: _gestes,
      role: role,
      agentExiste: e != null,
      dateEffet: dateEffet,
      motif: motif,
      mode: mode,
      champs: champs,
      versions: versions,
      regimesActifs: m.collection('regimesTravail').actives,
      aujourdhui: aujourdhui,
      baseRemplacement: baseRemplacement,
      sourceDocument: sourceDocument,
      aValider: aValider,
    );
    if (r.refus != null) return r.refus!.toJson();
    final f = r.fiche!;
    final doublon = f['retourCategorie'] == true
        ? null
        : _doublePaiementPrime(e!, dateEffet!, {
            'champs': f['champs'], 'mode': f['mode'], 'retourCategorie': false, 'baseRemplacement': f['baseRemplacement'], 'aValider': f['aValider'],
          });
    if (doublon != null) return doublon.toJson();
    final avant = regimeALaDate(e!, dateEffet!);
    // Aucun champ NUL n'est écrit : la fusion du pont ne garde pas les nuls, et une version reçue qui aurait perdu une clé paraîtrait « modifiée » à son auteur — or
    // une version ne se modifie jamais (famille B de la mère : la réécriture serait refusée à chaque tour).
    final res = m.collection('regimesIndividuels').inserer({
      for (final x in {
        'employeId': e['id'], 'employe': e['nomComplet'], 'matricule': e['matricule'], 'fonction': e['fonction'], 'categorie': avant.categorie,
        'champs': f['champs'], 'mode': f['mode'], 'retourCategorie': f['retourCategorie'], 'baseRemplacement': f['baseRemplacement'], 'aValider': f['aValider'],
        'sourceDocument': f['sourceDocument'], 'dateEffet': dateEffet, 'motif': (motif ?? '').trim(), 'version': versions.length + 1,
        'creeLe': aujourdhui, 'creePar': auteur(), 'statut': 'actif',
      }.entries)
        if (x.value != null) x.key: x.value,
    }, prefixe: 'RGI');
    return {
      'ok': true, 'id': res.fiche['id'], 'version': versions.length + 1, 'mode': f['mode'], 'champs': (f['champs'] as Map).keys.toList(), 'aValider': f['aValider'],
    };
  }

  /// Les versions ACTIVES du planning personnalisé d'un agent (collection `planningsPersonnalises`).
  List<Fiche> versionsPlanningPerso(Object? employeId) => [
        for (final v in m.collection('planningsPersonnalises').actives)
          if (v['employeId'] == employeId) v
      ];

  /// PLANNING PERSONNALISÉ (AW, Direction, 23/11/2026) : DÉFINIR une version du modèle d'un agent (semaine ou mois type). Contrôlée par le domaine (`validerPlanningPersoRh` : droit,
  /// périmètre d'équipe, date jamais passée, semaine en boucle, refus nommés), écrite comme une version IMMUABLE et datée (famille B de la mère). Rend `{'ok': true, 'id': …}` ou le refus.
  Map<String, Object?> definirPlanningPerso({
    required Object? employeId,
    required String? periodicite,
    required String? dateEffet,
    required Object? jours,
    required String? motif,
  }) {
    final e = _agent(employeId);
    final versions = versionsPlanningPerso(employeId);
    final d = dateEffet ?? '';
    final r = validerPlanningPersoRh(
      role: role,
      agent: e,
      portee: portee(),
      moi: moi(),
      periodicite: periodicite,
      dateEffet: dateEffet,
      motif: motif,
      jours: jours,
      regime: e == null || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(d) ? RegimeRhResolu(date: d) : regimeALaDate(e, d),
      versions: versions,
      aujourdhui: aujourdhui,
      gestes: _gestes,
    );
    if (r.refus != null) return r.refus!.toJson();
    final res = m.collection('planningsPersonnalises').inserer({
      'employeId': e!['id'], 'employe': e['nomComplet'], 'matricule': e['matricule'], 'fonction': e['fonction'], 'service': e['service'], 'periodicite': periodicite,
      'jours': r.jours, 'dateEffet': dateEffet, 'motif': (motif ?? '').trim(), 'version': versions.length + 1, 'creeLe': aujourdhui, 'creePar': auteur(), 'statut': 'actif',
    }, prefixe: 'PPE');
    return {'ok': true, 'id': res.fiche['id'], 'version': versions.length + 1, 'annuler': res.annuler};
  }

  /// L'APERÇU de l'application du modèle d'un agent à une période (aucune écriture) : une ligne par jour (`a_poser`, `occupe`, `refuse`, `libre`, `sans_modele`).
  ({RefusRh? refus, List<LigneApplicationRh> lignes}) apercuPlanningPerso({required Object? employeId, required String? du, required String? au}) {
    final e = _agent(employeId);
    return apercuApplicationPersoRh(
      role: role,
      agent: e,
      portee: portee(),
      moi: moi(),
      du: du,
      au: au,
      versions: versionsPlanningPerso(employeId),
      planningActif: _planningControle(),
      regimeALaDate: (jour) => regimeALaDate(e!, jour),
      gestes: _gestes,
      conges: m.collection('conges').actives,
    );
  }

  /// APPLIQUER le modèle à une période : chaque jour `a_poser` de l'aperçu s'écrit par [poserVacation] (le même contrôle, la même écriture : la vacation est VALIDÉE par celui qui
  /// applique ; chez un fileul, elle se DÉPOSE comme toute validation). Un jour occupé ou refusé par la grille n'est JAMAIS écrasé : il est nommé dans le bilan, sans bloquer les autres.
  /// Rend `{'ok': true, 'posees': n, 'occupes': […], 'refuses': […], 'enAttenteMere': bool, 'annuler': …}` ou le refus nommé de l'aperçu.
  Map<String, Object?> appliquerPlanningPerso({required Object? employeId, required String? du, required String? au}) {
    final ap = apercuPlanningPerso(employeId: employeId, du: du, au: au);
    if (ap.refus != null) return ap.refus!.toJson();
    final posees = <Map<String, Object?>>[], occupes = <Map<String, Object?>>[], refuses = <Map<String, Object?>>[];
    final annulations = <void Function()>[];
    var attente = false;
    for (final l in ap.lignes) {
      if (l.etat == 'occupe') occupes.add({'date': l.date, 'type': l.type, 'code': l.code, 'motif': l.motif});
      if (l.etat == 'refuse') refuses.add({'date': l.date, 'type': l.type, 'code': l.code, 'motif': l.motif});
      if (l.etat != 'a_poser') continue;
      final r = poserVacation(employeId: employeId, date: l.date, type: l.type, observation: 'Planning personnalisé');
      if (r['ok'] == true) {
        posees.add({'date': l.date, 'type': l.type, 'id': r['id']});
        if (r['enAttenteMere'] == true) attente = true;
        final a = r['annuler'];
        if (a is void Function()) annulations.add(a);
      } else {
        refuses.add({'date': l.date, 'type': l.type, 'code': r['code'], 'motif': r['motif']});
      }
    }
    return {
      'ok': true, 'posees': posees.length, 'vacations': posees, 'occupes': occupes, 'refuses': refuses, 'enAttenteMere': attente,
      'annuler': () {
        for (final a in annulations.reversed) {
          a();
        }
      },
    };
  }

  /// L'HONORAIRE DE RÉGIME d'un agent pour un mois (1 à 12), sur le régime EFFECTIF à la date de chaque vacation validée (RG-11). Lu par l'écran des primes et la
  /// fiche du personnel ; le moteur de paie fait le même calcul (`PaiEntrees.regimesIndividuels`).
  ///
  /// Un honoraire INDIVIDUEL qui répète une prime de la note de service des primes déjà versée pour la même vacation n'est pas compté (`DOUBLE_PAIEMENT_PRIME`, 17/11/2026) : l'écran des primes, la
  /// fiche du personnel et le bulletin disent la même chose ; [HonoraireRegimeRh.exclus] porte ce qui a été écarté.
  HonoraireRegimeRh honoraireMois(Fiche agent, int annee, int mois) {
    final primesVersees = paiActivites(m.collection('modulesActifs').toutes).primesNs132;
    final grille = m.collection('grillePrimes').actives, historique = m.collection('historiquePrimes').actives;
    final fonction = '${agent['fonction'] ?? ''}';
    return honoraireRegimeMoisRh(
        vacations: m.collection('planning').actives,
        employeId: agent['id'],
        annee: annee,
        mois: mois,
        regimeDe: (d) => regimeALaDate(agent, d),
        doublon: primesVersees
            ? (l) => doublePaiementLigneRh(l,
                primes: rhbPrimesALaDate(grille, historique), montantPrime: (id, jour) => rhbMontantPrime(grille, historique, id, fonction, jour))
            : null);
  }

  /// Le CALENDRIER de l'agent pour la vue `semaine` ou `mois` qui contient [jour] : ses vacations, ses congés validés, le régime en vigueur chaque jour.
  List<JourPlanningRh> calendrier(Fiche agent, String vue, DateTime jour) {
    final b = bornesVuePlanningRh(vue, jour);
    return calendrierAgentRh(
      vacations: [for (final v in m.collection('planning').actives) if (v['employeId'] == agent['id']) v],
      conges: [for (final x in m.collection('conges').actives) if (x['employeId'] == agent['id']) x],
      regimeDe: (d) => regimeALaDate(agent, d),
      du: b.du,
      au: b.au,
    );
  }

  /// TRANCHER une pièce (pointage, congé, ordre de mission) selon le circuit en vigueur : le patch du domaine est écrit sur la fiche, le circuit consigné.
  Map<String, Object?> trancher(String collection, Object? id, String decision, {String? motif}) {
    final col = m.collection(collection);
    final rec = col.parId(id);
    final me = moi();
    final r = trancherRh(
      gestes: _gestes,
      collection: collection,
      rec: rec,
      decision: decision,
      motif: motif,
      role: role,
      circuit: circuit(),
      acteur: auteur(),
      aujourdhui: aujourdhui,
      moiId: me == null ? null : '${me['id']}',
      moiNom: me == null ? null : '${me['nomComplet']}',
    );
    if (r.refus != null) return r.refus!.toJson();
    // LE VISA DU CHEF DE SERVICE (Direction, 07/12/2026) : paramètre actif, la VALIDATION FINALE d'un congé est refusée tant que le chef du service ne l'a pas visée (refus nommé).
    if (decision == 'valider' && r.complet) {
      final v = visaRefusValidationFinalePoste(m, collection, rec!, _horloge());
      if (v != null) return {'ok': false, 'code': v.code, 'motif': v.motif, 'geste': v.geste};
    }
    if (deposer != null) {
      final dep = _deposer(planningActionTrancher, collection, rec!, '${piecesRh[collection]?.nom ?? collection} ${rec['reference'] ?? rec['id']}', decision: decision, motif: motif);
      if (dep['ok'] != true) return dep;
      return _transmis(dep, {'etat': r.etat, 'etape': r.etape, 'complet': false, 'circuit': circuit()});
    }
    final annuler = col.mettreAJour(id, r.patch!);
    return {'ok': true, 'etat': r.etat, 'etape': r.etape, 'complet': r.complet, 'circuit': circuit(), 'annuler': annuler};
  }

  /// Une pièce COMPTE seulement validée (primes, taux de présence, soldes).
  bool compte(String collection, Fiche rec) => compteRh(collection, rec);

  /// Les propositions que le rôle courant peut lire (l'agent : les siennes seulement, RG-13).
  List<Fiche> propositionsVisibles() => propositionsVisiblesRh(m.collection('propositionsPlanning').actives, role, moi()?['id'] as String?, gestes: _gestes);

  RefusRh? _controlerProposition(Fiche p) {
    final personnel = {for (final e in m.collection('personnel').actives) '${e['id']}': e};
    return controlerPropositionRh(
      proposition: p,
      planningActif: _planningControle(),
      personnel: personnel,
      regimeDe: (agent, date) => regimeALaDate(agent, date),
      conges: m.collection('conges').actives,
    );
  }

  /// Construit (sans écrire) la proposition d'[agent] et lui applique le contrôle d'incompatibilité : la fiche, ou le refus nommé. Commun à l'agent qui propose et au responsable qui saisit.
  ({Map<String, Object?>? proposition, Map<String, Object?>? refus}) _construireProposition(
    Fiche agent, {
    required String type,
    required String? motif,
    String? date,
    String? typeVacation,
    String? vacationId,
    String? contrepartieId,
  }) {
    ({Map<String, Object?>? proposition, Map<String, Object?>? refus}) non(Map<String, Object?> r) => (proposition: null, refus: r);
    if (!typesPropositionRh.any((t) => t.id == type)) {
      return non(RefusRh('TYPE_PROPOSITION_INCONNU', 'Le type de proposition « $type » n’existe pas.', 'Choisir ajout, modification, retrait ou échange.').toJson());
    }
    if ((motif ?? '').trim().isEmpty) {
      return non(const RefusRh('MOTIF_OBLIGATOIRE', 'Le motif de la proposition est obligatoire : le surveillant doit savoir pourquoi.', 'Dire pourquoi le planning doit changer.').toJson());
    }
    final plan = m.collection('planning');
    final p = <String, Object?>{
      'type': type, 'employeId': agent['id'], 'employe': agent['nomComplet'], 'fonction': agent['fonction'], 'service': agent['service'], 'motif': motif!.trim(),
      'date': date == null || date.isEmpty ? null : date.substring(0, 10), 'typeVacation': typeVacation, 'vacationId': vacationId, 'contrepartieId': contrepartieId,
    };
    if (type != 'retrait' && type != 'echange' && (typeVacation ?? '').isEmpty) {
      return non(const RefusRh('TYPE_INCONNU', 'Le type de vacation est obligatoire.', 'Choisir un type du référentiel.').toJson());
    }
    if (type == 'ajout' && p['date'] == null) return non(const RefusRh('DATE_INVALIDE', 'La date de la vacation est obligatoire.', 'Choisir une date.').toJson());
    final cv = vacationId == null ? null : plan.parId(vacationId);
    if (cv != null) {
      p['date'] ??= cv['date'];
      p['vacationType'] = cv['type'];
      p['vacationDate'] = cv['date'];
    }
    final cb = contrepartieId == null ? null : plan.parId(contrepartieId);
    if (cb != null) {
      p['contrepartie'] = cb['employe'];
      p['contrepartieDate'] = cb['date'];
      p['contrepartieType'] = cb['type'];
    }
    final refus = _controlerProposition(p);
    return refus != null ? non(refus.toJson()) : (proposition: p, refus: null);
  }

  /// Le responsable SAISIT une proposition À LA PLACE de l'agent [agentId] (Direction, 01/12/2026) : droit d'encadrer le planning, agent du personnel et de son équipe,
  /// même contrôle d'incompatibilité qu'une proposition normale. La fiche porte `proposePar`, `pourAgent`, `saisiPourLeCompte`, et le journal le dit (RG-12).
  Map<String, Object?> proposerPourAgent({
    required Object? agentId,
    required String type,
    required String? motif,
    String? date,
    String? typeVacation,
    String? vacationId,
    String? contrepartieId,
  }) {
    final me = moi();
    final agent = _agent(agentId);
    final refus = peutSaisirPourAgentRh(role: role, agent: agent, moiId: me == null ? null : '${me['id']}', gestes: _gestes);
    if (refus != null) return refus.toJson();
    final hors = perimetreEquipe(agent);
    if (hors != null) return hors.toJson();
    final c = _construireProposition(agent!, type: type, motif: motif, date: date, typeVacation: typeVacation, vacationId: vacationId, contrepartieId: contrepartieId);
    if (c.refus != null) return c.refus!;
    final acteur = auteur();
    final r = m.collection('propositionsPlanning').inserer(
        {...c.proposition!, 'etat': 'proposee', 'proposeeLe': aujourdhui, 'proposeePar': acteur, ...marquesSaisiePourLeCompteRh(agent: agent, acteur: acteur), 'statut': 'actif'},
        prefixe: 'PPL');
    m.journaliser(phraseSaisiePourLeCompteRh(acteur, agent['nomComplet']), 'M10', 'propositionsPlanning', '${r.fiche['id']}', null,
        {'agent': agent['nomComplet'], 'type': type, 'saisiPourLeCompte': true});
    return {'ok': true, 'direct': false, 'id': r.fiche['id'], 'annuler': r.annuler};
  }

  /// Le responsable MODIFIE une proposition « à valider » (l'agent concerné ne change pas) : mêmes contrôles qu'à la saisie. Une proposition tranchée ou archivée ne se modifie plus.
  Map<String, Object?> modifierProposition(
    Object? id, {
    required String type,
    required String? motif,
    String? date,
    String? typeVacation,
    String? vacationId,
    String? contrepartieId,
  }) {
    final col = m.collection('propositionsPlanning');
    final p = col.parId(id);
    final refus = peutModifierPropositionRh(proposition: p, role: role, gestes: _gestes);
    if (refus != null) return refus.toJson();
    final agent = _agent(p!['employeId']);
    if (agent == null) return const RefusRh('AGENT_INTROUVABLE', 'L’agent désigné n’existe pas au personnel.', 'Choisir un agent du personnel.').toJson();
    final hors = perimetreEquipe(agent);
    if (hors != null) return hors.toJson();
    final c = _construireProposition(agent, type: type, motif: motif, date: date, typeVacation: typeVacation, vacationId: vacationId, contrepartieId: contrepartieId);
    if (c.refus != null) return c.refus!;
    final acteur = auteur();
    final avant = {for (final k in ['type', 'date', 'typeVacation', 'vacationId', 'contrepartieId', 'motif']) k: p[k]};
    // Les champs dérivés de l'ancienne cible sont remis à zéro avant d'écrire la nouvelle.
    final patch = <String, Object?>{
      for (final k in ['vacationType', 'vacationDate', 'contrepartie', 'contrepartieDate', 'contrepartieType']) k: null,
      ...c.proposition!,
      'modifieePar': acteur,
      'modifieeLe': aujourdhui,
    };
    final annuler = col.mettreAJour(id, patch, journaliser: false);
    m.journaliser('Proposition de planning modifiée par $acteur pour ${agent['nomComplet']}', 'M10', 'propositionsPlanning', '$id', avant,
        {for (final k in avant.keys) k: c.proposition![k]});
    return {'ok': true, 'id': id, 'annuler': annuler};
  }

  /// Le responsable ARCHIVE une proposition « à valider » (archivage logique, motif obligatoire, annulable) : elle quitte la liste, reste à la Corbeille.
  Map<String, Object?> archiverProposition(Object? id, String? motif) {
    final col = m.collection('propositionsPlanning');
    final acteur = auteur();
    final p = col.parId(id);
    final r = archiverPropositionRh(proposition: p, role: role, motif: motif, aujourdhui: aujourdhui, acteur: acteur, gestes: _gestes);
    if (r.refus != null) return r.refus!.toJson();
    final defaire = col.mettreAJour(id, r.patch!, journaliser: false);
    final archive = col.archiver(id);
    m.journaliser('Proposition de planning archivée par $acteur', 'M10', 'propositionsPlanning', '$id', {'etat': p!['etat'], 'agent': p['employe']},
        {'statut': 'archive', 'motif': r.patch!['motifArchivage']});
    return {'ok': true, 'annuler': () {
      archive();
      defaire();
    }};
  }

  /// Le responsable peut-il modifier ou archiver CETTE proposition (droit, état « à valider », agent de son équipe) ? L'écran n'offre les commandes que si oui.
  bool peutGererProposition(Fiche x) {
    if (peutModifierPropositionRh(proposition: x, role: role, gestes: _gestes) != null) return false;
    final agent = _agent(x['employeId']);
    return agent != null && perimetreEquipe(agent) == null;
  }

  /// Les agents pour lesquels le responsable peut saisir une proposition : le personnel actif de sa portée, sans lui-même.
  List<Fiche> agentsPlanifiables() {
    final me = moi();
    return [
      for (final e in m.collection('personnel').actives)
        if (peutSaisirPourAgentRh(role: role, agent: e, moiId: me == null ? null : '${me['id']}', gestes: _gestes) == null && perimetreEquipe(e) == null) e
    ]..sort((a, b) => '${a['nomComplet']}'.toLowerCase().compareTo('${b['nomComplet']}'.toLowerCase()));
  }

  /// L'agent PROPOSE : le contrôle est fait tout de suite (l'agent l'apprend), la proposition naît « à valider » et ne change JAMAIS le planning validé.
  /// Application directe (réglage du poste) : pour SES vacations seulement, jamais pour un échange.
  Map<String, Object?> proposer({
    required String type,
    required String? motif,
    String? date,
    String? typeVacation,
    String? vacationId,
    String? contrepartieId,
  }) {
    final me = moi();
    if (me == null) {
      return const RefusRh('AGENT_NON_IDENTIFIE', 'La session ne correspond à aucun agent du personnel : aucune proposition ne peut être rattachée.', 'Se connecter avec le compte nominatif de l’agent.').toJson();
    }
    if (!typesPropositionRh.any((t) => t.id == type)) {
      return RefusRh('TYPE_PROPOSITION_INCONNU', 'Le type de proposition « $type » n’existe pas.', 'Choisir ajout, modification, retrait ou échange.').toJson();
    }
    if ((motif ?? '').trim().isEmpty) {
      return const RefusRh('MOTIF_OBLIGATOIRE', 'Le motif de la proposition est obligatoire : le surveillant doit savoir pourquoi.', 'Dire pourquoi le planning doit changer.').toJson();
    }
    final plan = m.collection('planning');
    final c = _construireProposition(me, type: type, motif: motif, date: date, typeVacation: typeVacation, vacationId: vacationId, contrepartieId: contrepartieId);
    if (c.refus != null) return c.refus!;
    final p = c.proposition!;
    // Sur un poste rattaché l'application directe ne s'écrit pas (elle validerait sans le validateur) : la proposition part « à valider » (écart nommé E4026).
    if (deposer == null && agentModifieDirectement() && type != 'echange') {
      if (type == 'retrait') {
        return {'ok': true, 'direct': true, 'vacationId': vacationId, 'annuler': plan.archiver(vacationId)};
      }
      final regime = regimeALaDate(me, '${p['date']}');
      final fiche = <String, Object?>{
        'date': p['date'], 'employeId': me['id'], 'employe': me['nomComplet'], 'fonction': me['fonction'], 'service': me['service'], 'type': typeVacation,
        'observation': p['motif'], 'statut': 'validee', 'regimeLibelle': regime.libelle ?? regime.categorie, 'regimeIndividuelId': regime.versionId, 'derogations': regime.derogations,
        'validationEtat': 'validee', 'validePar': 'l’agent (réglage « modifie directement »)', 'valideLe': aujourdhui, 'origine': 'agent', 'modifieDirectement': true,
      };
      if (type == 'ajout') {
        final r = plan.inserer(fiche, prefixe: 'PLN');
        return {'ok': true, 'direct': true, 'vacationId': r.fiche['id'], 'annuler': r.annuler};
      }
      return {'ok': true, 'direct': true, 'vacationId': vacationId, 'annuler': plan.mettreAJour(vacationId, fiche)};
    }
    final r = m.collection('propositionsPlanning').inserer({...p, 'etat': 'proposee', 'proposeeLe': aujourdhui, 'proposeePar': auteur(), 'statut': 'actif'}, prefixe: 'PPL');
    return {'ok': true, 'direct': false, 'id': r.fiche['id'], 'annuler': r.annuler};
  }

  /// La décision du surveillant : le refus nommé, ou la proposition appliquée au planning (le contrôle est REFAIT à la validation).
  Map<String, Object?> trancherProposition(Object? id, String decision, {String? motif}) {
    final col = m.collection('propositionsPlanning');
    final p = col.parId(id);
    final me = moi();
    final refus = peutTrancherPropositionRh(gestes: _gestes, proposition: p, role: role, decision: decision, motif: motif, moiId: me == null ? null : '${me['id']}', acteur: auteur());
    if (refus != null) return refus.toJson();
    if (decision == 'refuser') {
      if (deposer != null) {
        final dep = _deposer(planningActionProposition, 'propositionsPlanning', p!, 'Proposition de planning ${p['id']}', decision: decision, motif: motif);
        if (dep['ok'] != true) return dep;
        return _transmis(dep, {'etat': 'refusee'});
      }
      col.mettreAJour(id, {'etat': 'refusee', 'motifRefus': (motif ?? '').trim(), 'tranchePar': auteur(), 'trancheLe': aujourdhui});
      return {'ok': true, 'etat': 'refusee'};
    }
    // LE VISA DU CHEF DE SERVICE (Direction, 07/12/2026) : paramètre actif, une proposition de planning ne se valide pas sans le visa du chef de son service (refus nommé).
    final visa = visaRefusValidationFinalePoste(m, 'propositionsPlanning', p!, _horloge());
    if (visa != null) return {'ok': false, 'code': visa.code, 'motif': visa.motif, 'geste': visa.geste};
    final ctrl = _controlerProposition(p);
    if (ctrl != null) {
      return {...ctrl.toJson(), 'cause': ctrl.code, 'code': 'CONTROLE_ECHOUE', 'motif': 'Le planning a changé depuis la proposition : ${ctrl.motif}'};
    }
    if (deposer != null) {
      final dep = _deposer(planningActionProposition, 'propositionsPlanning', p, 'Proposition de planning ${p['id']}', decision: decision, motif: motif);
      if (dep['ok'] != true) return dep;
      return _transmis(dep, {'etat': 'validee'});
    }
    final plan = m.collection('planning');
    final marque = <String, Object?>{'validationEtat': 'validee', 'validePar': auteur(), 'valideLe': aujourdhui, 'origine': 'proposition', 'propositionId': p['id']};
    Fiche vac(Fiche agent, String date, Object? type) {
      final regime = regimeALaDate(agent, date);
      return {
        'date': date, 'employeId': agent['id'], 'employe': agent['nomComplet'], 'fonction': agent['fonction'], 'service': agent['service'], 'type': type,
        'observation': p['motif'], 'statut': 'validee', 'regimeLibelle': regime.libelle ?? regime.categorie, 'regimeIndividuelId': regime.versionId, 'derogations': regime.derogations, ...marque,
      };
    }

    Fiche agentDe(Object? employeId) => m.collection('personnel').actives.firstWhere((e) => e['id'] == employeId);
    final appliquees = <Object?>[];
    final type = p['type'];
    if (type == 'ajout') {
      final r = plan.inserer(vac(agentDe(p['employeId']), '${p['date']}', p['typeVacation']), prefixe: 'PLN');
      appliquees.add(r.fiche['id']);
    } else if (type == 'modification') {
      plan.mettreAJour(p['vacationId'], vac(agentDe(p['employeId']), '${p['date']}', p['typeVacation']));
      appliquees.add(p['vacationId']);
    } else if (type == 'retrait') {
      plan.archiver(p['vacationId']);
      appliquees.add(p['vacationId']);
    } else {
      final cv = plan.parId(p['vacationId'])!, cb = plan.parId(p['contrepartieId'])!;
      final eA = agentDe(cv['employeId']), eB = agentDe(cb['employeId']);
      plan.mettreAJour(cv['id'], {'employeId': eB['id'], 'employe': eB['nomComplet'], 'fonction': eB['fonction'], 'service': eB['service'], ...marque, 'echangeAvec': eA['nomComplet']});
      plan.mettreAJour(cb['id'], {'employeId': eA['id'], 'employe': eA['nomComplet'], 'fonction': eA['fonction'], 'service': eA['service'], ...marque, 'echangeAvec': eB['nomComplet']});
      appliquees..add(cv['id'])..add(cb['id']);
    }
    col.mettreAJour(id, {'etat': 'validee', 'tranchePar': auteur(), 'trancheLe': aujourdhui, 'appliquees': appliquees, 'motifValidation': (motif ?? '').trim().isEmpty ? null : motif!.trim()});
    return {'ok': true, 'etat': 'validee', 'appliquees': appliquees};
  }

  // ---------------------------------------------------------------------------------------------------------------------
  // Les gestes de l'écran : réglages, pose et retrait du planning, historique, régularisation, avis du chef, retrait d'une proposition
  // ---------------------------------------------------------------------------------------------------------------------

  /// Règle le circuit de validation : une NOUVELLE VERSION du paramètre `planning.circuitPresences` effective aujourd'hui (registre du lot L0), journalisée avec
  /// l'ancienne et la nouvelle valeur (RG-12). Réservé à l'administrateur et à la DA : le refus est nommé.
  Map<String, Object?> definirCircuit(Object? id, {String? motif}) {
    final refus = controlerReglageRh(gestes: _gestes, role: role, genre: 'circuit', valeur: id);
    if (refus != null) return refus.toJson();
    final avant = circuit();
    final r = service.regler('planning.circuitPresences', id, aujourdhui, motif: motif);
    if (!r.ok) return {'ok': false, 'code': r.refus!.code, 'motif': r.refus!.motif, 'geste': r.refus!.geste};
    m.journaliser('Circuit de validation des présences', 'M10', 'reglage', 'planningCircuitPresences', {'circuit': avant}, {'circuit': id, 'motif': motif});
    return {'ok': true, 'circuit': id, 'avant': avant};
  }

  /// Règle « l'agent modifie directement son planning » (`planning.agentModifieDirectement`) : tout ce qui n'est pas vrai vaut non.
  Map<String, Object?> definirAgentDirect(Object? oui) {
    final refus = controlerReglageRh(gestes: _gestes, role: role, genre: 'direct', valeur: oui);
    if (refus != null) return refus.toJson();
    final avant = agentModifieDirectement();
    final r = service.regler('planning.agentModifieDirectement', oui == true, aujourdhui);
    if (!r.ok) return {'ok': false, 'code': r.refus!.code, 'motif': r.refus!.motif, 'geste': r.refus!.geste};
    m.journaliser('Planning : l’agent modifie directement', 'M10', 'reglage', 'planningAgentModifieDirectement', {'valeur': avant}, {'valeur': oui == true});
    return {'ok': true, 'valeur': oui == true, 'avant': avant};
  }

  /// Les types de vacation qu'un agent peut recevoir à une date : ceux de son régime en vigueur (dérogation comprise), le repos, congé, absence, remplacement.
  List<String> typesAutorises(Fiche agent, String date) => typesAutorisesRh(regimeALaDate(agent, date));

  /// L'historique des versions du régime individuel d'un agent, de la plus ancienne à la plus récente (numérotées).
  List<Map<String, Object?>> historique(Object? employeId) {
    final vs = _versions(employeId)..sort((a, b) => '${a['dateEffet']}'.compareTo('${b['dateEffet']}'));
    return [
      for (final (i, v) in vs.indexed)
        {
          'id': v['id'], 'version': i + 1, 'dateEffet': v['dateEffet'], 'retourCategorie': v['retourCategorie'] == true,
          'champs': (v['champs'] as Map?)?.cast<String, Object?>() ?? const <String, Object?>{}, 'motif': v['motif'], 'creePar': v['creePar'], 'creeLe': v['creeLe'],
          'mode': v['retourCategorie'] == true ? modeRetourRh : (v['mode'] == modeRemplacementRh ? modeRemplacementRh : modeDerogationRh),
          'baseRemplacement': v['baseRemplacement'], 'aValider': [for (final c in (v['aValider'] as List? ?? const [])) '$c'], 'sourceDocument': v['sourceDocument'],
        }
    ];
  }

  Fiche? _agent(Object? id) {
    for (final e in m.collection('personnel').actives) {
      if (e['id'] == id) return e;
    }
    return null;
  }

  /// POSER OU REMPLACER une vacation depuis le poste : DA, surveillant (ou administrateur). Le contrôle de repos et de double affectation est celui du domaine
  /// (une seule règle, quelle que soit la voie) ; la vacation est écrite VALIDÉE (celui qui la pose est celui qui valide), avec le régime sous lequel elle l'est.
  Map<String, Object?> poserVacation({required Object? employeId, required String? date, required String? type, String? observation, Object? existantId}) {
    final reserve = peutPoserPlanningRh(role, gestes: _gestes);
    if (reserve != null) return reserve.toJson();
    final ctrl = controlerVacation(employeId, date ?? '', type ?? '', ignoreId: existantId as String?);
    if (ctrl != null) return ctrl.toJson();
    final e = _agent(employeId)!;
    final d = date!.substring(0, 10);
    final regime = regimeALaDate(e, d);
    final rec = <String, Object?>{
      'date': d, 'employeId': e['id'], 'employe': e['nomComplet'], 'fonction': e['fonction'], 'service': e['service'], 'type': type,
      'observation': (observation ?? '').isEmpty ? null : observation, 'statut': 'validee', 'regimeLibelle': regime.libelle ?? regime.categorie, 'regimeIndividuelId': regime.versionId,
      'derogations': [...regime.derogations], 'validationEtat': 'validee', 'validePar': auteur(), 'valideLe': aujourdhui, 'origine': 'poste',
    };
    final plan = m.collection('planning');
    if (deposer != null) {
      // POSTE RATTACHÉ : poser ou remplacer une vacation est une VALIDATION (celui qui pose valide) : elle se dépose. Une vacation neuve naît « à valider » (visible, elle ne compte pas : RG-11) ;
      // une vacation déjà validée n'est pas réécrite ici, le remplacement se dépose avec ses valeurs.
      final ex = existantId == null ? null : parCle('planning', existantId);
      if (ex != null && planningVacationValidee(ex)) {
        final dep = _deposer(planningActionRemplacer, 'planning', ex, 'Vacation de ${ex['employe']} du ${ex['date']}',
            valeurs: {'employeId': e['id'], 'date': d, 'type': type, if ((observation ?? '').isNotEmpty) 'observation': observation});
        if (dep['ok'] != true) return dep;
        return _transmis(dep, {'id': ex['id']});
      }
      final attente = {...rec, 'statut': 'a_valider', 'validationEtat': 'a_valider'}..remove('validePar')..remove('valideLe');
      if (ex != null) {
        // La vacation en attente de son auteur se corrige sur place (elle attend toujours la mère ; le dépôt existant la désigne).
        final annuler = plan.mettreAJour(ex['id'], attente);
        return {'ok': true, 'id': ex['id'], 'enAttenteMere': true, 'annuler': annuler};
      }
      final res = plan.inserer(attente, prefixe: 'PLN');
      final dep = _deposer(planningActionPoser, 'planning', res.fiche, 'Vacation de ${e['nomComplet']} du $d');
      if (dep['ok'] != true) {
        res.annuler();
        return dep;
      }
      return _transmis(dep, {'id': res.fiche['id'], 'annuler': res.annuler});
    }
    if (existantId != null) {
      final annuler = plan.mettreAJour(existantId, rec);
      return {'ok': true, 'id': existantId, 'annuler': annuler};
    }
    final res = plan.inserer(rec, prefixe: 'PLN');
    return {'ok': true, 'id': res.fiche['id'], 'annuler': res.annuler};
  }

  /// RETIRER une vacation (archivage logique, annulable) : DA, surveillant ou administrateur.
  Map<String, Object?> retirerVacation(Object? id) {
    final plan = m.collection('planning');
    final refus = controlerRetraitVacationRh(gestes: _gestes, role: role, vacation: plan.parId(id), id: id);
    if (refus != null) return refus.toJson();
    // POSTE RATTACHÉ : retirer une vacation VALIDÉE se dépose (le retrait défait une décision de la mère) ; une vacation encore en attente se retire sur place.
    final v = plan.parId(id);
    if (deposer != null && v != null && planningVacationValidee(v)) {
      final dep = _deposer(planningActionRetirer, 'planning', v, 'Vacation de ${v['employe']} du ${v['date']}');
      if (dep['ok'] != true) return dep;
      return _transmis(dep, {'id': id});
    }
    return {'ok': true, 'id': id, 'annuler': plan.archiver(id)};
  }

  /// Une pièce NAÎT à valider : l'état est posé à la création par la porte d'écriture de l'écran.
  Map<String, Object?> naissance() => {'validationEtat': 'a_valider', 'etapesFaites': const <Object?>[], 'saisiPar': auteur(), 'saisiLe': aujourdhui};

  /// Peut-on trancher CETTE pièce (rôle, étape attendue du circuit, auto-validation) ? Rend l'étape, ou le refus nommé : l'écran n'offre la commande que si `ok`.
  ({RefusRh? refus, String? etape}) peutTrancher(String collection, Fiche rec) {
    final me = moi();
    return peutTrancherRh(
        gestes: _gestes,
        nom: collection, rec: rec, role: role, circuit: circuit(), acteur: auteur(), moiId: me == null ? null : '${me['id']}', moiNom: me == null ? null : '${me['nomComplet']}');
  }

  /// RÉGULARISER un pointage validé : correction DATÉE, auteur et motif consignés (la pièce reste validée).
  Map<String, Object?> regulariser(Object? id, Map<String, Object?> o) {
    final col = m.collection('presences');
    final me = moi();
    final r = regulariserPresenceRh(gestes: _gestes, rec: col.parId(id), role: role, acteur: auteur(), aujourdhui: aujourdhui, o: o, moiId: me == null ? null : '${me['id']}');
    if (r.refus != null) return r.refus!.toJson();
    final avant = col.parId(id)!;
    final annuler = col.mettreAJour(id, r.patch!, journaliser: false);
    m.journaliser('Régularisation d’un pointage', 'M10', 'Presence', '$id', {'etat': avant['etat'], 'motifCode': avant['motifCode']},
        {'etat': o['etat'], 'motifCode': r.patch!.containsKey('motifCode') ? r.patch!['motifCode'] : avant['motifCode'], 'motif': o['motif']});
    return {'ok': true, 'annuler': annuler};
  }

  /// L'AVIS DU CHEF DE SERVICE sur un ordre de mission, consigné par un habilité du circuit.
  Map<String, Object?> avisMission(Object? id, Map<String, Object?> o) {
    final col = m.collection('missions');
    final r = avisMissionRh(gestes: _gestes, rec: col.parId(id), role: role, acteur: auteur(), aujourdhui: aujourdhui, o: o);
    if (r.refus != null) return r.refus!.toJson();
    final avant = col.parId(id)!;
    final annuler = col.mettreAJour(id, r.patch!, journaliser: false);
    m.journaliser('Avis du chef de service sur un ordre de mission', 'M10', 'Ordre de mission', '$id', {'avis': avant['avisChefService']},
        {'avis': o['avis'], 'chef': o['chef'], 'motif': o['motif']});
    return {'ok': true, 'avis': o['avis'], 'annuler': annuler};
  }

  /// L'agent RETIRE sa propre proposition tant qu'elle n'est pas tranchée.
  Map<String, Object?> annulerProposition(Object? id) {
    final col = m.collection('propositionsPlanning');
    final me = moi();
    final r = annulerPropositionRh(proposition: col.parId(id), aujourdhui: aujourdhui, moiId: me == null ? null : '${me['id']}');
    if (r.refus != null) return r.refus!.toJson();
    final annuler = col.mettreAJour(id, r.patch!, journaliser: false);
    m.journaliser('Proposition de planning retirée', 'M10', 'propositionsPlanning', '$id', {'etat': 'proposee'}, {'etat': 'annulee'});
    return {'ok': true, 'annuler': annuler};
  }
}
