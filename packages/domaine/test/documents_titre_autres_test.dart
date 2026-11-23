// Le type « Autres » et le titre du document (Direction, 23/11/2026) : « Autres » est toujours la dernière option, le titre est obligatoire pour lui,
// facultatif sinon, et s'affiche à la place du nom de fichier quand il est renseigné.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  test('« Autres » est la dernière option du référentiel semé, et un type propre ne passe jamais après lui', () {
    expect(patTypesDocument.last, patTypeDocumentAutres);
    expect(patTypesDocument.where((t) => t == 'Autres'), hasLength(1));
    expect(patTypesDocumentOrdonnes(['Autres', 'Ordonnance', 'Facture']), ['Ordonnance', 'Facture', 'Autres']);
    expect(patTypesDocumentOrdonnes(['Ordonnance']), ['Ordonnance', 'Autres'], reason: '« Autres » est toujours proposé');
  });

  test('« Autres » est lisible par un profil clinique : il a une catégorie sensible déclarée', () {
    expect(docCategoriesDesTypes.containsKey('Autres'), isTrue);
    expect(docPeutLire((c) => c == 'notes_consultation', 'Autres'), isTrue);
  });

  test('titre obligatoire pour « Autres », facultatif pour les autres types ; le refus est nommé', () {
    expect(patTitreDocumentRequis('Autres'), isTrue);
    expect(patTitreDocumentRequis('Ordonnance'), isFalse);
    final r = patRefusTitreDocument('Autres', '   ');
    expect(r?.code, 'TITRE_DOCUMENT_REQUIS');
    expect(r?.geste, isNotEmpty);
    expect(patRefusTitreDocument('Autres', 'Lettre du médecin référent'), isNull);
    expect(patRefusTitreDocument('Ordonnance', ''), isNull);
  });

  test('le titre remplace le nom du fichier à l’affichage ; sans titre, le nom du fichier ; sans fichier, le type', () {
    expect(patTitreAffiche({'titre': ' Radio du genou ', 'fichier': 'scan01.pdf', 'type': 'Autres'}), 'Radio du genou');
    expect(patTitreAffiche({'titre': '', 'fichier': 'scan01.pdf', 'type': 'Ordonnance'}), 'scan01.pdf');
    expect(patTitreAffiche({'type': 'Ordonnance'}), 'Ordonnance');
  });
}
