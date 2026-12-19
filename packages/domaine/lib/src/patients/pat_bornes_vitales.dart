/// M1 — LES BORNES D'ALERTE COMPLÉMENTAIRES DES CONSTANTES (Direction, 06/12/2026) : tension, glycémie, douleur (EVA), périmètres crânien et brachial.
///
/// La règle existante (`patAnormale`) ne porte que la température, le pouls, la fréquence respiratoire et la SpO₂. Les bornes de la tension, de la glycémie
/// et de la douleur se lisent du réglage daté `constantes.bornesVitales`. Semé vide le 06/12/2026 ; depuis le 08/12/2026 (Direction), semé des valeurs
/// PROPOSÉES ([patBornesVitalesProposees], références OMS/ESH, ADA/OMS), à valider par le médecin chef, qui les règle par une nouvelle version datée.
/// Réglage vide : AUCUNE alerte sur ces constantes ([patBornesVitalesNonReglees]). Fonctions PURES, sauf la graine ([patSemerBornesVitalesProposees]).
library;

import '../parametres/service.dart' show ServiceParametres;
import 'pat_patients.dart';
import 'pat_releves.dart' show patAnormale;

const cleBornesVitales = 'constantes.bornesVitales';

/// LE FORMAT DU RÉGLAGE (étendu le 08/12/2026, Direction) : des entrées « clé[.qualificatif…]=min-max » séparées par « ; ». Alerte hors de [min ; max] (bornes comprises),
/// une borne vide d'un côté ne s'applique pas. Qualificatifs, dans n'importe quel ordre, séparés par un point :
///  * NIVEAU : `critique` (sinon : alerte) ;
///  * SEXE : `H` ou `F` (l'entrée ne s'applique qu'au patient de ce sexe ; sexe inconnu : elle ne s'applique pas) ;
///  * TRANCHE D'ÂGE : `6-59m` (mois) ou `18-a` (ans), bornes comprises, un côté vide = ouvert (âge inconnu : l'entrée ne s'applique pas) ;
///  * CONTEXTE de la glycémie : `ajeun` (seulement si le relevé dit « à jeun ») ou `aleatoire` (si le relevé ne le dit pas : le seuil de la mesure aléatoire s'applique, et l'alerte le dit).
/// Chaque entrée applicable est jugée à part ; une constante prend le niveau le plus grave levé. COMPATIBILITÉ : l'ancien format « tas=90-139 » (sans qualificatif) se lit
/// tel quel, comme une borne d'ALERTE pour tous les patients.
///
/// LA GRAINE PROPOSÉE (Direction, 08/12/2026, rôle de médecin expert), à valider par le médecin chef :
///  * tension de l'adulte (OMS / ESH 2023) : PAS basse < 90, alerte ≥ 140, critique ≥ 180 ; PAD basse < 60, alerte ≥ 90, critique ≥ 110 (mmHg) ;
///  * glycémie capillaire (ADA / OMS) : hypoglycémie < 0,70, sévère < 0,54 ; à jeun ≥ 1,26 ; aléatoire ≥ 2,00 ; critique ≥ 3,00 (g/L) ;
///  * douleur (EVA 0 à 10) : modérée ≥ 4 (alerte), sévère ≥ 7 (critique) ;
///  * tour de taille de l'adulte (IDF / OMS) : homme ≥ 94 (alerte) / ≥ 102 cm (critique : risque élevé), femme ≥ 80 / ≥ 88 cm ;
///  * périmètre brachial de l'enfant de 6 à 59 mois (OMS / UNICEF) : MAM de 11,5 à 12,4 cm (alerte), MAS < 11,5 cm (critique) ;
///  * périmètre crânien : AUCUNE borne (courbes OMS selon l'âge et le sexe), dit à l'écran ([patBornesVitalesMention]) ;
///  * température et SpO₂ (Spécification Hospitalisation & Bloc, Direction, 08/12/2026) : alerte rouge (critique) dès 38,5 °C et sous 92 % ; l'alerte simple reste celle de
///    la règle existante (`patAnormale`). Proposé, à valider par le médecin chef.
const patBornesVitalesProposees = 'tas.18-a=90-139; tas.18-a.critique=-179; tad.18-a=60-89; tad.18-a.critique=-109; '
    'glycemie=0.70-; glycemie.critique=0.54-; glycemie.ajeun=-1.25; glycemie.aleatoire=-1.99; glycemie.critique=-2.99; '
    'eva=-3; eva.critique=-6; '
    'tt.H.18-a=-93; tt.H.18-a.critique=-101; tt.F.18-a=-79; tt.F.18-a.critique=-87; '
    'pb.6-59m=12.5-; pb.6-59m.critique=11.5-; '
    'temperature.critique=-38.4; spo2.critique=92-; '
    // Fièvre (Direction, 09/12/2026, décision maternité) : borne d'ALERTE de la température dès 38 °C, réglable ; la critique reste dès 38,5 °C.
    'temperature=-37.9';

/// La graine du 08/12/2026 (soir) avec la température critique et la SpO₂, d'avant l'alerte de fièvre du 09/12/2026 : non choisie par la clinique, la graine en vigueur la remplace.
const _troisiemeGraine = 'tas.18-a=90-139; tas.18-a.critique=-179; tad.18-a=60-89; tad.18-a.critique=-109; '
    'glycemie=0.70-; glycemie.critique=0.54-; glycemie.ajeun=-1.25; glycemie.aleatoire=-1.99; glycemie.critique=-2.99; '
    'eva=-3; eva.critique=-6; '
    'tt.H.18-a=-93; tt.H.18-a.critique=-101; tt.F.18-a=-79; tt.F.18-a.critique=-87; '
    'pb.6-59m=12.5-; pb.6-59m.critique=11.5-; '
    'temperature.critique=-38.4; spo2.critique=92-';

/// La première graine (08/12/2026, matin) : une base qui la porte encore ne l'a pas réglée elle-même ; la graine complète la remplace.
const _premiereGraine = 'tas=90-139; tad=60-89; glycemie=0.70-1.99; eva=-3';

/// La graine complète d'avant la température et la SpO₂ (08/12/2026, midi) : elle non plus n'a pas été choisie par la clinique ; la graine en vigueur la remplace.
const _deuxiemeGraine = 'tas.18-a=90-139; tas.18-a.critique=-179; tad.18-a=60-89; tad.18-a.critique=-109; '
    'glycemie=0.70-; glycemie.critique=0.54-; glycemie.ajeun=-1.25; glycemie.aleatoire=-1.99; glycemie.critique=-2.99; '
    'eva=-3; eva.critique=-6; '
    'tt.H.18-a=-93; tt.H.18-a.critique=-101; tt.F.18-a=-79; tt.F.18-a.critique=-87; '
    'pb.6-59m=12.5-; pb.6-59m.critique=11.5-';

/// La date d'effet de la graine proposée (version datée posée sur une base qui n'a jamais réglé ce paramètre).
const patBornesVitalesDateGraine = '2026-12-08';

/// Ce que l'écran dit, en petit, à côté des valeurs : la provenance et ce qui reste à valider (jamais un bandeau).
const patBornesVitalesMention =
    'Bornes d’alerte et critiques (références OMS/ESH 2023, ADA/OMS, EVA, IDF/OMS, OMS/UNICEF) adoptées par la Direction, à contresigner par le médecin chef. Glycémie : sans « à jeun » saisi, le seuil de la mesure aléatoire s’applique. Périmètre crânien : sans borne (courbes OMS selon l’âge et le sexe). Température dès 38,5 °C et SpO₂ sous 92 % : alerte critique (spécification du 08/12/2026) adoptée par la Direction, à contresigner par le médecin chef. Fièvre : alerte dès 38 °C (décision de la Direction), à contresigner par le médecin chef.';

/// LA GRAINE DATÉE : sur une base où le réglage n'a que des valeurs que la clinique n'a pas choisies (semis VIDE du 06/12/2026, ou première graine du 08/12/2026), pose une
/// version datée du [patBornesVitalesDateGraine] portant [patBornesVitalesProposees]. Une valeur réglée par la clinique n'est jamais réécrite. Rend vrai si une version a été écrite.
bool patSemerBornesVitalesProposees(ServiceParametres s) {
  final versions = s.versions(cleBornesVitales);
  bool nonChoisie(Object? v) => const {'', _premiereGraine, _deuxiemeGraine, _troisiemeGraine}.contains('${v ?? ''}'.trim());
  if (versions.any((v) => !nonChoisie(v.valeur))) return false;
  final enVigueur = versions.isEmpty ? null : (versions.toList()..sort((a, b) => a.version.compareTo(b.version))).last.valeur;
  if ('${enVigueur ?? ''}'.trim() == patBornesVitalesProposees) return false;
  return s.regler(cleBornesVitales, patBornesVitalesProposees, patBornesVitalesDateGraine,
          motif: 'Graine du 08/12/2026 : valeurs proposées (références OMS/ESH 2023, ADA/OMS, EVA, IDF/OMS, OMS/UNICEF), à valider par le médecin chef')
      .ok;
}

/// Les constantes que le réglage peut borner, et leur libellé d'alerte.
const patBornesVitalesCles = <String, String>{
  'tas': 'tension systolique',
  'tad': 'tension diastolique',
  'glycemie': 'glycémie',
  'eva': 'douleur (EVA)',
  'tt': 'tour de taille',
  'pc': 'périmètre crânien',
  'pb': 'périmètre brachial',
  // Spécification Hospitalisation & Bloc (08/12/2026) : mêmes libellés que la règle existante (`patAnormale`), pour qu'une constante ne soit jamais dite deux fois.
  'temperature': 'température',
  'spo2': 'SpO₂',
};

/// Les deux niveaux d'une borne.
const patNiveauAlerte = 'alerte', patNiveauCritique = 'critique';

/// Une entrée du réglage, lue.
class BorneVitale {
  const BorneVitale({required this.cle, this.niveau = patNiveauAlerte, this.sexe, this.ageMinMois, this.ageMaxMois, this.contexte, this.min, this.max});
  final String cle;
  final String niveau;

  /// `H` ou `F` ; `null` : tous.
  final String? sexe;

  /// La tranche d'âge, en mois, bornes comprises ; `null` d'un côté : ouverte.
  final int? ageMinMois, ageMaxMois;

  /// `ajeun` ou `aleatoire` (glycémie) ; `null` : tout contexte.
  final String? contexte;
  final num? min, max;

  bool get qualifiee => sexe != null || ageMinMois != null || ageMaxMois != null || contexte != null;

  /// La borne, dite en clair (écran des paramètres).
  String get lisible {
    final quoi = [
      patBornesVitalesCles[cle] ?? cle,
      if (sexe != null) sexe == 'H' ? 'homme' : 'femme',
      if (ageMinMois != null || ageMaxMois != null) _ageLisible(ageMinMois, ageMaxMois),
      if (contexte != null) contexte == 'ajeun' ? 'à jeun' : 'mesure aléatoire',
    ].join(', ');
    final seuils = [if (min != null) 'sous ${_nb(min!)}', if (max != null) 'au-dessus de ${_nb(max!)}'].join(' ou ');
    return '$quoi : ${niveau == patNiveauCritique ? 'CRITIQUE' : 'alerte'} $seuils';
  }
}

String _nb(num n) => n == n.truncate() ? '${n.toInt()}' : '$n'.replaceAll('.', ',');

String _ageLisible(int? min, int? max) {
  String u(int m) => m % 12 == 0 && m >= 24 ? '${m ~/ 12} ans' : '$m mois';
  if (min != null && max != null) return 'de ${u(min)} à ${u(max)}';
  if (min != null) return 'dès ${u(min)}';
  return 'jusqu’à ${u(max!)}';
}

final _reIntervalle = RegExp(r'^\s*([0-9]+(?:\.[0-9]+)?)?\s*-\s*([0-9]+(?:\.[0-9]+)?)?\s*$');
final _reAge = RegExp(r'^(\d*)-(\d*)(m|a)$');

/// Une entrée lue, ou la raison de son refus (`null` pour une entrée vide).
({BorneVitale? borne, String? erreur})? _lireEntree(String brut) {
  final e = brut.trim();
  if (e.isEmpty) return null;
  final kv = e.split('=');
  if (kv.length != 2) return (borne: null, erreur: '« $e » : attendu « clé=min-max »');
  final parts = kv[0].trim().split('.');
  final cle = parts.first;
  if (!patBornesVitalesCles.containsKey(cle)) return (borne: null, erreur: '« $e » : clé « $cle » inconnue (${patBornesVitalesCles.keys.join(', ')})');
  var niveau = patNiveauAlerte;
  String? sexe, contexte;
  int? amin, amax;
  for (final q in parts.skip(1)) {
    final a = _reAge.firstMatch(q);
    if (q == patNiveauCritique || q == patNiveauAlerte) {
      niveau = q;
    } else if (q == 'H' || q == 'F') {
      sexe = q;
    } else if (q == 'ajeun' || q == 'aleatoire') {
      contexte = q;
    } else if (a != null && (a.group(1)!.isNotEmpty || a.group(2)!.isNotEmpty)) {
      final f = a.group(3) == 'a' ? 12 : 1;
      amin = a.group(1)!.isEmpty ? null : int.parse(a.group(1)!) * f;
      amax = a.group(2)!.isEmpty ? null : (a.group(3) == 'a' ? (int.parse(a.group(2)!) + 1) * 12 - 1 : int.parse(a.group(2)!));
    } else {
      return (borne: null, erreur: '« $e » : qualificatif « $q » inconnu (critique, H, F, ajeun, aleatoire, tranche « 6-59m » ou « 18-a »)');
    }
  }
  final m = _reIntervalle.firstMatch(kv[1]);
  final min = num.tryParse(m?.group(1) ?? '');
  final max = num.tryParse(m?.group(2) ?? '');
  if (m == null || (min == null && max == null)) return (borne: null, erreur: '« $e » : intervalle illisible (attendu « min-max », valeurs avec un point)');
  return (borne: BorneVitale(cle: cle, niveau: niveau, sexe: sexe, ageMinMois: amin, ageMaxMois: amax, contexte: contexte, min: min, max: max), erreur: null);
}

/// Toutes les entrées LISIBLES du réglage (une entrée illisible est ignorée ici ; [patBornesVitalesErreurs] la nomme).
List<BorneVitale> patBornesVitalesRegles(Object? reglage) => [
      for (final e in '${reglage ?? ''}'.split(';'))
        if (_lireEntree(e)?.borne case final b?) b
    ];

/// Les entrées ILLISIBLES du réglage, nommées (l'écran des paramètres refuse d'enregistrer un réglage qui en porte).
List<String> patBornesVitalesErreurs(Object? reglage) => [
      for (final e in '${reglage ?? ''}'.split(';'))
        if (_lireEntree(e)?.erreur case final x?) x
    ];

/// COMPATIBILITÉ : les bornes d'ALERTE sans qualificatif, par clé (l'ancien format « tas=90-140; tad=60-90; eva=-6 »). Une entrée illisible ou une clé inconnue est ignorée.
Map<String, ({num? min, num? max})> patBornesVitales(Object? reglage) {
  final out = <String, ({num? min, num? max})>{};
  for (final b in patBornesVitalesRegles(reglage)) {
    if (b.niveau != patNiveauAlerte || b.qualifiee) continue;
    final avant = out[b.cle];
    out[b.cle] = (min: b.min ?? avant?.min, max: b.max ?? avant?.max);
  }
  return out;
}

/// Le réglage ne borne-t-il AUCUNE constante ?
bool patBornesVitalesNonReglees(Object? reglage) => patBornesVitalesRegles(reglage).isEmpty;

num? _n(Object? v) => v is num ? v : num.tryParse('${v ?? ''}'.replaceAll(',', '.').trim());

/// La tension d'un relevé : les champs `tas` / `tad`, sinon le texte « 160/95 » du champ `tension`.
({num? tas, num? tad}) patTensionDe(FichePat r) {
  final tas = _n(r['tas']);
  final tad = _n(r['tad']);
  if (tas != null || tad != null) return (tas: tas, tad: tad);
  final m = RegExp(r'^\s*(\d+(?:[.,]\d+)?)\s*/\s*(\d+(?:[.,]\d+)?)\s*$').firstMatch('${r['tension'] ?? ''}');
  if (m == null) return (tas: null, tad: null);
  return (tas: _n(m.group(1)), tad: _n(m.group(2)));
}

/// Les constantes du relevé HORS des bornes réglées (libellés d'alerte). Vide : rien à signaler, ou aucune borne réglée.
List<String> patAnomaliesComplementaires(FichePat r, Map<String, ({num? min, num? max})> bornes) {
  if (bornes.isEmpty) return const [];
  final t = patTensionDe(r);
  final valeurs = <String, num?>{
    'tas': t.tas,
    'tad': t.tad,
    'glycemie': _n(r['glycemie']),
    'eva': _n(r['eva']),
    'pc': _n(r['perimetreCranien']),
    'pb': _n(r['perimetreBrachial']),
    'temperature': _n(r['temperature']),
    'spo2': _n(r['spo2']),
  };
  final out = <String>[];
  for (final e in patBornesVitalesCles.entries) {
    final b = bornes[e.key];
    final v = valeurs[e.key];
    if (b == null || v == null) continue;
    if ((b.min != null && v < b.min!) || (b.max != null && v > b.max!)) out.add(e.value);
  }
  return out;
}

/// Le relevé dit-il la glycémie « à jeun » ? `true` / `false`, ou `null` si ce n'est pas saisi.
bool? patGlycemieAJeun(FichePat r) {
  final v = r['glycemieAJeun'];
  if (v == true || v == 'oui') return true;
  if (v == false || v == 'non') return false;
  return null;
}

/// L'âge en mois révolus du patient au jour du relevé (`null` : date de naissance inconnue).
int? patAgeMoisAu(FichePat? patient, DateTime jour) {
  final n = DateTime.tryParse('${patient?['dateNaissance'] ?? ''}');
  if (n == null) return null;
  var m = (jour.year - n.year) * 12 + jour.month - n.month;
  if (jour.day < n.day) m--;
  return m < 0 ? null : m;
}

/// Le sexe du patient au sens du réglage (`H` / `F`), `null` s'il est inconnu.
String? patSexeBorne(FichePat? patient) => switch ('${patient?['sexe'] ?? ''}'.toUpperCase()) { 'M' || 'H' => 'H', 'F' => 'F', _ => null };

/// LES ANOMALIES À DEUX NIVEAUX d'un relevé (Direction, 08/12/2026) : chaque constante hors des bornes applicables, avec son niveau (`alerte` ou `critique`, le plus grave levé).
/// [patient] : sa fiche (sexe, date de naissance), pour les entrées qualifiées ; [jour] : le jour du relevé (à défaut, sa `dateHeure`).
List<({String cle, String libelle, String niveau})> patAnomaliesVitales(FichePat r, Object? reglage, {FichePat? patient, DateTime? jour}) {
  final regles = patBornesVitalesRegles(reglage);
  if (regles.isEmpty) return const [];
  final t = patTensionDe(r);
  final valeurs = <String, num?>{
    'tas': t.tas,
    'tad': t.tad,
    'glycemie': _n(r['glycemie']),
    'eva': _n(r['eva']),
    'tt': _n(r['tourTaille']),
    'pc': _n(r['perimetreCranien']),
    'pb': _n(r['perimetreBrachial']),
    'temperature': _n(r['temperature']),
    'spo2': _n(r['spo2']),
  };
  final quand = jour ?? DateTime.tryParse('${r['dateHeure'] ?? ''}') ?? DateTime.now();
  final sexe = patSexeBorne(patient);
  final age = patAgeMoisAu(patient, quand);
  final aJeun = patGlycemieAJeun(r);
  final niveau = <String, String>{};
  var parAleatoireSansContexte = false;
  for (final b in regles) {
    final v = valeurs[b.cle];
    if (v == null) continue;
    if (b.sexe != null && b.sexe != sexe) continue;
    if ((b.ageMinMois != null || b.ageMaxMois != null) && (age == null || (b.ageMinMois != null && age < b.ageMinMois!) || (b.ageMaxMois != null && age > b.ageMaxMois!))) continue;
    if (b.contexte == 'ajeun' && aJeun != true) continue;
    if (b.contexte == 'aleatoire' && aJeun == true) continue;
    if (!((b.min != null && v < b.min!) || (b.max != null && v > b.max!))) continue;
    if (b.contexte == 'aleatoire' && aJeun == null) parAleatoireSansContexte = true;
    if (niveau[b.cle] != patNiveauCritique) niveau[b.cle] = b.niveau;
  }
  return [
    for (final e in patBornesVitalesCles.entries)
      if (niveau[e.key] case final n?)
        (
          cle: e.key,
          libelle: e.key == 'glycemie' && parAleatoireSansContexte && n != patNiveauCritique ? '${e.value} (à jeun non précisé : seuil de la mesure aléatoire)' : e.value,
          niveau: n,
        )
  ];
}

/// Toutes les anomalies d'un relevé : la règle existante, puis les bornes réglées ; un niveau CRITIQUE est dit « (critique) ».
/// Une constante levée par les deux (règle existante et réglage, ex. la température) n'est dite qu'une fois, au niveau le plus grave.
List<String> patAnomaliesReleve(FichePat r, Object? reglageBornes, {FichePat? patient, DateTime? jour}) {
  String dit(({String cle, String libelle, String niveau}) a) => a.niveau == patNiveauCritique ? '${a.libelle} (critique)' : a.libelle;
  final vitales = patAnomaliesVitales(r, reglageBornes, patient: patient, jour: jour);
  final parLibelle = {for (final a in vitales) a.libelle: a};
  final anormales = patAnormale(r);
  // La règle existante d'abord (à sa place, au niveau le plus grave), puis les autres bornes réglées.
  return [
    for (final a in anormales) parLibelle[a] == null ? a : dit(parLibelle[a]!),
    for (final a in vitales) if (!anormales.contains(a.libelle)) dit(a),
  ];
}

/// Un relevé porte-t-il une anomalie CRITIQUE (ton « danger » du kit) ?
bool patAnomalieCritique(List<String> anomalies) => anomalies.any((a) => a.endsWith('(critique)'));
