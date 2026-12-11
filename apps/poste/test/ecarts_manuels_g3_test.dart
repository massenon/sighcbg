// ÉCARTS RELEVÉS PAR LES MANUELS (09/12/2026, point G du lot de corrections) : grossesse connue au tri enregistrée et relue ; « Archiver » une saisie de la
// vaccination du nouveau-né ; archivage d'une sélection sur « Vaccinations » ; retirer un drain au bilan hydrique ; transferts : lits du service choisi, carte
// qui suit les filtres ; statistiques des assurances : « Service » = service de soins. Règles : vecteurs `hos_soins_infirmiers.json` et `lot3_ecrans.json`.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/session_caisse_poste.dart';
import 'package:sigh_poste/impression/apercu.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/modules/pil/filtres_tableau_bord.dart';
import 'package:sigh_poste/modules/pil/pil_commun.dart' show PilChamp;

import 'aide_polices.dart';

final nav = DonneesNavigation.depuisDossier();
final maintenant = DateTime(2026, 12, 8, 10);

Future<void> ouvrir(WidgetTester t, Magasin m, String ecran, String role) async {
  t.view.physicalSize = const Size(1800, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(
      key: UniqueKey(), donnees: nav, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: ecran, magasin: m, horloge: () => maintenant));
  for (var i = 0; i < 5; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> filtrer(WidgetTester t, String nom, String valeur) async {
  final f = t.widget<PilChamp>(find.descendant(of: find.byType(FiltresTableauBord), matching: find.byType(PilChamp)).first);
  f.maitre.poser(nom, valeur);
  await t.pump(const Duration(milliseconds: 300));
}

Future<void> toucher(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.tap(f);
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

ControleurFormulaire controleur(WidgetTester t) => t.widget<FormulaireSigh>(find.byType(FormulaireSigh).last).controleur;

Future<void> valider(WidgetTester t, String libelle) async {
  await t.tap(find.widgetWithText(BoutonSigh, libelle).last);
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Magasin jeu() => Magasin.depuisDossier(Magasin.collectionsDuJeu);

void main() {
  setUpAll(() => SessionCaissePoste.desactiveEnEssai = true);
  setUpAll(chargerPolices);
  setUp(() => ImpressionPoste.enregistrer = (pdf, nom) async => '/faux/$nom.pdf');
  tearDown(ToastsSigh.viderPourTests);

  testWidgets('Tri à l’arrivée : « Grossesse connue » relue à la réévaluation, enregistrée avec elle, dite au détail', (t) async {
    final m = jeu();
    m.collection('trisArrivee').inserer(
        {'id': 'TG1', 'numero': 'TRI-GROSSESSE', 'dateHeure': '2026-12-08T09:00:00', 'motif': 'Douleurs', 'priorite': 'urgent', 'orientationProposee': 'maternite', 'statut': 'en_attente', 'grossesse': true});
    await ouvrir(t, m, 'm2-tri-arrivee', 'reception');
    await toucher(t, find.byKey(const Key('tri:voir:TG1')));
    expect(find.text('Grossesse connue'), findsWidgets);
    await t.pump(const Duration(seconds: 1));
    await ouvrir(t, m, 'm2-tri-arrivee', 'reception');
    await toucher(t, find.byKey(const Key('tri:reevaluer:TG1')));
    expect(controleur(t)['grossesse'], isTrue, reason: 'la case est relue de la fiche');
    await valider(t, 'Enregistrer la réévaluation');
    final f = m.collection('trisArrivee').parId('TG1')!;
    expect(f['grossesse'], isTrue);
    expect(((f['reevaluations'] as List).last as Map)['grossesse'], isTrue);
    await t.pump(const Duration(seconds: 15));
  });

  testWidgets('Vaccination du nouveau-né : « Archiver une saisie » pour la sage-femme (motif), la case qu’elle avait cochée est décochée ; absent pour la Direction',
      (t) async {
    Magasin donnees() {
      final m = jeu();
      m.collection('naissances').inserer({'id': 'NG1', 'mere': 'Mere Essai Archivage', 'mereCode': 'V/9/26', 'dateHeure': '2026-12-08T05:00:00', 'vivant': true, 'bcg': true});
      m.collection('vaccinationsNouveauNe').inserer({
        'id': 'VG1', 'naissanceId': 'NG1', 'vaccin': 'bcg', 'statut': 'fait', 'date': '2026-12-08', 'lot': 'LOT-ESSAI', 'agent': 'Agent essai', 'saisieLe': '2026-12-08T06:00:00',
        'casePosee': true
      });
      return m;
    }

    final m = donnees();
    await ouvrir(t, m, 'm4-vaccination-nouveau-ne', 'sage_femme');
    expect(find.byKey(const Key('vnn:archiver:NG1')), findsOneWidget);
    await toucher(t, find.byKey(const Key('vnn:archiver:NG1')));
    final ctl = controleur(t);
    expect(ctl['saisieId'], 'VG1');
    ctl.poser('motif', 'Saisie en double');
    await t.pump(const Duration(milliseconds: 200));
    await valider(t, 'Archiver');
    final s = m.collection('vaccinationsNouveauNe').parId('VG1')!;
    expect(CollectionMagasin.estArchivee(s), isTrue);
    expect(s['_motifArchivage'], 'Saisie en double');
    expect(m.collection('naissances').parId('NG1')!['bcg'], isFalse, reason: 'la case cochée par la saisie archivée est décochée');
    await t.pump(const Duration(seconds: 15));
    await ouvrir(t, donnees(), 'm4-vaccination-nouveau-ne', 'direction');
    expect(find.byKey(const Key('vnn:archiver:NG1')), findsNothing);
  });

  testWidgets('Vaccinations : archivage d’une SÉLECTION (registre, avec motif) ; une ligne lue ailleurs est refusée nommément', (t) async {
    final m = jeu();
    m.collection('vaccinations').inserer({'id': 'VS1', 'patient': 'Vaccin Essai Selection', 'patientCode': 'X/9/26', 'vaccin': 'Rage', 'statut': 'fait', 'date': '2026-12-01', 'lot': 'LOT-S'});
    m.collection('naissances').inserer({'id': 'NS1', 'mere': 'Mere Essai Selection', 'dateHeure': '2026-12-01T05:00:00', 'vivant': true});
    m.collection('vaccinationsNouveauNe').inserer({'id': 'VNS1', 'naissanceId': 'NS1', 'vaccin': 'bcg', 'statut': 'fait', 'date': '2026-12-01', 'lot': 'L', 'saisieLe': '2026-12-01T06:00:00'});
    await ouvrir(t, m, 'm2-vaccinations', 'admin');
    final tab = t.widget<TableauSigh>(find.byKey(const Key('liste:vaccinations')));
    final a = tab.archivage!;
    expect(a.droit, isTrue);
    final registre = tab.lignes.firstWhere((l) => l['id'] == 'VS1');
    final ailleurs = tab.lignes.firstWhere((l) => l['id'] == 'VNN:VNS1');
    final fr = a.fiche!(registre)!;
    expect(a.refuser!(fr), isNull);
    expect(a.refuser!(a.fiche!(ailleurs)!)?.code, 'VACCINATION_LUE_AILLEURS');
    a.archiver!(fr, 'Erreur de patient');
    final v = m.collection('vaccinations').parId('VS1')!;
    expect(CollectionMagasin.estArchivee(v), isTrue);
    expect(v['_motifArchivage'], 'Erreur de patient');
    await t.pump(const Duration(seconds: 1));
    await ouvrir(t, m, 'm2-vaccinations', 'infirmier');
    expect(t.widget<TableauSigh>(find.byKey(const Key('liste:vaccinations'))).archivage!.droit, isFalse, reason: 'sans le droit d’annuler : la commande est absente');
  });

  testWidgets('Bilan hydrique : « Retirer un drain » (date et heure), le drain retiré n’est plus actif ; absent sans drain actif et pour la Direction', (t) async {
    Magasin donnees() {
      final m = jeu();
      final adm = m.collection('admissions');
      adm.inserer({'id': 'ADM-G1', 'statut': 'en_cours', 'lit': 'A1 LIT1', 'chambre': 'A1', 'patient': 'Hospi Essai Drain', 'patientCode': 'H/9/26', 'patientId': 'PG1', 'dateEntree': '2026-12-07'});
      final c = m.collection('bilansHydriques');
      c.inserer({
        'id': 'BG1', 'admissionId': 'ADM-G1', 'patient': 'Hospi Essai Drain', 'lit': 'A1 LIT1', 'debut': '2026-12-08T06:00:00',
        'drains': [{'id': 'DR1', 'type': 'Redon', 'site': 'Abdomen', 'poseLe': '2026-12-08T06:30:00'}],
        'mouvements': [{'sens': 'sortie', 'drainId': 'DR1', 'volume': 50, 'dateHeure': '2026-12-08T07:00:00'}]
      });
      c.inserer({'id': 'BG2', 'admissionId': 'ADM-G1', 'patient': 'Hospi Essai Sans Drain', 'lit': 'A1 LIT1', 'debut': '2026-12-08T07:00:00', 'drains': [], 'mouvements': []});
      return m;
    }

    final m = donnees();
    await ouvrir(t, m, 'm3-bilan-hydrique', 'infirmier');
    expect(find.byKey(const Key('bilan:retirer-drain:BG1')), findsOneWidget);
    expect(find.byKey(const Key('bilan:retirer-drain:BG2')), findsNothing, reason: 'sans drain actif');
    await toucher(t, find.byKey(const Key('bilan:retirer-drain:BG1')));
    final ctl = controleur(t);
    expect(ctl['drainId'], 'DR1');
    ctl.poser('retireLe', '2026-12-08T09:30');
    await t.pump(const Duration(milliseconds: 200));
    await valider(t, 'Retirer le drain');
    final b = m.collection('bilansHydriques').parId('BG1')!;
    final d = ((b['drains'] as List).first as Map).cast<String, Object?>();
    expect(d['retireLe'], '2026-12-08T09:30');
    expect(d['retirePar'], isNotEmpty);
    expect(hosDrainActif(b), isFalse);
    expect(hosTotalSorties(b), 50, reason: 'le recueil d’avant le retrait compte toujours');
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const Key('bilan:retirer-drain:BG1')), findsNothing);
    await t.pump(const Duration(seconds: 15));
    await ouvrir(t, donnees(), 'm3-bilan-hydrique', 'direction');
    expect(find.byKey(const Key('bilan:retirer-drain:BG1')), findsNothing);
  });

  testWidgets('Transferts : la liste des lits est celle du service choisi ; la carte « Transferts du jour » suit les filtres', (t) async {
    final services = hosServicesDeSoins();
    final m = jeu();
    final c = m.collection('transfertsServices');
    c.inserer({'id': 'TG1', 'admissionId': 'A-G1', 'patient': 'Transfert Essai Un', 'serviceOrigine': services[0], 'litOrigine': 'X', 'serviceDestination': services[1], 'litDestination': 'Y', 'motif': 'M', 'etat': 'demande', 'dateHeure': '2026-12-08T08:00:00'});
    c.inserer({'id': 'TG2', 'admissionId': 'A-G2', 'patient': 'Transfert Essai Deux', 'serviceOrigine': services[1], 'litOrigine': 'X', 'serviceDestination': services[0], 'litDestination': 'Y', 'motif': 'M', 'etat': 'demande', 'dateHeure': '2026-12-08T09:00:00'});
    await ouvrir(t, m, 'm3-transferts-services', 'infirmier');
    int carte() => int.parse(t.widget<KpiSigh>(find.byType(KpiSigh).first).valeur.replaceAll(RegExp(r'\D'), ''));
    final tous = carte();
    expect(tous, greaterThanOrEqualTo(2));
    await filtrer(t, 'serviceOrigine', services[1]);
    expect(carte(), lessThan(tous), reason: 'la carte suit le filtre « Service d’origine »');
    await filtrer(t, 'serviceOrigine', '');
    expect(carte(), tous);

    await toucher(t, find.byKey(const Key('transferts:nouveau')));
    final ctl = controleur(t);
    List<ChampDef> litsVisibles() => [for (final f in ctl.champs) if (f.nom.startsWith('litDestination') && ctl.visible(f)) f];
    expect(litsVisibles(), isEmpty, reason: 'aucun service choisi : aucune liste de lits');
    var offerts = 0;
    for (final s in services) {
      ctl.poser('serviceDestination', s);
      await t.pump(const Duration(milliseconds: 200));
      final v = litsVisibles();
      expect(v, hasLength(1), reason: s);
      final duService = {for (final l in hosTousLits()) if (l.chambre.aile == s) l.label};
      offerts += v.single.options.length;
      expect(v.single.options.every((o) => duService.contains(o.valeur)), isTrue, reason: 'lits du service $s seulement');
    }
    expect(offerts, greaterThan(0), reason: 'au moins un lit libre dans le plan des chambres');
  });

  testWidgets('Statistiques des assurances : le filtre « Service de soins » lit le service des lignes, pas la nature de la facture', (t) async {
    final m = jeu();
    final f = m.collection('factures');
    f.inserer({
      'id': 'FG1', 'numero': 'FN-G3-UN', 'assureur': 'CIE-ESSAI', 'partAssurance': 1000, 'date': '2026-12-01', 'type': 'Maternité',
      'lignes': [{'designation': 'Acte essai', 'serviceLigne': 'Service essai G3'}]
    });
    f.inserer({
      'id': 'FG2', 'numero': 'FN-G3-DEUX', 'assureur': 'CIE-ESSAI', 'partAssurance': 500, 'date': '2026-12-01', 'type': 'Maternité',
      'lignes': [{'designation': 'Acte essai', 'serviceLigne': 'Autre service essai G3'}]
    });
    await ouvrir(t, m, 'pil-stats-assurances', 'direction');
    await filtrer(t, 'service', 'Service essai G3');
    expect(find.textContaining('FN-G3-UN'), findsWidgets);
    expect(find.textContaining('FN-G3-DEUX'), findsNothing);
    await filtrer(t, 'service', 'Maternité');
    expect(find.textContaining('FN-G3-UN'), findsNothing, reason: 'la nature de la pièce n’est pas un service de soins');
  });
}
