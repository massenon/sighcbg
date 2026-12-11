import 'package:sigh_domaine/sigh_domaine.dart'
    show
        registreNumeroProvisoireDe,
        numeroProvisoire,
        champFormatNumeroOrdre,
        registresNumerotes,
        RegleNumeroRegistre,
        carnetRegistre,
        carnetsRegistres,
        registreNumeroDuRang,
        registreRangMaximal,
        registreNumeroProvisoire,
        reglageTexteA,
        parCollectionParametres,
        cleTaillePlageSecoursRegistres,
        taillePlageSecoursRegistresGraine,
        colRangsNonUtilises;

import '../core/plages_codes.dart' show PlagesNumeros;
import 'magasin.dart';

/// LA NUMÉROTATION DES REGISTRES AU POSTE (décisions de l'utilisateur du 10/12/2026 : naissances, avortements, SONU, accouchements, décès). Deux postes hors ligne ne doivent ni
/// réattribuer ni dupliquer un numéro de registre, et la pièce imprimée doit porter son vrai numéro :
///  * EN LIGNE (le poste joint sa mère) : le poste écrit un numéro PROVISOIRE et la MÈRE attribue aussitôt le rang définitif (`registreNumerosDefinitifs`), que le poste adopte par le
///    flux avant d'imprimer ;
///  * HORS LIGNE : le poste prend le rang suivant de sa PLAGE DE SECOURS, réservée d'avance par la mère pour CE registre et CETTE année (`PlagesNumeros`, carnet `carnetRegistre`) :
///    la pièce porte un numéro DÉFINITIF. La taille de la plage est un réglage daté (`maternite.registres.taillePlageSecours`, graine 10, à valider) ; elle se recharge au retour du
///    réseau ([rechargerSecours]). Les rangs d'une plage qui ne servent pas sont inscrits au registre par la mère, avec leur motif (trous justifiés, `rangsNonUtilises`) ;
///  * PLAGE ÉPUISÉE hors ligne : « N° provisoire » ; la pièce entre dans la liste des pièces à rééditer dès que la mère a donné le définitif ([piecesARerediter]) ;
///  * poste AUTONOME (sans mère) : la règle historique (le plus grand rang + 1).
class RegistresPoste {
  RegistresPoste._();

  /// Ce poste fait-il numéroter ses registres par une mère ?
  static bool parLaMere(Magasin m) => PlagesNumeros.de(m).actif;

  /// Ce poste joint-il sa mère EN CE MOMENT ? Posé par `main` (le moteur du fileul le sait) ; à défaut : oui (la mère, qui est son propre service).
  static bool Function()? enLigne;

  static bool get _enLigne => enLigne?.call() ?? true;

  /// La taille d'une plage de secours, réglage en vigueur à [date] (graine si absent ou illisible ; 0 : pas de plage de secours).
  static int taillePlageSecours(Magasin m, DateTime date) {
    final v = reglageTexteA(m.collection(parCollectionParametres).toutes, cleTaillePlageSecoursRegistres, date.toIso8601String().substring(0, 10));
    final n = v is num ? v.toInt() : int.tryParse('${v ?? ''}'.trim());
    return n == null || n < 0 ? taillePlageSecoursRegistresGraine : n;
  }

  static ({String collection, RegleNumeroRegistre regle})? _regleDeSerie(String serie) {
    for (final e in registresNumerotes.entries) {
      for (final r in e.value) {
        if (r.serie == serie) return (collection: e.key, regle: r);
      }
    }
    return null;
  }

  static int? _rangDeSecours(Magasin m, String collection, String champ, int annee) => PlagesNumeros.de(m).prendreRang(carnetRegistre(collection, champ), annee: annee);

  /// Le numéro d'une pièce de registre de la série [serie] (`maternite.naissances`…) à [date].
  static String reference(Magasin m, String serie, {required Object? date, required String Function() historique}) {
    if (!parLaMere(m)) return historique();
    final d = DateTime.tryParse('${date ?? ''}') ?? m.horloge();
    final c = _regleDeSerie(serie);
    if (!_enLigne && c != null) {
      final rang = _rangDeSecours(m, c.collection, c.regle.champ, d.year);
      if (rang != null) return registreNumeroDuRang(c.regle, rang, date: d);
    }
    return numeroProvisoire(serie, date: date, suffixe: PlagesNumeros.de(m).suffixeProvisoire(m.horloge()));
  }

  /// Un N° d'ordre de registre (avortements : `NNNN/AA`) à [date].
  static String ordre(Magasin m, {required String Function() historique, DateTime? date}) {
    if (!parLaMere(m)) return historique();
    final d = date ?? m.horloge();
    if (!_enLigne) {
      final r = registresNumerotes['avortements']!.first;
      final rang = _rangDeSecours(m, 'avortements', r.champ, d.year);
      if (rang != null) return registreNumeroDuRang(r, rang, date: d);
    }
    return registreNumeroProvisoireDe(PlagesNumeros.de(m).suffixeProvisoire(m.horloge()));
  }

  /// Le N° d'ordre du registre des naissances à [date], au [format] réglé par la clinique.
  static Map<String, Object?> ordreNaissance(Magasin m, {required String format, required Map<String, Object?> Function() historique, DateTime? date}) {
    if (!parLaMere(m)) return historique();
    final d = date ?? m.horloge();
    if (!_enLigne) {
      final r = registresNumerotes['naissances']!.firstWhere((x) => x.champ == 'numeroOrdre');
      final rang = _rangDeSecours(m, 'naissances', r.champ, d.year);
      if (rang != null) return {'numeroOrdre': registreNumeroDuRang(r, rang, date: d, format: format), 'rangOrdre': rang, 'anneeOrdre': d.year, champFormatNumeroOrdre: format};
    }
    return {'numeroOrdre': registreNumeroProvisoireDe(PlagesNumeros.de(m).suffixeProvisoire(m.horloge())), champFormatNumeroOrdre: format};
  }

  /// LA RECHARGE DES PLAGES DE SECOURS (au retour du réseau, et périodiquement tant qu'il est là) : pour chaque registre et l'année de [maintenant], une plage de la taille réglée est
  /// demandée à la mère dès qu'il reste moins de la moitié de cette taille. Hors ligne ou poste autonome : rien.
  static Future<void> rechargerSecours(Magasin m, DateTime maintenant) async {
    if (!parLaMere(m) || !_enLigne) return;
    final taille = taillePlageSecours(m, maintenant);
    if (taille <= 0) return;
    for (final e in carnetsRegistres.entries) {
      final minimum = registreRangMaximal(e.value.regle, m.collection(e.value.collection).toutes, annee: maintenant.year) + 1;
      await PlagesNumeros.de(m).rechargerSecours(e.key, annee: maintenant.year, taille: taille, minimum: minimum);
    }
  }

  /// LES PIÈCES À RÉÉDITER : les fiches de registre écrites sous un numéro PROVISOIRE (plage de secours épuisée, ou liaison perdue entre l'écriture et l'impression) dont la mère a
  /// depuis donné le numéro définitif (le provisoire est gardé dans `<champ>Provisoire`), et pas encore marquées rééditées (`reediteeLe`).
  static List<({String collection, Fiche fiche, String provisoire, String definitif})> piecesARerediter(Magasin m) => [
        for (final e in registresNumerotes.entries)
          for (final f in m.collection(e.key).actives)
            for (final r in e.value)
              if ('${f['${r.champ}Provisoire'] ?? ''}'.isNotEmpty && '${f['reediteeLe'] ?? ''}'.isEmpty && !registreNumeroProvisoire(f[r.champ]) && '${f[r.champ] ?? ''}'.isNotEmpty)
                (collection: e.key, fiche: f, provisoire: '${f['${r.champ}Provisoire']}', definitif: '${f[r.champ]}')
      ];

  /// Les rangs non utilisés inscrits au registre [collection] (trous justifiés), triés par année et par rang.
  static List<Fiche> rangsNonUtilises(Magasin m, String collection) =>
      [for (final f in m.collection(colRangsNonUtilises).actives) if (f['collection'] == collection) f]
        ..sort((a, b) => '${a['annee']}-${'${a['rang']}'.padLeft(8, '0')}'.compareTo('${b['annee']}-${'${b['rang']}'.padLeft(8, '0')}'));

  /// Le texte d'intro d'un registre : les trous justifiés et les pièces à rééditer, dits (vide : rien à dire).
  static String note(Magasin m, String collection) {
    final trous = rangsNonUtilises(m, collection);
    final aRerediter = piecesARerediter(m).where((p) => p.collection == collection).toList();
    final t = <String>[
      if (trous.isNotEmpty) 'Rangs non utilisés (trous justifiés) : ${[for (final f in trous) '${f['numero']} — ${f['motif']}'].join(' ; ')}.',
      if (aRerediter.isNotEmpty) 'Pièces à rééditer (numéro provisoire remplacé par la mère) : ${[for (final p in aRerediter) '${p.provisoire} → ${p.definitif}'].join(' ; ')}.',
    ];
    return t.join(' ');
  }
}
