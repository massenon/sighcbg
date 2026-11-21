import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/modules/cfg/cfb_notifications.dart' show CfbAudio;

/// Les adaptations de navigation de la Direction (20/11/2026) : « Finances » au ruban, « Importation de données » réduite à un lien de l'Administration.
/// Le manifeste de la maquette, lui, n'est pas modifié.
void main() {
  final brut = (jsonDecode(File('assets/donnees/manifeste.json').readAsStringSync()) as Map).cast<String, Object?>();
  final adapte = DonneesNavigation.adapterManifesteJson(brut);
  final m = Manifeste.depuisJson(adapte);

  test('le domaine s’appelle « Finances » partout, jamais « Financier »', () {
    expect(m.domaines.map((d) => d.nom), contains('Finances'));
    expect(m.domaines.map((d) => d.nom), isNot(contains('Financier')));
    expect(m.rangees.where((r) => r.domaine == 'Financier'), isEmpty);
    expect(m.tousLesEcrans.where((e) => e.domaine == 'Financier'), isEmpty);
    expect(m.rangees.where((r) => r.domaine == 'Finances'), isNotEmpty);
  });

  test('Importation de données : la rangée de Système reste au manifeste mais hors ruban ; un lien unique vers sa page d’accueil dans Administration', () {
    final systeme = m.rangees.where((r) => r.code == 'IMP' && r.domaine == 'Système').toList();
    expect(systeme, hasLength(1), reason: 'la page d’accueil du module, le plan du site et la recherche la composent toujours');
    expect(systeme.single.auRuban, isFalse, reason: 'plus de méga-menu de 26 écrans au ruban Système');
    final lien = m.rangees.where((r) => r.code == 'IMP' && r.auRuban).toList();
    expect(lien, hasLength(1));
    expect(lien.single.domaine, 'Administration');
    expect(lien.single.ecrans, ['imp-accueil']);
    expect(lien.single.libellesRuban['imp-accueil'], 'Importation de données IMP');
    // Les écrans d’import restent connus (la page d’accueil du module les propose).
    expect(m.ecran('imp-patients'), isNotNull);
  });

  test('le lien « Importation de données IMP » est RÉELLEMENT offert au ruban (Administration) et le méga-menu a disparu de Système', () {
    final d = DonneesNavigation.depuisDossier();
    final ruban = d.manifeste.ruban(d.matrice, 'admin', estMere: false);
    final admin = ruban.firstWhere((x) => x.nom == 'Administration').rangees.where((g) => g.code == 'IMP' && g.auRuban).toList();
    expect(admin, hasLength(1), reason: 'le lien existe pour un profil qui importe');
    expect(admin.single.ecrans.map((e) => e.id), ['imp-accueil']);
    expect(admin.single.libellesRuban['imp-accueil'], 'Importation de données IMP');
    final systeme = ruban.where((x) => x.nom == 'Système').expand((x) => x.rangees).where((g) => g.code == 'IMP' && g.auRuban);
    expect(systeme, isEmpty, reason: 'plus de méga-menu de 26 écrans dans Système');
    expect(ruban.expand((x) => x.rangees).any((g) => g.code == 'IMP' && !g.auRuban), isTrue, reason: 'la rangée reste pour la page d’accueil du module');
  });

  test('l’adaptation est idempotente et ne touche pas le manifeste d’origine', () {
    expect(jsonEncode(DonneesNavigation.adapterManifesteJson(adapte)), jsonEncode(adapte));
    expect((brut['domaines'] as List).map((d) => (d as Map)['nom']), contains('Financier'));
  });

  test('le son d’alerte est un WAV valide, plus long et plus grave pour une alerte grave', () {
    for (final fort in [false, true]) {
      final w = CfbAudio.sonWav(fort: fort);
      expect(String.fromCharCodes(w.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(w.sublist(8, 16)), 'WAVEfmt ');
      expect(String.fromCharCodes(w.sublist(36, 40)), 'data');
      expect(w.length, greaterThan(44 + 2000));
      // Le fichier n’est pas muet : au moins un échantillon significatif.
      final donnees = w.buffer.asByteData(44);
      var crete = 0;
      for (var i = 0; i + 1 < donnees.lengthInBytes; i += 2) {
        final v = donnees.getInt16(i, Endian.little).abs();
        if (v > crete) crete = v;
      }
      expect(crete, greaterThan(10000));
    }
    expect(CfbAudio.sonWav(fort: true).length, greaterThan(CfbAudio.sonWav(fort: false).length));
  });
}
