/// M1 — LE TEXTE D'UN CERTIFICAT : QUI L'ÉCRIT, QUAND IL SE FIGE, COMMENT UN MODÈLE SE VERSIONNE (Direction, 23/11/2026 : « le contenu texte des certificats est-il éditable, et non éditable
/// pour certains rôles ? »).
///
/// Doctrine :
///  * une pièce DÉLIVRÉE est une pièce émise : son texte, son signataire, sa date et son destinataire ne se réécrivent JAMAIS (`CERTIFICAT_FIGE`, tenu au moteur de la collection `pieces`, pas
///    seulement par un bouton masqué). Une erreur se corrige par un NOUVEAU certificat qui référence l'ancien ; l'ancien est ARCHIVÉ avec son motif (RG-14), jamais supprimé ;
///  * le TEXTE d'un certificat à trame est un renseignement médical : seul un rôle qui détient le geste réservé [gesteCertificatRediger] le rédige ou le corrige (`CERTIFICAT_TEXTE_RESERVE`
///    sinon, commande absente) ;
///  * le MODÈLE de texte d'un type (la trame) est une donnée VERSIONNÉE PAR DATE, avec son motif et son auteur, réglée par le geste [gesteCertificatModelesRegler]. Une version ne se réécrit
///    pas (`MODELE_FIGE`) ; une nouvelle version ne s'applique qu'aux certificats à venir : le texte d'un certificat délivré est COPIÉ sur la pièce et ne bouge plus. Sans version en base,
///    la graine du code (`cfaTypesCertificat`) s'applique.
///
/// Aucun nom de rôle n'est écrit ici : les droits sont des gestes réservés réglables à la fiche de rôle.
library;

import 'dart:convert';

import '../configuration/cfa_regles.dart';
import '../format/format_fr.dart';
import '../rapports/texte_riche.dart';
import 'pat_certificat_variables.dart';

/// La collection des versions de modèles de texte.
const String colModelesCertificat = 'modelesCertificat';

/// Un refus nommé : code, motif lisible et geste de correction.
typedef PatRefusTexte = ({String code, String motif, String geste});

const String codeCertificatFige = 'CERTIFICAT_FIGE';
const String codeCertificatTexteReserve = 'CERTIFICAT_TEXTE_RESERVE';
const String codeCorrectionMotifRequis = 'CORRECTION_MOTIF_REQUIS';
const String codeCorrectionDejaArchive = 'CORRECTION_PIECE_ARCHIVEE';
const String codeCorrectionDejaFaite = 'CORRECTION_DEJA_FAITE';
const String codeCorrectionVide = 'CORRECTION_TEXTE_VIDE';
const String codeModeleFige = 'MODELE_FIGE';
const String codeModeleMotifRequis = 'MODELE_MOTIF_REQUIS';
const String codeModeleVide = 'MODELE_VIDE';
const String codeModeleJetonInconnu = 'MODELE_JETON_INCONNU';
const String codeModeleJetonManquant = 'MODELE_JETON_MANQUANT';
const String codeModeleDatePassee = 'MODELE_DATE_PASSEE';
const String codeModeleTrameInconnue = 'MODELE_TRAME_INCONNUE';

/// Les champs d'une pièce délivrée qui ne se réécrivent jamais (l'identité de la pièce, son texte et ce qui l'authentifie). Les champs de suivi (archivage, motif, pièce de remplacement) restent libres.
const List<String> patChampsPieceFiges = [
  'typeId',
  'reference',
  'numero',
  'annee',
  'sigle',
  'libelle',
  'direction',
  'patientId',
  'patientCode',
  'patient',
  'medecin',
  'dateDelivrance',
  'remisA',
  'contenu',
  'trame',
  'valeursTrame',
  'modeleVersion',
  'contenuRiche',
  'valableJusquau',
  'exigeSignataire',
  'corrige',
  'corrigeReference',
  'motifCorrection',
];

/// Garde de la collection `pieces` : une pièce délivrée ne se réécrit pas. La garde porte sur le moteur de la collection (écran, import, script) ; l'archivage et la restauration restent permis.
String? patGardePiece(String operation, Map<String, Object?> apres, Map<String, Object?>? avant) {
  if (operation != 'modifier' || avant == null) return null;
  for (final k in patChampsPieceFiges) {
    if (jsonEncode(avant[k]) != jsonEncode(apres[k])) {
      return '$codeCertificatFige : le champ « $k » d’une pièce délivrée ne se réécrit pas. Geste : corriger en délivrant un nouveau certificat qui référence celui-ci (l’ancien est archivé avec son motif).';
    }
  }
  return null;
}

/// Le refus d'une saisie de TEXTE par un profil qui n'a pas le droit de le rédiger : seul un type à trame (certificat médical) est concerné. [peutRediger] : le geste [gesteCertificatRediger] du profil.
PatRefusTexte? patRefusTexteReserve(String? trameId, {required bool peutRediger}) {
  if (trameId == null || peutRediger) return null;
  return (
    code: codeCertificatTexteReserve,
    motif: 'Le texte d’un certificat médical est un renseignement médical : seul un rôle autorisé le rédige.',
    geste: 'Confier la délivrance à un praticien, ou demander à la Direction d’accorder « Rédiger le texte d’un certificat » à ce rôle (fiche de droits).'
  );
}

/// Le refus d'une CORRECTION : motif obligatoire, pièce encore active, pas déjà remplacée, texte non vide.
PatRefusTexte? patRefusCorrection(Map<String, Object?> ancienne, {required String motif, required String contenu}) {
  if ('${ancienne['statut']}' == 'archive') {
    return (code: codeCorrectionDejaArchive, motif: 'Cette pièce est déjà archivée (annulée ou remplacée).', geste: 'Corriger la pièce qui la remplace, ou en délivrer une nouvelle.');
  }
  if ('${ancienne['remplaceePar'] ?? ''}'.trim().isNotEmpty) {
    return (code: codeCorrectionDejaFaite, motif: 'Cette pièce a déjà été remplacée par ${ancienne['remplaceeParReference'] ?? 'un autre certificat'}.', geste: 'Corriger la pièce de remplacement.');
  }
  if (motif.trim().isEmpty) {
    return (code: codeCorrectionMotifRequis, motif: 'Une correction se justifie : le motif est consigné avec l’ancienne pièce archivée.', geste: 'Saisir le motif de la correction.');
  }
  if (contenu.trim().isEmpty) {
    return (code: codeCorrectionVide, motif: 'Le texte du certificat corrigé est vide.', geste: 'Saisir le texte du certificat.');
  }
  return null;
}

/// La fiche du certificat de remplacement : l'identité de l'ancienne pièce (type, patient, tarif, règlement — la pièce de caisse reste CELLE de l'ancienne, rien n'est refacturé), le texte, le
/// signataire, la date et le destinataire corrigés, le numéro neuf, et le renvoi vers l'ancienne pièce avec le motif.
Map<String, Object?> patFicheCorrection(Map<String, Object?> ancienne,
    {required String contenu,
    required String medecin,
    required String dateDelivrance,
    required String remisA,
    required String motif,
    required int numero,
    required int annee,
    required String reference}) {
  const reprises = ['typeId', 'patientId', 'patientCode', 'patient', 'patientExterne', 'sigle', 'libelle', 'direction', 'trame', 'valeursTrame', 'modeleVersion', 'montant', 'factureId', 'factureNumero', 'couverture', 'prixAValider'];
  return {
    for (final k in reprises)
      if (ancienne[k] != null) k: ancienne[k],
    'contenu': contenu.trim(),
    'medecin': medecin,
    'dateDelivrance': dateDelivrance,
    'remisA': remisA,
    'numero': numero,
    'annee': annee,
    'reference': reference,
    'corrige': ancienne['id'],
    'corrigeReference': ancienne['reference'],
    'motifCorrection': motif.trim(),
  };
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Les modèles de texte (trames), versionnés par date
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les jetons qu'un modèle de la trame [trameId] peut porter : les champs de la trame et les deux jetons de la pièce (praticien, patient).
List<String> patJetonsModele(String trameId) => [...?cfaTypeCertificat(trameId)?.champs, 'praticien', 'patient'];

/// Les jetons `{nom}` d'un corps de modèle.
List<String> patJetonsDuCorps(String corps) => [for (final m in RegExp(r'\{(\w+)\}').allMatches(corps)) m.group(1)!];

/// Le refus d'une nouvelle version de modèle (`null` : recevable). Le motif est obligatoire, la date d'effet n'est pas dans le passé (une version ne réécrit pas ce qui a été délivré), le corps
/// ne porte que des jetons de la trame et les porte TOUS (sinon une mention saisie disparaîtrait du certificat).
PatRefusTexte? patRefusModele(String trameId, {required String corps, required String motif, required String dateEffet, required String aujourdhui}) {
  final t = cfaTypeCertificat(trameId);
  if (t == null) return (code: codeModeleTrameInconnue, motif: 'Le modèle « $trameId » n’existe pas.', geste: 'Choisir un type à modèle de texte.');
  if (corps.trim().isEmpty) return (code: codeModeleVide, motif: 'Le texte du modèle est vide.', geste: 'Saisir le texte du modèle.');
  if (motif.trim().isEmpty) return (code: codeModeleMotifRequis, motif: 'Une nouvelle version du modèle se justifie.', geste: 'Saisir le motif de la modification.');
  if (dateEffet.compareTo(aujourdhui) < 0) {
    return (code: codeModeleDatePassee, motif: 'La date d’effet ($dateEffet) est passée : une version ne s’applique qu’aux certificats à venir.', geste: 'Choisir la date du jour ou une date future.');
  }
  final permis = patJetonsModele(trameId);
  final presents = patJetonsDuCorps(corps);
  final inconnus = {for (final j in presents) if (!permis.contains(j)) j};
  if (inconnus.isNotEmpty) {
    return (code: codeModeleJetonInconnu, motif: 'Jeton(s) inconnu(s) : ${inconnus.map((j) => '{$j}').join(', ')}.', geste: 'Employer seulement : ${permis.map((j) => '{$j}').join(', ')}.');
  }
  final manquants = [for (final c in t.champs) if (!presents.contains(c)) c];
  if (manquants.isNotEmpty) {
    return (code: codeModeleJetonManquant, motif: 'Mention(s) saisie(s) au cabinet absente(s) du modèle : ${manquants.map((j) => '{$j}').join(', ')}.', geste: 'Replacer ${manquants.map((j) => '{$j}').join(', ')} dans le texte.');
  }
  return null;
}

/// La version du modèle [trameId] en vigueur à [date] (ISO) : la plus récente dont la date d'effet est atteinte (à date égale, le plus grand numéro de version) ; `null` : la graine du code s'applique.
Map<String, Object?>? patModeleEnVigueur(String trameId, Iterable<Map<String, Object?>> versions, String date) {
  Map<String, Object?>? meilleure;
  for (final v in versions) {
    if ('${v['statut']}' == 'archive' || '${v['trame']}' != trameId || '${v['dateEffet']}'.compareTo(date) > 0) continue;
    if (meilleure == null) {
      meilleure = v;
      continue;
    }
    final c = '${v['dateEffet']}'.compareTo('${meilleure['dateEffet']}');
    if (c > 0 || (c == 0 && _version(v) > _version(meilleure))) meilleure = v;
  }
  return meilleure;
}

int _version(Map<String, Object?> v) => v['version'] is num ? (v['version'] as num).toInt() : int.tryParse('${v['version']}') ?? 0;

/// Le corps de modèle à employer à [date] : la version en base, sinon la graine du code. `null` : trame inconnue.
String? patCorpsModele(String trameId, Iterable<Map<String, Object?>> versions, String date) {
  final v = patModeleEnVigueur(trameId, versions, date);
  if (v != null) return '${v['corps']}';
  return cfaTypeCertificat(trameId)?.trame;
}

/// Le numéro de version en vigueur à [date] (0 : la graine du code).
int patVersionModele(String trameId, Iterable<Map<String, Object?>> versions, String date) {
  final v = patModeleEnVigueur(trameId, versions, date);
  return v == null ? 0 : _version(v);
}

/// La fiche d'une nouvelle version : numéro suivant (archivées comprises), date d'effet, corps, motif, auteur. Une version est en vigueur dès sa création : elle est figée (voir [patGardeModele]).
Map<String, Object?> patFicheModele(String trameId, Iterable<Map<String, Object?>> versions,
    {required String corps, required String motif, required String dateEffet, required String par, required String le}) {
  var n = 0;
  for (final v in versions) {
    if ('${v['trame']}' == trameId && _version(v) > n) n = _version(v);
  }
  return {
    'statut': 'actif',
    'trame': trameId,
    'version': n + 1,
    'dateEffet': dateEffet,
    'corps': corps.trim(),
    'motif': motif.trim(),
    'auteur': par,
    'creeLe': le,
  };
}

/// Les champs d'une version de modèle qui ne se réécrivent jamais.
const List<String> patChampsModeleFiges = ['trame', 'version', 'dateEffet', 'corps', 'motif', 'auteur', 'creeLe'];

/// Garde de la collection des modèles : une version ne se réécrit pas, on en ajoute une nouvelle (RG-14).
String? patGardeModele(String operation, Map<String, Object?> apres, Map<String, Object?>? avant) {
  if (operation != 'modifier' || avant == null) return null;
  for (final k in patChampsModeleFiges) {
    if (jsonEncode(avant[k]) != jsonEncode(apres[k])) {
      return '$codeModeleFige : le champ « $k » d’une version de modèle ne se réécrit pas. Geste : ajouter une nouvelle version, avec sa date d’effet et son motif.';
    }
  }
  return null;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Le TEXTE EN VIGUEUR RICHE d'un type de pièce (24/11/2026) : même collection, mêmes versions datées, même garde ; le corps est un document Delta à variables `{{cle}}`
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// La CLÉ sous laquelle les versions du texte en vigueur d'un type sont rangées dans [colModelesCertificat] (champ `trame`) : l'identifiant de sa trame quand il en porte une (les versions
/// d'avant restent valides), sinon l'identifiant du type lui-même.
String patCleModele(String typeId, String? trameId) => trameId ?? typeId;

/// Le refus d'une nouvelle version du texte en vigueur RICHE d'un type (`null` : recevable). Le motif est obligatoire, la date d'effet n'est pas dans le passé, le texte est un document
/// lisible et non vide, ne porte que des variables du jeu fermé (`VARIABLE_INCONNUE` sinon) ; pour un type à trame, les jetons `{...}` de la trame sont ceux de la trame et les mentions saisies
/// au cabinet y figurent toutes.
PatRefusTexte? patRefusModeleRiche({required String? trameId, required String corps, required String motif, required String dateEffet, required String aujourdhui}) {
  final lisible = texteRicheRefus(corps);
  if (lisible != null) return (code: lisible.code, motif: lisible.motif, geste: lisible.geste);
  if (texteRicheVide(corps)) return (code: codeModeleVide, motif: 'Le texte en vigueur est vide.', geste: 'Saisir le texte du certificat.');
  if (motif.trim().isEmpty) return (code: codeModeleMotifRequis, motif: 'Une nouvelle version du texte se justifie.', geste: 'Saisir le motif de la modification.');
  if (dateEffet.compareTo(aujourdhui) < 0) {
    return (code: codeModeleDatePassee, motif: 'La date d’effet ($dateEffet) est passée : une version ne s’applique qu’aux certificats à venir.', geste: 'Choisir la date du jour ou une date future.');
  }
  final v = patRefusVariablesInconnues(corps);
  if (v != null) return (code: v.code, motif: v.motif, geste: v.geste);
  if (trameId != null) {
    final t = cfaTypeCertificat(trameId);
    final plat = _sansVariables(patTexteBrutRiche(corps));
    final permis = patJetonsModele(trameId);
    final presents = patJetonsDuCorps(plat);
    final inconnus = {for (final j in presents) if (!permis.contains(j)) j};
    if (inconnus.isNotEmpty) {
      return (code: codeModeleJetonInconnu, motif: 'Jeton(s) inconnu(s) : ${inconnus.map((j) => '{$j}').join(', ')}.', geste: 'Employer seulement : ${permis.map((j) => '{$j}').join(', ')}, ou une variable du sélecteur.');
    }
    final manquants = [for (final c in t?.champs ?? const <String>[]) if (!presents.contains(c)) c];
    if (manquants.isNotEmpty) {
      return (code: codeModeleJetonManquant, motif: 'Mention(s) saisie(s) au cabinet absente(s) du texte : ${manquants.map((j) => '{$j}').join(', ')}.', geste: 'Replacer ${manquants.map((j) => '{$j}').join(', ')} dans le texte.');
    }
  }
  return null;
}

String _sansVariables(String s) => s.replaceAll(RegExp(r'\{\{\s*\w+\s*\}\}'), '');

/// Le texte brut (insertions bout à bout) d'un document Delta, sans mise en forme : pour chercher des jetons.
String patTexteBrutRiche(String? json) {
  if (json == null || json.trim().isEmpty || texteRicheRefus(json) != null) return '';
  final d = jsonDecode(json);
  final ops = d is Map ? d['ops'] as List : d as List;
  return [for (final o in ops) if (o is Map && o['insert'] is String) o['insert'] as String].join();
}

/// Le texte en vigueur riche à [date] pour la clé [cle] : la version en base si son corps est un document riche ; `null` sinon (texte simple d'avant, ou graine du code).
String? patCorpsRicheEnVigueur(String cle, Iterable<Map<String, Object?>> versions, String date) {
  final v = patModeleEnVigueur(cle, versions, date);
  if (v == null) return null;
  final corps = '${v['corps']}';
  return patCorpsEstRiche(corps) ? corps : null;
}

/// Le texte de départ de l'éditeur pour [cle] à [date] : la version riche en vigueur ; sinon le texte simple en vigueur (version ou graine) converti en document riche sans perte ; vide : aucun.
String patCorpsPourEditeur(String cle, Iterable<Map<String, Object?>> versions, String date) {
  final riche = patCorpsRicheEnVigueur(cle, versions, date);
  if (riche != null) return riche;
  final simple = patCorpsModele(cle, versions, date);
  return simple == null || simple.trim().isEmpty ? '' : texteRicheDepuisTexte(simple);
}

/// Le contenu d'une pièce à la DÉLIVRANCE depuis un texte riche : les variables sont rendues avec [valeurs] (donnée lue ou saisie), puis, pour un type à trame, les jetons `{champ}` avec
/// [jetons] (mentions saisies, praticien, patient). Rend le document riche FIGÉ et son texte brut. Le refus `VARIABLE_SANS_VALEUR` ([PatRefusTexte]) est rendu à la place quand une donnée
/// manque : rien n'est inventé.
({String? riche, String? brut, PatRefusTexte? refus}) patRendreContenuRiche(String corps, Map<String, String?> valeurs, {Map<String, Object?> jetons = const {}}) {
  final manque = patVariablesManquantes(corps, valeurs);
  final refus = patRefusVariablesSansValeur(manque);
  if (refus != null) return (riche: null, brut: null, refus: refus);
  final inconnues = patRefusVariablesInconnues(corps);
  if (inconnues != null) return (riche: null, brut: null, refus: (code: inconnues.code, motif: inconnues.motif, geste: inconnues.geste));
  final r = patRendreVariables(corps, valeurs);
  var json = r.json;
  if (jetons.isNotEmpty) {
    final iso = RegExp(r'^\d{4}-\d{2}-\d{2}$');
    final d = jsonDecode(json) as List;
    json = jsonEncode([
      for (final o in d)
        {
          ...(o as Map).cast<String, Object?>(),
          'insert': ('${o['insert']}').replaceAllMapped(RegExp(r'\{(\w+)\}'), (m) {
            final v = jetons[m.group(1)];
            if (v == null || '$v'.trim().isEmpty) return m.group(0)!;
            final s = '$v'.trim();
            return iso.hasMatch(s) ? dateFR(DateTime.parse(s)) : s;
          })
        }
    ]);
  }
  return (riche: json, brut: texteRicheEnTexte(json).trim(), refus: null);
}
