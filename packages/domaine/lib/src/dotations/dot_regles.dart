/// DOTATIONS, DONS & GRATUITÉS (Direction, 08/12/2026, `docs/prd/ANALYSE-DOTATIONS-2026-12-08.md`).
///
/// Deux sens, un seul fichier de règles :
///  * ENTRANT : la clinique REÇOIT une dotation d'un donateur (État, ONG, fondation, mécène, ou son propre fonds social) : une ENVELOPPE financière (montant, périmètre de
///    secteurs, date d'expiration), un don EN NATURE (des lots de médicaments ou de consommables, entrés au stock avec l'origine « don »), ou un ÉQUIPEMENT (immobilisation reçue
///    à titre gratuit) ;
///  * SORTANT : la clinique OFFRE des soins, des prestations ou des médicaments à un patient (prise en charge sociale approuvée, ou campagne gratuite), imputés sur une enveloppe.
///
/// LA DOTATION EST UN PAYEUR, JAMAIS UNE REMISE : la facture du patient est émise au tarif (et normalisée au passage en caisse, défaut le plus prudent, paramétrable), puis réglée
/// par un VERSEMENT du type « Dotation / Fonds social » dont la modalité est l'enveloppe : le compte débité est celui de l'enveloppe (fonds dédiés d'un donateur, ou dons accordés
/// pour le fonds social de la clinique), le produit (706) est celui de toute prestation. La part du personnel (M10, gratuite et non comptabilisée) n'est PAS un don : refus nommé.
///
/// Les CONSOMMATIONS d'une enveloppe financière ne sont recopiées nulle part : ce sont les versements de ce type, moins ceux qu'une contre-passation annule (une source, jamais
/// deux). Le solde ne devient jamais négatif ; une imputation au-delà du solde, hors périmètre, après expiration, sur une enveloppe non validée ou clôturée est REFUSÉE en la nommant.
///
/// Les comptes SYSCOHADA de ce fichier sont des PARAMÈTRES datés (graine « proposé, à valider par le comptable ») ; rien n'est écrit en dur dans une règle.
/// Fonctions PURES : elles rendent ce qu'il faut écrire (fiches, écritures équilibrées RG-10 en brouillon, mouvements de stock) ou un refus nommé (code, motif, geste).
///
/// Vecteurs : `test/vecteurs/dotations.json`.
library;

import '../droits/gestes_reserves.dart' show gesteReglerParametresClinique;
import '../format/format_fr.dart' show money, nombre;
import '../numerotation/numerotation.dart' show numeroSuivant;
import '../parametres/listes_reference.dart' show ListesReference;
import '../parametres/parametres.dart' show DefinitionParametre, TypeParametre;
import '../stock/points.dart' show groupePrestation, groupesPrestation;

typedef DotFiche = Map<String, Object?>;

String _t(Object? v) => '${v ?? ''}'.trim();
double _n(Object? v) => v is num ? v.toDouble() : (double.tryParse(_t(v).replaceAll(RegExp(r'[\s  ]'), '').replaceAll(',', '.')) ?? 0);
bool _vrai(Object? v) => !(v == null || v == false || v == '' || (v is num && v == 0));
String _jour(Object? v) {
  final s = _t(v);
  return s.length >= 10 ? s.substring(0, 10) : s;
}

num _entier(double v) => v == v.roundToDouble() ? v.round() : v;

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Vocabulaire
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les collections. « Dotation » désigne AUSSI, au module Stock, la dotation interne d'un service (collection `dotations`) : les enveloppes de don ont leur propre collection.
const String dotColDonateurs = 'donateurs';
const String dotColEnveloppes = 'enveloppesDotation';
const String dotColPrisesEnCharge = 'prisesEnChargeSociales';
const String dotColCampagnes = 'campagnesGratuites';

/// Le TYPE DE VERSEMENT « Dotation / Fonds social » : ses modalités sont les enveloppes financières (une modalité par enveloppe, au compte de l'enveloppe).
const String dotCodeTypeVersement = 'dotation';
const String dotLibelleTypeVersement = 'Dotation / Fonds social';

/// Les trois natures d'une dotation reçue.
const String dotTypeFinanciere = 'financiere';
const String dotTypeNature = 'nature';
const String dotTypeEquipement = 'equipement';
const List<(String, String)> dotTypes = [
  (dotTypeFinanciere, 'Financière'),
  (dotTypeNature, 'Médicaments / stock'),
  (dotTypeEquipement, 'Équipement'),
];

/// Les catégories de donateur : une LISTE DE RÉFÉRENCE datée (`listes.dotations.categoriesDonateur`, liste d'attente = celle de la proposition de la Direction du 08/12/2026).
/// `fonds_interne` : le fonds social de la clinique elle-même (aucune entrée d'argent, la consommation est une charge de la clinique : dons accordés) ; ce code ne se renomme pas.
const String dotCategorieFondsInterne = 'fonds_interne';
const String dotCleCategoriesDonateur = 'listes.dotations.categoriesDonateur';
List<(String, String)> get dotCategoriesDonateur => [for (final e in ListesReference.entrees(dotCleCategoriesDonateur)) (e.code, e.libelle)];

/// Les motifs d'une prise en charge sociale. Le motif « personnel » n'existe PAS ici : les soins du personnel relèvent de la prise en charge du personnel (M10, gratuite et non
/// comptabilisée, décision du 06/12/2026) ; un don n'est pas un avantage du personnel.
const String dotMotifIndigence = 'indigence';
const String dotMotifCampagne = 'campagne';
const String dotMotifGesteDirection = 'geste_direction';
const List<(String, String)> dotMotifs = [
  (dotMotifIndigence, 'Indigence du patient'),
  (dotMotifCampagne, 'Campagne gratuite'),
  (dotMotifGesteDirection, 'Geste de la Direction'),
  ('autre', 'Autre motif social'),
];

/// Les états d'une prise en charge sociale (RG-14 : rejetée ou clôturée, elle reste lisible ; jamais supprimée).
const String dotPecDemandee = 'demandee';
const String dotPecApprouvee = 'approuvee';
const String dotPecRejetee = 'rejetee';
const String dotPecCloturee = 'cloturee';
const List<(String, String)> dotStatutsPec = [
  (dotPecDemandee, 'Demandée'),
  (dotPecApprouvee, 'Approuvée'),
  (dotPecRejetee, 'Rejetée'),
  (dotPecCloturee, 'Clôturée'),
];

/// Les états LUS d'une enveloppe (jamais recopiés) : en attente de validation, active, épuisée, expirée, clôturée.
const String dotEnvEnAttente = 'en_attente';
const String dotEnvActive = 'active';
const String dotEnvEpuisee = 'epuisee';
const String dotEnvExpiree = 'expiree';
const String dotEnvCloturee = 'cloturee';
const List<(String, String)> dotStatutsEnveloppe = [
  (dotEnvEnAttente, 'En attente de validation'),
  (dotEnvActive, 'Active'),
  (dotEnvEpuisee, 'Épuisée'),
  (dotEnvExpiree, 'Expirée'),
  (dotEnvCloturee, 'Clôturée'),
];

/// L'origine d'un lot reçu en don (champ `origineStock` du lot) : un lot de cette origine ne se vend pas au comptoir et ne sort pas par la FEFO commerciale.
const String dotOrigineStockDon = 'don';

String dotLibelle(List<(String, String)> liste, Object? code) {
  for (final e in liste) {
    if (e.$1 == '$code') return e.$2;
  }
  return _t(code).isEmpty ? '—' : _t(code);
}

/// Les secteurs d'un périmètre (les six secteurs de recette, vocabulaire arrêté) : un périmètre VIDE vaut « tout service ».
List<(String, String)> get dotSecteurs => [for (final g in groupesPrestation) (g.id, g.label)];

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Refus nommé
// ---------------------------------------------------------------------------------------------------------------------------------------------

class DotRefus implements Exception {
  const DotRefus(this.code, this.motif, this.geste);
  final String code;
  final String motif;
  final String geste;
  @override
  String toString() => '$code : $motif';
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Paramètres (graine datée ; tous « proposés, à valider »)
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String dotCleCompteFondsDedies = 'dotations.compteFondsDedies';
const String dotCleCompteDonsAccordes = 'dotations.compteDonsAccordes';
const String dotCleCompteBanqueReception = 'dotations.compteBanqueReception';
const String dotCleCompteImmobilisation = 'dotations.compteImmobilisationRecue';
const String dotCleCompteSubventionInvestissement = 'dotations.compteSubventionInvestissement';
const String dotCleCompteAchatsDonNature = 'dotations.compteAchatsDonNature';
const String dotCleCompteProduitDonNature = 'dotations.compteProduitDonNature';
const String dotCleSeuilValidationDirection = 'dotations.seuilValidationDirection';
const String dotCleAlerteEpuisementPct = 'dotations.alerteEpuisementPct';
const String dotCleAlerteExpirationJours = 'dotations.alerteExpirationJours';
const String dotCleValorisationDonsNature = 'dotations.valorisationDonsNature';
const String dotCleMecefPrestationOfferte = 'dotations.mecefPrestationOfferte';

/// Valorisation d'un don en nature : à ZÉRO (le coût d'achat n'est pas faussé, la valeur estimée reste une mention, aucune écriture), ou à la VALEUR ESTIMÉE (écriture proposée).
const String dotValorisationZero = 'zero';
const String dotValorisationEstimee = 'valeur_estimee';

/// MECeF d'une prestation offerte : défaut le plus prudent = la facture est normalisée au montant, réglée par la dotation comme payeur.
const String dotMecefNormaliser = 'normaliser_payeur_dotation';
const String dotMecefNonNormalisee = 'non_normalisee';

// Validations du 08/12/2026 (registre VC-06, VC-18) : comptes ADOPTÉS par la Direction, contresignature du comptable à recueillir (la Direction ne signe pas à sa place).
// Texte visible : aucune décision DATÉE de la Direction n'est citée à l'écran (garde-fou `messages_supprimes_test.dart`) ; la date est dans le commentaire ci-dessus.
const String _proposeComptable = 'Adopté par la Direction (analyse Dotations), à contresigner par le comptable';
const String _appliqueDot = 'Dotations & action sociale : fonds et donateurs, dons et gratuités, versement « Dotation / Fonds social » en caisse';

List<DefinitionParametre> dotDefinitionsParametres() => const [
      DefinitionParametre(
          cle: dotCleCategoriesDonateur,
          famille: 'listes_m8',
          type: TypeParametre.texte,
          defaut: 'etat=Ministère / État; ong=ONG; fondation=Fondation; mecene=Mécène privé; fonds_interne=Fonds social interne de la clinique; autre=Autre partenaire',
          libelle: 'Catégories de donateur',
          aide: 'La liste proposée au répertoire des donateurs et au filtre « Donateur », entrées « code=Libellé » séparées par un point-virgule (« ; »). Le code « fonds_interne » (fonds social de la clinique : sa consommation est une charge, dons accordés) ne se renomme pas. Se règle par une nouvelle version datée. Liste d’attente : celle de la proposition de la Direction (analyse Dotations), à valider par la Direction.',
          source: 'Proposition de la Direction (analyse Dotations) : liste à valider par la Direction',
          appliquePar: _appliqueDot),
      DefinitionParametre(
          cle: dotCleCompteFondsDedies,
          famille: 'dotations',
          type: TypeParametre.texte,
          defaut: '477000',
          libelle: 'Compte des fonds reçus d’un donateur, à consommer (enveloppe financière)',
          aide: 'Crédité à la réception de l’argent d’un donateur (débit : la banque) ; débité à chaque soin réglé par l’enveloppe (crédit : le produit de la prestation). Compte SYSCOHADA 477 (produits constatés d’avance), adopté par la Direction, à contresigner par le comptable (il peut préférer un compte de subvention d’exploitation, 71, ou de fonds dédiés, par une nouvelle version datée).',
          source: _proposeComptable,
          geste: gesteReglerParametresClinique,
          appliquePar: _appliqueDot),
      DefinitionParametre(
          cle: dotCleCompteDonsAccordes,
          famille: 'dotations',
          type: TypeParametre.texte,
          defaut: '658200',
          libelle: 'Compte des dons accordés (fonds social de la clinique)',
          aide: 'Débité quand le fonds social INTERNE règle les soins d’un patient (crédit : le produit de la prestation) : la gratuité est une charge de la clinique, jamais une remise. Compte SYSCOHADA 6582 (dons), adopté par la Direction, à contresigner par le comptable.',
          source: _proposeComptable,
          geste: gesteReglerParametresClinique,
          appliquePar: _appliqueDot),
      DefinitionParametre(
          cle: dotCleCompteBanqueReception,
          famille: 'dotations',
          type: TypeParametre.texte,
          defaut: '521100',
          libelle: 'Compte de banque débité à la réception d’un don financier',
          aide: 'Compte de la liste des comptes validés du 07/12/2026 (banque). Se change si le don arrive sur un autre compte.',
          source: 'Comptes validés par le comptable le 07/12/2026 (banque 521100)',
          geste: gesteReglerParametresClinique,
          appliquePar: _appliqueDot),
      DefinitionParametre(
          cle: dotCleCompteImmobilisation,
          famille: 'dotations',
          type: TypeParametre.texte,
          defaut: '241000',
          libelle: 'Compte de l’équipement reçu en don (immobilisation)',
          aide: 'Débité de la valeur estimée d’un équipement reçu à titre gratuit (crédit : subvention d’investissement). Compte SYSCOHADA 241 (matériel et outillage), adopté par la Direction, à contresigner par le comptable.',
          source: _proposeComptable,
          geste: gesteReglerParametresClinique,
          appliquePar: _appliqueDot),
      DefinitionParametre(
          cle: dotCleCompteSubventionInvestissement,
          famille: 'dotations',
          type: TypeParametre.texte,
          defaut: '141800',
          libelle: 'Compte de la subvention d’investissement (équipement reçu en don)',
          aide: 'Crédité de la valeur estimée d’un équipement reçu en don. Compte SYSCOHADA 1418 (autres subventions d’équipement), adopté par la Direction, à contresigner par le comptable. La reprise annuelle au résultat n’est pas écrite par le logiciel (question au comptable).',
          source: _proposeComptable,
          geste: gesteReglerParametresClinique,
          appliquePar: _appliqueDot),
      DefinitionParametre(
          cle: dotCleCompteAchatsDonNature,
          famille: 'dotations',
          type: TypeParametre.texte,
          defaut: '601000',
          libelle: 'Don en nature valorisé : compte débité',
          aide: 'Utilisé seulement si la valorisation des dons en nature est « valeur estimée ». Compte SYSCOHADA 601 (achats de marchandises), adopté par la Direction, à contresigner par le comptable.',
          source: _proposeComptable,
          geste: gesteReglerParametresClinique,
          appliquePar: _appliqueDot),
      DefinitionParametre(
          cle: dotCleCompteProduitDonNature,
          famille: 'dotations',
          type: TypeParametre.texte,
          defaut: '758000',
          libelle: 'Don en nature valorisé : compte crédité (don reçu)',
          aide: 'Utilisé seulement si la valorisation des dons en nature est « valeur estimée ». Compte SYSCOHADA 758 (produits divers), adopté par la Direction, à contresigner par le comptable.',
          source: _proposeComptable,
          geste: gesteReglerParametresClinique,
          appliquePar: _appliqueDot),
      DefinitionParametre(
          cle: dotCleSeuilValidationDirection,
          famille: 'dotations',
          type: TypeParametre.entier,
          defaut: 50000,
          min: 0,
          libelle: 'Prise en charge sociale : montant au-delà duquel la Direction valide (FCFA)',
          aide: 'Une demande dont le montant estimé dépasse ce seuil ne s’approuve que par un rôle qui détient le geste « Accorder une prise en charge sociale » (Direction). 0 : toute demande passe par la Direction. Se règle par une nouvelle version datée.',
          source: 'Validé par la Direction (50 000 FCFA, valeur de sa proposition ; analyse Dotations)',
          geste: gesteReglerParametresClinique,
          appliquePar: _appliqueDot),
      // Statistiques des dotations (Direction, 08/12/2026 au soir) : les seuils des enveloppes « à surveiller » ; aucune source ne les fixe, proposition à valider.
      DefinitionParametre(
          cle: dotCleAlerteEpuisementPct,
          famille: 'dotations',
          type: TypeParametre.entier,
          defaut: 20,
          min: 0,
          max: 100,
          libelle: 'Statistiques des dotations : enveloppe signalée quand son solde est au plus (% du montant alloué)',
          aide: 'Une enveloppe financière active dont le solde descend à ce pourcentage de son montant est signalée « bientôt épuisée ». Proposition à valider par la Direction.',
          source: 'Proposition à valider par la Direction (aucune source ne fixe ce seuil)',
          geste: gesteReglerParametresClinique,
          appliquePar: 'Statistiques des dotations & action sociale'),
      DefinitionParametre(
          cle: dotCleAlerteExpirationJours,
          famille: 'dotations',
          type: TypeParametre.entier,
          defaut: 30,
          min: 0,
          libelle: 'Statistiques des dotations : enveloppe signalée quand elle expire dans (jours)',
          aide: 'Une enveloppe active dont la date d’expiration tombe dans ce délai est signalée « expire bientôt ». Proposition à valider par la Direction.',
          source: 'Proposition à valider par la Direction (aucune source ne fixe ce délai)',
          geste: gesteReglerParametresClinique,
          appliquePar: 'Statistiques des dotations & action sociale'),
      DefinitionParametre(
          cle: dotCleValorisationDonsNature,
          famille: 'dotations',
          type: TypeParametre.choix,
          defaut: dotValorisationZero,
          choix: [dotValorisationZero, dotValorisationEstimee],
          libellesChoix: {dotValorisationZero: 'À zéro (valeur estimée en mention, aucune écriture)', dotValorisationEstimee: 'À la valeur estimée (écriture proposée)'},
          libelle: 'Valorisation des dons en nature entrés au stock',
          aide: 'À zéro (défaut prudent) : le lot donné entre sans coût d’achat, le coût moyen des achats payants n’est pas faussé ; sa valeur estimée reste lisible au rapport du donateur. À la valeur estimée : une écriture (compte débité / compte crédité ci-dessus) constate le don. À valider par le comptable.',
          source: 'Proposé, à valider par le comptable (analyse Dotations du 08/12/2026)',
          geste: gesteReglerParametresClinique,
          appliquePar: _appliqueDot),
      DefinitionParametre(
          cle: dotCleMecefPrestationOfferte,
          famille: 'dotations',
          type: TypeParametre.choix,
          defaut: dotMecefNormaliser,
          choix: [dotMecefNormaliser, dotMecefNonNormalisee],
          libellesChoix: {dotMecefNormaliser: 'Facture normalisée au montant, réglée par la dotation', dotMecefNonNormalisee: 'Prestation offerte non normalisée (non branchée)'},
          libelle: 'MECeF : une prestation offerte est-elle normalisée ?',
          aide: 'Décidé par la Direction, à contresigner par le comptable : la facture est normalisée au montant, comme toute facture au passage en caisse (décision du 01/12/2026), et réglée par la dotation comme payeur. L’autre valeur n’est PAS branchée.',
          source: 'Décision de la Direction (analyse Dotations : normalisée, réglée par la dotation), contresignature du comptable à recueillir',
          branche: false,
          geste: gesteReglerParametresClinique,
          appliquePar: _appliqueDot),
    ];

/// Les comptes en vigueur d'un appel (lus en base par l'appelant ; la graine sinon).
class DotComptes {
  const DotComptes({
    this.fondsDedies = '477000',
    this.donsAccordes = '658200',
    this.banque = '521100',
    this.immobilisation = '241000',
    this.subventionInvestissement = '141800',
    this.achatsDonNature = '601000',
    this.produitDonNature = '758000',
  });
  final String fondsDedies, donsAccordes, banque, immobilisation, subventionInvestissement, achatsDonNature, produitDonNature;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Numérotation des pièces de ce circuit (série locale `PRÉFIXE-AAAA-NNNNN`, rang suivant de l'année)
// ---------------------------------------------------------------------------------------------------------------------------------------------

String dotNumeroSuivant(String prefixe, String jour, Iterable<DotFiche> existants) {
  final an = jour.length >= 4 ? jour.substring(0, 4) : '0000';
  final racine = '$prefixe-$an-';
  var max = 0;
  for (final f in existants) {
    final n = _t(f['numero']);
    if (!n.startsWith(racine)) continue;
    final r = int.tryParse(n.substring(racine.length)) ?? 0;
    if (r > max) max = r;
  }
  return '$racine${(max + 1).toString().padLeft(5, '0')}';
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Enveloppes : consommation, solde, état
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Les versements « Dotation » EN VIGUEUR d'une enveloppe : sens versement, du type dotation, de la modalité de l'enveloppe, non archivés et non annulés par une contre-passation.
List<DotFiche> dotVersementsEnveloppe(DotFiche enveloppe, Iterable<DotFiche> versements) {
  final mod = _t(enveloppe['modaliteId']);
  if (mod.isEmpty) return const [];
  final annules = {for (final v in versements) if (v['sens'] == 'contrepassation' && _vrai(v['annule'])) '${v['annule']}'};
  return [
    for (final v in versements)
      if (v['sens'] != 'contrepassation' && v['statut'] != 'archive' && '${v['type']}' == dotCodeTypeVersement && _t(v['modalite']) == mod && !annules.contains('${v['id']}')) v
  ];
}

/// Ce qu'une enveloppe financière a déjà réglé.
double dotConsomme(DotFiche enveloppe, Iterable<DotFiche> versements) => dotVersementsEnveloppe(enveloppe, versements).fold(0.0, (a, v) => a + _n(v['montant']));

/// Le solde d'une enveloppe financière : le montant alloué moins ce qu'elle a réglé ; jamais négatif.
double dotSolde(DotFiche enveloppe, Iterable<DotFiche> versements) {
  final s = _n(enveloppe['montant']) - dotConsomme(enveloppe, versements);
  return s > 0.001 ? s : 0.0;
}

/// L'enveloppe est-elle expirée au [jour] (`AAAA-MM-JJ`) ? Sans date d'expiration : jamais.
bool dotExpiree(DotFiche enveloppe, String jour) {
  final e = _jour(enveloppe['dateExpiration']);
  return e.isNotEmpty && e.compareTo(_jour(jour)) < 0;
}

/// L'état LU d'une enveloppe au [jour].
String dotStatutEnveloppe(DotFiche enveloppe, {Iterable<DotFiche> versements = const [], required String jour}) {
  if (enveloppe['statutEnveloppe'] == dotEnvCloturee) return dotEnvCloturee;
  if (enveloppe['validee'] != true) return dotEnvEnAttente;
  if (dotExpiree(enveloppe, jour)) return dotEnvExpiree;
  if (enveloppe['type'] == dotTypeFinanciere && !(dotSolde(enveloppe, versements) > 0)) return dotEnvEpuisee;
  return dotEnvActive;
}

/// Le secteur d'une ligne de facture (un des six secteurs de recette), ou `autre`.
String dotSecteurLigne(Map<String, Object?> ligne) => groupePrestation(ligne['categorie'], ligne)?.id ?? 'autre';

List<String> _perimetre(DotFiche f) => [for (final x in (f['perimetre'] as List? ?? const [])) _t(x)]..removeWhere((x) => x.isEmpty);

/// Le libellé d'un périmètre (« Tout service » quand il est vide).
String dotLibellePerimetre(Object? perimetre) {
  final l = [for (final x in (perimetre as List? ?? const [])) _t(x)]..removeWhere((x) => x.isEmpty);
  if (l.isEmpty) return 'Tout service';
  return [for (final c in l) dotLibelle(dotSecteurs, c)].join(', ');
}

/// La part du PATIENT d'une facture qu'une enveloppe peut régler : la somme des parts patient des lignes non encore payées dont le secteur est dans le périmètre (vide : toutes).
double dotMontantEligible(DotFiche facture, List<String> perimetre) {
  var s = 0.0;
  for (final l in (facture['lignes'] as List? ?? const [])) {
    if (l is! Map) continue;
    final ligne = l.cast<String, Object?>();
    if (ligne['statutPaiement'] == 'paye') continue;
    if (perimetre.isNotEmpty && !perimetre.contains(dotSecteurLigne(ligne))) continue;
    s += _n(ligne['partPatient'] ?? ligne['montant']);
  }
  return s;
}

/// LE PLAFOND (Test 2 de la recette) : de [demande], l'enveloppe règle au plus son [solde] ; le reste demeure à la charge du patient.
({double dotation, double patient}) dotPlafonner(num demande, num solde) {
  final d = demande.toDouble(), s = solde.toDouble() < 0 ? 0.0 : solde.toDouble();
  final pris = d <= s ? d : s;
  return (dotation: pris < 0 ? 0.0 : pris, patient: d - (pris < 0 ? 0.0 : pris));
}

/// LE CONTRÔLE D'UNE IMPUTATION de [montant] sur [enveloppe] au [jour] : enveloppe connue, validée, non clôturée, non expirée, financière, montant positif, au plus le solde.
/// [dejaCeGeste] : ce que le même geste impute déjà sur cette enveloppe (plusieurs versements d'un règlement). Rend `null` quand l'imputation passe.
DotRefus? dotRefusImputation(DotFiche? enveloppe, num montant, {required String jour, Iterable<DotFiche> versements = const [], num dejaCeGeste = 0}) {
  if (enveloppe == null) {
    return const DotRefus('DOT_ENVELOPPE_INTROUVABLE', 'L’enveloppe choisie n’existe pas (ou plus) au registre des dotations.', 'Choisir une enveloppe active à « Fonds & donateurs ».');
  }
  final nom = '${enveloppe['numero'] ?? enveloppe['id']} (${enveloppe['donateur'] ?? 'donateur non renseigné'})';
  if (!(montant > 0)) return DotRefus('DOT_MONTANT_INVALIDE', 'Le montant imputé à l’enveloppe $nom doit être strictement positif.', 'Saisir le montant pris en charge.');
  if (enveloppe['type'] != dotTypeFinanciere) {
    return DotRefus('DOT_ENVELOPPE_NON_FINANCIERE', 'L’enveloppe $nom est un don ${dotLibelle(dotTypes, enveloppe['type']).toLowerCase()} : elle ne règle pas une facture.', 'Choisir une enveloppe financière ; un don en nature se remet par « Délivrer sur stock don ».');
  }
  if (enveloppe['statutEnveloppe'] == dotEnvCloturee || enveloppe['statut'] == 'archive') {
    return DotRefus('DOT_ENVELOPPE_CLOTUREE', 'L’enveloppe $nom est clôturée : plus rien ne s’y impute.', 'Choisir une autre enveloppe active.');
  }
  if (enveloppe['validee'] != true) {
    return DotRefus('DOT_ENVELOPPE_NON_VALIDEE', 'L’enveloppe $nom attend sa validation : elle ne règle rien avant.', 'Faire valider l’enveloppe à « Fonds & donateurs » (geste « Gérer les dotations »).');
  }
  if (dotExpiree(enveloppe, jour)) {
    return DotRefus('DOT_ENVELOPPE_EXPIREE', 'L’enveloppe $nom a expiré le ${_jour(enveloppe['dateExpiration'])} : plus rien ne s’y impute.', 'Choisir une enveloppe active, ou clôturer celle-ci.');
  }
  final solde = dotSolde(enveloppe, versements) - dejaCeGeste.toDouble();
  if (montant.toDouble() > solde + 0.001) {
    final p = dotPlafonner(montant, solde);
    return DotRefus(
        'DOT_SOLDE_INSUFFISANT',
        'Solde de l’enveloppe $nom insuffisant : ${money(solde < 0 ? 0 : solde)} disponibles pour ${money(montant)} demandés.',
        p.dotation > 0
            ? 'Limiter la part de l’enveloppe à ${money(p.dotation)} : les ${money(p.patient)} restants demeurent à la charge du patient (ou d’une autre enveloppe).'
            : 'L’enveloppe est épuisée : la facture se règle par le patient ou par une autre enveloppe.');
  }
  return null;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Prises en charge sociales (dotations sortantes)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le contrôle d'une DEMANDE de prise en charge sociale à l'enregistrement. Lève [DotRefus].
void dotControlerDemande(DotFiche v, {DotFiche? enveloppe, required String jour, Iterable<DotFiche> versements = const []}) {
  if (_t(v['patientId']).isEmpty && _t(v['patientCode']).isEmpty) {
    throw const DotRefus('DOT_PATIENT_ABSENT', 'Une prise en charge sociale se demande au nom d’un patient.', 'Choisir le patient.');
  }
  final motif = _t(v['motif']);
  if (motif == 'personnel') {
    throw const DotRefus('DOT_MOTIF_PERSONNEL',
        'Les soins du personnel et de sa famille ne sont pas un don : ils relèvent de la prise en charge du personnel (gratuits, non comptabilisés, bon de prise en charge non fiscalisé).',
        'Émettre un bon à « Bons de prise en charge » (assurance du personnel).');
  }
  if (motif.isEmpty || !dotMotifs.any((m) => m.$1 == motif)) {
    throw const DotRefus('DOT_MOTIF_ABSENT', 'Le motif de la prise en charge est obligatoire.', 'Choisir le motif : indigence, campagne gratuite, geste de la Direction, autre motif social.');
  }
  final taux = _n(v['taux']);
  if (!(taux > 0) || taux > 100) {
    throw const DotRefus('DOT_TAUX_INVALIDE', 'Le taux de prise en charge est compris entre 1 et 100 %.', 'Saisir le taux accordé (par exemple 50 ou 100).');
  }
  if (!(_n(v['montantEstime']) > 0)) {
    throw const DotRefus('DOT_MONTANT_INVALIDE', 'Le montant estimé de la prise en charge doit être strictement positif.', 'Saisir le montant estimé des soins pris en charge.');
  }
  if (motif == dotMotifIndigence && _t((v['enquete'] as Map?)?['justificatif']).isEmpty && _t(v['justificatif']).isEmpty) {
    throw const DotRefus('DOT_ENQUETE_INCOMPLETE', 'Une prise en charge pour indigence porte le justificatif de l’enquête sociale.', 'Saisir la pièce ou la référence qui justifie l’indigence.');
  }
  // L'enveloppe source : connue, validée, ouverte, non expirée. Un don EN NATURE peut porter la prise en charge (médicaments remis) ; le solde d'une enveloppe financière se
  // contrôle au règlement, pas à la demande (la demande est une estimation).
  final r = dotRefusImputation(enveloppe == null || enveloppe['type'] == dotTypeFinanciere ? enveloppe : {...enveloppe, 'type': dotTypeFinanciere, 'montant': 1}, 1,
      jour: jour, versements: enveloppe?['type'] == dotTypeFinanciere ? versements : const []);
  if (r != null && r.code != 'DOT_SOLDE_INSUFFISANT') throw r;
}

/// APPROUVER une demande. Au-delà du [seuil] (FCFA), seul un rôle qui détient le geste « Accorder une prise en charge sociale » approuve ([peutAccorder]). Rend le patch.
DotFiche dotApprouver(DotFiche pec, {required bool peutAccorder, required num seuil, required String auteur, required String date}) {
  if (pec['statutPec'] != dotPecDemandee) {
    throw DotRefus('DOT_PEC_DEJA_TRAITEE', 'La prise en charge ${pec['numero']} est déjà ${dotLibelle(dotStatutsPec, pec['statutPec']).toLowerCase()}.', 'Rien à faire.');
  }
  final m = _n(pec['montantEstime']);
  if (m > seuil.toDouble() && !peutAccorder) {
    throw DotRefus('DOT_VALIDATION_DIRECTION', 'La prise en charge ${pec['numero']} (${money(m)}) dépasse le seuil de ${money(seuil)} : elle exige la validation électronique de la Direction.',
        'Transmettre la demande à la Direction (geste « Accorder une prise en charge sociale »).');
  }
  if (_t(pec['demandeur']).isNotEmpty && _t(pec['demandeur']) == auteur && !peutAccorder) {
    throw const DotRefus('DOT_AUTO_APPROBATION', 'Celui qui a demandé la prise en charge ne l’approuve pas lui-même.', 'Faire approuver par une autre personne habilitée, ou par la Direction.');
  }
  return {'statutPec': dotPecApprouvee, 'validateur': auteur, 'dateValidation': date, 'valideeParDirection': m > seuil.toDouble() || peutAccorder};
}

/// REJETER une demande (motif obligatoire). Rend le patch.
DotFiche dotRejeter(DotFiche pec, {required String motif, required String auteur, required String date}) {
  if (pec['statutPec'] != dotPecDemandee) {
    throw DotRefus('DOT_PEC_DEJA_TRAITEE', 'La prise en charge ${pec['numero']} est déjà ${dotLibelle(dotStatutsPec, pec['statutPec']).toLowerCase()}.', 'Rien à faire.');
  }
  if (motif.trim().isEmpty) throw const DotRefus('DOT_MOTIF_REJET_ABSENT', 'Un rejet porte son motif.', 'Écrire pourquoi la demande est rejetée.');
  return {'statutPec': dotPecRejetee, 'validateur': auteur, 'dateValidation': date, 'motifRejet': motif.trim()};
}

/// Les versements « Dotation » déjà imputés pour un patient sur une enveloppe (depuis l'approbation de [pec]).
double dotConsommePec(DotFiche pec, Iterable<DotFiche> versements, DotFiche enveloppe) {
  final depuis = _jour(pec['dateValidation']);
  return dotVersementsEnveloppe(enveloppe, versements)
      .where((v) => '${v['patientId'] ?? ''}' == '${pec['patientId'] ?? ''}' && (depuis.isEmpty || _jour(v['date']).compareTo(depuis) >= 0))
      .fold(0.0, (a, v) => a + _n(v['montant']));
}

/// La campagne OUVERTE de l'enveloppe au [jour], ou `null`.
DotFiche? dotCampagneOuverte(Object? enveloppeId, Iterable<DotFiche> campagnes, String jour) {
  for (final c in campagnes) {
    if (c['statut'] == 'archive' || c['statutCampagne'] == 'cloturee' || '${c['enveloppeId']}' != '$enveloppeId') continue;
    final du = _jour(c['dateDebut']), au = _jour(c['dateFin']);
    if (du.isNotEmpty && _jour(jour).compareTo(du) < 0) continue;
    if (au.isNotEmpty && _jour(jour).compareTo(au) > 0) continue;
    return c;
  }
  return null;
}

/// La prise en charge APPROUVÉE (non clôturée) d'un patient sur une enveloppe, ou `null`.
DotFiche? dotPecApprouveeDe(Object? patientId, Object? enveloppeId, Iterable<DotFiche> pecs) {
  for (final p in pecs) {
    if (p['statut'] == 'archive' || p['statutPec'] != dotPecApprouvee) continue;
    if ('${p['patientId']}' == '$patientId' && '${p['enveloppeId']}' == '$enveloppeId') return p;
  }
  return null;
}

/// Le patient bénéficie-t-il d'une prise en charge sociale (badge du dossier) : une prise en charge approuvée non clôturée, ou la case « indigent » de sa fiche.
bool dotBeneficiaire(DotFiche? patient, Iterable<DotFiche> pecs) {
  if (patient == null) return false;
  if (patient['indigent'] == true) return true;
  return pecs.any((p) => p['statut'] != 'archive' && p['statutPec'] == dotPecApprouvee && '${p['patientId']}' == '${patient['id']}');
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// La passerelle de CAISSE : le versement « Dotation / Fonds social »
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// LE CONTRÔLE DES VERSEMENTS « Dotation » d'un règlement de [facture], AVANT toute écriture. [saisis] : `(type, montant, modalite)`. Rend `null` quand tout passe, sinon le premier
/// refus nommé. Règles : l'enveloppe (modalité) est choisie et passe [dotRefusImputation] (cumul du geste compris) ; le patient a une prise en charge APPROUVÉE sur cette enveloppe, ou une
/// campagne de l'enveloppe est ouverte ce jour ; la part de l'enveloppe ne dépasse ni la part patient éligible au périmètre (× le taux accordé), ni ce qui reste du montant accordé.
DotRefus? dotControlerVersementsCaisse({
  required DotFiche facture,
  required Iterable<({String type, num montant, String? modalite})> saisis,
  required Iterable<DotFiche> enveloppes,
  required Iterable<DotFiche> versements,
  Iterable<DotFiche> pecs = const [],
  Iterable<DotFiche> campagnes = const [],
  required String jour,
}) {
  final cumul = <String, double>{};
  for (final s in saisis) {
    if (s.type != dotCodeTypeVersement) continue;
    if (_t(s.modalite).isEmpty) {
      return const DotRefus('DOT_ENVELOPPE_A_CHOISIR', 'Un versement « Dotation / Fonds social » désigne l’enveloppe qui paie.', 'Choisir l’enveloppe dans la liste de la modalité.');
    }
    final trouvee = enveloppes.where((e) => _t(e['modaliteId']) == _t(s.modalite)).firstOrNull;
    final deja = cumul[_t(s.modalite)] ?? 0;
    final r = dotRefusImputation(trouvee, s.montant, jour: jour, versements: versements, dejaCeGeste: deja);
    if (r != null) return r;
    final env = trouvee!;
    cumul[_t(s.modalite)] = deja + s.montant.toDouble();
    final pec = dotPecApprouveeDe(facture['patientId'], env['id'], pecs);
    final camp = dotCampagneOuverte(env['id'], campagnes, jour);
    if (pec == null && camp == null) {
      return DotRefus('DOT_PEC_ABSENTE', 'Aucune prise en charge sociale approuvée de ${facture['patient'] ?? 'ce patient'} sur l’enveloppe ${env['numero']}, et aucune campagne gratuite de cette enveloppe n’est ouverte ce jour.',
          'Faire approuver une prise en charge à « Dons & gratuités », ou régler autrement.');
    }
    final perimetre = camp != null && pec == null ? _perimetre(camp).isEmpty ? _perimetre(env) : _perimetre(camp) : _perimetre(env);
    final eligible = dotMontantEligible(facture, perimetre);
    if (!(eligible > 0)) {
      return DotRefus('DOT_HORS_PERIMETRE', 'Aucune prestation à régler de la facture ${facture['numero'] ?? ''} n’entre dans le périmètre de l’enveloppe ${env['numero']} (${dotLibellePerimetre(perimetre)}).',
          'Régler ces prestations par le patient ou par une autre enveloppe.');
    }
    final taux = pec == null ? 100.0 : _n(pec['taux']);
    final plafondFacture = eligible * taux / 100;
    final total = cumul[_t(s.modalite)]!;
    if (total > plafondFacture + 0.5) {
      return DotRefus('DOT_HORS_PERIMETRE',
          'La part de l’enveloppe ${env['numero']} (${money(total)}) dépasse ce qu’elle peut régler sur cette facture : ${money(plafondFacture)} (${nombre(taux)} % des prestations de son périmètre : ${dotLibellePerimetre(perimetre)}).',
          'Limiter la part de l’enveloppe à ${money(plafondFacture)} ; le reste demeure à la charge du patient.');
    }
    if (pec != null) {
      final reste = _n(pec['montantEstime']) - dotConsommePec(pec, versements, env);
      if (total > reste + 0.5) {
        return DotRefus('DOT_PEC_DEPASSEE', 'La prise en charge ${pec['numero']} est accordée pour ${money(pec['montantEstime'])} ; il en reste ${money(reste < 0 ? 0 : reste)}.',
            'Limiter la part de l’enveloppe à ${money(reste < 0 ? 0 : reste)}, ou faire approuver un complément.');
      }
    }
  }
  return null;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Écritures (brouillon, équilibrées RG-10 ; comptes proposés)
// ---------------------------------------------------------------------------------------------------------------------------------------------

DotFiche _base(DotFiche env, String jour, String numero, String libelle) => {
      'numero': numero,
      'date': jour,
      'journal': 'OD',
      'journalLibelle': 'Opérations diverses',
      'pieceId': env['id'],
      'pieceNumero': env['numero'],
      'statut': 'brouillon',
      'origine': 'Automatique — Dotations',
      'dotationId': env['id'],
      'libelle': libelle,
    };

bool dotEquilibre(Iterable<DotFiche> l) => (l.fold(0.0, (a, x) => a + _n(x['debit'])) - l.fold(0.0, (a, x) => a + _n(x['credit']))).abs() < 0.001;

/// L'ÉCRITURE DE RÉCEPTION d'une dotation (selon sa nature) : financière d'un donateur externe = banque / fonds à consommer ; fonds social interne = rien (aucune entrée d'argent) ;
/// équipement = immobilisation / subvention d'investissement (valeur estimée) ; nature = rien à zéro, achats / produit divers à la valeur estimée. Vide quand il n'y a rien à écrire.
List<DotFiche> dotEcritureReception(DotFiche env, {required String jour, required String numero, required DotComptes comptes, String valorisation = dotValorisationZero}) {
  final donateur = '${env['donateur'] ?? ''}';
  final l = <DotFiche>[];
  switch (env['type']) {
    case dotTypeFinanciere:
      if (env['categorieDonateur'] == dotCategorieFondsInterne) return const [];
      final m = _n(env['montant']);
      if (!(m > 0)) return const [];
      final b = _base(env, jour, numero, 'Don financier reçu — $donateur (${env['numero']})');
      l.add({...b, 'compte': comptes.banque, 'debit': m, 'credit': 0.0});
      l.add({...b, 'compte': comptes.fondsDedies, 'debit': 0.0, 'credit': m});
    case dotTypeEquipement:
      final v = _n(env['valeurEstimee']);
      if (!(v > 0)) return const [];
      final b = _base(env, jour, numero, 'Équipement reçu en don — ${(env['equipement'] as Map?)?['designation'] ?? env['libelle']} — $donateur');
      l.add({...b, 'compte': comptes.immobilisation, 'debit': v, 'credit': 0.0});
      l.add({...b, 'compte': comptes.subventionInvestissement, 'debit': 0.0, 'credit': v});
    case dotTypeNature:
      if (valorisation != dotValorisationEstimee) return const [];
      final v = _n(env['valeurEstimee']);
      if (!(v > 0)) return const [];
      final b = _base(env, jour, numero, 'Don en nature reçu (valeur estimée) — $donateur');
      l.add({...b, 'compte': comptes.achatsDonNature, 'debit': v, 'credit': 0.0});
      l.add({...b, 'compte': comptes.produitDonNature, 'debit': 0.0, 'credit': v});
  }
  return dotEquilibre(l) ? l : const [];
}

/// Le compte que débite un versement de l'enveloppe : les dons accordés pour le fonds social interne, les fonds à consommer pour un donateur externe.
String dotCompteImputation(DotFiche env, DotComptes comptes) => env['categorieDonateur'] == dotCategorieFondsInterne ? comptes.donsAccordes : comptes.fondsDedies;

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Stock : lots donnés, sortie sociale FEFO, étanchéité au comptoir
// ---------------------------------------------------------------------------------------------------------------------------------------------

bool dotLotDon(DotFiche lot) => lot['origineStock'] == dotOrigineStockDon;

bool _lotSortable(DotFiche l, String jour) =>
    l['statut'] != 'perime' &&
    l['statut'] != 'archive' &&
    l['bloque'] != true &&
    _n(l['quantiteRestante']) > 0 &&
    !(_vrai(l['datePeremption']) && _jour(l['datePeremption']).compareTo(_jour(jour)) < 0);

/// Les lots DONNÉS d'un produit qui peuvent sortir, dans l'ordre FEFO (RG-05) : premier à périmer d'abord.
List<DotFiche> dotLotsDonSortables(Object? produitId, Iterable<DotFiche> lots, String jour) {
  final c = [
    for (final (i, l) in lots.indexed)
      if (l['produitId'] == produitId && dotLotDon(l) && _lotSortable(l, jour)) (i, l)
  ]..sort((a, b) {
      final d = '${a.$2['datePeremption'] ?? '9999'}'.compareTo('${b.$2['datePeremption'] ?? '9999'}');
      return d != 0 ? d : a.$1.compareTo(b.$1);
    });
  return [for (final x in c) x.$2];
}

/// La quantité EN STOCK issue de dons d'un produit (lots donnés non archivés).
double dotQuantiteDon(Object? produitId, Iterable<DotFiche> lots) =>
    lots.where((l) => l['produitId'] == produitId && dotLotDon(l) && l['statut'] != 'archive').fold(0.0, (a, l) => a + _n(l['quantiteRestante']));

/// L'ÉTANCHÉITÉ (Test 1 de la recette) : une vente PAYANTE ne prend jamais le stock issu d'un don. Pour chaque ligne, le disponible vendable est le stock de la pharmacie moins
/// la quantité issue de dons ; au-delà, refus nommé. Rend `null` quand la vente passe.
DotRefus? dotRefusVenteStockDon({required Iterable<DotFiche> lignes, required Iterable<DotFiche> produits, required Iterable<DotFiche> lots}) {
  final demande = <Object?, double>{};
  for (final l in lignes) {
    demande[l['produitId']] = (demande[l['produitId']] ?? 0) + _n(l['quantite']);
  }
  for (final e in demande.entries) {
    final don = dotQuantiteDon(e.key, lots);
    if (!(don > 0)) continue;
    final p = produits.where((x) => x['id'] == e.key).firstOrNull;
    if (p == null) continue;
    final rayon = _n(p['stockDetail'] ?? p['stock']);
    final vendable = rayon - don;
    if (e.value > vendable) {
      return DotRefus(
          'DOT_VENTE_STOCK_DON',
          'Produit issu d’un don — vente interdite : « ${p['designation']} » compte ${nombre(rayon)} en rayon dont ${nombre(don)} issus d’un don ; ${nombre(vendable < 0 ? 0 : vendable)} seulement peuvent être vendus pour ${nombre(e.value)} demandés.',
          'Réduire la quantité vendue, ou délivrer gratuitement à un bénéficiaire par « Délivrer sur stock don » (Dons & gratuités).');
    }
  }
  return null;
}

/// Ce qu'écrit une entrée ou une sortie de stock de ce circuit.
class DotStock {
  const DotStock({required this.lots, required this.lotsPatch, required this.produits, required this.mouvements, required this.valeurEstimee});

  /// Les lots créés (entrée).
  final List<DotFiche> lots;

  /// Les correctifs de lots existants (sortie) : `id → patch`.
  final Map<String, DotFiche> lotsPatch;

  /// Les correctifs des fiches produit : `id → patch` (stock de la pharmacie et stock total).
  final Map<String, DotFiche> produits;
  final List<DotFiche> mouvements;

  /// La valeur estimée de ce qui entre ou sort (mention ; « non calculable » n'est pas zéro : `null` si une ligne n'a pas de valeur estimée).
  final num? valeurEstimee;
}

/// L'ENTRÉE EN STOCK d'un don en nature (UC 1) : un lot par ligne, tagué [dotOrigineStockDon], au stock de la pharmacie, coût d'achat 0 (le coût moyen des achats payants n'est pas
/// recalculé), valeur estimée en mention ; un mouvement « Entrée — don reçu » par lot. [lignes] : `{produitId, quantite, numeroLot, datePeremption, valeurUnitaireEstimee?}`.
DotStock dotEntreeDonStock({
  required DotFiche enveloppe,
  required List<DotFiche> lignes,
  required Iterable<DotFiche> produits,
  required Iterable<DotFiche> mouvementsExistants,
  required String instant,
  required String utilisateur,
  String emplacement = '',
}) {
  if (enveloppe['type'] != dotTypeNature) {
    throw DotRefus('DOT_ENVELOPPE_NON_NATURE', 'L’enveloppe ${enveloppe['numero']} n’est pas un don en nature : rien n’entre au stock.', 'Choisir le don en nature à intégrer.');
  }
  if (enveloppe['integreAuStock'] == true) {
    throw DotRefus('DOT_DEJA_INTEGRE', 'Le don ${enveloppe['numero']} est déjà entré au stock.', 'Rien à faire : ses lots sont au registre des lots (origine « don »).');
  }
  final utiles = [for (final l in lignes) if (_n(l['quantite']) > 0 || _t(l['produitId']).isNotEmpty) l];
  if (utiles.isEmpty) throw const DotRefus('DOT_DON_VIDE', 'Un don en nature porte au moins un article.', 'Ajouter une ligne : article, quantité, lot, péremption.');
  final jour = _jour(instant);
  final liste = produits.toList();
  final lots = <DotFiche>[], mvts = <DotFiche>[];
  final patch = <String, DotFiche>{};
  final refs = [...mouvementsExistants];
  num? total = 0;
  for (final l in utiles) {
    final p = liste.where((x) => x['id'] == l['produitId']).firstOrNull;
    if (p == null) throw DotRefus('DOT_PRODUIT_INCONNU', 'L’article « ${l['produit'] ?? l['produitId']} » n’est pas au référentiel des produits.', 'Le choisir dans la liste, ou le créer au référentiel.');
    final q = _n(l['quantite']);
    if (!(q > 0)) throw DotRefus('DOT_QUANTITE_INVALIDE', '« ${p['designation']} » : la quantité reçue doit être strictement positive.', 'Corriger la quantité.');
    if (_t(l['numeroLot']).isEmpty) throw DotRefus('DOT_LOT_ABSENT', '« ${p['designation']} » : un lot donné porte son numéro de lot (traçabilité du donateur).', 'Saisir le numéro de lot du fabricant.');
    final per = _jour(l['datePeremption']);
    if (per.isEmpty) throw DotRefus('DOT_PEREMPTION_ABSENTE', '« ${p['designation']} » : la date de péremption du lot est obligatoire (sortie FEFO).', 'Saisir la date de péremption.');
    if (per.compareTo(jour) < 0) throw DotRefus('DOT_LOT_PERIME', '« ${p['designation']} » : le lot ${l['numeroLot']} est périmé depuis le $per ; il n’entre pas au stock.', 'Refuser le lot, ou le détruire selon la procédure des périmés.');
    final vu = l['valeurUnitaireEstimee'] == null || _t(l['valeurUnitaireEstimee']).isEmpty ? null : _n(l['valeurUnitaireEstimee']);
    final valeur = vu == null ? null : _entier(vu * q);
    total = total == null || valeur == null ? null : total + valeur;
    lots.add({
      'produitId': p['id'],
      'produit': p['designation'],
      'numeroLot': _t(l['numeroLot']),
      'datePeremption': per,
      'quantiteRestante': _entier(q),
      'quantiteInitiale': _entier(q),
      'emplacement': emplacement.isEmpty ? (p['emplacement'] ?? '') : emplacement,
      'dateEntree': jour,
      'origine': 'Don — ${enveloppe['donateur'] ?? ''} (${enveloppe['numero']})',
      'origineStock': dotOrigineStockDon,
      'enveloppeId': enveloppe['id'],
      'enveloppeNumero': enveloppe['numero'],
      'donateur': enveloppe['donateur'],
      'prixAchat': 0,
      if (vu != null) 'valeurUnitaireEstimee': vu,
      'statut': 'actif',
    });
    final avant = patch['${p['id']}'] ?? {'stockDetail': p['stockDetail'] ?? 0, 'stock': p['stock'] ?? 0};
    patch['${p['id']}'] = {'stockDetail': _entier(_n(avant['stockDetail']) + q), 'stock': _entier(_n(avant['stock']) + q)};
    final mv = <String, Object?>{
      'reference': numeroSuivant('stock.mouvements', date: instant, existants: refs),
      'date': jour,
      'horodatage': instant,
      'produitId': p['id'],
      'produit': p['designation'],
      'type': 'entree',
      'typeLabel': 'Entrée — don reçu',
      'sens': 'entree',
      'nature': 'don_recu',
      'circuit': 'don',
      'provenance': enveloppe['donateur'],
      'quantite': _entier(q),
      'stockType': 'detail',
      'justificatif': enveloppe['numero'],
      'lot': _t(l['numeroLot']),
      'peremption': per,
      'origineStock': dotOrigineStockDon,
      'enveloppeId': enveloppe['id'],
      'valorisation': 'don',
      'prixUnitaire': 0,
      'valeur': 0,
      if (valeur != null) 'valeurEstimee': valeur,
      'utilisateur': utilisateur,
    };
    refs.add(mv);
    mvts.add(mv);
  }
  return DotStock(lots: lots, lotsPatch: const {}, produits: patch, mouvements: mvts, valeurEstimee: total);
}

/// LA REMISE GRATUITE d'un médicament donné à un BÉNÉFICIAIRE (UC 1, étape 3) : sortie du stock de la pharmacie, UNIQUEMENT sur les lots donnés, dans l'ordre FEFO ; RG-03 : si les lots
/// donnés ne couvrent pas la quantité, RIEN ne sort et le refus le nomme. [justificatif] : le numéro de la prise en charge sociale ou de la campagne (obligatoire : un bénéficiaire
/// éligible). Un mouvement « Sortie — don remis » par lot, valeur 0 (valeur estimée en mention).
DotStock dotSortieDonPatient({
  required Object? produitId,
  required num quantite,
  required Iterable<DotFiche> produits,
  required Iterable<DotFiche> lots,
  required Iterable<DotFiche> mouvementsExistants,
  required String beneficiaire,
  required String justificatif,
  required String instant,
  required String utilisateur,
  String patientCode = '',
}) {
  if (_t(justificatif).isEmpty) {
    throw const DotRefus('DOT_BENEFICIAIRE_NON_ELIGIBLE', 'Un médicament donné ne se remet qu’à un bénéficiaire : prise en charge sociale approuvée ou campagne ouverte.', 'Faire approuver la prise en charge du patient, ou ouvrir la campagne.');
  }
  final p = produits.where((x) => x['id'] == produitId).firstOrNull;
  if (p == null) throw DotRefus('DOT_PRODUIT_INCONNU', 'L’article « $produitId » n’est pas au référentiel des produits.', 'Le choisir dans la liste.');
  if (!(quantite > 0)) throw DotRefus('DOT_QUANTITE_INVALIDE', '« ${p['designation']} » : la quantité remise doit être strictement positive.', 'Corriger la quantité.');
  final jour = _jour(instant);
  final sortables = dotLotsDonSortables(produitId, lots, jour);
  final dispo = sortables.fold(0.0, (a, l) => a + _n(l['quantiteRestante']));
  if (dispo < quantite.toDouble()) {
    throw DotRefus('DOT_STOCK_DON_INSUFFISANT', 'Stock issu de dons insuffisant sur « ${p['designation']} » : ${nombre(dispo)} disponibles (lots donnés non périmés) pour ${nombre(quantite)} demandés.',
        'Réduire la quantité ; le complément se délivre par le circuit ordinaire (vente ou prise en charge financière).');
  }
  var reste = quantite.toDouble();
  final lp = <String, DotFiche>{};
  final mvts = <DotFiche>[];
  final refs = [...mouvementsExistants];
  num? total = 0;
  for (final l in sortables) {
    if (reste <= 0) break;
    final pris = _n(l['quantiteRestante']) < reste ? _n(l['quantiteRestante']) : reste;
    reste -= pris;
    lp['${l['id']}'] = {'quantiteRestante': _entier(_n(l['quantiteRestante']) - pris)};
    final vu = l['valeurUnitaireEstimee'] == null ? null : _n(l['valeurUnitaireEstimee']);
    final valeur = vu == null ? null : _entier(vu * pris);
    total = total == null || valeur == null ? null : total + valeur;
    final mv = <String, Object?>{
      'reference': numeroSuivant('stock.mouvements', date: instant, existants: refs),
      'date': jour,
      'horodatage': instant,
      'produitId': p['id'],
      'produit': p['designation'],
      'type': 'sortie',
      'typeLabel': 'Sortie — don remis à un bénéficiaire',
      'sens': 'sortie',
      'nature': 'don_remis',
      'circuit': 'don_social',
      'destination': beneficiaire,
      if (patientCode.isNotEmpty) 'patientCode': patientCode,
      'quantite': _entier(pris),
      'stockType': 'detail',
      'justificatif': justificatif,
      'lot': l['numeroLot'],
      'peremption': l['datePeremption'],
      'origineStock': dotOrigineStockDon,
      'enveloppeId': l['enveloppeId'],
      'valorisation': 'don',
      'prixUnitaire': 0,
      'valeur': 0,
      if (valeur != null) 'valeurEstimee': valeur,
      'utilisateur': utilisateur,
    };
    refs.add(mv);
    mvts.add(mv);
  }
  final q = quantite.toDouble();
  return DotStock(
      lots: const [],
      lotsPatch: lp,
      produits: {
        '${p['id']}': {'stockDetail': _entier(_n(p['stockDetail']) - q), 'stock': _entier(_n(p['stock']) - q)}
      },
      mouvements: mvts,
      valeurEstimee: total);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Rapport d'utilisation au donateur (Test 3 de la recette) et bilan social
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// LE RAPPORT D'UTILISATION d'une enveloppe : chaque franc (versement « Dotation ») et chaque médicament (sortie de lot donné) justifié par un dossier patient, une date, un acte et le
/// nom du validateur (la prise en charge approuvée, à défaut le caissier ou le pharmacien). Une ligne SANS dossier ou sans validateur est marquée `incomplete` (jamais masquée).
List<DotFiche> dotRapportDonateur(DotFiche env, {Iterable<DotFiche> versements = const [], Iterable<DotFiche> mouvements = const [], Iterable<DotFiche> factures = const [], Iterable<DotFiche> pecs = const []}) {
  final out = <DotFiche>[];
  final facs = {for (final f in factures) '${f['id']}': f};
  for (final v in dotVersementsEnveloppe(env, versements)) {
    final f = facs['${v['factureId']}'];
    final pec = dotPecApprouveeDe(v['patientId'] ?? f?['patientId'], env['id'], pecs);
    final actes = f == null
        ? ''
        : [
            for (final l in (f['lignes'] as List? ?? const []))
              if (l is Map && (((v['lignes'] as List?) ?? const []).isEmpty || ((v['lignes'] as List?) ?? const []).contains(l['id']))) '${l['designation']}'
          ].join(', ');
    final dossier = _t(v['patientCode'] ?? f?['patientCode']);
    final validateur = _t(pec?['validateur']).isNotEmpty ? _t(pec!['validateur']) : _t(v['caissier']);
    out.add({
      'id': 'V:${v['id'] ?? v['numero']}',
      'date': _jour(v['date']),
      'nature': 'Soin réglé',
      'dossier': dossier,
      'patient': v['patient'] ?? f?['patient'],
      'acte': actes,
      'piece': v['factureNumero'] ?? f?['numero'],
      'montant': _n(v['montant']),
      'quantite': null,
      'validateur': validateur,
      'priseEnCharge': pec?['numero'],
      'incomplete': dossier.isEmpty || validateur.isEmpty,
    });
  }
  for (final mv in mouvements) {
    if (mv['circuit'] != 'don_social' || '${mv['enveloppeId']}' != '${env['id']}' || mv['statut'] == 'archive') continue;
    final dossier = _t(mv['patientCode']);
    final validateur = _t(mv['utilisateur']);
    out.add({
      'id': 'M:${mv['reference'] ?? mv['id']}',
      'date': _jour(mv['date']),
      'nature': 'Médicament remis',
      'dossier': dossier,
      'patient': mv['destination'],
      'acte': '${mv['produit']} (lot ${mv['lot'] ?? '—'})',
      'piece': mv['justificatif'],
      'montant': mv['valeurEstimee'],
      'quantite': mv['quantite'],
      'validateur': validateur,
      'priseEnCharge': mv['justificatif'],
      'incomplete': dossier.isEmpty || validateur.isEmpty,
    });
  }
  out.sort((a, b) {
    final d = '${a['date']}'.compareTo('${b['date']}');
    return d != 0 ? d : '${a['id']}'.compareTo('${b['id']}');
  });
  return out;
}

/// Les prises en charge filtrées (filtres avancés de « Dons & gratuités ») : [motif], [enveloppeId], [service] (secteur), [validateur], [statut], [du]/[au] (date de la demande).
List<DotFiche> dotFiltrerPrisesEnCharge(Iterable<DotFiche> pecs,
    {String motif = '', String enveloppeId = '', String service = '', String validateur = '', String statut = '', String du = '', String au = ''}) {
  return [
    for (final p in pecs)
      if ((motif.isEmpty || p['motif'] == motif) &&
          (enveloppeId.isEmpty || '${p['enveloppeId']}' == enveloppeId) &&
          (service.isEmpty || p['service'] == service) &&
          (validateur.isEmpty || _t(p['validateur']) == validateur) &&
          (statut.isEmpty || p['statutPec'] == statut) &&
          (du.isEmpty || _jour(p['date']).compareTo(du) >= 0) &&
          (au.isEmpty || _jour(p['date']).compareTo(au) <= 0))
        p
  ];
}

/// Les enveloppes filtrées (filtres avancés de « Fonds & donateurs ») : [type], [donateurId], [statut] (état LU), [affectation] (un secteur : l'enveloppe le couvre, « tout
/// service » compris).
List<DotFiche> dotFiltrerEnveloppes(Iterable<DotFiche> enveloppes,
    {String type = '', String donateurId = '', String statut = '', String affectation = '', Iterable<DotFiche> versements = const [], required String jour}) {
  return [
    for (final e in enveloppes)
      if ((type.isEmpty || e['type'] == type) &&
          (donateurId.isEmpty || '${e['donateurId']}' == donateurId) &&
          (statut.isEmpty || dotStatutEnveloppe(e, versements: versements, jour: jour) == statut) &&
          (affectation.isEmpty || _perimetre(e).isEmpty || _perimetre(e).contains(affectation)))
        e
  ];
}
