// LE GROUPE DE TAXE DE LA PRESTATION (Configuration v2, 07/12/2026) : vide par défaut (en attente du comptable) ; réglé, il l'emporte sur la table par catégorie et sur
// le groupe global. Une ligne déjà figée garde son groupe.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  const parCategorie = {'acte': 'B'};

  test('la prestation l’emporte sur la catégorie et sur le groupe global', () {
    final l = ligneSaisie(nature: 'acte', designation: 'Échographie', quantite: 1, prixUnitaire: 10000, groupeTaxePrestation: 'e');
    expect(l[mecefChampGroupePrestation], 'E');
    expect(mecefGroupeTaxeDeLigne(l, parCategorie, 'A'), 'E');
  });

  test('sans groupe de prestation : la table par catégorie, puis le groupe global (règle du 06/12 inchangée)', () {
    final l = ligneSaisie(nature: 'acte', designation: 'Échographie', quantite: 1, prixUnitaire: 10000);
    expect(l.containsKey(mecefChampGroupePrestation), isFalse, reason: 'aucun groupe n’est inventé');
    expect(mecefGroupeTaxeDeLigne({...l, 'categorie': 'acte'}, parCategorie, 'A'), 'B');
    expect(mecefGroupeTaxeDeLigne(const {'nature': 'libre', 'categorie': 'autre'}, parCategorie, 'A'), 'A');
    expect(mecefGroupeTaxeDeLigne(const {'nature': 'libre', 'categorie': 'autre'}, parCategorie, ''), '');
  });

  test('une ligne figée garde son groupe, même si la prestation change ensuite', () {
    expect(mecefGroupeTaxeDeLigne({'groupeTaxe': 'C', mecefChampGroupePrestation: 'E', 'categorie': 'acte'}, parCategorie, 'A'), 'C');
  });

  test('la fiche tarifée : vide ou absente = non réglé', () {
    expect(mecefGroupeTaxeDePrestation(null), isNull);
    expect(mecefGroupeTaxeDePrestation({'code': 'X'}), isNull);
    expect(mecefGroupeTaxeDePrestation({'code': 'X', 'groupeTaxe': ' '}), isNull);
    expect(mecefGroupeTaxeDePrestation({'code': 'X', 'groupeTaxe': 'b'}), 'B');
  });

  test('l’émission fige le groupe de la prestation sur la ligne', () {
    final r = emettreFacture(
      patient: const {'id': 'P1', 'code': 'E/1', 'nom': 'ESSAI', 'prenom': 'Un'},
      lignes: [ligneSaisie(nature: 'acte', designation: 'Échographie', quantite: 1, prixUnitaire: 10000, groupeTaxePrestation: 'E')],
      dateRepartition: '2026-12-07',
      dateFacture: '2026-12-07',
      type: 'externe',
      mode: 'especes',
      rangDebut: 0,
      groupesTaxeParCategorie: parCategorie,
      groupeTaxeDefaut: 'A',
    );
    final lignes = [for (final p in r.pieces) ...(p['lignes'] as List).cast<Map>()];
    expect(lignes.single['groupeTaxe'], 'E');
  });
}
