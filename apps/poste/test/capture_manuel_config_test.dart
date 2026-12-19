import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sigh_poste/core/service_parametres.dart' show serviceParametres;
import 'package:sigh_poste/mere/client_mere.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/controleur_poste.dart';
import 'package:sigh_poste/modules/cfg/cfb_commun.dart' show cfbIdPlanDuSite, cfbPoserReglage;
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/core/parametres_poste.dart' show ParametresPoste, StockageMemoire;
import 'package:sigh_poste/mere/activation.dart';
import 'package:sigh_poste/modules/auth/acc_session.dart';
import 'package:sigh_poste/donnees/base_portable_poste.dart';
import 'package:sigh_poste/donnees/cle_clinique_poste.dart';
import 'package:sigh_poste/donnees/maj_poste.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show AccCompte, Agent, agentDemonstration, DroitsGestes, epRoleFileul, colFichesAide, cleEchecsDeverrouillage;
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/core/identifiants.dart' show ServiceIdentifiants;
import 'package:sigh_poste/modules/auth/acc_session.dart';
import 'package:sigh_poste/sync/config_pair.dart';
import 'package:sigh_poste/sync/config_smtp.dart';
import 'package:sigh_poste/shell/coque.dart';

import 'activation_test.dart' show FauxService;
import 'aide_polices.dart';
import 'aide_prix.dart' show semerPrix;
import 'aide_session_caisse.dart' show ouvrirSessionDeTest;
import 'capture_manuel_test.dart'
    show anonymiser, attendre, choisir, defilerVers, saisir, toucherBouton, toucherCle, toucherClePrefixe, toucherIcone, toucherIconeN, toucherTexte, factureAVersements;
import 'controle_noms_manuel_test.dart' show nomsReels, trouves;
import 'm14_aide.dart' as a show saisir, choisirM14, toucherM14, cocher;
import '../tool/jeu_baguidi/types_piece_historiques.dart' show typesPieceHistoriques;

/// CAPTURES DU CHAPITRE « SYSTÈME ▸ CONFIGURATION CLINIQUE » du manuel administrateur (docs/manuels/src/admin/ch-configuration-clinique.html).
/// Chaque capture est un vrai rendu Flutter (polices réelles, jeu de démonstration LIVRÉ, noms du personnel neutralisés), écrit en PNG + JSON de repères
/// (rectangles des boutons, clés, onglets) dans docs/manuels/src/admin/captures/cfg-NN-sujet.{png,json}. Les données ajoutées (prix, services, fiches) sont
/// FICTIVES. Le test de couverture (dernier du fichier) lit l'inventaire docs/modifications/manuel-m2-inventaire.md et échoue si un écran n'a aucune capture.
/// Sur demande seulement : `SIGH_CAPTURES=1 flutter test test/capture_manuel_config_test.dart` (dossier par défaut : docs/manuels/src/admin/captures).
final bool _actif = Platform.environment['SIGH_CAPTURES'] != null;
final String _sortie = Platform.environment['SIGH_CAPTURES'] != null && Platform.environment['SIGH_CAPTURES']!.length > 1
    ? Platform.environment['SIGH_CAPTURES']!
    : '../../docs/manuels/src/admin/captures';
final _donnees = DonneesNavigation.depuisDossier();
final _le = DateTime(2026, 11, 16, 10);
final _nomsReels = nomsReels();
const _taille = Size(1440, 900);

typedef Geste = Future<void> Function(WidgetTester t);

class Cap {
  const Cap(this.nom, this.ecran, {this.role = 'admin', this.gestes = const [], this.taille = _taille, this.preparer, this.aussi = const [], this.poste = false, this.connexion = false, this.mere = false, this.sessionPour});
  final String nom;
  final String ecran;
  final String role;
  final List<Geste> gestes;
  final Size taille;
  final FutureOr<void> Function(Magasin m)? preparer;

  /// Autres écrans de l'inventaire que cette capture montre aussi (la modale d'un écran, par exemple).
  final List<String> aussi;

  /// Écran qui ne se monte qu'avec le contrôleur du poste (« Ce poste »).
  final bool poste;

  /// Écran d'accès : la session exige la connexion.
  final bool connexion;

  /// Écran servi par le poste MÈRE (les réglages datés ne s'écrivent que sur la mère).
  final bool mere;

  /// Session fabriquée pour la capture (écran verrouillé d'un compte qui a un mot de passe).
  final SessionPoste Function(Magasin m)? sessionPour;

  Cap avecNom(String n) => Cap(n, ecran, role: role, gestes: gestes, taille: taille, preparer: preparer, aussi: aussi, poste: poste, connexion: connexion, mere: mere, sessionPour: sessionPour);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Gestes
// ---------------------------------------------------------------------------------------------------------------------------------------------

Geste champ(String nom, String texte) => (t) async {
      final f = find.descendant(of: find.byKey(Key('kit:champ:$nom')), matching: find.byType(TextField));
      if (f.evaluate().length != 1) {
        debugPrint('champ introuvable : $nom');
        return;
      }
      await a.saisir(t, nom, texte);
    };
/// Choisit une date (sélecteur du système : saisie au clavier « mm/jj/aaaa » puis OK).
Geste dateChamp(String nom, String jour) => (t) async {
      final f = find.descendant(of: find.byKey(Key('kit:champ:$nom')), matching: find.byType(InkWell));
      if (f.evaluate().isEmpty) {
        debugPrint('date introuvable : $nom');
        return;
      }
      await a.toucherM14(t, f.first);
      await t.pump(const Duration(milliseconds: 400));
      await t.tap(find.byIcon(Icons.edit_outlined));
      await t.pump(const Duration(milliseconds: 300));
      await t.enterText(find.descendant(of: find.byType(Dialog), matching: find.byType(TextField)).first, jourFr(jour));
      await t.pump();
      await t.tap(find.text('OK'));
      await t.pump(const Duration(milliseconds: 1000));
    };
Geste liste(String nom, String cible) => (t) => a.choisirM14(t, nom, cible);
Geste coche(String nom) => (t) => a.cocher(t, nom);
Geste onglet(String id) => toucherCle('kit:onglet:$id');
Geste clique(String cle) => toucherCle(cle);

/// Une suite de gestes en un seul.
Geste suite(List<Geste> g) => (t) async {
      for (final x in g) {
        await x(t);
      }
    };

/// Fait défiler le panneau du ruban (méga-menu) vers le bas.
Geste defilerPanneau([double dy = -300]) => (t) async {
      final f = find.byKey(const Key('panneau-ruban'));
      if (f.evaluate().isEmpty) return;
      await t.drag(f, Offset(0, dy), warnIfMissed: false);
      await _pomper(t, 4);
    };

/// Ouvre l'onglet de domaine « Système » du ruban (panneau déplié).
Geste ouvrirRubanSysteme = toucherCle('domaine-Système');

/// Défile la page jusqu'au texte (la carte d'un réglage loin dans la liste).
Geste vers(String texte) => defilerVers(texte);

Future<void> ouvrirCapture(WidgetTester t, Cap c) async {}

Future<void> _pomper(WidgetTester t, [int n = 4]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}

Size _tailleCourante = _taille;
List<double> _rect(Rect r) => [r.left, r.top, r.width, r.height].map((v) => (v * 10).roundToDouble() / 10).toList();
bool _visible(Rect r) => r.width > 0 && r.height > 0 && r.right > 0 && r.bottom > 0 && r.left < _tailleCourante.width && r.top < _tailleCourante.height;

Rect? _boite(Element e) {
  final ro = e.renderObject;
  if (ro is! RenderBox || !ro.hasSize || !ro.attached) return null;
  return ro.localToGlobal(Offset.zero) & ro.size;
}

Map<String, Object?> _reperes(WidgetTester t) {
  final boutons = <Map<String, Object?>>[];
  for (final e in find.byType(BoutonSigh).evaluate()) {
    final r = _boite(e);
    if (r != null && _visible(r)) boutons.add({'libelle': (e.widget as BoutonSigh).libelle, 'rect': _rect(r)});
  }
  for (final e in find.byType(BoutonIcone).evaluate()) {
    final r = _boite(e);
    if (r != null && _visible(r)) boutons.add({'libelle': (e.widget as BoutonIcone).libelle, 'icone': true, 'rect': _rect(r)});
  }
  for (final e in find.byWidgetPredicate((w) => w is Semantics && (w.properties.label ?? '').startsWith('Sélectionner')).evaluate()) {
    final r = _boite(e);
    if (r != null && _visible(r)) boutons.add({'libelle': (e.widget as Semantics).properties.label, 'case': true, 'rect': _rect(r)});
  }
  final cles = <String, Object?>{};
  for (final e in find.byWidgetPredicate((w) => w.key is ValueKey<String>).evaluate()) {
    final k = (e.widget.key as ValueKey<String>).value;
    if (k.startsWith('[') || cles.containsKey(k)) continue;
    final r = _boite(e);
    if (r != null && _visible(r)) cles[k] = _rect(r);
  }
  final infos = <Map<String, Object?>>[];
  for (final e in find.byType(Tooltip).evaluate()) {
    final w = e.widget as Tooltip;
    final r = _boite(e);
    if (r != null && (w.message ?? '').isNotEmpty && _visible(r)) infos.add({'message': w.message, 'rect': _rect(r)});
  }
  final onglets = <Map<String, Object?>>[];
  for (final e in find.byType(Tab).evaluate()) {
    final r = _boite(e);
    if (r != null && _visible(r)) onglets.add({'libelle': (e.widget as Tab).text ?? '', 'rect': _rect(r)});
  }
  return {'boutons': boutons, 'cles': cles, 'infobulles': infos, 'onglets': onglets};
}

/// La liste ordonnée des captures du chapitre : le numéro (cfg-NN) est le rang dans la liste.
List<Cap> _liste() {
  final brut = _brutes();
  return [for (var i = 0; i < brut.length; i++) brut[i].avecNom('cfg-${_nn(i)}-${brut[i].nom}')];
}

List<Cap> _brutes() => [
      // ---- Le ruban Système et le méga-menu « Configuration clinique ».
      Cap('ruban-systeme', 'hub-cfg', gestes: [ouvrirRubanSysteme], aussi: ['hub-m14']),
      Cap('hub-configuration', 'hub-cfg', taille: Size(1440, 1750)),
      Cap('hub-securite', 'hub-m14', taille: Size(1440, 1000)),
      Cap('hub-importation', 'hub-imp', taille: Size(1440, 1900)),
      Cap('cartes-parametres', 'parametres-hub', taille: Size(1440, 2400)),
      ..._tarifs(),
      ..._ref(),
      ..._fisc(),
      ..._sys(),
      ..._validationEtEnvois(),
      ..._caisseEtVerrou(),
      ..._nouveautes2411(),
      Cap('sonorisation-ecran', 'cfg-sonorisation', taille: Size(1440, 2400)),
      // 07/12/2026 (administration v3, passe d'intégration) : l'import du répertoire des ambulances, en fin de liste : aucun numéro ne bouge.
      Cap('import-ambulances', 'imp-ambulances', taille: Size(1440, 1000)),
      // 07/12/2026 (Configuration v2) : l'import des catégories BI-RADS du radiologue, en fin de liste : aucun numéro ne bouge.
      Cap('import-birads', 'imp-birads', taille: Size(1440, 1000)),
      // 07/12/2026 (passe d'intégration) : les imports CIM-10 et tranches d'âge, rattachés à la rangée « Importation », en fin de liste : aucun numéro ne bouge.
      Cap('import-pathologies', 'imp-pathologies', taille: Size(1440, 1000)),
      Cap('import-tranches-age', 'imp-tranches-age', taille: Size(1440, 1000)),
    ];


// ---------------------------------------------------------------------------------------------------------------------------------------------
// Validation d'une fiche d'aide (deux comptes) et test d'envoi de la messagerie (faux serveur local) : captures ajoutées après les 179 premières.
// ---------------------------------------------------------------------------------------------------------------------------------------------
/// Une fiche proposée par UN AUTRE auteur : celui qui est connecté (la Direction) peut donc la valider.
void _ficheAutreAuteur(Magasin m) => m.collection(colFichesAide).remplacerContenu([
      {
        'id': 'FAI-AUTRE',
        'type': 'aide',
        'statut': 'proposee',
        'titre': 'Enregistrer un courrier entrant',
        'motsCles': ['courrier entrant', 'courrier arrivée'],
        'roles': <String>[],
        'ecrans': <String>[],
        'etapes': ['Ouvrir l’écran du courrier', 'Choisir « arrivée »', 'Enregistrer'],
        'auteurId': 'U-AUTRE',
        'auteurNom': 'AGENT01 Démo',
        'creeLe': '2026-11-16T08:00:00Z',
      }
    ]);

/// Un serveur SMTP de démonstration (sans chiffrement ni authentification) sur le port libre de cette machine ; le test d'envoi de l'écran s'y adresse.
Geste _smtpRemplir({required bool envoyer}) => (t) async {
      final dossier = Directory.systemTemp.createTempSync('cap-smtp');
      EtatSmtpPoste.dossier = dossier.path;
      ConfigPairPoste.cleLocale = List<int>.generate(32, (i) => i + 1);
      final serveur = (await t.runAsync(() => ServerSocket.bind(InternetAddress.loopbackIPv4, 0)))!;
      serveur.listen((c) {
        c.write('220 demo ESMTP\r\n');
        var donnees = false;
        c.cast<List<int>>().transform(utf8.decoder).transform(const LineSplitter()).listen((l) {
          if (donnees) {
            if (l == '.') {
              donnees = false;
              c.write('250 OK\r\n');
            }
            return;
          }
          final u = l.toUpperCase();
          if (u.startsWith('EHLO') || u.startsWith('HELO')) {
            c.write('250-demo\r\n250 8BITMIME\r\n');
          } else if (u.startsWith('DATA')) {
            donnees = true;
            c.write('354 go\r\n');
          } else if (u.startsWith('QUIT')) {
            c.write('221 bye\r\n');
            c.close();
          } else {
            c.write('250 OK\r\n');
          }
        });
      });
      addTearDown(() async {
        await serveur.close();
        EtatSmtpPoste.oublierFilesPourTests();
        EtatSmtpPoste.dossier = null;
        ConfigPairPoste.cleLocale = null;
      });
      await a.saisir(t, 'serveur', '127.0.0.1');
      await a.saisir(t, 'port', '${serveur.port}');
      await a.saisir(t, 'expediteur', 'clinique@exemple.test');
      await a.choisirM14(t, 'chiffrement', 'Aucun (déconseillé)');
      await a.saisir(t, 'destinataire', 'direction@exemple.test');
      if (!envoyer) return;
      await a.toucherM14(t, find.widgetWithText(BoutonSigh, 'Enregistrer la messagerie'));
      await a.toucherM14(t, find.widgetWithText(BoutonSigh, 'Envoyer un message de test'));
      for (var i = 0; i < 120 && find.textContaining('Message de test envoyé').evaluate().isEmpty; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await t.pump(const Duration(milliseconds: 50));
      }
    };

List<Cap> _validationEtEnvois() => [
      Cap('fiches-aide-proposee', 'cfg-fiches-aide', role: 'direction', taille: Size(1440, 2300), preparer: _ficheAutreAuteur),
      Cap('fiches-aide-valider', 'cfg-fiches-aide', role: 'direction', taille: Size(1440, 2300), preparer: _ficheAutreAuteur, gestes: [toucherCle('aide:valider:FAI-AUTRE')]),
      Cap('fiches-aide-validee', 'cfg-fiches-aide', role: 'direction', taille: Size(1440, 2300), preparer: _ficheAutreAuteur, gestes: [toucherCle('aide:valider:FAI-AUTRE'), toucherCle('aide:valider-ok')]),
      Cap('fiches-aide-auteur-refus', 'cfg-fiches-aide', role: 'direction', taille: Size(1440, 2300), gestes: [
        toucherCle('aide:nouvelle'),
        champ('titre', 'Ma fiche'),
        champ('motsCles', 'ma fiche'),
        champ('etapes', 'Une étape'),
        toucherCle('aide:enregistrer'),
        toucherClePrefixe('aide:valider:'),
        toucherCle('aide:valider-ok'),
      ]),
      Cap('smtp-rempli', 'cfg-smtp', taille: Size(1440, 1900), gestes: [_smtpRemplir(envoyer: false)]),
      Cap('smtp-test-envoye', 'cfg-smtp', taille: Size(1440, 2100), gestes: [_smtpRemplir(envoyer: true)]),
      Cap('fiscalite-regimes-choisis', 'cfg-fiscalite', taille: _grand, gestes: [liste('regimeTva', 'Exonéré de TVA'), liste('regimeImposition', 'Régime du réel simplifié'), vers('Dénomination sociale')]),
    ];
// ---------------------------------------------------------------------------------------------------------------------------------------------
// Caisse du 23/11/2026 : plafond des versements, état de caisse par modalité, rapprochement Mobile Money ; verrou de session (10 échecs, déconnexion complète).
// ---------------------------------------------------------------------------------------------------------------------------------------------
Map<String, Object?> _vers(String id, num montant, String type, {String? op, String ref = '', String sens = 'versement', String? annule, String jour = '2026-11-16'}) => {
      'id': id,
      'numero': 'VRS-2026-0000$id',
      'factureId': 'F-$id',
      'factureNumero': 'FN-2026-0000$id',
      'sens': sens,
      if (annule != null) 'annule': annule,
      'montant': montant,
      'type': type,
      'typeLibelle': type == 'especes' ? 'Espèces' : 'Mobile Money',
      if (op != null) 'modaliteLibelle': op,
      if (ref.isNotEmpty) 'reference': ref,
      'date': jour,
      'dateHeure': '${jour}T09:00:00.000',
      'statut': 'actif',
    };

void _versementsDuJour(Magasin m) {
  for (final v in [
    _vers('1', 5000, 'mobile_money', op: 'MTN', ref: 'MP26.1234'),
    _vers('2', 3000, 'mobile_money', op: 'Moov', ref: 'MV-77'),
    _vers('3', 4000, 'especes'),
    _vers('4', 2000, 'mobile_money', op: 'MTN', ref: 'ANNULEE-9'),
    _vers('5', 2000, 'mobile_money', op: 'MTN', ref: 'ANNULEE-9', sens: 'contrepassation', annule: '4'),
    _vers('6', 1000, 'especes', jour: '2026-11-15'),
    _vers('7', 1000, 'especes', sens: 'contrepassation', annule: '6'),
  ]) {
    m.collection('versements').inserer(v);
  }
}

const _releve = 'MP26.1234 ; 5000\nMV-77 ; 2500\nINCONNUE ; 100\nmp26.1234 ; 5000';

/// Compte de démonstration muni d'un mot de passe, écran verrouillé : la session est rendue à la capture par [_sessionVerrou].
SessionPoste? _sessionVerrou;
Future<void> _comptePourVerrou(Magasin m) async {
  final u = m.collection('utilisateurs').actives.firstWhere((x) => '${x['identifiant']}'.isNotEmpty);
  await ServiceIdentifiants.de(m).definir('${u['id']}', 'Secret-demo-2026', par: 'capture', doitChanger: false, maintenant: _le);
  _sessionVerrou = SessionPoste(
      exigeConnexion: true,
      horloge: () => _le,
      compte: AccCompte(identifiant: '${u['identifiant']}', nom: 'AGENT01 Démo', role: 'reception', agent: Agent(utilisateurId: '${u['id']}', nom: 'AGENT01 Démo', role: 'reception')));
}

Geste _verrouEtEchecs(int n) => (t) async {
      _sessionVerrou!.verrouillerMaintenant('aide-apropos');
      await _pomper(t, 4);
      for (var i = 1; i <= n; i++) {
        await t.enterText(find.byKey(const Key('acces:motdepasse')), 'mauvais-$i');
        await t.pump();
        await t.tap(find.widgetWithText(BoutonSigh, 'Déverrouiller').first);
        for (var k = 0; k < 8; k++) {
          await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
          await t.pump(const Duration(milliseconds: 60));
        }
      }
    };

/// La facture à régler ET la session de caisse ouverte au nom de l'agent que la coque posera pour le caissier (sans elle, la caisse est verrouillée).
void _factureEtSession(Magasin m) {
  factureAVersements(m);
  m.poserActeur(agentDemonstration('caissier', nom: 'Caissier'));
  ouvrirSessionDeTest(m);
}

List<Cap> _caisseEtVerrou() => [
      Cap('etat-caisse-modalite', 'm8-etat-caisse-modalite', role: 'comptable', taille: Size(1440, 1300), preparer: _versementsDuJour),
      Cap('rapprochement-liste', 'm8-rapprochement-mm', role: 'comptable', taille: Size(1440, 1300), preparer: _versementsDuJour),
      Cap('rapprochement-releve', 'm8-rapprochement-mm', role: 'comptable', taille: Size(1440, 1500), preparer: _versementsDuJour, gestes: [champ('releve', _releve)]),
      Cap('rapprochement-resultat', 'm8-rapprochement-mm', role: 'comptable', taille: Size(1440, 1900), preparer: _versementsDuJour, gestes: [champ('releve', _releve), clique('rapprochement:lancer'), attendre(4)]),
      Cap('rapprochement-lecture-seule', 'm8-rapprochement-mm', role: 'caissier', taille: Size(1440, 1100), preparer: _versementsDuJour),
      Cap('versement-superieur-au-du', 'm8-caisse', role: 'caissier', taille: Size(1440, 1400), preparer: _factureEtSession, gestes: [toucherIconeN('Encaisser', 0), choisir('versement_type', 'Espèces'), champ('versement_montant', '9000'), toucherBouton('Ajouter un versement')]),
      Cap('verrou-mot-de-passe-faux', 'aide-apropos', taille: Size(1440, 900), preparer: _comptePourVerrou, sessionPour: (m) => _sessionVerrou!, gestes: [_verrouEtEchecs(1)]),
      // Depuis le 01/12/2026, aucune déconnexion par défaut (0) : la capture montre une clinique qui a RÉGLÉ le paramètre à 10.
      Cap('verrou-dix-echecs', 'aide-apropos', taille: Size(1440, 900), preparer: (m) async {
        await _comptePourVerrou(m);
        serviceParametres(m, auteur: () => 'Administrateur').regler(cleEchecsDeverrouillage, 10, '2026-01-01');
      }, sessionPour: (m) => _sessionVerrou!, gestes: [_verrouEtEchecs(10)]),
      Cap('parametre-verrou', 'cfg-systeme', mere: true, taille: Size(1440, 3800), gestes: [onglet('parametres'), vers('Mots de passe erronés au verrou avant déconnexion complète')]),
    ];
// @@BLOCS
/// Les services d'export, de mise à jour et de clé que le poste branche au démarrage : sur un dossier de données d'exemple.
Future<void> _servicesBase(Magasin m) async {
  final dossier = Directory('${Directory.systemTemp.path}/SIGHCBG/donnees')..createSync(recursive: true);
  bool peut(String g) => DroitsGestes(fiches: m.collection('rbac').actives).peut('admin', g);
  final base = ServiceBasePortable(magasin: m, dossierDonnees: dossier.path, role: () => epRoleFileul, cleClinique: () async => List<int>.generate(32, (i) => (i * 17 + 3) % 256), peut: peut)..installer();
  ServiceMiseAJour(magasin: m, dossierDonnees: dossier.path, base: base, role: () => epRoleFileul, peut: peut, versionCourante: '0.1.0').installer();
  ServiceCleClinique(magasin: m, dossierDonnees: dossier.path, peut: peut).installer();
}

final List<Cap> _captures = [
  if (Platform.environment['SIGH_SURVEY'] != null)
    for (final id in Platform.environment['SIGH_SURVEY']!.split(',')) Cap('survey-$id', id, taille: const Size(1440, 1300)),
  ..._liste(),
];

String _nn(int i) => (i + 1).toString().padLeft(2, '0');


void main() {
  setUpAll(() async {
    // Nettoyage demandé (SIGH_NETTOYER=1) : les anciennes captures cfg-*.png/json d'un numérotage précédent ne doivent pas rester à côté des nouvelles.
    if (_actif && Platform.environment['SIGH_NETTOYER'] != null && Directory(_sortie).existsSync()) {
      for (final f in Directory(_sortie).listSync().whereType<File>()) {
        final n = f.uri.pathSegments.last;
        if (n.startsWith('cfg-') && (n.endsWith('.png') || n.endsWith('.json'))) f.deleteSync();
      }
    }
    await chargerPolices();
    final monospace = FontLoader('monospace');
    for (final f in ['Regular', 'Bold']) {
      monospace.addFont(Future.value(ByteData.view(File('assets/polices/pdf/LiberationMono-$f.ttf').readAsBytesSync().buffer)));
    }
    await monospace.load();
  });
  setUp(() => CoquePoste.panneauOuvertAuDemarrage = false);
  tearDown(ToastsSigh.viderPourTests);

  // Lot (SIGH_LOT=de-a, rangs à partir de 1) : un processus de capture long se découpe ; la numérotation ne change pas.
  final lot = Platform.environment['SIGH_LOT']?.split('-').map(int.parse).toList();
  for (final c in _captures) {
    final rang = int.tryParse(RegExp(r'^cfg-(\d+)-').firstMatch(c.nom)?.group(1) ?? '') ?? 0;
    testWidgets('capture config : ${c.nom}', skip: !_actif || (lot != null && (rang < lot[0] || rang > lot[1])), (t) async {
      _tailleCourante = c.taille;
      t.view.physicalSize = c.taille;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      final m = anonymiser(Magasin.depuisDossier(Magasin.collectionsDuJeu, 'assets/donnees/jeu'), Magasin.collectionsDuJeu);
      // Le jeu livré ne porte plus aucun type de pièce (Direction, 25/11/2026) : les captures montrent ceux que le classeur recharge (`docs/donnees-livrees/types-pieces-certifiantes.xlsx`).
      if (m.collection('typesPiece').toutes.isEmpty) m.collection('typesPiece').remplacerContenu(typesPieceHistoriques());
      await t.runAsync(() async => c.preparer?.call(m));
      await t.pumpWidget(RepaintBoundary(
          key: const Key('cap-cfg'),
          child: SighPoste(
              key: UniqueKey(),
              donnees: _donnees,
              config: ConfigPoste(mode: c.mere ? ModePoste.mere : ModePoste.fileul, role: c.role),
              client: c.mere ? ClientMere(base: Uri.parse('http://x'), secretAdmin: 's', client: MockClient((r) async => http.Response('[]', 200))) : null,
              controleur: c.poste
                  ? ControleurPoste(
                      activation: ActivationMere(
                          stockage: StockageMemoire(const ParametresPoste(uuidPoste: 'poste-demo')), service: FauxService(), relaisPour: (_, __) => throw StateError('hors ligne')),
                      config: ConfigPoste(mode: ModePoste.fileul, role: c.role))
                  : null,
              ecranInitial: c.ecran,
              magasin: m,
              session: c.sessionPour != null ? c.sessionPour!(m) : (c.connexion ? SessionPoste(exigeConnexion: true, horloge: () => _le) : null),
              horloge: () => _le)));
      await _pomper(t, 6);
      for (final g in c.gestes) {
        await g(t);
      }
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 200)));
      await _pomper(t, 2);
      final textes = [
        for (final e in find.byWidgetPredicate((w) => w is RichText).evaluate()) (e.widget as RichText).text.toPlainText(),
        for (final e in find.byType(EditableText).evaluate()) (e.widget as EditableText).controller.text,
      ].join('\n');
      final reels = trouves(textes, _nomsReels);
      expect(reels, isEmpty, reason: '${c.nom} : nom(s) d’agent réel à l’écran : ${reels.join(', ')}');
      final reperes = _reperes(t);
      await t.runAsync(() async {
        final RenderRepaintBoundary b = t.renderObject(find.byKey(const Key('cap-cfg')));
        final ui.Image img = await b.toImage(pixelRatio: 1.25);
        final d = await img.toByteData(format: ui.ImageByteFormat.png);
        Directory(_sortie).createSync(recursive: true);
        File('$_sortie/${c.nom}.png').writeAsBytesSync(d!.buffer.asUint8List());
        File('$_sortie/${c.nom}.json').writeAsStringSync(const JsonEncoder.withIndent(' ').convert({
          'nom': c.nom,
          'ecran': c.ecran,
          'ecrans': [c.ecran, ...c.aussi],
          'role': c.role,
          'taille': [c.taille.width, c.taille.height],
          'echelle': 1.25,
          ...reperes,
        }));
      });
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 20));
    });
  }

  // COUVERTURE : chaque écran de l'inventaire (docs/modifications/manuel-m2-inventaire.md) a au moins une capture (PNG + JSON) ; chaque écran du domaine « Système » du
  // manifeste (adapté) figure à l'inventaire. Dernier test déclaré : il lit les fichiers que les captures précédentes viennent d'écrire.
  test('couverture : aucun écran de l’inventaire sans capture', skip: Platform.environment['SIGH_LOT'] != null, () {
    final inv = File('../../docs/modifications/manuel-m2-inventaire.md').readAsLinesSync();
    final ids = <String>{
      for (final l in inv)
        if (RegExp(r'^\| `([A-Za-z0-9-]+)` \|').firstMatch(l) case final m?) m.group(1)!
    };
    expect(ids.length, greaterThan(70), reason: 'l’inventaire doit lister tous les écrans du domaine Système');
    final manifeste = {
      for (final e in _donnees.manifeste.tousLesEcrans)
        if (e.domaine == 'Système') e.id,
      'm2-tarifs-consultation',
      'cfg-operateurs-gsm',
    };
    expect(manifeste.difference(ids), isEmpty, reason: 'écran du domaine Système absent de l’inventaire');
    final couverts = <String>{};
    for (final f in Directory(_sortie).listSync().whereType<File>().where((f) => f.path.endsWith('.json') && f.uri.pathSegments.last.startsWith('cfg-'))) {
      final j = (jsonDecode(f.readAsStringSync()) as Map).cast<String, Object?>();
      final png = File(f.path.replaceAll(RegExp(r'\.json$'), '.png'));
      if (png.existsSync()) couverts.addAll([for (final e in (j['ecrans'] as List)) '$e']);
    }
    expect(ids.difference(couverts), isEmpty, reason: 'écran(s) de l’inventaire sans capture');
  });
}

// @@BLOC _tarifs

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Tarifs et prix, catalogue tarifaire, tarifs de consultation
// ---------------------------------------------------------------------------------------------------------------------------------------------

Geste rechercher(String texte) => (t) async {
      final f = find.byKey(const Key('kit:tableau-recherche'));
      if (f.evaluate().isEmpty) return;
      await t.enterText(f.first, texte);
      await _pomper(t, 5);
    };

const _gris = <String, num>{'MG01': 5000, 'MG02': 7000, 'CH01': 10000, 'ABCG': 4000, 'MA01': 6000};
const _grisAssure = <String, num>{'MG01': 3000, 'MG02': 4200, 'CH01': 6000, 'ABCG': 2400, 'MA01': 3600};
void _provisoires(Magasin m) => semerPrix(m, _gris, assure: _grisAssure);
void _valides(Magasin m) => semerPrix(m, _gris, assure: _grisAssure, provisoire: false, origine: 'ecran');

final _motifGrille = champ('motif', 'Grille tarifaire reçue de la Direction le 16/11/2026');
final _proposerMg01 = <Geste>[rechercher('MG01'), clique('cft:tarifer:MG01'), champ('prixNonAssure', '5000'), champ('prixAssure', '3000'), _motifGrille];

List<Cap> _tarifs() => [
      Cap('tarifs-sans-prix', 'cfg-tarifs', taille: Size(1440, 1000)),
      Cap('tarifs-onglet-sans-prix', 'cfg-tarifs', taille: Size(1440, 1000), gestes: [onglet('sansprix')]),
      Cap('tarifs-tarifer-vide', 'cfg-tarifs', taille: Size(1440, 1200), gestes: [rechercher('MG01'), clique('cft:tarifer:MG01')]),
      Cap('tarifs-tarifer-refus', 'cfg-tarifs', taille: Size(1440, 1200), gestes: [rechercher('MG01'), clique('cft:tarifer:MG01'), toucherBouton('Enregistrer')]),
      Cap('tarifs-tarifer-rempli', 'cfg-tarifs', taille: Size(1440, 1200), gestes: _proposerMg01),
      Cap('tarifs-proposition-en-attente', 'cfg-tarifs', taille: Size(1440, 1000), gestes: [..._proposerMg01, toucherBouton('Enregistrer'), attendre(4), onglet('alertes')]),
      Cap('tarifs-oui-confirmation', 'cfg-tarifs', taille: Size(1440, 1000), gestes: [..._proposerMg01, toucherBouton('Enregistrer'), attendre(4), onglet('alertes'), toucherBouton('Oui')]),
      Cap('tarifs-provisoires', 'cfg-tarifs', taille: Size(1440, 1000), preparer: _provisoires),
      Cap('tarifs-provisoire-modale', 'cfg-tarifs', taille: Size(1440, 1200), preparer: _provisoires, gestes: [rechercher('MG01'), clique('cft:valider:MG01')]),
      Cap('tarifs-provisoire-rempli', 'cfg-tarifs', taille: Size(1440, 1200), preparer: _provisoires, gestes: [rechercher('MG01'), clique('cft:valider:MG01'), _motifGrille]),
      Cap('tarifs-provisoire-valide', 'cfg-tarifs', taille: Size(1440, 1000), preparer: _provisoires, gestes: [rechercher('MG01'), clique('cft:valider:MG01'), _motifGrille, clique('cft:valider-provisoire:MG01'), attendre(4)]),
      Cap('tarifs-lot-modale', 'cfg-tarifs', taille: Size(1440, 1300), preparer: _provisoires, gestes: [clique('cft:valider-lot')]),
      Cap('tarifs-lot-coche', 'cfg-tarifs', taille: Size(1440, 1300), preparer: _provisoires, gestes: [clique('cft:valider-lot'), clique('cft:lot:tout-cocher')]),
      Cap('tarifs-lot-refus', 'cfg-tarifs', taille: Size(1440, 1300), preparer: _provisoires, gestes: [clique('cft:valider-lot'), clique('cft:lot:tout-cocher'), clique('cft:lot:valider')]),
      Cap('tarifs-lot-secteur', 'cfg-tarifs', taille: Size(1440, 1300), preparer: _provisoires, gestes: [clique('cft:valider-lot'), clique('cft:lot:tout-cocher'), _motifGrille, clique('cft:lot:valider')]),
      Cap('tarifs-lot-recapitulatif', 'cfg-tarifs', taille: Size(1440, 1300), preparer: _provisoires, gestes: [
        clique('cft:valider-lot'), clique('cft:lot:tout-cocher'), _motifGrille, liste('secteur', 'Médecine générale'), clique('cft:lot:valider'), attendre(4)
      ]),
      Cap('tarifs-apres-lot', 'cfg-tarifs', taille: Size(1440, 1000), preparer: _valides),
      Cap('tarifs-historique', 'cfg-tarifs', taille: Size(1440, 1000), preparer: _valides, gestes: [onglet('historique')]),
      Cap('tarifs-analyses', 'cfg-tarifs', taille: Size(1440, 1000), gestes: [onglet('analyses')]),
      Cap('tarifs-imagerie', 'cfg-tarifs', taille: Size(1440, 1000), gestes: [onglet('imagerie')]),
      Cap('tarifs-certificats-a-confirmer', 'cfg-tarifs', taille: Size(1440, 1000), gestes: [onglet('certconfirm')]),
      Cap('tarifs-produits', 'cfg-tarifs', taille: Size(1440, 1000), gestes: [onglet('produits')]),
      Cap('tarifs-nouvelle-prestation', 'cfg-tarifs', taille: Size(1440, 1300), gestes: [toucherBouton('Nouvelle prestation')]),
      Cap('tarifs-detail', 'cfg-tarifs', taille: Size(1440, 1200), preparer: _valides, gestes: [rechercher('MG01'), toucherIconeN('Consulter', 0)]),
    ];
// @@FIN _tarifs

// @@BLOC _ref

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Organisation, identité, en-tête, catalogues, pièces, rappels, certificats, natures, versements, opérateurs, centres, consultation
// ---------------------------------------------------------------------------------------------------------------------------------------------

Geste creer() => toucherBouton('Créer');
final _petit = Size(1440, 1000);

List<Cap> _ref() => [
      // ---- Organisation et services.
      Cap('organisation-secteurs', 'cfg-organisation', taille: _petit),
      Cap('organisation-nouveau-vide', 'cfg-organisation', taille: _petit, gestes: [toucherBouton('Nouveau')]),
      Cap('organisation-nouveau-refus', 'cfg-organisation', taille: _petit, gestes: [toucherBouton('Nouveau'), creer()]),
      Cap('organisation-nouveau-rempli', 'cfg-organisation', taille: _petit, gestes: [
        toucherBouton('Nouveau'), champ('libelle', 'Bloc opératoire'), liste('role', 'Infirmier / Sage-femme'), champ('responsable', 'AGENT07 Démo'), champ('qualification', 'Infirmier anesthésiste')
      ]),
      Cap('organisation-nouveau-cree', 'cfg-organisation', taille: _petit, gestes: [
        toucherBouton('Nouveau'), champ('libelle', 'Bloc opératoire'), liste('role', 'Infirmier / Sage-femme'), champ('responsable', 'AGENT07 Démo'), creer(), attendre(4)
      ]),
      Cap('organisation-archiver', 'cfg-organisation', taille: _petit, gestes: [toucherIconeN('Archiver', 0)]),
      Cap('organisation-organigramme', 'cfg-organisation', taille: Size(1440, 1500), gestes: [onglet('organigramme')]),
      Cap('organisation-roles', 'cfg-organisation', taille: Size(1440, 1300), gestes: [onglet('roles')]),
      Cap('services-liste-unique', 'm14-utilisateurs', taille: Size(1440, 1100), gestes: [toucherBouton('Nouveau'), liste('service', 'Bloc opératoire')], preparer: (m) {
        m.collection('secteurs').inserer({'statut': 'actif', 'libelle': 'Bloc opératoire', 'code': 'BLO', 'role': 'infirmier', 'ordre': 7}, prefixe: 'SEC');
      }),
      // ---- Identité et papier à en-tête.
      Cap('identite-formulaire', 'cfg-branding', taille: Size(1440, 1900)),
      Cap('identite-ressources', 'cfg-branding', taille: Size(1440, 1900), gestes: [toucherBouton('Déposer une ressource')]),
      Cap('identite-apercu', 'cfg-branding', taille: Size(1440, 1900), gestes: [toucherBouton('Prévisualiser un état')]),
      Cap('entete-officiel', 'cfg-entetes', taille: Size(1440, 1300)),
      // ---- Catalogues.
      Cap('catalogue-actes', 'cfg-catalogue', taille: Size(1440, 1100)),
      Cap('catalogue-sejours', 'cfg-catalogue', taille: Size(1440, 1000), gestes: [onglet('sejours')]),
      Cap('catalogue-examens', 'cfg-catalogue', taille: Size(1440, 1000), gestes: [onglet('examens')]),
      Cap('catalogue-pharmacie', 'cfg-catalogue', taille: Size(1440, 1000), gestes: [onglet('pharmacie')]),
      Cap('catalogue-apres-prix', 'cfg-catalogue', taille: Size(1440, 1000), preparer: _valides, gestes: [rechercher('MG01')]),
      Cap('catalogue-detail', 'cfg-catalogue', taille: Size(1440, 1200), preparer: _valides, gestes: [rechercher('MG01'), toucherIconeN('Consulter', 0)]),
      Cap('imagerie-examens', 'cfg-imagerie-catalogue', taille: _petit),
      Cap('imagerie-variables', 'cfg-imagerie-catalogue', taille: _petit, gestes: [onglet('variables')]),
      Cap('imagerie-nouvel-examen', 'cfg-imagerie-catalogue', taille: Size(1440, 1200), gestes: [toucherBouton('Nouvel examen')]),
      // ---- Types de pièces certifiantes.
      Cap('pieces-liste', 'cfg-types-piece', taille: Size(1440, 1300)),
      Cap('pieces-tarifer', 'cfg-types-piece', taille: Size(1440, 1300), gestes: [rechercher('prénuptial'), toucherIconeN('Tarifer', 0)]),
      Cap('pieces-tarifer-rempli', 'cfg-types-piece', taille: Size(1440, 1300), gestes: [rechercher('prénuptial'), toucherIconeN('Tarifer', 0), champ('prixNonAssure', '7000'), champ('motif', 'Tarif du certificat prénuptial arrêté par la Direction')]),
      Cap('pieces-tarife', 'cfg-types-piece', taille: Size(1440, 1300), gestes: [
        rechercher('prénuptial'), toucherIconeN('Tarifer', 0), liste('secteur', 'Médecine générale'), champ('prixNonAssure', '7000'), champ('motif', 'Tarif du certificat prénuptial arrêté par la Direction'), toucherBouton('Valider'), attendre(5)
      ]),
      Cap('pieces-nouveau', 'cfg-types-piece', taille: Size(1440, 1000), gestes: [toucherBouton('Nouveau type de pièce')]),
      Cap('pieces-collision', 'cfg-types-piece', taille: Size(1440, 1300), gestes: [rechercher('CMA')]),
      // ---- Rappels et messages, certificats.
      Cap('rappels-modeles', 'cfg-rappels', taille: Size(1440, 1700)),
      Cap('rappels-nouveau', 'cfg-rappels', taille: Size(1440, 1500), gestes: [toucherBouton('Nouveau modèle')]),
      Cap('rappels-prepares', 'cfg-rappels', taille: _petit, gestes: [onglet('rappels')]),
      Cap('rappels-variables', 'cfg-rappels', taille: _petit, gestes: [onglet('variables')]),
      Cap('certificats-types', 'cfg-certificats', taille: Size(1440, 1100)),
      // ---- Natures de facture, types et modalités de versement, opérateurs GSM.
      Cap('natures-liste', 'cfg-natures-facture', taille: Size(1440, 1500)),
      Cap('natures-nouvelle', 'cfg-natures-facture', taille: Size(1440, 1200), gestes: [toucherBouton('Nouveau')]),
      Cap('versement-types', 'cfg-natures-facture', taille: _petit, gestes: [onglet('types-versement')]),
      Cap('versement-type-valider', 'cfg-natures-facture', taille: Size(1440, 1200), gestes: [onglet('types-versement'), toucherClePrefixe('versements:valider:')]),
      Cap('versement-type-refus', 'cfg-natures-facture', taille: Size(1440, 1200), gestes: [onglet('types-versement'), toucherClePrefixe('versements:valider:'), clique('versements:valider:confirmer')]),
      Cap('versement-type-rempli', 'cfg-natures-facture', taille: Size(1440, 1200), gestes: [onglet('types-versement'), toucherClePrefixe('versements:valider:'), champ('motif', 'Compte de trésorerie confirmé par la DAF (relevé de la banque)')]),
      Cap('versement-type-confirme', 'cfg-natures-facture', taille: _petit, gestes: [
        onglet('types-versement'), toucherClePrefixe('versements:valider:'), champ('motif', 'Compte de trésorerie confirmé par la DAF (relevé de la banque)'), clique('versements:valider:confirmer'), attendre(5)
      ]),
      Cap('versement-modalites', 'cfg-natures-facture', taille: _petit, gestes: [onglet('modalites-versement')]),
      Cap('operateurs-liste', 'cfg-operateurs-gsm', taille: _petit),
      Cap('operateurs-nouveau', 'cfg-operateurs-gsm', taille: _petit, gestes: [toucherBouton('Nouvel opérateur')]),
      Cap('operateurs-valider', 'cfg-operateurs-gsm', taille: Size(1440, 1200), gestes: [toucherClePrefixe('versements:valider:')]),
      // ---- Centres de coûts.
      Cap('centres-liste', 'cfg-centres-couts', taille: _petit),
      Cap('centres-nouveau', 'cfg-centres-couts', taille: Size(1440, 1100), gestes: [toucherBouton('Nouveau')]),
      // ---- Tarifs de consultation.
      Cap('consultation-tarifs', 'm2-tarifs-consultation', taille: Size(1440, 1100)),
      Cap('consultation-tarifs-apres', 'm2-tarifs-consultation', taille: Size(1440, 1100), preparer: _valides),
      Cap('consultation-proposer', 'm2-tarifs-consultation', taille: Size(1440, 1300), gestes: [toucherIconeN('Éditer', 0)]),
    ];
// @@FIN _ref

// @@BLOC _fisc

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Fiscalité, AIB, comptabilité, règles
// ---------------------------------------------------------------------------------------------------------------------------------------------

final _grand = Size(1440, 3600);

/// Saisit un texte dans la boîte de dialogue « motif » ouverte par-dessus (le dernier champ de texte de la pile), puis confirme par le bouton nommé.
Geste motifDialogue(String texte) => (t) async {
      final f = find.byType(TextField);
      if (f.evaluate().isEmpty) return;
      await t.enterText(f.last, texte);
      await _pomper(t, 2);
    };

Geste dernierBouton(String libelle) => (t) async {
      final f = find.widgetWithText(BoutonSigh, libelle);
      if (f.evaluate().isEmpty) return;
      await t.tap(f.last, warnIfMissed: false);
      await _pomper(t, 6);
    };

final _decisionAib = <Geste>[dateChamp('dateEffet', '11/16/2026'), champ('decideur', 'Direction'), dateChamp('dateDecision', '11/16/2026'), champ('motif', 'Texte reçu de la Direction des impôts, loi de finances 2026, article cité au dossier')];

List<Cap> _fisc() => [
      Cap('fiscalite-complete', 'cfg-fiscalite', taille: _grand),
      Cap('fiscalite-identite-valider', 'cfg-fiscalite', taille: Size(1440, 1500), gestes: [clique('cfb:valider:identite')]),
      Cap('fiscalite-identite-validee', 'cfg-fiscalite', taille: Size(1440, 1500), gestes: [clique('cfb:valider:identite'), dernierBouton('Valider'), attendre(4)]),
      Cap('fiscalite-numerotation-modifier', 'cfg-fiscalite', taille: Size(1440, 1700), gestes: [toucherClePrefixe('cfb:numerotation:modifier:')]),
      Cap('fiscalite-numerotation-refus', 'cfg-fiscalite', taille: Size(1440, 1700), gestes: [toucherClePrefixe('cfb:numerotation:modifier:'), clique('cfb:numerotation:enregistrer')]),
      Cap('comptabilite-complete', 'cfg-comptabilite', taille: _grand),
      Cap('comptabilite-taux-confirmer', 'cfg-comptabilite', taille: Size(1440, 2400), gestes: [clique('fco:cnss:confirmer')]),
      Cap('comptabilite-taux-refus', 'cfg-comptabilite', taille: Size(1440, 2400), gestes: [clique('fco:cnss:confirmer'), clique('fco:confirmer:valider')]),
      Cap('comptabilite-taux-version', 'cfg-comptabilite', taille: Size(1440, 2400), gestes: [clique('fco:vps:nouvelle')]),
      // ---- Validation de l'AIB : synthèse et quatre étapes (comptes, base, branchement de l'IFU, barème) puis l'échéance.
      Cap('aib-synthese', 'cfg-validations-aib', taille: Size(1440, 1700)),
      // LE TAUX SE SAISIT (décision du 01/12/2026) : les trois captures de l'ancien « Arrêter ce taux » gardent leur RANG (la numérotation du manuel suit l'ordre) et montrent
      // le nouveau circuit : les taux généraux, la retenue sur une prestation de service, les bulletins (AIB sur le salaire).
      Cap('aib-taux-ecran', 'm12-aib', taille: Size(1440, 1700)),
      Cap('aib-taux-prestations', 'm7-factures-fournisseurs', taille: Size(1440, 1700)),
      Cap('aib-taux-salaires', 'm11-bulletins', taille: Size(1440, 1700)),
      Cap('aib-base', 'cfg-validations-aib', taille: Size(1440, 2000), gestes: [onglet('base')]),
      Cap('aib-base-valider', 'cfg-validations-aib', taille: Size(1440, 2000), gestes: [onglet('base'), ..._decisionAib, clique('aib:valider:base'), attendre(5)]),
      // L'onglet « Branchement IFU » est retiré (01/12/2026) : la capture garde son RANG (numérotation du manuel) et montre la synthèse, le manuel ne la cite plus.
      Cap('aib-ifu', 'cfg-validations-aib', taille: Size(1440, 2200)),
      Cap('aib-comptes', 'cfg-validations-aib', taille: Size(1440, 2200), gestes: [onglet('comptes')]),
      Cap('aib-comptes-valider', 'cfg-validations-aib', taille: Size(1440, 2200), gestes: [onglet('comptes'), ..._decisionAib, clique('aib:valider:comptes'), attendre(5)]),
      Cap('aib-echeance', 'cfg-validations-aib', taille: Size(1440, 1600), gestes: [onglet('echeance')]),
      Cap('aib-echeance-modifier', 'cfg-validations-aib', taille: Size(1440, 1600), gestes: [onglet('echeance'), toucherClePrefixe('aib:echeance:modifier:')]),
      Cap('aib-direction-lecture', 'cfg-validations-aib', role: 'direction', taille: Size(1440, 1700)),
      Cap('regles-metier', 'cfg-regles', taille: Size(1440, 2200)),
    ];
// @@FIN _fisc

// @@BLOC _sys

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Notifications, fiches d'aide, compte, modules, paramètres système, poste, pair, messagerie, export / import
// ---------------------------------------------------------------------------------------------------------------------------------------------

Geste cocheCle(String cle) => toucherCle(cle);

List<Cap> _sys() => [..._sys0(), ..._m14(), ..._imp(), ..._acces()];

List<Cap> _sys0() => [
      Cap('notifications-ecran', 'cfg-notifications', taille: Size(1440, 2200)),
      Cap('notifications-son', 'cfg-notifications', taille: Size(1440, 1000), gestes: [toucherBouton('Tester la sonorisation')]),
      Cap('fiches-aide-liste', 'cfg-fiches-aide', role: 'direction', taille: Size(1440, 1700)),
      Cap('fiches-aide-redaction', 'cfg-fiches-aide', role: 'direction', taille: Size(1440, 2300), gestes: [toucherCle('aide:rediger:4')]),
      Cap('compte-ecran', 'cfg-compte', taille: Size(1440, 1300)),
      Cap('modules-liste', 'cfg-modules', taille: Size(1440, 1900)),
      Cap('modules-fermer', 'cfg-modules', taille: Size(1440, 1900), gestes: [toucherIcone('Fermer le module M10')]),
      Cap('modules-ferme', 'cfg-modules', taille: Size(1440, 1900), gestes: [toucherIcone('Fermer le module M10'), motifDialogue('Primes non pratiquées à la clinique'), dernierBouton('Fermer l’activité'), attendre(5)]),
      Cap('systeme-installation', 'cfg-systeme', taille: Size(1440, 1300)),
      Cap('systeme-corbeille', 'cfg-systeme', taille: Size(1440, 1100), gestes: [onglet('corbeille')], preparer: (m) {
        m.collection('centresCouts').archiver(m.collection('centresCouts').actives.first['id']);
        m.collection('secteurs').archiver(m.collection('secteurs').actives.last['id']);
      }),
      Cap('systeme-primes', 'cfg-systeme', taille: Size(1440, 1300), gestes: [onglet('activites')]),
      Cap('systeme-bareme-ns131', 'cfg-systeme', taille: Size(1440, 1300), gestes: [onglet('bareme')]),
      Cap('systeme-jeux-test', 'cfg-systeme', taille: Size(1440, 1900), gestes: [onglet('reinitialisation')]),
      Cap('systeme-autoriser', 'cfg-systeme', taille: Size(1440, 1500), gestes: [onglet('reinitialisation'), clique('cfb:reinit:bascule')]),
      Cap('systeme-autorise', 'cfg-systeme', taille: Size(1440, 2300), gestes: [onglet('reinitialisation'), clique('cfb:reinit:bascule'), dernierBouton('Autoriser'), attendre(4)]),
      Cap('systeme-archiver', 'cfg-systeme', taille: Size(1440, 2300), gestes: [onglet('reinitialisation'), clique('cfb:reinit:bascule'), dernierBouton('Autoriser'), attendre(4), clique('cfb:reinit:archiver')]),
      Cap('systeme-archiver-refus', 'cfg-systeme', taille: Size(1440, 2300), gestes: [
        onglet('reinitialisation'), clique('cfb:reinit:bascule'), dernierBouton('Autoriser'), attendre(4), clique('cfb:reinit:archiver'), dernierBouton('Archiver le jeu de démonstration')
      ]),
      Cap('systeme-archive-fait', 'cfg-systeme', taille: Size(1440, 2300), gestes: [
        onglet('reinitialisation'), clique('cfb:reinit:bascule'), dernierBouton('Autoriser'), attendre(4), clique('cfb:reinit:archiver'), motifDialogue('Mise en production de la clinique'), dernierBouton('Archiver le jeu de démonstration'), attendre(6)
      ]),
      Cap('systeme-supprimer', 'cfg-systeme', taille: Size(1440, 2300), preparer: _servicesBase, gestes: [
        onglet('reinitialisation'), clique('cfb:reinit:bascule'), dernierBouton('Autoriser'), attendre(4), clique('cfb:reinit:supprimer')
      ]),
      Cap('systeme-supprimer-refus', 'cfg-systeme', taille: Size(1440, 2300), preparer: _servicesBase, gestes: [
        onglet('reinitialisation'), clique('cfb:reinit:bascule'), dernierBouton('Autoriser'), attendre(4), clique('cfb:reinit:supprimer'), clique('cfb:supprimer:continuer')
      ]),
      Cap('systeme-supprimer-rempli', 'cfg-systeme', taille: Size(1440, 2300), preparer: _servicesBase, gestes: [
        onglet('reinitialisation'), clique('cfb:reinit:bascule'), dernierBouton('Autoriser'), attendre(4), clique('cfb:reinit:supprimer'),
        saisir('cfb:supprimer:clinique', 'CLINIQUE BAGUIDI « L’AS DU CŒUR »'), saisir('cfb:supprimer:second', 'Directrice Administrative et Financière'), saisir('cfb:supprimer:motif', 'Fin de la recette, avant la mise en production')
      ]),
      Cap('systeme-relais', 'cfg-systeme', taille: Size(1440, 1300), gestes: [onglet('relais')]),
      Cap('systeme-scans', 'cfg-systeme', taille: Size(1440, 1300), gestes: [onglet('scans')]),
      Cap('systeme-parametres', 'cfg-systeme', mere: true, taille: Size(1440, 3800), gestes: [onglet('parametres')]),
      Cap('systeme-parametre-regler', 'cfg-systeme', mere: true, taille: Size(1440, 1500), gestes: [onglet('parametres'), toucherBouton('Régler à partir d’une date')]),
      Cap('poste-ce-poste', 'cfg-poste', poste: true, taille: Size(1440, 1300)),
      Cap('pair-echanges', 'cfg-pair', taille: Size(1440, 2200)),
      Cap('messagerie-smtp', 'cfg-smtp', taille: Size(1440, 1700)),
      Cap('base-export-import', 'cfg-base-portable', preparer: _servicesBase, taille: Size(1440, 2300)),
      Cap('base-export-fait', 'cfg-base-portable', preparer: _servicesBase, taille: Size(1440, 2300), gestes: [toucherCle('base:exporter'), attendre(60)]),
    ];

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Sécurité et utilisateurs (M14)
// ---------------------------------------------------------------------------------------------------------------------------------------------

List<Cap> _m14() => [
      Cap('utilisateurs-liste', 'm14-utilisateurs', taille: Size(1440, 1000)),
      Cap('utilisateurs-nouveau', 'm14-utilisateurs', taille: Size(1440, 1300), gestes: [toucherBouton('Nouveau')]),
      Cap('securite-politique', 'm14-securite-utilisateurs', taille: Size(1440, 1700)),
      Cap('securite-comptes', 'm14-securite-utilisateurs', taille: Size(1440, 1300), gestes: [onglet('comptes')]),
      Cap('securite-tentatives', 'm14-securite-utilisateurs', taille: Size(1440, 1100), gestes: [onglet('tentatives')]),
      Cap('securite-sessions', 'm14-securite-utilisateurs', taille: Size(1440, 1100), gestes: [onglet('sessions')]),
      Cap('roles-matrice', 'm14-roles', taille: Size(1440, 1500)),
      Cap('prescripteurs-liste', 'm14-soignants', taille: Size(1440, 1100)),
      Cap('sessions-actives', 'm14-sessions', taille: Size(1440, 1100)),
      Cap('audit-journal', 'm14-audit', taille: Size(1440, 1300)),
      Cap('sauvegardes-restauration', 'm14-sauvegardes', taille: Size(1440, 1500)),
      Cap('taches-planifiees', 'm14-taches', taille: Size(1440, 1300)),
    ];

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Importation de données (IMP) et écrans d'accès ou d'aide du domaine Système
// ---------------------------------------------------------------------------------------------------------------------------------------------

const _idsImport = [
  'imp-accueil', 'imp-patients', 'imp-personnel', 'imp-actes', 'imp-analyses', 'imp-fournisseurs', 'imp-assureurs', 'imp-souscripteurs', 'imp-plan-comptable',
  'imp-soldes-ouverture', 'imp-produits', 'imp-stock-detail', 'imp-transferts', 'imp-inventaire', 'imp-emplacements', 'imp-courriers', 'imp-natures-facture',
  'imp-centres-couts', 'imp-unites-labo', 'imp-catalogue-imagerie', 'imp-prestataires', 'imp-immobilisations', 'imp-budgets', 'imp-garanties',
  'imp-couvertures-assurance', 'imp-tarifs-produits'
  // 'imp-types-piece' n'est PAS ici : sa capture est en fin de liste (_nouveautes2411), sinon tous les numéros suivants glisseraient d'un rang.
];

List<Cap> _imp() => [for (final id in _idsImport) Cap('import-${id.substring(4)}', id, taille: Size(1440, 1000))];

List<Cap> _acces() => [
      Cap('acces-connexion', 'index', connexion: true),
      Cap('acces-mot-de-passe-oublie', 'auth-forgot', connexion: true),
      Cap('acces-reinitialisation', 'auth-reset', connexion: true),
      Cap('acces-deux-etapes', 'auth-2fa', connexion: true),
      Cap('acces-verrou', 'auth-lock', connexion: true),
      Cap('acces-erreur-404', 'error-404'),
      Cap('acces-erreur-403', 'error-403'),
      Cap('aide-plan-du-site', 'plan-du-site', preparer: (m) => cfbPoserReglage(m, cfbIdPlanDuSite, true)),
      Cap('aide-a-propos', 'aide-apropos'),
      Cap('aide-contact-editeur', 'contact-editeur'),
      Cap('aide-assistant', 'sup-assistant'),
    ];
// @@FIN _sys

// ---------------------------------------------------------------------------------------------------------------------------------------------
// Captures ajoutées le 24/11/2026 (en fin de liste : les numéros des captures précédentes ne bougent pas) : synchronisation du poste, paramètres de caisse, modèles de rapports,
// textes de consentement du bloc.
// ---------------------------------------------------------------------------------------------------------------------------------------------

List<Cap> _nouveautes2411() => [
      Cap('poste-synchronisation', 'cfg-synchronisation', taille: Size(1440, 1300)),
      Cap('caisse-parametres', 'm8-parametres-caisse', taille: Size(1440, 2000)),
      Cap('caisse-parametres-coupure', 'm8-parametres-caisse', taille: Size(1440, 1300), gestes: [toucherBouton('Nouvelle coupure')]),
      Cap('rapports-modeles', 'rapports-bibliotheque', role: 'direction', taille: Size(1440, 1400)),
      Cap('bloc-textes-consentement', 'm3-bloc-programmation', role: 'direction', taille: Size(1440, 1300), gestes: [toucherTexte('Textes de consentement')]),
      Cap('fiche-acte', 'cfg-acte-fiche', taille: Size(1440, 1000)),
      Cap('fiche-prescripteur', 'm14-soignant-fiche', taille: Size(1440, 1000)),
      Cap('fiche-analyse', 'cfg-analyse-fiche', taille: Size(1440, 1000)),
      Cap('import-grille-salariale', 'imp-grille-salariale', role: 'direction', taille: Size(1440, 1000)),
      // 25/11/2026 : « Modifier » d'un type de pièce ouvre la fiche avec le texte en vigueur dans l'éditeur riche (en fin de liste : aucun numéro ne bouge).
      // Rôle Direction : il détient d'origine « Régler les modèles de texte des certificats » (l'administrateur lit le texte sans le modifier).
      Cap('pieces-modifier-editeur-riche', 'cfg-types-piece', role: 'direction', taille: Size(1440, 1300), gestes: [rechercher('prénuptial'), toucherIconeN('Modifier', 0)]),
      // 25/11/2026 (suite) : l'import du classeur des types de pièces certifiantes (le jeu livré des types est vidé), en fin de liste.
      Cap('import-types-piece', 'imp-types-piece', role: 'direction', taille: Size(1440, 1000)),
      // 01/12/2026 : « Paramètres de ce poste » (fileul), en fin de liste : aucun numéro ne bouge.
      Cap('parametres-poste-fileul', 'cfg-parametres-poste', taille: Size(1440, 1600)),
    ];

/// Le sélecteur est en français depuis le 05/12/2026 (`fr_FR`) : il attend jj/mm/aaaa ; les cas restent écrits mm/jj/aaaa.
String jourFr(String mmjj) {
  final p = mmjj.split('/');
  return p.length == 3 ? '${p[1]}/${p[0]}/${p[2]}' : mmjj;
}
