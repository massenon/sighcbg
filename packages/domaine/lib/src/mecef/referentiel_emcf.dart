/// LE RÉFÉRENTIEL e-MCF (Direction, 24/11/2026, « rien ne doit rester en dur ») : les énumérations du protocole e-MCF de la DGI du Bénin (types de facture, groupes de taxe, groupes d'AIB, modes de
/// paiement) ne sont PLUS des constantes du code. Elles vivent en base (collection [mecefCollectionReferentiel]), une fiche par VERSION DATÉE (`dateEffet`), « source : API e-MCF de la DGI, à valider » :
/// la graine est livrée en DONNÉES (`apps/poste/assets/donnees/jeu/referentielsEmcf.json`), la mère l'écrit puis la diffuse (relais, fileuls) comme toute configuration, et elle se met à jour depuis les
/// points d'accès `taxGroups`, `invoiceTypes` et `paymentTypes` de l'e-MCF ([ReferentielEmcf.depuisReponsesApi], [AdaptateurMecefEmcfRest.lireReferentiel]) dès que le jeton de la DGI est fourni.
/// Les adaptateurs reçoivent le référentiel PAR INJECTION ; une valeur hors référentiel est refusée par un refus nommé (`TYPE_FACTURE_INCONNU`, `GROUPE_TAXE_INCONNU`, `GROUPE_AIB_INCONNU`,
/// `MODE_PAIEMENT_INCONNU`). Ce fichier ne porte AUCUN code de la DGI.
library;

import 'montants.dart' show RefusMecef;

/// La collection du magasin (configuration de la clinique, diffusée par la mère, conservée au vidage du jeu).
const String mecefCollectionReferentiel = 'referentielsEmcf';

/// Les refus nommés d'une valeur hors référentiel.
const String mecefCodeTypeInconnu = 'TYPE_FACTURE_INCONNU';
const String mecefCodeGroupeTaxeInconnu = 'GROUPE_TAXE_INCONNU';
const String mecefCodeGroupeAibInconnu = 'GROUPE_AIB_INCONNU';
const String mecefCodeModeInconnu = 'MODE_PAIEMENT_INCONNU';

/// La mention de source de toute version issue de l'API de la DGI : rien n'est affirmé au-delà (aucun accès de test obtenu au 24/11/2026).
const String mecefSourceReferentiel = 'API e-MCF de la DGI, à valider';

/// Une entrée d'une énumération : le CODE échangé avec la DGI, un libellé d'affichage, et pour un type de facture l'indicateur « avoir » (exige la référence de la facture d'origine).
class EntreeEmcf {
  const EntreeEmcf(this.code, {this.libelle = '', this.avoir = false, this.archive = false});
  final String code;
  final String libelle;
  final bool avoir;

  /// Une entrée ARCHIVÉE (RG-14, 10/12/2026) : elle n'est plus proposée ni acceptée, mais reste écrite dans la version (lisible, restaurable).
  final bool archive;

  Map<String, Object?> toJson() => {'code': code, if (libelle.isNotEmpty) 'libelle': libelle, if (avoir) 'avoir': true, if (archive) 'archive': true};

  EntreeEmcf avec({String? libelle, bool? avoir, bool? archive}) =>
      EntreeEmcf(code, libelle: libelle ?? this.libelle, avoir: avoir ?? this.avoir, archive: archive ?? this.archive);

  static EntreeEmcf? lire(Object? o) {
    if (o is String) return o.trim().isEmpty ? null : EntreeEmcf(o.trim());
    if (o is! Map) return null;
    final c = '${o['code'] ?? ''}'.trim();
    if (c.isEmpty) return null;
    return EntreeEmcf(c, libelle: '${o['libelle'] ?? ''}', avoir: o['avoir'] == true, archive: o['archive'] == true);
  }
}

/// Les quatre listes du référentiel, par clé de fiche, avec leur libellé d'écran.
const Map<String, String> mecefListesReferentiel = {
  'typesFacture': 'Types de facture',
  'groupesTaxe': 'Groupes de taxe',
  'groupesAib': 'Groupes d’AIB',
  'modesPaiement': 'Modes de paiement',
};

/// Les listes qui ne peuvent pas rester sans entrée active (un référentiel sans type, sans groupe de taxe ou sans mode n'est pas lisible) ; les groupes d'AIB peuvent être vides.
const Set<String> mecefListesReferentielObligatoires = {'typesFacture', 'groupesTaxe', 'modesPaiement'};

/// Une VERSION du référentiel e-MCF.
class ReferentielEmcf {
  const ReferentielEmcf({
    required this.dateEffet,
    required this.typesFacture,
    required this.groupesTaxe,
    required this.groupesAib,
    required this.modesPaiement,
    this.source = mecefSourceReferentiel,
    this.aValider = true,
    this.id = '',
    this.archivees = const {},
  });

  /// Les entrées ARCHIVÉES de chaque liste (clé de [mecefListesReferentiel]) : écrites dans la fiche, jamais proposées ni acceptées.
  final Map<String, List<EntreeEmcf>> archivees;

  /// Les entrées ACTIVES d'une liste (clé de [mecefListesReferentiel]).
  List<EntreeEmcf> liste(String cle) => switch (cle) {
        'typesFacture' => typesFacture,
        'groupesTaxe' => groupesTaxe,
        'groupesAib' => groupesAib,
        'modesPaiement' => modesPaiement,
        _ => const [],
      };

  /// La même version, avec une liste remplacée (actives puis archivées), ou une autre date, source, validation.
  ReferentielEmcf copie({String? cle, List<EntreeEmcf>? actives, List<EntreeEmcf>? archives, String? dateEffet, String? source, bool? aValider, String? id}) => ReferentielEmcf(
        id: id ?? this.id,
        dateEffet: dateEffet ?? this.dateEffet,
        typesFacture: cle == 'typesFacture' && actives != null ? actives : typesFacture,
        groupesTaxe: cle == 'groupesTaxe' && actives != null ? actives : groupesTaxe,
        groupesAib: cle == 'groupesAib' && actives != null ? actives : groupesAib,
        modesPaiement: cle == 'modesPaiement' && actives != null ? actives : modesPaiement,
        source: source ?? this.source,
        aValider: aValider ?? this.aValider,
        archivees: cle != null && archives != null ? {...archivees, cle: archives} : archivees,
      );

  /// Identifiant de la fiche (vide pour une version non encore écrite).
  final String id;

  /// AAAA-MM-JJ : la version s'applique à partir de cette date.
  final String dateEffet;
  final List<EntreeEmcf> typesFacture;
  final List<EntreeEmcf> groupesTaxe;
  final List<EntreeEmcf> groupesAib;
  final List<EntreeEmcf> modesPaiement;
  final String source;
  final bool aValider;

  List<String> get codesTypesFacture => [for (final e in typesFacture) e.code];
  List<String> get codesGroupesTaxe => [for (final e in groupesTaxe) e.code];
  List<String> get codesGroupesAib => [for (final e in groupesAib) e.code];
  List<String> get codesModesPaiement => [for (final e in modesPaiement) e.code];

  bool typeConnu(String t) => typesFacture.any((e) => e.code == t);

  /// Le type est-il un avoir (exige la référence de la facture d'origine) ? Faux pour un type inconnu.
  bool estAvoir(String t) => typesFacture.any((e) => e.code == t && e.avoir);

  RefusMecef? refuserType(String t) => typeConnu(t)
      ? null
      : RefusMecef(mecefCodeTypeInconnu, 'Type de facture hors référentiel e-MCF : $t.', 'Choisir un type du référentiel e-MCF (${codesTypesFacture.join(', ')}).');
  RefusMecef? refuserGroupeTaxe(String g) => codesGroupesTaxe.contains(g)
      ? null
      : RefusMecef(mecefCodeGroupeTaxeInconnu, 'Groupe de taxe hors référentiel e-MCF : $g.', 'Choisir un groupe du référentiel e-MCF (${codesGroupesTaxe.join(', ')}).');
  RefusMecef? refuserGroupeAib(String g) => codesGroupesAib.contains(g)
      ? null
      : RefusMecef(mecefCodeGroupeAibInconnu, 'Groupe d’AIB hors référentiel e-MCF : $g.', 'Choisir un groupe d’AIB du référentiel e-MCF (${codesGroupesAib.join(', ')}), ou aucun.');
  RefusMecef? refuserMode(String m) => codesModesPaiement.contains(m)
      ? null
      : RefusMecef(mecefCodeModeInconnu, 'Mode de paiement hors référentiel e-MCF : $m.', 'Choisir un mode du référentiel e-MCF (${codesModesPaiement.join(', ')}).');

  /// La fiche à écrire dans [mecefCollectionReferentiel] (une version datée ; une version écrite ne se réécrit pas, on en ajoute une).
  Map<String, Object?> toFiche({required String id, String? origine}) => {
        'id': id,
        'statut': 'actif',
        'dateEffet': dateEffet,
        'source': source,
        'aValider': aValider,
        if (origine != null) 'origine': origine,
        'typesFacture': [for (final e in [...typesFacture, ...?archivees['typesFacture']]) e.toJson()],
        'groupesTaxe': [for (final e in [...groupesTaxe, ...?archivees['groupesTaxe']]) e.toJson()],
        'groupesAib': [for (final e in [...groupesAib, ...?archivees['groupesAib']]) e.toJson()],
        'modesPaiement': [for (final e in [...modesPaiement, ...?archivees['modesPaiement']]) e.toJson()],
      };

  /// Les entrées ACTIVES d'une liste de fiche (une entrée archivée n'est ni proposée ni acceptée).
  static List<EntreeEmcf> _liste(Object? o) => [
        for (final x in (o is List ? o : const []))
          if (EntreeEmcf.lire(x) case final e? when !e.archive) e
      ];

  static List<EntreeEmcf> _archivees(Object? o) => [
        for (final x in (o is List ? o : const []))
          if (EntreeEmcf.lire(x) case final e? when e.archive) e
      ];

  /// Relit une fiche ; `null` si elle est illisible (une énumération vide ou une date absente ne fait pas un référentiel).
  static ReferentielEmcf? depuisFiche(Map<String, Object?> f) {
    final r = ReferentielEmcf(
      id: '${f['id'] ?? ''}',
      dateEffet: '${f['dateEffet'] ?? ''}',
      typesFacture: _liste(f['typesFacture']),
      groupesTaxe: _liste(f['groupesTaxe']),
      groupesAib: _liste(f['groupesAib']),
      modesPaiement: _liste(f['modesPaiement']),
      source: '${f['source'] ?? mecefSourceReferentiel}',
      aValider: f['aValider'] != false,
      archivees: {
        for (final k in mecefListesReferentiel.keys)
          if (_archivees(f[k]).isNotEmpty) k: _archivees(f[k])
      },
    );
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(r.dateEffet)) return null;
    if (r.typesFacture.isEmpty || r.groupesTaxe.isEmpty || r.modesPaiement.isEmpty) return null;
    return r;
  }

  /// La version EN VIGUEUR à [date] (AAAA-MM-JJ) : la plus récente dont la date d'effet n'est pas postérieure, parmi les fiches non archivées. `null` si aucune : le
  /// référentiel n'est alors pas lisible et le caller refuse en le disant (jamais un repli sur une constante).
  static ReferentielEmcf? enVigueur(Iterable<Map<String, Object?>> fiches, String date) {
    ReferentielEmcf? meilleur;
    for (final f in fiches) {
      if (f['statut'] == 'archive') continue;
      final r = depuisFiche(f);
      if (r == null || r.dateEffet.compareTo(date) > 0) continue;
      if (meilleur == null || r.dateEffet.compareTo(meilleur.dateEffet) >= 0) meilleur = r;
    }
    return meilleur;
  }

  /// MISE À JOUR depuis les réponses de l'API : `taxGroups` (les taux par groupe, clés `a` à `f`, `aibA`, `aibB`), `invoiceTypes` et `paymentTypes` (liste de codes, de
  /// `{code|type|name|value, description}` ou table code → libellé : la spécification ne fixe pas la forme, elle est lue avec tolérance). Les libellés, l'indicateur « avoir » des types
  /// déjà connus de [base] sont CONSERVÉS (l'API ne les donne pas). Rend `null` si une réponse est illisible ou vide (rien n'est alors écrit).
  static ReferentielEmcf? depuisReponsesApi({
    required Object? taxGroups,
    required Object? invoiceTypes,
    required Object? paymentTypes,
    required String dateEffet,
    ReferentielEmcf? base,
  }) {
    final taxes = <String>[];
    final aib = <String>[];
    if (taxGroups is Map) {
      for (final k in taxGroups.keys) {
        final cle = '$k';
        final m = RegExp(r'^aib([A-Za-z])$').firstMatch(cle);
        if (m != null) {
          aib.add(m.group(1)!.toUpperCase());
        } else if (RegExp(r'^[A-Za-z]$').hasMatch(cle)) {
          taxes.add(cle.toUpperCase());
        }
      }
    }
    final types = _codesDeApi(invoiceTypes);
    final modes = _codesDeApi(paymentTypes);
    if (taxes.isEmpty || types.isEmpty || modes.isEmpty) return null;
    List<EntreeEmcf> reprendre(List<(String, String)> lus, List<EntreeEmcf>? connues) => [
          for (final (code, libelle) in lus)
            () {
              final k = connues?.where((e) => e.code == code);
              final a = (k == null || k.isEmpty) ? null : k.first;
              return EntreeEmcf(code, libelle: a?.libelle.isNotEmpty == true ? a!.libelle : libelle, avoir: a?.avoir ?? false);
            }()
        ];
    return ReferentielEmcf(
      dateEffet: dateEffet,
      typesFacture: reprendre(types, base?.typesFacture),
      groupesTaxe: reprendre([for (final t in taxes) (t, '')], base?.groupesTaxe),
      groupesAib: reprendre([for (final t in aib) (t, '')], base?.groupesAib),
      modesPaiement: reprendre(modes, base?.modesPaiement),
    );
  }

  static List<(String, String)> _codesDeApi(Object? o) {
    final out = <(String, String)>[];
    if (o is Map) {
      // Une table code → libellé ; les champs d'erreur de la DGI ne sont pas des codes.
      for (final e in o.entries) {
        final k = '${e.key}';
        if (k == 'errorCode' || k == 'errorDesc') continue;
        out.add((k, e.value is String ? e.value as String : ''));
      }
      return out;
    }
    if (o is! List) return out;
    for (final x in o) {
      if (x is String) {
        if (x.trim().isNotEmpty) out.add((x.trim(), ''));
      } else if (x is Map) {
        String? c;
        for (final k in const ['code', 'type', 'name', 'value', 'id']) {
          final v = x[k];
          if (v is String && v.trim().isNotEmpty) {
            c = v.trim();
            break;
          }
        }
        if (c == null) continue;
        final d = x['description'] ?? x['label'] ?? x['libelle'];
        out.add((c, d is String ? d : ''));
      }
    }
    return out;
  }
}

/// Ce que rend une modification du référentiel (au poste, sur une copie de travail : rien n'est écrit avant « Enregistrer la nouvelle version »).
class ResultatReferentielEmcf {
  const ResultatReferentielEmcf.ok(ReferentielEmcf this.referentiel) : refus = null;
  const ResultatReferentielEmcf.refus(RefusMecef this.refus) : referentiel = null;
  final ReferentielEmcf? referentiel;
  final RefusMecef? refus;
  bool get ok => referentiel != null;
}

/// MODIFIER LE RÉFÉRENTIEL e-MCF À L'ÉCRAN (décision de l'utilisateur, 10/12/2026) : ajouter, modifier le libellé, archiver (RG-14 : jamais supprimer) ou restaurer une entrée de
/// chaque liste. Le CODE est celui que l'e-MCF échange : il ne se modifie pas (on archive l'entrée et on en ajoute une). Aucun code n'est écrit ici : tout vient de la saisie.
ResultatReferentielEmcf referentielEmcfAjouter(ReferentielEmcf r, String cle, String code, {String libelle = '', bool avoir = false}) {
  final c = code.trim();
  if (!mecefListesReferentiel.containsKey(cle)) return ResultatReferentielEmcf.refus(RefusMecef('LISTE_INCONNUE', 'La liste « $cle » n’est pas une liste du référentiel e-MCF.', 'Choisir une liste du référentiel.'));
  if (c.isEmpty) return const ResultatReferentielEmcf.refus(RefusMecef('CODE_ABSENT', 'Le code de l’entrée est obligatoire.', 'Saisir le code échangé avec l’e-MCF.'));
  if (r.liste(cle).any((e) => e.code == c)) return ResultatReferentielEmcf.refus(RefusMecef('CODE_EN_DOUBLE', 'Le code « $c » est déjà dans la liste.', 'Modifier l’entrée existante.'));
  if ((r.archivees[cle] ?? const []).any((e) => e.code == c)) {
    return ResultatReferentielEmcf.refus(RefusMecef('CODE_ARCHIVE', 'Le code « $c » est archivé dans cette liste.', 'Le restaurer plutôt que de l’ajouter.'));
  }
  return ResultatReferentielEmcf.ok(r.copie(cle: cle, actives: [...r.liste(cle), EntreeEmcf(c, libelle: libelle.trim(), avoir: cle == 'typesFacture' && avoir)]));
}

ResultatReferentielEmcf referentielEmcfModifier(ReferentielEmcf r, String cle, String code, {required String libelle, bool? avoir}) {
  final l = r.liste(cle);
  if (!l.any((e) => e.code == code)) return ResultatReferentielEmcf.refus(RefusMecef('ENTREE_INCONNUE', 'L’entrée « $code » n’est pas active dans la liste.', 'Rouvrir le référentiel et choisir une entrée.'));
  return ResultatReferentielEmcf.ok(r.copie(cle: cle, actives: [
    for (final e in l) e.code == code ? e.avec(libelle: libelle.trim(), avoir: cle == 'typesFacture' ? (avoir ?? e.avoir) : false) : e
  ]));
}

ResultatReferentielEmcf referentielEmcfArchiver(ReferentielEmcf r, String cle, String code) {
  final l = r.liste(cle);
  final e = l.where((x) => x.code == code).firstOrNull;
  if (e == null) return ResultatReferentielEmcf.refus(RefusMecef('ENTREE_INCONNUE', 'L’entrée « $code » n’est pas active dans la liste.', 'Rouvrir le référentiel et choisir une entrée.'));
  if (l.length == 1 && mecefListesReferentielObligatoires.contains(cle)) {
    return ResultatReferentielEmcf.refus(RefusMecef('LISTE_VIDE', 'La liste « ${mecefListesReferentiel[cle]} » ne peut pas rester sans entrée active.', 'Ajouter une autre entrée avant d’archiver celle-ci.'));
  }
  return ResultatReferentielEmcf.ok(r.copie(cle: cle, actives: [for (final x in l) if (x.code != code) x], archives: [...?r.archivees[cle], e.avec(archive: true)]));
}

ResultatReferentielEmcf referentielEmcfRestaurer(ReferentielEmcf r, String cle, String code) {
  final a = r.archivees[cle] ?? const <EntreeEmcf>[];
  final e = a.where((x) => x.code == code).firstOrNull;
  if (e == null) return ResultatReferentielEmcf.refus(RefusMecef('ENTREE_INCONNUE', 'L’entrée « $code » n’est pas archivée dans la liste.', 'Rouvrir le référentiel et choisir une entrée.'));
  return ResultatReferentielEmcf.ok(r.copie(cle: cle, actives: [...r.liste(cle), e.avec(archive: false)], archives: [for (final x in a) if (x.code != code) x]));
}

/// La NOUVELLE VERSION à écrire (une version écrite ne se réécrit pas) : la date d'effet (AAAA-MM-JJ) et la source saisies ; refus nommé sinon.
ResultatReferentielEmcf referentielEmcfNouvelleVersion(ReferentielEmcf travail, {required String dateEffet, required String source}) {
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(dateEffet.trim())) {
    return const ResultatReferentielEmcf.refus(RefusMecef('DATE_EFFET_INVALIDE', 'La date d’effet de la nouvelle version est invalide.', 'Saisir la date à partir de laquelle la version s’applique.'));
  }
  if (source.trim().isEmpty) return const ResultatReferentielEmcf.refus(RefusMecef('SOURCE_ABSENTE', 'La source de la version est obligatoire.', 'Dire d’où viennent ces valeurs.'));
  for (final k in mecefListesReferentielObligatoires) {
    if (travail.liste(k).isEmpty) {
      return ResultatReferentielEmcf.refus(RefusMecef('LISTE_VIDE', 'La liste « ${mecefListesReferentiel[k]} » n’a aucune entrée active.', 'Y ajouter au moins une entrée.'));
    }
  }
  return ResultatReferentielEmcf.ok(travail.copie(dateEffet: dateEffet.trim(), source: source.trim(), id: ''));
}
