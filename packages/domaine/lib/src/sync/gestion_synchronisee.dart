// AN (Direction, 23/11/2026) : IDENTITÉ COMMUNE PAR LE CONTENU des BUDGETS, des IMMOBILISATIONS (biens) et des COUVERTURES D'ASSURANCE, et NUMÉROS attribués par la MÈRE.
//
// Deux postes qui écrivent la même chose (le même budget saisi sur les deux, le même fichier importé deux fois, mère coupée) ne font qu'UNE fiche partout : l'identité de synchronisation est tirée
// du contenu, jamais de l'étiquette du poste. La clé est celle que le domaine tient déjà pour unique (le jeu d'import refuse un second budget de ce trio, un « bien identique », une seconde
// couverture à la même date d'effet) :
//  - budget : exercice, centre de coûts, nature (le montant et le numéro n'y entrent pas) ;
//  - bien : désignation, jour d'acquisition, valeur d'acquisition ;
//  - couverture : l'assuré (son identité de synchronisation, pas son identifiant local) et la date d'effet.
// Deux postes qui proposent des MONTANTS différents pour le même budget : la première valeur arrivée à la mère est gardée, la seconde devient un CONFLIT NOMMÉ (champ, valeur gardée, valeur refusée),
// jamais un écrasement : c'est la fusion champ à champ de la mère (`modifier` sans version vue).
//
// Les numéros affichés (`BG-AAAA-NNN`, `IM-NNN`) n'entrent pas dans l'identité : un fileul attribue une référence PROVISOIRE (`BG-AAAA-P<poste>-nnn`, `IM-P<poste>-nnn`), la mère donne le rang
// DÉFINITIF à la création (unique par construction) et garde la référence provisoire sur la fiche (`referenceProvisoire`) : les références que d'autres fiches portent vers elle (l'action d'un plan de
// travail lie son budget par sa référence) sont TRADUITES au passage du pont (`gestionTraductionsBudget`).
library;

import '../numerotation/numerotation.dart';

/// Les collections de ce lot et la série de numérotation de leur référence (`null` : aucune référence affichée, la couverture est une version datée).
const Map<String, String?> gestionSeriesReference = {
  'budgets': 'compta.budgets',
  'immobilisations': 'compta.immobilisations',
  'couverturesAssurance': null,
};

/// Les trois collections dont l'identité se tire du contenu.
Set<String> get collectionsIdentiteContenu => gestionSeriesReference.keys.toSet();

String _norme(Object? v) => '${v ?? ''}'.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

String _jour(Object? v) {
  final s = '${v ?? ''}';
  return s.length >= 10 ? s.substring(0, 10) : s;
}

/// Une empreinte courte (16 chiffres hexadécimaux, deux condensés FNV de 32 bits) : ce n'est pas un secret, c'est une clé d'identité.
String empreinteContenu(List<Object?> parts) {
  final s = parts.map(_norme).join('|');
  var h1 = 0x811c9dc5, h2 = 0x01000193 ^ 0x5bd1e995;
  for (final u in s.codeUnits) {
    h1 = ((h1 ^ u) * 0x01000193) & 0xFFFFFFFF;
    h2 = ((h2 ^ u) * 0x85ebca6b) & 0xFFFFFFFF;
    h2 = (h2 ^ (h2 >> 13)) & 0xFFFFFFFF;
  }
  String x(int v) => v.toRadixString(16).padLeft(8, '0').toUpperCase();
  return '${x(h1)}${x(h2)}';
}

/// L'identité de synchronisation COMMUNE d'une fiche de [collection] créée sur un poste, tirée de son contenu ; `null` si la collection n'est pas de ce lot ou si la clé manque (la fiche garde alors
/// l'identité propre à son poste, jamais une identité inventée). [patientSync] : l'identité de synchronisation de l'assuré (son identifiant local n'est pas le même sur tous les postes pour un
/// dossier créé chez un fileul) ; à défaut, `patientId`.
String? identiteSyncGestion(String collection, Map<String, Object?> f, {String? patientSync}) {
  switch (collection) {
    case 'budgets':
      if ('${f['exercice'] ?? ''}'.isEmpty || '${f['centreCout'] ?? ''}'.isEmpty || '${f['nature'] ?? ''}'.isEmpty) return null;
      return 'BUD${f['exercice']}.${empreinteContenu([f['centreCout'], f['nature']])}';
    case 'immobilisations':
      if ('${f['designation'] ?? ''}'.isEmpty || '${f['dateAcquisition'] ?? ''}'.isEmpty) return null;
      return 'IMM.${empreinteContenu([f['designation'], _jour(f['dateAcquisition']), f['valeurAcquisition']])}';
    case 'couverturesAssurance':
      final p = (patientSync == null || patientSync.isEmpty) ? '${f['patientId'] ?? ''}' : patientSync;
      if (p.isEmpty) return null;
      return 'COU.${empreinteContenu([p, _jour(f['debut'])])}';
  }
  return null;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Les références : provisoire sur le fileul, définitive donnée par la mère
// ---------------------------------------------------------------------------------------------------------------------------------------------

final RegExp _reProvisoire = RegExp(r'^[A-Z]+-(?:(\d{4})-)?P[A-Z0-9]+-\d{3,}$');

/// Une référence PROVISOIRE de budget ou de bien (`BG-2026-PF1-001`, `IM-PF1-001`) : une lettre à la place du rang, jamais confondue avec `BG-2026-001`.
bool gestionReferenceProvisoire(Object? reference) => _reProvisoire.hasMatch('${reference ?? ''}');

/// L'année d'une référence provisoire de budget (celle de l'EXERCICE) ; `null` pour un bien (série sans année) ou une référence qui n'est pas provisoire.
int? gestionAnneeProvisoire(Object? reference) {
  final m = _reProvisoire.firstMatch('${reference ?? ''}');
  final a = m?.group(1);
  return a == null ? null : int.parse(a);
}

String _cle(String poste) {
  final c = poste.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
  return c.isEmpty ? 'X' : c;
}

/// La référence PROVISOIRE d'une fiche créée sur le fileul [poste] pour la série [serie] : `BG-<exercice>-P<poste>-nnn` / `IM-P<poste>-nnn`, le rang suivant les provisoires de CE poste déjà écrites.
/// [annee] : l'exercice d'un budget (la série repart à 1 chaque exercice) ; [date] : la date de la pièce pour la version de la série.
String gestionReferenceProvisoirePoste(String serie, {Object? date, int? annee, required String poste, required Iterable<Map<String, Object?>> fiches}) {
  final k = _cle(poste);
  final s = Numerotation.serie(serie, date: date);
  final an = annee ?? anneeDePiece(date) ?? DateTime.now().year;
  final tete = s.formater(an: an, rang: 'P$k-');
  final re = RegExp('^${RegExp.escape(tete)}(\\d+)\$');
  var max = 0;
  for (final f in fiches) {
    final m = re.firstMatch('${f['reference'] ?? ''}');
    if (m != null) {
      final n = int.parse(m.group(1)!);
      if (n > max) max = n;
    }
  }
  return s.formater(an: an, rang: 'P$k-${(max + 1).toString().padLeft(3, '0')}');
}

/// La prochaine référence d'une fiche créée à un poste : [poste] donné (fileul), la provisoire ; sinon le numéro suivant de la série (poste autonome et mère : ils tiennent le rang définitif).
String gestionReferenceSuivante(String serie, {Object? date, int? annee, String? poste, required Iterable<Map<String, Object?>> fiches}) =>
    poste == null ? numeroSuivant(serie, date: date, annee: annee, existants: fiches) : gestionReferenceProvisoirePoste(serie, date: date, annee: annee, poste: poste, fiches: fiches);

/// LA MÈRE : le rang minimal d'une fiche de la série [serie] (exercice [annee]) : le plus grand rang DÉFINITIF déjà écrit, plus un. Les provisoires ne comptent pas : unique par construction.
int gestionRangMinimalDefinitif(String serie, {Object? date, int? annee, required Iterable<Object?> references}) =>
    rangMaximal(serie, date: date, annee: annee, existants: [
      for (final r in references)
        if (!gestionReferenceProvisoire(r)) r
    ]) +
    1;

/// La référence DÉFINITIVE de rang [rang] pour la série [serie].
String gestionReferenceDefinitive(String serie, {Object? date, int? annee, required int rang}) => numeroFormate(serie, date: date, annee: annee, rang: rang);

/// LA MÈRE : si [champs] (une création de [collection]) porte une référence PROVISOIRE, rend la référence définitive à écrire à sa place ; `null` sinon (référence déjà définitive : elle ne se réécrit jamais).
/// [references] : toutes les références déjà écrites pour la collection.
String? gestionReferenceDefinitiveDe(String collection, Map<String, Object?> champs, Iterable<Object?> references) {
  final serie = gestionSeriesReference[collection];
  if (serie == null || !gestionReferenceProvisoire(champs['reference'])) return null;
  final an = gestionAnneeProvisoire(champs['reference']);
  final rang = gestionRangMinimalDefinitif(serie, annee: an, date: an == null ? null : '$an', references: references);
  return gestionReferenceDefinitive(serie, annee: an, date: an == null ? null : '$an', rang: rang);
}

/// LA TRADUCTION AU PASSAGE DU PONT : une fiche qui désigne un budget par sa référence PROVISOIRE (l'action d'un plan de travail, `budgetReference`) désigne désormais sa référence DÉFINITIVE, une fois que
/// la mère a numéroté le budget (`referenceProvisoire` posée sur la fiche du budget). Rend, pour chaque action à corriger, son identifiant et la référence à écrire.
List<({Object? id, String reference})> gestionTraductionsBudget(Iterable<Map<String, Object?>> budgets, Iterable<Map<String, Object?>> actions) {
  final table = <String, String>{
    for (final b in budgets)
      if ('${b['referenceProvisoire'] ?? ''}'.isNotEmpty && '${b['reference'] ?? ''}'.isNotEmpty && !gestionReferenceProvisoire(b['reference'])) '${b['referenceProvisoire']}': '${b['reference']}'
  };
  return [
    for (final a in actions)
      if (table.containsKey('${a['budgetReference'] ?? ''}'.trim())) (id: a['id'], reference: table['${a['budgetReference']}'.trim()]!)
  ];
}
