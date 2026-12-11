/// ENCAISSEMENTS & VENTILATION DES PAIEMENTS ASSUREURS, REJETS & CONTESTATIONS (Direction, 08/12/2026, `docs/prd/ANALYSE-ASSURANCES-2026-12-08.md`).
///
/// AUCUN SECOND CIRCUIT : chaque part d'un règlement se règle par la règle existante (`assReglerBordereau` → `assReglerMere` : crédit de la créance de la compagnie 411120, débit de la
/// trésorerie du mode, AIB subi 449200 quand la compagnie la retient, AIB retenu 447000 quand la clinique l'ajoute) ; les rejets se traitent par les trois issues existantes
/// (`assIssuePrendreRecours`, `assIssueReporterSurPatient`, `assIssuePasserEnPerte`). Ce fichier n'ajoute que ce qui manquait :
///
/// 1. LE BORDEREAU DE RÈGLEMENT reçu d'une compagnie (virement ou chèque global) : montant porté en banque, ventilé sur PLUSIEURS factures à la compagnie, chacune avec son taux d'AIB
///    (saisi à la facture, décision du 01/12/2026), les FRAIS BANCAIRES (compte proposé, à valider par le comptable) et le RESTE À VENTILER (écart non affecté, porté en compte
///    d'attente, proposé, à valider par le comptable), ventilé plus tard sur une facture (`assVentilerReste`).
/// 2. LE RECOURS ACCEPTÉ par l'assureur : la créance litigieuse (416100) revient au compte de la compagnie (411120) dès l'acceptation (décision du 07/12/2026, point 6), sans attendre le
///    règlement du bordereau qui la reprend ; jamais deux fois (même marque que le retour automatique).
/// 3. LA LISTE DES REJETS dossier par dossier, toutes factures à la compagnie confondues, avec leur issue.
///
/// Fonctions PURES : elles rendent ce qu'il faut écrire (fiches, écritures équilibrées RG-10, en brouillon) ou un refus nommé (code, motif, geste).
library;

import '../comptabilite/cpa_syscohada.dart' show CpaComptesSyscohada, cpaComptesTresorerieEnVigueur;
import '../comptabilite/cpa_v2.dart' show cpaCompteTresorerieDuMode;
import '../droits/gestes_reserves.dart';
import '../format/format_fr.dart';
import '../numerotation/numerotation.dart';
import '../parametres/listes_reference.dart';
import 'ass_facture_compagnie.dart';
import 'ass_recouvrement.dart';
import 'ass_regles.dart';

String _t(Object? v) => '${v ?? ''}'.trim();
double _n(Object? v) => v is num ? v.toDouble() : (double.tryParse(_t(v).replaceAll(RegExp(r'[\s  ]'), '').replaceAll(',', '.')) ?? 0);
String _jour(Object? v) {
  final s = _t(v);
  return s.length >= 10 ? s.substring(0, 10) : s;
}

bool _equilibre(List<AssFiche> l) => (l.fold(0.0, (n, x) => n + _n(x['debit'])) - l.fold(0.0, (n, x) => n + _n(x['credit']))).abs() < 0.001;

/// La collection des BORDEREAUX DE RÈGLEMENT reçus des compagnies.
const String assColBordereauxReglement = 'bordereauxReglementAssureur';

/// Les comptes proposés (paramètres datés, graine à valider par le comptable).
const String assCleCompteFraisBancaires = 'assurances.compteFraisBancaires';
const String assCleCompteAttenteReglement = 'assurances.compteAttenteReglement';

/// L'origine des écritures de ce circuit.
const String assOrigineFraisBancaires = 'Règlement assureur : frais bancaires';
const String assOrigineResteAVentiler = 'Règlement assureur : reste à ventiler (compte d’attente)';
const String assOrigineVentilationReste = 'Règlement assureur : ventilation du reste';
const String assOrigineRecoursAccepte = 'Recouvrement assurance : recours accepté (retour de la créance litigieuse)';

/// Ce que rend une ventilation : la fiche du bordereau (ou son patch), les patchs des factures à la compagnie (id → patch), les écritures, ou le refus nommé.
class ResultatVentilation {
  const ResultatVentilation.ok({required AssFiche this.bordereau, required this.patches, required this.ecritures}) : refus = null;
  const ResultatVentilation.refus(RefusFactureCompagnie this.refus)
      : bordereau = null,
        patches = const {},
        ecritures = const [];
  final AssFiche? bordereau;
  final Map<String, AssFiche> patches;
  final List<AssFiche> ecritures;
  final RefusFactureCompagnie? refus;
  bool get ok => refus == null;
}

ResultatVentilation _non(String code, String motif, String geste) => ResultatVentilation.refus(RefusFactureCompagnie(code, motif, geste));

/// Ce qui reste à ventiler sur un bordereau : le reste constaté à la saisie, moins ses ventilations ultérieures.
double assResteAVentiler(AssFiche b) {
  final r = _n(b['resteInitial']) - (b['ventilations'] as List? ?? const []).fold(0.0, (n, v) => n + _n((v as Map)['montant']));
  return r > 0.001 ? r : 0.0;
}

/// LA VENTILATION D'UN RÈGLEMENT GLOBAL reçu de la compagnie [compagnieCode].
///
/// [montantRecu] : ce que la banque a crédité (net des frais) ; [fraisBancaires] : ce que la banque a retenu ; la compagnie a donc versé `montantRecu + fraisBancaires`.
/// [parts] : `{mereId, montant, aibTaux?, aibSens?}`, `montant` étant la créance soldée sur la facture (le crédit de 411120) ; l'AIB se SAISIT à chaque facture (vide : sans AIB), retenue
/// par la compagnie (`retenu`, AIB subi) ou ajoutée par la clinique (`ajoute`, AIB retenu). Chaque part s'écrit par `assReglerBordereau` (aucune règle refaite ici).
/// Contrôle : la trésorerie des parts (part − AIB retenue, ou part + AIB ajoutée) ne dépasse pas ce que la compagnie a versé ; l'écart est le RESTE À VENTILER, crédité au compte
/// d'attente. Refus nommés : montant, référence ou mode absents ; facture inconnue, d'une autre compagnie ou citée deux fois ; parts au-delà du versement ; frais ou reste sans compte ;
/// et tout refus de la règle du règlement (dépassement de l'accordé, brouillon…), préfixé du numéro de la facture.
ResultatVentilation assVentilerReglement({
  required String compagnieCode,
  String compagnieNom = '',
  required String date,
  required Object? mode,
  required String reference,
  required num montantRecu,
  required List<AssFiche> parts,
  num fraisBancaires = 0,
  required Iterable<AssFiche> meres,
  List<AssFiche> ecritures = const [],
  List<EntreeReference>? modes,
  Object? comptesParMode,
  String compteFrais = '',
  String compteAttente = '',
  String? compteAibSubi,
  String? compteAibCollecte,
  bool depotObligatoire = false,
  String utilisateur = '',
  String horodatage = '',
}) {
  final jour = _jour(date);
  if (!assDateValide(jour)) return _non('VENTILATION_DATE', 'La date du règlement est obligatoire.', 'Saisir la date portée par le relevé bancaire.');
  if (!(montantRecu > 0)) return _non('VENTILATION_MONTANT', 'Le montant reçu en banque doit être strictement supérieur à 0 FCFA.', 'Saisir le montant crédité au relevé bancaire.');
  if (reference.trim().isEmpty) return _non('VENTILATION_REFERENCE', 'La référence du virement ou du chèque est obligatoire.', 'Saisir la référence portée par le bordereau de la compagnie.');
  if (fraisBancaires < 0) return _non('VENTILATION_FRAIS', 'Les frais bancaires ne peuvent pas être négatifs.', 'Corriger les frais.');
  final liste = modes ?? assModesReglementAssureur;
  final entree = liste.where((e) => e.code == _t(mode)).firstOrNull;
  if (entree == null) {
    return _non('VENTILATION_MODE', _t(mode).isEmpty ? 'Le mode du règlement est obligatoire.' : 'Le mode « ${_t(mode)} » n’est pas dans la liste en vigueur.',
        'Choisir le mode (virement, chèque de l’assureur…) dans la liste réglée aux Paramètres.');
  }
  if (fraisBancaires > 0 && compteFrais.trim().isEmpty) {
    return _non('VENTILATION_COMPTE_FRAIS', 'Le compte des frais bancaires n’est pas réglé : les frais ne peuvent pas être écrits.', 'Régler « Compte des frais bancaires » aux Paramètres (à valider par le comptable).');
  }
  final parId = {for (final m in meres) '${m['id']}': m};
  final vus = <String>{};
  final retenues = <AssFiche>[];
  for (final p in parts) {
    if (!(_n(p['montant']) > 0)) continue;
    final id = _t(p['mereId']);
    final m = parId[id];
    if (m == null || m['statut'] == 'archive') return _non('VENTILATION_FACTURE_INCONNUE', 'La facture à la compagnie « $id » n’existe pas ou est archivée.', 'Ne ventiler que sur des factures du registre.');
    if (_t(m['compagnieCode']) != compagnieCode) {
      return _non('VENTILATION_AUTRE_COMPAGNIE', 'La facture ${m['numero']} est adressée à ${m['compagnie'] ?? m['compagnieCode']} : un règlement ne se ventile que sur les factures de la compagnie qui paie.', 'Retirer cette facture de la ventilation.');
    }
    if (!vus.add(id)) return _non('VENTILATION_EN_DOUBLE', 'La facture ${m['numero']} est ventilée deux fois.', 'Ne garder qu’une part par facture.');
    retenues.add({...p, 'mereId': id});
  }
  final compteBanque =cpaCompteTresorerieDuMode(comptesParMode ?? cpaComptesTresorerieEnVigueur(), entree.code);
  final out = <AssFiche>[];
  final patches = <String, AssFiche>{};
  final lignesParts = <AssFiche>[];
  var tresorerieParts = 0.0, totalImpute = 0.0;
  for (final p in retenues) {
    final m = parId[p['mereId']]!;
    final aib = _t(p['aibTaux']);
    final res = assReglerBordereau(m,
        date: jour,
        montant: _n(p['montant']),
        mode: entree.code,
        reference: reference.trim(),
        modes: liste,
        ecritures: [...ecritures, ...out],
        utilisateur: utilisateur,
        horodatage: horodatage,
        aibTaux: aib.isEmpty ? null : aib,
        aibSens: _t(p['aibSens']).isEmpty ? assAibRetenuParCompagnie : _t(p['aibSens']),
        compteAibSubi: compteAibSubi,
        compteAibCollecte: compteAibCollecte,
        depotObligatoire: depotObligatoire,
        comptesParMode: comptesParMode);
    if (!res.ok) return ResultatVentilation.refus(RefusFactureCompagnie(res.refus!.code, 'Facture ${m['numero']} : ${res.refus!.motif}', res.refus!.geste));
    final r = res.reglement!;
    final tres = r.ecritures.where((e) => e['tresorerie'] == true).fold(0.0, (n, e) => n + _n(e['debit']));
    tresorerieParts += tres;
    totalImpute += _n(p['montant']);
    out.addAll([for (final e in r.ecritures) {...e, 'bordereauReference': reference.trim()}]);
    patches['${m['id']}'] = r.patch;
    lignesParts.add({
      'mereId': m['id'],
      'mereNumero': m['numero'],
      'montant': _n(p['montant']),
      'tresorerie': tres,
      if (r.reglement['aibRetenu'] != null) 'aibRetenu': r.reglement['aibRetenu'],
      if (r.reglement['aibAjoute'] != null) 'aibAjoute': r.reglement['aibAjoute'],
      if (r.reglement['aibTaux'] != null) 'aibTaux': r.reglement['aibTaux'],
      'reglementId': r.reglement['id'],
    });
  }
  final verse = montantRecu.toDouble() + fraisBancaires.toDouble();
  final reste = verse - tresorerieParts;
  if (reste < -0.001) {
    return _non('VENTILATION_DEPASSE_RECU',
        'Ventilation refusée : les parts imputées représentent ${money(tresorerieParts)} en banque (AIB déduite ou ajoutée), plus que les ${money(verse)} versés par la compagnie (${money(montantRecu)} reçus + ${money(fraisBancaires)} de frais).',
        'Réduire les parts, ou corriger le montant reçu ou les frais.');
  }
  if (reste > 0.001 && compteAttente.trim().isEmpty) {
    return _non('VENTILATION_COMPTE_ATTENTE', 'Le compte d’attente n’est pas réglé : le reste à ventiler (${money(reste)}) ne peut pas être écrit.', 'Régler « Compte d’attente d’un règlement d’assureur » aux Paramètres (à valider par le comptable), ou ventiler tout le montant.');
  }
  AssFiche base(String libelle, String origine) => {
        'numero': numeroSuivant('assurances.reglements', date: jour, existants: [...ecritures, ...out]),
        'date': jour,
        'journal': 'BQ',
        'journalLibelle': 'Journal de banque',
        'libelle': libelle,
        'origine': origine,
        'bordereauReference': reference.trim(),
        'modeReglement': entree.code,
        'statut': 'brouillon',
      };
  final nom = compagnieNom.isEmpty ? compagnieCode : compagnieNom;
  if (fraisBancaires > 0) {
    final b = base('Frais bancaires retenus sur le règlement de $nom (réf. ${reference.trim()})', assOrigineFraisBancaires);
    final l = <AssFiche>[
      {...b, 'compte': compteFrais.trim(), 'compteLibelle': 'Frais bancaires', 'debit': fraisBancaires.toDouble(), 'credit': 0},
      {...b, 'compte': compteBanque, 'compteLibelle': 'Trésorerie — ${entree.libelle}', 'tresorerie': true, 'debit': 0, 'credit': fraisBancaires.toDouble()},
    ];
    if (!_equilibre(l)) return _non('ECRITURE_DESEQUILIBREE', 'L’écriture des frais ne s’équilibre pas : rien n’est écrit.', 'Signaler l’anomalie.');
    out.addAll(l);
  }
  if (reste > 0.001) {
    final b = base('Règlement de $nom (réf. ${reference.trim()}) : reste à ventiler', assOrigineResteAVentiler);
    final l = <AssFiche>[
      {...b, 'compte': compteBanque, 'compteLibelle': 'Trésorerie — ${entree.libelle}', 'tresorerie': true, 'debit': reste, 'credit': 0},
      {...b, 'compte': compteAttente.trim(), 'compteLibelle': 'Compte d’attente — règlement d’assureur à ventiler', 'attenteReglementAssureur': true, 'debit': 0, 'credit': reste},
    ];
    out.addAll(l);
  }
  if (!_equilibre(out)) return _non('ECRITURE_DESEQUILIBREE', 'Les écritures du règlement ne s’équilibrent pas : rien n’est écrit.', 'Signaler l’anomalie.');
  return ResultatVentilation.ok(
      bordereau: {
        'compagnieCode': compagnieCode,
        'compagnie': nom,
        'date': jour,
        'mode': entree.code,
        'modeLibelle': entree.libelle,
        'reference': reference.trim(),
        'montantRecu': montantRecu.toDouble(),
        'fraisBancaires': fraisBancaires.toDouble(),
        'montantVerse': verse,
        'parts': lignesParts,
        'totalImpute': totalImpute,
        'tresorerieParts': tresorerieParts,
        'resteInitial': reste > 0.001 ? reste : 0.0,
        'ventilations': <AssFiche>[],
        if (fraisBancaires > 0) 'compteFrais': compteFrais.trim(),
        if (reste > 0.001) 'compteAttente': compteAttente.trim(),
        'saisiPar': utilisateur,
        'horodatage': horodatage,
        'statut': 'actif',
      },
      patches: patches,
      ecritures: out);
}

/// VENTILER LE RESTE d'un bordereau sur une facture de la même compagnie : la règle du règlement (`assReglerBordereau`) s'applique, sa ligne de trésorerie devenant le DÉBIT du compte
/// d'attente (l'argent est déjà en banque). Refus nommés : bordereau sans reste, montant au-delà du reste, autre compagnie, et tout refus de la règle du règlement.
ResultatVentilation assVentilerReste(
  AssFiche? bordereau,
  AssFiche? mere, {
  required num montant,
  required String date,
  List<AssFiche> ecritures = const [],
  Object? aibTaux,
  String aibSens = assAibRetenuParCompagnie,
  String? compteAibSubi,
  String? compteAibCollecte,
  String utilisateur = '',
  String horodatage = '',
}) {
  if (bordereau == null || bordereau['statut'] == 'archive') return _non('VENTILATION_BORDEREAU_INCONNU', 'Ce bordereau de règlement n’existe pas ou est archivé.', 'Choisir un bordereau du registre.');
  final reste = assResteAVentiler(bordereau);
  if (reste <= 0) return _non('VENTILATION_SANS_RESTE', 'Le bordereau ${bordereau['reference']} n’a plus rien à ventiler.', 'Rien à faire.');
  if (mere == null || mere['statut'] == 'archive') return _non('VENTILATION_FACTURE_INCONNUE', 'La facture à la compagnie n’existe pas ou est archivée.', 'Choisir une facture du registre.');
  if (_t(mere['compagnieCode']) != _t(bordereau['compagnieCode'])) {
    return _non('VENTILATION_AUTRE_COMPAGNIE', 'La facture ${mere['numero']} n’est pas adressée à ${bordereau['compagnie']} : le reste ne se ventile que sur ses factures.', 'Choisir une facture de la même compagnie.');
  }
  final compteAttente = _t(bordereau['compteAttente']);
  final res = assReglerBordereau(mere,
      date: _jour(date),
      montant: montant,
      mode: bordereau['mode'],
      modes: [EntreeReference('${bordereau['mode']}', '${bordereau['modeLibelle'] ?? bordereau['mode']}', '')],
      reference: '${bordereau['reference']}',
      ecritures: ecritures,
      aibTaux: aibTaux,
      aibSens: aibSens,
      compteAibSubi: compteAibSubi,
      compteAibCollecte: compteAibCollecte,
      comptesTresorerie: {'${bordereau['mode']}': compteAttente},
      utilisateur: utilisateur,
      horodatage: horodatage);
  if (!res.ok) return ResultatVentilation.refus(RefusFactureCompagnie(res.refus!.code, 'Facture ${mere['numero']} : ${res.refus!.motif}', res.refus!.geste));
  final r = res.reglement!;
  final lignes = [
    for (final e in r.ecritures)
      if (e['tresorerie'] == true)
        {
          for (final x in e.entries)
            if (x.key != 'tresorerie') x.key: x.value,
          'compteLibelle': 'Compte d’attente — règlement d’assureur à ventiler',
          'attenteReglementAssureur': true,
          'origine': assOrigineVentilationReste,
          'bordereauReference': bordereau['reference'],
        }
      else
        {...e, 'bordereauReference': bordereau['reference']}
  ];
  final consomme = lignes.where((e) => e['attenteReglementAssureur'] == true).fold(0.0, (n, e) => n + _n(e['debit']));
  if (consomme > reste + 0.001) {
    return _non('VENTILATION_RESTE_DEPASSE', 'Ventilation refusée : ${money(consomme)} dépasseraient le reste à ventiler du bordereau ${bordereau['reference']} (${money(reste)}).', 'Ventiler au plus ${money(reste)}.');
  }
  if (!_equilibre(lignes)) return _non('ECRITURE_DESEQUILIBREE', 'L’écriture de la ventilation ne s’équilibre pas : rien n’est écrit.', 'Signaler l’anomalie.');
  return ResultatVentilation.ok(
      bordereau: {
        'ventilations': [
          for (final v in (bordereau['ventilations'] as List? ?? const [])) v,
          {'mereId': mere['id'], 'mereNumero': mere['numero'], 'montant': consomme, 'part': montant.toDouble(), 'le': _jour(date), 'par': utilisateur, 'reglementId': r.reglement['id']},
        ],
      },
      patches: {'${mere['id']}': r.patch},
      ecritures: lignes);
}

// --- le recours accepté ----------------------------------------------------------------------------------------------------------------------

/// LE RECOURS ACCEPTÉ par l'assureur (décision du 07/12/2026, point 6) : la créance reclassée en litige (416100) revient au compte de la compagnie (411120) dès l'acceptation, pièce
/// à l'appui ([reference] : courrier ou accord de l'assureur, obligatoire). Rend le patch de la facture (la ligne porte `recoursAccepteLe`) et l'écriture, ou un refus nommé : geste
/// réservé, ligne qui n'est pas en recours, recours jamais reclassé en litige, déjà revenu.
ResultatIssue assRecoursAccepte(AssFiche? mere, Object? cle,
    {required String role, DroitsGestes? gestes, required String date, required String auteur, required String reference, Iterable<AssFiche> ecritures = const []}) {
  if (role.isEmpty || !(gestes ?? gestesOrigine()).peut(role, gesteCorrigerFactureTiers)) {
    return const ResultatIssue.refus(RefusFactureCompagnie('RECOURS_RESERVE', 'Constater l’acceptation d’un recours est un geste réservé (« Corriger une facture à un tiers payeur (avoir, lettrage) ») que votre rôle ne détient pas.',
        'Demander au comptable ou à la Direction.'));
  }
  if (mere == null || mere['statut'] == 'archive') return const ResultatIssue.refus(RefusFactureCompagnie('MERE_INTROUVABLE', 'Cette facture à la compagnie n’existe pas ou est archivée.', 'Choisir une facture du registre.'));
  final r = assRejetDe(mere, cle);
  if (r == null || _t(r['issue']) != assIssueRecours) {
    return ResultatIssue.refus(RefusFactureCompagnie('RECOURS_ABSENT', 'La ligne « $cle » de ${mere['numero']} n’est pas en recours.', 'Prendre d’abord l’issue « Recours ».'));
  }
  if (reference.trim().isEmpty) return const ResultatIssue.refus(RefusFactureCompagnie('RECOURS_ACCORD_SANS_PIECE', 'La référence de l’acceptation par l’assureur (courrier, accord) est obligatoire.', 'Saisir la référence de la pièce.'));
  bool lit(AssFiche e) => e['statut'] != 'archive' && e['litigeMereId'] == mere['id'] && '${e['litigeCle']}' == '$cle';
  final reclasse = ecritures.where((e) => lit(e) && e['origine'] == assOrigineReclassementLitige && _n(e['debit']) > 0).firstOrNull;
  if (reclasse == null) {
    return ResultatIssue.refus(RefusFactureCompagnie('RECOURS_NON_RECLASSE', 'Le recours de la ligne « $cle » n’a pas été reclassé en créance litigieuse : il n’y a rien à faire revenir.', 'Rien à écrire : la créance est restée au compte de la compagnie.'));
  }
  if (ecritures.any((e) => lit(e) && (e['origine'] == assOrigineRetourLitige || e['origine'] == assOrigineRecoursAccepte))) {
    return ResultatIssue.refus(RefusFactureCompagnie('RECOURS_DEJA_REVENU', 'La créance de la ligne « $cle » est déjà revenue au compte de la compagnie.', 'Rien à faire.'));
  }
  final referentiel = CpaComptesSyscohada.enVigueur();
  final jour = _jour(date);
  final montant = _n(reclasse['debit']);
  final b = <String, Object?>{
    'numero': numeroSuivant('assurances.recouvrement', date: jour, existants: ecritures),
    'date': jour,
    'journal': 'OD',
    'journalLibelle': 'Opérations diverses',
    'pieceId': mere['id'],
    'pieceNumero': mere['numero'],
    'statut': 'brouillon',
    'libelle': 'Recours accepté par ${mere['compagnie'] ?? mere['compagnieCode']} (${reference.trim()}) : retour de la créance litigieuse ($cle)',
    // La même marque que le retour automatique : le premier règlement du bordereau qui reprend la ligne ne la fera pas revenir une seconde fois.
    'origine': assOrigineRetourLitige,
    'recoursAccepte': true,
    'litigeMereId': mere['id'],
    'litigeCle': cle,
  };
  final lignes = <AssFiche>[
    {...b, 'compte': referentiel.creanceCompagnie, 'compteLibelle': 'Clients compagnie d’assurance', 'creanceAssureur': true, 'debit': montant, 'credit': 0},
    {...b, 'compte': _t(reclasse['compte']), 'compteLibelle': 'Créances litigieuses', 'debit': 0, 'credit': montant},
  ];
  if (!_equilibre(lignes)) return const ResultatIssue.refus(RefusFactureCompagnie('ECRITURE_DESEQUILIBREE', 'L’écriture ne s’équilibre pas : rien n’est écrit.', 'Signaler l’anomalie.'));
  final lettrage = (mere['lettrage'] as Map).cast<String, Object?>();
  return ResultatIssue.ok({
    'lettrage': {
      ...lettrage,
      'lignes': [
        for (final x in assRejetsDe(mere)) '${x['cle']}' == '$cle' ? {...x, 'recoursAccepteLe': jour, 'recoursAcceptePar': auteur, 'recoursAccepteReference': reference.trim()} : x
      ],
    },
  }, ecritures: lignes);
}

// --- les rejets dossier par dossier ----------------------------------------------------------------------------------------------------------

/// L'état d'un rejet : `litige` (issue à décider), `recours` (à re-soumettre), `resoumis` (repris par une facture suivante), `accepte` (recours accepté), `patient`, `perte`.
const Map<String, String> assEtatsRejet = {
  'litige': 'En litige — issue à décider',
  'recours': 'En recours — à re-soumettre',
  'resoumis': 'Re-soumis sur une facture suivante',
  'accepte': 'Recours accepté par l’assureur',
  assIssuePatient: 'Reporté sur le patient (créance 411110)',
  assIssuePerte: 'Perte sur créance',
};

/// TOUS LES REJETS, dossier par dossier, des factures à la compagnie validées et non archivées : la ligne rejetée, sa facture, son motif, son issue et son état.
List<AssFiche> assRejetsATraiter(Iterable<AssFiche> meres) {
  final toutes = [for (final m in meres) if (m['statut'] != 'archive') m];
  final aResoumettre = {for (final e in assCreancesAResoumettre(toutes)) '${e['origineMereId']}|${e['origineCle']}'};
  final l = <AssFiche>[];
  for (final m in toutes) {
    if (assEstBrouillonMere(m)) continue;
    for (final r in assRejetsDe(m)) {
      if (!(_n(r['rejete']) > 0)) continue;
      final issue = _t(r['issue']);
      final etat = switch (issue) {
        '' => 'litige',
        assIssueRecours => _t(r['recoursAccepteLe']).isNotEmpty ? 'accepte' : (aResoumettre.contains('${m['id']}|${r['cle']}') ? 'recours' : 'resoumis'),
        _ => issue,
      };
      l.add({
        ...r,
        'id': '${m['id']}|${r['cle']}',
        'mereId': m['id'],
        'mereNumero': m['numero'],
        'compagnieCode': m['compagnieCode'],
        'compagnie': m['compagnie'],
        'etat': etat,
        'etatLibelle': assEtatsRejet[etat],
      });
    }
  }
  l.sort((a, b) => '${a['mereNumero']}${a['cle']}'.compareTo('${b['mereNumero']}${b['cle']}'));
  return l;
}
