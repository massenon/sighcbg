/// LE RÉFÉRENTIEL COMPTABLE SYSCOHADA (Direction, 07/12/2026 ; texte transmis NON SIGNÉ par le comptable) — `docs/prd/DECISIONS-2026-11-21.md`, section « Référentiel
/// comptable SYSCOHADA ». Statut : DÉFAUTS PARAMÉTRABLES, À VALIDER PAR LE COMPTABLE.
///
/// Chaque compte d'un RÔLE comptable (créance patient, créance compagnie, créance litigieuse, perte sur créance, stock, remise en banque…) est un réglage DATÉ du registre
/// des paramètres (famille `comptabilite`, `parametres/definitions.dart`), semé en base, synchronisé, modifiable aux Paramètres par une nouvelle version : la valeur en
/// vigueur se LIT en base ([cpaReglageEnVigueur]) ; les constantes `…Graine` ci-dessous ne sont que la graine (principe 4 de CLAUDE.md). Une version de plus ne réécrit
/// AUCUNE écriture déjà passée : elle s'applique aux pièces qui naissent après.
///
/// Contenu : les comptes par rôle ([CpaComptesSyscohada]) ; les comptes à créer au plan ([cpaComptesAbsentsDuPlan]) ; la correspondance des codes de journal
/// ([cpaCodeJournalDocumente]) ; le gabarit de l'export Sage Saari ([cpaExportSage]) ; l'intangibilité d'une écriture validée ([cpaGardeEcritureValidee]) ; la remise
/// en banque des chèques et la télécollecte du TPE ([cpaEcrituresRemiseEnBanque]) ; la concordance des créances d'assurance écrites avant le référentiel
/// ([cpaConcordanceCreancesCompagnie]).
library;

import '../format/js.dart';
import '../format/recherche.dart' show normaliser;
import '../parametres/listes_reference.dart';
import '../parametres/parametres.dart' show adopteALInstallation;
import 'cpa_ecritures.dart';
import 'cpa_referentiels.dart';
import 'cpa_v2.dart';

double _n(Object? v) => nombreOuZero(v);
String _s(Object? v) => v == null ? '' : '$v'.trim();
String _jour(Object? d) {
  final s = _s(d);
  return s.length > 10 ? s.substring(0, 10) : s;
}

/// La mention portée partout où un compte du référentiel est montré tant que le comptable ne l'a pas confirmé.
const String cpaMentionAValiderComptable = 'Défaut du référentiel SYSCOHADA de la Direction : à valider par le comptable.';

/// La source des comptes VALIDÉS par le comptable (Direction et comptable, 07/12/2026, `DECISIONS-2026-11-21.md`, « Comptes validés par le comptable ») : le statut du
/// paramètre est « Validé ». Une nouvelle version datée reste possible.
const String cpaSourceComptesValides = 'Comptes validés par le comptable';

/// La source des comptes ADOPTÉS par la Direction le 08/12/2026 (registre VC-01, VC-02, VC-07, VC-08 ; `DECISIONS-2026-11-21.md`, « Validations du 08/12/2026 ») :
/// valeur en vigueur, la contresignature du comptable reste à recueillir (la Direction ne signe pas à sa place).
/// RD-N77 (09/12/2026) : la date d'adoption est une donnée de la version ([cpaAdopteLe], `DefinitionParametre.adopteLe`), jamais écrite dans ce texte.
const String cpaSourceAdopteDirection = 'Adopté par la Direction, à contresigner par le comptable';

/// La MARQUE d'adoption par la Direction des comptes de [cpaSourceAdopteDirection] : la date est celle de l'installation, écrite dans la version 0 semée (décision de
/// l'utilisateur du 10/12/2026).
const String cpaAdopteLe = adopteALInstallation;

/// La source des définitions de paramètres de ce référentiel (écran des Paramètres).
const String cpaSourceReferentielSyscohada ='Référentiel SYSCOHADA transmis par la Direction, non signé par le comptable : défaut à valider par le comptable';

/// Le réglage TEXTE [cle] en vigueur aujourd'hui (registre des paramètres branché par le poste), ou `null` hors registre (domaine seul : la graine s'applique alors).
Object? cpaReglageEnVigueur(String cle) {
  try {
    return ListesReference.texte(cle);
  } catch (_) {
    return null;
  }
}

// ---------------------------------------------------------------------------------------------------------------------------------------------------
// LES COMPTES PAR RÔLE
// ---------------------------------------------------------------------------------------------------------------------------------------------------

const String cpaCleCompteCreancePatient = 'comptabilite.compteCreancePatient';
const String cpaCleCompteCreanceCompagnie = 'comptabilite.compteCreanceCompagnie';
const String cpaCleCompteCreanceLitigieuse = 'comptabilite.compteCreanceLitigieuse';
const String cpaCleComptePerteCreance = 'comptabilite.comptePerteCreance';
const String cpaCleComptePerteCreanceHao = 'comptabilite.comptePerteCreanceHao';
const String cpaCleCompteBanqueRemise = 'comptabilite.compteBanqueRemise';
const String cpaCleCompteCommissionTpe = 'comptabilite.compteCommissionTpe';
const String cpaCleCompteStock = 'comptabilite.compteStock';
const String cpaCleCompteVariationStock = 'comptabilite.compteVariationStock';
const String cpaCleComptePerteStock = 'comptabilite.comptePerteStock';

/// LA CAUTION D'HOSPITALISATION (arbitrage de clôture de la Direction, 07/12/2026) : encaissement = débit de la trésorerie du mode, crédit 4191 (clients, avances et acomptes
/// reçus) ; à la sortie, 4191 au débit en déduction de la créance du patient (411110). Paramètre daté, à valider par le comptable.
const String cpaCleCompteCaution = 'comptabilite.compteCaution';
const String cpaCompteCautionGraine = '419100';

/// LES REMISES ACCORDÉES (Direction, 08/12/2026) : le compte des rabais, remises et ristournes accordés (709, SYSCOHADA), PROPOSÉ, à valider par le comptable. Le traitement
/// (ce compte, ou la déduction directe du 706) est le paramètre `comptabilite.remisesTraitement`.
const String cpaCleCompteRemisesAccordees = 'comptabilite.compteRemisesAccordees';
const String cpaCompteRemisesAccordeesGraine = '709000';

/// Le type de versement et la catégorie d'opération de caisse de la caution (même code que `hosCategorieCaution`).
const String cpaTypeCaution = 'caution_hospitalisation';

/// Les GRAINES du référentiel (07/12/2026), à valider par le comptable. Les deux créances clients : un rôle par compte (411110 patient, 411120 compagnie) ; avant le
/// référentiel, la part assurée s'écrivait au 411110 (voir [cpaConcordanceCreancesCompagnie]).
const String cpaCompteCreancePatientGraine = '411110';
const String cpaCompteCreanceCompagnieGraine = '411120';
const String cpaCompteCreanceLitigieuseGraine = '416100';
const String cpaComptePerteCreanceGraine = '651100';
const String cpaComptePerteCreanceHaoGraine = '831000';
const String cpaCompteBanqueRemiseGraine = '521100';
const String cpaCompteCommissionTpeGraine = '631500';
const String cpaCompteStockGraine = '311000';
const String cpaCompteVariationStockGraine = '603201';
const String cpaComptePerteStockGraine = '603201';

/// Les comptes du référentiel EN VIGUEUR, rôle par rôle.
class CpaComptesSyscohada {
  const CpaComptesSyscohada({
    this.creancePatient = cpaCompteCreancePatientGraine,
    this.creanceCompagnie = cpaCompteCreanceCompagnieGraine,
    this.creanceLitigieuse = cpaCompteCreanceLitigieuseGraine,
    this.perteCreance = cpaComptePerteCreanceGraine,
    this.perteCreanceHao = cpaComptePerteCreanceHaoGraine,
    this.banqueRemise = cpaCompteBanqueRemiseGraine,
    this.commissionTpe = cpaCompteCommissionTpeGraine,
    this.stock = cpaCompteStockGraine,
    this.variationStock = cpaCompteVariationStockGraine,
    this.perteStock = cpaComptePerteStockGraine,
    this.caution = cpaCompteCautionGraine,
    this.remisesAccordees = cpaCompteRemisesAccordeesGraine,
  });

  /// Les rabais, remises et ristournes accordés (709) : débité de la remise au premier encaissement, le 706 portant alors le brut.
  final String remisesAccordees;

  /// La caution d'hospitalisation (4191) : créditée à l'encaissement, débitée à la sortie en déduction de la créance du patient.
  final String caution;

  /// Créance PATIENT (part du patient constatée en créance : régularisation d'un rejet reporté sur lui).
  final String creancePatient;

  /// Créance COMPAGNIE (part assurée, du premier versement de la facture jusqu'au règlement de la compagnie).
  final String creanceCompagnie;

  /// Créance LITIGIEUSE (4161) : un rejet de la compagnie en recours ou en litige.
  final String creanceLitigieuse;

  /// Perte sur créance COURANTE (6511).
  final String perteCreance;

  /// Perte sur créance HORS ACTIVITÉS ORDINAIRES (831) : seulement sur décision explicite, tracée, de la Direction.
  final String perteCreanceHao;

  /// La banque qui reçoit la remise des chèques (513 → 521) et la télécollecte du TPE (515 → 521).
  final String banqueRemise;

  /// La commission de la télécollecte (631).
  final String commissionTpe;

  /// Le stock (31/32) crédité par une perte ou un manquant d'inventaire.
  final String stock;

  /// La variation de stock (603) de l'inventaire.
  final String variationStock;

  /// La charge d'une perte, casse ou péremption de stock (arbitrage de clôture de la Direction, 07/12/2026) : 6031 / 6032 (variation des stocks) contre 31 / 32, ou 658 (charges
  /// diverses) au choix du comptable ; JAMAIS 651100 (perte sur créance). À valider par le comptable.
  final String perteStock;

  /// Les comptes EN VIGUEUR : [valeur] lit un réglage par sa clé ; vide ou absent, la graine.
  factory CpaComptesSyscohada.depuis(Object? Function(String cle) valeur) {
    String lire(String cle, String graine) {
      final v = _s(valeur(cle));
      return v.isEmpty ? graine : v;
    }

    return CpaComptesSyscohada(
      creancePatient: lire(cpaCleCompteCreancePatient, cpaCompteCreancePatientGraine),
      creanceCompagnie: lire(cpaCleCompteCreanceCompagnie, cpaCompteCreanceCompagnieGraine),
      creanceLitigieuse: lire(cpaCleCompteCreanceLitigieuse, cpaCompteCreanceLitigieuseGraine),
      perteCreance: lire(cpaCleComptePerteCreance, cpaComptePerteCreanceGraine),
      perteCreanceHao: lire(cpaCleComptePerteCreanceHao, cpaComptePerteCreanceHaoGraine),
      banqueRemise: lire(cpaCleCompteBanqueRemise, cpaCompteBanqueRemiseGraine),
      commissionTpe: lire(cpaCleCompteCommissionTpe, cpaCompteCommissionTpeGraine),
      stock: lire(cpaCleCompteStock, cpaCompteStockGraine),
      variationStock: lire(cpaCleCompteVariationStock, cpaCompteVariationStockGraine),
      perteStock: lire(cpaCleComptePerteStock, cpaComptePerteStockGraine),
      caution: lire(cpaCleCompteCaution, cpaCompteCautionGraine),
      remisesAccordees: lire(cpaCleCompteRemisesAccordees, cpaCompteRemisesAccordeesGraine),
    );
  }

  /// Les comptes du registre des paramètres (version du jour) ; hors registre, les graines.
  static CpaComptesSyscohada enVigueur() => CpaComptesSyscohada.depuis(cpaReglageEnVigueur);
}

/// UN RÔLE du référentiel : sa clé de paramètre, ce qu'il désigne, sa graine, le libellé proposé au plan s'il faut créer le compte, son journal usuel.
class CpaRoleSyscohada {
  const CpaRoleSyscohada(this.cle, this.role, this.graine, this.libellePropose, this.journal, {this.valide = false});
  final String cle, role, graine, libellePropose, journal;

  /// Le compte a été VALIDÉ par le comptable (07/12/2026) : sa définition porte [cpaSourceComptesValides] (statut « Validé »).
  final bool valide;
}

/// Les rôles dont le compte est validé par le comptable (07/12/2026).
const Set<String> cpaRolesValides = {
  cpaCleCompteCreancePatient,
  cpaCleCompteCreanceCompagnie,
  cpaCleCompteCreanceLitigieuse,
  cpaCleComptePerteCreance,
  cpaCleComptePerteCreanceHao,
  cpaCleCompteBanqueRemise,
  cpaCleComptePerteStock,
  cpaCleCompteCaution,
};

/// Les rôles dont le compte est ADOPTÉ par la Direction le 08/12/2026, à contresigner par le comptable (commission TPE 631500, stock 311000, variation de stock 603201,
/// remises accordées 709000).
const Set<String> cpaRolesAdoptes = {
  cpaCleCompteCommissionTpe,
  cpaCleCompteStock,
  cpaCleCompteVariationStock,
  cpaCleCompteRemisesAccordees,
};

/// Les rôles, dans l'ordre de l'écran et de la note (`docs/modifications/comptabilite-syscohada-07-12.md`).
const List<CpaRoleSyscohada> cpaRolesSyscohada = [
  CpaRoleSyscohada(cpaCleCompteCreancePatient, 'Créance patient (régularisation d’un rejet reporté sur le patient)', cpaCompteCreancePatientGraine, 'Clients — patients', 'VTE'),
  CpaRoleSyscohada(cpaCleCompteCreanceCompagnie, 'Créance compagnie d’assurance (part assurée)', cpaCompteCreanceCompagnieGraine, 'Clients — compagnies d’assurance', 'VTE'),
  CpaRoleSyscohada(cpaCleCompteCreanceLitigieuse, 'Créance litigieuse (rejet en recours ou en litige)', cpaCompteCreanceLitigieuseGraine, 'Créances litigieuses', 'OD'),
  CpaRoleSyscohada(cpaCleComptePerteCreance, 'Perte sur créance courante', cpaComptePerteCreanceGraine, 'Pertes sur créances clients', 'OD'),
  CpaRoleSyscohada(cpaCleComptePerteCreanceHao, 'Perte sur créance HAO (décision tracée de la Direction)', cpaComptePerteCreanceHaoGraine, 'Charges HAO constatées', 'OD'),
  CpaRoleSyscohada(cpaCleCompteBanqueRemise, 'Banque de la remise des chèques et de la télécollecte', cpaCompteBanqueRemiseGraine, 'Banque', 'BQ'),
  CpaRoleSyscohada(cpaCleCompteCommissionTpe, 'Commission de la télécollecte (TPE)', cpaCompteCommissionTpeGraine, 'Commissions sur cartes de crédit', 'BQ'),
  CpaRoleSyscohada(cpaCleCompteStock, 'Stock (médicaments et consommables)', cpaCompteStockGraine, 'Stock de médicaments', 'OD'),
  CpaRoleSyscohada(cpaCleCompteVariationStock, 'Variation de stock (inventaire)', cpaCompteVariationStockGraine, 'Variation des stocks de marchandises', 'OD'),
  CpaRoleSyscohada(cpaCleComptePerteStock, 'Perte, casse ou péremption de stock (6031 / 6032 contre 31 / 32, ou 658)', cpaComptePerteStockGraine, 'Variation des stocks de marchandises', 'OD'),
  CpaRoleSyscohada(cpaCleCompteCaution, 'Caution d’hospitalisation (4191 : crédit à l’encaissement, débit à la sortie en déduction du 411110)', cpaCompteCautionGraine,
      'Clients, avances et acomptes reçus', 'CAI'),
  CpaRoleSyscohada(cpaCleCompteRemisesAccordees, 'Rabais, remises et ristournes accordés (remise sur facture)', cpaCompteRemisesAccordeesGraine,
      'Rabais, remises et ristournes accordés', 'CAI'),
];

/// Le compte en vigueur d'un rôle, lu sur [comptes].
String cpaCompteDuRole(CpaComptesSyscohada comptes, String cle) => switch (cle) {
      cpaCleCompteCreancePatient => comptes.creancePatient,
      cpaCleCompteCreanceCompagnie => comptes.creanceCompagnie,
      cpaCleCompteCreanceLitigieuse => comptes.creanceLitigieuse,
      cpaCleComptePerteCreance => comptes.perteCreance,
      cpaCleComptePerteCreanceHao => comptes.perteCreanceHao,
      cpaCleCompteBanqueRemise => comptes.banqueRemise,
      cpaCleCompteCommissionTpe => comptes.commissionTpe,
      cpaCleCompteStock => comptes.stock,
      cpaCleCompteVariationStock => comptes.variationStock,
      cpaCleComptePerteStock => comptes.perteStock,
      cpaCleCompteCaution => comptes.caution,
      cpaCleCompteRemisesAccordees => comptes.remisesAccordees,
      _ => '',
    };

/// Le refus nommé d'un compte saisi pour le rôle [cle], ou `null` : six chiffres ; la classe attendue du rôle (4 pour les créances, 6 ou 8 pour les pertes, 5 pour la
/// banque, 3 pour le stock, 603 ou 658 pour la perte de stock).
String? cpaControlerCompteDuRole(String cle, Object? valeur) {
  final v = _s(valeur);
  if (!RegExp(r'^\d{6}$').hasMatch(v)) return 'COMPTE_REFERENTIEL_INVALIDE : « $v » n’est pas un numéro de compte à six chiffres.';
  final attendu = switch (cle) {
    cpaCleCompteCreancePatient || cpaCleCompteCreanceCompagnie || cpaCleCompteCreanceLitigieuse => const ['41'],
    cpaCleComptePerteCreance => const ['65'],
    cpaCleComptePerteCreanceHao => const ['83', '65'],
    cpaCleCompteBanqueRemise => const ['52'],
    cpaCleCompteCommissionTpe => const ['631'],
    cpaCleCompteStock => const ['31', '32'],
    cpaCleCompteVariationStock => const ['603'],
    cpaCleComptePerteStock => const ['6031', '6032', '658'],
    cpaCleCompteCaution => const ['419'],
    cpaCleCompteRemisesAccordees => const ['709', '706'],
    _ => const <String>[],
  };
  if (attendu.isNotEmpty && !attendu.any(v.startsWith)) {
    return 'COMPTE_REFERENTIEL_INVALIDE : le compte $v ne convient pas à ce rôle (attendu : ${attendu.map((x) => '$x…').join(' ou ')}).';
  }
  return null;
}

/// L'ÉCRITURE DE LA CAUTION À LA SORTIE (arbitrage de clôture, 07/12/2026) : la caution imputée sur la facture de sortie ([montant]) est débitée au compte de la caution (4191) en
/// déduction de la créance du patient (411110) : débit 411110 / crédit [comptePrestations] (la créance constatée sur la part que la caution règle), puis débit 4191 / crédit 411110
/// (la déduction). Quatre lignes, ÉQUILIBRÉES (RG-10) ; vide si [montant] n'est pas positif.
List<Map<String, Object?>> cpaLignesCautionSortie(num montant, {required String comptePrestations, Map<String, Object?> base = const {}, CpaComptesSyscohada? comptes}) {
  if (!(montant > 0)) return const [];
  final c = comptes ?? CpaComptesSyscohada.enVigueur();
  final m = montant.toDouble();
  return [
    {...base, 'compte': c.creancePatient, 'creancePatient': true, 'debit': m, 'credit': 0.0, 'cautionCreanceConstatee': true},
    {...base, 'compte': comptePrestations, 'debit': 0.0, 'credit': m},
    {...base, 'compte': c.caution, 'cautionImputee': true, 'debit': m, 'credit': 0.0},
    {...base, 'compte': c.creancePatient, 'creancePatient': true, 'debit': 0.0, 'credit': m, 'cautionDeduction': true},
  ];
}

/// LA PERTE DE STOCK SUIT LE STOCK (arbitrage de clôture, 07/12/2026) : 6031 contre un stock de marchandises (31), 6032 contre un stock de matières et fournitures (32). Le compte
/// de [perte] (paramètre `comptabilite.comptePerteStock`) est rapproché de la famille de [stock] quand le PLAN ([plan], numéros actifs) porte le compte jumeau (même sous-compte) ;
/// sinon il est gardé tel quel (aucun compte n'est créé en silence). Un compte 658 (choix du comptable) n'est jamais déplacé.
String cpaComptePerteStockPour(String perte, String stock, Set<String> plan) {
  if (!(perte.startsWith('6031') || perte.startsWith('6032'))) return perte;
  final famille = stock.startsWith('32') ? '2' : (stock.startsWith('31') ? '1' : '');
  if (famille.isEmpty || perte[3] == famille) return perte;
  final jumeau = '603$famille${perte.substring(4)}';
  return plan.contains(jumeau) ? jumeau : perte;
}

/// Les libellés proposés des comptes de trésorerie de la correspondance par défaut (à créer au plan s'ils y manquent).
const Map<String, String> cpaLibellesTresorerieProposes = {
  '513000': 'Chèques à encaisser',
  '515000': 'Cartes de crédit à encaisser',
  '552000': 'Monnaie électronique — téléphone portable',
  '552100': 'Monnaie électronique — MTN',
  '552200': 'Monnaie électronique — Moov',
  '552300': 'Monnaie électronique — Celtiis',
  '521100': 'Banques locales',
  '571100': 'Caisse siège social',
};

/// LES COMPTES DU RÉFÉRENTIEL ABSENTS DU PLAN : ceux des rôles en vigueur ([comptes]) et de la correspondance mode → compte en vigueur ([comptesParMode]) que le plan
/// actif ([plan], fiches `comptes`) ne porte pas. Chaque fiche proposée est un COMPLÉMENT à créer par le geste de l'écran (`source` « Référentiel SYSCOHADA — à valider »),
/// jamais créé en silence. Le parent est la racine du plan la plus longue qui y figure.
List<CpaFiche> cpaComptesAbsentsDuPlan(Iterable<CpaFiche> plan, {CpaComptesSyscohada? comptes, Object? comptesParMode}) {
  final c = comptes ?? CpaComptesSyscohada.enVigueur();
  final nums = {for (final x in plan) if (x['statut'] != 'archive') _s(x['num'])};
  final voulus = <String, (String, String)>{};
  for (final r in cpaRolesSyscohada) {
    final n = cpaCompteDuRole(c, r.cle);
    if (n.isNotEmpty) voulus.putIfAbsent(n, () => (r.libellePropose, r.journal));
  }
  for (final n in cpaLireComptesTresorerieParMode(comptesParMode ?? cpaComptesTresorerieEnVigueur()).values) {
    voulus.putIfAbsent(n, () => (cpaLibellesTresorerieProposes[n] ?? 'Trésorerie', n.startsWith('57') ? 'CAI' : (n.startsWith('52') ? 'BQ' : 'OD')));
  }
  final out = <CpaFiche>[];
  for (final e in voulus.entries) {
    if (nums.contains(e.key) || !RegExp(r'^\d{6}$').hasMatch(e.key)) continue;
    String? parent;
    for (var k = e.key.length - 1; k >= 2; k--) {
      final p = e.key.substring(0, k);
      if (nums.contains(p)) {
        parent = p;
        break;
      }
    }
    out.add({
      'num': e.key,
      'libelle': e.value.$1,
      'classe': int.parse(e.key.substring(0, 1)),
      'journal': e.value.$2,
      'source': 'Référentiel SYSCOHADA — à valider',
      if (parent != null) 'parent': parent,
      'imputable': true,
      'aValider': cpaMentionAValiderComptable,
    });
  }
  out.sort((a, b) => '${a['num']}'.compareTo('${b['num']}'));
  return out;
}

/// Les RACINES du tableau de bord selon le référentiel en vigueur : la trésorerie porte aussi les chèques et cartes à encaisser (513, 515) et la monnaie électronique (55) ; la
/// créance des compagnies est le compte en vigueur ([CpaComptesSyscohada.creanceCompagnie]) et l'ancienne racine 4112 (411200). Une créance d'assureur écrite avant le
/// 07/12/2026 au compte devenu celui des patients se lit à l'état de concordance ([cpaConcordanceCreancesCompagnie]).
CpaRacines cpaRacinesDuReferentiel([CpaComptesSyscohada? comptes]) {
  final c = comptes ?? CpaComptesSyscohada.enVigueur();
  return CpaRacines(tresorerie: const ['571', '521', '513', '515', '55'], clients: const ['411'], clientsAssurances: [c.creanceCompagnie, '4112'], fournisseurs: const ['401']);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------------
// TRÉSORERIE PAR MODE
// ---------------------------------------------------------------------------------------------------------------------------------------------------

/// La correspondance mode → compte de trésorerie EN VIGUEUR (le paramètre [cpaCleComptesTresorerieParMode]) ; hors registre, la correspondance par défaut.
Object? cpaComptesTresorerieEnVigueur() => cpaReglageEnVigueur(cpaCleComptesTresorerieParMode) ?? cpaComptesTresorerieParModeDefaut;

/// Le compte d'un mode que la correspondance [valeur] nomme EXPRESSÉMENT (sans la ligne « * »), ou `null`. [modalite] : l'opérateur Mobile Money (MTN, Moov…) ou la
/// banque, cherché AVANT le mode (un sous-compte par opérateur).
String? cpaCompteTresorerieExplicite(Object? valeur, Object? mode, {Object? modalite}) {
  final m = cpaLireComptesTresorerieParMode(valeur);
  final op = normaliser(_s(modalite));
  if (op.isNotEmpty && m[op] != null) return m[op];
  return m[normaliser(_s(mode))];
}

/// Le compte de trésorerie d'un DÉCAISSEMENT (paiement fait par la clinique : AIB reversé, échéance) selon son [mode] : la correspondance [valeur], sauf qu'un chèque ÉMIS ou
/// une carte ne passent pas par les comptes « à encaisser » (513, 515), réservés aux encaissements : ils sortent de la banque ([CpaComptesSyscohada.banqueRemise]).
String cpaCompteTresorerieDecaissement(Object? valeur, Object? mode, {CpaComptesSyscohada? comptes}) {
  final c = cpaCompteTresorerieDuMode(valeur, mode);
  return c.startsWith('513') || c.startsWith('515') ? (comptes ?? CpaComptesSyscohada.enVigueur()).banqueRemise : c;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------------
// JOURNAUX : codes techniques → codes documentés
// ---------------------------------------------------------------------------------------------------------------------------------------------------

const String cpaCleCorrespondanceJournaux = 'comptabilite.correspondanceJournaux';

/// Les codes techniques existants (gardés : une pièce émise les porte) mis en correspondance avec les codes documentés VE, AC, CA, BQ, OD, AN.
const String cpaCorrespondanceJournauxDefaut = 'ACH=AC ; VTE=VE ; CAI=CA ; BQ=BQ ; BQE=BQ ; SAL=OD ; IMM=OD ; OD=OD ; AN=AN ; CL=OD';

/// Les codes documentés du référentiel et leur intitulé.
const Map<String, String> cpaJournauxDocumentes = {
  'VE': 'Ventes',
  'AC': 'Achats',
  'CA': 'Caisse',
  'BQ': 'Banque',
  'OD': 'Opérations diverses',
  'AN': 'À-nouveaux',
};

/// Lit la correspondance « TECHNIQUE=DOCUMENTÉ ; … » (codes en capitales).
Map<String, String> cpaLireCorrespondanceJournaux(Object? valeur) {
  final m = <String, String>{};
  for (final part in _s(valeur).split(RegExp(r'[;\n]'))) {
    final i = part.indexOf('=');
    if (i <= 0) continue;
    final a = part.substring(0, i).trim().toUpperCase(), b = part.substring(i + 1).trim().toUpperCase();
    if (a.isNotEmpty && b.isNotEmpty) m[a] = b;
  }
  return m;
}

/// Le refus nommé d'une correspondance saisie, ou `null` : chaque ligne « CODE=CODE », codes de 1 à 4 lettres ou chiffres, un code technique une seule fois.
String? cpaControlerCorrespondanceJournaux(Object? valeur) {
  final vus = <String>{};
  for (final part in _s(valeur).split(RegExp(r'[;\n]'))) {
    if (part.trim().isEmpty) continue;
    final i = part.indexOf('=');
    final a = i <= 0 ? '' : part.substring(0, i).trim().toUpperCase(), b = i <= 0 ? '' : part.substring(i + 1).trim().toUpperCase();
    if (!RegExp(r'^[A-Z0-9]{1,4}$').hasMatch(a) || !RegExp(r'^[A-Z0-9]{1,4}$').hasMatch(b)) {
      return 'CORRESPONDANCE_JOURNAUX_INVALIDE : « ${part.trim()} » ne se lit pas. Écrire « CODE=CODE » (1 à 4 lettres ou chiffres), les lignes séparées par « ; ».';
    }
    if (!vus.add(a)) return 'CORRESPONDANCE_JOURNAUX_INVALIDE : le code $a figure deux fois.';
  }
  return null;
}

/// Le code DOCUMENTÉ du journal technique [code] (celui que portent les pièces), selon la correspondance [valeur] (en vigueur si absente) ; un code sans ligne reste tel quel.
String cpaCodeJournalDocumente(Object? code, {Object? valeur}) {
  final c = _s(code).toUpperCase();
  return cpaLireCorrespondanceJournaux(valeur ?? cpaReglageEnVigueur(cpaCleCorrespondanceJournaux) ?? cpaCorrespondanceJournauxDefaut)[c] ?? c;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------------
// EXPORT SAGE SAARI : gabarit paramétrable
// ---------------------------------------------------------------------------------------------------------------------------------------------------

const String cpaCleGabaritSage = 'comptabilite.gabaritExportSage';

/// Le gabarit par défaut (à valider par le comptable, qui seul connaît le modèle d'import de son Sage Saari).
const String cpaGabaritSageDefaut = 'colonnes=journal,date,piece,compte,tiers,libelle,debit,credit ; separateur=tabulation ; date=JJMMAA ; decimale=virgule ; entete=oui';

/// Les colonnes disponibles : code → intitulé de l'en-tête.
const Map<String, String> cpaColonnesSage = {
  'journal': 'Code journal',
  'date': 'Date',
  'piece': 'N° pièce',
  'compte': 'N° compte',
  'tiers': 'N° tiers',
  'libelle': 'Libellé',
  'debit': 'Débit',
  'credit': 'Crédit',
};

const Map<String, String> _separateursSage = {'tabulation': '\t', 'point-virgule': ';', 'virgule': ',', 'barre': '|'};
const List<String> _formatsDateSage = ['JJMMAA', 'JJMMAAAA', 'JJ/MM/AAAA', 'AAAA-MM-JJ'];
const Map<String, String> _decimalesSage = {'virgule': ',', 'point': '.'};

/// Le gabarit lu : colonnes dans l'ordre, séparateur, format de date, séparateur décimal, ligne d'en-tête.
class CpaGabaritSage {
  const CpaGabaritSage({required this.colonnes, required this.separateur, required this.formatDate, required this.decimale, required this.entete});
  final List<String> colonnes;
  final String separateur, formatDate, decimale;
  final bool entete;
}

Map<String, String> _champsGabarit(Object? valeur) {
  final m = <String, String>{};
  for (final part in _s(valeur).split(RegExp(r'[;\n]'))) {
    final i = part.indexOf('=');
    if (i <= 0) continue;
    m[part.substring(0, i).trim().toLowerCase()] = part.substring(i + 1).trim();
  }
  return m;
}

/// Le refus nommé d'un gabarit saisi, ou `null`.
String? cpaControlerGabaritSage(Object? valeur) {
  final m = _champsGabarit(valeur);
  final cols = (m['colonnes'] ?? '').split(',').map((x) => x.trim().toLowerCase()).where((x) => x.isNotEmpty).toList();
  if (cols.isEmpty) return 'GABARIT_SAGE_INVALIDE : « colonnes=… » manque (codes : ${cpaColonnesSage.keys.join(', ')}).';
  final inconnues = cols.where((c) => !cpaColonnesSage.containsKey(c)).toList();
  if (inconnues.isNotEmpty) return 'GABARIT_SAGE_INVALIDE : colonne(s) inconnue(s) ${inconnues.join(', ')} (codes : ${cpaColonnesSage.keys.join(', ')}).';
  if (cols.toSet().length != cols.length) return 'GABARIT_SAGE_INVALIDE : une colonne figure deux fois.';
  if (m['separateur'] != null && !_separateursSage.containsKey(m['separateur']!.toLowerCase())) {
    return 'GABARIT_SAGE_INVALIDE : séparateur « ${m['separateur']} » inconnu (${_separateursSage.keys.join(', ')}).';
  }
  if (m['date'] != null && !_formatsDateSage.contains(m['date']!.toUpperCase())) return 'GABARIT_SAGE_INVALIDE : format de date « ${m['date']} » inconnu (${_formatsDateSage.join(', ')}).';
  if (m['decimale'] != null && !_decimalesSage.containsKey(m['decimale']!.toLowerCase())) return 'GABARIT_SAGE_INVALIDE : séparateur décimal « ${m['decimale']} » inconnu (virgule, point).';
  if (m['entete'] != null && !const ['oui', 'non'].contains(m['entete']!.toLowerCase())) return 'GABARIT_SAGE_INVALIDE : « entete » vaut oui ou non.';
  return null;
}

/// Lit le gabarit [valeur] (en vigueur si absent) ; un champ illisible prend la valeur du gabarit par défaut.
CpaGabaritSage cpaLireGabaritSage([Object? valeur]) {
  final defaut = _champsGabarit(cpaGabaritSageDefaut);
  final v = valeur ?? cpaReglageEnVigueur(cpaCleGabaritSage) ?? cpaGabaritSageDefaut;
  final m = cpaControlerGabaritSage(v) == null ? _champsGabarit(v) : defaut;
  String champ(String k) => (m[k] ?? defaut[k]!).trim();
  return CpaGabaritSage(
    colonnes: champ('colonnes').split(',').map((x) => x.trim().toLowerCase()).where((x) => x.isNotEmpty).toList(),
    separateur: _separateursSage[champ('separateur').toLowerCase()] ?? '\t',
    formatDate: champ('date').toUpperCase(),
    decimale: _decimalesSage[champ('decimale').toLowerCase()] ?? ',',
    entete: champ('entete').toLowerCase() != 'non',
  );
}

String _dateSage(Object? d, String format) {
  final j = _jour(d);
  if (j.length != 10) return j;
  final aaaa = j.substring(0, 4), mm = j.substring(5, 7), jj = j.substring(8, 10);
  return switch (format) {
    'JJMMAAAA' => '$jj$mm$aaaa',
    'JJ/MM/AAAA' => '$jj/$mm/$aaaa',
    'AAAA-MM-JJ' => j,
    _ => '$jj$mm${aaaa.substring(2)}',
  };
}

String _montantSage(Object? v, String decimale) {
  final c = (_n(v) * 100).round();
  if (c == 0) return '';
  final ent = c ~/ 100, dec = (c % 100).abs();
  return dec == 0 ? '$ent' : '$ent$decimale${dec.toString().padLeft(2, '0')}';
}

String _champSage(String v, String sep) {
  final s = v.replaceAll('\r', ' ').replaceAll('\n', ' ');
  return s.contains(sep) || s.contains('"') ? '"${s.replaceAll('"', '""')}"' : s;
}

/// Les valeurs d'une écriture, par code de colonne. Le code journal est le code DOCUMENTÉ ([cpaCodeJournalDocumente]) ; le tiers est le code auxiliaire de la ligne.
Map<String, String> cpaValeursSage(CpaFiche e, CpaGabaritSage g, {Object? correspondanceJournaux, String Function(CpaFiche)? tiersDe}) => {
      'journal': cpaCodeJournalDocumente(e['journal'], valeur: correspondanceJournaux),
      'date': _dateSage(e['date'], g.formatDate),
      'piece': _s(e['pieceNumero']).isNotEmpty ? _s(e['pieceNumero']) : (_s(e['piece']).isNotEmpty ? _s(e['piece']) : _s(e['numero'])),
      'compte': _s(e['compte']),
      'tiers': _s(e['tiersCode']).isNotEmpty ? _s(e['tiersCode']) : (tiersDe == null ? '' : tiersDe(e)),
      'libelle': _s(e['libelle']),
      'debit': _montantSage(e['debit'], g.decimale),
      'credit': _montantSage(e['credit'], g.decimale),
    };

/// L'EXPORT SAGE SAARI des [ecritures] selon le gabarit [gabarit] (en vigueur si absent) : une ligne par ligne d'écriture, colonnes dans l'ordre du gabarit, en-tête
/// facultatif. Aucun format FEC n'est imposé (Bénin).
String cpaExportSage(Iterable<CpaFiche> ecritures, {CpaGabaritSage? gabarit, Object? correspondanceJournaux, String Function(CpaFiche)? tiersDe}) {
  final g = gabarit ?? cpaLireGabaritSage();
  final out = StringBuffer();
  if (g.entete) out.writeln([for (final c in g.colonnes) _champSage(cpaColonnesSage[c] ?? c, g.separateur)].join(g.separateur));
  for (final e in ecritures) {
    final v = cpaValeursSage(e, g, correspondanceJournaux: correspondanceJournaux, tiersDe: tiersDe);
    out.writeln([for (final c in g.colonnes) _champSage(v[c] ?? '', g.separateur)].join(g.separateur));
  }
  return out.toString();
}

// ---------------------------------------------------------------------------------------------------------------------------------------------------
// INTANGIBILITÉ D'UNE ÉCRITURE VALIDÉE (AUDCIF, articles 19 et 20)
// ---------------------------------------------------------------------------------------------------------------------------------------------------

/// Le code stable du refus.
const String cpaCodeEcritureIntangible = 'ECRITURE_VALIDEE_INTANGIBLE';

/// Les champs qu'une écriture VALIDÉE ne change plus. Restent ouverts : le lettrage, le rattachement d'un document, le marquage de sa contre-passation.
const List<String> cpaChampsIntangibles = ['numero', 'date', 'journal', 'compte', 'debit', 'credit', 'libelle'];

/// LA GARDE de la collection `ecritures` : une ligne VALIDÉE ([avant], telle qu'elle est en base) ne s'archive pas et ne change aucun de ses champs comptables
/// ([cpaChampsIntangibles]) ni son statut ; la correction passe par la CONTRE-PASSATION. `null` : permis ([op] `inserer`, ligne en brouillon, champ libre).
String? cpaGardeEcritureValidee(String op, CpaFiche fiche, CpaFiche? avant) {
  if (avant == null || avant['statut'] != 'validee') return null;
  const geste = 'Geste : la contre-passer (Écritures › Contre-passer, motif obligatoire), puis passer l’écriture juste.';
  if (op == 'archiver') return '$cpaCodeEcritureIntangible : la pièce ${_s(avant['numero'])} est validée, elle ne s’archive pas. $geste';
  if (op != 'modifier') return null;
  if (fiche['statut'] != 'validee') return '$cpaCodeEcritureIntangible : la pièce ${_s(avant['numero'])} est validée, son statut ne change plus. $geste';
  for (final k in cpaChampsIntangibles) {
    final a = avant[k], b = fiche[k];
    final pareil = (k == 'debit' || k == 'credit') ? (_n(a) * 100).round() == (_n(b) * 100).round() : _s(a) == _s(b);
    if (!pareil) return '$cpaCodeEcritureIntangible : la pièce ${_s(avant['numero'])} est validée, son champ « $k » ne se modifie plus. $geste';
  }
  return null;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------------
// REMISE EN BANQUE DES CHÈQUES (513 → 521) ET TÉLÉCOLLECTE DU TPE (515 → 521, commission 631)
// ---------------------------------------------------------------------------------------------------------------------------------------------------

/// L'origine des pièces de remise.
const String cpaOrigineRemiseBanque = 'Automatique — Remise en banque';

/// LA REMISE EN BANQUE, comptabilisée : [mode] `cheque` (chèques à encaisser) ou `tpe` (télécollecte) — débit de la banque [CpaComptesSyscohada.banqueRemise] du net,
/// débit de la commission [commission] (TPE), crédit du compte « à encaisser » du mode lu à la correspondance [comptesParMode] (513, 515). Pièce équilibrée (RG-10),
/// en BROUILLON au journal BQ. Refus nommés : `REMISE_MONTANT`, `REMISE_COMMISSION`, `REMISE_COMPTE` (le mode n'a pas de compte « à encaisser » distinct de la banque),
/// exercice clos (garde des écritures).
List<CpaFiche> cpaEcrituresRemiseEnBanque({
  required String mode,
  required num montant,
  required String date,
  required Iterable<CpaFiche> toutes,
  num commission = 0,
  String reference = '',
  Iterable<CpaFiche> exercices = const [],
  Iterable<CpaFiche> comptes = const [],
  CpaComptesSyscohada? referentiel,
  Object? comptesParMode,
}) {
  if (!(montant > 0) || montant != montant.roundToDouble()) {
    throw const CpaRefus('REMISE_MONTANT : le montant remis doit être un nombre entier de francs, supérieur à zéro.', 'Saisir le total du bordereau de remise ou de la télécollecte.');
  }
  if (commission < 0 || commission >= montant || commission != commission.roundToDouble()) {
    throw const CpaRefus('REMISE_COMMISSION : la commission est un nombre entier de francs, positif, inférieur au montant remis.', 'Saisir la commission portée au relevé de télécollecte.');
  }
  final r = referentiel ?? CpaComptesSyscohada.enVigueur();
  final aEncaisser = cpaCompteTresorerieExplicite(comptesParMode ?? cpaComptesTresorerieEnVigueur(), mode) ?? '';
  if (aEncaisser.isEmpty || aEncaisser == r.banqueRemise) {
    throw CpaRefus('REMISE_COMPTE : le mode « $mode » n’a pas de compte « à encaisser » distinct de la banque (correspondance des comptes de trésorerie par mode).',
        'Régler aux Paramètres le compte du mode (chèque : 513… ; TPE : 515…), à valider par le comptable.');
  }
  final an = cpaAnnee(date);
  if (an == null) throw const CpaRefus('REMISE_DATE : la date de la remise est illisible.', 'Choisir une date au format JJ/MM/AAAA.');
  final garde = cpaGardeEcriture(date, exercices: exercices);
  if (garde != null) throw CpaRefus('Écriture refusée.', garde);
  final numero = cpaNumeroPiece('BQ', an, toutes);
  final tpe = normaliser(mode) == 'tpe';
  final base = <String, Object?>{
    'numero': numero,
    'date': _jour(date),
    'journal': 'BQ',
    'journalLibelle': cpaJournalLibelle('BQ'),
    'libelle': tpe ? 'Télécollecte du TPE${reference.trim().isEmpty ? '' : ' — ${reference.trim()}'}' : 'Remise de chèques en banque${reference.trim().isEmpty ? '' : ' — ${reference.trim()}'}',
    'piece': reference.trim(),
    'origine': cpaOrigineRemiseBanque,
    'modeRemise': mode,
    'statut': 'brouillon',
  };
  final lignes = <CpaFiche>[
    {...base, 'compte': r.banqueRemise, 'compteLibelle': cpaCompteLibelle(r.banqueRemise, comptes: comptes), 'debit': montant - commission, 'credit': 0},
    if (commission > 0) {...base, 'compte': r.commissionTpe, 'compteLibelle': cpaCompteLibelle(r.commissionTpe, comptes: comptes), 'debit': commission, 'credit': 0},
    {...base, 'compte': aEncaisser, 'compteLibelle': cpaCompteLibelle(aEncaisser, comptes: comptes), 'debit': 0, 'credit': montant},
  ];
  cpaExigerEquilibre(lignes, origine: 'Remise en banque');
  return lignes;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------------
// CONCORDANCE DES CRÉANCES D'ASSURANCE ÉCRITES AVANT LE RÉFÉRENTIEL
// ---------------------------------------------------------------------------------------------------------------------------------------------------

/// L'origine de la pièce de reclassement des créances anciennes : elle entre dans la concordance (elle solde l'ancien).
const String cpaOrigineReclassementCreances = 'Reclassement — référentiel SYSCOHADA';

/// Les origines des écritures qui portent une créance de compagnie (caisse, valorisation d'un prix, règlement, recouvrement).
bool _origineAssurance(CpaFiche e) {
  final o = _s(e['origine']);
  return o.startsWith('Automatique — Caisse') || o.startsWith('Valorisation') || o == 'Règlement de facture mère' || o.startsWith('Recouvrement assurance') || o == cpaOrigineReclassementCreances;
}

/// L'ÉTAT DE CONCORDANCE des créances d'assurance : avant le référentiel, la part assurée s'écrivait au compte qui est désormais celui des PATIENTS ([comptes].creancePatient).
/// Rend le solde (débit − crédit) de ces écritures anciennes (non marquées `creanceAssureur`/`creancePatient`, origine assurance, écritures actives), le solde du compte
/// de la compagnie, et le nombre de lignes anciennes. Rien n'est réécrit : le comptable décide d'un reclassement ([cpaEcrituresReclassementCreancesAnciennes]).
({double soldeAncien, double soldeCompagnie, int lignesAnciennes}) cpaConcordanceCreancesCompagnie(Iterable<CpaFiche> ecritures, {CpaComptesSyscohada? comptes}) {
  final c = comptes ?? CpaComptesSyscohada.enVigueur();
  var ancien = 0.0, compagnie = 0.0;
  var n = 0;
  for (final e in ecritures) {
    if (e['statut'] == 'archive') continue;
    final compte = _s(e['compte']);
    final solde = _n(e['debit']) - _n(e['credit']);
    if (compte == c.creanceCompagnie) compagnie += solde;
    if (compte == c.creancePatient && compte != c.creanceCompagnie && e['creanceAssureur'] == null && e['creancePatient'] == null && _origineAssurance(e)) {
      ancien += solde;
      n++;
    }
  }
  return (soldeAncien: ancien, soldeCompagnie: compagnie, lignesAnciennes: n);
}

/// LE RECLASSEMENT (décidé par le comptable) du solde ancien [montant] vers le compte de la compagnie : débit [CpaComptesSyscohada.creanceCompagnie], crédit
/// [CpaComptesSyscohada.creancePatient], pièce OD équilibrée en brouillon. Un solde négatif s'écrit en sens inverse. Refus nommés : `RECLASSEMENT_MONTANT`, exercice clos.
List<CpaFiche> cpaEcrituresReclassementCreancesAnciennes({required num montant, required String date, required Iterable<CpaFiche> toutes, Iterable<CpaFiche> exercices = const [], CpaComptesSyscohada? comptes}) {
  if (montant == 0 || montant != montant.roundToDouble()) {
    throw const CpaRefus('RECLASSEMENT_MONTANT : aucun solde ancien à reclasser (montant nul ou non entier).', 'Relire l’état de concordance.');
  }
  final c = comptes ?? CpaComptesSyscohada.enVigueur();
  final an = cpaAnnee(date);
  if (an == null) throw const CpaRefus('RECLASSEMENT_DATE : la date est illisible.', 'Choisir une date au format JJ/MM/AAAA.');
  final garde = cpaGardeEcriture(date, exercices: exercices);
  if (garde != null) throw CpaRefus('Écriture refusée.', garde);
  final m = montant.abs();
  final versCompagnie = montant > 0;
  final base = <String, Object?>{
    'numero': cpaNumeroPiece('OD', an, toutes),
    'date': _jour(date),
    'journal': 'OD',
    'journalLibelle': cpaJournalLibelle('OD'),
    'libelle': 'Reclassement des créances d’assurance écrites avant le référentiel SYSCOHADA (07/12/2026)',
    'origine': cpaOrigineReclassementCreances,
    'statut': 'brouillon',
  };
  final lignes = <CpaFiche>[
    {...base, 'compte': versCompagnie ? c.creanceCompagnie : c.creancePatient, 'debit': m, 'credit': 0},
    {...base, 'compte': versCompagnie ? c.creancePatient : c.creanceCompagnie, 'debit': 0, 'credit': m},
  ];
  cpaExigerEquilibre(lignes, origine: 'Reclassement des créances');
  return lignes;
}
