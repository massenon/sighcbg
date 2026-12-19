/// L'ASSURANCE DU PERSONNEL — MODULE M10 (Direction, 06/12/2026, `docs/prd/DECISIONS-2026-11-21.md`, « Client libre, ayants droit et assurance du personnel »).
///
/// La clinique prend en charge à 100 % les soins de ses agents et de leur famille : un AVANTAGE INTERNE, hors recettes, hors comptabilité, NON FISCALISÉ. Le bon de prise en
/// charge n'est pas une vente : aucun appel e-MCF, aucune écriture, aucune créance. Ce fichier porte les règles pures ; l'écran lit le magasin, appelle ces fonctions et écrit
/// ce qu'elles rendent.
///
///  * M10-FAM-01 : chaque membre de la famille a SON dossier patient (jamais celui de l'agent).
///  * M10-FAM-02 : quotas (conjoints, enfants) et âge limite des enfants PARAMÉTRABLES (paramètres datés ; 0 = aucune limite, aucune valeur inventée) ; un enfant bascule
///    « expiré » le jour où il atteint l'âge limite.
///  * M10-FAM-03 : justificatif (intitulé + fichier) EXIGÉ ou seulement AVERTI, selon un paramètre.
///  * M10-FAM-04 : un patient n'est ayant droit ACTIF que d'un seul agent.
///  * M10-PLF-01 : plafond annuel par FOYER, INDIVIDUEL ou ILLIMITÉ (montant à 0 = illimité).
///  * M10-PLF-02 : consommation = tarif des actes + coût moyen pondéré (PAMP) des médicaments.
///  * M10-PLF-03 : dépassement = blocage (l'excédent se facture en caisse normale) OU dérogation horodatée par un geste réservé.
///  * DÉPART : clôture en cascade (agent + ayants droit) à la date, avec motif et auteur ; plus aucun bon après ; les dossiers médicaux et l'historique des bons restent.
///
/// Un refus se NOMME (`code`, `motif`, `geste`). Aucune date « du jour » ici : la date est toujours fournie. Vecteurs : `test/vecteurs/assurance_personnel.json`.
library;

import '../droits/gestes_reserves.dart' show gesteRhAssuranceDerogerPlafond, gesteRhAssuranceVerifierBon;
import '../format/format_fr.dart' show money;
import '../parametres/parametres.dart' show DefinitionParametre, TypeParametre;

typedef ApFiche = Map<String, Object?>;

/// Les trois collections du module : les droits d'un agent (une fiche par agent), les ayants droit, les bons de prise en charge.
const String colDroitsAssurancePersonnel = 'droitsAssurancePersonnel';
const String colAyantsDroitPersonnel = 'ayantsDroitPersonnel';
const String colBonsPersonnel = 'bonsPersonnel';
const List<String> collectionsAssurancePersonnel = [colDroitsAssurancePersonnel, colAyantsDroitPersonnel, colBonsPersonnel];

/// Les liens d'un bénéficiaire avec l'agent titulaire.
const String apLienAgent = 'agent';
const String apLienConjoint = 'conjoint';
const String apLienEnfant = 'enfant';
const Map<String, String> apLibellesLiens = {apLienAgent: 'Agent', apLienConjoint: 'Conjoint(e)', apLienEnfant: 'Enfant'};

/// Les statuts d'un ayant droit, LUS à une date (jamais recopiés).
const String apMembreActif = 'actif';
const String apMembreExpire = 'expire';
const String apMembreDesactive = 'desactive';
const Map<String, String> apLibellesStatutsMembre = {apMembreActif: 'Actif', apMembreExpire: 'Expiré (limite d’âge)', apMembreDesactive: 'Désactivé'};

/// Les statuts d'un bon.
const String apBonValide = 'valide';
const String apBonAnnule = 'annule';
const Map<String, String> apLibellesStatutsBon = {apBonValide: 'Validé', apBonAnnule: 'Annulé'};

/// Les natures d'une ligne de bon : un acte (valorisé au tarif) ou un produit de la pharmacie (valorisé au PAMP).
const String apLigneActe = 'acte';
const String apLigneProduit = 'produit';

/// Les modes du plafond annuel.
const String apPlafondIllimite = 'illimite';
const String apPlafondFoyer = 'foyer';
const String apPlafondIndividuel = 'individuel';
const Map<String, String> apLibellesPlafond = {apPlafondIllimite: 'Illimité', apPlafondFoyer: 'Par foyer (agent et ayants droit)', apPlafondIndividuel: 'Individuel (par bénéficiaire)'};

/// Les situations d'un bénéficiaire ou d'un foyer au regard du plafond.
const String apSituationIllimitee = 'illimite';
const String apSituationDisponible = 'disponible';
const String apSituationProche = 'proche';
const String apSituationAtteinte = 'atteint';
const String apSituationDepassee = 'depasse';
const Map<String, String> apLibellesSituation = {
  apSituationIllimitee: 'Illimité',
  apSituationDisponible: 'Sous le plafond',
  apSituationProche: 'Proche du plafond',
  apSituationAtteinte: 'Plafond atteint',
  apSituationDepassee: 'Au-delà du plafond',
};

/// Le statut des droits d'un agent.
const String apDroitsOuverts = 'couvert';
const String apDroitsClos = 'clos';
const Map<String, String> apLibellesDroits = {apDroitsOuverts: 'Couvert', apDroitsClos: 'Droits clos'};

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Paramètres datés (famille « rh ») : aucune valeur de clinique n'est écrite ici. 0 = aucune limite.
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String apCleQuotaConjoints = 'rh.assurancePersonnel.quotaConjoints';
const String apCleQuotaEnfants = 'rh.assurancePersonnel.quotaEnfants';
const String apCleAgeLimiteEnfant = 'rh.assurancePersonnel.ageLimiteEnfant';
const String apCleJustificatif = 'rh.assurancePersonnel.justificatif';
const String apClePlafondMode = 'rh.assurancePersonnel.plafondMode';
const String apClePlafondAnnuel = 'rh.assurancePersonnel.plafondAnnuel';
const String apCleSeuilAlerte = 'rh.assurancePersonnel.seuilAlertePlafondPct';
const List<String> apClesParametres = [apCleQuotaConjoints, apCleQuotaEnfants, apCleAgeLimiteEnfant, apCleJustificatif, apClePlafondMode, apClePlafondAnnuel, apCleSeuilAlerte];

/// Les deux régimes du justificatif (M10-FAM-03).
const String apJustificatifAverti = 'averti';
const String apJustificatifExige = 'exige';

/// Les définitions des paramètres du module, versées au registre (`definitionsParametres`). Aucune limite n'est semée : la Direction les fixe.
List<DefinitionParametre> apDefinitionsParametres() {
  const source = 'Aucune valeur proposée d’avance : la clinique la fixe';
  const applique = 'Assurance du personnel (M10) : fiche agent et famille, émission des bons';
  DefinitionParametre entier(String cle, String libelle, String aide, {int? max}) =>
      DefinitionParametre(cle: cle, famille: 'rh', type: TypeParametre.entier, defaut: 0, min: 0, max: max, libelle: libelle, aide: aide, source: source, branche: true, appliquePar: applique);
  return [
    entier(apCleQuotaConjoints, 'Assurance du personnel : nombre maximal de conjoints couverts par agent', 'Nombre d’ayants droit « conjoint » ACTIFS qu’un agent peut déclarer. 0 : aucune limite.'),
    entier(apCleQuotaEnfants, 'Assurance du personnel : nombre maximal d’enfants couverts par agent', 'Nombre d’ayants droit « enfant » ACTIFS qu’un agent peut déclarer. 0 : aucune limite.'),
    entier(apCleAgeLimiteEnfant, 'Assurance du personnel : âge limite des enfants couverts (années)',
        'Un enfant cesse d’être couvert le jour où il atteint cet âge : son statut passe à « expiré », plus aucun bon n’est émis pour lui. 0 : aucune limite d’âge.'),
    const DefinitionParametre(
        cle: apCleJustificatif,
        famille: 'rh',
        type: TypeParametre.choix,
        defaut: apJustificatifAverti,
        choix: [apJustificatifAverti, apJustificatifExige],
        libellesChoix: {apJustificatifAverti: 'Averti (l’enregistrement reste possible)', apJustificatifExige: 'Exigé (refus sans justificatif)'},
        libelle: 'Assurance du personnel : justificatif du lien familial',
        aide: 'Le justificatif d’un ayant droit (intitulé de la pièce et fichier numérisé) est soit exigé à l’enregistrement, soit seulement signalé comme manquant. Valeur d’attente : averti, à valider par la Direction.',
        source: 'Proposition à valider : aucun document ne fixe ce régime',
        branche: true,
        appliquePar: applique),
    const DefinitionParametre(
        cle: apClePlafondMode,
        famille: 'rh',
        type: TypeParametre.choix,
        defaut: apPlafondIllimite,
        choix: [apPlafondIllimite, apPlafondFoyer, apPlafondIndividuel],
        libellesChoix: apLibellesPlafond,
        libelle: 'Assurance du personnel : mode du plafond annuel',
        aide: 'Le plafond annuel de prise en charge s’applique au foyer (l’agent et ses ayants droit ensemble), à chaque bénéficiaire, ou ne s’applique pas. Sans montant de plafond, la prise en charge est illimitée.',
        source: source,
        branche: true,
        appliquePar: applique),
    entier(apClePlafondAnnuel, 'Assurance du personnel : plafond annuel (FCFA)',
        'Valeur maximale des soins pris en charge sur l’année civile (tarif des actes + coût moyen pondéré des médicaments). 0 : illimité.'),
    entier(apCleSeuilAlerte, 'Assurance du personnel : seuil « proche du plafond » (%)',
        'Part du plafond consommée à partir de laquelle un agent est signalé « proche du plafond » au tableau de bord et au répertoire. 0 : aucun signalement avant le plafond.',
        max: 100),
  ];
}

/// Les réglages du module EN VIGUEUR à une date. `null` = aucune limite.
class ReglagesAssurancePersonnel {
  const ReglagesAssurancePersonnel({this.quotaConjoints, this.quotaEnfants, this.ageLimiteEnfant, this.justificatifExige = false, this.plafondMode = apPlafondIllimite, this.plafondAnnuel, this.seuilAlertePct});

  /// Lit les réglages par [lire] (clé → valeur en vigueur). Une valeur absente, illisible, nulle ou négative vaut « aucune limite » : rien n'est inventé.
  factory ReglagesAssurancePersonnel.depuis(Object? Function(String cle) lire) {
    int? positif(String cle) {
      final v = lire(cle);
      final n = v is num ? v : num.tryParse('${v ?? ''}'.trim());
      return n != null && n.isFinite && n > 0 ? n.round() : null;
    }

    final mode = '${lire(apClePlafondMode) ?? ''}';
    final plafond = positif(apClePlafondAnnuel);
    final seuil = positif(apCleSeuilAlerte);
    return ReglagesAssurancePersonnel(
      quotaConjoints: positif(apCleQuotaConjoints),
      quotaEnfants: positif(apCleQuotaEnfants),
      ageLimiteEnfant: positif(apCleAgeLimiteEnfant),
      justificatifExige: lire(apCleJustificatif) == apJustificatifExige,
      plafondMode: plafond == null || !(mode == apPlafondFoyer || mode == apPlafondIndividuel) ? apPlafondIllimite : mode,
      plafondAnnuel: plafond,
      seuilAlertePct: seuil != null && seuil <= 100 ? seuil : null,
    );
  }

  final int? quotaConjoints;
  final int? quotaEnfants;
  final int? ageLimiteEnfant;
  final bool justificatifExige;
  final String plafondMode;
  final int? plafondAnnuel;
  final int? seuilAlertePct;

  /// M10-PLF-01 : sans montant ou sans mode, la prise en charge est illimitée.
  bool get illimite => plafondMode == apPlafondIllimite || plafondAnnuel == null;
}

/// Un refus NOMMÉ : le code (stable), le motif (lisible) et le geste de correction.
class RefusM10 {
  const RefusM10(this.code, this.motif, this.geste);
  final String code;
  final String motif;
  final String geste;
  Map<String, Object?> toJson() => {'code': code, 'motif': motif, 'geste': geste};
  @override
  String toString() => '$code : $motif $geste';
}

bool _vrai(Object? v) => !(v == null || v == false || '$v'.trim().isEmpty);
String _t(Object? v) => '${v ?? ''}'.trim();
String _jour(Object? v) {
  final s = _t(v);
  return s.length >= 10 ? s.substring(0, 10) : s;
}

double _n(Object? v) => v is num && v.isFinite ? v.toDouble() : (double.tryParse(_t(v)) ?? 0);

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Âge et statut d'un ayant droit (M10-FAM-02)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// L'âge révolu à [date] d'une personne née le [naissance] (jours `AAAA-MM-JJ`) ; `null` si une date manque ou est illisible (« non calculable » n'est pas zéro).
int? apAge(Object? naissance, Object? date) {
  final n = DateTime.tryParse(_jour(naissance)), d = DateTime.tryParse(_jour(date));
  if (n == null || d == null || d.isBefore(n)) return null;
  var a = d.year - n.year;
  if (d.month < n.month || (d.month == n.month && d.day < n.day)) a--;
  return a;
}

/// Le jour où un enfant né le [naissance] ATTEINT [ageLimite] : à cette date il n'est plus couvert. `null` sans limite ou sans date de naissance.
/// Un enfant né un 29 février atteint son âge le 1er mars d'une année non bissextile.
String? apDateLimiteAge(Object? naissance, int? ageLimite) {
  final n = DateTime.tryParse(_jour(naissance));
  if (n == null || ageLimite == null || ageLimite <= 0) return null;
  final d = DateTime.utc(n.year + ageLimite, n.month, n.day);
  return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// Le statut d'un ayant droit à [date] : « désactivé » dès sa date de désactivation (geste ou clôture des droits de l'agent) ; « expiré » dès que l'enfant atteint l'âge limite ;
/// « actif » sinon. Un enfant sans date de naissance n'est pas réputé expiré (non calculable).
String apStatutMembre(ApFiche membre, {Object? naissance, required ReglagesAssurancePersonnel reglages, required String date}) {
  final fin = _jour(membre['desactiveLe']);
  if (fin.isNotEmpty && fin.compareTo(_jour(date)) <= 0) return apMembreDesactive;
  if (membre['lien'] == apLienEnfant) {
    final limite = apDateLimiteAge(naissance, reglages.ageLimiteEnfant);
    if (limite != null && limite.compareTo(_jour(date)) <= 0) return apMembreExpire;
  }
  return apMembreActif;
}

/// Les droits de l'agent sont-ils ouverts à [date] ? Clos APRÈS la date de clôture (le jour du départ est le dernier jour couvert) ; non ouverts avant le début de couverture.
/// Sans fiche de droits : ouverts (tout agent du personnel est couvert, la fiche ne porte que ce qui s'en écarte).
({bool ouverts, RefusM10? refus}) apDroitsA(ApFiche? droits, String date, {String agent = ''}) {
  final j = _jour(date);
  final nom = agent.isEmpty ? 'cet agent' : agent;
  final cloture = _jour(droits?['clotureLe']);
  if (cloture.isNotEmpty && j.compareTo(cloture) > 0) {
    return (
      ouverts: false,
      refus: RefusM10('M10_DROITS_CLOS', 'Les droits de $nom sont clos depuis le $cloture${_vrai(droits?['clotureMotif']) ? ' (${_t(droits?['clotureMotif'])})' : ''} : plus aucun bon de prise en charge.',
          'Facturer en caisse, au parcours ordinaire (facture normalisée).')
    );
  }
  final debut = _jour(droits?['debutCouverture']);
  if (debut.isNotEmpty && j.compareTo(debut) < 0) {
    return (ouverts: false, refus: RefusM10('M10_COUVERTURE_NON_OUVERTE', 'La couverture de $nom ne commence que le $debut.', 'Facturer en caisse, ou corriger le début de couverture à la fiche de l’agent.'));
  }
  return (ouverts: true, refus: null);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Ayants droit (M10-FAM-01 à 04)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le contrôle de l'AJOUT d'un ayant droit à l'agent [agentId].
///
/// [saisie] : `{patientId, lien, justificatifIntitule, documentId}` ; [patient] : le dossier choisi (`null` s'il n'existe pas) ; [membres] : TOUS les ayants droit, de tous les
/// agents ; [naissances] : date de naissance par dossier patient ; [droits] : la fiche de droits de l'agent. Rend le refus nommé, ou les avertissements non bloquants.
({RefusM10? refus, List<String> avertissements}) apControlerAjoutMembre({
  required String agentId,
  required ApFiche saisie,
  required ApFiche? patient,
  required Iterable<ApFiche> membres,
  required Map<String, Object?> naissances,
  required ReglagesAssurancePersonnel reglages,
  required String date,
  ApFiche? droits,
}) {
  ({RefusM10? refus, List<String> avertissements}) non(String code, String motif, String geste) => (refus: RefusM10(code, motif, geste), avertissements: const []);
  final d = apDroitsA(droits, date);
  if (!d.ouverts) return (refus: d.refus, avertissements: const []);
  final lien = _t(saisie['lien']);
  if (lien != apLienConjoint && lien != apLienEnfant) {
    return non('M10_FAM_LIEN_INVALIDE', 'Le lien avec l’agent doit être « conjoint » ou « enfant ».', 'Choisir le lien dans la liste.');
  }
  // M10-FAM-01 : un dossier patient propre.
  if (patient == null || !_vrai(saisie['patientId'])) {
    return non('M10_FAM_01_DOSSIER_REQUIS', 'Chaque membre de la famille a son propre dossier patient.', 'Choisir le dossier du membre, ou le créer depuis cette fenêtre.');
  }
  if (_t(patient['personnelId']) == agentId) {
    return non('M10_FAM_01_DOSSIER_DE_L_AGENT', 'Ce dossier patient est celui de l’agent lui-même : un ayant droit ne partage pas le dossier de l’agent.', 'Choisir le dossier du membre, ou le créer depuis cette fenêtre.');
  }
  final pid = _t(saisie['patientId']);
  String statut(ApFiche m) => apStatutMembre(m, naissance: naissances[_t(m['patientId'])], reglages: reglages, date: date);
  final vivants = [for (final m in membres) if (m['statut'] != 'archive' && statut(m) == apMembreActif) m];
  // M10-FAM-04 : ayant droit actif d'un seul agent.
  final deja = vivants.where((m) => _t(m['patientId']) == pid).firstOrNull;
  if (deja != null) {
    return non('M10_FAM_04_DEJA_AYANT_DROIT',
        _t(deja['agentId']) == agentId ? 'Ce patient est déjà un ayant droit actif de cet agent.' : 'Ce patient est déjà l’ayant droit actif d’un autre agent : un patient n’est rattaché qu’à un seul agent.',
        'Désactiver d’abord le rattachement existant, s’il n’a plus lieu d’être.');
  }
  // M10-FAM-02 : quotas et âge limite.
  final duFoyer = vivants.where((m) => _t(m['agentId']) == agentId);
  final quota = lien == apLienConjoint ? reglages.quotaConjoints : reglages.quotaEnfants;
  final nb = duFoyer.where((m) => m['lien'] == lien).length;
  if (quota != null && nb >= quota) {
    return non(lien == apLienConjoint ? 'M10_FAM_02_QUOTA_CONJOINTS' : 'M10_FAM_02_QUOTA_ENFANTS',
        'Le quota est atteint : $nb ${lien == apLienConjoint ? 'conjoint(s)' : 'enfant(s)'} actif(s) pour $quota permis.', 'Désactiver un ayant droit qui n’a plus lieu d’être, ou faire relever le quota par la Direction (paramètres).');
  }
  if (lien == apLienEnfant && reglages.ageLimiteEnfant != null) {
    final age = apAge(patient['dateNaissance'], date);
    if (age == null) {
      return non('M10_FAM_02_NAISSANCE_REQUISE', 'L’âge limite des enfants est de ${reglages.ageLimiteEnfant} ans : la date de naissance de l’enfant est nécessaire.', 'Renseigner la date de naissance au dossier patient.');
    }
    if (age >= reglages.ageLimiteEnfant!) {
      return non('M10_FAM_02_AGE_LIMITE', 'Cet enfant a $age ans : l’âge limite de couverture (${reglages.ageLimiteEnfant} ans) est atteint.', 'Le soigner au parcours ordinaire (facture normalisée).');
    }
  }
  // M10-FAM-03 : justificatif (intitulé + fichier).
  final manque = [if (!_vrai(saisie['justificatifIntitule'])) 'l’intitulé de la pièce', if (!_vrai(saisie['documentId'])) 'le fichier numérisé'];
  if (manque.isNotEmpty) {
    if (reglages.justificatifExige) {
      return non('M10_FAM_03_JUSTIFICATIF_REQUIS', 'Le justificatif du lien familial est exigé : il manque ${manque.join(' et ')}.', 'Saisir l’intitulé de la pièce et joindre son fichier.');
    }
    return (refus: null, avertissements: ['Justificatif incomplet : il manque ${manque.join(' et ')}.']);
  }
  return (refus: null, avertissements: const []);
}

/// DÉSACTIVER un ayant droit à [date] (RG-14 : il reste lisible, avec l'historique de ses bons). Motif et auteur obligatoires.
({RefusM10? refus, ApFiche patch}) apDesactiverMembre(ApFiche membre, {required String date, required String motif, required String auteur}) {
  if (_vrai(membre['desactiveLe'])) {
    return (refus: const RefusM10('M10_FAM_DEJA_DESACTIVE', 'Cet ayant droit est déjà désactivé.', 'Rien à faire.'), patch: const {});
  }
  if (_t(motif).isEmpty || _t(auteur).isEmpty || _jour(date).isEmpty) {
    return (refus: const RefusM10('M10_FAM_DESACTIVATION_INCOMPLETE', 'Désactiver un ayant droit demande une date, un motif et un auteur.', 'Saisir la date et le motif.'), patch: const {});
  }
  return (refus: null, patch: {'desactiveLe': _jour(date), 'desactiveMotif': _t(motif), 'desactivePar': _t(auteur)});
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Bons : valeur, consommation, plafond (M10-PLF-01 à 03)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// La valeur d'une ligne de bon : quantité × prix unitaire (le TARIF d'un acte, le PAMP d'un produit). `null` quand le prix n'est pas connu : « à valoriser », jamais zéro.
double? apValeurLigne(ApFiche ligne) {
  final pu = ligne['prixUnitaire'];
  if (pu is! num || !pu.isFinite || pu <= 0) return null;
  return _n(ligne['quantite']) * pu;
}

Iterable<ApFiche> _lignes(ApFiche bon) sync* {
  final ls = bon['lignes'];
  if (ls is! List) return;
  for (final l in ls) {
    if (l is Map) yield l.cast<String, Object?>();
  }
}

/// La valeur statistique d'un bon (M10-PLF-02) : la somme de ses lignes valorisées ; [nature] restreint aux actes ou aux produits.
double apValeurBon(ApFiche bon, {String? nature}) => _lignes(bon).where((l) => nature == null || l['nature'] == nature).fold(0.0, (a, l) => a + (apValeurLigne(l) ?? 0));

/// Le nombre de lignes d'un bon sans prix connu.
int apLignesAValoriser(ApFiche bon) => _lignes(bon).where((l) => apValeurLigne(l) == null).length;

bool _bonCompte(ApFiche b) => b['statut'] != 'archive' && b['statutBon'] != apBonAnnule;

/// La CONSOMMATION de l'année [annee] : les bons validés (ni annulés ni archivés) de l'agent [agentId], restreints au bénéficiaire [patientId] s'il est donné.
double apConsommation(Iterable<ApFiche> bons, {required String agentId, String? patientId, required int annee}) {
  var s = 0.0;
  for (final b in bons) {
    if (!_bonCompte(b) || _t(b['agentId']) != agentId) continue;
    if (!_jour(b['date']).startsWith('${annee.toString().padLeft(4, '0')}-')) continue;
    if (patientId != null && _t(b['patientId']) != patientId) continue;
    s += apValeurBon(b);
  }
  return s;
}

/// La situation d'un foyer ou d'un bénéficiaire au regard du plafond. [plafond] et [solde] sont `null` quand la prise en charge est illimitée.
class SituationPlafond {
  const SituationPlafond({required this.mode, required this.plafond, required this.consomme, required this.etat});
  final String mode;
  final int? plafond;
  final double consomme;
  final String etat;
  double? get solde => plafond == null ? null : plafond! - consomme;
  Map<String, Object?> toJson() => {'mode': mode, 'plafond': plafond, 'consomme': consomme, 'solde': solde, 'etat': etat};
}

String _etat(ReglagesAssurancePersonnel r, double consomme) {
  if (r.illimite) return apSituationIllimitee;
  final p = r.plafondAnnuel!;
  if (consomme > p) return apSituationDepassee;
  if (consomme == p) return apSituationAtteinte;
  if (r.seuilAlertePct != null && consomme * 100 >= p * r.seuilAlertePct!) return apSituationProche;
  return apSituationDisponible;
}

/// M10-PLF-01 : la situation à l'année [annee]. Plafond par FOYER : toute la consommation de l'agent et de ses ayants droit ; INDIVIDUEL : celle du seul bénéficiaire
/// [patientId] ; ILLIMITÉ : la consommation est mesurée, rien ne la borne.
SituationPlafond apSituationPlafond({required ReglagesAssurancePersonnel reglages, required Iterable<ApFiche> bons, required String agentId, String? patientId, required int annee}) {
  final individuel = !reglages.illimite && reglages.plafondMode == apPlafondIndividuel;
  final c = apConsommation(bons, agentId: agentId, patientId: individuel ? (patientId ?? '') : null, annee: annee);
  return SituationPlafond(mode: reglages.illimite ? apPlafondIllimite : reglages.plafondMode, plafond: reglages.illimite ? null : reglages.plafondAnnuel, consomme: c, etat: _etat(reglages, c));
}

const List<String> _gravite = [apSituationIllimitee, apSituationDisponible, apSituationProche, apSituationAtteinte, apSituationDepassee];

/// La situation d'un AGENT au répertoire : la consommation de tout le foyer ; au plafond individuel, l'état est celui du bénéficiaire le plus avancé et le solde le plus
/// faible des soldes ([patientIds] : les dossiers de l'agent et de ses ayants droit).
SituationPlafond apSituationAgent({required ReglagesAssurancePersonnel reglages, required Iterable<ApFiche> bons, required String agentId, required Iterable<String> patientIds, required int annee}) {
  final l = bons.toList();
  final total = apConsommation(l, agentId: agentId, annee: annee);
  if (reglages.illimite || reglages.plafondMode != apPlafondIndividuel) {
    return SituationPlafond(mode: reglages.illimite ? apPlafondIllimite : apPlafondFoyer, plafond: reglages.illimite ? null : reglages.plafondAnnuel, consomme: total, etat: _etat(reglages, total));
  }
  var pire = apSituationDisponible;
  var max = 0.0;
  for (final p in patientIds.toSet()) {
    final c = apConsommation(l, agentId: agentId, patientId: p, annee: annee);
    if (c > max) max = c;
    final e = _etat(reglages, c);
    if (_gravite.indexOf(e) > _gravite.indexOf(pire)) pire = e;
  }
  return SituationPlafond(mode: apPlafondIndividuel, plafond: reglages.plafondAnnuel, consomme: max, etat: pire);
}

/// La dérogation au plafond (M10-PLF-03) : qui, quand (horodatage ISO), pourquoi.
class DerogationPlafond {
  const DerogationPlafond({required this.par, required this.le, required this.motif});
  final String par;
  final String le;
  final String motif;
  Map<String, Object?> toJson() => {'par': par, 'le': le, 'motif': motif};
}

/// Le contrôle de l'ÉMISSION d'un bon à [date] (jour ou instant ISO).
///
/// [agent] : la fiche du personnel (`null` : inconnu) ; [droits] : sa fiche de droits ; [lien] : `agent`, `conjoint` ou `enfant` ; [statutMembre] : le statut LU de l'ayant
/// droit (ignoré pour l'agent) ; [patientId] : le dossier du bénéficiaire ; [lignes] : `[{nature, designation, quantite, prixUnitaire}]` ; [bons] : le registre.
/// M10-PLF-03 : au-delà du plafond, REFUS nommé (l'excédent se facture en caisse normale) sauf [derogation] complète accordée par un détenteur du geste ([peutDeroger]).
/// Rend la valeur du bon, le dépassement (0 sans dépassement) et la situation AVANT ce bon.
({RefusM10? refus, double valeur, double depassement, SituationPlafond situation}) apControlerEmission({
  required ApFiche? agent,
  required ApFiche? droits,
  required String lien,
  String statutMembre = apMembreActif,
  required String patientId,
  required List<ApFiche> lignes,
  required ReglagesAssurancePersonnel reglages,
  required Iterable<ApFiche> bons,
  required String date,
  DerogationPlafond? derogation,
  bool peutDeroger = false,
}) {
  final agentId = _t(agent?['id']);
  final annee = DateTime.tryParse(_jour(date))?.year ?? 0;
  final situation = apSituationPlafond(reglages: reglages, bons: bons, agentId: agentId, patientId: patientId, annee: annee);
  final valeur = lignes.fold(0.0, (a, l) => a + (apValeurLigne(l) ?? 0));
  ({RefusM10? refus, double valeur, double depassement, SituationPlafond situation}) non(RefusM10 r, [double dep = 0]) => (refus: r, valeur: valeur, depassement: dep, situation: situation);
  if (agent == null || agentId.isEmpty) return non(const RefusM10('M10_AGENT_INCONNU', 'Cet agent n’est pas à la liste du personnel.', 'Choisir un agent du répertoire.'));
  final d = apDroitsA(droits, date, agent: _t(agent['nomComplet']));
  if (!d.ouverts) return non(d.refus!);
  if (!apLibellesLiens.containsKey(lien)) return non(const RefusM10('M10_FAM_LIEN_INVALIDE', 'Le bénéficiaire doit être l’agent, un conjoint ou un enfant.', 'Choisir le bénéficiaire dans la liste.'));
  if (patientId.isEmpty) return non(const RefusM10('M10_FAM_01_DOSSIER_REQUIS', 'Le bénéficiaire n’a pas de dossier patient : un bon se rattache toujours à un dossier.', 'Lier ou créer le dossier patient à la fiche de l’agent.'));
  if (lien != apLienAgent && statutMembre == apMembreExpire) {
    return non(const RefusM10('M10_BENEFICIAIRE_EXPIRE', 'Cet ayant droit a atteint l’âge limite de couverture : ses droits ont expiré.', 'Le soigner au parcours ordinaire (facture normalisée).'));
  }
  if (lien != apLienAgent && statutMembre != apMembreActif) {
    return non(const RefusM10('M10_BENEFICIAIRE_DESACTIVE', 'Cet ayant droit est désactivé : plus aucun bon n’est émis pour lui.', 'Le soigner au parcours ordinaire (facture normalisée).'));
  }
  if (lignes.isEmpty) return non(const RefusM10('M10_BON_VIDE', 'Un bon porte au moins un acte ou un produit.', 'Ajouter une ligne.'));
  if (lignes.any((l) => !(_n(l['quantite']) > 0))) return non(const RefusM10('M10_BON_QUANTITE', 'Chaque ligne du bon porte une quantité strictement positive.', 'Corriger la quantité.'));
  if (situation.plafond == null) return (refus: null, valeur: valeur, depassement: 0, situation: situation);
  final depassement = situation.consomme + valeur - situation.plafond!;
  if (depassement <= 0) return (refus: null, valeur: valeur, depassement: 0, situation: situation);
  if (derogation == null) {
    final solde = situation.solde! > 0 ? situation.solde! : 0;
    return non(
        RefusM10('M10_PLF_03_DEPASSEMENT',
            'Le plafond annuel (${money(situation.plafond)}${situation.mode == apPlafondFoyer ? ', par foyer' : ', par bénéficiaire'}) serait dépassé de ${money(depassement)} : déjà consommé ${money(situation.consomme)}, ce bon ${money(valeur)}, solde ${money(solde)}.',
            'Limiter le bon au solde et facturer l’excédent en caisse normale (facture normalisée), ou faire accorder une dérogation par la Direction ou les Ressources humaines.'),
        depassement);
  }
  if (!peutDeroger) {
    return non(const RefusM10('GESTE_RESERVE', 'Déroger au plafond de l’assurance du personnel est réservé aux rôles qui détiennent ce droit.', 'Demander à la Direction le geste « $gesteRhAssuranceDerogerPlafond ».'), depassement);
  }
  if (_t(derogation.par).isEmpty || _t(derogation.le).isEmpty || _t(derogation.motif).isEmpty) {
    return non(const RefusM10('M10_PLF_03_DEROGATION_INCOMPLETE', 'Une dérogation au plafond est horodatée, signée et motivée.', 'Saisir le motif de la dérogation.'), depassement);
  }
  return (refus: null, valeur: valeur, depassement: depassement, situation: situation);
}

/// ANNULER un bon (RG-14 : il reste au registre, marqué « annulé », et ne compte plus à la consommation). Motif et auteur obligatoires. Les produits qu'il porte
/// réintègrent le stock par la fonction du stock, appelée par le poste AVANT d'écrire ce correctif.
({RefusM10? refus, ApFiche patch}) apAnnulerBon(ApFiche bon, {required String motif, required String auteur, required String instant}) {
  if (bon['statutBon'] == apBonAnnule) return (refus: const RefusM10('M10_BON_DEJA_ANNULE', 'Ce bon est déjà annulé.', 'Rien à faire.'), patch: const {});
  if (_t(motif).isEmpty || _t(auteur).isEmpty) {
    return (refus: const RefusM10('M10_BON_ANNULATION_MOTIF', 'Annuler un bon demande un motif et un auteur.', 'Saisir le motif de l’annulation.'), patch: const {});
  }
  return (refus: null, patch: {'statutBon': apBonAnnule, 'annuleLe': instant, 'annulePar': _t(auteur), 'annuleMotif': _t(motif)});
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Départ de l'agent : clôture en cascade
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// CLÔTURER LES DROITS d'un agent à [date] (son départ) : la fiche de droits reçoit la date, le motif et l'auteur ; CHAQUE ayant droit encore ouvert est désactivé à la même
/// date (cascade). Rien n'est supprimé : les dossiers médicaux et l'historique des bons restent ; après la date, tout bon est refusé (`M10_DROITS_CLOS`) et la famille revient
/// au parcours ordinaire, normalisé. [membres] : les ayants droit de CET agent.
({RefusM10? refus, ApFiche droitsPatch, List<({Object? id, ApFiche patch})> membres}) apCloturerDroits({
  required ApFiche? droits,
  required Iterable<ApFiche> membres,
  required String date,
  required String motif,
  required String auteur,
  required String instant,
}) {
  ({RefusM10? refus, ApFiche droitsPatch, List<({Object? id, ApFiche patch})> membres}) non(String code, String m, String g) => (refus: RefusM10(code, m, g), droitsPatch: const {}, membres: const []);
  if (_vrai(droits?['clotureLe'])) return non('M10_DROITS_DEJA_CLOS', 'Les droits de cet agent sont déjà clos depuis le ${_jour(droits?['clotureLe'])}.', 'Rien à faire.');
  final j = _jour(date);
  if (DateTime.tryParse(j) == null) return non('M10_DEPART_DATE_REQUISE', 'La clôture des droits porte la date du départ.', 'Saisir la date du départ.');
  if (_t(motif).isEmpty) return non('M10_DEPART_MOTIF_REQUIS', 'La clôture des droits porte son motif.', 'Saisir le motif du départ.');
  if (_t(auteur).isEmpty) return non('M10_DEPART_AUTEUR_REQUIS', 'Aucune action n’est anonyme : la clôture porte son auteur.', 'Ouvrir une session nominative.');
  final debut = _jour(droits?['debutCouverture']);
  if (debut.isNotEmpty && j.compareTo(debut) < 0) return non('M10_DEPART_AVANT_COUVERTURE', 'La date du départ ($j) précède le début de couverture ($debut).', 'Corriger la date.');
  return (
    refus: null,
    droitsPatch: {'clotureLe': j, 'clotureMotif': _t(motif), 'cloturePar': _t(auteur), 'clotureHorodatage': instant},
    membres: [
      for (final m in membres)
        if (m['statut'] != 'archive' && !_vrai(m['desactiveLe']))
          (id: m['id'], patch: <String, Object?>{'desactiveLe': j, 'desactiveMotif': 'Clôture des droits de l’agent : ${_t(motif)}', 'desactivePar': _t(auteur), 'clotureCascade': true})
    ],
  );
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Répertoire et tableau de bord
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// LES LIGNES DU RÉPERTOIRE : une par agent de la liste du personnel (la liste fait foi : aucun agent n'est saisi ici), avec ses ayants droit actifs, son plafond, sa
/// consommation de l'année de [date], son solde et le statut de ses droits. Le dossier patient d'un agent est celui qui porte son `personnelId`.
List<ApFiche> apLignesRepertoire({
  required Iterable<ApFiche> personnel,
  required Iterable<ApFiche> droits,
  required Iterable<ApFiche> membres,
  required Iterable<ApFiche> patients,
  required Iterable<ApFiche> bons,
  required ReglagesAssurancePersonnel reglages,
  required String date,
}) {
  final annee = DateTime.tryParse(_jour(date))?.year ?? 0;
  final parAgent = {for (final d in droits) if (d['statut'] != 'archive') _t(d['agentId']): d};
  final pats = patients.toList();
  final naissances = {for (final p in pats) _t(p['id']): p['dateNaissance']};
  final dossiers = {for (final p in pats) if (_vrai(p['personnelId']) && p['statut'] != 'archive') _t(p['personnelId']): p};
  final tous = membres.where((m) => m['statut'] != 'archive').toList();
  final registre = bons.toList();
  return [
    for (final e in personnel)
      () {
        final id = _t(e['id']);
        final d = parAgent[id];
        final ouverts = apDroitsA(d, date).ouverts;
        final famille = tous.where((m) => _t(m['agentId']) == id).toList();
        final actifs = famille.where((m) => apStatutMembre(m, naissance: naissances[_t(m['patientId'])], reglages: reglages, date: date) == apMembreActif).length;
        final dossier = dossiers[id];
        final s = apSituationAgent(reglages: reglages, bons: registre, agentId: id, patientIds: [if (dossier != null) _t(dossier['id']), for (final m in famille) _t(m['patientId'])], annee: annee);
        return <String, Object?>{
          'id': id,
          'agentId': id,
          'matricule': e['matricule'],
          'agent': _vrai(e['nomComplet']) ? e['nomComplet'] : '${e['nom'] ?? ''} ${e['prenom'] ?? ''}'.trim(),
          'service': e['service'],
          'fonction': e['poste'] ?? e['fonction'],
          'statutContrat': e['statut'],
          'patientId': dossier?['id'],
          'patientCode': dossier?['code'],
          'debutCouverture': d?['debutCouverture'],
          'clotureLe': d?['clotureLe'],
          'ayantsDroitActifs': actifs,
          'ayantsDroit': famille.length,
          'plafond': s.plafond,
          'consomme': s.consomme,
          'solde': s.solde,
          'situation': s.etat,
          'droits': ouverts ? apDroitsOuverts : apDroitsClos,
        };
      }()
  ];
}

/// LES LIGNES DU SUIVI : une par ligne de bon, avec le mois, l'agent, le lien du bénéficiaire, le service, le statut du bon, la nature et la valeur (tarif ou PAMP).
List<ApFiche> apLignesSuivi(Iterable<ApFiche> bons) => [
      for (final b in bons)
        if (b['statut'] != 'archive')
          for (final l in _lignes(b))
            {
              'id': '${b['id']}:${l['id'] ?? l['designation']}',
              'bonId': b['id'],
              'numero': b['numero'] ?? b['id'],
              'date': _jour(b['date']),
              'mois': _jour(b['date']).length >= 7 ? _jour(b['date']).substring(0, 7) : '',
              'agentId': b['agentId'],
              'agent': b['agent'],
              'matricule': b['matricule'],
              'lien': b['lien'],
              'beneficiaire': b['beneficiaire'],
              'service': _vrai(l['service']) ? l['service'] : b['service'],
              'statutBon': b['statutBon'] ?? apBonValide,
              'nature': l['nature'],
              'designation': l['designation'],
              'quantite': l['quantite'],
              'valeur': apValeurLigne(l),
            }
    ];

/// Les indicateurs du tableau de bord sur des lignes de suivi DÉJÀ filtrées : les bons annulés ne comptent pas à la valeur.
({int bons, double valeur, double actes, double medicaments, int aValoriser, int annules, Map<String, double> parMois}) apTotauxSuivi(Iterable<ApFiche> lignes) {
  final ids = <Object?>{}, annules = <Object?>{};
  var actes = 0.0, meds = 0.0, att = 0;
  final mois = <String, double>{};
  for (final l in lignes) {
    if (l['statutBon'] == apBonAnnule) {
      annules.add(l['bonId']);
      continue;
    }
    ids.add(l['bonId']);
    final v = l['valeur'];
    if (v is! num) {
      att++;
      continue;
    }
    l['nature'] == apLigneProduit ? meds += v : actes += v;
    mois['${l['mois']}'] = (mois['${l['mois']}'] ?? 0) + v;
  }
  return (bons: ids.length, valeur: actes + meds, actes: actes, medicaments: meds, aValoriser: att, annules: annules.length, parMois: mois);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Numérotation et vérification d'un bon (QR de contrôle interne)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// La série de numérotation PROPRE des bons M10 (référentiel de numérotation, paramétrable) : jamais la série des factures.
const String apSerieBons = 'rh.bons-personnel';

/// Les statuts rendus par la vérification d'un bon.
const String apVerifValide = 'valide';
const String apVerifAnnule = 'annule';
const String apVerifExpireDepart = 'expire_depart';
const String apVerifIntrouvable = 'introuvable';
const Map<String, String> apLibellesVerification = {
  apVerifValide: 'Valide',
  apVerifAnnule: 'Annulé',
  apVerifExpireDepart: 'Expiré par le départ de l’agent',
  apVerifIntrouvable: 'Introuvable',
};

/// Le refus d'enregistrer l'exécution d'un bon sans le geste réservé (laboratoire, imagerie, pharmacie d'origine).
const RefusM10 apRefusExecutionReservee = RefusM10('GESTE_RESERVE', 'Enregistrer l’exécution d’un bon de prise en charge est réservé aux rôles qui détiennent ce droit.', 'Demander à la Direction le geste « $gesteRhAssuranceVerifierBon ».');

/// LIT le contenu d'un QR de contrôle interne (`M10|<clinique>|<n° du bon>|<matricule>|<date>|<montant>`), ou un numéro de bon saisi à la main. L'ancien contenu
/// (`M10;<n°>;<matricule>;<date>`) reste lu. Rend le numéro et le matricule lus (`null` : absent).
({String? numero, String? matricule}) apLireQr(String contenu) {
  final s = contenu.trim();
  if (s.isEmpty) return (numero: null, matricule: null);
  String? v(List<String> p, int i) => i < p.length && p[i].trim().isNotEmpty ? p[i].trim() : null;
  if (s.startsWith('M10|')) {
    final p = s.split('|');
    return (numero: v(p, 2), matricule: v(p, 3));
  }
  if (s.startsWith('M10;')) {
    final p = s.split(';');
    return (numero: v(p, 1), matricule: v(p, 2));
  }
  return (numero: s, matricule: null);
}

/// VÉRIFIE un bon à [date] : valide ; annulé ; expiré par le départ de l'agent (droits clos avant [date]) ; introuvable. Seul un bon valide s'exécute ; tout autre
/// statut est un REFUS NOMMÉ ([code] : `M10_BON_ANNULE`, `M10_BON_EXPIRE_DEPART`, `M10_BON_INTROUVABLE`) : l'exécution est bloquée.
({String statut, bool executable, String? code, String motif}) apVerifierBon(ApFiche? bon, {ApFiche? droits, required String date}) {
  if (bon == null || bon['statut'] == 'archive') {
    return (statut: apVerifIntrouvable, executable: false, code: 'M10_BON_INTROUVABLE', motif: 'Aucun bon de prise en charge ne porte ce numéro.');
  }
  if (bon['statutBon'] == apBonAnnule) {
    return (statut: apVerifAnnule, executable: false, code: 'M10_BON_ANNULE', motif: 'Ce bon a été annulé${_vrai(bon['annuleLe']) ? ' le ${_jour(bon['annuleLe'])}' : ''}${_vrai(bon['annuleMotif']) ? ' : ${_t(bon['annuleMotif'])}' : ''}.');
  }
  final d = apDroitsA(droits, date);
  if (!d.ouverts && _vrai(droits?['clotureLe'])) {
    return (statut: apVerifExpireDepart, executable: false, code: 'M10_BON_EXPIRE_DEPART', motif: 'Les droits de l’agent sont clos depuis le ${_jour(droits?['clotureLe'])} : ce bon ne s’exécute plus. Parcours ordinaire, facture normalisée.');
  }
  return (statut: apVerifValide, executable: true, code: null, motif: 'Bon valide : les prestations qu’il porte peuvent être exécutées.');
}
