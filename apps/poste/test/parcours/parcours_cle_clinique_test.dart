// ESSAI DE PARCOURS (f) : ÉCRAN « CLÉ DE LA CLINIQUE » (Direction, 25/11/2026). L'écran `mere-cle-clinique` sur la VRAIE source de la VRAIE mère (`packages/sync_dart`) :
// l'empreinte LISIBLE de la clé (8 premiers caractères du SHA-256, jamais la clé), l'attestation de la copie papier, puis « Restaurer la clé de la clinique » sur un poste neuf
// (empreinte exigée, refus nommés) et la vérification de l'empreinte à la demande d'accès d'un poste (`CLINIQUE_NON_RECONNUE`).
// DÉFAUT TROUVÉ ET CORRIGÉ par cet essai : sur la vraie mère, l'empreinte restait « non disponible » (« Le service de la mère ne publie pas l'empreinte de sa clé ») ; la mère la
// publie désormais (`GET /admin/cle/empreinte`). Sans relais ni PHP : la clé et la demande d'accès se jouent en réseau local.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http_;
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/theme.dart';
import 'package:sigh_poste/donnees/cle_clinique_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/persistance.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/mere/client_mere.dart';
import 'package:sigh_poste/modules/mere/mrb_cle.dart';
import 'package:sigh_poste/modules/mere/mrb_source.dart';
import 'package:sigh_poste/shell/contexte_ecran.dart';
import 'package:sigh_sync/sigh_sync.dart' show ConfigMere, Mere, ClientDemandeAcces, RefusDemandeAcces, accesEmpreinteLisible;

import 'outils_parcours.dart';

const _admin = 'secret-admin-parcours-cle-25-11';
final _cle = List<int>.generate(32, (i) => (i * 13 + 5) % 256);
final _hex = _cle.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

Future<void> _attendre(WidgetTester t, {int tours = 30}) async {
  for (var i = 0; i < tours; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await t.pump(const Duration(milliseconds: 100));
  }
}

String _kpi(WidgetTester t, String libelle) => t.widget<KpiSigh>(find.byWidgetPredicate((w) => w is KpiSigh && w.libelle == libelle)).valeur;

void main() {
  late Mere mere;
  late Directory dossier;
  setUp(() async {
    HttpOverrides.global = null;
    dossier = Directory.systemTemp.createTempSync('parcours-cle-');
  });
  tearDown(() {
    try {
      dossier.deleteSync(recursive: true);
    } catch (_) {}
  });

  Future<Mere> lancerMere() async {
    final m = await Mere.creer(ConfigMere(
        port: 0, dbChemin: '${dossier.path}${Platform.pathSeparator}mere.db', admin: _admin, cleBase64: base64.encode(_cle), dossierSauvegardes: '${dossier.path}${Platform.pathSeparator}s'));
    await m.demarrer();
    return m;
  }

  testWidgets('l’écran montre l’EMPREINTE LISIBLE de la clé que la mère tient (jamais la clé), et l’attestation de la copie papier', (t) async {
    await t.runAsync(() async => mere = await lancerMere());
    addTearDown(() => t.runAsync(mere.arreter));
    final h = http_.Client();
    mrbSourceInjectee = MrbSourceClient(ClientMere(base: Uri.parse('http://127.0.0.1:${mere.portEcoute}'), secretAdmin: _admin, delaiReponse: const Duration(seconds: 8), client: h));
    mrbIntervalle = const Duration(hours: 1);
    addTearDown(() => mrbSourceInjectee = null);
    t.view.physicalSize = const Size(1600, 2000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    await t.pumpWidget(MaterialApp(
        theme: ThemeSigh.clair(),
        home: Scaffold(
            body: SingleChildScrollView(
                child: ContexteEcran(
                    ecranId: 'mere-cle-clinique',
                    role: 'admin',
                    droit: const Droit(voir: true, editer: true, annuler: true),
                    magasin: Magasin(const {}, 'POSTE'),
                    aller: (_) {},
                    child: const EcranCleClinique())))));
    for (var i = 0; i < 60 && _kpi(t, 'Empreinte (SHA-256, 8 premiers)') == 'non disponible'; i++) {
      await _attendre(t, tours: 1);
    }
    expect(_kpi(t, 'Empreinte (SHA-256, 8 premiers)'), cleEmpreinteAffichee(_cle), reason: 'l’empreinte lisible, à comparer au scellé');
    final tout = [for (final w in t.widgetList<Text>(find.byType(Text))) w.data ?? '', for (final w in t.widgetList<SelectableText>(find.byType(SelectableText))) w.data ?? ''].join('\n');
    sansSecretEnClair(tout, [_hex, base64.encode(_cle), cleEmpreinte(_cle)], 'écran « Clé de clinique »');
    expect(find.text('Attestation de la copie papier'), findsOneWidget, reason: 'la copie papier sous scellé s’atteste ici');
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 20));
    h.close();
  });

  test('« Restaurer la clé de la clinique » sur un poste neuf : l’empreinte lue à l’écran de la mère est EXIGÉE ; mauvaise empreinte, autre clé et geste réservé sont refusés nommément ; la clé n’est jamais journalisée', () async {
    mere = await lancerMere();
    addTearDown(mere.arreter);
    final source = MrbSourceClient(ClientMere(base: Uri.parse('http://127.0.0.1:${mere.portEcoute}'), secretAdmin: _admin));
    final empreinteMere = (await source.empreinteCle())!;
    expect(empreinteMere, cleEmpreinte(_cle), reason: 'la mère publie l’empreinte complète de SA clé');
    final scelle = mrbEmpreinteCourte(empreinteMere)!; // ce qui est noté sur le scellé

    final posteNeuf = Directory('${dossier.path}${Platform.pathSeparator}poste-neuf')..createSync();
    final m = Magasin();
    ServiceCleClinique service({bool droit = true}) => ServiceCleClinique(magasin: m, dossierDonnees: posteNeuf.path, peut: (g) => droit && g == gesteSystemeAdministrer);
    Matcher refus(String code) => throwsA(isA<ErreurExport>().having((e) => e.code, 'code', code));
    await expectLater(service(droit: false).restaurer(texte: _hex, empreinteAttendue: scelle), refus('GESTE_RESERVE'));
    await expectLater(service().restaurer(texte: _hex, empreinteAttendue: 'DEADBEEF'), refus('EMPREINTE_DIFFERENTE'));
    expect(File('${posteNeuf.path}${Platform.pathSeparator}pair.json').existsSync(), isFalse, reason: 'rien n’est écrit avant l’acceptation');
    expect(await service().restaurer(texte: _hex, empreinteAttendue: scelle), scelle);
    expect(await service().empreinteCourante(), scelle, reason: 'le poste tient désormais la même clé que la mère');
    // Une AUTRE clé ne remplace pas la clé en service sans confirmation explicite.
    final autre = List<int>.generate(32, (i) => (i * 7 + 1) % 256);
    final autreHex = autre.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    await expectLater(service().restaurer(texte: autreHex, empreinteAttendue: cleEmpreinteAffichee(autre)), refus('CLE_EN_SERVICE_DIFFERENTE'));
    final journal = jsonEncode(m.collection('audit').toutes);
    expect(journal, contains(scelle));
    sansSecretEnClair(journal, [_hex, base64.encode(_cle), autreHex], 'journal du poste');
  });

  test('DEMANDE D’ACCÈS d’un poste : l’empreinte publique de la clinique se vérifie ; une empreinte différente est refusée nommément (CLINIQUE_NON_RECONNUE, motif, geste) ; une mère éteinte est CLINIQUE_INJOIGNABLE', () async {
    mere = await lancerMere();
    final adresse = 'http://127.0.0.1:${mere.portEcoute}';
    final client = ClientDemandeAcces(delai: const Duration(seconds: 5));
    final k = await client.cle(adresse);
    final lisible = accesEmpreinteLisible(k.kid);
    expect((await client.cle(adresse, empreinteAttendue: lisible)).kid, k.kid, reason: 'l’empreinte notée à l’installation est reconnue');
    try {
      await client.cle(adresse, empreinteAttendue: '0000-0000-0000-0000');
      fail('une autre clinique doit être refusée');
    } on RefusDemandeAcces catch (e) {
      expect(e.refus.code, 'CLINIQUE_NON_RECONNUE');
      expect(e.refus.motif, isNotEmpty);
      expect(e.refus.geste, isNotEmpty);
    }
    await mere.arreter();
    await expectLater(client.cle(adresse, empreinteAttendue: lisible), throwsA(isA<RefusDemandeAcces>().having((e) => e.refus.code, 'code', 'CLINIQUE_INJOIGNABLE')));
  });
}
