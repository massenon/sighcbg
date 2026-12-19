import 'package:sigh_poste/donnees/magasin.dart';

/// Ouvre, pour un essai, la session de caisse du caissier courant de ce magasin (caisse par sessions, Direction, 23/11/2026) : sans elle l'encaissement est verrouillé
/// (`SESSION_CAISSE_REQUISE`). Pose un fond nul ; le test de la règle elle-même est `m8_sessions_caisse_test.dart`.
Fiche ouvrirSessionDeTest(Magasin m) => m.collection('sessionsCaisse').inserer({
      'numero': 'SES-ESSAI',
      'utilisateur': m.cleActeur,
      'utilisateurNom': m.utilisateur,
      'poste': m.poste,
      'ouvreLe': '2026-01-01T08:00:00.000',
      'montantOuverture': 0,
      'statut': 'OUVERTE',
    }, prefixe: 'SES').fiche;

/// La même session, en fiche brute à poser dans le jeu d'un `Magasin({...})` : `'sessionsCaisse': [sessionEssai()]`.
Map<String, Object?> sessionEssai({String utilisateur = 'Système', String poste = 'POSTE'}) => {
      'id': 'SES-ESSAI',
      'numero': 'SES-ESSAI',
      'utilisateur': utilisateur,
      'poste': poste,
      'ouvreLe': '2026-01-01T08:00:00.000',
      'montantOuverture': 0,
      'statut': 'OUVERTE',
    };
