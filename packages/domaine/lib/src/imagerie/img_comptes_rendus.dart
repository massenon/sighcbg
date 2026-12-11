/// EXAMENS › IMAGERIE MÉDICALE › « Comptes rendus d'imagerie » (Direction, 08/12/2026, nuit, arbitré ; fiche : `docs/suivi/LOTS-ECRANS-2026-12-08.md`).
///
/// Le registre LIT les comptes rendus existants (`resultatsImagerie`, toutes modalités) : aucun second registre. Il ajoute trois gestes au cycle existant (rédaction,
/// rendu au prescripteur) :
///  * SIGNER (geste réservé du radiologue) : la conclusion doit être écrite ; un compte rendu SIGNÉ NE SE RÉÉCRIT PLUS — seul un ADDENDUM daté et signé s'y ajoute ;
///  * REMETTRE : la remise (au patient, au prescripteur, à un tiers) se consigne, une fois le compte rendu signé ;
///  * ADDENDUM : un texte daté, au nom du radiologue, ajouté au compte rendu signé.
/// Un compte rendu rendu au prescripteur (cycle existant) reste verrouillé comme avant. Fonctions PURES ; un refus se nomme (code, motif, geste).
library;

import '../hospitalisation/hos_passerelles.dart' show RefusHosMat;

typedef FicheCrImg = Map<String, Object?>;

String _t(Object? v) => '${v ?? ''}'.trim();
bool _archive(FicheCrImg f) => f['statut'] == 'archive' || f['archive'] == true;
String _jour(Object? v) {
  final s = _t(v);
  return s.length >= 10 ? s.substring(0, 10) : s;
}

const String crEnRedaction = 'en_redaction';
const String crASigner = 'a_signer';
const String crSigne = 'signe';
const String crRendu = 'rendu';
const String crRemis = 'remis';

const List<({String code, String libelle})> crEtats = [
  (code: crEnRedaction, libelle: 'En rédaction'),
  (code: crASigner, libelle: 'À signer'),
  (code: crSigne, libelle: 'Signé'),
  (code: crRendu, libelle: 'Rendu au prescripteur'),
  (code: crRemis, libelle: 'Remis'),
];

String crLibelleEtat(String c) => crEtats.where((e) => e.code == c).map((e) => e.libelle).firstOrNull ?? c;

/// Les destinataires d'une remise.
const List<({String code, String libelle})> crDestinatairesRemise = [
  (code: 'patient', libelle: 'Le patient'),
  (code: 'prescripteur', libelle: 'Le prescripteur'),
  (code: 'tiers', libelle: 'Un tiers mandaté'),
];

/// Le compte rendu est-il SIGNÉ ?
bool crEstSigne(FicheCrImg r) => _t(r['signeLe']).isNotEmpty;

/// L'ÉTAT d'un compte rendu : remis, sinon signé, sinon rendu (cycle existant, sans signature), sinon à signer (conclusion écrite), sinon en rédaction.
String crEtat(FicheCrImg r) {
  if (_t(r['remisLe']).isNotEmpty) return crRemis;
  if (crEstSigne(r)) return crSigne;
  if (_t(r['statut']) == 'rendu') return crRendu;
  return _t(r['conclusion']).isNotEmpty ? crASigner : crEnRedaction;
}

/// Le compte rendu est-il VERROUILLÉ (ne se réécrit plus) ? Rendu au prescripteur ou signé.
bool crVerrouille(FicheCrImg r) => _t(r['statut']) == 'rendu' || crEstSigne(r);

/// Le refus de MODIFIER un compte rendu, ou `null` : signé, seul un addendum s'y ajoute.
RefusHosMat? crRefusModifier(FicheCrImg r) => crEstSigne(r)
    ? const RefusHosMat('CR_SIGNE_INTANGIBLE', 'Ce compte rendu est signé par le radiologue : il ne se réécrit plus.', 'Ajouter un addendum au compte rendu signé.')
    : null;

/// Le refus de SIGNER, ou `null` : déjà signé, conclusion vide.
RefusHosMat? crRefusSigner(FicheCrImg r) {
  if (crEstSigne(r)) return const RefusHosMat('CR_DEJA_SIGNE', 'Ce compte rendu est déjà signé.', 'Ajouter un addendum si une précision s’impose.');
  if (_t(r['conclusion']).isEmpty) return const RefusHosMat('CR_CONCLUSION_REQUISE', 'La conclusion du compte rendu n’est pas écrite.', 'Écrire la conclusion avant de signer.');
  return null;
}

/// Le refus d'un ADDENDUM, ou `null` : compte rendu signé, texte écrit.
RefusHosMat? crRefusAddendum(FicheCrImg r, String texte) {
  if (!crEstSigne(r)) return const RefusHosMat('CR_ADDENDUM_NON_SIGNE', 'Un addendum s’ajoute à un compte rendu signé ; celui-ci est encore modifiable.', 'Poursuivre la saisie du compte rendu.');
  if (texte.trim().isEmpty) return const RefusHosMat('CR_ADDENDUM_VIDE', 'L’addendum est vide.', 'Écrire le texte de l’addendum.');
  return null;
}

/// Le refus d'une REMISE, ou `null` : compte rendu signé, pas déjà remis, destinataire connu.
RefusHosMat? crRefusRemettre(FicheCrImg r, String destinataire) {
  if (!crEstSigne(r)) return const RefusHosMat('CR_REMISE_NON_SIGNE', 'Un compte rendu se remet une fois signé par le radiologue.', 'Faire signer le compte rendu.');
  if (_t(r['remisLe']).isNotEmpty) return const RefusHosMat('CR_DEJA_REMIS', 'Ce compte rendu est déjà remis.', 'Réimprimer la pièce si un second exemplaire est demandé.');
  if (!crDestinatairesRemise.any((d) => d.code == destinataire)) {
    return const RefusHosMat('CR_REMISE_DESTINATAIRE', 'Le destinataire de la remise n’est pas dit.', 'Choisir à qui le compte rendu est remis.');
  }
  return null;
}

/// Le refus de RENDRE AU PRESCRIPTEUR (tableaux de modalité, demandes d'imagerie), ou `null`. K2 (Direction, 09/12/2026) : comme « Remettre », le rendu exige la
/// SIGNATURE du radiologue ; la conclusion reste obligatoire ; un compte rendu déjà rendu ne se rend pas deux fois.
RefusHosMat? crRefusRendre(FicheCrImg r) {
  if (_t(r['statut']) == 'rendu') return const RefusHosMat('CR_DEJA_RENDU', 'Ce compte rendu est déjà rendu au prescripteur.', 'Le consulter ou le réimprimer.');
  if (_t(r['conclusion']).isEmpty) {
    return const RefusHosMat('CR_CONCLUSION_REQUISE', 'La conclusion est obligatoire avant de rendre le compte rendu.', 'Écrire la conclusion, puis le faire signer par le radiologue.');
  }
  if (!crEstSigne(r)) {
    return const RefusHosMat('CR_RENDU_NON_SIGNE', 'Un compte rendu se rend au prescripteur une fois signé par le radiologue.', 'Faire signer le compte rendu (« Comptes rendus d’imagerie »), puis le rendre.');
  }
  return null;
}

/// Un ANCIEN compte rendu RENDU SANS SIGNATURE (cycle d'avant K2, 09/12/2026) : rendu au prescripteur, non signé, non archivé. Relecture des manuels (09/12/2026) : le
/// radiologue le SIGNE après coup (régularisation, `crRefusSigner` s'applique : conclusion exigée), sans le réécrire ; l'écran journalise la régularisation.
bool crRenduSansSignature(FicheCrImg r) => !_archive(r) && _t(r['statut']) == 'rendu' && !crEstSigne(r);

/// Le patch d'une SIGNATURE.
FicheCrImg crPatchSigner({required String par, String? parId, required DateTime le}) => {'signeLe': le.toIso8601String(), 'signePar': par, if (parId != null) 'signeParId': parId};

/// Le patch d'un ADDENDUM : la liste existante, plus l'addendum daté et nommé. [texteRiche] (RD-N76, 09/12/2026) : le document mis en forme de l'éditeur riche, rangé à côté
/// du texte brut (`texte`, lu par les recherches et les anciennes impressions).
FicheCrImg crPatchAddendum(FicheCrImg r, {required String texte, required String par, required DateTime le, String texteRiche = ''}) => {
      'addenda': [
        ...((r['addenda'] as List?) ?? const []),
        {'texte': texte.trim(), 'par': par, 'le': le.toIso8601String(), if (texteRiche.trim().isNotEmpty) 'texteRiche': texteRiche}
      ]
    };

/// Combien de comptes rendus À SIGNER (conclusion écrite, non signés, non rendus, non archivés).
int crNombreASigner(Iterable<FicheCrImg> rows) => rows.where((r) => !_archive(r) && crEtat(r) == crASigner).length;

/// Combien de comptes rendus SIGNÉS le [jour] (« AAAA-MM-JJ », jour local de la signature).
int crNombreSignesDuJour(Iterable<FicheCrImg> rows, String jour) => rows.where((r) {
      if (_archive(r) || !crEstSigne(r)) return false;
      final d = DateTime.tryParse(_t(r['signeLe']))?.toLocal();
      final j = d == null ? _jour(r['signeLe']) : '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      return j == jour;
    }).length;
