/// L'ÉTAT DE CAISSE PAR JOUR ET PAR MODALITÉ, et LE RAPPROCHEMENT MOBILE MONEY PAR RÉFÉRENCE (Direction de Baguidi, 23/11/2026, suite du règlement en plusieurs versements).
///
/// ÉTAT DE CAISSE ([etatCaisseParModalite]) : pour un jour ou une période, ce qui a été ENCAISSÉ par modalité — le type (espèces, TPE, Mobile Money…) et, pour le Mobile Money, l'OPÉRATEUR —,
/// le nombre de versements, les contre-passations déduites (une ligne de journal du même montant, de sens inverse), le total général qui est EXACTEMENT la somme des lignes, et les
/// versements « HORS JOUR » repérés : ce qu'une lecture par date ne rattache pas au jour de l'encaissement (voir [HorsJourCaisse]). Aucun type n'est écrit ici : types et modalités
/// viennent des versements eux-mêmes (libellés posés à l'écriture) et des paramètres.
///
/// RAPPROCHEMENT ([rapprocherMobileMoney]) : un versement Mobile Money est saisi à la main avec la référence que le client donne ; le COMPTABLE la confronte au relevé de l'opérateur
/// (référence ET montant). Une concordance passe le versement à « rapproché » : une ligne de JOURNAL `rapprochementsVersement` (famille B, ajout seul : date, auteur, rôle, référence
/// et montant du relevé), le versement lui-même n'étant jamais réécrit. Un écart se refuse en nommant (référence inconnue, montant différent, doublon) et n'écrit rien. Le geste est
/// réservé : `rapprocher_mobile_money`. Aucune API d'opérateur n'est lue : le relevé est saisi ou collé.
library;

import '../droits/gestes_reserves.dart' show DroitsGestes, gesteRapprocherMobileMoney;
import '../format/js.dart';
import 'versements.dart';

const String colRapprochementsVersement = 'rapprochementsVersement';

// Refus nommés du rapprochement.
const String codeRapprochementGesteReserve = 'RAPPROCHEMENT_GESTE_RESERVE';
const String codeRapprochementReferenceVide = 'RAPPROCHEMENT_REFERENCE_VIDE';
const String codeRapprochementMontantInvalide = 'RAPPROCHEMENT_MONTANT_INVALIDE';
const String codeRapprochementReferenceInconnue = 'RAPPROCHEMENT_REFERENCE_INCONNUE';
const String codeRapprochementMontantDifferent = 'RAPPROCHEMENT_MONTANT_DIFFERENT';
const String codeRapprochementDejaFait = 'RAPPROCHEMENT_DEJA_FAIT';
const String codeRapprochementDoublonVersements = 'RAPPROCHEMENT_DOUBLON_VERSEMENTS';
const String codeRapprochementDoublonReleve = 'RAPPROCHEMENT_DOUBLON_RELEVE';
const String codeRapprochementNonModifiable = 'RAPPROCHEMENT_NON_MODIFIABLE';

double _n(Object? v) => nombreOuZero(v);
String _jour(Object? v) {
  final t = '${v ?? ''}';
  return t.length >= 10 ? t.substring(0, 10) : t;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// L'ÉTAT DE CAISSE PAR MODALITÉ
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Une ligne de l'état : une modalité (type, et opérateur ou banque s'il y en a une).
class LigneEtatCaisse {
  const LigneEtatCaisse({required this.type, required this.modalite, required this.libelle, required this.nombre, required this.nombreContrepassations, required this.encaisse, required this.contrepasse});
  final String type;
  final String modalite;

  /// « Mobile Money — MTN », « Espèces ».
  final String libelle;

  /// Les versements reçus dans la période.
  final int nombre;

  /// Les contre-passations écrites dans la période.
  final int nombreContrepassations;
  final num encaisse;
  final num contrepasse;

  /// Ce qui reste : l'encaissé moins les contre-passations déduites.
  num get net => encaisse - contrepasse;
}

/// Un versement (ou une contre-passation) que l'état repère comme « hors jour ».
class HorsJourCaisse {
  const HorsJourCaisse({required this.numero, required this.sens, required this.montant, required this.libelle, required this.motif, required this.date, this.dateOrigine});
  final String numero;
  final String sens;
  final num montant;
  final String libelle;
  final String motif;
  final String date;

  /// La date du versement annulé, pour une contre-passation.
  final String? dateOrigine;
}

class EtatCaisse {
  const EtatCaisse({required this.debut, required this.fin, required this.lignes, required this.horsJour});
  final String debut, fin;
  final List<LigneEtatCaisse> lignes;
  final List<HorsJourCaisse> horsJour;

  num get totalEncaisse => lignes.fold<num>(0, (a, l) => a + l.encaisse);
  num get totalContrepasse => lignes.fold<num>(0, (a, l) => a + l.contrepasse);

  /// Le total général : EXACTEMENT la somme des lignes.
  num get totalNet => lignes.fold<num>(0, (a, l) => a + l.net);
  int get nombreVersements => lignes.fold<int>(0, (a, l) => a + l.nombre);
  int get nombreContrepassations => lignes.fold<int>(0, (a, l) => a + l.nombreContrepassations);
}

/// L'état de caisse du jour [debut] au jour [fin] inclus (dates ISO `AAAA-MM-JJ`, [fin] vide : le seul jour [debut]). Les lignes se lisent dans `versements` (le journal : les versements
/// ÉCRITS ; une facture d'avant les versements n'en porte pas et n'y figure pas). Une ligne archivée n'existe pas. Les libellés de type viennent des fiches [typesFiches] quand elles
/// existent, sinon de la ligne elle-même.
///
/// Contre-passations : déduites dans la modalité du versement annulé, AU JOUR où elles sont écrites (l'état d'une période est le journal de la période : un versement du lundi annulé le mardi
/// diminue la caisse du mardi). « Hors jour » : (1) une contre-passation de la période qui annule un versement d'UN AUTRE JOUR ; (2) un versement dont la date ne correspond pas au jour de
/// son horodatage (une saisie rétroactive).
EtatCaisse etatCaisseParModalite(
  Iterable<Map<String, Object?>> versements, {
  required String debut,
  String fin = '',
  Iterable<Map<String, Object?>> typesFiches = const [],
}) {
  final d = _jour(debut);
  final f = fin.trim().isEmpty ? d : _jour(fin);
  final actifs = [for (final v in versements) if (v['statut'] != 'archive') v];
  final parId = {for (final v in actifs) '${v['id']}': v};
  bool dans(Object? date) {
    final j = _jour(date);
    return j.compareTo(d) >= 0 && j.compareTo(f) <= 0;
  }

  final cles = <String>[];
  final acc = <String, ({String type, String modalite, String libelle, int n, int nc, num enc, num contre})>{};
  void ajouter(Map<String, Object?> v, {required bool contre}) {
    final type = '${v['type'] ?? ''}';
    final mod = '${v['modaliteLibelle'] ?? ''}';
    final cle = '$type|$mod';
    final libType = libelleDeType(typesFiches, type, repli: (c) => '${v['typeLibelle'] ?? c}');
    final lib = mod.isEmpty ? libType : '$libType — $mod';
    final a = acc[cle];
    if (a == null) cles.add(cle);
    final m = _n(v['montant']);
    acc[cle] = (
      type: type,
      modalite: mod,
      libelle: lib,
      n: (a?.n ?? 0) + (contre ? 0 : 1),
      nc: (a?.nc ?? 0) + (contre ? 1 : 0),
      enc: (a?.enc ?? 0) + (contre ? 0 : m),
      contre: (a?.contre ?? 0) + (contre ? m : 0),
    );
  }

  final hors = <HorsJourCaisse>[];
  for (final v in actifs) {
    if (!dans(v['date'])) continue;
    final contre = v['sens'] == sensContrepassation;
    ajouter(v, contre: contre);
    final lib = '${v['typeLibelle'] ?? v['type']}${v['modaliteLibelle'] == null ? '' : ' — ${v['modaliteLibelle']}'} · ${v['factureNumero'] ?? ''}';
    if (contre) {
      final origine = parId['${v['annule']}'];
      final jo = origine == null ? null : _jour(origine['date']);
      if (jo != null && !dans(jo)) {
        hors.add(HorsJourCaisse(
            numero: '${v['numero'] ?? v['id']}',
            sens: sensContrepassation,
            montant: _n(v['montant']),
            libelle: lib,
            motif: 'Contre-passation d’un versement d’un autre jour (du $jo) : elle diminue la caisse de cette période, pas celle du jour de l’encaissement.',
            date: _jour(v['date']),
            dateOrigine: jo));
      }
    } else if (v['dateHeure'] != null && _jour(v['dateHeure']) != _jour(v['date'])) {
      hors.add(HorsJourCaisse(
          numero: '${v['numero'] ?? v['id']}',
          sens: sensVersement,
          montant: _n(v['montant']),
          libelle: lib,
          motif: 'La date du versement (${_jour(v['date'])}) n’est pas le jour de son horodatage (${_jour(v['dateHeure'])}) : saisie rétroactive.',
          date: _jour(v['date']),
          dateOrigine: _jour(v['dateHeure'])));
    }
  }
  final lignes = [
    for (final c in cles)
      LigneEtatCaisse(
          type: acc[c]!.type,
          modalite: acc[c]!.modalite,
          libelle: acc[c]!.libelle,
          nombre: acc[c]!.n,
          nombreContrepassations: acc[c]!.nc,
          encaisse: acc[c]!.enc,
          contrepasse: acc[c]!.contre)
  ]..sort((a, b) => a.libelle.compareTo(b.libelle));
  return EtatCaisse(debut: d, fin: f, lignes: lignes, horsJour: hors);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// LE RAPPROCHEMENT MOBILE MONEY
// ---------------------------------------------------------------------------------------------------------------------------------------------

String _cle(String ref) => ref.trim().toLowerCase();

/// Les versements Mobile Money EN VIGUEUR (ni archivés, ni annulés par une contre-passation).
List<Map<String, Object?>> versementsMobileMoneyVivants(Iterable<Map<String, Object?>> versements) {
  final l = versements.toList();
  final annules = {for (final v in l) if (v['sens'] == sensContrepassation) '${v['annule']}'};
  return [
    for (final v in l)
      if (v['statut'] != 'archive' && v['sens'] != sensContrepassation && '${v['type']}' == codeTypeMobileMoney && !annules.contains('${v['id']}')) v
  ];
}

/// Les identifiants des versements déjà rapprochés (une ligne de rapprochement active).
Set<String> versementsRapproches(Iterable<Map<String, Object?>> rapprochements) => {
      for (final r in rapprochements)
        if (r['statut'] != 'archive') '${r['versementId']}'
    };

/// Les versements Mobile Money À RAPPROCHER : en vigueur et sans rapprochement.
List<Map<String, Object?>> versementsARapprocher(Iterable<Map<String, Object?>> versements, Iterable<Map<String, Object?>> rapprochements) {
  final faits = versementsRapproches(rapprochements);
  return [for (final v in versementsMobileMoneyVivants(versements)) if (!faits.contains('${v['id']}')) v];
}

/// Une ligne du relevé de l'opérateur : la référence et le montant.
class LigneReleve {
  const LigneReleve({required this.reference, required this.montant, this.numeroLigne = 0});
  final String reference;
  final num montant;
  final int numeroLigne;
}

/// Lit un relevé saisi ou collé : une ligne par transaction, « référence ; montant » (séparateur `;`, tabulation ou espace(s) ; le montant est le DERNIER mot, espaces et espaces insécables
/// des milliers admis). Les lignes vides sont ignorées. Une ligne sans montant lisible garde un montant `NaN` : le rapprochement la refusera en nommant ([codeRapprochementMontantInvalide]).
List<LigneReleve> lireReleve(String texte) {
  final out = <LigneReleve>[];
  var i = 0;
  for (final brut in texte.split(RegExp(r'\r?\n'))) {
    i++;
    final l = brut.trim();
    if (l.isEmpty) continue;
    String ref;
    String montant;
    final sep = RegExp(r'[;\t]').allMatches(l).toList();
    if (sep.isNotEmpty) {
      final m = sep.last;
      ref = l.substring(0, m.start).trim();
      montant = l.substring(m.end).trim();
    } else {
      final k = l.lastIndexOf(RegExp(r'\s'));
      if (k < 0) {
        ref = l;
        montant = '';
      } else {
        ref = l.substring(0, k).trim();
        montant = l.substring(k + 1).trim();
      }
    }
    final nettoye = montant.replaceAll(RegExp(r'[\s  ]'), '').replaceAll(RegExp(r'(fcfa|xof|f)$', caseSensitive: false), '').replaceAll(',', '.');
    out.add(LigneReleve(reference: ref, montant: num.tryParse(nettoye) ?? double.nan, numeroLigne: i));
  }
  return out;
}

/// Un refus de rapprochement, NOMMÉ : le code, le motif, le geste qui permet de s'en sortir.
class RefusRapprochement {
  const RefusRapprochement(this.code, this.motif, this.geste);
  final String code, motif, geste;
  @override
  String toString() => '$code : $motif';
}

/// Le sort d'une ligne du relevé : une fiche de rapprochement à écrire, ou un refus.
class IssueRapprochement {
  const IssueRapprochement({required this.ligne, this.fiche, this.refus});
  final LigneReleve ligne;
  final Map<String, Object?>? fiche;
  final RefusRapprochement? refus;
  bool get ok => refus == null;
}

class ResultatRapprochement {
  const ResultatRapprochement(this.issues);
  final List<IssueRapprochement> issues;
  List<Map<String, Object?>> get fiches => [for (final i in issues) if (i.fiche != null) i.fiche!];
  int get nombreRapproches => fiches.length;
  int get nombreEcarts => issues.length - fiches.length;
}

IssueRapprochement _ecart(LigneReleve l, String code, String motif, String geste) => IssueRapprochement(ligne: l, refus: RefusRapprochement(code, motif, geste));

/// RAPPROCHE les lignes d'un relevé avec les versements Mobile Money. Chaque ligne est jugée à part (une ligne en écart n'empêche pas les concordantes) ; RIEN n'est écrit par le domaine : les
/// fiches [ResultatRapprochement.fiches] sont à ajouter au journal `rapprochementsVersement`, avec une ligne de journal d'audit (RG-12).
///
/// Refus, dans l'ordre : geste non détenu (toutes les lignes) ; référence vide ; montant non entier ou ≤ 0 ; référence déjà vue plus haut dans le relevé (doublon du relevé) ; référence
/// inconnue des versements Mobile Money en vigueur ; plusieurs versements portent la même référence (doublon à corriger par contre-passation) ; versement déjà rapproché ; montant différent.
ResultatRapprochement rapprocherMobileMoney({
  required List<LigneReleve> releve,
  required Iterable<Map<String, Object?>> versements,
  required Iterable<Map<String, Object?>> rapprochements,
  required DroitsGestes gestes,
  required String role,
  required String auteur,
  required String maintenant,
}) {
  if (!gestes.peut(role, gesteRapprocherMobileMoney)) {
    return ResultatRapprochement([
      for (final l in releve)
        _ecart(l, codeRapprochementGesteReserve, 'Rapprocher le Mobile Money est le geste réservé « Rapprocher le Mobile Money » : votre rôle ne le détient pas.', gesteRapprocherMobileMoney)
    ]);
  }
  final vivants = versementsMobileMoneyVivants(versements);
  final faits = versementsRapproches(rapprochements);
  final vus = <String>{};
  final issues = <IssueRapprochement>[];
  for (final l in releve) {
    final ref = l.reference.trim();
    if (ref.isEmpty) {
      issues.add(_ecart(l, codeRapprochementReferenceVide, 'Ligne ${l.numeroLigne} : la référence de l’opérateur est vide.', 'Saisir la référence telle que le relevé de l’opérateur la porte.'));
      continue;
    }
    if (!(l.montant > 0) || l.montant != l.montant.truncate()) {
      issues.add(_ecart(l, codeRapprochementMontantInvalide, 'Référence « $ref » : le montant du relevé doit être un nombre entier de francs, supérieur à zéro.', 'Corriger le montant lu sur le relevé.'));
      continue;
    }
    if (!vus.add(_cle(ref))) {
      issues.add(_ecart(l, codeRapprochementDoublonReleve, 'Référence « $ref » : elle figure deux fois dans le relevé saisi — une transaction ne se rapproche qu’une fois.', 'Retirer la ligne en double du relevé.'));
      continue;
    }
    final trouves = [for (final v in vivants) if (_cle('${v['reference'] ?? ''}') == _cle(ref)) v];
    if (trouves.isEmpty) {
      issues.add(_ecart(l, codeRapprochementReferenceInconnue, 'Référence « $ref » : aucun versement Mobile Money en vigueur ne la porte.', 'Vérifier la référence ; si le versement n’a pas été saisi à la caisse, il doit l’être (Caisse), sinon il reste un écart à expliquer.'));
      continue;
    }
    if (trouves.length > 1) {
      issues.add(_ecart(l, codeRapprochementDoublonVersements, 'Référence « $ref » : ${trouves.length} versements en vigueur la portent (${trouves.map((v) => v['numero'] ?? v['id']).join(', ')}) — une transaction ne règle qu’une fois.', 'Annuler le règlement en trop (contre-passation, geste réservé) avant de rapprocher.'));
      continue;
    }
    final v = trouves.first;
    if (faits.contains('${v['id']}')) {
      issues.add(_ecart(l, codeRapprochementDejaFait, 'Référence « $ref » : le versement ${v['numero'] ?? v['id']} est déjà rapproché.', 'Aucune : un rapprochement ne se rejoue pas.'));
      continue;
    }
    if ((_n(v['montant']) - l.montant).abs() > 0.5) {
      issues.add(_ecart(l, codeRapprochementMontantDifferent, 'Référence « $ref » : le relevé indique ${l.montant} FCFA, le versement ${v['numero'] ?? v['id']} est de ${_n(v['montant']).round()} FCFA.', 'Vérifier le relevé ; si le versement est faux, annuler le règlement (contre-passation) et le ressaisir.'));
      continue;
    }
    issues.add(IssueRapprochement(ligne: l, fiche: {
      'versementId': v['id'],
      'versementNumero': v['numero'],
      'factureId': v['factureId'],
      'factureNumero': v['factureNumero'],
      'operateur': v['modaliteLibelle'],
      'reference': ref,
      'montant': l.montant,
      'date': _jour(maintenant),
      'dateHeure': maintenant,
      'auteur': auteur,
      'role': role,
      'statut': 'actif',
    }));
    faits.add('${v['id']}');
  }
  return ResultatRapprochement(issues);
}

/// LA GARDE DU JOURNAL DES RAPPROCHEMENTS (RG-12, RG-14) : une ligne de rapprochement s'ajoute, elle ne se modifie ni ne s'archive. `null` : permis (l'insertion).
String? gardeRapprochement(String operation, Map<String, Object?> fiche) => operation == 'inserer'
    ? null
    : '$codeRapprochementNonModifiable : un rapprochement est une ligne de journal, elle ne se modifie ni ne s’archive.';
