/// LES LISTES RÉGLABLES PAR UN VRAI CRUD (Direction, 09/12/2026, point L2) : une liste de choix d'un réglage (box des urgences, maladies à déclaration obligatoire, vaccins et
/// doses, maladies chroniques, automates et niveaux du contrôle qualité, partenaires de sous-traitance, motifs de retour, degrés d'urgence, lieux des kits, sources de rappel,
/// types et gravités des événements indésirables) ne se règle plus en tapant un texte à points-virgules : on AJOUTE un élément, on MODIFIE son libellé, on le RÉORDONNE, on
/// l'ARCHIVE (RG-14 : jamais supprimer) ou on le RESTAURE.
///
/// La donnée reste la même : le réglage `texte` daté du registre des paramètres (une NOUVELLE VERSION datée par enregistrement, jamais écrasée, synchronisée comme les autres).
/// Un élément archivé y demeure, marqué d'un tilde en tête (`~code=Libellé`) : il n'est plus PROPOSÉ ([ListesReference.valeurs], [ListesReference.entrees]), mais une fiche qui
/// porte son code le LIT toujours ([ListesReference.libelleDe]). Une liste « codée » (`code=Libellé`) garde le code de l'élément quand son libellé change : les fiches déjà
/// saisies ne bougent pas. Une liste « simple » (le texte est la valeur) : la fiche garde le texte qu'elle a reçu.
///
/// Fonctions PURES ; chaque refus se nomme (code, motif, geste). Les valeurs numériques (jours, délais) restent des paramètres simples.
library;

import '../consultation/urg_sante_publique.dart' show cleUrgBox, cleMdoMaladies, cleVacVaccins, cleVacDoses, cleChrMaladies;
import '../format/recherche.dart' show normaliser;
import '../labo/labo_cq_soustraitance.dart' show cleCqAutomates, cleCqNiveaux, cleStPartenaires;
import '../labo/labo_securite.dart' show cleLaboOrigines, cleLaboTypesPrelevement;
import '../qualite/evenements_indesirables.dart' show cleEiTypes, cleEiGravites;
import '../stock/kits_composition.dart' show kitClesComposition;
import '../stock/logistique_lot3.dart' show cleRtfMotifs, cleDemUrgences, cleKitLieux, cleRalSources;

/// Le marqueur d'un élément ARCHIVÉ dans le texte du réglage.
const String listeMarqueArchive = '~';

/// LES LISTES QUI SE RÈGLENT PAR LE CRUD (L1 et L2 du 09/12/2026). Les sélections parmi un jeu fermé (règles de Westgard, gravités comptées « graves ») et les nombres restent des
/// réglages simples.
const List<String> listesReglablesCrud = [
  cleUrgBox,
  cleMdoMaladies,
  cleVacVaccins,
  cleVacDoses,
  cleChrMaladies,
  cleCqAutomates,
  cleCqNiveaux,
  cleStPartenaires,
  cleRtfMotifs,
  cleDemUrgences,
  cleKitLieux,
  cleRalSources,
  cleEiTypes,
  cleEiGravites,
  // RD-N78 (09/12/2026) : origines des demandes et types de prélèvement du laboratoire.
  cleLaboOrigines,
  cleLaboTypesPrelevement,
  // M (Direction, 09/12/2026, VM-25) : la composition de référence des kits d'urgence, une liste par type de kit, chaque ligne avec sa quantité.
  ...kitClesComposition,
];

/// Les listes dont chaque ligne porte une QUANTITÉ (« Libellé ×N ») : la composition des kits d'urgence (M, VM-25).
const List<String> listesAvecQuantite = kitClesComposition;

/// Les listes dont la graine est VIDE : on peut en archiver le dernier élément (la liste redevient vide, comme à l'installation).
const List<String> listesReglablesPouvantEtreVides = [cleStPartenaires];

/// Un élément d'une liste réglable.
class ElementListe {
  const ElementListe({required this.code, required this.libelle, this.ton = '', this.archive = false, this.estCode = false, this.quantite});

  /// Le code (liste codée) ; pour une liste simple, le texte lui-même.
  final String code;
  final String libelle;
  final String ton;
  final bool archive;

  /// Vrai quand l'élément est écrit « code=Libellé ».
  final bool estCode;

  /// La QUANTITÉ d'une ligne de composition (M, VM-25 : kits d'urgence), écrite « Libellé ×N » ; `null` pour une liste sans quantité.
  final int? quantite;

  /// La CLÉ de l'élément : son code (stable au changement de libellé d'une liste codée).
  String get cle => code;

  ElementListe copie({String? libelle, String? code, bool? archive, int? quantite}) =>
      ElementListe(code: code ?? this.code, libelle: libelle ?? this.libelle, ton: ton, archive: archive ?? this.archive, estCode: estCode, quantite: quantite ?? this.quantite);

  /// Le texte de l'élément dans le réglage.
  String get brut {
    final lib = quantite == null ? libelle : '$libelle $listeMarqueQuantite$quantite';
    final corps = estCode ? '$code=$lib${ton.isEmpty ? '' : '|$ton'}' : lib;
    return archive ? '$listeMarqueArchive$corps' : corps;
  }

  Map<String, Object?> toJson() => {'code': code, 'libelle': libelle, if (ton.isNotEmpty) 'ton': ton, if (quantite != null) 'quantite': quantite, 'archive': archive};
}

/// Le marqueur de la QUANTITÉ d'une ligne de composition (« Adrénaline 1 mg/ml ampoule ×10 »).
const String listeMarqueQuantite = '×';
final RegExp _quantiteFinale = RegExp(r'^(.*?)\s*×\s*(\d+)$');

/// Sépare « Libellé ×N » en (libellé, N) ; sans marqueur, la quantité est `null`.
(String, int?) _libelleEtQuantite(String s) {
  final m = _quantiteFinale.firstMatch(s.trim());
  return m == null ? (s.trim(), null) : (m.group(1)!.trim(), int.parse(m.group(2)!));
}

/// Un refus nommé d'une opération sur une liste.
class RefusListe {
  const RefusListe(this.code, this.motif, this.geste);
  final String code, motif, geste;
  @override
  String toString() => '$code : $motif';
}

/// Le résultat d'une opération : le NOUVEAU texte du réglage (à enregistrer comme une version datée), ou un refus.
class ResultatListe {
  const ResultatListe.ok(String this.texte) : refus = null;
  const ResultatListe.refus(RefusListe this.refus) : texte = null;
  final String? texte;
  final RefusListe? refus;
  bool get ok => refus == null;
}

String _t(Object? v) => '${v ?? ''}'.trim();
String _cleComparaison(String s) => normaliser(s).trim().replaceAll(RegExp(r'\s+'), ' ');

/// Lit le texte d'un réglage de liste : éléments séparés par « ; », archivés marqués d'un tilde, codés « code=Libellé|ton ». Vides et doublons (même clé) ignorés.
List<ElementListe> lireListeReglable(Object? texte) {
  if (texte is! String) return const [];
  final vus = <String>{};
  final out = <ElementListe>[];
  for (final x in texte.split(';')) {
    var s = x.trim();
    if (s.isEmpty) continue;
    final archive = s.startsWith(listeMarqueArchive);
    if (archive) s = s.substring(listeMarqueArchive.length).trim();
    if (s.isEmpty) continue;
    final i = s.indexOf('=');
    final ElementListe e;
    if (i > 0) {
      final code = s.substring(0, i).trim();
      final reste = s.substring(i + 1);
      final j = reste.lastIndexOf('|');
      final (lib, q) = _libelleEtQuantite((j < 0 ? reste : reste.substring(0, j)).trim());
      e = ElementListe(code: code, libelle: lib.isEmpty ? code : lib, ton: j < 0 ? '' : reste.substring(j + 1).trim(), archive: archive, estCode: true, quantite: q);
    } else {
      final (lib, q) = _libelleEtQuantite(s);
      e = ElementListe(code: lib, libelle: lib, archive: archive, quantite: q);
    }
    if (vus.add(e.code)) out.add(e);
  }
  return out;
}

/// Écrit les éléments dans le texte du réglage (l'ordre est celui de la liste).
String ecrireListeReglable(List<ElementListe> elements) => elements.map((e) => e.brut).join('; ');

/// La liste est-elle CODÉE (au moins un élément « code=Libellé ») ?
bool listeEstCodee(List<ElementListe> l) => l.any((e) => e.estCode);

/// Les éléments ACTIFS (proposés à la saisie), dans l'ordre.
List<ElementListe> listeActifs(List<ElementListe> l) => [for (final e in l) if (!e.archive) e];

RefusListe? _refusLibelle(String libelle) {
  if (libelle.isEmpty) return const RefusListe('LISTE_LIBELLE_VIDE', 'Le libellé de l’élément est vide.', 'Écrire le libellé.');
  if (libelle.contains(';') || libelle.contains('=') || libelle.contains('|') || libelle.contains(listeMarqueQuantite) || libelle.startsWith(listeMarqueArchive)) {
    return const RefusListe('LISTE_LIBELLE_INTERDIT', 'Le libellé ne peut pas contenir « ; », « = », « | », « × » ni commencer par « ~ » (ils structurent la liste).',
        'Écrire le libellé sans ces caractères (la quantité se saisit à part).');
  }
  return null;
}

RefusListe? _refusDoublon(List<ElementListe> l, String libelle, {String? sauf}) {
  final k = _cleComparaison(libelle);
  for (final e in l) {
    if (e.code == sauf) continue;
    if (_cleComparaison(e.libelle) == k) {
      return e.archive
          ? RefusListe('LISTE_DOUBLON_ARCHIVE', 'L’élément « ${e.libelle} » existe déjà, archivé.', 'Le restaurer au lieu de le recréer.')
          : RefusListe('LISTE_DOUBLON', 'L’élément « ${e.libelle} » existe déjà dans la liste.', 'Choisir un autre libellé.');
    }
  }
  return null;
}

ElementListe? _element(List<ElementListe> l, String cle) {
  for (final e in l) {
    if (e.code == cle) return e;
  }
  return null;
}

RefusListe _inconnu(String cle) => RefusListe('LISTE_ELEMENT_INCONNU', 'L’élément « $cle » n’est pas dans la liste.', 'Rouvrir la liste et choisir un élément.');

/// Le code d'un nouvel élément d'une liste codée : le libellé sans accents ni ponctuation (« Urgence vitale » → `urgence_vitale`), rendu unique par un suffixe.
String listeCodeNouveau(List<ElementListe> l, String libelle) {
  var base = normaliser(libelle).replaceAll(RegExp(r'[^a-z0-9]+'), '_').replaceAll(RegExp(r'^_+|_+$'), '');
  if (base.isEmpty) base = 'element';
  final pris = {for (final e in l) e.code};
  var c = base;
  for (var n = 2; pris.contains(c); n++) {
    c = '${base}_$n';
  }
  return c;
}

int? _quantiteLue(Object? v) {
  if (v is num) return v == v.roundToDouble() ? v.toInt() : null;
  final s = _t(v);
  return s.isEmpty ? null : int.tryParse(s);
}

const RefusListe _refusQuantite = RefusListe('LISTE_QUANTITE_INVALIDE', 'La quantité doit être un nombre entier positif.', 'Saisir la quantité (1 ou plus).');

/// AJOUTER un élément en fin de liste. [avecQuantite] : une ligne de COMPOSITION (M, kits d'urgence) porte sa [quantite], entière et positive. Refus : libellé vide ou
/// interdit, doublon (actif ou archivé), quantité absente ou invalide.
ResultatListe listeAjouter(Object? texte, Object? libelle, {bool avecQuantite = false, Object? quantite}) {
  final l = lireListeReglable(texte);
  final lib = _t(libelle);
  final r = _refusLibelle(lib) ?? _refusDoublon(l, lib);
  if (r != null) return ResultatListe.refus(r);
  final q = avecQuantite ? _quantiteLue(quantite) : null;
  if (avecQuantite && (q == null || q <= 0)) return const ResultatListe.refus(_refusQuantite);
  final e = listeEstCodee(l) ? ElementListe(code: listeCodeNouveau(l, lib), libelle: lib, estCode: true, quantite: q) : ElementListe(code: lib, libelle: lib, quantite: q);
  return ResultatListe.ok(ecrireListeReglable([...l, e]));
}

/// CHANGER LA QUANTITÉ de la ligne [cle] (composition d'un kit). Refus : élément inconnu, quantité invalide ou inchangée.
ResultatListe listeChangerQuantite(Object? texte, String cle, Object? quantite) {
  final l = lireListeReglable(texte);
  final e = _element(l, cle);
  if (e == null) return ResultatListe.refus(_inconnu(cle));
  final q = _quantiteLue(quantite);
  if (q == null || q <= 0) return const ResultatListe.refus(_refusQuantite);
  if (q == e.quantite) return const ResultatListe.refus(RefusListe('LISTE_QUANTITE_INCHANGEE', 'La quantité est inchangée.', 'Saisir la nouvelle quantité, ou fermer.'));
  return ResultatListe.ok(ecrireListeReglable([for (final x in l) x.code == cle ? x.copie(quantite: q) : x]));
}

/// MODIFIER LE LIBELLÉ de l'élément [cle]. Liste codée : le code est gardé (les fiches déjà saisies ne bougent pas). Liste simple : le texte change pour les saisies suivantes,
/// les fiches gardent le leur. Refus : élément inconnu, libellé vide, interdit ou en double, libellé inchangé.
ResultatListe listeRenommer(Object? texte, String cle, Object? libelle) {
  final l = lireListeReglable(texte);
  final e = _element(l, cle);
  if (e == null) return ResultatListe.refus(_inconnu(cle));
  final lib = _t(libelle);
  if (lib == e.libelle) return const ResultatListe.refus(RefusListe('LISTE_LIBELLE_INCHANGE', 'Le libellé est inchangé.', 'Écrire le nouveau libellé, ou fermer.'));
  final r = _refusLibelle(lib) ?? _refusDoublon(l, lib, sauf: e.code);
  if (r != null) return ResultatListe.refus(r);
  return ResultatListe.ok(ecrireListeReglable([for (final x in l) x.code == cle ? (x.estCode ? x.copie(libelle: lib) : x.copie(libelle: lib, code: lib)) : x]));
}

/// DÉPLACER l'élément [cle] de [pas] rangs (−1 : monter, +1 : descendre). Refus : élément inconnu, déplacement hors de la liste.
ResultatListe listeDeplacer(Object? texte, String cle, int pas) {
  final l = [...lireListeReglable(texte)];
  final i = l.indexWhere((e) => e.code == cle);
  if (i < 0) return ResultatListe.refus(_inconnu(cle));
  final j = i + pas;
  if (pas == 0 || j < 0 || j >= l.length) {
    return const ResultatListe.refus(RefusListe('LISTE_DEPLACEMENT_IMPOSSIBLE', 'L’élément est déjà en tête ou en fin de liste.', 'Le déplacer dans l’autre sens.'));
  }
  final e = l.removeAt(i);
  l.insert(j, e);
  return ResultatListe.ok(ecrireListeReglable(l));
}

/// ARCHIVER l'élément [cle] (RG-14 : il reste dans le réglage, n'est plus proposé, se lit toujours sur les fiches). Refus : élément inconnu ou déjà archivé ; dernier élément
/// actif d'une liste qui ne peut pas être vide ([peutEtreVide] faux : une liste vide retomberait sur sa graine).
ResultatListe listeArchiver(Object? texte, String cle, {bool peutEtreVide = false}) {
  final l = lireListeReglable(texte);
  final e = _element(l, cle);
  if (e == null) return ResultatListe.refus(_inconnu(cle));
  if (e.archive) return ResultatListe.refus(RefusListe('LISTE_DEJA_ARCHIVE', 'L’élément « ${e.libelle} » est déjà archivé.', 'Le restaurer s’il doit revenir.'));
  if (!peutEtreVide && listeActifs(l).length <= 1) {
    return const ResultatListe.refus(RefusListe('LISTE_DERNIER_ELEMENT', 'C’est le dernier élément actif : une liste de choix ne reste jamais vide.', 'Ajouter d’abord l’élément qui le remplace, puis archiver celui-ci.'));
  }
  return ResultatListe.ok(ecrireListeReglable([for (final x in l) x.code == cle ? x.copie(archive: true) : x]));
}

/// RESTAURER l'élément archivé [cle]. Refus : élément inconnu ou non archivé.
ResultatListe listeRestaurer(Object? texte, String cle) {
  final l = lireListeReglable(texte);
  final e = _element(l, cle);
  if (e == null) return ResultatListe.refus(_inconnu(cle));
  if (!e.archive) return ResultatListe.refus(RefusListe('LISTE_NON_ARCHIVE', 'L’élément « ${e.libelle} » n’est pas archivé.', 'Aucun geste.'));
  return ResultatListe.ok(ecrireListeReglable([for (final x in l) x.code == cle ? x.copie(archive: false) : x]));
}
