import 'dart:convert';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

String riche(String t) => texteRicheDepuisTexte(t);

void main() {
  const vide = <Map<String, Object?>>[];

  test('la graine : les quatre modèles d’origine, version 0, jamais écrasés', () {
    final v = rapModelesEnVigueur(vide);
    expect(v.map((m) => m.nom), rapModeles.map((m) => m.nom));
    expect(v.every((m) => m.graine && m.version == 0), isTrue);
    expect(v.first.sections, rapModeles.first.sections);
  });

  test('modifier la graine ajoute une version qui prend le relais ; la graine reste la version 0 de l’historique', () {
    final g = rapModelesGraine.first;
    final v1 = rapNouvelleVersion(g, date: '2026-11-23', motif: 'Ajout d’une introduction', nom: g.nom, destinataire: g.destinataire, sections: g.sections, introRiche: riche('Bonjour'), conclusionRiche: '');
    final fiches = [
      {'id': 'MRP1', 'statut': 'actif', ...v1.versFiche()}
    ];
    final en = rapModelesEnVigueur(fiches);
    expect(en.length, 4, reason: 'la graine est remplacée, pas dupliquée');
    expect(en.first.version, 1);
    expect(en.first.introTexte, 'Bonjour');
    expect(rapModeleHistorique(fiches, g.code).map((m) => m.version), [1, 0]);
    expect(rapModeleHistorique(fiches, g.code).last.introRiche, isEmpty, reason: 'la graine garde son texte d’origine');
  });

  test('créer, versionner, archiver, rétablir : l’historique reste entier (RG-14)', () {
    final p = rapPremiereVersion(code: 'MOD-A', date: '2026-11-01', nom: 'Bilan trimestriel', destinataire: 'Direction', sections: ['activite'], introRiche: riche('Intro'), conclusionRiche: riche('Fin'));
    final fiches = <Map<String, Object?>>[
      {'id': 'M1', 'statut': 'actif', ...p.versFiche()}
    ];
    expect(rapModelesEnVigueur(fiches).length, 5);
    final v2 = rapNouvelleVersion(rapModeleParCode(fiches, 'MOD-A')!, date: '2026-11-10', motif: 'Ajout du financier', nom: 'Bilan trimestriel', destinataire: 'Direction', sections: ['activite', 'financier'], introRiche: p.introRiche, conclusionRiche: p.conclusionRiche);
    fiches.add({'id': 'M2', 'statut': 'actif', ...v2.versFiche()});
    expect(rapModeleParCode(fiches, 'MOD-A')!.sections, ['activite', 'financier']);
    final arch = rapVersionArchivage(rapModeleParCode(fiches, 'MOD-A')!, date: '2026-11-12', motif: 'Remplacé', archive: true);
    fiches.add({'id': 'M3', 'statut': 'actif', ...arch.versFiche()});
    expect(rapModelesEnVigueur(fiches).any((m) => m.code == 'MOD-A'), isFalse);
    expect(rapModelesEnVigueur(fiches, avecArchives: true).any((m) => m.code == 'MOD-A' && m.archive), isTrue);
    expect(rapModeleHistorique(fiches, 'MOD-A').map((m) => m.version), [3, 2, 1]);
    final retabli = rapVersionArchivage(rapModeleParCode(fiches, 'MOD-A')!, date: '2026-11-13', motif: 'Réutilisé', archive: false);
    fiches.add({'id': 'M4', 'statut': 'actif', ...retabli.versFiche()});
    expect(rapModelesEnVigueur(fiches).any((m) => m.code == 'MOD-A'), isTrue);
  });

  group('refus nommés', () {
    RefusRapModele? r({String nom = 'Nouveau', List<String> sections = const ['stock'], String intro = '', String code = 'MOD-X', bool nv = false, String motif = '', Iterable<Map<String, Object?>> f = vide}) =>
        rapRefusModele(nom: nom, sections: sections, introRiche: intro, conclusionRiche: '', code: code, fiches: f, nouvelleVersion: nv, motif: motif);
    test('nom', () => expect(r(nom: '  ')!.code, codeModeleNomRequis));
    test('sections', () => expect(r(sections: [])!.code, codeModeleSectionRequise));
    test('section inconnue', () => expect(r(sections: ['zzz'])!.code, codeModeleSectionInconnue));
    test('motif', () {
      expect(r(nv: true)!.code, codeModeleRapportMotifRequis);
      expect(r(nv: true, motif: 'Parce que'), isNull);
    });
    test('texte invalide', () => expect(r(intro: '[{"insert":{"image":"x"}}]')!.code, codeModeleTexteInvalide));
    test('nom en double (d’une autre lignée seulement)', () {
      expect(r(nom: rapModeles.first.nom.toUpperCase())!.code, codeModeleNomEnDouble);
      expect(r(nom: rapModeles.first.nom, code: 'GRAINE-1'), isNull, reason: 'sa propre lignée');
    });
    test('archivage', () {
      expect(rapRefusArchivage(rapModelesGraine.first, '')!.code, codeModeleRapportMotifRequis);
      expect(rapRefusArchivage(rapModelesGraine.first, 'ok'), isNull);
      final a = rapVersionArchivage(rapModelesGraine.first, date: '2026-11-23', motif: 'x', archive: true);
      expect(rapRefusArchivage(a, 'ok')!.code, codeModeleDejaArchive);
    });
  });

  test('la garde : une version écrite ne se réécrit ni ne s’archive physiquement', () {
    expect(gardeModeleRapport('inserer'), isNull);
    expect(gardeModeleRapport('modifier'), startsWith('MODELE_RAPPORT_FIGE'));
    expect(gardeModeleRapport('archiver'), startsWith('MODELE_RAPPORT_FIGE'));
  });

  test('duplication : nom unique', () {
    expect(rapNomDuplication('Bilan social', vide), 'Copie de Bilan social');
    final c = rapPremiereVersion(code: 'MOD-C', date: '2026-11-23', nom: 'Copie de Bilan social', destinataire: '', sections: ['rh'], introRiche: '', conclusionRiche: '');
    expect(rapNomDuplication('Bilan social', [c.versFiche()]), 'Copie de Bilan social (2)');
  });

  test('copie figée : le rapport garde le texte du modèle tel qu’il était', () {
    final m = rapPremiereVersion(code: 'MOD-F', date: '2026-11-23', nom: 'F', destinataire: 'Direction', sections: ['rh'], introRiche: riche('Avant'), conclusionRiche: riche('Fin'));
    final copie = rapModeleCopieFigee(m);
    final apres = rapNouvelleVersion(m, date: '2026-11-24', motif: 'Changement', nom: 'F', destinataire: 'Direction', sections: ['rh'], introRiche: riche('Après'), conclusionRiche: riche('Fin'));
    expect(texteRicheEnTexte('${copie['introRiche']}'), 'Avant');
    expect(copie['modeleVersion'], 1);
    expect(apres.introTexte, 'Après');
    expect((copie['sections'] as List), ['rh']);
  });

  group('export / import', () {
    final m = rapPremiereVersion(
        code: 'MOD-E',
        date: '2026-11-23',
        nom: 'Rapport <test> & co',
        destinataire: 'Direction',
        sections: ['activite', 'stock'],
        introRiche: jsonEncode([
          {'insert': 'Intro'},
          {'insert': '\n', 'attributes': {'header': 2}},
          {'insert': '<script>alert(1)</script>\n'}
        ]),
        conclusionRiche: riche('Fin'));
    test('aller-retour JSON', () {
      final json = rapModeleExporterJson(m);
      final i = rapModeleImporter(json, code: 'MOD-NEUF', date: '2026-12-01');
      expect(i.refus, isNull);
      expect(i.modele!.code, 'MOD-NEUF', reason: 'le fichier ne choisit pas l’identité');
      expect(i.modele!.nom, m.nom);
      expect(i.modele!.sections, m.sections);
      expect(i.modele!.introTexte, m.introTexte);
      expect(i.modele!.version, 1);
    });
    test('refus d’import nommés', () {
      ImportModele i(String s) => rapModeleImporter(s, code: 'C', date: '2026-12-01');
      expect(i('pas du json').refus!.code, codeImportJson);
      expect(i('[1,2]').refus!.code, codeImportFormat);
      expect(i('{"format":"autre"}').refus!.code, codeImportFormat);
      expect(i('{"format":"$rapModeleFormat","formatVersion":99}').refus!.code, codeImportVersion);
      expect(i('{"format":"$rapModeleFormat","formatVersion":1,"nom":"","sections":["stock"]}').refus!.code, codeModeleNomRequis);
      expect(i('{"format":"$rapModeleFormat","formatVersion":1,"nom":"X","sections":["zzz"]}').refus!.code, codeModeleSectionInconnue);
      expect(i('{"format":"$rapModeleFormat","formatVersion":1,"nom":"X","sections":["stock"],"introRiche":[{"insert":{"image":"a"}}]}').refus!.code, codeModeleTexteInvalide);
      expect(i('x' * (rapModeleImportTailleMax + 1)).refus!.code, codeImportTropGrand);
    });
    test('export HTML : assaini, autonome, échappé', () {
      final h = rapModeleExporterHtml(m);
      expect(h, isNot(contains('<script')));
      expect(h, contains('&lt;script&gt;'));
      expect(h, contains('<title>Rapport &lt;test&gt; &amp; co</title>'));
      expect(h, contains('<h2>Introduction</h2>'));
      expect(h, contains('default-src \'none\''));
      expect(h, isNot(contains('://')), reason: 'aucune ressource externe');
    });
    test('export texte', () {
      final t = rapModeleExporterTexte(m);
      expect(t, startsWith('Rapport <test> & co\nDestinataire : Direction'));
      expect(t, contains('Introduction\nIntro'));
      expect(t, contains('Conclusion\nFin'));
    });
  });

  test('le code de lignée est propre au poste', () {
    final t = DateTime.utc(2026, 11, 23, 8);
    expect(rapCodeModele('F1', t), isNot(rapCodeModele('F2', t)));
  });
}
