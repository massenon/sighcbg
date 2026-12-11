/// EXAMENS › LABORATOIRE › « ANALYSES SOUS-TRAITÉES » : les suites du bordereau (écarts relevés par les manuels, corrigés le 09/12/2026).
///
///  * Le COMPTE RENDU du partenaire (PDF) est JOINT au bordereau par le service des pièces commun (rangé chez la mère sous un nom normalisé, comme les autres pièces) ;
///    le visa du biologiste l'exige.
///  * Le VISA recopie le résultat reçu de chaque demande dans la SAISIE DES RÉSULTATS (état « saisi ») : la validation technique puis biologique suivent leur
///    circuit ordinaire. Une demande dont un résultat est déjà saisi ou validé n'est jamais réécrite.
///  * Le RAPPROCHEMENT de la facture du partenaire passe l'ÉCRITURE (journal des achats, brouillon) : débit du compte de charge, crédit du compte du fournisseur. Les
///    comptes sont réglés aux Paramètres (graine validée le 10/12/2026 : 605800 et 401100, modifiables par le comptable) : vidés, refus nommé.
///
/// Fonctions PURES ; un refus se nomme (code, motif, geste).
library;

import '../hospitalisation/hos_passerelles.dart' show RefusHosMat;
import '../parametres/parametres.dart';
import '../droits/gestes_reserves.dart' show gesteReglerParametresClinique;
import 'labo_cq_soustraitance.dart' show stEtat, stRecu, stVise;

typedef FicheSt = Map<String, Object?>;

String _t(Object? v) => '${v ?? ''}'.trim();

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Les comptes (VD-37 : saisis par la clinique ; graine VALIDÉE le 10/12/2026 : 605800 charge, 401100 fournisseur, modifiables par le comptable)
// ---------------------------------------------------------------------------------------------------------------------------------------------

const String cleStCompteCharge = 'laboratoire.sousTraitanceCompteCharge';
const String cleStCompteFournisseur = 'laboratoire.sousTraitanceCompteFournisseur';

/// Les comptes VALIDÉS (décision de l'utilisateur du 10/12/2026) : valeurs par défaut, toujours modifiables par le comptable. Une graine vidée par la clinique est refusée en le
/// disant ([stRefusComptes]).
const String stCompteChargeGraine = '605800';
const String stCompteFournisseurGraine = '401100';

List<DefinitionParametre> stComptesDefinitionsParametres() => const [
      DefinitionParametre(
        cle: cleStCompteCharge,
        famille: 'laboratoire',
        type: TypeParametre.texte,
        defaut: stCompteChargeGraine,
        libelle: 'Analyses sous-traitées : compte de charge (débité au rapprochement de la facture)',
        aide: 'Le compte SYSCOHADA de la charge des analyses confiées à un laboratoire partenaire : 605800, validé par la Direction, modifiable par le comptable (nouvelle version datée). Vidé, le rapprochement d’une facture est refusé en le disant.',
        adopteLe: adopteALInstallation,
        source: 'Adopté par la Direction ; modifiable par le comptable',
        geste: gesteReglerParametresClinique,
        branche: true,
        appliquePar: 'Analyses sous-traitées (Laboratoire)',
      ),
      DefinitionParametre(
        cle: cleStCompteFournisseur,
        famille: 'laboratoire',
        type: TypeParametre.texte,
        defaut: stCompteFournisseurGraine,
        libelle: 'Analyses sous-traitées : compte du fournisseur (crédité au rapprochement de la facture)',
        aide: 'Le compte de tiers du laboratoire partenaire : 401100, validé par la Direction, modifiable par le comptable (nouvelle version datée). Vidé, le rapprochement d’une facture est refusé en le disant.',
        adopteLe: adopteALInstallation,
        source: 'Adopté par la Direction ; modifiable par le comptable',
        geste: gesteReglerParametresClinique,
        branche: true,
        appliquePar: 'Analyses sous-traitées (Laboratoire)',
      ),
    ];

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 1. Le compte rendu du partenaire (PDF joint)
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le bordereau porte-t-il la pièce jointe (compte rendu du partenaire) ?
bool stPieceJointe(FicheSt b) => b['scan'] is Map && _t((b['scan'] as Map)['sha256']).isNotEmpty;

/// Le refus de JOINDRE le compte rendu du partenaire, ou `null` : le résultat doit être reçu (ou visé : une pièce se remplace, l'ancienne version reste lisible).
RefusHosMat? stRefusJoindre(FicheSt b) {
  final e = stEtat(b);
  if (e != stRecu && e != stVise) {
    return const RefusHosMat('ST_JOINDRE_AVANT_RECEPTION', 'Le compte rendu du partenaire se joint au résultat reçu.', 'Recevoir le résultat d’abord.');
  }
  return null;
}

/// Le refus de VISER avec la pièce, ou `null` : le visa porte sur le compte rendu du partenaire joint au bordereau.
RefusHosMat? stRefusViserSansPiece(FicheSt b) => stPieceJointe(b)
    ? null
    : const RefusHosMat('ST_PDF_MANQUANT', 'Le compte rendu du partenaire n’est pas joint au bordereau : le visa porte sur lui.', 'Joindre le PDF du partenaire (« Joindre le compte rendu »), puis viser.');

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 2. Le visa recopie le résultat dans la saisie des résultats
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// La recopie d'une demande : son identifiant et le patch de la saisie, ou le motif pour lequel elle n'est pas recopiée.
typedef RecopieSt = ({String demandeId, FicheSt? patch, String? ecartee});

/// LES RECOPIES du visa : pour chaque ligne du bordereau, le résultat reçu ([b]`['resultats'][demandeId]`) devient la saisie de la demande (état « saisi », texte du
/// résultat, mention de la provenance). Écartée, et dite : demande introuvable ou archivée, aucun résultat reçu pour elle, résultat déjà saisi ou validé.
List<RecopieSt> stRecopiesAuVisa(FicheSt b, Iterable<FicheSt> demandes, {required String visePar, required String viseLe}) {
  final recus = (b['resultats'] as Map?)?.cast<String, Object?>() ?? const {};
  final parId = {for (final d in demandes) _t(d['id']): d};
  final out = <RecopieSt>[];
  for (final x in (b['demandeIds'] as List? ?? const [])) {
    final id = '$x';
    final d = parId[id];
    if (d == null || d['statut'] == 'archive' || d['archive'] == true) {
      out.add((demandeId: id, patch: null, ecartee: 'demande introuvable ou archivée'));
      continue;
    }
    final texte = _t(recus[id]);
    if (texte.isEmpty) {
      out.add((demandeId: id, patch: null, ecartee: 'aucun résultat reçu pour elle : à saisir à « Saisie des résultats »'));
      continue;
    }
    final etat = _t(d['etatAnalyse']);
    final dejaSaisi = etat == 'saisi' || etat.startsWith('valid') || etat == 'rectifie' || _t(d['resultat']).isNotEmpty || (d['valeurs'] is Map && (d['valeurs'] as Map).isNotEmpty);
    if (dejaSaisi) {
      out.add((demandeId: id, patch: null, ecartee: 'un résultat y est déjà saisi : il n’est pas réécrit'));
      continue;
    }
    out.add((
      demandeId: id,
      patch: {
        'resultat': texte,
        'resultatStructure': false,
        'commentaireGeneral': 'Résultat du laboratoire partenaire ${_t(b['partenaire'])} (compte rendu ${_t(b['referenceResultat'])}, bordereau ${_t(b['numero'])}), visé par $visePar.',
        'etatAnalyse': 'saisi',
        'sousTraitance': {'bordereauId': b['id'], 'bordereau': b['numero'], 'partenaire': b['partenaire'], 'referenceResultat': b['referenceResultat'], 'visePar': visePar, 'viseLe': viseLe},
      },
      ecartee: null,
    ));
  }
  return out;
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// 3. Le rapprochement de la facture passe l'écriture
// ---------------------------------------------------------------------------------------------------------------------------------------------

/// Le refus de passer l'écriture faute de comptes réglés, ou `null` : il NOMME le paramètre manquant (aucun compte n'est inventé).
RefusHosMat? stRefusComptes({required String compteCharge, required String compteFournisseur}) {
  final manquants = [
    if (compteCharge.trim().isEmpty) 'le compte de charge ($cleStCompteCharge)',
    if (compteFournisseur.trim().isEmpty) 'le compte du fournisseur ($cleStCompteFournisseur)',
  ];
  if (manquants.isEmpty) return null;
  return RefusHosMat('ST_COMPTES_A_RENSEIGNER', 'L’écriture de la facture ne peut pas passer : ${manquants.join(' et ')} n’${manquants.length > 1 ? 'ont' : 'a'} pas été renseigné${manquants.length > 1 ? 's' : ''} par la clinique.',
      'Le régler dans Paramètres › Laboratoire (comptable), puis rapprocher la facture.');
}

/// L'ÉCRITURE du rapprochement (journal des achats, brouillon, équilibrée) : débit du compte de charge, crédit du compte du fournisseur, du montant facturé.
List<FicheSt> stEcritureFacture(FicheSt b,
    {required String reference, required num montant, required String jour, required String numero, required String compteCharge, required String compteFournisseur}) {
  final base = <String, Object?>{
    'numero': numero,
    'date': jour,
    'journal': 'ACH',
    'journalLibelle': 'Journal des achats',
    'libelle': 'Analyses sous-traitées — facture ${reference.trim()} — ${_t(b['partenaire'])} (bordereau ${_t(b['numero'])})',
    'pieceId': b['id'],
    'pieceNumero': reference.trim(),
    'origine': 'Automatique — Analyses sous-traitées',
    'bordereauSousTraitanceId': b['id'],
    'statut': 'brouillon',
  };
  return [
    {...base, 'compte': compteCharge.trim(), 'debit': montant, 'credit': 0},
    {...base, 'compte': compteFournisseur.trim(), 'debit': 0, 'credit': montant},
  ];
}
