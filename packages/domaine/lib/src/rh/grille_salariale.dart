/// M10, LOT 2 du module RH (Direction, 24/11/2026) : la GRILLE SALARIALE RÉGLABLE.
///
/// « La grille existe, elle est réglable ; la structure est proposée en expert RH, à valider, SANS montant inventé : le montant de base est saisi par la clinique. »
///
/// Une grille est une VERSION DATÉE (collection de paramètres, jamais écrasée : une nouvelle version porte sa date d'effet) faite de :
///  * des CATÉGORIES ordonnées, chacune avec ses ÉCHELONS ;
///  * un COEFFICIENT RELATIF par échelon (sans unité) ;
///  * une RÈGLE de passage d'échelon par durée (mois dans l'échelon ; absente : pas de passage automatique) ;
///  * la VALEUR DE RÉFÉRENCE saisie par la clinique (valeur du point, ou salaire de base de référence), en francs CFA. Elle n'a AUCUN défaut : vide, tout salaire de grille est
///    « non calculable » (jamais zéro, jamais un montant inventé).
///
/// Le salaire d'une catégorie et d'un échelon = COEFFICIENT × VALEUR DE RÉFÉRENCE, arrondi au franc.
///
/// La STRUCTURE par défaut ([grilleParDefaut]) est une PROPOSITION d'expert RH, marquée « à valider » : six catégories professionnelles ordonnées, des coefficients relatifs
/// progressifs, cinq échelons, un passage biennal et un pas d'échelon de 3 % du coefficient de la catégorie. Aucune de ces valeurs ne vient d'un document de la clinique : la
/// Direction les règle ou les remplace (import du classeur, `jeuGrilleSalariale`).
///
/// Fonctions PURES, sans horloge.
library;

import 'dart:convert';

import 'planning_rh.dart' show RefusRh;

/// Les unités de la valeur de référence.
const String uniteRefPoint = 'point', uniteRefSalaireBase = 'salaire_base';
const Map<String, String> libellesUnitesReference = {
  uniteRefPoint: 'Valeur du point',
  uniteRefSalaireBase: 'Salaire de base de référence (coefficient 100 = ce salaire)',
};

/// Le diviseur appliqué quand l'unité est le salaire de base de référence : le coefficient 100 vaut ce salaire.
const int diviseurSalaireBaseRef = 100;

class EchelonGrille {
  const EchelonGrille(this.rang, this.coefficient);
  final int rang;
  final num coefficient;
  Map<String, Object?> toFiche() => {'rang': rang, 'coefficient': coefficient};
}

class CategorieGrille {
  const CategorieGrille(this.code, this.libelle, this.echelons);
  final String code, libelle;
  final List<EchelonGrille> echelons;
  EchelonGrille? echelon(int rang) => echelons.where((e) => e.rang == rang).firstOrNull;
  Map<String, Object?> toFiche() => {'code': code, 'libelle': libelle, 'echelons': [for (final e in echelons) e.toFiche()]};
}

class GrilleSalariale {
  const GrilleSalariale({
    required this.dateEffet,
    required this.categories,
    this.valeurReference,
    this.uniteReference = uniteRefPoint,
    this.dureeEchelonMois,
    this.aValider = true,
    this.source,
  });

  /// Date d'effet ISO de la version ; `null` : la version d'origine (la proposition par défaut).
  final String? dateEffet;
  final List<CategorieGrille> categories;

  /// La valeur saisie par la clinique, en francs CFA. `null` : non saisie.
  final num? valeurReference;
  final String uniteReference;

  /// Règle de passage d'échelon : nombre de mois passés dans l'échelon avant le suivant ; `null` ou 0 : aucun passage automatique.
  final int? dureeEchelonMois;
  final bool aValider;
  final String? source;

  CategorieGrille? categorie(String code) => categories.where((c) => c.code == code).firstOrNull;

  Map<String, Object?> toFiche() => {
        'dateEffet': dateEffet,
        'valeurReference': valeurReference,
        'uniteReference': uniteReference,
        'dureeEchelonMois': dureeEchelonMois,
        'categories': [for (final c in categories) c.toFiche()],
        'aValider': aValider,
        if (source != null) 'source': source,
      };

  static GrilleSalariale depuisFiche(Map<String, Object?> f) => GrilleSalariale(
        dateEffet: (f['dateEffet'] == null || '${f['dateEffet']}'.isEmpty) ? null : '${f['dateEffet']}'.substring(0, 10),
        valeurReference: f['valeurReference'] is num ? f['valeurReference'] as num : null,
        uniteReference: '${f['uniteReference'] ?? uniteRefPoint}',
        dureeEchelonMois: f['dureeEchelonMois'] is num ? (f['dureeEchelonMois'] as num).toInt() : null,
        aValider: f['aValider'] != false,
        source: f['source'] as String?,
        categories: [
          for (final c in (f['categories'] as List? ?? const []).whereType<Map>())
            CategorieGrille('${c['code']}', '${c['libelle'] ?? c['code']}', [
              for (final e in (c['echelons'] as List? ?? const []).whereType<Map>())
                if (e['rang'] is num && e['coefficient'] is num) EchelonGrille((e['rang'] as num).toInt(), e['coefficient'] as num)
            ])
        ],
      );
}

// --- la proposition d'expert RH (à valider) --------------------------------------------------------------------------------------------------
/// LA STRUCTURE SEMÉE, en JSON (c'est ainsi qu'une version de paramètre voyage, comme `paiBaremeItsSemence`) : six catégories professionnelles ORDONNÉES avec le coefficient relatif de leur
/// échelon 1, cinq échelons, un passage biennal (24 mois) et un pas d'échelon de 3 % du coefficient de la catégorie. PROPOSITION d'expert RH, « à valider » : aucune de ces valeurs ne
/// vient d'un document de la clinique, aucune n'est un montant en francs.
const String grilleStructureSemence = '{"echelons":5,"dureeEchelonMois":24,"pasEchelonPct":3,"categories":['
    '["C1","Personnel d’appui et d’entretien",100],'
    '["C2","Personnel d’exécution qualifié",125],'
    '["C3","Agent technique et administratif",155],'
    '["C4","Agent de maîtrise, infirmier, technicien",195],'
    '["C5","Cadre moyen (infirmier diplômé d’État, sage-femme, technicien supérieur)",250],'
    '["C6","Cadre supérieur (médecin, pharmacien, cadre administratif et financier)",330]]}';

num _arrondi2(num v) => (v * 100).round() / 100;

/// La STRUCTURE par défaut : coefficient d'un échelon = coefficient de la catégorie × (1 + pas × (rang − 1) / 100), arrondi à deux décimales. SANS valeur de référence : la grille
/// est « non calculable » tant que la clinique n'a pas saisi la sienne.
GrilleSalariale grilleParDefaut({String? dateEffet}) {
  final s = jsonDecode(grilleStructureSemence) as Map<String, Object?>;
  final nb = (s['echelons'] as num).toInt();
  final pas = s['pasEchelonPct'] as num;
  return GrilleSalariale(
    dateEffet: dateEffet,
    aValider: true,
    source: 'Proposition d’expert RH, à valider par la Direction (aucun document de la clinique).',
    dureeEchelonMois: (s['dureeEchelonMois'] as num).toInt(),
    categories: [
      for (final c in (s['categories'] as List).cast<List>())
        CategorieGrille('${c[0]}', '${c[1]}', [for (var r = 1; r <= nb; r++) EchelonGrille(r, _arrondi2((c[2] as num) * (1 + pas * (r - 1) / 100)))])
    ],
  );
}

/// La grille EN VIGUEUR à [date] parmi des versions (fiches) : la plus récente dont la date d'effet est ≤ [date] (une date d'effet vide : version d'origine, toujours en vigueur).
/// `null` : aucune version. Rien n'est écrasé : une nouvelle version s'ajoute.
GrilleSalariale? grilleEnVigueur(Iterable<Map<String, Object?>> versions, String date) {
  final d = date.length > 10 ? date.substring(0, 10) : date;
  final candidates = [
    for (final v in versions)
      if (v['statut'] != 'archive' && !grilleRejetee(v) && ((v['dateEffet'] == null || '${v['dateEffet']}'.isEmpty) || '${v['dateEffet']}'.substring(0, 10).compareTo(d) <= 0)) v
  ];
  if (candidates.isEmpty) return null;
  candidates.sort((a, b) => ('${a['dateEffet'] ?? ''}').compareTo('${b['dateEffet'] ?? ''}'));
  return GrilleSalariale.depuisFiche(candidates.last);
}

// --- la décision d'une version proposée (Direction, 25/11/2026) ---------------------------------------------------------------------------------
/// Une version de grille enregistrée (« Nouvelle version », « Modifier » une ligne) est une PROPOSITION ([GrilleSalariale.aValider]) tant qu'aucune décision ne s'y est inscrite. Elle se
/// VALIDE (geste `rh_valider_remuneration`) ou se REJETTE avec un motif, jamais par son auteur. Une version rejetée reste lisible (RG-14) mais n'est plus jamais en vigueur.
const String decisionGrilleValidee = 'validee', decisionGrilleRejetee = 'rejetee';

/// Les seuls champs qu'une décision écrit sur la version (la garde du magasin refuse tout autre changement).
const Set<String> champsDecisionGrille = {'decision', 'aValider', 'validateur', 'dateDecision', 'motifDecision'};

/// La version (fiche) est-elle une proposition en attente de décision ?
bool grilleEstProposition(Map<String, Object?> f) => f['aValider'] != false && '${f['decision'] ?? ''}'.isEmpty && f['statut'] != 'archive';

/// La version (fiche) a-t-elle été rejetée ? Elle n'est alors jamais en vigueur.
bool grilleRejetee(Map<String, Object?> f) => f['decision'] == decisionGrilleRejetee;

/// Contrôle la décision de [valideur] sur la version [fiche] : refus nommés `GESTE_RESERVE`, `VERSION_INTROUVABLE`, `VERSION_DEJA_DECIDEE`, `VALIDATEUR_EST_AUTEUR`, `MOTIF_REQUIS`.
List<RefusRh> controlerDecisionGrille({required Map<String, Object?>? fiche, required bool peutValider, required bool valider, required String valideur, String? motif}) {
  if (!peutValider) {
    return const [RefusRh('GESTE_RESERVE', 'Valider une version de la grille salariale est réservé aux rôles qui détiennent ce droit.', 'Demander à la Direction le geste « rh_valider_remuneration ».')];
  }
  if (fiche == null) return const [RefusRh('VERSION_INTROUVABLE', 'Cette version de la grille n’existe pas.', 'Choisir une version de la liste.')];
  if (!grilleEstProposition(fiche)) {
    return const [RefusRh('VERSION_DEJA_DECIDEE', 'Cette version de la grille n’est pas une proposition en attente : elle a déjà été décidée.', 'Proposer une nouvelle version datée.')];
  }
  if (valideur.trim().toLowerCase() == '${fiche['auteur'] ?? ''}'.trim().toLowerCase()) {
    return const [RefusRh('VALIDATEUR_EST_AUTEUR', 'Le valideur ne peut pas être l’auteur de la version proposée.', 'Faire valider la version par un autre agent habilité.')];
  }
  if (!valider && (motif == null || motif.trim().isEmpty)) return const [RefusRh('MOTIF_REQUIS', 'Un rejet se motive.', 'Écrire le motif du rejet.')];
  return const [];
}

/// Les champs qu'écrit la décision (validée : la version n'est plus « à valider » ; rejetée : elle reste marquée, et sort de la vigueur).
Map<String, Object?> champsDecisionGrilleDe({required bool valider, required String valideur, required String date, String? motif}) => {
      'decision': valider ? decisionGrilleValidee : decisionGrilleRejetee,
      'aValider': !valider,
      'validateur': valideur,
      'dateDecision': date,
      if (motif != null && motif.trim().isNotEmpty) 'motifDecision': motif.trim(),
    };

/// La grille [g] où l'échelon [rang] de la catégorie [categorie] prend le coefficient [coefficient] (et la catégorie le libellé [libelle] s'il est donné) : la base de « Modifier » une ligne,
/// qui enregistre une NOUVELLE VERSION datée (proposition), jamais une réécriture.
GrilleSalariale grilleAvecLigne(GrilleSalariale g, {required String categorie, required int rang, required num coefficient, String? libelle, required String dateEffet}) => GrilleSalariale(
      dateEffet: dateEffet,
      valeurReference: g.valeurReference,
      uniteReference: g.uniteReference,
      dureeEchelonMois: g.dureeEchelonMois,
      aValider: true,
      source: g.source,
      categories: [
        for (final c in g.categories)
          c.code != categorie
              ? c
              : CategorieGrille(c.code, (libelle == null || libelle.trim().isEmpty) ? c.libelle : libelle.trim(), [
                  for (final e in c.echelons) e.rang == rang ? EchelonGrille(rang, coefficient) : e,
                ])
      ],
    );

/// Le résultat d'un calcul de salaire de grille : [montant] nul = NON CALCULABLE ([motif] le dit).
class SalaireGrille {
  const SalaireGrille({this.montant, this.coefficient, this.motif});
  final int? montant;
  final num? coefficient;
  final String? motif;
  bool get calculable => montant != null;
}

/// Le salaire de [categorie] à l'[echelon] : coefficient × valeur de référence, arrondi au franc. Non calculable (jamais zéro) quand la valeur de référence est vide ou nulle, ou que la
/// catégorie ou l'échelon n'existe pas.
SalaireGrille salaireDeGrille(GrilleSalariale g, String categorie, int echelon) {
  final c = g.categorie(categorie);
  if (c == null) return SalaireGrille(motif: 'La catégorie « $categorie » n’existe pas dans la grille.');
  final e = c.echelon(echelon);
  if (e == null) return SalaireGrille(motif: 'L’échelon $echelon n’existe pas dans la catégorie $categorie.');
  final v = g.valeurReference;
  if (v == null || v <= 0) {
    return SalaireGrille(coefficient: e.coefficient, motif: 'Valeur de référence non saisie : la grille n’est pas calculable. La saisir dans les paramètres de la grille.');
  }
  final base = g.uniteReference == uniteRefSalaireBase ? e.coefficient * v / diviseurSalaireBaseRef : e.coefficient * v;
  return SalaireGrille(montant: base.round(), coefficient: e.coefficient);
}

/// L'échelon atteint à [dateRef] par un agent entré à [echelonDepart] le [dateDepart] : un échelon de plus à chaque durée écoulée ([GrilleSalariale.dureeEchelonMois]), borné au
/// dernier échelon de la catégorie. Sans règle de durée, l'échelon de départ est conservé. Les mois sont comptés en mois civils entiers (jour du mois pris en compte).
int echelonAtteint(GrilleSalariale g, String categorie, int echelonDepart, String dateDepart, String dateRef) {
  final c = g.categorie(categorie);
  final duree = g.dureeEchelonMois;
  if (c == null || c.echelons.isEmpty) return echelonDepart;
  final dernier = c.echelons.map((e) => e.rang).reduce((a, b) => a > b ? a : b);
  if (duree == null || duree <= 0) return echelonDepart > dernier ? dernier : echelonDepart;
  final a = DateTime.tryParse(dateDepart.length > 10 ? dateDepart.substring(0, 10) : dateDepart);
  final b = DateTime.tryParse(dateRef.length > 10 ? dateRef.substring(0, 10) : dateRef);
  if (a == null || b == null || b.isBefore(a)) return echelonDepart;
  var mois = (b.year - a.year) * 12 + (b.month - a.month);
  if (b.day < a.day) mois--;
  final r = echelonDepart + mois ~/ duree;
  return r > dernier ? dernier : r;
}

/// Les anomalies d'une grille avant enregistrement (refus nommés). Liste vide : la grille est cohérente. Contrôles : catégories non vides et sans doublon, échelons numérotés de 1
/// sans trou, coefficients strictement positifs et non décroissants dans une catégorie, coefficient de l'échelon 1 non décroissant d'une catégorie à la suivante, valeur de référence
/// (si saisie) strictement positive, durée de passage (si saisie) positive.
List<RefusRh> controlerGrille(GrilleSalariale g) {
  final out = <RefusRh>[];
  if (g.categories.isEmpty) out.add(const RefusRh('GRILLE_VIDE', 'La grille ne porte aucune catégorie.', 'Ajouter au moins une catégorie.'));
  final vus = <String>{};
  num? precedent;
  for (final c in g.categories) {
    if (c.code.trim().isEmpty || !vus.add(c.code.trim().toLowerCase())) {
      out.add(RefusRh('CATEGORIE_DOUBLON', 'Le code de catégorie « ${c.code} » est vide ou en double.', 'Donner à chaque catégorie un code unique.', {'categorie': c.code}));
    }
    if (c.echelons.isEmpty) {
      out.add(RefusRh('ECHELONS_ABSENTS', 'La catégorie ${c.code} ne porte aucun échelon.', 'Ajouter au moins l’échelon 1.', {'categorie': c.code}));
      continue;
    }
    final rangs = c.echelons.map((e) => e.rang).toList()..sort();
    for (var i = 0; i < rangs.length; i++) {
      if (rangs[i] != i + 1) {
        out.add(RefusRh('ECHELONS_NON_CONSECUTIFS', 'Les échelons de la catégorie ${c.code} ne sont pas numérotés de 1 sans trou.', 'Numéroter les échelons 1, 2, 3…', {'categorie': c.code}));
        break;
      }
    }
    final tries = [...c.echelons]..sort((a, b) => a.rang.compareTo(b.rang));
    num? avant;
    for (final e in tries) {
      if (e.coefficient <= 0) {
        out.add(RefusRh('COEFFICIENT_INVALIDE', 'Le coefficient de ${c.code} échelon ${e.rang} doit être strictement positif.', 'Saisir un coefficient supérieur à zéro.', {'categorie': c.code, 'echelon': e.rang}));
      } else if (avant != null && e.coefficient < avant) {
        out.add(RefusRh('COEFFICIENT_DECROISSANT', 'Le coefficient de ${c.code} échelon ${e.rang} est inférieur à celui de l’échelon précédent.', 'Les coefficients ne baissent pas d’un échelon à l’autre.', {'categorie': c.code, 'echelon': e.rang}));
      }
      avant = e.coefficient;
    }
    final premier = tries.first.coefficient;
    if (precedent != null && premier < precedent) {
      out.add(RefusRh('CATEGORIES_DESORDONNEES', 'La catégorie ${c.code} commence plus bas que la précédente.', 'Ordonner les catégories par coefficient croissant.', {'categorie': c.code}));
    }
    precedent = premier;
  }
  final v = g.valeurReference;
  if (v != null && v <= 0) out.add(const RefusRh('VALEUR_REFERENCE_INVALIDE', 'La valeur de référence doit être strictement positive (ou vide).', 'Saisir un montant en francs CFA, ou laisser vide.'));
  final d = g.dureeEchelonMois;
  if (d != null && d < 0) out.add(const RefusRh('DUREE_ECHELON_INVALIDE', 'La durée de passage d’échelon ne peut pas être négative.', 'Saisir un nombre de mois, ou laisser vide.'));
  if (!libellesUnitesReference.containsKey(g.uniteReference)) {
    out.add(RefusRh('UNITE_REFERENCE_INCONNUE', 'L’unité « ${g.uniteReference} » n’existe pas.', 'Choisir la valeur du point ou le salaire de base de référence.'));
  }
  return out;
}

/// La FEUILLE DE CALCUL EXPLIQUÉE : une ligne par catégorie et échelon, avec le coefficient, la formule en clair et le montant (ou « non calculable »).
List<Map<String, Object?>> feuilleCalculGrille(GrilleSalariale g) => [
      for (final c in g.categories)
        for (final e in c.echelons)
          () {
            final s = salaireDeGrille(g, c.code, e.rang);
            final unite = g.uniteReference == uniteRefSalaireBase ? 'salaire de base de référence ÷ $diviseurSalaireBaseRef' : 'valeur du point';
            return <String, Object?>{
              'categorie': c.code,
              'libelleCategorie': c.libelle,
              'echelon': e.rang,
              'coefficient': e.coefficient,
              'formule': 'coefficient ${e.coefficient} × $unite',
              'montant': s.montant,
              'calculable': s.calculable,
              'texte': s.calculable ? '${s.montant}' : 'non calculable',
            };
          }()
    ];
