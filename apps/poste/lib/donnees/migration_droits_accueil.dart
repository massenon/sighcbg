import 'package:sigh_domaine/sigh_domaine.dart';

import 'magasin.dart';
import 'service_droits.dart';

/// MIGRATION AU PASSAGE À LA NOUVELLE VERSION (Direction, 08/12/2026) : « Assurés et cartes » (`m9-assures`) s'ouvre à l'accueil en voir + éditer. Un poste NEUF le reçoit par sa
/// fiche de rôle livrée (`RBAC16`) ; un poste DÉJÀ installé garde la fiche semée avant la décision : elle reçoit ici la surcharge d'écran, UNE SEULE FOIS.
///
/// La voie est celle de toute décision de droits (`ServiceDroits.decider`) : une DÉCISION datée et immuable (`decisionsDroits`, auteur « mise à jour du logiciel », motif
/// de la Direction), appliquée clé par clé à la fiche `rbac`, journalisée (RG-12). Elle ne court que là où la fiche s'écrit — la mère, ou un poste qui n'a rejoint aucune
/// clinique ; un fileul rattaché ne l'exécute pas : il reçoit la fiche par la configuration diffusée de la mère, comme toute modification des droits.
///
/// LE DRAPEAU est le registre des décisions lui-même (diffusé, jamais supprimé) : dès qu'une décision, quelle qu'elle soit, a porté sur `droitsEcrans.m9-assures` de l'accueil,
/// la migration ne se rejoue plus — un administrateur qui retire ensuite la surcharge n'est jamais contredit. Sans effet aussi quand la fiche porte déjà la surcharge (base neuve).
const String ecranMigrationAccueil = 'm9-assures';
const String roleMigrationAccueil = 'reception';
const String auteurMiseAJourLogiciel = 'mise à jour du logiciel';

/// Ce que la migration a fait : `posee` (la décision a été écrite et appliquée), `deja` (la fiche la porte, ou une décision a déjà tranché), `sans_fiche` (aucune fiche du rôle :
/// la matrice livrée fait foi).
String migrerDroitsAccueilAssures(Magasin m) {
  final droits = ServiceDroits.de(m);
  final fiche = droits.ficheDuRole(roleMigrationAccueil);
  if (fiche == null || fiche['statut'] == 'archive') return 'sans_fiche';
  final cle = drCleEcran(ecranMigrationAccueil);
  final dejaTranche = m.collection(drCollectionDecisions).toutes.any((d) => d['role'] == roleMigrationAccueil && (d['changements'] is Map) && (d['changements'] as Map).containsKey(cle));
  final ecrans = <String, Object?>{...((fiche['droitsEcrans'] as Map?) ?? const {}).cast<String, Object?>()};
  if (dejaTranche || ecrans.containsKey(ecranMigrationAccueil)) return 'deja';
  final ancien = m.utilisateur;
  m.utilisateur = auteurMiseAJourLogiciel;
  try {
    final r = droits.decider(
        role: roleMigrationAccueil,
        valeurs: {
          'droitsEcrans': {
            ...ecrans,
            ecranMigrationAccueil: {'voir': true, 'editer': true, 'annuler': false},
          },
        },
        journal: 'Mise à jour du logiciel : « Assurés et cartes » ouvert à l’accueil',
        motif: 'Décision de la Direction : la couverture d’assurance se gère à « Assurés et cartes » ; l’accueil y ajoute, modifie et archive les couvertures.',
        genre: 'mise_a_jour');
    return r.issue == 'sans_effet' ? 'deja' : 'posee';
  } finally {
    m.utilisateur = ancien;
  }
}
