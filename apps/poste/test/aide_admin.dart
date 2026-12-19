import 'package:sigh_poste/donnees/magasin.dart';

/// Un administrateur créé par l'assistant d'installation (`source: installation`) : le vidage du jeu retire les comptes du jeu, il en faut un vrai (refus `sans_administrateur` sinon).
Magasin avecAdminInstallation(Magasin m) {
  m.collection('utilisateurs').inserer({'id': 'USR100', 'statut': 'actif', 'identifiant': 'directeur@clinique.test', 'nomComplet': 'Administrateur réel', 'role': 'admin', 'actif': true, 'source': 'installation'}, prefixe: 'USR');
  return m;
}
