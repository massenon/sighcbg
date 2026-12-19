// COUVERTURE de l'archivage et de la suppression définitive EN MASSE (Direction, constat du 03/12/2026 : « le bouton rouge Archiver ne s'affiche pas dans toutes les tables quand on
// sélectionne une ligne » ; même demande pour « Supprimer définitivement » dans l'onglet des archives).
//
// Trois gardes :
//  1. SOURCE : tout fichier qui offre « Archiver » sur une ligne d'un tableau à cases branche aussi l'archivage de la sélection (ArchivageLot ou actionsGroupe), sauf exception MOTIVÉE ci-dessous ;
//  2. EXÉCUTION : chaque écran porté s'ouvre sous l'administrateur ; pour chaque tableau à cases, si une ligne offre « Archiver », cocher une ligne fait paraître « Archiver » dans la barre ;
//     dans l'onglet des archives, si une ligne offre « Suppression définitive », la sélection offre « Supprimer définitivement » ;
//  3. un écran sans cette commande doit être dans la liste des exceptions, avec son motif.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/controleur_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/core/parametres_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/session_caisse_poste.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/mere/activation.dart';
import 'package:sigh_poste/mere/client_mere.dart';
import 'package:sigh_poste/modules/registre.dart';

import 'activation_test.dart' show FauxService;
import 'aide_etat_maquette.dart';
import 'aide_polices.dart';

/// EXCEPTIONS DE SOURCE : fichier (sous `lib/`) → motif. Une commande « Archiver » qui n'est pas une ligne d'un tableau à cases, ou un archivage qui n'est pas celui d'une fiche.
const exceptionsSource = <String, String>{
  'modules/cfg/cfb_systeme.dart': '« Archiver le jeu de démonstration » est la mise en production (un bouton de page), non une ligne de tableau.',
  'modules/m10/rhb_planning.dart': '« Archiver ce régime » vit dans un mini-tableau de lecture (MiniTableauSigh) : pas de cases à cocher.',
  'modules/m14/roles.dart': 'la matrice des rôles est une grille construite à la main (Table), sans cases ; un rôle s’archive un par un, avec la liste de ses comptes bloqués dite à la confirmation.',
  'modules/m9/facture_mere.dart': '« Archiver le brouillon » de facture compagnie libère, une par une, les factures patients qu’il réservait (décision du 05/12/2026) : un brouillon à la fois, confirmé, jamais en lot.',
  'modules/m8/parametres_caisse.dart': 'tableau des coupures : `selectionnable: false` voulu (une dizaine de lignes de réglage, archivage/restauration par ligne avec refus du moteur de session).',
  'modules/m9/assures.dart': 'les lignes sont des DOSSIERS PATIENTS : « Archiver la couverture » (décision du 08/12/2026) archive la couverture en cours d’un dossier, jamais la ligne ; '
      'chaque dossier passe par son refus nommé (COUVERTURE_DEJA_FACTUREE, geste « Changer d’assurance ») et sa confirmation qui dit que le dossier redevient non assuré : un à la fois.',
};

/// EXCEPTIONS D'EXÉCUTION : `écran|nomExport` → motif (tableaux à cases dont une ligne offre « Archiver » mais dont la sélection ne l'offre pas, ou archives sans suppression définitive).
const exceptionsExecution = <String, String>{
  'm9-assures|assures': 'même motif que la source `modules/m9/assures.dart` : la ligne est un dossier patient, « Archiver la couverture » (08/12/2026) se fait dossier par dossier.',
};

/// Pour diagnostiquer un seul écran : `--dart-define=ECRAN=m14-soignants`.
const solo = String.fromEnvironment('ECRAN');

Finder etiquette(String libelle) => find.byWidgetPredicate((w) => w is Semantics && w.properties.label == libelle);

void main() {
  setUpAll(chargerPolices);
  setUpAll(() => SessionCaissePoste.desactiveEnEssai = true);

  test('SOURCE : tout fichier qui archive une ligne de tableau archive aussi la sélection (ou est dans les exceptions motivées)', () {
    final manques = <String>[];
    final unitaire = RegExp(r"libelle: '(Archiver|Archiver [^']*)'");
    final tableau = RegExp(r'(?<!Mini)TableauSigh\(');
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final chemin = f.path.replaceAll('\\', '/').replaceFirst('lib/', '');
      if (!chemin.startsWith('modules/') && !chemin.startsWith('kit/')) continue;
      final s = f.readAsStringSync();
      if (!unitaire.hasMatch(s) || !(tableau.hasMatch(s) || s.contains('CrudSigh('))) continue;
      final lot = s.contains('ArchivageLot(') || s.contains('actionsGroupe:');
      if (!lot && !exceptionsSource.containsKey(chemin)) manques.add(chemin);
    }
    expect(manques, isEmpty, reason: 'ces fichiers offrent « Archiver » sur une ligne mais pas sur la sélection (ajouter `archivage: ArchivageLot(...)` au tableau, ou une exception motivée) :\n${manques.join('\n')}');
  });

  test('les exceptions de source existent encore (une exception périmée est retirée)', () {
    for (final e in exceptionsSource.keys) {
      expect(File('lib/$e').existsSync(), isTrue, reason: '$e n’existe plus : retirer l’exception');
    }
  });

  testWidgets('EXÉCUTION : chaque écran porté, sous l’administrateur — la sélection offre « Archiver » ; l’onglet des archives offre « Supprimer définitivement »', (t) async {
    final donnees = DonneesNavigation.depuisDossier();
    final magasin = avecEtatMaquette(Magasin.depuisDossier(Magasin.collectionsDuJeu));
    ControleurPoste controleur() => ControleurPoste(
        activation: ActivationMere(stockage: StockageMemoire(), service: FauxService(), relaisPour: (_, __) => throw StateError('hors sujet')),
        config: const ConfigPoste(mode: ModePoste.fileul, role: 'admin', nomPoste: 'Test'));
    final ids = ecransPortes(controleur: controleur(), client: ClientMere(base: Uri.parse('http://x'), secretAdmin: 's')).keys.where((id) => !RegExp(r'^(mere|rls|ins|auth)-').hasMatch(id) && (solo.isEmpty || id == solo)).toList()..sort();

    final fautes = <String>[];
    var tableauxVus = 0, avecArchivage = 0, archivesVues = 0;
    bool estArchiver(Widget w) => (w is BoutonIcone && w.libelle.startsWith('Archiver')) || (w is BoutonSigh && w.libelle.startsWith('Archiver'));

    Future<void> inspecter(String id, {required bool onglet}) async {
      final finder = find.byType(TableauSigh);
      for (final e in finder.evaluate().toList()) {
        if (!e.mounted) continue;
        final w = e.widget as TableauSigh;
        final cle = '$id|${w.nomExport}';
        final casesDuTableau = find.descendant(of: find.byWidget(w), matching: etiquette('Tout sélectionner'));
        final aDesCases = casesDuTableau.evaluate().isNotEmpty;
        tableauxVus++;
        if (w.lignes.isEmpty || w.actionsLigne == null) continue;
        List<Widget> commandesLigne;
        try {
          commandesLigne = w.actionsLigne!(e, w.lignes.first);
        } catch (_) {
          continue;
        }
        List<Widget> groupe() => w.actionsGroupe?.call(e, [w.lignes.first], () {}) ?? const [];
        final archivable = commandesLigne.any(estArchiver);
        final restaurable = commandesLigne.any((x) => x is BoutonIcone && x.libelle == 'Restaurer');
        final supprimable = commandesLigne.any((x) => x is BoutonIcone && x.libelle == 'Suppression définitive');
        if (archivable && aDesCases && !exceptionsExecution.containsKey(cle)) {
          final lot = (w.archivage?.droit ?? false) || groupe().any(estArchiver);
          if (!lot) {
            fautes.add('$cle : une ligne offre « Archiver » mais la sélection ne l’offre pas');
          } else if (w.archivage != null) {
            // Le câblage réel : cocher une ligne fait paraître la commande rouge.
            avecArchivage++;
            final premiere = find.descendant(of: find.byWidget(w), matching: etiquette('Sélectionner la ligne')).first;
            await t.ensureVisible(premiere);
            await t.tap(premiere);
            await t.pump();
            if (find.descendant(of: find.byWidget(w), matching: find.byKey(const Key('kit:tableau-archiver-selection'))).evaluate().isEmpty) {
              final barre = find.descendant(of: find.byWidget(w), matching: find.byKey(const Key('kit:tableau-selection'))).evaluate().length;
              final glob = find.byKey(const Key('kit:tableau-selection')).evaluate().length;
              final nbCases = find.descendant(of: find.byWidget(w), matching: etiquette('Sélectionner la ligne')).evaluate().length;
              fautes.add('$cle : cocher une ligne ne fait pas paraître « Archiver » (barre de sélection : $barre, globalement $glob, cases $nbCases, tableau monté ${e.mounted})');
            }
            final vider = find.descendant(of: find.byWidget(w), matching: find.text('Tout désélectionner'));
            if (vider.evaluate().isNotEmpty) {
              await t.tap(vider.first, warnIfMissed: false);
              await t.pump();
            }
          }
        }
        if (onglet && restaurable) {
          archivesVues++;
          if (supprimable && !exceptionsExecution.containsKey(cle)) {
            if (!aDesCases) fautes.add('$cle : archives avec « Suppression définitive » de ligne mais sans cases');
            if (!groupe().any((x) => x is BoutonSigh && x.libelle == 'Supprimer définitivement')) {
              fautes.add('$cle : archives avec « Suppression définitive » de ligne mais sans « Supprimer définitivement » sur la sélection');
            }
          }
          if (!supprimable && !exceptionsExecution.containsKey(cle)) {
            fautes.add('$cle : onglet des archives sans suppression définitive unitaire (ni en masse) pour l’administrateur');
          }
        }
      }
    }

    t.view.physicalSize = const Size(1600, 1200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    var ouverts = 0;
    for (final id in ids) {
      await t.pumpWidget(SighPoste(
          key: UniqueKey(),
          donnees: donnees,
          controleur: controleur(),
          client: ClientMere(base: Uri.parse('http://x'), secretAdmin: 's'),
          ecranInitial: id,
          horloge: () => DateTime(2026, 12, 3, 10),
          magasin: magasin));
      for (var i = 0; i < 8; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      if (t.takeException() != null) continue;
      ouverts++;
      await inspecter(id, onglet: false);
      final onglet = find.byWidgetPredicate((x) => x.key is ValueKey<String> && (x.key as ValueKey<String>).value.startsWith('kit:onglet:archiv'));
      if (onglet.evaluate().isNotEmpty) {
        await t.tap(onglet.first, warnIfMissed: false);
        for (var i = 0; i < 8; i++) {
          await t.pump(const Duration(milliseconds: 100));
        }
        if (t.takeException() == null) await inspecter(id, onglet: true);
      }
      t.takeException();
    }
    if (solo.isNotEmpty) {
      expect(fautes, isEmpty, reason: fautes.join(String.fromCharCode(10)));
      return;
    }
    expect(ouverts, greaterThan(100), reason: 'le parcours doit couvrir l’essentiel des écrans');
    expect(avecArchivage, greaterThan(5), reason: 'le parcours doit rencontrer des tableaux câblés par ArchivageLot (écrans ouverts : $ouverts, tableaux : $tableauxVus)');
    expect(fautes, isEmpty, reason: fautes.join(String.fromCharCode(10)));
    // Le jeu livré porte peu de fiches archivées : les onglets d'archives vides sont couverts par la garde de SOURCE et par suppression_definitive_lot_test.dart.
    expect(archivesVues, greaterThanOrEqualTo(1), reason: 'le parcours doit rencontrer au moins un onglet d’archives garni');
  }, timeout: const Timeout(Duration(minutes: 25)));
}
