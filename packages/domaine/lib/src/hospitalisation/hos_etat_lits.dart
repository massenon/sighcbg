/// M3 — L'ÉTAT D'UN LIT (Direction, 06/12/2026) : « à nettoyer » après une sortie, « hors service » pour une maintenance, « fin de bionettoyage » pour le rendre.
///
/// L'état est porté par la fiche du lit (collection `lits`, champ `etat`) ; un lit sans état est DISPONIBLE (le comportement d'avant). Un lit occupé se lit sur les admissions,
/// jamais ici. Un lit à nettoyer ou hors service ne reçoit pas d'admission : le refus se nomme (code, motif, geste). Rien n'est supprimé : chaque changement garde son auteur,
/// son instant et, pour la mise hors service, son motif.
library;

typedef FicheLit = Map<String, Object?>;

const hosLitDisponible = 'disponible';
const hosLitANettoyer = 'a_nettoyer';
const hosLitHorsService = 'hors_service';

class HosEtatLit {
  const HosEtatLit(this.code, this.libelle, this.ton);
  final String code;
  final String libelle;
  final String ton;
}

const hosEtatsLit = [
  HosEtatLit(hosLitDisponible, 'Disponible', 'success'),
  HosEtatLit(hosLitANettoyer, 'À nettoyer', 'info'),
  HosEtatLit(hosLitHorsService, 'Hors service', 'neutral'),
];

/// L'état d'un lit LIBRE : celui de sa fiche, disponible à défaut (fiche absente, état inconnu).
HosEtatLit hosEtatDuLit(FicheLit? lit) => hosEtatsLit.firstWhere((e) => e.code == lit?['etat'], orElse: () => hosEtatsLit.first);

/// Un refus sur un lit : ce qui est refusé, pourquoi, et le geste qui corrige.
class RefusLit implements Exception {
  const RefusLit(this.code, this.motif, this.geste);
  final String code;
  final String motif;
  final String geste;
  String get message => '$motif $geste ($code)';
  @override
  String toString() => message;
}

String _iso(DateTime d) => d.toUtc().toIso8601String();

/// Le refus d'une admission sur un lit qui n'est pas disponible, ou `null`.
RefusLit? hosRefusLitNonDisponible(String libelle, FicheLit? lit) => switch (hosEtatDuLit(lit).code) {
      hosLitANettoyer => RefusLit('LIT_A_NETTOYER', 'Le lit $libelle est à nettoyer : il n’a pas été rendu depuis la dernière sortie.',
          'Enregistrer la fin du bionettoyage au plan des lits, ou choisir un autre lit.'),
      hosLitHorsService => RefusLit('LIT_HORS_SERVICE', 'Le lit $libelle est hors service${'${lit?['horsServiceMotif'] ?? ''}'.isEmpty ? '' : ' (${lit!['horsServiceMotif']})'}.',
          'Choisir un autre lit, ou remettre celui-ci en service au plan des lits.'),
      _ => null,
    };

/// La sortie d'un patient : son lit est À NETTOYER. Un lit hors service le reste.
FicheLit hosPatchLitANettoyer(FicheLit? lit, String agent, DateTime maintenant, {Object? admissionId}) => hosEtatDuLit(lit).code == hosLitHorsService
    ? const {}
    : {'etat': hosLitANettoyer, 'aNettoyerDepuis': _iso(maintenant), 'aNettoyerPar': agent, 'derniereAdmissionId': admissionId};

/// « Fin de bionettoyage » : le lit redevient disponible ; qui l'a rendu et quand restent écrits.
FicheLit hosPatchFinBionettoyage(String libelle, FicheLit? lit, String agent, DateTime maintenant) {
  if (hosEtatDuLit(lit).code != hosLitANettoyer) {
    throw RefusLit('LIT_PAS_A_NETTOYER', 'Le lit $libelle n’est pas à nettoyer (${hosEtatDuLit(lit).libelle.toLowerCase()}).', 'Aucun geste.');
  }
  return {'etat': hosLitDisponible, 'nettoyeLe': _iso(maintenant), 'nettoyePar': agent};
}

/// « Mettre hors service » : motif obligatoire ; refusé sur un lit occupé (le patient se transfère d'abord).
FicheLit hosPatchLitHorsService(String libelle, FicheLit? lit, {required bool occupe, required String motif, required String agent, required DateTime maintenant}) {
  if (occupe) {
    throw RefusLit('LIT_OCCUPE', 'Le lit $libelle est occupé.', 'Faire sortir ou transférer le patient avant de mettre le lit hors service.');
  }
  if (hosEtatDuLit(lit).code == hosLitHorsService) {
    throw RefusLit('LIT_DEJA_HORS_SERVICE', 'Le lit $libelle est déjà hors service.', 'Aucun geste.');
  }
  if (motif.trim().isEmpty) {
    throw const RefusLit('MOTIF_REQUIS', 'La mise hors service demande un motif.', 'Écrire la raison (maintenance, panne, travaux).');
  }
  return {'etat': hosLitHorsService, 'horsServiceMotif': motif.trim(), 'horsServiceDepuis': _iso(maintenant), 'horsServicePar': agent, 'etatAvantHorsService': hosEtatDuLit(lit).code};
}

/// « Remettre en service » : le lit sort de maintenance À NETTOYER (il se rend par la fin du bionettoyage, comme après une sortie).
FicheLit hosPatchLitRemisEnService(String libelle, FicheLit? lit, String agent, DateTime maintenant) {
  if (hosEtatDuLit(lit).code != hosLitHorsService) {
    throw RefusLit('LIT_PAS_HORS_SERVICE', 'Le lit $libelle n’est pas hors service.', 'Aucun geste.');
  }
  return {'etat': hosLitANettoyer, 'aNettoyerDepuis': _iso(maintenant), 'aNettoyerPar': agent, 'remisEnServiceLe': _iso(maintenant), 'remisEnServicePar': agent};
}

// --- transfert de lit et maintenance de chambre (Direction, 06/12/2026) ------------------------------------------------------------------

/// TRANSFÉRER un patient hospitalisé vers un autre lit : le séjour doit être en cours, le lit d'arrivée libre ET disponible, le motif écrit. Rend le patch de l'ADMISSION :
/// le nouveau lit (et le type de chambre d'arrivée s'il est connu) ; le transfert s'AJOUTE à l'historique `transferts` (lit quitté, lit d'arrivée, instant, auteur,
/// motif), rien n'est réécrit. Le lit quitté devient à nettoyer (`hosPatchLitANettoyer`, par l'appelant).
FicheLit hosPatchTransfertLit(FicheLit admission,
    {required String vers, FicheLit? ficheVers, required bool versOccupe, String? typeChambreVers, required String motif, required String agent, required DateTime maintenant}) {
  if (admission['statut'] != 'en_cours') {
    throw RefusLit('SEJOUR_CLOS', 'Le séjour ${admission['reference'] ?? admission['id']} n’est pas en cours.', 'Seul un patient hospitalisé se transfère.');
  }
  final de = '${admission['lit'] ?? ''}';
  if (vers.trim().isEmpty) throw const RefusLit('LIT_REQUIS', 'Le lit d’arrivée n’est pas choisi.', 'Choisir le lit d’arrivée.');
  if (vers == de) throw RefusLit('MEME_LIT', 'Le patient occupe déjà le lit $vers.', 'Choisir un autre lit.');
  if (versOccupe) throw RefusLit('LIT_OCCUPE', 'Le lit $vers est occupé.', 'Choisir un lit libre.');
  final indispo = hosRefusLitNonDisponible(vers, ficheVers);
  if (indispo != null) throw indispo;
  if (motif.trim().isEmpty) throw const RefusLit('MOTIF_REQUIS', 'Un transfert de lit demande un motif.', 'Écrire la raison du transfert.');
  return {
    'lit': vers,
    if (typeChambreVers != null && typeChambreVers.isNotEmpty) 'typeChambre': typeChambreVers,
    'transferts': [
      ...(admission['transferts'] as List? ?? const []),
      {'de': de, 'vers': vers, 'le': _iso(maintenant), 'par': agent, 'motif': motif.trim(), if (typeChambreVers != null) 'typeChambreAvant': admission['typeChambre']},
    ],
  };
}

/// MAINTENANCE D'UNE CHAMBRE : tous ses lits passent hors service d'un geste, avec le même motif. Refusée si un lit est occupé (le patient se transfère d'abord) ;
/// un lit déjà hors service est laissé tel quel. Rend le patch de chaque lit à écrire (clé : libellé du lit).
Map<String, FicheLit> hosPatchsChambreHorsService(String chambre, List<({String libelle, FicheLit? lit, bool occupe})> lits,
    {required String motif, required String agent, required DateTime maintenant}) {
  final occupes = [for (final l in lits) if (l.occupe) l.libelle];
  if (occupes.isNotEmpty) {
    throw RefusLit('CHAMBRE_OCCUPEE', 'La chambre $chambre a ${occupes.length} lit(s) occupé(s) : ${occupes.join(', ')}.', 'Transférer les patients avant la maintenance de la chambre.');
  }
  if (motif.trim().isEmpty) throw const RefusLit('MOTIF_REQUIS', 'La maintenance d’une chambre demande un motif.', 'Écrire la raison (maintenance, panne, travaux).');
  return {
    for (final l in lits)
      if (hosEtatDuLit(l.lit).code != hosLitHorsService)
        l.libelle: {...hosPatchLitHorsService(l.libelle, l.lit, occupe: false, motif: motif, agent: agent, maintenant: maintenant), 'maintenanceChambre': chambre}
  };
}

/// FIN DE MAINTENANCE d'une chambre : ses lits hors service sont remis en service (à nettoyer). Rend le patch de chaque lit à écrire.
Map<String, FicheLit> hosPatchsChambreRemiseEnService(List<({String libelle, FicheLit? lit})> lits, {required String agent, required DateTime maintenant}) => {
      for (final l in lits)
        if (hosEtatDuLit(l.lit).code == hosLitHorsService) l.libelle: hosPatchLitRemisEnService(l.libelle, l.lit, agent, maintenant)
    };
