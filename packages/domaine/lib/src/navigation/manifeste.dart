/// Manifeste de navigation de la maquette (`packages/referentiels/data/manifeste.json`, ENGENDRÉ par `nav.js`) et RUBAN
/// qu'il produit pour un rôle. La navigation est DÉRIVÉE : aucun lien écrit à la main, aucun écran affiché hors droits.
library;

import '../droits/matrice.dart';
import '../droits/gestes_reserves.dart' show DroitsGestes, gestesOrigine, gesteSystemeAdministrer;

class EcranNav {
  const EcranNav(
      {required this.id,
      required this.label,
      required this.icone,
      required this.module,
      required this.moduleLabel,
      required this.domaine,
      required this.hub,
      required this.standalone,
      this.roles,
      this.universel = false,
      this.servant});
  final String id;
  final String label;
  final String? icone;
  final String module;
  final String moduleLabel;
  final String domaine;
  final bool hub;
  final bool standalone;

  /// Rôles que le MANIFESTE ouvre à l'écran (`null` = tous, le `'*'` de la maquette) : l'origine des droits, avant toute surcharge.
  final List<String>? roles;

  /// Écran universel (`m7-besoins`) : ouvert à tout poste, jamais en annulation ; ne rouvre pas un module fermé.
  final bool universel;

  /// Page de saisie : ses droits se résolvent sur le registre qu'elle alimente.
  final String? servant;
}

class RangeeManifeste {
  const RangeeManifeste(
      {required this.domaine,
      required this.code,
      required this.label,
      required this.icone,
      required this.alias,
      required this.secondaire,
      required this.ecrans,
      this.libellesEcrans = const {},
      this.libellesRuban = const {},
      this.auRuban = true});
  final String domaine;
  final String code;
  final String label;
  final String? icone;

  /// Alias : réunit des écrans d'un autre module sans les dupliquer. Secondaire : rangée de plus pour un module existant.
  final bool alias;
  final bool secondaire;
  final List<String> ecrans;

  /// Le libellé que CETTE rangée donne à un écran quand il diffère du canonique (rangées alias : « Référentiel tarifaire public » pour `cfg-tarifs`).
  /// Seul le plan du site l'affiche ; le ruban garde le libellé canonique de l'écran.
  final Map<String, String> libellesEcrans;

  /// Le libellé que le RUBAN donne à un écran de CETTE rangée (le lien « Importation de données IMP » ouvre `imp-accueil`) ; vide pour toutes les rangées de la maquette.
  final Map<String, String> libellesRuban;

  /// `false` : la rangée n'est PAS offerte au ruban (méga-menu) mais reste au manifeste : sa page d'accueil (hub), le plan du site et la recherche la composent toujours (adaptation de navigation
  /// de la Direction, 21/11/2026 : « Importation de données » est un simple lien du ruban, ses écrans restent ceux de la page d'accueil du module).
  final bool auRuban;
}

class DomaineManifeste {
  const DomaineManifeste(this.nom, this.icone);
  final String nom;
  final String? icone;
}

/// Une rangée du ruban APRÈS filtrage par les droits : seuls les écrans que le rôle voit.
class RangeeRuban {
  const RangeeRuban(
      {required this.code,
      required this.label,
      required this.icone,
      required this.hub,
      required this.ecrans,
      this.libellesRuban = const {},
      this.auRuban = true});
  final String code;
  final String label;
  final String? icone;

  /// Identifiant de la page d'accueil du module (cartes de ses écrans).
  final String hub;
  final List<EcranNav> ecrans;

  /// `false` : la rangée n'est pas dessinée au ruban (méga-menu) ; elle reste dans la liste, car la page d'accueil du module et le plan du site la composent.
  final bool auRuban;

  /// Les libellés propres au ruban (écran vers libellé) ; vide sauf adaptation de la Direction.
  final Map<String, String> libellesRuban;
}

class DomaineRuban {
  const DomaineRuban(
      {required this.nom, required this.icone, required this.rangees});
  final String nom;
  final String? icone;
  final List<RangeeRuban> rangees;
  int get nombreEcrans => rangees.fold(0, (n, r) => n + r.ecrans.length);
}

/// Domaines réservés au mode MÈRE : ils n'existent pas sur un poste fileul, quels que soient les droits — sauf leurs rangées qui ne sont pas des modules de la mère
/// ([modulesMere]) : depuis le 08/12/2026 (nuit, réorganisation des rubans arbitrée), « Ce poste » (module CFG) est un méga-menu du ruban « Poste mère » (affiché « Réseau &
/// Poste ») et reste visible sur un fileul comme il l'était dans Système.
const domainesMere = {'Poste mère', 'Relais en ligne'};

/// Les modules propres à la mère (console de la mère, relais) : leurs rangées n'existent jamais sur un poste fileul.
const modulesMere = {'MERE', 'RLS'};

/// Les rangées du module de configuration (CFG) rangées dans un domaine de la mère (« Ce poste ») suivent la règle de l'onglet « Système » : le geste `systeme_administrer`.
const moduleConfiguration = 'CFG';

/// LE RUBAN ET « PARAMÈTRES SYSTÈME » (arbitrage du 05/11/2026), miroir de `N.treeRuban` de la maquette. « Relais en ligne » QUITTE le ruban : ses écrans sont
/// des cartes de hub dans « Paramètres système » (on le retire de l'AFFICHAGE, jamais du manifeste ni des droits). L'onglet « Système » n'est affiché qu'à
/// l'administrateur système et à la Directrice Administrative ; les autres profils retrouvent ce que leurs droits ouvrent par la page de cartes.
const domainesHorsRuban = {'Relais en ligne'};
// Qui voit l'onglet « Système » : le geste réservé `systeme_administrer` (origine : l'administrateur et la DAF), jamais une liste de rôles.

/// Raccourci permanent du ruban (`N.RACCOURCIS`) : ouvre la page d'accueil d'un module, si le rôle en voit au moins un écran.
class RaccourciRuban {
  const RaccourciRuban(
      {required this.court, required this.hub, required this.icone});
  final String court;
  final String hub;
  final String? icone;
}

class Manifeste {
  Manifeste._(this.domaines, this.rangees, this._ecrans, this._raccourcis);
  final List<DomaineManifeste> domaines;
  final List<({String code, String court})> _raccourcis;
  final List<RangeeManifeste> rangees;
  final Map<String, EcranNav> _ecrans;

  factory Manifeste.depuisJson(Map<String, Object?> j) {
    String? s(Object? v) => v == null ? null : '$v';
    final ecrans = <String, EcranNav>{};
    for (final raw in (j['ecrans'] as List)) {
      final e = (raw as Map).cast<String, Object?>();
      ecrans['${e['id']}'] = EcranNav(
        id: '${e['id']}',
        label: '${e['label']}',
        icone: s(e['icone']),
        module: '${e['module']}',
        moduleLabel: '${e['moduleLabel']}',
        domaine: '${e['domaine']}',
        hub: e['hub'] == true,
        standalone: e['standalone'] == true,
        roles: e['roles'] is List ? [for (final r in (e['roles'] as List)) '$r'] : null,
        universel: e['universel'] == true,
        servant: s(e['servant']),
      );
    }
    return Manifeste._(
      [
        for (final d in (j['domaines'] as List))
          DomaineManifeste('${(d as Map)['nom']}', s(d['icone']))
      ],
      [
        for (final raw in (j['modules'] as List))
          () {
            final m = (raw as Map).cast<String, Object?>();
            return RangeeManifeste(
              domaine: '${m['domaine']}',
              code: '${m['code']}',
              label: '${m['label']}',
              icone: s(m['icone']),
              alias: m['alias'] == true,
              secondaire: m['secondaire'] == true,
              ecrans: ((m['ecrans'] ?? const []) as List).cast<String>(),
              libellesEcrans: {
                for (final e in ((m['libellesEcrans'] ?? const {}) as Map).entries) '${e.key}': '${e.value}'
              },
              libellesRuban: {
                for (final e in ((m['libellesRuban'] ?? const {}) as Map).entries) '${e.key}': '${e.value}'
              },
              auRuban: m['auRuban'] != false,
            );
          }(),
      ],
      ecrans,
      [
        for (final r in ((j['raccourcis'] ?? const []) as List))
          (code: '${(r as Map)['code']}', court: '${r['court']}')
      ],
    );
  }

  /// Les raccourcis permanents que ce ruban peut montrer : seulement ceux dont le module a un écran visible.
  List<RaccourciRuban> raccourcis(List<DomaineRuban> ruban) {
    final rangees = ruban.expand((d) => d.rangees).toList();
    return [
      for (final r in _raccourcis)
        if (rangees.any((x) => x.code == r.code))
          RaccourciRuban(
              court: r.court,
              hub: 'hub-${r.code.toLowerCase()}',
              icone: rangees.firstWhere((x) => x.code == r.code).icone),
    ];
  }

  /// Le même manifeste AUGMENTÉ d'écrans qui ne s'écrivent pas au manifeste : les entrées que des DONNÉES engendrent (une spécialité = une fiche, donc un
  /// écran de ruban). [ecrans] s'ajoutent (un identifiant déjà connu est conservé, jamais écrasé) ; [idsRangee] sont ceux que la rangée
  /// [domaine] / [code] / [libelleRangee] porte au ruban — elle est étendue si elle existe, créée sinon (rangée secondaire : le module ne change pas).
  Manifeste avecEcrans(
      {required List<EcranNav> ecrans,
      required String domaine,
      required String code,
      required String libelleRangee,
      String? icone,
      required List<String> idsRangee,
      String? apres}) {
    final tous = {..._ecrans};
    for (final e in ecrans) {
      tous.putIfAbsent(e.id, () => e);
    }
    var trouvee = false;
    final rangees = <RangeeManifeste>[
      for (final r in this.rangees)
        if (r.domaine == domaine && r.code == code && r.label == libelleRangee)
          () {
            trouvee = true;
            return RangeeManifeste(
                domaine: r.domaine,
                code: r.code,
                label: r.label,
                icone: r.icone,
                alias: r.alias,
                secondaire: r.secondaire,
                ecrans: _inserer(r.ecrans, [for (final id in idsRangee) if (!r.ecrans.contains(id)) id], apres),
                libellesEcrans: r.libellesEcrans,
                libellesRuban: r.libellesRuban,
                auRuban: r.auRuban);
          }()
        else
          r
    ];
    if (!trouvee) {
      rangees.add(RangeeManifeste(
          domaine: domaine, code: code, label: libelleRangee, icone: icone, alias: false, secondaire: true, ecrans: [...idsRangee]));
    }
    return Manifeste._(domaines, rangees, tous, _raccourcis);
  }

  /// Le même manifeste SANS les écrans [ids] (build sans jeu : l'écran « Réinitialisation de production » n'existe plus, ni au ruban, ni dans les cartes d'accueil, ni au plan du site, ni à la
  /// recherche : aucune commande ni lien, jamais un bouton grisé). Retrait de l'AFFICHAGE : le code de l'écran et les droits ne sont jamais supprimés (fermeture réversible). Un identifiant inconnu est ignoré.
  Manifeste sansEcrans(Set<String> ids) {
    if (ids.isEmpty || !ids.any(_ecrans.containsKey)) return this;
    return Manifeste._(
        domaines,
        [
          for (final r in rangees)
            RangeeManifeste(
                domaine: r.domaine,
                code: r.code,
                label: r.label,
                icone: r.icone,
                alias: r.alias,
                secondaire: r.secondaire,
                ecrans: [for (final e in r.ecrans) if (!ids.contains(e)) e],
                libellesEcrans: r.libellesEcrans,
                libellesRuban: r.libellesRuban,
                auRuban: r.auRuban)
        ],
        {for (final e in _ecrans.entries) if (!ids.contains(e.key)) e.key: e.value},
        _raccourcis);
  }

  /// Ajoute [nouveaux] à [ecrans] : à la fin, ou juste APRÈS l'écran [apres] quand la rangée le porte (un écran voisin se range à côté de celui dont il dépend).
  static List<String> _inserer(List<String> ecrans, List<String> nouveaux, String? apres) {
    final i = apres == null ? -1 : ecrans.indexOf(apres);
    return i < 0 ? [...ecrans, ...nouveaux] : [...ecrans.sublist(0, i + 1), ...nouveaux, ...ecrans.sublist(i + 1)];
  }

  /// La rangée (non alias) qui porte l'écran [id], ou `null`. Un écran cité par DEUX rangées (« Statistiques RH » : sa rangée « Pilotage RH » et le méga-menu « Pilotage & analyse »,
  /// Direction, 25/11/2026) a pour rangée PROPRE celle qui porte son libellé de module ; à défaut, la première.
  RangeeManifeste? rangeeDe(String id) {
    final propre = _ecrans[id]?.moduleLabel;
    RangeeManifeste? premiere;
    for (final r in rangees) {
      if (r.alias || !r.ecrans.contains(id)) continue;
      if (propre != null && r.label == propre) return r;
      premiere ??= r;
    }
    return premiere;
  }

  EcranNav? ecran(String id) => _ecrans[id];
  Iterable<EcranNav> get tousLesEcrans => _ecrans.values;

  /// Le ruban d'un rôle. `estMere` ouvre les domaines réservés à la mère ; il ne les OUVRE pas aux rôles sans droit :
  /// les droits restent ceux de la matrice.
  /// [gestes] : les gestes réservés en force (fiches `rbac`) ; absent, l'origine du référentiel.
  List<DomaineRuban> ruban(MatriceDroits matrice, String role, {required bool estMere, DroitsGestes? gestes}) => _domainesVisibles(matrice, role, estMere, (d) {
        if (domainesHorsRuban.contains(d)) return false;
        if (d == 'Système') return (gestes ?? gestesOrigine()).peut(role, gesteSystemeAdministrer);
        return true;
      }, rangeeRetenue: (d, r) => !(domainesMere.contains(d) && r.code == moduleConfiguration) || (gestes ?? gestesOrigine()).peut(role, gesteSystemeAdministrer));

  /// Les cartes de « Paramètres système » : les domaines nommés, déjà filtrés par les droits (jamais une carte vers un écran interdit, RG-13) et par le mode
  /// (un poste fileul n'a ni le poste mère ni le relais).
  List<DomaineRuban> cartesParametres(MatriceDroits matrice, String role, {required bool estMere, required Set<String> domaines}) =>
      _domainesVisibles(matrice, role, estMere, domaines.contains);

  List<DomaineRuban> _domainesVisibles(MatriceDroits matrice, String role, bool estMere, bool Function(String) retient,
      {bool Function(String domaine, RangeeManifeste r)? rangeeRetenue}) {
    final out = <DomaineRuban>[];
    for (final d in domaines) {
      if (!retient(d.nom)) continue;
      final rangees = <RangeeRuban>[];
      for (final r in this.rangees.where((r) => r.domaine == d.nom)) {
        // Un poste fileul n'a ni la console de la mère ni le relais ; une autre rangée d'un domaine de la mère (« Ce poste ») lui reste ouverte.
        if (!estMere && domainesMere.contains(d.nom) && (modulesMere.contains(r.code) || r.code != moduleConfiguration)) continue;
        if (rangeeRetenue != null && !rangeeRetenue(d.nom, r)) continue;
        final visibles = [
          for (final id in r.ecrans)
            if (_ecrans[id] != null && matrice.peutVoir(role, id)) _ecrans[id]!,
        ];
        if (visibles.isEmpty) continue;
        rangees.add(RangeeRuban(code: r.code, label: r.label, icone: r.icone, hub: 'hub-${r.code.toLowerCase()}', ecrans: visibles, libellesRuban: r.libellesRuban, auRuban: r.auRuban));
      }
      if (rangees.isNotEmpty) out.add(DomaineRuban(nom: d.nom, icone: d.icone, rangees: rangees));
    }
    return out;
  }
}
