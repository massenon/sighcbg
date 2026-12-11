import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/session_caisse_poste.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/modules/m8/recap_assurance.dart' show notifierCouvertureDepuisCaisse;
import 'package:sigh_poste/modules/m9/assures_regularisation.dart' show carteAVerifier, regulariserFacture;
import 'package:sigh_poste/shell/contexte_ecran.dart';

import 'aide_polices.dart';

/// LES DÉCISIONS DE L'UTILISATEUR DU 10/12/2026 (second lot) : couverture d'assurance à la caisse (« Ajouter une couverture » pour un patient sans couverture, notification au
/// responsable des assurances), filtres avancés et export du « Tableau de bord dynamique croisé » et du « Coût global de l'agent », tableau de bord de l'Administrateur rangé
/// au méga-menu « Tableaux de bord par poste ».
final donnees = DonneesNavigation.depuisDossier();
final auj = DateTime(2026, 12, 10, 9);

Future<void> ouvrir(WidgetTester t, Magasin m, String ecran) async {
  t.view.physicalSize = const Size(1600, 1100);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(key: UniqueKey(), donnees: donnees, config: const ConfigPoste(mode: ModePoste.fileul, role: 'admin'), ecranInitial: ecran, magasin: m, horloge: () => auj));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Fiche premierPatient(Magasin m) => (m.collection('patients').actives.toList()..sort((a, b) => '${a['code']}'.compareTo('${b['code']}'))).first;

void main() {
  setUpAll(() => SessionCaissePoste.desactiveEnEssai = true);
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  test('navigation : le tableau de bord de l’Administrateur est au méga-menu « Tableaux de bord par poste », identifiant inchangé', () {
    final e = donnees.manifeste.ecran(DonneesNavigation.ecranDashAdministrateur)!;
    expect(e.id, 'dash-admin');
    expect(donnees.manifeste.rangeeDe(e.id)!.label, 'Tableaux de bord par poste');
    final pil = donnees.manifeste.rangees.firstWhere((r) => r.label == 'Pilotage & analyse' && !r.alias && !r.secondaire);
    expect(pil.ecrans, isNot(contains('dash-admin')));
    expect(donnees.matrice.peutVoir('admin', 'dash-admin'), isTrue, reason: 'droits inchangés');
  });

  testWidgets('caisse : patient SANS couverture → « Ajouter une couverture » ; « Modifier » et « Changer d’assurance » absents', (t) async {
    final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
    final p = premierPatient(m);
    m.collection('patients').mettreAJour(p['id'], {'assureur': ''});
    await ouvrir(t, m, 'm8-facturation');
    expect(find.byKey(const Key('caisse:recap-assurance')), findsOneWidget);
    expect(find.byKey(const Key('caisse:assurance-ajouter')), findsOneWidget);
    expect(find.byKey(const Key('caisse:assurance-modifier')), findsNothing);
    expect(find.byKey(const Key('caisse:assurance-changer')), findsNothing);
    await t.pump(const Duration(seconds: 15));
  });

  testWidgets('caisse : patient COUVERT → « Modifier la couverture » et « Changer d’assurance », pas d’ajout', (t) async {
    final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
    final p = premierPatient(m);
    final code = '${m.collection('assureurs').actives.first['code']}';
    m.collection('patients').mettreAJour(p['id'], {'assureur': code, 'carteExpiration': '2099-12-31'});
    await ouvrir(t, m, 'm8-facturation');
    expect(find.byKey(const Key('caisse:assurance-ajouter')), findsNothing);
    expect(find.byKey(const Key('caisse:assurance-modifier')), findsOneWidget);
    expect(find.byKey(const Key('caisse:assurance-changer')), findsOneWidget);
    await t.pump(const Duration(seconds: 15));
  });

  test('caisse : la couverture saisie marque la carte « à vérifier » ; la notification du poste dit le NOMBRE seul (F5), « Voir » filtré ; le détail est au journal', () {
    final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
    // Un dossier et la couverture EN COURS que la caisse vient d'ajouter (couverture d'essai).
    final p = premierPatient(m);
    m.collection('couverturesAssurance').inserer({'statut': 'actif', 'patientId': p['id'], 'patientCode': p['code'], 'assureur': 'ESSAI', 'numeroPolice': 'POL-ESSAI', 'debut': '2026-12-10', 'fin': null}, prefixe: 'COV');
    final c = ContexteEcran(
        ecranId: 'm8-facturation',
        role: 'caissier',
        droit: const Droit(voir: true, editer: true, annuler: false),
        magasin: m,
        donnees: donnees,
        utilisateur: 'U-ESSAI',
        aller: (_) {},
        horloge: () => auj,
        child: const SizedBox());
    notifierCouvertureDepuisCaisse(c, p['id'], 'ajoutee');
    final n = m.collection('notifications').toutes.where((x) => x['type'] == typeNotifCartesAVerifier && x['lue'] != true).single;
    expect(n['poste'], 'editeurs:m9-assures');
    expect(n['ecran'], 'm9-assures');
    expect(n['libelle'], '${n['nombre']} ${(n['nombre'] as int) > 1 ? 'cartes d’assurance à vérifier' : 'carte d’assurance à vérifier'}');
    expect((n['filtreLien'] as Map)['nom'], filtreCartesAVerifier);
    expect('${n['detail']}', isNot(contains('${p['code']}')));
    expect(notifRefusNominative(n, notifNomsDe(p)), isNull, reason: 'aucun nom de patient');
    expect(m.collection('audit').toutes.any((j) => j['action'] == 'Couverture ajoutée depuis la caisse'), isTrue, reason: 'RG-12');
  });

  testWidgets('« Coût global de l’agent » : vue d’ensemble filtrée (service, fonction, catégorie, période) et exportable', (t) async {
    await ouvrir(t, Magasin.depuisDossier(Magasin.collectionsDuJeu), 'm10-cout-agent');
    expect(find.text('Coût global par agent'), findsNothing, reason: 'onglet « Par agent » à l’ouverture : l’écran d’avant');
    await t.tap(find.text('Tous les agents (filtres et export)'));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Coût global par agent'), findsOneWidget);
    expect(find.byKey(const Key('tb:exporter:cout-global-agents')), findsOneWidget);
    expect(find.byKey(const Key('tb:imprimer:cout-global-agents')), findsOneWidget);
    await t.pump(const Duration(seconds: 15));
  });

  testWidgets('« Tableau de bord dynamique croisé » : bandeau de filtres avancés et export', (t) async {
    await ouvrir(t, Magasin.depuisDossier(Magasin.collectionsDuJeu), 'dash-croise');
    expect(find.byKey(const Key('tb:exporter:tableau-croise')), findsOneWidget);
    expect(find.byKey(const Key('tb:imprimer:tableau-croise')), findsOneWidget);
    await t.pump(const Duration(seconds: 15));
  });

  ContexteEcran caisse(Magasin m) => ContexteEcran(
      ecranId: 'm8-facturation',
      role: 'caissier',
      droit: const Droit(voir: true, editer: true, annuler: true),
      magasin: m,
      donnees: donnees,
      utilisateur: 'U-ESSAI',
      aller: (_) {},
      horloge: () => auj,
      child: const SizedBox());

  test('carte saisie à la caisse : « à vérifier par l’Assurance » jusqu’à la confirmation', () {
    final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
    final p = premierPatient(m);
    expect(carteAVerifier(m, p), isFalse);
    notifierCouvertureDepuisCaisse(caisse(m), p['id'], 'modifiee');
    expect(carteAVerifier(m, m.collection('patients').parId(p['id'])!), isTrue);
    expect(m.collection('audit').toutes.any((j) => j['action'] == 'Carte d’assurance à vérifier par l’Assurance'), isTrue);
  });

  test('régularisation d’une pièce émise : avoir (moteur des avoirs) puis nouvelle facture, la pièce d’origine non réécrite, tout journalisé, écritures équilibrées', () {
    final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
    final candidates = [
      for (final f in m.collection('factures').actives)
        if ('${f['patientId'] ?? ''}'.isNotEmpty && f['rangAssurance'] != 2 && f['factureComplementaireId'] == null && f['clientLibre'] != true)
          ...assFacturesTouchees([f], f['patientId'], facturesMere: m.collection('facturesMere').actives).where((x) => x['consolideeDans'] == null)
    ];
    expect(candidates, isNotEmpty, reason: 'le jeu porte des pièces émises');
    final f = candidates.first;
    final avant = {...m.collection('factures').parId(f['id'])!};
    final r = regulariserFacture(caisse(m), f);
    expect(r.refus, isNull, reason: '${r.refus}');
    expect(r.avoir, isNotNull);
    expect(r.nouvelles, isNotEmpty);
    final apres = m.collection('factures').parId(f['id'])!;
    for (final k in const ['numero', 'montantTTC', 'partPatient', 'lignes']) {
      expect('${apres[k]}', '${avant[k]}', reason: 'pièce émise jamais réécrite : $k');
    }
    expect(apres['regulariseePar'], r.avoir);
    final nouvelle = m.collection('factures').actives.firstWhere((x) => x['numero'] == r.nouvelles.first);
    expect(nouvelle['regularisationDe'], f['id']);
    expect(m.collection('avoirs').actives.any((a) => a['reference'] == r.avoir && a['origine'] == 'regularisation'), isTrue);
    final ecr = [for (final e in m.collection('ecritures').actives) if (e['pieceId'] == nouvelle['id']) e];
    expect(ecr.fold<num>(0, (a, e) => a + (e['debit'] as num)), ecr.fold<num>(0, (a, e) => a + (e['credit'] as num)), reason: 'RG-10');
    expect(m.collection('audit').toutes.any((j) => j['action'] == 'Facture régularisée (carte d’assurance corrigée)'), isTrue, reason: 'RG-12');
  });

  testWidgets('« Assurés et cartes » : « Confirmer la carte » pour une carte à vérifier, « Régulariser les factures émises » offert', (t) async {
    final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
    final p = m.collection('patients').actives.firstWhere((x) => '${x['assureur'] ?? ''}'.isNotEmpty);
    m.collection('patients').mettreAJour(p['id'], {'couvertureAVerifier': true});
    await ouvrir(t, m, 'm9-assures');
    expect(find.byKey(Key('assures:confirmer:${p['id']}')), findsWidgets);
    expect(find.byKey(Key('assures:regulariser:${p['id']}')), findsWidgets);
    await t.pump(const Duration(seconds: 15));
  });
}
