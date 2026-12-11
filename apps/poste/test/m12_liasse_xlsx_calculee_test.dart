// M12, 11/12/2026 : (1) sans liasse déposée, les écrans de la liasse affichent les états CALCULÉS depuis le journal avec la mention « calculé depuis le journal, non déposé »
// (au lieu de s'arrêter sur « aucune liasse importée ») ; (2) l'administrateur détient d'origine le geste d'import, voit la commande de téléversement et importe un CLASSEUR EXCEL
// (.xlsx) au gabarit ; le compte de résultat le cite ensuite. Le classeur est construit dans le test (données fictives du document de démonstration, code et résultat changés).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/import/classeur_xlsx.dart';
import 'package:sigh_poste/import/selecteurs_import.dart';

import 'aide_nettoyage.dart';
import 'aide_polices.dart';
import 'm14_aide.dart';

void main() {
  setUpAll(chargerPolices);
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('sigh-liasse-xlsx-'));
  tearDown(() {
    SelecteursImport.reinitialiser();
    supprimerTemp(tmp);
  });

  /// Un magasin SANS aucun document fiscal.
  Magasin sansDocument() {
    final m = magasinM14();
    m.collection(colDocumentsFiscaux).remplacerContenu(const []);
    return m;
  }

  /// Le classeur .xlsx d'une liasse fictive : le document de démonstration rendu au gabarit, code, date de dépôt et résultat net changés.
  String classeurLiasse() {
    final doc = (jsonDecode(File('tool/donnees/liasse_2025_demo.json').readAsStringSync()) as Map).cast<String, Object?>();
    final dep = (doc['DEPOT'] as Map)..['code'] = 'XLSX-TEST'..['dateDepot'] = '2026-05-15'..remove('demonstration');
    dep['source'] = 'Classeur fictif du test';
    for (final l in (doc['RESULTAT'] as List).cast<Map>()) {
      if (l['ref'] == 'XI') l['n'] = 7654321;
    }
    final octets = ecrireClasseur([for (final f in docFiscalVersFeuilles(doc)) FeuilleXlsx(f.nom, f.lignes)]);
    final f = File('${tmp.path}/liasse.xlsx')..writeAsBytesSync(octets);
    return f.path;
  }

  casM14('l’administrateur détient d’origine le geste : la commande de téléversement (.xlsx ou JSON) et les modèles sont là', (t) async {
    final m = sansDocument();
    await ouvrirM14(t, m, 'm12-liasse-import'); // rôle admin
    expect(find.byKey(const Key('liasse:fichier')), findsOneWidget);
    expect(find.byKey(const Key('liasse:parcourir')), findsOneWidget);
    expect(find.byKey(const Key('liasse:verifier')), findsOneWidget);
    expect(find.text('Fichier à téléverser (.xlsx ou .json)'), findsWidgets, reason: 'le libellé et l’indication du champ');
    expect(find.byKey(const Key('liasse:lecture')), findsNothing, reason: 'pas de lecture seule pour qui détient le geste');
    // Le modèle .xlsx s'enregistre par le sélecteur commun ; c'est un classeur lisible, au gabarit, qui porte sa feuille d'instructions.
    String? nom;
    Uint8List? octets;
    SelecteursImport.enregistrer = (n, o) async {
      nom = n;
      octets = o;
      return '${tmp.path}/$n';
    };
    await toucherM14(t, find.byKey(const Key('liasse:modele-liasse')));
    expect(nom, 'modele-liasse-fiscale.xlsx');
    final feuilles = lireClasseur(octets!);
    expect([for (final f in feuilles) f.nom], [docFiscalFeuilleInstructions, ...docFiscalEntetesLiasse.keys]);
  });

  casM14('importer un classeur .xlsx au gabarit : vérifié, aperçu, importé en version datée ; le compte de résultat le cite', (t) async {
    final m = sansDocument();
    await ouvrirM14(t, m, 'm12-liasse-import');
    await t.enterText(find.byKey(const Key('liasse:fichier')), classeurLiasse());
    await t.pump();
    await toucherM14(t, find.byKey(const Key('liasse:verifier')));
    expect(find.byKey(const Key('liasse:refus')), findsNothing);
    expect(find.byKey(const Key('liasse:resume')), findsOneWidget);
    expect(find.textContaining('liasse de l’exercice 2025'), findsOneWidget);
    expect(find.byKey(const Key('liasse:apercu')), findsOneWidget);
    expect(find.textContaining('code XLSX-TEST'), findsOneWidget);
    expect(m.collection(colDocumentsFiscaux).toutes, isEmpty, reason: 'vérifier n’écrit rien');
    await toucherM14(t, find.byKey(const Key('liasse:importer')));
    expect(find.byKey(const Key('liasse:ok')), findsOneWidget);
    final fiche = m.collection(colDocumentsFiscaux).toutes.single;
    expect([fiche['genre'], fiche['exercice'], fiche['dateEffet'], fiche['source']], [docFiscalLiasse, 2025, '2026-05-15', 'Classeur fictif du test']);
    expect('${fiche['importePar']}', isNotEmpty);
    expect(DocumentsFiscaux.importee(docFiscalLiasse), isTrue);

    await ouvrirM14(t, m, 'm12-compte-resultat');
    expect(find.byKey(const Key('feuillet:calcule')), findsNothing, reason: 'une liasse est déposée : le dépôt est cité');
    expect(find.textContaining(money(7654321, avecDevise: false)), findsWidgets, reason: 'le résultat net déposé (XI) du classeur importé');
    expect(find.textContaining('liasse XLSX-TEST'), findsWidgets);
  });

  casM14('un classeur hors gabarit ou un format inattendu est REFUSÉ en le nommant ; rien n’est écrit', (t) async {
    final m = sansDocument();
    await ouvrirM14(t, m, 'm12-liasse-import');
    final hors = File('${tmp.path}/autre.xlsx')..writeAsBytesSync(ecrireClasseur([const FeuilleXlsx('Feuil1', [['a', 'b'], [1, 2]])]));
    await t.enterText(find.byKey(const Key('liasse:fichier')), hors.path);
    await toucherM14(t, find.byKey(const Key('liasse:verifier')));
    expect(find.textContaining('GABARIT_INCONNU'), findsOneWidget);
    final casse = File('${tmp.path}/casse.xlsx')..writeAsStringSync('pas un zip');
    await t.enterText(find.byKey(const Key('liasse:fichier')), casse.path);
    await toucherM14(t, find.byKey(const Key('liasse:verifier')));
    expect(find.textContaining('CLASSEUR_ILLISIBLE'), findsOneWidget);
    final pdf = File('${tmp.path}/liasse.pdf')..writeAsStringSync('%PDF');
    await t.enterText(find.byKey(const Key('liasse:fichier')), pdf.path);
    await toucherM14(t, find.byKey(const Key('liasse:verifier')));
    expect(find.textContaining('FORMAT_NON_PRIS_EN_CHARGE'), findsOneWidget);
    expect(find.byKey(const Key('liasse:importer')), findsNothing);
    expect(m.collection(colDocumentsFiscaux).toutes, isEmpty);
  });

  casM14('sans liasse déposée : compte de résultat, flux et états financiers sont CALCULÉS depuis le journal, avec la mention ; jamais « aucune liasse importée »', (t) async {
    final m = sansDocument();
    await ouvrirM14(t, m, 'm12-compte-resultat');
    expect(find.byKey(const Key('feuillet:calcule')), findsOneWidget);
    expect(find.textContaining(cpcMentionCalculee), findsWidgets);
    expect(find.textContaining('n’est encore importée'), findsNothing);
    expect(find.text('XB'), findsWidgets, reason: 'le formulaire a ses lignes (gabarit) même sans dépôt');

    await ouvrirM14(t, m, 'm12-flux-tresorerie');
    expect(find.byKey(const Key('feuillet:calcule')), findsOneWidget);
    expect(find.textContaining('contrôle de cohérence'), findsWidgets, reason: 'le contrôle « variation calculée = clôture − ouverture » (ou « non calculable ») est dit');

    await ouvrirM14(t, m, 'm12-etats-financiers');
    expect(find.byKey(const Key('etats:calcule')), findsOneWidget);
    expect(find.textContaining(cpcMentionCalculee), findsWidgets);
  });

  casM14('sans classeur : l’exercice de référence montre l’exercice précédent calculé, ou dit quoi faire et qui le peut', (t) async {
    final m = sansDocument();
    await ouvrirM14(t, m, 'm12-baseline-2025');
    final calcule = find.byKey(const Key('baseline:calcule')).evaluate().isNotEmpty;
    final vide = find.byKey(const Key('baseline:vide')).evaluate().isNotEmpty;
    expect(calcule || vide, isTrue);
    expect(find.textContaining('Import de la liasse fiscale'), findsWidgets);
    expect(find.textContaining('Importer ou archiver la liasse fiscale déposée'), findsWidgets, reason: 'le geste réservé est nommé');
  });

  casM14('entreprise nouvelle : le réglage daté « Premier exercice » fait dire « aucune référence » à l’exercice de référence, et le bilan d’ouverture explique la saisie unique', (t) async {
    final m = sansDocument();
    final col = m.collection(parCollectionParametres);
    for (final f in [
      {'id': 'test-pe-1', 'cle': cpcClePremierExercice, 'famille': 'comptabilite', 'type': 'booleen', 'valeur': true, 'dateEffet': '2026-01-01', 'version': 99, 'statut': 'actif'},
      {'id': 'test-pe-2', 'cle': cpcClePremierExerciceDebut, 'famille': 'comptabilite', 'type': 'texte', 'valeur': '2026-01-01', 'dateEffet': '2026-01-01', 'version': 99, 'statut': 'actif'},
    ]) {
      col.ajouterSansJournal(f);
    }
    await ouvrirM14(t, m, 'm12-baseline-2025');
    expect(find.byKey(const Key('baseline:premier')), findsOneWidget);
    expect(find.textContaining(cpcMentionPremierExercice), findsOneWidget);
    expect(find.byKey(const Key('baseline:calcule')), findsNothing, reason: 'aucune référence : ni calcul, ni liasse vide');
    await ouvrirM14(t, m, 'm12-ouverture');
    expect(find.byKey(const Key('ouverture:premier')), findsOneWidget);
  });
}
