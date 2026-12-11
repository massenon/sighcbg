import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/shell/centre_notifications.dart';

import 'm14_aide.dart';

/// Direction, 23/11/2026 : un agent sans catégorie ni numéro CNSS reste « à renseigner » ET une notification « Les choses à renseigner » le signale, aux rôles qui peuvent
/// MODIFIER la fiche du personnel ; elle se met à jour à chaque saisie et se ferme quand tout est renseigné.
/// Direction, 08/12/2026 : JAMAIS de liste nominative dans une notification — le texte ne porte que le COMPTE ; « Voir » ouvre la liste du personnel filtrée (qui et quoi).
void main() {
  final donnees = DonneesNavigation.depuisDossier();
  final auj = DateTime(2026, 11, 23, 9);

  // Données fictives : aucun nom réel.
  List<Map<String, Object?>> personnel() => [
        {'id': 'P1', 'statut': 'actif', 'matricule': 'T-001', 'nom': 'Agent Un', 'nomComplet': 'Agent Un', 'salaireBase': 100000, 'dateEmbauche': '2026-01-01', 'categorie': '', 'cnss': '', 'categorieProvisoire': true, 'cnssProvisoire': true},
        {'id': 'P2', 'statut': 'actif', 'matricule': 'T-002', 'nom': 'Agent Deux', 'nomComplet': 'Agent Deux', 'salaireBase': 100000, 'dateEmbauche': '2026-01-01', 'categorie': 'E1', 'cnss': '1'},
      ];
  Magasin magasin() => Magasin({'personnel': personnel(), 'rbac': const []});

  CentreNotifications centre(Magasin m, String role) => CentreNotifications(magasin: m, donnees: () => donnees, role: () => role, horloge: () => auj);
  List<AlerteNotif> lignes(CentreNotifications c) => c.collecter(detaille: true).where((a) => a.source == 'personnel_a_renseigner').toList();

  test('le texte ne porte que le COMPTE, jamais un nom ; la notification va aux rôles qui éditent la fiche du personnel', () {
    final m = magasin();
    final l = lignes(centre(m, 'admin'));
    expect(l, hasLength(1));
    expect(l.single.titre, 'Les choses à renseigner');
    expect(l.single.detail, '1 agent à compléter');
    for (final interdit in ['Agent Un', 'Agent Deux', 'CNSS', 'catégorie', ':']) {
      expect(l.single.detail, isNot(contains(interdit)), reason: 'aucune liste nominative ni détail des champs dans une notification');
    }
    expect(l.single.lien, 'm10-personnel');
    expect(l.single.filtreLien, filtrePersonnelARenseigner, reason: '« Voir » ouvre la liste filtrée');
    expect(lignes(centre(m, 'caissier')), isEmpty, reason: 'pas de droit d’édition de la fiche du personnel');
    expect(lignes(centre(m, 'direction')), isEmpty, reason: 'lecture seule : la matrice en force décide, aucun nom de rôle dans le code');
  });

  test('pluriel accordé : « N agents à compléter »', () {
    final m = magasin();
    m.collection('personnel').mettreAJour('P2', {'cnss': ''});
    expect(lignes(centre(m, 'admin')).single.detail, '2 agents à compléter');
  });

  test('la clé suit ce qui manque ; la saisie de tout ferme la notification (recalculée à chaque collecte : rien de stocké)', () {
    final m = magasin();
    final c = centre(m, 'admin');
    final cle1 = lignes(c).single.cle;
    m.collection('personnel').mettreAJour('P1', {'cnss': '99'});
    final l2 = lignes(c);
    expect(l2.single.detail, '1 agent à compléter');
    expect(l2.single.cle, isNot(cle1), reason: 'un acquittement ancien ne cache pas un manque différent');
    m.collection('personnel').mettreAJour('P1', {'categorie': 'E2-1'});
    expect(lignes(c), isEmpty, reason: 'tout est renseigné : la notification se ferme');
    expect(m.collection('notifications').toutes, isEmpty, reason: 'la notification n’est jamais écrite en base');
  });

  testWidgets('« Voir » ouvre la liste du personnel filtrée sur les agents à compléter ; le filtre se retire', (t) async {
    final m = magasin();
    await ouvrirM14(t, m, 'cfg-sonorisation', horloge: auj);
    await toucherM14(t, find.byKey(const Key('barre-cloche')));
    final cle = lignes(centre(m, 'admin')).single.cle;
    expect(find.text('1 agent à compléter'), findsOneWidget);
    expect(find.textContaining('Agent Un'), findsNothing, reason: 'aucun nom dans le centre de notifications');
    await toucherM14(t, find.byKey(Key('notif-voir:$cle')));
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.textContaining('Agent Un'), findsWidgets, reason: 'l’agent à compléter est listé');
    expect(find.textContaining('Agent Deux'), findsNothing, reason: 'l’agent complet est filtré');
    expect(find.text('Agents à compléter'), findsWidgets, reason: 'le filtre posé se lit dans la barre');
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('ouvert sans « Voir », le personnel liste tout le monde', (t) async {
    await ouvrirM14(t, magasin(), 'm10-personnel', horloge: auj);
    expect(find.textContaining('Agent Un'), findsWidgets);
    expect(find.textContaining('Agent Deux'), findsWidgets);
    expect(FiltreDeLien.consommer('m10-personnel', filtrePersonnelARenseigner.$1), isNull);
    await t.pump(const Duration(seconds: 10));
  });
}
