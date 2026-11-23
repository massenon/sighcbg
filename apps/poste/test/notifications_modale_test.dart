import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/auth/acc_session.dart';
import 'package:sigh_poste/modules/cfg/cfb_notifications.dart' show CfbAudio;

import 'acces_test.dart' show auj, bouton, fin, monter, poste, saisir;
import 'aide_polices.dart';

/// Direction, 23/11/2026 : « le son doit s'accompagner d'une MODALE de notification, même si l'écran est verrouillé ; au déverrouillage, la modale de
/// notifications s'affiche automatiquement ». Horloge injectée, lanceur de son injecté (aucun processus réel, aucun son réel).
void main() {
  setUpAll(chargerPolices);

  late List<String> lancements;
  late bool Function() dispoAvant;
  late Future<({int code, String sortie})> Function(String, List<String>, Duration) lanceurAvant;

  setUp(() {
    lancements = [];
    dispoAvant = CfbAudio.disponible;
    lanceurAvant = CfbAudio.lanceur;
    CfbAudio.disponible = () => true;
    CfbAudio.lanceur = (exe, args, delai) async {
      lancements.add(exe);
      return (code: 0, sortie: '');
    };
  });
  tearDown(() {
    CfbAudio.disponible = dispoAvant;
    CfbAudio.lanceur = lanceurAvant;
    ToastsSigh.viderPourTests();
  });

  void notifier(dynamic m, String id, String titre, {String priorite = 'haute'}) =>
      // Une alerte REÇUE d'ailleurs (autre poste, synchronisation) : posée sans auteur local, donc elle ouvre la modale.
      m.collection('notifications').ajouterSansJournal({'id': id, 'statut': 'actif', 'titre': titre, 'detail': 'Détail $id', 'priorite': priorite, 'poste': 'tous'});

  Future<void> laisser(WidgetTester t) async {
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
  }

  // Le son n'est réellement lancé que sur Windows et macOS (ailleurs, bip de la plateforme : rien à compter).
  final sonCompte = Platform.isWindows || Platform.isMacOS;

  testWidgets('une alerte sonnée ouvre la modale (titre, gravité, heure, Voir/Acquitter/Plus tard) ; le son est joué une fois ; plusieurs alertes = une seule modale', (t) async {
    final m = poste();
    final s = SessionPoste.ouverte('reception', horloge: () => auj);
    await monter(t, m, ecran: 'aide-apropos', session: s);
    expect(find.text('Nouvelles notifications'), findsNothing, reason: 'aucune notification : aucune modale');
    notifier(m, 'N1', 'Résultat à relire');
    await laisser(t);
    expect(find.text('Nouvelles notifications'), findsOneWidget);
    expect(find.text('Résultat à relire'), findsOneWidget);
    expect(find.text('Important'), findsNothing);
    expect(find.text('Critique'), findsOneWidget, reason: 'la gravité est dite');
    expect(find.text('10 h 00'), findsOneWidget, reason: 'l’heure de réception (horloge injectée)');
    expect(find.byKey(const Key('alerte-acquitter:poste:N1')).evaluate().length + find.widgetWithText(BoutonSigh, 'Acquitter').evaluate().length, greaterThan(0));
    expect(find.widgetWithText(BoutonSigh, 'Plus tard'), findsOneWidget);
    if (sonCompte) expect(lancements, hasLength(1), reason: 'un son pour la notification');
    notifier(m, 'N2', 'Autre alerte');
    await laisser(t);
    expect(find.text('Nouvelles notifications'), findsOneWidget, reason: 'une seule modale, pas deux empilées');
    expect(find.text('Résultat à relire'), findsOneWidget);
    expect(find.text('Autre alerte'), findsOneWidget);
    // « Plus tard » ferme et vide la file ; les alertes restent à la cloche.
    await bouton(t, 'Plus tard');
    await laisser(t);
    expect(find.text('Nouvelles notifications'), findsNothing);
    await fin(t);
  });

  testWidgets('« Acquitter » retire la ligne ; la file vide, la modale se ferme', (t) async {
    final m = poste();
    final s = SessionPoste.ouverte('reception', horloge: () => auj);
    await monter(t, m, ecran: 'aide-apropos', session: s);
    notifier(m, 'N1', 'Résultat à relire');
    await laisser(t);
    await bouton(t, 'Acquitter');
    await laisser(t);
    expect(find.text('Nouvelles notifications'), findsNothing);
    await fin(t);
  });

  for (final (nom, valeur) in [
    ('son coupé', {'visuel': true, 'son': false, 'profil': 'standard', 'temporisation': 30}),
    ('profil silencieux', {'visuel': true, 'son': true, 'profil': 'silencieux', 'temporisation': 30}),
  ]) {
    testWidgets('$nom : AUCUN son, mais la modale s’ouvre (décision du 23/11/2026) ; « Acquitter » la referme', (t) async {
      final m = poste();
      m.collection('reglages').inserer({'id': 'notificationsSon', 'statut': 'actif', 'valeur': valeur});
      final s = SessionPoste.ouverte('reception', horloge: () => auj);
      await monter(t, m, ecran: 'aide-apropos', session: s);
      notifier(m, 'N1', 'Résultat à relire');
      await laisser(t);
      expect(find.text('Nouvelles notifications'), findsOneWidget);
      expect(find.text('Résultat à relire'), findsOneWidget);
      expect(lancements, isEmpty, reason: 'pas de son');
      await bouton(t, 'Acquitter');
      await laisser(t);
      expect(find.text('Nouvelles notifications'), findsNothing);
      await fin(t);
    });
  }

  testWidgets('réglage « notifications visuelles » fermé : le son joue, aucune modale', (t) async {
    final m = poste();
    m.collection('reglages').inserer({'id': 'notificationsSon', 'statut': 'actif', 'valeur': {'visuel': false, 'son': true, 'profil': 'standard', 'temporisation': 30}});
    final s = SessionPoste.ouverte('reception', horloge: () => auj);
    await monter(t, m, ecran: 'aide-apropos', session: s);
    notifier(m, 'N1', 'Résultat à relire');
    await laisser(t);
    expect(find.text('Nouvelles notifications'), findsNothing);
    if (sonCompte) expect(lancements, hasLength(1));
    await fin(t);
  });

  testWidgets('écran verrouillé : le son est joué, la modale ne dit que le nombre ; au déverrouillage la liste complète s’ouvre seule', (t) async {
    final m = poste();
    final s = SessionPoste.ouverte('reception', nom: 'ESEDJOR Odjipiar', horloge: () => auj);
    await monter(t, m, ecran: 'aide-apropos', session: s);
    expect(s.verrouillerMaintenant('aide-apropos'), isTrue);
    await laisser(t);
    notifier(m, 'N1', 'Résultat à relire');
    notifier(m, 'N2', 'Patient KOFFI : résultat à relire', priorite: 'normale');
    notifier(m, 'N3', 'Troisième alerte');
    await laisser(t);
    expect(find.text('3 nouvelles notifications'), findsOneWidget, reason: 'texte neutre : un nombre');
    for (final texte in ['Résultat à relire', 'Patient KOFFI : résultat à relire', 'Troisième alerte', 'Voir', 'Acquitter']) {
      expect(find.text(texte), findsNothing, reason: 'RG-13 : rien de nominatif ni de détaillé sur un écran verrouillé ($texte)');
    }
    if (sonCompte) expect(lancements, isNotEmpty, reason: 'le son est joué même verrouillé (sonner n’expose aucune donnée)');
    // La modale couvre l'écran verrouillé : « Fermer » la range sans rien perdre, puis on déverrouille.
    await bouton(t, 'Fermer');
    await laisser(t);
    expect(find.text('3 nouvelles notifications'), findsNothing);
    await saisir(t, 'acces:motdepasse', 'secret');
    await bouton(t, 'Déverrouiller', ms: 400);
    await laisser(t);
    expect(s.etat, EtatSession.connectee);
    expect(find.text('Nouvelles notifications'), findsOneWidget, reason: 'au déverrouillage, la modale s’ouvre d’elle-même');
    expect(find.text('Résultat à relire'), findsOneWidget);
    expect(find.text('Troisième alerte'), findsOneWidget);
    expect(find.text('3 nouvelles notifications'), findsNothing);
    await bouton(t, 'Plus tard');
    await fin(t);
  });

  testWidgets('déverrouillage sans aucune notification : aucune modale', (t) async {
    final m = poste();
    final s = SessionPoste.ouverte('reception', horloge: () => auj);
    await monter(t, m, ecran: 'aide-apropos', session: s);
    s.verrouillerMaintenant('aide-apropos');
    await laisser(t);
    await saisir(t, 'acces:motdepasse', 'secret');
    await bouton(t, 'Déverrouiller', ms: 400);
    await laisser(t);
    expect(s.etat, EtatSession.connectee);
    expect(find.text('Nouvelles notifications'), findsNothing);
    expect(find.textContaining('nouvelle'), findsNothing);
    await fin(t);
  });

  testWidgets('mes propres alertes n’ouvrent pas la modale (le son peut jouer) ; celle d’un autre compte l’ouvre', (t) async {
    final m = poste();
    final s = SessionPoste.ouverte('reception', horloge: () => auj);
    await monter(t, m, ecran: 'aide-apropos', session: s);
    // Une notification provoquée par la personne connectée, sur ce poste, pendant son propre geste.
    m.collection('notifications').inserer({'id': 'N1', 'statut': 'actif', 'titre': 'Clôture démarrée', 'priorite': 'haute', 'poste': 'tous'});
    await laisser(t);
    expect(m.collection('notifications').auteursLocaux['N1'], m.cleActeur, reason: 'l’auteur local est retenu en mémoire, hors de la fiche');
    // L'insertion du test passe par la même voie que le geste : pour simuler l'alerte venue d'ailleurs, on la pose sans auteur local.
    m.collection('notifications').ajouterSansJournal({'id': 'N2', 'statut': 'actif', 'titre': 'Alerte reçue d’ailleurs', 'priorite': 'haute', 'poste': 'tous'});
    await laisser(t);
    expect(find.text('Alerte reçue d’ailleurs'), findsOneWidget);
    expect(find.text('Clôture démarrée'), findsNothing, reason: 'mon propre geste ne s’annonce pas en modale');
    await fin(t);
  });
}
