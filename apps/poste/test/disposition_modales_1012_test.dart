import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/m7/pv_fournisseurs.dart' show champsFournisseur;
import 'package:sigh_poste/modules/m9/compagnies.dart' show champsCompagnie;

/// LES DISPOSITIONS DES MODALES DU 10/12/2026 (décisions de l'utilisateur) : le code étroit et la raison sociale large sur UNE ligne (un tiers et deux tiers : six sixièmes),
/// l'empilement sur un écran étroit étant celui du formulaire (sous 600 px, chaque champ prend toute la largeur).
void main() {
  test('« Nouvelle compagnie » : Code (un tiers) et Raison sociale (deux tiers) sur une ligne ; ni médecin-conseil ni responsable comptabilité', () {
    final code = champsCompagnie.firstWhere((c) => c.nom == 'code');
    final nom = champsCompagnie.firstWhere((c) => c.nom == 'nom');
    expect([code.col, nom.col], [ColChamp.tiers, ColChamp.deuxTiers]);
    expect(code.col.colonnes + nom.col.colonnes, 6);
    expect(champsCompagnie.indexOf(nom), champsCompagnie.indexOf(code) + 1);
    final noms = [for (final c in champsCompagnie) c.nom];
    expect(noms.where((n) => n.startsWith('medecinConseil') || n.startsWith('comptabilite')), isEmpty);
    expect([for (final c in champsCompagnie) c.libelle].where((l) => l.contains('Responsable comptabilité')), isEmpty);
  });

  test('« Nouveau fournisseur » : Code fournisseur (un tiers) et Raison sociale (deux tiers) sur une ligne', () {
    final code = champsFournisseur.firstWhere((c) => c.nom == 'code');
    final nom = champsFournisseur.firstWhere((c) => c.nom == 'nom');
    expect([code.col, nom.col], [ColChamp.tiers, ColChamp.deuxTiers]);
    expect(champsFournisseur.indexOf(nom), champsFournisseur.indexOf(code) + 1);
  });
}
