import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/cfg/cfa_commun.dart';
import 'package:sigh_poste/modules/m10/rha_commun.dart';

import 'aide_polices.dart';
import 'm14_aide.dart';

/// LES FONCTIONS DES AGENTS ADMINISTRABLES (Direction, 25/11/2026 : « les postes RH, assurance, radiologie manquent ; un CRUD pour créer les postes et fonctions »).
void main() {
  setUpAll(() async {
    await chargerPolices();
    cfaPoserNavigation(donneesNav);
  });
  tearDown(ToastsSigh.viderPourTests);

  casM14('le champ « Fonction » d’un agent propose RH, assurance, radiologie ; une fonction créée à l’Organisation s’y ajoute, archivée elle en sort', (t) async {
    final m = magasinM14();
    var libelles = rhaOptionsFonctions().map((o) => o.libelle).toList();
    expect(libelles, containsAll(['Responsable radiologie', 'Responsable assurance', 'Chargé(e) de l’administration et des ressources humaines']));
    final r = m.collection('fonctions').inserer({'statut': 'actif', 'code': 'pharmacien', 'libelle': 'Pharmacien responsable'}, prefixe: 'FON');
    libelles = rhaOptionsFonctions().map((o) => o.libelle).toList();
    expect(libelles, contains('Pharmacien responsable'));
    m.collection('fonctions').archiver(r.fiche['id']);
    expect(rhaOptionsFonctions().map((o) => o.libelle), isNot(contains('Pharmacien responsable')));
  });

  casM14('l’onglet « Fonctions » de l’Organisation : vide au départ, il propose de charger les fonctions de départ, qui deviennent alors modifiables', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-organisation', role: 'admin');
    await t.tap(find.text('Fonctions'));
    await t.pumpAndSettle();
    expect(find.text('Nouvelle fonction'), findsWidgets);
    final bouton = find.textContaining('Charger les fonctions de départ');
    expect(bouton, findsOneWidget);
    await t.tap(bouton);
    await t.pumpAndSettle();
    expect(m.collection('fonctions').actives.length, greaterThan(20));
    expect(find.textContaining('Charger les fonctions de départ'), findsNothing, reason: 'toutes sont chargées : le bouton disparaît');
    expect(find.text('Accueil / Secrétaire médical'), findsWidgets, reason: 'la première page du tableau (tri par libellé) montre les fonctions chargées');
  });
}
