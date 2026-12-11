/// Règles pures de référentiel reprises de la maquette (`core.js`, `data.js`).
library;

import '../format/js.dart';
import '../impression/identite.dart';
import '../numerotation/numerotation.dart' show Numerotation;

/// RG-01 — `C.codePatient(ordre, annee)` : `<SIGLE>/[n° d'ordre]/[année sur 2 chiffres]` (`CBG/12/26`). Le préfixe est le SIGLE de la clinique
/// ([IdentiteClinique.sigle]), jamais écrit en dur. Le code attribué ne se modifie jamais : cette fonction est appelée à la création, jamais à
/// l'affichage.
///
/// FORMAT DU 09/12/2026 (Direction) : la série `patients.dossiers` du référentiel de numérotation ([serieDossiersPatients]) — `<sigle>/001/27`, rang à
/// largeur MINIMALE (3 chiffres ; 999 puis 1000, jamais tronqué), année sur 2 chiffres après le rang, remise à 1 le 1er janvier ; réglable par version
/// datée. Les codes déjà attribués à l'ancienne forme (`…/7/26`) ne sont JAMAIS réécrits et restent lus ([lireCodePatient]).
/// [annee] : l'année sur 4 chiffres (ou 2 : `26` → 2026, siècle du calendrier en cours).
String codePatient(Object ordre, Object annee) {
  final Object rang = ordre is int
      ? ordre
      : (ordre is double && ordre == ordre.truncateToDouble())
          ? ordre.toInt()
          : (int.tryParse(_texte(ordre)) ?? _texte(ordre));
  return Numerotation.serie(serieDossiersPatients).formater(an: _anneeDuCode(annee), rang: rang);
}

/// La série du référentiel de numérotation qui porte le code patient.
const String serieDossiersPatients = 'patients.dossiers';

int _anneeDuCode(Object annee) {
  final v = annee is num ? annee.toInt() : int.tryParse(annee.toString().trim());
  if (v == null) return DateTime.now().year;
  return v < 100 ? (DateTime.now().year ~/ 100) * 100 + v : v;
}

/// RG-01 — L'ANNÉE D'UN CODE DE DOSSIER EST CELLE DE LA CRÉATION DU DOSSIER (lot 0, E3830), jamais celle du jour où la synchronisation l'attribue : un dossier
/// ouvert le 31/12/2026 et synchronisé le 2 janvier reste de la série 2026. [dateCreation] : le champ `dateCreation` de la fiche (`AAAA-MM-JJ…`, lu sur ses
/// quatre premiers chiffres, sans conversion de fuseau : c'est l'année que le guichet a écrite) ; à défaut, [horodatageMs] — l'horloge de l'appareil au
/// moment du geste (le `hlc` de l'opération), lue en heure LOCALE (le 1er janvier à 00 h 30 à Parakou est encore le 31 décembre en temps universel).
int anneeCreationDossier(Object? dateCreation, int horodatageMs) {
  final m = RegExp(r'^(\d{4})-\d{2}-\d{2}').firstMatch('${dateCreation ?? ''}'.trim());
  if (m != null) return int.parse(m.group(1)!);
  return DateTime.fromMillisecondsSinceEpoch(horodatageMs).year;
}

/// L'année (quatre chiffres) d'une série de codes à partir des deux chiffres du code (`26` → 2026). Les codes ne portent que deux chiffres : le siècle est
/// celui du calendrier en cours ([reference]), ce qui reste juste jusqu'en 2099.
int anneeDeSerie(String deuxChiffres, DateTime reference) => (reference.year ~/ 100) * 100 + int.parse(deuxChiffres);

/// La forme d'un code patient : un sigle en capitales (celui de la clinique, ou un sigle antérieur comme `CBG`), la barre facultative de l'ancien
/// format (`CBG530/25`), le rang, l'année sur deux chiffres. Groupe 1 : le rang ; groupe 2 : l'année. Le sigle n'est PAS imposé à la lecture : un code
/// déjà attribué reste compté (RG-01, jamais réutilisé), même si le sigle a changé depuis.
final RegExp reCodePatient = RegExp(r'^[A-Z]{2,6}/?(\d+)/(\d{2})$');

/// Lit un code patient : (rang, année sur deux chiffres), ou `null` s'il n'a pas la forme d'un code.
/// Lit l'ancienne forme (`…/7/26`, `…7/26`) ET la nouvelle (`…/007/26`) : même rang. Une forme réglée autrement par une version datée de la série
/// (séparateur, année sur 4 chiffres, année avant le rang) se lit par la série elle-même, toutes versions comprises.
({int rang, String annee})? lireCodePatient(Object? code) {
  final s = '${code ?? ''}';
  final m = reCodePatient.firstMatch(s);
  if (m != null) return (rang: int.parse(m.group(1)!), annee: m.group(2)!);
  if (s.isEmpty) return null;
  for (final serie in Numerotation.toutesLesVersions(serieDossiersPatients)) {
    final l = serie.lire(s);
    if (l != null && l.annee.length >= 2) return (rang: l.rang, annee: l.annee.substring(l.annee.length - 2));
  }
  return null;
}

/// Deux codes patient désignent-ils le MÊME numéro de dossier ? Égaux au caractère près, ou même sigle, même rang et même année (`CLI/7/26` et
/// `CLI/007/26`) : un code ne s'attribue jamais deux fois sous deux écritures (RG-01).
bool memeCodePatient(Object? a, Object? b) {
  final x = '${a ?? ''}'.trim().toUpperCase(), y = '${b ?? ''}'.trim().toUpperCase();
  if (x.isEmpty || y.isEmpty) return false;
  if (x == y) return true;
  final lx = lireCodePatient(x), ly = lireCodePatient(y);
  if (lx == null || ly == null || lx.rang != ly.rang || lx.annee != ly.annee) return false;
  String tete(String c) => RegExp(r'^[^0-9]*').firstMatch(c)!.group(0)!.replaceAll('/', '');
  return tete(x) == tete(y);
}

String _texte(Object v) => v is double && v == v.truncateToDouble()
    ? v.toInt().toString()
    : v.toString();

/// `D.resultatRendu(etat)` : seul un résultat validé ou rectifié est opposable au prescripteur.
bool resultatRendu(String? etat) => etat == 'valide' || etat == 'rectifie';

const _accents = {
  'à': 'a',
  'á': 'a',
  'â': 'a',
  'ã': 'a',
  'ä': 'a',
  'å': 'a',
  'ç': 'c',
  'è': 'e',
  'é': 'e',
  'ê': 'e',
  'ë': 'e',
  'ì': 'i',
  'í': 'i',
  'î': 'i',
  'ï': 'i',
  'ñ': 'n',
  'ò': 'o',
  'ó': 'o',
  'ô': 'o',
  'õ': 'o',
  'ö': 'o',
  'ù': 'u',
  'ú': 'u',
  'û': 'u',
  'ü': 'u',
  'ý': 'y',
  'ÿ': 'y',
};

String _sansAccents(String s) =>
    s.split('').map((c) => _accents[c] ?? c).join();

/// `D.secteurNormalise(cle)` : toute clé — secteur d'acte, centre de coûts, origine de prescription — est ramenée
/// à l'un des SIX secteurs productifs, ou à `null` (direction, entretien, ambulance : un support n'est pas un secteur).
String? secteurNormalise(Object? cle) {
  final k = _sansAccents((cle == null ? '' : cle.toString()).toLowerCase());
  if (k.isEmpty) return null;
  if (RegExp('labo').hasMatch(k)) return 'Laboratoire';
  if (RegExp('pharma|dispensation|medicament').hasMatch(k)) return 'Pharmacie';
  if (RegExp(r'maternit|obstetr|gyneco|accouch|cpn|pf\b').hasMatch(k))
    return 'Maternité';
  if (RegExp('imagerie|echograph|radio|ecg|scanner|irm|mammo').hasMatch(k))
    return 'Imagerie médicale';
  if (RegExp('consultation|medecine|accueil').hasMatch(k))
    return 'Consultation';
  if (RegExp('hospit|observation|soins|chirurgie|bloc|urgence').hasMatch(k))
    return 'Hospitalisation et soins';
  return null;
}

/// Utilisé par les tests de bornes : `Math.round((b − a) / 86 400 000)`.
int joursEntre(DateTime a, DateTime b) =>
    arrondiJs((b.difference(a).inMilliseconds) / 86400000).toInt();
