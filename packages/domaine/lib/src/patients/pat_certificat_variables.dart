/// M1 — LES VARIABLES DU TEXTE EN VIGUEUR D'UNE PIÈCE CERTIFIANTE (Direction, 24/11/2026 : « texte en vigueur avec VARIABLES »).
///
/// Le texte en vigueur d'un type de pièce est un texte RICHE (Delta, voir `texte_riche.dart`) qui peut porter des variables écrites `{{cle}}`. Le JEU de variables est FERMÉ et défini ICI,
/// en Dart pur (jamais dans un écran) : une variable hors du jeu est refusée à l'enregistrement du modèle (`VARIABLE_INCONNUE`) ; une variable dont la donnée manque est refusée à la délivrance
/// (`VARIABLE_SANS_VALEUR`) : RIEN n'est inventé, ni remplacé par des points de suspension.
///
/// Les variables sont RENDUES à la DÉLIVRANCE : le texte obtenu, valeurs réelles comprises, est COPIÉ sur la pièce et ne change plus jamais (une pièce délivrée est figée, `CERTIFICAT_FIGE`).
/// L'aperçu de l'éditeur emploie des valeurs d'EXEMPLE fictives ([patExemplesVariables]), jamais celles d'un patient.
///
/// Trois origines de valeur : le dossier du patient, le signataire et la clinique (lus), ou une SAISIE à la délivrance (motif, durée d'arrêt, date de l'examen).
library;

import 'dart:convert';

import '../format/format_fr.dart';
import '../rapports/texte_riche.dart';

/// Un refus nommé : code, motif lisible et geste de correction.
typedef PatRefusVariable = ({String code, String motif, String geste});

const String codeVariableInconnue = 'VARIABLE_INCONNUE';
const String codeVariableSansValeur = 'VARIABLE_SANS_VALEUR';

/// L'origine d'une variable.
enum PatOrigineVariable { patient, delivrance, medecin, clinique, piece, saisie }

/// Une variable insérable.
class PatVariableCertificat {
  const PatVariableCertificat(this.cle, this.libelle, this.origine, this.exemple, {this.saisie, this.groupe = ''});

  /// L'identifiant écrit dans le texte : `{{cle}}`.
  final String cle;
  final String libelle;
  final PatOrigineVariable origine;

  /// La valeur d'EXEMPLE de l'aperçu (fictive).
  final String exemple;

  /// Pour une variable SAISIE à la délivrance : `texte`, `nombre` ou `date` ; `null` : la valeur se lit.
  final String? saisie;
  final String groupe;

  String get jeton => '{{$cle}}';

  /// CE QU'ELLE INSÈRE, dit à l'écran (panneau « Variables à utiliser ») : l'origine de la valeur, lue de ce jeu et jamais recopiée ailleurs.
  String get insere => switch (origine) {
        PatOrigineVariable.patient => '$libelle, lu(e) du dossier du patient à la délivrance.',
        PatOrigineVariable.delivrance => '$libelle, la date portée par la pièce délivrée.',
        PatOrigineVariable.medecin => '$libelle, lu(e) de la fiche du médecin signataire choisi à la délivrance.',
        PatOrigineVariable.clinique => '$libelle, lu(e) de l’identité de la clinique.',
        PatOrigineVariable.piece => '$libelle, attribué(e) par le registre à la délivrance.',
        PatOrigineVariable.saisie => '$libelle, saisi(e) par l’agent à la délivrance (champ demandé seulement si le texte emploie la variable).',
      };
}

/// LE JEU FERMÉ des variables (l'ordre est celui du sélecteur « Insérer une variable »).
const List<PatVariableCertificat> patVariablesCertificat = [
  PatVariableCertificat('patient_nom', 'Nom du patient', PatOrigineVariable.patient, 'EXEMPLE', groupe: 'Patient'),
  PatVariableCertificat('patient_prenom', 'Prénom(s) du patient', PatOrigineVariable.patient, 'Prénom Exemple', groupe: 'Patient'),
  PatVariableCertificat('patient_nom_complet', 'Nom et prénom(s) du patient', PatOrigineVariable.patient, 'EXEMPLE Prénom Exemple', groupe: 'Patient'),
  PatVariableCertificat('patient_date_naissance', 'Date de naissance du patient', PatOrigineVariable.patient, '12/03/1990', groupe: 'Patient'),
  PatVariableCertificat('patient_sexe', 'Sexe du patient', PatOrigineVariable.patient, 'féminin', groupe: 'Patient'),
  PatVariableCertificat('patient_adresse', 'Adresse du patient', PatOrigineVariable.patient, 'Quartier Exemple, Ville', groupe: 'Patient'),
  PatVariableCertificat('patient_profession', 'Profession du patient', PatOrigineVariable.patient, 'Enseignante', groupe: 'Patient'),
  // Modèles de certificats du 10/12/2026 : l'âge (« âgé(e) de … ans »), calculé de la date de naissance à la date de délivrance, sinon l'âge déclaré du dossier externe.
  PatVariableCertificat('patient_age', 'Âge du patient (ans)', PatOrigineVariable.patient, '34', groupe: 'Patient'),
  PatVariableCertificat('date_jour', 'Date du jour (de délivrance)', PatOrigineVariable.delivrance, '15/06/2000', groupe: 'Délivrance'),
  PatVariableCertificat('date_examen', 'Date de l’examen', PatOrigineVariable.saisie, '15/06/2000', saisie: 'date', groupe: 'Délivrance'),
  PatVariableCertificat('motif', 'Motif', PatOrigineVariable.saisie, 'syndrome grippal', saisie: 'texte', groupe: 'Délivrance'),
  PatVariableCertificat('duree_arret', 'Durée d’arrêt (jours)', PatOrigineVariable.saisie, '3', saisie: 'nombre', groupe: 'Délivrance'),
  // Modèles de certificats du 10/12/2026 : les parties variables des modèles papier qui ne se lisent pas au dossier, SAISIES à la délivrance (demandées seulement si le texte
  // les emploie). Une partie LIBRE (circonstances, diagnostic, lien de parenté…) n'est pas une variable : elle reste une zone « …… » à compléter.
  PatVariableCertificat('duree', 'Durée (en clair)', PatOrigineVariable.saisie, '3 mois', saisie: 'texte', groupe: 'Délivrance'),
  PatVariableCertificat('date_debut', 'Date de début (« du », « à compter du »)', PatOrigineVariable.saisie, '10/06/2000', saisie: 'date', groupe: 'Délivrance'),
  PatVariableCertificat('date_fin', 'Date de fin (« au »)', PatOrigineVariable.saisie, '14/06/2000', saisie: 'date', groupe: 'Délivrance'),
  PatVariableCertificat('date_evenement', 'Date de l’événement (accouchement, décès)', PatOrigineVariable.saisie, '12/06/2000', saisie: 'date', groupe: 'Délivrance'),
  PatVariableCertificat('heure_evenement', 'Heure de l’événement', PatOrigineVariable.saisie, '14 h 30', saisie: 'texte', groupe: 'Délivrance'),
  PatVariableCertificat('sexe_enfant', 'Sexe de l’enfant', PatOrigineVariable.saisie, 'féminin', saisie: 'texte', groupe: 'Délivrance'),
  PatVariableCertificat('candidature', 'Candidature (concours, emploi, examen)', PatOrigineVariable.saisie, 'au concours d’entrée Exemple', saisie: 'texte', groupe: 'Délivrance'),
  PatVariableCertificat('piece_numero', 'Numéro de la pièce', PatOrigineVariable.piece, 'CMR n°12/12/CBG/DG-DE/2026', groupe: 'Pièce'),
  PatVariableCertificat('medecin_signataire', 'Médecin signataire', PatOrigineVariable.medecin, 'Dr EXEMPLE Paul', groupe: 'Médecin'),
  PatVariableCertificat('medecin_titre', 'Titre du médecin', PatOrigineVariable.medecin, 'Docteur en médecine', groupe: 'Médecin'),
  PatVariableCertificat('medecin_numero_ordre', 'Numéro d’ordre du médecin', PatOrigineVariable.medecin, '0000', groupe: 'Médecin'),
  PatVariableCertificat('clinique_nom', 'Nom de la clinique', PatOrigineVariable.clinique, 'CLINIQUE EXEMPLE', groupe: 'Clinique'),
  PatVariableCertificat('clinique_adresse', 'Adresse de la clinique', PatOrigineVariable.clinique, 'Rue Exemple, Ville', groupe: 'Clinique'),
  PatVariableCertificat('clinique_ville', 'Ville de la clinique', PatOrigineVariable.clinique, 'Ville', groupe: 'Clinique'),
];

PatVariableCertificat? patVariableCertificat(String cle) {
  for (final v in patVariablesCertificat) {
    if (v.cle == cle) return v;
  }
  return null;
}

/// Les variables SAISIES à la délivrance, parmi celles que [cles] porte (dans l'ordre du jeu).
List<PatVariableCertificat> patVariablesSaisies(Iterable<String> cles) {
  final s = cles.toSet();
  return [for (final v in patVariablesCertificat) if (v.saisie != null && s.contains(v.cle)) v];
}

final RegExp _jeton = RegExp(r'\{\{\s*(\w+)\s*\}\}');

/// Le texte des insertions d'un document Delta, mis bout à bout.
String _texteBrut(String? json) {
  if (json == null || json.trim().isEmpty || texteRicheRefus(json) != null) return '';
  final d = jsonDecode(json);
  final ops = d is Map ? d['ops'] as List : d as List;
  return [for (final o in ops) if (o is Map && o['insert'] is String) o['insert'] as String].join();
}

/// Les variables que le texte [json] porte (sans doublon, dans l'ordre d'apparition).
List<String> patVariablesDuTexteRiche(String? json) {
  final vus = <String>[];
  for (final m in _jeton.allMatches(_texteBrut(json))) {
    final k = m.group(1)!;
    if (!vus.contains(k)) vus.add(k);
  }
  return vus;
}

/// La distance d'édition (insertion, suppression, substitution) entre [a] et [b], casse ignorée.
int _distance(String a, String b) {
  final x = a.toLowerCase(), y = b.toLowerCase();
  var prec = List<int>.generate(y.length + 1, (i) => i);
  for (var i = 1; i <= x.length; i++) {
    final cour = List<int>.filled(y.length + 1, 0)..[0] = i;
    for (var j = 1; j <= y.length; j++) {
      final cout = x[i - 1] == y[j - 1] ? 0 : 1;
      final s = prec[j - 1] + cout, d = prec[j] + 1, ins = cour[j - 1] + 1;
      cour[j] = s < d ? (s < ins ? s : ins) : (d < ins ? d : ins);
    }
    prec = cour;
  }
  return prec[y.length];
}

/// La variable du jeu fermé la PLUS PROCHE de [cle] (distance d'édition la plus courte ; à égalité, l'ordre du jeu), ou `null` si le jeu est vide.
PatVariableCertificat? patVariableLaPlusProche(String cle) {
  PatVariableCertificat? meilleure;
  var dMin = 1 << 30;
  for (final v in patVariablesCertificat) {
    final d = _distance(cle, v.cle);
    if (d < dMin) {
      dMin = d;
      meilleure = v;
    }
  }
  return meilleure;
}

/// Le refus `VARIABLE_INCONNUE` : une variable hors du jeu fermé (`null` : toutes connues). Le motif NOMME chaque variable inconnue et propose la plus proche du jeu ; le geste rappelle la liste.
PatRefusVariable? patRefusVariablesInconnues(String? json) {
  final inconnues = [for (final k in patVariablesDuTexteRiche(json)) if (patVariableCertificat(k) == null) k];
  if (inconnues.isEmpty) return null;
  String proposition(String k) {
    final p = patVariableLaPlusProche(k);
    return p == null ? '{{$k}}' : '{{$k}} (la plus proche : ${p.jeton}, « ${p.libelle} »)';
  }

  return (
    code: codeVariableInconnue,
    motif: 'Variable(s) inconnue(s) : ${inconnues.map(proposition).join(', ')}.',
    geste: 'Corriger la variable (voir « Variables à utiliser » sous le texte) ; seules celles du moteur sont permises : ${patVariablesCertificat.map((v) => v.jeton).join(', ')}.'
  );
}

/// Le refus `VARIABLE_SANS_VALEUR` : les variables du texte dont la donnée MANQUE ([valeurs] : clé vers valeur lue ou saisie ; absente ou vide : manque). `null` : tout est renseigné.
PatRefusVariable? patRefusVariablesSansValeur(Iterable<String> manquantes) {
  final m = manquantes.toList();
  if (m.isEmpty) return null;
  final libelles = [for (final k in m) '« ${patVariableCertificat(k)?.libelle ?? k} »'];
  return (
    code: codeVariableSansValeur,
    motif: 'La donnée manque pour : ${libelles.join(', ')}. Rien n’est inventé : le certificat n’est pas délivré.',
    geste: 'Renseigner cette donnée (dossier du patient, fiche du médecin, identité de la clinique, ou saisie à la délivrance), ou retirer la variable du texte en vigueur.'
  );
}

/// Les valeurs d'EXEMPLE de l'aperçu (fictives).
Map<String, String> patExemplesVariables() => {for (final v in patVariablesCertificat) v.cle: v.exemple};

/// Le texte est-il un document de texte riche (Delta) lisible ? Un modèle plus ancien est un texte simple à `{jetons}`.
bool patCorpsEstRiche(String? corps) {
  final c = (corps ?? '').trimLeft();
  if (!(c.startsWith('[') || c.startsWith('{"ops"'))) return false;
  return texteRicheRefus(corps) == null;
}

/// Le résultat du rendu : le document rendu, les variables sans valeur et celles hors du jeu.
class PatRenduVariables {
  const PatRenduVariables(this.json, this.manquantes, this.inconnues);
  final String json;
  final List<String> manquantes;
  final List<String> inconnues;
  bool get complet => manquantes.isEmpty && inconnues.isEmpty;
}

/// Rend les variables du document [json] avec [valeurs]. Les mises en forme sont gardées (la valeur reprend celle de l'insertion qui portait la variable). Une variable sans valeur est
/// LAISSÉE EN L'ÉTAT et signalée dans [PatRenduVariables.manquantes] : l'appelant refuse la délivrance. [valeurs] est la seule source de chaque valeur.
PatRenduVariables patRendreVariables(String? json, Map<String, String?> valeurs) {
  if (json == null || json.trim().isEmpty || texteRicheRefus(json) != null) return PatRenduVariables(json ?? '', const [], const []);
  final d = jsonDecode(json);
  final ops = (d is Map ? d['ops'] as List : d as List);
  final manquantes = <String>[];
  final inconnues = <String>[];
  final sortie = <Object?>[];
  for (final o in ops) {
    final m = (o as Map).cast<String, Object?>();
    final t = m['insert'] as String;
    final r = t.replaceAllMapped(_jeton, (x) {
      final k = x.group(1)!;
      if (patVariableCertificat(k) == null) {
        if (!inconnues.contains(k)) inconnues.add(k);
        return x.group(0)!;
      }
      final v = valeurs[k];
      if (v == null || v.trim().isEmpty) {
        if (!manquantes.contains(k)) manquantes.add(k);
        return x.group(0)!;
      }
      return v.trim();
    });
    sortie.add({...m, 'insert': r});
  }
  return PatRenduVariables(jsonEncode(sortie), manquantes, inconnues);
}

/// Les variables du texte [json] dont [valeurs] ne porte pas la donnée (avant de rendre : pour les refuser sans rien écrire).
List<String> patVariablesManquantes(String? json, Map<String, String?> valeurs) =>
    [for (final k in patVariablesDuTexteRiche(json)) if (patVariableCertificat(k) != null && (valeurs[k] == null || valeurs[k]!.trim().isEmpty)) k];

/// Les valeurs LUES pour un certificat : le dossier du patient, le signataire, la clinique, la pièce, la date. Une donnée vide ou absente reste `null` (jamais inventée). Les valeurs
/// SAISIES (motif, durée d'arrêt, date de l'examen) viennent de [saisies]. Le N° d'inscription à l'Ordre vient de [numeroOrdre] (lu par `numeroOrdreDe` sur la fiche de
/// soignant) : le champ `numeroOrdre` de la fiche d'AGENT est son numéro au registre du personnel, il ne s'imprime jamais comme N° d'Ordre.
Map<String, String?> patValeursVariables({
  required Map<String, Object?> patient,
  Map<String, Object?>? medecin,
  String? numeroOrdre,
  required String nomMedecin,
  required String reference,
  required String dateDelivrance,
  required ({String nom, String adresse, String ville}) clinique,
  Map<String, Object?> saisies = const {},
}) {
  String? t(Object? v) {
    final s = '${v ?? ''}'.trim();
    return s.isEmpty ? null : s;
  }

  String? date(Object? v) {
    final s = t(v);
    if (s == null) return null;
    final d = DateTime.tryParse(s);
    return d == null ? s : dateFR(d);
  }

  final nom = t(patient['nom']);
  final prenom = t(patient['prenom']);
  final sexe = switch ('${patient['sexe'] ?? ''}'.trim().toUpperCase()) { 'M' => 'masculin', 'F' => 'féminin', _ => null };
  // L'âge en années révolues à la date de délivrance, de la date de naissance ; à défaut l'âge déclaré (patient adressé de l'extérieur) ; sinon rien (jamais inventé).
  String? age() {
    final n = DateTime.tryParse('${patient['dateNaissance'] ?? ''}'.trim());
    final j = DateTime.tryParse(dateDelivrance.trim());
    if (n != null && j != null && !n.isAfter(j)) {
      var a = j.year - n.year;
      if (j.month < n.month || (j.month == n.month && j.day < n.day)) a--;
      return '$a';
    }
    final d = t(patient['age']);
    return d == null ? null : (num.tryParse(d.replaceAll(',', '.'))?.floor().toString() ?? d);
  }

  return {
    // Les valeurs SAISIES à la délivrance, pour chaque variable saisie du jeu (une date ISO s'écrit JJ/MM/AAAA) : la liste vient du jeu, jamais d'une énumération à part.
    for (final v in patVariablesCertificat)
      if (v.saisie != null) v.cle: v.saisie == 'date' ? date(saisies[v.cle]) : t(saisies[v.cle]),
    'patient_age': age(),
    'patient_nom': nom,
    'patient_prenom': prenom,
    'patient_nom_complet': (nom == null && prenom == null) ? null : [if (nom != null) nom, if (prenom != null) prenom].join(' '),
    'patient_date_naissance': date(patient['dateNaissance']),
    'patient_sexe': sexe,
    'patient_adresse': t(patient['adresse']) ?? t(patient['quartier']),
    'patient_profession': t(patient['profession']),
    'date_jour': date(dateDelivrance),
    'piece_numero': t(reference),
    'medecin_signataire': t(nomMedecin),
    'medecin_titre': t(medecin?['titreMedical']),
    'medecin_numero_ordre': t(numeroOrdre),
    'clinique_nom': t(clinique.nom),
    'clinique_adresse': t(clinique.adresse),
    'clinique_ville': t(clinique.ville),
  };
}
