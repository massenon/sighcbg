import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_clinique.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/graine_editeur_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/core/etat_installation.dart';
import 'package:sigh_poste/core/identifiants.dart';
import 'package:sigh_poste/core/parametres_poste.dart';
import 'package:sigh_poste/core/profil_poste.dart';
import 'package:sigh_poste/core/service_installation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/mere/activation.dart' show ActivationRefusee;
import 'package:sigh_poste/modules/auth/acc_session.dart';
import 'package:sigh_poste/modules/auth/ins_modale.dart' show ecransConfigurationsInstallation;

import 'aide_polices.dart';

/// PLAN étapes 3 et 4, côté ÉCRAN : l'accueil à deux choix, la création du premier compte, le code de secours et la récupération.
typedef M = Map<String, Object?>;
List<M> jeu(String nom) => [for (final x in (jsonDecode(File('test/fixtures/jeu_reference/$nom.json').readAsStringSync()) as List)) (x as Map).cast<String, Object?>()];

final donnees = DonneesNavigation.depuisDossier();
final auj = DateTime(2026, 11, 2, 9);
const secret = 'Clinique#Parakou26';

Magasin poste() => Magasin({
      'audit': const <M>[],
      'utilisateurs': jeu('utilisateurs'),
      'rbac': jeu('rbac'),
      'tentativesConnexion': const <M>[],
      'personnel': jeu('personnel'),
      'soignants': jeu('soignants'),
      'rolesBase': jeu('rolesBase'),
      'support': const <M>[],
    }, 'POSTE');

Future<void> monter(WidgetTester t, Magasin m, SessionPoste s) async {
  t.view.physicalSize = const Size(1600, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(
      key: UniqueKey(),
      donnees: donnees,
      config: ConfigPoste(mode: ModePoste.fileul, role: 'reception'),
      magasin: m,
      session: s,
      horloge: () => auj));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> saisir(WidgetTester t, String cle, String texte) async {
  await t.enterText(find.byKey(Key(cle)), texte);
  await t.pump();
}

/// Saisit (réglages datés, valeurs d'essai fictives) les coordonnées de l'éditeur : le nom, et un moyen de contact.
void _saisirEditeur({required bool nom, required bool contact}) {
  final valeurs = {if (nom) 'support.editeurAuteur': 'Éditeur d’essai', if (contact) 'support.editeurEmails': 'editeur@exemple.test'};
  ListesReference.brancher(() => [
        for (final e in valeurs.entries)
          Parametre(
                  cle: e.key,
                  famille: definitionDeParametre(e.key)!.famille,
                  type: definitionDeParametre(e.key)!.type,
                  valeur: e.value,
                  defaut: definitionDeParametre(e.key)!.defaut,
                  dateEffet: '2000-01-01',
                  version: 1,
                  auteur: 'Test',
                  motif: 'essai',
                  creeLe: '2000-01-01T00:00:00.000')
              .toJson()
      ]);
  addTearDown(ListesReference.debrancher);
}

Future<void> toucher(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
}

Future<void> calculer(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await t.pump(const Duration(milliseconds: 50));
  }
  await t.pump(const Duration(milliseconds: 500));
}

Future<void> fin(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 10));
  ToastsSigh.viderPourTests();
}

Future<Magasin> posteNeuf(WidgetTester t) async {
  final m = poste();
  await t.runAsync(() => ServiceInstallation.de(m).attacher(StockageMemoire(), const ParametresPoste(uuidPoste: 'u')));
  return m;
}

void main() {
  setUpAll(() async {
    await chargerPolices();
    ServiceIdentifiants.parametres = AccParametresHachage.tests;
  });
  tearDown(ToastsSigh.viderPourTests);

  testWidgets('un poste neuf propose les deux chemins, et pas la connexion', (t) async {
    final m = await posteNeuf(t);
    await monter(t, m, SessionPoste(exigeConnexion: true, horloge: () => auj));
    expect(find.text('Installation du poste'), findsOneWidget);
    expect(find.byKey(const Key('ins:premiere')), findsOneWidget);
    expect(find.byKey(const Key('ins:rejoindre')), findsOneWidget);
    expect(find.byKey(const Key('acces:identifiant')), findsNothing);
    await fin(t);
  });

  testWidgets('sans service attaché (tests, SIGH_ASSISTANT=non) : la connexion, comme avant', (t) async {
    await monter(t, poste(), SessionPoste(exigeConnexion: true, horloge: () => auj));
    expect(find.byKey(const Key('acces:identifiant')), findsOneWidget);
    expect(find.text('Installation du poste'), findsNothing);
    await fin(t);
  });

  testWidgets('première installation : refus nommé, puis compte créé, code de secours, et la suite exige la case', (t) async {
    final m = await posteNeuf(t);
    final s = SessionPoste(exigeConnexion: true, horloge: () => auj);
    await monter(t, m, s);
    await toucher(t, find.byKey(const Key('ins:premiere')));
    expect(find.text('Créer l’administrateur'), findsOneWidget);
    await saisir(t, 'ins:nom', 'AGBUZIA Kiafour');
    await saisir(t, 'ins:identifiant', 'k.agbuzia');
    await saisir(t, 'ins:motdepasse', secret);
    await saisir(t, 'ins:confirmation', 'Autre#Chose2026');
    await toucher(t, find.byKey(const Key('ins:creer')));
    await calculer(t);
    expect(find.textContaining('ne correspondent pas'), findsOneWidget);
    expect(m.collection('identifiants').toutes, isEmpty, reason: 'rien n’est écrit sur un refus');

    await saisir(t, 'ins:confirmation', secret);
    await toucher(t, find.byKey(const Key('ins:creer')));
    await calculer(t);
    expect(find.text('Votre code de secours'), findsOneWidget);
    final code = (t.widget(find.byKey(const Key('ins:code'))) as Container).child as SelectableText;
    expect(accCodeSecoursBienForme(code.data!), isTrue);
    expect(find.textContaining('aucun chemin d’urgence'), findsWidgets);
    expect(s.etat, EtatSession.deconnectee, reason: 'la session ne s’ouvre pas avant la confirmation');

    // Sans la case, le bouton ne fait rien.
    await toucher(t, find.byKey(const Key('ins:suite')));
    expect(s.etat, EtatSession.deconnectee);
    await toucher(t, find.byKey(const Key('ins:range')));
    await toucher(t, find.byKey(const Key('ins:suite')));
    expect(s.etat, EtatSession.connectee);
    expect(s.role, 'admin');
    expect(s.compte!.identifiant, 'k.agbuzia');
    expect(ServiceInstallation.de(m).etat.phase, PhaseInstallation.enCours);
    await fin(t);
  });

  testWidgets('récupération : depuis la connexion, le bon code remplace le mot de passe et un nouveau code s’affiche', (t) async {
    final m = poste();
    late String code;
    late String id;
    await t.runAsync(() async {
      final s = ServiceInstallation.de(m);
      await s.attacher(StockageMemoire(), const ParametresPoste(uuidPoste: 'u'));
      final r = await s.creerPremierAdministrateur(identifiant: 'k.agbuzia', nom: 'AGBUZIA Kiafour', motDePasse: secret, confirmation: secret, maintenant: auj);
      code = r.codeSecours!;
      id = '${r.compte!.agent?.utilisateurId ?? ''}';
    });
    final s = SessionPoste(exigeConnexion: true, horloge: () => auj);
    await monter(t, m, s);
    expect(find.byKey(const Key('acces:identifiant')), findsOneWidget, reason: 'un compte existe : la connexion');
    await toucher(t, find.text('J’ai perdu mon mot de passe administrateur'));
    expect(find.text('Mot de passe administrateur perdu'), findsOneWidget);
    // Le cadre bleu clair à la clé (icône seule, pleine largeur) est retiré (Direction, 24/11/2026).
    expect(find.descendant(of: find.byKey(const Key('acces:carte')), matching: find.byWidgetPredicate((w) => w is Icon && w.size == 24)), findsNothing);

    await saisir(t, 'sec:identifiant', 'k.agbuzia');
    await saisir(t, 'sec:code', 'AAAAA-BBBBB-CCCCC-DDDDD-EEEEE');
    await saisir(t, 'sec:motdepasse', 'Nouveau#Mot2Passe9');
    await saisir(t, 'sec:confirmation', 'Nouveau#Mot2Passe9');
    await toucher(t, find.byKey(const Key('sec:valider')));
    await calculer(t);
    expect(find.text(accMessageSecoursRefus), findsOneWidget);

    await saisir(t, 'sec:code', code);
    await toucher(t, find.byKey(const Key('sec:valider')));
    await calculer(t);
    expect(find.text('Mot de passe remplacé'), findsOneWidget);
    final nouveau = ((t.widget(find.byKey(const Key('sec:code'))) as Container).child as SelectableText).data!;
    expect(nouveau, isNot(code));
    final ok = await t.runAsync(() => ServiceIdentifiants.de(m).motDePasseActuel(
        '${m.collection('utilisateurs').toutes.firstWhere((u) => u['identifiant'] == 'k.agbuzia')['id']}', 'Nouveau#Mot2Passe9'));
    expect(ok, isTrue, reason: id);
    await fin(t);
  });

  mainModale();
  mainRejoindre();
}

/// PLAN étapes 6 à 8 : la modale « Configurations à faire », l'activation de la mère (reportable), la clôture qui exige un second administrateur.
Future<(Magasin, SessionPoste, ServiceInstallation)> installeEtConnecte(WidgetTester t) async {
  final m = await posteNeuf(t);
  final s = SessionPoste(exigeConnexion: true, horloge: () => auj);
  await monter(t, m, s);
  await toucher(t, find.byKey(const Key('ins:premiere')));
  await saisir(t, 'ins:nom', 'AGBUZIA Kiafour');
  await saisir(t, 'ins:identifiant', 'k.agbuzia');
  await saisir(t, 'ins:motdepasse', secret);
  await saisir(t, 'ins:confirmation', secret);
  await toucher(t, find.byKey(const Key('ins:creer')));
  await calculer(t);
  await toucher(t, find.byKey(const Key('ins:range')));
  await toucher(t, find.byKey(const Key('ins:suite')));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 200));
  }
  return (m, s, ServiceInstallation.de(m));
}

void mainModale() {
  group('modale « Configurations à faire »', () {
    testWidgets('elle s’ouvre seule sur le tableau de bord de l’administrateur, avec la pastille de la barre', (t) async {
      final (_, s, _) = await installeEtConnecte(t);
      expect(s.etat, EtatSession.connectee);
      expect(find.text('Configurations à faire avant l’utilisation'), findsOneWidget);
      expect(find.byKey(const Key('ins:progression')), findsOneWidget);
      expect(find.textContaining('0 étape(s) faite(s) sur 4'), findsOneWidget);
      await toucher(t, find.byKey(const Key('ins:modale-fermer')));
      expect(find.text('Configurations à faire avant l’utilisation'), findsNothing);
      expect(find.byKey(const Key('barre-installation')), findsOneWidget, reason: 'la pastille rouvre la modale');
      await toucher(t, find.byKey(const Key('barre-installation')));
      expect(find.text('Configurations à faire avant l’utilisation'), findsOneWidget);
      await fin(t);
    });

    Future<void> champ(WidgetTester t, String nom, String texte) async {
      await t.enterText(find.descendant(of: find.byKey(Key('kit:champ:$nom')), matching: find.byType(TextField)), texte);
      await t.pump();
    }

    Future<void> remplirActivation(WidgetTester t) async {
      await toucher(t, find.byKey(const Key('ins:activer')));
      await champ(t, 'relais', 'https://relais.exemple.bj');
      await champ(t, 'secret', 'secret-de-la-mere');
      await champ(t, 'cle', 'cle-de-clinique-0123456789');
      await toucher(t, find.byKey(const Key('ins:activer-valider')));
      for (var i = 0; i < 3; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('ADRESSE DU RELAIS PRÉREMPLIE (25/11/2026, graine FICTIVE) : proposée par la graine si rien n’est réglé, modifiable ; jamais si une adresse est déjà réglée', (t) async {
      final dossier = Directory.systemTemp.createTempSync('graine-relais-');
      File('${dossier.path}/$accFichierGraineEditeur').writeAsStringSync(jsonEncode({'relais': 'https://relais.exemple.bj'}));
      GraineEditeurPoste.dossierExecutable = dossier.path;
      final avant = ConfigCliniquePoste.valeur.value;
      ConfigCliniquePoste.valeur.value = const ConfigClinique();
      addTearDown(() {
        GraineEditeurPoste.dossierExecutable = null;
        ConfigCliniquePoste.valeur.value = avant;
        dossier.deleteSync(recursive: true);
      });
      String saisie() => (t.widget(find.descendant(of: find.byKey(const Key('kit:champ:relais')), matching: find.byType(TextField))) as TextField).controller!.text;
      await installeEtConnecte(t);
      await toucher(t, find.byKey(const Key('ins:activer')));
      expect(saisie(), 'relais.exemple.bj', reason: 'la graine propose l’adresse, sans « https:// »');
      await champ(t, 'relais', 'autre.exemple.bj');
      expect(saisie(), 'autre.exemple.bj', reason: 'le champ reste modifiable');
      await fin(t);

      // Une adresse déjà réglée (installateur /RELAIS, config-clinique.json ou activation) : elle préremplit le champ, la graine ne propose rien d'autre.
      ConfigCliniquePoste.valeur.value = const ConfigClinique(relais: 'https://deja.exemple.bj');
      await installeEtConnecte(t);
      await toucher(t, find.byKey(const Key('ins:activer')));
      expect(saisie(), 'deja.exemple.bj');
      await fin(t);
    });

    testWidgets('les étapes B, C, D sont verrouillées avec leur motif tant que la mère n’est pas réglée ; l’activation échoue en le disant, puis se reporte', (t) async {
      final (_, _, service) = await installeEtConnecte(t);
      for (final id in ['configurations', 'comptes', 'appairages']) {
        expect((t.widget(find.byKey(Key('ins:motif-$id'))) as Text).data, contains('Activer d’abord la mère'));
        expect(find.byKey(Key('ins:verifier-cfg-entetes')), findsNothing, reason: 'une étape verrouillée n’offre aucune commande');
      }
      service.activerMere = ({required relais, required secretMere, required cleClinique, nomPoste, remplacer = false, confirmation}) async =>
          throw ActivationRefusee('relais_injoignable', 'Le relais n’a pas répondu : l’activation exige de le joindre.');
      await remplirActivation(t);
      expect(find.byKey(const Key('ins:erreur-activation')), findsOneWidget);
      expect(find.textContaining('Le relais n’a pas répondu'), findsOneWidget);
      expect(service.etat.etat('mere'), EtapeEtat.aFaire, reason: 'un échec ne marque rien');
      await toucher(t, find.byKey(const Key('ins:reporter')));
      expect(service.etat.etat('mere'), EtapeEtat.reportee);
      expect(find.byKey(const Key('ins:verifier-cfg-entetes')), findsOneWidget, reason: 'reportée, la mère déverrouille les autres étapes');
      // Le BANDEAU de l'étape 2 tant que la mère n'est que reportée (décision de l'utilisateur du 10/12/2026).
      expect(find.descendant(of: find.byKey(const Key('ins:etape-configurations')), matching: find.byKey(const Key('ins:avertissement-configurations'))), findsOneWidget);
      expect(find.text(EtatInstallation.avertissementMereReportee), findsOneWidget);
      await fin(t);
    });

    testWidgets('REMPLACEMENT DE LA MÈRE dans « Activer la mère » : offert seulement pour une ancienne mère silencieuse, avec la saisie de son nom ; une mère vivante : refus nommé, rien d’offert', (t) async {
      final (_, _, service) = await installeEtConnecte(t);
      var silencieuse = false;
      final appels = <String>[];
      service.activerMere = ({required relais, required secretMere, required cleClinique, nomPoste, remplacer = false, confirmation}) async {
        appels.add('remplacer=$remplacer confirmation=$confirmation');
        if (remplacer && confirmation == 'Ancien serveur') return;
        throw ActivationRefusee('mere_deja_active', 'Une mère est déjà active : « Ancien serveur ».',
            geste: silencieuse ? 'La remplacer en saisissant son nom' : 'Arrêter d’abord l’ancienne mère', etiquetteActuelle: 'Ancien serveur', silencieuse: silencieuse);
      };
      await remplirActivation(t);
      expect(find.textContaining('mere_deja_active'), findsOneWidget, reason: 'le refus est nommé (code, motif, geste)');
      expect(find.textContaining('Arrêter d’abord l’ancienne mère'), findsOneWidget);
      expect(find.byKey(const Key('ins:remplacer-mere')), findsNothing, reason: 'une mère vivante ne se remplace pas');
      silencieuse = true;
      await toucher(t, find.byKey(const Key('ins:activer-valider')));
      for (var i = 0; i < 3; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      await toucher(t, find.byKey(const Key('ins:remplacer-mere')));
      await t.enterText(find.byKey(const Key('ins:remplacer-confirmation')), 'Mauvais nom');
      await toucher(t, find.byKey(const Key('ins:remplacer-valider')));
      expect(find.byKey(const Key('ins:remplacer-erreur')), findsOneWidget);
      expect(appels.where((a) => a.startsWith('remplacer=true')), isEmpty, reason: 'un nom faux ne part pas');
      await t.enterText(find.byKey(const Key('ins:remplacer-confirmation')), 'Ancien serveur');
      await toucher(t, find.byKey(const Key('ins:remplacer-valider')));
      for (var i = 0; i < 3; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(appels.last, 'remplacer=true confirmation=Ancien serveur');
      expect(service.etat.etat('mere'), EtapeEtat.faite);
      await fin(t);
    });

    testWidgets('l’activation réussie marque l’étape et passe par le geste réel du poste', (t) async {
      final (_, _, service) = await installeEtConnecte(t);
      Map<String, String?>? recu;
      service.activerMere = ({required relais, required secretMere, required cleClinique, nomPoste, remplacer = false, confirmation}) async =>
          recu = {'relais': relais, 'secret': secretMere, 'cle': cleClinique};
      await remplirActivation(t);
      expect(recu!['relais'], 'https://relais.exemple.bj');
      expect(service.etat.etat('mere'), EtapeEtat.faite);
      expect(find.text('La mère est activée.'), findsOneWidget);
      await fin(t);
    });

    testWidgets('la clôture exige les quatre étapes ET un second administrateur ; une fois close, la pastille disparaît et le dernier administrateur ne s’archive plus', (t) async {
      final (m, _, service) = await installeEtConnecte(t);
      service.activerMere = ({required relais, required secretMere, required cleClinique, nomPoste, remplacer = false, confirmation}) async {};
      await remplirActivation(t);
      expect((t.widget(find.byKey(const Key('ins:cloturer'))) as BoutonSigh).onPressed, isNull, reason: 'il reste des étapes');
      expect(find.textContaining('second administrateur est obligatoire'), findsOneWidget);
      // Les étapes se DÉTECTENT : configurations (écrites ou vérifiées), appairages (un appareil connu de la mère) ; les comptes, quand le second administrateur existe.
      service.compterAppareils = () async => 2;
      for (final (id, _) in ecransConfigurationsInstallation) {
        if (id == 'cfg-fiscalite' || id == 'cfg-comptabilite') continue; // ces deux lignes ne se « vérifient » pas : elles se VALIDENT
        if (id == 'cfg-systeme') continue; // les coordonnées de l'éditeur se SAISISSENT : « Rien à changer » n'existe pas pour elles
        await toucher(t, find.byKey(Key('ins:verifier-$id')));
      }
      // Tant que le nom et un moyen de contact de l'éditeur ne sont pas saisis, la ligne dit « À saisir » et l'étape ne se termine pas.
      expect(find.byKey(const Key('ins:a-saisir-cfg-systeme')), findsOneWidget);
      expect(find.byKey(const Key('ins:verifier-cfg-systeme')), findsNothing);
      for (final nom in ['identiteLegale', 'obligationsFiscales']) {
        if (m.collection(nom).actives.isEmpty) m.collection(nom).inserer({'valideLe': '2026-11-06', 'validePar': 'test'}, prefixe: nom == 'identiteLegale' ? 'IDL' : 'OBF');
        for (final f in m.collection(nom).actives) {
          m.collection(nom).mettreAJour(f['id'], {'valideLe': '2026-11-06', 'validePar': 'test'}, journaliser: false);
        }
      }
      await t.runAsync(() => service.detecter());
      expect(service.etat.etat('configurations'), EtapeEtat.aFaire, reason: 'les coordonnées de l’éditeur ne sont pas saisies');
      _saisirEditeur(nom: true, contact: false);
      await t.runAsync(() => service.detecter());
      expect(service.etat.etat('configurations'), EtapeEtat.aFaire, reason: 'le nom seul ne suffit pas');
      _saisirEditeur(nom: true, contact: true);
      for (final nom in ['identiteLegale', 'obligationsFiscales']) {
        if (m.collection(nom).actives.isEmpty) m.collection(nom).inserer({'valideLe': '2026-11-06', 'validePar': 'test'}, prefixe: nom == 'identiteLegale' ? 'IDL' : 'OBF');
        for (final f in m.collection(nom).actives) {
          m.collection(nom).mettreAJour(f['id'], {'valideLe': '2026-11-06', 'validePar': 'test'}, journaliser: false);
        }
      }
      await t.runAsync(() => service.detecter());
      await t.pump(const Duration(milliseconds: 300));
      expect(service.etat.etat('configurations'), EtapeEtat.faite, reason: 'sept écrans vérifiés : l’étape se termine toute seule');
      expect(service.etat.etat('appairages'), EtapeEtat.faite, reason: 'deux appareils appairés détectés');
      expect(service.etat.etat('comptes'), EtapeEtat.aFaire, reason: 'un seul administrateur');
      expect(find.byKey(const Key('ins:fait-comptes')), findsNothing, reason: 'plus rien à cocher');
      expect(find.byKey(const Key('ins:refus-cloture')), findsOneWidget);
      expect(find.textContaining('second administrateur est obligatoire'), findsOneWidget);
      expect((t.widget(find.byKey(const Key('ins:cloturer'))) as BoutonSigh).onPressed, isNull);

      // Un second administrateur, avec un mot de passe : la clôture s'ouvre.
      m.collection('utilisateurs').inserer({'id': 'USR900', 'statut': 'actif', 'identifiant': 'a.second', 'nomComplet': 'SECOND Admin', 'role': 'admin'});
      await t.runAsync(() => ServiceIdentifiants.de(m).definir('USR900', secret, par: 'test', doitChanger: false, maintenant: auj));
      await t.runAsync(() => service.detecter());
      await t.pump(const Duration(milliseconds: 100));
      expect(service.etat.etat('comptes'), EtapeEtat.faite, reason: 'deux administrateurs : détecté');
      expect(find.byKey(const Key('ins:refus-cloture')), findsNothing);
      await toucher(t, find.byKey(const Key('ins:cloturer')));
      expect(service.etat.phase, PhaseInstallation.cloturee);
      expect(find.text('L’assistant est clos.'), findsOneWidget);
      expect(m.collection('audit').toutes.map((f) => f['action']), contains('Assistant d’installation clos'));

      // Le moteur refuse d'archiver un administrateur qui laisserait moins de deux administrateurs actifs.
      final premier = m.collection('utilisateurs').toutes.firstWhere((u) => u['identifiant'] == 'k.agbuzia');
      expect(() => m.collection('utilisateurs').archiver(premier['id']), throwsA(isA<EcritureRefusee>()));
      expect(m.collection('utilisateurs').parId(premier['id'])!['statut'], 'actif');
      await toucher(t, find.byKey(const Key('ins:modale-fermer')));
      expect(find.byKey(const Key('barre-installation')), findsNothing, reason: 'l’assistant clos n’a plus de pastille');
      await fin(t);
    });
  });
}

void mainRejoindre() {
  group('rejoindre une clinique', () {
    testWidgets('adresse et code : refus nommés, puis rattachement ; l’écran attend les comptes de la mère', (t) async {
      final m = await posteNeuf(t);
      final service = ServiceInstallation.de(m);
      var appels = 0;
      service.rattacherMoteur = ({required adresse, required code}) async {
        appels++;
        if (code == 'EXPIRE23') throw StateError('code_expire — Ce code a expiré.');
        if (code == 'DEJAUTI2') throw StateError('code_utilise');
        if (adresse.contains('mort')) throw const SocketException('connexion refusée');
      };
      final s = SessionPoste(exigeConnexion: true, horloge: () => auj);
      await monter(t, m, s);
      await toucher(t, find.byKey(const Key('ins:rejoindre')));
      expect(find.text('Rejoindre une clinique'), findsOneWidget);

      await saisir(t, 'rej:adresse', 'nimporte quoi');
      await saisir(t, 'rej:code', 'ABCD2345');
      await toucher(t, find.byKey(const Key('rej:valider')));
      await calculer(t);
      expect(find.textContaining('Adresse invalide'), findsOneWidget);
      expect(appels, 0, reason: 'une adresse invalide ne part pas');

      await saisir(t, 'rej:adresse', 'http://192.168.1.10:9000');
      await saisir(t, 'rej:code', 'expire23');
      await toucher(t, find.byKey(const Key('rej:valider')));
      await calculer(t);
      expect(find.textContaining('a expiré'), findsOneWidget);
      await saisir(t, 'rej:code', 'DEJAUTI2');
      await toucher(t, find.byKey(const Key('rej:valider')));
      await calculer(t);
      expect(find.textContaining('a déjà servi'), findsOneWidget);
      await saisir(t, 'rej:adresse', 'http://mort:9000');
      await saisir(t, 'rej:code', 'ABCD2345');
      await toucher(t, find.byKey(const Key('rej:valider')));
      await calculer(t);
      expect(find.textContaining('n’a pas répondu'), findsOneWidget);
      expect(service.rattache, isFalse, reason: 'aucun échec ne rattache');

      await saisir(t, 'rej:adresse', 'http://192.168.1.10:9000/');
      await saisir(t, 'rej:code', 'ABCD2345');
      await toucher(t, find.byKey(const Key('rej:valider')));
      await calculer(t);
      expect(service.rattache, isTrue);
      expect(service.parametres!.adresseMere, 'http://192.168.1.10:9000', reason: 'l’adresse est rangée sans la barre finale');
      expect(service.etat.phase, PhaseInstallation.cloturee, reason: 'un poste rattaché n’a plus d’assistant à proposer');
      expect(find.text('Réception de la configuration'), findsOneWidget);
      expect((t.widget(find.byKey(const Key('ins:vers-connexion'))) as BoutonSigh).onPressed, isNull, reason: 'pas de compte tant que la mère n’a rien diffusé');

      // La mère diffuse ses comptes : l'écran le voit et ouvre la connexion.
      await t.runAsync(() => ServiceIdentifiants.de(m).definir('USR001', secret, par: 'mère', doitChanger: false, maintenant: auj));
      await t.pump(const Duration(milliseconds: 600));
      await t.pump(const Duration(milliseconds: 600));
      expect(find.text('Poste rattaché'), findsOneWidget);
      await toucher(t, find.byKey(const Key('ins:vers-connexion')));
      expect(find.byKey(const Key('acces:identifiant')), findsOneWidget, reason: 'la connexion, avec les comptes de la clinique');
      expect(appels, 4);
      await fin(t);
    });

    testWidgets('LOT F : par le relais (poste hors du bâtiment) : adresse du RELAIS, code et clé ; refus nommés ; attente de la mère dite, puis « Vérifier de nouveau » rattache', (t) async {
      final m = await posteNeuf(t);
      final service = ServiceInstallation.de(m);
      var validee = false;
      final appels = <String>[];
      service.rattacherParRelaisMoteur = ({required adresse, required code, required cle}) async {
        appels.add('$adresse $code $cle');
        if (cle == 'COURTE') throw StateError('cle_appairage_invalide — clé incomplète');
        if (code == 'COUPE234') throw StateError('code_coupe — coupé au panneau');
        return validee;
      };
      final s = SessionPoste(exigeConnexion: true, horloge: () => auj);
      await monter(t, m, s);
      await toucher(t, find.byKey(const Key('ins:rejoindre')));
      await toucher(t, find.text('Par le relais (Internet)'));
      expect(find.text('Adresse du relais'), findsOneWidget);
      expect(find.byKey(const Key('rej:cle')), findsOneWidget, reason: 'la clé d’appairage se saisit avec le code');

      await saisir(t, 'rej:adresse', 'https://relais.exemple.bj');
      await saisir(t, 'rej:code', 'ABCD2345');
      await saisir(t, 'rej:cle', 'COURTE');
      await toucher(t, find.byKey(const Key('rej:valider')));
      await calculer(t);
      expect(find.textContaining('n’est pas complète'), findsOneWidget);
      await saisir(t, 'rej:code', 'COUPE234');
      await saisir(t, 'rej:cle', 'CLE-ESSAI');
      await toucher(t, find.byKey(const Key('rej:valider')));
      await calculer(t);
      expect(find.textContaining('coupé au panneau du relais'), findsOneWidget);

      // La mère n'a pas encore relevé le relais : ce n'est pas un refus, l'écran le dit et propose de vérifier de nouveau.
      await saisir(t, 'rej:code', 'ABCD2345');
      await toucher(t, find.byKey(const Key('rej:valider')));
      await calculer(t);
      expect(find.byKey(const Key('rej:attente-mere')), findsOneWidget);
      expect(find.text('Vérifier de nouveau'), findsOneWidget);
      expect(service.rattache, isFalse);
      validee = true;
      await toucher(t, find.byKey(const Key('rej:valider')));
      await calculer(t);
      expect(service.rattache, isTrue);
      expect(appels.last, 'https://relais.exemple.bj ABCD2345 CLE-ESSAI');
      expect(find.text('Réception de la configuration'), findsOneWidget);
      await fin(t);
    });

    testWidgets('un CODE DE REPRISE se saisit au même endroit : l’écran dit ce que la mère a repris, et nomme les refus (poste inconnu, déjà repris)', (t) async {
      final m = await posteNeuf(t);
      final service = ServiceInstallation.de(m);
      service.rattacherMoteur = ({required adresse, required code}) async {
        if (code == 'INCONNU1') throw StateError('appareil_inconnu — Le poste à reprendre est inconnu de la mère (ou n’est pas un fileul).');
        if (code == 'DEJAREP1') throw StateError('deja_repris — Ce poste a déjà été repris par un autre poste.');
        if (code == 'REPRISE1') return {'de': 'uuid-ancien-poste-0042', 'plages': 2, 'baux': 1};
        return null;
      };
      final s = SessionPoste(exigeConnexion: true, horloge: () => auj);
      await monter(t, m, s);
      await toucher(t, find.byKey(const Key('ins:rejoindre')));
      expect(find.byKey(const Key('rej:aide-reprise')), findsNothing, reason: 'la note sur le code de reprise est retirée (Direction, 23/11/2026)');
      expect(find.textContaining('15 minutes'), findsNothing, reason: 'la durée de validité est celle de la mère, jamais écrite ici');
      await saisir(t, 'rej:adresse', 'http://192.168.1.10:9000');
      await saisir(t, 'rej:code', 'inconnu1');
      await toucher(t, find.byKey(const Key('rej:valider')));
      await calculer(t);
      expect(find.textContaining('ne connaît pas ce poste'), findsOneWidget);
      expect(service.derniereReprise, isNull);
      await saisir(t, 'rej:code', 'DEJAREP1');
      await toucher(t, find.byKey(const Key('rej:valider')));
      await calculer(t);
      expect(find.textContaining('déjà été repris'), findsOneWidget);
      expect(service.rattache, isFalse);
      await saisir(t, 'rej:code', 'REPRISE1');
      await toucher(t, find.byKey(const Key('rej:valider')));
      await calculer(t);
      expect(service.rattache, isTrue);
      expect(service.derniereReprise?.de, 'uuid-ancien-poste-0042');
      final note = t.widget<NoteSigh>(find.byKey(const Key('rej:reprise-faite'))).texte;
      expect(note, allOf(contains('uuid-ancien-poste-0042'), contains('2 plages de numéros'), contains('1 bail de stock'), contains('révoqué')));
      await fin(t);
    });

    testWidgets('24/11/2026 : le PROFIL fixé par le code est rangé avec le poste et borne ses écrans (un administrateur y voit moins) ; sans profil, le poste n’est pas borné', (t) async {
      final m = await posteNeuf(t);
      final service = ServiceInstallation.de(m);
      service.rattacherMoteur = ({required adresse, required code}) async => null;
      service.lireProfilPoste = () => 'caissier';
      final s = SessionPoste(exigeConnexion: true, horloge: () => auj);
      await monter(t, m, s);
      await toucher(t, find.byKey(const Key('ins:rejoindre')));
      await saisir(t, 'rej:adresse', 'http://192.168.1.10:9000');
      await saisir(t, 'rej:code', 'PROFIL23');
      await toucher(t, find.byKey(const Key('rej:valider')));
      await calculer(t);
      expect(service.profilPoste, 'caissier');
      expect(ProfilPosteCourant.valeur.value, 'caissier');
      final nav = donnees.matrice;
      final borne = nav.borneeAuProfil('caissier');
      expect(borne.ecransVisibles('admin').length, lessThan(nav.ecransVisibles('admin').length));
      expect(nav.ecransVisibles('caissier').containsAll(borne.ecransVisibles('admin')), isTrue);
      ProfilPosteCourant.valeur.value = null;
      await fin(t);
    });

    testWidgets('un appairage ORDINAIRE ne dit rien d’une reprise', (t) async {
      final m = await posteNeuf(t);
      final service = ServiceInstallation.de(m);
      service.rattacherMoteur = ({required adresse, required code}) async => null;
      final s = SessionPoste(exigeConnexion: true, horloge: () => auj);
      await monter(t, m, s);
      await toucher(t, find.byKey(const Key('ins:rejoindre')));
      await saisir(t, 'rej:adresse', 'http://192.168.1.10:9000');
      await saisir(t, 'rej:code', 'ABCD2345');
      await toucher(t, find.byKey(const Key('rej:valider')));
      await calculer(t);
      expect(service.rattache, isTrue);
      expect(service.derniereReprise, isNull);
      expect(find.byKey(const Key('rej:reprise-faite')), findsNothing);
      await fin(t);
    });
  });
}
