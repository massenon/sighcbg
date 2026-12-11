import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sigh_domaine/sigh_domaine.dart' as d;

import '../core/plages_codes.dart' show PlagesNumeros;
import '../core/service_parametres.dart' show serviceParametres;
import 'gestes_magasin.dart';
import 'magasin.dart';
import 'mecef_poste.dart';
import 'parametres_aib.dart';

/// Ce qu'a rendu la normalisation d'une facture à la compagnie : l'état (`en_attente`, `certifiee`, `rejetee`), le refus nommé, de quoi défaire.
class ResultatNormalisationMere {
  const ResultatNormalisationMere(this.etat, {this.refus, this.fiche, this.annuler = _rien});
  final String etat;
  final ({String code, String motif, String geste})? refus;
  final Map<String, Object?>? fiche;
  final VoidCallback annuler;
  bool get certifiee => etat == d.transmissionTiersCertifiee;
  bool get enAttente => etat == d.transmissionTiersEnAttente;
  bool get ecrit => etat.isNotEmpty;
}

void _rien() {}

/// LE NUMÉRO D'UNE FACTURE À LA COMPAGNIE (série `assurances.factures-meres`), tiré à l'émission ou à la validation du brouillon. HORS LIGNE SANS DOUBLON (raccord du 07/12/2026) :
/// un poste rattaché tire dans la PLAGE que la mère lui a réservée (carnet `facturesMere`, même mécanisme que les bons de besoins et les commandes) ; plage épuisée hors ligne, une
/// référence provisoire de la série, qui ne ressemble à aucun numéro ; poste sans service de plage (autonome), la règle historique (plus grand rang porté + 1, archivées comprises).
String numeroFactureCompagnie(Magasin m, DateTime date) =>
    PlagesNumeros.de(m).reference('facturesMere', 'assurances.factures-meres', m.collection('facturesMere').toutes, date: date);

({String code, String motif, String geste}) _refus(String code, String motif, String geste) => (code: code, motif: motif, geste: geste);

/// FERMÉ PAR LA DIRECTION LE 06/12/2026 : la facture à la compagnie ne se normalise plus (relevé récapitulatif de créances ; chaque facture patient est normalisée à la caisse). Le domaine
/// refuse d'abord (`MERE_NON_NORMALISEE`) et aucun écran n'offre plus la commande ; le code reste, fermé.
/// NORMALISER (MECeF) la facture à la compagnie avec l'IFU de la compagnie comme acheteur : un CHOIX de la clinique, jamais automatique. Toute la décision est celle du domaine
/// (`assRefusNormalisationMere` : poste, geste réservé, brouillon, déjà normalisée, IFU de la compagnie, facture patient réclamée ailleurs) ; ici, la colle : lire les fiches, poser l'acheteur sur la
/// pièce, transmettre à l'adaptateur du mode en vigueur (aucun appareil : la pièce reste EN ATTENTE avec le refus nommé, jamais un numéro fabriqué), journaliser. Une pièce déjà en attente ou rejetée se
/// retransmet par le même geste. Un refus n'écrit RIEN. [adaptateur] : un appareil de test ; absent, celui du poste.
Future<ResultatNormalisationMere> normaliserFactureCompagnie(
  Magasin m,
  String mereId, {
  required String role,
  required DateTime maintenant,
  required Object? ifu,
  bool fileul = false,
  d.AdaptateurMecef? adaptateur,
  String? auteur,
}) async {
  final col = m.collection('facturesMere');
  final mere = col.parId(mereId);
  final refus = d.assRefusNormalisationMere(mere,
      role: role,
      gestes: gestesDuMagasin(m),
      fileul: fileul,
      ifu: ifu,
      longueurIfu: parametresAib(m, maintenant).longueurIfu,
      facturesTiers: m.collection(d.colFacturesTiers).actives,
      facturesMere: m.collection('facturesMere').actives);
  if (refus != null) return ResultatNormalisationMere('', refus: _refus(refus.code, refus.motif, refus.geste));
  if (!d.fermeturesEnVigueur(m.collection('modulesActifs').toutes).mecefEnService) {
    return ResultatNormalisationMere('', refus: _refus('MECEF_FERME', 'Le module MECeF est fermé : aucune pièce ne se transmet au dispositif fiscal.', 'Rouvrir le module dans « Activité des modules ».'));
  }
  final fiche = d.assFicheFiscaleMere(mere!, ifu: ifu);
  final ad = adaptateur ?? adaptateurDuPoste(m, maintenant);
  final modele = ad is d.AdaptateurNonConfigure ? ad.modeleBoitier : null;
  final quand = auteur ?? m.utilisateur;
  final immediat = d.transmissionImmediateFactureTiers(fiche, ad, modeleBoitier: modele);
  final res = immediat ?? await d.transmettreFactureTiersPayeur(fiche, ad, maintenant: maintenant, auteur: quand, modeleBoitier: modele);
  if (res.patch.isEmpty) {
    final r = res.refus;
    return ResultatNormalisationMere('', refus: _refus(r?.code ?? 'NORMALISATION_REFUSEE', r?.motif ?? 'La normalisation n’a pas pu être préparée.', r?.geste ?? 'Corriger la pièce.'));
  }
  final annuler = col.mettreAJour(
      mereId,
      {
        'acheteurIfu': d.assIfuCompagnie(ifu),
        'acheteurNom': '${mere['compagnie'] ?? mere['compagnieCode'] ?? ''}',
        'aibTaux': 0,
        'normaliseDemandeePar': quand,
        'normaliseDemandeeLe': maintenant.toIso8601String(),
        ...res.patch,
      },
      journaliser: false);
  m.journaliser('Facture à la compagnie : normalisation MECeF', 'M9', 'FactureMere', '${mere['numero']}', {'statutMecef': mere['statutMecef']},
      {'état': res.etat, 'mode': ad.mode, 'acheteur': '${mere['compagnie']} (IFU ${d.assIfuCompagnie(ifu)})', if (res.refus != null) 'code': res.refus!.code, if (res.certifiee) 'numéro': res.patch['numeroMecef']});
  final r = res.refus;
  return ResultatNormalisationMere(res.etat, refus: r == null ? null : _refus(r.code, r.motif, r.geste), fiche: col.parId(mereId), annuler: annuler);
}

// --- LE RECOUVREMENT (Direction, 06/12/2026) : dépôt, règlement global, lettrage ligne par ligne, issues d'un rejet --------------------------------------------------------------

/// Ce qu'a rendu un geste du recouvrement : le refus nommé (rien n'est alors écrit), ou la facture à la compagnie après l'écriture, de quoi défaire, et, pour un report sur le patient, la
/// facture complémentaire créée.
class ResultatRecouvrement {
  const ResultatRecouvrement({this.refus, this.fiche, this.annuler = _rien, this.facture, this.reglement});
  final ({String code, String motif, String geste})? refus;
  final Map<String, Object?>? fiche;
  final VoidCallback annuler;
  final Map<String, Object?>? facture;
  final Map<String, Object?>? reglement;
  bool get ok => refus == null;
}

ResultatRecouvrement _refuse(d.RefusFactureCompagnie r) => ResultatRecouvrement(refus: _refus(r.code, r.motif, r.geste));

VoidCallback _tout(List<VoidCallback> l) => () {
      for (final a in l.reversed) {
        a();
      }
    };

/// LES RÉGLAGES DU RECOUVREMENT EN VIGUEUR à [date] (Direction, 06/12/2026 : trois questions non tranchées, laissées réglables aux Paramètres, famille « Assurances et créances ») :
/// `recouvrement.seuilAutorisationPerte` (vide : aucun plafond), `recouvrement.depotObligatoireAvantReglement` (non par défaut), `recouvrement.normaliserFactureRegularisation`
/// (oui par défaut). Poste jamais semé : les valeurs d'attente, le comportement d'avant.
({num? seuilPerte, bool depotObligatoire, bool normaliserRegularisation}) reglagesRecouvrement(Magasin m, DateTime date) {
  final s = serviceParametres(m, auteur: () => 'lecture');
  Object? lire(String cle) => s.valeur(cle, d.parametreDateIso(date));
  final seuil = '${lire('recouvrement.seuilAutorisationPerte') ?? ''}'.replaceAll(RegExp(r'[\s  ]'), '');
  final n = num.tryParse(seuil);
  return (
    seuilPerte: n != null && n >= 0 ? n : null,
    depotObligatoire: lire('recouvrement.depotObligatoireAvantReglement') == true,
    normaliserRegularisation: lire('recouvrement.normaliserFactureRegularisation') != false,
  );
}

/// MARQUER la facture à la compagnie ENVOYÉE / DÉPOSÉE (date du dépôt, référence de l'accusé au choix). La décision est celle du domaine (`assDeposerBordereau`).
ResultatRecouvrement deposerFactureCompagnie(Magasin m, String mereId, {required String date, String reference = '', String? auteur}) {
  final col = m.collection('facturesMere');
  final mere = col.parId(mereId);
  final v = d.assDeposerBordereau(mere, date: date, auteur: auteur ?? m.utilisateur, reference: reference);
  if (v.refus != null) return _refuse(v.refus!);
  final annuler = col.mettreAJour(mereId, v.donnees!, journaliser: false);
  m.journaliser('Facture à la compagnie : dépôt', 'M9', 'FactureMere', '${mere!['numero']}', null, {'deposeeLe': v.donnees!['deposeeLe'], if (reference.trim().isNotEmpty) 'reference': reference.trim()});
  return ResultatRecouvrement(fiche: col.parId(mereId), annuler: annuler);
}

/// LE RÈGLEMENT GLOBAL reçu de la compagnie : date, mode, référence, montant encaissé, avec ou sans retenue d'AIB ([aibTaux] `null` : sans retenue). Une écriture PAR règlement (brouillon,
/// équilibrée, RG-10), puis la ligne de règlement sur la facture. Un refus n'écrit RIEN.
ResultatRecouvrement reglerFactureCompagnie(
  Magasin m,
  String mereId, {
  required DateTime maintenant,
  required String date,
  required num montant,
  required Object? mode,
  required String reference,
  Object? aibTaux,
  String aibSens = d.assAibRetenuParCompagnie,
  String? auteur,
}) {
  final col = m.collection('facturesMere');
  final mere = col.parId(mereId);
  if (mere == null || mere['statut'] == 'archive') {
    return ResultatRecouvrement(refus: _refus('MERE_INTROUVABLE', 'Cette facture à la compagnie n’existe pas ou est archivée.', 'Choisir une facture du registre.'));
  }
  final retient = aibTaux != null && '$aibTaux'.trim().isNotEmpty;
  // LE COMPTE DE TRÉSORERIE DU MODE, lu en base À LA DATE DU RÈGLEMENT (`comptabilite.comptesTresorerieParMode`, référentiel SYSCOHADA du 07/12/2026, à valider par le comptable) :
  // chèque 513, virement 521, Mobile Money 552, espèces 571 par défaut ; jamais un compte unique écrit dans le code.
  final jourReglement = DateTime.tryParse(date.length >= 10 ? date.substring(0, 10) : date) ?? maintenant;
  final comptesParMode = serviceParametres(m, auteur: () => 'lecture').valeur(d.cpaCleComptesTresorerieParMode, d.parametreDateIso(jourReglement));
  final res = d.assReglerBordereau(mere,
      date: date,
      montant: montant,
      mode: mode,
      reference: reference,
      ecritures: m.collection('ecritures').toutes,
      aibTaux: retient ? aibTaux : null,
      aibSens: aibSens,
      comptesParMode: comptesParMode,
      compteAibSubi: retient ? comptesAib(m, jourReglement).subi : null,
      compteAibCollecte: retient ? comptesAib(m, jourReglement).retenu : null,
      depotObligatoire: reglagesRecouvrement(m, maintenant).depotObligatoire,
      utilisateur: auteur ?? m.utilisateur,
      horodatage: maintenant.toUtc().toIso8601String());
  if (res.refus != null) return _refuse(res.refus!);
  // RG-10 (Direction, 06/12/2026) : contrôle commun d'équilibre avant toute écriture du règlement.
  final desequilibre = d.cpaRefusEquilibreAuto(res.reglement!.ecritures, origine: 'Écriture du règlement de la compagnie');
  if (desequilibre != null) return ResultatRecouvrement(refus: _refus(desequilibre.code, desequilibre.motif, desequilibre.geste));
  final r = res.reglement!;
  final ecr = m.collection('ecritures');
  final ids = <String>[];
  final annulations = <VoidCallback>[];
  for (final e in r.ecritures) {
    final x = ecr.inserer({...e, 'statut': 'brouillon'}, prefixe: 'ECR');
    ids.add('${x.fiche['id']}');
    annulations.add(x.annuler);
  }
  final reglements = [
    for (final x in (r.patch['reglements'] as List))
      if ((x as Map)['id'] == r.reglement['id']) {...x.cast<String, Object?>(), 'ecritureIds': ids} else x.cast<String, Object?>()
  ];
  annulations.add(col.mettreAJour(mereId, {...r.patch, 'reglements': reglements}));
  m.journaliser('Règlement de facture mère', 'M9', 'FactureMere', '${mere['numero']}', null, {
    'montant': montant,
    'mode': r.reglement['modeLibelle'],
    'reference': reference,
    'reste': r.patch['reliquat'],
    if (r.reglement['aibRetenu'] != null) 'aibRetenu': r.reglement['aibRetenu'],
    if (r.reglement['aibAjoute'] != null) 'aibAjoute': r.reglement['aibAjoute'],
  });
  return ResultatRecouvrement(fiche: col.parId(mereId), annuler: _tout(annulations), reglement: r.reglement);
}

/// LE LETTRAGE ligne par ligne : [contestations] ne porte que les lignes contestées (`{cle, accorde, motifCode, note?}`), toute autre ligne étant accordée à 100 %. Toute la décision est celle
/// du domaine (`assLettrerBordereau` : geste réservé, motif obligatoire pris dans la liste normalisée, accordé + rejeté = bordereau). Le lettrage s'écrit sur la facture à la compagnie : aucune
/// facture patient n'est touchée.
ResultatRecouvrement lettrerFactureCompagnie(Magasin m, String mereId, {required String role, required DateTime maintenant, required List<Map<String, Object?>> contestations, String? auteur}) {
  final col = m.collection('facturesMere');
  final mere = col.parId(mereId);
  final v = d.assLettrerBordereau(mere,
      factures: m.collection('factures').toutes, contestations: contestations, role: role, gestes: gestesDuMagasin(m), date: d.iso(maintenant), auteur: auteur ?? m.utilisateur);
  if (v.refus != null) return _refuse(v.refus!);
  final annuler = col.mettreAJour(mereId, v.donnees!, journaliser: false);
  final l = (v.donnees!['lettrage'] as Map);
  m.journaliser('Facture à la compagnie : lettrage', 'M9', 'FactureMere', '${mere!['numero']}', null,
      {'accordé': l['totalAccorde'], 'rejeté': l['totalRejete'], 'lignes contestées': (l['lignes'] as List).length});
  return ResultatRecouvrement(fiche: col.parId(mereId), annuler: annuler);
}

/// PRENDRE L'ISSUE d'un montant rejeté ([issue] : `recours`, `patient` ou `perte`). Recours : la ligne entre dans la file « Créances à re-soumettre » ([pieceJointe] obligatoire). Report sur le
/// patient : la facture complémentaire de régularisation est créée à son nom, avec l'écriture qui sort la créance de la compagnie. Perte : l'écriture « perte sur créance ». Les écritures
/// naissent en brouillon, équilibrées (RG-10). Un refus n'écrit RIEN.
///
/// Le recours porte un FICHIER : [pieceJointeId] est la fiche du document numérisé (famille des documents comptables, rangée dans le dossier de données du poste) ; [pieceNumerisee] dit si
/// son fichier est déposé (`null` : non vérifié, l'intitulé seul est exigé). La perte suit le plafond réglé (`recouvrement.seuilAutorisationPerte`) : au-delà, il faut le geste réservé de
/// validation de la Direction. Le report sur le patient suit `recouvrement.normaliserFactureRegularisation` pour l'étiquette de la pièce.
ResultatRecouvrement prendreIssueRejet(Magasin m, String mereId, Object? cle, String issue,
    {required String role, required DateTime maintenant, String pieceJointe = '', Object? pieceJointeId, bool? pieceNumerisee, String note = '', String? auteur}) {
  final col = m.collection('facturesMere');
  final mere = col.parId(mereId);
  final qui = auteur ?? m.utilisateur;
  final jour = d.iso(maintenant);
  final gestes = gestesDuMagasin(m);
  final ecritures = m.collection('ecritures');
  final reglages = reglagesRecouvrement(m, maintenant);
  final d.ResultatIssue res;
  switch (issue) {
    case d.assIssueRecours:
      // Référentiel SYSCOHADA (07/12/2026) : le recours reclasse la créance en créance litigieuse ; le journal sert à numéroter la pièce.
      res = d.assIssuePrendreRecours(mere, cle,
          role: role, gestes: gestes, date: jour, auteur: qui, pieceJointe: pieceJointe, pieceJointeId: pieceJointeId, pieceNumerisee: pieceNumerisee, note: note, ecritures: ecritures.toutes);
    case d.assIssuePatient:
      res = d.assIssueReporterSurPatient(mere, cle,
          role: role,
          gestes: gestes,
          date: jour,
          auteur: qui,
          factures: m.collection('factures').toutes,
          ecritures: ecritures.toutes,
          normaliser: reglages.normaliserRegularisation,
          mecefActif: d.fermeturesEnVigueur(m.collection('modulesActifs').toutes).mecefEnService);
    case d.assIssuePerte:
      res = d.assIssuePasserEnPerte(mere, cle,
          role: role, gestes: gestes, date: jour, auteur: qui, ecritures: ecritures.toutes, plafondPerte: reglages.seuilPerte, autoriseAuDela: gestes.peut(role, d.gesteValiderRefDirection));
    default:
      return ResultatRecouvrement(refus: _refus('ISSUE_INCONNUE', 'L’issue « $issue » n’existe pas.', 'Choisir : recours, report sur le patient ou perte sur créance.'));
  }
  if (res.refus != null) return _refuse(res.refus!);
  final desequilibre = d.cpaRefusEquilibreAuto(res.ecritures, origine: 'Écriture de l’issue d’un rejet');
  if (desequilibre != null) return ResultatRecouvrement(refus: _refus(desequilibre.code, desequilibre.motif, desequilibre.geste));
  final annulations = <VoidCallback>[];
  Map<String, Object?>? facture;
  if (res.facture != null) {
    final x = m.collection('factures').inserer(res.facture!, prefixe: 'FAC');
    facture = x.fiche;
    annulations.add(x.annuler);
  }
  for (final e in res.ecritures) {
    annulations.add(ecritures.inserer({...e, 'statut': 'brouillon'}, prefixe: 'ECR').annuler);
  }
  annulations.add(col.mettreAJour(mereId, res.patch!, journaliser: false));
  final rejet = d.assRejetDe(col.parId(mereId)!, cle);
  m.journaliser('Facture à la compagnie : issue d’un rejet', 'M9', 'FactureMere', '${mere!['numero']}', null, {
    'ligne': '$cle',
    'issue': d.assLibelleIssue(issue),
    'montant': rejet?['rejete'],
    'motif': rejet?['motifLibelle'],
    if (facture != null) 'facture complémentaire': facture['numero'],
    if (res.ecritures.isNotEmpty) 'écriture': res.ecritures.first['numero'],
  });
  return ResultatRecouvrement(fiche: col.parId(mereId), annuler: _tout(annulations), facture: facture);
}

/// LE RÈGLEMENT GLOBAL d'un virement réparti sur PLUSIEURS relevés de la même compagnie (Direction, 06/12/2026). [parts] : identifiant du relevé → part imputée. Le contrôle est celui du domaine
/// (`assRefusReglementGlobal` : la somme des parts fait le virement, chaque part tient dans ce qui reste à recevoir) ; puis chaque part s'écrit comme un règlement de son relevé, avec la même
/// date, le même mode et la même référence (une écriture équilibrée par relevé, RG-10). TOUT OU RIEN : si l'un des relevés refuse, ceux déjà écrits sont défaits et le refus est rendu.
({({String code, String motif, String geste})? refus, List<Map<String, Object?>> fiches, VoidCallback annuler}) reglerGlobalCompagnie(
  Magasin m,
  String compagnieCode, {
  required DateTime maintenant,
  required String date,
  required num montant,
  required Map<String, num> parts,
  required Object? mode,
  required String reference,
  Object? aibTaux,
  String aibSens = d.assAibRetenuParCompagnie,
  String? auteur,
}) {
  final r = d.assRefusReglementGlobal(compagnieCode: compagnieCode, montant: montant, parts: parts, meres: m.collection('facturesMere').actives);
  if (r != null) return (refus: _refus(r.code, r.motif, r.geste), fiches: const [], annuler: _rien);
  final annulations = <VoidCallback>[];
  final fiches = <Map<String, Object?>>[];
  for (final e in parts.entries) {
    if (!(e.value > 0)) continue;
    final res = reglerFactureCompagnie(m, e.key, maintenant: maintenant, date: date, montant: e.value, mode: mode, reference: reference, aibTaux: aibTaux, aibSens: aibSens, auteur: auteur);
    if (!res.ok) {
      _tout(annulations)();
      return (refus: res.refus, fiches: const [], annuler: _rien);
    }
    annulations.add(res.annuler);
    fiches.add(res.fiche!);
  }
  m.journaliser('Règlement global d’une compagnie', 'M9', 'FactureMere', compagnieCode, null, {'montant': montant, 'reference': reference, 'relevés': [for (final f in fiches) f['numero']].join(', ')});
  return (refus: null, fiches: fiches, annuler: _tout(annulations));
}
