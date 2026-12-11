import 'package:sigh_domaine/sigh_domaine.dart';

import '../../kit/kit.dart';
import 'commun.dart';

/// LES CHAMPS D'UN ENGAGEMENT DE PAIEMENT, partagés par l'écran « Reliquats » (engagement posé après coup) et « Nouvelle facture » (règlement différé accordé à l'émission, Direction, 01/12/2026) :
/// une seule définition de la modalité, de la date promise et du nombre de tranches ; le format de la fiche est celui du domaine (`engagementDePaiement`).
const optionsModaliteEngagement = [
  OptionChamp('unique', 'Règlement en une seule tranche'),
  OptionChamp('echeancier', 'Échéancier en plusieurs tranches'),
];

ChampDef champModaliteEngagement({String libelle = 'Modalité', ColChamp col = ColChamp.demi, ({String controle, List<String> quand})? condition}) =>
    ChampDef(nom: 'modalite', libelle: libelle, type: TypeChamp.select, requis: true, col: col, options: optionsModaliteEngagement, condition: condition);

ChampDef champDateEngagement({required String libelle, ColChamp col = ColChamp.demi, ({String controle, List<String> quand})? condition}) =>
    ChampDef(nom: 'dateEngagement', libelle: libelle, type: TypeChamp.date, requis: true, col: col, condition: condition);

/// Le nombre de tranches d'un échéancier : de 1 à 12 (refus dit, jamais ramené en silence à la saisie).
ChampDef champTranchesEngagement({ColChamp col = ColChamp.demi, ({String controle, List<String> quand})? condition}) => ChampDef(
    nom: 'tranches',
    libelle: 'Nombre de tranches (de 1 à 12)',
    type: TypeChamp.nombre,
    col: col,
    condition: condition,
    valider: (v, _) {
      final t = int.tryParse('$v'.trim());
      return t == null || t < 1 || t > 12 ? 'Un nombre entier de 1 à 12.' : null;
    });

/// L'engagement saisi, au format de la fiche (domaine).
Map<String, Object?> engagementDeSaisie(Map<String, Object?> v,
        {required num montant, required String recuPar, required String prisLe, String? accordePar, String origine = 'reliquats'}) =>
    engagementDePaiement(
        dateEcheance: '${v['dateEngagement']}',
        modalite: '${v['modalite']}',
        tranches: (n(v['tranches']).toInt()),
        montant: montant,
        recuPar: recuPar,
        accordePar: accordePar,
        prisLe: prisLe,
        observation: '${v['observation'] ?? ''}',
        origine: origine);
