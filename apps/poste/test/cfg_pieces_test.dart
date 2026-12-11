import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/service_parametres.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/m1/pieces.dart' show typesPiece;

import 'aide_polices.dart';
import 'm14_aide.dart';

typedef M = Map<String, Object?>;
M obj(Object? o) => (o as Map).cast<String, Object?>();
List<M> liste(Object? o) => [for (final x in (o as List)) obj(x)];
final v = obj(jsonDecode(File('../../packages/domaine/test/vecteurs/cfg.json').readAsStringSync()));
String s(Object? x) => '$x'.replaceAll(RegExp(r'[\s  ]'), '');

/// cfg-types-piece et cfg-certificats : les règles (numérotation, trames, KPI) sont rejouées sur les vecteurs de la maquette
/// (packages/domaine/test/cfa_regles_test.dart) ; ici, l'ÉCRAN — les collisions de sigles CONSERVÉES et signalées, la composition du texte au fil de la
/// saisie, la délivrance (numéro, archivage au dossier, journal RG-12, impression), l'annulation motivée (RG-14) et les droits.
void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);
  final tp = obj(v['typesPiece']);
  final ce = obj(v['certificats']);

  Future<void> chercher(WidgetTester t, String q) async {
    await t.enterText(find.byWidgetPredicate((w) => w is TextField && (w.decoration?.hintText ?? '').startsWith('Rechercher')).first, q);
    await t.pump(const Duration(milliseconds: 500));
  }

  group('cfg-types-piece', () {
    casM14('ouverture : indicateurs, les collisions de sigles sont CONSERVÉES et nommées, en-têtes de la maquette', (t) async {
      final m = magasinM14();
      await ouvrirM14(t, m, 'cfg-types-piece');
      for (final k in (tp['kpis'] as List).cast<List>().take(3)) {
        expect(find.text('${k[0]}'), findsOneWidget, reason: '${k[0]}');
        expect(find.text('${k[1]}'), findsWidgets, reason: '${k[0]} = ${k[1]}');
      }
      expect(find.text('Pièces délivrées'), findsOneWidget);
      expect(find.textContaining('CMA pour l’accouchement et pour l’aptitude'), findsNothing, reason: 'le texte fixe sur les collisions est supprimé (Direction, 21/11/2026)');
      for (final h in obj(tp['tableau'])['entetes'] as List) {
        expect(find.text('$h'.toUpperCase()), findsWidgets, reason: '$h');
      }
      expect(find.text('collision'), findsNWidgets(4));
      expect(find.widgetWithText(BoutonSigh, 'Nouveau type de pièce'), findsOneWidget);
    });

    casM14('détail d’un sigle en collision : la numérotation et la raison de la conservation', (t) async {
      final m = magasinM14();
      await ouvrirM14(t, m, 'cfg-types-piece');
      await chercher(t, 'Certificat médical d’aptitude');
      await toucherM14(t, find.byTooltip('Consulter').first);
      expect(find.text('CMA n°/n°/CBG/DG/DE/2026'), findsOneWidget);
      expect(find.text('SOS seule'), findsOneWidget);
      expect(find.textContaining('Le sigle CMA est aussi celui de : Certificat médical d’accouchement'), findsOneWidget, reason: 'la collision se CALCULE des données');
    });

    casM14('création : un type sans tarif est « non tarifé » ; champs obligatoires refusés, rien n’est écrit ; archivage motivé', (t) async {
      final m = magasinM14();
      await ouvrirM14(t, m, 'cfg-types-piece');
      final avant = m.collection('typesPiece').toutes.length;
      await toucherM14(t, find.widgetWithText(BoutonSigh, 'Nouveau type de pièce'));
      await toucherM14(t, find.widgetWithText(BoutonSigh, 'Créer'));
      expect(find.text('Le formulaire comporte des erreurs.'), findsOneWidget);
      expect(m.collection('typesPiece').toutes.length, avant);
      await t.pump(const Duration(seconds: 10));
      await saisir(t, 'sigle', 'TST');
      await saisir(t, 'libelle', 'Pièce test');
      await saisir(t, 'direction', 'DM');
      await toucherM14(t, find.widgetWithText(BoutonSigh, 'Créer'));
      final f = m.collection('typesPiece').toutes.first;
      expect([f['sigle'], f['libelle'], f['direction']], ['TST', 'Pièce test', 'DM']);
      expect(f['tarifCode'] ?? '', '', reason: 'le prix ne se saisit plus dans la modale du type');
      expect(find.text('Type de pièce créé.'), findsOneWidget);
      await t.pump(const Duration(seconds: 10));
      await chercher(t, 'Pièce test');
      await toucherM14(t, find.byTooltip('Archiver').first);
      await t.enterText(find.byType(TextField).last, 'Doublon');
      await t.pump();
      await t.tap(find.widgetWithText(BoutonSigh, 'Archiver').last);
      await t.pump(const Duration(milliseconds: 400));
      expect(m.collection('typesPiece').archivees.length, 1);
      expect(m.collection('typesPiece').toutes.length, avant + 1);
    });

    casM14('droits : en lecture seule, aucune commande d’écriture', (t) async {
      final m = magasinM14();
      await ouvrirM14(t, m, 'cfg-types-piece', role: 'admin', donnees: donneesLectureSeule('admin', 'cfg-types-piece'));
      expect(find.widgetWithText(BoutonSigh, 'Nouveau type de pièce'), findsNothing);
      expect(find.byTooltip('Modifier'), findsNothing);
      expect(find.byTooltip('Archiver'), findsNothing);
      expect(find.byTooltip('Consulter'), findsWidgets);
      expect(find.textContaining('Lecture seule'), findsOneWidget);
    });
  });

  group('cfg-certificats : une seule source avec « Certificats & attestations »', () {
    M piece(String id, String typeId, String libelle, String date, {num? montant}) => {
          'id': id, 'statut': 'actif', 'reference': 'REF-$id', 'typeId': typeId, 'libelle': libelle, 'dateDelivrance': date, 'patient': 'AGORO Awa', 'patientCode': 'CBG/1/26',
          'medecin': 'IDOHOU Abraham', 'montant': montant,
        };

    casM14('ouverture : quatre indicateurs de la maquette, une carte par type du référentiel unique « typesPiece » (et non plus huit modèles à part), registre vide qui le dit', (t) async {
      final m = magasinM14();
      await ouvrirM14(t, m, 'cfg-certificats');
      for (final k in (ce['kpis'] as List).cast<List>()) {
        expect(find.text('${k[0]}'), findsOneWidget, reason: '${k[0]}');
      }
      expect(find.text('Types de certificats — cliquer pour rédiger'), findsOneWidget);
      // Décision du 08/12/2026 : l'écran s'appelle lui-même « Registre des certificats délivrés » : le titre de la page (onglet, fil d'Ariane, en-tête)
      // et celui du tableau portent le même texte.
      expect(find.text('Registre des certificats délivrés'), findsAtLeastNWidgets(2));
      expect(find.byKey(const Key('titre-page')), findsOneWidget);
      final types = m.collection('typesPiece').actives;
      expect(types, isNotEmpty);
      for (final ty in types) {
        expect(find.byKey(Key('cfa:type:${ty['id']}')), findsOneWidget, reason: '${ty['libelle']}');
        expect(find.text('${ty['libelle']}'), findsWidgets, reason: '${ty['libelle']}');
      }
      expect(find.byKey(const Key('cfa:type:repos')), findsNothing, reason: 'l’ancien gabarit « repos » n’est plus une seconde liste de types');
      expect(find.text('Aucun certificat délivré.'), findsOneWidget);
      expect(find.byKey(const Key('cfa:ancien-registre')), findsNothing);
    });

    casM14('les compteurs et le registre sont CEUX du registre unique : une pièce délivrée à « Certificats & attestations » s’y lit aussitôt, avec la même référence et le même prix de grille', (t) async {
      final m = magasinM14();
      final types = m.collection('typesPiece').actives;
      final cible = types.firstWhere((x) => x['tarifCode'] != null);
      m.collection('pieces').inserer(piece('PCE1', '${cible['id']}', '${cible['libelle']}', '2026-10-12', montant: 7000), prefixe: 'PCE');
      m.collection('pieces').inserer(piece('PCE2', '${cible['id']}', '${cible['libelle']}', '2026-09-12', montant: 7000), prefixe: 'PCE');
      await ouvrirM14(t, m, 'cfg-certificats');
      String kpi(String libelle) => t.widget<KpiSigh>(find.byWidgetPredicate((w) => w is KpiSigh && w.libelle == libelle)).valeur;
      expect(kpi('Certificats délivrés'), '2');
      expect(kpi('Types au catalogue'), '${typesPiece(m).length}', reason: 'les types sont ceux du référentiel unique, comme au registre de « Certificats & attestations »');
      expect(kpi('Délivrés ce mois'), '1', reason: 'l’année ET le mois comptent (le 12/09 n’est pas du mois courant)');
      expect(kpi('Praticiens signataires'), '1');
      expect(find.text('REF-PCE1'), findsOneWidget);
      expect(find.textContaining('2 délivré(s)'), findsOneWidget, reason: 'le compteur de la carte du type');
      expect(m.collection('certificats').toutes, isEmpty, reason: 'aucune seconde collection n’est écrite');
    });

    casM14('la carte d’un type ouvre le registre unique où la pièce se délivre ; « Rééditer » imprime la pièce du registre', (t) async {
      final m = magasinM14();
      final cible = m.collection('typesPiece').actives.first;
      m.collection('pieces').inserer(piece('PCE1', '${cible['id']}', '${cible['libelle']}', '2026-10-12'), prefixe: 'PCE');
      await ouvrirM14(t, m, 'cfg-certificats');
      expect(find.byTooltip('Rééditer'), findsOneWidget);
      await toucherM14(t, find.byKey(Key('cfa:type:${cible['id']}')));
      expect(find.byKey(Key('cfa:type:${cible['id']}')), findsNothing, reason: 'l’écran a cédé la place au registre unique de « Certificats & attestations »');
    });

    casM14('l’ancien registre à huit modèles reste LISIBLE (RG-14) : annoncé, rééditable, sans aucune délivrance possible', (t) async {
      final m = magasinM14();
      m.collection('certificats').inserer({
        'statut': 'actif', 'numero': 'CERT-2026-0001', 'type': 'repos', 'date': '2026-09-02', 'patientCode': 'CBG/1/26', 'patient': 'AGORO Awa', 'praticien': 'IDOHOU Abraham',
        'duree': 3, 'dateDebut': '2026-09-02',
      }, prefixe: 'CERT');
      await ouvrirM14(t, m, 'cfg-certificats');
      expect(find.byKey(const Key('cfa:ancien-registre')), findsOneWidget);
      expect(find.text('Ancien registre des certificats (lecture seule)'), findsOneWidget);
      expect(find.text('CERT-2026-0001'), findsOneWidget);
      expect(find.widgetWithText(BoutonSigh, 'Délivrer le certificat'), findsNothing, reason: 'la délivrance n’existe plus ici');
      expect(find.byTooltip('Annuler le certificat'), findsNothing);
      expect(m.collection('certificats').actives, hasLength(1), reason: 'rien n’est supprimé');
    });

    casM14('droits : sans le droit d’écrire, ni « Délivrer une pièce » ni carte cliquable', (t) async {
      final m = magasinM14();
      await ouvrirM14(t, m, 'cfg-certificats', role: 'admin', donnees: donneesLectureSeule('admin', 'cfg-certificats'));
      expect(find.textContaining('Lecture seule'), findsOneWidget);
      expect(find.widgetWithText(BoutonSigh, 'Délivrer une pièce'), findsNothing);
      final cible = m.collection('typesPiece').actives.first;
      await t.tap(find.byKey(Key('cfa:type:${cible['id']}')));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.byKey(Key('cfa:type:${cible['id']}')), findsOneWidget, reason: 'la carte ne navigue pas sans le droit d’écrire');
    });
  });
}
