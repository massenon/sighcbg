/// M1 — RÉPERTOIRE DES PATIENTS ET ANTÉCÉDENTS : règles portées de `m1-patients.js`, rejouées sur les vecteurs tirés des écrans RÉELS
/// (`test/vecteurs/pat_patients.json`, `pat_antecedents.json`, `pat_profil.json`).
///
/// RG-01 : le code patient `CBG/n/AA` est généré par la fabrique UNIQUE [codePatient] ; il ne se modifie plus. RG-09 : la validité de la carte
/// se lit à la date (moteur `carteValide` de la caisse), jamais sur une copie locale. RG-14 : on archive, on ne supprime pas.
library;

import '../parametres/elements_reference.dart';
import '../parametres/listes_reference.dart' show ListesReference;
import '../caisse/prise_en_charge.dart' show carteValide;
import '../format/format_fr.dart';
import '../referentiels/regles.dart' show codePatient, lireCodePatient, memeCodePatient;
import '../labo/res_saisie.dart' show agePatient;
import '../numerotation/numerotation.dart';
import '../mere/sms_consentement.dart' show smsAppliquerConsentement;

typedef FichePat = Map<String, Object?>;

bool patVrai(Object? v) => v != null && v != '' && v != 0 && v != false;

/// Les huit groupes sanguins (`D.GROUPES_SANGUINS`).
const patGroupesSanguins = ['O+', 'O-', 'A+', 'A-', 'B+', 'B-', 'AB+', 'AB-'];

/// `D.ANTECEDENTS` : la dernière entrée est l'absence d'antécédent — elle ne se coche pas, elle se déduit d'une liste vide.
/// Les listes de choix des antécédents et des allergies : la liste d'attente du paramètre COMPLÉTÉE par les éléments de la collection `elementsReference` (écran « Éléments médicaux »).
const patAucunAntecedent = 'Aucun antécédent notable';
const patAucuneAllergie = 'Aucune allergie connue';
List<String> get patAntecedents => ElementsReference.valeurs(refListeAntecedents, ListesReference.valeurs('listes.m1.antecedents'), enFin: const [patAucunAntecedent]);
List<String> get patAntecedentsRisque => ListesReference.valeurs('listes.m1.antecedentsARisque');
List<String> get patAllergies => ElementsReference.valeurs(refListeAllergies, ListesReference.valeurs('listes.m1.allergies'), enFin: const [patAucuneAllergie]);


/// `liste(v)` : antécédents et allergies acceptent une liste OU l'ancienne chaîne unique ; « Aucun… » n'est pas une valeur.
List<String> patListe(Object? v) {
  if (v == null || v == '') return const [];
  final t = v is List ? v : [v];
  return [
    for (final x in t)
      if (patVrai(x) &&
          x != 'Aucun antécédent notable' &&
          x != 'Aucune allergie connue')
        '$x'
  ];
}

String patTexteListe(Object? v, [String vide = '—']) {
  final t = patListe(v);
  return t.isEmpty ? vide : t.join(', ');
}

/// `age(p)` : par `C.ageDe` — la fabrique unique, qui connaît l'âge DÉCLARÉ (écart E301).
int? patAge(FichePat p, DateTime maintenant) => agePatient(p, maintenant);

// ---------------------------------------------------------------------------------------------------------------------------------------------
// RG-01 — le prochain code
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// `prochainCode()` : le plus grand rang de l'année lu sur les DEUX formes (`CBG/n/AA` et l’ancien `CNTn/AA`, quel que soit le sigle), archivés compris — un code attribué
/// ne se réutilise pas (RG-01) — puis la fabrique unique. Écart E300 : l'ancienne expression ne reconnaissait que l'ancien format.
String patProchainCode(Iterable<FichePat> patients, DateTime maintenant) {
  final suffixe = '${maintenant.year}'.substring('${maintenant.year}'.length - 2);
  var max = 0;
  for (final p in patients) {
    final c = lireCodePatient(p['code']);
    if (c != null && c.annee == suffixe && c.rang > max) max = c.rang;
  }
  return codePatient(max + 1, maintenant.year);
}

/// Le code tapé par l'opérateur, nettoyé : espaces ôtés, capitales (`cbg/12/26` -> `CBG/12/26`).
String patNormaliserCodeSaisi(Object? code) => '${code ?? ''}'.replaceAll(RegExp(r'\s+'), '').toUpperCase();

/// RG-01, à la CRÉATION : le numéro matricule (code patient) est PROPOSÉ (`patProchainCode`) et modifiable AVANT l'enregistrement. Refus nommé (`null` : recevable) :
/// `PATIENT_CODE_INVALIDE` (ni `SIGLE/rang/AA`, ni l'ancien `SIGLE rang/AA`) ; `PATIENT_CODE_DEJA_ATTRIBUE` (archivés compris : un code attribué ne se réutilise jamais).
/// [propose] : le code proposé à l'ouverture de l'écran, accepté tel quel même s'il a la forme provisoire d'un poste sans plage (`PROV-…`). Une fois enregistré,
/// le code ne se modifie plus : cette fonction n'est jamais appelée en édition.
({String code, String motif, String geste})? patRefusCodeSaisi(Iterable<FichePat> patients, Object? code, {String? propose}) {
  final c = patNormaliserCodeSaisi(code);
  if (c.isEmpty || (c != patNormaliserCodeSaisi(propose) && lireCodePatient(c) == null)) {
    return (
      code: 'PATIENT_CODE_INVALIDE',
      motif: c.isEmpty ? 'Le numéro matricule du patient est vide.' : 'Le numéro matricule « $c » n’a pas la forme attendue (sigle/rang/année sur 2 chiffres, par exemple ${codePatient(1, DateTime.now().year)}).',
      geste: 'Saisir un numéro de la forme ${codePatient('n', DateTime.now().year)}, ou reprendre celui qui est proposé.',
    );
  }
  for (final p in patients) {
    // `CLI/7/26` (ancienne forme) et `CLI/007/26` (forme du 09/12/2026) sont le même dossier : jamais attribué deux fois.
    if (!memeCodePatient(patNormaliserCodeSaisi(p['code']), c)) continue;
    final qui = '${p['nom'] ?? ''} ${p['prenom'] ?? ''}'.trim();
    final archive = '${p['statut']}' == 'archive' || '${p['statut']}' == 'archivé';
    return (
      code: 'PATIENT_CODE_DEJA_ATTRIBUE',
      motif: 'Le numéro matricule $c est déjà attribué${qui.isEmpty ? '' : ' à $qui'}${archive ? ' (dossier archivé)' : ''}.',
      geste: 'Saisir un autre numéro matricule, ou reprendre celui qui est proposé.',
    );
  }
  return null;
}

/// `beforeSave` : le code réservé à l'ouverture de l'écran a pu être pris entre-temps (deux guichets).
String? patRefusCode(Iterable<FichePat> patients, String code) =>
    patients.any((p) => p['code'] == code || memeCodePatient(p['code'], code))
        ? 'Ce code dossier est déjà attribué. Recharger la page pour obtenir le suivant.'
        : null;

/// `transformerPatient(v, record)` : ce que l'enregistrement DÉDUIT de la saisie — le nom de la compagnie et l'âge. L'âge est une DÉCLARATION datée
/// quand la date de naissance est inconnue ; l'âge déjà déclaré ne se re-date pas (le re-dater le rajeunirait à chaque ouverture).
FichePat patTransformerPatient(FichePat saisie, FichePat? record, DateTime maintenant, {Iterable<FichePat> assureurs = const [], String auteur = ''}) {
  // Le consentement aux SMS (E5201) : trois états, un changement est daté et signé ; une saisie qui n'en parle pas le laisse intact.
  final v = saisie.containsKey('consentementSms') ? smsAppliquerConsentement(saisie, record, maintenant, auteur) : {...saisie};
  // Le NOM de la compagnie se lit sur le référentiel des assureurs (`assureurs`, administrable) passé en argument : plus de copie des treize compagnies dans le code.
  final a = assureurs.where((x) => x['statut'] != 'archive' && x['code'] == v['assureur']).firstOrNull;
  v['assureurNom'] = a?['nom'];
  if ('${v['naissanceConnue'] ?? 'date'}' == 'age') {
    v['dateNaissance'] = '';
    final age = v['age'];
    final inchange = record != null &&
        patVrai(record['ageReferenceLe']) &&
        '${record['age']}' == '$age';
    v['ageReferenceLe'] = inchange ? record['ageReferenceLe'] : iso(maintenant);
  } else {
    v['age'] = '';
    v['ageReferenceLe'] = '';
  }
  v.remove('naissanceConnue');
  return v;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Répertoire : indicateurs et filtres
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// RG-09 à la MÊME date que la caisse.
bool patCarteValide(FichePat p, Iterable<FichePat> couvertures, DateTime maintenant) =>
    carteValide(p, [for (final c in couvertures) c], iso(maintenant));

class PatKpisRepertoire {
  const PatKpisRepertoire(this.actifs, this.creesAnnee, this.assures, this.expirees, this.partAssures, this.annee);
  final int actifs;

  /// Les dossiers créés pendant l'année [annee] (l'année de l'horloge du poste : « Créés en 2027 » le 1er janvier 2027 — lot 0, E3834).
  final int creesAnnee;
  final int annee;
  final int assures;
  final int expirees;

  /// « 57.1 % du répertoire ».
  final String partAssures;
}

PatKpisRepertoire patKpisRepertoire(List<FichePat> rows, Iterable<FichePat> couvertures, DateTime maintenant) {
  final assures = rows.where((p) => patVrai(p['assureur'])).toList();
  final expirees = assures.where((p) => !patCarteValide(p, couvertures, maintenant)).length;
  // « Créés en <année> » : l'ANNÉE EN COURS (la maquette écrivait 2026, l'année de son jeu ; corrigé au lot 0, E3834).
  final annee = rows.where((p) {
    final d = DateTime.tryParse('${p['dateCreation'] ?? ''}');
    return d != null && d.year == maintenant.year;
  }).length;
  return PatKpisRepertoire(rows.length, annee, assures.length, expirees,
      pourcent(rows.isNotEmpty ? assures.length / rows.length * 100 : 0), maintenant.year);
}

/// Filtre « Couverture » : assurés · non assurés · carte expirée.
bool patFiltreCouverture(FichePat p, String v, Iterable<FichePat> couvertures, DateTime maintenant) {
  if (v == 'assure') return patVrai(p['assureur']);
  if (v == 'non') return !patVrai(p['assureur']);
  if (v == 'expiree') {
    return patVrai(p['assureur']) && !patCarteValide(p, couvertures, maintenant);
  }
  return true;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Antécédents & allergies
// ---------------------------------------------------------------------------------------------------------------------------------------------

bool patRisque(FichePat p) =>
    patListe(p['antecedents']).any(patAntecedentsRisque.contains);
bool patAllergique(FichePat p) => patListe(p['allergies']).isNotEmpty;

class PatKpisAntecedents {
  const PatKpisAntecedents(this.renseignes, this.allergies, this.risque, this.sansAntecedent);
  final int renseignes;
  final int allergies;
  final int risque;
  final int sansAntecedent;
}

PatKpisAntecedents patKpisAntecedents(List<FichePat> rows) => PatKpisAntecedents(
    rows.where((p) => patListe(p['antecedents']).isNotEmpty).length,
    rows.where(patAllergique).length,
    rows.where(patRisque).length,
    rows.where((p) => patListe(p['antecedents']).isEmpty).length);

/// Filtres « Allergie » / « Antécédent » : la valeur se cherche DANS la liste (écart E305) ; « Aucun… » = liste vide.
bool patFiltreAllergie(FichePat p, String v) => v == 'Aucune allergie connue'
    ? patListe(p['allergies']).isEmpty
    : patListe(p['allergies']).contains(v);
bool patFiltreAntecedent(FichePat p, String v) => v == 'Aucun antécédent notable'
    ? patListe(p['antecedents']).isEmpty
    : patListe(p['antecedents']).contains(v);

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Documents numérisés
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le type « Autres » (Direction, 23/11/2026) : la DERNIÈRE option de la liste, toujours ; le titre du document y est alors obligatoire ([patTitreDocumentRequis]).
const patTypeDocumentAutres = 'Autres';

/// Les types proposés au dépôt, « Autres » toujours en dernier quelle que soit la liste reçue.
List<String> patTypesDocumentOrdonnes(Iterable<String> types) {
  final l = [for (final t in types) if (t != patTypeDocumentAutres) t];
  return [...l, patTypeDocumentAutres];
}

/// Le titre est obligatoire quand le type est « Autres » (sans lui, le document ne se retrouve que par son nom de fichier) ; facultatif sinon.
bool patTitreDocumentRequis(Object? type) => '${type ?? ''}'.trim() == patTypeDocumentAutres;

/// Le refus nommé d'un titre manquant (`null` : recevable). Code `TITRE_DOCUMENT_REQUIS`, motif et geste de correction.
({String code, String motif, String geste})? patRefusTitreDocument(Object? type, Object? titre) =>
    patTitreDocumentRequis(type) && '${titre ?? ''}'.trim().isEmpty
        ? (code: 'TITRE_DOCUMENT_REQUIS', motif: 'Le type « Autres » exige un titre : sans lui, le document ne se retrouve pas.', geste: 'Renseigner le titre du document.')
        : null;

/// Le titre à AFFICHER d'un document : son titre quand il est renseigné, sinon le nom du fichier déposé, sinon le type.
String patTitreAffiche(Map<String, Object?> f) {
  final t = '${f['titre'] ?? ''}'.trim();
  if (t.isNotEmpty) return t;
  final nom = '${f['fichier'] ?? ''}'.trim();
  return nom.isNotEmpty ? nom : '${f['type'] ?? ''}';
}

const patTypesDocument = [
  'Ordonnance',
  'Résultat de laboratoire',
  'Compte rendu médical',
  'Consentement éclairé',
  'Imagerie / Échographie',
  'Bulletin d’hospitalisation',
  'Facture',
  'Pièce d’identité',
  'Carte d’assurance',
  'Certificat médical',
  // La photographie du patient (Direction, 06/12/2026, fiche patient « identité & contacts ») : elle s'affiche sur la fiche et la carte patient.
  patTypeDocumentPhoto,
  patTypeDocumentAutres,
];

/// Le type de document qui porte la PHOTOGRAPHIE du patient : le dernier document actif de ce type, déposé, est la photo de la fiche.
const patTypeDocumentPhoto = 'Photo du patient';

/// `poidsDoc(o)` : « — », « 2 Ko », « 3.0 Mo » (JS : `toFixed(1)` et `Math.round`).
String patPoidsDoc(Object? o) {
  final n = o is num ? o : num.tryParse('${o ?? ''}');
  if (n == null || n == 0) return '—';
  if (n > 1024 * 1024) return '${(n / 1024 / 1024).toStringAsFixed(1)} Mo';
  return '${(n / 1024).round()} Ko';
}

class PatKpisDocuments {
  const PatKpisDocuments(this.total, this.valides, this.enAttente, this.dossiers);
  final int total;
  final int valides;
  final int enAttente;
  final int dossiers;
}

PatKpisDocuments patKpisDocuments(List<FichePat> rows) => PatKpisDocuments(
    rows.length,
    rows.where((r) => r['etat'] == 'valide').length,
    rows.where((r) => r['etat'] == 'en_attente').length,
    {for (final r in rows) '${r['code']}'}.length);

/// « GED-00005 » : le rang suit le NOMBRE de fiches du registre (archivées comprises), comme la maquette.
String patReferenceDocument(Iterable<Object?> fiches, {Object? date}) => numeroSuivant('patients.documents', date: date, existants: fiches);

/// Fichier d'un document : « PDF · 2 Ko » et la mention déposé / référencé.
String patFormatDocument(String? nomFichier) {
  final f = (nomFichier ?? '').toLowerCase();
  if (f.endsWith('pdf')) return 'PDF';
  if (f.endsWith('png')) return 'PNG';
  if (f.endsWith('webp')) return 'WEBP';
  return 'JPEG';
}

// --- fusion des doublons (Direction, 06/12/2026) -------------------------------------------------------------------------------------------

String _cleDoublon(FichePat p) => '${p['nom'] ?? ''} ${p['prenom'] ?? ''}'.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

/// Les doublons PROBABLES d'un dossier : mêmes nom et prénom (casse et espaces ignorés) et même date de naissance quand les deux la portent. Proposés en tête, jamais imposés.
List<FichePat> patDoublonsProbables(FichePat patient, Iterable<FichePat> patients) => [
      for (final p in patients)
        if (p['id'] != patient['id'] &&
            p['statut'] != 'archive' &&
            _cleDoublon(p) == _cleDoublon(patient) &&
            (!patVrai(p['dateNaissance']) || !patVrai(patient['dateNaissance']) || p['dateNaissance'] == patient['dateNaissance']))
          p
    ];

/// FUSIONNER DEUX DOSSIERS : [absorbee] est ARCHIVÉE avec un RENVOI vers [principale] (qui, quand, pourquoi) ; [principale] garde son code (RG-01) et la trace des
/// dossiers absorbés. Rien n'est supprimé (RG-14) ; les pièces du dossier absorbé restent à son nom et se lisent par le renvoi. Réservé à l'administrateur (l'écran
/// n'offre la commande qu'à lui). Refus nommés : même dossier, dossier déjà fusionné ou archivé, motif absent.
({String? refus, FichePat? patchPrincipale, FichePat? patchAbsorbee}) patFusionnerDoublons(FichePat principale, FichePat absorbee,
    {required String motif, required String auteur, required DateTime maintenant}) {
  if (principale['id'] == absorbee['id']) return (refus: 'FUSION_MEME_DOSSIER : un dossier ne se fusionne pas avec lui-même.', patchPrincipale: null, patchAbsorbee: null);
  for (final p in [principale, absorbee]) {
    if (p['statut'] == 'archive' || patVrai(p['fusionneDans'])) {
      return (refus: 'FUSION_DOSSIER_INACTIF : le dossier ${p['code']} est archivé ou déjà fusionné.', patchPrincipale: null, patchAbsorbee: null);
    }
  }
  if (motif.trim().isEmpty) return (refus: 'FUSION_MOTIF_REQUIS : une fusion se justifie (le motif est tracé).', patchPrincipale: null, patchAbsorbee: null);
  final le = maintenant.toUtc().toIso8601String();
  final trace = {'id': absorbee['id'], 'code': absorbee['code'], 'le': le, 'par': auteur, 'motif': motif.trim()};
  return (
    refus: null,
    patchPrincipale: {
      'dossiersAbsorbes': [...(principale['dossiersAbsorbes'] as List? ?? const []), trace]
    },
    patchAbsorbee: {'fusionneDans': principale['id'], 'fusionneDansCode': principale['code'], 'fusionneLe': le, 'fusionnePar': auteur, 'motifFusion': motif.trim()},
  );
}

// --- plan de numérisation : statut d'un document (Direction, 06/12/2026) -----------------------------------------------------------------

/// Le statut de NUMÉRISATION d'un document déposé : `rejete` (rejeté, motif écrit), `indexe` (rattaché à un dossier ACTIF du répertoire), sinon `scanne` (déposé,
/// à indexer). Lu, jamais déduit d'un nom de fichier.
String patStatutNumerisation(FichePat doc, Iterable<FichePat> patients) {
  if (doc['statutNumerisation'] == 'rejete') return 'rejete';
  final id = doc['patientId'];
  if (patVrai(id) && patients.any((p) => p['id'] == id && p['statut'] != 'archive')) return 'indexe';
  return 'scanne';
}

const patStatutsNumerisation = [
  (code: 'scanne', libelle: 'Scanné — à indexer'),
  (code: 'indexe', libelle: 'Indexé'),
  (code: 'rejete', libelle: 'Rejeté'),
];

String patLibelleNumerisation(Object? code) => patStatutsNumerisation.where((s) => s.code == '$code').firstOrNull?.libelle ?? '';

/// INDEXER un document sur un dossier du répertoire : le dossier doit exister et être actif ; qui et quand restent écrits.
({String? refus, FichePat? patch}) patIndexerDocument(FichePat doc, FichePat? patient, String agent, DateTime maintenant) {
  if (patient == null || patient['statut'] == 'archive') return (refus: 'DOSSIER_INTROUVABLE : le dossier choisi n’est pas au répertoire actif.', patch: null);
  return (
    refus: null,
    patch: {
      'patientId': patient['id'],
      'code': patient['code'],
      'patient': '${patient['nom'] ?? ''} ${patient['prenom'] ?? ''}'.trim(),
      'statutNumerisation': 'indexe',
      'indexeLe': maintenant.toUtc().toIso8601String(),
      'indexePar': agent,
    }
  );
}

/// REJETER un document (illisible, mauvais dossier…) : motif obligatoire ; le document reste (RG-14), marqué rejeté.
({String? refus, FichePat? patch}) patRejeterDocument(FichePat doc, String motif, String agent, DateTime maintenant) {
  if (motif.trim().isEmpty) return (refus: 'MOTIF_REQUIS : un rejet se justifie (illisible, incomplet, mauvais dossier).', patch: null);
  return (refus: null, patch: {'statutNumerisation': 'rejete', 'motifRejet': motif.trim(), 'rejeteLe': maintenant.toUtc().toIso8601String(), 'rejetePar': agent});
}
