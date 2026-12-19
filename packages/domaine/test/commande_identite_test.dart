import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// BB 1-2 (Direction, 23/11/2026) : l'identité d'une commande se lit dans son CONTENU (fournisseur, jour, lignes) ; le fileul numérote en `BC-<année>-P<poste>-nnnn`.
void main() {
  final l1 = {'produitId': 'P1', 'quantite': 10, 'prixUnitaire': 500};
  final l2 = {'produitId': 'P2', 'quantite': 3, 'prixUnitaire': 1200};

  test('deux commandes de même fournisseur, jour et lignes ont la même empreinte et le même identifiant, quel que soit l\'ordre des lignes', () {
    final a = commandeEmpreinte(fournisseur: 'F1', jour: '2026-11-23', lignes: [l1, l2]);
    final b = commandeEmpreinte(fournisseur: 'F1', jour: '2026-11-23', lignes: [l2, l1]);
    expect(a, b);
    expect(commandeIdContenu(a), commandeIdContenu(b));
    expect(commandeIdContenu(a), startsWith('COM'));
    expect(commandeIdContenu(a).length, 19);
  });

  test('un autre fournisseur, un autre jour, une autre quantité ou un autre prix : une autre commande', () {
    final base = commandeEmpreinte(fournisseur: 'F1', jour: '2026-11-23', lignes: [l1]);
    expect(commandeEmpreinte(fournisseur: 'F2', jour: '2026-11-23', lignes: [l1]), isNot(base));
    expect(commandeEmpreinte(fournisseur: 'F1', jour: '2026-11-24', lignes: [l1]), isNot(base));
    expect(commandeEmpreinte(fournisseur: 'F1', jour: '2026-11-23', lignes: [{...l1, 'quantite': 11}]), isNot(base));
    expect(commandeEmpreinte(fournisseur: 'F1', jour: '2026-11-23', lignes: [{...l1, 'prixUnitaire': 510}]), isNot(base));
    expect(commandeIdContenu(base), isNot(commandeIdContenu(commandeEmpreinte(fournisseur: 'F2', jour: '2026-11-23', lignes: [l1]))));
  });

  test('un même article au même prix en deux lignes vaut une ligne de quantité cumulée', () {
    final a = commandeEmpreinte(fournisseur: 'F1', jour: '2026-11-23', lignes: [{...l1, 'quantite': 4}, {...l1, 'quantite': 6}]);
    expect(a, commandeEmpreinte(fournisseur: 'F1', jour: '2026-11-23', lignes: [l1]));
  });

  test('la création pose l\'empreinte ; une commande de même contenu se retrouve, une archivée ne compte pas', () {
    final c = commandeEnregistree(
        saisie: {'fournisseur': 'F1', 'date': '2026-11-23', 'statutCommande': 'brouillon'},
        lignes: [l1],
        fournisseurs: const [],
        commandes: const [],
        jour: '2026-11-23',
        referenceSuivante: () => 'BC-2026-P1-0001');
    expect(c['empreinte'], commandeEmpreinte(fournisseur: 'F1', jour: '2026-11-23', lignes: [l1]));
    expect(commandeDeMemeContenu([c], c['empreinte'] as String), same(c));
    expect(commandeDeMemeContenu([{...c, 'statut': 'archive'}], c['empreinte'] as String), isNull);
  });

  test('la référence provisoire du fileul : BC-<année>-P<poste>-nnnn, rang suivant par poste, reconnue provisoire, jamais prise pour un rang', () {
    expect(commandeReferenceProvisoirePoste(date: '2026-11-23', poste: 'F1', commandes: const []), 'BC-2026-PF1-0001');
    final existantes = <Map<String, Object?>>[
      {'reference': 'BC-2026-PF1-0001'},
      {'reference': 'BC-2026-PF1-0002'},
      {'reference': 'BC-2026-PF2-0007'},
      {'reference': 'BC-2025-PF1-0009'},
      {'reference': 'BC-2026-0004'},
    ];
    expect(commandeReferenceProvisoirePoste(date: '2026-11-23', poste: 'F1', commandes: existantes), 'BC-2026-PF1-0003');
    expect(commandeReferenceProvisoirePoste(date: '2026-11-23', poste: 'F2', commandes: existantes), 'BC-2026-PF2-0008');
    expect(commandeReferenceProvisoire('BC-2026-PF1-0003'), isTrue);
    expect(commandeAnneeProvisoire('BC-2026-PF1-0003'), 2026);
    expect(commandeReferenceProvisoire('BC-2026-0004'), isFalse);
    expect(commandeReferenceProvisoire('BC-2026-PROV-AB'), isTrue);
    // Les provisoires ne comptent pas dans le rang définitif minimal.
    expect(commandeRangMinimalDefinitif(2026, ['BC-2026-0004', 'BC-2026-PF1-0009']), 5);
  });

  test('à l\'écran et à l\'impression, la référence provisoire se dit provisoire', () {
    expect(commandeReferenceAffichee('BC-2026-PF1-0003'), 'BC-2026-PF1-0003 (provisoire)');
    expect(commandeReferenceAffichee('BC-2026-0004'), 'BC-2026-0004');
  });
}
