/// M2 — DIAGNOSTIC CIM-10 ET MORBIDITÉ VENTILÉE (Direction, 06/12/2026, écrans « Fiche de consultation » et « Pathologies & morbidité »).
///
/// AUCUNE nomenclature n'est écrite ici : le référentiel des pathologies (`pathologies` : code, libellé, chapitre, déclaration obligatoire) se REMPLIT par
/// l'import d'un fichier (CSV ou classeur) que la clinique fournit ([csLireReferentielPathologies]) ; en attendant, le médecin SAISIT le code et le libellé du
/// diagnostic (`diagnosticCode`, `diagnosticLibelle`), qui comptent comme une pathologie « hors référentiel ». La morbidité se ventile par tranche d'âge (réglage daté
/// `consultation.tranchesAgeMorbidite`) et par sexe, pour un mois donné (rapport mensuel). Fonctions PURES.
library;

import '../format/recherche.dart' show normaliser;
import '../labo/res_saisie.dart' show agePatient;
import 'cs_referentiels.dart';

const cleTranchesAgeMorbidite = 'consultation.tranchesAgeMorbidite';

/// Les âges de début de tranche lus du réglage (« 1; 5; 15; 50 ») ; illisible, non croissant ou vide : la valeur d'attente.
List<int> csTranchesAgeMorbidite(Object? reglage) {
  const attente = [1, 5, 15, 50];
  final l = <int>[];
  for (final x in '${reglage ?? ''}'.split(';')) {
    if (x.trim().isEmpty) continue;
    final n = int.tryParse(x.trim());
    if (n == null || n < 1 || n > 150 || (l.isNotEmpty && n <= l.last)) return attente;
    l.add(n);
  }
  return l.isEmpty ? attente : l;
}

/// Les libellés des tranches : « < 1 an », « 1-4 ans », …, « ≥ 50 ans ».
List<String> csLibellesTranches(List<int> debuts) => [
      '< ${debuts.first} an${debuts.first > 1 ? 's' : ''}',
      for (var i = 0; i + 1 < debuts.length; i++) '${debuts[i]}-${debuts[i + 1] - 1} ans',
      '≥ ${debuts.last} ans',
    ];

/// L'indice de la tranche d'un âge (`null` : âge inconnu).
int? csTrancheDe(int? age, List<int> debuts) {
  if (age == null || age < 0) return null;
  var i = 0;
  while (i < debuts.length && age >= debuts[i]) {
    i++;
  }
  return i;
}

/// Le code et le libellé de la pathologie PRINCIPALE d'une consultation : le premier code du référentiel, sinon le diagnostic saisi (code CIM-10 libre).
({String code, String libelle, bool horsReferentiel})? csPathologiePrincipale(FicheCs consultation, Iterable<FicheCs> referentiel) {
  final codes = [for (final x in (consultation['pathologies'] as List? ?? const [])) '$x'];
  final libre = '${consultation['diagnosticCode'] ?? ''}'.trim();
  final code = codes.isNotEmpty ? codes.first : libre;
  if (code.isEmpty) return null;
  final ref = referentiel.where((p) => '${p['code']}' == code).firstOrNull;
  final libelle = ref != null ? '${ref['libelle']}' : '${consultation['diagnosticLibelle'] ?? consultation['diagnostic'] ?? code}'.trim();
  return (code: code, libelle: libelle, horsReferentiel: ref == null);
}

/// Une ligne de la morbidité ventilée : la pathologie, le total, et par tranche le nombre de cas masculins, féminins, de sexe non renseigné.
class LigneMorbidite {
  LigneMorbidite(this.code, this.libelle, {required this.notifiable, required this.horsReferentiel, required int tranches})
      : hommes = List.filled(tranches + 1, 0),
        femmes = List.filled(tranches + 1, 0),
        autres = List.filled(tranches + 1, 0);
  final String code;
  final String libelle;
  final bool notifiable;
  final bool horsReferentiel;

  /// Une case par tranche, la DERNIÈRE pour l'âge inconnu.
  final List<int> hommes;
  final List<int> femmes;
  final List<int> autres;
  int get total => [...hommes, ...femmes, ...autres].fold(0, (a, b) => a + b);
}

/// La morbidité du mois [mois] (« AAAA-MM » ; `null` : toutes les consultations), ventilée par tranche d'âge et sexe. L'âge est celui du patient À LA DATE
/// de la consultation. Les consultations archivées ou non terminées ne comptent pas (l'appelant passe les actives).
List<LigneMorbidite> csMorbiditeVentilee({
  required Iterable<FicheCs> consultations,
  required Iterable<FicheCs> referentiel,
  required Map<String, FicheCs> patientsParCode,
  required List<int> debuts,
  String? mois,
}) {
  final lignes = <String, LigneMorbidite>{};
  for (final c in consultations) {
    final date = '${c['date'] ?? ''}';
    if (mois != null && !date.startsWith(mois)) continue;
    final p = csPathologiePrincipale(c, referentiel);
    if (p == null) continue;
    final ref = referentiel.where((x) => '${x['code']}' == p.code).firstOrNull;
    final l = lignes.putIfAbsent(
        p.code, () => LigneMorbidite(p.code, p.libelle, notifiable: ref?['notifiable'] == true, horsReferentiel: p.horsReferentiel, tranches: debuts.length + 1));
    final patient = patientsParCode['${c['patientCode'] ?? ''}'];
    final quand = DateTime.tryParse(date);
    final age = patient == null || quand == null ? null : agePatient(patient, quand);
    final i = csTrancheDe(age, debuts) ?? debuts.length + 1;
    final sexe = patient?['sexe'];
    (sexe == 'M' ? l.hommes : sexe == 'F' ? l.femmes : l.autres)[i]++;
  }
  final out = lignes.values.toList()..sort((a, b) => b.total != a.total ? b.total.compareTo(a.total) : a.code.compareTo(b.code));
  return out;
}

/// Une pathologie lue d'un fichier d'import du référentiel, ou le refus nommé de sa ligne.
class LectureReferentiel {
  const LectureReferentiel(this.fiches, this.refus);
  final List<FicheCs> fiches;

  /// (numéro de ligne du fichier, motif) : la ligne n'est pas importée.
  final List<(int, String)> refus;
}

bool _oui(Object? v) => const {'oui', 'o', 'x', '1', 'vrai', 'true', 'yes', 'obligatoire'}.contains(normaliser('${v ?? ''}').trim());

/// Lit un fichier du référentiel des pathologies (CIM-10 ou nomenclature de la clinique) : la PREMIÈRE ligne nomme les colonnes « code » et « libellé »
/// (obligatoires), « chapitre » et « déclaration obligatoire » (facultatives). Un code déjà au référentiel, en double dans le fichier, ou une ligne sans code
/// ni libellé est refusé, et NOMMÉ. Le chapitre inconnu est rangé « autres ». Chaque fiche naît « à valider » (le Directeur Médical l'arrête).
LectureReferentiel csLireReferentielPathologies(List<List<Object?>> lignes, {Iterable<FicheCs> existants = const []}) {
  if (lignes.isEmpty) return const LectureReferentiel([], [(1, 'Fichier vide.')]);
  final entete = [for (final x in lignes.first) normaliser('${x ?? ''}').trim()];
  int col(bool Function(String) f) => entete.indexWhere(f);
  final iCode = col((t) => t == 'code' || t.startsWith('code'));
  final iLib = col((t) => t.startsWith('libelle') || t.startsWith('intitule') || t.startsWith('designation'));
  final iChap = col((t) => t.startsWith('chapitre'));
  final iDecl = col((t) => t.contains('declaration') || t.contains('notifiable'));
  if (iCode < 0 || iLib < 0) {
    return const LectureReferentiel([], [(1, 'La première ligne doit nommer les colonnes « code » et « libellé » (« chapitre » et « déclaration obligatoire » sont facultatives).')]);
  }
  final deja = {for (final e in existants) normaliser('${e['code'] ?? ''}').trim()};
  final vus = <String>{};
  final chapitres = csChapitresPathologie;
  String chapitreDe(Object? v) {
    final t = normaliser('${v ?? ''}').trim();
    if (t.isEmpty) return 'autres';
    final c = chapitres.where((x) => normaliser('${x['id']}') == t || normaliser('${x['label']}') == t).firstOrNull;
    return c == null ? 'autres' : '${c['id']}';
  }

  Object? cell(List<Object?> l, int i) => i >= 0 && i < l.length ? l[i] : null;
  final fiches = <FicheCs>[];
  final refus = <(int, String)>[];
  for (var n = 1; n < lignes.length; n++) {
    final l = lignes[n];
    final code = '${cell(l, iCode) ?? ''}'.trim();
    final lib = '${cell(l, iLib) ?? ''}'.trim();
    if (code.isEmpty && lib.isEmpty) continue;
    if (code.isEmpty || lib.isEmpty) {
      refus.add((n + 1, code.isEmpty ? 'Code manquant.' : 'Libellé manquant pour le code « $code ».'));
      continue;
    }
    final k = normaliser(code).trim();
    if (deja.contains(k)) {
      refus.add((n + 1, 'Le code « $code » est déjà au référentiel : il se modifie à l’écran.'));
      continue;
    }
    if (!vus.add(k)) {
      refus.add((n + 1, 'Le code « $code » figure deux fois dans le fichier.'));
      continue;
    }
    fiches.add({
      'code': code,
      'libelle': lib,
      'chapitre': chapitreDe(cell(l, iChap)),
      'notifiable': _oui(cell(l, iDecl)),
    });
  }
  return LectureReferentiel(fiches, refus);
}
