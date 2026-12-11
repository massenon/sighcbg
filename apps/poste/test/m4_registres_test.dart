import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';

import 'aide_polices.dart';
import 'fuseau_aide.dart';

/// Rejoue les vecteurs de la maternité (prototype_html/build/vecteurs-maternite.js) sur les onze registres de M4 portés : indicateurs, ordre et
/// contenu des lignes, filtres, plage de dates. Le jeu est celui de la maquette (le même que celui des vecteurs), l'horloge le 16/08/2026.
typedef M = Map<String, Object?>;
M obj(Object? o) => (o as Map).cast<String, Object?>();
List<M> liste(Object? o) => [for (final x in (o as List)) obj(x)];

final donnees = DonneesNavigation.depuisDossier();
final vec = obj(jsonDecode(File('../../packages/domaine/test/vecteurs/mat_lectures.json').readAsStringSync()));
final lectures = obj(vec['lectures']);
final auj = instantMaquette(2026, 8, 16, 12);

Magasin jeu() => Magasin.depuisDossier(Magasin.collectionsDuJeu);

Future<void> ouvrir(WidgetTester t, Magasin m, String ecran) async {
  t.view.physicalSize = const Size(1600, 1100);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(
      key: UniqueKey(),
      donnees: donnees,
      config: const ConfigPoste(mode: ModePoste.fileul, role: 'admin'),
      ecranInitial: ecran,
      magasin: m,
      horloge: () => auj));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

String s(Object? v) => '${v ?? ''}'.replaceAll(RegExp(r'[\s\u00A0\u202F]'), '');

/// Quatre cartes au plus par écran (Direction, 07/12/2026) : un indicateur de la maquette qui ne tient pas dans les cartes se lit dans la ligne de synthèse (`SyntheseSigh`).
bool estCarte(WidgetTester t, String l) => find.byWidgetPredicate((w) => w is KpiSigh && w.libelle == l).evaluate().isNotEmpty;

String kpi(WidgetTester t, String l) {
  if (estCarte(t, l)) return t.widget<KpiSigh>(find.byWidgetPredicate((w) => w is KpiSigh && w.libelle == l)).valeur;
  for (final s in t.widgetList<SyntheseSigh>(find.byType(SyntheseSigh))) {
    for (final (a, b) in s.elements) {
      if (a == l) return b;
    }
  }
  throw StateError('indicateur absent (ni carte ni synthèse) : $l');
}

String? indice(WidgetTester t, String l) => t.widget<KpiSigh>(find.byWidgetPredicate((w) => w is KpiSigh && w.libelle == l)).indice;

List<M> lignes(WidgetTester t) => t.state<TableauSighState>(find.byType(TableauSigh).first).lignesFiltrees.cast<M>();

void cas(String nom, Future<void> Function(WidgetTester) corps) => testWidgets(nom, (t) async {
      await corps(t);
      await t.pump(const Duration(seconds: 10));
    });

void main() {
  setUpAll(chargerPolices);

  for (final id in lectures.keys) {
    final v = obj(lectures[id]);
    group(id, () {
      cas('indicateurs rejouent la maquette', (t) async {
        await ouvrir(t, jeu(), id);
        for (final k in liste(v['kpis'])) {
          expect(s(kpi(t, '${k['label']}')), s(k['valeur']), reason: '${k['label']}');
          if (estCarte(t, '${k['label']}')) expect(s(indice(t, '${k['label']}')), s(k['indice']), reason: 'indice de ${k['label']}');
        }
      });

      cas('lignes : même ordre, même contenu (première page)', (t) async {
        await ouvrir(t, jeu(), id);
        final cols = t.widget<TableauSigh>(find.byType(TableauSigh).first).colonnes;
        final ls = lignes(t);
        expect(ls.length, v['nb']);
        final p1 = (v['page1'] as List).cast<List>();
        for (var i = 0; i < p1.length; i++) {
          // les « jj/mm/aaaa à HHhMM » rendent des instants : dits à l'heure locale du poste (fuseau_aide.dart)
          final attendu = s(murLocal([for (final c in p1[i]) c].join()));
          // Les colonnes ajoutées au registre PTME (registre papier national) n'existaient pas dans la maquette : on compare les colonnes d'origine.
          const ajoutees = {'date', 'ordreMensuel', 'categorie', 'trancheAge', 'depistage', 'resultats'};
          // ADAPTÉ (spécification Maternité adoptée par la Direction le 08/12/2026) : la colonne « Audit SDMR » s'ajoute au registre des décès ; les états du dossier
          // obstétrical se disent « En cours », « Accouchée », « Interrompue / Avortement », « Clôturée » (codes inchangés).
          // ADAPTÉ (décision de l'utilisateur du 10/12/2026, confidentialité PTME) : la colonne « Code confidentiel » s'ajoute au registre PTME.
          final ajouteesSpec = <String, Set<String>>{'m4-deces': {'auditSdmr'}, 'm4-ptme': {'codeConfidentiel'}};
          final obtenu = s([
            for (final c in cols)
              if (!(id == 'm4-ptme' && ajoutees.contains(c.cle)) && !(ajouteesSpec[id]?.contains(c.cle) ?? false)) c.enTexte(ls[i])
          ].join());
          final attenduSpec = id == 'm4-dossier-obstetrical' ? attendu.replaceAll(s('Suivi en cours'), s('En cours')).replaceAll(RegExp(r'Clos$'), s('Clôturée')) : attendu;
          expect(obtenu, attenduSpec, reason: 'ligne ${i + 1}');
        }
      });

      cas('filtres : effectifs identiques', (t) async {
        await ouvrir(t, jeu(), id);
        final tous = lignes(t);
        // ADAPTÉ (spécification Maternité du 08/12/2026) : le filtre « Trimestre » s'ajoute au dossier obstétrical ; les filtres de la maquette gardent leur rang.
        // (09/12/2026, passe d'intégration) Le filtre par sage-femme référente, ajouté hors maquette au même lot, se retire aussi de la comparaison.
        final defs = [
          for (final f in t.widget<TableauSigh>(find.byType(TableauSigh).first).filtres)
            if (!(id == 'm4-dossier-obstetrical' && (f.nom == 'trimestre' || f.nom == 'sageFemme'))) f
        ];
        final fv = liste(v['filtres']);
        for (var i = 0; i < fv.length; i++) {
          for (final e in liste(fv[i]['effets'])) {
            final d = defs[i];
            final n = tous.where((r) => d.correspond != null ? d.correspond!(r, '${e['valeur']}') : '${r[d.nom]}' == '${e['valeur']}').length;
            expect(n, e['nb'], reason: '${d.libelle} = ${e['valeur']}');
          }
        }
      });

      if (v['plage'] != null) {
        cas('plage de dates', (t) async {
          await ouvrir(t, jeu(), id);
          final tab = t.state<TableauSighState>(find.byType(TableauSigh).first);
          final p = liste(v['plage']);
          await t.tap(find.byKey(const Key('mat:sept-jours')));
          await t.pump();
          expect(tab.lignesFiltrees.length, p[0]['nb']);
          await t.tap(find.byKey(const Key('mat:toute-periode')));
          await t.pump();
          expect(tab.lignesFiltrees.length, p[2]['nb']);
        });
      }
    });
  }
}
