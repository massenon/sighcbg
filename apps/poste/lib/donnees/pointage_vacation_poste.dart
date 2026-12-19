import 'package:sigh_domaine/sigh_domaine.dart';

import '../core/service_parametres.dart';
import 'gestes_magasin.dart';
import 'magasin.dart';
import 'planning_rh_poste.dart';

/// Le pointage rapproché des vacations au poste (Direction, 23/11/2026) : la colle entre `packages/domaine/lib/src/rh/pointage_vacation.dart` et le magasin. Aucune règle ici : les
/// tolérances, le seuil et la majoration se LISENT en base (`planning.pointage*`, versionnés par date, bornés par la définition), le calendrier de l'agent est celui du planning
/// (régime de la catégorie, dérogation, planning personnalisé appliqué : `calendrierAgentRh`), les écarts et l'export sont ceux du domaine. Seules les vacations VALIDÉES se
/// rapprochent (RG-11) ; une présence non validée est visible mais ne compte pas.
class PointageVacationPoste {
  PointageVacationPoste(this.m, {required this.auteur, required this.role, DateTime Function()? horloge, this.gestesEnForce}) : _horloge = horloge ?? DateTime.now;
  final Magasin m;
  final String Function() auteur;
  final String role;
  final DroitsGestes Function()? gestesEnForce;
  final DateTime Function() _horloge;

  String get aujourdhui => parametreDateIso(_horloge());
  ServiceParametres get _service => serviceParametres(m, auteur: auteur, horloge: _horloge);
  DroitsGestes get _gestes => gestesEnForce?.call() ?? gestesDuMagasin(m);

  PlanningRhPoste get _planning => PlanningRhPoste(m, auteur: auteur, role: role, horloge: _horloge, gestesEnForce: gestesEnForce);

  /// Les règles en vigueur aujourd'hui : quatre entiers lus en base, bornés par leur définition (hors bornes ou illisible : le défaut semé).
  ReglesPointageVacation regles() {
    int lire(String cle) => seuilEntierDe(cle, _service.valeur(cle, aujourdhui));
    return reglesPointage(
        toleranceRetard: lire(clePointageToleranceRetard),
        toleranceDepart: lire(clePointageToleranceDepart),
        seuilHeuresSup: lire(clePointageSeuilHeuresSup),
        majoration: lire(clePointageMajoration));
  }

  /// Les services du personnel actif (pour le filtre).
  List<String> services() {
    final s = <String>{for (final e in m.collection('personnel').actives) if ('${e['service'] ?? ''}'.isNotEmpty) '${e['service']}'}.toList()..sort();
    return s;
  }

  /// Les écarts de pointage de [du] à [au] (AAAA-MM-JJ), pour les agents actifs du [service] (tous si vide).
  List<EcartPointage> ecarts(String du, String au, {String? service}) {
    final r = regles();
    final planning = _planning;
    final vacations = <Object?, List<Fiche>>{};
    for (final v in m.collection('planning').actives) {
      if (!vacationCompteRh(v)) continue;
      (vacations[v['employeId']] ??= []).add(v);
    }
    final conges = <Object?, List<Fiche>>{};
    for (final x in m.collection('conges').actives) {
      (conges[x['employeId']] ??= []).add(x);
    }
    final presences = <Object?, List<Fiche>>{};
    for (final p in m.collection('presences').actives) {
      final d = '${p['date']}';
      if (d.compareTo(du) < 0 || d.compareTo(au) > 0) continue;
      (presences[p['employeId']] ??= []).add(p);
    }
    final out = <EcartPointage>[];
    for (final agent in m.collection('personnel').actives) {
      if (service != null && service.isNotEmpty && agent['service'] != service) continue;
      final id = agent['id'];
      final jours = calendrierAgentRh(
          vacations: vacations[id] ?? const [], conges: conges[id] ?? const [], regimeDe: (d) => planning.regimeALaDate(agent, d), du: du, au: au);
      out.addAll(ecartsPointageAgent(
          agentId: '$id', service: agent['service'] as String?, jours: jours, presencesAgent: presences[id] ?? const [], regles: r, aujourdhui: aujourdhui));
    }
    return out;
  }

  /// Les bornes d'un mois (`annee`, `mois` de 1 à 12).
  ({String du, String au}) bornesMois(int annee, int mois) => bornesVuePlanningRh('mois', DateTime.utc(annee, mois, 1));

  /// L'EXPORT des heures supplémentaires du mois vers la paie : les déclarations du registre des heures (non validées) sont créées ou mises à jour ; la validation reste celle de la
  /// paie. Rend `{ok, crees, misesAJour, ignores}` ou le refus nommé. Journalisé (RG-12).
  Map<String, Object?> exporterVersPaie(int annee, int mois, {String? service}) {
    final b = bornesMois(annee, mois);
    final lignes = ecarts(b.du, b.au, service: service);
    final ids = <String>{for (final e in lignes) e.agentId};
    final syntheses = [for (final id in ids) synthesePointageAgent(id, lignes)];
    final periode = paiPeriodeLibelle(annee, mois - 1);
    final col = m.collection('heuresSup');
    final crees = <Fiche>[];
    String reference() => numeroSuivant('paie.heures-sup', date: _horloge(), existants: [...col.toutes, ...crees]);
    final r = exporterHeuresVersPaie(
        role: role, syntheses: syntheses, periode: periode, personnel: m.collection('personnel').actives, existantes: col.actives, regles: regles(), reference: () {
      final ref = reference();
      crees.add({'reference': ref});
      return ref;
    }, gestes: _gestes);
    if (r.refus != null) return r.refus!.toJson();
    for (final c in r.creations) {
      col.inserer(c, prefixe: 'HEU');
    }
    for (final x in r.mises) {
      col.mettreAJour(x.id, x.champs);
    }
    if (r.creations.isNotEmpty || r.mises.isNotEmpty) {
      m.journaliser('Heures du pointage proposées à la paie', 'M10', 'pointage', periode, null,
          {'periode': periode, 'service': service, 'creees': r.creations.length, 'misesAJour': r.mises.length, 'ignorees': r.ignores.length});
    }
    return {
      'ok': true,
      'periode': periode,
      'crees': r.creations.length,
      'misesAJour': r.mises.length,
      'ignores': [for (final i in r.ignores) {'agentId': i.agentId, 'code': i.code, 'motif': i.motif}],
    };
  }

  /// Le point d'entrée d'un lecteur : écrit la présence « à valider » d'une ligne déposée, ou rend le refus nommé. Le logiciel ne lit aucun lecteur (matériel inconnu).
  Map<String, Object?> deposerLigneLecteur(Map<String, Object?> ligne) {
    final mat = '${ligne['matricule'] ?? ''}';
    final agent = m.collection('personnel').actives.where((e) => e['id'] == ligne['employeId'] || (mat.isNotEmpty && e['matricule'] == mat)).firstOrNull;
    final r = lignePointageDeLecteur(ligne: ligne, agent: agent, aujourdhui: aujourdhui, acteur: auteur());
    if (r.refus != null) return r.refus!.toJson();
    final f = m.collection('presences').inserer(r.presence!, prefixe: 'PRE').fiche;
    return {'ok': true, 'presenceId': f['id']};
  }
}
