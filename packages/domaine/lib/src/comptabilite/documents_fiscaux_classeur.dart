/// L'IMPORT DE LA LIASSE FISCALE ET DU CLASSEUR DE BASELINE DEPUIS UN CLASSEUR EXCEL (.xlsx) — écran `m12-liasse-import`, 11/12/2026.
///
/// Le poste lit les OCTETS du classeur (lecteur .xlsx commun des modules d'importation) et rend ses feuilles en lignes de cellules ; ICI, la conversion PURE de ces
/// feuilles vers le schéma JSON des documents d'import ([lireDocumentFiscal]), puis la MÊME validation stricte que pour un JSON : un classeur n'ouvre aucune porte
/// que le JSON n'ouvre pas. Rien n'est recalculé ni complété : une cellule vide reste vide (le validateur la refuse si la case est obligatoire), une feuille ou une
/// colonne inconnue est refusée (rien n'est ignoré en silence), et un refus nomme la FEUILLE, la LIGNE et la COLONNE du classeur.
///
/// LE GABARIT (une feuille par partie du document ; première ligne = en-têtes, exactement ceux de [docFiscalEntetesLiasse] / [docFiscalEntetesClasseur], dans l'ordre) :
///  * LIASSE — `DEPOT` (champ | valeur : denomination, ifu, dateDepot, code, exerciceN, exerciceN1, administration, source, demonstration facultatif), `BILAN_ACTIF`,
///    `BILAN_PASSIF`, `RESULTAT`, `FLUX` (une ligne dont « section » est remplie est un intertitre), `DISPONIBILITES` (lignes de la note 11), `SYNTHESE` (note 34 :
///    « section » / « section2 » pour un intertitre, « controle » = oui pour la ligne de contrôle), `ECARTS` (écarts internes du document), `NOTES` (champ | valeur :
///    disponibilites.note, disponibilites.nb, disponibilites.commentaire et synthese.note, ces deux derniers répétables) ;
///  * CLASSEUR — `CLASSEUR` (champ | valeur : annee, les totaux et le contrôle), `CHIFFRE_AFFAIRES` (mois | montant, douze lignes), `DEPENSES` (num | libelle |
///    aRattacher | m01 … m12 | total), `HORS_EXPLOITATION` (num | libelle).
/// La feuille `Instructions` du modèle est ignorée (elle ne porte aucune donnée). « comptes » : numéros séparés par « ; ». Oui/non : « oui », « non », vrai, faux, 1, 0.
/// Une date (dateDepot) peut être un texte AAAA-MM-JJ ou une date Excel (numéro de série).
library;

import 'dart:convert';

import 'documents_fiscaux.dart';
import 'documents_fiscaux_import.dart';

/// Une feuille lue : son nom et ses lignes de cellules (texte, nombre, booléen, ou vide).
typedef FeuilleFiscale = ({String nom, List<List<Object?>> lignes});

/// La feuille d'aide du modèle : ignorée à la lecture.
const String docFiscalFeuilleInstructions = 'Instructions';

const List<String> _mois12 = ['m01', 'm02', 'm03', 'm04', 'm05', 'm06', 'm07', 'm08', 'm09', 'm10', 'm11', 'm12'];

/// Les feuilles d'une LIASSE et leurs en-têtes, dans l'ordre.
const Map<String, List<String>> docFiscalEntetesLiasse = {
  'DEPOT': ['champ', 'valeur'],
  'BILAN_ACTIF': ['ref', 'libelle', 'note', 't', 'brut', 'amort', 'net', 'netN1', 'comptes'],
  'BILAN_PASSIF': ['ref', 'libelle', 'note', 't', 'net', 'netN1', 'comptes'],
  'RESULTAT': ['ref', 'libelle', 'signe', 'repere', 'note', 't', 'n', 'n1', 'comptes'],
  'FLUX': ['section', 'ref', 'libelle', 'repere', 't', 'ecart', 'n', 'n1'],
  'DISPONIBILITES': ['libelle', 't', 'n', 'n1', 'comptes'],
  'SYNTHESE': ['section', 'section2', 'controle', 'libelle', 't', 'unite', 'ecart', 'variation', 'n', 'n1'],
  'ECARTS': ['cle', 'titre', 'constat', 'lecture'],
  'NOTES': ['champ', 'valeur'],
};

/// Les feuilles d'un CLASSEUR de baseline et leurs en-têtes, dans l'ordre.
const Map<String, List<String>> docFiscalEntetesClasseur = {
  'CLASSEUR': ['champ', 'valeur'],
  'CHIFFRE_AFFAIRES': ['mois', 'montant'],
  'DEPENSES': ['num', 'libelle', 'aRattacher', ..._mois12, 'total'],
  'HORS_EXPLOITATION': ['num', 'libelle'],
};

/// Les champs de la feuille DEPOT (`demonstration` facultatif) ; ceux de NOTES ; ceux de CLASSEUR.
const List<String> docFiscalChampsDepot = ['denomination', 'ifu', 'dateDepot', 'code', 'exerciceN', 'exerciceN1', 'administration', 'source', 'demonstration'];
const List<String> docFiscalChampsNotes = ['disponibilites.note', 'disponibilites.nb', 'disponibilites.commentaire', 'synthese.note'];
const List<String> docFiscalChampsClasseur = [
  'annee', 'totalChiffreAffaires', 'totalDepenses', 'totalHorsExploitation', 'totalCharges', 'resultat',
  'controle.totalDetail', 'controle.totalClasseur', 'controle.ecart', 'controle.postesSansCompte', 'controle.montantSansCompte',
];

/// Les colonnes NUMÉRIQUES (montants, années) ; les colonnes OUI/NON ; les colonnes de numéros de compte. Toute autre colonne est un texte.
const Set<String> _numeriques = {'brut', 'amort', 'net', 'netN1', 'n', 'n1', 'variation', 'montant', 'total', ..._mois12};
const Set<String> _booleens = {'controle', 'aRattacher'};

const String _geste = 'Corriger le classeur (au gabarit du modèle « Télécharger le modèle .xlsx ») et le réimporter : l’import ne complète ni ne corrige rien.';

RefusImportFiscal _r(String code, String motif, String chemin) => RefusImportFiscal(code, motif, _geste, chemin: chemin);

String _lieu(String feuille, int ligne, [String? colonne]) => 'feuille $feuille, ligne $ligne${colonne == null ? '' : ', colonne « $colonne »'}';

bool _vide(Object? v) => v == null || (v is String && v.trim().isEmpty);

/// Un entier rendu comme tel (Excel rend 2025 ou 2025.0 selon l'écrivain) : un double entier devient un `int`.
num _norm(num v) => v is double && v.isFinite && v == v.truncateToDouble() && v.abs() < 1e15 ? v.toInt() : v;

/// Une cellule numérique : un nombre, ou un texte qui en est un (espaces de milliers et virgule décimale admis). Autre chose : `null` et [refus] rempli.
({num? v, bool ok}) _nombre(Object? cellule) {
  if (cellule is num) return (v: _norm(cellule), ok: true);
  if (cellule is String) {
    final t = cellule.replaceAll(RegExp(r'[\s  ]'), '').replaceAll(',', '.');
    final n = num.tryParse(t);
    if (n != null && RegExp(r'^-?\d+(\.\d+)?$').hasMatch(t)) return (v: _norm(n), ok: true);
  }
  return (v: null, ok: false);
}

/// Un texte : un nombre entier se lit sans décimale (« 21 », un IFU de 13 chiffres), un texte se garde tel quel, rogné.
String _texte(Object? cellule) {
  if (cellule is num) return '${_norm(cellule)}';
  if (cellule is bool) return cellule ? 'oui' : 'non';
  return '${cellule ?? ''}'.trim();
}

bool? _booleen(Object? cellule) {
  if (cellule is bool) return cellule;
  if (cellule is num) return cellule == 1 ? true : (cellule == 0 ? false : null);
  final t = _texte(cellule).toLowerCase();
  if (const {'oui', 'vrai', 'true', 'o', 'x'}.contains(t)) return true;
  if (const {'non', 'faux', 'false', 'n'}.contains(t)) return false;
  return null;
}

/// Une date AAAA-MM-JJ, ou un numéro de série Excel (jours depuis le 30/12/1899) converti en AAAA-MM-JJ.
String _date(Object? cellule) {
  if (cellule is num && cellule > 0 && cellule < 2958466) {
    final d = DateTime.utc(1899, 12, 30).add(Duration(days: cellule.floor()));
    return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }
  return _texte(cellule);
}

List<String> _comptes(Object? cellule) => [for (final p in _texte(cellule).split(RegExp(r'[;,\s]+'))) if (p.isNotEmpty) p];

/// Le verdict de la conversion : le document au schéma JSON, ou un refus nommé.
class ConversionClasseurFiscal {
  const ConversionClasseurFiscal._(this.document, this.refus, this.genre);
  final Map<String, Object?>? document;
  final RefusImportFiscal? refus;
  final String? genre;
  bool get accepte => document != null;
}

String _cleFeuille(String nom) => nom.trim().toUpperCase();

/// Convertit les feuilles d'un classeur vers le schéma JSON d'un document d'import. Le genre se déduit des feuilles : `DEPOT` → liasse, `CLASSEUR` → classeur.
ConversionClasseurFiscal docFiscalDepuisFeuilles(List<FeuilleFiscale> feuilles) {
  ConversionClasseurFiscal non(RefusImportFiscal r) => ConversionClasseurFiscal._(null, r, null);
  final parNom = <String, FeuilleFiscale>{};
  for (final f in feuilles) {
    final k = _cleFeuille(f.nom);
    if (k == _cleFeuille(docFiscalFeuilleInstructions)) continue;
    if (parNom.containsKey(k)) return non(_r('FEUILLE_EN_DOUBLE', 'La feuille « ${f.nom} » figure deux fois dans le classeur.', 'feuille ${f.nom}'));
    parNom[k] = f;
  }
  final liasse = parNom.containsKey('DEPOT'), classeur = parNom.containsKey('CLASSEUR');
  if (liasse && classeur) {
    return non(_r('GABARIT_AMBIGU', 'Le classeur porte à la fois une feuille « DEPOT » (liasse) et une feuille « CLASSEUR » (classeur de baseline) : un fichier porte un seul document.', ''));
  }
  if (!liasse && !classeur) {
    return non(_r('GABARIT_INCONNU',
        'Le classeur ne suit pas le gabarit d’import : une feuille « DEPOT » (liasse déposée) ou « CLASSEUR » (classeur de baseline) est attendue ; feuilles trouvées : ${feuilles.map((f) => '« ${f.nom} »').join(', ')}.',
        ''));
  }
  final entetes = liasse ? docFiscalEntetesLiasse : docFiscalEntetesClasseur;
  for (final k in parNom.keys) {
    if (!entetes.containsKey(k)) {
      return non(_r('FEUILLE_INCONNUE', 'La feuille « ${parNom[k]!.nom} » n’existe pas dans le gabarit (${entetes.keys.join(', ')}) : rien n’est ignoré en silence.', 'feuille ${parNom[k]!.nom}'));
    }
  }
  for (final k in entetes.keys) {
    if (!parNom.containsKey(k)) return non(_r('FEUILLE_MANQUANTE', 'La feuille « $k » manque au classeur.', 'feuille $k'));
  }
  // Les en-têtes, puis les lignes de données (une ligne entièrement vide est sautée : ce n'est pas une donnée).
  final lignes = <String, List<({int rang, Map<String, Object?> cellules})>>{};
  for (final e in entetes.entries) {
    final f = parNom[e.key]!;
    final tete = f.lignes.isEmpty ? const <Object?>[] : f.lignes.first;
    final lus = [for (final c in tete) _texte(c)];
    while (lus.isNotEmpty && lus.last.isEmpty) {
      lus.removeLast();
    }
    if (lus.length != e.value.length || [for (var i = 0; i < lus.length; i++) lus[i].toLowerCase() == e.value[i].toLowerCase()].contains(false)) {
      return non(_r('ENTETES_INATTENDUES', 'Les en-têtes de la feuille « ${e.key} » doivent être exactement : ${e.value.join(' | ')} (lu : ${lus.isEmpty ? 'aucun' : lus.join(' | ')}).', _lieu(e.key, 1)));
    }
    final l = <({int rang, Map<String, Object?> cellules})>[];
    for (var i = 1; i < f.lignes.length; i++) {
      final ligne = f.lignes[i];
      if (ligne.every(_vide)) continue;
      for (var j = e.value.length; j < ligne.length; j++) {
        if (!_vide(ligne[j])) return non(_r('CELLULE_HORS_GABARIT', 'Une valeur est écrite au-delà des colonnes du gabarit.', '${_lieu(e.key, i + 1)}, colonne ${j + 1}'));
      }
      l.add((rang: i + 1, cellules: {for (var j = 0; j < e.value.length; j++) e.value[j]: j < ligne.length ? ligne[j] : null}));
    }
    lignes[e.key] = l;
  }
  try {
    final doc = liasse ? _liasse(lignes) : _classeur(lignes);
    return ConversionClasseurFiscal._(doc, null, liasse ? docFiscalLiasse : docFiscalClasseur);
  } on RefusImportFiscal catch (r) {
    return non(r);
  }
}

typedef _Lignes = Map<String, List<({int rang, Map<String, Object?> cellules})>>;

/// Une cellule NUMÉRIQUE : vide → `null` (le validateur dit si la case est obligatoire) ; texte non numérique → refus nommé à la cellule.
num? _num(String feuille, int rang, String col, Object? v) {
  if (_vide(v)) return null;
  final n = _nombre(v);
  if (!n.ok) throw _r('CELLULE_NON_NUMERIQUE', 'La valeur « ${_texte(v)} » n’est pas un nombre.', _lieu(feuille, rang, col));
  return n.v;
}

bool _bool(String feuille, int rang, String col, Object? v) {
  final b = _booleen(v);
  if (b == null) throw _r('CELLULE_OUI_NON', 'La valeur « ${_texte(v)} » n’est ni « oui » ni « non ».', _lieu(feuille, rang, col));
  return b;
}

/// Une ligne de formulaire : les colonnes de [obligatoires] sont toujours écrites (vides → `null` pour un nombre, '' pour un texte) ; les autres seulement si elles sont remplies.
Map<String, Object?> _ligne(String feuille, ({int rang, Map<String, Object?> cellules}) l, {required Set<String> obligatoires, Set<String> ignorees = const {}}) {
  final r = <String, Object?>{};
  l.cellules.forEach((col, v) {
    if (ignorees.contains(col)) return;
    final oblig = obligatoires.contains(col);
    if (_vide(v) && !oblig) return;
    if (_numeriques.contains(col)) {
      r[col] = _num(feuille, l.rang, col, v);
    } else if (_booleens.contains(col)) {
      r[col] = _bool(feuille, l.rang, col, v);
    } else if (col == 'comptes') {
      r[col] = _comptes(v);
    } else {
      r[col] = _texte(v);
    }
  });
  return r;
}

/// Une feuille « champ | valeur » : un dictionnaire, champs connus seulement, sans doublon.
Map<String, List<({int rang, Object? valeur})>> _champs(String feuille, List<({int rang, Map<String, Object?> cellules})> lignes, List<String> connus, {Set<String> repetables = const {}}) {
  final r = <String, List<({int rang, Object? valeur})>>{};
  for (final l in lignes) {
    final champ = _texte(l.cellules['champ']);
    if (!connus.contains(champ)) throw _r('CHAMP_INCONNU', 'Le champ « $champ » n’existe pas dans le gabarit (${connus.join(', ')}).', _lieu(feuille, l.rang, 'champ'));
    if (r.containsKey(champ) && !repetables.contains(champ)) throw _r('CHAMP_EN_DOUBLE', 'Le champ « $champ » figure deux fois.', _lieu(feuille, l.rang, 'champ'));
    (r[champ] ??= []).add((rang: l.rang, valeur: l.cellules['valeur']));
  }
  return r;
}

Map<String, Object?> _liasse(_Lignes f) {
  final dep = _champs('DEPOT', f['DEPOT']!, docFiscalChampsDepot);
  final depot = <String, Object?>{};
  dep.forEach((k, v) {
    final x = v.single;
    if (k == 'exerciceN' || k == 'exerciceN1') {
      depot[k] = _num('DEPOT', x.rang, 'valeur', x.valeur);
    } else if (k == 'dateDepot') {
      depot[k] = _date(x.valeur);
    } else {
      depot[k] = _texte(x.valeur);
    }
  });
  final notes = _champs('NOTES', f['NOTES']!, docFiscalChampsNotes, repetables: const {'disponibilites.commentaire', 'synthese.note'});
  String note(String k) => notes[k] == null ? '' : _texte(notes[k]!.single.valeur);
  List<String> liste(String k) => [for (final x in notes[k] ?? const <({int rang, Object? valeur})>[]) if (!_vide(x.valeur)) _texte(x.valeur)];

  List<Map<String, Object?>> formulaire(String feuille, Set<String> obligatoires) => [for (final l in f[feuille]!) _ligne(feuille, l, obligatoires: obligatoires)];

  final flux = <Map<String, Object?>>[];
  for (final l in f['FLUX']!) {
    if (!_vide(l.cellules['section'])) {
      final autres = l.cellules.entries.where((e) => e.key != 'section' && !_vide(e.value));
      if (autres.isNotEmpty) throw _r('LIGNE_AMBIGUE', 'Une ligne d’intertitre (« section ») ne porte rien d’autre (« ${autres.first.key} » est rempli).', _lieu('FLUX', l.rang, autres.first.key));
      flux.add({'section': _texte(l.cellules['section'])});
    } else {
      flux.add(_ligne('FLUX', l, obligatoires: const {'ref', 'libelle', 'n', 'n1'}, ignorees: const {'section'}));
    }
  }
  final synthese = <Map<String, Object?>>[];
  for (final l in f['SYNTHESE']!) {
    final c = l.cellules;
    final sec = !_vide(c['section']) ? 'section' : (!_vide(c['section2']) ? 'section2' : null);
    if (sec != null) {
      final autres = c.entries.where((e) => e.key != sec && !_vide(e.value));
      if (autres.isNotEmpty) throw _r('LIGNE_AMBIGUE', 'Une ligne d’intertitre (« $sec ») ne porte rien d’autre (« ${autres.first.key} » est rempli).', _lieu('SYNTHESE', l.rang, autres.first.key));
      synthese.add({sec: _texte(c[sec])});
    } else if (!_vide(c['controle']) && _bool('SYNTHESE', l.rang, 'controle', c['controle'])) {
      final autres = c.entries.where((e) => e.key != 'controle' && e.key != 'libelle' && !_vide(e.value));
      if (autres.isNotEmpty) throw _r('LIGNE_AMBIGUE', 'La ligne de contrôle ne porte que son libellé (« ${autres.first.key} » est rempli).', _lieu('SYNTHESE', l.rang, autres.first.key));
      synthese.add({'controle': true, 'libelle': _texte(c['libelle'])});
    } else {
      synthese.add(_ligne('SYNTHESE', l, obligatoires: const {'libelle', 'n', 'n1'}, ignorees: const {'section', 'section2', 'controle'}));
    }
  }
  return {
    'DEPOT': depot,
    'BILAN_ACTIF': formulaire('BILAN_ACTIF', const {'ref', 'libelle', 'brut', 'amort', 'net', 'netN1'}),
    'BILAN_PASSIF': formulaire('BILAN_PASSIF', const {'ref', 'libelle', 'net', 'netN1'}),
    'RESULTAT': formulaire('RESULTAT', const {'ref', 'libelle', 'n', 'n1'}),
    'FLUX': flux,
    'DISPONIBILITES': {
      'note': note('disponibilites.note'),
      'lignes': formulaire('DISPONIBILITES', const {'libelle', 'n', 'n1'}),
      'commentaires': liste('disponibilites.commentaire'),
      'nb': note('disponibilites.nb'),
    },
    'SYNTHESE': synthese,
    'NOTES_SYNTHESE': liste('synthese.note'),
    'ECARTS': formulaire('ECARTS', const {'cle', 'titre', 'constat', 'lecture'}),
  };
}

Map<String, Object?> _classeur(_Lignes f) {
  final ch = _champs('CLASSEUR', f['CLASSEUR']!, docFiscalChampsClasseur);
  final doc = <String, Object?>{};
  final controle = <String, Object?>{};
  ch.forEach((k, v) {
    final x = v.single;
    final n = _num('CLASSEUR', x.rang, 'valeur', x.valeur);
    if (k.startsWith('controle.')) {
      controle[k.substring('controle.'.length)] = n;
    } else {
      doc[k] = n;
    }
  });
  final ca = f['CHIFFRE_AFFAIRES']!;
  doc['mois'] = [for (final l in ca) _texte(l.cellules['mois'])];
  doc['chiffreAffaires'] = [for (final l in ca) _num('CHIFFRE_AFFAIRES', l.rang, 'montant', l.cellules['montant'])];
  doc['depenses'] = [
    for (final l in f['DEPENSES']!)
      {
        'num': _vide(l.cellules['num']) ? null : _texte(l.cellules['num']),
        'libelle': _texte(l.cellules['libelle']),
        'mois': [for (final m in _mois12) _num('DEPENSES', l.rang, m, l.cellules[m])],
        'total': _num('DEPENSES', l.rang, 'total', l.cellules['total']),
        'aRattacher': _bool('DEPENSES', l.rang, 'aRattacher', l.cellules['aRattacher']),
      }
  ];
  final hors = <String, Object?>{};
  for (final l in f['HORS_EXPLOITATION']!) {
    final num = _texte(l.cellules['num']);
    if (hors.containsKey(num)) throw _r('CHAMP_EN_DOUBLE', 'Le compte « $num » figure deux fois.', _lieu('HORS_EXPLOITATION', l.rang, 'num'));
    hors[num] = _texte(l.cellules['libelle']);
  }
  doc['horsExploitation'] = hors;
  if (controle.isNotEmpty || ch.keys.any((k) => k.startsWith('controle.'))) doc['controle'] = controle;
  return doc;
}

/// Où se trouve, dans le CLASSEUR, la valeur qu'un chemin JSON du validateur désigne (`RESULTAT[3].n` → feuille RESULTAT, ligne 5, colonne « n ») ; le chemin
/// tel quel quand il ne se traduit pas. [rangs] : pour chaque feuille, le numéro de ligne du classeur de chacune de ses lignes de données ([docFiscalRangsDonnees]).
String docFiscalCheminClasseur(String chemin, Map<String, List<int>> rangs) {
  final m = RegExp(r'^(BILAN_ACTIF|BILAN_PASSIF|RESULTAT|FLUX|SYNTHESE|ECARTS|DISPONIBILITES\.lignes|depenses)\[(\d+)\](?:\.(\w+))?').firstMatch(chemin);
  if (m != null) {
    final feuille = m[1] == 'DISPONIBILITES.lignes' ? 'DISPONIBILITES' : (m[1] == 'depenses' ? 'DEPENSES' : m[1]!);
    final rang = rangs[feuille];
    final i = int.parse(m[2]!);
    if (rang != null && i < rang.length) return _lieu(feuille, rang[i], m[3]);
  }
  final d = RegExp(r'^DEPOT\.(\w+)$').firstMatch(chemin);
  if (d != null) return 'feuille DEPOT, champ « ${d[1]} »';
  if (RegExp(r'^DISPONIBILITES\.(note|nb|commentaires)$').hasMatch(chemin)) return 'feuille NOTES, champ « disponibilites.${chemin.split('.').last == 'commentaires' ? 'commentaire' : chemin.split('.').last} »';
  if (chemin == 'NOTES_SYNTHESE') return 'feuille NOTES, champ « synthese.note »';
  if (RegExp(r'^(chiffreAffaires|mois)').hasMatch(chemin)) return 'feuille CHIFFRE_AFFAIRES';
  if (RegExp(r'^horsExploitation').hasMatch(chemin)) return 'feuille HORS_EXPLOITATION';
  if (docFiscalChampsClasseur.contains(chemin)) return 'feuille CLASSEUR, champ « $chemin »';
  return chemin;
}

/// Les rangs (numéros de ligne du classeur) des lignes de DONNÉES de chaque feuille (en-tête et lignes vides sautés), pour traduire un chemin du validateur.
Map<String, List<int>> docFiscalRangsDonnees(List<FeuilleFiscale> feuilles) => {
      for (final f in feuilles)
        _cleFeuille(f.nom): [
          for (var i = 1; i < f.lignes.length; i++)
            if (!f.lignes[i].every(_vide)) i + 1
        ]
    };

/// Lit un classeur déjà décodé en feuilles : conversion vers le schéma JSON, puis la MÊME validation stricte qu'un fichier JSON ([lireDocumentFiscal]). Un refus du validateur
/// est rendu avec l'endroit du CLASSEUR (feuille, ligne, colonne).
VerdictLectureFiscale lireDocumentFiscalClasseur(List<FeuilleFiscale> feuilles) {
  final c = docFiscalDepuisFeuilles(feuilles);
  if (!c.accepte) return VerdictLectureFiscale.refus(c.refus!);
  final v = lireDocumentFiscal(jsonEncode(c.document));
  final r = v.refus;
  if (r == null) return v;
  return VerdictLectureFiscale.refus(
      RefusImportFiscal(r.code, r.motif, r.geste, chemin: r.chemin.isEmpty ? '' : docFiscalCheminClasseur(r.chemin, docFiscalRangsDonnees(feuilles))));
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// L'INVERSE : un document au schéma JSON rendu en feuilles (modèle à télécharger, contrôle aller-retour)
// ---------------------------------------------------------------------------------------------------------------------------------------------

Object? _cellule(String col, Object? v) {
  if (v == null) return '';
  if (col == 'comptes' && v is List) return v.join(';');
  if (v is bool) return v ? 'oui' : 'non';
  return v;
}

List<List<Object?>> _table(List<String> entetes, Iterable<Object?> lignes) => [
      [...entetes],
      for (final l in lignes)
        if (l is Map) [for (final c in entetes) _cellule(c, l[c])]
    ];

/// Rend un document au schéma JSON (liasse ou classeur) en feuilles du gabarit — l'inverse exact de [docFiscalDepuisFeuilles]. Sans la feuille d'instructions.
List<FeuilleFiscale> docFiscalVersFeuilles(Map<String, Object?> doc) {
  if (doc.containsKey('DEPOT')) {
    final e = docFiscalEntetesLiasse;
    final dep = (doc['DEPOT'] as Map).cast<String, Object?>();
    final disp = ((doc['DISPONIBILITES'] as Map?) ?? const {}).cast<String, Object?>();
    return [
      (nom: 'DEPOT', lignes: [
        [...e['DEPOT']!],
        for (final k in docFiscalChampsDepot)
          if (dep.containsKey(k)) [k, _cellule(k, dep[k])]
      ]),
      for (final k in const ['BILAN_ACTIF', 'BILAN_PASSIF', 'RESULTAT', 'FLUX']) (nom: k, lignes: _table(e[k]!, (doc[k] as List?) ?? const [])),
      (nom: 'DISPONIBILITES', lignes: _table(e['DISPONIBILITES']!, (disp['lignes'] as List?) ?? const [])),
      (nom: 'SYNTHESE', lignes: _table(e['SYNTHESE']!, (doc['SYNTHESE'] as List?) ?? const [])),
      (nom: 'ECARTS', lignes: _table(e['ECARTS']!, (doc['ECARTS'] as List?) ?? const [])),
      (nom: 'NOTES', lignes: [
        [...e['NOTES']!],
        ['disponibilites.note', disp['note'] ?? ''],
        ['disponibilites.nb', disp['nb'] ?? ''],
        for (final x in (disp['commentaires'] as List?) ?? const []) ['disponibilites.commentaire', x],
        for (final x in (doc['NOTES_SYNTHESE'] as List?) ?? const []) ['synthese.note', x],
      ]),
    ];
  }
  final e = docFiscalEntetesClasseur;
  final controle = ((doc['controle'] as Map?) ?? const {}).cast<String, Object?>();
  final mois = (doc['mois'] as List?) ?? const [];
  final ca = (doc['chiffreAffaires'] as List?) ?? const [];
  return [
    (nom: 'CLASSEUR', lignes: [
      [...e['CLASSEUR']!],
      for (final k in docFiscalChampsClasseur)
        if (k.startsWith('controle.') ? controle.containsKey(k.substring(9)) : doc.containsKey(k)) [k, _cellule(k, k.startsWith('controle.') ? controle[k.substring(9)] : doc[k])]
    ]),
    (nom: 'CHIFFRE_AFFAIRES', lignes: [
      [...e['CHIFFRE_AFFAIRES']!],
      for (var i = 0; i < mois.length; i++) [mois[i], i < ca.length ? _cellule('montant', ca[i]) : '']
    ]),
    (nom: 'DEPENSES', lignes: [
      [...e['DEPENSES']!],
      for (final d in (doc['depenses'] as List?) ?? const [])
        if (d is Map)
          [
            _cellule('num', d['num']),
            _cellule('libelle', d['libelle']),
            _cellule('aRattacher', d['aRattacher']),
            for (var i = 0; i < 12; i++) _cellule('m', (d['mois'] is List && i < (d['mois'] as List).length) ? (d['mois'] as List)[i] : null),
            _cellule('total', d['total']),
          ]
    ]),
    (nom: 'HORS_EXPLOITATION', lignes: [
      [...e['HORS_EXPLOITATION']!],
      for (final x in ((doc['horsExploitation'] as Map?) ?? const {}).entries) [x.key, x.value]
    ]),
  ];
}

/// La feuille d'INSTRUCTIONS du modèle : une ligne par feuille du gabarit, ce qu'elle porte et comment la remplir.
List<List<Object?>> docFiscalInstructions(String genre) => genre == docFiscalLiasse
    ? [
        ['Modèle d’import de la LIASSE FISCALE DÉPOSÉE (une feuille par partie du formulaire)'],
        ['Les en-têtes de la ligne 1 de chaque feuille ne se modifient pas ; une feuille ou une colonne inconnue est refusée. Cette feuille « Instructions » est ignorée.'],
        ['Les montants se saisissent tels que déposés, sans formule ; une case obligatoire laissée vide est refusée (rien n’est complété ni recalculé).'],
        ['DEPOT', 'champ | valeur : denomination, ifu (13 chiffres), dateDepot (AAAA-MM-JJ), code, exerciceN, exerciceN1 (= exerciceN − 1), administration, source ; demonstration facultatif.'],
        ['BILAN_ACTIF', 'Feuillet 5/51 : ref, libelle, note, t (total | grand, vide pour une ligne de détail), brut, amort, net, netN1, comptes (préfixes séparés par « ; »).'],
        ['BILAN_PASSIF', 'Feuillet 6/51 : ref, libelle, note, t, net, netN1, comptes.'],
        ['RESULTAT', 'Feuillet 7/51 : ref, libelle, signe (+ | - | -/+), repere, note, t, n, n1, comptes.'],
        ['FLUX', 'Feuillet 8/51 : une ligne dont « section » est remplie est un intertitre (rien d’autre sur la ligne) ; sinon ref, libelle, repere, t, ecart (clé d’un écart de la feuille ECARTS), n, n1.'],
        ['DISPONIBILITES', 'Note 11 : libelle, t, n, n1 (vides si la case du formulaire l’est), comptes.'],
        ['SYNTHESE', 'Note 34 : « section » ou « section2 » pour un intertitre ; controle = oui pour la ligne de contrôle (libellé seul) ; sinon libelle, t, unite, ecart, variation, n, n1.'],
        ['ECARTS', 'Écarts internes du document déposé (conservés, jamais arbitrés) : cle, titre, constat, lecture. Peut rester vide (en-têtes seuls).'],
        ['NOTES', 'champ | valeur : disponibilites.note (intitulé de la note 11), disponibilites.nb, disponibilites.commentaire (une ligne par commentaire), synthese.note (une ligne par note).'],
      ]
    : [
        ['Modèle d’import du CLASSEUR DE BASELINE (compte de résultat de l’exercice de référence)'],
        ['Les en-têtes de la ligne 1 de chaque feuille ne se modifient pas ; une feuille ou une colonne inconnue est refusée. Cette feuille « Instructions » est ignorée.'],
        ['Les totaux du classeur doivent se recouper avec ses lignes : un classeur qui ne se recoupe pas est refusé, rien n’est recalculé à sa place.'],
        ['CLASSEUR', 'champ | valeur : annee, totalChiffreAffaires, totalDepenses, totalHorsExploitation, totalCharges, resultat, controle.totalDetail, controle.totalClasseur, controle.ecart, controle.postesSansCompte, controle.montantSansCompte.'],
        ['CHIFFRE_AFFAIRES', 'mois | montant : douze lignes, de janvier à décembre.'],
        ['DEPENSES', 'num (compte, vide s’il reste à rattacher) | libelle | aRattacher (oui | non) | m01 … m12 (montants de janvier à décembre) | total.'],
        ['HORS_EXPLOITATION', 'num | libelle : les comptes de bilan exclus des charges d’exploitation (emprunt, cautionnements, immobilisations).'],
      ];

/// Le MODÈLE à télécharger : les feuilles du gabarit, la liasse pré-remplie de la structure des feuillets ([structure], sans aucun montant) quand elle est donnée, le classeur
/// avec ses douze mois ; plus la feuille d'instructions.
List<FeuilleFiscale> docFiscalModele(String genre, {Map<String, Object?>? structure}) {
  final List<FeuilleFiscale> f;
  if (genre == docFiscalLiasse) {
    f = docFiscalVersFeuilles({
      'DEPOT': {for (final k in docFiscalChampsDepot.where((k) => k != 'demonstration')) k: null},
      'BILAN_ACTIF': structure?['BILAN_ACTIF'] ?? const [],
      'BILAN_PASSIF': structure?['BILAN_PASSIF'] ?? const [],
      'RESULTAT': structure?['RESULTAT'] ?? const [],
      // La clé d'écart d'une ligne renvoie aux écarts du document déposé : un modèle n'en porte aucun.
      'FLUX': [for (final l in (structure?['FLUX'] as List?) ?? const []) if (l is Map) {...l.cast<String, Object?>()}..remove('ecart')],
      'DISPONIBILITES': {'note': (structure?['DISPONIBILITES'] as Map?)?['note'] ?? '', 'lignes': (structure?['DISPONIBILITES'] as Map?)?['lignes'] ?? const [], 'commentaires': const [], 'nb': ''},
      'SYNTHESE': const [],
      'NOTES_SYNTHESE': const [],
      'ECARTS': const [],
    });
  } else {
    f = docFiscalVersFeuilles({
      for (final k in docFiscalChampsClasseur.where((k) => !k.startsWith('controle.'))) k: null,
      'controle': {for (final k in docFiscalChampsClasseur.where((k) => k.startsWith('controle.'))) k.substring(9): null},
      'mois': const ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'],
      'chiffreAffaires': const [],
      'depenses': const [],
      'horsExploitation': const {},
    });
  }
  return [(nom: docFiscalFeuilleInstructions, lignes: docFiscalInstructions(genre)), ...f];
}
