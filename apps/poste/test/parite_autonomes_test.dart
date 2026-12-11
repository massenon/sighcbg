import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/modules/auth/acc_session.dart';
import 'package:sigh_poste/shell/contexte_autonome.dart';

import 'aide_polices.dart';
import 'parite/extracteur.dart' as ex;

/// MESURE DE PARITÉ N1 des NEUF écrans AUTONOMES (sans coque) contre les fiches extraites de leurs pages RÉELLES
/// (`docs/architecture/ecrans/<id>.json`, engendrées par `node build/extraire-autonomes.js`) : connexion, mot de passe oublié,
/// réinitialisation, double facteur, écran verrouillé, pages 404 et 403, plan du site, fiche d'enquête publique.
///
/// `extraire-ecrans.js` attend `#page-content`, absent de ces pages : leurs fiches restaient en `acces: "erreur"` et leur statut « porté »
/// n'était pas mesuré. Ici l'écran Flutter est rendu par la COQUE (registre `ecransAUTH` et page publique d'enquête, via [ContexteAutonome]),
/// puis chaque libellé de la fiche (titre, paragraphes, cartes, champs, placeholders, aria-label, commandes) doit figurer à l'écran.
/// Les VALEURS du jeu ne se comparent pas ; la règle est celle de `comparerContenu` (normalisation, chiffres neutralisés).
typedef M = Map<String, Object?>;
M obj(Object? o) => (o as Map).cast<String, Object?>();
List<M> fl(Object? v) => [for (final x in (v as List)) obj(x)];

final donnees = DonneesNavigation.depuisDossier();
final auj = DateTime(2026, 10, 30, 10);

List<M> jeu(String nom) => fl(jsonDecode(File('test/fixtures/jeu_reference/$nom.json').readAsStringSync()));

M? fiche(String id) {
  final f = File('../../docs/architecture/ecrans/$id.json');
  return f.existsSync() ? obj(jsonDecode(f.readAsStringSync())) : null;
}

Magasin poste({List<M> jetons = const [], List<M> enquetes = const []}) => Magasin({
      'audit': const <M>[],
      'reglages': <M>[{'id': 'planDuSiteActif', 'statut': 'actif', 'valeur': true}],
      'utilisateurs': [for (final u in jeu('utilisateurs')) {...u}],
      'rbac': [for (final r in jeu('rbac')) {...r}],
      'tentativesConnexion': const <M>[],
      'personnel': jeu('personnel'),
      'soignants': jeu('soignants'),
      'rolesBase': jeu('rolesBase'),
      'support': const <M>[],
      'jetonsEnquete': jetons,
      'enquetes': enquetes,
      'reponsesEnquetes': const <M>[],
    }, 'POSTE');

/// Ce que l'agent LIT, comme `innerText` + placeholders + aria-label côté maquette : les textes de l'extracteur commun, plus les `hintText`, les
/// étiquettes de sémantique et les libellés de champ.
Set<String> textesAgent(WidgetTester t) {
  final out = ex.textesVisibles(t);
  void ajouter(String? s) {
    if (s != null && s.trim().isNotEmpty) out.add(ex.normaliser(s));
  }

  for (final w in t.widgetList<TextField>(find.byType(TextField))) {
    ajouter(w.decoration?.hintText);
    ajouter(w.decoration?.labelText);
  }
  for (final w in t.widgetList<Semantics>(find.byType(Semantics))) {
    ajouter(w.properties.label);
  }
  for (final w in t.widgetList<Tooltip>(find.byType(Tooltip))) {
    ajouter(w.message);
  }
  for (final w in t.widgetList<Icon>(find.byType(Icon))) {
    ajouter(w.semanticLabel);
  }
  return out;
}

Future<void> monter(WidgetTester t, Magasin m,
    {String? ecran, SessionPoste? session, Map<String, String> parametres = const {}, Size taille = const Size(1440, 900)}) async {
  t.view.physicalSize = taille;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(
      key: UniqueKey(),
      donnees: donnees,
      config: ConfigPoste(mode: ModePoste.fileul, role: 'admin'),
      ecranInitial: ecran,
      magasin: m,
      session: session,
      parametres: parametres,
      horloge: () => auj));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> fin(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 10));
  ToastsSigh.viderPourTests();
}

/// Comment chaque écran est monté : `index` par la connexion exigée (personne n'est connecté), le verrou sous la session de l'administrateur du
/// banc, la page publique avec l'enquête et le jeton portés par la fiche (`fixtureEnquete`, posés par l'extracteur), les autres par leur identifiant.
Future<void> ouvrir(WidgetTester t, String id, M f) async {
  switch (id) {
    case 'index':
      await monter(t, poste(), session: SessionPoste(exigeConnexion: true, horloge: () => auj));
    case 'auth-lock':
    case 'auth-2fa':
    case 'plan-du-site':
      await monter(t, poste(),
          ecran: id, session: SessionPoste.ouverte('admin', nom: 'BICHIASI Cezoune Sichovian', horloge: () => auj), taille: const Size(1440, 40000));
    case 'enquete-publique':
      final fx = obj(f['fixtureEnquete']);
      await monter(t, poste(jetons: [obj(fx['jeton'])], enquetes: [obj(fx['enquete'])]),
          ecran: id, parametres: {'jeton': '${obj(fx['jeton'])['jeton']}'});
    default:
      await monter(t, poste(), ecran: id);
  }
}

/// Écarts ASSUMÉS (E2279) : phrases où la maquette dit honnêtement qu'elle ne branche rien (« Maquette : ... »). Le poste, lui, est branché
/// (demande inscrite au journal, mot de passe tenu par l'administrateur) : recopier ces phrases serait faux pour lui. Tout autre libellé reste exigé.
const ecartsAssumes = <String, List<String>>{
  'auth-forgot': ['cette page n’enregistre aucune demande'],
  'auth-reset': ['maquette : cette page ne modifie aucun mot de passe'],
  'auth-2fa': ['maquette non branchée'],
  // Écart voulu (21/11/2026) : le plan du site compte les écrans du manifeste ; le poste en compte deux de plus que la maquette (« Opérateurs GSM », « Tarifs de consultation »).
  // Écart voulu (23/11/2026) : l'écran des tarifs « Certificats médicaux » s'appelle « Tarifs des certificats & attestations » (nom commun avec l'écran des pièces, décision de la Direction).
  // Écart voulu (21/11/2026) : « Validation Direction » s'appelle « Validation de la paie » au ruban, au plan du site et à l'écran.
  // Écart voulu (Direction, 07/12/2026) : l'écran « Espace patient » est retiré de la navigation (fermeture réversible) ; le plan du site ne le recense plus.
  // Écarts voulus (Direction, 08/12/2026) : la tarification passe à l'Accueil avec une seule entrée par écran (« Tarifs et prix » y porte le libellé de la rangée,
  // « Référentiel tarifaire public ») ; « Catalogue tarifaire » et « Catalogue des prestations » quittent la navigation ; « Tarifs des certificats & attestations »
  // s'appelle « Registre des certificats délivrés ».
  'plan-du-site': [
    'écrans métier recensés au manifeste, plus',
    'validation direction',
    'certificats médicaux',
    'baseline',
    'espace patient',
    'catalogue des prestations',
    'tarifs des certificats & attestations',
    'tarifs et prix',
    'catalogue tarifaire',
    // ADAPTÉ (passe d'intégration du 09/12/2026) — décisions de la Direction du 08/12/2026 (soir et nuit) et du 09/12/2026 : rangées redécoupées en méga-menus par les
    // « rubans par parcours » (Maternité, Caisse, Compta, Administration, Système ont de nouveaux titres) ; écrans fusionnés en onglets (« Avances sur salaire »,
    // « Papier à en-tête officiel ») ; « Mon espace » et « Mon compte » passent au menu du profil (RD-N42).
    'maternité, naissances & décès',
    'facturation & caisse',
    'comptabilité syscohada',
    'administration & ambulance',
    'configuration clinique',
    'mon espace',
    'avances sur salaire',
    'papier à en-tête officiel',
    'mon compte',
  ],
};

const ecrans = ['index', 'auth-forgot', 'auth-reset', 'auth-2fa', 'auth-lock', 'error-404', 'error-403', 'plan-du-site', 'enquete-publique'];

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  final rapport = <String, Object?>{};

  for (final id in ecrans) {
    testWidgets('N1 $id : chaque libellé de la page réelle de la maquette figure à l’écran', (t) async {
      final f = fiche(id);
      expect(f, isNotNull, reason: 'fiche absente : node build/extraire-autonomes.js');
      expect(f!['acces'], 'ouvert', reason: '$id : la fiche doit venir de la page réelle (acces ouvert)');
      await ouvrir(t, id, f);
      expect(find.byType(ContexteAutonome), findsOneWidget, reason: '$id doit être servi sans coque');
      final textes = textesAgent(t);
      final p = ex.comparerContenu(id, f, textes);
      // Règle de la mesure commune (« contient »), DURCIE pour les libellés courts : « 4 » ou « M2 » se trouvent dans n'importe quel texte plus long,
      // ils ne prouvent rien. Un libellé de trois caractères au plus doit figurer SEUL, tel quel, comme un texte à part entière.
      final courts = <String>{};
      for (final k in ['titre', 'description', 'cartes', 'champs', 'commandes']) {
        final v = f[k];
        for (final x in (v is List ? v : [v])) {
          if (x is String && x.trim().isNotEmpty && ex.normaliser(x).length <= 3) courts.add(ex.normaliser(x));
        }
      }
      final courtsManquants = [for (final c in courts) if (!textes.contains(c) && !p.manquants.contains(c)) c];
      final assumes = ecartsAssumes[id] ?? const <String>[];
      final manquants = [for (final m in [...p.manquants, ...courtsManquants]) if (!assumes.any((a) => m.contains(a))) m];
      rapport[id] = {'attendus': p.attendus, 'presents': p.attendus - manquants.length, 'manquants': manquants, 'courtsStricts': courts.length};
      expect(manquants, isEmpty, reason: '$id : ${p.attendus - manquants.length}/${p.attendus} présents, manquants $manquants');
      await fin(t);
    });
  }

  tearDownAll(() {
    if (Platform.environment['SIGH_RAPPORT_AUTONOMES'] != null) {
      File(Platform.environment['SIGH_RAPPORT_AUTONOMES']!).writeAsStringSync(const JsonEncoder.withIndent(' ').convert(rapport));
    }
  });
}
