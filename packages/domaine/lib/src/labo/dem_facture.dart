/// LA PIÈCE D'UNE DEMANDE D'ANALYSE SAISIE À LA MAIN (`m5-demandes`, Direction, 06/12/2026) : une demande saisie au registre portait son prix mais n'ouvrait aucune facture —
/// elle n'était pas bloquée par la caisse. Elle suit désormais LE CIRCUIT EXISTANT de l'accueil externe (`patOuvrirDemandeExterne`) : une ligne payable `analyse` qui
/// porte `demandeId`, la demande BLOQUÉE par le paiement, la tâche d'encaissement à la caisse ; c'est l'encaissement de SA ligne qui la libère (`parcours_caisse.dart`).
/// RG-09 : la part de l'assureur ne se calcule que si la carte est valide à la date de la demande. Aucun prix n'est inventé : sans prix, aucune pièce, refus nommé.
library;

import '../caisse/prise_en_charge.dart' show carteValide;
import '../format/format_fr.dart';
import '../format/js.dart' show arrondiJs, nombreOuZero;
import '../numerotation/numerotation.dart';

typedef FicheDemFacture = Map<String, Object?>;

bool _vrai(Object? v) => v != null && v != '' && v != 0 && v != false;

/// Ce que l'ouverture de la pièce écrit : la facture, la tâche d'encaissement, le correctif de la demande.
class PieceDemandeAnalyse {
  const PieceDemandeAnalyse({required this.facture, required this.tacheEncaissement, required this.patchDemande});
  final FicheDemFacture facture;
  final FicheDemFacture tacheEncaissement;
  final FicheDemFacture patchDemande;
}

/// Le refus nommé de la pièce d'une demande saisie à la main.
class RefusPieceDemande implements Exception {
  const RefusPieceDemande(this.code, this.motif, this.geste);
  final String code, motif, geste;
  @override
  String toString() => '$code : $motif';
}

/// Une demande saisie au registre appelle-t-elle sa pièce ? Oui quand elle attend son prélèvement, ne porte aucune pièce et ne vient pas d'un circuit qui en émet déjà une
/// (ordonnance, fiche de service, accueil externe).
bool demAppellePiece(FicheDemFacture demande) =>
    !_vrai(demande['factureId']) &&
    (demande['etatAnalyse'] == null || demande['etatAnalyse'] == 'en_attente') &&
    !const {'ordonnance', 'service', 'accueil-externe'}.contains(demande['origine']);

/// Ouvre la pièce de la demande [demande] (déjà au registre) pour [patient]. [facturesExistantes] : toutes les pièces (la série se lit sur elles) ; [nouvelId] attribue les
/// identifiants ; [date] : l'instant de la saisie. Lève [RefusPieceDemande] (`DEM_PRIX_A_DEFINIR`) quand l'analyse n'a pas de prix en vigueur.
PieceDemandeAnalyse demOuvrirPieceDemande({
  required FicheDemFacture demande,
  required FicheDemFacture? patient,
  required Iterable<FicheDemFacture> couvertures,
  required Iterable<Object?> facturesExistantes,
  required String Function(String prefixe) nouvelId,
  required DateTime date,
}) {
  final prix = demande['prix'];
  if (prix == null || nombreOuZero(prix) <= 0) {
    throw RefusPieceDemande('DEM_PRIX_A_DEFINIR', 'Prix à définir pour « ${demande['analyse'] ?? demande['analyseCode'] ?? ''} » : aucune pièce n’est ouverte, la demande ne passe pas à la caisse.',
        'Proposer le prix à « Tarifs et prix », le faire valider par la Direction, puis ressaisir la demande.');
  }
  final p = patient ?? const <String, Object?>{};
  final nomComplet = _vrai(p['nom']) ? '${p['nom']} ${p['prenom'] ?? ''}'.trim() : '${demande['patient'] ?? ''}';
  final instant = date.toUtc().toIso8601String();
  final assure = patient != null && carteValide(patient, [for (final c in couvertures) c], instant);
  final taux = (_vrai(p['assureur']) && assure) ? nombreOuZero(p['tauxPriseEnCharge']) : 0.0;
  final estAgent = _vrai(p['personnelId']);
  final brut = arrondiJs(nombreOuZero(prix));
  final partAssureur = estAgent ? 0 : arrondiJs(brut * taux / 100);
  final partPersonnel = estAgent ? brut : 0;
  final ligne = <String, Object?>{
    'id': 'L001',
    'categorie': 'analyse',
    'designation': demande['analyse'] ?? demande['analyseCode'],
    'quantite': 1,
    'prixUnitaire': prix,
    'prixUnitaireNet': brut,
    'montantBrut': brut,
    'remise': 0,
    'motifRemise': null,
    'montant': brut,
    'partAssureur': partAssureur,
    'partPersonnel': partPersonnel,
    'partPatient': brut - partAssureur - partPersonnel,
    'demandeId': demande['id'],
    'produitId': null,
    'acteCode': null,
    'demandeImagerieId': null,
    'statutPaiement': 'du',
    'montantRegle': 0,
    'payeLe': null,
    'payePar': null,
  };
  final numero = numeroSuivant('patients.factures-externes', date: date, existants: facturesExistantes);
  final idFacture = nouvelId('FAC');
  final partPatient = brut - partAssureur - partPersonnel;
  final facture = <String, Object?>{
    'id': idFacture,
    'lignes': [ligne],
    'numero': numero,
    'numeroMecef': null,
    'patientId': demande['patientId'] ?? p['id'],
    'patient': nomComplet,
    'patientCode': demande['patientCode'] ?? p['code'],
    'date': iso(date),
    'type': 'Analyses — demande saisie au laboratoire',
    'montantHT': brut,
    'montantTTC': brut,
    'montantBrut': brut,
    'totalRemise': 0,
    'partPersonnel': partPersonnel,
    'priseEnChargePersonnel': estAgent,
    'personnelId': estAgent ? p['personnelId'] : null,
    'assureur': _vrai(p['assureur']) ? p['assureur'] : null,
    'tauxPriseEnCharge': taux,
    'partAssurance': partAssureur,
    'partPatient': partPatient,
    'montantPaye': 0,
    'reliquat': partPatient,
    'modePaiement': null,
    'statutPaiement': 'impayee',
    'statutMecef': 'en_attente',
    'origineDemande': 'laboratoire',
    'statut': 'actif',
  };
  final tache = <String, Object?>{
    'id': nouvelId('TCH'),
    'type': 'encaissement',
    'poste': 'caisse',
    'libelle': 'Laboratoire — $nomComplet',
    'detail': '${demande['analyse'] ?? ''} — ${money(brut, avecDevise: false)}',
    'reference': numero,
    'factureId': idFacture,
    'patientId': facture['patientId'],
    'patient': nomComplet,
    'montant': brut,
    'statut': 'en_attente',
    'creeLe': instant,
  };
  return PieceDemandeAnalyse(
      facture: facture,
      tacheEncaissement: tache,
      patchDemande: {'factureId': idFacture, 'factureNumero': numero, 'bloqueParPaiement': true, 'statutPaiement': 'du', 'etatAnalyse': 'en_attente'});
}
