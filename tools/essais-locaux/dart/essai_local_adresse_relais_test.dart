// ESSAI LOCAL : l'adresse du relais est PROPOSÉE à l'activation de la mère (assistant « Configurations à faire », bouton Activer).
//   A. graine de TEST (donnees-editeur.json, clé `relais`) dans un dossier temporaire ($ESSAI_GRAINE_DIR, jamais ~/.sigh-cbg ni le clone) : champ prérempli sans « https:// » ;
//   B. installation /RELAIS=<url> : l'installateur écrit {app}\config-clinique.json {"relais": "<url>"} (EcrireConfigClinique de sigh_poste.iss) ; le poste le charge
//      (ConfigCliniquePoste.charger) et le champ est prérempli ;
//   C. rien : champ vide.
// Lancé par essai_adresse_relais.py (copié dans apps/poste/test/ puis retiré). La graine privée réelle est lue au chemin %USERPROFILE%\.sigh-cbg\couverture.json par
// build_windows.bat, qui la copie en installer\donnees-editeur.json (clés editeur, editeurAdditionnel, maitriseOeuvre, relais) ; le poste lit ce fichier à côté de l'exécutable.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_clinique.dart';
import 'package:sigh_poste/core/graine_editeur_poste.dart';
import 'package:sigh_poste/core/identifiants.dart';

import 'aide_polices.dart';
import 'installation_ecrans_test.dart' show installeEtConnecte, toucher, fin;

void main() {
  const adresse = 'https://relais-essai.exemple.bj';
  setUpAll(() async {
    await chargerPolices();
    ServiceIdentifiants.parametres = AccParametresHachage.tests;
  });
  String saisie(WidgetTester t) => (t.widget(find.descendant(of: find.byKey(const Key('kit:champ:relais')), matching: find.byType(TextField))) as TextField).controller!.text;
  final grainePropre = Platform.environment['ESSAI_GRAINE_DIR'];

  testWidgets('A. graine de test : adresse proposée et préremplie dans l’assistant', skip: grainePropre == null, (t) async {
    final avant = ConfigCliniquePoste.valeur.value;
    GraineEditeurPoste.dossierExecutable = grainePropre;
    ConfigCliniquePoste.valeur.value = const ConfigClinique();
    addTearDown(() {
      GraineEditeurPoste.dossierExecutable = null;
      ConfigCliniquePoste.valeur.value = avant;
    });
    expect(File('$grainePropre/$accFichierGraineEditeur').existsSync(), isTrue);
    expect(GraineEditeurPoste.relaisParDefaut(relaisDejaRegle: ''), 'relais-essai.exemple.bj');
    await installeEtConnecte(t);
    await toucher(t, find.byKey(const Key('ins:activer')));
    expect(saisie(t), 'relais-essai.exemple.bj');
    await fin(t);
  });

  testWidgets('B. installation /RELAIS=<url> : config-clinique.json écrit comme l’installateur, chargé par le poste, champ prérempli', (t) async {
    final avant = ConfigCliniquePoste.valeur.value;
    final app = Directory.systemTemp.createTempSync('essai-app-');
    final donnees = Directory.systemTemp.createTempSync('essai-donnees-');
    // Texte exact de EcrireConfigClinique (sigh_poste.iss) : '{' + '"relais": "' + A + '"' + '}'
    File('${app.path}/${ConfigClinique.nomFichier}').writeAsStringSync('{"relais": "$adresse"}');
    GraineEditeurPoste.dossierExecutable = Directory.systemTemp.createTempSync('essai-sans-graine-').path; // aucune graine : seule /RELAIS joue
    addTearDown(() {
      GraineEditeurPoste.dossierExecutable = null;
      ConfigCliniquePoste.valeur.value = avant;
      app.deleteSync(recursive: true);
      donnees.deleteSync(recursive: true);
    });
    ConfigCliniquePoste.charger(dossierDonnees: donnees.path, dossierExecutable: app.path);
    expect(ConfigCliniquePoste.valeur.value.relais, adresse);
    await installeEtConnecte(t);
    await toucher(t, find.byKey(const Key('ins:activer')));
    expect(saisie(t), 'relais-essai.exemple.bj');
    await fin(t);
  });

  testWidgets('C. ni graine ni /RELAIS : champ vide (rien n’est inventé)', (t) async {
    final avant = ConfigCliniquePoste.valeur.value;
    GraineEditeurPoste.dossierExecutable = Directory.systemTemp.createTempSync('essai-sans-graine-').path;
    ConfigCliniquePoste.valeur.value = const ConfigClinique();
    addTearDown(() {
      GraineEditeurPoste.dossierExecutable = null;
      ConfigCliniquePoste.valeur.value = avant;
    });
    await installeEtConnecte(t);
    await toucher(t, find.byKey(const Key('ins:activer')));
    expect(saisie(t), isEmpty);
    await fin(t);
  });
}
