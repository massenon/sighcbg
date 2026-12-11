/// COMPTABILITÉ, COMPLÉMENTS DU 06/12/2026 (M12) : contrôle d'équilibre obligatoire des écritures automatiques, filtres et totaux des écritures, exports,
/// grand livre auxiliaire, balances à six et huit colonnes, balance âgée des fournisseurs, ventilation analytique des recettes par service, registre de l'AIB.
///
/// Tout est CALCULÉ depuis les collections (écritures, factures, centres) : rien n'est fourni, aucun taux, aucun compte, aucune clé n'est écrit ici en valeur
/// de clinique. Les comptes racines du tableau de bord sont ceux déjà câblés par le logiciel (`CpaRacines`) ; leur numérotation relève du comptable.
library;

import '../format/format_fr.dart';
import '../format/js.dart';
import '../format/recherche.dart' show normaliser, trierPar;
import 'cpa_ecritures.dart';
import 'cpa_referentiels.dart';
import 'tiers_payeurs.dart' show tiersModeAibSoustrait, tiersModeDe;

double _n(Object? v) => nombreOuZero(v);
int _c(num v) => (v * 100).round();
String _s(Object? v) => v == null ? '' : '$v'.trim();
String _jour(Object? d) {
  final s = _s(d);
  return s.length > 10 ? s.substring(0, 10) : s;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------------
// 1. RG-10 : L'ÉQUILIBRE EST OBLIGATOIRE POUR TOUTE ÉCRITURE AUTOMATIQUE
// ---------------------------------------------------------------------------------------------------------------------------------------------------

/// Le code stable du refus d'une écriture automatique déséquilibrée.
const String cpaCodeDesequilibre = 'ECRITURE_DESEQUILIBREE';

/// Refus NOMMÉ (code, motif, geste) d'une écriture automatique déséquilibrée. Hérite de [CpaRefus] : les écrans l'affichent comme les autres refus.
class CpaRefusEquilibre extends CpaRefus {
  const CpaRefusEquilibre(String motif, this.geste, {this.pieces = const {}}) : super(motif, geste);
  String get code => cpaCodeDesequilibre;
  String get motif => message;
  final String geste;

  /// L'écart (débit − crédit) de chaque pièce déséquilibrée.
  final Map<String, double> pieces;
}

/// L'écart (débit − crédit) de chaque PIÈCE (lignes de même numéro) de [lignes] qui ne s'équilibre pas, au centime. Vide : tout est équilibré.
Map<String, double> cpaEcartsParPiece(Iterable<CpaFiche> lignes) {
  final m = <String, int>{};
  for (final l in lignes) {
    final k = _s(l['numero']);
    m[k] = (m[k] ?? 0) + _c(_n(l['debit'])) - _c(_n(l['credit']));
  }
  return {
    for (final e in m.entries)
      if (e.value != 0) e.key: e.value / 100
  };
}

/// Le refus (ou `null`) d'un lot de lignes qu'un MODULE s'apprête à écrire (caisse, paie, achats, assurances, clôture…) : chaque pièce doit être équilibrée,
/// brouillon compris. Une écriture automatique déséquilibrée n'est JAMAIS écrite : elle trahit un défaut de calcul, pas un brouillon de comptable.
CpaRefusEquilibre? cpaRefusEquilibreAuto(Iterable<CpaFiche> lignes, {String origine = 'Écriture automatique'}) {
  final ecarts = cpaEcartsParPiece(lignes);
  if (ecarts.isEmpty) return null;
  final dit = [for (final e in ecarts.entries) '${e.key.isEmpty ? 'pièce sans numéro' : 'pièce ${e.key}'} : écart de ${money(e.value.abs())}'].join(' ; ');
  return CpaRefusEquilibre('$cpaCodeDesequilibre : $origine déséquilibrée, rien n’est écrit ($dit).',
      'Signaler l’opération au comptable : le total des débits doit égaler celui des crédits.',
      pieces: ecarts);
}

/// Le contrôle OBLIGATOIRE avant d'insérer des écritures automatiques : lève [CpaRefusEquilibre] si une pièce ne s'équilibre pas.
void cpaExigerEquilibre(Iterable<CpaFiche> lignes, {String origine = 'Écriture automatique'}) {
  final r = cpaRefusEquilibreAuto(lignes, origine: origine);
  if (r != null) throw r;
}

/// Les numéros des pièces DÉSÉQUILIBRÉES parmi [ecritures] (un brouillon saisi peut l'être : il se signale et ne se valide pas).
Set<String> cpaPiecesDesequilibrees(Iterable<CpaFiche> ecritures) => cpaEcartsParPiece(ecritures).keys.toSet();

// ---------------------------------------------------------------------------------------------------------------------------------------------------
// 6. ÉCRITURES : filtres, totaux, exports
// ---------------------------------------------------------------------------------------------------------------------------------------------------

/// Une borne de fourchette de comptes : « 41 » vaut 410000 comme borne basse, 419999 comme borne haute.
String cpaBorneCompte(String saisie, {required bool haute}) {
  final s = saisie.replaceAll(RegExp(r'\D'), '');
  return s.length >= 6 ? s : s.padRight(6, haute ? '9' : '0');
}

/// Le compte [compte] tombe-t-il dans la fourchette [de]..[a] (bornes vides : ouvertes) ?
bool cpaDansFourchette(Object? compte, String de, String a) {
  final c = _s(compte);
  if (de.trim().isNotEmpty && c.compareTo(cpaBorneCompte(de, haute: false)) < 0) return false;
  if (a.trim().isNotEmpty && c.compareTo(cpaBorneCompte(a, haute: true)) > 0) return false;
  return true;
}

/// Le filtre avancé des écritures. Un champ vide ne filtre pas.
class CpaFiltreEcritures {
  const CpaFiltreEcritures({this.compteDe = '', this.compteA = '', this.tiers = '', this.montantMin, this.montantMax, this.piece = '', this.lettrage = ''});
  final String compteDe, compteA, tiers, piece;
  final num? montantMin, montantMax;

  /// `lettrees`, `non_lettrees`, ou vide.
  final String lettrage;
}

/// La ligne [e] passe-t-elle le filtre ? [tiersDe] : le tiers de la ligne (patient, assureur, fournisseur) ; [codeMecefDe] : le code MECeF de la pièce d'origine.
bool cpaRetientEcriture(CpaFiche e, CpaFiltreEcritures f, {String Function(CpaFiche)? tiersDe, String Function(CpaFiche)? codeMecefDe}) {
  if (!cpaDansFourchette(e['compte'], f.compteDe, f.compteA)) return false;
  final montant = _n(e['debit']) != 0 ? _n(e['debit']) : _n(e['credit']);
  if (f.montantMin != null && montant < f.montantMin!) return false;
  if (f.montantMax != null && montant > f.montantMax!) return false;
  if (f.tiers.trim().isNotEmpty && !normaliser(tiersDe == null ? e['tiersNom'] : tiersDe(e)).contains(normaliser(f.tiers))) return false;
  if (f.piece.trim().isNotEmpty) {
    final q = normaliser(f.piece);
    final champs = [e['numero'], e['piece'], e['pieceNumero'], if (codeMecefDe != null) codeMecefDe(e)];
    if (!champs.any((x) => normaliser(x).contains(q))) return false;
  }
  final lettre = _s(e['lettrage']).isNotEmpty;
  if (f.lettrage == 'lettrees' && !lettre) return false;
  if (f.lettrage == 'non_lettrees' && lettre) return false;
  return true;
}

/// Les totaux d'une liste de lignes : débit, crédit, écart (au centime).
({double debit, double credit, double ecart}) cpaTotauxEcritures(Iterable<CpaFiche> l) {
  var d = 0, c = 0;
  for (final x in l) {
    d += _c(_n(x['debit']));
    c += _c(_n(x['credit']));
  }
  return (debit: d / 100, credit: c / 100, ecart: (d - c).abs() / 100);
}

String _csv(Object? v, String sep) {
  final s = _s(v).replaceAll('\r', ' ').replaceAll('\n', ' ');
  return s.contains(sep) || s.contains('"') ? '"${s.replaceAll('"', '""')}"' : s;
}

String _montantCsv(Object? v) {
  final c = _c(_n(v));
  final ent = c ~/ 100, dec = (c % 100).abs();
  return '$ent,${dec.toString().padLeft(2, '0')}';
}

String _aaaammjj(Object? d) => _jour(d).replaceAll('-', '');

/// Les dix-huit colonnes du fichier des écritures comptables (FEC), dans l'ordre de la norme générique.
const List<String> cpaColonnesFec = [
  'JournalCode', 'JournalLib', 'EcritureNum', 'EcritureDate', 'CompteNum', 'CompteLib', 'CompAuxNum', 'CompAuxLib', 'PieceRef', 'PieceDate', 'EcritureLib',
  'Debit', 'Credit', 'EcritureLet', 'DateLet', 'ValidDate', 'Montantdevise', 'Idevise',
];

/// Les lignes du FEC, une par ligne d'écriture, valeurs rangées par nom de colonne ([cpaColonnesFec]) : dates `AAAAMMJJ`, montants à virgule.
/// [tiersDe] renseigne le libellé du compte auxiliaire quand le tiers est connu ; il reste vide sinon.
List<Map<String, Object?>> cpaLignesFec(Iterable<CpaFiche> ecritures, {Iterable<CpaFiche> comptes = const [], String Function(CpaFiche)? tiersDe}) => [
      for (final e in ecritures)
        {
          'JournalCode': _s(e['journal']),
          'JournalLib': _s(e['journalLibelle'] ?? cpaJournalLibelle(e['journal'])),
          'EcritureNum': _s(e['numero']),
          'EcritureDate': _aaaammjj(e['date']),
          'CompteNum': _s(e['compte']),
          'CompteLib': _s(e['compteLibelle'] ?? cpaCompteLibelle(e['compte'], comptes: comptes)),
          'CompAuxNum': _s(e['tiersCode']),
          'CompAuxLib': tiersDe == null ? _s(e['tiersNom']) : tiersDe(e),
          'PieceRef': _s(e['pieceNumero']).isNotEmpty ? _s(e['pieceNumero']) : _s(e['piece']),
          'PieceDate': _aaaammjj(e['date']),
          'EcritureLib': _s(e['libelle']),
          'Debit': _montantCsv(e['debit']),
          'Credit': _montantCsv(e['credit']),
          'EcritureLet': _s(e['lettrage']),
          'DateLet': _aaaammjj(e['lettreLe']),
          'ValidDate': e['statut'] == 'validee' ? _aaaammjj(e['valideLe'] ?? e['date']) : '',
          'Montantdevise': '',
          'Idevise': '',
        }
    ];

/// L'export CSV des écritures au format FEC générique, séparateur [separateur].
String cpaExportFec(Iterable<CpaFiche> ecritures, {Iterable<CpaFiche> comptes = const [], String Function(CpaFiche)? tiersDe, String separateur = ';'}) {
  final out = StringBuffer()..writeln(cpaColonnesFec.join(separateur));
  for (final l in cpaLignesFec(ecritures, comptes: comptes, tiersDe: tiersDe)) {
    out.writeln([for (final c in cpaColonnesFec) _csv(l[c], separateur)].join(separateur));
  }
  return out.toString();
}

/// Les colonnes de l'export « Sage Saari » : PROPOSITION À VALIDER PAR LE COMPTABLE. Le format d'import de son logiciel (ordre des colonnes, format de date,
/// séparateur, longueur des comptes) n'a pas été remis : ces colonnes sont une proposition lisible, rien n'est inventé au-delà.
const List<String> cpaColonnesSageAValider = ['Journal', 'Date', 'Compte général', 'Compte tiers', 'Référence pièce', 'Libellé', 'Débit', 'Crédit'];

/// La mention que l'export « Sage Saari » porte à l'écran et dans le nom du fichier.
const String cpaMentionSageAValider = 'Format à valider par le comptable : le modèle d’import de Sage Saari n’a pas été remis.';

/// Les lignes de l'export « Sage Saari » à valider, valeurs rangées par nom de colonne ([cpaColonnesSageAValider]).
List<Map<String, Object?>> cpaLignesSageAValider(Iterable<CpaFiche> ecritures, {String Function(CpaFiche)? tiersDe}) => [
      for (final e in ecritures)
        () {
          final j = _jour(e['date']);
          return <String, Object?>{
            'Journal': _s(e['journal']),
            'Date': j.length == 10 ? '${j.substring(8, 10)}/${j.substring(5, 7)}/${j.substring(0, 4)}' : j,
            'Compte général': _s(e['compte']),
            'Compte tiers': tiersDe == null ? _s(e['tiersNom']) : tiersDe(e),
            'Référence pièce': _s(e['pieceNumero']).isNotEmpty ? _s(e['pieceNumero']) : (_s(e['piece']).isNotEmpty ? _s(e['piece']) : _s(e['numero'])),
            'Libellé': _s(e['libelle']),
            'Débit': _montantCsv(e['debit']),
            'Crédit': _montantCsv(e['credit']),
          };
        }()
    ];

// ---------------------------------------------------------------------------------------------------------------------------------------------------
// TIERS D'UNE LIGNE D'ÉCRITURE (grand livre auxiliaire, filtre « tiers »)
// ---------------------------------------------------------------------------------------------------------------------------------------------------

/// Ce que la pièce d'origine d'une écriture dit de son tiers.
class CpaTiersPiece {
  const CpaTiersPiece({this.patient = '', this.assureur = '', this.fournisseur = '', this.tiers = '', this.ifu = '', this.codeMecef = ''});
  final String patient, assureur, fournisseur, tiers, ifu, codeMecef;
}

/// L'index des pièces d'origine (identifiant ET numéro → tiers), lu sur les factures patients, les factures fournisseurs et les factures aux tiers payeurs.
Map<String, CpaTiersPiece> cpaIndexTiers({
  Iterable<Map<String, Object?>> factures = const [],
  Iterable<Map<String, Object?>> facturesFournisseurs = const [],
  Iterable<Map<String, Object?>> facturesTiers = const [],
}) {
  final m = <String, CpaTiersPiece>{};
  void poser(Object? cle, CpaTiersPiece t) {
    final k = _s(cle);
    if (k.isNotEmpty) m.putIfAbsent(k, () => t);
  }

  for (final f in factures) {
    final t = CpaTiersPiece(patient: _s(f['patient']), assureur: _s(f['assureur']), codeMecef: _s(f['numeroMecef']));
    poser(f['id'], t);
    poser(f['numero'], t);
  }
  for (final f in facturesFournisseurs) {
    final t = CpaTiersPiece(fournisseur: _s(f['fournisseurNom'] ?? f['fournisseur']), ifu: _s(f['fournisseurIfu']));
    poser(f['id'], t);
    poser(f['reference'], t);
  }
  for (final f in facturesTiers) {
    final t = CpaTiersPiece(tiers: _s(f['tiersNom'] ?? f['acheteurNom']), ifu: _s(f['acheteurIfu']), codeMecef: _s(f['numeroMecef']));
    poser(f['id'], t);
    poser(f['numero'], t);
  }
  return m;
}

/// Les comptes racines que lit le tableau de bord, et qui disent de quel côté d'un compte client se trouve l'assureur. Ce sont les comptes DÉJÀ câblés par les
/// modules (caisse, assurances, achats) ; ils ne se renumérotent pas sans le comptable.
class CpaRacines {
  const CpaRacines({
    this.tresorerie = const ['571', '521'],
    this.clients = const ['411'],
    this.clientsAssurances = const ['41111', '4112'],
    this.fournisseurs = const ['401'],
  });
  final List<String> tresorerie, clients, clientsAssurances, fournisseurs;

  bool _de(Object? compte, List<String> racines) => racines.any((r) => _s(compte).startsWith(r));
  bool estTresorerie(Object? c) => _de(c, tresorerie);
  bool estClient(Object? c) => _de(c, clients);
  bool estClientAssurance(Object? c) => _de(c, clientsAssurances);
  bool estFournisseur(Object? c) => _de(c, fournisseurs);
}

/// Le TIERS d'une ligne : celui qu'elle porte (`tiersNom`), sinon celui de sa pièce d'origine — l'assureur sur un compte client d'assurance, le patient sur un
/// autre compte client, le fournisseur sur un compte fournisseur. Vide quand rien ne le dit (jamais deviné).
String cpaTiersDeLigne(CpaFiche e, Map<String, CpaTiersPiece> index, {CpaRacines racines = const CpaRacines()}) {
  if (_s(e['tiersNom']).isNotEmpty) return _s(e['tiersNom']);
  final p = index[_s(e['pieceId'])] ?? index[_s(e['pieceNumero'])];
  if (p == null) return '';
  if (p.tiers.isNotEmpty) return p.tiers;
  if (p.fournisseur.isNotEmpty) return p.fournisseur;
  if (racines.estClientAssurance(e['compte'])) return p.assureur;
  if (racines.estClient(e['compte'])) return p.patient;
  return '';
}

/// Le code MECeF de la pièce d'origine d'une ligne, ou vide.
String cpaCodeMecefDeLigne(CpaFiche e, Map<String, CpaTiersPiece> index) => (index[_s(e['pieceId'])] ?? index[_s(e['pieceNumero'])])?.codeMecef ?? '';

// ---------------------------------------------------------------------------------------------------------------------------------------------------
// 7. GRAND LIVRE AUXILIAIRE, FOURCHETTE DE COMPTES, BALANCES
// ---------------------------------------------------------------------------------------------------------------------------------------------------

class CpaCompteAuxiliaire {
  const CpaCompteAuxiliaire(this.tiers, this.lignes, this.debit, this.credit);
  final String tiers;
  final List<CpaFiche> lignes;
  final double debit, credit;
  double get solde => debit - credit;
}

/// Le libellé d'une ligne sans tiers connu au grand livre auxiliaire.
const String cpaTiersNonRenseigne = 'Tiers non renseigné';

/// Le grand livre AUXILIAIRE : les lignes des comptes de la fourchette, regroupées par tiers (ordre alphabétique, « Tiers non renseigné » en dernier), chaque
/// groupe trié par date avec son solde progressif. [nonLettrees] : ne garder que les lignes sans lettrage.
List<CpaCompteAuxiliaire> cpaGrandLivreAuxiliaire(Iterable<CpaFiche> ecritures,
    {required String Function(CpaFiche) tiersDe, String compteDe = '', String compteA = '', bool nonLettrees = false, String tiers = ''}) {
  final g = <String, List<CpaFiche>>{};
  for (final e in ecritures) {
    if (!cpaDansFourchette(e['compte'], compteDe, compteA)) continue;
    if (nonLettrees && _s(e['lettrage']).isNotEmpty) continue;
    final t = tiersDe(e);
    if (tiers.trim().isNotEmpty && !normaliser(t).contains(normaliser(tiers))) continue;
    (g[t.isEmpty ? cpaTiersNonRenseigne : t] ??= []).add(e);
  }
  final cles = g.keys.toList()
    ..sort((a, b) => a == cpaTiersNonRenseigne ? 1 : (b == cpaTiersNonRenseigne ? -1 : normaliser(a).compareTo(normaliser(b))));
  return [
    for (final k in cles)
      () {
        var solde = 0.0;
        final l = [
          for (final x in trierPar(g[k]!, (x) => x['date'])) {...x, 'tiers': k, 'soldeProgressif': solde += _n(x['debit']) - _n(x['credit'])}
        ];
        final t = cpaTotauxEcritures(l);
        return CpaCompteAuxiliaire(k, l, t.debit, t.credit);
      }()
  ];
}

/// Le grand livre d'une FOURCHETTE de comptes : lignes triées par compte puis par date, solde progressif remis à zéro à chaque compte.
List<CpaFiche> cpaGrandLivreFourchette(Iterable<CpaFiche> ecritures, {String compteDe = '', String compteA = '', bool nonLettrees = false}) {
  final sel = [
    for (final e in ecritures)
      if (cpaDansFourchette(e['compte'], compteDe, compteA) && !(nonLettrees && _s(e['lettrage']).isNotEmpty)) e
  ];
  final parDate = trierPar(sel, (x) => x['date']);
  final comptes = {for (final x in parDate) _s(x['compte'])}.toList()..sort();
  final out = <CpaFiche>[];
  for (final c in comptes) {
    var solde = 0.0;
    for (final x in parDate) {
      if (_s(x['compte']) == c) out.add({...x, 'soldeProgressif': solde += _n(x['debit']) - _n(x['credit'])});
    }
  }
  return out;
}

/// Une ligne de balance à six ou huit colonnes : ouverture, mouvements de la période, cumuls, soldes de clôture.
class CpaLigneBalanceColonnes {
  const CpaLigneBalanceColonnes(this.num, this.libelle, this.classe, this.ouvertureDebit, this.ouvertureCredit, this.mouvementDebit, this.mouvementCredit);
  final String num, libelle;
  final int classe;
  final double ouvertureDebit, ouvertureCredit, mouvementDebit, mouvementCredit;
  double get cumulDebit => ouvertureDebit + mouvementDebit;
  double get cumulCredit => ouvertureCredit + mouvementCredit;
  double get _solde => cumulDebit - cumulCredit;
  double get soldeDebiteur => _solde > 0 ? _solde : 0;
  double get soldeCrediteur => _solde < 0 ? -_solde : 0;
  bool get solde => _c(_solde) == 0;
}

/// La balance à colonnes : l'OUVERTURE d'un compte est la somme de ses à-nouveaux (journal AN) et, sous période, de ses mouvements antérieurs à [du] ; les
/// MOUVEMENTS sont ceux de la période [du]..[au] (bornes vides : l'exercice remis), hors à-nouveaux. Six colonnes : ouverture, mouvements, soldes ; huit
/// colonnes : les cumuls en plus. [masquerSoldes] écarte les comptes dont le solde de clôture est nul. Les brouillons ne comptent pas, sauf [avecBrouillons].
List<CpaLigneBalanceColonnes> cpaBalanceColonnes(Iterable<CpaFiche> comptes, Iterable<CpaFiche> ecritures,
    {String du = '', String au = '', bool masquerSoldes = false, bool avecBrouillons = false}) {
  final ouv = <String, List<int>>{}, mvt = <String, List<int>>{};
  for (final e in ecritures) {
    if (!avecBrouillons && e['statut'] == 'brouillon') continue;
    final j = _jour(e['date']);
    if (au.isNotEmpty && j.compareTo(au) > 0) continue;
    final avant = e['journal'] == 'AN' || (du.isNotEmpty && j.compareTo(du) < 0);
    final t = (avant ? ouv : mvt).putIfAbsent(_s(e['compte']), () => [0, 0]);
    t[0] += _c(_n(e['debit']));
    t[1] += _c(_n(e['credit']));
  }
  final vus = <String>{};
  final out = <CpaLigneBalanceColonnes>[];
  for (final c in trierPar(comptes.toList(), (c) => c['num'])) {
    final num = _s(c['num']);
    if (!vus.add(num)) continue;
    final o = ouv[num], m = mvt[num];
    if (o == null && m == null) continue;
    final l = CpaLigneBalanceColonnes(num, _s(c['libelle']), _n(c['classe']).toInt(), (o?[0] ?? 0) / 100, (o?[1] ?? 0) / 100, (m?[0] ?? 0) / 100, (m?[1] ?? 0) / 100);
    if (masquerSoldes && l.solde) continue;
    out.add(l);
  }
  return out;
}

class CpaTrancheFournisseur {
  const CpaTrancheFournisseur(this.libelle, this.nb, this.montant);
  final String libelle;
  final int nb;
  final double montant;
}

/// Le reste à payer d'une facture fournisseur : son montant moins ce qui est déjà réglé ; zéro si elle est payée.
double cpaResteFournisseur(Map<String, Object?> f) {
  if (f['statutPaiement'] == 'payee') return 0;
  final reste = _n(f['montantFacture'] ?? f['montantTTC']) - _n(f['montantPaye']);
  return reste > 0 ? reste : 0;
}

/// La balance âgée des FOURNISSEURS, lue sur les factures fournisseurs non soldées : « Non échu » (échéance à venir), puis l'ancienneté du retard par tranche
/// (mêmes bornes que la balance âgée des clients), et « Échéance non renseignée » quand la facture n'en porte pas (jamais classée d'office).
List<CpaTrancheFournisseur> cpaBalanceAgeeFournisseurs(Iterable<Map<String, Object?>> factures, DateTime auj, {int borne1 = 30, int borne2 = 90}) {
  final milieu = ((borne1 + borne2) / 2).round();
  final libelles = ['Non échu', 'Échu depuis moins de $borne1 jours', 'Échu depuis $borne1 à $milieu jours', 'Échu depuis $milieu à $borne2 jours', 'Échu depuis plus de $borne2 jours', 'Échéance non renseignée'];
  final nb = List<int>.filled(6, 0);
  final mt = List<double>.filled(6, 0);
  for (final f in factures) {
    if (_s(f['statut']).isNotEmpty && f['statut'] != 'actif') continue;
    final reste = cpaResteFournisseur(f);
    if (reste <= 0) continue;
    final e = DateTime.tryParse(_jour(f['echeance']));
    final int i;
    if (e == null) {
      i = 5;
    } else {
      final j = cpaJoursEntre(f['echeance'], auj);
      i = j <= 0 ? 0 : (j < borne1 ? 1 : (j < milieu ? 2 : (j < borne2 ? 3 : 4)));
    }
    nb[i]++;
    mt[i] += reste;
  }
  return [for (var i = 0; i < 6; i++) CpaTrancheFournisseur(libelles[i], nb[i], mt[i])];
}

// ---------------------------------------------------------------------------------------------------------------------------------------------------
// 5. ANALYTIQUE : recettes par service de ligne, clés de répartition, marge
// ---------------------------------------------------------------------------------------------------------------------------------------------------

/// Les recettes FACTURÉES par SERVICE de chaque ligne de facture ([serviceDeLigne] : `LecteurFactures.serviceDeLigne`), sur les factures actives, hors
/// proforma, dont la date tombe dans [exercice] (et dans [du]..[au] si posés). Tri : du plus grand au plus petit.
List<({String service, double recettes, int lignes})> cpaRecettesParService(Iterable<Map<String, Object?>> factures, String Function(Map<String, Object?> ligne, Map<String, Object?> facture) serviceDeLigne,
    {int? exercice, String du = '', String au = ''}) {
  final m = <String, (double, int)>{};
  for (final f in factures) {
    if ((_s(f['statut']).isNotEmpty && f['statut'] != 'actif') || f['proforma'] == true) continue;
    final j = _jour(f['date']);
    if (exercice != null && cpaAnnee(f['date']) != exercice) continue;
    if ((du.isNotEmpty && j.compareTo(du) < 0) || (au.isNotEmpty && j.compareTo(au) > 0)) continue;
    for (final l in (f['lignes'] as List? ?? const [])) {
      if (l is! Map) continue;
      final ligne = l.cast<String, Object?>();
      final s = serviceDeLigne(ligne, f);
      final a = m[s] ?? (0.0, 0);
      m[s] = (a.$1 + _n(ligne['montant']), a.$2 + 1);
    }
  }
  final out = [for (final e in m.entries) (service: e.key, recettes: e.value.$1, lignes: e.value.$2)];
  out.sort((a, b) => b.recettes.compareTo(a.recettes));
  return out;
}

/// Les services rattachés à un centre analytique : le champ `services` de sa fiche (liste, ou texte séparé par « ; »). Sans rattachement saisi, le centre
/// reçoit le service qui porte son code ou son libellé.
Set<String> cpaServicesDuCentre(CpaFiche centre) {
  final v = centre['services'];
  final l = v is List ? v.map(_s) : _s(v).split(';');
  final s = {for (final x in l) if (normaliser(x).isNotEmpty) normaliser(x)};
  return s.isNotEmpty ? s : {normaliser(centre['code']), normaliser(centre['libelle'])};
}

/// La clé de répartition d'un centre de SUPPORT : `{code du centre d'exploitation : pourcentage}` (champ `cleRepartition` de sa fiche). Vide : aucune clé.
Map<String, double> cpaCleRepartition(CpaFiche centre) {
  final v = centre['cleRepartition'];
  return v is Map ? {for (final e in v.entries) if (_n(e.value) != 0) '${e.key}': _n(e.value)} : const {};
}

/// Le refus nommé d'une clé de répartition, ou `null` : des pourcentages positifs, vers des centres d'exploitation connus, dont la somme fait 100.
String? cpaControlerCleRepartition(Map<String, num> cle, Iterable<CpaFiche> centres) {
  if (cle.isEmpty) return null;
  final exploitation = {for (final c in centres) if (c['type'] != 'support') _s(c['code'])};
  for (final e in cle.entries) {
    if (e.value < 0) return 'CLE_REPARTITION_INVALIDE : un pourcentage de répartition ne peut pas être négatif (centre ${e.key}).';
    if (!exploitation.contains(e.key)) return 'CLE_REPARTITION_INVALIDE : « ${e.key} » n’est pas un centre d’exploitation actif.';
  }
  final somme = cle.values.fold<int>(0, (a, v) => a + _c(v));
  if (somme != 10000) return 'CLE_REPARTITION_INVALIDE : la somme des pourcentages fait ${nombre(somme / 100)} %, elle doit faire 100 %.';
  return null;
}

class CpaMargeCentre {
  const CpaMargeCentre(this.code, this.libelle, this.type, this.recettes, this.chargesDirectes, this.chargesIndirectes);
  final String code, libelle, type;
  final double recettes, chargesDirectes, chargesIndirectes;
  double get marge => recettes - chargesDirectes - chargesIndirectes;

  /// Le taux de marge en %, `null` sans recette (« non calculable » n'est pas zéro).
  int? get taux => recettes != 0 ? arrondiJs(marge / recettes * 100).toInt() : null;
}

/// La MARGE PAR CENTRE d'exploitation : recettes des services rattachés ([recettes], par service) − charges directes (débits de classe 6 portés par le centre)
/// − charges INDIRECTES (charges des centres de support, réparties par leur clé). Ce qui ne se répartit pas est rendu à part, jamais noyé : charges de support
/// sans clé, charges sans centre, recettes d'un service rattaché à aucun centre.
({List<CpaMargeCentre> centres, double supportNonReparti, double chargesSansCentre, List<({String service, double recettes})> recettesNonRattachees}) cpaMargesParCentre({
  required Iterable<CpaFiche> centres,
  required Iterable<CpaFiche> ecritures,
  required Iterable<({String service, double recettes, int lignes})> recettes,
}) {
  final l = centres.toList();
  final codes = {for (final c in l) _s(c['code'])};
  final charges = <String, double>{};
  var sansCentre = 0.0;
  for (final e in ecritures) {
    if (e['statut'] == 'brouillon' || !_s(e['compte']).startsWith('6')) continue;
    final net = _n(e['debit']) - _n(e['credit']);
    final cc = _s(e['centreCout']);
    if (codes.contains(cc)) {
      charges[cc] = (charges[cc] ?? 0) + net;
    } else {
      sansCentre += net;
    }
  }
  final indirectes = <String, double>{};
  var nonReparti = 0.0;
  for (final c in l) {
    if (c['type'] != 'support') continue;
    final total = charges[_s(c['code'])] ?? 0;
    final cle = cpaCleRepartition(c);
    if (cle.isEmpty || cpaControlerCleRepartition(cle, l) != null) {
      nonReparti += total;
      continue;
    }
    for (final e in cle.entries) {
      indirectes[e.key] = (indirectes[e.key] ?? 0) + total * e.value / 100;
    }
  }
  final parService = {for (final r in recettes) normaliser(r.service): r};
  final pris = <String>{};
  final out = <CpaMargeCentre>[];
  for (final c in l) {
    if (c['type'] == 'support') continue;
    var rec = 0.0;
    for (final s in cpaServicesDuCentre(c)) {
      final r = parService[s];
      if (r != null && pris.add(s)) rec += r.recettes;
    }
    final code = _s(c['code']);
    out.add(CpaMargeCentre(code, _s(c['libelle']), _s(c['type']), rec, charges[code] ?? 0, indirectes[code] ?? 0));
  }
  return (
    centres: out,
    supportNonReparti: nonReparti,
    chargesSansCentre: sansCentre,
    recettesNonRattachees: [for (final r in recettes) if (!pris.contains(normaliser(r.service))) (service: r.service, recettes: r.recettes)],
  );
}

// ---------------------------------------------------------------------------------------------------------------------------------------------------
// 4. REGISTRE DE L'AIB : à reverser (dette envers l'État) et déductible (AIB subi, créance sur l'État), tous flux confondus
// ---------------------------------------------------------------------------------------------------------------------------------------------------

const String cpaAibAReverser = 'a_reverser';
const String cpaAibDeductible = 'deductible';

/// (identifiant, libellé) des deux types d'AIB du registre.
const List<(String, String)> cpaTypesAib = [(cpaAibAReverser, 'À reverser (dette envers l’État)'), (cpaAibDeductible, 'Déductible (AIB subi, créance sur l’État)')];

String cpaLibelleTypeAib(Object? t) => cpaTypesAib.where((x) => x.$1 == t).firstOrNull?.$2 ?? '${t ?? ''}';

/// Le REGISTRE de l'AIB, une ligne par opération, au TAUX SAISI de l'opération (décision du 01/12/2026 : ni barème ni taux codé) :
/// * factures fournisseurs : la RETENUE opérée par la clinique (à reverser) et l'AIB FACTURÉ par le fournisseur (déductible) ;
/// * factures aux tiers payeurs ÉMISES : l'AIB que la clinique a AJOUTÉ à sa facture (à reverser) ou que l'ASSUREUR a RETENU au règlement (déductible, § 3) ;
/// * bulletins de paie : l'AIB retenu sur les salaires (à reverser).
/// Chaque ligne porte : `type`, `flux`, `date`, `mois` (`AAAA-MM`), `tiers`, `ifu` (vide s'il n'est pas connu : il n'est jamais exigé), `reference`, `base`, `taux`, `montant`.
List<CpaFiche> cpaRegistreAib({
  Iterable<Map<String, Object?>> facturesFournisseurs = const [],
  Iterable<Map<String, Object?>> facturesTiers = const [],
  Iterable<Map<String, Object?>> bulletins = const [],
  String Function(Map<String, Object?> facture)? ifuFournisseur,
  String Function(Map<String, Object?> bulletin)? ifuAgent,
}) {
  final out = <CpaFiche>[];
  void ligne(String type, String flux, Object? date, Object? tiers, Object? ifu, Object? reference, Object? base, Object? taux, num montant) {
    if (montant.round() == 0) return;
    final j = _jour(date);
    out.add({
      'type': type,
      'typeLibelle': cpaLibelleTypeAib(type),
      'flux': flux,
      'date': j,
      'mois': j.length >= 7 ? j.substring(0, 7) : '',
      'tiers': _s(tiers),
      'ifu': _s(ifu),
      'reference': _s(reference),
      'base': base == null ? null : _n(base),
      'taux': taux,
      'montant': montant.round(),
    });
  }

  bool actif(Map<String, Object?> f) => _s(f['statut']).isEmpty || f['statut'] == 'actif';
  for (final f in facturesFournisseurs) {
    if (!actif(f)) continue;
    final ifu = ifuFournisseur == null ? _s(f['fournisseurIfu']) : ifuFournisseur(f);
    final r = f['retenueAib'], s = f['aibSubi'];
    if (r is Map) ligne(cpaAibAReverser, 'Retenue sur prestation de service', r['date'] ?? f['date'], f['fournisseurNom'], ifu, f['reference'], r['base'], r['taux'], _n(r['montant']));
    if (s is Map) ligne(cpaAibDeductible, 'AIB facturé par un fournisseur', s['date'] ?? f['date'], f['fournisseurNom'], ifu, f['reference'], s['base'], s['taux'], _n(s['montant']));
  }
  for (final f in facturesTiers) {
    if (!actif(f) || _n(f['aibMontant']) <= 0) continue;
    final retenu = tiersModeDe(f['modeMontantDu']) == tiersModeAibSoustrait;
    ligne(retenu ? cpaAibDeductible : cpaAibAReverser, retenu ? 'AIB retenu par un assureur' : 'AIB ajouté à une facture à un tiers payeur', f['date'],
        f['tiersNom'] ?? f['acheteurNom'], f['acheteurIfu'], f['numero'], f['montantHT'], f['aibTaux'], _n(f['aibMontant']));
  }
  for (final b in bulletins) {
    if (!actif(b) || _n(b['aib']) <= 0) continue;
    final date = _s(b['datePaiement']).isNotEmpty
        ? b['datePaiement']
        : '${_n(b['annee']).toInt().toString().padLeft(4, '0')}-${_n(b['mois']).toInt().toString().padLeft(2, '0')}-01';
    ligne(cpaAibAReverser, 'Retenue sur salaire', date, b['employe'], ifuAgent == null ? _s(b['ifu']) : ifuAgent(b), b['reference'], _n(b['brut']) - _n(b['sanction']), b['aibTaux'], _n(b['aib']));
  }
  out.sort((a, b) => '${b['date']}'.compareTo('${a['date']}'));
  return out;
}

/// Le registre filtré : [mois] (`AAAA-MM`), [type], [tiers] (nom ou IFU, sans casse ni accents), [taux] saisi. Un filtre vide ne filtre pas.
List<CpaFiche> cpaFiltrerRegistreAib(Iterable<CpaFiche> lignes, {String mois = '', String type = '', String tiers = '', String taux = ''}) {
  final q = normaliser(tiers);
  final t = num.tryParse(taux.replaceAll(',', '.').replaceAll('%', '').trim());
  return [
    for (final l in lignes)
      if ((mois.isEmpty || l['mois'] == mois) &&
          (type.isEmpty || l['type'] == type) &&
          (q.isEmpty || normaliser(l['tiers']).contains(q) || normaliser(l['ifu']).contains(q)) &&
          (t == null || _n(l['taux']) == t))
        l
  ];
}

/// L'ÉTAT DÉCLARATIF MENSUEL de l'AIB du mois [mois] (`AAAA-MM`) : les opérations à reverser et les opérations déductibles, avec leurs totaux. Les deux totaux
/// sont rendus SÉPARÉMENT : la compensation de l'un par l'autre relève de la déclaration, elle n'est pas calculée ici.
({String mois, List<CpaFiche> aReverser, List<CpaFiche> deductible, int totalAReverser, int totalDeductible}) cpaEtatAibMensuel(Iterable<CpaFiche> registre, String mois) {
  final a = [for (final l in registre) if (l['mois'] == mois && l['type'] == cpaAibAReverser) l];
  final d = [for (final l in registre) if (l['mois'] == mois && l['type'] == cpaAibDeductible) l];
  int tot(List<CpaFiche> l) => l.fold<int>(0, (s, x) => s + _n(x['montant']).round());
  return (mois: mois, aReverser: a, deductible: d, totalAReverser: tot(a), totalDeductible: tot(d));
}

/// Les lignes d'une ATTESTATION INDIVIDUELLE DE RETENUE : les retenues opérées par la clinique sur le tiers [tiers] (à reverser), sur [exercice] (ou [mois]).
List<CpaFiche> cpaAttestationRetenueAib(Iterable<CpaFiche> registre, String tiers, {int? exercice, String mois = ''}) => [
      for (final l in registre)
        if (l['type'] == cpaAibAReverser &&
            normaliser(l['tiers']) == normaliser(tiers) &&
            (mois.isEmpty || l['mois'] == mois) &&
            (exercice == null || cpaAnnee(l['date']) == exercice))
          l
    ];

/// L'origine des écritures de reversement de l'AIB : elle sert à retrouver ce qui est déjà reversé pour un mois.
const String cpaOrigineReversementAib = 'Automatique — Reversement AIB';

/// Ce qui est DÉJÀ reversé pour le mois [mois] : la somme des débits du compte d'AIB retenu portés par les pièces de reversement actives de ce mois.
int cpaAibDejaReverse(Iterable<CpaFiche> ecrituresActives, String mois) => ecrituresActives
    .where((e) => e['origine'] == cpaOrigineReversementAib && e['aibMois'] == mois)
    .fold<int>(0, (s, e) => s + _n(e['debit']).round());

/// Le journal d'un règlement selon son compte de trésorerie : celui dont ce compte est la contrepartie au référentiel (banque : BQE, journal des dépenses de
/// banque ; caisse : CAI), sinon OD.
String cpaJournalDuReglement(String compteTresorerie) {
  final j = cpaJournaux.where((x) => x.$3 == compteTresorerie).toList();
  if (j.isEmpty) return 'OD';
  return j.any((x) => x.$1 == 'BQE') ? 'BQE' : j.first.$1;
}

/// LE PAIEMENT DE L'AIB À L'ÉTAT, COMPTABILISÉ : une pièce équilibrée en BROUILLON (le comptable relit puis valide) — débit du compte de l'AIB retenu
/// [compteRetenu] (la dette s'éteint), crédit du compte de trésorerie [compteTresorerie] choisi par l'agent. Refus nommés : `AIB_REVERSEMENT_MONTANT`,
/// `AIB_REVERSEMENT_COMPTE`, `AIB_REVERSEMENT_DATE`, exercice clos (garde des écritures), déséquilibre (RG-10, rejoué sur le résultat).
/// [toutes] : toutes les écritures, archivées comprises (numérotation).
List<CpaFiche> cpaEcrituresReversementAib({
  required String mois,
  required num montant,
  required String date,
  required String compteRetenu,
  required String compteTresorerie,
  required Iterable<CpaFiche> toutes,
  Iterable<CpaFiche> exercices = const [],
  Iterable<CpaFiche> comptes = const [],
  String reference = '',
  String? echeanceId,
}) {
  if (montant <= 0 || montant != montant.roundToDouble()) {
    throw const CpaRefus('AIB_REVERSEMENT_MONTANT : le montant reversé doit être un nombre entier de francs, supérieur à zéro.', 'Saisir le montant payé à l’État.');
  }
  if (compteRetenu.trim().isEmpty || compteTresorerie.trim().isEmpty || compteRetenu == compteTresorerie) {
    throw const CpaRefus('AIB_REVERSEMENT_COMPTE : le compte de l’AIB retenu et le compte de trésorerie du paiement sont obligatoires, et distincts.',
        'Choisir le compte de trésorerie ; le compte de l’AIB retenu se règle aux Paramètres de l’AIB.');
  }
  final an = cpaAnnee(date);
  if (an == null) throw const CpaRefus('AIB_REVERSEMENT_DATE : la date du paiement est illisible.', 'Choisir une date au format JJ/MM/AAAA.');
  final garde = cpaGardeEcriture(date, exercices: exercices);
  if (garde != null) throw CpaRefus('Écriture refusée.', garde);
  final journal = cpaJournalDuReglement(compteTresorerie);
  final numero = cpaNumeroPiece(journal, an, toutes);
  final base = <String, Object?>{
    'numero': numero,
    'date': _jour(date),
    'journal': journal,
    'journalLibelle': cpaJournalLibelle(journal),
    'libelle': 'Reversement de l’AIB à l’État — $mois',
    'piece': reference,
    'origine': cpaOrigineReversementAib,
    'statut': 'brouillon',
    'aibMois': mois,
    if (echeanceId != null) 'echeanceId': echeanceId,
  };
  final lignes = [
    {...base, 'compte': compteRetenu, 'compteLibelle': cpaCompteLibelle(compteRetenu, comptes: comptes), 'debit': montant, 'credit': 0},
    {...base, 'compte': compteTresorerie, 'compteLibelle': cpaCompteLibelle(compteTresorerie, comptes: comptes), 'debit': 0, 'credit': montant},
  ];
  cpaExigerEquilibre(lignes, origine: 'Reversement de l’AIB');
  return lignes;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------------
// COMPTE DE TRÉSORERIE PAR MODE DE RÈGLEMENT (précision de la Direction, 06/12/2026)
// ---------------------------------------------------------------------------------------------------------------------------------------------------

/// Le paramètre daté qui dit QUEL compte de trésorerie reçoit un règlement selon son mode (virement, chèque, espèces, Mobile Money, TPE…).
const String cpaCleComptesTresorerieParMode = 'comptabilite.comptesTresorerieParMode';

/// Le compte des modes sans ligne propre (« * ») : le compte « Banque » déjà câblé.
const String cpaCompteTresorerieAttente = '521100';

/// LA CORRESPONDANCE PAR DÉFAUT (référentiel SYSCOHADA de la Direction, 07/12/2026, À VALIDER PAR LE COMPTABLE) : espèces 571 ; chèque reçu 513 (chèques à encaisser,
/// puis 521 à la remise) ; TPE 515 (puis 521 à la télécollecte) ; Mobile Money 55x, un sous-compte par opérateur (MTN, Moov, Celtiis ; les codes de mode `mtn` et `moov`
/// d'avant les versements y vont aussi) ; virement 521. Un poste déjà installé garde la version semée avant (une version de paramètre ne s'écrase jamais).
const String cpaComptesTresorerieParModeDefaut =
    'especes=571100 ; cheque=513000 ; tpe=515000 ; mobile_money=552000 ; mtn=552100 ; moov=552200 ; celtiis=552300 ; virement=521100 ; *=$cpaCompteTresorerieAttente';

/// Lit la correspondance saisie (« mode=compte ; mode=compte », « * » pour tous les autres modes) : codes de mode normalisés → numéro de compte.
Map<String, String> cpaLireComptesTresorerieParMode(Object? valeur) {
  final m = <String, String>{};
  for (final part in _s(valeur).split(RegExp(r'[;\n]'))) {
    final i = part.indexOf('=');
    if (i <= 0) continue;
    final mode = part.substring(0, i).trim(), compte = part.substring(i + 1).trim();
    if (compte.isNotEmpty) m[mode == '*' ? '*' : normaliser(mode)] = compte;
  }
  return m;
}

/// Le refus nommé d'une correspondance saisie, ou `null` : chaque ligne s'écrit « mode=compte », le compte a six chiffres et, si [comptes] (le plan actif) est
/// donné, il y figure en classe 5.
String? cpaControlerComptesTresorerieParMode(Object? valeur, {Iterable<CpaFiche> comptes = const []}) {
  final plan = {for (final c in comptes) _s(c['num'])};
  for (final part in _s(valeur).split(RegExp(r'[;\n]'))) {
    if (part.trim().isEmpty) continue;
    final i = part.indexOf('=');
    final compte = i <= 0 ? '' : part.substring(i + 1).trim();
    if (i <= 0 || !RegExp(r'^\d{6}$').hasMatch(compte)) {
      return 'COMPTE_TRESORERIE_MODE_INVALIDE : « ${part.trim()} » ne se lit pas. Écrire « mode=compte » (compte à six chiffres), les lignes séparées par « ; ».';
    }
    if (!compte.startsWith('5') || (plan.isNotEmpty && !plan.contains(compte))) {
      return 'COMPTE_TRESORERIE_MODE_INVALIDE : le compte $compte n’est pas un compte de trésorerie (classe 5) du plan comptable actif.';
    }
  }
  return null;
}

/// LE COMPTE DE TRÉSORERIE D'UN RÈGLEMENT selon son [mode] : la ligne du mode dans [valeur] (le paramètre [cpaCleComptesTresorerieParMode] à la date de
/// l'opération), sinon la ligne « * », sinon le compte d'attente. Toute écriture de règlement (encaissement d'un assureur, d'un tiers payeur, opération de
/// caisse ou de banque) lit ce compte ici, jamais un numéro écrit dans le code.
String cpaCompteTresorerieDuMode(Object? valeur, Object? mode) {
  final m = cpaLireComptesTresorerieParMode(valeur);
  return m[normaliser(mode)] ?? m['*'] ?? cpaCompteTresorerieAttente;
}
