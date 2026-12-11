// LES CARTES SAISIES À LA CAISSE, À VÉRIFIER (décisions de l'utilisateur du 10/12/2026) : la notification de chaque poste, sans nom (F5). Vecteurs : test/vecteurs/ass_notification_caisse.json.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

void main() {
  final v = lireVecteurs('ass_notification_caisse');
  test('le nombre de cartes à vérifier : actives, non closes, marquées', () {
    expect(assNombreCartesAVerifier(liste(v['couvertures'])), v['nombreAttendu']);
  });
  for (final c in liste(v['libelles'])) {
    test('libellé : ${c['attendu']}', () {
      final n = assNotificationCartesAVerifier(nombre: c['nombre']! as int, le: '2026-12-10T09:00:00.000');
      expect(n['libelle'], c['attendu']);
      expect(n['poste'], 'editeurs:m9-assures');
      expect(ecranDuPosteEditeurs(n['poste']), ecranAssuresCartes);
      expect((n['filtreLien']! as Map)['nom'], filtreCartesAVerifier);
      // F5 : la notification ne nomme personne (aucun nom de patient ni d'agent n'y entre).
      expect(notifRefusNominative(n, const ['ESSAI-NOM', 'Prénom-Essai', 'Caissier-Essai']), isNull);
    });
  }
  for (final c in liste(v['actions'])) {
    test('${c['nom']}', () {
      expect(assActionNotifCartes(nombre: c['nombre']! as int, existante: (c['existante'] as Map?)?.cast<String, Object?>()), c['attendu']);
    });
  }
}
