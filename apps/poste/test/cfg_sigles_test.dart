import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';
import 'm14_aide.dart';

/// La règle « sigle unique » vue de l'ÉCRAN (types de pièces certifiantes) : un doublon est refusé et nommé, une collision n'empêche pas d'enregistrer
/// mais INFORME et attribue CMA-1, « Résoudre les collisions » ne touche jamais un type déjà utilisé par une pièce délivrée.
/// Les règles elles-mêmes sont testées dans packages/domaine/test/sigle_unique_test.dart.
void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  Future<void> creer(WidgetTester t, String sigle, String libelle, String direction) async {
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Nouveau type de pièce'));
    await saisir(t, 'sigle', sigle);
    await saisir(t, 'libelle', libelle);
    await saisir(t, 'direction', direction);
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Créer'));
  }

  casM14('collision à l’enregistrement : l’utilisateur est INFORMÉ, le type est créé avec le sigle suivant libre CMA-1', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-types-piece');
    final avant = m.collection('typesPiece').toutes.length;
    await creer(t, 'CMA', 'Certificat de test sigle', 'DM');
    expect(find.text('Sigle déjà utilisé : « CMA-1 » attribué.'), findsOneWidget);
    expect(find.textContaining('Le sigle CMA est déjà utilisé par'), findsOneWidget);
    expect(find.textContaining('ce nouvel élément recevra le sigle CMA-1'), findsOneWidget);
    final f = m.collection('typesPiece').toutes.firstWhere((x) => x['libelle'] == 'Certificat de test sigle');
    expect(f['sigle'], 'CMA-1');
    expect(m.collection('typesPiece').toutes.length, avant + 1);
    await t.pump(const Duration(seconds: 12));
  });

  casM14('second sigle identique : CMA-2 (jamais réutilisé, archivé compris)', (t) async {
    final m = magasinM14();
    m.collection('typesPiece').inserer({'statut': 'archive', 'sigle': 'CMA-1', 'libelle': 'Ancien archivé', 'direction': 'DM'}, prefixe: 'TPC');
    await ouvrirM14(t, m, 'cfg-types-piece');
    await creer(t, 'cma', 'Autre certificat', 'DM');
    final f = m.collection('typesPiece').toutes.firstWhere((x) => x['libelle'] == 'Autre certificat');
    expect(f['sigle'], 'cma-2');
    await t.pump(const Duration(seconds: 12));
  });

  casM14('doublon (même sigle, même nom, même direction) : refus nommé SIGLE_DOUBLON, rien n’est écrit', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-types-piece');
    final avant = m.collection('typesPiece').toutes.length;
    await creer(t, 'cma', 'CERTIFICAT MEDICAL D’ACCOUCHEMENT', 'DG/DE');
    expect(find.textContaining('Enregistrement refusé : ce type de pièce existe déjà.'), findsOneWidget);
    expect(find.textContaining('SIGLE_DOUBLON'), findsOneWidget);
    expect(find.textContaining('Modifiez la fiche existante ou archivez-la.'), findsOneWidget);
    expect(m.collection('typesPiece').toutes.length, avant);
    await t.pump(const Duration(seconds: 12));
  });

  casM14('« Résoudre les collisions » : les types non utilisés reçoivent CMA-1 et CMD-1, journalisé ; le bouton disparaît', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-types-piece');
    expect(find.text('collision'), findsNWidgets(4));
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Résoudre les collisions'));
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Ré-attribuer les sigles'));
    final sigles = [for (final x in m.collection('typesPiece').actives) '${x['sigle']}'];
    expect(sigles.where((s) => s == 'CMA').length, 1);
    expect(sigles.where((s) => s == 'CMD').length, 1);
    expect(sigles, containsAll(['CMA-1', 'CMD-1']));
    expect(find.text('collision'), findsNothing);
    expect(find.widgetWithText(BoutonSigh, 'Résoudre les collisions'), findsNothing);
    expect(m.collection('audit').toutes.any((a) => '${a['action']}' == 'Résolution des collisions de sigles'), isTrue);
    await t.pump(const Duration(seconds: 15));
  });

  casM14('un type déjà utilisé par une pièce délivrée GARDE son sigle', (t) async {
    final m = magasinM14();
    final types = m.collection('typesPiece').actives;
    final apt = types.firstWhere((x) => x['libelle'] == 'Certificat médical d’aptitude');
    final acc = types.firstWhere((x) => x['libelle'] == 'Certificat médical d’accouchement');
    m.collection('pieces').inserer({'statut': 'actif', 'typeId': apt['id'], 'sigle': 'CMA', 'libelle': apt['libelle'], 'annee': 2026}, prefixe: 'PCE');
    await ouvrirM14(t, m, 'cfg-types-piece');
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Résoudre les collisions'));
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Ré-attribuer les sigles'));
    expect(m.collection('typesPiece').parId(apt['id'])!['sigle'], 'CMA', reason: 'utilisé : jamais renuméroté');
    expect(m.collection('typesPiece').parId(acc['id'])!['sigle'], 'CMA-1');
    await t.pump(const Duration(seconds: 15));
  });

  casM14('geste réservé DISTINCT (23/11/2026) : l’administrateur qui écrit sur l’écran mais dont la fiche de droits retire `sigles_resoudre_collisions` ne voit PAS le bouton ; la création reste ouverte', (t) async {
    final m = magasinM14();
    m.collection('rbac').inserer({'id': 'RBAC-SIGLES', 'role': 'admin', 'statut': 'actif', 'droitsGestes': {'sigles_resoudre_collisions': false}});
    await ouvrirM14(t, m, 'cfg-types-piece');
    expect(find.widgetWithText(BoutonSigh, 'Nouveau type de pièce'), findsOneWidget, reason: 'le droit d’écrire sur l’écran demeure');
    expect(find.widgetWithText(BoutonSigh, 'Résoudre les collisions'), findsNothing);
    expect(find.text('collision'), findsNWidgets(4), reason: 'la pastille reste');
  });

  casM14('geste réservé : à l’origine, la Direction et l’administrateur le détiennent (réattribuable à la fiche de rôle)', (t) async {
    final g = DroitsGestes(fiches: const []);
    expect(g.peut('admin', gesteSiglesResoudreCollisions), isTrue);
    expect(g.peut('direction', gesteSiglesResoudreCollisions), isTrue);
    expect(g.peut('comptable', gesteSiglesResoudreCollisions), isFalse);
    expect(DroitsGestes(fiches: [{'role': 'comptable', 'droitsGestes': {'sigles_resoudre_collisions': true}}]).peut('comptable', gesteSiglesResoudreCollisions), isTrue);
  });

  casM14('droits : en lecture seule, « Résoudre les collisions » est ABSENT', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-types-piece', role: 'admin', donnees: donneesLectureSeule('admin', 'cfg-types-piece'));
    expect(find.widgetWithText(BoutonSigh, 'Résoudre les collisions'), findsNothing);
    expect(find.text('collision'), findsNWidgets(4), reason: 'la pastille reste, avec son explication au détail');
  });
}
