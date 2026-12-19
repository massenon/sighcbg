import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/parcours_caisse.dart' show encaisserFacture;
import 'package:sigh_poste/donnees/session_caisse_poste.dart';
import 'package:sigh_poste/donnees/tarifs_poste.dart';
import 'package:sigh_poste/impression/apercu.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/modules/cfg/cfb_livraison.dart';
import 'package:sigh_poste/modules/m5/dem_commun.dart';
import 'package:sigh_poste/modules/m5/res_comparatif.dart';
import 'package:sigh_poste/modules/m5/res_resultats.dart';
import 'package:sigh_poste/shell/contexte_ecran.dart';

import '../tool/preparer_jeu_livraison.dart' show fichiersLivraisonSansJeu;
import 'aide_nettoyage.dart';
import 'aide_polices.dart';

/// LE PARCOURS DU LABORATOIRE SUR UN POSTE NEUF (Direction, 06/12/2026) : le magasin est celui d'un poste INSTALLÉ (`LivraisonJeu.collectionsLivrees()` puis épuration),
/// sans patient ni personnel. On y saisit les agents en RH et un patient, puis : demande (catalogue « Analyse demandée » pré-rempli, prescripteur = le médecin créé en RH) →
/// prélèvement → transmission → saisie → validation technique → validation biologique → résultat au prescripteur → comparaison de DEUX résultats → pièce officielle en PDF.
final donnees = DonneesNavigation.depuisDossier();

const medecin = 'ESSAI Médecin';
const biologiste = 'ESSAI Biologiste';
const technicien = 'ESSAI Technicien';
const infirmier = 'ESSAI Infirmier';
const comptable = 'ESSAI Comptable';

var horloge = DateTime(2026, 12, 4, 9, 30);

Future<void> ouvrir(WidgetTester t, Magasin m, String ecran, {String role = 'admin'}) async {
  t.view.physicalSize = const Size(1600, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(
      key: UniqueKey(), donnees: donnees, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: ecran, magasin: m, horloge: () => horloge));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// L'écran du laboratoire monté pour un agent NOMMÉ (le biologiste saisi en RH) : la coque ne porte pas encore la fonction de l'agent (voir `ProfilLabo`).
Future<void> monter(WidgetTester t, Magasin m, Widget ecran, {required String utilisateur}) async {
  t.view.physicalSize = const Size(2600, 1800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  m.utilisateur = utilisateur;
  await t.pumpWidget(MaterialApp(
      key: UniqueKey(),
      home: Scaffold(
          body: ContexteEcran(
              ecranId: 'm5-resultats',
              role: 'laborantin',
              droit: const Droit(voir: true, editer: true, annuler: true),
              magasin: m,
              aller: (_) {},
              utilisateur: utilisateur,
              horloge: () => horloge,
              child: SingleChildScrollView(child: ecran)))));
  for (var i = 0; i < 3; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> toucher(WidgetTester t, Finder f) async {
  await t.ensureVisible(f.first);
  await t.pump();
  await t.tap(f.first);
  await t.pump(const Duration(milliseconds: 300));
}

Finder champ(String nom) => find.byKey(Key('kit:champ:$nom'));

/// Ouvre la liste [nom] et choisit l'entrée dont le libellé CONTIENT [fragment].
Future<void> choisir(WidgetTester t, String nom, String fragment) async {
  await toucher(t, find.descendant(of: champ(nom), matching: find.byType(InkWell)));
  if (find.textContaining(fragment).evaluate().isEmpty) {
    await t.enterText(find.byType(TextField).last, fragment);
    await t.pump(const Duration(milliseconds: 200));
  }
  await toucher(t, find.textContaining(fragment).last);
  await t.pump(const Duration(milliseconds: 400));
}

void main() {
  setUpAll(chargerPolices);

  late Directory sortie;
  setUpAll(() {
    sortie = Directory.systemTemp.createTempSync('sigh-labo-livraison-');
    fichiersLivraisonSansJeu('assets/donnees/jeu').forEach((nom, contenu) => File('${sortie.path}/$nom').writeAsStringSync(contenu));
  });
  setUpAll(() => SessionCaissePoste.desactiveEnEssai = true);
  tearDownAll(() => SessionCaissePoste.desactiveEnEssai = false);
  tearDownAll(() => supprimerTemp(sortie));
  setUp(() {
    LivraisonJeu.sansJeu = true;
    horloge = DateTime(2026, 12, 4, 9, 30);
  });
  tearDown(() {
    LivraisonJeu.sansJeu = false;
    ToastsSigh.viderPourTests();
  });

  Magasin posteEnService() {
    final m = Magasin.depuisDossier(LivraisonJeu.collectionsLivrees(), sortie.path);
    LivraisonJeu.epurerMagasin(m);
    void agent(String matricule, String nomComplet, String fonction, String poste) => m.collection('personnel').inserer({
          'matricule': matricule,
          'nom': nomComplet.split(' ').first,
          'prenom': nomComplet.split(' ').skip(1).join(' '),
          'nomComplet': nomComplet,
          'fonction': fonction,
          'poste': poste,
          'service': 'Soins',
          'dateEmbauche': '2026-12-01',
          'statut': 'actif',
        }, prefixe: 'PER');
    agent('E-001', medecin, 'medecin', 'Médecin généraliste');
    agent('E-002', biologiste, 'biologiste', 'Biologiste médical');
    agent('E-003', technicien, 'tsl', 'Technicien de laboratoire');
    agent('E-004', infirmier, 'infirmier', 'Infirmier');
    agent('E-005', comptable, 'comptable', 'Comptable');
    m.collection('patients').inserer({'code': 'ESSAI/1/26', 'nom': 'PATIENTE', 'prenom': 'Essai', 'sexe': 'F', 'dateNaissance': '1990-05-12', 'statut': 'actif'}, prefixe: 'PAT');
    return m;
  }

  /// Les variables PRINCIPALES d'un examen, dans l'ordre de la saisie.
  List<Fiche> principales(Magasin m, String code) => [
        for (final x in variablesExamen(code, m.collection('variablesLabo').actives))
          if (x['actif'] != false && x['accompagnement'] != true && x['parent'] == null) x
      ]..sort((a, b) => ((a['ordre'] ?? 0) as num).compareTo((b['ordre'] ?? 0) as num));

  test('les listes du laboratoire d\'un poste neuf : validateurs = technicien, biologiste et médecins du personnel ; préleveurs ; prescripteurs', () {
    final m = posteEnService();
    expect([for (final o in validateursLabo(m)) o.valeur], unorderedEquals([medecin, biologiste, technicien]));
    expect([for (final o in preleveurs(m)) o.valeur], unorderedEquals([biologiste, technicien, infirmier]));
    expect([for (final p in praticiensPrescripteurs(m)) p.nom], [infirmier, medecin]);
    expect([for (final o in laborantins(m)) o.valeur], unorderedEquals([biologiste, technicien]));
  });

  testWidgets('parcours complet : deux demandes du médecin saisi en RH → prélèvement → saisie → validations → comparaison des deux résultats → PDF officiel', (t) async {
    final m = posteEnService();
    final examens = m.collection('examensLabo').actives;
    // Une analyse du catalogue LIVRÉ, tarifée, dont l'examen porte des variables numériques bornées (ce que le jeu porte : rien n'est inventé).
    String? codeDe(Fiche a) => codeExamenSaisie({'analyseCode': a['code'], 'analyse': a['designation']}, examens);
    final analyse = TarifsPoste.analyses(m, aujourdhui: horloge).firstWhere((a) {
      if (a['prix'] is! num || (a['prix'] as num) <= 0) return false;
      final code = codeDe(a);
      if (code == null) return false;
      final p = principales(m, code);
      return p.isNotEmpty && p.every((v) => v['min'] is num && v['max'] is num);
    });
    final code = codeDe(analyse)!;
    final vars = principales(m, code);
    final idBiologiste = '${m.collection('personnel').actives.firstWhere((e) => e['nomComplet'] == biologiste)['id']}';

    Future<Fiche> mesure(double part) async {
      // 1. LA DEMANDE : « Analyse demandée » est pré-remplie, le prescripteur est le médecin créé en RH.
      await ouvrir(t, m, 'm5-demandes');
      expect(find.byKey(const Key('labo:catalogue-vide')), findsNothing);
      final avant = {for (final d in m.collection('demandesAnalyses').toutes) d['id']};
      await toucher(t, find.widgetWithText(BoutonSigh, 'Nouveau'));
      await choisir(t, 'patientCode', 'ESSAI/1/26 — PATIENTE Essai');
      await choisir(t, 'analyseCode', '${analyse['code']} — ${analyse['designation']}');
      await choisir(t, 'prescripteur', '$medecin — Médecin généraliste');
      await toucher(t, find.widgetWithText(BoutonSigh, 'Créer'));
      expect(t.takeException(), isNull);
      final d = m.collection('demandesAnalyses').actives.firstWhere((x) => !avant.contains(x['id']));
      expect(d['prescripteur'], medecin);
      expect(d['prix'], analyse['prix'], reason: 'le prix du catalogue tarifaire');
      // LA PIÈCE (Direction, 06/12/2026) : la demande saisie à la main ouvre sa facture, la demande attend son règlement ; la caisse encaisse.
      final f = m.collection('factures').parId(d['factureId'])!;
      expect(((f['lignes'] as List).single as Map)['demandeId'], d['id']);
      expect(m.collection('demandesAnalyses').parId(d['id'])!['bloqueParPaiement'], isTrue);
      encaisserFacture(m, '${f['id']}', maintenant: horloge);
      expect(m.collection('demandesAnalyses').parId(d['id'])!['bloqueParPaiement'], isFalse);
      ToastsSigh.viderPourTests();

      // 2. LE PRÉLÈVEMENT par le biologiste saisi en RH, puis la transmission au laboratoire.
      await ouvrir(t, m, 'm5-prelevement');
      await toucher(t, find.byTooltip('Enregistrer le prélèvement'));
      await choisir(t, 'preleveur', biologiste);
      await toucher(t, find.widgetWithText(BoutonSigh, 'Prélèvement effectué'));
      expect(m.collection('demandesAnalyses').parId(d['id'])!['preleveur'], biologiste);
      ToastsSigh.viderPourTests();
      await toucher(t, find.text('À transmettre'));
      await toucher(t, find.byTooltip('Transmettre au laboratoire'));
      await toucher(t, find.widgetWithText(BoutonSigh, 'Transmettre'));
      expect(m.collection('demandesAnalyses').parId(d['id'])!['etatAnalyse'], 'en_cours');
      ToastsSigh.viderPourTests();

      // 3. LA SAISIE et la validation TECHNIQUE (le valideur est l'agent connecté, présent dans la liste des validateurs).
      await monter(t, m, EcranResultats(fonction: 'biologiste', agentId: idBiologiste), utilisateur: biologiste);
      await toucher(t, find.byKey(Key('res:saisir:${d['reference']}')));
      expect(find.text('Saisie du résultat — ${d['analyse']}'), findsOneWidget);
      for (final x in vars) {
        final v = (x['min'] as num) + ((x['max'] as num) - (x['min'] as num)) * part;
        await t.enterText(find.byKey(Key('res:champ:${x['code']}')), v.toStringAsFixed(2));
        await t.pump();
      }
      await toucher(t, find.byKey(const Key('res:valider-resultat')));
      var apres = m.collection('demandesAnalyses').parId(d['id'])!;
      expect(apres['etatAnalyse'], 'valide_technique', reason: 'premier verrou');
      expect(apres['valideTechniquePar'], biologiste);
      expect(peutVoirResultat(apres, const SessionLabo(fonction: 'medecin')).autorise, isFalse, reason: 'le prescripteur ne voit rien avant la validation biologique');
      ToastsSigh.viderPourTests();

      // 4. LA VALIDATION BIOLOGIQUE : le résultat devient visible du prescripteur, qui est notifié.
      await toucher(t, find.byKey(const Key('kit:onglet:relecture')));
      await toucher(t, find.byKey(Key('res:valider-bio:${d['reference']}')));
      await toucher(t, find.widgetWithText(BoutonSigh, 'Valider biologiquement'));
      apres = m.collection('demandesAnalyses').parId(d['id'])!;
      expect(apres['etatAnalyse'], 'valide');
      expect(apres['valideBiologiquePar'], biologiste);
      expect(peutVoirResultat(apres, const SessionLabo(fonction: 'medecin')).autorise, isTrue);
      final avis = m.collection('notifications').actives.where((n) => n['type'] == 'resultat_disponible' && n['demandeId'] == d['id']);
      expect(avis.single['destinataire'], medecin, reason: 'le résultat va au médecin prescripteur');
      ToastsSigh.viderPourTests();
      return apres;
    }

    final premiere = await mesure(0.25);
    horloge = DateTime(2026, 12, 6, 10, 15);
    final seconde = await mesure(0.75);
    expect(seconde['reference'], isNot(premiere['reference']));

    // 5. LA COMPARAISON des deux résultats du même examen pour la même patiente.
    await monter(t, m, EcranComparatifResultats(fonction: 'biologiste', agentId: idBiologiste), utilisateur: biologiste);
    await choisir(t, 'patient', 'PATIENTE');
    await choisir(t, 'examen', '${examens.firstWhere((e) => e['code'] == code)['designation']}');
    expect(t.takeException(), isNull);
    expect(find.byKey(const Key('res:comparatif')), findsOneWidget);
    final v0 = vars.first['code'];
    expect(find.byKey(Key('res:cmp:cell:$v0:b')), findsOneWidget, reason: 'la mesure comparée');
    expect(find.byKey(Key('res:cmp:cell:$v0:a0')), findsOneWidget, reason: 'son antériorité');

    // 6. LA PIÈCE OFFICIELLE : l'aperçu du résultat rendu, puis son PDF.
    final recus = <String, List<int>>{};
    final avant = ImpressionPoste.telecharger;
    ImpressionPoste.telecharger = (pdf, nom) async {
      recus[nom] = pdf;
      return 'Téléchargements/$nom.pdf';
    };
    addTearDown(() => ImpressionPoste.telecharger = avant);
    await monter(t, m, EcranResultats(fonction: 'biologiste', agentId: idBiologiste), utilisateur: biologiste);
    await toucher(t, find.byKey(const Key('kit:onglet:valides')));
    await toucher(t, find.byKey(Key('res:imprimer:${seconde['reference']}')));
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('Résultat d’analyse de laboratoire'), findsOneWidget);
    final pdf = find.widgetWithText(BoutonSigh, 'Enregistrer en PDF');
    expect(pdf, findsOneWidget);
    await t.runAsync(() async {
      await t.tap(pdf);
      await Future<void>.delayed(const Duration(milliseconds: 1500));
    });
    await t.pump(const Duration(milliseconds: 300));
    expect(recus.length, 1);
    expect(latin1.decode(recus.values.single.sublist(0, 5)), '%PDF-');
    await t.pump(const Duration(seconds: 10));
  });
}
