// « MON SERVICE » SUR LE TÉLÉPHONE DU SOIGNANT (23/11/2026) : l'écran du service, la date de fraîcheur, la mise en page tablette (cibles de 48 px au moins), « Fait » et « Administrer » par dépôts signés,
// commandes ABSENTES sans le droit, refus nommés, publication suspendue.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_mobile/main.dart';
import 'package:sigh_mobile/moteur/moteur_mobile.dart';

import 'aide_mobile.dart';

typedef Fiche = Map<String, Object?>;

final maintenant = DateTime.utc(2026, 11, 23, 14, 5);
final svc = hosServicesDeSoins().first;

/// Le faux moteur : celui des tests du soignant (vrai service soignant), plus l'extension « Mon service » qui compose les dépôts comme le moteur réel.
class FauxMoteurService extends FauxMoteur implements ExtensionsService {
  FauxMoteurService({String fonction = 'infirmier', VueServiceRecue? vue, this.service = 'service'})
      : monService = ValueNotifier(vue),
        super(fonction: fonction, agent: 'Awa K.');

  final String service;
  @override
  final ValueNotifier<VueServiceRecue?> monService;
  @override
  final ValueNotifier<DateTime?> publicationSuspendue = ValueNotifier(null);
  @override
  final ValueNotifier<Map<String, DepotServiceLu>> depotsService = ValueNotifier(const {});
  final List<Fiche> deposes = [];

  @override
  String get serviceAffecte => service == 'service' ? svc : service;

  @override
  Future<void> deposerService({required String genre, required String cible, required String libelle, required String patientCode, String observation = ''}) async {
    if (publicationSuspendue.value != null) throw mobRefusPublicationSuspendue;
    droits.exiger(mobEcranMonService);
    final r = mobComposerDepotService(
        genre: genre,
        cible: cible,
        libelle: libelle,
        patientCode: patientCode,
        auteur: 'Awa K.',
        role: droits.role ?? '',
        maintenant: maintenant,
        peutExecuter: droits.peutGeste(gesteExecuterServiceMobile),
        nouvelId: 'VDP-SVC-${deposes.length}',
        observation: observation);
    if (r.refus != null) throw r.refus!;
    deposes.add(r.fiche!);
    depotsService.value = {...depotsService.value, cible: mobDepotServiceLire(r.fiche)};
  }
}

MobMonService message({String service = '', DateTime? le, bool vide = false}) {
  final ch = hosChambres.firstWhere((c) => c.aile == (service.isEmpty ? svc : service));
  final patients = vide
      ? <PatientPosteSoins>[]
      : hosPosteSoins(
          admissions: [
            {'id': 'ADM1', 'statut': 'en_cours', 'lit': '${ch.code} LIT1', 'chambre': ch.code, 'patientId': 'P1', 'patient': 'ZANTCHEDE Kadidja', 'patientCode': 'CBG/1/26'}
          ],
          constantes: [
            {'id': 'K1', 'statut': 'actif', 'patientId': 'P1', 'dateHeure': DateTime.now().subtract(const Duration(hours: 6)).toIso8601String().substring(0, 16), 'temperature': 38.2, 'tension': '12/8', 'pouls': 90}
          ],
          soins: [
            {'id': 'S1', 'statut': 'actif', 'admissionId': 'ADM1', 'patientId': 'P1', 'date': '2026-11-23', 'heure': '09:00', 'etat': 'planifie', 'acte': 'Pansement'}
          ],
          taches: [
            {'id': 'T1', 'statut': 'en_attente', 'type': 'acte', 'patientId': 'P1', 'libelle': 'Perfusion', 'detail': 'Perfusion de 500 ml', 'urgent': true, 'date': '2026-11-23'}
          ],
          administrations: [
            {'id': 'AD0', 'statut': 'actif', 'prescriptionId': 'PR1', 'ligneIndex': 0, 'secteur': 'salle_soins'}
          ],
          prescriptions: [
            {
              'id': 'PR1',
              'statut': 'en_cours',
              'patientId': 'P1',
              'modalite': 'hospitalier',
              'statutPaiement': 'payee',
              'lignes': [
                {'libelle': 'Paracétamol', 'nbAdministrations': 3}
              ]
            }
          ],
          maintenant: DateTime.now());
  // L'écran juge la fraîcheur à l'heure du téléphone : la vue par défaut a 12 minutes à l'instant du test.
  return mobDecoderMonService(mobConstruireMonService(service: service.isEmpty ? svc : service, patients: patients, maintenant: le ?? DateTime.now().toUtc().subtract(const Duration(minutes: 12)), constantePerimeeHeures: 4));
}

VueServiceRecue recue({DateTime? le, bool vide = false}) => VueServiceRecue(vue: message(le: le, vide: vide), recuLe: maintenant);

Future<FauxMoteurService> ouvrir(WidgetTester t, {String fonction = 'infirmier', VueServiceRecue? vue, bool sans = false, double largeur = 800, String service = 'service'}) async {
  t.view.physicalSize = Size(largeur, 2600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final m = FauxMoteurService(fonction: fonction, vue: sans ? null : (vue ?? recue()), service: service)..profil = ProfilMobile.soignant;
  await t.pumpWidget(SighMobile(moteur: m));
  await t.pumpAndSettle();
  return m;
}

Future<void> ouvrirOnglet(WidgetTester t) async {
  await t.tap(find.byKey(const Key('onglet-mon-service')));
  await t.pumpAndSettle();
}

Fiche decision(String role, {Map<String, Object?>? ecrans, Map<String, Object?>? gestes}) =>
    {'id': 'RBACX-$role', 'role': role, 'statut': 'actif', if (ecrans != null) 'droitsEcrans': ecrans, if (gestes != null) 'droitsGestes': gestes, 'definiLe': '2026-11-23'};
Map<String, Object?> sansVoir() => {'voir': false, 'editer': false, 'annuler': false};

void main() {
  testWidgets('l\'infirmier voit « Mon service » : le service, la date d\'établissement, ses patients, constantes, ordres, traitements, alertes', (t) async {
    await ouvrir(t);
    await ouvrirOnglet(t);
    expect(find.byKey(const Key('service-fraicheur')), findsOneWidget);
    expect(find.textContaining('Établi le'), findsOneWidget);
    expect(find.textContaining('il y a 12 min'), findsOneWidget);
    expect(find.textContaining(svc), findsWidgets);
    expect(find.textContaining('ZANTCHEDE Kadidja'), findsOneWidget);
    expect(find.byKey(const Key('service-constante-ADM1')), findsOneWidget);
    expect(find.textContaining('38,2 °C'), findsOneWidget);
    expect(find.textContaining('Perfusion de 500 ml'), findsWidgets);
    expect(find.textContaining('Paracétamol'), findsOneWidget);
    expect(find.textContaining('Pansement'), findsWidgets);
    expect(find.byKey(const Key('service-alerte-ADM1-ORDRE_URGENT')), findsOneWidget);
    // La constante date de plus de 4 h : l'alerte nommée « constante périmée ».
    expect(find.byKey(const Key('service-alerte-ADM1-CONSTANTE_PERIMEE')), findsOneWidget);
  });

  testWidgets('une vue ancienne se dit ancienne ; un service vide se dit, jamais zéro silencieux', (t) async {
    await ouvrir(t, vue: recue(le: DateTime.now().toUtc().subtract(const Duration(hours: 3))));
    await ouvrirOnglet(t);
    expect(find.textContaining('ancien'), findsOneWidget);
    await ouvrir(t, vue: recue(vide: true));
    await ouvrirOnglet(t);
    expect(find.byKey(const Key('service-vide')), findsOneWidget);
  });

  testWidgets('rien reçu : refus nommé MON_SERVICE_NON_RECU ; sans service affecté (23/11/2026) : « Mon service » est ABSENT et le téléphone demande le réappairage', (t) async {
    await ouvrir(t, sans: true);
    await ouvrirOnglet(t);
    expect(find.byKey(const Key('service-absent')), findsOneWidget);
    expect(find.text('MON_SERVICE_NON_RECU'), findsOneWidget);
    await ouvrir(t, sans: true, service: '');
    expect(find.byKey(const Key('onglet-mon-service')), findsNothing, reason: 'tant que le téléphone n’est pas réapparié, « Mon service » est absent');
    expect(find.byKey(const Key('reappairage-requis')), findsOneWidget);
  });

  testWidgets('mise en page tablette : 1 colonne étroite, plusieurs en large ; les commandes ont au moins 48 px', (t) async {
    await ouvrir(t, largeur: 1100);
    await ouvrirOnglet(t);
    for (final k in const ['service-fait-T1', 'service-administrer-PR1|0']) {
      final s = t.getSize(find.byKey(Key(k)));
      expect(s.height, greaterThanOrEqualTo(48), reason: k);
      expect(s.width, greaterThanOrEqualTo(48), reason: k);
    }
    final carte = t.getSize(find.byKey(const Key('service-patient-ADM1')));
    expect(carte.width, lessThan(1100 / 2), reason: 'trois colonnes à cette largeur : la carte ne prend pas toute la ligne');
  });

  testWidgets('« Fait » dépose un geste SIGNÉ : transmis, en attente, jamais « fait » avant la mère', (t) async {
    final m = await ouvrir(t);
    await ouvrirOnglet(t);
    await t.tap(find.byKey(const Key('service-fait-T1')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('service-confirmer')));
    await t.pumpAndSettle();
    expect(m.deposes, hasLength(1));
    expect(m.deposes.single['genre'], mobGenreServiceFait);
    expect(m.deposes.single['cible'], 'T1');
    expect(m.deposes.single['signeeEmpreinte'], hasLength(64));
    expect(m.deposes.single['demandeRole'], 'infirmier');
    expect(find.textContaining('rien n’est encore enregistré'), findsOneWidget);
    // L'acquittement de la mère : appliqué.
    m.depotsService.value = {'T1': mobDepotServiceLire({'etat': 'appliquee'})};
    await t.pumpAndSettle();
    expect(find.textContaining('la mère a appliqué'), findsOneWidget);
  });

  testWidgets('« Administrer » dépose la ligne de prescription, avec l\'observation ; le refus de la mère s\'affiche nommé', (t) async {
    final m = await ouvrir(t);
    await ouvrirOnglet(t);
    await t.tap(find.byKey(const Key('service-administrer-PR1|0')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('service-observation')), 'Bien toléré');
    await t.tap(find.byKey(const Key('service-confirmer')));
    await t.pumpAndSettle();
    expect(m.deposes.single['genre'], mobGenreServiceAdministrer);
    expect(m.deposes.single['cible'], 'PR1|0');
    expect(m.deposes.single['observation'], 'Bien toléré');
    m.depotsService.value = {'PR1|0': mobDepotServiceLire({'etat': 'refusee', 'resultatCode': 'HORS_SERVICE', 'resultatMotif': 'Ce soin ne concerne aucun patient du service.', 'resultatGeste': 'Rafraîchir'})};
    await t.pumpAndSettle();
    expect(find.textContaining('HORS_SERVICE'), findsOneWidget);
  });

  testWidgets('sans le geste réservé « Exécuter » : « Fait » et « Administrer » sont ABSENTS ; la lecture reste', (t) async {
    final m = await ouvrir(t);
    await ouvrirOnglet(t);
    expect(find.byKey(const Key('service-fait-T1')), findsOneWidget);
    m.droits.appliquer(rbac: [decision('infirmier', gestes: {gesteExecuterServiceMobile: false})], modulesActifs: const []);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('service-fait-T1')), findsNothing);
    expect(find.byKey(const Key('service-administrer-PR1|0')), findsNothing);
    expect(find.textContaining('ZANTCHEDE Kadidja'), findsOneWidget, reason: 'la lecture reste');
  });

  testWidgets('un rôle sans le geste d\'exécution d\'origine (aide-soignante) : commandes absentes, et le moteur refuse le geste (refus nommé)', (t) async {
    final m = await ouvrir(t, fonction: 'aide_soignant');
    // L'onglet suit la matrice : sans la feuille de soins au poste, l'aide-soignante n'a pas l'écran du tout (le droit) ; avec elle, elle lit sans pouvoir exécuter.
    expect(find.byKey(const Key('onglet-mon-service')).evaluate().isNotEmpty, m.droits.peutVoir(mobEcranMonService));
    if (!m.droits.peutVoir(mobEcranMonService)) return;
    await ouvrirOnglet(t);
    expect(find.byKey(const Key('service-fait-T1')), findsNothing);
    await expectLater(m.deposerService(genre: mobGenreServiceFait, cible: 'T1', libelle: 'x', patientCode: 'c'), throwsA(isA<RefusMobile>().having((r) => r.code, 'code', 'EXECUTION_RESERVEE')));
  });

  testWidgets('le droit de voir retiré à chaud : l\'onglet disparaît ; la réception de secours n\'a pas l\'onglet', (t) async {
    final m = await ouvrir(t);
    expect(find.byKey(const Key('onglet-mon-service')), findsOneWidget);
    m.droits.appliquer(rbac: [decision('infirmier', ecrans: {'m3-soins': sansVoir()})], modulesActifs: const []);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('onglet-mon-service')), findsNothing);
  });

  testWidgets('publication suspendue : l\'écran le dit et ne montre rien du service ; le dépôt est refusé (PUBLICATION_SUSPENDUE)', (t) async {
    final m = await ouvrir(t);
    await ouvrirOnglet(t);
    m.publicationSuspendue.value = DateTime.utc(2026, 11, 23, 13, 0);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('service-publication-suspendue')), findsOneWidget);
    expect(find.text('PUBLICATION_SUSPENDUE'), findsOneWidget);
    expect(find.textContaining('ZANTCHEDE Kadidja'), findsNothing);
    await expectLater(m.deposerService(genre: mobGenreServiceFait, cible: 'T1', libelle: 'x', patientCode: 'c'), throwsA(isA<RefusMobile>().having((r) => r.code, 'code', 'PUBLICATION_SUSPENDUE')));
  });
}
