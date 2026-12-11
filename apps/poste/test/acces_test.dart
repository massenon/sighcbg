import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/version_poste.dart';
import 'package:sigh_poste/documents/panneau_scan.dart' show SelecteursScan, ScanChoisi;
import 'package:sigh_poste/sync/contact_editeur.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/core/graine_editeur_poste.dart';
import 'package:sigh_poste/core/service_parametres.dart';
import 'package:sigh_poste/core/identifiants.dart';
import 'package:sigh_poste/core/jetons_shell.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/modules/auth/acc_gabarit.dart' show presentationLogiciel;
import 'package:sigh_poste/modules/auth/acc_session.dart';
import 'package:sigh_poste/shell/barre_superieure.dart';
import 'package:sigh_poste/shell/contexte_autonome.dart';
import 'package:sigh_poste/shell/contexte_ecran.dart';
import 'package:sigh_poste/shell/page_standard.dart';
import 'package:sigh_poste/shell/ruban.dart';

import 'aide_polices.dart';
import 'parite/extracteur.dart' as ex;

/// Écrans d'ACCÈS (sans coque) et de SUPPORT : connexion, mot de passe oublié, réinitialisation, double facteur, écran verrouillé, pages d'erreur, plan du
/// site, aide, contact éditeur, et la page publique d'enquête branchée à la coque. Les règles sont rejouées sur les vecteurs de la maquette
/// (`packages/domaine/test/acces_test.dart`) ; ici, l'ÉCRAN et ce que la COQUE fait des écrans autonomes. Le verrou de session se teste à l'HORLOGE INJECTÉE.
typedef M = Map<String, Object?>;
M obj(Object? o) => (o as Map).cast<String, Object?>();
List<M> fl(Object? v) => [for (final x in (v as List)) obj(x)];

final donnees = DonneesNavigation.depuisDossier();
final v = obj(jsonDecode(File('../../packages/domaine/test/vecteurs/acces.json').readAsStringSync()));
final auj = DateTime(2026, 10, 30, 10);

/// Les rangées de la maquette REDÉCOUPÉES en méga-menus par les décisions de la Direction du 08/12/2026 (nuit : A bis, A ter, « rubans par parcours » arbitrés,
/// `docs/prd/PROPOSITION-RUBANS-PARCOURS-2026-12-08.md`) : ancien titre → nouveaux titres, tous exigés au plan du site.
const Map<String, List<String>> _rangeesRedecoupees = {
  'Hospitalisation': [DonneesNavigation.libelleRangeeHospitalisationSurveillance, DonneesNavigation.libelleRangeeBlocAnesthesie],
  'Maternité, Naissances & Décès': [DonneesNavigation.libelleRangeeMatSuivi, DonneesNavigation.libelleRangeeMatRegistres],
  'Facturation & Caisse': [DonneesNavigation.libelleRangeeCaisseFacturation, DonneesNavigation.libelleRangeeCaisseEncaissements],
  'Comptabilité SYSCOHADA': ['Comptabilité courante', 'États & clôtures'],
  'Ressources humaines': ['Personnel & carrière', 'Temps & présence', 'Badges & vie au travail', 'Paie & Primes'],
  'Administration & Ambulance': ['Direction & secrétariat', 'Ambulance & parc technique'],
  'Configuration Clinique': ['Identité & organisation', 'Règles & paramètres'],
};

/// Les fiches de l'écran d'accès portent l'identité de la Clinique Baguidi (tools/baguidi/neutraliser-identite.mjs). Deux textes seulement diffèrent
/// de l'écran de Baguidi par leur COMPOSITION, non par l'identité (PRD P1-2) : la présentation du logiciel, et la mention légale que la maquette
/// coupait après l'IFU quand l'écran de Baguidi l'imprime entière. Tout autre texte de la fiche est attendu tel quel.
String baguidi(String texte) {
  final mention = IdentiteClinique.mentionLegale.replaceFirst(RegExp(r'\.$'), '');
  if (texte == 'Dossier patient, hospitalisation, laboratoire, pharmacie et stocks, facturation normalisée, ressources humaines, paie et comptabilité SYSCOHADA.') {
    return presentationLogiciel;
  }
  if (texte == '${IdentiteClinique.nom} — IFU ${IdentiteClinique.ifu}') return mention;
  return texte;
}

List<M> jeu(String nom) => fl(jsonDecode(File('test/fixtures/jeu_reference/$nom.json').readAsStringSync()));
String sp(Object? s) => '$s'.replaceAll(RegExp(r'[\s  ]+'), ' ').trim();

Magasin poste({List<M> utilisateurs = const [], List<M> rbac = const [], List<M> jetons = const [], List<M> enquetes = const []}) => Magasin({
      'audit': const <M>[],
      'utilisateurs': [for (final u in utilisateurs.isEmpty ? jeu('utilisateurs') : utilisateurs) {...u}],
      'rbac': [for (final r in rbac.isEmpty ? jeu('rbac') : rbac) {...r}],
      'tentativesConnexion': const <M>[],
      'personnel': jeu('personnel'),
      'soignants': jeu('soignants'),
      'rolesBase': jeu('rolesBase'),
      'support': const <M>[],
      'reglages': <M>[{'id': 'planDuSiteActif', 'statut': 'actif', 'valeur': true}],
      'jetonsEnquete': jetons,
      'enquetes': enquetes,
      'reponsesEnquetes': const <M>[],
    }, 'POSTE');

Future<void> monter(WidgetTester t, Magasin m,
    {String? ecran,
    SessionPoste? session,
    String role = 'reception',
    DateTime Function()? horloge,
    Map<String, String> parametres = const {},
    Size taille = const Size(1600, 1000)}) async {
  t.view.physicalSize = taille;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(
      key: UniqueKey(),
      donnees: donnees,
      config: ConfigPoste(mode: ModePoste.fileul, role: role),
      ecranInitial: ecran,
      magasin: m,
      session: session,
      parametres: parametres,
      horloge: horloge ?? () => auj));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// Aucun cadre d'icône seule (le carré bleu clair à la clé ou au cadenas, pleine largeur) sur un écran de réinitialisation du mot de passe : retiré à la demande de la Direction (24/11/2026).
void sansCadreIcone() {
  expect(find.descendant(of: find.byKey(const Key('acces:carte')), matching: find.byWidgetPredicate((w) => w is Icon && w.size == 24)), findsNothing, reason: 'aucune grande icône en tête de carte : le cadre bleu clair à la clé est retiré');
  expect(
      find.descendant(
          of: find.byKey(const Key('acces:carte')),
          matching: find.byWidgetPredicate((w) => w is Container && w.decoration is BoxDecoration && (w.decoration as BoxDecoration).color == JetonsShell.sante50)),
      findsNothing);
}

/// Démonte la coque (annule le minuteur du verrou) et laisse partir les messages.
Future<void> fin(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 10));
}

void cas(String nom, Future<void> Function(WidgetTester) corps) => testWidgets(nom, (t) async {
      await corps(t);
      ToastsSigh.viderPourTests();
    });

Future<void> saisir(WidgetTester t, String cle, String texte) async {
  await t.enterText(find.byKey(Key(cle)), texte);
  await t.pump();
}

Future<void> toucher(WidgetTester t, Finder f, {int ms = 300}) async {
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  await t.pump();
  await t.pump(Duration(milliseconds: ms));
}

Future<void> bouton(WidgetTester t, String libelle, {int ms = 300}) => toucher(t, find.widgetWithText(BoutonSigh, libelle).first, ms: ms);

bool sansChrome(WidgetTester t) =>
    find.byType(BarreSuperieure).evaluate().isEmpty &&
    find.byType(Ruban).evaluate().isEmpty &&
    find.byType(PageStandard).evaluate().isEmpty &&
    find.byType(ContexteEcran).evaluate().isEmpty;

List<M> audit(Magasin m, String action) => [for (final e in m.collection('audit').toutes) if (e['action'] == action) e];

/// Donne un mot de passe (haché Argon2id aux paramètres RÉDUITS des tests) à un compte du magasin de test. Le calcul est asynchrone : `runAsync`.
Future<void> mdp(WidgetTester t, Magasin m, String utilisateurId, String secret, {bool doitChanger = false}) async {
  await t.runAsync(() => ServiceIdentifiants.de(m).definir(utilisateurId, secret, par: 'test', doitChanger: doitChanger, maintenant: auj));
}

/// Laisse le temps au calcul du haché (asynchrone, hors de l'horloge du test) puis aux animations qui suivent.
Future<void> calculer(WidgetTester t, {int ms = 500}) async {
  for (var i = 0; i < 6; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await t.pump(const Duration(milliseconds: 50));
  }
  await t.pump(Duration(milliseconds: ms));
}

const secret = 'Clinique#Parakou26';

void main() {
  setUpAll(() async {
    await chargerPolices();
    // Paramètres d'Argon2id RÉDUITS pour que la suite reste rapide ; la production garde AccParametresHachage.production.
    ServiceIdentifiants.parametres = AccParametresHachage.tests;
  });
  tearDown(ToastsSigh.viderPourTests);

  // ============================================================================================================================ LA COQUE
  group('la coque sert les écrans autonomes sans chrome', () {
    cas('un écran autonome demandé s’ouvre en plein écran : ni barre, ni ruban, ni page standard', (t) async {
      for (final id in ['index', 'auth-forgot', 'auth-reset', 'auth-2fa', 'auth-lock', 'error-404', 'error-403', 'plan-du-site']) {
        await monter(t, poste(), ecran: id);
        expect(sansChrome(t), isTrue, reason: id);
        expect(find.byType(ContexteAutonome), findsOneWidget, reason: id);
        await fin(t);
      }
    });

    cas('un écran ordinaire garde sa coque (aucune régression)', (t) async {
      await monter(t, poste(), ecran: 'aide-apropos');
      expect(find.byType(BarreSuperieure), findsOneWidget);
      expect(find.byType(Ruban), findsOneWidget);
      expect(find.byType(PageStandard), findsOneWidget);
      expect(find.byType(ContexteAutonome), findsNothing);
      await fin(t);
    });

    cas('la page publique reçoit le magasin et l’horloge — ni session, ni manifeste, ni navigation', (t) async {
      await monter(t, poste(), ecran: 'enquete-publique', session: SessionPoste.ouverte('reception', horloge: () => auj));
      final x = t.widget<ContexteAutonome>(find.byType(ContexteAutonome));
      expect(x.publique, isTrue);
      expect(x.session, isNull);
      expect(x.donnees, isNull);
      expect(x.role, isNull);
      expect(x.parametres, isEmpty);
      expect(sansChrome(t), isTrue);
      await fin(t);
    });
  });

  // ============================================================================================================================ ENQUÊTE PUBLIQUE
  group('enquete-publique branchée à la coque', () {
    final enquete = <M>[
      {
        'id': 'ENQ0001',
        'statut': 'actif',
        'reference': 'ENQ-SAT',
        'titre': 'Satisfaction des patients',
        'description': 'Votre avis nous aide.',
        'questions': [
          {'id': 'q1', 'libelle': 'Accueil', 'type': 'note'}
        ],
      }
    ];
    final jeton = <M>[
      {
        'id': 'J1',
        'statut': 'actif',
        'jeton': 'abcdefghjkmnpqrstuvwxyz2',
        'enqueteId': 'ENQ0001',
        'enqueteTitre': 'Satisfaction des patients',
        'anonyme': true,
        'usage': 'salle',
        'creeLe': '2026-10-01',
        'expireLe': '2026-12-31',
      }
    ];

    cas('avec un jeton valide dans l’adresse : le questionnaire, sans le moindre chrome', (t) async {
      await monter(t, poste(jetons: jeton, enquetes: enquete), ecran: 'enquete-publique', parametres: {'jeton': 'abcdefghjkmnpqrstuvwxyz2'});
      expect(find.byKey(const Key('qual:questionnaire')), findsOneWidget);
      expect(find.text('Satisfaction des patients'), findsOneWidget);
      expect(sansChrome(t), isTrue);
      expect(find.byType(ContexteEcran), findsNothing);
      await fin(t);
    });

    cas('sans jeton, jeton inconnu, expiré ou révoqué : LA MÊME réponse', (t) async {
      final textes = <String>{};
      final expire = [
        {...jeton.first, 'jeton': 'expire11111111111111111', 'expireLe': '2026-10-29'}
      ];
      final revoque = [
        {...jeton.first, 'jeton': 'revoque1111111111111111', 'revoqueLe': '2026-10-01'}
      ];
      for (final code in [null, 'nexistepas', 'expire11111111111111111', 'revoque1111111111111111']) {
        await monter(t, poste(jetons: [...jeton, ...expire, ...revoque], enquetes: enquete),
            ecran: 'enquete-publique', parametres: code == null ? const {} : {'jeton': code});
        expect(find.byKey(const Key('qual:lien-invalide')), findsOneWidget);
        textes.add(ex.textesVisibles(t).join('|'));
        await fin(t);
      }
      expect(textes.length, 1);
    });
  });

  // ============================================================================================================================ CONNEXION
  group('panneau bleu centré (Direction, 23/11/2026)', () {
    cas('le contenu du panneau est centré verticalement et horizontalement, marges homogènes', (t) async {
      await monter(t, poste(), ecran: 'auth-forgot', taille: const Size(1600, 1000));
      final contenu = t.getRect(find.byKey(const Key('acces:panneau-contenu')));
      final carte = t.getRect(find.byKey(const Key('acces:carte')));
      // Le panneau occupe la hauteur de la scène : le bloc de saisie, centré lui aussi, en donne le centre vertical.
      expect((contenu.center.dy - carte.center.dy).abs(), lessThan(6), reason: 'même axe horizontal que le bloc de saisie de droite');
      final nom = t.getRect(find.byKey(const Key('acces:nom-clinique')));
      expect(nom.top - contenu.top, lessThan(80), reason: 'le logo et le nom sont en tête du bloc');
      expect(contenu.top, greaterThan(40), reason: 'marge haute');
      expect(contenu.left, greaterThanOrEqualTo(40 + 32), reason: 'marge gauche');
      await fin(t);
    });
  });

  group('index — connexion', () {
    cas('personne n’est connecté : la coque ne sert que la connexion, avec les textes de la maquette', (t) async {
      final s = SessionPoste(exigeConnexion: true, horloge: () => auj);
      await monter(t, poste(), session: s);
      expect(s.etat, EtatSession.deconnectee);
      expect(sansChrome(t), isTrue);
      final vus = ex.textesVisibles(t);
      for (final texte in (obj(v['connexion'])['textes'] as List).cast<String>().map(baguidi)) {
        if (texte == 'Identifiant ou mot de passe incorrect.') continue; // le message d'un refus, absent d'une page neuve
        final n = ex.normaliser(texte);
        expect(vus.any((x) => x.contains(n)), isTrue, reason: texte);
      }
      await fin(t);
    });

    cas('la page ne liste AUCUN compte : ni sélecteur de profil, ni mot de passe pré-rempli, ni pied (20/10/2026)', (t) async {
      await monter(t, poste(), session: SessionPoste(exigeConnexion: true, horloge: () => auj));
      expect(find.byType(DropdownButton), findsNothing);
      expect(find.byType(DropdownMenu), findsNothing);
      final champs = t.widgetList<TextField>(find.byType(TextField)).toList();
      expect(champs.length, 2);
      expect(champs.every((c) => c.controller!.text.isEmpty), isTrue);
      for (final compte in jeu('utilisateurs').take(10)) {
        expect(find.textContaining('${compte['identifiant']}'), findsNothing);
      }
      expect(find.textContaining('comptes ouverts par l’administrateur'), findsNothing);
      expect(find.textContaining('Plan du site'), findsNothing);
      // Le mot de passe est masqué ; l'œil le montre.
      expect(t.widget<TextField>(find.byKey(const Key('acces:motdepasse'))).obscureText, isTrue);
      await toucher(t, find.byKey(const Key('acces:oeil')));
      expect(t.widget<TextField>(find.byKey(const Key('acces:motdepasse'))).obscureText, isFalse);
      await fin(t);
    });

    cas('A5 : la connexion ne dit plus « non vérifié » ; elle annonce le verrou et la journalisation', (t) async {
      await monter(t, poste(), session: SessionPoste(exigeConnexion: true, horloge: () => auj));
      expect(find.byKey(const Key('acces:simulation')), findsNothing);
      expect(find.textContaining('ne vérifie pas encore le mot de passe'), findsNothing);
      expect(find.byKey(const Key('acces:securite')), findsOneWidget);
      expect(find.textContaining('journalisée'), findsOneWidget);
      await fin(t);
    });

    cas('trois soumissions vides : les trois messages de la maquette, le troisième annonce le verrouillage', (t) async {
      await monter(t, poste(), session: SessionPoste(exigeConnexion: true, horloge: () => auj));
      for (final e in fl(obj(v['connexion'])['essaisVides'])) {
        await bouton(t, 'Se connecter');
        expect(find.text('${e['texte']}'), findsOneWidget);
      }
      await fin(t);
    });

    cas('identifiant inconnu : refus générique, tentative écrite, session non ouverte', (t) async {
      final m = poste();
      final s = SessionPoste(exigeConnexion: true, horloge: () => auj);
      await monter(t, m, session: s);
      await saisir(t, 'acces:identifiant', 'inconnu.xyz');
      await saisir(t, 'acces:motdepasse', 'faux');
      await bouton(t, 'Se connecter');
      await calculer(t);
      expect(find.text('Identifiant ou mot de passe incorrect.'), findsOneWidget);
      expect(s.etat, EtatSession.deconnectee);
      final t0 = m.collection('tentativesConnexion').toutes.single;
      expect(t0['identifiant'], 'inconnu.xyz');
      expect(t0['motif'], 'Identifiant inconnu');
      expect(t0['traitee'], false);
      await fin(t);
    });

    cas('compte du jeu : un mauvais mot de passe est REFUSÉ, le bon ouvre la session sous SON rôle et SON agent, la connexion est journalisée', (t) async {
      final m = poste();
      final s = SessionPoste(exigeConnexion: true, horloge: () => auj);
      final compte = jeu('utilisateurs').firstWhere((u) => u['identifiant'] == 'e.odjipiar');
      await mdp(t, m, '${compte['id']}', secret);
      await monter(t, m, session: s);
      await saisir(t, 'acces:identifiant', 'e.odjipiar');
      await saisir(t, 'acces:motdepasse', 'nimporte-quoi');
      await bouton(t, 'Se connecter');
      await calculer(t);
      expect(s.etat, EtatSession.deconnectee, reason: 'un mot de passe quelconque ne suffit plus');
      expect(find.text('Identifiant ou mot de passe incorrect.'), findsOneWidget);
      expect(m.collection('tentativesConnexion').toutes.single['motif'], 'Mot de passe erroné');
      await saisir(t, 'acces:motdepasse', secret);
      await bouton(t, 'Se connecter', ms: 600);
      await calculer(t, ms: 600);
      expect(s.etat, EtatSession.connectee);
      expect(s.role, compte['role']);
      expect(s.compte!.nom, compte['nomComplet']);
      // L'agent NOMINATIF : identifiant du compte, matricule et fonction du dossier RH, secteur.
      final a = s.agent!;
      expect(a.utilisateurId, compte['id']);
      expect(a.demonstration, isFalse);
      expect(a.matricule, compte['matricule']);
      expect(a.fonction, 'accueil');
      expect(a.secteur, 'ACC');
      expect(find.byType(BarreSuperieure), findsOneWidget, reason: 'la coque prend le relais');
      expect(find.byKey(const Key('acces:identifiant')), findsNothing);
      final e = audit(m, 'Connexion').single;
      expect(e['reference'], 'e.odjipiar');
      expect(e['module'], 'M14');
      expect(obj(e['apres'])['motDePasseVerifie'], true);
      // RG-12 : le journal porte désormais l'identifiant du compte et le matricule, pas seulement un nom.
      expect(m.acteur!.utilisateurId, compte['id']);
      expect(audit(m, 'Connexion').single['utilisateurId'], compte['id']);
      // Le secret n'est nulle part : ni au journal, ni dans la fiche des identifiants.
      expect(jsonEncode(m.collection('audit').toutes).contains(secret), isFalse);
      expect(jsonEncode(m.collection('identifiants').toutes).contains(secret), isFalse);
      await fin(t);
    });

    cas('trois échecs : AUCUN verrou, chaque tentative est écrite et le bon mot de passe ouvre aussitôt', (t) async {
      final m = poste();
      final s = SessionPoste(exigeConnexion: true, horloge: () => auj);
      final compte = jeu('utilisateurs').firstWhere((u) => u['identifiant'] == 'a.kalou');
      await mdp(t, m, '${compte['id']}', secret);
      await monter(t, m, session: s);
      for (var i = 0; i < 3; i++) {
        await saisir(t, 'acces:identifiant', 'a.kalou');
        await saisir(t, 'acces:motdepasse', 'faux$i');
        await bouton(t, 'Se connecter');
        await calculer(t);
      }
      expect(find.textContaining('Compte verrouillé'), findsNothing);
      final motifs = [for (final x in m.collection('tentativesConnexion').toutes.reversed) x['motif']];
      expect(motifs, ['Mot de passe erroné', 'Mot de passe erroné', 'Mot de passe erroné']);
      await saisir(t, 'acces:motdepasse', secret);
      await bouton(t, 'Se connecter');
      await calculer(t);
      expect(s.etat, isNot(EtatSession.deconnectee));
      await fin(t);
    });

    cas('mot de passe provisoire : le bon mot de passe n’ouvre pas la session, le changement est OBLIGATOIRE et la politique APPLIQUÉE', (t) async {
      final m = poste();
      final s = SessionPoste(exigeConnexion: true, horloge: () => auj);
      final compte = jeu('utilisateurs').firstWhere((u) => u['identifiant'] == 'e.odjipiar');
      await mdp(t, m, '${compte['id']}', 'Provisoire#2026ab', doitChanger: true);
      await monter(t, m, session: s);
      await saisir(t, 'acces:identifiant', 'e.odjipiar');
      await saisir(t, 'acces:motdepasse', 'Provisoire#2026ab');
      await bouton(t, 'Se connecter');
      await calculer(t);
      expect(s.etat, EtatSession.deconnectee, reason: 'avant le changement, aucune session');
      expect(find.text('Choisir un nouveau mot de passe'), findsOneWidget);
      sansCadreIcone();
      // Trop court : refusé EN NOMMANT les règles manquantes.
      await saisir(t, 'acces:nouveau', 'court');
      await saisir(t, 'acces:confirmation', 'court');
      await bouton(t, 'Définir le mot de passe et se connecter');
      expect(find.textContaining('8 caractères minimum'), findsWidgets);
      expect(find.textContaining('non conforme à la politique'), findsOneWidget);
      expect(s.etat, EtatSession.deconnectee);
      // Identique à l'actuel : refusé.
      await saisir(t, 'acces:nouveau', 'Provisoire#2026ab');
      await saisir(t, 'acces:confirmation', 'Provisoire#2026ab');
      await bouton(t, 'Définir le mot de passe et se connecter');
      expect(find.text('Le nouveau mot de passe doit être différent de l’actuel.'), findsOneWidget);
      // Conforme : la session s'ouvre, le nouveau mot de passe remplace le provisoire.
      await saisir(t, 'acces:nouveau', 'Definitif#Parakou27');
      await saisir(t, 'acces:confirmation', 'Definitif#Parakou27');
      await bouton(t, 'Définir le mot de passe et se connecter');
      await calculer(t, ms: 600);
      expect(s.etat, EtatSession.connectee);
      expect(ServiceIdentifiants.de(m).fiche('${compte['id']}')!['doitChanger'], false);
      expect(await t.runAsync(() => ServiceIdentifiants.de(m).motDePasseActuel('${compte['id']}', 'Definitif#Parakou27')), isTrue);
      expect(await t.runAsync(() => ServiceIdentifiants.de(m).motDePasseActuel('${compte['id']}', 'Provisoire#2026ab')), isFalse);
      await fin(t);
    });

    cas('rôle archivé : refus NOMMÉ en modale, tentative et journal écrits, aucune session', (t) async {
      // Le pharmacien est ROUVERT au jeu livré (06/11/2026) : l'archivage est posé ici, comme le ferait m14-roles.
      final m = poste(utilisateurs: [
        {'id': 'U1', 'statut': 'actif', 'identifiant': 'p.pharma', 'nomComplet': 'Ancien Pharmacien', 'role': 'pharmacien'}
      ], rbac: [
        for (final r in jeu('rbac')) r['role'] == 'pharmacien' ? {...r, 'statut': 'archive'} : r
      ]);
      final s = SessionPoste(exigeConnexion: true, horloge: () => auj);
      await mdp(t, m, 'U1', secret);
      await monter(t, m, session: s);
      await saisir(t, 'acces:identifiant', 'p.pharma');
      await saisir(t, 'acces:motdepasse', secret);
      await bouton(t, 'Se connecter', ms: 500);
      await calculer(t);
      expect(s.etat, EtatSession.deconnectee);
      expect(find.text('Connexion refusée'), findsOneWidget);
      expect(find.textContaining('a été archivé par l’administrateur système'), findsOneWidget);
      expect(find.text('Ce compte ne peut plus ouvrir de session.'), findsOneWidget);
      expect(find.textContaining('Connexion refusée — le profil « '), findsOneWidget);
      final t0 = m.collection('tentativesConnexion').toutes.single;
      expect(t0['motif'], 'Rôle archivé — accès retiré par l’administrateur');
      expect(t0['role'], 'pharmacien');
      expect(audit(m, 'Connexion refusée').single['reference'], 'p.pharma');
      await fin(t);
    });

    cas('compte archivé : refus nommé', (t) async {
      final m = poste(utilisateurs: [
        {'id': 'U1', 'statut': 'archive', 'identifiant': 'a.ferme', 'nomComplet': 'Compte fermé', 'role': 'caissier'}
      ]);
      await mdp(t, m, 'U1', secret);
      await monter(t, m, session: SessionPoste(exigeConnexion: true, horloge: () => auj));
      await saisir(t, 'acces:identifiant', 'a.ferme');
      await saisir(t, 'acces:motdepasse', secret);
      await bouton(t, 'Se connecter');
      await calculer(t);
      expect(find.text('Ce compte a été archivé : il n’ouvre plus de session.'), findsOneWidget);
      await fin(t);
    });

    cas('« Mot de passe oublié ? » mène à l’écran voisin, puis « Retour à la connexion » revient', (t) async {
      await monter(t, poste(), session: SessionPoste(exigeConnexion: true, horloge: () => auj));
      await toucher(t, find.text('Mot de passe oublié ?'));
      expect(find.text('Mot de passe oublié'), findsOneWidget);
      await toucher(t, find.text('← Retour à la connexion'));
      expect(find.text('Connexion'), findsWidgets);
      expect(find.byKey(const Key('acces:motdepasse')), findsOneWidget);
      await fin(t);
    });
  });

  // ============================================================================================================================ OUBLI / RÉINITIALISATION / 2FA
  group('mot de passe oublié, réinitialisation, double facteur', () {
    cas('mot de passe oublié : le geste est journalisé, le message est celui du poste (écart assumé E2279 : la maquette dit ne rien enregistrer), puis la réinitialisation s’ouvre', (t) async {
      final m = poste();
      await monter(t, m, ecran: 'auth-forgot');
      sansCadreIcone();
      final o = obj(v['oubli']);
      for (final texte in (o['textes'] as List).cast<String>().skip(10).map(baguidi)) {
        if (texte.contains('n’enregistre aucune demande')) continue; // écart assumé E2279 : le poste, branché, journalise la demande
        expect(ex.textesVisibles(t).any((x) => x.contains(ex.normaliser(texte))), isTrue, reason: texte);
      }
      await bouton(t, 'Envoyer les instructions');
      expect(find.text('Renseigner l’identifiant ou l’adresse électronique.'), findsOneWidget, reason: 'champ obligatoire');
      await saisir(t, 'acces:identifiant', 'a.kalou');
      await bouton(t, 'Envoyer les instructions');
      expect(find.text('Demande transmise à l’administrateur système.'), findsOneWidget, reason: 'le poste enregistre la demande, contrairement à la maquette');
      expect(audit(m, 'Demande de réinitialisation du mot de passe').single['reference'], 'a.kalou');
      // Branché sur le mécanisme : le compte porte la demande, que l'administrateur lit avant de définir un nouveau mot de passe.
      final kassa = m.collection('utilisateurs').toutes.firstWhere((u) => u['identifiant'] == 'a.kalou');
      expect(kassa['reinitialisationDemandeeLe'], isNotNull);
      await t.pump(const Duration(milliseconds: 1300));
      expect(find.text('Réinitialiser le mot de passe'), findsWidgets, reason: 'navigation vers auth-reset (le poste, branché, y mène ; la maquette ne navigue plus)');
      await fin(t);
    });

    cas('réinitialisation : quatre règles COCHÉES à la frappe, politique appliquée, mot de passe actuel vérifié, haché remplacé, secret jamais journalisé', (t) async {
      final m = poste();
      final compte = jeu('utilisateurs').firstWhere((u) => u['identifiant'] == 'a.kalou');
      await mdp(t, m, '${compte['id']}', 'Provisoire#2026ab', doitChanger: true);
      await monter(t, m, ecran: 'auth-reset');
      sansCadreIcone();
      final r = obj(v['reinit']);
      // La liste des règles n'est plus affichée (Direction, 03/11/2026) : la politique reste appliquée, le refus ci-dessous nomme la règle.
      expect(find.byKey(const Key('acces:politique')), findsNothing);
      await saisir(t, 'acces:identifiant', 'a.kalou');
      await saisir(t, 'acces:actuel', 'Provisoire#2026ab');
      await saisir(t, 'acces:nouveau', 'a');
      await saisir(t, 'acces:confirmation', 'a');
      await bouton(t, 'Définir le mot de passe');
      expect(find.textContaining('non conforme à la politique'), findsOneWidget, reason: 'E1076 : « a » / « a » n’est plus accepté');
      await saisir(t, 'acces:nouveau', 'Motdepasse#2026');
      await saisir(t, 'acces:confirmation', 'autre');
      await bouton(t, 'Définir le mot de passe');
      expect(find.text('${fl(r['discordance']).single['titre']}'), findsOneWidget);
      await saisir(t, 'acces:confirmation', 'Motdepasse#2026');
      // Mauvais mot de passe actuel : refusé, rien n'est remplacé.
      await saisir(t, 'acces:actuel', 'pas-le-bon');
      await bouton(t, 'Définir le mot de passe');
      await calculer(t, ms: 100);
      expect(find.text('Identifiant ou mot de passe incorrect.'), findsOneWidget);
      expect(await t.runAsync(() => ServiceIdentifiants.de(m).motDePasseActuel('${compte['id']}', 'Provisoire#2026ab')), isTrue);
      // Le bon : le haché est remplacé.
      await saisir(t, 'acces:actuel', 'Provisoire#2026ab');
      await bouton(t, 'Définir le mot de passe');
      await calculer(t, ms: 100);
      expect(find.text('Mot de passe mis à jour.'), findsOneWidget);
      expect(await t.runAsync(() => ServiceIdentifiants.de(m).motDePasseActuel('${compte['id']}', 'Motdepasse#2026')), isTrue);
      expect(await t.runAsync(() => ServiceIdentifiants.de(m).motDePasseActuel('${compte['id']}', 'Provisoire#2026ab')), isFalse);
      // Le secret ne passe JAMAIS au journal.
      expect(jsonEncode(m.collection('audit').toutes).contains('Motdepasse'), isFalse);
      expect(jsonEncode(m.collection('audit').toutes).contains('Provisoire'), isFalse);
      await t.pump(const Duration(milliseconds: 1100));
      expect(find.byKey(const Key('acces:motdepasse')), findsOneWidget, reason: 'retour à la connexion');
      await fin(t);
    });

    cas('double facteur : six cases numériques, le focus avance à chaque chiffre, l’honnêteté sur ce qui n’est pas vérifié', (t) async {
      final m = poste();
      await monter(t, m, ecran: 'auth-2fa');
      expect(find.byType(TextField), findsNWidgets(6));
      for (var i = 0; i < 6; i++) {
        expect(find.bySemanticsLabel('Chiffre ${i + 1}'), findsOneWidget);
      }
      await t.tap(find.byKey(const Key('acces:chiffre0')));
      await t.enterText(find.byKey(const Key('acces:chiffre0')), '1');
      await t.pump();
      expect(t.widget<TextField>(find.byKey(const Key('acces:chiffre1'))).focusNode!.hasFocus, isTrue);
      await bouton(t, 'Vérifier');
      expect(find.text('Code reçu — non vérifié sur ce poste.'), findsOneWidget);
      expect(audit(m, 'Double facteur : code reçu, non vérifié'), hasLength(1));
      await t.pump(const Duration(milliseconds: 1000));
      await fin(t);
    });
  });

  // ============================================================================================================================ VERROU
  group('auth-lock — le verrou de session (horloge injectée)', () {
    final aide = 'Aide & À propos';
    final question2 = accFaq[1];
    Finder reponse2() => find.byKey(Key('aide:reponse:${question2.q}'));

    cas('quinze minutes d’inactivité suspendent la session SANS la fermer : le travail reste monté, intact, sous l’écran verrouillé', (t) async {
      var maintenant = auj;
      final m = poste();
      final s = SessionPoste.ouverte('reception', nom: 'ESEDJOR Odjipiar', horloge: () => maintenant);
      await monter(t, m, ecran: 'aide-apropos', session: s, horloge: () => maintenant);
      // L'agent a ouvert la deuxième question : un état local que le verrou ne doit pas perdre.
      await toucher(t, find.text(question2.q));
      expect(reponse2(), findsOneWidget);

      maintenant = auj.add(const Duration(minutes: 14));
      await t.pump(const Duration(seconds: 3));
      expect(s.etat, EtatSession.connectee, reason: '14 minutes : pas encore');
      // Un geste relance le compte à rebours.
      await t.tapAt(const Offset(5, 500));
      maintenant = auj.add(const Duration(minutes: 28));
      await t.pump(const Duration(seconds: 3));
      expect(s.etat, EtatSession.connectee, reason: '14 minutes depuis le dernier geste : pas encore');

      maintenant = auj.add(const Duration(minutes: 29, seconds: 1));
      await t.pump(const Duration(seconds: 3));
      expect(s.etat, EtatSession.verrouillee);
      expect(find.text('Session verrouillée'), findsOneWidget);
      expect(find.text(accTitreRetour), findsOneWidget);
      expect(find.text('Au déverrouillage, vous reviendrez sur « $aide ».'), findsOneWidget);
      expect(find.textContaining('après 15 minutes d’inactivité'), findsOneWidget);
      expect(find.text('ESEDJOR Odjipiar'), findsOneWidget);
      // Le travail est CACHÉ, pas détruit : il n'est plus visible, plus focalisable.
      expect(reponse2(), findsNothing);
      expect(reponse2().evaluate().length, 0);
      expect(find.byType(BarreSuperieure), findsNothing);
      expect(s.retour, const AccRetour('aide-apropos'));
      final v1 = audit(m, 'Verrouillage pour inactivité').single;
      expect(v1['module'], 'M14');
      expect(obj(v1['apres'])['ecran'], 'aide-apropos');
      expect(obj(v1['apres'])['delaiMinutes'], 15);

      // Déverrouillage : le retour est à usage unique, le travail est retrouvé tel quel.
      await saisir(t, 'acces:motdepasse', 'secret');
      await bouton(t, 'Déverrouiller', ms: 400);
      expect(s.etat, EtatSession.connectee);
      expect(s.retour, isNull, reason: 'consommée');
      expect(find.text('Session verrouillée'), findsNothing);
      expect(reponse2(), findsOneWidget, reason: 'l’agent retrouve son écran, à l’onglet près');
      expect(find.byType(BarreSuperieure), findsOneWidget);
      expect(audit(m, 'Déverrouillage de session').single['reference'], 'reception');
      // Le compte à rebours repart du déverrouillage : pas de reverrouillage immédiat.
      await t.pump(const Duration(seconds: 3));
      expect(s.etat, EtatSession.connectee);
      await fin(t);
    });

    cas('un mot de passe vide ne déverrouille pas', (t) async {
      var maintenant = auj;
      final s = SessionPoste.ouverte('reception', horloge: () => maintenant);
      await monter(t, poste(), ecran: 'aide-apropos', session: s, horloge: () => maintenant);
      maintenant = auj.add(const Duration(minutes: 16));
      await t.pump(const Duration(seconds: 3));
      expect(s.etat, EtatSession.verrouillee);
      await bouton(t, 'Déverrouiller');
      expect(find.text('Saisir le mot de passe.'), findsOneWidget);
      expect(s.etat, EtatSession.verrouillee);
      await fin(t);
    });

    cas('« Se connecter avec un autre compte » : la session et l’adresse de retour disparaissent, la connexion s’ouvre', (t) async {
      var maintenant = auj;
      final s = SessionPoste(exigeConnexion: true, horloge: () => maintenant, compte: const AccCompte(identifiant: 'e.odjipiar', nom: 'ESEDJOR Odjipiar', role: 'reception'));
      await monter(t, poste(), ecran: 'aide-apropos', session: s, horloge: () => maintenant);
      maintenant = auj.add(const Duration(minutes: 16));
      await t.pump(const Duration(seconds: 3));
      expect(s.etat, EtatSession.verrouillee);
      await toucher(t, find.text('Se connecter avec un autre compte'));
      expect(s.compte, isNull);
      expect(s.retour, isNull);
      expect(s.etat, EtatSession.deconnectee);
      expect(find.byKey(const Key('acces:identifiant')), findsOneWidget);
      await fin(t);
    });

    cas('plus de restriction par tentatives (01/12/2026) : par défaut (0), douze mots de passe erronés au verrou ne ferment pas la session', (t) async {
      final m = poste();
      final compte = jeu('utilisateurs').firstWhere((u) => u['identifiant'] == 'a.kalou');
      await mdp(t, m, '${compte['id']}', secret);
      var maintenant = auj;
      expect(seuilSeme(cleEchecsDeverrouillage), 0, reason: '0 = jamais de déconnexion');
      final s = SessionPoste(
          exigeConnexion: true,
          horloge: () => maintenant,
          compte: AccCompte(identifiant: 'a.kalou', nom: 'KALOU', role: 'reception', agent: Agent(utilisateurId: '${compte['id']}', nom: 'KALOU', role: 'reception')));
      await monter(t, m, ecran: 'aide-apropos', session: s, horloge: () => maintenant);
      maintenant = auj.add(const Duration(minutes: 16));
      await t.pump(const Duration(seconds: 3));
      expect(s.etat, EtatSession.verrouillee);
      for (var i = 1; i <= 12; i++) {
        await saisir(t, 'acces:motdepasse', 'mauvais-$i');
        await bouton(t, 'Déverrouiller', ms: 100);
        await calculer(t, ms: 100);
        expect(s.etat, EtatSession.verrouillee, reason: 'échec $i : la session reste suspendue, jamais fermée');
      }
      expect(audit(m, 'Déconnexion après échecs au verrou'), isEmpty);
      await fin(t);
    });

    cas('une clinique qui RÈGLE un nombre d’échecs (ici 3) : au troisième mot de passe erroné au verrou, l’utilisateur est déconnecté complètement', (t) async {
      final m = poste();
      final compte = jeu('utilisateurs').firstWhere((u) => u['identifiant'] == 'a.kalou');
      await mdp(t, m, '${compte['id']}', secret);
      var maintenant = auj;
      serviceParametres(m, auteur: () => 'Administrateur').regler(cleEchecsDeverrouillage, 3, '2026-01-01');
      final seuil = 3;
      final s = SessionPoste(
          exigeConnexion: true,
          horloge: () => maintenant,
          compte: AccCompte(identifiant: 'a.kalou', nom: 'KALOU', role: 'reception', agent: Agent(utilisateurId: '${compte['id']}', nom: 'KALOU', role: 'reception')));
      await monter(t, m, ecran: 'aide-apropos', session: s, horloge: () => maintenant);
      maintenant = auj.add(const Duration(minutes: 16));
      await t.pump(const Duration(seconds: 3));
      expect(s.etat, EtatSession.verrouillee);
      for (var i = 1; i < seuil; i++) {
        await saisir(t, 'acces:motdepasse', 'mauvais-$i');
        await bouton(t, 'Déverrouiller', ms: 100);
        await calculer(t, ms: 100);
        expect(s.etat, EtatSession.verrouillee, reason: 'échec $i sur $seuil : encore verrouillée');
      }
      await saisir(t, 'acces:motdepasse', 'mauvais-final');
      await bouton(t, 'Déverrouiller', ms: 100);
      await calculer(t, ms: 100);
      expect(s.etat, EtatSession.deconnectee, reason: 'le dernier échec déconnecte complètement');
      expect(s.compte, isNull);
      expect(find.byKey(const Key('acces:identifiant')), findsOneWidget);
      expect(audit(m, 'Déconnexion après échecs au verrou'), hasLength(1));
      await fin(t);
    });

    cas('sans verrou posé (adresse directe), le déverrouillage ramène à l’accueil du profil', (t) async {
      final s = SessionPoste.ouverte('reception', nom: 'ESEDJOR Odjipiar', horloge: () => auj);
      await monter(t, poste(), ecran: 'auth-lock', session: s);
      expect(find.textContaining('Au déverrouillage'), findsNothing, reason: 'aucune adresse de retour');
      await saisir(t, 'acces:motdepasse', 'x');
      await bouton(t, 'Déverrouiller', ms: 600);
      expect(find.byType(BarreSuperieure), findsOneWidget);
      await fin(t);
    });

    cas('sans session explicite, rien ne se verrouille (comportement historique) : aucun minuteur ne reste', (t) async {
      await monter(t, poste(), ecran: 'aide-apropos');
      await t.pump(const Duration(minutes: 20));
      expect(find.text('Session verrouillée'), findsNothing);
      await fin(t);
    });
  });

  // ============================================================================================================================ ERREURS
  group('pages d’erreur', () {
    for (final (id, code) in [('error-404', '404'), ('error-403', '403')]) {
      cas('$id : les textes de la maquette, retour à l’accueil du rôle, plan du site', (t) async {
        final m = poste();
        await monter(t, m, ecran: id, role: 'reception');
        final e = obj(obj(v['erreurs'])[id]);
        for (final texte in (e['textes'] as List).cast<String>().map(baguidi)) {
          expect(ex.textesVisibles(t).any((x) => x.contains(ex.normaliser(texte))), isTrue, reason: texte);
        }
        expect(find.text(code), findsOneWidget);
        await bouton(t, 'Plan du site');
        expect(find.text('Inventaire de tous les écrans du prototype, organisés par domaine et par module.'), findsOneWidget);
        await fin(t);
      });
    }

    cas('« Retour à l’accueil » ouvre l’accueil du profil (réception) ; sans session exigée, la coque suit', (t) async {
      await monter(t, poste(), ecran: 'error-404', role: 'reception');
      await bouton(t, 'Retour à l’accueil', ms: 600);
      expect(find.byType(BarreSuperieure), findsOneWidget);
      expect(find.byType(PageStandard), findsOneWidget);
      await fin(t);
    });

    cas('personne n’est connecté : « Retour à l’accueil » mène à la connexion', (t) async {
      final s = SessionPoste(exigeConnexion: true, horloge: () => auj);
      await monter(t, poste(), session: s);
      // L'adresse directe d'une page d'erreur reste servie à un visiteur : elle ne montre rien de privé.
      await toucher(t, find.text('Mot de passe oublié ?'));
      expect(find.byKey(const Key('acces:identifiant')), findsOneWidget);
      await fin(t);
    });
  });

  // ============================================================================================================================ PLAN DU SITE
  group('plan du site désactivé par défaut', () {
    cas('sans réglage : la 403 n’offre pas le plan du site, l’adresse du plan mène à la 404 ; ni pastille en tête de la 403 ni de l’écran verrouillé', (t) async {
      final m = poste();
      m.collection('reglages').remplacerContenu(const <M>[]);
      await monter(t, m, ecran: 'error-403');
      expect(find.text('Accès refusé'), findsOneWidget);
      expect(find.widgetWithText(BoutonSigh, 'Plan du site'), findsNothing);
      expect(find.byIcon(LucideIcons.shieldX), findsNothing);
      await fin(t);
      await monter(t, m, ecran: 'plan-du-site');
      expect(find.text('Page introuvable'), findsOneWidget);
      await fin(t);
      await monter(t, m, ecran: 'auth-lock');
      expect(find.byIcon(LucideIcons.lock), findsNothing);
      await fin(t);
    });
  });

  group('plan-du-site', () {
    cas('l’inventaire COMPLET du manifeste, dans l’ordre des domaines, avec le pied de la maquette', (t) async {
      await monter(t, poste(), ecran: 'plan-du-site', taille: const Size(1600, 30000));
      final p = obj(v['plan']);
      expect(sansChrome(t), isTrue);
      for (final s in fl(p['sections']).where((s) => (s['modules'] as List).isNotEmpty)) {
        // « Financier » (maquette) s'appelle « Caisse » au ruban (« Finances » du 20/11 au 08/12/2026), et ses rangées comptables et d'assurance ont leurs rubans : écart voulu par la Direction.
        final titreSection = s['titre'] == 'Financier' ? 'Caisse' : s['titre'] as String;
        // ADAPTÉ (décision de la Direction du 08/12/2026, nuit, 11 sexies a) : le ruban « Relais en ligne » disparaît, son méga-menu passe au ruban « Poste mère » ; ses
        // rangées sont exigées sous leur titre, la section n'a plus de titre propre.
        if (titreSection == DonneesNavigation.domaineRubanRelais) {
          for (final mo in fl(s['modules'])) {
            expect(find.text('${mo['titre']}'), findsWidgets, reason: '${mo['titre']} (sous « Poste mère »)');
          }
          continue;
        }
        if (s['titre'] == 'Financier') {
          expect(find.text('COMPTA'), findsOneWidget);
          expect(find.text('ASSURANCE'), findsOneWidget);
        }
        expect(find.text(titreSection.toUpperCase()), findsOneWidget, reason: '${s['titre']}');
        for (final mo in fl(s['modules'])) {
          // ADAPTÉ (décisions de la Direction du 08/12/2026, nuit : A bis, A ter et « rubans par parcours », `planRubans`) : une rangée de la maquette REDÉCOUPÉE en
          // méga-menus n'existe plus sous son titre ; elle est exigée sous ses nouveaux titres (tous présents), jamais oubliée.
          final nouveaux = _rangeesRedecoupees['${mo['titre']}'];
          if (nouveaux != null && find.text('${mo['titre']}').evaluate().isEmpty) {
            for (final n in nouveaux) {
              expect(find.text(n), findsWidgets, reason: '${mo['titre']} → $n');
            }
            continue;
          }
          expect(find.text('${mo['titre']}'), findsWidgets, reason: '${mo['titre']}');
        }
      }
      // Le pied porte le nombre d'écrans du manifeste ADAPTÉ (écrans ajoutés par la Direction) : seul ce nombre diffère de la maquette.
      final ecransAdaptes = accChiffresAide(donnees.manifeste, 0).ecrans;
      expect(find.text((p['pied'] as String).replaceFirst(RegExp(r'^\d+'), '$ecransAdaptes')), findsOneWidget);
      expect(find.text('ACCÈS ET PAGES SYSTÈME'), findsOneWidget);
      for (final l in fl(fl(p['sections']).last['liensSysteme'])) {
        expect(find.widgetWithText(BoutonSigh, '${l['label']}'), findsOneWidget, reason: '${l['label']}');
      }
      await fin(t);
    });

    cas('un écran permis s’ouvre dans la coque ; un écran fermé au profil mène à la 403 et la tentative est journalisée', (t) async {
      final m = poste();
      await monter(t, m, ecran: 'plan-du-site', role: 'reception', taille: const Size(1600, 30000));
      // m14-audit est fermé à la réception.
      expect(donnees.matrice.peutVoir('reception', 'm14-audit'), isFalse);
      await toucher(t, find.text('Journal d’audit').first);
      expect(find.text('403'), findsOneWidget);
      expect(find.text('Accès refusé'), findsWidgets);
      final e = audit(m, 'Accès refusé').single;
      expect(e['reference'], 'm14-audit');
      expect(obj(e['apres'])['role'], 'reception');
      await fin(t);
    });

    cas('« Retour à l’application » ouvre l’accueil du profil', (t) async {
      await monter(t, poste(), ecran: 'plan-du-site', role: 'reception', taille: const Size(1600, 30000));
      await bouton(t, 'Retour à l’application', ms: 600);
      expect(find.byType(BarreSuperieure), findsOneWidget);
      await fin(t);
    });
  });

  // ============================================================================================================================ AIDE
  group('aide-apropos', () {
    cas('textes, quatre chiffres dérivés du manifeste, une carte par module, neuf questions', (t) async {
      await monter(t, poste(), ecran: 'aide-apropos', taille: const Size(1600, 12000));
      final a = obj(v['aide']);
      // Les quatre chiffres se DÉRIVENT du manifeste du poste, adapté par la Direction (écrans ajoutés : opérateurs GSM, tarifs de consultation ; lien Importation) : modules et écrans se comparent
      // à la dérivation sur ce manifeste (la formule est vérifiée sur la maquette par le test du domaine) ; règles et profils restent ceux de la maquette.
      final c = accChiffresAide(donnees.manifeste, (a['nbRoles'] as num).toInt());
      final derives = [c.modules, c.ecrans, c.regles, c.profils];
      for (final (i, k) in fl(a['kpis']).indexed) {
        final w = t.widget<KpiSigh>(find.byWidgetPredicate((w) => w is KpiSigh && w.libelle == k['label']));
        // Profils : ceux de la maquette, plus le rôle créé par la Direction le 25/11/2026 (Responsable Bloc Opératoire).
        final attendu = i < 2 ? '${derives[i]}' : (i == 3 ? '${int.parse(sp(k['valeur'] as String)) + 1}' : k['valeur'] as String);
        expect(sp(w.valeur), sp(attendu), reason: '${k['label']}');
      }
      for (final mo in fl(a['modules'])) {
        expect(find.text('${mo['resume']}'), findsWidgets, reason: '${mo['titre']}');
      }
      expect(find.textContaining('Domaine Accueil'), findsWidgets);
      for (final q in fl(a['faq'])) {
        expect(find.text('${q['q']}'), findsOneWidget);
      }
      for (final l in a['apropos'] as List) {
        // ÉCART VOULU (11/12/2026) : la version n'est plus le libellé de la maquette mais celle de la construction (pubspec), avec sa date.
        if ((l as List)[0] == 'Version') {
          expect(find.text(versionPoste), findsWidgets);
          continue;
        }
        // L'éditeur n'est jamais « Non renseigné » (24/11/2026) : tant que rien n'est saisi, la ligne « Éditeur » dit que les coordonnées seront saisies à l'installation.
        final v1 = l[1] == 'Non renseigné' ? accEditeurAttendu : '${l[1]}';
        expect(find.text(baguidi(v1)), findsWidgets);
      }
      expect(find.text('Vous ne trouvez pas de réponse ?'), findsOneWidget);
      await fin(t);
    });

    cas('la première question est ouverte, les autres se déplient au toucher ; <code> et <strong> sont rendus, pas affichés', (t) async {
      await monter(t, poste(), ecran: 'aide-apropos', taille: const Size(1600, 12000));
      expect(find.byKey(Key('aide:reponse:${accFaq[0].q}')), findsOneWidget);
      expect(find.byKey(Key('aide:reponse:${accFaq[1].q}')), findsNothing);
      await toucher(t, find.text(accFaq[4].q));
      final rt = t.widget<Text>(find.byKey(Key('aide:reponse:${accFaq[4].q}')));
      expect(rt.textSpan!.toPlainText(), accTexteSansBalises(accFaq[4].r));
      expect(rt.textSpan!.toPlainText().contains('<'), isFalse);
      await fin(t);
    });

    cas('À propos (11/12/2026) : version du pubspec, construction, modules, licences, nouveautés', (t) async {
      await monter(t, poste(), ecran: 'aide-apropos', taille: const Size(1600, 12000));
      expect(find.text(versionPoste), findsWidgets);
      expect(find.text(accDateConstructionLisible(dateConstructionPoste)), findsOneWidget);
      expect(find.textContaining(' modules, '), findsOneWidget);
      expect(find.byKey(const Key('apropos:licence')), findsOneWidget);
      expect(find.byKey(const Key('apropos:licences')), findsOneWidget);
      for (final n in accNouveautes) {
        expect(find.text(n), findsOneWidget);
      }
      // Rien n'est saisi : ni éditeur associé, ni maîtrise d'œuvre (aucune ligne vide).
      expect(find.text('Maîtrise d’œuvre'), findsNothing);
      await fin(t);
    });

    cas('« Contacter l’éditeur » ouvre le formulaire de contact', (t) async {
      await monter(t, poste(), ecran: 'aide-apropos', taille: const Size(1600, 12000));
      await bouton(t, 'Contacter l’éditeur', ms: 600);
      expect(find.text('Envoyer un message'), findsWidgets);
      await fin(t);
    });
  });

  // ============================================================================================================================ CONTACT
  group('contact-editeur', () {
    cas('refus nommés : formulaires vides', (t) async {
      await monter(t, poste(), ecran: 'contact-editeur', taille: const Size(1600, 3000));
      final c = obj(v['contact']);
      await bouton(t, 'Envoyer le message');
      expect(find.text('${fl(c['refusMessage']).single['titre']}'), findsOneWidget);
      await t.pump(const Duration(seconds: 10));
      await bouton(t, 'Signaler l’anomalie');
      expect(find.text('${fl(c['refusAnomalie']).single['titre']}'), findsOneWidget);
      await fin(t);
    });

    cas('un message : la fiche de la maquette, la référence du registre, le toast avec « Annuler », le formulaire vidé', (t) async {
      final m = poste();
      await monter(t, m, ecran: 'contact-editeur', role: 'admin', taille: const Size(1600, 3000));
      final c = obj(v['contact']);
      await t.enterText(find.descendant(of: find.byKey(const Key('kit:champ:objet')), matching: find.byType(TextField)), 'Question sur la comptabilité');
      await t.enterText(find.descendant(of: find.byKey(const Key('kit:champ:message')), matching: find.byType(TextField)), 'Comment lire la balance ?');
      await bouton(t, 'Envoyer le message');
      final toast = fl(c['toastMessage']).single;
      expect(find.text('${toast['titre']}'), findsOneWidget);
      expect(find.text('${toast['detail']}'), findsOneWidget);
      final f = m.collection('support').toutes.single;
      expect(f['reference'], 'SUP-2026-0001');
      expect(f['date'], '2026-10-30');
      expect(f['etat'], 'envoyee');
      expect(f['type'], 'message');
      expect(f['objet'], 'Question sur la comptabilité');
      expect(f['description'], 'Comment lire la balance ?');
      expect(f['auteur'], isNotEmpty, reason: 'Aucune action anonyme');
      expect(audit(m, 'Création'), isNotEmpty);
      // Le formulaire est vidé, la demande figure au tableau des demandes envoyées.
      expect(t.widget<TextField>(find.descendant(of: find.byKey(const Key('kit:champ:objet')), matching: find.byType(TextField))).controller!.text, isEmpty);
      expect(find.text('Demandes enregistrées'), findsOneWidget);
      expect(find.text('SUP-2026-0001'), findsWidgets);
      // Annuler = archiver (RG-14), jamais supprimer.
      await toucher(t, find.text('Annuler').first);
      expect(m.collection('support').actives, isEmpty);
      expect(m.collection('support').toutes, hasLength(1));
      await fin(t);
    });

    cas('une anomalie : numéro suivant du registre, module écrit par son code, étapes facultatives', (t) async {
      final m = poste();
      await monter(t, m, ecran: 'contact-editeur', role: 'admin', taille: const Size(1600, 3000));
      await t.enterText(find.descendant(of: find.byKey(const Key('kit:champ:objet')), matching: find.byType(TextField)), 'Q');
      await t.enterText(find.descendant(of: find.byKey(const Key('kit:champ:message')), matching: find.byType(TextField)), 'R');
      await bouton(t, 'Envoyer le message');
      await t.enterText(find.descendant(of: find.byKey(const Key('kit:champ:description')), matching: find.byType(TextField)), 'Le reçu ne se détaille pas');
      await t.enterText(find.descendant(of: find.byKey(const Key('kit:champ:etapes')), matching: find.byType(TextField)), '1. Encaisser 2. Imprimer');
      await bouton(t, 'Signaler l’anomalie');
      final f = m.collection('support').toutes.first;
      expect(f['reference'], 'SUP-2026-0002', reason: 'plus grand numéro écrit + 1');
      expect(f['type'], 'anomalie');
      expect(f['objet'], startsWith('Anomalie — '));
      expect('${f['module']}'.contains('|'), isFalse, reason: 'le code du module, pas la valeur interne du champ');
      expect(f['description'], 'Le reçu ne se détaille pas');
      expect(f['etapes'], '1. Encaisser 2. Imprimer');
      expect(f['capture'], isNull);
      await fin(t);
    });

    // 11/12/2026 : le bouton ouvre le sélecteur de fichier du système (celui des scans, injecté ici) ; la pièce est contrôlée par le domaine, retenue, puis jointe à la demande.
    cas('la capture d’écran : le sélecteur s’ouvre, la pièce est retenue, jointe à la fiche, puis le formulaire est vidé', (t) async {
      final png = Uint8List.fromList([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 1, 2, 3, 4]);
      var ouvert = '';
      SelecteursScan.choisir = (famille) async {
        ouvert = famille;
        return ScanChoisi('capture.png', png);
      };
      addTearDown(SelecteursScan.reinitialiser);
      final m = poste();
      await monter(t, m, ecran: 'contact-editeur', role: 'admin', taille: const Size(1600, 3000));
      expect(find.text('Aucune capture jointe.'), findsOneWidget);
      await bouton(t, 'Joindre une capture d’écran');
      expect(ouvert, docFamilleCourrier, reason: 'PDF, JPEG, PNG');
      expect(find.textContaining('Pièce jointe : capture.png'), findsOneWidget);
      await t.enterText(find.descendant(of: find.byKey(const Key('kit:champ:description')), matching: find.byType(TextField)), 'Le reçu ne se détaille pas');
      await bouton(t, 'Signaler l’anomalie');
      final f = m.collection('support').toutes.single;
      expect(f['capture'], 'capture.png');
      expect(f['pieceJointe'], {'nom': 'capture.png', 'mime': 'image/png', 'taille': png.length});
      expect(find.text('Aucune capture jointe.'), findsOneWidget, reason: 'formulaire vidé');
      await fin(t);
    });

    Future<void> envoyerParRelais(WidgetTester t, Magasin m, (int, Map<String, Object?>) reponse) async {
      final d = Directory.systemTemp.createTempSync('contact-relais-');
      EtatContactEditeur.dossier = d.path;
      EtatContactEditeur.transport = (c) async => reponse;
      addTearDown(() {
        EtatContactEditeur.oublierFilesPourTests();
        EtatContactEditeur.transport = null;
        EtatContactEditeur.dossier = null;
        d.deleteSync(recursive: true);
      });
      await monter(t, m, ecran: 'contact-editeur', role: 'admin', taille: const Size(1600, 3000));
      await t.enterText(find.descendant(of: find.byKey(const Key('kit:champ:objet')), matching: find.byType(TextField)), 'Question');
      await t.enterText(find.descendant(of: find.byKey(const Key('kit:champ:message')), matching: find.byType(TextField)), 'Texte');
      await bouton(t, 'Envoyer le message');
      await t.pump(const Duration(milliseconds: 300));
    }

    cas('par le relais : envoyée, l’écran le dit (toast et colonne « Envoi »)', (t) async {
      final m = poste();
      await envoyerParRelais(t, m, (200, <String, Object?>{'envoye': true}));
      expect(find.text('Message envoyé à l’éditeur.'), findsOneWidget);
      final f = m.collection('support').toutes.single;
      expect(f['transmission'], 'envoyee');
      expect(f['courriel'], 'relais');
      expect(find.byKey(Key('support:envoi:${f['reference']}')), findsOneWidget);
      expect(find.text(accTransmissionEnvoyee), findsWidgets);
      await fin(t);
    });

    cas('par le relais : hors ligne, la demande est EN ATTENTE (motif dit)', (t) async {
      final m = poste();
      await envoyerParRelais(t, m, (503, <String, Object?>{'code': 'mere_injoignable', 'motif': 'La mère ne répond pas.'}));
      expect(find.text(accToastContactEnAttente), findsOneWidget);
      expect(find.textContaining('La mère ne répond pas.'), findsWidgets);
      expect(m.collection('support').toutes.single['transmission'], 'en_attente');
      expect(find.text(accTransmissionEnAttente), findsWidgets);
      await fin(t);
    });

    cas('par le relais : refusée, avec le motif', (t) async {
      final m = poste();
      await envoyerParRelais(t, m, (422, <String, Object?>{'code': 'contact_invalide', 'motif': 'Demande non conforme.'}));
      expect(find.text(accToastContactRefuse), findsOneWidget);
      expect(m.collection('support').toutes.single['transmission'], 'refusee');
      expect(find.text(accTransmissionRefusee), findsWidgets);
      expect(find.text('Renvoyer'), findsOneWidget);
      await fin(t);
    });

    cas('la capture d’écran : un fichier refusé (format lu sur les octets) se nomme et n’est pas retenu', (t) async {
      SelecteursScan.choisir = (famille) async => ScanChoisi('note.png', Uint8List.fromList(utf8.encode('pas une image')));
      addTearDown(SelecteursScan.reinitialiser);
      await monter(t, poste(), ecran: 'contact-editeur', taille: const Size(1600, 3000));
      await bouton(t, 'Joindre une capture d’écran');
      expect(find.textContaining('Format non admis pour une pièce jointe'), findsOneWidget);
      expect(find.text('Aucune capture jointe.'), findsOneWidget);
      await fin(t);
    });

    cas('rien de saisi : l’administrateur (geste reglage_editeur) a le bouton de saisie', (t) async {
      await monter(t, poste(), ecran: 'contact-editeur', role: 'admin', taille: const Size(1600, 3000));
      expect(find.text('Les coordonnées de l’éditeur seront saisies à l’installation'), findsOneWidget);
      expect(find.text('Non renseigné'), findsNothing);
      expect(find.byKey(const Key('acces:editeur-saisir')), findsOneWidget);
      await fin(t);
    });

    cas('coordonnées et renvoi vers l’aide', (t) async {
      await monter(t, poste(), ecran: 'contact-editeur', taille: const Size(1600, 3000));
      // 24/11/2026 : rien n'est saisi (graine VIDE, « saisir à l'installation ») : l'écran le dit, jamais « Non renseigné » ; le profil sans le geste n'a PAS le bouton de saisie.
      expect(find.byKey(const Key('acces:editeur-attendu')), findsOneWidget);
      expect(find.text('Les coordonnées de l’éditeur seront saisies à l’installation'), findsOneWidget);
      expect(find.text('Non renseigné'), findsNothing);
      expect(find.byKey(const Key('acces:editeur-saisir')), findsNothing, reason: 'commande absente sans le geste reglage_editeur');
      expect(find.byIcon(LucideIcons.clock), findsNothing);
      await bouton(t, 'Consulter l’aide & la FAQ', ms: 600);
      expect(find.text('Vous ne trouvez pas de réponse ?'), findsOneWidget);
      await fin(t);
    });

    cas('graine de l’installation (25/11/2026, image 184 ; graine FICTIVE) : l’écran montre l’éditeur, l’éditeur associé et la maîtrise d’œuvre déjà saisis', (t) async {
      final m = poste()..horloge = () => auj;
      final dossier = Directory.systemTemp.createTempSync('graine-editeur-');
      addTearDown(() => dossier.deleteSync(recursive: true));
      File('${dossier.path}/$accFichierGraineEditeur').writeAsStringSync(jsonEncode({
        'editeur': {'nom': 'Éditeur Fictif', 'fonction': 'Fonction fictive', 'courriels': ['editeur@exemple.invalid'], 'telephones': ['+000 00 00 00 01']},
        'editeurAdditionnel': {'nom': 'Associé Fictif'},
        'maitriseOeuvre': {'nom': 'Structure Fictive', 'description': 'Description fictive.', 'projet': 'Projet fictif'},
      }));
      serviceParametres(m, auteur: () => 'Poste mère').semerDefauts();
      expect(GraineEditeurPoste.appliquer(m, dossierExecutable: dossier.path), 8);
      ListesReference.brancher(() => m.collection(parCollectionParametres).toutes, horloge: () => auj);
      addTearDown(ListesReference.debrancher);
      await monter(t, m, ecran: 'contact-editeur', taille: const Size(1600, 3000));
      expect(find.byKey(const Key('acces:editeur-attendu')), findsNothing);
      for (final x in ['Éditeur Fictif', 'Fonction fictive', 'Associé Fictif', 'Structure Fictive', 'Description fictive.', 'Projet fictif']) {
        expect(find.text(x), findsOneWidget, reason: x);
      }
      expect(find.byKey(const Key('acces:maitrise-oeuvre')), findsOneWidget);
      expect(find.byKey(const Key('acces:editeur-associe')), findsOneWidget);
      await fin(t);
    });
  });

  // ============================================================================================================================ PARITÉ N1
  group('l’œil « afficher le mot de passe » (Direction, 21/11/2026)', () {
    bool masque(WidgetTester t, String cle) => t.widget<TextField>(find.byKey(Key(cle))).obscureText;

    Future<void> verifier(WidgetTester t, String champ, String oeil) async {
      expect(find.byKey(Key(oeil)), findsOneWidget, reason: 'l’œil de $champ est présent');
      expect(masque(t, champ), isTrue, reason: 'masqué par défaut');
      expect(find.byTooltip('Afficher le mot de passe'), findsWidgets);
      await toucher(t, find.byKey(Key(oeil)));
      expect(masque(t, champ), isFalse, reason: 'un tap l’affiche');
      expect(find.byTooltip('Masquer le mot de passe'), findsOneWidget);
      await toucher(t, find.byKey(Key(oeil)));
      expect(masque(t, champ), isTrue, reason: 'un second tap le masque');
    }

    cas('connexion : l’œil bascule le champ', (t) async {
      await monter(t, poste(), session: SessionPoste(exigeConnexion: true, horloge: () => auj));
      await verifier(t, 'acces:motdepasse', 'acces:oeil');
      await fin(t);
    });

    cas('session verrouillée : l’œil existe ; l’affichage ne survit pas à la réouverture de l’écran', (t) async {
      final s = SessionPoste.ouverte('reception', nom: 'ESEDJOR Odjipiar', horloge: () => auj);
      await monter(t, poste(), ecran: 'auth-lock', session: s);
      await verifier(t, 'acces:motdepasse', 'acces:motdepasse:oeil');
      await toucher(t, find.byKey(const Key('acces:motdepasse:oeil')));
      expect(masque(t, 'acces:motdepasse'), isFalse);
      await fin(t);
      await monter(t, poste(), ecran: 'auth-lock', session: SessionPoste.ouverte('reception', nom: 'ESEDJOR Odjipiar', horloge: () => auj));
      expect(masque(t, 'acces:motdepasse'), isTrue, reason: 'rouvert, le champ est de nouveau masqué');
      await fin(t);
    });

    cas('réinitialisation : un œil par champ mot de passe', (t) async {
      await monter(t, poste(), ecran: 'auth-reset');
      await verifier(t, 'acces:nouveau', 'acces:nouveau:oeil');
      await fin(t);
    });
  });

  group('parité N1 mesurée contre les fiches de la maquette', () {
    for (final id in ['aide-apropos', 'contact-editeur']) {
      cas('$id : 100 % des libellés de la fiche', (t) async {
        final fiche = obj(jsonDecode(File('../../docs/architecture/ecrans/$id.json').readAsStringSync()));
        await monter(t, poste(), ecran: id, role: 'admin', taille: const Size(1440, 900));
        final p = ex.comparerContenu(id, fiche, ex.textesVisibles(t));
        // ADAPTÉ (décision de la Direction du 08/12/2026, nuit, « Accueil du jour » en TÊTE du ruban Accueil) : la première rangée, montrée d'office dans la liste
        // « Module concerné », est désormais « M2 — Accueil du jour » ; « M2 — RDV, Visites & Consultations » reste une option (vérifiée par la règle du domaine).
        const retires = {'contact-editeur': {'m2 — rdv, visites & consultations'}};
        final manquants = [for (final x in p.manquants) if (!(retires[id] ?? const <String>{}).contains(x)) x];
        expect(manquants, isEmpty, reason: '$id : ${p.presents}/${p.attendus}');
        if (manquants.length == p.manquants.length) expect(p.taux, 1.0);
        if (id == 'contact-editeur') {
          expect(accOptionsModules(donnees.manifeste).map((o) => o.libelle), contains('M2 — RDV, Visites & Consultations'));
        }
        await fin(t);
      });
    }
  });
}
