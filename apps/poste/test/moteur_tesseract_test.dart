// Le moteur OCR LOCAL Tesseract (décision T du 23/11/2026) : détection, lancement en processus (lanceur FAUX : aucun processus sous flutter test), lecture de la sortie TSV, lecture
// ACTIVE d'office quand le moteur est là, désactivée et dite sinon. La qualité d'un vrai Tesseract n'est pas éprouvée ici.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/documents/moteur_tesseract.dart';
import 'package:sigh_poste/documents/ocr_poste.dart';
import 'package:sigh_poste/documents/service_fichiers.dart';
import 'package:sigh_sync/sigh_sync.dart';

import 'aide_nettoyage.dart';
import 'documents_scans_test.dart' show courrier, magasin, png;

const tsv = 'level\tpage_num\tblock_num\tpar_num\tline_num\tword_num\tleft\ttop\twidth\theight\tconf\ttext\n'
    '1\t1\t0\t0\t0\t0\t0\t0\t100\t100\t-1\t\n'
    '5\t1\t1\t1\t1\t1\t0\t0\t10\t10\t96.5\tOrdonnance\n'
    '5\t1\t1\t1\t1\t2\t0\t0\t10\t10\t90\t:\n'
    '5\t1\t1\t1\t2\t1\t0\t0\t10\t10\t80\tamoxicilline\n'
    '5\t1\t2\t1\t1\t1\t0\t0\t10\t10\t-1\t\n'
    '5\t1\t2\t1\t1\t2\t0\t0\t10\t10\t70\tRevoir\n';

void main() {
  late Directory tmp;
  late StockFichiers stock;
  final lanceurOrigine = MoteurTesseract.lanceur;
  final existeOrigine = MoteurTesseract.fichierExiste;
  final progOrigine = MoteurTesseract.dossierProgramme;
  final regleOrigine = MoteurTesseract.cheminRegle;
  final appels = <List<String>>[];

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('sigh-poste-tess-');
    stock = StockFichiers('${tmp.path}/scans');
    appels.clear();
    MoteurTesseract.dossierProgramme = () => r'C:\SIGH';
    MoteurTesseract.cheminRegle = () => null;
    MoteurTesseract.fichierExiste = (c) => true;
    MoteurTesseract.lanceur = (exe, args, delai) async {
      appels.add([exe, ...args]);
      if (args.contains('--version')) return (code: 0, sortie: '', erreur: 'tesseract v5.4.0.20240606\n leptonica-1.84');
      return (code: 0, sortie: tsv, erreur: '');
    };
  });
  tearDown(() {
    MoteurTesseract.lanceur = lanceurOrigine;
    MoteurTesseract.fichierExiste = existeOrigine;
    MoteurTesseract.dossierProgramme = progOrigine;
    MoteurTesseract.cheminRegle = regleOrigine;
    supprimerTemp(tmp);
  });

  group('lecture de la sortie TSV', () {
    test('mots niveau 5 seulement, lignes et paragraphes respectés, confiance de 0 à 1 (les -1 sont ignorés)', () {
      final r = MoteurTesseract.lireTsv(tsv);
      expect(r.texte, 'Ordonnance :\namoxicilline\n\nRevoir');
      expect(r.mots.map((m) => m.mot), ['Ordonnance', ':', 'amoxicilline', 'Revoir']);
      expect(r.mots.first.confiance, closeTo(0.965, 1e-9));
    });
    test('sortie vide ou sans mot : texte vide (le domaine refuse alors AUCUN_TEXTE)', () {
      expect(MoteurTesseract.lireTsv('').texte, '');
    });
  });

  group('détection', () {
    test('absent : pas de moteur, la raison nomme le chemin attendu et dit de réinstaller', () async {
      MoteurTesseract.fichierExiste = (c) => false;
      final d = await MoteurTesseract.detecter();
      expect(d.moteur, isNull);
      expect(d.raison, allOf(contains('Tesseract'), contains('pas installé'), contains(r'C:\SIGH')));
      expect(appels, isEmpty, reason: 'aucun processus quand le moteur est absent');
    });
    test('présent à {app}\\ocr\\tesseract.exe : version lue, langues fra et eng, chemin réglé prioritaire', () async {
      final d = await MoteurTesseract.detecter();
      expect(d.moteur!.version, '5.4.0.20240606');
      expect(d.moteur!.langues, ['fra', 'eng']);
      expect(appels.single.first, contains('ocr'));
      MoteurTesseract.cheminRegle = () => r'D:\outils\tesseract.exe';
      appels.clear();
      await MoteurTesseract.detecter();
      expect(appels.single.first, r'D:\outils\tesseract.exe');
    });
    test('données de langue absentes ou moteur qui ne démarre pas : pas de moteur, raison dite', () async {
      MoteurTesseract.fichierExiste = (c) => c.endsWith('.exe');
      expect((await MoteurTesseract.detecter()).raison, contains('données de langue'));
      MoteurTesseract.fichierExiste = (c) => true;
      MoteurTesseract.lanceur = (e, a, d) async => (code: -1, sortie: '', erreur: 'moteur impossible à lancer');
      final d = await MoteurTesseract.detecter();
      expect(d.moteur, isNull);
      expect(d.raison, contains('ne démarre pas'));
    });
    test('sous flutter test, le lanceur d’origine ne lance AUCUN processus', () async {
      final r = await lanceurOrigine('tesseract.exe', const ['--version'], const Duration(seconds: 1));
      expect(r.code, -1);
    });
  });

  group('lecture d’une page', () {
    test('commande : image, stdout, langue, dossier des données, tsv ; texte et confiance rendus ; fichier temporaire effacé', () async {
      final m = (await MoteurTesseract.detecter()).moteur!;
      appels.clear();
      final r = await m.lire(EntreeOcr(octets: png, format: 'png', langue: 'fra'));
      final a = appels.single;
      expect(a, containsAllInOrder(['stdout', '-l', 'fra', '--tessdata-dir']));
      expect(a.last, 'tsv');
      expect(a[1], endsWith('.png'));
      expect(File(a[1]).existsSync(), isFalse);
      expect(r.texte, startsWith('Ordonnance'));
      expect(r.moteur, 'tesseract');
    });
    test('refus nommés : langue absente, code retour non nul', () async {
      final m = (await MoteurTesseract.detecter()).moteur!;
      await expectLater(m.lire(EntreeOcr(octets: png, format: 'png', langue: 'deu')), throwsA(isA<ErreurOcr>().having((e) => e.refus.code, 'code', CodeOcr.langueAbsente)));
      MoteurTesseract.lanceur = (e, a, d) async => (code: 1, sortie: '', erreur: 'Error opening data file');
      await expectLater(m.lire(EntreeOcr(octets: png, format: 'png', langue: 'fra')), throwsA(isA<ErreurOcr>().having((e) => e.refus.code, 'code', CodeOcr.moteurEnEchec)));
    });
  });

  group('au poste : lecture active d’office avec le moteur, désactivée et dite sans lui', () {
    OcrPoste poste({bool mere = true}) {
      final m = magasin({'courriers': [courrier('C1', 'ARR-2026-0001')]});
      m.horloge = () => DateTime.utc(2026, 11, 23, 10);
      m.utilisateur = 'Awa Agoro';
      final s = ServiceFichiers.de(m);
      s.stockagePour = (_) => stock;
      s.lireInfo = () async => {'dossier': stock.dossier, 'fichiers': stock.nombre};
      return OcrPoste(m, estMere: () => mere)
        ..automatique = false
        ..installer();
    }

    test('moteur détecté, aucun réglage posé : la lecture est ACTIVE, le scan est lu, le texte est conservé avec la fiche', () async {
      final o = poste(mere: false); // un fileul lit chez lui avec son propre moteur
      expect(o.pret, isFalse);
      await o.detecterTesseract();
      expect(o.pret, isTrue);
      expect(o.reglage.actif, isTrue);
      expect(o.reglage.regle, isFalse, reason: 'c’est le défaut, pas un réglage de la mère');
      await ServiceFichiers.de(o.magasin).deposer(famille: docFamilleCourrier, ficheId: 'C1', nomOrigine: 'a.png', octets: png);
      o.balayer();
      expect(await o.vider(), 1);
      final v = o.versionCourante(docSha256(png))!;
      expect(v['moteur'], 'tesseract');
      expect(v['texteBrut'], contains('amoxicilline'));
      expect(v['texteSource'], 'ocr');
    });
    test('texte long : conservé SANS limite', () async {
      final long = List.filled(30000, 'mot${DateTime.now().microsecond}').join(' ');
      MoteurTesseract.lanceur = (e, a, d) async => a.contains('--version')
          ? (code: 0, sortie: 'tesseract v5.4.0', erreur: '')
          : (code: 0, sortie: '5\t1\t1\t1\t1\t1\t0\t0\t1\t1\t90\t${long.replaceAll(' ', '_')}\n', erreur: '');
      final o = poste();
      await o.detecterTesseract();
      await ServiceFichiers.de(o.magasin).deposer(famille: docFamilleCourrier, ficheId: 'C1', nomOrigine: 'a.png', octets: png);
      o.balayer();
      await o.vider();
      expect('${o.versionCourante(docSha256(png))!['texteBrut']}'.length, long.length);
    });
    test('moteur absent : lecture désactivée, aucune file, et la raison est dite', () async {
      MoteurTesseract.fichierExiste = (c) => false;
      final o = poste();
      final raison = await o.detecterTesseract();
      expect(o.pret, isFalse);
      expect(o.moteurInstalle, isFalse);
      expect(raison, contains('pas installé'));
      expect(o.raisonMoteur, raison);
      await ServiceFichiers.de(o.magasin).deposer(famille: docFamilleCourrier, ficheId: 'C1', nomOrigine: 'a.png', octets: png);
      expect(o.demander(docSha256(png)).refus!.code, CodeOcr.moteurAbsent);
    });
    test('un réglage posé à la mère l’emporte sur le défaut : la mère peut DÉSACTIVER la lecture', () async {
      final o = poste();
      await o.detecterTesseract();
      expect(o.pret, isTrue);
      final r = o.definirReglage(peutRegler: true, actif: false, moteur: 'tesseract', langue: 'fra', motif: 'essai de désactivation');
      expect(r.ok, isTrue);
      expect(o.reglage.regle, isTrue);
      expect(o.pret, isFalse);
    });
  });
}
