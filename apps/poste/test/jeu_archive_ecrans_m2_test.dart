import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show cfbMotifArchivageJeuDemo;
import 'package:sigh_poste/donnees/magasin.dart';

import 'aide_polices.dart';
import 'm14_aide.dart';

/// Après « mettre le poste en production » (archivage du jeu de démonstration), les écrans de la clinique ne montrent AUCUN reste du jeu : ni dans la liste, ni dans la section « archivés ».
/// Les fiches restent restaurables depuis la Corbeille (`archiveesAvecJeu`). Une fiche archivée par l'UTILISATEUR, elle, reste dans la section « archivés » de son écran.
Magasin jeuLivre() => Magasin.depuisDossier(Magasin.collectionsDuJeu, 'assets/donnees/jeu');

void main() {
  setUpAll(chargerPolices);

  test('la section « archivés » ne reprend pas les fiches du jeu archivé ; la Corbeille les garde', () {
    final m = jeuLivre();
    final col = m.collection('consultations');
    final avant = col.actives.length;
    expect(avant, greaterThan(0), reason: 'le jeu livré porte des consultations');
    col.archiverTout(marques: {'_motifArchivage': cfbMotifArchivageJeuDemo, '_archivePar': 'test', '_archiveLe': '2026-11-21T08:00:00'}, estBrouillon: (_) => false);
    expect(col.actives, isEmpty);
    expect(col.archivees, isEmpty, reason: 'les restes du jeu ne paraissent plus aux écrans');
    expect(col.archiveesAvecJeu.length, avant, reason: 'la Corbeille les garde, restaurables');
    // Une fiche archivée par l'utilisateur reste visible dans « archivés ».
    final id = col.inserer({'statut': 'actif', 'type': 'Domicile', 'date': '2026-11-21'}).fiche['id'];
    col.archiver(id);
    expect(col.archivees.map((f) => f['id']), [id]);
  });

  for (final ecran in ['m2-rendezvous', 'm2-visites', 'm2-domicile']) {
    casM14('$ecran : après l\'archivage du jeu, aucune ligne ni section « archivés » du jeu', (t) async {
      final m = jeuLivre();
      for (final n in ['consultations', 'appels', 'rendezVous', 'visites']) {
        final col = m.collection(n);
        if (col.actives.isNotEmpty) {
          col.archiverTout(marques: {'_motifArchivage': cfbMotifArchivageJeuDemo, '_archivePar': 'test', '_archiveLe': '2026-11-21T08:00:00'}, estBrouillon: (_) => false);
        }
      }
      await ouvrirM14(t, m, ecran, role: 'admin');
      expect(find.textContaining('archivé'), findsNothing, reason: 'aucune section « archivés » alimentée par le jeu');
    });
  }
}
