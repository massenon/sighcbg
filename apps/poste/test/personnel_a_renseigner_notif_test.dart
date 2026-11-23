import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/shell/centre_notifications.dart';

/// Direction, 23/11/2026 : un agent sans catégorie ni numéro CNSS reste « à renseigner » ET une notification « Les choses à renseigner » le liste, aux rôles qui peuvent
/// MODIFIER la fiche du personnel ; elle se met à jour à chaque saisie et se ferme quand tout est renseigné.
void main() {
  final donnees = DonneesNavigation.depuisDossier();
  final auj = DateTime(2026, 11, 23, 9);

  Magasin magasin() => Magasin({
        'personnel': [
          {'id': 'P1', 'statut': 'actif', 'nom': 'Agent Un', 'nomComplet': 'Agent Un', 'salaireBase': 100000, 'dateEmbauche': '2026-01-01', 'categorie': '', 'cnss': '', 'categorieProvisoire': true, 'cnssProvisoire': true},
          {'id': 'P2', 'statut': 'actif', 'nom': 'Agent Deux', 'nomComplet': 'Agent Deux', 'salaireBase': 100000, 'dateEmbauche': '2026-01-01', 'categorie': 'E1', 'cnss': '1'},
        ],
        'rbac': const [],
      });

  CentreNotifications centre(Magasin m, String role) => CentreNotifications(magasin: m, donnees: () => donnees, role: () => role, horloge: () => auj);
  List<AlerteNotif> lignes(CentreNotifications c) => c.collecter(detaille: true).where((a) => a.source == 'personnel_a_renseigner').toList();

  test('la notification liste ce qui manque, va aux rôles qui éditent la fiche du personnel, jamais aux autres', () {
    final m = magasin();
    final l = lignes(centre(m, 'admin'));
    expect(l, hasLength(1));
    expect(l.single.titre, 'Les choses à renseigner');
    expect(l.single.detail, contains('Agent Un (catégorie / échelon, numéro CNSS)'));
    expect(l.single.detail, isNot(contains('Agent Deux')));
    expect(lignes(centre(m, 'caissier')), isEmpty, reason: 'pas de droit d’édition de la fiche du personnel');
    expect(lignes(centre(m, 'direction')), isEmpty, reason: 'lecture seule : la matrice en force décide, aucun nom de rôle dans le code');
  });

  test('la clé suit ce qui manque ; la saisie de tout ferme la notification', () {
    final m = magasin();
    final c = centre(m, 'admin');
    final cle1 = lignes(c).single.cle;
    m.collection('personnel').mettreAJour('P1', {'cnss': '99'});
    final l2 = lignes(c);
    expect(l2.single.detail, contains('Agent Un (catégorie / échelon)'));
    expect(l2.single.cle, isNot(cle1), reason: 'un acquittement ancien ne cache pas un manque différent');
    m.collection('personnel').mettreAJour('P1', {'categorie': 'E2-1'});
    expect(lignes(c), isEmpty, reason: 'tout est renseigné : la notification se ferme');
  });
}
