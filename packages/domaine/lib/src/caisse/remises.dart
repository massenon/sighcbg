/// LES REMISES ACCORDÉES (Direction, 08/12/2026 : REMPLACE la décision « aucune remise » du 05/12/2026).
///
/// Une remise s'accorde sur une PRESTATION (ligne) ou sur la FACTURE GLOBALE, en montant ou en pourcentage, avec un MOTIF obligatoire, un auteur et une date
/// (RG-12 : la pièce les porte, le journal du magasin trace l'émission). Règles :
///  * GESTE RÉSERVÉ « Accorder une remise » ([gesteAccorderRemise]) : origine l'administrateur et la Direction, réattribuable par la fiche de rôle. Sans lui, les champs de
///    remise sont ABSENTS de « Nouvelle facture » et le contrôle refuse (`REMISE_RESERVEE`).
///  * PLAFOND DOUBLE (décision de la Direction du 08/12/2026) : 10 % du montant remisé (`caisse.seuilRemisePct`) OU 10 000 FCFA de remise par facture
///    (`caisse.plafondRemiseMontant`), graines datées, modifiables. La borne passe (10 % exactement, 10 000 F exactement), au-dessus non. Dès que l'un des deux est dépassé,
///    seule la Direction (geste « Autoriser une remise exceptionnelle ») accorde la remise : refus nommé sinon (`REMISE_AU_DELA_DU_SEUIL`).
///  * ORDRE DE CALCUL AVEC L'ASSURANCE (validé par la Direction le 08/12/2026 ; deux paramètres, réglables) :
///      - remise de LIGNE : sur le montant brut de la ligne AVANT la cascade de couverture (`avant_cascade`, défaut : part assureur et part assuré calculées sur le net remisé),
///        ou APRÈS, sur la seule part assuré de la ligne (`apres_cascade`) ;
///      - remise GLOBALE : sur la PART ASSURÉ (patient) seulement (`part_assure`, défaut : jamais sur la part due par l'assureur), ou sur le total avant la cascade (`total`).
///    Une remise globale se RÉPARTIT au prorata des lignes, en francs entiers, le reste d'arrondi sur la plus grande ligne : le total est exact ([repartirRemiseProrata]).
///  * MECeF : la facture normalisée porte les montants NETS : chaque ligne part pour son montant net (prix net par ligne ; une remise globale déjà répartie), le total est exact.
///  * EXCLUSIONS : un BON INTERNE DU PERSONNEL (M10) est déjà gratuit, aucune remise (`REMISE_BON_PERSONNEL`) ; un rejet d'assurance irrécouvrable reste une PERTE SUR
///    CRÉANCE, jamais une remise ; une pièce ÉMISE ne se réécrit pas : une remise après émission passe par un AVOIR (`REMISE_APRES_EMISSION`).
///  * COMPTABILITÉ (SYSCOHADA) : la remise accordée se comptabilise au compte des rabais, remises et ristournes accordés 709000 (ADOPTÉ par la Direction le 08/12/2026,
///    contresignature du comptable à recueillir) ; la déduction directe du 706 reste un réglage (`comptabilite.remisesTraitement`) ; l'écriture reste équilibrée (RG-10).
///  * MÉDICAMENT (VD-02, Direction, 08/12/2026) : une remise sur une ligne de médicament est ADMISE, comme sur toute ligne.
///  * DOUBLE ASSURANCE (Direction, 08/12/2026) : la remise globale s'applique APRÈS la complémentaire de rang 2 : celle-ci calcule sa part sur le vrai reste à charge, puis la remise
///    réduit ce que le patient paie LUI-MÊME (répartie au prorata de ce reste, jamais sur une part d'assureur).
///  * REMISE CONVENTIONNELLE (VD-03, Direction, 08/12/2026) : le « taux de remise conventionnelle » de la fiche compagnie s'APPLIQUE d'office sur la PART ASSUREUR des lignes que
///    cette compagnie couvre (assurance principale, rang 1), ligne par ligne, arrondie au franc ([remiseConventionnelleDeLigne]). Hors du plafond des remises manuelles (c'est une
///    convention, pas un geste du guichet : ni geste réservé, ni motif saisi, ni validation) ; tracée sur la pièce (« Remise conventionnelle x % ») ; comptée dans `montantRemises`,
///    donc au 709000 comme les autres remises, par une paire d'écriture à part, libellée « remise conventionnelle » (adopté par la Direction, à contresigner par le comptable).
///    La remise de la principale ne touche pas la base de la complémentaire (le ticket modérateur ne change pas).
///  * REMISE CONVENTIONNELLE DE LA COMPLÉMENTAIRE (F3, Direction, 09/12/2026 ; adoptée, à contresigner par le comptable) : une complémentaire de rang 2 qui a un taux sur SA fiche
///    reçoit aussi la remise conventionnelle, calculée sur SA PROPRE part, portée par SA facture (n°2), au 709000 ; la remise globale reste appliquée APRÈS la complémentaire
///    (elle ne réduit que ce que le patient paie lui-même). Le reste du patient ne change pas (vecteurs `double_assurance.json` « conventionComplementaire »).
library;

import '../droits/gestes_reserves.dart' show DroitsGestes, gesteAccorderRemise;
import '../format/format_fr.dart' show money;
import '../format/js.dart';
import 'emission.dart' show RefusEmission;
import 'parametres_caisse.dart' show refusRemiseExceptionnelle;

// ---------------------------------------------------------------------------------------------------------------------------------------------
// LES PARAMÈTRES (registre daté : `definitions.dart`)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// L'ordre de la remise de LIGNE par rapport à la cascade de couverture.
const String cleCaisseRemiseOrdreLigne = 'caisse.remiseLigneOrdre';
const String remiseLigneAvantCascade = 'avant_cascade';
const String remiseLigneApresCascade = 'apres_cascade';

/// L'assiette de la remise GLOBALE.
const String cleCaisseRemiseGlobaleAssiette = 'caisse.remiseGlobaleAssiette';
const String remiseGlobalePartAssure = 'part_assure';
const String remiseGlobaleTotal = 'total';

/// Le plafond en MONTANT d'une remise par pièce (FCFA) ; 0 ou vide : aucun plafond en montant (seul le pourcentage joue).
const String cleCaissePlafondRemiseMontant = 'caisse.plafondRemiseMontant';

/// Le traitement comptable de la remise accordée.
const String cleComptaRemisesTraitement = 'comptabilite.remisesTraitement';
const String remisesTraitementCompte = 'compte_remises';
const String remisesTraitementDeduction = 'deduction_706';

/// La valeur lue d'un choix, ramenée à son défaut quand elle est absente ou inconnue.
String ordreRemiseLigneDe(Object? v) => '$v' == remiseLigneApresCascade ? remiseLigneApresCascade : remiseLigneAvantCascade;
String assietteRemiseGlobaleDe(Object? v) => '$v' == remiseGlobaleTotal ? remiseGlobaleTotal : remiseGlobalePartAssure;
String traitementRemisesDe(Object? v) => '$v' == remisesTraitementDeduction ? remisesTraitementDeduction : remisesTraitementCompte;

/// Le plafond en montant lu : un nombre positif, sinon 0 (aucun).
num plafondRemiseMontantDe(Object? v) {
  final n = v is num ? v : num.tryParse('${v ?? ''}'.replaceAll(RegExp(r'[\s  ]'), '').replaceAll(',', '.'));
  return n != null && n.isFinite && n > 0 ? n : 0;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// LES REFUS NOMMÉS
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String codeRemiseReservee = 'REMISE_RESERVEE';
const String codeRemiseSansMotif = 'REMISE_SANS_MOTIF';
const String codeRemiseAnonyme = 'REMISE_ANONYME';
const String codeRemiseBonPersonnel = 'REMISE_BON_PERSONNEL';
const String codeRemiseInvalide = 'REMISE_INVALIDE';
const String codeRemiseAuDelaPartAssure = 'REMISE_AU_DELA_PART_ASSURE';
const String codeRemiseApresEmission = 'REMISE_APRES_EMISSION';

/// Les champs qu'une pièce remisée PORTE (RG-12) : le motif, l'auteur, la date, et le validateur quand le plafond est dépassé.
const String champRemiseMotif = 'remiseMotif';
const String champRemiseAccordeePar = 'remiseAccordeePar';
const String champRemiseAccordeeLe = 'remiseAccordeeLe';
const String champRemiseAutoriseePar = 'remiseAutoriseePar';
const String champRemiseGlobale = 'remiseGlobale';
const String champRemiseGlobaleAssiette = 'remiseGlobaleAssiette';
const String champRemiseLigneOrdre = 'remiseLigneOrdre';

// ---------------------------------------------------------------------------------------------------------------------------------------------
// LE CALCUL
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le MONTANT d'une remise saisie sur [base] : [valeur] en % ([pourcentage]) ou en francs ; arrondi au franc, jamais négatif, jamais au-delà de la base.
int montantDeRemise({required num base, required num valeur, required bool pourcentage}) {
  if (!(base > 0) || !(valeur > 0) || !valeur.isFinite) return 0;
  final brut = pourcentage ? arrondiJs(base * (valeur < 100 ? valeur : 100) / 100) : arrondiJs(valeur.toDouble());
  final plafond = base.floor();
  return (brut > plafond ? plafond : brut).toInt();
}

/// LA RÉPARTITION AU PRORATA d'une remise globale [montant] (francs entiers) sur des [poids] (montants des lignes) : chaque part est entière, la SOMME est EXACTE,
/// aucune part ne dépasse son poids ; le reste d'arrondi va à la plus grande ligne d'abord (même convention que la fonction MECeF des montants). Une remise plus grande que
/// la somme des poids est bornée à cette somme (le contrôle l'a refusée avant : [refusRemiseALEmission]).
List<int> repartirRemiseProrata(int montant, List<num> poids) {
  final p = [for (final x in poids) x > 0 ? x.floor() : 0];
  final total = p.fold<int>(0, (a, x) => a + x);
  final m = montant <= 0 ? 0 : (montant > total ? total : montant);
  if (m == 0 || total == 0) return List<int>.filled(poids.length, 0);
  final parts = [for (final x in p) (m * x) ~/ total];
  var reste = m - parts.fold<int>(0, (a, x) => a + x);
  final ordre = List<int>.generate(p.length, (i) => i)..sort((a, b) => p[b] != p[a] ? p[b].compareTo(p[a]) : a.compareTo(b));
  while (reste > 0) {
    var pose = false;
    for (final i in ordre) {
      if (reste == 0) break;
      if (parts[i] < p[i]) {
        parts[i] += 1;
        reste -= 1;
        pose = true;
      }
    }
    if (!pose) break;
  }
  return parts;
}

/// LES REMISES APPLIQUÉES APRÈS LA CASCADE, sur les lignes d'une répartition (même rang) : [remisesLigne] (une remise de ligne en mode `apres_cascade`, par ligne) se prend
/// sur la part assuré de SA ligne, bornée par elle ; [remiseGlobale] (assiette `part_assure`) se répartit au prorata des parts assuré restantes. La part de l'assureur ne
/// bouge jamais. Chaque ligne touchée porte `remiseApresCascade` et/ou `remiseGlobale` ; son `montant` et sa `partPatient` sont diminués d'autant.
///
/// [poidsGlobale] (DOUBLE ASSURANCE, Direction, 08/12/2026) : les poids de la répartition de la remise globale quand ce n'est pas la part assuré de la ligne — ce que le patient
/// paie LUI-MÊME après la complémentaire de rang 2 ; chaque part reste bornée par son poids.
List<Map<String, Object?>> appliquerRemisesApresCascade(List<Map<String, Object?>> lignes,
    {List<num> remisesLigne = const [], num remiseGlobale = 0, List<num>? poidsGlobale}) {
  final out = <Map<String, Object?>>[];
  for (var i = 0; i < lignes.length; i++) {
    final l = {...lignes[i]};
    final r = i < remisesLigne.length ? remisesLigne[i] : 0;
    if (r > 0) {
      final pp = nombreOuZero(l['partPatient']);
      final applique = r < pp ? r : pp;
      if (applique > 0) {
        l['partPatient'] = pp - applique;
        l['montant'] = nombreOuZero(l['montant']) - applique;
        l['remiseApresCascade'] = applique;
      }
    }
    out.add(l);
  }
  if (remiseGlobale > 0) {
    final parts = repartirRemiseProrata(remiseGlobale.round(), [
      for (var i = 0; i < out.length; i++)
        poidsGlobale != null && i < poidsGlobale.length
            ? (poidsGlobale[i] < nombreOuZero(out[i]['partPatient']) ? poidsGlobale[i] : nombreOuZero(out[i]['partPatient']))
            : nombreOuZero(out[i]['partPatient'])
    ]);
    for (var i = 0; i < out.length; i++) {
      if (parts[i] <= 0) continue;
      out[i]['partPatient'] = nombreOuZero(out[i]['partPatient']) - parts[i];
      out[i]['montant'] = nombreOuZero(out[i]['montant']) - parts[i];
      out[i]['remiseGlobale'] = parts[i];
    }
  }
  return out;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// LA REMISE CONVENTIONNELLE (VD-03, Direction, 08/12/2026)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le champ de la fiche compagnie qui porte le taux, et les champs que la pièce et ses lignes portent.
const String champTauxRemiseConvention = 'tauxRemiseConvention';
const String champRemiseConventionnelle = 'remiseConventionnelle';
const String champTauxRemiseConventionnelle = 'tauxRemiseConventionnelle';
const String champLibelleRemiseConventionnelle = 'libelleRemiseConventionnelle';

/// Le taux de remise conventionnelle de la compagnie [code] (code ou nom, fiche non archivée), en % : un nombre strictement positif, au plus 100 ; sinon 0 (aucune remise).
/// Une saisie illisible n'est jamais lue comme un taux.
num tauxRemiseConventionnelleDe(Iterable<Map<String, Object?>> assureurs, Object? code) {
  if (code == null || '$code'.trim().isEmpty) return 0;
  for (final a in assureurs) {
    if (a['statut'] == 'archive' || (a['code'] != code && a['nom'] != code)) continue;
    final v = a[champTauxRemiseConvention];
    final n = v is num ? v : num.tryParse('${v ?? ''}'.replaceAll(RegExp(r'[\s  %]'), '').replaceAll(',', '.'));
    if (n == null || !n.isFinite || n <= 0) return 0;
    return n > 100 ? 100 : n;
  }
  return 0;
}

/// La remise conventionnelle d'une ligne : [taux] % de la part assureur, arrondie au franc, jamais au-delà de cette part, jamais négative.
int remiseConventionnelleDeLigne(num partAssureur, num taux) => montantDeRemise(base: partAssureur, valeur: taux, pourcentage: true);

/// Le libellé tracé sur la pièce : « Remise conventionnelle 5 % » (taux décimal à la française).
String libelleRemiseConventionnelle(num taux) =>
    'Remise conventionnelle ${taux == taux.truncate() ? '${taux.truncate()}' : '$taux'.replaceAll('.', ',')} %';

/// LA REMISE CONVENTIONNELLE sur des lignes de répartition : chaque ligne dont la part assureur est positive perd [taux] % de cette part ; son `montant` et sa `partAssureur`
/// diminuent d'autant, la part assuré ne bouge pas ; la ligne porte `remiseConventionnelle`. Sans taux, les lignes ressortent telles quelles.
List<Map<String, Object?>> appliquerRemiseConventionnelle(List<Map<String, Object?>> lignes, num taux) {
  if (!(taux > 0)) return lignes;
  return [
    for (final l0 in lignes)
      () {
        final l = {...l0};
        final pa = nombreOuZero(l['partAssureur']);
        final r = remiseConventionnelleDeLigne(pa, taux);
        if (r > 0) {
          l['partAssureur'] = pa - r;
          l['montant'] = nombreOuZero(l['montant']) - r;
          l[champRemiseConventionnelle] = r;
        }
        return l;
      }()
  ];
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// LE CONTRÔLE AU MOMENT D'ACCORDER
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// LE CONTRÔLE D'UNE REMISE À L'ÉMISSION : `null` si la pièce n'en porte aucune ou si tout est en règle ; sinon le refus NOMMÉ (code, motif, geste), dans cet ordre :
/// bon interne du personnel ; geste réservé « Accorder une remise » ; auteur ; motif (de la remise globale et de chaque ligne remisée) ; remise globale au-delà de la part
/// assuré disponible ; plafond (% et/ou montant) sans la validation d'un rôle qui détient « Autoriser une remise exceptionnelle ».
///
/// [lignes] : les lignes saisies (`remiseUnitaire`, `quantite`, `motifRemise`) ; [remiseGlobale] : le montant de la remise globale ; [brut] : le brut de la pièce ;
/// [partAssureDisponible] : la part assuré à laquelle la remise globale s'applique (assiette `part_assure`) ou le total (assiette `total`).
RefusEmission? refusRemiseALEmission({
  required List<Map<String, Object?>> lignes,
  required num remiseGlobale,
  required String motifGlobal,
  required num brut,
  required num partAssureDisponible,
  required String auteur,
  required String role,
  required DroitsGestes gestes,
  required num seuilPct,
  num plafondMontant = 0,
  String autorisePar = '',
  String roleAutorisateur = '',
  bool bonPersonnel = false,
}) {
  final remisesLignes = lignes.fold<num>(0, (a, l) => a + nombreOuZero(l['quantite']) * nombreOuZero(l['remiseUnitaire']));
  final total = remisesLignes + (remiseGlobale > 0 ? remiseGlobale : 0);
  if (remiseGlobale < 0 || !remiseGlobale.isFinite) {
    return const RefusEmission(codeRemiseInvalide, 'La remise globale doit être un montant positif.', geste: 'Corriger la remise.');
  }
  if (total <= 0) return null;
  if (bonPersonnel) {
    return const RefusEmission(codeRemiseBonPersonnel, 'Un bon de prise en charge du personnel est déjà gratuit : il ne porte aucune remise.',
        geste: 'Retirer la remise ; la prise en charge du personnel suit ses propres règles (M10).');
  }
  if (!gestes.peut(role, gesteAccorderRemise)) {
    return const RefusEmission(codeRemiseReservee, 'Accorder une remise est un geste réservé : votre profil ne le détient pas.',
        geste: 'Faire accorder la remise par un profil qui détient le geste « Accorder une remise » (Rôles et permissions › Gestes réservés).');
  }
  if (auteur.trim().isEmpty) {
    return const RefusEmission(codeRemiseAnonyme, 'Une remise sans auteur ne s’accorde pas : aucune action anonyme.', geste: 'Ouvrir une session nominative, puis accorder la remise.');
  }
  if (remiseGlobale > 0 && motifGlobal.trim().isEmpty) {
    return const RefusEmission(codeRemiseSansMotif, 'La remise sur la facture n’a pas de motif : le motif est obligatoire.', geste: 'Saisir le motif de la remise.');
  }
  for (final l in lignes) {
    if (nombreOuZero(l['remiseUnitaire']) > 0 && '${l['motifRemise'] ?? ''}'.trim().isEmpty) {
      return RefusEmission(codeRemiseSansMotif, 'La remise sur « ${l['designation'] ?? 'la prestation'} » n’a pas de motif : le motif est obligatoire.',
          geste: 'Saisir le motif de la remise de la ligne, ou retirer la remise.');
    }
  }
  if (remiseGlobale > partAssureDisponible) {
    return RefusEmission(codeRemiseAuDelaPartAssure,
        'La remise sur la facture (${money(remiseGlobale)}) dépasse ce sur quoi elle porte (${money(partAssureDisponible)}) : une remise globale ne réduit jamais la part due par l’assureur.',
        geste: 'Réduire la remise à ${money(partAssureDisponible)} au plus.');
  }
  final plafond = refusRemiseExceptionnelle(
      brut: brut, remises: total, seuilPct: seuilPct, plafondMontant: plafondMontant, role: role, gestes: gestes, autorisePar: autorisePar, roleAutorisateur: roleAutorisateur);
  if (plafond != null) return RefusEmission(plafond.code, plafond.motif, geste: plafond.geste);
  return null;
}

/// UNE PIÈCE ÉMISE NE SE RÉÉCRIT PAS : une remise demandée après l'émission passe par un AVOIR ; un rejet d'assurance irrécouvrable n'est jamais une remise (perte sur créance).
RefusEmission refusRemiseApresEmission(Map<String, Object?> facture) => RefusEmission(codeRemiseApresEmission,
    'La facture ${facture['numero'] ?? ''} est émise : elle ne se réécrit pas, une remise ne s’y ajoute plus.',
    geste: 'Émettre un avoir sur la facture. Un rejet d’assurance irrécouvrable se passe en perte sur créance (recouvrement), jamais en remise.');

/// Les champs de TRACE (RG-12) qu'une pièce remisée porte ; vide quand la pièce n'a aucune remise.
Map<String, Object?> traceRemise({
  required num remises,
  required String motif,
  required String auteur,
  required String date,
  String autorisePar = '',
  num remiseGlobale = 0,
  String assietteGlobale = remiseGlobalePartAssure,
  String ordreLigne = remiseLigneAvantCascade,
}) =>
    remises <= 0
        ? const {}
        : {
            if (motif.trim().isNotEmpty) champRemiseMotif: motif.trim(),
            champRemiseAccordeePar: auteur.trim(),
            champRemiseAccordeeLe: date,
            if (autorisePar.trim().isNotEmpty) champRemiseAutoriseePar: autorisePar.trim(),
            if (remiseGlobale > 0) champRemiseGlobaleAssiette: assietteGlobale,
            champRemiseLigneOrdre: ordreLigne,
          };

// ---------------------------------------------------------------------------------------------------------------------------------------------
// L'ÉTAT DES REMISES ACCORDÉES (Direction)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Une remise accordée, lue sur une pièce émise.
class RemiseAccordee {
  const RemiseAccordee({required this.factureId, required this.numero, required this.date, required this.patient, required this.agent, required this.motif,
      required this.montant, required this.brut, this.autorisePar = '', this.lignes = const []});
  final String factureId;
  final String numero;
  final String date;
  final String patient;
  final String agent;
  final String motif;
  final num montant;
  final num brut;
  final String autorisePar;

  /// Le détail par ligne remisée : (désignation, montant, motif).
  final List<({String designation, num montant, String motif})> lignes;

  Map<String, Object?> toJson() => {
        'factureId': factureId,
        'numero': numero,
        'date': date,
        'patient': patient,
        'agent': agent,
        'motif': motif,
        'montant': montant,
        'brut': brut,
        'autorisePar': autorisePar,
      };
}

/// L'ÉTAT DES REMISES ACCORDÉES : les pièces actives, NON pro-forma, qui portent une remise (`montantRemises` > 0), filtrées par période ([du], [au] au format AAAA-MM-JJ),
/// agent et motif (texte contenu, sans casse). Une facture complémentaire (rang 2) ne porte pas de remise propre. Trié par date puis numéro.
List<RemiseAccordee> etatRemisesAccordees(Iterable<Map<String, Object?>> factures, {String du = '', String au = '', String agent = '', String motif = ''}) {
  final out = <RemiseAccordee>[];
  for (final f in factures) {
    if (f['statut'] == 'archive' || f['proforma'] == true) continue;
    // La remise CONVENTIONNELLE (VD-03) n'est pas accordée au guichet : elle n'entre pas dans cet état (la pièce la porte à part).
    final montant = nombreOuZero(f['montantRemises']) - nombreOuZero(f[champRemiseConventionnelle]);
    if (montant <= 0) continue;
    final date = '${f['date'] ?? ''}';
    final jour = date.length >= 10 ? date.substring(0, 10) : date;
    if (du.isNotEmpty && jour.compareTo(du) < 0) continue;
    if (au.isNotEmpty && jour.compareTo(au) > 0) continue;
    final qui = '${f[champRemiseAccordeePar] ?? f['_creePar'] ?? ''}'.trim();
    if (agent.isNotEmpty && qui != agent) continue;
    final lignes = <({String designation, num montant, String motif})>[
      for (final l in (f['lignes'] as List? ?? const []).whereType<Map>())
        if (nombreOuZero(l['quantite']) * nombreOuZero(l['remiseUnitaire']) + nombreOuZero(l['remiseApresCascade']) + nombreOuZero(l['remiseGlobale']) > 0)
          (
            designation: '${l['designation'] ?? ''}',
            montant: (l['remiseApresCascade'] != null ? nombreOuZero(l['remiseApresCascade']) : nombreOuZero(l['quantite']) * nombreOuZero(l['remiseUnitaire'])) + nombreOuZero(l['remiseGlobale']),
            motif: '${l['motifRemise'] ?? ''}'.trim(),
          )
    ];
    final motifs = {
      if ('${f[champRemiseMotif] ?? ''}'.trim().isNotEmpty) '${f[champRemiseMotif]}'.trim(),
      for (final l in lignes)
        if (l.motif.isNotEmpty) l.motif
    }.join(' ; ');
    if (motif.isNotEmpty && !motifs.toLowerCase().contains(motif.toLowerCase())) continue;
    out.add(RemiseAccordee(
      factureId: '${f['id'] ?? ''}',
      numero: '${f['numero'] ?? ''}',
      date: jour,
      patient: '${f['patient'] ?? ''}',
      agent: qui,
      motif: motifs,
      montant: montant,
      brut: nombreOuZero(f['montantTTC']) + nombreOuZero(f['montantRemises']),
      autorisePar: '${f[champRemiseAutoriseePar] ?? ''}',
      lignes: lignes,
    ));
  }
  out.sort((a, b) => a.date != b.date ? a.date.compareTo(b.date) : a.numero.compareTo(b.numero));
  return out;
}
