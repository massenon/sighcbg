/// L'EXTRACTION DES CHAMPS D'UNE FACTURE FOURNISSEUR depuis le texte lu par la machine (décision de l'utilisateur du 10/12/2026) : lecture LOCALE (Tesseract sur le
/// poste), jamais d'IA en ligne ; les champs trouvés PRÉREMPLISSENT la modale « Nouvelle dépense », marqués « lu par la machine — à vérifier » ; le comptable corrige et
/// enregistre lui-même : RIEN ne s'enregistre automatiquement.
///
/// Trois principes, sans exception :
///  * un champ NON TROUVÉ reste vide (`null`) — jamais une valeur par défaut ;
///  * un champ DOUTEUX reste vide et le doute se nomme ([ExtractionFacture.douteux] : un code, un motif) — un montant n'est jamais deviné : chiffre mal lu (« 1 25O 000 »),
///    plusieurs valeurs différentes pour le même libellé, HT + TVA ≠ TTC ;
///  * le fournisseur n'est PROPOSÉ que s'il est rapproché d'UNE fiche existante de la liste des fournisseurs (même IFU, ou son nom lu dans le texte) : aucun fournisseur
///    n'est créé ni inventé.
///
/// L'IFU béninois a 13 chiffres ; il n'est retenu que sur une ligne qui le nomme (« IFU », « identifiant fiscal ») : un numéro de téléphone international (+229 et dix
/// chiffres) en a aussi treize. L'IFU du CLIENT (la clinique : ligne « client », « doit », « facturé à », ou [ifusExclus]) n'est jamais pris pour celui du fournisseur.
///
/// Pur et sans magasin : vecteurs `test/vecteurs/ocr_facture_extraction.json` (textes OCR FICTIFS de factures béninoises types).
library;

import '../format/diacritiques.dart';

/// Un doute nommé : le champ laissé vide et pourquoi.
class DouteExtraction {
  const DouteExtraction(this.champ, this.code, this.motif);
  final String champ;
  final String code;
  final String motif;
  Map<String, Object?> versJson() => {'champ': champ, 'code': code, 'motif': motif};
}

/// Une ligne de facture lue : désignation, quantité, prix unitaire, montant — retenue seulement si quantité × prix unitaire = montant.
class LigneExtraite {
  const LigneExtraite({required this.libelle, required this.quantite, required this.prixUnitaire, required this.montant});
  final String libelle;
  final num quantite;
  final num prixUnitaire;
  final num montant;
  Map<String, Object?> versJson() => {'libelle': libelle, 'quantite': quantite, 'prixUnitaire': prixUnitaire, 'montant': montant};
}

/// Ce que la machine a lu. Tout champ peut être `null` (non trouvé ou douteux).
class ExtractionFacture {
  const ExtractionFacture({
    this.date,
    this.fournisseurId,
    this.fournisseurNom,
    this.ifu,
    this.numero,
    this.ttc,
    this.ht,
    this.tva,
    this.lignes = const [],
    this.douteux = const [],
  });

  /// AAAA-MM-JJ.
  final String? date;
  final Object? fournisseurId;
  final String? fournisseurNom;
  final String? ifu;
  final String? numero;
  final num? ttc;
  final num? ht;
  final num? tva;
  final List<LigneExtraite> lignes;
  final List<DouteExtraction> douteux;

  /// Les champs trouvés (pour « lu par la machine — à vérifier »).
  List<String> get champsTrouves => [
        if (date != null) 'date',
        if (fournisseurId != null) 'fournisseur',
        if (ifu != null) 'ifu',
        if (numero != null) 'numero',
        if (ttc != null) 'ttc',
        if (ht != null) 'ht',
        if (tva != null) 'tva',
        if (lignes.isNotEmpty) 'lignes',
      ];

  bool get vide => champsTrouves.isEmpty;

  Map<String, Object?> versJson() => {
        'date': date,
        'fournisseurId': fournisseurId,
        'ifu': ifu,
        'numero': numero,
        'ttc': ttc,
        'ht': ht,
        'tva': tva,
        'lignes': [for (final l in lignes) l.versJson()],
        'douteux': [for (final d in douteux) d.code],
      };
}

/// Les libellés des champs, pour l'écran et le journal.
const Map<String, String> ocrLibellesChampsFacture = {
  'date': 'Date de la facture',
  'fournisseur': 'Fournisseur',
  'ifu': 'IFU du fournisseur',
  'numero': 'N° de facture',
  'ttc': 'Montant TTC',
  'ht': 'Montant HT',
  'tva': 'TVA',
  'lignes': 'Lignes de la facture',
};

/// La mention à côté de chaque champ prérempli.
const String ocrMentionLuParMachine = 'lu par la machine — à vérifier';

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Outils de lecture
// ---------------------------------------------------------------------------------------------------------------------------------------------

String _espaces(String s) => s.replaceAll(RegExp('[    \t]'), ' ');

/// La forme de comparaison : sans accents, en minuscules, apostrophes droites, espaces simples.
String _cle(String s) => sansDiacritiques(_espaces(s)).toLowerCase().replaceAll(RegExp('[’`´]'), "'").replaceAll(RegExp(r' +'), ' ').trim();

/// La forme de rapprochement d'un nom : lettres et chiffres seulement.
String _nomCompare(String s) => _cle(s).replaceAll(RegExp(r"[^a-z0-9]+"), ' ').trim();

const _mois = {
  'janvier': 1,
  'fevrier': 2,
  'mars': 3,
  'avril': 4,
  'mai': 5,
  'juin': 6,
  'juillet': 7,
  'aout': 8,
  'septembre': 9,
  'octobre': 10,
  'novembre': 11,
  'decembre': 12,
};

String? _isoDate(int j, int m, int a) {
  if (a < 100) a += 2000;
  if (m < 1 || m > 12 || j < 1 || j > 31 || a < 1990 || a > 2100) return null;
  final d = DateTime.utc(a, m, j);
  if (d.day != j || d.month != m) return null;
  String p(int n) => n.toString().padLeft(2, '0');
  return '$a-${p(m)}-${p(j)}';
}

List<String> _datesDe(String ligneCle) {
  final r = <String>[];
  for (final x in RegExp(r'(?<!\d)(\d{1,2})[/.\-](\d{1,2})[/.\-](\d{4}|\d{2})(?!\d)').allMatches(ligneCle)) {
    final d = _isoDate(int.parse(x.group(1)!), int.parse(x.group(2)!), int.parse(x.group(3)!));
    if (d != null) r.add(d);
  }
  for (final x in RegExp(r'(?<!\d)(\d{1,2})(?:er)? (janvier|fevrier|mars|avril|mai|juin|juillet|aout|septembre|octobre|novembre|decembre) (\d{4})(?!\d)').allMatches(ligneCle)) {
    final d = _isoDate(int.parse(x.group(1)!), _mois[x.group(2)!]!, int.parse(x.group(3)!));
    if (d != null) r.add(d);
  }
  return r;
}

/// Un montant écrit en chiffres : groupes de milliers séparés par une espace ou un point, décimales éventuelles (virgule, deux chiffres). `null` : ce n'est pas un montant
/// propre (une lettre au milieu des chiffres, des groupes irréguliers) — il n'est jamais « corrigé ».
num? ocrMontantLu(String brut) {
  var t = _espaces(brut).trim();
  t = t.replaceAll(RegExp(r'(f\s*cfa|fcfa|xof|cfa|francs?)\.?$', caseSensitive: false), '').trim();
  t = t.replaceAll(RegExp(r'\s+F\.?$'), '').trim();
  if (t.isEmpty) return null;
  final m = RegExp(r'^(\d{1,3}(?:[ .]\d{3})+|\d+)(?:,(\d{1,2}))?$').firstMatch(t);
  if (m == null) return null;
  final entier = int.parse(m.group(1)!.replaceAll(RegExp(r'[ .]'), ''));
  final dec = m.group(2);
  if (dec == null) return entier;
  final v = entier + int.parse(dec) / (dec.length == 1 ? 10 : 100);
  return v == v.truncateToDouble() ? v.toInt() : v;
}

/// Le texte qui suit un libellé sur sa ligne, nettoyé des deux-points, du taux (« 18 % ») et de l'unité monétaire.
String _apres(String ligne, int fin) {
  var t = ligne.substring(fin);
  t = t.replaceAll(RegExp(r'\(?\s*\d{1,2}(?:[.,]\d+)?\s*%\s*\)?'), ' ');
  t = t.replaceFirst(RegExp(r'^[\s:=.\-–]*'), '');
  t = t.replaceAll(RegExp(r'\s+(f\s*cfa|fcfa|xof|cfa|francs?)\b\.?', caseSensitive: false), '');
  return t.trim();
}

/// Les valeurs lues derrière un libellé de montant ; une valeur illisible (lettres parmi les chiffres) se rend comme `null` dans la liste (doute).
List<num?> _montantsApres(List<String> lignes, List<String> cles, RegExp libelle, {RegExp? exclure}) {
  final r = <num?>[];
  for (var i = 0; i < lignes.length; i++) {
    final c = cles[i];
    if (exclure != null && exclure.hasMatch(c)) continue;
    final m = libelle.firstMatch(c);
    if (m == null) continue;
    final reste = _apres(c, m.end);
    if (reste.isEmpty) continue;
    // Le montant : la fin de la ligne (jusqu'à une éventuelle unité) ; un autre libellé sur la même ligne la coupe.
    final coupe = reste.split(RegExp(r'\s{2,}|\s(?=total|tva|montant|net)')).first.trim();
    if (!RegExp(r'\d').hasMatch(coupe)) continue;
    r.add(ocrMontantLu(coupe));
  }
  return r;
}

({num? valeur, DouteExtraction? doute}) _unique(String champ, List<num?> lus) {
  if (lus.isEmpty) return (valeur: null, doute: null);
  if (lus.any((x) => x == null)) {
    return (valeur: null, doute: DouteExtraction(champ, 'MONTANT_ILLISIBLE', 'Un chiffre du ${ocrLibellesChampsFacture[champ]} est mal lu : le montant n’est jamais deviné.'));
  }
  final d = lus.toSet();
  if (d.length > 1) {
    return (valeur: null, doute: DouteExtraction(champ, 'VALEURS_DIVERGENTES', 'Plusieurs valeurs différentes lues pour le ${ocrLibellesChampsFacture[champ]} : aucune n’est retenue.'));
  }
  return (valeur: d.first, doute: null);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Les lignes de la facture
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Un nombre formé de jetons consécutifs : un seul jeton (des chiffres), ou des groupes de milliers (1 à 3 chiffres, puis exactement 3).
num? _nombreDeJetons(List<String> j) {
  if (j.isEmpty) return null;
  if (j.length == 1) return ocrMontantLu(j.first) ?? num.tryParse(j.first.replaceAll(',', '.'));
  if (!RegExp(r'^\d{1,3}$').hasMatch(j.first)) return null;
  for (final x in j.skip(1)) {
    if (!RegExp(r'^\d{3}(?:,\d{1,2})?$').hasMatch(x)) return null;
  }
  return ocrMontantLu(j.join(' '));
}

LigneExtraite? _ligneDe(String ligne) {
  final c = _cle(ligne);
  if (RegExp(r'\b(total|tva|ht|ttc|net a payer|sous-total|montant|remise|arrete|ifu|rccm|tel|date)\b').hasMatch(c)) return null;
  final jetons = _espaces(ligne).trim().split(RegExp(r' +'));
  var k = 0;
  while (k < jetons.length && RegExp(r'^\d+(?:,\d{1,2})?$').hasMatch(jetons[jetons.length - 1 - k])) {
    k++;
  }
  if (k < 3 || k == jetons.length) return null;
  final debut = jetons.length - k;
  final solutions = <String, LigneExtraite>{};
  // La désignation peut absorber des nombres de tête (« boîte de 20 ») ; on cherche les découpes (quantité, prix unitaire, montant) qui tombent juste.
  for (var s = debut; s <= jetons.length - 3; s++) {
    final reste = jetons.sublist(s);
    for (var a = 1; a <= reste.length - 2; a++) {
      for (var b = a + 1; b <= reste.length - 1; b++) {
        final q = _nombreDeJetons(reste.sublist(0, a));
        final pu = _nombreDeJetons(reste.sublist(a, b));
        final mt = _nombreDeJetons(reste.sublist(b));
        if (q == null || pu == null || mt == null || q <= 0 || pu <= 0) continue;
        if ((q * pu - mt).abs() > 0.5) continue;
        final lib = jetons.sublist(0, s).join(' ').trim();
        if (lib.isEmpty || !RegExp(r'[A-Za-zÀ-ÿ]').hasMatch(lib)) continue;
        solutions['$q|$pu|$mt'] = LigneExtraite(libelle: lib, quantite: q, prixUnitaire: pu, montant: mt);
      }
    }
  }
  // Plusieurs découpes justes et différentes : la ligne est ambiguë, elle n'est pas retenue.
  return solutions.length == 1 ? solutions.values.first : null;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// L'extraction
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Extrait les champs d'une facture du [texte] lu par la machine. [fournisseurs] : la liste EXISTANTE (`id`, `nom`, `code`, `ifu`) ; [ifusExclus] : les IFU qui ne
/// peuvent pas être celui du fournisseur (la clinique elle-même).
ExtractionFacture ocrExtraireFacture(String texte, {Iterable<Map<String, Object?>> fournisseurs = const [], Iterable<String> ifusExclus = const []}) {
  final lignes = [for (final l in _espaces(texte).split(RegExp(r'\r?\n'))) if (l.trim().isNotEmpty) l.trim()];
  final cles = [for (final l in lignes) _cle(l)];
  final douteux = <DouteExtraction>[];

  // --- la date -------------------------------------------------------------------------------------------------------------------------------
  final horsDate = RegExp(r'echeance|limite|validite|naissance|livraison|expiration|peremption|imprime');
  final etiquetees = <String>{}, autres = <String>{};
  for (final c in cles) {
    if (horsDate.hasMatch(c)) continue;
    final d = _datesDe(c);
    if (d.isEmpty) continue;
    if (RegExp(r'\bdate\b|, le |^le ').hasMatch(c)) {
      etiquetees.addAll(d);
    } else {
      autres.addAll(d);
    }
  }
  String? date;
  final dates = etiquetees.isNotEmpty ? etiquetees : autres;
  if (dates.length == 1) {
    date = dates.first;
  } else if (dates.length > 1) {
    douteux.add(const DouteExtraction('date', 'DATES_MULTIPLES', 'Plusieurs dates différentes lues : la date de la facture reste à saisir.'));
  }

  // --- l'IFU (13 chiffres, sur une ligne qui le nomme) --------------------------------------------------------------------------------------------
  final exclus = {for (final x in ifusExclus) x.replaceAll(RegExp(r'\D'), '')};
  final ifus = <String>{};
  for (final c in cles) {
    if (!RegExp(r'\bifu\b|identifiant fiscal').hasMatch(c)) continue;
    if (RegExp(r'\bclient\b|\bdoit\b|facture a\b|factur[ee] a\b|adresse de facturation').hasMatch(c)) continue;
    for (final x in RegExp(r'(?<!\d)(\d(?: ?\d){12,})(?!\d)').allMatches(c)) {
      final n = x.group(1)!.replaceAll(' ', '');
      if (n.length == 13 && !exclus.contains(n)) ifus.add(n);
    }
  }
  String? ifu;
  if (ifus.length == 1) {
    ifu = ifus.first;
  } else if (ifus.length > 1) {
    douteux.add(const DouteExtraction('ifu', 'IFU_MULTIPLES', 'Plusieurs IFU différents lus : l’IFU du fournisseur reste à saisir.'));
  }

  // --- le n° de facture -----------------------------------------------------------------------------------------------------------------------------
  final numeros = <String>{};
  final reNumero = [
    RegExp(r"\bfact(?:ure)?\.?(?: normalisee| proforma| pro forma)?\s*(?:n|no|nr|num|numero)\s*[°o.]?\s*[:#]?\s*([a-z0-9][a-z0-9/_.\-]*)"),
    RegExp(r"\b(?:n|no|numero)\s*[°o.]?\s*(?:de\s+)?(?:la\s+)?facture\s*[:#]?\s*([a-z0-9][a-z0-9/_.\-]*)"),
  ];
  for (var i = 0; i < cles.length; i++) {
    for (final re in reNumero) {
      final m = re.firstMatch(cles[i]);
      if (m == null) continue;
      final brut = m.group(1)!.replaceFirst(RegExp(r'[.\-/]+$'), '');
      if (!RegExp(r'\d').hasMatch(brut)) continue;
      // La casse d'origine : le même passage dans la ligne lue.
      final debut = cles[i].indexOf(brut, m.start);
      final orig = debut >= 0 && debut + brut.length <= lignes[i].length && _cle(lignes[i]).length == cles[i].length ? lignes[i].substring(debut, debut + brut.length) : brut.toUpperCase();
      numeros.add(orig);
      break;
    }
  }
  String? numero;
  if (numeros.length == 1) {
    numero = numeros.first;
  } else if (numeros.length > 1) {
    douteux.add(const DouteExtraction('numero', 'NUMEROS_MULTIPLES', 'Plusieurs numéros de facture différents lus : le numéro reste à saisir.'));
  }

  // --- les montants -----------------------------------------------------------------------------------------------------------------------------------
  final sousTotal = RegExp(r'sous[- ]total');
  final ttcLus = _montantsApres(lignes, cles, RegExp(r'total ttc|montant ttc|montant total ttc|net a payer(?: ttc)?|total a payer|montant a payer'), exclure: sousTotal);
  final htLus = _montantsApres(lignes, cles, RegExp(r'total ht\b|montant ht\b|total hors taxes?|montant hors taxes?'), exclure: sousTotal);
  final tvaLus = _montantsApres(lignes, cles, RegExp(r'(?:montant |total )?tva\b'), exclure: RegExp(r'non assujetti|exonere|regime'));
  var ttc = _unique('ttc', ttcLus), ht = _unique('ht', htLus), tva = _unique('tva', tvaLus);
  // Une facture SANS taxe (ni HT, ni TVA) porte souvent un « TOTAL » seul : c'est alors le montant à payer.
  if (ttcLus.isEmpty && htLus.isEmpty && tvaLus.isEmpty) {
    ttc = _unique('ttc', _montantsApres(lignes, cles, RegExp(r'^total\b'), exclure: sousTotal));
  }
  for (final x in [ttc.doute, ht.doute, tva.doute]) {
    if (x != null) douteux.add(x);
  }
  num? vTtc = ttc.valeur, vHt = ht.valeur, vTva = tva.valeur;
  if (vTtc != null && vHt != null && vTva != null && (vHt + vTva - vTtc).abs() > 1) {
    douteux.add(const DouteExtraction('ttc', 'MONTANTS_INCOHERENTS', 'HT + TVA ne fait pas le TTC lu : aucun des trois montants n’est retenu.'));
    vTtc = vHt = vTva = null;
  }
  if (vTtc != null && vHt != null && vTva == null && vHt > vTtc) {
    douteux.add(const DouteExtraction('ttc', 'MONTANTS_INCOHERENTS', 'Le HT lu dépasse le TTC lu : aucun des deux montants n’est retenu.'));
    vTtc = vHt = null;
  }

  // --- les lignes -------------------------------------------------------------------------------------------------------------------------------------
  var lus = [for (final l in lignes) _ligneDe(l)].whereType<LigneExtraite>().toList();
  if (lus.isNotEmpty) {
    final somme = lus.fold<num>(0, (a, l) => a + l.montant);
    final reference = [vHt, vTtc].whereType<num>().toList();
    if (reference.isNotEmpty && !reference.any((r) => (r - somme).abs() <= 1)) {
      douteux.add(const DouteExtraction('lignes', 'LIGNES_INCOMPLETES', 'La somme des lignes lues ne fait ni le HT ni le TTC : les lignes restent à saisir.'));
      lus = const [];
    }
  }

  // --- le fournisseur : rapproché d'une fiche EXISTANTE ---------------------------------------------------------------------------------------------
  Map<String, Object?>? f;
  final liste = fournisseurs.where((x) => x['statut'] != 'archive').toList();
  if (ifu != null) {
    final parIfu = [for (final x in liste) if ('${x['ifu'] ?? ''}'.replaceAll(RegExp(r'\D'), '') == ifu) x];
    if (parIfu.length == 1) f = parIfu.first;
  }
  if (f == null) {
    final texteCompare = ' ${_nomCompare(texte)} ';
    final parNom = [
      for (final x in liste)
        if (_nomCompare('${x['nom'] ?? ''}').length >= 4 && texteCompare.contains(' ${_nomCompare('${x['nom']}')} ')) x
    ];
    if (parNom.length == 1) {
      f = parNom.first;
    } else if (parNom.length > 1) {
      douteux.add(const DouteExtraction('fournisseur', 'FOURNISSEURS_MULTIPLES', 'Plusieurs fournisseurs de la liste sont nommés : le fournisseur reste à choisir.'));
    }
  }

  return ExtractionFacture(
    date: date,
    fournisseurId: f?['id'],
    fournisseurNom: f == null ? null : '${f['nom']}',
    ifu: ifu,
    numero: numero,
    ttc: vTtc,
    ht: vHt,
    tva: vTva,
    lignes: lus,
    douteux: douteux,
  );
}

/// LA TRACE DE LA VÉRIFICATION (RG-12) : les champs que le comptable a CORRIGÉS (valeur lue ≠ valeur enregistrée). Un champ lu puis vidé compte comme corrigé ; un champ
/// non lu ne compte pas. [lu] et [enregistre] : `date`, `fournisseurId`, `ifu`, `numero`, `ttc`, `ht`, `tva` (et `lignes` : la somme des montants).
List<String> ocrChampsCorriges(Map<String, Object?> lu, Map<String, Object?> enregistre) {
  String norme(Object? v) {
    if (v == null) return '';
    if (v is num) return v == v.truncateToDouble() ? '${v.toInt()}' : '$v';
    final t = '$v'.trim();
    final n = num.tryParse(t.replaceAll(RegExp(r'[\s  ]'), '').replaceAll(',', '.'));
    if (n != null && RegExp(r'^[\d\s  .,]+$').hasMatch(t)) return norme(n);
    return t.toUpperCase();
  }

  return [
    for (final k in const ['date', 'fournisseurId', 'ifu', 'numero', 'ttc', 'ht', 'tva', 'lignes'])
      if (lu[k] != null && norme(lu[k]) != norme(enregistre[k])) k == 'fournisseurId' ? 'fournisseur' : k
  ];
}
