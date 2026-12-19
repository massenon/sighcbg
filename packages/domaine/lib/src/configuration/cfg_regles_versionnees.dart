/// LES RÈGLES VERSIONNÉES (Configuration v2, 07/12/2026, écrans « Règles de gestion » et « Paramètres ») : chaque paramètre du registre porte un STATUT « Validé » ou
/// « À valider », avec sa date d'effet, son auteur et son historique.
///
/// La VALIDATION d'un paramètre est une fiche AJOUTÉE (jamais une réécriture) de la collection [colValidationsParametres] : elle vise une VERSION précise (identifiant
/// `cle@date@version`, ou `cle@defaut@0` pour le défaut semé). Une nouvelle version du paramètre n'est donc pas validée tant qu'on ne l'a pas validée à son tour. Le défaut semé
/// d'une définition dont la source est documentée (sans « à valider », « à confirmer », « proposition », « attente ») est réputé validé par sa source ; tout autre est « À valider ».
///
/// S'y ajoutent deux paramètres : le plafond des avances sur salaire en mois (décision du 06/12/2026, `plafond_avance_mois_salaire`, 3 par défaut) et la cotisation des
/// événements du personnel (SANS montant : à valider par la Direction). Fonctions PURES.
library;

import '../parametres/parametres.dart';
import '../parametres/parametres_clinique.dart' show seuilEntierDe;
import '../rh/rhc_regles.dart' show rhcCleMontantStandard;
import '../validation/decisions_en_attente.dart' show posteAdministrateur;

/// La collection des validations de paramètres (famille R : la mère écrit). NOUVELLE collection : à déclarer dans la synchronisation.
const String colValidationsParametres = 'validationsParametres';

/// Les statuts.
const String statutParametreValide = 'Validé';
const String statutParametreAValider = 'À valider';

/// L'identifiant de la version EN VIGUEUR d'un paramètre à [date] (le défaut semé : `cle@defaut@0`).
String idVersionEnVigueur(String cle, List<Parametre> versions, String date, {DefinitionParametre? definition}) {
  final r = Parametres.resoudre(cle, versions, date, definition: definition);
  if (!r.ok || r.valeur!.origine == 'defaut') return Parametres.idVersion(cle, null, 0);
  return Parametres.idVersion(cle, r.valeur!.dateEffet, r.valeur!.version);
}

/// La source d'un défaut est-elle DOCUMENTÉE (rien « à valider ») ?
bool sourceDocumentee(DefinitionParametre? d) {
  final s = (d?.source ?? '').toLowerCase();
  if (s.isEmpty) return false;
  return !RegExp(r'valider|confirmer|proposition|attente|provisoire').hasMatch(s);
}

/// Le statut d'un paramètre à une date.
class StatutParametre {
  const StatutParametre(
      {required this.statut, required this.versionId, required this.dateEffet, required this.auteur, this.validePar, this.valideLe, this.valideRole, this.aContresigner = false, required this.motif});
  final String statut;

  /// Le rôle (code) qui a validé la version en vigueur (I, 09/12/2026 : la mention dit le rôle et la date, jamais un nom).
  final String? valideRole;

  /// I (Direction, 09/12/2026) : valeur ADOPTÉE par la Direction dont la contresignature du professionnel nommé reste à recueillir (statut « Validé », sans validation
  /// enregistrée). Le bouton « Valider » s'y offre au professionnel nommé ET à l'administrateur.
  final bool aContresigner;
  final String versionId;
  final String? dateEffet;
  final String auteur;
  final String? validePar;
  final String? valideLe;

  /// Ce que l'écran dit du statut, en une phrase.
  final String motif;
  bool get valide => statut == statutParametreValide;
}

/// LE STATUT d'un paramètre à [date] : « Validé » si la version en vigueur porte une validation (ou si c'est un défaut à source documentée), « À valider » sinon.
StatutParametre statutParametre(String cle, List<Parametre> versions, Iterable<Map<String, Object?>> validations, String date, {DefinitionParametre? definition}) {
  final id = idVersionEnVigueur(cle, versions, date, definition: definition);
  final v = versions.where((x) => x.id == id).firstOrNull;
  final auteur = v?.auteur ?? 'Défaut semé';
  final val = [for (final f in validations) if (f['versionId'] == id && f['statut'] != 'archive') f]..sort((a, b) => '${b['valideLe']}'.compareTo('${a['valideLe']}'));
  if (val.isNotEmpty) {
    return StatutParametre(
        statut: statutParametreValide,
        versionId: id,
        dateEffet: v?.dateEffet,
        auteur: auteur,
        validePar: '${val.first['validePar'] ?? ''}',
        valideLe: '${val.first['valideLe'] ?? ''}',
        valideRole: val.first['valideRole'] == null ? null : '${val.first['valideRole']}',
        // I (09/12/2026) : « validé par <rôle> le <date> », jamais un nom.
        motif: mentionValidation(val.first));
  }
  if (v == null && sourceDocumentee(definition)) {
    final contresigner = mentionAContresigner(definition?.source) || mentionAContresigner(definition?.aide);
    return StatutParametre(
        statut: statutParametreValide,
        versionId: id,
        dateEffet: null,
        auteur: auteur,
        aContresigner: contresigner,
        // RD-N77 (09/12/2026) : la date d'adoption se lit de la définition (donnée de la version 0), jamais d'un texte.
        motif: contresigner ? mentionAvecDateAdoption('Adopté par la Direction, contresignature à recueillir.', definition?.adopteLe) : 'Défaut documenté par sa source.');
  }
  return StatutParametre(
      statut: statutParametreAValider,
      versionId: id,
      dateEffet: v?.dateEffet,
      auteur: auteur,
      motif: v == null ? 'Défaut semé sans source arrêtée : à valider.' : 'Version ${v.version} non encore validée.');
}

/// LA MENTION D'UNE VALEUR ADOPTÉE, LUE DE L'ÉTAT DE VALIDATION (L1, Direction, 09/12/2026, complément) : une valeur adoptée par la Direction se dit « adoptée par la
/// Direction le <date>, à contresigner par <X> » (la SOURCE de sa définition, sans sa parenthèse), puis « Validé par <nom> (<rôle>) le JJ/MM/AAAA. » dès que la version en
/// vigueur porte une validation (contresignature du professionnel nommé ou validation de l'administrateur, [colValidationsParametres]). Plusieurs [cles] : la mention de
/// la première qui n'est pas validée ; toutes validées, la validation la plus récente. Une version réglée depuis, non validée, dit son statut. [repli] : sans définition.
String mentionParametresAdoptes(Iterable<String> cles,
    {required List<Parametre> Function(String cle) versions,
    required Iterable<Map<String, Object?>> validations,
    required String date,
    required DefinitionParametre? Function(String cle) definition,
    String repli = ''}) {
  StatutParametre? dernier;
  for (final cle in cles) {
    final d = definition(cle);
    if (d == null) return repli;
    final vs = versions(cle);
    final s = statutParametre(cle, vs, validations, date, definition: d);
    if (s.validePar != null) {
      if (dernier == null || '${s.valideLe}'.compareTo('${dernier.valideLe}') > 0) dernier = s;
      continue;
    }
    final source = (d.source ?? '').trim();
    final enVigueur = vs.where((x) => x.id == s.versionId).firstOrNull;
    if (mentionAContresigner(source) && (enVigueur == null || enVigueur.version == 0)) {
      final i = source.indexOf(' (');
      final m = (i > 0 ? source.substring(0, i) : source).trim();
      // RD-N77 (Direction, 09/12/2026) : la date d'adoption est LUE de la version en vigueur (version 0 semée), à défaut de la définition.
      return mentionAvecDateAdoption(m.endsWith('.') ? m : '$m.', enVigueur?.adopteLe ?? d.adopteLe);
    }
    return s.motif;
  }
  return dernier?.motif ?? repli;
}

/// La fiche d'une validation (à AJOUTER à [colValidationsParametres]) ; refus nommé (texte) si la version est déjà validée.
/// I (09/12/2026) : [roleLibelle] (le libellé du rôle, pour la mention) et [motif] (facultatif) sont gardés sur la fiche ; une validation se RETIRE en l'archivant (RG-14).
({Map<String, Object?>? fiche, String? refus}) ficheValidationParametre(
    {required String cle,
    required String versionId,
    required Iterable<Map<String, Object?>> validations,
    required String par,
    required String role,
    required String le,
    String? roleLibelle,
    String? motif}) {
  if (validations.any((f) => f['versionId'] == versionId && f['statut'] != 'archive')) {
    return (fiche: null, refus: 'PARAMETRE_DEJA_VALIDE');
  }
  return (
    fiche: {
      'cle': cle,
      'versionId': versionId,
      'validePar': par,
      'valideRole': role,
      if (roleLibelle != null && roleLibelle.trim().isNotEmpty) 'valideRoleLibelle': roleLibelle.trim(),
      'valideLe': le,
      if (motif != null && motif.trim().isNotEmpty) 'motif': motif.trim(),
      'statut': 'actif'
    },
    refus: null
  );
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// I (Direction, 09/12/2026) : POUR TOUTE MENTION « à valider par X » OU « à contresigner par X », L'ADMINISTRATEUR PEUT AUSSI VALIDER, en plus du professionnel nommé.
// La validation est une fiche ajoutée (qui, quel rôle, quand, motif facultatif), tracée (RG-12), retirée en l'archivant (RG-14). La mention devient « validé par <rôle> le
// <date> » : jamais un nom. Un poste rattaché (fileul) ne valide pas (la mère écrit le référentiel).
// ---------------------------------------------------------------------------------------------------------------------------------------------

String _sansAccents(String s) {
  const de = 'àâäáãéèêëíìîïóòôöõúùûüçœ’';
  const vers = 'aaaaaeeeeiiiiooooouuuuco\'';
  final b = StringBuffer();
  for (final r in s.toLowerCase().runes) {
    final ch = String.fromCharCode(r);
    final i = de.indexOf(ch);
    b.write(i < 0 ? ch : vers[i]);
  }
  return b.toString();
}

/// La mention demande-t-elle une contresignature ?
bool mentionAContresigner(String? mention) => _sansAccents(mention ?? '').contains('contresign');

/// Les PROFESSIONNELS NOMMÉS par une mention (« … à contresigner par le médecin chef et la sage-femme (…) » → `médecin chef`, `sage-femme`). Lus après « à contresigner par » ou
/// « à valider par » (ou « validé(e) par »), jusqu'à la ponctuation ; articles ôtés. Vide : aucun professionnel nommé.
List<String> professionnelsNommes(String? mention) {
  final s = mention ?? '';
  final m = RegExp(r'(?:contresigner|valider|contresign[ée]e?s?)\s+par\s+([^().;:,]+)', caseSensitive: false).firstMatch(s);
  if (m == null) return const [];
  final brut = m.group(1)!.trim();
  return [
    for (final p in brut.split(RegExp(r'\s+(?:et|ou)\s+|\s*/\s*')))
      if (p.trim().replaceFirst(RegExp(r"^(le|la|les|l’|l')\s*", caseSensitive: false), '').trim() case final x when x.isNotEmpty) x,
  ];
}

/// Le rôle (son LIBELLÉ, lu dans la matrice des droits) est-il l'un des professionnels nommés ? Comparaison sans casse ni accents, dans les deux sens (« Médecin chef » et
/// « médecin chef » ; « Sage-femme responsable » et « sage-femme »).
bool roleEstProfessionnelNomme(String libelleRole, List<String> professionnels) {
  final r = _sansAccents(libelleRole).trim();
  if (r.isEmpty) return false;
  return professionnels.any((p) {
    final x = _sansAccents(p).trim();
    return x.isNotEmpty && (r.contains(x) || x.contains(r));
  });
}

/// Le refus NOMMÉ d'une validation de mention, ou `null` : permis à l'ADMINISTRATEUR et au PROFESSIONNEL NOMMÉ, jamais sur un poste rattaché.
({String code, String motif, String geste})? refusValidationMention(
    {required bool posteRattache, required String role, required String libelleRole, required List<String> professionnels}) {
  if (posteRattache) {
    return (
      code: 'VALIDATION_POSTE_RATTACHE',
      motif: 'Ce poste est rattaché à la mère : les validations du référentiel se font sur la mère.',
      geste: 'Valider depuis le poste mère.',
    );
  }
  if (role == posteAdministrateur || roleEstProfessionnelNomme(libelleRole, professionnels)) return null;
  final qui = professionnels.isEmpty ? 'le professionnel nommé' : professionnels.join(' ou ');
  return (
    code: 'VALIDATION_ROLE_NON_HABILITE',
    motif: 'Cette valeur se valide par $qui, ou par l’administrateur ; le rôle « $libelleRole » n’en est pas.',
    geste: 'Demander la validation à $qui ou à l’administrateur.',
  );
}

/// La MENTION d'une validation enregistrée. K4 (Direction, 09/12/2026, remplace la mention par rôle seul du point I) : PARTOUT « Validé par <nom> (<rôle>) le
/// JJ/MM/AAAA. » — le nom de la personne et le libellé de son rôle (son identifiant à défaut). Sans nom gardé : « Validé par <rôle> le … » ; sans rôle : « Validé
/// par <nom> le … ». Cette mention est celle d'un ÉCRAN ou d'une PIÈCE : jamais d'une NOTIFICATION (VD-17, J4, inchangés).
String mentionValidation(Map<String, Object?> validation) => mentionValideePar(
    nom: validation['validePar'], role: validation['valideRoleLibelle'] ?? validation['valideRole'], le: validation['valideLe']);

/// LA FORME UNIQUE de la mention de validation (K4, 09/12/2026), pour tout mécanisme « à valider / à contresigner » (paramètres, familles du centre des validations,
/// identité légale, AIB, BI-RADS) : « Validé par <nom> (<rôle>) le JJ/MM/AAAA. ». [le] : une date ISO (ou déjà lisible).
String mentionValideePar({Object? nom, Object? role, Object? le}) {
  final n = '${nom ?? ''}'.trim();
  final r = '${role ?? ''}'.trim();
  final l = '${le ?? ''}'.trim();
  final date = RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(l) ? '${l.substring(8, 10)}/${l.substring(5, 7)}/${l.substring(0, 4)}' : l;
  final qui = n.isNotEmpty && r.isNotEmpty
      ? '$n ($r)'
      : n.isNotEmpty
          ? n
          : (r.isNotEmpty ? r : '—');
  return date.isEmpty ? 'Validé par $qui.' : 'Validé par $qui le $date.';
}

/// « TOUT VALIDER » (demande de l'utilisateur, 11/12/2026 : 368 paramètres à valider un par un). La validation globale RÉPÈTE le geste unitaire sur chaque paramètre
/// « À valider » que la session peut valider ; la validation une par une reste. Ce que la sélection écarte, et qui reste au geste unitaire :
///  * [contresigner] : les valeurs ADOPTÉES par la Direction dont la contresignature du professionnel nommé reste à recueillir (statut déjà « Validé ») ;
///  * [professionnel] : les valeurs dont la mention NOMME un professionnel (« à valider par le biologiste… ») que le rôle de la session n'est pas — l'administrateur
///    peut les valider (décision I du 09/12/2026), mais une par une, en connaissance de cause, jamais emportées dans un lot ;
///  * [sansDroit] : les valeurs que la session ne peut pas valider (geste réservé, droit d'éditer) : [peutValider] dit le droit du poste.
/// [definitions] : les paramètres que l'écran montre. Fonction PURE.
({List<String> aValider, List<String> contresigner, List<String> professionnel, List<String> sansDroit}) selectionValidationGlobale({
  required Iterable<DefinitionParametre> definitions,
  required List<Parametre> Function(String cle) versions,
  required Iterable<Map<String, Object?>> validations,
  required String date,
  required String libelleRole,
  required bool Function(DefinitionParametre d) peutValider,
}) {
  final aValider = <String>[], contresigner = <String>[], professionnel = <String>[], sansDroit = <String>[];
  for (final d in definitions) {
    final s = statutParametre(d.cle, versions(d.cle), validations, date, definition: d);
    if (s.aContresigner && s.validePar == null) {
      contresigner.add(d.cle);
      continue;
    }
    if (s.valide) continue;
    final pros = professionnelsNommes(d.source).isNotEmpty ? professionnelsNommes(d.source) : professionnelsNommes(d.aide);
    if (pros.isNotEmpty && !roleEstProfessionnelNomme(libelleRole, pros)) {
      professionnel.add(d.cle);
    } else if (!peutValider(d)) {
      sansDroit.add(d.cle);
    } else {
      aValider.add(d.cle);
    }
  }
  return (aValider: aValider, contresigner: contresigner, professionnel: professionnel, sansDroit: sansDroit);
}

/// L'HISTORIQUE d'un paramètre : ses versions (récentes d'abord) et, pour chacune, sa validation éventuelle.
List<({Parametre version, Map<String, Object?>? validation})> historiqueParametre(String cle, List<Parametre> versions, Iterable<Map<String, Object?>> validations) {
  final vs = [for (final v in versions) if (v.cle == cle) v]..sort((a, b) {
      final c = (b.dateEffet ?? '').compareTo(a.dateEffet ?? '');
      return c != 0 ? c : b.version.compareTo(a.version);
    });
  return [
    for (final v in vs) (version: v, validation: validations.where((f) => f['versionId'] == v.id && f['statut'] != 'archive').firstOrNull),
  ];
}

// --- Les deux paramètres ajoutés -----------------------------------------------------------------------------------------------------------

/// Le plafond des avances sur salaire, en MOIS de salaire de base (Direction, 06/12/2026 : `plafond_avance_mois_salaire`, 3 par défaut, modifiable par la Direction).
const String clePlafondAvanceMois = 'paie.plafondAvanceMoisSalaire';

/// La graine du plafond (décision du 06/12/2026) : lue seulement quand le réglage est illisible ; bornes de plausibilité de saisie.
const int plafondAvanceMoisGraine = 3;
const int plafondAvanceMoisMin = 1;
const int plafondAvanceMoisMax = 24;

/// La cotisation des événements du personnel (montant par agent) : SANS montant, à valider par la Direction. FUSION (Direction, arbitrage de clôture du 07/12/2026) : c'est UN SEUL
/// paramètre avec la « participation standard par agent » ; la clé gardée est celle que lisent déjà les événements (`rh.participationStandardParAgent`). L'ancienne clé
/// `rh.cotisationEvenements` n'a plus de définition ; ses versions éventuelles restent en base et se lisent en repli (`participationStandardA`).
const String cleCotisationEvenements = rhcCleMontantStandard;

/// Le plafond en mois lu du réglage ; illisible ou hors des bornes de la définition : son défaut semé.
int plafondAvanceMois(Object? reglage) => seuilEntierDe(clePlafondAvanceMois, reglage);

List<DefinitionParametre> reglesVersionneesDefinitionsParametres() => const [
      DefinitionParametre(
          cle: clePlafondAvanceMois,
          famille: 'paie',
          type: TypeParametre.entier,
          defaut: plafondAvanceMoisGraine,
          min: plafondAvanceMoisMin,
          max: plafondAvanceMoisMax,
          libelle: 'Avance sur salaire : plafond (mois de salaire de base)',
          aide: 'Une avance ne peut excéder ce nombre de mois de salaire de base (contrôle bloquant à la saisie, en plus du plafond du net acquis du mois). Entier de 1 à 24. Se règle par une nouvelle version datée.',
          source: 'Décision de la Direction : 3 mois par défaut, modifiable par la Direction',
          branche: true,
          appliquePar: 'Avances sur salaire (M11)'),
      // La cotisation des événements : sa définition UNIQUE est celle de `rh.participationStandardParAgent` (`parametres/definitions.dart`), fusion du 07/12/2026.
    ];
