// CAISSE & REMISES (Direction, 08/12/2026) : la remise accordée à « Nouvelle facture » (geste réservé, motif obligatoire, plafond, trace), la fenêtre du RÉCAPITULATIF avant
// encaissement et ses trois commandes (« Régler en plusieurs modes », « Facture pro-forma », « Ticket de caisse »), le récapitulatif de l'assurance du patient éditable par les
// modales de « Assurés et cartes ».
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/session_caisse_poste.dart';
import 'package:sigh_poste/impression/apercu.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';
import 'm8_remise_consommable_test.dart' as r;

num n(Object? v) => v is num ? v : (num.tryParse('${v ?? ''}') ?? 0);

/// Une ligne libre, avec sa remise (si les champs existent).
Future<void> ligne(WidgetTester t, String libelle, String prix, {String? remise, String? motif}) async {
  await r.choisir(t, 'Acte / consultation', 'Ligne libre');
  await r.saisir(t, 'designation', libelle);
  await r.saisir(t, 'prix', prix);
  if (remise != null) await r.saisir(t, 'remise', remise);
  if (motif != null) await r.saisir(t, 'motifRemise', motif);
  await r.toucher(t, find.widgetWithText(BoutonSigh, 'Ajouter'));
}

/// Ouvre la fenêtre du récapitulatif (sans la confirmer).
Future<void> ouvrirRecap(WidgetTester t) async {
  final b = find.byKey(const Key('facturation:enregistrer-encaisser'));
  await t.ensureVisible(b);
  await t.pump(const Duration(milliseconds: 300));
  await t.tap(b);
  await t.pump(const Duration(milliseconds: 400));
}

Future<void> appuyer(WidgetTester t, String cle) async {
  await t.tap(find.byKey(Key(cle)));
  await t.pump(const Duration(milliseconds: 400));
}

/// Les factures remisées : le jeu n'en porte aucune, ce sont donc celles que l'essai vient d'émettre.
List<Map<String, Object?>> nouvelles(dynamic m, int avant) {
  final toutes = [for (final f in (m.collection('factures').actives as List)) (f as Map).cast<String, Object?>()];
  return toutes.where((f) => n(f['montantRemises']) > 0 || f['remiseGlobale'] != null).toList();
}

void main() {
  setUpAll(() => SessionCaissePoste.desactiveEnEssai = true);
  setUpAll(chargerPolices);
  setUp(() => ImpressionPoste.enregistrer = (pdf, nom) async => '/faux/$nom.pdf');
  tearDown(ToastsSigh.viderPourTests);

  void cas(String nom, Future<void> Function(WidgetTester) corps) => testWidgets(nom, (t) async {
        await corps(t);
        await t.pump(const Duration(seconds: 15));
      });

  num somme(Iterable<Map<String, Object?>> fs, String k) => fs.fold<num>(0, (a, f) => a + n(f[k]));

  cas('« Enregistrer et encaisser » ouvre le récapitulatif : lignes, totaux, total à encaisser, trois commandes ; Annuler n’écrit rien, Confirmer émet', (t) async {
    final m = r.magasin();
    final avant = m.collection('factures').actives.length;
    await r.ouvrir(t, m, role: 'admin');
    await ligne(t, 'Soin test', '1000');
    await ouvrirRecap(t);
    expect(find.byKey(const Key('recap:fenetre')), findsOneWidget);
    expect(find.byKey(const Key('recap:lignes')), findsOneWidget);
    expect(find.byKey(const Key('recap:totaux')), findsOneWidget);
    expect(find.byKey(const Key('recap:a-encaisser')), findsOneWidget);
    for (final k in const ['recap:plusieurs-modes', 'recap:proforma', 'recap:ticket', 'recap:annuler', 'recap:confirmer']) {
      expect(find.byKey(Key(k)), findsOneWidget, reason: k);
    }
    expect(find.text('Régler en plusieurs modes'), findsWidgets);
    expect(find.text('Facture pro-forma'), findsWidgets);
    expect(find.text('Ticket de caisse'), findsWidgets);
    await appuyer(t, 'recap:annuler');
    expect(m.collection('factures').actives.length, avant, reason: 'Annuler n’écrit rien');
    await ouvrirRecap(t);
    await appuyer(t, 'recap:confirmer');
    expect(m.collection('factures').actives.length, greaterThan(avant));
  });

  cas('depuis le récapitulatif : « Facture pro-forma » émet une pro-forma, « Régler en plusieurs modes » ouvre la fenêtre existante', (t) async {
    final m = r.magasin();
    final avant = m.collection('factures').actives.length;
    await r.ouvrir(t, m, role: 'admin');
    await ligne(t, 'Soin test', '1000');
    await ouvrirRecap(t);
    await appuyer(t, 'recap:plusieurs-modes');
    expect(find.text('Règlement en plusieurs modes'), findsOneWidget);
    await t.tap(find.widgetWithText(BoutonSigh, 'Annuler').last);
    await t.pump(const Duration(milliseconds: 400));
    await ouvrirRecap(t);
    await appuyer(t, 'recap:proforma');
    final f = m.collection('factures').actives.where((x) => x['proforma'] == true).toList();
    expect(m.collection('factures').actives.length, greaterThan(avant));
    expect(f, isNotEmpty);
  });

  cas('remise de ligne (administrateur) : 10 % avec motif ; la pièce porte le net, la remise et sa trace', (t) async {
    final m = r.magasin();
    final avant = m.collection('factures').actives.length;
    await r.ouvrir(t, m, role: 'admin');
    expect(find.byKey(const Key('kit:champ:remise')), findsOneWidget, reason: 'le geste d’origine de l’administrateur');
    expect(find.byKey(const Key('kit:champ:motifRemise')), findsOneWidget);
    await ligne(t, 'Soin test', '10000', remise: '10', motif: 'Geste commercial');
    // Utilisateur, 09/12/2026 : le bandeau d'explication des remises n'est plus affiché sur l'écran ; les règles et les refus nommés sont inchangés.
    expect(find.byKey(const Key('remise:mention')), findsNothing);
    expect(find.textContaining('Remise de ligne avant la prise en charge'), findsNothing);
    await r.toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer et encaisser'));
    final fs = nouvelles(m, avant);
    expect(fs, isNotEmpty);
    expect(somme(fs, 'montantRemises'), 1000);
    expect(somme(fs, 'montantTTC'), 9000);
    expect(fs.first[champRemiseMotif], 'Geste commercial');
    expect('${fs.first[champRemiseAccordeePar] ?? ''}', isNotEmpty, reason: 'RG-12 : l’auteur est tracé');
  });

  cas('remise de ligne sans motif : refus nommé, rien n’est émis', (t) async {
    final m = r.magasin();
    final avant = m.collection('factures').actives.length;
    await r.ouvrir(t, m, role: 'admin');
    await ligne(t, 'Soin test', '10000', remise: '10');
    await r.toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer et encaisser'));
    expect(m.collection('factures').actives.length, avant);
    expect(find.textContaining(codeRemiseSansMotif), findsWidgets);
  });

  cas('remise sur la facture (part assuré) : 500 F avec motif ; le net et la remise globale sont sur la pièce', (t) async {
    final m = r.magasin();
    final avant = m.collection('factures').actives.length;
    await r.ouvrir(t, m, role: 'admin');
    await ligne(t, 'Soin test', '10000');
    expect(find.byKey(const Key('remise:globale')), findsOneWidget);
    await r.saisir(t, 'remiseGlobale', '500');
    await r.saisir(t, 'motifRemiseGlobale', 'Indigence constatée');
    await r.toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer et encaisser'));
    final fs = nouvelles(m, avant);
    expect(somme(fs, 'montantRemises'), 500);
    expect(somme(fs, 'montantTTC'), 9500);
    expect(somme(fs, 'remiseGlobale'), 500);
  });

  cas('récapitulatif de l’assurance du patient : affiché, et « Changer d’assurance » ouvre la modale de « Assurés et cartes »', (t) async {
    final m = r.magasin();
    await r.ouvrir(t, m, role: 'admin');
    expect(find.byKey(const Key('caisse:recap-assurance')), findsOneWidget);
    // ADAPTÉ (décision de l'utilisateur du 10/12/2026) : « Changer d'assurance » est réservé au patient COUVERT ; un patient sans couverture reçoit « Ajouter une couverture »
    // (modale de création de « Assurés et cartes »). Les deux ouvrent une modale de « Assurés et cartes ».
    final couvert = find.byKey(const Key('caisse:assurance-changer')).evaluate().isNotEmpty;
    expect(find.byKey(Key(couvert ? 'caisse:assurance-changer' : 'caisse:assurance-ajouter')), findsOneWidget);
    expect(find.byKey(Key(couvert ? 'caisse:assurance-ajouter' : 'caisse:assurance-changer')), findsNothing);
    await ligne(t, 'Soin test', '1000');
    expect(find.byKey(const Key('caisse:recap-parts')), findsOneWidget, reason: 'les parts se recalculent avec les lignes');
    final b = find.byKey(Key(couvert ? 'caisse:assurance-changer' : 'caisse:assurance-ajouter'));
    await t.ensureVisible(b);
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(b);
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text(couvert ? 'Changer d’assurance' : 'Ajouter une couverture'), findsWidgets);
  });
}
