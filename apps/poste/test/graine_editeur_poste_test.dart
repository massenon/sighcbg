import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/graine_editeur_poste.dart';
import 'package:sigh_poste/core/service_parametres.dart';
import 'package:sigh_poste/donnees/magasin.dart';

/// Graine de l'installation des coordonnées de l'éditeur (Direction, 25/11/2026, image 184). Graine FICTIVE : le dépôt public ne contient aucune coordonnée réelle.
typedef M = Map<String, Object?>;

Magasin vide() => Magasin({'utilisateurs': <M>[], 'audit': <M>[]})..horloge = () => DateTime(2026, 11, 25, 9);

const _graineFictive = {
  'editeur': {
    'titre': 'ÉDITEUR',
    'nom': 'Éditeur Fictif',
    'fonction': 'Fonction fictive',
    'telephones': ['+000 00 00 00 01'],
    'courriels': ['editeur@exemple.invalid'],
  },
  'editeurAdditionnel': {'titre': 'ÉDITEUR (avec)', 'nom': 'Associé Fictif'},
  'maitriseOeuvre': {'titre': 'MAÎTRISE D’ŒUVRE', 'nom': 'Structure Fictive', 'description': 'Description fictive.', 'projet': 'Projet fictif'},
};

void main() {
  late Directory dossier;
  setUp(() => dossier = Directory.systemTemp.createTempSync('graine-editeur-'));
  tearDown(() {
    ListesReference.debrancher();
    dossier.deleteSync(recursive: true);
  });

  void poser(Object contenu, {bool bom = false}) =>
      File('${dossier.path}/$accFichierGraineEditeur').writeAsStringSync('${bom ? '﻿' : ''}${contenu is String ? contenu : jsonEncode(contenu)}');

  test('sans fichier : rien n’est écrit, l’écran dira « À saisir »', () {
    final m = vide();
    serviceParametres(m, auteur: () => 'Poste mère').semerDefauts();
    expect(GraineEditeurPoste.lire(dossier.path), isNull);
    expect(GraineEditeurPoste.appliquer(m, dossierExecutable: dossier.path), 0);
    ListesReference.brancher(() => m.collection(parCollectionParametres).toutes, horloge: m.horloge);
    expect(accEditeurRenseigne, isFalse);
  });

  test('graine présente : réglages DATÉS (motif « graine de l’installation »), coordonnées renseignées, maîtrise d’œuvre lue ; le journal ne porte aucune valeur', () {
    final m = vide();
    serviceParametres(m, auteur: () => 'Poste mère').semerDefauts();
    poser(_graineFictive, bom: true);
    expect(GraineEditeurPoste.appliquer(m, dossierExecutable: dossier.path), 8);
    final s = serviceParametres(m, auteur: () => 'lecture');
    final v = s.versions('support.editeurAuteur').firstWhere((x) => x.version > 0);
    expect(v.motif, accMotifGraineEditeur);
    expect(v.dateEffet, '2026-11-25');
    expect(v.auteur, 'Installation');
    ListesReference.brancher(() => m.collection(parCollectionParametres).toutes, horloge: m.horloge);
    expect(accEditeurRenseigne, isTrue);
    expect(accEditeur['auteur'], 'Éditeur Fictif');
    expect(accEditeurAdresseMessage, 'editeur@exemple.invalid');
    expect(accEditeurAdditionnel, 'Associé Fictif');
    expect(accMaitriseOeuvre, (nom: 'Structure Fictive', description: 'Description fictive.', projet: 'Projet fictif'));
    final journal = jsonEncode(m.collection('audit').toutes);
    expect(journal, contains('graine de l’installation'));
    expect(journal, isNot(contains('Éditeur Fictif')), reason: 'le journal nomme les clés, jamais les valeurs');
  });

  test('une seule fois : une clé déjà réglée (modifiée, ou effacée exprès) n’est jamais réécrite par la graine', () {
    final m = vide();
    final s = serviceParametres(m, auteur: () => 'Administrateur', horloge: m.horloge);
    s.semerDefauts();
    poser(_graineFictive);
    expect(GraineEditeurPoste.appliquer(m, dossierExecutable: dossier.path), 8);
    expect(GraineEditeurPoste.appliquer(m, dossierExecutable: dossier.path), 0);
    final m2 = vide();
    final s2 = serviceParametres(m2, auteur: () => 'Administrateur', horloge: m2.horloge)..semerDefauts();
    expect(s2.regler('support.editeurAuteur', 'Nom saisi', '2026-11-25').ok, isTrue);
    expect(GraineEditeurPoste.appliquer(m2, dossierExecutable: dossier.path), 7);
    expect(s2.valeur('support.editeurAuteur', '2026-11-25'), 'Nom saisi');
  });

  test('fichier illisible : ignoré, rien n’est écrit', () {
    final m = vide();
    poser('{ pas du json');
    expect(GraineEditeurPoste.lire(dossier.path), isNull);
    expect(GraineEditeurPoste.appliquer(m, dossierExecutable: dossier.path), 0);
  });

  test('adresse du relais (clé relais, valeur FICTIVE) : proposée seulement sans adresse déjà réglée ; jamais un réglage support ; graine sans relais : rien', () {
    poser({..._graineFictive, 'relais': 'https://relais.exemple.bj/'});
    expect(GraineEditeurPoste.relaisParDefaut(relaisDejaRegle: '', dossier: dossier.path), 'relais.exemple.bj');
    expect(GraineEditeurPoste.relaisParDefaut(relaisDejaRegle: 'https://deja.exemple.bj', dossier: dossier.path), isNull, reason: 'une adresse réglée n’est jamais remplacée');
    expect(GraineEditeurPoste.lire(dossier.path)!.keys.where((k) => k.contains('relais')), isEmpty);
    poser({..._graineFictive, 'relais': 'http://relais.exemple.bj'});
    expect(GraineEditeurPoste.relaisParDefaut(relaisDejaRegle: '', dossier: dossier.path), isNull, reason: 'jamais une adresse hors https');
    poser(_graineFictive);
    expect(GraineEditeurPoste.relaisParDefaut(relaisDejaRegle: '', dossier: dossier.path), isNull);
    poser('{ illisible');
    expect(GraineEditeurPoste.relaisParDefaut(relaisDejaRegle: '', dossier: dossier.path), isNull);
  });

  test('le dépôt ne porte aucune graine réelle : le fichier est ignoré par git et absent de l’installateur versionné', () {
    final ignore = File('../../.gitignore').readAsStringSync();
    expect(ignore, contains('apps/poste/installer/donnees-editeur.json'));
    final iss = File('installer/sigh_poste.iss').readAsStringSync();
    expect(iss, contains('donnees-editeur.json'));
    final bat = File('build_windows.bat').readAsStringSync();
    expect(bat, contains(r'.sigh-cbg\couverture.json'));
    expect(bat, contains('installer\\donnees-editeur.json'));
  });
}
