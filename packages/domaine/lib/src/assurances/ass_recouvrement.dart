/// LE RECOUVREMENT DES CRÉANCES D'ASSURANCE (Direction, 06/12/2026) : après la facture à la compagnie (le bordereau du mois, `ass_facture_compagnie.dart`), le DÉPÔT, le RÈGLEMENT GLOBAL reçu de
/// l'assureur, le LETTRAGE ligne par ligne (accordé / rejeté) et les TROIS ISSUES d'un montant rejeté.
///
/// 1. Le bordereau se lit par PATIENT et par PASSAGE (`assPassagesMere`) : c'est sur ces lignes que la compagnie accorde ou rejette. Les créances re-soumises d'un bordereau antérieur s'y
///    ajoutent (`reprises`).
/// 2. Le RÈGLEMENT est global (date, mode, référence, montant encaissé), avec ou sans retenue d'AIB (`assReglerMere`, inchangé, que `assReglerBordereau` complète du mode et du lettrage).
/// 3. Le LETTRAGE : chaque ligne est accordée à 100 % par défaut ; seules les lignes contestées se saisissent (montant accordé, montant rejeté, MOTIF obligatoire pris dans la liste normalisée
///    `listes.m9.motifsRejet`). Contrôle : total accordé + total rejeté = montant du bordereau.
/// 4. Un montant rejeté a TROIS issues : (A) le RECOURS, qui met la ligne dans la file « Créances à re-soumettre » (elle entre dans le bordereau suivant, avec sa pièce justificative) ;
///    (B) le REPORT SUR LE PATIENT, par une facture complémentaire de régularisation à son nom (il devient débiteur tant qu'elle n'est pas réglée) ; (C) la PERTE SUR CRÉANCE irrécouvrable,
///    qui solde le bordereau par une écriture (ce n'est PAS une remise : la Direction n'en accorde aucune).
///
/// Le lettrage vit À PART, sur la facture à la compagnie : AUCUNE facture patient d'origine n'est modifiée. Fonctions PURES : elles rendent ce qu'il faut écrire, ou un refus nommé.
library;

import '../caisse/emission.dart' show prefixeSerieFacture, rangSerieFactures, serieFacture;
import '../caisse/encaissement.dart' show compteClientsAssurance;
import '../comptabilite/cpa_v2.dart' show cpaCompteTresorerieDuMode;
import '../comptabilite/cpa_syscohada.dart' show CpaComptesSyscohada, cpaComptesTresorerieEnVigueur, cpaComptePerteCreanceGraine;
import '../droits/gestes_reserves.dart';
import '../format/format_fr.dart';
import '../numerotation/numerotation.dart';
import '../parametres/listes_reference.dart';
import 'ass_facture_compagnie.dart';
import 'ass_regles.dart';

export 'ass_suivi.dart';

/// La liste normalisée des motifs de rejet (réglage daté, entrées « code=Libellé »).
const String assCleMotifsRejet = 'listes.m9.motifsRejet';

/// La liste des modes de règlement d'une compagnie (réglage daté, entrées « code=Libellé »).
const String assCleModesReglement = 'listes.m9.modesReglementAssureur';

/// Les motifs de rejet en vigueur aujourd'hui.
List<EntreeReference> get assMotifsRejet => ListesReference.entrees(assCleMotifsRejet);

/// Les modes de règlement d'une compagnie en vigueur aujourd'hui.
List<EntreeReference> get assModesReglementAssureur => ListesReference.entrees(assCleModesReglement);

/// Les trois issues d'un montant rejeté.
const String assIssueRecours = 'recours';
const String assIssuePatient = 'patient';
const String assIssuePerte = 'perte';

/// Le libellé d'une issue (vide : aucune issue encore prise, la ligne est en litige).
String assLibelleIssue(Object? issue) => switch ('${issue ?? ''}') {
      assIssueRecours => 'Recours — à re-soumettre',
      assIssuePatient => 'Reporté sur le patient',
      assIssuePerte => 'Perte sur créance',
      _ => 'En litige — issue à décider',
    };

/// Le compte de charge d'une perte sur créance irrécouvrable (« Pertes sur créances clients ») : la GRAINE du référentiel SYSCOHADA (07/12/2026) ; le compte en vigueur se lit
/// au paramètre `comptabilite.comptePerteCreance` ([CpaComptesSyscohada.perteCreance]).
const String comptePerteSurCreance = cpaComptePerteCreanceGraine;

/// RÉFÉRENTIEL SYSCOHADA (Direction, 07/12/2026, à valider par le comptable) : le compte où la créance de la compagnie sur la facture patient [factureId] a été CONSTATÉE (la ligne
/// marquée `creanceAssureur`, ou une ligne de l'ancien compte de la part assurée), sinon [defaut]. Une issue solde la créance là où elle est, sans réécrire l'écriture d'origine.
String _compteCreanceConstatee(Object? factureId, Iterable<AssFiche> ecritures, String defaut) {
  if (factureId == null || _t(factureId).isEmpty) return defaut;
  for (final e in ecritures) {
    if (e['statut'] == 'archive' || e['pieceId'] != factureId || !(_n(e['debit']) > 0)) continue;
    if (e['creanceAssureur'] == true || e['compte'] == compteClientsAssurance) return _t(e['compte']);
  }
  return defaut;
}

/// La ligne qui CRÉDITE la créance de la compagnie [compte] : marquée `creanceAssureur` quand c'est le compte de la compagnie (une créance ancienne au compte des patients reste
/// sans marque : elle entre dans l'état de concordance).
AssFiche _ligneCreditCompagnie(AssFiche base, String compte, double montant, CpaComptesSyscohada c) => {
      ...base,
      'compte': compte,
      'compteLibelle': 'Clients compagnie d’assurance',
      if (compte == c.creanceCompagnie) 'creanceAssureur': true,
      'debit': 0,
      'credit': montant,
    };

/// Les statuts de recouvrement d'une facture à la compagnie : (code, libellé), dans l'ordre du circuit.
const List<(String, String)> assStatutsRecouvrement = [
  ('brouillon', 'Brouillon'),
  ('generee', 'Générée'),
  ('deposee', 'Envoyée / déposée'),
  ('partielle', 'Partiellement réglée'),
  ('litige', 'En litige'),
  ('soldee', 'Soldée'),
];

/// Le libellé d'un statut de recouvrement.
String assLibelleStatutRecouvrement(Object? code) {
  for (final s in assStatutsRecouvrement) {
    if (s.$1 == '$code') return s.$2;
  }
  return '${code ?? ''}';
}

double _n(Object? v) => v is num ? v.toDouble() : (double.tryParse('${v ?? ''}'.trim().replaceAll(',', '.')) ?? 0);
String _t(Object? v) => '${v ?? ''}'.trim();
String _jour(Object? v) {
  final s = _t(v);
  return s.length >= 10 ? s.substring(0, 10) : s;
}

bool _archive(AssFiche m) => m['statut'] == 'archive';

VerdictFactureCompagnie _non(String code, String motif, String geste) => VerdictFactureCompagnie.refus(RefusFactureCompagnie(code, motif, geste));

// --- les lignes du bordereau et leur lettrage --------------------------------------------------------------------------------------------------

/// LES LIGNES d'une facture à la compagnie, celles du lettrage : ses passages (une par facture patient), puis ses créances re-soumises. Chaque ligne porte sa `cle` et son `net` (le net à payer
/// par l'assurance).
List<AssFiche> assLignesBordereau(AssFiche mere, Iterable<AssFiche> factures) => [
      for (final p in assPassagesDeLaMere(mere, factures)) {...p, 'genre': 'passage'},
      for (final r in assReprisesDeLaMere(mere)) {...r, 'genre': 'reprise'},
    ];

/// Les lignes CONTESTÉES d'une facture à la compagnie (celles que le lettrage a saisies) : toute autre ligne est accordée à 100 %.
List<AssFiche> assRejetsDe(AssFiche mere) {
  final l = mere['lettrage'];
  final lignes = l is Map ? l['lignes'] : null;
  return lignes is List ? [for (final x in lignes) (x as Map).cast<String, Object?>()] : <AssFiche>[];
}

/// La ligne contestée de clé [cle], ou `null` (ligne accordée à 100 %).
AssFiche? assRejetDe(AssFiche mere, Object? cle) {
  for (final r in assRejetsDe(mere)) {
    if ('${r['cle']}' == '$cle') return r;
  }
  return null;
}

/// La facture à la compagnie a-t-elle été lettrée (même sans aucun rejet) ?
bool assEstLettree(AssFiche mere) => mere['lettrage'] is Map;

/// Le total REJETÉ par la compagnie.
double assTotalRejete(AssFiche mere) => assRejetsDe(mere).fold(0.0, (n, r) => n + _n(r['rejete']));

/// Le total ACCORDÉ : le montant du bordereau moins les rejets (sans lettrage : tout le bordereau).
double assTotalAccorde(AssFiche mere) => _n(mere['montantReclame']) - assTotalRejete(mere);

/// Le total des rejets d'une issue donnée ('' : ceux dont l'issue n'est pas encore décidée).
double assRejetsParIssue(AssFiche mere, String issue) => assRejetsDe(mere).fold(0.0, (n, r) => n + (_t(r['issue']) == issue ? _n(r['rejete']) : 0));

/// Ce que la compagnie doit encore VERSER sur cette facture : l'accordé moins les règlements reçus, jamais négatif. Un brouillon ne se recouvre pas.
double assResteARecouvrer(AssFiche mere) {
  if (assEstBrouillonMere(mere)) return 0;
  final r = assTotalAccorde(mere) - assTotalRegle(mere);
  return r > 0.001 ? r : 0.0;
}

/// Ce qui reste OUVERT sur la facture : le reste à recouvrer plus les rejets dont l'issue n'est pas décidée. À zéro, la pièce est soldée.
double assResteOuvert(AssFiche mere) => assResteARecouvrer(mere) + assRejetsParIssue(mere, '');

/// Le lettrage ligne par ligne, prêt à afficher : chaque ligne du bordereau avec son accordé, son rejeté, son motif et son issue.
List<AssFiche> assLettrageLignes(AssFiche mere, Iterable<AssFiche> factures) => [
      for (final l in assLignesBordereau(mere, factures))
        () {
          final r = assRejetDe(mere, l['cle']);
          return <String, Object?>{
            ...l,
            'accorde': r == null ? _n(l['net']) : _n(r['accorde']),
            'rejete': r == null ? 0.0 : _n(r['rejete']),
            'motifCode': r?['motifCode'] ?? '',
            'motifLibelle': r?['motifLibelle'] ?? '',
            'issue': r?['issue'] ?? '',
            if (r != null) ...{
              for (final k in const ['note', 'pieceJointe', 'pieceJointeId', 'factureRegularisation', 'numeroEcriture', 'issueLe', 'issuePar'])
                if (r[k] != null) k: r[k]
            },
          };
        }(),
    ];

String _ref(Object? mereId, Object? cle) => '$mereId|$cle';

/// Les créances re-soumises déjà REPRISES par une facture à la compagnie non archivée : « id de la facture d'origine|clé de la ligne » → la facture qui la reprend.
Map<String, AssFiche> _reprisesPar(Iterable<AssFiche> meres, {Object? saufId, bool valideesSeulement = false}) {
  final r = <String, AssFiche>{};
  for (final m in meres) {
    if (_archive(m) || (saufId != null && m['id'] == saufId)) continue;
    if (valideesSeulement && assEstBrouillonMere(m)) continue;
    for (final x in assReprisesDeLaMere(m)) {
      r[_ref(x['origineMereId'], x['origineCle'])] = m;
    }
  }
  return r;
}

/// LA FILE « CRÉANCES À RE-SOUMETTRE » : les lignes rejetées parties en RECOURS qu'aucune facture à la compagnie (brouillon ou validée, sauf [saufId]) ne reprend encore. [compagnieCode] vide :
/// toutes les compagnies. Chaque entrée est la ligne d'origine, son montant rejeté, son motif et sa pièce justificative.
List<AssFiche> assCreancesAResoumettre(Iterable<AssFiche> meres, {String compagnieCode = '', Object? saufId}) {
  final reprises = _reprisesPar(meres, saufId: saufId);
  final file = <AssFiche>[];
  for (final m in meres) {
    if (_archive(m) || assEstBrouillonMere(m)) continue;
    if (compagnieCode.isNotEmpty && '${m['compagnieCode']}' != compagnieCode) continue;
    for (final r in assRejetsDe(m)) {
      if (_t(r['issue']) != assIssueRecours || reprises.containsKey(_ref(m['id'], r['cle']))) continue;
      file.add({
        ...r,
        'origineMereId': m['id'],
        'origineNumero': m['numero'],
        'origineCle': r['cle'],
        'compagnieCode': m['compagnieCode'],
        'compagnie': m['compagnie'],
        'montant': _n(r['rejete']),
      });
    }
  }
  file.sort((a, b) => '${a['origineNumero']}${a['origineCle']}'.compareTo('${b['origineNumero']}${b['origineCle']}'));
  return file;
}

/// Les créances re-soumises à PORTER sur le brouillon d'une compagnie : la file du moment, mise en lignes de bordereau (clé `R:<facture d'origine>:<ligne d'origine>`, net = le montant rejeté).
List<AssFiche> assReprisesPour(String compagnieCode, Iterable<AssFiche> meres, {Object? saufId}) => [
      for (final e in assCreancesAResoumettre(meres, compagnieCode: compagnieCode, saufId: saufId))
        {
          for (final k in const ['factureNumero', 'factureId', 'date', 'patientId', 'patientNom', 'patientCode', 'souscripteur', 'numeroPolice', 'bonPriseEnCharge', 'service', 'encaissePar', 'montantTotal', 'partPatient'])
            if (e[k] != null) k: e[k],
          'cle': 'R:${e['origineNumero']}:${e['origineCle']}',
          'origineMereId': e['origineMereId'],
          'origineNumero': e['origineNumero'],
          'origineCle': e['origineCle'],
          'motifCode': e['motifCode'],
          'motifLibelle': e['motifLibelle'],
          'pieceJointe': e['pieceJointe'],
          if (e['pieceJointeId'] != null) 'pieceJointeId': e['pieceJointeId'],
          'net': _n(e['montant']),
        }
    ];

/// Le montant en RECOURS d'une facture qui n'est pas encore repris par une facture VALIDÉE (il est toujours en litige ; repris et validé, il est réclamé par le nouveau bordereau).
double assRecoursEnAttente(AssFiche mere, Iterable<AssFiche> meres) {
  final reprises = _reprisesPar(meres, valideesSeulement: true);
  return assRejetsDe(mere).fold(0.0, (n, r) => n + (_t(r['issue']) == assIssueRecours && !reprises.containsKey(_ref(mere['id'], r['cle'])) ? _n(r['rejete']) : 0));
}

/// LE STATUT DE RECOUVREMENT d'une facture à la compagnie : brouillon → générée (validée) → envoyée / déposée → partiellement réglée → soldée, ou en litige tant qu'un rejet attend son issue
/// ou qu'un recours n'est pas re-soumis par un bordereau validé. [meres] : toutes les factures à la compagnie (pour savoir si un recours a été repris).
String assStatutRecouvrement(AssFiche mere, {Iterable<AssFiche> meres = const []}) {
  if (assEstBrouillonMere(mere)) return 'brouillon';
  if (assRejetsParIssue(mere, '') > 0 || assRecoursEnAttente(mere, meres) > 0) return 'litige';
  if (assResteARecouvrer(mere) <= 0) return 'soldee';
  if (assTotalRegle(mere) > 0 || assTotalRejete(mere) > 0) return 'partielle';
  if (_t(mere['deposeeLe']).isNotEmpty) return 'deposee';
  return 'generee';
}

/// L'état stocké et le reliquat d'une facture, recalculés après un règlement, un lettrage ou une issue (`reglee` quand plus rien n'est ouvert).
AssFiche _soldes(AssFiche mere) {
  final ouvert = assResteOuvert(mere);
  return {'reliquat': ouvert, 'etat': ouvert <= 0 ? 'reglee' : assEtatMereTransmise};
}

RefusFactureCompagnie? _refusPiece(AssFiche? mere, String quoi) {
  if (mere == null || _archive(mere)) {
    return const RefusFactureCompagnie('MERE_INTROUVABLE', 'Cette facture à la compagnie n’existe pas ou est archivée.', 'Choisir une facture du registre.');
  }
  if (assEstBrouillonMere(mere)) {
    return RefusFactureCompagnie('MERE_BROUILLON', 'Un brouillon ne se $quoi pas : la facture doit d’abord être validée (numéro, date d’émission).', 'Valider le brouillon.');
  }
  return null;
}

// --- le dépôt --------------------------------------------------------------------------------------------------------------------------------

/// MARQUER la facture ENVOYÉE / DÉPOSÉE auprès de la compagnie : la date du dépôt (elle sert au délai de paiement) et, au choix, la référence de l'accusé ou du bordereau d'envoi.
/// Refus nommés : pièce introuvable, brouillon, déjà déposée, date absente, date antérieure à l'émission.
VerdictFactureCompagnie assDeposerBordereau(AssFiche? mere, {required String date, required String auteur, String reference = ''}) {
  final p = _refusPiece(mere, 'dépose');
  if (p != null) return VerdictFactureCompagnie.refus(p);
  // Un dépôt déjà daté mais sans accusé se COMPLÈTE de sa référence (elle devient nécessaire quand le dépôt est exigé avant règlement) ; la date, elle, ne se réécrit pas.
  if (_t(mere!['deposeeLe']).isNotEmpty && _t(mere['depotReference']).isEmpty && reference.trim().isNotEmpty) {
    return VerdictFactureCompagnie.ok({'depotReference': reference.trim()});
  }
  if (_t(mere['deposeeLe']).isNotEmpty) {
    return _non('DEPOT_DEJA_FAIT', 'La facture ${mere['numero']} est déjà marquée déposée le ${dateFR(assDate(mere['deposeeLe']))}.', 'Rien à faire : le dépôt ne se saisit qu’une fois.');
  }
  final jour = _jour(date);
  if (!assDateValide(jour)) {
    return _non('DEPOT_DATE_OBLIGATOIRE', 'La date du dépôt auprès de la compagnie est obligatoire.', 'Saisir la date du dépôt.');
  }
  final emission = _jour(mere['dateEmission']);
  if (emission.isNotEmpty && jour.compareTo(emission) < 0) {
    return _non('DEPOT_AVANT_EMISSION', 'Le dépôt (${dateFR(assDate(jour))}) ne peut pas précéder l’émission de la facture (${dateFR(assDate(emission))}).', 'Corriger la date du dépôt.');
  }
  return VerdictFactureCompagnie.ok({'deposeeLe': jour, 'deposeePar': auteur, if (reference.trim().isNotEmpty) 'depotReference': reference.trim()});
}

// --- le règlement global ---------------------------------------------------------------------------------------------------------------------

/// Ce que rend le règlement global d'une facture à la compagnie : le règlement à écrire, ou le refus nommé.
class ResultatReglementBordereau {
  const ResultatReglementBordereau.ok(ReglementMere this.reglement) : refus = null;
  const ResultatReglementBordereau.refus(RefusFactureCompagnie this.refus) : reglement = null;
  final ReglementMere? reglement;
  final RefusFactureCompagnie? refus;
  bool get ok => reglement != null;
}

/// LE RÈGLEMENT GLOBAL reçu de l'assureur : date, MODE (virement, chèque de l'assureur, Mobile Money… : la liste `listes.m9.modesReglementAssureur`), référence, montant encaissé, avec ou sans
/// retenue d'AIB. Le calcul et les écritures sont ceux de `assReglerMere` (inchangés) ; s'y ajoutent le mode, porté sur la ligne de règlement, et le LETTRAGE : la compagnie ne verse jamais plus
/// que ce qu'elle a accordé, et la facture est soldée quand plus rien n'est ouvert (accordé encaissé, rejets tous traités). [modes] : la liste en vigueur (celle du registre par défaut).
ResultatReglementBordereau assReglerBordereau(
  AssFiche mere, {
  required String date,
  required num montant,
  required Object? mode,
  required String reference,
  List<EntreeReference>? modes,
  List<AssFiche> ecritures = const [],
  String utilisateur = '',
  String horodatage = '',
  Object? aibTaux,
  String? compteAibSubi,
  bool depotObligatoire = false,
  Map<String, String> comptesTresorerie = const {},
  Object? comptesParMode,
  String aibSens = assAibRetenuParCompagnie,
  String? compteAibCollecte,
}) {
  // QUESTION EN ATTENTE (Direction) : le dépôt est-il obligatoire avant tout règlement ? Réglable ([depotObligatoire], faux tant que rien n'est tranché) : le refus existe, il n'est pas imposé.
  if (depotObligatoire && !assEstBrouillonMere(mere) && (_t(mere['deposeeLe']).isEmpty || _t(mere['depotReference']).isEmpty)) {
    return ResultatReglementBordereau.refus(RefusFactureCompagnie(
        'REGLEMENT_AVANT_DEPOT',
        _t(mere['deposeeLe']).isEmpty
            ? 'La facture ${mere['numero']} n’est pas marquée déposée auprès de la compagnie : le règlement ne s’enregistre qu’après le dépôt.'
            : 'Le dépôt de ${mere['numero']} ne porte pas la référence de l’accusé de réception : le règlement ne s’enregistre qu’après un dépôt complet (date et accusé).',
        'Marquer d’abord la facture envoyée / déposée (date du dépôt et référence de l’accusé), puis enregistrer le règlement.'));
  }
  final liste = modes ?? assModesReglementAssureur;
  final code = _t(mode);
  if (code.isEmpty) {
    return const ResultatReglementBordereau.refus(RefusFactureCompagnie('REGLEMENT_MODE_OBLIGATOIRE', 'Le mode du règlement reçu de la compagnie est obligatoire.', 'Choisir le mode (virement, chèque de l’assureur, Mobile Money…).'));
  }
  final entree = liste.where((e) => e.code == code).firstOrNull;
  if (entree == null) {
    return ResultatReglementBordereau.refus(RefusFactureCompagnie('REGLEMENT_MODE_INCONNU', 'Le mode de règlement « $code » n’est pas dans la liste en vigueur.', 'Choisir un mode de la liste, ou l’ajouter aux Paramètres (« Modes de règlement d’une compagnie d’assurance »).'));
  }
  final reste = assResteARecouvrer(mere);
  if (!assEstBrouillonMere(mere) && assTotalRejete(mere) > 0 && montant > reste + 0.001) {
    return ResultatReglementBordereau.refus(RefusFactureCompagnie(
        'REGLEMENT_DEPASSE_ACCORDE',
        'Règlement refusé : ${money(montant)} dépasseraient ce que la compagnie a accordé sur ${mere['numero']} (${money(assTotalAccorde(mere))} accordés, ${money(assTotalRegle(mere))} déjà réglés, ${money(reste)} à recevoir ; ${money(assTotalRejete(mere))} rejetés).',
        'Saisir au plus ${money(reste)}, ou corriger d’abord le lettrage.'));
  }
  // LE COMPTE DE TRÉSORERIE DU MODE (référentiel SYSCOHADA, 07/12/2026, à valider par le comptable) : la correspondance mode → compte en vigueur ([comptesParMode]) — chèque 513,
  // virement 521, Mobile Money 552, espèces 571 par défaut. [comptesTresorerie] (code du mode → compte), s'il nomme le mode, prime (réglage d'avant le référentiel).
  final compteMode = _t(comptesTresorerie[entree.code]).isNotEmpty ? _t(comptesTresorerie[entree.code]) : cpaCompteTresorerieDuMode(comptesParMode ?? cpaComptesTresorerieEnVigueur(), entree.code);
  final referentiel = CpaComptesSyscohada.enVigueur();
  final ReglementMere res;
  try {
    res = assReglerMere(mere,
        date: date,
        montant: montant,
        reference: reference,
        ecritures: ecritures,
        utilisateur: utilisateur,
        horodatage: horodatage,
        aibTaux: aibTaux,
        compteAibSubi: compteAibSubi,
        aibSens: aibSens,
        compteAibCollecte: compteAibCollecte,
        compteTresorerie: compteMode,
        compteCreance: referentiel.creanceCompagnie);
  } on RefusReglementMere catch (e) {
    return ResultatReglementBordereau.refus(RefusFactureCompagnie('REGLEMENT_REFUSE', e.motif, 'Corriger la saisie du règlement.'));
  }
  final reglement = <String, Object?>{...res.reglement, 'mode': entree.code, 'modeLibelle': entree.libelle};
  final tous = [
    for (final x in (res.patch['reglements'] as List)) (x as Map)['id'] == reglement['id'] ? reglement : x.cast<String, Object?>()
  ];
  final apres = <String, Object?>{...mere, ...res.patch, 'reglements': tous};
  final soldes = _soldes(apres);
  return ResultatReglementBordereau.ok(ReglementMere(
      patch: {...res.patch, 'reglements': tous, 'modeReglement': entree.code, ...soldes},
      reglement: reglement,
      ecritures: [
        for (final e in res.ecritures)
          {
            ...e,
            'modeReglement': entree.code,
            if (e['tresorerie'] == true) 'compteLibelle': 'Trésorerie — ${entree.libelle}',
          },
        ..._retoursDeLitige(mere, date, [...ecritures, ...res.ecritures], referentiel),
      ],
      solde: soldes['etat'] == 'reglee'));
}

/// L'origine des pièces qui reclassent un rejet en recours en créance LITIGIEUSE, et de celles qui l'en sortent.
const String assOrigineReclassementLitige = 'Recouvrement assurance : recours (reclassement en créance litigieuse)';
const String assOrigineRetourLitige = 'Recouvrement assurance : créance re-soumise (retour de la créance litigieuse)';

/// LE RETOUR DE LA CRÉANCE LITIGIEUSE (référentiel SYSCOHADA, 07/12/2026) : au premier règlement d'une facture à la compagnie qui REPREND une créance en recours, la créance sort
/// du compte litigieux et revient à la compagnie (débit créance compagnie, crédit créance litigieuse), une fois par ligne reprise, si le recours avait été reclassé.
List<AssFiche> _retoursDeLitige(AssFiche mere, String date, List<AssFiche> ecritures, CpaComptesSyscohada c) {
  final out = <AssFiche>[];
  final jour = _jour(date);
  for (final r in assReprisesDeLaMere(mere)) {
    final mid = r['origineMereId'], cle = r['origineCle'];
    final reclasse = ecritures.where((e) => e['statut'] != 'archive' && e['origine'] == assOrigineReclassementLitige && e['litigeMereId'] == mid && '${e['litigeCle']}' == '$cle' && _n(e['debit']) > 0).firstOrNull;
    if (reclasse == null) continue;
    final deja = ecritures.any((e) => e['statut'] != 'archive' && e['origine'] == assOrigineRetourLitige && e['litigeMereId'] == mid && '${e['litigeCle']}' == '$cle');
    if (deja) continue;
    final montant = _n(reclasse['debit']);
    final base = <String, Object?>{
      ..._baseEcriture(mere, jour, [...ecritures, ...out]),
      'libelle': 'Créance re-soumise par ${mere['numero']} : retour de la créance litigieuse ($cle)',
      'origine': assOrigineRetourLitige,
      'litigeMereId': mid,
      'litigeCle': cle,
    };
    final compte = _t(ecritures.where((e) => e['numero'] == reclasse['numero'] && _n(e['credit']) > 0).firstOrNull?['compte']);
    out
      ..add({...base, 'compte': compte.isEmpty ? c.creanceCompagnie : compte, 'compteLibelle': 'Clients compagnie d’assurance', if (compte.isEmpty || compte == c.creanceCompagnie) 'creanceAssureur': true, 'debit': montant, 'credit': 0})
      ..add({...base, 'compte': _t(reclasse['compte']), 'compteLibelle': 'Créances litigieuses', 'debit': 0, 'credit': montant});
  }
  return out;
}

// --- le lettrage -----------------------------------------------------------------------------------------------------------------------------

/// LE LETTRAGE ligne par ligne. Chaque ligne du bordereau est accordée à 100 % par défaut ; [contestations] porte SEULEMENT les lignes contestées : `{cle, accorde, rejete?, motifCode, note?}`
/// (le rejeté se déduit du net de la ligne ; saisi, il doit tomber juste). Une ligne déjà contestée qui n'y figure plus redevient accordée à 100 %, SAUF si son issue est prise : elle est alors
/// figée (une issue ne se défait pas ici). Le MOTIF est obligatoire dès qu'un franc est rejeté, et pris dans la liste normalisée [motifs] (celle du registre par défaut).
///
/// Contrôle : total accordé + total rejeté = montant du bordereau. Refus nommés (rien n'est écrit) : geste réservé, pièce introuvable ou brouillon, ligne inconnue ou saisie deux fois, montant
/// invalide, ligne qui ne tombe pas, motif absent ou inconnu, issue déjà prise, bordereau qui ne tombe pas, accordé inférieur à ce qui est déjà encaissé.
VerdictFactureCompagnie assLettrerBordereau(
  AssFiche? mere, {
  required Iterable<AssFiche> factures,
  required List<AssFiche> contestations,
  required String role,
  DroitsGestes? gestes,
  required String date,
  required String auteur,
  List<EntreeReference>? motifs,
}) {
  if (role.isEmpty || !(gestes ?? gestesOrigine()).peut(role, gesteCorrigerFactureTiers)) {
    return _non('LETTRAGE_RESERVE', 'Lettrer la facture à la compagnie est un geste réservé (« Corriger une facture à un tiers payeur (avoir, lettrage) ») que votre rôle ne détient pas.',
        'Demander au comptable ou à la Direction, ou faire accorder le geste au rôle dans « Rôles et permissions › Gestes réservés ».');
  }
  final p = _refusPiece(mere, 'lettre');
  if (p != null) return VerdictFactureCompagnie.refus(p);
  final lignes = {for (final l in assLignesBordereau(mere!, factures)) '${l['cle']}': l};
  final liste = motifs ?? assMotifsRejet;
  final anciens = {for (final r in assRejetsDe(mere)) '${r['cle']}': r};
  final vus = <String>{};
  final nouveaux = <AssFiche>[];
  for (final c in contestations) {
    final cle = '${c['cle']}';
    final l = lignes[cle];
    if (l == null) {
      return _non('LETTRAGE_LIGNE_INCONNUE', 'La ligne « $cle » n’est pas sur la facture ${mere['numero']}.', 'Choisir une ligne du bordereau.');
    }
    if (!vus.add(cle)) {
      return _non('LETTRAGE_LIGNE_EN_DOUBLE', 'La ligne « $cle » est contestée deux fois.', 'Ne garder qu’une contestation par ligne.');
    }
    final net = _n(l['net']);
    final accorde = _n(c['accorde']);
    if (_t(c['accorde']).isEmpty || accorde < 0 || accorde > net + 0.001) {
      return _non('LETTRAGE_MONTANT_INVALIDE', 'Le montant accordé de la ligne $cle (${_t(c['accorde']).isEmpty ? 'non saisi' : money(accorde)}) doit être compris entre 0 et le net de la ligne (${money(net)}).',
          'Saisir le montant que la compagnie accepte de payer sur cette ligne.');
    }
    final rejete = c['rejete'] == null || _t(c['rejete']).isEmpty ? net - accorde : _n(c['rejete']);
    if ((accorde + rejete - net).abs() > 0.001) {
      return _non('LETTRAGE_LIGNE_NE_TOMBE_PAS', 'Ligne $cle : accordé ${money(accorde)} + rejeté ${money(rejete)} ne font pas le net de la ligne (${money(net)}).', 'Corriger le montant accordé ou le montant rejeté.');
    }
    final ancien = anciens[cle];
    final fige = ancien != null && _t(ancien['issue']).isNotEmpty;
    final motifCode = _t(c['motifCode']);
    if (fige) {
      if ((_n(ancien['accorde']) - accorde).abs() > 0.001 || _t(ancien['motifCode']) != motifCode) {
        return _non('LETTRAGE_ISSUE_DEJA_PRISE', 'La ligne $cle a déjà son issue (${assLibelleIssue(ancien['issue'])}) : son lettrage ne se modifie plus.', 'Laisser cette ligne telle quelle.');
      }
      nouveaux.add(ancien);
      continue;
    }
    if (rejete <= 0.001) continue; // accordée à 100 % : ce n'est pas une contestation
    if (motifCode.isEmpty) {
      return _non('LETTRAGE_MOTIF_OBLIGATOIRE', 'Ligne $cle : ${money(rejete)} sont rejetés sans motif. Le motif de rejet est obligatoire.', 'Choisir le motif dans la liste normalisée.');
    }
    final motif = liste.where((e) => e.code == motifCode).firstOrNull;
    if (motif == null) {
      return _non('LETTRAGE_MOTIF_INCONNU', 'Le motif de rejet « $motifCode » n’est pas dans la liste normalisée en vigueur.', 'Choisir un motif de la liste, ou l’ajouter aux Paramètres (« Motifs de rejet d’une ligne par la compagnie »).');
    }
    // « Autre motif » (Direction, 08/12/2026) : la précision dit lequel ; sans elle, le rejet ne s'explique pas.
    if (motif.code == 'autre' && _t(c['note']).isEmpty) {
      return _non('LETTRAGE_PRECISION_OBLIGATOIRE', 'Ligne $cle : le motif « ${motif.libelle} » exige une précision.', 'Saisir la précision du motif de rejet.');
    }
    nouveaux.add({
      for (final k in const ['cle', 'genre', 'factureNumero', 'factureId', 'date', 'patientId', 'patientNom', 'patientCode', 'souscripteur', 'numeroPolice', 'bonPriseEnCharge', 'service', 'encaissePar', 'montantTotal', 'partPatient', 'origineMereId', 'origineNumero', 'origineCle'])
        if (l[k] != null) k: l[k],
      'net': net,
      'accorde': accorde,
      'rejete': rejete,
      'motifCode': motif.code,
      'motifLibelle': motif.libelle,
      if (_t(c['note']).isNotEmpty) 'note': _t(c['note']),
      'lettreLe': _jour(date),
      'lettrePar': auteur,
    });
  }
  // Une ligne figée (issue prise) que la saisie ne cite plus reste telle quelle.
  for (final a in anciens.values) {
    if (_t(a['issue']).isNotEmpty && !vus.contains('${a['cle']}')) nouveaux.add(a);
  }
  final totalRejete = nouveaux.fold(0.0, (n, r) => n + _n(r['rejete']));
  final rejetees = {for (final r in nouveaux) '${r['cle']}'};
  final totalAccorde = lignes.values.fold(0.0, (n, l) => n + (rejetees.contains('${l['cle']}') ? 0 : _n(l['net']))) + nouveaux.fold(0.0, (n, r) => n + _n(r['accorde']));
  final bordereau = _n(mere['montantReclame']);
  if ((totalAccorde + totalRejete - bordereau).abs() > 0.001) {
    return _non('LETTRAGE_NE_TOMBE_PAS', 'Lettrage refusé : total accordé ${money(totalAccorde)} + total rejeté ${money(totalRejete)} = ${money(totalAccorde + totalRejete)}, pour un bordereau de ${money(bordereau)}.',
        'Vérifier les lignes du bordereau : le total accordé plus le total rejeté doit faire le montant du bordereau.');
  }
  final regle = assTotalRegle(mere);
  if (totalAccorde + 0.001 < regle) {
    return _non('LETTRAGE_SOUS_LE_REGLE', 'Lettrage refusé : la compagnie a déjà versé ${money(regle)} sur ${mere['numero']}, le total accordé (${money(totalAccorde)}) ne peut pas être inférieur.',
        'Corriger les montants accordés : ils couvrent au moins ce qui est encaissé.');
  }
  nouveaux.sort((a, b) => '${a['cle']}'.compareTo('${b['cle']}'));
  final lettrage = <String, Object?>{'lignes': nouveaux, 'totalAccorde': totalAccorde, 'totalRejete': totalRejete, 'le': _jour(date), 'par': auteur};
  return VerdictFactureCompagnie.ok({'lettrage': lettrage, ..._soldes({...mere, 'lettrage': lettrage})});
}

// --- les trois issues d'un montant rejeté ----------------------------------------------------------------------------------------------------

/// Ce que rend une issue : le patch de la facture à la compagnie, la facture complémentaire à créer (report sur le patient) et les écritures à poser, ou le refus nommé.
class ResultatIssue {
  const ResultatIssue.ok(AssFiche this.patch, {this.facture, this.ecritures = const []}) : refus = null;
  const ResultatIssue.refus(RefusFactureCompagnie this.refus)
      : patch = null,
        facture = null,
        ecritures = const [];
  final AssFiche? patch;
  final AssFiche? facture;
  final List<AssFiche> ecritures;
  final RefusFactureCompagnie? refus;
  bool get ok => patch != null;
}

({AssFiche? rejet, RefusFactureCompagnie? refus}) _rejetATraiter(AssFiche? mere, Object? cle, String role, DroitsGestes? gestes) {
  if (role.isEmpty || !(gestes ?? gestesOrigine()).peut(role, gesteCorrigerFactureTiers)) {
    return (
      rejet: null,
      refus: const RefusFactureCompagnie('ISSUE_RESERVEE', 'Décider de l’issue d’un rejet est un geste réservé (« Corriger une facture à un tiers payeur (avoir, lettrage) ») que votre rôle ne détient pas.',
          'Demander au comptable ou à la Direction, ou faire accorder le geste au rôle dans « Rôles et permissions › Gestes réservés ».')
    );
  }
  final p = _refusPiece(mere, 'traite');
  if (p != null) return (rejet: null, refus: p);
  final r = assRejetDe(mere!, cle);
  if (r == null || !(_n(r['rejete']) > 0)) {
    return (rejet: null, refus: RefusFactureCompagnie('ISSUE_LIGNE_NON_REJETEE', 'La ligne « $cle » de ${mere['numero']} ne porte aucun montant rejeté.', 'Lettrer d’abord la facture (montant rejeté et motif).'));
  }
  if (_t(r['issue']).isNotEmpty) {
    return (rejet: null, refus: RefusFactureCompagnie('ISSUE_DEJA_PRISE', 'Le rejet de la ligne « $cle » a déjà son issue : ${assLibelleIssue(r['issue'])}.', 'Une issue ne se prend qu’une fois.'));
  }
  return (rejet: r, refus: null);
}

AssFiche _patchIssue(AssFiche mere, Object? cle, AssFiche ajout) {
  final avant = (mere['lettrage'] as Map).cast<String, Object?>();
  final lettrage = <String, Object?>{
    ...avant,
    'lignes': [for (final r in assRejetsDe(mere)) '${r['cle']}' == '$cle' ? {...r, ...ajout} : r],
  };
  return {'lettrage': lettrage, ..._soldes({...mere, 'lettrage': lettrage})};
}

String _designationLigne(AssFiche r) => '${_t(r['factureNumero']).isEmpty ? r['cle'] : r['factureNumero']}${_t(r['patientNom']).isEmpty ? '' : ' — ${r['patientNom']}'}';

AssFiche _baseEcriture(AssFiche mere, String date, Iterable<AssFiche> ecritures) => {
      'numero': numeroSuivant('assurances.recouvrement', date: date, existants: ecritures),
      'date': date,
      'journal': 'OD',
      'journalLibelle': 'Opérations diverses',
      'pieceId': mere['id'],
      'pieceNumero': mere['numero'],
      'statut': 'brouillon',
    };

bool _equilibre(List<AssFiche> l) => (l.fold(0.0, (n, x) => n + _n(x['debit'])) - l.fold(0.0, (n, x) => n + _n(x['credit']))).abs() < 0.001;

/// ISSUE A — LE RECOURS : la ligne rejetée passe dans la file « Créances à re-soumettre » et entrera dans le prochain bordereau de la compagnie, avec sa PIÈCE JUSTIFICATIVE ([pieceJointe] :
/// l'intitulé ou la référence de la pièce jointe au recours, obligatoire).
///
/// RÉFÉRENTIEL SYSCOHADA (Direction, 07/12/2026, à valider par le comptable) : la créance reste due par la compagnie mais devient LITIGIEUSE — reclassement débit 4161
/// (`comptabilite.compteCreanceLitigieuse`), crédit de la créance de la compagnie là où elle a été constatée ; elle en revient au premier règlement du bordereau qui la reprend.
/// [ecritures] : celles déjà au journal (numérotation de la pièce).
///
/// LA PIÈCE EST UN FICHIER (Direction, 06/12/2026) : [pieceJointeId] désigne la fiche du document numérisé (PDF, JPG, PNG) déposé par la numérisation du poste, [pieceJointe] en reste l'intitulé
/// lisible. [pieceNumerisee] : le fichier est-il réellement déposé sur cette fiche ? `false` refuse (`RECOURS_PIECE_NON_NUMERISEE`) ; `null` : l'appelant ne le sait pas (import, reprise d'un
/// recours d'avant le 06/12/2026), seul l'intitulé est alors exigé.
ResultatIssue assIssuePrendreRecours(AssFiche? mere, Object? cle,
    {required String role,
    DroitsGestes? gestes,
    required String date,
    required String auteur,
    required String pieceJointe,
    Object? pieceJointeId,
    bool? pieceNumerisee,
    String note = '',
    Iterable<AssFiche> ecritures = const []}) {
  final t = _rejetATraiter(mere, cle, role, gestes);
  if (t.refus != null) return ResultatIssue.refus(t.refus!);
  if (pieceJointe.trim().isEmpty) {
    return const ResultatIssue.refus(RefusFactureCompagnie('RECOURS_SANS_PIECE', 'Un recours part avec sa pièce justificative : elle n’est pas renseignée.',
        'Joindre la pièce du recours (bon de prise en charge retrouvé, copie de la carte, courrier…) : la numériser, puis la rattacher.'));
  }
  if (pieceNumerisee == false) {
    return const ResultatIssue.refus(RefusFactureCompagnie('RECOURS_PIECE_NON_NUMERISEE', 'La pièce du recours est enregistrée mais son fichier (PDF, JPG ou PNG) n’est pas déposé : un intitulé seul ne suffit pas.',
        'Déposer le fichier numérisé sur la pièce (« Déposer un scan »), puis appliquer le recours.'));
  }
  final r = t.rejet!;
  final jour = _jour(date);
  final montant = _n(r['rejete']);
  final referentiel = CpaComptesSyscohada.enVigueur();
  final compagnie = '${mere!['compagnie'] ?? mere['compagnieCode'] ?? ''}';
  final base = <String, Object?>{
    ..._baseEcriture(mere, jour, ecritures),
    'libelle': 'Recours — créance litigieuse : $compagnie, ${mere['numero']}, ${_designationLigne(r)} (${r['motifLibelle']})',
    'origine': assOrigineReclassementLitige,
    'litigeMereId': mere['id'],
    'litigeCle': r['cle'],
  };
  final lignes = <AssFiche>[
    {...base, 'compte': referentiel.creanceLitigieuse, 'compteLibelle': 'Créances litigieuses', 'debit': montant, 'credit': 0},
    _ligneCreditCompagnie(base, _compteCreanceConstatee(r['factureId'], ecritures, referentiel.creanceCompagnie), montant, referentiel),
  ];
  if (!_equilibre(lignes)) {
    return const ResultatIssue.refus(RefusFactureCompagnie('ECRITURE_DESEQUILIBREE', 'L’écriture du recours ne s’équilibre pas : rien n’est écrit.', 'Signaler l’anomalie.'));
  }
  return ResultatIssue.ok(
      _patchIssue(mere, cle, {
        'issue': assIssueRecours,
        'issueLe': jour,
        'issuePar': auteur,
        'pieceJointe': pieceJointe.trim(),
        if (pieceJointeId != null && _t(pieceJointeId).isNotEmpty) 'pieceJointeId': pieceJointeId,
        if (note.trim().isNotEmpty) 'noteIssue': note.trim(),
        'numeroEcriture': base['numero'],
      }),
      ecritures: lignes);
}

/// Le patient est-il DÉBITEUR d'une régularisation d'assurance : il porte une facture complémentaire (née d'un rejet reporté sur lui) non archivée et non soldée. Rend le total dû et les factures.
({double montant, List<AssFiche> factures}) assDettePatient(Object? patientId, Iterable<AssFiche> factures) {
  final l = [
    for (final f in factures)
      if (patientId != null && f['patientId'] == patientId && f['statut'] != 'archive' && f['regularisationAssurance'] is Map && _n(f['reliquat']) > 0) f
  ];
  return (montant: l.fold(0.0, (n, f) => n + _n(f['reliquat'])), factures: l);
}

/// L'ALERTE à dire à l'accueil pour un patient débiteur, ou `null` s'il ne doit rien.
String? assAlerteDebiteur(Object? patientId, Iterable<AssFiche> factures) {
  final d = assDettePatient(patientId, factures);
  if (d.factures.isEmpty) return null;
  return 'PATIENT DÉBITEUR : ${money(d.montant)} restent dus sur ${d.factures.length == 1 ? 'la facture de régularisation ${d.factures.single['numero']}' : '${d.factures.length} factures de régularisation (${[for (final f in d.factures) f['numero']].join(', ')})'} — part que sa compagnie d’assurance a refusé de payer. À régler à la caisse.';
}

/// ISSUE B — LE REPORT SUR LE PATIENT : une FACTURE COMPLÉMENTAIRE de régularisation est créée au nom du patient pour le montant rejeté (la facture d'origine n'est pas touchée) ; le patient est
/// débiteur tant qu'elle n'est pas réglée (`assDettePatient`). [factures] : TOUTES les factures (le numéro ne se réutilise jamais) ; [mecefActif] : le module MECeF est-il en service (la
/// pièce attend alors sa normalisation à l'encaissement).
///
/// RÉFÉRENTIEL SYSCOHADA (Direction, 07/12/2026, à valider par le comptable) : ce n'est PAS une nouvelle vente. L'écriture TRANSFÈRE la créance : débit de la créance PATIENT
/// ([compteCreancePatient], 411110 par défaut), crédit de la créance de la COMPAGNIE là où elle a été constatée ([compteCreance], sinon le compte en vigueur). La facture complémentaire
/// porte `creanceTransferee` : son encaissement solde la créance du patient sans recréditer le produit (`ecritureEncaissementSur`).
ResultatIssue assIssueReporterSurPatient(
  AssFiche? mere,
  Object? cle, {
  required String role,
  DroitsGestes? gestes,
  required String date,
  required String auteur,
  required Iterable<AssFiche> factures,
  required Iterable<AssFiche> ecritures,
  bool mecefActif = true,
  bool normaliser = true,
  String? compteCreance,
  String? compteCreancePatient,
}) {
  final t = _rejetATraiter(mere, cle, role, gestes);
  if (t.refus != null) return ResultatIssue.refus(t.refus!);
  final r = t.rejet!;
  if (r['patientId'] == null || _t(r['patientId']).isEmpty) {
    return ResultatIssue.refus(RefusFactureCompagnie('REPORT_PATIENT_INCONNU', 'La ligne « $cle » ne désigne aucun dossier patient : la facture complémentaire ne peut pas être établie à son nom.',
        'Choisir une autre issue (recours ou perte sur créance), ou régulariser à la caisse.'));
  }
  final jour = _jour(date);
  final montant = _n(r['rejete']);
  final rang = rangSerieFactures(prefixeSerieFacture(proforma: false, dateFacture: jour), factures);
  final numero = numeroFormate(serieFacture(false), date: jour, rang: rang);
  final compagnie = '${mere!['compagnie'] ?? mere['compagnieCode'] ?? ''}';
  final designation = 'Régularisation — part non prise en charge par $compagnie sur la facture ${r['factureNumero'] ?? r['cle']} du ${_t(r['date']).isEmpty ? '—' : dateFR(assDate(r['date']))} (${r['motifLibelle']})';
  final facture = <String, Object?>{
    'numero': numero,
    'patientId': r['patientId'],
    'patient': r['patientNom'],
    'patientCode': r['patientCode'],
    'date': jour,
    'type': 'Régularisation assurance',
    // L'ÉTIQUETTE de la pièce : une facture tant que la régularisation se normalise, un « Avis de régularisation » sinon (réglage `recouvrement.normaliserFactureRegularisation`).
    'libellePiece': normaliser ? 'Facture de régularisation' : 'Avis de régularisation',
    if (!normaliser) 'avisRegularisation': true,
    'lignes': [
      {
        'id': 'L001',
        'nature': 'regularisation',
        'categorie': 'regularisation',
        'designation': designation,
        'quantite': 1,
        'prixUnitaire': montant,
        'prixUnitaireNet': montant,
        'montantBrut': montant,
        'remise': 0,
        'montant': montant,
        'partAssureur': 0,
        'partPersonnel': 0,
        'partPatient': montant,
        'statutPaiement': 'du',
        'montantRegle': 0,
      }
    ],
    'montantHT': montant,
    'montantTTC': montant,
    'montantBrut': montant,
    'totalRemise': 0,
    'tauxPriseEnCharge': 0,
    'partAssurance': 0,
    'partPatient': montant,
    'montantPaye': 0,
    'reliquat': montant,
    'statutPaiement': 'impayee',
    // QUESTION EN ATTENTE (Direction, comptable) : la facture de régularisation se normalise-t-elle ? Réglable ([normaliser], vrai tant que rien n'est tranché : le circuit d'une facture patient).
    if (mecefActif && normaliser) 'statutMecef': 'en_attente',
    'proforma': false,
    'statut': 'actif',
    'creanceTransferee': true,
    'regularisationAssurance': {
      'mereId': mere['id'],
      'mereNumero': mere['numero'],
      'cle': r['cle'],
      'factureOrigine': r['factureNumero'],
      'compagnieCode': mere['compagnieCode'],
      'compagnie': compagnie,
      'motifCode': r['motifCode'],
      'motifLibelle': r['motifLibelle'],
    },
    'emisePar': auteur,
  };
  final base = <String, Object?>{
    ..._baseEcriture(mere, jour, ecritures),
    'libelle': 'Report sur le patient — rejet de $compagnie, ${mere['numero']}, ${_designationLigne(r)} (${r['motifLibelle']}) : refacturé par $numero',
    'origine': 'Recouvrement assurance : report sur le patient',
  };
  final referentiel = CpaComptesSyscohada.enVigueur();
  final lignes = <AssFiche>[
    {...base, 'compte': compteCreancePatient ?? referentiel.creancePatient, 'compteLibelle': 'Clients — patients', 'creancePatient': true, 'factureRegularisation': numero, 'debit': montant, 'credit': 0},
    _ligneCreditCompagnie(base, compteCreance ?? _compteCreanceConstatee(r['factureId'], ecritures, referentiel.creanceCompagnie), montant, referentiel),
  ];
  if (!_equilibre(lignes)) {
    return const ResultatIssue.refus(RefusFactureCompagnie('ECRITURE_DESEQUILIBREE', 'L’écriture du report ne s’équilibre pas : rien n’est écrit.', 'Signaler l’anomalie.'));
  }
  return ResultatIssue.ok(
      _patchIssue(mere, cle, {'issue': assIssuePatient, 'issueLe': jour, 'issuePar': auteur, 'factureRegularisation': numero, 'numeroEcriture': base['numero']}),
      facture: facture,
      ecritures: lignes);
}

/// ISSUE C — LA PERTE SUR CRÉANCE irrécouvrable : le montant rejeté est abandonné, ce qui solde définitivement cette ligne du bordereau. Ce n'est PAS une remise (la Direction n'en accorde
/// aucune) : l'écriture est une « perte sur créance » (débit [comptePerte], crédit [compteCreance]), équilibrée (RG-10), en brouillon comme toute écriture automatique.
///
/// RÉFÉRENTIEL SYSCOHADA (07/12/2026, à valider par le comptable) : la perte COURANTE va au 6511 (paramètre `comptabilite.comptePerteCreance`). La perte HAO (831, paramètre
/// `comptabilite.comptePerteCreanceHao`) n'est passée que sur CHOIX EXPLICITE TRACÉ de la Direction : [hao] vrai exige [decideurDirection] (le rôle détient la validation de la
/// Direction) et la référence de la décision [decisionHao], portée sur l'écriture ; sinon refus nommé `PERTE_HAO_DECISION_REQUISE`.
ResultatIssue assIssuePasserEnPerte(
  AssFiche? mere,
  Object? cle, {
  required String role,
  DroitsGestes? gestes,
  required String date,
  required String auteur,
  required Iterable<AssFiche> ecritures,
  String? compteCreance,
  String? comptePerte,
  num? plafondPerte,
  bool autoriseAuDela = false,
  bool hao = false,
  bool decideurDirection = false,
  String decisionHao = '',
}) {
  final t = _rejetATraiter(mere, cle, role, gestes);
  if (t.refus != null) return ResultatIssue.refus(t.refus!);
  final r = t.rejet!;
  final jour = _jour(date);
  final montant = _n(r['rejete']);
  // DÉCISION DE LA DIRECTION DU 07/12/2026 : le comptable solde directement une perte courante (651100) SOUS le seuil paramétré ([plafondPerte], paramètre daté sans valeur chiffrée
  // tant que la Direction ne l'a pas fixé) ; au-delà, ou sans seuil réglé, la Direction valide ([autoriseAuDela] : le geste `valider_ref_direction` de l'appelant). Jamais d'auto-validation.
  if (plafondPerte == null && !autoriseAuDela) {
    return ResultatIssue.refus(RefusFactureCompagnie('PERTE_SEUIL_NON_REGLE',
        'Le seuil sous lequel une perte sur créance se solde sans la Direction n’est pas encore fixé (paramètre « à valider ») : la perte de ${money(montant)} passe par la Direction.',
        'Faire décider cette perte par la Direction, ou régler le seuil aux paramètres (Assurances et créances).'));
  }
  if (plafondPerte != null && montant > plafondPerte + 0.001 && !autoriseAuDela) {
    return ResultatIssue.refus(RefusFactureCompagnie('PERTE_AU_DELA_DU_PLAFOND', 'La perte de ${money(montant)} dépasse le plafond qu’un rôle comme le vôtre peut passer en perte (${money(plafondPerte)}).',
        'Faire décider cette perte par la Direction, ou choisir une autre issue (recours, report sur le patient).'));
  }
  if (hao && (!decideurDirection || decisionHao.trim().isEmpty)) {
    return const ResultatIssue.refus(RefusFactureCompagnie('PERTE_HAO_DECISION_REQUISE',
        'Une perte sur créance HAO (hors activités ordinaires) ne se passe que sur décision explicite et tracée de la Direction : la décision ou le droit manque.',
        'Faire décider la Direction (rôle qui valide pour la Direction) et saisir la référence de sa décision ; sinon passer la perte courante.'));
  }
  final referentiel = CpaComptesSyscohada.enVigueur();
  final compagnie = '${mere!['compagnie'] ?? mere['compagnieCode'] ?? ''}';
  final base = <String, Object?>{
    ..._baseEcriture(mere, jour, ecritures),
    'libelle': 'Perte sur créance irrécouvrable${hao ? ' (HAO, décision ${decisionHao.trim()})' : ''} — $compagnie, ${mere['numero']}, ${_designationLigne(r)} (${r['motifLibelle']})',
    'origine': 'Recouvrement assurance : perte sur créance',
    if (hao) ...{'perteHao': true, 'decisionHao': decisionHao.trim(), 'decisionHaoPar': auteur},
  };
  final lignes = <AssFiche>[
    {...base, 'compte': comptePerte ?? (hao ? referentiel.perteCreanceHao : referentiel.perteCreance), 'compteLibelle': hao ? 'Charges HAO constatées' : 'Pertes sur créances clients', 'debit': montant, 'credit': 0},
    _ligneCreditCompagnie(base, compteCreance ?? _compteCreanceConstatee(r['factureId'], ecritures, referentiel.creanceCompagnie), montant, referentiel),
  ];
  if (!_equilibre(lignes)) {
    return const ResultatIssue.refus(RefusFactureCompagnie('ECRITURE_DESEQUILIBREE', 'L’écriture de la perte ne s’équilibre pas : rien n’est écrit.', 'Signaler l’anomalie.'));
  }
  return ResultatIssue.ok(
      _patchIssue(mere, cle, {'issue': assIssuePerte, 'issueLe': jour, 'issuePar': auteur, 'numeroEcriture': base['numero'], if (hao) ...{'perteHao': true, 'decisionHao': decisionHao.trim()}}),
      ecritures: lignes);
}

// --- les indicateurs du recouvrement -----------------------------------------------------------------------------------------------------------

/// Un taux de rejet sur un axe (compagnie, caissier, service) : la base instruite, le rejeté, et le taux — `null` (non calculable) sans base, jamais zéro.
class AssTauxRejet {
  const AssTauxRejet(this.cle, this.libelle, this.base, this.rejete);
  final String cle, libelle;
  final double base, rejete;
  double? get taux => base > 0 ? rejete / base * 100 : null;
}

/// Le délai moyen de paiement d'une compagnie, en jours du dépôt (à défaut, de l'émission) au règlement ; `null` (non calculable) sans règlement daté.
class AssDelaiPaiement {
  const AssDelaiPaiement(this.code, this.nom, this.nbReglements, this.joursMoyens);
  final String code, nom;
  final int nbReglements;
  final double? joursMoyens;
}

/// L'ENCOURS RÉEL des créances d'assurance : en attente de paiement (accordé ou non contesté, pas encore versé), en litige ou en recours (rejets sans issue, recours non encore re-soumis par un
/// bordereau validé), irrécouvrable (pertes sur créance), et ce qui a été reporté sur les patients.
class AssEncours {
  const AssEncours({required this.attente, required this.litige, required this.irrecouvrable, required this.reportePatients});
  final double attente, litige, irrecouvrable, reportePatients;
}

/// Le recouvrement, prêt à afficher : les factures à la compagnie retenues par les filtres, l'encours, les taux de rejet et les délais de paiement.
class AssRecouvrement {
  const AssRecouvrement({required this.bordereaux, required this.encours, required this.parCompagnie, required this.parCaissier, required this.parService, required this.parMotif, required this.delais});
  final List<AssFiche> bordereaux;
  final AssEncours encours;
  final List<AssTauxRejet> parCompagnie, parCaissier, parService, parMotif;
  final List<AssDelaiPaiement> delais;
}

/// LES INDICATEURS DU RECOUVREMENT sur les factures à la compagnie VALIDÉES et non archivées de [meres]. Filtres (vide = tout) : [du]/[au] sur la date d'émission, [compagnie] (code), [statut]
/// (`assStatutsRecouvrement`), [motif] (code d'un motif de rejet : les factures qui portent au moins un rejet de ce motif).
///
/// Le TAUX DE REJET se calcule sur les factures INSTRUITES (lettrées, ou soldées sans contestation) : rejeté ÷ net des lignes instruites ; par compagnie, par caissier et par service de la
/// facture patient d'origine. Sans base, le taux est « non calculable » (`null`), jamais zéro.
AssRecouvrement assRecouvrement({
  required Iterable<AssFiche> meres,
  required Iterable<AssFiche> factures,
  String du = '',
  String au = '',
  String compagnie = '',
  String statut = '',
  String motif = '',
}) {
  final toutes = [for (final m in meres) if (!_archive(m)) m];
  final rows = <AssFiche>[];
  var attente = 0.0, litige = 0.0, perte = 0.0, patients = 0.0;
  final axes = <String, Map<String, (String, double, double)>>{'compagnie': {}, 'encaissePar': {}, 'service': {}, 'motif': {}};
  final delais = <String, (String, int, int)>{};
  void cumuler(String axe, String cle, String libelle, double base, double rejete) {
    final a = axes[axe]!;
    final v = a[cle] ?? (libelle, 0.0, 0.0);
    a[cle] = (v.$1, v.$2 + base, v.$3 + rejete);
  }

  for (final m in toutes) {
    if (assEstBrouillonMere(m)) continue;
    final emission = _jour(m['dateEmission']);
    if (du.isNotEmpty && emission.compareTo(du) < 0) continue;
    if (au.isNotEmpty && emission.compareTo(au) > 0) continue;
    if (compagnie.isNotEmpty && '${m['compagnieCode']}' != compagnie) continue;
    final st = assStatutRecouvrement(m, meres: toutes);
    if (statut.isNotEmpty && st != statut) continue;
    final rejets = assRejetsDe(m);
    if (motif.isNotEmpty && !rejets.any((r) => '${r['motifCode']}' == motif)) continue;

    final reste = assResteARecouvrer(m);
    final enLitige = assRejetsParIssue(m, '') + assRecoursEnAttente(m, toutes);
    attente += reste;
    litige += enLitige;
    perte += assRejetsParIssue(m, assIssuePerte);
    patients += assRejetsParIssue(m, assIssuePatient);
    final motifs = <String>{for (final r in rejets) '${r['motifLibelle']}'};
    rows.add({
      'id': m['id'],
      'numero': m['numero'],
      'compagnieCode': m['compagnieCode'],
      'compagnie': m['compagnie'],
      'dateEmission': emission,
      'deposeeLe': _jour(m['deposeeLe']),
      'montantReclame': _n(m['montantReclame']),
      'accorde': assTotalAccorde(m),
      'regle': assTotalRegle(m),
      'rejete': assTotalRejete(m),
      'reste': reste,
      'litige': enLitige,
      'statutRecouvrement': st,
      'statutLibelle': assLibelleStatutRecouvrement(st),
      'motifs': motifs.join(' ; '),
      'nbRejets': rejets.length,
    });

    // Taux de rejet : seules les factures instruites entrent dans la base.
    if (assEstLettree(m) || (reste <= 0 && assTotalRegle(m) > 0)) {
      final nom = '${m['compagnie'] ?? m['compagnieCode']}';
      for (final l in assLettrageLignes(m, factures)) {
        final net = _n(l['net']), rej = _n(l['rejete']);
        String ou(Object? v) => _t(v).isEmpty ? 'Non renseigné' : _t(v);
        cumuler('compagnie', '${m['compagnieCode']}', nom, net, rej);
        cumuler('encaissePar', ou(l['encaissePar']), ou(l['encaissePar']), net, rej);
        cumuler('service', ou(l['service']), ou(l['service']), net, rej);
        if (rej > 0) cumuler('motif', '${l['motifCode']}', '${l['motifLibelle']}', rej, rej);
      }
    }

    // Délai de paiement : du dépôt (à défaut, de l'émission) à chaque règlement daté.
    final depart = _jour(m['deposeeLe']).isNotEmpty ? _jour(m['deposeeLe']) : emission;
    if (assDateValide(depart)) {
      for (final r in assReglementsDe(m)) {
        final quand = _jour(r['date']);
        if (!assDateValide(quand)) continue;
        final j = assJours(depart, assDate(quand));
        final v = delais['${m['compagnieCode']}'] ?? ('${m['compagnie'] ?? m['compagnieCode']}', 0, 0);
        delais['${m['compagnieCode']}'] = (v.$1, v.$2 + 1, v.$3 + (j < 0 ? 0 : j));
      }
    }
  }
  List<AssTauxRejet> axe(String a) {
    final l = [for (final e in axes[a]!.entries) AssTauxRejet(e.key, e.value.$1, e.value.$2, e.value.$3)];
    l.sort((x, y) => y.rejete != x.rejete ? y.rejete.compareTo(x.rejete) : x.libelle.compareTo(y.libelle));
    return l;
  }

  final d = [for (final e in delais.entries) AssDelaiPaiement(e.key, e.value.$1, e.value.$2, e.value.$2 == 0 ? null : e.value.$3 / e.value.$2)];
  d.sort((x, y) => x.nom.compareTo(y.nom));
  return AssRecouvrement(
      bordereaux: rows,
      encours: AssEncours(attente: attente, litige: litige, irrecouvrable: perte, reportePatients: patients),
      parCompagnie: axe('compagnie'),
      parCaissier: axe('encaissePar'),
      parService: axe('service'),
      parMotif: axe('motif'),
      delais: d);
}
