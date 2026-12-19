import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/certificats_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';
import 'm14_aide.dart';

/// PILOTAGE v2 (relevé du 07/12/2026) : chiffres justes (reste dû réel des compagnies, stock au PAMP, part du personnel déduite), « la Direction » au lieu de
/// l'ancien sigle, écrans complétés (Direction, Statistiques de la Direction, Administrateur, tableau décisionnel, coût global, tableaux de bord par poste) et
/// retrait réversible de l'Espace patient. Les règles chiffrées sont rejouées au domaine (`packages/domaine/test/pilotage_test.dart`).
Magasin magasinComplet() => Magasin.depuisDossier(Magasin.collectionsDuJeu);

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  casM14('dash-direction : encours M9, prise en charge M10, trésorerie, bandeau de période (N-1) et corbeille des décisions', (t) async {
    await ouvrirM14(t, magasinComplet(), 'dash-direction');
    for (final l in ['Encours des compagnies (M9)', 'Prise en charge du personnel (M10)', 'Trésorerie de la période']) {
      expect(find.text(l), findsOneWidget, reason: l);
    }
    expect(find.byKey(const Key('pil:corbeille-decisions')), findsOneWidget);
    expect(find.byKey(const Key('tb:exporter:tableau-direction')), findsOneWidget);
    expect(find.textContaining('Stock détenu'), findsNothing);
  });

  casM14('dash-da : filtres pôle et clientèle, taux de recouvrement et de rejet, plus aucun ancien sigle', (t) async {
    await ouvrirM14(t, magasinComplet(), 'dash-da');
    expect(find.text('Taux de recouvrement'), findsOneWidget);
    expect(find.text('Taux de rejet des compagnies'), findsOneWidget);
    expect(find.textContaining('en l’absence de la Direction'), findsOneWidget);
    expect(find.textContaining(RegExp(r'\bDA\b')), findsNothing);
    expect(find.byKey(const Key('tb:imprimer:statistiques-direction')), findsOneWidget);
  });

  casM14('dash-admin : la dernière sauvegarde n’est plus une constante ; état e-MCF et accès au test du boîtier', (t) async {
    await ouvrirM14(t, magasinComplet(), 'dash-admin');
    expect(find.text('02h00 — automatique'), findsNothing);
    expect(find.text('Certification e-MCF et synchronisation'), findsOneWidget);
    expect(find.byKey(const Key('pil:admin-lien:mecef-config')), findsOneWidget);
  });

  casM14('m12-tableau-decisionnel : horizon trimestre / semestre / année glissants et délai de paiement des compagnies', (t) async {
    await ouvrirM14(t, magasinComplet(), 'm12-tableau-decisionnel');
    expect(find.text('Délai de paiement des compagnies'), findsOneWidget);
    for (final j in ['trimestre', 'semestre', 'annee']) {
      expect(find.byKey(Key('pil:horizon:$j')), findsOneWidget);
    }
    await t.tap(find.byKey(const Key('pil:horizon:annee')));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('pil:horizon:annee')), findsOneWidget);
  });

  casM14('m12-bfr : le stock au PAMP, la créance des compagnies en reste dû réel', (t) async {
    await ouvrirM14(t, magasinComplet(), 'm12-bfr');
    expect(find.text('au PAMP (coût moyen pondéré d’achat)'), findsOneWidget);
    expect(find.textContaining('reste dû des compagnies'), findsOneWidget);
    expect(find.textContaining('prix de vente'), findsNothing);
  });

  casM14('dash-rh : le rôle RH est actif — plus de « compte RH fermé » ; congés, contrats à échéance, badges', (t) async {
    await ouvrirM14(t, magasinComplet(), 'dash-rh');
    expect(find.textContaining('compte RH a été fermé'), findsNothing);
    expect(find.text('Contrats à échéance proche'), findsOneWidget);
    expect(find.text('Badges actifs'), findsOneWidget);
  });

  test('la direction émettrice s’affiche « Direction » ; le segment technique du numéro reste', () {
    expect(CertificatsPoste.libelleDirection('DA'), 'Direction');
    expect(CertificatsPoste.libelleDirection('DM/DA'), 'DM / Direction');
    expect(CertificatsPoste.libelleDirection('DG/DE'), 'DG/DE', reason: 'un segment sans l’ancien sigle s’affiche tel quel');
    // Décision du 07/12/2026 : la graine des types porte « DIR » pour les numéros futurs ; l'ancien segment d'une pièce émise se lit toujours « Direction ».
    expect(CertificatsPoste.libelleDirection('DIR'), 'Direction');
    expect([for (final t in CertificatsPoste.types) ...t.$5.split('/')], isNot(contains('DA')), reason: 'aucun « DA » dans la graine des numéros futurs');
    expect([for (final t in CertificatsPoste.types) t.$5].where((x) => x.contains('DIR')), isNotEmpty);
  });

  test('l’Espace patient est retiré de la navigation par décision (réversible)', () {
    expect(DonneesNavigation.ecransRetiresParDecision, {'dash-patient'});
    expect(DonneesNavigation.depuisDossier().manifeste.ecran('dash-patient'), isNull);
  });
}
