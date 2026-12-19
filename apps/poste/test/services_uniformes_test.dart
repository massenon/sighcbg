import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/shell/choix_exercice.dart';

import 'aide_polices.dart';
import 'm14_aide.dart';

/// LE CHAMP « SERVICE » EST UNIQUE (Direction, 24/11/2026) : l'organisation (`secteurs`) et les spécialités actives sont la seule source ; tous les écrans lisent la même fonction
/// (`optionsServices`), sans doublon de casse ni d'accents, en casse normale, triés. Une spécialité créée devient un service ; archivée, elle n'en est plus un.
Magasin magasinAvecDoublons() {
  final m = magasinM14();
  // Le jeu livré avant la fusion : « DIRECTION » (secteur) et « Direction » (personnel) coexistaient.
  for (final f in List<Fiche>.of(m.collection('secteurs').toutes)) {
    m.collection('secteurs').mettreAJour(f['id'], {'statut': 'archive'});
  }
  for (final l in ['DIRECTION', 'Direction', 'COMPTABILITÉ', 'Comptabilité', 'MÉDECINE GÉNÉRALE', 'Médecine générale']) {
    m.collection('secteurs').inserer({'libelle': l, 'statut': 'actif', 'role': 'agentadmin', 'ordre': 1}, prefixe: 'SEC');
  }
  return m;
}

List<String> options(WidgetTester t, String champ) {
  for (final f in t.widgetList<FormulaireSigh>(find.byType(FormulaireSigh)).toList().reversed) {
    final d = f.controleur.champs.where((c) => c.nom == champ).firstOrNull;
    if (d != null) return [for (final o in d.options) o.valeur];
  }
  fail('champ $champ introuvable');
}

Future<void> nouveau(WidgetTester t, String debut) async {
  final b = find.byWidgetPredicate((w) => w is BoutonSigh && w.libelle.startsWith(debut)).first;
  await toucherM14(t, b);
}

void sansDoublon(List<String> l, String ou) {
  expect({for (final s in l) cleDeService(s)}.length, l.length, reason: '$ou : doublon dans $l');
  expect(l, isNot(contains('DIRECTION')), reason: ou);
  expect(l, isNot(contains('COMPTABILITÉ')), reason: ou);
  expect(l, containsAll(['Direction', 'Comptabilité', 'Médecine générale']), reason: ou);
}

void main() {
  setUpAll(chargerPolices);
  setUp(ChoixExercice.reinitialiser);
  tearDown(() {
    ToastsSigh.viderPourTests();
    ChoixExercice.reinitialiser();
  });

  test('la fonction partagée rend une seule liste, sans doublon, depuis le magasin', () {
    final m = magasinAvecDoublons();
    final l = [for (final o in optionsServices()) o.valeur];
    sansDoublon(l, 'optionsServices');
    expect(l, ServicesClinique.libelles());
    expect(m.collection('secteurs').actives.length, 6, reason: 'rien n\'est supprimé : les doublons sont fusionnés à la lecture');
  });

  testWidgets('quatre écrans (plan d\'action, personnel, comptes, courrier) proposent exactement la même liste de services', (t) async {
    final m = magasinAvecDoublons();
    final attendue = ServicesClinique.libelles();
    sansDoublon(attendue, 'source');

    // Le plan d'action (Service porteur) : ouvrir le plan, puis « Nouvelle action ».
    await ouvrirM14(t, m, 'm13-plan-annuel');
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Ouvrir le plan de l’exercice 2026'));
    await nouveau(t, 'Nouvelle action');
    final pta = options(t, 'service');
    sansDoublon(pta, 'plan d\'action');
    expect(pta, attendue);

    await ouvrirM14(t, m, 'm10-personnel');
    await nouveau(t, 'Nouveau');
    final personnel = options(t, 'service');
    sansDoublon(personnel, 'personnel');
    expect(personnel, attendue);

    await ouvrirM14(t, m, 'm14-utilisateurs');
    await nouveau(t, 'Nouveau');
    final comptes = options(t, 'service');
    sansDoublon(comptes, 'comptes');
    expect(comptes, attendue);

    await ouvrirM14(t, m, 'm13-courriers');
    await nouveau(t, 'Nouveau');
    final courrier = options(t, 'affecteA');
    sansDoublon(courrier, 'courrier');
    expect(courrier, attendue);
    await t.pump(const Duration(seconds: 10));
  });

  test('une spécialité créée devient un service ; archivée, elle n\'en est plus un ; les fiches qui la portent restent lisibles', () {
    final m = magasinAvecDoublons();
    expect(ServicesClinique.libelles(), isNot(contains('Dermatologie')));
    final ins = m.collection('specialites').inserer({'code': 'dermatologie', 'libelle': 'Dermatologie', 'statut': 'actif', 'ordre': 99, 'modele': {'version': 1, 'sections': []}}, prefixe: 'SPE');
    expect([for (final o in optionsServices()) o.valeur], contains('Dermatologie'));
    // Archivée : retirée des choix ; la valeur déjà portée par une fiche reste lisible (sélection avec valeurs existantes).
    m.collection('specialites').archiver(ins.fiche['id']);
    expect([for (final o in optionsServices()) o.valeur], isNot(contains('Dermatologie')));
    expect([for (final o in optionsServices(existants: ['Dermatologie'])) o.valeur], contains('Dermatologie'));
  });

  test('un poste installé avant la fusion (secteurs en capitales, services du personnel en casse normale) ne voit plus de doublon, rien n\'est supprimé', () {
    final m = magasinM14();
    final avant = m.collection('secteurs').toutes.length;
    m.collection('secteurs').inserer({'libelle': 'LABORATOIRE', 'statut': 'actif', 'role': 'agentadmin'}, prefixe: 'SEC');
    final l = ServicesClinique.avecValeurs([for (final e in m.collection('personnel').actives) e['service']]);
    expect({for (final s in l) cleDeService(s)}.length, l.length);
    expect(m.collection('secteurs').toutes.length, avant + 1);
  });
}
