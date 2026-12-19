/// LES VERSEMENTS — le règlement d'UNE facture en plusieurs versements de modes différents (Direction de Baguidi, 20/11/2026,
/// docs/prd/DECISIONS-16-11-ASSISTANT-AI-AK.md §13).
///
/// Un VERSEMENT est une ligne de journal (famille B : ajout seul, jamais réécrite) : montant, TYPE de versement (espèces, carte, Mobile Money, chèque…), modalité éventuelle
/// (l'opérateur Mobile Money, la banque), référence de transaction SAISIE À LA MAIN (jamais lue d'une API), date et heure, caissier, facture, prestations couvertes.
/// Les TYPES et les MODALITÉS sont des PARAMÈTRES de la clinique (collections `typesVersement`, `modalitesVersement`, administrables, archivage annulable RG-14) : AUCUN
/// type n'est écrit dans une règle. Le type porte son compte de trésorerie comptable et dit si la référence est exigée.
///
/// Règles (Direction, §13) :
///  * un règlement mixte se fait LE MÊME JOUR, en UN geste : la somme des versements saisis égale ce que les prestations cochées valent (une ligne n'est réglée que si elle l'est
///    ENTIÈREMENT, donc rien n'est jamais versé « à moitié » sur une ligne) et ne dépasse jamais le dû ; la règle des restes dus d'un autre jour est celle d'avant, inchangée ;
///  * les prestations bloquées ne se débloquent que lorsque SA ligne est entièrement payée : l'allocation aux lignes est celle de [encaisser] (ordre de la pièce) ;
///  * le règlement ne concerne que la part du PATIENT (assuré ou non) : la part de l'assureur reste une créance (411), constatée au premier versement seulement ;
///  * CHAQUE versement pose SON écriture plate sur le compte de trésorerie de son type (RG-10 contrôlé avant écriture, brouillon) ;
///  * un versement ne se supprime jamais : l'annulation est une CONTRE-PASSATION tracée, sous le geste réservé `versement_annuler` ([contrepasserReglement]).
///
/// COMPATIBILITÉ : une facture d'avant les versements n'en porte aucun ; sa lecture passe quand même par eux ([versementsDeFacture]) : un versement IMPLICITE du mode unique de
/// la pièce, jamais écrit (aucune réécriture de l'existant).
///
/// MECeF (Direction) : la facture normalisée et le ticket ne mentionnent NI versements NI modes — le montant total, le libellé d'arrêté et le montant en lettres seulement.
/// Rien de ce fichier ne produit une pièce normalisée : les versements n'existent que sur le reçu détaillé et dans les états.
library;

import '../droits/gestes_reserves.dart' show DroitsGestes, gesteVersementRegler;
import '../format/format_fr.dart';
import '../format/js.dart';
import '../mecef/montants.dart';
import '../numerotation/numerotation.dart';
import '../parametres/enumerations.dart';
import 'comptes_caisse.dart';
import 'encaissement.dart';
import '../comptabilite/cpa_v2.dart' show cpaCompteTresorerieAttente;
import '../comptabilite/cpa_syscohada.dart' show cpaComptesTresorerieEnVigueur, cpaCompteTresorerieExplicite, CpaComptesSyscohada, cpaTypeCaution;

const String colVersements = 'versements';
const String colTypesVersement = 'typesVersement';
const String colModalitesVersement = 'modalitesVersement';

/// Le sens d'une ligne de versement : un versement reçu, ou la contre-passation d'un versement (annulation tracée).
const String sensVersement = 'versement';
const String sensContrepassation = 'contrepassation';

/// Le code de mode que porte la facture quand ses versements sont de plusieurs types (lecture : `libelles.m8.modesPaiement`).
const String modeMixte = 'mixte';

// Refus nommés.
/// Le type de versement « Crédit patient » (imputation d'un crédit sur une pièce) : intégré, il consomme le crédit du patient (4191) au profit du produit (706), sans mouvement d'espèces.
const String codeTypeCreditPatient = 'credit_patient';
const String compteCreditPatient = compteCreditPatientGraine;
const String codeVersementsVides = 'VERSEMENTS_VIDES';
const String codeVersementMontant = 'VERSEMENT_MONTANT_INVALIDE';
const String codeVersementTypeInconnu = 'VERSEMENT_TYPE_INCONNU';
const String codeVersementModaliteInconnue = 'VERSEMENT_MODALITE_INCONNUE';
const String codeVersementReferenceExigee = 'VERSEMENT_REFERENCE_EXIGEE';
const String codeVersementReferenceUtilisee = 'VERSEMENT_REFERENCE_DEJA_UTILISEE';
const String codeVersementsDepassentDu = 'VERSEMENTS_DEPASSENT_DU';

/// Le trop-perçu : les versements totalisent plus que ce que les prestations cochées valent (Direction, 23/11/2026). Un versement ne dépasse jamais le dû.
const String codeVersementSuperieurAuDu = 'VERSEMENT_SUPERIEUR_AU_DU';
const String codeVersementsEcartLignes = 'VERSEMENTS_ECART_LIGNES';
const String codeVersementsMontantNonAlloue = 'VERSEMENTS_MONTANT_NON_ALLOUE';
const String codeVersementDejaAnnule = 'VERSEMENT_DEJA_ANNULE';
const String codeVersementMotifObligatoire = 'VERSEMENT_MOTIF_OBLIGATOIRE';
const String codeVersementFactureNormalisee = 'VERSEMENT_FACTURE_NORMALISEE';
const String codeVersementIntrouvable = 'VERSEMENT_INTROUVABLE';

/// La caution d'hospitalisation déduite au règlement (10/12/2026) : plus que le disponible, ou sans dossier.
const String codeCautionInsuffisante = 'CAUTION_INSUFFISANTE';
const String codeCautionIndisponible = 'CAUTION_INDISPONIBLE';

bool _faux(Object? v) => v == null || v == '' || v == 0 || v == false;
double _n(Object? v) => nombreOuZero(v);

/// Un type de versement, tel que la clinique le règle.
class TypeVersement {
  const TypeVersement({required this.code, required this.libelle, required this.compte, required this.referenceExigee, this.aConfirmer = false});
  final String code;
  final String libelle;

  /// Le compte de TRÉSORERIE (classe 5) débité par un versement de ce type.
  final String compte;
  final bool referenceExigee;
  final bool aConfirmer;
}

/// Une modalité (opérateur Mobile Money, banque…) rattachée à un type.
class ModaliteVersement {
  const ModaliteVersement({required this.id, required this.type, required this.libelle, this.aConfirmer = false, this.compte});
  final String id;
  final String type;
  final String libelle;
  final bool aConfirmer;

  /// Le compte de trésorerie propre à la modalité (sous-compte d'un opérateur, d'une banque), s'il est porté par sa fiche ; sinon `null`.
  final String? compte;
}

/// Le compte des modes sans ligne propre dans la correspondance mode → compte : UNE seule valeur, celle de la comptabilité ([cpaCompteTresorerieAttente]). Gardé sous ce nom pour
/// les appelants d'avant le référentiel SYSCOHADA (07/12/2026) ; le compte d'un type se lit à la correspondance ([compteDuType]), jamais ici.
const String compteTresorerieAttente = cpaCompteTresorerieAttente;

/// LE COMPTE D'UN TYPE (référentiel SYSCOHADA de la Direction, 07/12/2026, à valider par le comptable) : celui que porte la fiche du type (la clinique l'a réglé) ; sinon la
/// ligne EXPRESSE du mode dans la correspondance mode → compte ([comptesParMode], en vigueur si absente) ; sinon la caisse.
String compteDuType(Map<String, Object?> fiche, {Object? comptesParMode}) {
  final f = '${fiche['compteTresorerie'] ?? ''}'.trim();
  if (f.isNotEmpty) return f;
  return cpaCompteTresorerieExplicite(comptesParMode ?? cpaComptesTresorerieEnVigueur(), fiche['code']) ?? compteCaisse;
}

/// LE COMPTE D'UN VERSEMENT : le compte de la fiche de la modalité ; sinon la ligne EXPRESSE de l'opérateur (MTN, Moov, Celtiis…) dans la correspondance mode → compte
/// (un sous-compte de monnaie électronique par opérateur) ; sinon le compte du type.
String compteDuVersement(TypeVersement t, ModaliteVersement? m, {Object? comptesParMode}) {
  if (m == null) return t.compte;
  if ((m.compte ?? '').trim().isNotEmpty) return m.compte!.trim();
  return cpaCompteTresorerieExplicite(comptesParMode ?? cpaComptesTresorerieEnVigueur(), null, modalite: m.libelle) ?? t.compte;
}

/// Le code du type « Mobile Money » : le type qui porte les OPÉRATEURS GSM (MTN, Moov, Celtiis…) comme modalités. Un opérateur n'est jamais un type (Direction, 21/11/2026 : « un seul type
/// Mobile Money »). C'est le code posé par la semence ; il ne se change pas après création (une pièce émise le porte).
const String codeTypeMobileMoney = 'mobile_money';

/// Les types d'attente : les codes de `libelles.m8.modesPaiement` que le PATIENT règle en un seul geste (la prise en charge de l'assurance n'est pas un règlement du patient), avec UN SEUL type
/// « Mobile Money » dont les opérateurs sont des modalités (Direction, 21/11/2026 : « comme on configure le logiciel pour une utilisation nouvelle »). Marqués « à confirmer par la Direction » :
/// aucun document ne fixe ni la liste ni les comptes. Un code absent du réglage garde son code comme libellé.
///
/// RÉFÉRENTIEL SYSCOHADA (07/12/2026) : le compte semé de chaque type est celui de la correspondance mode → compte ([comptesParMode], en vigueur si absente : TPE 515, Mobile
/// Money 552) ; un mode sans ligne propre garde le compte des modes sans ligne. La caisse reste la caisse.
List<Map<String, Object?>> typesVersementSemence({Object? comptesParMode}) => [
      for (final (i, code) in const ['especes', 'tpe', codeTypeMobileMoney].indexed)
        {
          'id': 'TV${(i + 1).toString().padLeft(2, '0')}',
          'code': code,
          'libelle': enumModesPaiement.libelle(code),
          'compteTresorerie': code == 'especes' ? compteCaisse : (cpaCompteTresorerieExplicite(comptesParMode ?? cpaComptesTresorerieEnVigueur(), code) ?? compteTresorerieAttente),
          'referenceExigee': code == codeTypeMobileMoney,
          'actif': true,
          'ordre': i + 1,
          'aConfirmer': false,
          'source': sourceValidationVersements,
        }
    ];

/// La décision qui VALIDE les types (Espèces, TPE, Mobile Money) et les opérateurs (MTN, Moov, Celtiis) semés : ils ne sont plus « à confirmer » ; la clinique les tient ensuite
/// (créer, modifier, archiver) dans les Paramètres de caisse.
const String sourceValidationVersements = 'Validé par la Direction (Espèces, TPE, Mobile Money ; opérateurs MTN, Moov, Celtiis).';

/// Les fiches SEMÉES encore « à confirmer » d'un poste déjà installé : la décision du 01/12/2026 les valide (identifiants de la semence seulement ; une fiche créée par la clinique garde son statut).
List<String> versementsSemesAValider(Iterable<Map<String, Object?>> fiches) {
  final ids = {for (final f in [...typesVersementSemence(), ...modalitesVersementSemence()]) '${f['id']}'};
  return [for (final f in fiches) if (f['aConfirmer'] == true && ids.contains('${f['id']}')) '${f['id']}'];
}

/// Les modalités d'attente : MTN, Moov et Celtiis sous « Mobile Money » — des valeurs d'attente, pas une liste officielle des opérateurs (« à confirmer par la Direction »).
List<Map<String, Object?>> modalitesVersementSemence() => [
      for (final (i, l) in const ['MTN', 'Moov', 'Celtiis'].indexed)
        {
          'id': 'MV${(i + 1).toString().padLeft(2, '0')}',
          'type': codeTypeMobileMoney,
          'libelle': l,
          'actif': true,
          'ordre': i + 1,
          'aConfirmer': false,
          'source': sourceValidationVersements,
        }
    ];

/// La référence de la transaction est exigée par la fiche du type, et TOUJOURS pour le Mobile Money (Direction, 23/11/2026) : décocher la case de la fiche ne la retire pas.
bool _referenceExigee(Map<String, Object?> x) => x['referenceExigee'] == true || '${x['code']}' == codeTypeMobileMoney;

bool _actif(Map<String, Object?> f) => f['statut'] != 'archive' && f['actif'] != false;

/// Les types EN SERVICE : les fiches actives de la collection ; la collection vide (poste neuf, jeu d'un test) retombe sur les valeurs d'attente — un caissier ne se retrouve jamais sans
/// aucun type. Une collection dont tous les types sont archivés, elle, n'offre rien : c'est un choix de la clinique.
List<TypeVersement> typesVersementEnService(Iterable<Map<String, Object?>> fiches, {Object? comptesParMode}) {
  final f = fiches.toList();
  final src = f.isEmpty ? typesVersementSemence(comptesParMode: comptesParMode) : f;
  final l = [
    for (final x in src)
      if (_actif(x))
        TypeVersement(
            code: '${x['code']}',
            libelle: '${x['libelle'] ?? x['code']}',
            compte: compteDuType(x, comptesParMode: comptesParMode),
            referenceExigee: _referenceExigee(x),
            aConfirmer: x['aConfirmer'] == true)
  ];
  return l;
}

/// Le libellé affiché d'un type : celui de sa fiche (archivée comprise), sinon le libellé du mode du réglage `libelles.m8.modesPaiement` (les pièces d'avant les versements), sinon
/// [repli], sinon le code. Le code « mixte » (facture réglée de plusieurs types) se lit au même réglage.
String libelleDeType(Iterable<Map<String, Object?>> typesFiches, Object? code, {String Function(String)? repli}) {
  final t = typeVersementDe(typesFiches, code);
  if (t != null) return t.libelle;
  final c = '${code ?? ''}';
  if (c.isEmpty) return 'Mode non renseigné';
  final enum_ = enumModesPaiement.libelles[c];
  if (enum_ != null) return enum_;
  return repli != null ? repli(c) : c;
}

/// Tous les types, archivés compris (la lecture d'une pièce ancienne retrouve le libellé d'un type archivé depuis).
TypeVersement? typeVersementDe(Iterable<Map<String, Object?>> fiches, Object? code, {Object? comptesParMode}) {
  final f = fiches.toList();
  for (final x in (f.isEmpty ? typesVersementSemence(comptesParMode: comptesParMode) : f)) {
    if ('${x['code']}' == '$code') {
      return TypeVersement(
          code: '${x['code']}',
          libelle: '${x['libelle'] ?? x['code']}',
          compte: compteDuType(x, comptesParMode: comptesParMode),
          referenceExigee: _referenceExigee(x),
          aConfirmer: x['aConfirmer'] == true);
    }
  }
  return null;
}

List<ModaliteVersement> modalitesVersementEnService(Iterable<Map<String, Object?>> fiches, {String? type}) {
  final f = fiches.toList();
  return [
    for (final x in (f.isEmpty ? modalitesVersementSemence() : f))
      if (_actif(x) && (type == null || '${x['type']}' == type))
        ModaliteVersement(
            id: '${x['id']}',
            type: '${x['type']}',
            libelle: '${x['libelle'] ?? x['id']}',
            aConfirmer: x['aConfirmer'] == true,
            compte: '${x['compteTresorerie'] ?? ''}'.trim().isEmpty ? null : '${x['compteTresorerie']}'.trim())
  ];
}

String? libelleModalite(Iterable<Map<String, Object?>> fiches, Object? id) {
  if (_faux(id)) return null;
  final f = fiches.toList();
  for (final x in (f.isEmpty ? modalitesVersementSemence() : f)) {
    if ('${x['id']}' == '$id') return '${x['libelle'] ?? id}';
  }
  return null;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// LA CONFIRMATION DES VALEURS D'ATTENTE (Direction de Baguidi, 21/11/2026)
// ---------------------------------------------------------------------------------------------------------------------------------------------
//
// « Le compte de trésorerie réel de Baguidi pour le Mobile Money et la carte : j'ai mis 521000 (Banque) en attente. D'accord, MAIS IL FAUT QUE LA VALIDATION MODIFIE LE STATUT « en attente ». »
// Un type ou une modalité du jeu porte `aConfirmer: true` (valeur d'attente). Seule la CONFIRMATION lève ce statut : un geste motivé, tracé (auteur, rôle, date, motif), réservé au geste
// `versement_regler` (administrateur et DAF d'origine, réglable à la matrice des droits), qui AJOUTE une entrée à l'historique `confirmations` de la fiche sans rien écraser (le compte d'avant
// y reste lu). Corriger une fiche (libellé, compte) ne la confirme PAS : le statut ne change que par ce geste.

const String codeConfirmationGesteReserve = 'VERSEMENT_CONFIRMATION_GESTE_RESERVE';
const String codeConfirmationIntrouvable = 'VERSEMENT_CONFIRMATION_INTROUVABLE';
const String codeConfirmationArchivee = 'VERSEMENT_CONFIRMATION_ARCHIVEE';
const String codeConfirmationDeja = 'VERSEMENT_DEJA_CONFIRME';
const String codeConfirmationMotif = 'VERSEMENT_CONFIRMATION_MOTIF_OBLIGATOIRE';
const String codeConfirmationCompte = 'VERSEMENT_COMPTE_TRESORERIE_INCONNU';

/// Un refus de confirmation, NOMMÉ : le code, le motif et le geste qui permet de s'en sortir.
class RefusConfirmationVersement {
  const RefusConfirmationVersement(this.code, this.motif, this.geste);
  final String code, motif, geste;
  @override
  String toString() => '$code : $motif';
}

/// Ce que rend [confirmerParametreVersement] : les champs à FUSIONNER dans la fiche (jamais une fiche remplacée), ou le refus nommé. Rien n'est écrit par le domaine.
class ResultatConfirmationVersement {
  const ResultatConfirmationVersement({this.patch, this.refus});
  final Map<String, Object?>? patch;
  final RefusConfirmationVersement? refus;
  bool get ok => refus == null;
}

ResultatConfirmationVersement _refusConfirmation(String code, String motif, String geste) => ResultatConfirmationVersement(refus: RefusConfirmationVersement(code, motif, geste));

/// Les comptes de TRÉSORERIE (classe 5, comptes de détail) du plan comptable : la liste de sélection du compte d'un type. Jamais une saisie libre.
List<({String num, String libelle})> comptesTresorerieDuPlan(Iterable<Map<String, Object?>> comptes) => [
      for (final x in comptes)
        if (x['statut'] != 'archive' && '${x['classe']}' == '5' && '${x['num']}'.length >= 6) (num: '${x['num']}', libelle: '${x['libelle'] ?? ''}')
    ];

/// CONFIRME un type ou une modalité de versement : lève `aConfirmer`, avec le MOTIF, l'auteur, son rôle et la date. [estType] : un type (le [compteTresorerie] est alors choisi PARMI les
/// comptes de trésorerie du plan [comptes], et obligatoire) ou une modalité (opérateur, banque : aucun compte). Le geste est `versement_regler`, vérifié ici avec [gestes] et [role].
///
/// Refus nommés, dans l'ordre : geste non détenu, fiche introuvable, fiche archivée (restaurer d'abord), déjà confirmée, motif absent, compte hors plan de trésorerie. Rien n'est écrit sur un
/// refus. Sur un succès : [ResultatConfirmationVersement.patch] (à fusionner : `aConfirmer: false`, `confirmeLe`, `confirmePar`, `confirmeRole`, `confirmeMotif`, le compte retenu, et
/// l'historique `confirmations` AUGMENTÉ d'une entrée — le compte d'avant y est conservé).
ResultatConfirmationVersement confirmerParametreVersement({
  required Map<String, Object?>? fiche,
  required bool estType,
  required String motif,
  String? compteTresorerie,
  required Iterable<Map<String, Object?>> comptes,
  required DroitsGestes gestes,
  required String role,
  required String auteur,
  required DateTime maintenant,
}) {
  if (!gestes.peut(role, gesteVersementRegler)) {
    return _refusConfirmation(codeConfirmationGesteReserve, 'Confirmer un type ou une modalité de versement est le geste réservé « Régler les types et les modalités de versement » : votre rôle ne le détient pas.', gesteVersementRegler);
  }
  if (fiche == null) return _refusConfirmation(codeConfirmationIntrouvable, 'Cette fiche n’existe pas (Paramètres de la caisse › Types et modalités de versement).', gesteVersementRegler);
  if (fiche['statut'] == 'archive') {
    return _refusConfirmation(codeConfirmationArchivee, 'Cette fiche est archivée : la restaurer avant de la confirmer (l’archivage s’annule).', gesteVersementRegler);
  }
  if (fiche['aConfirmer'] != true) {
    return _refusConfirmation(codeConfirmationDeja, 'Cette fiche est déjà confirmée${fiche['confirmeLe'] == null ? '' : ' le ${fiche['confirmeLe']}'} : une confirmation ne se rejoue pas (l’historique des confirmations la garde).', gesteVersementRegler);
  }
  final m = motif.trim();
  if (m.isEmpty) {
    return _refusConfirmation(codeConfirmationMotif, 'Le motif de la confirmation est obligatoire (sur quoi repose-t-elle : décision de la Direction, relevé de la banque, contrat de l’opérateur).', gesteVersementRegler);
  }
  String? compte;
  if (estType) {
    compte = (compteTresorerie ?? '').trim();
    if (!comptesTresorerieDuPlan(comptes).any((c) => c.num == compte)) {
      return _refusConfirmation(codeConfirmationCompte, 'Le compte de trésorerie « ${compte.isEmpty ? 'non choisi' : compte} » n’est pas un compte de trésorerie du plan comptable : le choisir dans la liste.', gesteVersementRegler);
    }
  }
  final le = maintenant.toIso8601String();
  final avant = '${fiche['compteTresorerie'] ?? ''}';
  return ResultatConfirmationVersement(patch: {
    'aConfirmer': false,
    'confirmeLe': le,
    'confirmePar': auteur,
    'confirmeRole': role,
    'confirmeMotif': m,
    if (compte != null) 'compteTresorerie': compte,
    'confirmations': [
      ...((fiche['confirmations'] as List?) ?? const []),
      {'le': le, 'par': auteur, 'role': role, 'motif': m, if (compte != null) ...{'compteAvant': avant, 'compteApres': compte}},
    ],
  });
}

/// Le statut d'une fiche de type ou de modalité : « À confirmer » (valeur d'attente) ou « Confirmé ».
String libelleStatutConfirmation(Map<String, Object?> fiche) => fiche['aConfirmer'] == true ? 'À confirmer' : 'Confirmé';

/// Le libellé d'un type pour un écran ou un état : suivi de « (à confirmer) » tant que le type est une valeur d'attente.
String libelleTypeAvecStatut(TypeVersement t) => t.aConfirmer ? '${t.libelle} (à confirmer)' : t.libelle;

/// Les types EN SERVICE encore « à confirmer » (collection vide : les valeurs d'attente, toutes à confirmer).
List<TypeVersement> typesVersementAConfirmer(Iterable<Map<String, Object?>> fiches) => [for (final t in typesVersementEnService(fiches)) if (t.aConfirmer) t];

/// La phrase qui dit, sur un écran ou un état, que des types ou des opérateurs sont encore des valeurs d'attente ; `null` quand tout est confirmé. [codes] limite aux types nommés (l'arrêté
/// du jour ne parle que de ceux qu'il porte) ; sans [codes], tous les types en service.
String? avertissementAConfirmer(Iterable<Map<String, Object?>> typesFiches, Iterable<Map<String, Object?>> modalitesFiches, {Set<String>? codes}) {
  final types = [for (final t in typesVersementAConfirmer(typesFiches)) if (codes == null || codes.contains(t.code)) t.libelle];
  final ops = [for (final m in modalitesVersementEnService(modalitesFiches)) if (m.aConfirmer && (codes == null || codes.contains(m.type))) m.libelle];
  if (types.isEmpty && ops.isEmpty) return null;
  return 'À confirmer par la Direction${types.isEmpty ? '' : ' — types : ${types.join(', ')}'}${ops.isEmpty ? '' : ' — opérateurs : ${ops.join(', ')}'}. Le compte de trésorerie et les libellés sont des valeurs d’attente tant que la confirmation n’est pas faite (Paramètres de la caisse).';
}

// --- L'archivage des anciens types « opérateur » (Direction, 21/11/2026) ---------------------------------------------------------------------------

/// Les anciens types qui nommaient un OPÉRATEUR (un type par opérateur, à côté de « Mobile Money ») : ils sont ARCHIVÉS, jamais supprimés. Valeurs d'un jeu d'avant le 21/11/2026 ;
/// ce n'est pas une liste d'opérateurs (celle-ci est la modalité du type Mobile Money, administrable).
const Set<String> codesTypesOperateursObsoletes = {'mtn', 'moov'};

/// Le motif porté par un ancien type archivé.
const String motifArchivageTypeOperateur =
    'Un seul type « Mobile Money » : MTN, Moov et Celtiis sont des opérateurs (modalités) de ce type, pas des types. Archivé, jamais supprimé : les versements déjà écrits gardent leur type.';

/// Ce que la migration d'un poste déjà installé fait : les identifiants des types à archiver, et les modalités (opérateurs) à créer pour que l'opérateur de l'ancien type reste offert.
class MigrationTypesOperateurs {
  const MigrationTypesOperateurs({this.aArchiver = const [], this.modalitesACreer = const []});
  final List<String> aArchiver;
  final List<Map<String, Object?>> modalitesACreer;
  bool get aFait => aArchiver.isNotEmpty || modalitesACreer.isNotEmpty;
}

String _sansMotMoney(String l) {
  final t = l.replaceAll(RegExp(r'\s*(mobile\s+)?money\b', caseSensitive: false), '').trim();
  return t.isEmpty ? l.trim() : t;
}

/// La MIGRATION d'un poste qui a encore les anciens types « mtn » et « moov » à côté de « Mobile Money » : ces types sont à ARCHIVER (motif [motifArchivageTypeOperateur]) à condition que
/// le type « Mobile Money » EXISTE et soit en service ; l'opérateur qu'ils nommaient devient une modalité de ce type s'il n'y figure pas déjà (« MTN Mobile Money » → « MTN »,
/// « à confirmer »). Un poste sans type Mobile Money en service n'est pas touché (on ne retire pas un choix sans lui en laisser un). Idempotente : relancée, elle ne trouve plus rien.
MigrationTypesOperateurs migrerTypesOperateurs(Iterable<Map<String, Object?>> typesFiches, Iterable<Map<String, Object?>> modalitesFiches) {
  final types = typesFiches.toList();
  final mm = types.where((x) => '${x['code']}' == codeTypeMobileMoney && _actif(x)).toList();
  if (mm.isEmpty) return const MigrationTypesOperateurs();
  final aArchiver = [for (final x in types) if (codesTypesOperateursObsoletes.contains('${x['code']}') && _actif(x)) x];
  final connus = {for (final m in modalitesFiches) if ('${m['type']}' == codeTypeMobileMoney) '${m['libelle'] ?? ''}'.trim().toLowerCase()};
  final aCreer = <Map<String, Object?>>[];
  final ids = {for (final m in modalitesFiches) '${m['id']}'};
  var rang = modalitesFiches.length;
  for (final x in aArchiver) {
    final nom = _sansMotMoney('${x['libelle'] ?? x['code']}');
    if (connus.contains(nom.toLowerCase()) || connus.any((c) => c.contains('${x['code']}'.toLowerCase()))) continue;
    connus.add(nom.toLowerCase());
    do {
      rang++;
    } while (ids.contains('MV${rang.toString().padLeft(2, '0')}'));
    ids.add('MV${rang.toString().padLeft(2, '0')}');
    aCreer.add({
      'id': 'MV${rang.toString().padLeft(2, '0')}',
      'type': codeTypeMobileMoney,
      'libelle': nom,
      'actif': true,
      'ordre': rang,
      'aConfirmer': true,
      'source': 'Opérateur de l’ancien type « ${x['libelle'] ?? x['code']} », archivé le 21/11/2026 — à confirmer par la Direction.',
    });
  }
  return MigrationTypesOperateurs(aArchiver: [for (final x in aArchiver) '${x['id']}'], modalitesACreer: aCreer);
}

/// MIGRATION d'un poste dont la collection des modalités porte d'anciennes fiches SANS `type` (l'ancien jeu : « Acompte », « Solde », « MTN Mobile Money »… rattachées à aucun type) : l'écran des
/// opérateurs GSM n'en montrait aucun. Ces fiches sont ARCHIVÉES (RG-14, rien n'est supprimé) et les opérateurs de la semence (MTN, Moov, Celtiis, validés) sont créés sous « Mobile Money ».
/// Ne touche rien tant qu'une fiche porte un `type` (la clinique tient déjà sa liste, même archivée) ni une collection vide. Idempotente : relancée, elle ne trouve plus rien.
MigrationTypesOperateurs migrerModalitesSansType(Iterable<Map<String, Object?>> modalitesFiches) {
  final f = modalitesFiches.toList();
  if (f.isEmpty || f.any((x) => x['type'] != null && '${x['type']}'.isNotEmpty)) return const MigrationTypesOperateurs();
  final ids = {for (final x in f) '${x['id']}'};
  return MigrationTypesOperateurs(
    aArchiver: [for (final x in f) if (_actif(x)) '${x['id']}'],
    modalitesACreer: [for (final x in modalitesVersementSemence()) if (!ids.contains('${x['id']}')) x],
  );
}

/// Le motif d'archivage des anciennes modalités sans type ([migrerModalitesSansType]).
const String motifArchivageModaliteSansType = 'Ancienne modalité rattachée à aucun type : remplacée par les opérateurs du type « Mobile Money » (MTN, Moov, Celtiis).';

/// Un versement tel que le caissier le saisit.
class VersementSaisi {
  const VersementSaisi({required this.montant, required this.type, this.modalite, this.reference = ''});
  final num montant;
  final String type;
  final String? modalite;
  final String reference;
}

/// Un versement en vigueur d'une facture, tel que les ÉTATS le lisent (écrit ou implicite).
class VersementLu {
  const VersementLu({required this.montant, required this.type, required this.date, this.libelleType, this.modalite, this.reference = '', this.implicite = false, this.id});
  final num montant;
  final String type;
  final String date;
  final String? libelleType;
  final String? modalite;
  final String reference;
  final bool implicite;
  final String? id;
}

/// LA LECTURE D'UNE FACTURE PAR SES VERSEMENTS. Les versements écrits de la pièce (déduction faite de ceux qu'une contre-passation annule) ; à défaut, et seulement si la pièce a
/// été réglée, UN versement implicite du mode unique de la pièce (`modePaiement`) pour le montant payé : une facture d'avant les versements se lit comme avant, sans réécriture.
List<VersementLu> versementsDeFacture(Map<String, Object?> facture, Iterable<Map<String, Object?>> versements) {
  final id = facture['id'];
  final siens = [for (final v in versements) if (v['factureId'] == id && v['statut'] != 'archive') v];
  if (siens.isNotEmpty) {
    final annules = {for (final v in siens) if (v['sens'] == sensContrepassation) '${v['annule']}'};
    // Dans l'ordre où ils ont été reçus (date et heure, puis rang dans le règlement), quel que soit l'ordre de rangement de la collection.
    final vivants = [for (final v in siens) if (v['sens'] != sensContrepassation && !annules.contains('${v['id']}')) v]
      ..sort((a, b) {
        final c = '${a['dateHeure'] ?? a['date'] ?? ''}'.compareTo('${b['dateHeure'] ?? b['date'] ?? ''}');
        return c != 0 ? c : _n(a['rang']).compareTo(_n(b['rang']));
      });
    return [
      for (final v in vivants)
        VersementLu(
            montant: _n(v['montant']),
            type: '${v['type']}',
            libelleType: v['typeLibelle'] as String?,
            modalite: v['modaliteLibelle'] as String?,
            reference: '${v['reference'] ?? ''}',
            date: '${v['date'] ?? ''}',
            id: '${v['id']}')
    ];
  }
  final mode = _faux(facture['modePaiement']) ? 'especes' : '${facture['modePaiement']}';
  final refTransaction = '${facture['referenceTransaction'] ?? ''}';
  String jour(Object? v) {
    final t = '${v ?? ''}';
    return t.length >= 10 ? t.substring(0, 10) : t;
  }

  // La date : celle des règlements portés par les LIGNES payées (un versement implicite par jour de règlement), sinon celle du dernier règlement, sinon celle de la facture.
  final parJour = <String, double>{};
  for (final l in (facture['lignes'] as List? ?? const [])) {
    if (l is Map && !_faux(l['payeLe']) && _n(l['montantRegle'] ?? l['partPatient']) > 0 && l['statutPaiement'] != 'du') {
      final j = jour(l['payeLe']);
      parJour[j] = (parJour[j] ?? 0) + _n(l['montantRegle'] ?? l['partPatient']);
    }
  }
  // Le montant payé de la pièce ; une pièce qui ne le porte pas se lit par ses lignes réglées.
  final somme0 = parJour.values.fold<double>(0, (a, b) => a + b);
  final paye = _n(facture['montantPaye']) > 0 ? _n(facture['montantPaye']) : somme0;
  if (paye <= 0) return const [];
  final dr = facture['dernierReglement'];
  if (parJour.isEmpty) parJour[jour((dr is Map ? dr['date'] : null) ?? facture['date'])] = paye;
  // Ce que les lignes ne portent pas (règlement d'une pièce sans lignes, arrondi) va au dernier jour : la somme des versements implicites est TOUJOURS le montant payé.
  final somme = parJour.values.fold<double>(0, (a, b) => a + b);
  final dernierJour = (parJour.keys.toList()..sort()).last;
  if ((paye - somme).abs() > 0.5) parJour[dernierJour] = (parJour[dernierJour] ?? 0) + (paye - somme);
  return [
    for (final j in (parJour.keys.toList()..sort()))
      VersementLu(montant: parJour[j]!, type: mode, reference: refTransaction, date: j, implicite: true)
  ];
}

/// Ce que les états « par mode » additionnent : le montant par TYPE de versement sur [factures], d'après les versements (écrits ou implicites). [dans] filtre par la date du versement
/// (un état de période compte les versements de la période, non la date de la facture) ; sans filtre, tous. Un règlement 5 000 Mobile Money + 3 000 espèces compte 5 000 d'un côté
/// et 3 000 de l'autre.
Map<String, num> repartitionParType(Iterable<Map<String, Object?>> factures, Iterable<Map<String, Object?>> versements, {bool Function(VersementLu)? dans}) {
  final out = <String, num>{};
  final liste = versements.toList();
  for (final f in factures) {
    for (final v in versementsDeFacture(f, liste)) {
      if (dans != null && !dans(v)) continue;
      out[v.type] = (out[v.type] ?? 0) + v.montant;
    }
  }
  return out;
}

class ResultatVersements {
  const ResultatVersements({required this.encaissement, required this.versements, required this.ecritures, this.refus, this.refusCode});

  /// Le résultat arithmétique de l'encaissement (facture APRÈS règlement, lignes réglées, reste dû). Sur un refus : l'encaissement refusé ou celui d'avant, rien d'écrit.
  final ResultatEncaissement? encaissement;

  /// Les fiches de versement à écrire (sans `id`, que le magasin attribue).
  final List<Map<String, Object?>> versements;
  final List<Map<String, Object?>> ecritures;
  final String? refus;
  final String? refusCode;
  bool get ok => refus == null;
}

ResultatVersements _refus(String code, String motif, [ResultatEncaissement? r]) => ResultatVersements(encaissement: r, versements: const [], ecritures: const [], refus: '$code : $motif', refusCode: code);

/// Règle UNE facture par un ou plusieurs versements, en un geste (le même jour). [lignes] : les prestations cochées (leur total EST la somme à répartir) ; sans lignes, la somme des
/// versements est allouée aux lignes dues dans l'ordre de la pièce, et doit les couvrir ENTIÈREMENT. Rien n'est jamais écrit sur un refus (refus nommé).
///
/// [versementsExistants] : le journal des versements (références déjà utilisées, rang de numéro). [typesFiches] / [modalitesFiches] : les collections de paramètres.
ResultatVersements reglerParVersements(
  Map<String, Object?> facture,
  List<VersementSaisi> saisis, {
  List<String>? lignes,
  required String aujourdhui,
  required String maintenant,
  String utilisateur = '',
  bool mecefActif = true,
  bool encaisserResteSansPrix = false,
  List<Map<String, Object?>> ecritures = const [],
  List<Map<String, Object?>> versementsExistants = const [],
  Iterable<Map<String, Object?>> typesFiches = const [],
  Iterable<Map<String, Object?>> modalitesFiches = const [],
  String? lotId,
  num? creditPatient,
  num? cautionDisponible,
  String? creditDuPatientId,
  ComptesCaisse comptes = const ComptesCaisse(),
  Object? comptesParMode,
}) {
  if (saisis.isEmpty) return _refus(codeVersementsVides, 'Aucun versement saisi : ajouter au moins un versement (montant et type).');
  final table = comptesParMode ?? cpaComptesTresorerieEnVigueur();
  final types = {for (final t in typesVersementEnService(typesFiches, comptesParMode: table)) t.code: t};
  // LE CRÉDIT PATIENT (Direction, 23/11/2026, nuit) : un règlement qui consomme le crédit du patient (avoir non remboursé), sans mouvement d'espèces. Offert seulement quand l'appelant connaît le
  // solde ([creditPatient]) ; plafonné à ce solde ; l'écriture est celle de tout versement (débit du compte du type : ici le 4191 où le crédit est dû, crédit des produits 706).
  // OPTION A (Direction, 23/11/2026) : le produit est constaté à l'ENCAISSEMENT, jamais à la facturation ; l'imputation d'un crédit EST l'encaissement de la pièce, elle constate donc le 706.
  final credit = saisis.where((s) => s.type == codeTypeCreditPatient).fold<num>(0, (a, s) => a + s.montant);
  if (credit > 0) {
    if (creditPatient == null) return _refus('CREDIT_PATIENT_INDISPONIBLE', 'Le règlement par crédit patient n’est pas offert ici : le solde du crédit du patient n’est pas connu.');
    if (credit > creditPatient) {
      return _refus('CREDIT_INSUFFISANT', 'Le crédit du patient (${money(creditPatient < 0 ? 0 : creditPatient)}) ne couvre pas ${money(credit)} : une imputation ne dépasse jamais le solde de l’avoir.');
    }
    if (creditDuPatientId != null && '${facture['patientId'] ?? ''}' != creditDuPatientId) {
      return _refus('CREDIT_AUTRE_PATIENT', 'Ce crédit appartient à un autre patient (dossier $creditDuPatientId) : il ne règle que les pièces de son titulaire.');
    }
    if (_faux(facture['patientId'])) return _refus('CREDIT_PATIENT_INDISPONIBLE', 'Un client libre n’a pas de dossier : aucun crédit à imputer.');
    types[codeTypeCreditPatient] = TypeVersement(code: codeTypeCreditPatient, libelle: 'Crédit patient (imputé)', compte: comptes.creditPatient, referenceExigee: false);
  }
  // LA CAUTION DÉDUITE AU RÈGLEMENT (décision de l'utilisateur du 10/12/2026, maternité comprise) : quand l'appelant connaît la caution DISPONIBLE du patient
  // ([cautionDisponible] : versée à l'admission, moins ce qui est déjà imputé), un versement « caution d'hospitalisation » la consomme sans mouvement d'espèces, plafonné à ce
  // disponible ; son écriture est celle de la caution imputée (4191 au débit, référentiel SYSCOHADA en vigueur : RG-10 contrôlé plus bas). Le type n'a pas à être déclaré aux
  // paramètres de la caisse : il est intégré, comme le crédit patient.
  final cautionPrise = saisis.where((s) => s.type == cpaTypeCaution).fold<num>(0, (a, s) => a + s.montant);
  if (cautionPrise > 0 && cautionDisponible != null) {
    if (_faux(facture['patientId'])) return _refus(codeCautionIndisponible, 'Un client libre n’a pas de dossier : aucune caution à déduire.');
    if (cautionPrise > cautionDisponible) {
      return _refus(codeCautionInsuffisante,
          'La caution disponible du patient (${money(cautionDisponible < 0 ? 0 : cautionDisponible)}) ne couvre pas ${money(cautionPrise)} : la déduction ne dépasse jamais la caution versée.');
    }
    types.putIfAbsent(cpaTypeCaution, () => TypeVersement(code: cpaTypeCaution, libelle: 'Caution d’hospitalisation (déduite)', compte: CpaComptesSyscohada.enVigueur().caution, referenceExigee: false));
  }
  final toutesModalites = modalitesVersementEnService(modalitesFiches);
  final vus = <String>{};
  for (final (i, s) in saisis.indexed) {
    final rang = 'Versement ${i + 1}';
    if (!(s.montant > 0) || s.montant != s.montant.truncate()) return _refus(codeVersementMontant, '$rang : le montant doit être un nombre entier de francs, supérieur à zéro.');
    final t = types[s.type];
    if (t == null) return _refus(codeVersementTypeInconnu, '$rang : le type « ${s.type} » n’est pas un type de versement en service (Paramètres de la caisse › Types de versement).');
    if (!_faux(s.modalite)) {
      final m = toutesModalites.where((x) => x.id == s.modalite).toList();
      if (m.isEmpty || m.first.type != s.type) {
        return _refus(codeVersementModaliteInconnue, '$rang : la modalité choisie n’existe pas pour le type « ${t.libelle} » (Paramètres de la caisse › Modalités de versement).');
      }
    }
    final ref = s.reference.trim();
    if (t.referenceExigee && ref.isEmpty) {
      return _refus(codeVersementReferenceExigee, '$rang : le type « ${t.libelle} » exige la référence de la transaction (saisie à la main).');
    }
    if (ref.isNotEmpty) {
      final cle = '${s.type}|${ref.toLowerCase()}';
      final annules = {for (final v in versementsExistants) if (v['sens'] == sensContrepassation) '${v['annule']}'};
      final deja = vus.contains(cle) ||
          versementsExistants.any((v) => v['sens'] != sensContrepassation && v['statut'] != 'archive' && !annules.contains('${v['id']}') && '${v['type']}' == s.type && '${v['reference'] ?? ''}'.trim().toLowerCase() == ref.toLowerCase());
      if (deja) return _refus(codeVersementReferenceUtilisee, '$rang : la référence « $ref » a déjà servi pour un versement « ${t.libelle} » — une transaction ne règle qu’une fois.');
      vus.add(cle);
    }
  }
  final total = saisis.fold<double>(0, (a, s) => a + s.montant.toDouble());
  final toutes = [for (final l in (facture['lignes'] as List? ?? const [])) (l as Map).cast<String, Object?>()];
  final avecLignes = lignes != null && lignes.isNotEmpty && toutes.isNotEmpty;
  if (avecLignes) {
    final vises = lignes.toSet();
    final du = toutes.where((l) => l['statutPaiement'] != 'paye' && vises.contains(l['id'])).fold<double>(0, (a, l) => a + _n(l['partPatient']));
    if (total - du > 0.5) {
      return _refus(codeVersementSuperieurAuDu,
          'Les versements totalisent ${money(total)} : les prestations cochées ne valent que ${money(du)}. Un versement ne dépasse jamais le dû (trop-perçu refusé) — réduire les versements de ${money(total - du)}, ou garder l’excédent comme crédit patient (Crédits patients › Conserver un trop-perçu).');
    }
    if ((du - total).abs() > 0.5) {
      return _refus(
          codeVersementsEcartLignes,
          'Les versements totalisent ${money(total)} : les prestations cochées valent ${money(du)}. Une prestation n’est réglée que si elle l’est entièrement — ajouter un versement de ${money(du - total)} ou décocher une prestation.');
    }
  }
  final codes = {for (final s in saisis) s.type};
  final modeFacture = codes.length == 1 ? codes.first : modeMixte;
  final r = encaisser(facture,
      lignes: avecLignes ? lignes : null,
      montant: avecLignes ? null : total,
      mode: modeFacture,
      aujourdhui: aujourdhui,
      maintenant: maintenant,
      utilisateur: utilisateur,
      mecefActif: mecefActif,
      ecritures: ecritures,
      encaisserResteSansPrix: encaisserResteSansPrix);
  if (r.refus != null) return ResultatVersements(encaissement: r, versements: const [], ecritures: const [], refus: r.refus, refusCode: r.refusCode ?? 'VERSEMENT_REFUSE');
  if (r.deja) return _refus('FACTURE_DEJA_SOLDEE', 'La facture est déjà soldée : aucun versement à enregistrer.', r);
  final regle = r.montantRegle ?? 0;
  if ((regle - total).abs() > 0.5) {
    // Sans prestation cochée : la somme n'a couvert entièrement aucune ligne, ou en a laissé une partie sans ligne (jamais d'argent encaissé sans ligne pour le porter).
    return _refus(
        codeVersementsMontantNonAlloue,
        regle <= 0
            ? 'Les versements (${money(total)}) ne couvrent entièrement aucune prestation : régler une ou plusieurs prestations en entier.'
            : 'Les versements (${money(total)}) couvrent entièrement ${money(regle)} de prestations ; ${money(total - regle)} ne règle aucune prestation en entier. Ajuster les versements ou cocher les prestations.',
        r);
  }
  final dr = r.facture['dernierReglement'];
  final apres = {
    ...r.facture,
    'modePaiement': modeFacture,
    if (dr is Map) 'dernierReglement': {...dr.cast<String, Object?>(), 'mode': modeFacture, 'versements': saisis.length},
  };
  final ref = '${_faux(facture['numero']) ? facture['id'] : facture['numero']}';
  // L'identité du règlement : la facture et l'instant du geste (les versements d'un même geste la partagent) ; aucune référence de pièce, donc aucun préfixe.
  final lot = lotId ?? '${facture['id']}@${maintenant.replaceAll(RegExp(r'[^0-9]'), '')}';
  final fiches = <Map<String, Object?>>[];
  final posees = <Map<String, Object?>>[];
  for (final (i, s) in saisis.indexed) {
    final t = types[s.type]!;
    final numero = numeroSuivant('caisse.versements', date: aujourdhui, existants: [...versementsExistants, ...fiches]);
    final mod = _faux(s.modalite) ? null : toutesModalites.firstWhere((x) => x.id == s.modalite);
    // Le compte de CE versement : celui de l'opérateur s'il en a un (correspondance mode → compte), sinon celui du type. L'imputation d'un crédit garde le compte du type.
    // LA CAUTION (arbitrage de clôture, 07/12/2026) : son compte est celui du référentiel SYSCOHADA (4191, paramètre daté à valider par le comptable), non celui du type.
    final compteV = s.type == codeTypeCreditPatient
        ? t.compte
        : (s.type == cpaTypeCaution ? CpaComptesSyscohada.enVigueur().caution : compteDuVersement(t, mod, comptesParMode: table));
    fiches.add({
      'numero': numero,
      'factureId': facture['id'],
      'factureNumero': ref,
      'patientId': facture['patientId'],
      'patient': facture['patient'],
      'patientCode': facture['patientCode'],
      'sens': sensVersement,
      'montant': s.montant,
      'type': s.type,
      'typeLibelle': t.libelle,
      'compteTresorerie': compteV,
      if (mod != null) 'modalite': mod.id,
      if (mod != null) 'modaliteLibelle': mod.libelle,
      if (s.reference.trim().isNotEmpty) 'reference': s.reference.trim(),
      'date': aujourdhui,
      'dateHeure': maintenant,
      'caissier': utilisateur,
      'lot': lot,
      'rang': i + 1,
      'lignes': r.lignesReglees,
      if (s.type == codeTypeCreditPatient) 'imputationCredit': true,
      'statut': 'actif',
    });
    // L'écriture de CE versement : débit du compte du type, crédit des produits ; la créance de l'assureur n'entre qu'au premier versement de la facture (les écritures déjà
    // posées, y compris celles de ce geste, la portent).
    // IMPUTATION DU CRÉDIT (OPTION A) : même écriture que tout versement, le « compte de trésorerie » du type étant le crédit patient : débit 4191 (le crédit est consommé) / crédit 706 (le
    // même compte de produit que l'encaissement en espèces de cette pièce, [comptePrestations], donc la même ventilation : jamais plus que le montant de la pièce, plafonné ci-dessus) ; la
    // créance de l'assureur s'y ajoute si c'est le premier versement de la pièce. Aucun mouvement d'espèces.
    posees.addAll(ecritureEncaissementSur(apres, s.montant.toDouble(), aujourdhui, [...ecritures, ...posees],
        compteTresorerie: compteV, complementLibelle: '${t.libelle}${mod == null ? '' : ' ${mod.libelle}'}', caution: s.type == cpaTypeCaution));
  }
  if (posees.length < saisis.length) return _refus('ECRITURE_DESEQUILIBREE', 'Une écriture de versement n’est pas équilibrée : rien n’est écrit.', r);
  return ResultatVersements(encaissement: ResultatEncaissement(facture: apres, deja: false, lignesReglees: r.lignesReglees, montantRegle: r.montantRegle, restantDu: r.restantDu, ecritures: posees, lignesRefusees: r.lignesRefusees), versements: fiches, ecritures: posees);
}

class ResultatContrepassation {
  const ResultatContrepassation({required this.contrepassations, required this.ecritures, required this.facture, required this.lignesRouvertes, this.refus, this.refusCode});
  final List<Map<String, Object?>> contrepassations;
  final List<Map<String, Object?>> ecritures;

  /// Les champs de la facture à réécrire (montant payé, reste dû, statut, lignes rouvertes, base MECeF).
  final Map<String, Object?> facture;
  final List<String> lignesRouvertes;
  final String? refus;
  final String? refusCode;
  bool get ok => refus == null;
}

ResultatContrepassation _refusC(String code, String motif) => ResultatContrepassation(contrepassations: const [], ecritures: const [], facture: const {}, lignesRouvertes: const [], refus: '$code : $motif', refusCode: code);

/// ANNULE UN RÈGLEMENT (le geste réservé `versement_annuler`, vérifié par l'appelant) : le versement désigné et tous ceux du MÊME règlement (même lot — un règlement couvre des
/// prestations entières, l'annuler à moitié laisserait des prestations payées sans l'argent qui les porte) reçoivent chacun une CONTRE-PASSATION tracée (nouvelle ligne de journal,
/// motif obligatoire, jamais une modification ni une suppression), l'écriture comptable inverse naît en brouillon (RG-10), et les prestations du règlement redeviennent dues.
/// Refusé en nommant : motif absent, versement déjà annulé, facture NORMALISÉE (une pièce émise ne se réécrit pas : passer par la facture d'avoir).
ResultatContrepassation contrepasserReglement(
  Map<String, Object?> facture,
  String versementId,
  List<Map<String, Object?>> versements, {
  required String motif,
  required String aujourdhui,
  required String maintenant,
  String utilisateur = '',
  List<Map<String, Object?>> ecritures = const [],
  bool mecefActif = true,
}) {
  if (motif.trim().isEmpty) return _refusC(codeVersementMotifObligatoire, 'Le motif de l’annulation est obligatoire (il voyage avec la contre-passation).');
  final siens = [for (final v in versements) if (v['factureId'] == facture['id'] && v['statut'] != 'archive') v];
  final cible = siens.where((v) => '${v['id']}' == versementId && v['sens'] != sensContrepassation).toList();
  if (cible.isEmpty) return _refusC(codeVersementIntrouvable, 'Versement introuvable sur cette facture.');
  final annules = {for (final v in siens) if (v['sens'] == sensContrepassation) '${v['annule']}'};
  if (annules.contains(versementId)) return _refusC(codeVersementDejaAnnule, 'Ce versement est déjà annulé : une contre-passation ne se rejoue pas.');
  if ('${facture['numeroMecef'] ?? ''}'.isNotEmpty || facture['statutMecef'] == 'valide' || facture['statutMecef'] == 'normalisee') {
    return _refusC(codeVersementFactureNormalisee, 'La facture est normalisée : une pièce émise ne se réécrit pas. Passer par une facture d’avoir (Factures d’avoir).');
  }
  final lot = cible.first['lot'];
  final groupe = [for (final v in siens) if (v['sens'] != sensContrepassation && !annules.contains('${v['id']}') && (lot == null ? v['id'] == cible.first['id'] : v['lot'] == lot)) v];
  final total = groupe.fold<double>(0, (a, v) => a + _n(v['montant']));
  final ref = '${_faux(facture['numero']) ? facture['id'] : facture['numero']}';
  final fiches = <Map<String, Object?>>[];
  final posees = <Map<String, Object?>>[];
  final lignesIds = {for (final v in groupe) ...((v['lignes'] as List?) ?? const []).map((x) => '$x')};
  for (final v in groupe) {
    final numero = numeroSuivant('caisse.versements', date: aujourdhui, existants: [...versements, ...fiches]);
    fiches.add({
      'numero': numero,
      'factureId': facture['id'],
      'factureNumero': ref,
      'patient': facture['patient'],
      'sens': sensContrepassation,
      'annule': v['id'],
      'montant': v['montant'],
      'type': v['type'],
      'typeLibelle': v['typeLibelle'],
      'compteTresorerie': v['compteTresorerie'],
      if (v['modaliteLibelle'] != null) 'modaliteLibelle': v['modaliteLibelle'],
      'date': aujourdhui,
      'dateHeure': maintenant,
      'caissier': utilisateur,
      'motif': motif.trim(),
      'lot': v['lot'],
      'lignes': v['lignes'],
      'statut': 'actif',
    });
    // L'écriture inverse : débit des produits (706), crédit du compte de trésorerie du versement. Brouillon ; la créance de l'assureur n'est pas touchée (elle ne dépend pas du
    // règlement du patient).
    final base = {
      'numero': numeroPieceCaisse(facture, aujourdhui, [...ecritures, ...posees]),
      'date': aujourdhui,
      'journal': 'CAI',
      'journalLibelle': 'Journal de caisse-dépenses',
      'libelle': 'Annulation de versement $ref — ${v['typeLibelle'] ?? v['type']} — ${motif.trim()}',
      'pieceId': facture['id'],
      'pieceNumero': facture['numero'],
      'origine': 'Automatique — Caisse (contre-passation)',
      'statut': 'brouillon',
    };
    final m = _n(v['montant']);
    // L'annulation d'une IMPUTATION de crédit (OPTION A) rend le crédit au patient : débit 706 (le produit s'annule) / crédit 4191 (le crédit renaît), car `compteTresorerie` de ce versement
    // EST le compte du crédit patient : c'est l'écriture inverse de l'imputation, sans cas particulier.
    posees.addAll([
      {...base, 'compte': comptePrestations, 'debit': m, 'credit': 0.0},
      {...base, 'compte': '${v['compteTresorerie'] ?? compteCaisse}', 'debit': 0.0, 'credit': m},
    ]);
  }
  final lignesAvant = [for (final l in (facture['lignes'] as List? ?? const [])) (l as Map).cast<String, Object?>()];
  final lignesMaj = [
    for (final l in lignesAvant)
      if (lignesIds.contains('${l['id']}') && l['statutPaiement'] == 'paye')
        {for (final e in l.entries) if (!const {'montantRegle', 'payeLe', 'payePar'}.contains(e.key)) e.key: e.value, 'statutPaiement': 'du'}
      else
        l
  ];
  final paye = (_n(facture['montantPaye']) - total) > 0 ? _n(facture['montantPaye']) - total : 0.0;
  final reste = lignesMaj.isNotEmpty
      ? lignesMaj.where((l) => l['statutPaiement'] != 'paye').fold(0.0, (n, l) => n + _n(l['partPatient']))
      : ((facture['partPatient'] != null ? _n(facture['partPatient']) : _n(facture['montantTTC'])) - paye).clamp(0.0, double.infinity);
  // La base MECeF est la facture ENTIÈRE (06/12/2026) : une contre-passation de règlement ne la change pas (une facture complémentaire de rang 2 n'en a pas).
  final base = _n(facture['rangAssurance']) == 2 ? 0.0 : baseMecefDePiece({...facture, 'lignes': lignesMaj}).toDouble();
  return ResultatContrepassation(
      contrepassations: fiches,
      ecritures: posees,
      lignesRouvertes: [for (final l in lignesAvant) if (lignesIds.contains('${l['id']}') && l['statutPaiement'] == 'paye') '${l['id']}'],
      facture: {
        'lignes': lignesMaj,
        'montantPaye': paye,
        'reliquat': reste,
        'statutPaiement': paye > 0 ? 'partielle' : 'impayee',
        if (mecefActif && facture.containsKey('baseMecef')) 'baseMecef': base,
      });
}

/// LA GARDE DU JOURNAL (RG-12, RG-14) : un versement ne se modifie ni ne s'archive — l'erreur se corrige par une CONTRE-PASSATION tracée ([contrepasserReglement]). Posée AU MOTEUR sur la
/// collection `versements` : masquer un bouton ne protège rien. `null` : l'opération est permise (l'insertion d'une nouvelle ligne).
String? gardeVersement(String operation, Map<String, Object?> fiche) => operation == 'inserer'
    ? null
    : 'VERSEMENT_NON_MODIFIABLE : un versement est une ligne de journal, elle ne se modifie ni ne s’archive. Pour corriger une erreur, annuler le règlement : une contre-passation est écrite avec son motif (geste réservé).';

/// LE RÈGLEMENT SAISI À L'ÉMISSION (écran « Nouvelle facture » : « Montant réglé » et son mode) devient, lui aussi, UN versement du type choisi, avec SON écriture sur le compte de ce
/// type. Les états lisent ainsi les versements pour TOUTES les pièces nouvelles. `null` : rien n'est réglé à l'émission, ou aucun type en service ne désigne [type] (l'ancienne voie :
/// la pièce se lit alors par son mode unique). Plusieurs versements à l'émission ne sont pas offerts : émettre, puis encaisser (caisse, paiements) — l'écran le dit.
({Map<String, Object?> versement, List<Map<String, Object?>> ecritures})? versementALEmission(
  Map<String, Object?> facture, {
  required String type,
  required String aujourdhui,
  required String maintenant,
  String utilisateur = '',
  Iterable<Map<String, Object?>> typesFiches = const [],
  List<Map<String, Object?>> versementsExistants = const [],
  List<Map<String, Object?>> ecritures = const [],
  Object? comptesParMode,
}) {
  final montant = _n(facture['montantPaye']);
  if (montant <= 0) return null;
  final t = {for (final x in typesVersementEnService(typesFiches, comptesParMode: comptesParMode)) x.code: x}[type];
  if (t == null) return null;
  final ref = '${_faux(facture['numero']) ? facture['id'] : facture['numero']}';
  final fiche = <String, Object?>{
    'numero': numeroSuivant('caisse.versements', date: aujourdhui, existants: versementsExistants),
    'factureId': facture['id'],
    'factureNumero': ref,
    'patientId': facture['patientId'],
    'patient': facture['patient'],
    'patientCode': facture['patientCode'],
    'sens': sensVersement,
    'montant': montant,
    'type': t.code,
    'typeLibelle': t.libelle,
    'compteTresorerie': t.compte,
    'date': aujourdhui,
    'dateHeure': maintenant,
    'caissier': utilisateur,
    'lot': '${facture['id']}@${maintenant.replaceAll(RegExp(r'[^0-9]'), '')}',
    'rang': 1,
    'statut': 'actif',
  };
  final e = ecritureEncaissementSur(facture, montant, aujourdhui, ecritures, compteTresorerie: t.compte, complementLibelle: t.libelle);
  return (versement: fiche, ecritures: e);
}
