// Le vidage du jeu de démonstration ne touche JAMAIS la configuration de la clinique (Direction, 23/11/2026) : les spécialités (et le méga-menu « Spécialités » qu'elles engendrent), les services et secteurs,
// les natures, les paramètres et toute collection essentielle survivent à l'archivage comme à la suppression physique.
// Cause du défaut : `specialites` (avec `chambres` et `lits`) était classée « activité » (absente de `cfbEssentielles`) : le vidage l'archivait ou l'effaçait avec le jeu.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show IdentiteClinique, cfbConfigurationOrganisation, cfbEssentielles, cfbEstFicheDuJeuConservee, servicesDeLaClinique, specModule, specRangeeLibelle;
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/base_portable_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/modules/cfg/cfb_commun.dart' show cfbPoserReglage;
import 'package:sigh_poste/modules/cfg/cfb_systeme.dart';

import 'aide_nettoyage.dart';
import 'aide_polices.dart';
import 'm14_aide.dart';
import 'aide_admin.dart';

Magasin livre() => avecAdminInstallation(Magasin.depuisDossier(Magasin.collectionsDuJeu, 'assets/donnees/jeu'));

final cle = List<int>.generate(32, (i) => (i * 11 + 5) % 256);

/// Les identifiants que chaque collection de configuration porte, hors fiches fictives des référentiels conservés (elles partent, c'est voulu), hors journal d'audit (il s'enrichit) et hors comptes `utilisateurs` (les comptes de démonstration sans mot de passe partent : décision du 03/11/2026, ce ne sont pas de la configuration).
Map<String, Set<String>> configuration(Magasin m) => {
      for (final n in cfbCollectionsConservees())
        if (n != 'audit' && n != 'utilisateurs' && Magasin.collectionsDuJeu.contains(n))
          n: {for (final f in m.collection(n).toutes) if (!cfbEstFicheDuJeuConservee(n, f)) '${f['id']}'}
    };

/// Le méga-menu « Spécialités » tel que le ruban le dessine pour un administrateur : libellés des écrans de la rangée.
List<String> menuSpecialites(Magasin m) {
  final nav = DonneesNavigation.depuisDossier().aChaud(m);
  final ruban = nav.manifeste.ruban(nav.matrice, 'admin', estMere: false);
  return [
    for (final d in ruban)
      for (final r in d.rangees.where((r) => r.code == specModule && r.label == specRangeeLibelle)) ...r.ecrans.map((e) => e.label)
  ];
}

void main() {
  setUpAll(chargerPolices);
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('sigh-vidage-config-'));
  tearDown(() => supprimerTemp(tmp));

  Magasin pret() {
    final m = livre();
    cfbPoserReglage(m, 'reinitAutorisee', true);
    return m;
  }

  test('les spécialités, les chambres et les lits sont de la configuration : essentielles, donc conservées', () {
    expect(cfbConfigurationOrganisation, containsAll(['specialites', 'chambres', 'lits']));
    for (final n in ['specialites', 'chambres', 'lits', 'secteurs', 'naturesFacture', 'modulesActifs', 'rbac', 'parametresAib', 'baremeAib']) {
      expect(cfbCollectionsConservees(), contains(n), reason: n);
    }
    // Les collections d'activité (celles que le vidage retire) ne contiennent aucune configuration d'organisation.
    final activite = cfbNomsCollections().where((x) => !cfbCollectionsConservees().contains(x)).toSet();
    expect(activite.intersection({'specialites', 'chambres', 'lits', 'secteurs', 'naturesFacture', 'modulesActifs', 'rbac'}), isEmpty);
    expect(activite, containsAll(['patients', 'consultations', 'factures']));
  });

  test('ARCHIVER le jeu : les spécialités actives et le méga-menu « Spécialités » restent', () {
    final m = pret();
    final avant = m.collection('specialites').actives.map((f) => f['id']).toList();
    final menuAvant = menuSpecialites(m);
    final servicesAvant = servicesDeLaClinique(secteurs: m.collection('secteurs').actives, specialites: m.collection('specialites').actives);
    expect(avant.length, greaterThan(5));
    expect(menuAvant, isNotEmpty);
    final config = configuration(m);

    cfbArchiverJeuDemo(m, motifDuGeste: 'Mise en production');

    expect(m.collection('specialites').actives.map((f) => f['id']).toList(), avant);
    expect(m.collection('specialites').toutes.where((f) => f['statut'] == 'archive'), isEmpty);
    expect(menuSpecialites(m), menuAvant);
    expect(servicesDeLaClinique(secteurs: m.collection('secteurs').actives, specialites: m.collection('specialites').actives), servicesAvant);
    expect(configuration(m), config);
  });

  testWidgets('SUPPRIMER physiquement le jeu : mêmes garanties, aucune collection de configuration effacée', (t) async {
    final m = pret();
    final avant = m.collection('specialites').actives.map((f) => f['id']).toList();
    final menuAvant = menuSpecialites(m);
    // Une spécialité créée par la clinique après la livraison survit aussi.
    final creee = m.collection('specialites').inserer({'code': 'dermatologie', 'libelle': 'Dermatologie', 'statut': 'actif', 'ordre': 99, 'modele': {'version': 1, 'sections': []}}, prefixe: 'SPE');
    final id = '${creee.fiche['id']}';
    final config = configuration(m);

    ServiceBasePortable(magasin: m, dossierDonnees: tmp.path, role: () => 'fileul', cleClinique: () async => cle, peut: (_) => true, rattache: () => false).installer();
    final sauvegarde = await t.runAsync(() => cfbSauvegardeChiffreeAvantSuppression(m));
    cfbSupprimerJeuPhysiquement(m, motif: 'Fin de la recette', confirmation: IdentiteClinique.confirmationReinit, second: 'Dr Direction', confirme: true, sauvegarde: sauvegarde);

    expect(m.collection('specialites').actives.map((f) => f['id']), containsAll([...avant, id]));
    expect(menuSpecialites(m), containsAll(menuAvant));
    expect(menuSpecialites(m).any((l) => l.contains('Dermatologie')), isTrue);
    expect(configuration(m), config, reason: 'aucune fiche de configuration effacée');
    // L'activité, elle, est bien vidée.
    expect(m.collection('consultations').toutes, isEmpty);
    expect(m.collection('patients').toutes, isEmpty);
  });
}
