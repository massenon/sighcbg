/// LES MODES DE RÈGLEMENT ADMIS PAR TYPE DE PAYEUR (Direction, 08/12/2026) : une liste PARAMÉTRÉE en base (graine, versionnée par date) au lieu d'une règle écrite dans le code.
/// Patient au guichet : espèces, Mobile Money, TPE, crédit patient (`listes.reglement.modesGuichetPatient`) ; assureurs et tiers : virement, chèque, Mobile Money par opérateur
/// (`listes.m9.modesReglementAssureur`). Le compte de trésorerie de chaque mode se lit à la correspondance mode → compte (comptes validés du 07/12/2026 : Mobile Money 5521, 5522,
/// 5523 par opérateur).
library;

import '../assurances/ass_recouvrement.dart' show assCleModesReglement;
import '../parametres/listes_reference.dart';

const String cleModesGuichetPatient = 'listes.reglement.modesGuichetPatient';

/// Les deux types de payeur.
const String payeurPatient = 'patient';
const String payeurTiers = 'tiers';

/// Les modes admis en vigueur pour [payeur] (`patient` ou `tiers` : assureur, entreprise, tiers payeur).
List<EntreeReference> modesAdmisPour(String payeur) => ListesReference.entrees(payeur == payeurPatient ? cleModesGuichetPatient : assCleModesReglement);

/// Le mode [mode] (code) est-il admis pour [payeur] ?
bool modeAdmisPour(String payeur, Object? mode) => modesAdmisPour(payeur).any((e) => e.code == '${mode ?? ''}'.trim());
