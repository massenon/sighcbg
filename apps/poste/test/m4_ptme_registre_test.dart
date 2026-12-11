import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/modules/m4/mat_suivis.dart';

import 'aide_polices.dart';

/// Registre PTME aligné sur le registre papier national : date, n° d'ordre mensuel et tranche d'âge CALCULÉS, nouveaux champs saisis.
final donnees = DonneesNavigation.depuisDossier();
final auj = DateTime(2026, 8, 16, 12);

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  test('tranche d\'âge du registre papier', () {
    final ref = DateTime(2026, 8, 16);
    expect(ptmeTrancheAge('2013-01-01', ref), '-15');
    expect(ptmeTrancheAge('2010-08-16', ref), '15-24');
    expect(ptmeTrancheAge('2001-08-17', ref), '15-24');
    expect(ptmeTrancheAge('1990-01-01', ref), '25-49');
    expect(ptmeTrancheAge('1976-08-01', ref), '50+');
    expect(ptmeTrancheAge(null, ref), 'Âge inconnu');
  });

  test('n° d\'ordre mensuel : rang dans le mois selon la date', () {
    final l = [
      {'id': 'a', 'date': '2026-08-20', 'reference': 'PTME-0001'},
      {'id': 'b', 'date': '2026-08-05', 'reference': 'PTME-0002'},
      {'id': 'c', 'date': '2026-09-01', 'reference': 'PTME-0003'},
      {'id': 'd', 'reference': 'PTME-0004'},
    ];
    expect(ptmeOrdreMensuel(l, l[1]), 1);
    expect(ptmeOrdreMensuel(l, l[0]), 2);
    expect(ptmeOrdreMensuel(l, l[2]), 1);
    expect(ptmeOrdreMensuel(l, l[3]), isNull);
  });

  testWidgets('création d\'une fiche PTME avec les champs du registre papier', (t) async {
    final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
    final mere = m.collection('patients').toutes.firstWhere((p) => p['sexe'] == 'F' && p['dateNaissance'] != null && '${p['dateNaissance']}'.isNotEmpty);
    final col = m.collection('ptme');
    final n0 = col.toutes.length;
    col.inserer({'patientCode': mere['code'], 'patientId': mere['id'], 'patient': 'x', 'date': '2031-03-03', 'allaitement': 'Exclusif'}, prefixe: 'PTM');
    t.view.physicalSize = const Size(1600, 1100);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    await t.pumpWidget(SighPoste(
        key: UniqueKey(),
        donnees: donnees,
        config: const ConfigPoste(mode: ModePoste.fileul, role: 'admin'),
        ecranInitial: 'm4-ptme',
        magasin: m,
        horloge: () => auj));
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    await t.ensureVisible(find.widgetWithText(BoutonSigh, 'Nouveau').first);
    await t.tap(find.widgetWithText(BoutonSigh, 'Nouveau').first);
    await t.pump(const Duration(milliseconds: 400));
    final ctl = t.widget<FormulaireSigh>(find.byType(FormulaireSigh).last).controleur;
    expect(ctl['date'], '2026-08-16', reason: 'la date de la fiche vaut aujourd\'hui par défaut');
    final saisie = <String, Object?>{
      'patientCode': mere['code'],
      'date': '2031-03-10',
      'categorie': 'N',
      'nationalite': 'Béninoise',
      'niveauEtude': 'S',
      'etatMatrimonial': 'UL',
      'profession': 'Commerçante',
      'carre': 'Carré 12',
      'maison': 'M-45',
      'depT1': 'Fait',
      'depT2': 'Non fait',
      'depHepB': 'Oui',
      'vihResultat': 'N',
      'syphilis': 'Négatif',
      'agHbs': 'Négatif',
      'traitementSyphilis': 'Non',
      'chargeViraleFaite': 'Oui',
      'chargeViraleValeur': '< 50 copies/ml',
      'signesTb': 'Oui',
      'pecVihDate': '2026-08-12',
      'pecVihCode': 'PEC-001',
      'statutVihConjoint': 'I',
      'allaitement': 'Exclusif',
    };
    for (final e in saisie.entries) {
      ctl.poser(e.key, e.value);
    }
    await t.pump();
    await t.tap(find.widgetWithText(BoutonSigh, 'Créer'));
    await t.pump(const Duration(milliseconds: 400));
    expect(col.toutes.length, n0 + 2);
    final f = col.toutes.firstWhere((x) => x['date'] == '2031-03-10');
    for (final e in saisie.entries) {
      expect('${f[e.key]}', '${e.value}', reason: e.key);
    }
    expect(f.containsKey('ordreMensuel') || f.containsKey('trancheAge'), isFalse, reason: 'calculés, jamais stockés');
    expect(ptmeOrdreMensuel(col.toutes, f), 2, reason: 'deuxième fiche du mois d\'août');
    final attendue = ptmeTrancheAge(mere['dateNaissance'], DateTime(2031, 3, 10));
    await t.pump(const Duration(seconds: 1));
    expect(find.text(attendue), findsWidgets, reason: 'la tranche d\'âge calculée s\'affiche dans le tableau');
    await t.pump(const Duration(seconds: 10));
  });
}
