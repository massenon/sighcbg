// Le dossier des scans par défaut sous « Documents » (demande de l'utilisateur, 11/12/2026) : un poste neuf y démarre ; un poste dont l'ancien dossier tient des scans
// y démarre encore et les recopie (copie vérifiée) ; le témoin fait démarrer ensuite sur le nouveau ; « Documents » synchronisé en ligne ou absent : rien ne bouge.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/documents/dossier_scans.dart';

void main() {
  late Directory racine;
  late String ancien;
  setUp(() {
    racine = Directory.systemTemp.createTempSync('sigh-scans-');
    ancien = '${racine.path}/donnees/scans';
    Directory('${racine.path}/Documents').createSync();
    DossierScans.documents = () => '${racine.path}/Documents';
  });
  tearDown(() {
    DossierScans.reinitialiser();
    racine.deleteSync(recursive: true);
  });

  String sousDocuments() => '${racine.path}/Documents${Platform.pathSeparator}${DossierScans.nomDossier}${Platform.pathSeparator}scans';

  test('le nom du dossier vient du nom de l’application, jamais du sigle modifiable', () {
    expect(DossierScans.nomDossier, startsWith('SIGH-'));
  });

  test('poste neuf (ancien dossier vide ou absent) : la mère démarre sous Documents, rien à recopier', () {
    final c = DossierScans.choisir(ancien);
    expect(c.demarrage, sousDocuments());
    expect(c.aMigrerVers, isNull);
    expect(Directory(sousDocuments()).existsSync(), isTrue);
  });

  test('ancien dossier qui tient des scans : la mère démarre dessus et les recopie ; après le témoin, elle démarre sous Documents', () {
    Directory(ancien).createSync(recursive: true);
    File('$ancien/2026-11-11_ARR_0042.pdf').writeAsBytesSync([1, 2, 3]);
    final c = DossierScans.choisir(ancien);
    expect(c.demarrage, ancien, reason: 'rien n’est perdu si la copie échoue');
    expect(c.aMigrerVers, sousDocuments());
    DossierScans.marquerDeplace(ancien, sousDocuments(), DateTime(2026, 12, 11));
    expect(File('$ancien/${DossierScans.temoin}').readAsStringSync(), contains(sousDocuments()));
    expect(File('$ancien/2026-11-11_ARR_0042.pdf').existsSync(), isTrue, reason: 'l’ancien dossier est conservé (RG-14)');
    final apres = DossierScans.choisir(ancien);
    expect(apres.demarrage, sousDocuments());
    expect(apres.aMigrerVers, isNull);
  });

  test('« Documents » redirigé vers OneDrive, ou introuvable : l’ancien dossier reste celui des scans (données de santé jamais envoyées en ligne)', () {
    final od = Directory('${racine.path}/OneDrive - Clinique/Documents')..createSync(recursive: true);
    DossierScans.documents = () => od.path;
    expect(DossierScans.choisir(ancien), (demarrage: ancien, aMigrerVers: null));
    DossierScans.documents = () => null;
    expect(DossierScans.choisir(ancien), (demarrage: ancien, aMigrerVers: null));
  });
}
