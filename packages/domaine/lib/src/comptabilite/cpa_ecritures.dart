/// ÉCRITURES, JOURNAUX, GRAND LIVRE, BALANCE ET TABLEAU DE BORD COMPTABLE (M12) — port de `m12-comptabilite.js`
/// (m12-dashboard, m12-journaux, m12-ecritures, m12-grand-livre, m12-balance).
///
/// Tout est CALCULÉ depuis les écritures de l'exercice : rien n'est fourni. Les règles se rejouent sur `test/vecteurs/comptabilite.json`, tiré des écrans
/// réels de la maquette.
///
/// RG-10 : une écriture se VALIDE équilibrée (débit = crédit) ; un brouillon peut ne pas l'être (la maquette l'accepte, et la validation le refuse).
/// Une PIÈCE est l'ensemble des lignes de même numéro : on la valide et on l'archive ENTIÈRE (écarts E710 et E716, corrigés dans la maquette d'abord).
library;

import '../format/format_fr.dart';
import '../format/js.dart';
import '../format/recherche.dart' show trierPar;
import 'cpa_referentiels.dart';
import 'cpc_exercice.dart' show cpcDepot, cpcEtatExercice, cpcExercice, cpcGardeEcritures;
import 'cpa_v2.dart' show CpaRacines, cpaPiecesDesequilibrees;
import 'cpa_syscohada.dart' show cpaCompteCreanceCompagnieGraine, cpaComptePerteStockGraine, cpaCompteStockGraine;

/// Refus NOMMÉ : un refus se lit, il ne se devine pas. Rien n'est écrit.
class CpaRefus implements Exception {
  const CpaRefus(this.message, [this.detail]);
  final String message;
  final String? detail;
  @override
  String toString() => detail == null ? message : '$message $detail';
}

double _n(Object? v) => nombreOuZero(v);
double _som(Iterable<CpaFiche> l, String k) => l.fold<double>(0, (a, x) => a + _n(x[k]));

/// L'année d'une date `YYYY-MM-DD…` (`C.toDate(d).getFullYear()`), `null` si illisible.
int? cpaAnnee(Object? date) {
  final d = DateTime.tryParse('${date ?? ''}');
  return d?.year;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------------
// EXERCICES — ce que le poste sait de `SIGH.exercice` (sélecteur et clôture non portés : voir ECARTS-MAQUETTE E717)
// ---------------------------------------------------------------------------------------------------------------------------------------------------

/// L'ÉTAT D'UN EXERCICE SUIT LA CLÔTURE RÉELLE DE M12 (lot 0, E3831) : il se lit sur les FICHES D'EXERCICE ([exercices], collection `exercices` : clôture en
/// deux gestes, réouverture), par le moteur unique `cpcEtatExercice`. La liasse déposée à la DGI reste une DONNÉE (`cpcDepot`, transcription de
/// data-liasse.js `DEPOT` : exercices N et N-1, date de dépôt), jamais une règle écrite ici : sans fiche amorcée, ses deux exercices se lisent clos d'office
/// parce que la liasse le dit, et une fiche d'exercice amorcée fait foi. Les anciennes constantes (2025, 2024, 30/04/2026) sont retirées.
String cpaEtatExercice(int annee, {Iterable<CpaFiche> exercices = const []}) => cpcEtatExercice(exercices, annee);

/// La garde de lecture seule POSÉE SUR LA COLLECTION `ecritures` (`S.garder`) : le motif du refus, ou `null`. Toute écriture dont la date tombe dans un
/// exercice clos est refusée, d'où qu'elle vienne. La date de clôture citée est celle de la fiche d'exercice (`valideLe`), sinon la date de dépôt de la liasse.
/// (La garde complète du magasin, exercice EN CLÔTURE compris, est `cpcGardeEcritures`.)
String? cpaGardeEcriture(Object? date, {Iterable<CpaFiche> exercices = const []}) {
  final a = cpaAnnee(date);
  if (a == null || cpaEtatExercice(a, exercices: exercices) != 'clos') return null;
  final deLiasse = cpcDepot['exerciceN'] == a || cpcDepot['exerciceN1'] == a;
  final valideLe = cpcExercice(exercices, a)?['valideLe'] ?? (deLiasse ? cpcDepot['dateDepot'] : null);
  final fin = valideLe == null ? null : DateTime.tryParse('$valideLe')?.toLocal();
  return 'Exercice $a clos${fin != null ? ' le ${dateFR(fin)}' : ''} — lecture seule. La correction passe par une écriture de l’exercice en cours.';
}

/// Le mois de RÉFÉRENCE (le dernier des douze) des courbes mensuelles d'un exercice (lot 0, E3832 ; la maquette l'écrivait en dur, août 2026, E720) : le mois en
/// cours pour l'exercice en cours, décembre pour un exercice achevé ou ouvert d'avance — jamais une date figée.
DateTime cpaMoisReference(int exercice, DateTime aujourdhui) =>
    exercice == aujourdhui.year ? DateTime(aujourdhui.year, aujourdhui.month, 1) : DateTime(exercice, 12, 1);

/// `ecritures()` : les écritures de l'exercice choisi. Les à-nouveaux PROVISOIRES sont vides tant que l'exercice précédent est celui de la liasse
/// déposée (il est clos d'office, `provisoires` rend `[]`).
List<CpaFiche> cpaEcrituresExercice(Iterable<CpaFiche> actives, int annee) =>
    [for (final e in actives) if (cpaAnnee(e['date']) == annee) e];

/// `soldeCompte(num)`.
({double debit, double credit, double solde, int nb}) cpaSoldeCompte(
    Iterable<CpaFiche> ecritures, String compte) {
  final e = [for (final x in ecritures) if (x['compte'] == compte) x];
  final d = _som(e, 'debit'), c = _som(e, 'credit');
  return (debit: d, credit: c, solde: d - c, nb: e.length);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------------
// TABLEAU DE BORD
// ---------------------------------------------------------------------------------------------------------------------------------------------------

class CpaTableauDeBord {
  const CpaTableauDeBord({
    required this.tresorerie,
    required this.chiffreAffaires,
    required this.charges,
    required this.clientsPatients,
    required this.clientsAssurances,
    required this.fournisseurs,
    required this.nbEcritures,
    required this.totalDebit,
    required this.totalCredit,
    required this.brouillons,
    this.brouillonsDesequilibres = 0,
  });
  final double tresorerie, chiffreAffaires, charges, clientsPatients, clientsAssurances, fournisseurs;
  final int nbEcritures, brouillons;

  /// Le nombre de PIÈCES en brouillon qui ne s'équilibrent pas : elles se signalent et ne se valident pas (RG-10).
  final int brouillonsDesequilibres;
  final double totalDebit, totalCredit;

  /// Les créances clients, patients et assureurs confondus.
  double get clients => clientsPatients + clientsAssurances;
  double get resultat => chiffreAffaires - charges;
  bool get equilibre => (totalDebit * 100).round() == (totalCredit * 100).round();
  double get ecart => (totalDebit - totalCredit).abs();
}

/// Les indicateurs du tableau de bord (corrigés le 06/12/2026), lus par RACINE de compte et non plus sur quatre numéros exacts — un sous-compte créé par le
/// comptable (une seconde banque, un fournisseur nommé) compte donc : trésorerie = soldes des comptes 571* et 521* ; chiffre d'affaires = crédits − débits de la
/// classe 7 (un avoir le réduit) ; charges = débits − crédits de la classe 6 ; créances des ASSUREURS (comptes clients d'assurance) SÉPARÉES de celles des
/// patients (les autres comptes 411*) ; dettes fournisseurs = solde créditeur des 401*. Les BROUILLONS sont EXCLUS par défaut ([avecBrouillons]) : un brouillon
/// n'est pas un fait comptable ; ils restent comptés ([CpaTableauDeBord.brouillons]) et ceux qui ne s'équilibrent pas sont signalés.
CpaTableauDeBord cpaTableauDeBord(List<CpaFiche> toutes, {bool avecBrouillons = false, CpaRacines racines = const CpaRacines()}) {
  final e = avecBrouillons ? toutes : [for (final x in toutes) if (x['statut'] != 'brouillon') x];
  double net(bool Function(CpaFiche) garde) => _som([for (final x in e) if (garde(x)) x], 'debit') - _som([for (final x in e) if (garde(x)) x], 'credit');
  final brouillons = [for (final x in toutes) if (x['statut'] == 'brouillon') x];
  final assurances = net((x) => racines.estClientAssurance(x['compte']));
  return CpaTableauDeBord(
    tresorerie: net((x) => racines.estTresorerie(x['compte'])),
    chiffreAffaires: -net((x) => '${x['compte']}'.startsWith('7')),
    charges: net((x) => '${x['compte']}'.startsWith('6')),
    clientsPatients: net((x) => racines.estClient(x['compte'])) - assurances,
    clientsAssurances: assurances,
    fournisseurs: -net((x) => racines.estFournisseur(x['compte'])),
    nbEcritures: e.length,
    totalDebit: _som(e, 'debit'),
    totalCredit: _som(e, 'credit'),
    brouillons: brouillons.length,
    brouillonsDesequilibres: cpaPiecesDesequilibrees(brouillons).length,
  );
}

/// Un groupement `C.groupBy` : l'ordre des clés est celui de la PREMIÈRE apparition ; une clé absente se lit « undefined » (JavaScript).
Map<String, List<CpaFiche>> cpaGrouper(Iterable<CpaFiche> l, String cle) {
  final m = <String, List<CpaFiche>>{};
  for (final x in l) {
    (m['${x[cle] ?? 'undefined'}'] ??= []).add(x);
  }
  return m;
}

/// « Charges par centre de coûts » : les lignes de classe 6 au débit, par centre, du plus grand au plus petit (tri stable).
List<(String, double)> cpaChargesParCentre(List<CpaFiche> e, String Function(String) libelleCentre) {
  final g = cpaGrouper([for (final x in e) if (_n(x['debit']) > 0 && '${x['compte']}'.startsWith('6')) x], 'centreCout');
  final l = [for (final k in g.keys) (libelleCentre(k), _som(g[k]!, 'debit'))];
  final idx = [for (var i = 0; i < l.length; i++) i];
  idx.sort((a, b) {
    final c = l[b].$2.compareTo(l[a].$2);
    return c != 0 ? c : a.compareTo(b);
  });
  return [for (final i in idx) l[i]];
}

/// Les huit lignes du tableau « Automatisation des écritures » : (opération, module d'origine, journal, compte débité, compte crédité). Référentiel SYSCOHADA de la Direction
/// (07/12/2026, à valider par le comptable) : la facture assureur débite la créance de la COMPAGNIE et la perte de stock va en 603 (jamais en perte sur créance, 651) — ce sont
/// les GRAINES ; les comptes en vigueur se lisent aux paramètres (`CpaComptesSyscohada`).
const List<(String, String, String, String, String)> cpaAutomatisations = [
  ('Encaissement d’une facture patient', 'M8 — Caisse', 'CAI', '571100', '411000'),
  ('Facturation d’une prestation', 'M8 — Facturation', 'VTE', '411000', '706000'),
  ('Vente de médicaments', 'M6 — Pharmacie', 'VTE', '411000', '701000'),
  ('Réception d’une commande', 'M7 — Achats', 'ACH', '601100', '401000'),
  ('Facture assureur', 'M9 — Assurances', 'VTE', cpaCompteCreanceCompagnieGraine, '706000'),
  ('Salaires du mois', 'M11 — Paie', 'SAL', '661100', '422000'),
  ('Cotisations CNSS', 'M11 — Paie', 'SAL', '641200', '431000'),
  ('Perte ou casse de stock', 'M6 — Stock', 'OD', cpaComptePerteStockGraine, cpaCompteStockGraine),
];

// ---------------------------------------------------------------------------------------------------------------------------------------------------
// JOURNAUX
// ---------------------------------------------------------------------------------------------------------------------------------------------------

class CpaLigneJournal {
  const CpaLigneJournal(this.code, this.libelle, this.contrepartie, this.nb, this.debit, this.credit);
  final String code, libelle;
  final String? contrepartie;
  final int nb;
  final double debit, credit;
  bool get equilibre => debit == credit;
  double get ecart => (debit - credit).abs();
}

/// La vue des écritures d'une nature donnée : un journal ne se saisit pas. Le journal CL (clôture, réservé au moteur) n'est pas au référentiel de la maquette : il
/// paraît ICI dès que l'exercice en porte une pièce (une clôture prononcée, ou contre-passée) — sinon les lignes de la clôture manqueraient à la vue des journaux.
List<CpaLigneJournal> cpaLignesJournaux(List<CpaFiche> e) {
  CpaLigneJournal ligne(String code, String libelle, String? contrepartie) {
    final sel = [for (final x in e) if (x['journal'] == code) x];
    return CpaLigneJournal(code, libelle, contrepartie, sel.length, _som(sel, 'debit'), _som(sel, 'credit'));
  }

  return [
    for (final j in cpaJournaux) ligne(j.$1, j.$2, j.$3),
    for (final j in cpaJournauxReserves)
      if (!cpaJournaux.any((x) => x.$1 == j.$1) && e.any((x) => x['journal'] == j.$1)) ligne(j.$1, j.$2, null),
  ];
}

// ---------------------------------------------------------------------------------------------------------------------------------------------------
// BALANCE
// ---------------------------------------------------------------------------------------------------------------------------------------------------

class CpaLigneBalance {
  const CpaLigneBalance(this.num, this.libelle, this.classe, this.debit, this.credit, this.nb);
  final String num, libelle;
  final int classe;
  final double debit, credit;
  final int nb;
  double get soldeDebiteur => debit - credit > 0 ? debit - credit : 0;
  double get soldeCrediteur => debit - credit < 0 ? credit - debit : 0;
}

/// La balance : UNE ligne par numéro de compte du plan, ceux qui n'ont aucun mouvement sont écartés. Calculée sur TOUTES les écritures de l'exercice,
/// brouillons compris — comme la maquette, dont le bandeau dit pourtant « écritures validées » (écart E718, porté fidèlement et dit).
/// Écart E725 (corrigé dans la maquette d'abord) : deux fiches du plan au même numéro (631810) faisaient compter deux fois les mouvements du compte, et la
/// balance annonçait un déséquilibre RG-10 de 1 954 000 F que le journal ne porte pas.
List<CpaLigneBalance> cpaBalance(Iterable<CpaFiche> comptes, List<CpaFiche> e) {
  final vus = <String>{};
  return [
    for (final c in comptes)
      if (vus.add('${c['num']}'))
        () {
          final s = cpaSoldeCompte(e, '${c['num']}');
          return s.nb == 0
              ? null
              : CpaLigneBalance('${c['num']}', '${c['libelle']}', _n(c['classe']).toInt(), s.debit, s.credit, s.nb);
        }()
  ].whereType<CpaLigneBalance>().toList();
}

class CpaTrancheAgee {
  const CpaTrancheAgee(this.libelle, this.nbPatients, this.montantPatients, this.nbAssureurs, this.montantAssureurs);
  final String libelle;
  final int nbPatients, nbAssureurs;
  final double montantPatients, montantAssureurs;
  double get total => montantPatients + montantAssureurs;
}

/// `C.daysBetween(a, b)` : `Math.round((b − a) / 86 400 000)`, dates lues à minuit local.
int cpaJoursEntre(Object? a, DateTime b) {
  final d = DateTime.tryParse('${a ?? ''}');
  if (d == null) return 0;
  final x = DateTime(d.year, d.month, d.day, d.hour, d.minute, d.second);
  return arrondiJs(b.difference(x).inMilliseconds / 86400000).toInt();
}

/// La balance âgée des comptes de tiers, lue sur les FACTURES : patients (reliquat > 0) et assureurs (toute facture assurée, part assureur) par tranche
/// d'ancienneté. [auj] : l'horloge du poste.
///
/// Les BORNES sont un réglage de clinique (Q14, 15/11/2026 : 30 et 90 jours semés, `bornesBalanceAgeePatientA`) ; la tranche du milieu est coupée à leur médiane (60 avec les bornes semées).
List<CpaTrancheAgee> cpaBalanceAgee(Iterable<CpaFiche> factures, DateTime auj, {int borne1 = 30, int borne2 = 90}) {
  final milieu = ((borne1 + borne2) / 2).round();
  final tranches = [
    ('Moins de $borne1 jours', 0, borne1),
    ('$borne1 à $milieu jours', borne1, milieu),
    ('$milieu à $borne2 jours', milieu, borne2),
    ('Plus de $borne2 jours', borne2, 99999),
  ];
  return [
    for (final t in tranches)
      () {
        bool dans(CpaFiche f) {
          final j = cpaJoursEntre(f['date'], auj);
          return j >= t.$2 && j < t.$3;
        }

        final sel = [for (final f in factures) if (_n(f['reliquat']) > 0 && dans(f)) f];
        final selAss = [for (final f in factures) if (f['assureur'] != null && f['assureur'] != '' && dans(f)) f];
        return CpaTrancheAgee(t.$1, sel.length, _som(sel, 'reliquat'), selAss.length, _som(selAss, 'partAssurance'));
      }()
  ];
}

// ---------------------------------------------------------------------------------------------------------------------------------------------------
// GRAND LIVRE
// ---------------------------------------------------------------------------------------------------------------------------------------------------

/// Le grand livre d'un compte : mouvements triés par date (stable), avec `soldeProgressif`.
List<CpaFiche> cpaGrandLivre(List<CpaFiche> e, String compte) {
  final mv = trierPar([for (final x in e) if (x['compte'] == compte) x], (x) => x['date']);
  var solde = 0.0;
  return [
    for (final x in mv)
      {...x, 'soldeProgressif': solde += _n(x['debit']) - _n(x['credit'])}
  ];
}

/// Les comptes MOUVEMENTÉS (au moins une écriture dans l'exercice), triés par numéro, UNE entrée par numéro : la liste du grand livre (E724, corrigé
/// dans la maquette d'abord : le plan porte deux fiches au numéro 631810 et la liste proposait le compte deux fois).
List<CpaFiche> cpaComptesMouvementes(Iterable<CpaFiche> comptes, List<CpaFiche> e) {
  final vus = <String>{};
  return trierPar([for (final c in comptes) if (cpaSoldeCompte(e, '${c['num']}').nb > 0 && vus.add('${c['num']}')) c], (c) => c['num']);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------------
// SAISIE D'UNE ÉCRITURE EN PARTIE DOUBLE
// ---------------------------------------------------------------------------------------------------------------------------------------------------

/// Les deux contrôles de la ligne qu'on ajoute : un montant, et un seul sens.
void cpaVerifierLigne(num debit, num credit) {
  if (debit == 0 && credit == 0) {
    throw const CpaRefus('Renseigner un montant au débit ou au crédit.');
  }
  if (debit > 0 && credit > 0) {
    throw const CpaRefus('Une ligne ne peut être simultanément au débit et au crédit.');
  }
}

/// Le rang suivant d'une pièce de la série `journal-exercice-` : le plus grand déjà écrit (lu sur TOUTES les fiches, archivées comprises), plus un
/// (E711 : « lignes actives + 1 » redonnait un numéro déjà attribué après un archivage).
String cpaNumeroPiece(String journal, int exercice, Iterable<CpaFiche> toutes) {
  final prefixe = '$journal-$exercice-';
  var max = 0;
  for (final x in toutes) {
    final n = '${x['numero'] ?? ''}';
    if (n.startsWith(prefixe)) {
      final k = int.tryParse(RegExp(r'^[+-]?\d+').firstMatch(n.substring(prefixe.length))?.group(0) ?? '') ?? 0;
      if (k > max) max = k;
    }
  }
  return '$prefixe${(max + 1).toString().padLeft(5, '0')}';
}

/// RG-10 sur un ensemble de lignes : le refus nomme l'écart.
void cpaControlerEquilibre(Iterable<CpaFiche> lignes, {String? piece}) {
  final td = _som(lignes, 'debit'), tc = _som(lignes, 'credit');
  if (td != tc) {
    throw CpaRefus('Écriture déséquilibrée : validation impossible.',
        piece == null ? 'Écart de ${money((td - tc).abs())}.' : 'Pièce $piece : écart de ${money((td - tc).abs())}.');
  }
}

/// Le refus NOMMÉ d'une écriture manuelle (ou importée) dans un journal réservé au moteur (CL, AN), ou `null`. Le texte dit QUEL geste écrit ce journal.
String? cpaRefusJournalReserve(Object? journal) {
  if (!cpaJournalReserve(journal)) return null;
  return '$journal' == 'CL'
      ? 'Le journal CL (clôture) est réservé au moteur : seule la clôture définitive (et sa réouverture par contre-passation) l’écrit, depuis « Clôture de l’exercice ». Une correction de l’exercice passe par une écriture d’un autre journal (OD, par exemple).'
      : 'Le journal AN (à-nouveaux) est réservé au moteur : seuls la clôture définitive, le report du bilan d’ouverture et l’importation des soldes d’ouverture l’écrivent. Une correction de l’ouverture passe par une écriture d’un autre journal (OD, par exemple).';
}

/// Les lignes plates d'une écriture saisie (une par ligne : même numéro, même date, un compte et un sens chacune), prêtes à insérer. [lignes] :
/// `{compte, debit, credit}` ; [toutes] : les écritures déjà écrites (archivées comprises, pour la numérotation) ; [exercice] : l'exercice choisi.
/// Refus nommés : aucune ligne, déséquilibre d'une écriture qu'on VALIDE (un brouillon déséquilibré est accepté), exercice clos.
List<CpaFiche> cpaEcrituresDeSaisie({
  required String date,
  required String journal,
  required String libelle,
  required String centreCout,
  required String piece,
  required List<CpaFiche> lignes,
  required String statut,
  required int exercice,
  required Iterable<CpaFiche> toutes,
  Iterable<CpaFiche> exercices = const [],
}) {
  final reserve = cpaRefusJournalReserve(journal);
  if (reserve != null) throw CpaRefus('Écriture refusée.', reserve);
  if (lignes.isEmpty) throw const CpaRefus('Ajouter au moins une ligne.');
  if (statut == 'validee') cpaControlerEquilibre(lignes);
  final motif = cpaGardeEcriture(date, exercices: exercices);
  if (motif != null) throw CpaRefus('Écriture refusée.', motif);
  final numero = cpaNumeroPiece(journal, exercice, toutes);
  return [
    for (final l in lignes)
      {
        'numero': numero,
        'date': date,
        'journal': journal,
        'journalLibelle': cpaJournalLibelle(journal),
        'compte': l['compte'],
        'compteLibelle': l['compteLibelle'] ?? cpaCompteLibelle(l['compte']),
        'libelle': libelle,
        'debit': _n(l['debit']),
        'credit': _n(l['credit']),
        'centreCout': centreCout,
        'piece': piece,
        'origine': 'Saisie manuelle',
        'statut': statut,
      }
  ];
}

/// Les lignes d'une même PIÈCE (même numéro) parmi [actives], dans l'ordre de la collection.
List<CpaFiche> cpaPiece(Iterable<CpaFiche> actives, Object? numero, {String? statut}) =>
    [for (final x in actives) if (x['numero'] == numero && (statut == null || x['statut'] == statut)) x];

/// Valider une pièce brouillon : RG-10 contrôlé sur l'ENSEMBLE des lignes de même numéro, AVANT. Rend les lignes à passer en `validee`.
List<CpaFiche> cpaValiderPiece(Iterable<CpaFiche> actives, CpaFiche ligne) {
  final piece = cpaPiece(actives, ligne['numero'], statut: 'brouillon');
  cpaControlerEquilibre(piece, piece: '${ligne['numero']}');
  return piece;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------------
// CONTRE-PASSATION D'UNE ÉCRITURE VALIDÉE
// ---------------------------------------------------------------------------------------------------------------------------------------------------

/// Refus NOMMÉ de la contre-passation : un [code] stable, le [message] (le motif lisible) et le [geste] de correction. Rien n'est écrit. Hérite de [CpaRefus] : l'écran
/// l'affiche comme les autres refus de la comptabilité (message, puis geste en détail).
class CpaContrePassationRefus extends CpaRefus {
  const CpaContrePassationRefus(this.code, String motif, this.geste) : super(motif, geste);
  final String code;
  String get motif => message;
  final String geste;
}

/// Ce que produit [cpaContrePasser] : les lignes plates de la nouvelle pièce (à INSÉRER, sans identifiant) et le marquage de l'originale (à poser sur CHACUNE de ses lignes).
class CpaContrePassation {
  const CpaContrePassation({required this.numero, required this.numeroOriginale, required this.lignes, required this.marquageOriginale});
  final String numero;
  final String numeroOriginale;
  final List<CpaFiche> lignes;
  final CpaFiche marquageOriginale;
}

/// Une pièce est une CONTRE-PASSATION quand l'une de ses lignes porte `contrePasseDe` (le champ des pièces de clôture, `cpcReouvrirExercice`, est le même : un seul sens).
bool cpaEstContrePassation(Iterable<CpaFiche> piece) => piece.any((x) => x['contrePasseDe'] != null && '${x['contrePasseDe']}'.isNotEmpty);

/// Le numéro de la pièce ACTIVE qui contre-passe [numero], ou `null`. Se lit sur la pièce de contre-passation (`contrePasseDe`), non sur le marquage de l'originale : une
/// contre-passation en brouillon qu'on archive libère l'originale (le marquage devient caduc, la lecture reste juste).
String? cpaContrePasseePar(Iterable<CpaFiche> actives, Object? numero) {
  for (final x in actives) {
    if ('${x['contrePasseDe'] ?? ''}' == '$numero' && x['statut'] != 'archive') return '${x['numero']}';
  }
  return null;
}

/// RG-14 : une pièce VALIDÉE ne se modifie ni ne s'archive ; une erreur se corrige par une écriture INVERSE. Cette fonction pure construit la pièce inverse de la pièce
/// [numero] (toutes ses lignes parmi [actives]) : mêmes comptes, même journal, même centre de coûts, débit et crédit PERMUTÉS ligne à ligne, libellé
/// « Contre-passation de <n° de pièce> — <motif> », date [date] (`AAAA-MM-JJ`).
///
/// RG-10 : la pièce est équilibrée PAR CONSTRUCTION (total débit de l'une = total crédit de l'autre) et le contrôle est tout de même rejoué sur le résultat.
/// RG-12 : l'auteur et la date sont ceux du journal du magasin, à l'insertion.
///
/// ÉTAT DE NAISSANCE : BROUILLON, comme les contre-passations d'avoir (`emettreAvoir`) : un humain relit puis valide. Elle ne compte dans les états qu'une fois validée ; tant qu'elle
/// est en brouillon, l'originale reste en vigueur. (Les contre-passations de CLÔTURE, écrites par le moteur, naissent validées : elles ne passent pas par ici.)
///
/// Refus nommés : `CONTREPASSATION_MOTIF_REQUIS`, `PIECE_INTROUVABLE`, `PIECE_NON_VALIDEE` (un brouillon s'archive ou se corrige), `PIECE_EST_CONTREPASSATION` (on ne
/// contre-passe pas une contre-passation), `PIECE_DEJA_CONTREPASSEE` (une seule fois), `JOURNAL_RESERVE` (CL, AN : la réouverture de l'exercice), `DATE_ILLISIBLE`,
/// `DATE_ANTERIEURE` (avant l'originale), `EXERCICE_CLOS` / `EXERCICE_EN_CLOTURE` pour la date de la nouvelle pièce, `ORIGINALE_EXERCICE_CLOS` (le marquage de l'originale est
/// une écriture : l'exercice de l'originale doit être ouvert).
///
/// [toutes] : toutes les écritures, archivées comprises (numérotation) ; [exercices] : les fiches d'exercice.
CpaContrePassation cpaContrePasser({
  required Iterable<CpaFiche> actives,
  required Iterable<CpaFiche> toutes,
  required Object? numero,
  required String motif,
  required String date,
  Iterable<CpaFiche> exercices = const [],
}) {
  if (motif.trim().isEmpty) {
    throw const CpaContrePassationRefus('CONTREPASSATION_MOTIF_REQUIS', 'Le motif de la contre-passation est obligatoire.', 'Dire pourquoi l’écriture est contre-passée.');
  }
  final piece = cpaPiece(actives, numero);
  if (piece.isEmpty) {
    throw CpaContrePassationRefus('PIECE_INTROUVABLE', 'La pièce $numero est introuvable parmi les écritures actives.', 'Actualiser la liste, ou rouvrir la pièce depuis la Corbeille.');
  }
  if (piece.any((x) => x['statut'] != 'validee')) {
    throw CpaContrePassationRefus('PIECE_NON_VALIDEE', 'La pièce $numero n’est pas validée : seule une écriture validée se contre-passe.',
        'Corriger le brouillon, le valider, ou l’archiver.');
  }
  if (cpaEstContrePassation(piece)) {
    throw CpaContrePassationRefus('PIECE_EST_CONTREPASSATION', 'La pièce $numero est elle-même une contre-passation : on ne la contre-passe pas.',
        'Passer une écriture nouvelle (saisie), au bon montant, plutôt que de défaire une contre-passation.');
  }
  final deja = cpaContrePasseePar(actives, numero);
  if (deja != null) {
    throw CpaContrePassationRefus('PIECE_DEJA_CONTREPASSEE', 'La pièce $numero est déjà contre-passée par la pièce $deja : une pièce ne se contre-passe qu’une fois.',
        'Consulter la pièce $deja ; pour corriger, passer une écriture nouvelle.');
  }
  final journal = piece.first['journal'];
  if (cpaJournalReserve(journal)) {
    throw CpaContrePassationRefus('JOURNAL_RESERVE', 'La pièce $numero appartient au journal $journal, réservé au moteur de clôture.',
        'Rouvrir l’exercice depuis « Clôture de l’exercice » (motif obligatoire).');
  }
  final dateOriginale = '${piece.first['date'] ?? ''}';
  final garde0 = cpcGardeEcritures(exercices, dateOriginale, op: 'modifier', origine: piece.first['origine']);
  if (garde0 != null) {
    throw CpaContrePassationRefus('ORIGINALE_EXERCICE_CLOS', 'La pièce $numero date d’un exercice qui n’accepte plus d’écriture : $garde0',
        'Rouvrir l’exercice par le circuit de clôture, ou passer une écriture de l’exercice en cours.');
  }
  final jour = date.trim();
  final an = RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(jour) ? DateTime.tryParse(jour.substring(0, 10)) : null;
  if (an == null) {
    throw const CpaContrePassationRefus('DATE_ILLISIBLE', 'La date de la contre-passation est illisible.', 'Choisir une date au format JJ/MM/AAAA.');
  }
  if (dateOriginale.length >= 10 && jour.substring(0, 10).compareTo(dateOriginale.substring(0, 10)) < 0) {
    throw CpaContrePassationRefus('DATE_ANTERIEURE', 'La contre-passation ne peut pas précéder la pièce $numero (du ${dateFR(DateTime.parse(dateOriginale.substring(0, 10)))}).',
        'Choisir la date de la pièce, ou une date postérieure.');
  }
  final garde = cpcGardeEcritures(exercices, jour, op: 'inserer', origine: 'Contre-passation');
  if (garde != null) {
    final enCloture = cpcEtatExercice(exercices, an.year) == 'en_cloture';
    throw CpaContrePassationRefus(enCloture ? 'EXERCICE_EN_CLOTURE' : 'EXERCICE_CLOS', garde,
        'Dater la contre-passation d’un exercice ouvert (la date du jour par défaut).');
  }
  final nouveau = cpaNumeroPiece('$journal', an.year, toutes);
  final lignes = [
    for (final x in piece)
      {
        'numero': nouveau,
        'date': jour.substring(0, 10),
        'journal': journal,
        'journalLibelle': x['journalLibelle'] ?? cpaJournalLibelle(journal),
        'compte': x['compte'],
        'compteLibelle': x['compteLibelle'] ?? cpaCompteLibelle(x['compte']),
        'libelle': 'Contre-passation de $numero — ${motif.trim()}',
        'debit': _n(x['credit']),
        'credit': _n(x['debit']),
        'centreCout': x['centreCout'] ?? '',
        'piece': x['piece'] ?? '',
        'origine': 'Contre-passation',
        'statut': 'brouillon',
        'contrePasseDe': '$numero',
        'motifContrePassation': motif.trim(),
      }
  ];
  cpaControlerEquilibre(lignes, piece: nouveau);
  return CpaContrePassation(numero: nouveau, numeroOriginale: '$numero', lignes: lignes, marquageOriginale: {'contrePasseePar': nouveau});
}
