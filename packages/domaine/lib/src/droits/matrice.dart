import '../configuration/cfb_regles.dart' show CfbFermetures;
import '../securite/libelles_roles.dart' show LibellesRoles;

/// Droits d'un rôle sur un écran : voir, éditer, annuler. « Lecture seule » n'est pas un quatrième droit : un écran
/// visible sans droit d'éditer EST en lecture seule.
class Droit {
  const Droit(
      {required this.voir, required this.editer, required this.annuler});
  final bool voir;
  final bool editer;
  final bool annuler;

  static const aucun = Droit(voir: false, editer: false, annuler: false);

  bool get lectureSeule => voir && !editer;

  @override
  bool operator ==(Object other) =>
      other is Droit &&
      other.voir == voir &&
      other.editer == editer &&
      other.annuler == annuler;

  @override
  int get hashCode => Object.hash(voir, editer, annuler);

  @override
  String toString() => 'Droit(voir: $voir, editer: $editer, annuler: $annuler)';
}

/// Matrice EFFECTIVE rôle × écran, lue depuis `packages/rbac/data/rbac.json` (ENGENDRÉE par la maquette, jamais saisie).
///
/// Règle d'or, inverse de celle de la maquette pour un rôle sans fiche : ici **tout ce qui n'est pas listé est refusé**.
/// La matrice extraite est déjà résolue (surcharges d'écran, modules, écrans universels) ; ce moteur ne recalcule rien.
class MatriceDroits {
  MatriceDroits._(this._parRole, this._archives, this._libelles, this._accueils,
      [this.rolesBruts = const [], this.fermetures]);

  /// Assemblage public pour la SUPERPOSITION à chaud (`superposerDroits`, `a_chaud.dart`) : la matrice y est recalculée, jamais relue du JSON.
  MatriceDroits.assemblee(
      {required Map<String, Map<String, Droit>> parRole,
      required Set<String> archives,
      required Map<String, String> libelles,
      required Map<String, String> accueils,
      required List<Map<String, Object?>> rolesBruts,
      required CfbFermetures fermetures})
      : this._(parRole, archives, libelles, accueils, rolesBruts, fermetures);

  /// Les rôles tels que `rbac.json` les porte (libellés d'origine compris) : la base de la superposition.
  final List<Map<String, Object?>> rolesBruts;

  /// Les activités fermées en vigueur (`modulesActifs`). `null` = matrice engendrée seule : les fermetures sont déjà cuites dans le JSON.
  final CfbFermetures? fermetures;

  /// L'écran est-il ouvert (aucune activité fermée ne le retire) ? Sans fermetures connues, tout est réputé ouvert.
  bool ecranActif(String id, String module) => fermetures?.ecranActif(id, module) ?? true;

  final Map<String, Map<String, Droit>> _parRole;
  final Set<String> _archives;
  final Map<String, String> _libelles;
  final Map<String, String> _accueils;

  /// `json` = contenu décodé de `rbac.json`.
  factory MatriceDroits.depuisJson(Map<String, Object?> json) {
    final roles = (json['roles'] as List? ?? const []).cast<Map>();
    final parRole = <String, Map<String, Droit>>{};
    final brut = (json['parRole'] as Map? ?? const {}).cast<String, Object?>();
    brut.forEach((role, ecrans) {
      parRole[role] = {
        for (final e in (ecrans as Map).entries)
          '${e.key}': () {
            final t = (e.value as List).cast<num>();
            return Droit(
                voir: t[0] != 0, editer: t[1] != 0, annuler: t[2] != 0);
          }(),
      };
    });
    return MatriceDroits._(
      parRole,
      {
        for (final r in roles)
          if (r['archive'] == true) '${r['id']}'
      },
      {for (final r in roles) '${r['id']}': '${r['label']}'},
      {
        for (final r in roles)
          if (r['home'] != null) '${r['id']}': '${r['home']}'
      },
      [for (final r in roles) r.cast<String, Object?>()],
    );
  }

  /// La même matrice avec des écrans DÉRIVÉS : chaque écran de [modeles] (`nouvel écran → écran modèle`) reçoit, pour chaque rôle, EXACTEMENT les droits que
  /// ce rôle a sur son modèle. Un écran que des données engendrent (une spécialité) n'a ainsi aucun droit propre à écrire ni à oublier : il suit celui d'un
  /// écran du manifeste, surcharges et fermetures de module comprises (la matrice reçue est déjà la matrice EN FORCE). Un rôle sans droit sur le
  /// modèle n'en a pas sur le dérivé : aucun écran ne s'ouvre à un rôle qui n'a pas le module.
  MatriceDroits avecDroitsDerives(Map<String, String> modeles) {
    final parRole = <String, Map<String, Droit>>{};
    _parRole.forEach((role, ecrans) {
      final nouveau = {...ecrans};
      modeles.forEach((derive, modele) {
        final d = ecrans[modele];
        if (d != null && d.voir) {
          nouveau[derive] = d;
        } else {
          // Un rôle qui perd le droit sur le modèle (décision à chaud) perd aussi l'écran dérivé : jamais un droit resté d'une dérivation précédente.
          nouveau.remove(derive);
        }
      });
      parRole[role] = nouveau;
    });
    return MatriceDroits._(parRole, _archives, _libelles, _accueils, rolesBruts, fermetures);
  }

  /// Un écran DÉRIVÉ de PLUSIEURS écrans modèles (par ordre de priorité) : pour chaque rôle, les droits du PREMIER modèle qu'il voit ; un rôle qui n'en voit aucun n'a pas le dérivé. C'est l'union
  /// des lectures (« Consultations » ou « Tarifs et prix ») : [avecDroitsDerives] appelé deux fois retirerait au second passage ce que le premier a accordé.
  MatriceDroits avecDroitDeriveDeModeles(String derive, List<String> modeles) {
    final parRole = <String, Map<String, Droit>>{};
    _parRole.forEach((role, ecrans) {
      final nouveau = {...ecrans};
      nouveau.remove(derive);
      for (final modele in modeles) {
        final d = ecrans[modele];
        if (d != null && d.voir) {
          nouveau[derive] = d;
          break;
        }
      }
      parRole[role] = nouveau;
    });
    return MatriceDroits._(parRole, _archives, _libelles, _accueils, rolesBruts, fermetures);
  }

  /// Sur [ecran], tout rôle qui ÉDITE reçoit aussi ANNULER (archiver) : un registre où « qui écrit archive » (Direction, 01/12/2026, documents comptables numérisés). Un rôle qui ne fait
  /// que LIRE reste en lecture ; un rôle sans l'écran ne le reçoit pas. Aucun nom de rôle : la matrice reçue (en force, fiches de rôle comprises) décide qui édite.
  MatriceDroits avecAnnulationPourQuiEdite(String ecran) {
    final parRole = <String, Map<String, Droit>>{};
    _parRole.forEach((role, ecrans) {
      final nouveau = {...ecrans};
      final d = ecrans[ecran];
      if (d != null && d.voir && d.editer && !d.annuler) nouveau[ecran] = const Droit(voir: true, editer: true, annuler: true);
      parRole[role] = nouveau;
    });
    return MatriceDroits._(parRole, _archives, _libelles, _accueils, rolesBruts, fermetures);
  }

  /// Les rôles de [roles] reçoivent la LECTURE de [ecran] s'ils ne l'ont pas déjà (ce qu'ils ont de plus, éditer ou annuler, est conservé) : un écran OUVERT PAR UN GESTE RÉSERVÉ (le pharmacien qui
  /// valide les bons de retour lit l'écran des bons sans ouvrir le reste de la caisse). Un rôle inconnu de la matrice est ignoré.
  MatriceDroits avecLectureAccordee(String ecran, Iterable<String> roles) {
    final sel = roles.toSet();
    final parRole = <String, Map<String, Droit>>{};
    _parRole.forEach((role, ecrans) {
      final nouveau = {...ecrans};
      if (sel.contains(role) && !(ecrans[ecran]?.voir ?? false)) nouveau[ecran] = const Droit(voir: true, editer: false, annuler: false);
      parRole[role] = nouveau;
    });
    return MatriceDroits._(parRole, _archives, _libelles, _accueils, rolesBruts, fermetures);
  }

  /// [ecran] n'est ouvert QU'aux rôles de [roles] (droit complet pour eux, aucun droit pour les autres, même s'ils en avaient par dérivation de son écran modèle) : un écran réservé à un geste
  /// (les paramètres de caisse).
  MatriceDroits avecEcranReserveAuxRoles(String ecran, Iterable<String> roles) {
    final sel = roles.toSet();
    final parRole = <String, Map<String, Droit>>{};
    _parRole.forEach((role, ecrans) {
      final nouveau = {...ecrans};
      if (sel.contains(role)) {
        nouveau[ecran] = const Droit(voir: true, editer: true, annuler: false);
      } else {
        nouveau.remove(ecran);
      }
      parRole[role] = nouveau;
    });
    return MatriceDroits._(parRole, _archives, _libelles, _accueils, rolesBruts, fermetures);
  }

  /// La matrice BORNÉE au profil d'un poste (24/11/2026) : un poste appairé à un profil n'ouvre que les écrans que la matrice accorde à ce rôle, quel que soit l'agent connecté. Chaque rôle
  /// garde l'INTERSECTION de ses droits et de ceux du profil (voir, éditer, annuler). Un profil inconnu ou sans aucun écran (rôle archivé) ne borne rien : un poste ne devient jamais inutilisable
  /// par un profil que la matrice a vidé ; l'appairage à un rôle archivé est refusé en amont.
  MatriceDroits borneeAuProfil(String profil) {
    final p = _parRole[profil];
    if (p == null || p.values.every((d) => !d.voir)) return this;
    final parRole = <String, Map<String, Droit>>{};
    _parRole.forEach((role, ecrans) {
      final nouveau = <String, Droit>{};
      ecrans.forEach((ecran, d) {
        final lim = p[ecran];
        if (lim == null || !lim.voir) return;
        nouveau[ecran] = Droit(voir: d.voir, editer: d.editer && lim.editer, annuler: d.annuler && lim.annuler);
      });
      parRole[role] = nouveau;
    });
    return MatriceDroits._(parRole, _archives, _libelles, _accueils, rolesBruts, fermetures);
  }

  /// Les identifiants des rôles que la matrice connaît (archivés compris).
  Iterable<String> get roles => _parRole.keys;

  /// Un rôle archivé n'ouvre aucune session (RG-14) : il n'a jamais d'écran.
  bool estArchive(String role) => _archives.contains(role);

  bool roleConnu(String role) => _libelles.containsKey(role);

  /// Le libellé AFFICHÉ d'un rôle connu : le réglage des libellés de rôle (point E, 09/12/2026, `LibellesRoles`) quand il le nomme, sinon celui de la matrice. `null` : rôle inconnu.
  String? libelle(String role) => _libelles.containsKey(role) ? (LibellesRoles.de(role) ?? _libelles[role]) : null;

  /// Page d'accueil du rôle (`home` de la maquette), si elle existe.
  String? accueil(String role) => _accueils[role];

  /// Les cases de la matrice engendrée pour un rôle (copie), sans le filtre de l'archivage : la base de la superposition.
  Map<String, Droit> parRoleBrut(String role) => {...?_parRole[role]};

  Droit droit(String role, String ecran) {
    if (estArchive(role)) return Droit.aucun;
    return _parRole[role]?[ecran] ?? Droit.aucun;
  }

  bool peutVoir(String role, String ecran) => droit(role, ecran).voir;
  bool peutEditer(String role, String ecran) =>
      droit(role, ecran).voir && droit(role, ecran).editer;
  bool peutAnnuler(String role, String ecran) =>
      droit(role, ecran).voir && droit(role, ecran).annuler;

  /// Écrans que le rôle voit — c'est exactement ce que la navigation a le droit d'afficher.
  Set<String> ecransVisibles(String role) {
    if (estArchive(role)) return const {};
    return {
      for (final e in (_parRole[role] ?? const <String, Droit>{}).entries)
        if (e.value.voir) e.key
    };
  }
}
