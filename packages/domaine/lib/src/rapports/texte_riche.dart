/// TEXTE RICHE (éditeur de texte type Quill, Direction, 23/11/2026) : le contenu est stocké en JSON au format DELTA (liste d'opérations `insert`) ; ce fichier en est le
/// RENDU en Dart pur, partagé par le poste, le mobile et la mère (aucune dépendance à l'éditeur) :
///
///  * [texteRicheEnTexte] : le texte brut (recherche, empreinte d'un consentement, export du texte) ;
///  * [texteRicheEnHtml] : un HTML ASSAINI : liste blanche de balises, texte toujours échappé, aucun attribut hors `href` (http, https, mailto) et `text-align` ;
///    jamais de script, de style libre, de gestionnaire d'événement ni d'URL `javascript:` ;
///  * [texteRicheLignes] : les lignes typées (titre, puce, numéro, citation, alignement, passages gras/italique/souligné) que l'impression met sur le papier à en-tête officiel.
///
/// Un refus se nomme (`code`, `motif`, `geste`) : [texteRicheRefus]. Le format n'accepte QUE des insertions de texte : une image, une vidéo ou toute autre intégration est refusée
/// (le logiciel est hors ligne et rien n'est tiré d'Internet). Les attributs inconnus (couleur, police, taille) sont ignorés au rendu : le gabarit officiel règle la mise en forme.
library;

import 'dart:convert';

/// Longueur maximale d'un texte riche (caractères insérés) : au-delà, refus nommé (un document, pas un livre).
const int texteRicheLongueurMax = 200000;

const String codeTexteRicheJson = 'TEXTE_RICHE_JSON_INVALIDE';
const String codeTexteRicheFormat = 'TEXTE_RICHE_FORMAT_INVALIDE';
const String codeTexteRicheOperation = 'TEXTE_RICHE_OPERATION_REFUSEE';
const String codeTexteRicheIntegration = 'TEXTE_RICHE_INTEGRATION_REFUSEE';
const String codeTexteRicheTropLong = 'TEXTE_RICHE_TROP_LONG';

/// Un refus nommé du texte riche.
class RefusTexteRiche {
  const RefusTexteRiche(this.code, this.motif, this.geste);
  final String code;
  final String motif;
  final String geste;
  @override
  String toString() => '$code : $motif';
}

/// Le type d'une ligne du texte riche.
enum TypeLigneRiche { paragraphe, titre, puce, numero, citation, code }

/// Un passage de texte d'une même mise en forme.
class PassageRiche {
  const PassageRiche(this.texte, {this.gras = false, this.italique = false, this.souligne = false, this.barre = false, this.lien});
  final String texte;
  final bool gras, italique, souligne, barre;

  /// L'adresse du lien, seulement si son schéma est http, https ou mailto ; sinon `null` (le texte reste, le lien tombe).
  final String? lien;
}

/// Une ligne du texte riche : ses passages et sa mise en page.
class LigneRiche {
  const LigneRiche(this.passages, {this.type = TypeLigneRiche.paragraphe, this.niveau = 1, this.alignement = 'gauche', this.retrait = 0, this.numero = 0});
  final List<PassageRiche> passages;
  final TypeLigneRiche type;

  /// Niveau d'un titre (1 à 3).
  final int niveau;

  /// `gauche`, `centre`, `droite` ou `justifie`.
  final String alignement;
  final int retrait;

  /// Rang dans une liste numérotée (1, 2, 3 … ; recommence quand la liste est interrompue) ; 0 hors liste numérotée.
  final int numero;

  String get texte => passages.map((p) => p.texte).join();
  bool get vide => texte.trim().isEmpty;
}

/// Le texte riche est-il VIDE (aucun caractère visible) ? Un JSON illisible est vide.
bool texteRicheVide(String? json) {
  if (json == null || json.trim().isEmpty) return true;
  final l = texteRicheLignes(json);
  return l.every((x) => x.vide);
}

/// Le refus d'un document Delta, ou `null` s'il est acceptable. Un document vide (chaîne vide) est accepté : il n'y a rien à refuser.
RefusTexteRiche? texteRicheRefus(String? json) {
  if (json == null || json.trim().isEmpty) return null;
  final Object? d;
  try {
    d = jsonDecode(json);
  } catch (_) {
    return const RefusTexteRiche(codeTexteRicheJson, 'Le contenu n’est pas un JSON lisible.', 'Reprendre le texte dans l’éditeur, ou choisir un fichier exporté par le logiciel.');
  }
  final ops = d is Map ? d['ops'] : d;
  if (ops is! List) {
    return const RefusTexteRiche(codeTexteRicheFormat, 'Le contenu n’est pas un document de texte riche (liste d’insertions attendue).', 'Reprendre le texte dans l’éditeur.');
  }
  var n = 0;
  for (final o in ops) {
    if (o is! Map) return const RefusTexteRiche(codeTexteRicheFormat, 'Une opération du document n’est pas un objet.', 'Reprendre le texte dans l’éditeur.');
    if (!o.containsKey('insert')) {
      return const RefusTexteRiche(codeTexteRicheOperation, 'Le document contient autre chose que des insertions de texte (suppression, retenue).', 'Exporter de nouveau le texte depuis l’éditeur.');
    }
    final ins = o['insert'];
    if (ins is! String) {
      return const RefusTexteRiche(codeTexteRicheIntegration, 'Une image, une vidéo ou un objet intégré est refusé : le texte riche ne porte que du texte.', 'Retirer l’élément intégré.');
    }
    n += ins.length;
    if (n > texteRicheLongueurMax) {
      return RefusTexteRiche(codeTexteRicheTropLong, 'Le texte dépasse $texteRicheLongueurMax caractères.', 'Raccourcir le texte.');
    }
  }
  return null;
}

/// Le document Delta (JSON) d'un TEXTE SIMPLE : une insertion, terminée par un saut de ligne. Sert à migrer un texte existant vers l'éditeur riche sans rien perdre.
String texteRicheDepuisTexte(String texte) {
  var t = texte.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  if (!t.endsWith('\n')) t = '$t\n';
  return jsonEncode([
    {'insert': t}
  ]);
}

List<Map<String, Object?>> _ops(String? json) {
  if (json == null || json.trim().isEmpty || texteRicheRefus(json) != null) return const [];
  final d = jsonDecode(json);
  final ops = d is Map ? d['ops'] as List : d as List;
  return [for (final o in ops) (o as Map).cast<String, Object?>()];
}

String? _lienSur(Object? v) {
  if (v is! String) return null;
  final s = v.trim();
  return RegExp(r'^(https?://|mailto:)[^\s<>"]+$', caseSensitive: false).hasMatch(s) ? s : null;
}

/// Les LIGNES typées d'un document Delta. Les attributs de bloc (titre, liste, citation, alignement, retrait) sont portés par le saut de ligne qui ferme la ligne ;
/// les attributs de passage (gras, italique, souligné, barré, lien) par l'insertion elle-même. Un texte final sans saut de ligne forme une dernière ligne.
List<LigneRiche> texteRicheLignes(String? json) {
  final lignes = <LigneRiche>[];
  var passages = <PassageRiche>[];
  var rang = 0;

  void fermer(Map<String, Object?> blocs) {
    var type = TypeLigneRiche.paragraphe;
    var niveau = 1;
    final h = blocs['header'];
    if (h is num && h >= 1) {
      type = TypeLigneRiche.titre;
      niveau = h.toInt().clamp(1, 3);
    } else if (blocs['list'] == 'bullet') {
      type = TypeLigneRiche.puce;
    } else if (blocs['list'] == 'ordered') {
      type = TypeLigneRiche.numero;
    } else if (blocs['blockquote'] == true) {
      type = TypeLigneRiche.citation;
    } else if (blocs['code-block'] != null && blocs['code-block'] != false) {
      type = TypeLigneRiche.code;
    }
    rang = type == TypeLigneRiche.numero ? rang + 1 : 0;
    final a = switch (blocs['align']) { 'center' => 'centre', 'right' => 'droite', 'justify' => 'justifie', _ => 'gauche' };
    final r = blocs['indent'] is num ? (blocs['indent'] as num).toInt().clamp(0, 8) : 0;
    lignes.add(LigneRiche(passages, type: type, niveau: niveau, alignement: a, retrait: r, numero: type == TypeLigneRiche.numero ? rang : 0));
    passages = <PassageRiche>[];
  }

  for (final o in _ops(json)) {
    final ins = o['insert'] as String;
    final attrs = (o['attributes'] is Map) ? (o['attributes'] as Map).cast<String, Object?>() : const <String, Object?>{};
    final morceaux = ins.split('\n');
    for (var i = 0; i < morceaux.length; i++) {
      final m = morceaux[i];
      if (m.isNotEmpty) {
        passages.add(PassageRiche(m, gras: attrs['bold'] == true, italique: attrs['italic'] == true, souligne: attrs['underline'] == true, barre: attrs['strike'] == true, lien: _lienSur(attrs['link'])));
      }
      if (i < morceaux.length - 1) fermer(attrs);
    }
  }
  if (passages.isNotEmpty) fermer(const {});
  // Les lignes vides de queue ne disent rien.
  while (lignes.isNotEmpty && lignes.last.vide && lignes.last.type == TypeLigneRiche.paragraphe) {
    lignes.removeLast();
  }
  return lignes;
}

/// Le TEXTE BRUT : une ligne par ligne du document ; « • » devant une puce, « 1. » devant un numéro, deux espaces par retrait, « > » devant une citation.
String texteRicheEnTexte(String? json) {
  final b = StringBuffer();
  final ls = texteRicheLignes(json);
  for (var i = 0; i < ls.length; i++) {
    final l = ls[i];
    final marge = '  ' * l.retrait;
    final tete = switch (l.type) {
      TypeLigneRiche.puce => '• ',
      TypeLigneRiche.numero => '${l.numero}. ',
      TypeLigneRiche.citation => '> ',
      _ => '',
    };
    if (i > 0) b.write('\n');
    b.write('$marge$tete${l.texte}');
  }
  return b.toString();
}

String _echapper(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;').replaceAll("'", '&#39;');

String _passageHtml(PassageRiche p) {
  var h = _echapper(p.texte);
  if (p.gras) h = '<strong>$h</strong>';
  if (p.italique) h = '<em>$h</em>';
  if (p.souligne) h = '<u>$h</u>';
  if (p.barre) h = '<s>$h</s>';
  if (p.lien != null) h = '<a href="${_echapper(p.lien!)}" rel="noopener noreferrer">$h</a>';
  return h;
}

String _styleAlign(LigneRiche l) => switch (l.alignement) {
      'centre' => ' style="text-align:center"',
      'droite' => ' style="text-align:right"',
      'justifie' => ' style="text-align:justify"',
      _ => '',
    };

/// Le HTML ASSAINI d'un document Delta (fragment, sans `<html>` ni `<body>`) : balises de la liste blanche seulement ([texteRicheBalisesAutorisees]).
String texteRicheEnHtml(String? json) {
  final b = StringBuffer();
  String? ouverte;
  void ouvrir(String balise) {
    if (ouverte == balise) return;
    if (ouverte != null) b.write('</$ouverte>');
    b.write('<$balise>');
    ouverte = balise;
  }

  void fermerListe() {
    if (ouverte != null) b.write('</$ouverte>');
    ouverte = null;
  }

  for (final l in texteRicheLignes(json)) {
    final contenu = l.passages.map(_passageHtml).join();
    switch (l.type) {
      case TypeLigneRiche.puce:
        ouvrir('ul');
        b.write('<li${_styleAlign(l)}>$contenu</li>');
      case TypeLigneRiche.numero:
        ouvrir('ol');
        b.write('<li${_styleAlign(l)}>$contenu</li>');
      case TypeLigneRiche.titre:
        fermerListe();
        b.write('<h${l.niveau}${_styleAlign(l)}>$contenu</h${l.niveau}>');
      case TypeLigneRiche.citation:
        fermerListe();
        b.write('<blockquote${_styleAlign(l)}>$contenu</blockquote>');
      case TypeLigneRiche.code:
        fermerListe();
        b.write('<pre>${_echapper(l.texte)}</pre>');
      case TypeLigneRiche.paragraphe:
        fermerListe();
        b.write('<p${_styleAlign(l)}>${contenu.isEmpty ? '<br>' : contenu}</p>');
    }
  }
  fermerListe();
  return b.toString();
}

/// LA LISTE BLANCHE des balises du HTML produit (et conservées par [texteRicheAssainirHtml]).
const List<String> texteRicheBalisesAutorisees = ['p', 'br', 'h1', 'h2', 'h3', 'strong', 'em', 'u', 's', 'ul', 'ol', 'li', 'blockquote', 'pre', 'a'];

/// ASSAINIT un HTML quelconque : seules les balises de la liste blanche restent, sans autre attribut que `href` (http, https, mailto) et `style="text-align:…"` ;
/// le contenu de `script`, `style`, `iframe`, `object`, `embed`, `template` et des commentaires disparaît ; le texte reste échappé. Idempotent.
String texteRicheAssainirHtml(String html) {
  var s = html.replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '');
  for (final dangereuse in ['script', 'style', 'iframe', 'object', 'embed', 'template', 'svg', 'math']) {
    s = s.replaceAll(RegExp('<$dangereuse\\b[^>]*>.*?</$dangereuse\\s*>', caseSensitive: false, dotAll: true), '');
    s = s.replaceAll(RegExp('<$dangereuse\\b[^>]*>', caseSensitive: false), '');
  }
  final b = StringBuffer();
  var i = 0;
  final balise = RegExp(r'<(/?)([a-zA-Z][a-zA-Z0-9]*)([^>]*)>');
  for (final m in balise.allMatches(s)) {
    b.write(_texteSur(s.substring(i, m.start)));
    i = m.end;
    final nom = m.group(2)!.toLowerCase();
    if (!texteRicheBalisesAutorisees.contains(nom)) continue;
    if (m.group(1) == '/') {
      b.write('</$nom>');
      continue;
    }
    final attrs = StringBuffer();
    if (nom == 'a') {
      final href = RegExp(r'''href\s*=\s*(?:"([^"]*)"|'([^']*)')''', caseSensitive: false).firstMatch(m.group(3)!);
      final lien = _lienSur(href?.group(1) ?? href?.group(2));
      if (lien != null) attrs.write(' href="${_echapper(lien)}" rel="noopener noreferrer"');
    }
    final st = RegExp(r'''style\s*=\s*(?:"([^"]*)"|'([^']*)')''', caseSensitive: false).firstMatch(m.group(3)!);
    final al = RegExp(r'^\s*text-align\s*:\s*(left|center|right|justify)\s*;?\s*$', caseSensitive: false).firstMatch(st?.group(1) ?? st?.group(2) ?? '');
    if (al != null && nom != 'a' && nom != 'br') attrs.write(' style="text-align:${al.group(1)!.toLowerCase()}"');
    b.write('<$nom$attrs>');
  }
  b.write(_texteSur(s.substring(i)));
  return b.toString();
}

/// Du texte hors balise : tout `<` ou `>` isolé est échappé, les entités déjà écrites restent.
String _texteSur(String t) => t.replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');
