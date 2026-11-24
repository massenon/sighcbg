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
  const EntreeEmcf(this.code, {this.libelle = '', this.avoir = false});
  final String code;
  final String libelle;
  final bool avoir;

  Map<String, Object?> toJson() => {'code': code, if (libelle.isNotEmpty) 'libelle': libelle, if (avoir) 'avoir': true};

  static EntreeEmcf? lire(Object? o) {
    if (o is String) return o.trim().isEmpty ? null : EntreeEmcf(o.trim());
    if (o is! Map) return null;
    final c = '${o['code'] ?? ''}'.trim();
    if (c.isEmpty) return null;
    return EntreeEmcf(c, libelle: '${o['libelle'] ?? ''}', avoir: o['avoir'] == true);
  }
}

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
  });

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
        'typesFacture': [for (final e in typesFacture) e.toJson()],
        'groupesTaxe': [for (final e in groupesTaxe) e.toJson()],
        'groupesAib': [for (final e in groupesAib) e.toJson()],
        'modesPaiement': [for (final e in modesPaiement) e.toJson()],
      };

  static List<EntreeEmcf> _liste(Object? o) => [
        for (final x in (o is List ? o : const []))
          if (EntreeEmcf.lire(x) case final e?) e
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
