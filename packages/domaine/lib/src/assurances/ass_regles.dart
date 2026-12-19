/// M9 — ASSURANCES, CRÉANCES & RELANCES : les règles chiffrées des dix écrans (`prototype_html/assets/js/modules/m9-assurances.js`).
///
/// Les écrans de la maquette lisaient le magasin ; ces fonctions reçoivent les fiches EN ARGUMENT. Chaque règle est rejouée sur des vecteurs tirés
/// des ÉCRANS RÉELS pilotés dans Chrome (`test/vecteurs/ass_m9.json`, engendré par `prototype_html/build/vecteurs-m9.js`) — jamais écrite de mémoire.
/// La prise en charge elle-même (RG-09, `repartir`) est celle de `caisse/prise_en_charge.dart` : on ne la duplique pas.
library;

import '../parametres/parametres_clinique.dart' show bornesBalanceAgeeAssureurDe;
import '../parametres/listes_reference.dart' show ListesReference;
import '../caisse/prise_en_charge.dart' show niveauxCascade, rangCouverture;
import '../format/format_fr.dart';
import '../format/js.dart';
import '../impression/identite.dart';
import '../referentiels/regles.dart' show joursEntre;
import '../numerotation/numerotation.dart';
import '../parametres/enumerations.dart';
import '../comptabilite/aib_taux.dart' show aibControlerTaux, aibLireTaux;
import '../comptabilite/cpa_v2.dart' show cpaCompteTresorerieAttente;
import '../comptabilite/cpa_syscohada.dart' show CpaComptesSyscohada;

typedef AssFiche = Map<String, Object?>;

// --- dates : la sémantique de `new Date(texte)` de JavaScript ------------------------------------------------------------
final _dateSeule = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// `YYYY-MM-DD` seul = minuit UTC ; avec heure sans fuseau = heure locale ; avec fuseau = cet instant.
DateTime assDate(Object? v) {
  if (v is DateTime) return v;
  final t = '${v ?? ''}';
  if (_dateSeule.hasMatch(t)) return DateTime.parse('${t}T00:00:00Z');
  return DateTime.tryParse(t) ?? DateTime.fromMillisecondsSinceEpoch(0);
}

bool assDateValide(Object? v) =>
    v is DateTime || (v != null && DateTime.tryParse('$v') != null);

/// `C.daysBetween(a, b)` : `Math.round((b − a) / 86 400 000)`.
int assJours(Object? a, DateTime b) => joursEntre(assDate(a), b);

bool _vrai(Object? v) => v != null && v != '' && v != 0 && v != false;
bool _actif(Map f) => f['statut'] != 'archive';
double _n(Object? v) => nombreOuZero(v);

double assSomme(Iterable<AssFiche> l, String cle) =>
    l.fold(0.0, (a, x) => a + _n(x[cle]));

// --- sélections --------------------------------------------------------------------------------------------------------------
/// `assures()` : les patients actifs qui portent une compagnie.
List<AssFiche> assAssures(Iterable<AssFiche> patients) =>
    [for (final p in patients) if (_actif(p) && _vrai(p['assureur'])) p];

/// `facturesAssurance()` : les factures actives qui portent une compagnie.
/// Un CLIENT LIBRE (Direction, 06/12/2026) n'a aucune prise en charge : sa pièce n'apparaît jamais dans le module Assurances, même si un champ de compagnie y traînait.
List<AssFiche> assFacturesAssurance(Iterable<AssFiche> factures) =>
    [for (final f in factures) if (_actif(f) && _vrai(f['assureur']) && f['clientLibre'] != true) f];

/// Une facture du PERSONNEL (prise en charge par la clinique, M10) : elle n'entre dans AUCUN bordereau adressé à une compagnie (Direction, 06/12/2026).
bool assFactureDuPersonnel(AssFiche f) => f['priseEnChargePersonnel'] == true;

/// `creanceAssureur(code)` : la somme des parts assureur (le reliquat des factures prises en charge).
double assCreance(Iterable<AssFiche> facturesAssurance, String code) =>
    assSomme(facturesAssurance.where((f) => f['assureur'] == code), 'partAssurance');

/// `assureurNom(code)` : le nom de la compagnie, à défaut le code lui-même.
String assNomAssureur(String? code, Iterable<AssFiche> assureurs) {
  for (final a in assureurs) {
    if (a['code'] == code) return '${a['nom']}';
  }
  return '$code';
}

/// Les trois tranches d'ancienneté : la fabrique UNIQUE du filtre « Ancienneté de la dette » et de la balance âgée (deux découpages divergents ne se
/// verraient qu'en réunion). Une facture datée d'APRÈS aujourd'hui (jours négatifs) tombe dans la première tranche.
///
/// Les IDENTIFIANTS ne portent plus les bornes dans leur nom (`moins30`, `30a90`, `plus90` : les bornes sont des RÉGLAGES, `assurances.balanceAgeeAssureurBorne1Jours` et
/// `…2Jours`, valeurs d'attente 30 et 90) : `tranche1` = jusqu'à la première borne incluse, `tranche2` = jusqu'à la seconde incluse, `tranche3` = au-delà. Les LIBELLÉS se
/// calculent des bornes en vigueur ([assTranchesDef]).
const assTranches = ['tranche1', 'tranche2', 'tranche3'];

/// Les bornes de la balance des assureurs : les deux nombres de jours.
typedef AssBornes = ({int borne1, int borne2});

/// Les bornes d'ATTENTE : celles que le registre sème (aucun réglage lu).
AssBornes get assBornesAttente => bornesBalanceAgeeAssureurDe(null, null);

/// Une tranche telle que l'écran la dit : son identifiant, le libellé du filtre, celui du compteur et celui, court, de l'en-tête de colonne.
class AssTranche {
  const AssTranche(this.id, this.libelle, this.libelleKpi, this.libelleCourt, this.libelleColonne);
  final String id, libelle, libelleKpi, libelleCourt, libelleColonne;
}

/// Les trois tranches pour ces bornes, DANS L'ORDRE d'ancienneté. Avec les bornes d'attente : « Moins de 30 jours », « De 30 à 90 jours », « Au-delà de 90 jours ».
List<AssTranche> assTranchesDef([AssBornes? bornes]) {
  final b = bornes ?? assBornesAttente;
  return [
    AssTranche('tranche1', 'Moins de ${b.borne1} jours', 'Moins de ${b.borne1} jours', '< ${b.borne1} j', '< ${b.borne1} j'),
    AssTranche('tranche2', 'De ${b.borne1} à ${b.borne2} jours', '${b.borne1} à ${b.borne2} jours', '${b.borne1}-${b.borne2} j', '${b.borne1} – ${b.borne2} j'),
    AssTranche('tranche3', 'Au-delà de ${b.borne2} jours', 'Plus de ${b.borne2} jours', '> ${b.borne2} j', '> ${b.borne2} j'),
  ];
}

String assTrancheDe(int jours, {AssBornes? bornes}) {
  final b = bornes ?? assBornesAttente;
  return jours <= b.borne1 ? 'tranche1' : (jours <= b.borne2 ? 'tranche2' : 'tranche3');
}

double assAnciennete(Iterable<AssFiche> facturesAssurance, String code,
        String tranche, DateTime auj, {AssBornes? bornes}) =>
    assSomme(
        facturesAssurance.where((x) =>
            x['assureur'] == code &&
            assTrancheDe(assJours(x['date'], auj), bornes: bornes) == tranche),
        'partAssurance');

// --- tableau de bord ----------------------------------------------------------------------------------------------------------
class AssKpisDashboard {
  const AssKpisDashboard(
      {required this.compagnies,
      required this.assures,
      required this.valides,
      required this.expirees,
      required this.facturesAssurance,
      required this.creances,
      required this.tauxMoyen});
  final int compagnies, assures, valides, expirees, facturesAssurance;
  final double creances;

  /// `C.sum(assures, 'tauxPriseEnCharge') / n` ; 0 sans assuré.
  final double tauxMoyen;
}

/// La validité de la carte se lit AU MOTEUR (couverture datée) : l'appelant la passe en fonction, il ne s'en fait pas une copie.
AssKpisDashboard assKpisDashboard(
    {required List<AssFiche> assureurs,
    required List<AssFiche> patients,
    required List<AssFiche> factures,
    required bool Function(AssFiche) carteValide}) {
  final a = assAssures(patients);
  final fa = assFacturesAssurance(factures);
  final valides = a.where(carteValide).length;
  return AssKpisDashboard(
      compagnies: assureurs.where(_actif).length,
      assures: a.length,
      valides: valides,
      expirees: a.length - valides,
      facturesAssurance: fa.length,
      creances: assSomme(fa, 'partAssurance'),
      tauxMoyen: a.isEmpty ? 0 : assSomme(a, 'tauxPriseEnCharge') / a.length);
}

// --- compagnies ----------------------------------------------------------------------------------------------------------------
List<String> get assConventions => ListesReference.valeurs('listes.m9.etatsConvention');

String assConvention(AssFiche a) =>
    _vrai(a['convention']) ? '${a['convention']}' : 'Signée';

/// Les cinq filtres avancés du référentiel : chacun répond à une question posée au bureau de la Directrice, pas à une colonne du tableau.
bool assFiltreCompagnie(String filtre, String valeur, AssFiche a,
    {required List<AssFiche> assures,
    required List<AssFiche> facturesAssurance,
    required bool Function(AssFiche) carteValide,
    required DateTime auj,
    AssBornes? bornes}) {
  final code = '${a['code']}';
  final mes = assures.where((x) => x['assureur'] == code).toList();
  switch (filtre) {
    case 'convention':
      return assConvention(a) == valeur;
    case 'creanceEtat':
      final c = assCreance(facturesAssurance, code);
      if (valeur == 'avec') return c > 0;
      if (valeur == 'sans') return c == 0;
      return c > 500000;
    case 'anciennete':
      return assAnciennete(facturesAssurance, code, valeur, auj, bornes: bornes) > 0;
    case 'portefeuille':
      if (valeur == 'aucun') return mes.isEmpty;
      if (valeur == 'petit') return mes.isNotEmpty && mes.length <= 9;
      return mes.length >= 10;
    case 'carte':
      if (mes.isEmpty) return false;
      final expirees = mes.where((x) => !carteValide(x)).length;
      return valeur == 'expiree' ? expirees > 0 : expirees == 0;
  }
  return true;
}

// --- assurés & cartes ---------------------------------------------------------------------------------------------------------
/// « Expire dans N j » (≤ 30 jours) ou « Valide » ; une carte non valide est « Expirée ».
String assValidite(AssFiche p, {required bool valide, required DateTime auj}) {
  if (!valide) return 'Expirée';
  final j = assJours(auj, assDate(p['carteExpiration'])) ;
  return j <= 30 ? 'Expire dans $j j' : 'Valide';
}

/// Résultat de `PR.changerCouverture` : un refus se NOMME ; sinon ce qu'il faut écrire (rien n'est écrasé — la couverture en cours est CLOSE).
class AssChangement {
  const AssChangement.refus(this.motif)
      : ok = false,
        cloture = null,
        reprise = null,
        fermer = null,
        nouvelle = null,
        majPatient = null;
  const AssChangement(
      {required this.reprise,
      required this.fermer,
      this.cloture,
      required this.nouvelle,
      required this.majPatient})
      : ok = true,
        motif = null;
  final bool ok;
  final String? motif;

  /// La couverture du dossier ancien, écrite AVANT d'être close (jamais écrite jusque-là) ; `null` si un historique existait déjà.
  final AssFiche? reprise;

  /// La couverture en cours à clore : `(id, fin)` — `id == null` quand c'est [reprise] (sa `fin` est déjà portée par la fiche).
  final ({String? id, String fin})? fermer;

  /// Ce qui s'écrit sur la couverture close (06/12/2026) : sa date de fin, son statut (clôturée, expirée, résiliée), le motif du changement, l'auteur et l'instant du geste.
  /// `null` quand aucune couverture n'était en cours. Pour [reprise], ces champs sont déjà portés par la fiche.
  final AssFiche? cloture;
  final AssFiche? nouvelle;

  /// Ce que la fiche du dossier reflète : la couverture en force AUJOURD'HUI (une bascule datée du mois prochain ne change rien ce matin).
  final AssFiche? majPatient;
}

String _jour(DateTime d) => iso(d);

/// Les trois façons dont une couverture se termine (Direction, 06/12/2026) : code figé sur la fiche (`statutCouverture`), libellé dit à l'écran.
const assStatutsCloture = {
  'cloturee': 'Clôturée',
  'expiree': 'Expirée',
  'resiliee': 'Résiliée',
};

/// L'état d'une couverture tel que l'historique le dit : « En cours », ou le statut de sa clôture (une couverture close avant le mécanisme se dit « Clôturée »).
String assEtatCouverture(AssFiche c) =>
    !_vrai(c['fin']) ? (assCouvertureSuspendue(c) ? assLibelleSuspendue : 'En cours') : (assStatutsCloture['${c['statutCouverture']}'] ?? assStatutsCloture['cloturee']!);

/// Le libellé d'une couverture SUSPENDUE (Direction, 06/12/2026) : le contrat court toujours, mais la compagnie a suspendu la prise en charge (prime impayée, litige…).
const String assLibelleSuspendue = 'Suspendue';

/// La couverture est-elle suspendue ? Elle porte `suspendue: true` (posé par `assSuspendreCouverture`, levé par `assLeverSuspension`) ; rien n'est effacé : le motif, l'auteur et les dates restent.
bool assCouvertureSuspendue(AssFiche c) => c['suspendue'] == true && !_vrai(c['fin']);

/// Le refus d'une assurance complémentaire saisie sans assurance principale.
const String codeComplementaireSansPrincipale = 'COMPLEMENTAIRE_SANS_PRINCIPALE';

/// Les champs de la saisie d'ouverture du dossier qui ne décrivent que ses couvertures : ils ne s'écrivent pas sur la fiche du patient.
const assChampsCouvertureOuverture = ['tauxConvention', 'matricule', 'couvertureDebut', 'assureur2', 'numeroPolice2', 'matricule2', 'couvertureDebut2', 'carteExpiration2'];

/// L'ASSURANCE S'ENREGISTRE À L'OUVERTURE DU DOSSIER COMME LA PREMIÈRE COUVERTURE DE L'HISTORIQUE (Direction, 06/12/2026) : rang 1 (principale) et, facultative, rang 2
/// (complémentaire), avec numéro de police, matricule, date de début et expiration. Les changements passent ensuite par « Changer d'assurance ». [patient] : la fiche créée (avec son
/// `id`) ; [saisie] : `{assureur, numeroPolice, matricule, couvertureDebut, carteExpiration, assureur2, numeroPolice2, matricule2, couvertureDebut2, carteExpiration2}`.
/// Une date de début non saisie reste vide (« depuis l'ouverture ») : elle ne s'invente pas. Le taux ne se saisit plus sur le patient : il vient de la convention (cascade).
/// Rend le refus nommé (complémentaire sans principale), ou les couvertures à écrire (aucune pour un patient non assuré).
({String? code, String? motif, String? geste, List<AssFiche> couvertures}) assCouverturesOuverture(AssFiche patient, AssFiche saisie, DateTime maintenant,
    {Iterable<AssFiche> assureurs = const [], String? auteur}) {
  if (!_vrai(saisie['assureur']) && _vrai(saisie['assureur2'])) {
    return (
      code: codeComplementaireSansPrincipale,
      motif: 'Une assurance complémentaire (rang 2) ne s’enregistre pas sans assurance principale (rang 1) : elle se calcule sur le ticket modérateur de la principale.',
      geste: 'Saisir d’abord l’assurance principale, ou enregistrer cette compagnie comme principale.',
      couvertures: const [],
    );
  }
  String? nom(Object? code) => assureurs.where((x) => x['statut'] != 'archive' && x['code'] == code).firstOrNull?['nom'] as String?;
  AssFiche couverture(int rang, String s) => {
        'patientId': patient['id'],
        'patientCode': patient['code'],
        'patient': '${patient['nom']} ${patient['prenom']}',
        'assureur': saisie['assureur$s'],
        'assureurNom': nom(saisie['assureur$s']),
        'numeroPolice': _vrai(saisie['numeroPolice$s']) ? saisie['numeroPolice$s'] : null,
        if (_vrai(saisie['matricule$s'])) 'matricule': saisie['matricule$s'],
        'carteExpiration': _vrai(saisie['carteExpiration$s']) ? saisie['carteExpiration$s'] : null,
        'souscripteurId': rang == 1 && _vrai(patient['souscripteurId']) ? patient['souscripteurId'] : null,
        'debut': _vrai(saisie['couvertureDebut$s']) ? saisie['couvertureDebut$s'] : null,
        'fin': null,
        'motif': 'Couverture enregistrée à l’ouverture du dossier',
        if (rang == 2) 'rang': 2,
        if (auteur != null) 'creePar': auteur,
        if (auteur != null) 'creeLe': maintenant.toIso8601String(),
      };
  return (
    code: null,
    motif: null,
    geste: null,
    couvertures: [
      if (_vrai(saisie['assureur'])) couverture(1, ''),
      if (_vrai(saisie['assureur2'])) couverture(2, '2'),
    ],
  );
}

/// Le refus d'une modification du dossier qui ÉCRASERAIT la couverture en cours.
const String codeCouvertureEcrasee = 'COUVERTURE_ECRASEE';

/// Les champs du dossier qui disent la couverture : ils ne changent que par le geste « Changer d'assurance ».
const assChampsCouvertureDossier = ['assureur', 'numeroPolice', 'tauxPriseEnCharge', 'carteExpiration'];

/// UN CONTRAT NE S'ÉCRASE JAMAIS (Direction, 06/12/2026) : la modification d'un dossier DÉJÀ assuré ne change pas sa couverture. Rend le refus nommé (code, motif, geste) quand la
/// [saisie] du formulaire change l'un des champs de couverture de la fiche [avant], sinon `null`. Un dossier non assuré reçoit sa première couverture sans refus (rien n'est écrasé).
({String code, String motif, String geste})? assRefusEcrasementCouverture(AssFiche? avant, AssFiche saisie) {
  if (avant == null || !_vrai(avant['assureur'])) return null;
  bool meme(Object? a, Object? b) {
    final va = _vrai(a) ? a : null, vb = _vrai(b) ? b : null;
    if (va == null || vb == null) return va == vb;
    final na = va is num ? va : num.tryParse('$va'), nb = vb is num ? vb : num.tryParse('$vb');
    if (na != null && nb != null) return na.toDouble() == nb.toDouble();
    return '$va' == '$vb';
  }

  for (final k in assChampsCouvertureDossier) {
    if (!saisie.containsKey(k) || meme(avant[k], saisie[k])) continue;
    return (
      code: codeCouvertureEcrasee,
      motif: 'La couverture d’un patient ne s’écrase pas : l’ancienne doit rester lisible sur les factures déjà émises, avec sa date de fin et le motif du changement.',
      geste: 'Laisser la couverture telle quelle ici, puis utiliser « Changer d’assurance » (fiche du patient ou écran « Assurés & cartes »).',
    );
  }
  return null;
}

/// `PR.changerCouverture(patient, v)` — ferme la couverture en cours à la veille de la date d'effet et en ouvre une nouvelle.
/// [historique] : les couvertures ACTIVES de ce patient. [maintenant] : l'horloge du poste.
AssChangement assChangerCouverture(AssFiche? patient,
    List<AssFiche> historique, AssFiche? v, DateTime maintenant,
    {Iterable<AssFiche>? souscripteurs, String? auteur}) {
  if (patient == null) return const AssChangement.refus('Aucun patient désigné.');
  if (v == null || !_vrai(v['dateEffet'])) {
    return const AssChangement.refus(
        'La date d’effet est obligatoire : sans elle, la nouvelle couverture ne pourrait pas se distinguer de l’ancienne sur les pièces déjà émises.');
  }
  if (!_vrai(v['motif'])) {
    return const AssChangement.refus(
        'Le motif du changement est obligatoire — c’est lui qu’on relit quand une compagnie conteste une prise en charge.');
  }
  if (_vrai(v['statutCloture']) && !assStatutsCloture.containsKey('${v['statutCloture']}')) {
    return const AssChangement.refus('Le statut de la couverture qui s’achève doit être « Clôturée », « Expirée » ou « Résiliée ».');
  }
  final dateEffet = '${v['dateEffet']}';
  // LE RANG (06/12/2026) : le geste vise l'assurance principale (1) ou la complémentaire (2) ; chacune a son historique, l'une ne clôt jamais l'autre.
  final rang = v['rang'] == 2 || v['rang'] == '2' ? 2 : 1;
  final hist = [...historique.where((c) => rangCouverture(c) == rang)]..sort((a, b) =>
      '${b['debut'] ?? '0000-00-00'}'.compareTo('${a['debut'] ?? '0000-00-00'}'));
  AssFiche? courante;
  for (final c in hist) {
    if (!_vrai(c['fin'])) {
      courante = c;
      break;
    }
  }
  AssFiche? reprise;
  // Première mise à jour d'un dossier ancien : la couverture qui s'achève n'a jamais été écrite. On l'inscrit AVANT de la clore.
  if (courante == null && rang == 1 && _vrai(patient['assureur'])) {
    reprise = {
      'patientId': patient['id'],
      'patientCode': patient['code'],
      'patient': '${patient['nom']} ${patient['prenom']}',
      'assureur': patient['assureur'],
      'assureurNom': patient['assureurNom'],
      'numeroPolice': patient['numeroPolice'],
      'categorieAssurance': patient['categorieAssurance'],
      'tauxPriseEnCharge': patient['tauxPriseEnCharge'],
      'carteExpiration': patient['carteExpiration'],
      'souscripteurId': patient['souscripteurId'],
      'debut': null,
      'fin': null,
      'motif': 'Couverture reprise du dossier à la première mise à jour',
    };
    courante = reprise;
  }
  if (courante != null &&
      _vrai(courante['debut']) &&
      dateEffet.compareTo('${courante['debut']}') <= 0) {
    return AssChangement.refus(
        'La date d’effet (${dateFR(assDate(dateEffet))}) doit être postérieure au début de la couverture en cours (${dateFR(assDate(courante['debut']))}).');
  }
  final veille = _jour(assDate(dateEffet).subtract(const Duration(days: 1)));
  // LA TRACE DE LA CLÔTURE : la date de fin, et — quand le geste les donne — le statut, le motif du changement, l'auteur et l'instant. Rien n'est effacé de la couverture close.
  final cloture = courante == null
      ? null
      : <String, Object?>{
          'fin': veille,
          if (_vrai(v['statutCloture'])) 'statutCouverture': v['statutCloture'],
          if (_vrai(v['statutCloture']) || auteur != null) 'motifCloture': v['motif'],
          if (auteur != null) 'closPar': auteur,
          if (auteur != null) 'closLe': maintenant.toIso8601String(),
        };
  if (reprise != null) reprise.addAll(cloture!);
  final nouvelle = <String, Object?>{
    'patientId': patient['id'],
    'patientCode': patient['code'],
    'patient': '${patient['nom']} ${patient['prenom']}',
    'assureur': _vrai(v['assureur']) ? v['assureur'] : null,
    'assureurNom': _vrai(v['assureurNom']) ? v['assureurNom'] : null,
    'numeroPolice': _vrai(v['numeroPolice']) ? v['numeroPolice'] : null,
    'categorieAssurance':
        _vrai(v['categorieAssurance']) ? v['categorieAssurance'] : null,
    'tauxPriseEnCharge': _n(v['tauxPriseEnCharge']),
    'carteExpiration': _vrai(v['carteExpiration']) ? v['carteExpiration'] : null,
    'souscripteurId': _vrai(v['souscripteurId']) ? v['souscripteurId'] : null,
    'debut': dateEffet,
    'fin': null,
    'motif': v['motif'],
    if (_vrai(v['matricule'])) 'matricule': v['matricule'],
    if (rang == 2) 'rang': 2,
    if (auteur != null) 'creePar': auteur,
    if (auteur != null) 'creeLe': maintenant.toIso8601String(),
  };
  // La fiche du dossier reflète la couverture EN FORCE aujourd'hui : on la cherche dans l'historique APRÈS le changement.
  final apres = <AssFiche>[
    for (final c in hist)
      (reprise == null && courante != null && c['id'] == courante['id'])
          ? {...c, 'fin': veille}
          : c,
    if (reprise != null) reprise,
    nouvelle,
  ];
  final auj = iso(maintenant);
  AssFiche? enForce;
  final tries = [...apres]..sort((a, b) =>
      '${b['debut'] ?? '0000-00-00'}'.compareTo('${a['debut'] ?? '0000-00-00'}'));
  for (final c in tries) {
    if (_vrai(c['debut']) && auj.compareTo('${c['debut']}') < 0) continue;
    if (_vrai(c['fin']) && auj.compareTo('${c['fin']}') > 0) continue;
    enForce = c;
    break;
  }
  final e = enForce ?? const <String, Object?>{};
  return AssChangement(
    reprise: reprise,
    fermer: courante == null
        ? null
        : (id: reprise != null ? null : '${courante['id']}', fin: veille),
    cloture: cloture,
    nouvelle: nouvelle,
    // La fiche du dossier ne reflète que l'assurance PRINCIPALE : un changement de complémentaire n'y touche pas.
    majPatient: rang == 2 ? const {} : {
      'assureur': _vrai(e['assureur']) ? e['assureur'] : null,
      'assureurNom': _vrai(e['assureurNom']) ? e['assureurNom'] : null,
      'numeroPolice': _vrai(e['numeroPolice']) ? e['numeroPolice'] : null,
      'categorieAssurance':
          _vrai(e['categorieAssurance']) ? e['categorieAssurance'] : null,
      'tauxPriseEnCharge': _vrai(e['tauxPriseEnCharge']) ? e['tauxPriseEnCharge'] : 0,
      'carteExpiration': _vrai(e['carteExpiration']) ? e['carteExpiration'] : null,
      'souscripteurId': _vrai(e['souscripteurId']) ? e['souscripteurId'] : null,
      // Le NOM du souscripteur suit son identifiant (clinique sœur, lot 8b) : un changement de police par l'importation change aussi le souscripteur, et le répertoire des assurés lit le nom
      // sur la fiche. L'écran qui ne passe pas la liste des souscripteurs ne touche pas ce champ.
      if (souscripteurs != null)
        'souscripteur': () {
          if (!_vrai(e['souscripteurId'])) return null;
          final sc = souscripteurs.where((x) => x['id'] == e['souscripteurId']).firstOrNull;
          return sc != null ? sc['nom'] : (patient['souscripteur'] ?? null);
        }(),
    },
  );
}

// --- conventions & garanties ---------------------------------------------------------------------------------------------------
/// `D.CATEGORIES_GARANTIE` — les seize catégories de garantie (identifiant, libellé).
List<(String, String)> get assCategoriesGarantie => enumCategoriesGarantie.paires;

String assLibelleCategorie(Object? id) {
  // Une règle de la cascade hors famille (prestation précise, régime, service, défaut) se dit par son niveau.
  for (final n in niveauxCascade) {
    if (n.portee != null && n.portee == id) return n.libelle;
  }
  for (final c in assCategoriesGarantie) {
    if (c.$1 == id) return c.$2;
  }
  return '$id';
}

/// `D.UNITES_PLAFOND` / `PR.libelleUnite`.
const assUnitesPlafond = {
  'acte': 'par acte',
  'jour': 'par jour',
  'an': 'par an',
  'personne_an': 'par personne et par an',
  'personne_2ans': 'par personne, tous les deux ans',
  // Le plafond par SÉJOUR (Direction, 06/12/2026) : il se cumule sur toutes les pièces d'une même hospitalisation (`assPlafonnerParSejour`, `ass_suivi.dart`).
  'sejour': 'par séjour',
};

String assLibelleUnite(Object? id) => assUnitesPlafond['$id'] ?? '$id';

/// Les catégories d'assurance d'un souscripteur ou d'un assuré : identifiant, libellé du filtre, badge (libellé, ton).
List<(String, String)> get assCategoriesAssurance => enumCategoriesAssurance.paires;

/// LE BARÈME DE RÉFÉRENCE d'un régime employeur (`D.BAREME_REFERENCE`) : la STRUCTURE d'une convention (vingt garanties, exclusions, accords préalables), pas les taux d'une convention.
/// Ce n'est plus une constante du code : il vit au référentiel `garanties` du jeu (`referentiels.json`, amorcé au socle depuis le document versé au dossier le 18/06/2026,
/// `apps/poste/tool/donnees/bareme_garanties_20260618.json`), avec sa DATE et sa source. Sans référentiel (poste sans jeu), le barème est VIDE et l'écran le dit : on n'invente pas une
/// grille de garanties.
class AssBareme {
  const AssBareme({
    this.version = '',
    this.reference = '',
    this.lieu = '',
    this.date = '',
    this.source = '',
    this.garanties = const [],
    this.actesExclus = const [],
    this.produitsExclus = const [],
    this.accordPrealable = const [],
  });

  /// Le barème qu'un référentiel `garanties` décrit ; un référentiel absent ou illisible donne un barème vide.
  factory AssBareme.depuis(Object? ref) {
    if (ref is! Map) return const AssBareme();
    List<String> textes(Object? v) => [for (final x in (v as List? ?? const [])) '$x'];
    return AssBareme(
      version: '${ref['version'] ?? ''}',
      reference: '${ref['reference'] ?? ''}',
      lieu: '${ref['lieu'] ?? ''}',
      date: '${ref['date'] ?? ''}',
      source: '${ref['source'] ?? ''}',
      garanties: [for (final g in (ref['garanties'] as List? ?? const [])) (g as Map).cast<String, Object?>()],
      actesExclus: textes(ref['actesExclus']),
      produitsExclus: textes(ref['produitsExclus']),
      accordPrealable: textes(ref['accordPrealable']),
    );
  }

  /// La version datée du barème (AAAA-MM-JJ).
  final String version;
  final String reference;
  final String lieu;

  /// La date du document dont le barème est tiré.
  final String date;
  final String source;
  final List<Map<String, Object?>> garanties;
  final List<String> actesExclus;
  final List<String> produitsExclus;
  final List<String> accordPrealable;

  bool get vide => garanties.isEmpty;
}

/// Une convention saisie : une garantie par ligne du barème de référence, taux et plafond AJUSTÉS par la clinique (plafond vide = sans plafond).
/// [taux] / [plafonds] : les valeurs saisies, dans l'ordre du barème ; `null` = champ laissé tel quel (le taux du barème), `''` = sans plafond.
List<AssFiche> assGarantiesDepuisBareme(AssFiche souscripteur,
    {required AssBareme bareme, required List<Object?> taux, required List<Object?> plafonds}) {
  final src = '${bareme.reference} — ajusté par la clinique';
  return [
    for (var i = 0; i < bareme.garanties.length; i++)
      () {
        final g = bareme.garanties[i];
        final t = i < taux.length ? taux[i] : null;
        final p = i < plafonds.length ? plafonds[i] : g['plafond'];
        return <String, Object?>{
          'souscripteurId': souscripteur['id'],
          'assureur': souscripteur['assureur'],
          'code': g['code'],
          'libelle': g['libelle'],
          'categorie': g['categorie'],
          'taux': t == null ? _n(g['taux']) : _n(t),
          'plafond': p == null || p == '' ? null : _n(p),
          'unitePlafond': g['unitePlafond'],
          'zone': g['zone'],
          'source': src,
        };
      }(),
  ];
}

/// La fiche d'un nouveau souscripteur (`transform` de `K.creer`) : nom de la compagnie, listes vides, provenance.
AssFiche assSouscripteurDepuis(
    Map<String, Object?> saisie, Iterable<AssFiche> assureurs) {
  final nom = assNomAssureur('${saisie['assureur']}', assureurs);
  return {
    ...saisie,
    'assureurNom': nom,
    'actesExclus': <Object?>[],
    'produitsExclus': <Object?>[],
    'accordPrealable': <Object?>[],
    'source': 'Convention saisie par la clinique',
  };
}

/// Les cinq prestations proposées au simulateur (libellé, catégorie, montant d'essai).
const assLignesSimulateur = <Map<String, Object?>>[
  {'libelle': 'Consultation généraliste', 'categorie': 'consultation', 'montant': 5000},
  {'libelle': 'NFS complète', 'categorie': 'analyse', 'montant': 4000},
  {'libelle': 'Artésunate 60 mg injectable', 'categorie': 'medicament', 'montant': 1100},
  {'libelle': 'Vitamine C 500 mg', 'categorie': 'vitamine', 'montant': 500},
  {'libelle': 'Journée d’hospitalisation', 'categorie': 'hospitalisation', 'montant': 25000},
];

// --- prises en charge ----------------------------------------------------------------------------------------------------------
/// Niveau de prise en charge : « totale » = taux 100 ; « partielle » = taux < 100 (le taux 0 en fait partie).
bool assNiveau(AssFiche f, String v) => v == 'totale'
    ? _n(f['tauxPriseEnCharge']) == 100
    : _n(f['tauxPriseEnCharge']) < 100;

// --- relevé & facture mensuelle ------------------------------------------------------------------------------------------------
class AssVentilation {
  AssVentilation(this.consultation, this.analyse, this.soin);
  double consultation, analyse, soin;
}

/// `ventiler(f)` : consultations / analyses / soins. Les factures nées du parcours portent leurs lignes catégorisées ; les plus anciennes n'ont que
/// leur nature (`type`) — on retombe sur elle.
AssVentilation assVentiler(AssFiche f) {
  final v = AssVentilation(0, 0, 0);
  final lignes = f['lignes'];
  if (lignes is List && lignes.isNotEmpty && _vrai((lignes.first as Map)['categorie'])) {
    for (final x in lignes) {
      final l = (x as Map).cast<String, Object?>();
      final montant = l['montant'] != null
          ? _n(l['montant'])
          : _n(l['quantite']) * _n(l['prixUnitaire']);
      final c = l['categorie'];
      if (c == 'consultation' || c == 'certificat') {
        v.consultation += montant;
      } else if (c == 'analyse') {
        v.analyse += montant;
      } else {
        v.soin += montant;
      }
    }
    return v;
  }
  final t = '${f['type'] ?? ''}';
  if (RegExp('Consultation', caseSensitive: false).hasMatch(t)) {
    v.consultation = _n(f['montantTTC']);
  } else if (RegExp('Laboratoire', caseSensitive: false).hasMatch(t)) {
    v.analyse = _n(f['montantTTC']);
  } else {
    v.soin = _n(f['montantTTC']);
  }
  return v;
}

class AssLignePatient {
  AssLignePatient(this.patientId, this.patient, this.patientCode);
  final Object? patientId;
  final Object? patient;
  final String patientCode;
  final List<String> dates = [];

  /// Les numéros de BON (accord de prise en charge) portés par les factures du patient sur la période, sans doublon (06/12/2026) : le relevé mensuel les reprend.
  final List<String> bons = [];
  double consultation = 0, analyse = 0, soin = 0, total = 0, assure = 0, assureur = 0;
}

class AssGroupeSouscripteur {
  AssGroupeSouscripteur(this.id, this.nom, this.police);
  final String id, nom, police;
  final Map<Object?, AssLignePatient> _lignes = {};
  List<AssLignePatient> patients = [];
  double total = 0, assure = 0, assureur = 0, consultation = 0, analyse = 0, soin = 0;
}

/// `parSouscripteur()` : un patient = une ligne du relevé, un souscripteur = un tableau ; triés par part assureur décroissante.
/// Les factures du mois : `assureur == code`, mois et année de la date (jour/mois LOCAL de l'instant, comme `getMonth()`).
List<AssGroupeSouscripteur> assReleveSouscripteurs({
  required List<AssFiche> facturesAssurance,
  required List<AssFiche> patients,
  required List<AssFiche> souscripteurs,
  required String code,
  required int mois,
  required int annee,
}) {
  final rows = [
    for (final f in facturesAssurance)
      if (f['assureur'] == code &&
          assDate(f['date']).toLocal().month - 1 == mois &&
          assDate(f['date']).toLocal().year == annee)
        f
  ];
  final groupes = <String, AssGroupeSouscripteur>{};
  for (final f in rows) {
    AssFiche? p;
    for (final x in patients) {
      if (_actif(x) && x['id'] == f['patientId']) {
        p = x;
        break;
      }
    }
    // Le souscripteur FIGÉ sur la pièce (celui de la date du soin) fait foi ; une pièce d'avant le mécanisme retombe sur le dossier.
    final sid = _vrai(f['souscripteurId']) ? '${f['souscripteurId']}' : (p != null && _vrai(p['souscripteurId']) ? '${p['souscripteurId']}' : 'SANS');
    AssFiche? s;
    if (sid != 'SANS') {
      for (final x in souscripteurs) {
        if (x['id'] == sid) s = x;
      }
    }
    final g = groupes.putIfAbsent(
        sid,
        () => AssGroupeSouscripteur(
            sid, s != null ? '${s['nom']}' : 'Sans souscripteur rattaché', s != null ? '${s['police']}' : '—'));
    final l = g._lignes.putIfAbsent(f['patientId'],
        () => AssLignePatient(f['patientId'], f['patient'], _vrai(f['patientCode']) ? '${f['patientCode']}' : '—'));
    final v = assVentiler(f);
    l.dates.add(dateFR(assDate(f['date'])));
    final bon = '${f['bonPriseEnCharge'] ?? ''}'.trim();
    if (bon.isNotEmpty && !l.bons.contains(bon)) l.bons.add(bon);
    l.consultation += v.consultation;
    l.analyse += v.analyse;
    l.soin += v.soin;
    l.total += _n(f['montantTTC']);
    l.assure += _n(f['partPatient']);
    l.assureur += _n(f['partAssurance']);
  }
  final sortie = [
    for (final g in groupes.values)
      g
        ..patients = g._lignes.values.toList()
        ..total = g.patients.fold(0.0, (a, x) => a + x.total)
        ..assure = g.patients.fold(0.0, (a, x) => a + x.assure)
        ..assureur = g.patients.fold(0.0, (a, x) => a + x.assureur)
        ..consultation = g.patients.fold(0.0, (a, x) => a + x.consultation)
        ..analyse = g.patients.fold(0.0, (a, x) => a + x.analyse)
        ..soin = g.patients.fold(0.0, (a, x) => a + x.soin)
  ];
  // `Array.prototype.sort` est stable : à part égale, l'ordre d'apparition est conservé.
  final indexes = {for (var i = 0; i < sortie.length; i++) sortie[i]: i};
  sortie.sort((a, b) {
    final c = b.assureur.compareTo(a.assureur);
    return c != 0 ? c : indexes[a]!.compareTo(indexes[b]!);
  });
  return sortie;
}

/// Contrôle de cohérence : les deux pièces doivent se recouper (total = assuré + assureur ; total = consultations + analyses + soins, à 1 F près).
List<AssGroupeSouscripteur> assEcartsReleve(List<AssGroupeSouscripteur> groupes) => [
      for (final g in groupes)
        if ((g.total - (g.assure + g.assureur)).abs() > 1 ||
            (g.total - (g.consultation + g.analyse + g.soin)).abs() > 1)
          g
    ];

/// `FA 141/08/CBG/2026` (sigle de la clinique) : le numéro de la facture mensuelle (nombre de souscripteurs + 140, mois sur deux chiffres).
String assNumeroFactureMensuelle(int nbGroupes, int mois, int annee) =>
    'FA ${(nbGroupes + 140).toString().padLeft(3, '0')}/${(mois + 1).toString().padLeft(2, '0')}/${IdentiteClinique.sigle}/$annee';

// --- historique par assureur -----------------------------------------------------------------------------------------------------
/// Les prestations assurées de la plage [du, au] (bornes incluses, comparées en instants comme `getTime()`), pour une compagnie ou toutes.
List<AssFiche> assHistorique({
  required List<AssFiche> facturesAssurance,
  required List<AssFiche> patients,
  required List<AssFiche> souscripteurs,
  required List<AssFiche> assureurs,
  required String code,
  required String du,
  required String au,
}) {
  final d1 = assDate(du).millisecondsSinceEpoch;
  final d2 = assDate(au).millisecondsSinceEpoch;
  final sortie = <AssFiche>[];
  for (final f in facturesAssurance) {
    final d = assDate(f['date']).millisecondsSinceEpoch;
    if (d < d1 || d > d2) continue;
    if (code.isNotEmpty && f['assureur'] != code) continue;
    AssFiche? p;
    for (final x in patients) {
      if (_actif(x) && x['id'] == f['patientId']) {
        p = x;
        break;
      }
    }
    AssFiche? s;
    if (p != null && _vrai(p['souscripteurId'])) {
      for (final x in souscripteurs) {
        if (x['id'] == p['souscripteurId']) s = x;
      }
    }
    sortie.add({
      ...f,
      'souscripteurNom': s != null ? s['nom'] : '—',
      'police': s != null ? s['police'] : '—',
      'assureurNom': assNomAssureur('${f['assureur']}', assureurs),
    });
  }
  return sortie;
}

// --- créances ------------------------------------------------------------------------------------------------------------------
class AssLigneCreance {
  const AssLigneCreance(
      {required this.code,
      required this.nom,
      required this.nbFactures,
      required this.total,
      required this.tranche1,
      required this.tranche2,
      required this.tranche3});
  final String code, nom;
  final int nbFactures;

  /// Les montants par tranche d'ancienneté ([assTranches]) ; les bornes sont des réglages.
  final double total, tranche1, tranche2, tranche3;

  /// Le montant de la tranche [id] (`tranche1`, `tranche2` ou `tranche3`).
  double montantDe(String id) => id == 'tranche1' ? tranche1 : (id == 'tranche2' ? tranche2 : tranche3);
}

/// La balance âgée : les bornes portent sur la DATE DE LA FACTURE, l'ancienneté se compte TOUJOURS par rapport à aujourd'hui — les confondre ferait
/// vieillir une créance parce qu'on a rétréci la fenêtre. [du]/[au] : `YYYY-MM-DD` ou vide ; [anciennete] : '' ou une tranche ; [seuil] : 0 = tout.
List<AssLigneCreance> assBalanceAgee({
  required List<AssFiche> assureurs,
  required List<AssFiche> facturesAssurance,
  required DateTime auj,
  String du = '',
  String au = '',
  String compagnie = '',
  String anciennete = '',
  num seuil = 0,
  AssBornes? bornes,
}) {
  bool dansPlage(AssFiche f) {
    final s = '${f['date'] ?? ''}';
    final d = s.length >= 10 ? s.substring(0, 10) : s;
    if (du.isNotEmpty && d.compareTo(du) < 0) return false;
    if (au.isNotEmpty && d.compareTo(au) > 0) return false;
    return true;
  }

  final rows = <AssLigneCreance>[];
  for (final a in assureurs) {
    final code = '${a['code']}';
    final f = [
      for (final x in facturesAssurance)
        if (x['assureur'] == code && dansPlage(x)) x
    ];
    double dans(String t) => assSomme(
        f.where((x) => assTrancheDe(assJours(x['date'], auj), bornes: bornes) == t), 'partAssurance');
    final r = AssLigneCreance(
        code: code,
        nom: '${a['nom']}',
        nbFactures: f.length,
        total: assSomme(f, 'partAssurance'),
        tranche1: dans('tranche1'),
        tranche2: dans('tranche2'),
        tranche3: dans('tranche3'));
    if (!(r.total > 0)) continue;
    if (compagnie.isNotEmpty && r.code != compagnie) continue;
    if (anciennete.isNotEmpty) {
      if (!(r.montantDe(anciennete) > 0)) continue;
    }
    if (seuil > 0 && r.total < seuil) continue;
    rows.add(r);
  }
  return rows;
}

// --- relances ----------------------------------------------------------------------------------------------------------------
List<String> get assNiveauxRelance => ListesReference.valeurs('listes.m9.niveauxRelance');
List<String> get assCanauxRelance => ListesReference.valeurs('listes.m9.canauxRelance');
const assSuitesRelance = [
  ('en_attente', 'En attente'),
  ('regularisee', 'Régularisée'),
  ('contestee', 'Contestée'),
];

/// `REL-0001` : la référence suit le registre (le plus grand numéro existant + 1). La maquette tirait `C.nextRef('REL-', 4)`, un compteur de
/// SESSION qui repart à 0001 à chaque chargement : voir E500 de `ECARTS-MAQUETTE.md`.
String assReferenceRelance(Iterable<AssFiche> relances) => numeroSuivant('assurances.relances', existants: relances);

/// Les paragraphes de la lettre de relance ou de la mise en demeure (le niveau décide du ton).
List<String> assLettreRelance(AssFiche r) {
  final demeure = r['niveau'] == 'Mise en demeure';
  return [
    'Madame, Monsieur,',
    // Le courrier de niveau 2 rappelle le premier ; celui qui joint un relevé le dit (file des relances, 06/12/2026). Une relance d'avant ne porte ni l'un ni l'autre : sa lettre est inchangée.
    if (_vrai(r['mereNumero'])) 'Objet : relevé ${r['mereNumero']}${_vrai(r['mereDate']) ? ' du ${dateFR(assDate(r['mereDate']))}' : ''}, resté impayé. Le relevé est joint à la présente.',
    if (r['rangRelance'] == 2) 'Notre précédente relance est restée sans suite.',
    'Sauf erreur ou omission de notre part, nous constatons que la somme de ${money(r['montant'])}, correspondant aux prestations réalisées au profit de vos assurés au titre de la période ${r['periode']}, demeure impayée à ce jour.',
    demeure
        ? 'En conséquence, nous vous mettons en demeure de procéder au règlement de cette somme dans un délai de quinze (15) jours à compter de la réception de la présente. À défaut, nous nous réservons le droit de suspendre la prise en charge de vos assurés et d’engager toute procédure utile au recouvrement de notre créance.'
        : 'Nous vous saurions gré de bien vouloir procéder au règlement dans les meilleurs délais. Si ce règlement a été effectué entre-temps, nous vous prions de ne pas tenir compte de la présente.',
    if (_vrai(r['observations'])) '${r['observations']}',
    'Nous vous prions d’agréer, Madame, Monsieur, l’expression de nos salutations distinguées.',
  ];
}

// --- facture mère ------------------------------------------------------------------------------------------------------------
/// Les quatre périodicités de la facture mère : (code, libellé, jours).
const assPeriodesMere = [
  ('mois', 'Mensuelle', 30),
  ('trimestre', 'Trimestrielle', 90),
  ('semestre', 'Semestrielle', 180),
  ('annee', 'Annuelle', 365),
];

class AssFilleMere {
  AssFilleMere(this.souscripteur);
  final String souscripteur;
  final List<AssFiche> factures = [];
  double montant = 0, assureur = 0, patient = 0;
  int lignes = 0;
}

/// `filles()` : une par souscripteur, agrégée depuis les factures patients réellement émises sur la période (`date >= depuis`, SANS borne haute).
/// La facture porte tantôt le CODE de l'assureur, tantôt son NOM : comparer à l'un seulement afficherait « 0 souscripteur ».
List<AssFilleMere> assFillesMere(
    List<AssFiche> factures, String code, String nom, String depuis) {
  final parSous = <String, AssFilleMere>{};
  for (final f in factures) {
    if (!_actif(f) || assFactureDuPersonnel(f) || f['clientLibre'] == true) continue;
    final a = '${f['assureur'] ?? ''}';
    final correspond = a == code || a == nom;
    final d = '${f['date'] ?? ''}';
    if (!(correspond &&
        _n(f['partAssurance']) > 0 &&
        (d.length >= 10 ? d.substring(0, 10) : d).compareTo(depuis) >= 0)) continue;
    final sous = _vrai(f['souscripteur']) ? '${f['souscripteur']}' : 'Sans souscripteur désigné';
    final g = parSous.putIfAbsent(sous, () => AssFilleMere(sous));
    g.factures.add(f);
    g.montant += _n(f['montantTTC']);
    g.assureur += _n(f['partAssurance']);
    g.patient += _n(f['partPatient']);
    g.lignes += (f['lignes'] is List ? (f['lignes'] as List).length : 0);
  }
  final cles = parSous.keys.toList()..sort();
  return [for (final k in cles) parSous[k]!];
}

class AssRapprochement {
  const AssRapprochement(
      {required this.totalFilles,
      required this.totalFactures,
      required this.totalLignes,
      required this.ecarts,
      required this.concorde,
      required this.vide,
      required this.nbFactures});
  final double totalFilles, totalFactures, totalLignes;
  final List<String> ecarts;

  /// Un rapprochement SANS PIÈCE n'est pas concordant, il est vide : les confondre laisserait émettre une facture mère à zéro franc.
  final bool concorde, vide;
  final int nbFactures;
}

/// Le contrôle qui donne son sens à la pièce : trois totaux doivent coïncider (souscripteurs, factures patients, détail ligne à ligne).
/// Un écart nomme la pièce en cause.
AssRapprochement assRapprocher(List<AssFilleMere> filles) {
  final totalFilles = filles.fold(0.0, (n, g) => n + g.assureur);
  final toutes = [for (final g in filles) ...g.factures];
  final totalFactures = toutes.fold(0.0, (n, f) => n + _n(f['partAssurance']));
  double somLignes(AssFiche f) => (f['lignes'] is List ? f['lignes'] as List : const [])
      .fold(0.0, (m, l) => m + _n((l as Map)['partAssureur']));
  final totalLignes = toutes.fold(0.0, (n, f) => n + somLignes(f));
  final ecarts = <String>[];
  if (totalFilles != totalFactures) {
    ecarts.add(
        'Le total des souscripteurs (${money(totalFilles)}) diffère du total des factures patients (${money(totalFactures)}).');
  }
  if (totalFactures != totalLignes) {
    ecarts.add(
        'Le total des factures (${money(totalFactures)}) diffère du détail ligne à ligne (${money(totalLignes)}) — c’est le niveau auquel la compagnie contestera.');
    for (final f in toutes) {
      final s = somLignes(f);
      if (s != _n(f['partAssurance'])) {
        ecarts.add(
            'Pièce ${f['numero']} — ${f['patient']} : part assureur ${money(f['partAssurance'])} pour ${money(s)} au détail.');
      }
    }
  }
  return AssRapprochement(
      totalFilles: totalFilles,
      totalFactures: totalFactures,
      totalLignes: totalLignes,
      ecarts: ecarts,
      concorde: ecarts.isEmpty && toutes.isNotEmpty,
      vide: toutes.isEmpty,
      nbFactures: toutes.length);
}

/// La fiche d'une facture mère ÉMISE. [existantes] : les fiches de la collection, ARCHIVÉES COMPRISES (le numéro ne se réutilise jamais : le PLUS GRAND rang porté + 1,
/// décision du 17/11/2026, et non plus leur nombre) ;
/// [annee] : l'année de l'horloge réelle. Les numéros des filles sont FIGÉS : ils permettront, dans six mois, de refaire le rapprochement.
AssFiche assEmettreMere({
  required String code,
  required String nom,
  required String periode,
  required List<AssFilleMere> filles,
  required AssRapprochement rap,
  required String depuis,
  required DateTime auj,
  required Iterable<Object?> existantes,
  required String emisePar,
}) {
  final label = assPeriodesMere.firstWhere((p) => p.$1 == periode).$2;
  return {
    'numero': numeroSuivant('assurances.factures-meres', date: auj, existants: existantes),
    'compagnieCode': code,
    'compagnie': nom,
    'periode': periode,
    'periodeLabel': label,
    'debut': depuis,
    'fin': iso(auj),
    'dateEmission': iso(auj),
    'nbSouscripteurs': filles.length,
    'nbFactures': rap.nbFactures,
    'montantReclame': rap.totalFilles,
    'souscripteurs': [
      for (final g in filles)
        {
          'souscripteur': g.souscripteur,
          'nbFactures': g.factures.length,
          'montant': g.montant,
          'assureur': g.assureur,
          'patient': g.patient,
        }
    ],
    'piecesFilles': [
      for (final g in filles) for (final f in g.factures) f['numero']
    ],
    'controle': {
      'totalFilles': rap.totalFilles,
      'totalFactures': rap.totalFactures,
      'totalLignes': rap.totalLignes,
      'concordant': true,
    },
    'etat': 'transmise',
    'emisePar': emisePar,
  };
}

/// Refus NOMMÉ d'un règlement de facture mère : rien n'est écrit.
class RefusReglementMere implements Exception {
  const RefusReglementMere(this.motif);
  final String motif;
  @override
  String toString() => motif;
}

/// Ce qu'un règlement de facture mère écrit : le patch de la mère, la ligne de règlement et ses DEUX écritures (banque / créance), en brouillon.
class ReglementMere {
  const ReglementMere(
      {required this.patch,
      required this.reglement,
      required this.ecritures,
      required this.solde});

  /// Ce qu'il faut écrire sur la facture mère (`reglements`, `montantRegle`, `reliquat`, `dateReglement`, `referenceReglement`, `etat`).
  final AssFiche patch;

  /// La ligne de règlement ajoutée (l'appelant renseigne `ecritureIds` après avoir inséré les écritures).
  final AssFiche reglement;

  /// Les deux lignes plates : débit 521000 Banque, crédit 411110 Clients compagnie d'assurance (RG-10 contrôlé avant écriture).
  final List<AssFiche> ecritures;
  final bool solde;
}

/// Les règlements d'une mère : la liste `reglements`, ou, pour une pièce de l'ancienne génération (un seul `montantRegle`), UN règlement.
List<AssFiche> assReglementsDe(AssFiche mere) {
  final l = mere['reglements'];
  if (l is List) return [for (final x in l) (x as Map).cast<String, Object?>()];
  return _vrai(mere['montantRegle'])
      ? [
          {
            'date': mere['dateReglement'],
            'montant': mere['montantRegle'],
            'reference': mere['referenceReglement'] ?? '',
            'ancien': true,
          }
        ]
      : <AssFiche>[];
}

double assTotalRegle(AssFiche mere) => assSomme(assReglementsDe(mere), 'montant');

/// Les rejets CLÔTURÉS d'une facture à la compagnie : les montants rejetés au lettrage dont l'issue est prise et définitive pour la compagnie, c'est-à-dire reportés sur le patient
/// (`patient`) ou passés en perte sur créance (`perte`). Un rejet en RECOURS, ou sans issue, n'en fait pas partie : la compagnie le doit toujours.
double assRejetsCloturesMere(AssFiche mere) {
  final l = mere['lettrage'];
  final lignes = l is Map ? l['lignes'] : null;
  if (lignes is! List) return 0;
  var s = 0.0;
  for (final x in lignes) {
    if (x is Map && (x['issue'] == 'patient' || x['issue'] == 'perte')) s += _n(x['rejete']);
  }
  return s;
}

/// LE RESTE DÛ RÉEL (Direction, 06/12/2026) : le réclamé, moins la SOMME des règlements, moins les rejets CLÔTURÉS (reportés sur le patient ou passés en perte), jamais négatif.
/// Les rejets en recours et les rejets sans issue restent dans l'encours. Sans lettrage, c'est la facture moins les règlements, comme avant.
double assResteDuMere(AssFiche mere) {
  final r = _n(mere['montantReclame']) - assTotalRegle(mere) - assRejetsCloturesMere(mere);
  return r > 0.001 ? r : 0.0;
}

/// Qui porte l'AIB au règlement d'une part assurée (décision du 01/12/2026) : la compagnie la RETIENT (AIB subi, 449) …
const String assAibRetenuParCompagnie = 'retenu';

/// … ou la clinique l'AJOUTE à sa facture (AIB retenu, dette envers l'État, 447).
const String assAibAjouteParClinique = 'ajoute';

/// Le règlement d'une facture mère (`reglerFactureMere`). Décision de la Direction du 31/10/2026 (B5, écart E501), corrigée dans la maquette PUIS portée :
/// les règlements sont CUMULATIFS et DATÉS (lignes de règlement) ; le solde est la facture moins la somme des règlements ; la pièce est soldée à zéro ;
/// un règlement ne dépasse jamais le dû ; chaque règlement pose sa propre écriture (débit trésorerie, crédit créance de la compagnie, brouillon).
/// [ecritures] : celles déjà au journal (série annuelle `BQ-AAAA-NNNNN`). Lève [RefusReglementMere].
///
/// RÉFÉRENTIEL SYSCOHADA (Direction, 07/12/2026, à valider par le comptable) : le crédit va au compte de la COMPAGNIE en vigueur ([compteCreance] ; 411120 par défaut), marqué
/// `creanceAssureur` ; le débit au compte de trésorerie [compteTresorerie] (celui du mode, que `assReglerBordereau` lit à la correspondance mode → compte ; sans mode, le compte
/// des modes sans ligne), marqué `tresorerie`.
///
/// QUI PORTE L'AIB (décision du 01/12/2026, comptes du référentiel du 07/12/2026) : [aibSens] [assAibRetenuParCompagnie] (défaut) — la compagnie retient l'AIB et verse
/// le montant moins l'AIB, écrite en AIB SUBI (débit [compteAibSubi], 449) ; [assAibAjouteParClinique] — la clinique AJOUTE l'AIB à sa facture : la compagnie verse le
/// montant PLUS l'AIB, la trésorerie reçoit le tout et l'AIB va au crédit de l'AIB retenu, dette envers l'État ([compteAibCollecte], 447). L'écriture reste équilibrée (RG-10).
ReglementMere assReglerMere(
  AssFiche mere, {
  required String date,
  required num montant,
  required String reference,
  List<AssFiche> ecritures = const [],
  String utilisateur = '',
  String horodatage = '',
  Object? aibTaux,
  String? compteAibSubi,
  String? compteTresorerie,
  String? compteCreance,
  String aibSens = assAibRetenuParCompagnie,
  String? compteAibCollecte,
}) {
  if (mere['etat'] == 'brouillon') {
    throw RefusReglementMere(
        'La facture à la compagnie est encore un brouillon : elle ne se règle qu’une fois validée (ou normalisée).');
  }
  final reste = assResteDuMere(mere);
  if (mere['etat'] == 'reglee' || reste <= 0) {
    throw RefusReglementMere(
        'La facture mère ${mere['numero']} est déjà soldée : aucun règlement de plus.');
  }
  final m = montant.toDouble();
  if (!(m > 0)) {
    throw const RefusReglementMere(
        'Le montant d’un règlement doit être strictement supérieur à 0 FCFA.');
  }
  if (m > reste) {
    throw RefusReglementMere(
        'Règlement refusé : ${money(m)} dépasseraient le dû de ${mere['numero']} (${money(reste)} restent à régler sur ${money(mere['montantReclame'])}).');
  }
  final jour = date.length >= 10 ? date.substring(0, 10) : date;
  if (jour.isEmpty) {
    throw const RefusReglementMere('La date du règlement est obligatoire.');
  }
  final ref = reference.trim();
  if (ref.isEmpty) {
    throw const RefusReglementMere(
        'La référence du virement ou du chèque est obligatoire.');
  }

  // L'AIB AU RÈGLEMENT D'UNE PART ASSURÉE (décision du 01/12/2026) : la compagnie règle avec ou sans retenue. Le taux se saisit (vide ou 0 : sans retenue) ;
  // [montant] est la part imputée à la facture, la compagnie en retient l'AIB et ne verse que le reste. La retenue est de l'AIB SUBI par la clinique.
  var aib = 0;
  var tauxRetenu = 0.0;
  if (aibTaux != null && '$aibTaux'.trim().isNotEmpty) {
    final refusTaux = aibControlerTaux(aibTaux);
    if (refusTaux != null) {
      throw RefusReglementMere(refusTaux.replaceFirst('AIB_TAUX_INVALIDE : ', ''));
    }
    tauxRetenu = (aibLireTaux(aibTaux) ?? 0).toDouble();
    aib = (m * tauxRetenu / 100).round();
    if (aibSens != assAibRetenuParCompagnie && aibSens != assAibAjouteParClinique) {
      throw RefusReglementMere('Qui porte l’AIB n’est pas dit (« $aibSens ») : choisir « la compagnie retient l’AIB » ou « la clinique ajoute l’AIB ».');
    }
    if (aib > 0 && aibSens == assAibRetenuParCompagnie && (compteAibSubi ?? '').trim().isEmpty) {
      throw const RefusReglementMere(
          'Le compte de l’AIB subi n’est pas réglé : la retenue de la compagnie ne peut pas être écrite.');
    }
    if (aib > 0 && aibSens == assAibAjouteParClinique && (compteAibCollecte ?? '').trim().isEmpty) {
      throw const RefusReglementMere(
          'Le compte de l’AIB retenu (dette envers l’État) n’est pas réglé : l’AIB ajoutée par la clinique ne peut pas être écrite.');
    }
  }
  final ajoute = aib > 0 && aibSens == assAibAjouteParClinique;
  final numero = numeroSuivant('assurances.reglements', date: jour, existants: ecritures);
  final base = <String, Object?>{
    'numero': numero,
    'date': jour,
    'journal': 'BQ',
    'journalLibelle': 'Journal de banque',
    'libelle':
        'Règlement facture mère ${mere['numero']}, ${mere['compagnie'] ?? ''} (réf. $ref)',
    'pieceId': mere['id'],
    'pieceNumero': mere['numero'],
    'origine': 'Règlement de facture mère',
    'statut': 'brouillon',
  };
  final lignes = <AssFiche>[
    {...base, 'compte': compteTresorerie ?? cpaCompteTresorerieAttente, 'compteLibelle': 'Banque', 'tresorerie': true, 'debit': ajoute ? m + aib : m - aib, 'credit': 0},
    if (ajoute)
      {
        ...base,
        'compte': compteAibCollecte!.trim(),
        'compteLibelle': 'AIB retenu (dette envers l’État)',
        'libelle': 'AIB ajoutée par la clinique — ${mere['numero']} (réf. $ref)',
        'debit': 0,
        'credit': aib
      },
    if (aib > 0 && !ajoute)
      {
        ...base,
        'compte': compteAibSubi!.trim(),
        'compteLibelle': 'AIB subi (créance sur l’État)',
        'libelle': 'AIB retenu par ${mere['compagnie'] ?? 'la compagnie'} — ${mere['numero']} (réf. $ref)',
        'debit': aib,
        'credit': 0
      },
    {
      ...base,
      'compte': compteCreance ?? CpaComptesSyscohada.enVigueur().creanceCompagnie,
      'compteLibelle': 'Clients compagnie d’assurance',
      'creanceAssureur': true,
      'debit': 0,
      'credit': m
    },
  ];

  final deja = assReglementsDe(mere);
  final reglement = <String, Object?>{
    'id': 'RGL${(deja.length + 1).toString().padLeft(3, '0')}',
    'date': jour,
    'montant': m,
    'reference': ref,
    'numeroEcriture': numero,
    if (aib > 0 && !ajoute) ...{'aibTaux': tauxRetenu == tauxRetenu.roundToDouble() ? tauxRetenu.toInt() : tauxRetenu, 'aibRetenu': aib, 'netRecu': m - aib},
    if (ajoute) ...{'aibTaux': tauxRetenu == tauxRetenu.roundToDouble() ? tauxRetenu.toInt() : tauxRetenu, 'aibAjoute': aib, 'brutRecu': m + aib},
    'saisiPar': utilisateur,
    'horodatage': horodatage,
  };
  final tous = [...deja, reglement];
  final regle = assSomme(tous, 'montant');
  final du = _n(mere['montantReclame']) - assRejetsCloturesMere(mere);
  final nouveauReste = (du - regle) > 0.001 ? du - regle : 0.0;
  return ReglementMere(
    patch: {
      'reglements': tous,
      'montantRegle': regle,
      'reliquat': nouveauReste,
      'dateReglement': jour,
      'referenceReglement': ref,
      'etat': nouveauReste <= 0 ? 'reglee' : 'transmise',
    },
    reglement: reglement,
    ecritures: lignes,
    solde: nouveauReste <= 0,
  );
}

/// Ce que l'enregistrement d'une convention écrit sur le souscripteur : la grille est saisie, et les exclusions / accords du barème sont repris.
AssFiche assConventionSaisie(AssBareme bareme) => {
      'grilleSaisie': true,
      'actesExclus': [...bareme.actesExclus],
      'produitsExclus': [...bareme.produitsExclus],
      'accordPrealable': [...bareme.accordPrealable],
    };
