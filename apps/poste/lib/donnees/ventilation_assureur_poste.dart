import 'package:flutter/foundation.dart';
import 'package:sigh_domaine/sigh_domaine.dart' as d;

import '../core/service_parametres.dart' show serviceParametres;
import 'facture_compagnie_poste.dart' show reglagesRecouvrement;
import 'gestes_magasin.dart';
import 'magasin.dart';
import 'parametres_aib.dart';

/// LA COLLE DU POSTE pour les encaissements des assureurs, les rejets et les compagnies partenaires (Direction, 08/12/2026) : lire les fiches et les réglages en vigueur, appeler le
/// domaine (`ass_ventilation.dart`, `ass_partenaires.dart`), écrire ce qu'il rend (écritures en brouillon, équilibrées, RG-10), journaliser. Aucune règle ici. Un refus n'écrit RIEN.

/// Ce qu'a rendu un geste : le refus nommé, ou la fiche écrite et de quoi défaire.
class ResultatAssurance {
  const ResultatAssurance({this.refus, this.fiche, this.annuler = _rien});
  final ({String code, String motif, String geste})? refus;
  final Map<String, Object?>? fiche;
  final VoidCallback annuler;
  bool get ok => refus == null;
}

void _rien() {}

ResultatAssurance _non(d.RefusFactureCompagnie r) => ResultatAssurance(refus: (code: r.code, motif: r.motif, geste: r.geste));

VoidCallback _tout(List<VoidCallback> l) => () {
      for (final a in l.reversed) {
        a();
      }
    };

DateTime _jour(String date, DateTime defaut) => DateTime.tryParse(date.length >= 10 ? date.substring(0, 10) : date) ?? defaut;

String _param(Magasin m, String cle, DateTime date) => '${serviceParametres(m, auteur: () => 'lecture').valeur(cle, d.parametreDateIso(date)) ?? ''}'.trim();

/// Les comptes proposés du circuit, lus EN BASE à la date (graine « à valider par le comptable »).
({String frais, String attente}) comptesVentilation(Magasin m, DateTime date) =>
    (frais: _param(m, d.assCleCompteFraisBancaires, date), attente: _param(m, d.assCleCompteAttenteReglement, date));

/// Écrit les écritures (brouillon), les patchs des factures à la compagnie et la fiche du bordereau ; tout se défait ensemble.
List<VoidCallback> _ecrire(Magasin m, d.ResultatVentilation r) {
  final annulations = <VoidCallback>[];
  final ecr = m.collection('ecritures');
  for (final e in r.ecritures) {
    annulations.add(ecr.inserer({...e, 'statut': 'brouillon'}, prefixe: 'ECR').annuler);
  }
  final meres = m.collection('facturesMere');
  for (final p in r.patches.entries) {
    annulations.add(meres.mettreAJour(p.key, p.value, journaliser: false));
  }
  return annulations;
}

/// LA SAISIE D'UN BORDEREAU DE RÈGLEMENT reçu d'une compagnie et sa VENTILATION sur ses factures (voir `assVentilerReglement`).
ResultatAssurance ventilerReglementAssureur(
  Magasin m, {
  required String compagnieCode,
  required DateTime maintenant,
  required String date,
  required Object? mode,
  required String reference,
  required num montantRecu,
  num fraisBancaires = 0,
  required List<Map<String, Object?>> parts,
  String? auteur,
}) {
  final jour = _jour(date, maintenant);
  final a = d.compagnieDe(m.collection('assureurs').toutes, compagnieCode);
  final comptes = comptesVentilation(m, jour);
  final r = d.assVentilerReglement(
      compagnieCode: compagnieCode,
      compagnieNom: '${a?['nom'] ?? compagnieCode}',
      date: date,
      mode: mode,
      reference: reference,
      montantRecu: montantRecu,
      fraisBancaires: fraisBancaires,
      parts: parts,
      meres: m.collection('facturesMere').actives,
      ecritures: m.collection('ecritures').toutes,
      comptesParMode: serviceParametres(m, auteur: () => 'lecture').valeur(d.cpaCleComptesTresorerieParMode, d.parametreDateIso(jour)),
      compteFrais: comptes.frais,
      compteAttente: comptes.attente,
      compteAibSubi: comptesAib(m, jour).subi,
      compteAibCollecte: comptesAib(m, jour).retenu,
      depotObligatoire: reglagesRecouvrement(m, maintenant).depotObligatoire,
      utilisateur: auteur ?? m.utilisateur,
      horodatage: maintenant.toUtc().toIso8601String());
  if (!r.ok) return _non(r.refus!);
  final des = d.cpaRefusEquilibreAuto(r.ecritures, origine: 'Écriture du règlement d’un assureur');
  if (des != null) return ResultatAssurance(refus: (code: des.code, motif: des.motif, geste: des.geste));
  final annulations = _ecrire(m, r);
  final x = m.collection(d.assColBordereauxReglement).inserer(r.bordereau!, prefixe: 'BRG');
  annulations.add(x.annuler);
  m.journaliser('Règlement d’un assureur : saisie et ventilation', 'M9', 'BordereauReglement', reference, null, {
    'compagnie': r.bordereau!['compagnie'],
    'reçu': montantRecu,
    'frais': fraisBancaires,
    'imputé': r.bordereau!['totalImpute'],
    'reste à ventiler': r.bordereau!['resteInitial'],
    'factures': [for (final p in r.bordereau!['parts'] as List) (p as Map)['mereNumero']].join(', '),
  });
  return ResultatAssurance(fiche: x.fiche, annuler: _tout(annulations));
}

/// VENTILER LE RESTE d'un bordereau sur une facture de la même compagnie (voir `assVentilerReste`).
ResultatAssurance ventilerResteAssureur(Magasin m, String bordereauId, String mereId,
    {required DateTime maintenant, required num montant, Object? aibTaux, String aibSens = d.assAibRetenuParCompagnie, String? auteur}) {
  final col = m.collection(d.assColBordereauxReglement);
  final b = col.parId(bordereauId);
  final r = d.assVentilerReste(b, m.collection('facturesMere').parId(mereId),
      montant: montant,
      date: d.iso(maintenant),
      ecritures: m.collection('ecritures').toutes,
      aibTaux: aibTaux,
      aibSens: aibSens,
      compteAibSubi: comptesAib(m, maintenant).subi,
      compteAibCollecte: comptesAib(m, maintenant).retenu,
      utilisateur: auteur ?? m.utilisateur,
      horodatage: maintenant.toUtc().toIso8601String());
  if (!r.ok) return _non(r.refus!);
  final des = d.cpaRefusEquilibreAuto(r.ecritures, origine: 'Écriture de la ventilation d’un reste');
  if (des != null) return ResultatAssurance(refus: (code: des.code, motif: des.motif, geste: des.geste));
  final annulations = _ecrire(m, r);
  annulations.add(col.mettreAJour(bordereauId, r.bordereau!, journaliser: false));
  m.journaliser('Règlement d’un assureur : ventilation du reste', 'M9', 'BordereauReglement', '${b!['reference']}', null, {'montant': montant, 'facture': r.patches.keys.join(', ')});
  return ResultatAssurance(fiche: col.parId(bordereauId), annuler: _tout(annulations));
}

/// CONSTATER L'ACCEPTATION D'UN RECOURS par l'assureur (voir `assRecoursAccepte`).
ResultatAssurance accepterRecours(Magasin m, String mereId, Object? cle, {required String role, required DateTime maintenant, required String reference, String? auteur}) {
  final col = m.collection('facturesMere');
  final mere = col.parId(mereId);
  final res = d.assRecoursAccepte(mere, cle,
      role: role, gestes: gestesDuMagasin(m), date: d.iso(maintenant), auteur: auteur ?? m.utilisateur, reference: reference, ecritures: m.collection('ecritures').toutes);
  if (!res.ok) return _non(res.refus!);
  final des = d.cpaRefusEquilibreAuto(res.ecritures, origine: 'Écriture du recours accepté');
  if (des != null) return ResultatAssurance(refus: (code: des.code, motif: des.motif, geste: des.geste));
  final annulations = <VoidCallback>[
    for (final e in res.ecritures) m.collection('ecritures').inserer({...e, 'statut': 'brouillon'}, prefixe: 'ECR').annuler,
    col.mettreAJour(mereId, res.patch!, journaliser: false),
  ];
  m.journaliser('Facture à la compagnie : recours accepté', 'M9', 'FactureMere', '${mere!['numero']}', null, {'ligne': '$cle', 'référence': reference});
  return ResultatAssurance(fiche: col.parId(mereId), annuler: _tout(annulations));
}

/// DEMANDER, VALIDER ou ABANDONNER un changement de statut contractuel d'une compagnie (voir `ass_partenaires.dart`). [geste] : `demander`, `valider`, `abandonner`.
ResultatAssurance statutCompagnie(Magasin m, String assureurId, String geste,
    {String vers = '', String motif = '', required String role, required DateTime maintenant, String? auteur}) {
  final col = m.collection('assureurs');
  final a = col.parId(assureurId);
  final qui = auteur ?? m.utilisateur;
  final v = switch (geste) {
    'demander' => d.assDemanderStatut(a, vers, motif: motif, role: role, gestes: gestesDuMagasin(m), auteur: qui, date: d.iso(maintenant)),
    'valider' => d.assValiderStatut(a, role: role, gestes: gestesDuMagasin(m), auteur: qui, date: d.iso(maintenant)),
    _ => d.assAbandonnerDemandeStatut(a, motif: motif, auteur: qui, date: d.iso(maintenant)),
  };
  if (v.refus != null) return _non(v.refus!);
  final avant = {'statutContrat': d.assStatutContrat(a)};
  final annuler = col.mettreAJour(assureurId, v.donnees!, journaliser: false);
  final apres = col.parId(assureurId)!;
  m.journaliser('Compagnie : statut contractuel ($geste)', 'M9', 'Assureur', '${a!['code']}', avant, {
    'statut': d.assLibelleStatutContrat(d.assStatutContrat(apres)),
    if (d.assDemandeStatut(apres) != null) 'en attente': d.assLibelleStatutContrat(d.assDemandeStatut(apres)!['vers']),
    if (motif.trim().isNotEmpty) 'motif': motif.trim(),
  });
  return ResultatAssurance(fiche: apres, annuler: annuler);
}

/// POINTER les pièces reçues d'un dossier (un nouveau pointage ; la facture patient n'est pas réécrite).
ResultatAssurance pointerPiecesDossier(Magasin m, String factureId, List<String> pieces, {required DateTime maintenant, String? auteur}) {
  final f = m.collection('factures').parId(factureId);
  final v = d.assPointerPieces(f, pieces, auteur: auteur ?? m.utilisateur, date: maintenant.toIso8601String());
  if (v.refus != null) return _non(v.refus!);
  final x = m.collection(d.assColPiecesDossiers).inserer(v.donnees!, prefixe: 'PDA');
  m.journaliser('Dossier d’assurance : pièces pointées', 'M9', 'Facture', '${f!['numero']}', null, {'pièces': pieces.map(d.assLibellePiece).join(', ')});
  return ResultatAssurance(fiche: x.fiche, annuler: x.annuler);
}
