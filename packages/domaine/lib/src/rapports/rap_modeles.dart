/// MODÈLES DE RAPPORTS ÉDITABLES (Direction, 23/11/2026) : un modèle est un nom, un destinataire, des sections cochées et deux textes riches (introduction, conclusion).
///
///  * Une VERSION de modèle est IMMUABLE et datée (famille B de la synchronisation, comme les régimes individuels) : modifier = ajouter la version suivante AVEC SON MOTIF ; archiver (RG-14) =
///    ajouter une version « archivée » ; jamais de réécriture ni de suppression. La mère fait foi. Un même modèle (la LIGNÉE) se reconnaît à son `code`.
///  * Les QUATRE MODÈLES D'ORIGINE ([rapModeles]) sont la GRAINE : lus du code, jamais copiés en base d'office, jamais écrasés ; en modifier un ajoute une version qui prend le relais,
///    la graine reste la version 0 consultable.
///  * Un rapport déjà généré garde le texte du modèle TEL QU'IL ÉTAIT : [rapModeleCopieFigee] en prend une copie (code, version, textes) au moment de la génération.
///  * L'écriture est un geste réservé réglable par rôle (`rapports_modeles_editer`, `gesteRapportsModelesEditer`) : aucun rôle n'est écrit ici.
///  * Un refus se nomme (`code`, `motif`, `geste`) : [RefusRapModele].
library;

import 'dart:convert';

import 'rap_regles.dart';
import 'texte_riche.dart';

/// La collection des versions de modèles de rapports.
const String colModelesRapports = 'modelesRapports';

/// Le format d'échange d'un modèle (fichier JSON du logiciel).
const String rapModeleFormat = 'sigh-modele-rapport';
const int rapModeleFormatVersion = 1;

/// Taille maximale d'un fichier de modèle importé (octets) : un modèle n'est pas un livre.
const int rapModeleImportTailleMax = 1000000;

const String codeModeleNomRequis = 'MODELE_NOM_REQUIS';
const String codeModeleSectionRequise = 'MODELE_SECTION_REQUISE';
const String codeModeleSectionInconnue = 'MODELE_SECTION_INCONNUE';
const String codeModeleRapportMotifRequis = 'MODELE_MOTIF_REQUIS';
const String codeModeleNomEnDouble = 'MODELE_NOM_EN_DOUBLE';
const String codeModeleTexteInvalide = 'MODELE_TEXTE_INVALIDE';
const String codeModeleIntrouvable = 'MODELE_INTROUVABLE';
const String codeModeleDejaArchive = 'MODELE_DEJA_ARCHIVE';
const String codeModeleGesteReserve = 'MODELE_GESTE_RESERVE';
const String codeImportJson = 'MODELE_IMPORT_JSON_INVALIDE';
const String codeImportFormat = 'MODELE_IMPORT_FORMAT_INCONNU';
const String codeImportVersion = 'MODELE_IMPORT_VERSION_NON_SUPPORTEE';
const String codeImportTropGrand = 'MODELE_IMPORT_TROP_GRAND';

class RefusRapModele {
  const RefusRapModele(this.code, this.motif, this.geste);
  final String code;
  final String motif;
  final String geste;
  @override
  String toString() => '$code : $motif';
}

/// Une version d'un modèle de rapport.
class RapModeleEdite {
  const RapModeleEdite({
    required this.code,
    required this.version,
    required this.dateEffet,
    required this.nom,
    required this.destinataire,
    required this.sections,
    this.introRiche = '',
    this.conclusionRiche = '',
    this.motif = '',
    this.archive = false,
    this.graine = false,
    this.id,
    this.creePar = '',
  });

  /// L'identité de la lignée (stable d'une version à l'autre).
  final String code;

  /// 0 pour la graine ; 1, 2, 3 … pour les versions écrites.
  final int version;
  final String dateEffet;
  final String nom, destinataire;
  final List<String> sections;

  /// Documents Delta (JSON) ; vide : pas de texte.
  final String introRiche, conclusionRiche;
  final String motif;
  final bool archive;
  final bool graine;

  /// L'identifiant de la fiche en base (`null` pour la graine).
  final String? id;
  final String creePar;

  String get introTexte => texteRicheEnTexte(introRiche);
  String get conclusionTexte => texteRicheEnTexte(conclusionRiche);

  RapModeleEdite avec({String? nom, String? destinataire, List<String>? sections, String? introRiche, String? conclusionRiche}) => RapModeleEdite(
      code: code,
      version: version,
      dateEffet: dateEffet,
      nom: nom ?? this.nom,
      destinataire: destinataire ?? this.destinataire,
      sections: sections ?? this.sections,
      introRiche: introRiche ?? this.introRiche,
      conclusionRiche: conclusionRiche ?? this.conclusionRiche,
      motif: motif,
      archive: archive,
      graine: graine,
      id: id,
      creePar: creePar);

  static RapModeleEdite depuisFiche(Map<String, Object?> f) => RapModeleEdite(
        code: '${f['code'] ?? ''}',
        version: (f['version'] is num) ? (f['version'] as num).toInt() : (int.tryParse('${f['version'] ?? ''}') ?? 0),
        dateEffet: '${f['dateEffet'] ?? ''}',
        nom: '${f['nom'] ?? ''}',
        destinataire: '${f['destinataire'] ?? ''}',
        sections: [for (final s in (f['sections'] is List ? f['sections'] as List : const [])) '$s'],
        introRiche: '${f['introRiche'] ?? ''}',
        conclusionRiche: '${f['conclusionRiche'] ?? ''}',
        motif: '${f['motif'] ?? ''}',
        archive: f['archive'] == true,
        id: f['id'] == null ? null : '${f['id']}',
        creePar: '${f['creePar'] ?? ''}',
      );

  /// La fiche à écrire (champs métier seulement : l'identité, le statut et l'horodatage sont posés par la collection).
  Map<String, Object?> versFiche() => {
        'code': code,
        'version': version,
        'dateEffet': dateEffet,
        'nom': nom,
        'destinataire': destinataire,
        'sections': List<String>.of(sections),
        'introRiche': introRiche,
        'conclusionRiche': conclusionRiche,
        'motif': motif,
        'archive': archive,
        if (creePar.isNotEmpty) 'creePar': creePar,
      };
}

/// LA GRAINE : les quatre modèles d'origine, version 0, lus du code.
List<RapModeleEdite> get rapModelesGraine => [
      for (final (i, m) in rapModeles.indexed)
        RapModeleEdite(code: 'GRAINE-${i + 1}', version: 0, dateEffet: '', nom: m.nom, destinataire: m.destinataire, sections: List<String>.of(m.sections), graine: true),
    ];

/// Les versions stockées (fiches actives de la collection), triées par numéro.
List<RapModeleEdite> _versions(Iterable<Map<String, Object?>> fiches) {
  final l = [for (final f in fiches) if ('${f['statut'] ?? 'actif'}' != 'archive') RapModeleEdite.depuisFiche(f)];
  l.sort((a, b) => a.version.compareTo(b.version));
  return l;
}

/// L'HISTORIQUE d'un modèle, de la version la plus récente à la plus ancienne ; la graine (version 0) clôt l'historique d'un modèle d'origine.
List<RapModeleEdite> rapModeleHistorique(Iterable<Map<String, Object?>> fiches, String code) {
  final l = [for (final v in _versions(fiches)) if (v.code == code) v];
  l.sort((a, b) => b.version.compareTo(a.version));
  for (final g in rapModelesGraine) {
    if (g.code == code) l.add(g);
  }
  return l;
}

/// Les modèles EN VIGUEUR : la graine, remplacée par sa version la plus récente quand il y en a une, puis les modèles créés ; les modèles archivés n'y figurent que sur demande.
List<RapModeleEdite> rapModelesEnVigueur(Iterable<Map<String, Object?>> fiches, {bool avecArchives = false}) {
  final versions = _versions(fiches);
  final derniers = <String, RapModeleEdite>{};
  for (final v in versions) {
    final c = derniers[v.code];
    if (c == null || v.version > c.version) derniers[v.code] = v;
  }
  final res = <RapModeleEdite>[];
  for (final g in rapModelesGraine) {
    res.add(derniers.remove(g.code) ?? g);
  }
  final autres = derniers.values.toList()..sort((a, b) => a.nom.toLowerCase().compareTo(b.nom.toLowerCase()));
  res.addAll(autres);
  return avecArchives ? res : [for (final m in res) if (!m.archive) m];
}

/// Le modèle de ce [code] en vigueur (archivé compris), ou `null`.
RapModeleEdite? rapModeleParCode(Iterable<Map<String, Object?>> fiches, String code) {
  for (final m in rapModelesEnVigueur(fiches, avecArchives: true)) {
    if (m.code == code) return m;
  }
  return null;
}

/// Un CODE de lignée neuf, propre au poste qui le crée (deux postes hors ligne ne s'entrechoquent pas).
String rapCodeModele(String etiquettePoste, DateTime maintenant) => 'MOD-${etiquettePoste.isEmpty ? 'X' : etiquettePoste}-${maintenant.toUtc().millisecondsSinceEpoch.toRadixString(36).toUpperCase()}';

/// Le refus d'un modèle à ENREGISTRER, ou `null`. [code] : la lignée en cours d'écriture (un nom déjà pris par UNE AUTRE lignée active est refusé) ; [motif] est exigé dès qu'il s'agit
/// d'une nouvelle version d'une lignée existante ([nouvelleVersion]).
RefusRapModele? rapRefusModele({
  required String nom,
  required List<String> sections,
  required String introRiche,
  required String conclusionRiche,
  required String code,
  required Iterable<Map<String, Object?>> fiches,
  bool nouvelleVersion = false,
  String motif = '',
}) {
  if (nom.trim().isEmpty) {
    return const RefusRapModele(codeModeleNomRequis, 'Le modèle porte un nom.', 'Saisir le nom du modèle.');
  }
  if (sections.isEmpty) {
    return const RefusRapModele(codeModeleSectionRequise, 'Un modèle comporte au moins une section.', 'Cocher au moins une section.');
  }
  final connues = rapSections.map((s) => s.id).toSet();
  for (final s in sections) {
    if (!connues.contains(s)) return RefusRapModele(codeModeleSectionInconnue, 'La section « $s » n’existe pas.', 'Cocher seulement des sections de la liste.');
  }
  if (nouvelleVersion && motif.trim().isEmpty) {
    return const RefusRapModele(codeModeleRapportMotifRequis, 'Toute modification d’un modèle s’écrit avec son motif.', 'Dire pourquoi le modèle change.');
  }
  for (final t in [introRiche, conclusionRiche]) {
    final r = texteRicheRefus(t);
    if (r != null) return RefusRapModele(codeModeleTexteInvalide, r.motif, r.geste);
  }
  final cle = nom.trim().toLowerCase();
  for (final m in rapModelesEnVigueur(fiches)) {
    if (m.code != code && m.nom.trim().toLowerCase() == cle) {
      return RefusRapModele(codeModeleNomEnDouble, 'Un modèle « ${m.nom} » existe déjà.', 'Choisir un autre nom, ou modifier le modèle existant.');
    }
  }
  return null;
}

/// La NOUVELLE VERSION d'un modèle existant ([courant] : la version en vigueur). La date d'effet est celle de l'écriture ([date], AAAA-MM-JJ).
RapModeleEdite rapNouvelleVersion(
  RapModeleEdite courant, {
  required String date,
  required String motif,
  required String nom,
  required String destinataire,
  required List<String> sections,
  required String introRiche,
  required String conclusionRiche,
  String creePar = '',
}) =>
    RapModeleEdite(
        code: courant.code,
        version: courant.version + 1,
        dateEffet: date,
        nom: nom.trim(),
        destinataire: destinataire,
        sections: sections,
        introRiche: introRiche,
        conclusionRiche: conclusionRiche,
        motif: motif.trim(),
        creePar: creePar);

/// La PREMIÈRE version d'un modèle créé (ou dupliqué, ou importé).
RapModeleEdite rapPremiereVersion({
  required String code,
  required String date,
  required String nom,
  required String destinataire,
  required List<String> sections,
  required String introRiche,
  required String conclusionRiche,
  String motif = 'Création',
  String creePar = '',
}) =>
    RapModeleEdite(
        code: code,
        version: 1,
        dateEffet: date,
        nom: nom.trim(),
        destinataire: destinataire,
        sections: sections,
        introRiche: introRiche,
        conclusionRiche: conclusionRiche,
        motif: motif,
        creePar: creePar);

/// Le refus d'un ARCHIVAGE, ou `null` (le motif est exigé ; un modèle déjà archivé ne s'archive pas deux fois).
RefusRapModele? rapRefusArchivage(RapModeleEdite courant, String motif) {
  if (courant.archive) return const RefusRapModele(codeModeleDejaArchive, 'Ce modèle est déjà archivé.', 'Le rétablir pour le réutiliser.');
  if (motif.trim().isEmpty) return const RefusRapModele(codeModeleRapportMotifRequis, 'Archiver un modèle se dit avec son motif.', 'Dire pourquoi le modèle est archivé.');
  return null;
}

/// La version « archivée » (ou « rétablie », [archive] faux) qui prend le relais : rien n'est supprimé (RG-14), l'historique reste entier.
RapModeleEdite rapVersionArchivage(RapModeleEdite courant, {required String date, required String motif, required bool archive, String creePar = ''}) => RapModeleEdite(
    code: courant.code,
    version: courant.version + 1,
    dateEffet: date,
    nom: courant.nom,
    destinataire: courant.destinataire,
    sections: courant.sections,
    introRiche: courant.introRiche,
    conclusionRiche: courant.conclusionRiche,
    motif: motif.trim(),
    archive: archive,
    creePar: creePar);

/// La garde de la collection : une version écrite ne se réécrit ni ne s'archive physiquement (une nouvelle version porte tout changement). `null` : l'opération passe.
String? gardeModeleRapport(String operation) => operation == 'modifier' || operation == 'archiver'
    ? 'MODELE_RAPPORT_FIGE : une version de modèle de rapport ne se réécrit pas. Geste : enregistrer une nouvelle version avec son motif (ou archiver le modèle par le bouton « Archiver »).'
    : null;

/// Le NOM de duplication : « Copie de … », rendu unique parmi les modèles actifs.
String rapNomDuplication(String nom, Iterable<Map<String, Object?>> fiches) {
  final pris = {for (final m in rapModelesEnVigueur(fiches, avecArchives: true)) m.nom.trim().toLowerCase()};
  var n = 'Copie de ${nom.trim()}';
  var i = 2;
  while (pris.contains(n.toLowerCase())) {
    n = 'Copie de ${nom.trim()} ($i)';
    i++;
  }
  return n;
}

/// LA COPIE FIGÉE prise à la génération d'un rapport : le rapport garde le texte du modèle tel qu'il était, quoi qu'il devienne ensuite. Ne contient que des chaînes (aucune référence vivante).
Map<String, Object?> rapModeleCopieFigee(RapModeleEdite m) => {
      'modeleCode': m.code,
      'modeleVersion': m.version,
      'modeleNom': m.nom,
      'destinataire': m.destinataire,
      'sections': List<String>.of(m.sections),
      'introRiche': m.introRiche,
      'conclusionRiche': m.conclusionRiche,
    };

// ---------------------------------------------------------------------------------------------------------------------
// Échanges : export JSON / HTML / texte, import
// ---------------------------------------------------------------------------------------------------------------------

/// L'export JSON du logiciel : un fichier qu'un autre poste peut importer ([rapModeleImporter]). Pas d'identité de lignée : l'importé devient un modèle NOUVEAU.
String rapModeleExporterJson(RapModeleEdite m) => const JsonEncoder.withIndent('  ').convert({
      'format': rapModeleFormat,
      'formatVersion': rapModeleFormatVersion,
      'nom': m.nom,
      'destinataire': m.destinataire,
      'sections': m.sections,
      'introRiche': m.introRiche.isEmpty ? null : jsonDecode(m.introRiche),
      'conclusionRiche': m.conclusionRiche.isEmpty ? null : jsonDecode(m.conclusionRiche),
    });

/// Le résultat d'un import : le modèle (à enregistrer sous un code neuf) ou le refus nommé.
typedef ImportModele = ({RapModeleEdite? modele, RefusRapModele? refus});

/// IMPORTE un modèle depuis le contenu d'un fichier JSON du logiciel. Refus nommés : JSON illisible, fichier trop grand, format ou version inconnus, nom manquant, section inconnue,
/// texte riche invalide. Le code de lignée vient de l'appelant ([code]) : un fichier ne choisit jamais l'identité d'un modèle du poste.
ImportModele rapModeleImporter(String contenu, {required String code, required String date, String creePar = ''}) {
  ImportModele refus(String c, String m, String g) => (modele: null, refus: RefusRapModele(c, m, g));
  if (contenu.length > rapModeleImportTailleMax) {
    return refus(codeImportTropGrand, 'Le fichier dépasse ${rapModeleImportTailleMax ~/ 1000} ko.', 'Choisir un fichier exporté par le logiciel.');
  }
  final Object? d;
  try {
    d = jsonDecode(contenu);
  } catch (_) {
    return refus(codeImportJson, 'Le fichier n’est pas un JSON lisible.', 'Choisir un fichier de modèle exporté par le logiciel (.json).');
  }
  if (d is! Map || d['format'] != rapModeleFormat) {
    return refus(codeImportFormat, 'Ce fichier n’est pas un modèle de rapport du logiciel.', 'Choisir un fichier de modèle exporté par le logiciel (.json).');
  }
  if (d['formatVersion'] != rapModeleFormatVersion) {
    return refus(codeImportVersion, 'La version ${d['formatVersion']} du fichier n’est pas prise en charge (version $rapModeleFormatVersion attendue).', 'Exporter de nouveau le modèle avec la même version du logiciel.');
  }
  String riche(Object? v) => v == null ? '' : jsonEncode(v);
  final sections = d['sections'] is List ? [for (final s in d['sections'] as List) '$s'] : <String>[];
  final nom = '${d['nom'] ?? ''}';
  final intro = riche(d['introRiche']), conclusion = riche(d['conclusionRiche']);
  final r = rapRefusModele(nom: nom, sections: sections, introRiche: intro, conclusionRiche: conclusion, code: code, fiches: const []);
  if (r != null) return (modele: null, refus: r);
  return (
    modele: rapPremiereVersion(code: code, date: date, nom: nom, destinataire: '${d['destinataire'] ?? ''}', sections: sections, introRiche: intro, conclusionRiche: conclusion, motif: 'Import d’un fichier', creePar: creePar),
    refus: null
  );
}

/// L'export TEXTE d'un modèle : nom, destinataire, introduction, sections, conclusion.
String rapModeleExporterTexte(RapModeleEdite m) {
  final b = StringBuffer()
    ..writeln(m.nom)
    ..writeln('Destinataire : ${m.destinataire.isEmpty ? '—' : m.destinataire}');
  if (m.introTexte.isNotEmpty) {
    b
      ..writeln()
      ..writeln('Introduction')
      ..writeln(m.introTexte);
  }
  b
    ..writeln()
    ..writeln('Sections');
  for (final s in rapSections) {
    if (m.sections.contains(s.id)) b.writeln('- ${s.libelle}');
  }
  if (m.conclusionTexte.isNotEmpty) {
    b
      ..writeln()
      ..writeln('Conclusion')
      ..writeln(m.conclusionTexte);
  }
  return b.toString();
}

String _e(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

/// L'export HTML ASSAINI d'un modèle : un document autonome (aucune ressource externe : politique `default-src 'none'`), balises de la liste blanche seulement, jamais de script.
String rapModeleExporterHtml(RapModeleEdite m) {
  final b = StringBuffer()
    ..write('<!doctype html><html lang="fr"><head><meta charset="utf-8">')
    ..write('<meta http-equiv="Content-Security-Policy" content="default-src \'none\'; style-src \'unsafe-inline\'">')
    ..write('<title>${_e(m.nom)}</title></head><body>')
    ..write('<h1>${_e(m.nom)}</h1><p>Destinataire : ${_e(m.destinataire.isEmpty ? '—' : m.destinataire)}</p>');
  if (!texteRicheVide(m.introRiche)) b.write('<h2>Introduction</h2>${texteRicheAssainirHtml(texteRicheEnHtml(m.introRiche))}');
  b.write('<h2>Sections</h2><ul>');
  for (final s in rapSections) {
    if (m.sections.contains(s.id)) b.write('<li>${_e(s.libelle)}</li>');
  }
  b.write('</ul>');
  if (!texteRicheVide(m.conclusionRiche)) b.write('<h2>Conclusion</h2>${texteRicheAssainirHtml(texteRicheEnHtml(m.conclusionRiche))}');
  b.write('</body></html>');
  return b.toString();
}
