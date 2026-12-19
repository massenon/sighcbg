import 'dart:convert';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

String delta(List<Map<String, Object?>> ops) => jsonEncode(ops);

void main() {
  final doc = delta([
    {'insert': 'Titre'},
    {'insert': '\n', 'attributes': {'header': 1}},
    {'insert': 'Un '},
    {'insert': 'gras', 'attributes': {'bold': true}},
    {'insert': ' et '},
    {'insert': 'italique', 'attributes': {'italic': true, 'underline': true}},
    {'insert': '.\n'},
    {'insert': 'Premier'},
    {'insert': '\n', 'attributes': {'list': 'bullet'}},
    {'insert': 'Second'},
    {'insert': '\n', 'attributes': {'list': 'bullet'}},
    {'insert': 'Un'},
    {'insert': '\n', 'attributes': {'list': 'ordered'}},
    {'insert': 'Deux'},
    {'insert': '\n', 'attributes': {'list': 'ordered'}},
    {'insert': 'Centré'},
    {'insert': '\n', 'attributes': {'align': 'center'}},
  ]);

  group('rendu texte', () {
    test('lignes, puces, numéros', () {
      expect(texteRicheEnTexte(doc), 'Titre\nUn gras et italique.\n• Premier\n• Second\n1. Un\n2. Deux\nCentré');
    });
    test('un numéro recommence quand la liste est interrompue', () {
      final d = delta([
        {'insert': 'a'},
        {'insert': '\n', 'attributes': {'list': 'ordered'}},
        {'insert': 'texte\n'},
        {'insert': 'b'},
        {'insert': '\n', 'attributes': {'list': 'ordered'}},
      ]);
      expect(texteRicheEnTexte(d), '1. a\ntexte\n1. b');
    });
    test('texte simple -> Delta -> texte : aucune perte', () {
      const t = 'Ligne un\nLigne deux';
      expect(texteRicheEnTexte(texteRicheDepuisTexte(t)), t);
    });
    test('vide', () {
      expect(texteRicheVide(''), isTrue);
      expect(texteRicheVide(null), isTrue);
      expect(texteRicheVide(delta([{'insert': '  \n'}])), isTrue);
      expect(texteRicheVide(doc), isFalse);
      expect(texteRicheVide('pas du json'), isTrue);
    });
  });

  group('rendu HTML assaini', () {
    test('balises de la liste blanche, listes regroupées, alignement', () {
      final h = texteRicheEnHtml(doc);
      expect(h, contains('<h1>Titre</h1>'));
      expect(h, contains('<p>Un <strong>gras</strong> et <u><em>italique</em></u>.</p>'));
      expect(h, contains('<ul><li>Premier</li><li>Second</li></ul>'));
      expect(h, contains('<ol><li>Un</li><li>Deux</li></ol>'));
      expect(h, contains('<p style="text-align:center">Centré</p>'));
    });
    test('un script saisi comme texte est ÉCHAPPÉ, jamais interprété', () {
      final h = texteRicheEnHtml(delta([{'insert': '<script>alert(1)</script><img src=x onerror=alert(2)>\n'}]));
      expect(h, isNot(contains('<script')));
      expect(h, isNot(contains('<img')));
      expect(h, contains('&lt;script&gt;'));
    });
    test('un lien javascript: tombe, un lien https reste avec rel', () {
      final h = texteRicheEnHtml(delta([
        {'insert': 'mal', 'attributes': {'link': 'javascript:alert(1)'}},
        {'insert': ' bien', 'attributes': {'link': 'https://exemple.test/a?b=1&c=2'}},
        {'insert': '\n'},
      ]));
      expect(h, isNot(contains('javascript')));
      expect(h, contains('<a href="https://exemple.test/a?b=1&amp;c=2" rel="noopener noreferrer"> bien</a>'));
    });
    test('les attributs inconnus (couleur, police) sont ignorés', () {
      final h = texteRicheEnHtml(delta([
        {'insert': 'x', 'attributes': {'color': '#f00', 'font': 'Comic', 'size': 'huge'}},
        {'insert': '\n'}
      ]));
      expect(h, '<p>x</p>');
    });
    test('assainir un HTML hostile', () {
      const sale = '<p onclick="x()" style="color:red">Bonjour</p><script>alert(1)</script><iframe src="http://x"></iframe><a href="javascript:alert(1)">l</a>'
          '<a href=\'http://ok.test\' onmouseover="y()">ok</a><h2 style="text-align:center;background:url(x)">t</h2><!-- c --><b>gras</b>';
      final h = texteRicheAssainirHtml(sale);
      expect(h, '<p>Bonjour</p><a>l</a><a href="http://ok.test" rel="noopener noreferrer">ok</a><h2>t</h2>gras');
      expect(texteRicheAssainirHtml(h), h, reason: 'idempotent');
      expect(texteRicheAssainirHtml('<p style="text-align:right">x</p>'), '<p style="text-align:right">x</p>');
    });
  });

  group('lignes pour le PDF', () {
    test('types, niveaux, passages', () {
      final l = texteRicheLignes(doc);
      expect(l.map((x) => x.type), [TypeLigneRiche.titre, TypeLigneRiche.paragraphe, TypeLigneRiche.puce, TypeLigneRiche.puce, TypeLigneRiche.numero, TypeLigneRiche.numero, TypeLigneRiche.paragraphe]);
      expect(l[0].niveau, 1);
      expect(l[1].passages.map((p) => (p.texte, p.gras, p.italique, p.souligne)),
          [('Un ', false, false, false), ('gras', true, false, false), (' et ', false, false, false), ('italique', false, true, true), ('.', false, false, false)]);
      expect(l[5].numero, 2);
      expect(l[6].alignement, 'centre');
    });
  });

  group('refus nommés', () {
    test('JSON illisible', () => expect(texteRicheRefus('{pas')!.code, codeTexteRicheJson));
    test('format', () => expect(texteRicheRefus('"texte"')!.code, codeTexteRicheFormat));
    test('opération autre qu’insertion', () => expect(texteRicheRefus('[{"retain":3}]')!.code, codeTexteRicheOperation));
    test('image intégrée', () => expect(texteRicheRefus('[{"insert":{"image":"http://x/a.png"}}]')!.code, codeTexteRicheIntegration));
    test('trop long', () => expect(texteRicheRefus(delta([{'insert': 'x' * (texteRicheLongueurMax + 1)}]))!.code, codeTexteRicheTropLong));
    test('accepté : vide, Delta, objet {ops}', () {
      expect(texteRicheRefus(''), isNull);
      expect(texteRicheRefus(doc), isNull);
      expect(texteRicheRefus('{"ops":[{"insert":"a\\n"}]}'), isNull);
    });
    test('un document refusé se rend vide, sans lever', () {
      expect(texteRicheEnHtml('[{"insert":{"image":"x"}}]'), '');
      expect(texteRicheEnTexte('{pas'), '');
    });
  });
}
