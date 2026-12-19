import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/import/classeur_xlsx.dart';
import 'package:sigh_poste/import/fichier_import.dart';
import 'package:sigh_poste/import/port_magasin.dart';
import 'package:sigh_poste/import/selecteurs_import.dart';
import 'package:sigh_poste/modules/cfg/cfb_livraison.dart';

import '../tool/exporter_jeu_xlsx.dart' show classeursDuJeu, octetsClasseur;
import '../tool/jeu_baguidi/types_piece_historiques.dart' show typesPieceHistoriques;
import '../tool/preparer_jeu_livraison.dart' show fichiersLivraisonSansJeu;
import 'aide_nettoyage.dart';

/// LE RECHARGEMENT RÉEL DES CLASSEURS (Direction, 24/11/2026) : chacun des 16 classeurs « au format d'import » de `docs/donnees-livrees/` est RELU depuis le fichier .xlsx livré et traité par le VRAI moteur
/// d'import (analyse, puis application) sur un magasin du BUILD SANS JEU. Les prix et dates d'effet que les classeurs de tarifs laissent vides sont renseignés ICI, par le test (jamais dans le jeu) ;
/// toute autre cellule vide d'un classeur « au format d'import » est un refus que le test NOMME.
const dossierClasseurs = '../../docs/donnees-livrees';
const jeu = 'assets/donnees/jeu';

/// Les 16 classeurs au format d'import, dans l'ordre où une clinique les rechargerait (les assureurs avant les souscripteurs, les souscripteurs avant les garanties, emplacements et fournisseurs avant les produits).
const classeursImport = <(String fichier, String jeuId)>[
  ('tarifs-consultations', 'tarifs'),
  ('tarifs-actes', 'tarifs'),
  ('tarifs-soins-ami', 'tarifs'),
  ('tarifs-gynecologie-obstetrique', 'tarifs'),
  ('tarifs-hospitalisation-chambres', 'tarifs'),
  ('tarifs-certificats', 'tarifs'),
  ('tarifs-analyses', 'tarifs'),
  ('tarifs-imagerie', 'tarifs'),
  ('analyses-catalogue', 'analyses'),
  ('imageries-catalogue', 'catalogue-imagerie'),
  ('assureurs', 'assureurs'),
  ('souscripteurs', 'souscripteurs'),
  ('garanties', 'garanties'),
  ('emplacements-stock', 'emplacements'),
  ('fournisseurs', 'fournisseurs'),
  ('catalogue-produits', 'produits'),
  // 25/11/2026 (Direction : le jeu livré des types de pièces certifiantes est VIDÉ, le mécanisme d'importation reste) : les types et leurs textes.
  ('types-pieces-certifiantes', 'types-piece'),
];

Uint8List octets(String fichier) => File('$dossierClasseurs/$fichier.xlsx').readAsBytesSync();

List<List<Object?>> donnees(String fichier) {
  final lu = lireFichierImport(FichierChoisi('$fichier.xlsx', octets(fichier)));
  expect(lu.motif, isNull, reason: '$fichier illisible');
  return [for (final l in lu.lignes!) List<Object?>.of(l)];
}

String txt(Object? v) => '${v ?? ''}'.trim();

/// Les prix et la date d'effet que le classeur laisse vides : posés par le test (une grille d'essai), ligne par ligne.
void renseignerPrix(List<List<Object?>> lignes) {
  final h = [for (final c in lignes.first) txt(c)];
  int col(String s) => h.indexWhere((x) => x.toLowerCase().startsWith(s.toLowerCase()));
  final na = col('Prix non assuré'), pa = col('Prix assuré'), date = col('Date d'), motif = col('Motif');
  expect([na, pa, date], everyElement(greaterThanOrEqualTo(0)), reason: 'colonnes de prix : $h');
  for (var i = 1; i < lignes.length; i++) {
    // Le lecteur rend les lignes sans leurs cellules vides de fin : on les rend (ce que fait une clinique qui tape dans les colonnes vides).
    while (lignes[i].length < h.length) {
      lignes[i].add(null);
    }
    lignes[i][na] = 1000 + 100 * i;
    lignes[i][pa] = 800 + 100 * i;
    lignes[i][date] = '2027-01-15';
    if (motif >= 0) lignes[i][motif] = 'Grille d’essai du test';
  }
}

/// La date d'effet d'un classeur de garanties (le jeu n'en porte pas : elle est posée par le test).
void renseignerDateEffet(List<List<Object?>> lignes) {
  final h = [for (final c in lignes.first) txt(c)];
  final date = h.indexWhere((x) => x.toLowerCase().startsWith('date d'));
  expect(date, greaterThanOrEqualTo(0), reason: '$h');
  for (var i = 1; i < lignes.length; i++) {
    while (lignes[i].length < h.length) {
      lignes[i].add(null);
    }
    lignes[i][date] = '2027-01-15';
  }
}

void main() {
  late Directory sortie;
  late Map<String, String> fichiers;
  setUpAll(() {
    fichiers = fichiersLivraisonSansJeu(jeu);
    sortie = Directory.systemTemp.createTempSync('sigh-classeurs-');
    fichiers.forEach((nom, contenu) => File('${sortie.path}/$nom').writeAsStringSync(contenu));
  });
  tearDownAll(() => supprimerTemp(sortie));
  tearDown(() => LivraisonJeu.sansJeu = false);

  /// Les catalogues d'imagerie et de laboratoire sont LIVRÉS depuis le 06/12/2026 (les listes « Examen » et « Analyse demandée » étaient vides sur un poste installé).
  /// [sansCatalogues] : le magasin d'une clinique qui les RECHARGE depuis ses classeurs (ces collections partent alors vides, comme avant le 06/12/2026).
  const cataloguesLivres = ['examensImagerie', 'variablesImagerie', 'examensLabo', 'variablesLabo', 'plagesReactif'];
  Magasin sansJeu({bool sansCatalogues = false}) {
    LivraisonJeu.sansJeu = true;
    return Magasin.depuisDossier([for (final n in LivraisonJeu.collectionsLivrees()) if (!sansCatalogues || !cataloguesLivres.contains(n)) n], sortie.path);
  }

  PortMagasin port(Magasin m) => PortMagasin(m, aujourdhui: () => DateTime(2026, 11, 24, 10), nomAgent: 'Essai de rechargement', profil: const ProfilImport.accordeTout());

  test('les 16 classeurs au format d’import sont ceux que l’outil engendre (déterministe : mêmes octets que ceux de docs/donnees-livrees)', () {
    final attendus = {for (final c in classeursDuJeu(jeu)) c.fichier: c};
    for (final (f, _) in classeursImport) {
      expect(attendus.containsKey(f), isTrue, reason: f);
      expect(attendus[f]!.format, startsWith('import'), reason: f);
      expect(octets(f), octetsClasseur(attendus[f]!), reason: '$f : régénérer docs/donnees-livrees (tool/exporter_jeu_xlsx.dart)');
    }
    expect(attendus.values.where((c) => c.format.startsWith('import')).length, classeursImport.length, reason: 'aucun classeur d’import oublié');
  });

  test('le magasin du build sans jeu part VIDE de tout ce que les classeurs rechargent', () {
    final m = sansJeu();
    // 02/12/2026 : tarifs et versions gardent les familles de `cfbFamillesTarifLivrees` (journées, analyses, imagerie) ; le reste est vide.
    expect({for (final p in m.collection('tarifs').toutes) '${p['famille']}'}.difference(cfbFamillesTarifLivrees.toSet()), isEmpty);
    for (final n in ['assureurs', 'souscripteurs', 'garanties', 'emplacements', 'produits', 'fournisseurs', 'typesPiece']) {
      expect(m.collection(n).toutes, isEmpty, reason: n);
    }
  });

  test('CHAQUE classeur : relu du .xlsx, analysé puis appliqué par le vrai moteur ; fiches créées = lignes ; second import = rien de nouveau', () {
    final m = sansJeu(sansCatalogues: true);
    final p = port(m);
    final rapport = <String>[];
    for (final (f, id) in classeursImport) {
      final j = jeuImportParId(id)!;
      final lignes = donnees(f);
      if (id == 'tarifs') renseignerPrix(lignes);
      if (id == 'garanties') {
        renseignerDateEffet(lignes);
        // LIMITE NOMMÉE : 12 garanties du jeu (médecine du travail, fiches d'aptitude) portent des catégories que la liste du moteur ne connaît pas : l'import les refuse ligne par ligne,
        // en disant la colonne ; la clinique les retire du fichier (ou les saisit à l'écran « Conventions & garanties »).
        final refus = analyserFichier(j, lignes, '$f.xlsx', p);
        expect(refus.accepte, isFalse);
        final fautives = {for (final x in refus.problemes.where((x) => x.estRefus)) x.n};
        expect(fautives.length, 12, reason: 'lignes refusées : $fautives');
        expect(refus.problemes.where((x) => x.estRefus).every((x) => x.code == 'VALEUR_HORS_LISTE' && x.colonne == 'Catégorie'), isTrue);
        expect(appliquer(j, refus, p).ok, isFalse);
        expect(m.collection('garanties').toutes, isEmpty, reason: 'rien n’est écrit tant qu’une ligne est refusée');
        final gardees = [lignes.first, for (var i = 1; i < lignes.length; i++) if (!fautives.contains(i + 1)) lignes[i]];
        lignes
          ..clear()
          ..addAll(gardees);
      }
      final nb = lignes.length - 1;
      final a = analyserFichier(j, lignes, '$f.xlsx', p);
      expect(a.accepte, isTrue, reason: '$f refusé : ${a.problemes.map((x) => 'ligne ${x.n} ${x.colonne} ${x.code} ${x.motif}').take(8).join(' | ')}');
      expect(a.nbLignes, nb, reason: f);
      expect(a.aEcrire, nb, reason: '$f : tout est nouveau sur un magasin du build sans jeu');
      final r = appliquer(j, a, p);
      expect(r.ok, isTrue, reason: '$f : ${r.code} ${r.motif}');
      expect(r.ecrits, greaterThanOrEqualTo(nb), reason: '$f : au moins une fiche par ligne');
      rapport.add('$f : $nb lignes, ${r.ecrits} fiches écrites');
      // Les rangs sont ceux du fichier (ligne 1 = en-têtes) ; second import du MÊME classeur : rien de nouveau (fiches déjà là, ou lot déjà importé), jamais de doublon.
      final avant = {for (final n in j.cibles) n: m.collection(n).toutes.length};
      final b = analyserFichier(j, lignes, '$f.xlsx', p);
      final r2 = b.accepte ? appliquer(j, b, p) : null;
      expect(b.aEcrire == 0 || r2 == null || !r2.ok || r2.ecrits == 0, isTrue, reason: '$f : le second import n’écrit rien');
      for (final n in j.cibles) {
        expect(m.collection(n).toutes.length, avant[n], reason: '$f : doublon dans $n au second import');
      }
    }
    // ignore: avoid_print
    print(rapport.join('\n'));
    // Ce que le magasin contient après les 16 rechargements.
    expect(m.collection('tarifs').actives.length, greaterThan(150));
    // Décision du 08/12/2026 : le catalogue des analyses importé alimente la collection de la fiche du catalogue (`analyses`), plus `examensLabo`.
    expect(m.collection('analyses').actives, isNotEmpty);
    expect(m.collection('produits').actives.length, 150);
    expect(m.collection('assureurs').actives.length, 13);
    expect(m.collection('typesPiece').actives.length, typesPieceHistoriques().length);
  });

  test('TYPES DE PIÈCES CERTIFIANTES (25/11/2026) : le classeur livré se recharge À L’IDENTIQUE (chaque champ importable et le texte en vigueur de chacun des types livrés jusqu’au 25/11/2026)', () {
    final m = sansJeu();
    expect(m.collection('typesPiece').toutes, isEmpty, reason: 'un poste neuf n’a aucun type');
    final j = jeuImportParId('types-piece')!;
    final a = analyserFichier(j, donnees('types-pieces-certifiantes'), 'types-pieces-certifiantes.xlsx', port(m));
    expect(a.accepte, isTrue, reason: a.problemes.map((x) => 'ligne ${x.n} ${x.colonne} ${x.code} ${x.motif}').take(6).join(' | '));
    expect(appliquer(j, a, port(m)).ok, isTrue);
    final importes = m.collection('typesPiece').actives;
    final versions = m.collection(colModelesCertificat).actives;
    for (final t in typesPieceHistoriques()) {
      final i = importes.where((x) => x['sigle'] == t['sigle'] && x['libelle'] == t['libelle'] && x['direction'] == t['direction']).toList();
      expect(i, hasLength(1), reason: '${t['id']}');
      String? texte(Map<String, Object?> f) => patModeleEnVigueur(patCleModele('${f['id']}', patTrameDuType('${f['id']}', f)), versions, '2026-11-25')?['corps'] as String?;
      expect(lignesImportTypePiece(i.single, texte: texte(i.single)), lignesImportTypePiece(t), reason: '${t['id']} : même ligne de classeur après rechargement');
    }
  });

  test('un classeur volontairement INCOMPLET : chaque ligne fautive est refusée et NOMMÉE (rang, colonne, code, geste) ; rien n’est écrit', () {
    final m = sansJeu();
    final j = jeuImportParId('tarifs')!;
    final lignes = donnees('tarifs-actes');
    renseignerPrix(lignes);
    final h = [for (final c in lignes.first) txt(c)];
    final colCode = h.indexWhere((x) => x.toLowerCase() == 'code');
    final colDes = h.indexWhere((x) => x.toLowerCase().startsWith('désignation'));
    final colNa = h.indexWhere((x) => x.toLowerCase().startsWith('prix non assuré'));
    final colDate = h.indexWhere((x) => x.toLowerCase().startsWith('date d'));
    lignes[3][colCode] = '';
    lignes[5][colDes] = '';
    lignes[7][colNa] = '';
    lignes[9][colDate] = '';
    final a = analyserFichier(j, lignes, 'tarifs-actes-incomplet.xlsx', port(m));
    expect(a.accepte, isFalse);
    final rangs = {for (final x in a.problemes.where((x) => x.estRefus)) x.n};
    expect(rangs.containsAll([4, 6, 8, 10]), isTrue, reason: 'rangs refusés : $rangs ; ${a.problemes.map((x) => '${x.n}:${x.code}').join(' ')}');
    for (final x in a.problemes.where((x) => x.estRefus && const [4, 6, 8, 10].contains(x.n))) {
      expect(x.code, isNotEmpty);
      expect(x.motif, isNotEmpty, reason: 'ligne ${x.n}');
      expect(x.geste, isNotEmpty, reason: 'ligne ${x.n} : un refus se nomme');
    }
    final avantTarifs = m.collection('tarifs').toutes.length;
    final r = appliquer(j, a, port(m));
    expect(r.ok, isFalse);
    expect(m.collection('tarifs').toutes.length, avantTarifs, reason: 'un lot refusé n’écrit aucune fiche');
  });

  test('les classeurs s’OUVRENT : XML valide (archive zip, feuilles « Données » et « Notice »), relus par l’outil du dépôt ; ligne d’en-têtes = colonnes du modèle', () {
    for (final (f, id) in classeursImport) {
      final feuilles = lireClasseur(octets(f));
      expect([for (final x in feuilles) x.nom], ['Données', 'Notice'], reason: f);
      final cols = jeuImportParId(id)!.colonnesPour(const {});
      expect([for (final c in feuilles.first.lignes.first) txt(c)], [for (final c in cols) c.label], reason: f);
    }
  });

  test('openpyxl (si disponible) lit chaque classeur : preuve qu’Excel / LibreOffice le lira', () {
    // Même isolement (-I) que la lecture ci-dessous : un openpyxl rangé dans le dossier de l'utilisateur, que -I ignore, ne compte pas comme disponible.
    final essai = Process.runSync('python', ['-I', '-c', 'import openpyxl']);
    if (essai.exitCode != 0) {
      // ignore: avoid_print
      print('openpyxl indisponible : preuve par l’outil de lecture du dépôt seulement');
      return;
    }
    final tous = [for (final f in Directory(dossierClasseurs).listSync().whereType<File>().where((f) => f.path.endsWith('.xlsx'))) f.path];
    const script = r'''
import sys, openpyxl, json
out = {}
for p in sys.argv[1:]:
    wb = openpyxl.load_workbook(p, read_only=False)
    ws = wb["Données"]
    out[p.replace("\\", "/").split("/")[-1]] = [wb.sheetnames, ws.max_row - 1, ws.max_column]
print(json.dumps(out))
''';
    final r = Process.runSync('python', ['-I', '-c', script, ...tous]);
    expect(r.exitCode, 0, reason: '${r.stderr}');
    final lu = (jsonDecode('${r.stdout}'.trim()) as Map).cast<String, Object?>();
    expect(lu.length, tous.length);
    for (final c in classeursDuJeu(jeu)) {
      final x = lu['${c.fichier}.xlsx'] as List;
      expect((x[0] as List), ['Données', 'Notice'], reason: c.fichier);
      expect(x[1], c.lignes.length, reason: c.fichier);
      expect(x[2], c.entetes.length, reason: c.fichier);
    }
  });
}
