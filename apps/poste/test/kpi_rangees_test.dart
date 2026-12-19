import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/controleur_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/core/parametres_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/session_caisse_poste.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/mere/activation.dart';
import 'package:sigh_poste/mere/client_mere.dart';
import 'package:sigh_poste/modules/auth/ins_modale.dart' show ouvrirModaleInstallation;

import 'activation_test.dart' show FauxService;
import 'aide_etat_maquette.dart';
import 'aide_polices.dart';

/// RANGÉES DE COMPTEURS (Direction, 25/11/2026, image 182) : sur chaque écran à rangée de KPI, toutes les cartes d'une même rangée ont la MÊME hauteur
/// (tolérance 0,5 px), même quand l'une porte un sous-texte ou dit « non disponible » ; l'écart vertical entre la rangée et le bloc qui la précède
/// (bandeau d'état, rangée précédente, carte) est un jeton du rythme du kit ([EspaceSigh.rythme]) : jamais un bandeau collé à la rangée.
///
/// Les écrans de la mère sont montés SANS service (le client répond « [] ») : leurs compteurs disent « non disponible », avec leurs sous-textes.
/// Liste des écrans contrôlés : `docs/modifications/kpi-alignement-legendes-25-11.md`.
const ecransControles = <String>[
  // Console de la mère et relais.
  // (« Synchronisation » côté fileul, « Passerelle SMS » et « Appareils » du relais n'ont pas de rangée dessinée sans service : la première passe par la
  // même grille `mrbGrilleKpi`, couverte ici par l'écran de la mère.)
  'mere-supervision', 'mere-synchronisation', 'mere-appareils', 'mere-demandes-acces', 'mere-conflits', 'mere-a-traiter',
  'mere-journal-operations', 'mere-sauvegardes', 'mere-indicateurs', 'mere-relais', 'mere-service', 'mere-base',
  'mere-planificateur', 'rls-tableau',
  // Tableaux de bord par rôle.
  'dash-medecin', 'dash-infirmier', 'dash-pharmacien', 'dash-laborantin', 'dash-stock', 'dash-caissier', 'dash-comptable', 'dash-rh',
  'dash-receptionniste', 'dash-sage-femme', 'dash-surveillant', 'dash-responsable-assurance', 'dash-responsable-radiologie', 'dash-chirurgien',
  // Pilotage.
  'dash-direction', 'dash-da', 'dash-admin', 'dash-croise', 'pil-stats-rh', 'm12-tableau-decisionnel',
  // RH, paie, finances, logistique.
  'm10-dashboard', 'm10-stats-presence', 'm11-dashboard', 'm12-dashboard', 'm8-dashboard', 'm9-dashboard', 'm6-dashboard', 'm6-alertes', 'm7-commandes',
  // Soins et hospitalisation.
  'm3-poste-soins', 'm3-plan-lits', 'm3-admissions', 'm3-soins', 'm3-stats-hospitalisations', 'm5-stats', 'm4-stats-maternite',
  // Système.
  'm14-utilisateurs', 'cfg-systeme',
];

/// Les écrans de la console de la mère (et du relais vu par la mère) dont on contrôle les bords gauche et droit des blocs.
const ecransConsoleMere = <String>[
  'mere-supervision', 'mere-synchronisation', 'mere-appareils', 'mere-demandes-acces', 'mere-conflits', 'mere-a-traiter', 'mere-journal-operations',
  'mere-plages-baux', 'mere-lots-tournee', 'mere-journal-technique', 'mere-sauvegardes', 'mere-cle-clinique', 'mere-cle-restauration', 'mere-integrite',
  'mere-reinit', 'mere-relais', 'mere-indicateurs', 'mere-sms-passerelle', 'mere-sms-journal', 'mere-service', 'mere-base', 'mere-reseau',
  'mere-planificateur', 'mere-notifications', 'mere-mise-en-service', 'mere-mises-a-jour', 'mere-import', 'mere-reprise-poste',
  'rls-tableau', 'rls-appareils', 'rls-boites', 'rls-codes', 'rls-indicateurs',
];

const _tolerance = 0.5;

/// Un écart du rythme du kit (à la tolérance près).
bool _auRythme(double ecart) => EspaceSigh.rythme.any((j) => (ecart - j).abs() <= _tolerance);

Rect _rect(Element e) {
  final ro = e.renderObject! as RenderBox;
  return ro.localToGlobal(Offset.zero) & ro.size;
}

bool _dans(Element e, bool Function(Widget w) test) {
  var trouve = false;
  e.visitAncestorElements((a) {
    if (test(a.widget)) {
      trouve = true;
      return false;
    }
    return true;
  });
  return trouve;
}

/// BORDS ALIGNÉS : les blocs de premier niveau d'un écran (bandeaux d'état, cartes, rangées de compteurs) partagent le même bord gauche et le même bord droit.
/// Un bloc décalé de quelques pixels (0,5 à 48 px) est un écart ; au-delà, c'est une seconde colonne voulue (deux cartes côte à côte).
List<String> mesurerBords(WidgetTester t) {
  bool aTaille(Element e) => e.renderObject is RenderBox && (e.renderObject! as RenderBox).hasSize && (e.renderObject! as RenderBox).attached;
  final blocs = <(String, Rect)>[
    for (final e in find.byKey(const Key('kit:note')).evaluate())
      if (aTaille(e) && !_dans(e, (w) => w is CarteSigh || w is KpiSigh)) ('bandeau', _rect(e)),
    for (final e in find.byType(CarteSigh).evaluate())
      if (aTaille(e) && !_dans(e, (w) => w is CarteSigh)) ('carte « ${(e.widget as CarteSigh).titre ?? 'sans titre'} »', _rect(e)),
    for (final e in find.byType(KpiGrilleSigh).evaluate())
      if (aTaille(e) && !_dans(e, (w) => w is CarteSigh)) ('rangée de compteurs', _rect(e)),
  ];
  if (blocs.length < 2) return const [];
  final g = blocs.map((b) => b.$2.left).reduce((a, b) => a < b ? a : b);
  final d = blocs.map((b) => b.$2.right).reduce((a, b) => a > b ? a : b);
  return [
    for (final (nom, r) in blocs) ...[
      if (r.left - g > _tolerance && r.left - g < 48) '$nom : bord gauche décalé de ${(r.left - g).toStringAsFixed(1)} px',
      if (d - r.right > _tolerance && d - r.right < 48) '$nom : bord droit décalé de ${(d - r.right).toStringAsFixed(1)} px',
    ],
  ];
}

/// Mesure les rangées de compteurs dessinées : la liste des écarts trouvés (vide = conforme), et le nombre de rangées mesurées.
(List<String>, int) mesurerRangees(WidgetTester t) {
  final kpis = [
    for (final e in find.byKey(const Key('kit:kpi')).evaluate())
      if (e.renderObject is RenderBox && (e.renderObject! as RenderBox).hasSize) _rect(e)
  ]..sort((a, b) => a.top.compareTo(b.top));
  // Rangées : compteurs au même haut ET à recouvrement horizontal d'une même grille (même parent proche).
  final rangees = <List<Rect>>[];
  for (final r in kpis) {
    final g = rangees.where((g) => (g.first.top - r.top).abs() <= _tolerance).toList();
    if (g.isEmpty) {
      rangees.add([r]);
    } else {
      g.first.add(r);
    }
  }
  // Blocs qui peuvent précéder une rangée : bandeaux d'état, compteurs, cartes, barres d'onglets.
  final blocs = <Rect>[
    for (final f in [find.byKey(const Key('kit:note')), find.byKey(const Key('kit:kpi')), find.byType(CarteSigh), find.byKey(const Key('kit:onglets-barre'))])
      for (final e in f.evaluate())
        if (e.renderObject is RenderBox && (e.renderObject! as RenderBox).hasSize) _rect(e),
  ];
  final ecarts = <String>[];
  for (final g in rangees) {
    final hauteurs = [for (final r in g) r.height];
    final hMin = hauteurs.reduce((a, b) => a < b ? a : b), hMax = hauteurs.reduce((a, b) => a > b ? a : b);
    if (hMax - hMin > _tolerance) {
      ecarts.add('rangée à y=${g.first.top.toStringAsFixed(1)} : hauteurs inégales ${hauteurs.map((h) => h.toStringAsFixed(1)).join(' / ')}');
    }
    final gauche = g.map((r) => r.left).reduce((a, b) => a < b ? a : b), droite = g.map((r) => r.right).reduce((a, b) => a > b ? a : b);
    final haut = g.first.top;
    double? basPrecedent;
    for (final b in blocs) {
      if (b.bottom > haut + _tolerance || b.bottom < haut - 64) continue;
      if (b.right <= gauche || b.left >= droite) continue;
      // Un bloc qui CONTIENT la rangée (carte englobante) n'est pas un bloc précédent.
      if (b.top <= haut && b.bottom >= haut + 1) continue;
      if (basPrecedent == null || b.bottom > basPrecedent) basPrecedent = b.bottom;
    }
    if (basPrecedent != null) {
      final ecart = haut - basPrecedent;
      if (!_auRythme(ecart)) {
        ecarts.add('rangée à y=${haut.toStringAsFixed(1)} : écart ${ecart.toStringAsFixed(1)} px avec le bloc précédent (rythme du kit : ${EspaceSigh.rythme.join(', ')})');
      }
    }
  }
  return (ecarts, rangees.length);
}

void main() {
  setUpAll(() => SessionCaissePoste.desactiveEnEssai = true);
  setUpAll(chargerPolices);
  final donnees = DonneesNavigation.depuisDossier();
  final magasin = avecEtatMaquette(Magasin.depuisDossier(Magasin.collectionsDuJeu));

  group('kit : une rangée de compteurs', () {
    Future<void> monter(WidgetTester t, Widget w) async {
      await t.binding.setSurfaceSize(const Size(1440, 600));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(MaterialApp(home: Scaffold(body: Padding(padding: const EdgeInsets.all(24), child: SingleChildScrollView(child: w)))));
    }

    testWidgets('« non disponible » et sous-texte long : même hauteur, sous-texte coupé, valeurs sur la même ligne', (t) async {
      await monter(
          t,
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const NoteSigh('Le service de la mère ne propose pas cet état.', ton: TonSigh.attention),
            const SizedBox(height: EspaceSigh.s3),
            KpiGrilleSigh(selonNombre: true, kpis: [
              const KpiSigh(libelle: 'Santé de la synchronisation', valeur: 'non disponible', icone: LucideIcons.refreshCw),
              const KpiSigh(libelle: 'Mère (battement)', valeur: 'non disponible', icone: LucideIcons.heartPulse),
              const KpiSigh(libelle: 'Postes à jour', valeur: 'non disponible'),
              KpiSigh(
                  libelle: 'Version du protocole',
                  valeur: 'non disponible',
                  icone: LucideIcons.fileCode,
                  indice: List.filled(20, 'publiée par la mère dans ses indicateurs de battement').join(' ')),
            ]),
          ]));
      expect(t.takeException(), isNull);
      final (ecarts, n) = mesurerRangees(t);
      expect(n, 1);
      expect(ecarts, isEmpty, reason: ecarts.join('\n'));
      final valeurs = [for (final e in find.byKey(const Key('kit:kpi-valeur')).evaluate()) _rect(e).top];
      expect(valeurs.toSet(), hasLength(1), reason: 'les valeurs ne sont pas sur la même ligne : $valeurs');
    });

    testWidgets('l’ancienne disposition (bandeau collé) est refusée par la mesure', (t) async {
      await monter(
          t,
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const NoteSigh('Bandeau collé.', ton: TonSigh.attention),
            KpiGrilleSigh(kpis: const [KpiSigh(libelle: 'A', valeur: '1'), KpiSigh(libelle: 'B', valeur: '2')]),
          ]));
      final (ecarts, _) = mesurerRangees(t);
      expect(ecarts.single, contains('écart 0.0 px'));
    });
  });

  Future<void> monterEcran(WidgetTester t, String id) async {
    final mere = id.startsWith('mere-') || id.startsWith('rls-');
    t.view.physicalSize = const Size(1440, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    final ctl = ControleurPoste(
        activation: ActivationMere(stockage: StockageMemoire(), service: FauxService(), relaisPour: (_, __) => throw StateError('hors sujet')),
        config: ConfigPoste(mode: mere ? ModePoste.mere : ModePoste.fileul, role: 'admin', nomPoste: 'Test'));
    await t.pumpWidget(SighPoste(
        donnees: donnees,
        controleur: ctl,
        client: ClientMere(base: Uri.parse('http://x'), secretAdmin: 's', client: MockClient((r) async => http.Response('{"code":"INDISPONIBLE","motif":"service arrêté"}', 503))),
        ecranInitial: id,
        horloge: () => DateTime(2026, 10, 30, 10),
        magasin: magasin));
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  group('bords alignés : console de la mère', () {
    for (final id in ecransConsoleMere) {
      testWidgets(id, (t) async {
        await monterEcran(t, id);
        final ecarts = mesurerBords(t);
        expect(ecarts, isEmpty, reason: '$id :\n${ecarts.join('\n')}');
      });
    }
  });

  testWidgets('bords alignés : assistant « Configurations à faire avant l’utilisation »', (t) async {
    t.view.physicalSize = const Size(1440, 1100);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
                builder: (c) => TextButton(
                    key: const Key('ouvrir'),
                    onPressed: () => ouvrirModaleInstallation(c, magasin: magasin, aller: (_) {}, estMere: true, ouvert: (_) => true),
                    child: const Text('ouvrir'))))));
    await t.tap(find.byKey(const Key('ouvrir')));
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    // Le cadre dessiné de chaque étape (la clé porte le Container, marge comprise : on mesure sa décoration).
    final etapes = [
      for (final e in find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('ins:etape-')).evaluate())
        t.getRect(find.descendant(of: find.byWidget(e.widget), matching: find.byType(DecoratedBox)).first)
    ];
    expect(etapes.length, greaterThanOrEqualTo(4));
    final progression = t.getRect(find.byKey(const Key('ins:progression')));
    for (final r in etapes) {
      expect((r.left - etapes.first.left).abs(), lessThanOrEqualTo(_tolerance), reason: 'étape au bord gauche décalé : $r');
      expect((r.right - etapes.first.right).abs(), lessThanOrEqualTo(_tolerance), reason: 'étape au bord droit décalé : $r');
    }
    expect((progression.left - etapes.first.left).abs(), lessThanOrEqualTo(_tolerance), reason: 'la progression n’est pas alignée sur les étapes');
    for (var i = 1; i < etapes.length; i++) {
      expect(_auRythme(etapes[i].top - etapes[i - 1].bottom), isTrue, reason: 'écart entre étapes hors du rythme : ${etapes[i].top - etapes[i - 1].bottom}');
    }
    await t.pumpWidget(const SizedBox());
  });

  group('écrans à rangée de compteurs', () {
    for (final id in ecransControles) {
      testWidgets(id, (t) async {
        await monterEcran(t, id);
        final (ecarts, n) = mesurerRangees(t);
        if (n == 0) {
          final textes = [for (final e in find.byType(RichText).evaluate()) (e.widget as RichText).text.toPlainText()].join(' | ');
          fail('$id : aucune rangée de compteurs dessinée (retirer l’écran de la liste ou vérifier son montage). Exception : ${t.takeException()}. '
              'Textes : ${textes.length > 1500 ? textes.substring(0, 1500) : textes}');
        }
        expect(ecarts, isEmpty, reason: '$id :\n${ecarts.join('\n')}');
      });
    }
  });
}
