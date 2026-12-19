// L'ÉCRAN « SYNCHRONISATION », LE RÉAPPAIRAGE ET L'EXÉCUTANT INCONNU SUR LE TÉLÉPHONE (23/11/2026) : la dernière synchronisation réussie datée, les éléments en attente, l'erreur sans jargon, le canal,
// l'interrupteur de publication, le protocole, « Synchroniser maintenant » ; le message de réappairage d'un téléphone sans service (« Mon service » absent, le reste fonctionne) ; un code refusé ne
// change rien ; le refus EXECUTANT_INCONNU se lit sans jargon.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_mobile/main.dart';
import 'package:sigh_mobile/moteur/moteur_mobile.dart';

import 'aide_mobile.dart';

final svc = hosServicesDeSoins().first;
final instant = DateTime.now().toUtc();

class FauxMoteurSynchro extends FauxMoteur implements ExtensionsService, ExtensionsSynchro {
  FauxMoteurSynchro({String service = ''})
      : serviceCourant = service,
        super(fonction: 'infirmier', agent: 'Awa K.');

  String serviceCourant;
  @override
  String get serviceAffecte => serviceCourant;
  @override
  final ValueNotifier<VueServiceRecue?> monService = ValueNotifier(null);
  @override
  final ValueNotifier<DateTime?> publicationSuspendue = ValueNotifier(null);
  @override
  final ValueNotifier<Map<String, DepotServiceLu>> depotsService = ValueNotifier(const {});
  int synchronisations = 0;
  Map<String, String>? reappairage;
  RefusMobile? refuserReappairage;

  @override
  Future<void> deposerService({required String genre, required String cible, required String libelle, required String patientCode, String observation = ''}) async {}

  @override
  Future<void> synchroniserMaintenant() async {
    synchronisations++;
    etat.value = EtatMobile(appaire: true, horsLigne: false, enAttente: 0, derniereSyncLe: instant, protocole: 1);
  }

  @override
  Future<void> reappairer({required String code, required String cleClinique, required String agent}) async {
    if (refuserReappairage != null) throw refuserReappairage!;
    reappairage = {'code': code, 'cle': cleClinique, 'agent': agent};
    serviceCourant = svc; // le nouveau code nomme le service ; la mère le renvoie par la bienvenue
    etat.value = const EtatMobile(appaire: true, horsLigne: false);
  }
}

Future<FauxMoteurSynchro> ouvrir(WidgetTester t, {String service = '', EtatMobile? etat}) async {
  t.view.physicalSize = const Size(800, 2600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final m = FauxMoteurSynchro(service: service)..profil = ProfilMobile.soignant;
  if (etat != null) m.etat.value = etat;
  await t.pumpWidget(SighMobile(moteur: m));
  await t.pumpAndSettle();
  return m;
}

Future<void> ouvrirSynchro(WidgetTester t) async {
  await t.tap(find.byKey(const Key('ouvrir-synchro')));
  await t.pumpAndSettle();
}

void main() {
  group('écran « Synchronisation »', () {
    testWidgets('dit la dernière synchronisation réussie datée, ce qui attend, l\'erreur SANS jargon, le canal, la publication et le protocole', (t) async {
      await ouvrir(t,
          service: svc,
          etat: EtatMobile(
              appaire: true,
              horsLigne: true,
              enAttente: 3,
              aTraiter: 1,
              derniereSyncLe: instant.subtract(const Duration(minutes: 12)),
              derniereErreur: 'reseau',
              protocole: 1,
              suspendueLe: instant.subtract(const Duration(hours: 2))));
      await ouvrirSynchro(t);
      expect(find.textContaining('Dernière synchronisation réussie : '), findsOneWidget);
      expect(find.textContaining('il y a 12 min'), findsOneWidget);
      expect(find.text('3 éléments en attente d’envoi : ils sont gardés sur le téléphone et partiront dès que la clinique répond.'), findsOneWidget);
      expect(find.textContaining('1 refus de la clinique à traiter'), findsOneWidget);
      final erreur = t.widget<Text>(find.byKey(const Key('synchro-erreur'))).data!;
      expect(erreur, contains('injoignable'));
      expect(erreur, isNot(contains('reseau')), reason: 'jamais un code brut');
      expect(find.textContaining('hors ligne'), findsOneWidget);
      expect(find.textContaining('Publication vers les téléphones : suspendue par la clinique'), findsOneWidget);
      expect(find.text('Version du protocole : 1'), findsOneWidget);
    });

    testWidgets('MESSAGE DÉDIÉ (24/11/2026) : relais injoignable, mère coupée, clé tournée, révoqué, à réappairer : un texte et un geste DISTINCTS à l’écran, jamais un code brut', (t) async {
      final vus = <String>{};
      for (final code in [mobErrRelaisInjoignable, mobErrMereSilencieuse, mobErrCleTournee, mobErrRevoque, mobErrAReappairer]) {
        final m = await ouvrir(t, service: svc, etat: EtatMobile(appaire: true, horsLigne: code == mobErrRelaisInjoignable, derniereErreur: code, protocole: 1, nouveauRelais: code == mobErrAReappairer ? 'https://nouveau.exemple.bj' : null));
        await ouvrirSynchro(t);
        final texte = t.widget<Text>(find.byKey(const Key('synchro-erreur'))).data!;
        final geste = t.widget<Text>(find.byKey(const Key('synchro-geste'))).data!;
        expect(texte, mobTexteErreurSync(code));
        expect(geste, 'À faire : ${mobGesteErreurSync(code)}');
        expect('$texte $geste', isNot(contains(code)), reason: 'jamais un code brut ($code)');
        vus.add(texte);
        final saisir = find.byKey(const Key('synchro-saisir-nouveau-code'));
        expect(saisir, code == mobErrAReappairer || code == mobErrCleTournee ? findsOneWidget : findsNothing, reason: 'le bouton de réappairage n’apparaît que là où il sert ($code)');
        if (code == mobErrAReappairer) expect(find.text('Adresse du nouveau relais : https://nouveau.exemple.bj'), findsOneWidget);
        expect(m.etat.value.derniereErreur, code);
        await t.pumpWidget(const SizedBox());
      }
      expect(vus.length, 5, reason: 'cinq cas, cinq messages');
    });

    testWidgets('une rotation de clé SUIVIE se dit sans alarme (rien à faire)', (t) async {
      await ouvrir(t, service: svc, etat: EtatMobile(appaire: true, horsLigne: false, protocole: 1, cleTourneeLe: instant));
      await ouvrirSynchro(t);
      expect(find.byKey(const Key('synchro-cle-tournee')), findsOneWidget);
      expect(find.textContaining('rien à faire'), findsOneWidget);
      expect(find.text('Aucune erreur à signaler.'), findsOneWidget);
    });

    testWidgets('sans synchronisation réussie, sans attente ni erreur : il le dit ; « Synchroniser maintenant » lance un tour et la date apparaît', (t) async {
      final m = await ouvrir(t, service: svc, etat: const EtatMobile(appaire: true, horsLigne: true));
      await ouvrirSynchro(t);
      expect(find.textContaining('Aucune synchronisation réussie'), findsOneWidget);
      expect(find.textContaining('Rien n’attend'), findsOneWidget);
      expect(find.text('Aucune erreur à signaler.'), findsOneWidget);
      expect(find.textContaining('Publication vers les téléphones : ouverte'), findsOneWidget);
      expect(find.textContaining('pas encore connue'), findsOneWidget);
      expect(t.getSize(find.byKey(const Key('synchroniser-maintenant'))).height, greaterThanOrEqualTo(48));
      await t.tap(find.byKey(const Key('synchroniser-maintenant')));
      await t.pumpAndSettle();
      expect(m.synchronisations, 1);
      expect(find.textContaining('Dernière synchronisation réussie : '), findsOneWidget);
      expect(find.textContaining('il y a 0 min'), findsOneWidget);
      expect(find.textContaining('connecté'), findsOneWidget);
    });

    testWidgets('un téléphone suspendu ne propose pas de synchroniser', (t) async {
      await ouvrir(t, service: svc, etat: const EtatMobile(appaire: true, suspendu: true));
      await ouvrirSynchro(t);
      expect(t.widget<FilledButton>(find.byKey(const Key('synchroniser-maintenant'))).onPressed, isNull);
      expect(find.textContaining('suspendu par la clinique'), findsOneWidget);
    });

    test('tous les profils du téléphone ouvrent l\'écran (le téléphone de la Direction compris) : c\'est la source de navigation du logiciel', () {
      for (final p in ['soignant', 'medecin', 'sagefemme', 'reception', mobProfilDirection]) {
        expect(mobEcranOuvertAuProfil(p, 'sync'), isTrue, reason: p);
      }
      expect(mobEcransHorsMatrice, contains('sync'), reason: 'l\'appareil lui-même : la matrice ne le gouverne pas');
    });
  });

  group('réappairage', () {
    testWidgets('un téléphone appairé SANS service le dit à l\'ouverture ; « Mon service » est absent, le reste fonctionne', (t) async {
      await ouvrir(t, service: '');
      expect(find.byKey(const Key('reappairage-requis')), findsOneWidget);
      expect(find.text('Cet appareil doit être réapparié : demandez un nouveau code qui nomme votre service.'), findsOneWidget);
      expect(find.text(mobExplicationSansService), findsOneWidget, reason: 'essai du 25/11/2026 : le téléphone dit ce qui marche encore et ce qui manque');
      expect(find.byKey(const Key('saisir-nouveau-code')), findsOneWidget);
      expect(find.byKey(const Key('onglet-mon-service')), findsNothing);
      expect(find.byKey(const Key('onglet-dossiers')), findsOneWidget, reason: 'les autres fonctions restent');
      expect(find.byKey(const Key('ouvrir-reglages')), findsOneWidget);
    });

    testWidgets('un téléphone qui a son service n\'a aucun message et voit « Mon service »', (t) async {
      await ouvrir(t, service: svc);
      expect(find.byKey(const Key('reappairage-requis')), findsNothing);
      expect(find.byKey(const Key('onglet-mon-service')), findsOneWidget);
    });

    testWidgets('le bouton ouvre la saisie du nouveau code (nom d\'appairage proposé) ; une fois réapparié, le message disparaît et « Mon service » revient', (t) async {
      final m = await ouvrir(t, service: '');
      await t.tap(find.byKey(const Key('saisir-nouveau-code')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('reappairage-titre')), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Réapparier ce téléphone'), findsOneWidget);
      expect(t.widget<TextField>(find.byKey(const Key('agent'))).controller!.text, 'Awa K.', reason: 'le nom d\'appairage est proposé : l\'exécutant est retrouvé par lui');
      await t.enterText(find.byKey(const Key('code')), 'abcd2345');
      await t.enterText(find.byKey(const Key('cle')), 'cle-clinique');
      await t.tap(find.byKey(const Key('appairer')));
      await t.pumpAndSettle();
      expect(m.reappairage, {'code': 'ABCD2345', 'cle': 'cle-clinique', 'agent': 'Awa K.'});
      expect(find.byKey(const Key('reappairage-requis')), findsNothing);
      expect(find.byKey(const Key('onglet-mon-service')), findsOneWidget);
    });

    testWidgets('ESSAI DU 25/11/2026 : le TEXTE DU QR collé remplit le code et la clé exacte (aucun lecteur de QR dans l’application) ; un autre texte ne remplit rien', (t) async {
      final m = await ouvrir(t, service: '');
      await t.tap(find.byKey(const Key('saisir-nouveau-code')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('texte-qr')), 'n’importe quoi');
      await t.pump();
      expect(t.widget<Text>(find.byKey(const Key('texte-qr-lu'))).data, contains('pas un QR d’appairage'));
      expect(t.widget<TextField>(find.byKey(const Key('code'))).controller!.text, isEmpty);
      await t.enterText(find.byKey(const Key('texte-qr')), mobTexteQrAppairage(code: 'abcd2345', cle: 'Il1O 0oQ+ xyz=', relais: 'https://relais.exemple.bj'));
      await t.pump();
      expect(t.widget<TextField>(find.byKey(const Key('code'))).controller!.text, 'ABCD2345');
      expect(t.widget<TextField>(find.byKey(const Key('cle'))).controller!.text, 'Il1O0oQ+xyz=');
      await t.tap(find.byKey(const Key('appairer')));
      await t.pumpAndSettle();
      expect(m.reappairage, {'code': 'ABCD2345', 'cle': 'Il1O0oQ+xyz=', 'agent': 'Awa K.'});
    });

    testWidgets('une clé recopiée par groupes de 4 : les espaces ne font pas partie de la clé', (t) async {
      final m = await ouvrir(t, service: '');
      await t.tap(find.byKey(const Key('saisir-nouveau-code')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('code')), 'ABCD2345');
      await t.enterText(find.byKey(const Key('cle')), 'Il1O 0oQ+ xyz=');
      await t.tap(find.byKey(const Key('appairer')));
      await t.pumpAndSettle();
      expect(m.reappairage?['cle'], 'Il1O0oQ+xyz=');
    });

    testWidgets('un code refusé : la phrase se lit sans jargon, rien ne change (le message reste)', (t) async {
      final m = await ouvrir(t, service: '');
      m.refuserReappairage = mobRefusReappairage('code_expire');
      await t.tap(find.byKey(const Key('saisir-nouveau-code')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('code')), 'ABCD2345');
      await t.enterText(find.byKey(const Key('cle')), 'cle-clinique');
      await t.tap(find.byKey(const Key('appairer')));
      await t.pumpAndSettle();
      final texte = t.widget<Text>(find.byKey(const Key('erreur'))).data!;
      expect(texte, contains('pas valable'));
      expect(texte, isNot(contains('code_expire')));
      expect(m.reappairage, isNull);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(find.byKey(const Key('reappairage-requis')), findsOneWidget);
    });
  });

  testWidgets('EXECUTANT_INCONNU se lit sans jargon sur « Mon service » : « Votre nom d\'appairage ne correspond à aucun agent : contactez l\'administrateur »', (t) async {
    final ch = hosChambres.firstWhere((c) => c.aile == svc);
    final vue = mobDecoderMonService(mobConstruireMonService(
        service: svc,
        patients: hosPosteSoins(
            admissions: [
              {'id': 'ADM1', 'statut': 'en_cours', 'lit': '${ch.code} LIT1', 'chambre': ch.code, 'patientId': 'P1', 'patient': 'ZANTCHEDE Kadidja', 'patientCode': 'CBG/1/26'}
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
            administrations: [
              {'id': 'AD0', 'statut': 'actif', 'prescriptionId': 'PR1', 'ligneIndex': 0, 'secteur': 'salle_soins'}
            ],
            maintenant: DateTime.now()),
        maintenant: DateTime.now().toUtc().subtract(const Duration(minutes: 5)),
        constantePerimeeHeures: 4));
    t.view.physicalSize = const Size(800, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final m = FauxMoteurSynchro(service: svc)..profil = ProfilMobile.soignant;
    m.monService.value = VueServiceRecue(vue: vue, recuLe: instant);
    m.depotsService.value = {
      'PR1|0': mobDepotServiceLire({'etat': 'refusee', 'resultatCode': 'EXECUTANT_INCONNU', 'resultatMotif': 'texte technique de la mère', 'resultatGeste': 'x'})
    };
    await t.pumpWidget(SighMobile(moteur: m));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('onglet-mon-service')));
    await t.pumpAndSettle();
    expect(find.textContaining('votre nom d’appairage ne correspond à aucun agent : contactez l’administrateur'), findsOneWidget);
    expect(find.textContaining('texte technique de la mère'), findsNothing);
  });
}
