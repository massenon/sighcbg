import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// Décision AV (23/11/2026) : sept points de collecte, réglés en base.
void main() {
  test('la semence porte les sept points de la décision, et le paramètre les déclare', () {
    expect([for (final p in qualPointsCollecte(null)) p.id], ['accueil', 'consultation', 'laboratoire', 'pharmacie', 'maternite', 'hospitalisation', 'sortie']);
    final d = definitionDeParametre(qualClePointsCollecte)!;
    expect(d.defaut, qualPointsCollecteSemence);
    expect(d.branche, isTrue, reason: 'branché le 23/11/2026 : le formulaire de collecte et les rapports lisent ce réglage');
  });

  test('une valeur réglée remplace les points ; doublons et identifiants illisibles écartés ; valeur vide ou illisible : retour à la semence', () {
    expect([for (final p in qualPointsCollecte('accueil:Accueil;accueil:Autre;Bad Id:X;sortie')) '${p.id}=${p.libelle}'], ['accueil=Accueil', 'sortie=sortie']);
    expect(qualPointsCollecte('').length, 7);
    expect(qualPointsCollecte(42).length, 7);
  });
}
