// ESSAI DE PARCOURS (b) : CONFIGURATION DES PARAMÈTRES FISCAUX, COMPTABLES ET OBLIGATIONS (Direction, 25/11/2026). Les VRAIS écrans « Paramètres fiscaux (IFU / RCCM) »
// et « Paramètres comptables & obligations » de la coque du poste mère : saisie, validation, version datée ; l'assistant « Configurations à faire » (sa vraie modale) qui
// passe de « À valider » à « Validée » DE LUI-MÊME, et la ligne « Configuration fiscale (MECeF) » cochée par « Rien à changer ». Puis la DIFFUSION : l'identité légale
// validée, journalisée à la VRAIE mère, descend à un poste fileul RÉEL relié au VRAI relais Laravel ; le relais n'en garde que du chiffré (aucun IFU en clair dans sa base
// ni dans son journal). La diffusion est ignorée, avec sa raison, sans PHP ou `apps/web/vendor`.
@Timeout(Duration(minutes: 5))
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show cfbValiderIdentite;
import 'package:sigh_poste/core/etat_installation.dart';
import 'package:sigh_poste/core/parametres_poste.dart';
import 'package:sigh_poste/core/service_installation.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/auth/ins_modale.dart';
import 'package:sigh_poste/sync/moteur_fileul.dart';
import 'package:sigh_sync/sigh_sync.dart' show ConfigMere, Mere;

import '../aide_polices.dart';
import '../m14_aide.dart';
import 'outils_parcours.dart';

const _admin = 'secret-admin-parcours-fiscal-25-11';
const _secretMere = 'secret-mere-parcours-fiscal-0123456789ab';

/// Un IFU FICTIF (13 chiffres, non attribué) : il sert à chercher du clair là où il ne doit pas être.
const _ifu = '3209900000017';

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  Finder valider(String quoi) => find.byKey(Key('cfb:valider:$quoi'));

  testWidgets('saisie de l’IFU, validation de l’identité, nouvelle version datée ; validation des obligations ; l’assistant passe de « À valider » à « Validée » de lui-même ; MECeF « Rien à changer »', (t) async {
    final m = magasinM14();
    final s = ServiceInstallation.de(m);
    // Un poste MÈRE dont l'assistant est en cours, la mère activée (étape 1 faite) : les configurations se détectent.
    await t.runAsync(() => s.attacher(StockageMemoire(),
        ParametresPoste(uuidPoste: 'u-parcours', installation: EtatInstallation(creeLe: DateTime(2026, 10, 1), creePar: 'admin', etapes: const {'mere': 'faite'}))));
    expect(s.enCours, isTrue);
    expect(s.lignesConfiguration()['cfg-fiscalite']!.ecrit, isFalse);
    expect(s.lignesConfiguration()['cfg-comptabilite']!.ecrit, isFalse);

    // 1. « Paramètres fiscaux (IFU / RCCM) » : saisie de l'IFU puis « Enregistrer » (version non validée : corrigée en place), puis « Valider l'identité légale ».
    await ouvrirM14(t, m, 'cfg-fiscalite');
    ToastsSigh.viderPourTests();
    if (find.byKey(const Key('ins:modale-fermer')).evaluate().isNotEmpty) await toucherM14(t, find.byKey(const Key('ins:modale-fermer')));
    expect(find.byKey(const Key('cfb:etat:identite:a_valider')), findsOneWidget);
    await saisir(t, 'ifu', _ifu);
    await toucherM14(t, find.byKey(const Key('cfb:fiscalite:enregistrer')));
    await t.pump(const Duration(seconds: 1));
    expect(m.collection('identiteLegale').actives.single['ifu'], _ifu, reason: 'la saisie est enregistrée sur la version non validée');
    expect(s.lignesConfiguration()['cfg-fiscalite']!.ecrit, isFalse, reason: 'écrite mais non validée : la ligne n’est pas faite');
    await t.pump(const Duration(seconds: 10));
    await toucherM14(t, valider('identite'));
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Valider').last);
    expect(m.collection('identiteLegale').actives.single['valideLe'], isNotNull);
    expect(find.byKey(const Key('cfb:etat:identite:valide')), findsOneWidget);
    expect(s.lignesConfiguration()['cfg-fiscalite']!.ecrit, isTrue);
    // Une modification APRÈS validation : modale de portée (date d'effet, motif), nouvelle version, la v1 validée est conservée.
    await t.pump(const Duration(seconds: 10));
    await saisir(t, 'rccm', 'RB/PKO/2026-B-00099');
    await toucherM14(t, find.byKey(const Key('cfb:fiscalite:enregistrer')));
    expect(find.text('Portée de la modification'), findsOneWidget);
    await toucherM14(t, find.byKey(const Key('cfb:portee:appliquer')));
    expect(find.text('Date d’effet et motif sont obligatoires.'), findsOneWidget, reason: 'refus nommé : sans motif, rien n’est écrit');
    await t.pump(const Duration(seconds: 10));
    await saisir(t, 'motif', 'Nouveau RCCM (essai de parcours)');
    await toucherM14(t, find.byKey(const Key('cfb:portee:appliquer')));
    final versions = m.collection('identiteLegale').actives.toList()..sort((a, b) => (a['version'] as int).compareTo(b['version'] as int));
    expect(versions, hasLength(2));
    expect(versions.first['valideLe'], isNotNull, reason: 'la version validée reste telle quelle');
    expect(versions.last['rccm'], 'RB/PKO/2026-B-00099');
    expect(versions.last['debut'], isNotNull, reason: 'la nouvelle version est datée');
    expect(s.lignesConfiguration()['cfg-fiscalite']!.ecrit, isFalse, reason: 'une version non validée remet la ligne « à valider »');
    // La nouvelle version est revalidée (la règle du domaine que l'écran applique ; le geste de l'écran est éprouvé ci-dessus pour la v1).
    final rv = cfbValiderIdentite(m.collection('identiteLegale').toutes, role: 'admin', acteur: 'Direction (essai)', maintenant: DateTime(2026, 10, 30, 11), aujourdhui: DateTime(2026, 10, 30));
    expect(rv.ok, isTrue, reason: '${rv.refus?.code}');
    for (final id in rv.ids) {
      m.collection('identiteLegale').mettreAJour(id, rv.patch);
    }
    expect(s.lignesConfiguration()['cfg-fiscalite']!.ecrit, isTrue);

    // 2. « Paramètres comptables & obligations » : « Valider les obligations ».
    await t.pump(const Duration(seconds: 10));
    await ouvrirM14(t, m, 'cfg-comptabilite');
    if (find.byKey(const Key('ins:modale-fermer')).evaluate().isNotEmpty) await toucherM14(t, find.byKey(const Key('ins:modale-fermer')));
    expect(s.lignesConfiguration()['cfg-comptabilite']!.ecrit, isFalse);
    final obl = m.collection('obligationsFiscales');
    await toucherM14(t, valider('obligations'));
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Valider').last);
    expect(obl.actives.where((f) => f['valideLe'] == null), isEmpty, reason: 'toutes les obligations et les paramètres ORTB sont validés');
    expect(find.byKey(const Key('cfb:etat:obligations:valide')), findsOneWidget);
    expect(s.lignesConfiguration()['cfg-comptabilite']!.ecrit, isTrue);

    // 3. La modale « Configurations à faire » (poste mère activé : la console compte ses appareils) : « Validée » pour les deux, MECeF par « Rien à changer ».
    await t.pump(const Duration(seconds: 10));
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
                builder: (c) => TextButton(
                    onPressed: () => ouvrirModaleInstallation(c, magasin: m, aller: (_) {}, estMere: true, ouvert: (_) => true), child: const Text('ouvrir'))))));
    s.compterAppareils = () async => 0;
    await t.tap(find.text('ouvrir'));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const Key('ins:a-valider-cfg-comptabilite')), findsNothing);
    expect(find.byKey(const Key('ins:a-valider-cfg-fiscalite')), findsNothing);
    expect(find.text('Validée'), findsNWidgets(2), reason: 'fiscalité et comptabilité : « Validée »');
    // « Configuration fiscale (MECeF) » : « Rien à changer » la coche.
    expect(find.byKey(const Key('ins:verifier-mecef-config')), findsOneWidget);
    await t.tap(find.byKey(const Key('ins:verifier-mecef-config')));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('ins:verifier-mecef-config')), findsNothing);
    expect(s.lignesConfiguration()['mecef-config']!.verifie, isTrue);
    await t.tap(find.byKey(const Key('ins:modale-fermer')));
    await t.pump(const Duration(seconds: 3));
  });

  // DÉFAUT RÉVÉLÉ PAR CET ESSAI (signalé, non corrigé ici : `ins_modale.dart` et `service_installation.dart` sont en cours chez `tr-t69`) : quand le service ne sait pas compter
  // les appareils (`compterAppareils` nul : mère « reportée » faute de relais), `detecter()` appelle `notifyListeners()` SYNCHRONEMENT depuis `initState` de la modale ;
  // le `ListenableBuilder` parent est marqué pendant la construction (assertion « !_dirty ») et le corps de la modale ne se construit pas. Détail et correctif proposé :
  // `docs/modifications/essais-parcours-25-11.md`. Retirer `skip` une fois le correctif livré.
  testWidgets('la modale « Configurations à faire » s’ouvre sans erreur quand la mère ne sait pas compter ses appareils (mère reportée)', (t) async {
    final m = magasinM14();
    final s = ServiceInstallation.de(m);
    await t.runAsync(() => s.attacher(StockageMemoire(),
        ParametresPoste(uuidPoste: 'u-reportee', installation: EtatInstallation(creeLe: DateTime(2026, 10, 1), creePar: 'admin', etapes: const {'mere': 'reportee'}))));
    s.compterAppareils = null;
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
                builder: (c) => TextButton(
                    onPressed: () => ouvrirModaleInstallation(c, magasin: m, aller: (_) {}, estMere: true, ouvert: (_) => true), child: const Text('ouvrir'))))));
    await t.tap(find.text('ouvrir'));
    await t.pump(const Duration(milliseconds: 500));
    expect(t.takeException(), isNull);
    expect(find.byKey(const Key('ins:progression')), findsOneWidget, reason: 'le corps de la modale est construit');
    await t.tap(find.byKey(const Key('ins:modale-fermer')));
    await t.pump(const Duration(seconds: 3));
  }, skip: true);

  group('relais réel', skip: RelaisPhp.indisponible(), () {
    test('DIFFUSION : l’identité légale VALIDÉE (journalisée à la mère) descend au poste fileul relié au relais ; le relais ne garde que du chiffré (aucun IFU en clair)', () async {
      HttpOverrides.global = null;
      final relais = await RelaisPhp.lancer(secretMere: _secretMere);
      addTearDown(relais.arreter);
      final d = Directory.systemTemp.createTempSync('parcours-fiscal-');
      addTearDown(() {
        try {
          d.deleteSync(recursive: true);
        } catch (_) {}
      });
      final mere = await Mere.creer(ConfigMere(
          port: 0, dbChemin: '${d.path}${Platform.pathSeparator}mere.db', admin: _admin, relais: relais.url, secretRelais: _secretMere, dossierSauvegardes: '${d.path}${Platform.pathSeparator}s'));
      await mere.demarrer();
      addTearDown(mere.arreter);
      // L'identité légale telle que l'écran la valide (règle du domaine), versionnée et datée.
      final brouillon = {'id': 'IDL-PARC', 'version': 1, 'statut': 'actif', 'debut': '2026-01-01', 'nom': 'Clinique (essai)', 'ifu': _ifu, 'rccm': 'RB/PKO/2026-B-00099'};
      final v = cfbValiderIdentite([brouillon], role: 'admin', acteur: 'Direction (essai)', maintenant: DateTime(2026, 11, 25, 9), aujourdhui: DateTime(2026, 11, 25));
      expect(v.ok, isTrue, reason: '${v.refus?.code}');
      await mere.journaliser({'id': 'op-idl-parc', 'collection': 'identiteLegale', 'fiche': 'IDL-PARC', 'type': 'creer', 'hlc': 1}, {...brouillon, ...v.patch}, 'mere');
      // Un poste fileul HORS DU BÂTIMENT (relais seul) : la diffusion ne peut passer que par le relais.
      final code = await appelerHttp('POST', 'http://127.0.0.1:${mere.portEcoute}/admin/code', entetes: {'x-admin': _admin}, corps: {'etiquette': 'Comptabilité à distance', 'role': 'fileul'});
      final cr = await appelerHttp('POST', 'http://127.0.0.1:${mere.portEcoute}/admin/code-relais', entetes: {'x-admin': _admin}, corps: {'ref': code['ref']});
      final f = MoteurFileul.creer(dbChemin: ':memory:', mere: 'http://127.0.0.1:9', nom: 'Comptabilité à distance');
      expect(await f.rattacherParRelais(relais.url, '${code['code']}', '${cr['cle']}'), isTrue);
      await attendreEtat(() async => (await f.liste('identiteLegale')).any((p) => p.id == 'IDL-PARC'), 'l’identité validée descend par le relais', secondes: 120, tour: () async {
        try {
          await f.echangerMaintenant(tirer: true);
        } catch (_) {}
      });
      final recue = (await f.liste('identiteLegale')).firstWhere((p) => p.id == 'IDL-PARC').data;
      expect(recue['ifu'], _ifu);
      expect(recue['valideLe'], isNotNull, reason: 'la validation voyage avec la fiche');
      expect(recue['version'], 1);
      // Le relais est OPAQUE : ni sa base ni son journal ne portent l'IFU en clair.
      final tables = relais.lireBase("SELECT name FROM sqlite_master WHERE type='table'").trim().split('\n');
      final contenu = StringBuffer();
      for (final tb in tables) {
        contenu.write(relais.lireBase('SELECT * FROM "${tb.trim()}"'));
      }
      expect(contenu.length, greaterThan(0));
      sansSecretEnClair('$contenu', [_ifu, 'RB/PKO/2026-B-00099', _secretMere], 'base du relais');
      sansSecretEnClair('${relais.journal}', [_ifu, _secretMere], 'journal du relais');
    });
  });
}
