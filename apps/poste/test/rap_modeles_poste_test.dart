import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart' as d;
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/modeles_rapports_poste.dart';
import 'package:sigh_poste/impression/apercu.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/rap/rap_modeles_fichiers.dart';
import 'package:sigh_poste/sync/pont_activite.dart' show collectionsActivite;

import 'aide_polices.dart';
import 'm14_aide.dart';

/// Les MODÈLES DE RAPPORTS ÉDITABLES (Direction, 23/11/2026) : service du poste (droits par geste, versions, archivage RG-14, graine préservée, import, copie figée) et écran du générateur
/// (commandes ABSENTES sans le droit, lecture seule, édition, export). Les règles sont rejouées en Dart pur dans `packages/domaine/test/rap_modeles_test.dart`.
final _jour = DateTime(2026, 11, 23, 10);

Magasin _m([List<Fiche> roles = const []]) {
  final m = Magasin({
    'modelesRapports': <Fiche>[],
    'rbac': roles,
    'audit': <Fiche>[],
  }, 'POSTE');
  m.horloge = () => _jour;
  return m;
}

/// Une action du modèle : ouvre la modale d'actions (`rap:modele:menu:<i>`) puis touche le bouton [cle].
Future<void> _action(WidgetTester t, int i, String cle) async {
  await toucherM14(t, find.byKey(Key('rap:modele:menu:$i')));
  await toucherM14(t, find.byKey(Key('rap:modele:action:$cle')));
}

String _riche(String t) => d.texteRicheDepuisTexte(t);

void main() {
  setUpAll(chargerPolices);
  tearDown(() {
    ToastsSigh.viderPourTests();
    FichiersModeles.reinitialiser();
  });

  group('service du poste', () {
    test('un rôle sans le geste est REFUSÉ (nommé), un rôle qui l’a d’origine écrit ; le droit se règle par la fiche de rôle', () {
      final m = _m();
      final sans = ModelesRapportsPoste.creer(m, role: 'caissier', nom: 'X', destinataire: '', sections: ['stock']);
      expect(sans.refus!.code, d.codeModeleGesteReserve);
      expect(m.collection(d.colModelesRapports).toutes, isEmpty);
      final avec = ModelesRapportsPoste.creer(m, role: 'direction', nom: 'Point hebdo', destinataire: 'Direction', sections: ['activite'], introRiche: _riche('Bonjour'));
      expect(avec.refus, isNull);
      expect(avec.modele!.version, 1);
      // La fiche de rôle retire le geste à la Direction : refusé à l'appel suivant, sans redémarrage.
      final retire = _m([
        {'id': 'R1', 'role': 'direction', 'statut': 'actif', 'droitsGestes': {d.gesteRapportsModelesEditer: false}}
      ]);
      expect(ModelesRapportsPoste.creer(retire, role: 'direction', nom: 'Y', destinataire: '', sections: ['stock']).refus!.code, d.codeModeleGesteReserve);
      // …et l'accorde à un rôle qui ne l'a pas d'origine.
      final accorde = _m([
        {'id': 'R2', 'role': 'caissier', 'statut': 'actif', 'droitsGestes': {d.gesteRapportsModelesEditer: true}}
      ]);
      expect(ModelesRapportsPoste.creer(accorde, role: 'caissier', nom: 'Z', destinataire: '', sections: ['stock']).refus, isNull);
    });

    test('la graine n’est jamais écrasée : modifier ajoute une version, l’historique garde la version d’origine ; la collection est figée', () {
      final m = _m();
      final g = ModelesRapportsPoste.enVigueur(m).first;
      expect(g.graine, isTrue);
      final r = ModelesRapportsPoste.modifier(m, role: 'da', code: g.code, motif: 'Ajout d’une introduction', nom: g.nom, destinataire: g.destinataire, sections: g.sections, introRiche: _riche('Intro'));
      expect(r.refus, isNull);
      expect(ModelesRapportsPoste.enVigueur(m).length, 4);
      expect(ModelesRapportsPoste.enVigueur(m).first.version, 1);
      expect(ModelesRapportsPoste.historique(m, g.code).map((x) => x.version), [1, 0]);
      expect(d.rapModeles.first.nom, g.nom, reason: 'la graine du code reste intacte');
      final id = m.collection(d.colModelesRapports).toutes.single['id'];
      expect(() => m.collection(d.colModelesRapports).mettreAJour(id, {'nom': 'Réécrit'}), throwsA(isA<EcritureRefusee>()));
      expect(() => m.collection(d.colModelesRapports).archiver(id), throwsA(isA<EcritureRefusee>()));
    });

    test('motif obligatoire à la modification ; refus nommés (nom, section)', () {
      final m = _m();
      final g = ModelesRapportsPoste.enVigueur(m).first;
      expect(ModelesRapportsPoste.modifier(m, role: 'direction', code: g.code, motif: ' ', nom: g.nom, destinataire: '', sections: g.sections).refus!.code, d.codeModeleRapportMotifRequis);
      expect(ModelesRapportsPoste.creer(m, role: 'direction', nom: '', destinataire: '', sections: ['stock']).refus!.code, d.codeModeleNomRequis);
      expect(ModelesRapportsPoste.creer(m, role: 'direction', nom: 'N', destinataire: '', sections: []).refus!.code, d.codeModeleSectionRequise);
      expect(ModelesRapportsPoste.creer(m, role: 'direction', nom: g.nom, destinataire: '', sections: ['stock']).refus!.code, d.codeModeleNomEnDouble);
    });

    test('dupliquer, archiver (RG-14 : une version, rien supprimé), rétablir', () {
      final m = _m();
      final dup = ModelesRapportsPoste.dupliquer(m, role: 'direction', code: ModelesRapportsPoste.enVigueur(m).first.code);
      expect(dup.modele!.nom, startsWith('Copie de '));
      expect(dup.modele!.code, isNot(startsWith('GRAINE')));
      final a = ModelesRapportsPoste.archiver(m, role: 'direction', code: dup.modele!.code, motif: 'Essai');
      expect(a.refus, isNull);
      expect(ModelesRapportsPoste.enVigueur(m).any((x) => x.code == dup.modele!.code), isFalse);
      expect(ModelesRapportsPoste.enVigueur(m, archives: true).any((x) => x.code == dup.modele!.code && x.archive), isTrue);
      expect(m.collection(d.colModelesRapports).toutes.length, 2, reason: 'aucune suppression physique');
      expect(ModelesRapportsPoste.archiver(m, role: 'direction', code: dup.modele!.code, motif: 'Encore').refus!.code, d.codeModeleDejaArchive);
      expect(ModelesRapportsPoste.retablir(m, role: 'direction', code: dup.modele!.code, motif: 'Reprise').refus, isNull);
      expect(ModelesRapportsPoste.enVigueur(m).any((x) => x.code == dup.modele!.code), isTrue);
      expect(ModelesRapportsPoste.archiver(m, role: 'caissier', code: dup.modele!.code, motif: 'x').refus!.code, d.codeModeleGesteReserve);
    });

    test('import d’un fichier du logiciel : modèle neuf ; refus nommés', () {
      final m = _m();
      final cr = ModelesRapportsPoste.creer(m, role: 'direction', nom: 'Source', destinataire: 'Direction', sections: ['rh'], introRiche: _riche('Intro'), conclusionRiche: _riche('Fin'));
      expect(cr.refus, isNull, reason: '${cr.refus}');
      final src = cr.modele!;
      final json = d.rapModeleExporterJson(src);
      final autre = _m();
      final r = ModelesRapportsPoste.importer(autre, role: 'direction', contenu: json);
      expect(r.refus, isNull);
      expect(r.modele!.nom, 'Source');
      expect(r.modele!.introTexte, 'Intro');
      expect(ModelesRapportsPoste.importer(autre, role: 'direction', contenu: json).refus!.code, d.codeModeleNomEnDouble, reason: 'le nom existe déjà');
      expect(ModelesRapportsPoste.importer(autre, role: 'direction', contenu: 'pas du json').refus!.code, d.codeImportJson);
      expect(ModelesRapportsPoste.importer(autre, role: 'caissier', contenu: json).refus!.code, d.codeModeleGesteReserve);
    });
  });

  group('écran du générateur', () {
    Magasin ecran([List<Fiche> roles = const []]) {
      final m = Magasin.depuisDossier(Magasin.collectionsDuJeu, 'test/fixtures/jeu_sobre');
      for (final f in roles) {
        m.collection('rbac').inserer(f);
      }
      return m;
    }

    casM14('sans le geste : « Nouveau modèle », « Importer », « Modifier » ABSENTS ; le modèle s’ouvre en lecture seule', (t) async {
      final m = ecran();
      await ouvrirM14(t, m, 'rapports-generateur', role: 'admin');
      expect(find.byKey(const Key('rap:modele:nouveau')), findsNothing);
      expect(find.byKey(const Key('rap:modele:importer')), findsNothing);
      expect(find.byKey(const Key('rap:modele:lecture-seule')), findsOneWidget);
      await toucherM14(t, find.byKey(const Key('rap:modele:menu:0')));
      expect(find.byKey(const Key('rap:modele:action:ouvrir')), findsOneWidget);
      expect(find.text('Modifier'), findsNothing);
      expect(find.byKey(const Key('rap:modele:action:dupliquer')), findsNothing);
      expect(find.byKey(const Key('rap:modele:action:archiver')), findsNothing);
      expect(find.text('Consulter'), findsOneWidget);
      await toucherM14(t, find.byKey(const Key('rap:modele:action:ouvrir')));
      expect(find.byKey(const Key('rap:modele:enregistrer')), findsNothing);
      expect(find.byKey(const Key('kit:texte-riche')), findsNothing, reason: 'aucun éditeur modifiable');
    });

    casM14('avec le geste : créer un modèle avec introduction riche, l’éditeur s’affiche, le modèle apparaît', (t) async {
      final m = ecran();
      await ouvrirM14(t, m, 'rapports-generateur', role: 'direction');
      expect(find.byKey(const Key('rap:modele:nouveau')), findsOneWidget);
      await toucherM14(t, find.byKey(const Key('rap:modele:nouveau')));
      expect(find.byKey(const Key('rap:modele:intro')), findsOneWidget);
      expect(find.byKey(const Key('kit:texte-riche:outil:gras')), findsWidgets);
      await saisir(t, 'nom', 'Point de la semaine');
      await toucherM14(t, find.byKey(const Key('rap:modele:section:stock')));
      await toucherM14(t, find.byKey(const Key('rap:modele:enregistrer')));
      final v = m.collection(d.colModelesRapports).toutes;
      expect(v.length, 1);
      expect(v.single['nom'], 'Point de la semaine');
      expect(v.single['sections'], ['stock']);
      expect(find.text('Point de la semaine'), findsWidgets);
    });

    casM14('avec le geste : « Modifier » une graine ajoute une version avec son motif ; sans motif, refus nommé ; la graine reste', (t) async {
      final m = ecran();
      await ouvrirM14(t, m, 'rapports-generateur', role: 'direction');
      await _action(t, 0, 'ouvrir');
      expect(find.byKey(const Key('rap:modele:note-graine')), findsOneWidget);
      expect(find.byKey(const Key('rap:modele:enregistrer')), findsOneWidget);
      await toucherM14(t, find.byKey(const Key('rap:modele:enregistrer')));
      expect(find.textContaining(d.codeModeleRapportMotifRequis), findsOneWidget);
      expect(m.collection(d.colModelesRapports).toutes, isEmpty);
      await saisir(t, 'motif', 'Mise à jour du titre');
      await toucherM14(t, find.byKey(const Key('rap:modele:enregistrer')));
      final v = m.collection(d.colModelesRapports).toutes.single;
      expect(v['code'], 'GRAINE-1');
      expect(v['version'], 1);
      expect(v['motif'], 'Mise à jour du titre');
      expect(ModelesRapportsPoste.historique(m, 'GRAINE-1').map((x) => x.version), [1, 0]);
    });

    casM14('création sans section : refus NOMMÉ à l’écran, rien d’écrit', (t) async {
      final m = ecran();
      await ouvrirM14(t, m, 'rapports-generateur', role: 'direction');
      await toucherM14(t, find.byKey(const Key('rap:modele:nouveau')));
      await saisir(t, 'nom', 'Sans section');
      await toucherM14(t, find.byKey(const Key('rap:modele:enregistrer')));
      expect(find.textContaining(d.codeModeleSectionRequise), findsOneWidget);
      expect(m.collection(d.colModelesRapports).toutes, isEmpty);
    });

    casM14('l’export HTML écrit un document assaini sous le nom du modèle', (t) async {
      final m = ecran();
      final ecrits = <(String, String, String)>[];
      FichiersModeles.enregistrer = (nom, contenu, ext) async {
        ecrits.add((nom, contenu, ext));
        return '/faux/$nom.$ext';
      };
      await ouvrirM14(t, m, 'rapports-generateur', role: 'admin');
      await _action(t, 0, 'html');
      expect(ecrits.single.$3, 'html');
      expect(ecrits.single.$2, contains('<h1>${d.rapModeles.first.nom}</h1>'.replaceAll('’', '’')));
      expect(ecrits.single.$2, isNot(contains('<script')));
    });

    casM14('un rapport généré garde le texte du modèle tel qu’il était (copie figée au journal)', (t) async {
      final m = ecran();
      ImpressionPoste.enregistrer = (pdf, nom) async => '/faux/$nom.pdf';
      final c = ModelesRapportsPoste.creer(m, role: 'direction', nom: 'Avec texte', destinataire: 'Direction', sections: ['rh'], introRiche: _riche('Texte AVANT')).modele!;
      await ouvrirM14(t, m, 'rapports-generateur', role: 'direction');
      final i = ModelesRapportsPoste.enVigueur(m).indexWhere((x) => x.code == c.code);
      await toucherM14(t, find.byKey(Key('rap:modele:$i')));
      expect(find.byKey(const Key('rap:copie:note')), findsOneWidget);
      // Le modèle change ensuite…
      ModelesRapportsPoste.modifier(m, role: 'direction', code: c.code, motif: 'Réécrit', nom: 'Avec texte', destinataire: 'Direction', sections: ['rh'], introRiche: _riche('Texte APRÈS'));
      await t.pump();
      // …la copie chargée garde l'ancien texte et le rapport généré la journalise.
      await toucherM14(t, find.byKey(const Key('rap:telecharger')));
      final j = m.collection('audit').toutes.where((x) => x['action'] == 'Rapport généré depuis un modèle').toList();
      expect(j, isNotEmpty);
      final apres = j.last['apres'];
      final copie = apres is String ? jsonDecode(apres) as Map : apres as Map;
      expect(d.texteRicheEnTexte('${copie['introRiche']}'), 'Texte AVANT');
      expect(copie['modeleVersion'], 1);
    });
  });

  test('la collection voyage : famille B à la mère Dart et au banc Node, au pont du poste ; jamais vers un téléphone', () {
    expect(collectionsActivite, contains('modelesRapports'));
    final dart = File('../../packages/sync_dart/lib/src/mere.dart').readAsStringSync();
    expect(dart, contains("'modelesRapports': 'B'"));
    expect(dart, contains("collectionsRapportsModelesJamaisMobile = {'modelesRapports'}"));
    expect(dart, contains('...collectionsRapportsModelesJamaisMobile'), reason: 'exclue au chemin de lecture du mobile');
    final js = File('../../packages/sync/banc/mere.js').readAsStringSync();
    expect(js, contains("modelesRapports: 'B'"));
    expect(RegExp(r'const MOBILE_JAMAIS = \[([^\]]*)\]').firstMatch(js)!.group(1)!, contains("'modelesRapports'"));
  });

  test('le fichier d’échange : l’export natif ne dépend d’aucun réseau (aucune URL dans le code des échanges)', () {
    final src = File('lib/modules/rap/rap_modeles_fichiers.dart').readAsStringSync();
    expect(src, isNot(contains('http://')));
    expect(src, isNot(contains('https://')));
  });
}
