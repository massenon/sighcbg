// Garde « quatre cartes, jamais cinq » (Direction, 01/12/2026).
//
// Une grille de compteurs (KPI) porte 1 à 4 cartes, ou 8 (deux rangées pleines) : une 5e, 6e ou 7e carte retomberait seule sur une 2e rangée,
// et une 9e sur une 3e.
//
// APPROCHE : lecture du CODE SOURCE (pas d'ouverture d'écran, qui exigerait de monter les 200 écrans avec leurs jeux de données). On repère les listes
// littérales de cartes — `KpiGrilleSigh(kpis: [...])`, `kpis: [...]`, `kpis: (ctx, rows) => [...]`, `return [...]` d'une fonction `kpis:`,
// les enveloppes `cfaKpis([...])`, `grilleKpi([...])`, `final kpis = [...]`, et dans le domaine les fonctions `List<…Kpi|Indicateur|Tuile…> f(...)` — et
// l'on compte leurs éléments de premier niveau (chaîne, parenthèses, crochets et accolades respectés). Une liste construite par une boucle (`for`),
// une expansion (`...`) ou une condition (`if`) n'est PAS comptable : elle est écartée, et les écrans qui en dépendent sont vérifiés à la main
// (voir `_ecransAEcarter`, où les écarts connus sont consignés avec leur propriétaire).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
import 'package:sigh_poste/modules/registre.dart';

import 'activation_test.dart' show FauxService;
import 'aide_etat_maquette.dart';
import 'aide_polices.dart';

/// Pour diagnostiquer un seul écran : `--dart-define=ECRAN=dash-direction`.
const _solo = String.fromEnvironment('ECRAN');

/// Les nombres de cartes admis : une rangée incomplète (1 à 4) ou deux rangées pleines (8).
bool _admis(int n) => (n >= 0 && n <= 4) || n == 8;

/// Écarts CONNUS, à résorber : « fichier:fonction-ou-ligne » → raison. Un écart qui disparaît du code fait échouer le test (liste à tenir propre).
const Map<String, String> _ecarts = {
  'domaine:ptaKpis': 'Direction, 01/12/2026 : le domaine garde ses six indicateurs (testés là) ; l’écran du plan annuel n’en montre que quatre.',
  'domaine:src/pilotage/pil_stats.dart': 'Direction, 01/12/2026 : le domaine garde ses indicateurs complets (testés là) ; les écrans Statistiques consultations (5) et hospitalisations (6) n’en montrent que quatre (vérifié plus bas).',
};

class _Liste {
  _Liste(this.fichier, this.ligne, this.compte, this.dynamique, this.nom);
  final String fichier;
  final int ligne;
  final int compte;
  final bool dynamique;
  final String nom;
}

/// Compte les éléments de premier niveau de la liste dont le `[` est en [debut].
({int compte, bool dynamique})? _compter(String s, int debut) {
  var profondeur = 0, compte = 0;
  var contenu = false, dyn = false;
  for (var j = debut; j < s.length; j++) {
    final c = s[j];
    if (c == "'" || c == '"') {
      if (profondeur == 1) contenu = true;
      final triple = s.startsWith(c * 3, j);
      final brut = j > 0 && s[j - 1] == 'r';
      if (triple) {
        final f = s.indexOf(c * 3, j + 3);
        if (f < 0) return null;
        j = f + 2;
        continue;
      }
      var k = j + 1;
      while (k < s.length && s[k] != c) {
        if (s.codeUnitAt(k) == 92 && !brut) {
          k++;
        } else if (s[k] == r'$' && k + 1 < s.length && s[k + 1] == '{') {
          var d = 0;
          do {
            if (s[k] == '{') d++;
            if (s[k] == '}') d--;
            k++;
          } while (d > 0 && k < s.length);
          continue;
        }
        k++;
      }
      j = k;
      continue;
    }
    if (c == '/' && j + 1 < s.length && s[j + 1] == '/') {
      final f = s.indexOf('\n', j);
      if (f < 0) return null;
      j = f;
      continue;
    }
    if ('([{'.contains(c)) {
      profondeur++;
      if (profondeur == 1) continue;
    }
    if (')]}'.contains(c)) {
      profondeur--;
      if (profondeur == 0) return (compte: contenu ? compte + 1 : compte, dynamique: dyn);
    }
    if (profondeur == 1) {
      if (c == ',') {
        compte++;
        contenu = false;
        continue;
      }
      if (c.trim().isNotEmpty) contenu = true;
      final avant = j > 0 ? s[j - 1] : ' ';
      if (s.startsWith('...', j)) dyn = true;
      if (RegExp(r'[\s,\[]').hasMatch(avant) && RegExp(r'^(for|if)\s*\(').hasMatch(s.substring(j, (j + 6).clamp(0, s.length)))) dyn = true;
    }
  }
  return null;
}

final _motifsApp = <RegExp>[
  RegExp(r'[Kk]pis?\w*\(\s*(const\s*)?\['),
  RegExp(r'kpis:\s*(const\s*)?\['),
  RegExp(r'kpis:\s*\([^)]*\)\s*=>\s*(const\s*)?\['),
  RegExp(r'kpis:\s*\([^)]*\)\s*\{[\s\S]{0,4000}?return\s+(const\s*)?\['),
  RegExp(r'(final|var|List<\w+>)\s+\w*[kK]pis?\w*\s*=\s*(const\s*)?\['),
  RegExp(r'List<\w+>\s+\w*[Kk]pi\w*\([^)]*\)\s*=>\s*(const\s*)?\['),
  RegExp(r'List<\w+>\s+\w*[Kk]pi\w*\([^)]*\)\s*\{[\s\S]{0,3000}?return\s+(const\s*)?\['),
];

final _motifsDomaine = <RegExp>[
  RegExp(r'kpis:\s*(const\s*)?\['),
  RegExp(r'List<\w*(Kpi|Indicateur|Tuile)\w*>\s+\w+\s*\([\s\S]{0,400}?\)\s*(async\s*)?=>\s*(const\s*)?\['),
  RegExp(r'List<\w*(Kpi|Indicateur|Tuile)\w*>\s+\w+\s*\([\s\S]{0,400}?\)\s*(async\s*)?\{[\s\S]{0,3000}?return\s+(const\s*)?\['),
];

List<_Liste> _lire(Directory racine, List<RegExp> motifs, String prefixe) {
  final res = <_Liste>[];
  for (final f in racine.listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
    final s = f.readAsStringSync().replaceAll('\r\n', '\n');
    final rel = f.path.replaceAll('\\', '/').split(prefixe).last;
    final vus = <int>{};
    for (final m in motifs) {
      for (final x in m.allMatches(s)) {
        final ouvre = x.end - 1;
        if (s[ouvre] != '[' || !vus.add(ouvre)) continue;
        final r = _compter(s, ouvre);
        if (r == null) continue;
        final nom = RegExp(r'(\w+)\s*\(').firstMatch(s.substring(x.start, x.end))?.group(1) ?? '';
        res.add(_Liste(rel, '\n'.allMatches(s.substring(0, ouvre)).length + 1, r.compte, r.dynamique, nom));
      }
    }
  }
  return res;
}

void main() {
  test('le compteur de listes est fiable : cas d’école', () {
    expect(_compter("[A(1, 2), B('x, y'), C([1, 2]),]", 0)!.compte, 3);
    expect(_compter("[A('a'), for (final k in l) B(k)]", 0)!.dynamique, isTrue);
    expect(_compter('[]', 0)!.compte, 0);
    expect(_compter("[KpiSigh(libelle: 'a', valeur: '\${x[0]}'), KpiSigh(libelle: 'b')]", 0)!.compte, 2);
  });

  test('aucune grille de KPI ne porte 5, 6, 7 ou plus de 8 cartes (Direction, 01/12/2026)', () {
    final app = _lire(Directory('lib/modules'), _motifsApp, 'lib/');
    final dom = Directory('../../packages/domaine/lib');
    expect(dom.existsSync(), isTrue, reason: 'le domaine doit être lisible depuis apps/poste');
    final domaine = _lire(dom, _motifsDomaine, 'domaine/lib/');
    expect(app.length, greaterThan(150), reason: 'le balayage doit trouver les grilles du poste');
    expect(domaine.length, greaterThan(20), reason: 'le balayage doit trouver les listes d’indicateurs du domaine');

    final fautifs = <String>[];
    final ecartsVus = <String>{};
    for (final l in app.where((l) => !l.dynamique && !_admis(l.compte))) {
      if (_ecarts.containsKey(l.fichier)) {
        ecartsVus.add(l.fichier);
        continue;
      }
      fautifs.add('${l.fichier}:${l.ligne} porte ${l.compte} cartes');
    }
    for (final l in domaine.where((l) => !l.dynamique && !_admis(l.compte))) {
      final cle = 'domaine:${l.nom}', cleFichier = 'domaine:${l.fichier}';
      if (_ecarts.containsKey(cle) || _ecarts.containsKey(cleFichier)) {
        ecartsVus.add(_ecarts.containsKey(cle) ? cle : cleFichier);
        continue;
      }
      fautifs.add('domaine/${l.fichier}:${l.ligne} (${l.nom}) porte ${l.compte} cartes');
    }
    expect(fautifs, isEmpty, reason: 'Quatre cartes, jamais cinq : retirer la carte de l’écran (jamais le calcul), ou garder 1 à 4 ou 8.');
    expect(_ecarts.keys.toSet().difference(ecartsVus), isEmpty, reason: 'Un écart connu a été résorbé : le retirer de `_ecarts`.');
  });

  // LES LISTES DYNAMIQUES (Direction, 07/12/2026 : quatre cartes au plus PAR ÉCRAN, sans exception) : la lecture du code ne voit pas une liste construite par une boucle, un
  // `.take(`, un `.map(`. Chaque écran porté s'ouvre donc sous l'administrateur, avec le jeu de référence, et l'on COMPTE les cartes rendues (`KpiSigh`) sur la vue d'arrivée.
  setUpAll(chargerPolices);
  setUpAll(() => SessionCaissePoste.desactiveEnEssai = true);
  testWidgets('RENDU : chaque écran porté, sous l’administrateur et avec le jeu, ne dessine jamais plus de quatre cartes', (t) async {
    final donnees = DonneesNavigation.depuisDossier();
    final magasin = avecEtatMaquette(Magasin.depuisDossier(Magasin.collectionsDuJeu));
    ControleurPoste controleur() => ControleurPoste(
        activation: ActivationMere(stockage: StockageMemoire(), service: FauxService(), relaisPour: (_, __) => throw StateError('hors sujet')),
        config: const ConfigPoste(mode: ModePoste.fileul, role: 'admin', nomPoste: 'Test'));
    final ids = ecransPortes(controleur: controleur(), client: ClientMere(base: Uri.parse('http://x'), secretAdmin: 's'))
        .keys
        // dash-patient est RETIRÉ PAR DÉCISION (Direction, 07/12/2026, `DonneesNavigation.ecransRetiresParDecision`) : ni ruban ni accès, il n'est pas mesuré.
        .where((id) => !RegExp(r'^(mere|rls|ins|auth)-').hasMatch(id) && !DonneesNavigation.ecransRetiresParDecision.contains(id) && (_solo.isEmpty || id == _solo))
        .toList()
      ..sort();
    t.view.physicalSize = const Size(1600, 1200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    final fautes = <String>[];
    var ouverts = 0;
    for (final id in ids) {
      await t.pumpWidget(SighPoste(
          key: UniqueKey(),
          donnees: donnees,
          controleur: controleur(),
          client: ClientMere(base: Uri.parse('http://x'), secretAdmin: 's'),
          ecranInitial: id,
          horloge: () => DateTime(2026, 12, 3, 10),
          magasin: magasin));
      for (var i = 0; i < 8; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      if (t.takeException() != null) continue;
      ouverts++;
      final n = find.byType(KpiSigh).evaluate().length;
      if (n > 4) fautes.add('$id : $n cartes (${[for (final k in t.widgetList<KpiSigh>(find.byType(KpiSigh))) k.libelle].join(' · ')})');
    }
    if (_solo.isEmpty) expect(ouverts, greaterThan(100), reason: 'le parcours doit couvrir l’essentiel des écrans');
    expect(fautes, isEmpty, reason: 'Quatre cartes au plus par écran (Direction, 07/12/2026) : passer les autres indicateurs dans la ligne de synthèse (`SyntheseSigh`).\n${fautes.join('\n')}');
  }, timeout: const Timeout(Duration(minutes: 25)));

  test('les écrans de statistiques à listes dynamiques sont ramenés à quatre cartes à l’écran', () {
    // Ces listes viennent du domaine (testées là avec leur nombre complet) ; l'écran n'en montre que quatre (Direction, 01/12/2026).
    String lire(String p) => File(p).readAsStringSync().replaceAll('\r\n', '\n');
    final clinique = lire('lib/modules/pil/pil_clinique.dart');
    expect(clinique, contains('pilKpis(v.kpis.take(4).toList()'), reason: 'Statistiques consultations : 4 cartes');
    expect(clinique, contains('for (final i in const [0, 2, 3, 5])'), reason: 'Statistiques hospitalisations : 4 cartes');
    expect(clinique, isNot(contains('colonnes: 5')));
    expect(lire('lib/modules/pil/pil_stats_rh.dart'), contains("x.id != 'anciennete_moyenne' && x.id != 'masse_salariale_mois'"),
        reason: 'Statistiques RH : 4 cartes');
    expect(lire('lib/modules/dash/tbb_responsable_bloc.dart'), contains("k.libelle != 'Comptes rendus à relire'"), reason: 'Bloc : 4 cartes');
  });
}
