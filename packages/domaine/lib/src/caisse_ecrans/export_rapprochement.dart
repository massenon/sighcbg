/// L'EXPORT CSV D'ÉCRITURES, GÉNÉRIQUE ET PARAMÉTRABLE, et LE RAPPROCHEMENT DES PAIEMENTS (manques relevés le 06/12/2026).
///
/// L'export ne prétend à AUCUN format d'éditeur : les colonnes, leur ordre, leurs intitulés, le séparateur, le format de date et le séparateur décimal se
/// CHOISISSENT. Le « format Sage Saari » reste À VALIDER PAR LE COMPTABLE : c'est lui qui dit l'ordre des colonnes que son logiciel attend.
///
/// Le rapprochement confronte un relevé (opérateur Mobile Money ou banque du TPE), importé en CSV avec des colonnes CHOISIES par l'utilisateur, aux versements
/// du journal, par RÉFÉRENCE, MONTANT et DATE ; il nomme les anomalies DANS LES DEUX SENS (ligne du relevé sans versement, versement sans ligne du relevé) et
/// n'écrit rien. Le bloc ESPÈCES confronte le billetage des clôtures aux bordereaux de versement (remises en banque, versements au coffre).
library;

import '../caisse/session_caisse.dart';
import '../caisse/versements.dart';
import '../format/js.dart' show nombreOuZero;
import 'operations_caisse.dart' show operationsLibres;

bool _vide(Object? v) => v == null || '$v'.trim().isEmpty || '$v' == 'null';
String _t(Object? v) => _vide(v) ? '' : '$v'.trim();
double _n(Object? v) => nombreOuZero(v);
String _jour(Object? v) {
  final s = _t(v);
  return s.length > 10 ? s.substring(0, 10) : s;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// EXPORT CSV D'ÉCRITURES
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les champs d'une ligne d'écriture qu'une colonne peut porter : (code, intitulé proposé).
const List<(String, String)> champsExportEcritures = [
  ('journal', 'Journal'),
  ('date', 'Date'),
  ('numero', 'N° de pièce'),
  ('compte', 'Compte'),
  ('tiers', 'Tiers'),
  ('libelle', 'Libellé'),
  ('debit', 'Débit'),
  ('credit', 'Crédit'),
  ('montant', 'Montant'),
  ('sens', 'Sens (D/C)'),
  ('statut', 'Statut'),
];

/// Les formats de date qu'un export sait écrire : (code, exemple). Un vocabulaire de l'export, pas une valeur de clinique.
const List<(String, String)> formatsDateExportEcritures = [
  ('JJ/MM/AAAA', '31/12/2026'),
  ('AAAA-MM-JJ', '2026-12-31'),
  ('JJMMAA', '311226'),
];

/// La mention que tout export d'écritures porte tant que le comptable n'a pas arrêté le modèle.
const String mentionFormatSageSaari = 'Format Sage Saari à valider par le comptable';

/// Le modèle d'un export : colonnes (champ, intitulé) dans l'ordre, séparateur, format de date (`AAAA-MM-JJ`, `JJ/MM/AAAA`, `JJMMAA`), séparateur décimal, en-tête.
class ModeleExportEcritures {
  const ModeleExportEcritures({required this.colonnes, this.separateur = ';', this.formatDate = 'JJ/MM/AAAA', this.decimale = ',', this.entete = true});
  final List<(String, String)> colonnes;
  final String separateur, formatDate, decimale;
  final bool entete;

  /// Le modèle proposé : toutes les colonnes débit / crédit, point-virgule, date française. Une PROPOSITION, pas le format d'un logiciel.
  static const ModeleExportEcritures generique = ModeleExportEcritures(colonnes: [
    ('journal', 'Journal'),
    ('date', 'Date'),
    ('numero', 'N° de pièce'),
    ('compte', 'Compte'),
    ('libelle', 'Libellé'),
    ('debit', 'Débit'),
    ('credit', 'Crédit'),
  ]);

  /// Lit la liste « champ, champ… » saisie par l'utilisateur ; un champ inconnu est rendu dans [inconnus] (rien n'est deviné).
  static ({List<(String, String)> colonnes, List<String> inconnus}) lireColonnes(String texte) {
    final cols = <(String, String)>[];
    final inconnus = <String>[];
    for (final brut in texte.split(RegExp(r'[,;\n]'))) {
      final c = brut.trim().toLowerCase();
      if (c.isEmpty) continue;
      final def = champsExportEcritures.where((x) => x.$1 == c).firstOrNull;
      if (def == null) {
        inconnus.add(brut.trim());
      } else {
        cols.add(def);
      }
    }
    return (colonnes: cols, inconnus: inconnus);
  }
}

String _dateExport(Object? v, String format) {
  final j = _jour(v);
  if (j.length != 10) return j;
  final a = j.substring(0, 4), m = j.substring(5, 7), d = j.substring(8, 10);
  return switch (format) { 'AAAA-MM-JJ' => j, 'JJMMAA' => '$d$m${a.substring(2)}', _ => '$d/$m/$a' };
}

String _nombreExport(num v, String decimale) {
  final s = v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(2);
  return decimale == '.' ? s : s.replaceAll('.', decimale);
}

String _cellule(String v, String sep) => v.contains(sep) || v.contains('"') || v.contains('\n') ? '"${v.replaceAll('"', '""')}"' : v;

/// EXPORTE des lignes d'écriture (`journal`, `date`, `numero`, `compte`, `libelle`, `debit`, `credit`…) selon [modele]. Rend le CSV (lignes séparées par CRLF),
/// le total des débits et des crédits, et dit si l'ensemble est équilibré (RG-10) : un export déséquilibré se voit avant d'être remis au comptable.
({String csv, num debit, num credit, bool equilibre, int lignes}) exporterEcrituresCsv(Iterable<Map<String, Object?>> ecritures, ModeleExportEcritures modele) {
  final b = StringBuffer();
  if (modele.entete) b.write('${[for (final c in modele.colonnes) _cellule(c.$2, modele.separateur)].join(modele.separateur)}\r\n');
  num debit = 0, credit = 0;
  var k = 0;
  for (final e in ecritures) {
    if (e['statut'] == 'archive') continue;
    final d = _n(e['debit']), c = _n(e['credit']);
    debit += d;
    credit += c;
    k++;
    b.write('${[
      for (final col in modele.colonnes)
        _cellule(
            switch (col.$1) {
              'date' => _dateExport(e['date'], modele.formatDate),
              'debit' => _nombreExport(d, modele.decimale),
              'credit' => _nombreExport(c, modele.decimale),
              'montant' => _nombreExport(d > 0 ? d : c, modele.decimale),
              'sens' => d > 0 ? 'D' : 'C',
              'numero' => _t(e['pieceNumero']).isNotEmpty ? _t(e['pieceNumero']) : _t(e['numero']),
              _ => _t(e[col.$1]),
            },
            modele.separateur)
    ].join(modele.separateur)}\r\n');
  }
  return (csv: '$b', debit: debit, credit: credit, equilibre: (debit - credit).abs() < 0.005, lignes: k);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// RAPPROCHEMENT DES PAIEMENTS
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Une ligne du relevé importé.
class LigneRelevePaiement {
  const LigneRelevePaiement({required this.numeroLigne, required this.reference, required this.montant, required this.date, this.illisible = ''});
  final int numeroLigne;
  final String reference, date;
  final num montant;

  /// Pourquoi la ligne n'a pas pu être lue (vide : lue).
  final String illisible;
}

/// Découpe une ligne CSV (guillemets doublés compris).
List<String> decouperLigneCsv(String ligne, String sep) {
  final out = <String>[];
  final b = StringBuffer();
  var dans = false;
  for (var i = 0; i < ligne.length; i++) {
    final ch = ligne[i];
    if (dans) {
      if (ch == '"' && i + 1 < ligne.length && ligne[i + 1] == '"') {
        b.write('"');
        i++;
      } else if (ch == '"') {
        dans = false;
      } else {
        b.write(ch);
      }
    } else if (ch == '"') {
      dans = true;
    } else if (ligne.startsWith(sep, i)) {
      out.add('$b');
      b.clear();
      i += sep.length - 1;
    } else {
      b.write(ch);
    }
  }
  out.add('$b');
  return [for (final x in out) x.trim()];
}

/// La première ligne d'un relevé, découpée : les intitulés que l'utilisateur voit pour CHOISIR ses colonnes.
List<String> entetesReleveCsv(String texte, {String separateur = ';'}) {
  for (final l in texte.split(RegExp(r'\r?\n'))) {
    if (l.trim().isNotEmpty) return decouperLigneCsv(l, separateur);
  }
  return const [];
}

String _dateReleve(String v) {
  final s = v.trim();
  final iso = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(s);
  if (iso != null) return '${iso.group(1)}-${iso.group(2)}-${iso.group(3)}';
  final fr = RegExp(r'^(\d{1,2})[/.\-](\d{1,2})[/.\-](\d{4})').firstMatch(s);
  if (fr != null) return '${fr.group(3)}-${fr.group(2)!.padLeft(2, '0')}-${fr.group(1)!.padLeft(2, '0')}';
  return '';
}

/// LIT un relevé CSV : [colReference], [colMontant], [colDate] sont les RANGS (à partir de 1) des colonnes choisies par l'utilisateur ; [colDate] à 0 : le
/// relevé n'a pas de date (le croisement se fait alors par référence et montant). [entete] : la première ligne porte les intitulés et n'est pas lue.
List<LigneRelevePaiement> lireReleveCsv(String texte, {String separateur = ';', required int colReference, required int colMontant, int colDate = 0, bool entete = true}) {
  final out = <LigneRelevePaiement>[];
  var k = 0;
  var premiere = true;
  for (final brut in texte.split(RegExp(r'\r?\n'))) {
    k++;
    if (brut.trim().isEmpty) continue;
    if (premiere && entete) {
      premiere = false;
      continue;
    }
    premiere = false;
    final c = decouperLigneCsv(brut, separateur);
    String cel(int rang) => rang >= 1 && rang <= c.length ? c[rang - 1] : '';
    final ref = cel(colReference);
    final brutMontant = cel(colMontant).replaceAll(RegExp(r'[^0-9,.\-]'), '');
    // « 5 000,00 » comme « 5000.00 » : la dernière virgule ou le dernier point suivi d'un ou deux chiffres est la décimale ; les autres sont des milliers.
    final dec = RegExp(r'[,.](\d{1,2})$').firstMatch(brutMontant);
    final entier = (dec == null ? brutMontant : brutMontant.substring(0, dec.start)).replaceAll(RegExp(r'[,.]'), '');
    final m = num.tryParse(dec == null ? entier : '$entier.${dec.group(1)}');
    final date = colDate > 0 ? _dateReleve(cel(colDate)) : '';
    final pb = ref.isEmpty
        ? 'référence vide'
        : (m == null ? 'montant illisible « ${cel(colMontant)} »' : (colDate > 0 && date.isEmpty ? 'date illisible « ${cel(colDate)} »' : ''));
    out.add(LigneRelevePaiement(numeroLigne: k, reference: ref, montant: m ?? 0, date: date, illisible: pb));
  }
  return out;
}

const String anomalieLigneIllisible = 'LIGNE_ILLISIBLE';
const String anomalieReferenceInconnue = 'RELEVE_SANS_VERSEMENT';
const String anomalieMontantDifferent = 'MONTANT_DIFFERENT';
const String anomalieDateDifferente = 'DATE_DIFFERENTE';
const String anomalieDoublonReleve = 'DOUBLON_DANS_LE_RELEVE';
const String anomalieVersementAbsent = 'VERSEMENT_SANS_RELEVE';

/// Une anomalie du rapprochement : son code, ce qu'elle dit, ce qu'il faut faire ; la ligne du relevé ou le versement concerné.
class AnomalieRapprochement {
  const AnomalieRapprochement({required this.code, required this.motif, required this.geste, this.ligne, this.versement});
  final String code, motif, geste;
  final LigneRelevePaiement? ligne;
  final Map<String, Object?>? versement;
}

class ResultatRapprochementPaiements {
  const ResultatRapprochementPaiements({required this.concordants, required this.anomaliesReleve, required this.anomaliesJournal, required this.totalReleve, required this.totalJournal});

  /// Les couples (ligne du relevé, versement) dont la référence, le montant et la date concordent.
  final List<({LigneRelevePaiement ligne, Map<String, Object?> versement})> concordants;

  /// Ce que le relevé porte et que le journal ne confirme pas.
  final List<AnomalieRapprochement> anomaliesReleve;

  /// Ce que le journal porte et que le relevé ne confirme pas.
  final List<AnomalieRapprochement> anomaliesJournal;
  final num totalReleve, totalJournal;
  num get ecart => totalReleve - totalJournal;
  bool get juste => anomaliesReleve.isEmpty && anomaliesJournal.isEmpty;
}

/// Les versements EN VIGUEUR d'un type (ou de tous les types hors espèces et crédit patient quand [type] est vide) sur la période [du]..[au] (bornes incluses,
/// vides = sans borne) : ce que le relevé doit confirmer.
List<Map<String, Object?>> versementsARapprocherPaiements(Iterable<Map<String, Object?>> versements, {required Iterable<Map<String, Object?>> typesFiches, String type = '', String modalite = '', String du = '', String au = ''}) {
  final especes = codesTypesEspeces(typesFiches);
  final annules = {for (final v in versements) if (v['sens'] == sensContrepassation && v['statut'] != 'archive') '${v['annule']}'};
  return [
    for (final v in versements)
      if (v['statut'] != 'archive' &&
          v['sens'] != sensContrepassation &&
          !annules.contains('${v['id']}') &&
          (type.isEmpty ? (!especes.contains('${v['type']}') && '${v['type']}' != codeTypeCreditPatient) : '${v['type']}' == type) &&
          // L'OPÉRATEUR (MTN, Moov, Celtiis… : la modalité du versement) quand le relevé est celui d'un seul opérateur.
          (modalite.isEmpty || _t(v['modaliteLibelle']) == modalite) &&
          (du.isEmpty || _jour(v['date']).compareTo(du) >= 0) &&
          (au.isEmpty || _jour(v['date']).compareTo(au) <= 0))
        v
  ];
}

/// CROISE le relevé et les versements : par référence (sans casse ni espaces), puis montant, puis date quand le relevé en porte une ([toleranceJours] : l'écart
/// de jours admis entre la date du relevé et celle du versement, 0 par défaut — l'opérateur peut dater au lendemain, la clinique le règle). N'écrit rien.
ResultatRapprochementPaiements rapprocherPaiements({required List<LigneRelevePaiement> releve, required List<Map<String, Object?>> versements, int toleranceJours = 0}) {
  String cle(String r) => r.replaceAll(RegExp(r'\s'), '').toLowerCase();
  final parRef = <String, List<Map<String, Object?>>>{};
  for (final v in versements) {
    final r = cle(_t(v['reference']));
    if (r.isNotEmpty) (parRef[r] ??= []).add(v);
  }
  final pris = <Object?>{};
  final vus = <String>{};
  final concordants = <({LigneRelevePaiement ligne, Map<String, Object?> versement})>[];
  final aReleve = <AnomalieRapprochement>[];
  num totalReleve = 0;
  for (final l in releve) {
    if (l.illisible.isNotEmpty) {
      aReleve.add(AnomalieRapprochement(code: anomalieLigneIllisible, motif: 'Ligne ${l.numeroLigne} du relevé : ${l.illisible}.', geste: 'Vérifier les colonnes choisies, ou corriger la ligne.', ligne: l));
      continue;
    }
    totalReleve += l.montant;
    final k = cle(l.reference);
    if (!vus.add(k)) {
      aReleve.add(AnomalieRapprochement(code: anomalieDoublonReleve, motif: 'Ligne ${l.numeroLigne} : la référence « ${l.reference} » figure deux fois dans le relevé.', geste: 'Vérifier le relevé auprès de l’opérateur ou de la banque.', ligne: l));
      continue;
    }
    final candidats = [for (final v in parRef[k] ?? const <Map<String, Object?>>[]) if (!pris.contains(v['id'])) v];
    if (candidats.isEmpty) {
      aReleve.add(AnomalieRapprochement(
          code: anomalieReferenceInconnue,
          motif: 'Ligne ${l.numeroLigne} : la référence « ${l.reference} » (${l.montant.round()}) n’est portée par aucun versement de la période.',
          geste: 'Chercher l’encaissement non saisi, ou une référence mal recopiée.',
          ligne: l));
      continue;
    }
    final v = candidats.firstWhere((x) => _n(x['montant']) == l.montant, orElse: () => candidats.first);
    pris.add(v['id']);
    if (_n(v['montant']) != l.montant) {
      aReleve.add(AnomalieRapprochement(
          code: anomalieMontantDifferent,
          motif: 'Ligne ${l.numeroLigne} : « ${l.reference} » vaut ${l.montant.round()} au relevé et ${_n(v['montant']).round()} au versement ${_t(v['numero'])}.',
          geste: 'Contre-passer le versement et le ressaisir au bon montant, ou réclamer auprès de l’opérateur.',
          ligne: l,
          versement: v));
      continue;
    }
    if (l.date.isNotEmpty) {
      final a = DateTime.tryParse(l.date), b = DateTime.tryParse(_jour(v['date']));
      if (a == null || b == null || a.difference(b).inDays.abs() > toleranceJours) {
        aReleve.add(AnomalieRapprochement(
            code: anomalieDateDifferente,
            motif: 'Ligne ${l.numeroLigne} : « ${l.reference} » est datée du ${l.date} au relevé et du ${_jour(v['date'])} au versement ${_t(v['numero'])}.',
            geste: 'Vérifier la date de l’opération ; élargir la tolérance de date si l’opérateur date au lendemain.',
            ligne: l,
            versement: v));
        continue;
      }
    }
    concordants.add((ligne: l, versement: v));
  }
  final aJournal = [
    for (final v in versements)
      if (!pris.contains(v['id']))
        AnomalieRapprochement(
            code: anomalieVersementAbsent,
            motif: 'Le versement ${_t(v['numero'])} (${_t(v['reference']).isEmpty ? 'sans référence' : 'réf. ${_t(v['reference'])}'}, ${_n(v['montant']).round()}) n’est pas au relevé.',
            geste: 'Vérifier que l’argent est bien arrivé : transaction échouée, autre période, ou référence mal saisie.',
            versement: v)
  ];
  return ResultatRapprochementPaiements(
      concordants: concordants, anomaliesReleve: aReleve, anomaliesJournal: aJournal, totalReleve: totalReleve, totalJournal: versements.fold<num>(0, (a, v) => a + _n(v['montant'])));
}

/// LE BLOC ESPÈCES : les espèces COMPTÉES aux clôtures de la période (billetage de clôture, `montantReel`) et les fonds d'OUVERTURE, face aux BORDEREAUX de
/// versement (opérations libres « remise en banque » et « versement au coffre », déjà sorties du tiroir avant la clôture).
///  - espèces générées par la période = compté + bordereaux − ouvertures ;
///  - reste à verser = espèces générées − bordereaux (ce que les tiroirs gardent au-delà de leur fond d'ouverture) : 0 quand tout a été versé.
/// Tout est lu, rien n'est supposé : une session encore ouverte n'a pas de compté (elle est comptée à part, l'état le dit).
({num compte, num ouvertures, num bordereaux, num generees, num resteAVerser, int sessionsCloses, int sessionsOuvertes}) rapprochementEspeces({
  required Iterable<Map<String, Object?>> sessions,
  required Iterable<Map<String, Object?>> mouvements,
  String du = '',
  String au = '',
}) {
  bool dans(Object? d) => (du.isEmpty || _jour(d).compareTo(du) >= 0) && (au.isEmpty || _jour(d).compareTo(au) <= 0);
  num compte = 0, ouvertures = 0, bordereaux = 0;
  var closes = 0, ouvertes = 0;
  for (final s in sessions) {
    if (s['statut'] == 'archive' || !dans(s['date'] ?? s['ouvreLe'])) continue;
    if (s['statut'] == statutSessionOuverte) {
      ouvertes++;
    } else {
      closes++;
      ouvertures += _n(s['montantOuverture']);
      compte += _n(s['montantReel']);
    }
  }
  for (final x in operationsLibres(mouvements)) {
    if (!dans(x['date'])) continue;
    if (x['categorie'] == 'remise_banque' || x['categorie'] == 'versement_coffre') bordereaux += _n(x['montant']);
  }
  final generees = compte + bordereaux - ouvertures;
  return (compte: compte, ouvertures: ouvertures, bordereaux: bordereaux, generees: generees, resteAVerser: generees - bordereaux, sessionsCloses: closes, sessionsOuvertes: ouvertes);
}
