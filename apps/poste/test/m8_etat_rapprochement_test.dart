// ÉTAT DE CAISSE PAR MODALITÉ, RAPPROCHEMENT MOBILE MONEY, RÈGLEMENT À PLUSIEURS VERSEMENTS (Direction de Baguidi, 23/11/2026) : écrans, droits, navigation, refus nommés.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/modules/m8/saisie_versements.dart';

import 'aide_polices.dart';

final donnees = DonneesNavigation.depuisDossier();
final auj = DateTime(2026, 11, 23, 10);

Map<String, Object?> vers(String id, num montant, String type, {String? op, String ref = '', String sens = 'versement', String? annule, String jour = '2026-11-23'}) => {
      'id': id,
      'numero': 'VRS-2026-$id',
      'factureId': 'F-$id',
      'factureNumero': 'FN-$id',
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

Magasin jeu() => Magasin({
      'versements': [
        vers('1', 5000, 'mobile_money', op: 'MTN', ref: 'MP26.1234'),
        vers('2', 3000, 'mobile_money', op: 'Moov', ref: 'MV-77'),
        vers('3', 4000, 'especes'),
        vers('4', 2000, 'mobile_money', op: 'MTN', ref: 'ANNULEE-9'),
        vers('5', 2000, 'mobile_money', op: 'MTN', ref: 'ANNULEE-9', sens: 'contrepassation', annule: '4'),
        vers('6', 1000, 'especes', jour: '2026-11-22'),
        vers('7', 1000, 'especes', jour: '2026-11-23', annule: '6', sens: 'contrepassation'),
      ],
      'rapprochementsVersement': [],
    });

Future<void> ouvrir(WidgetTester t, Magasin m, String ecran, String role) async {
  t.view.physicalSize = const Size(1600, 1600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(key: UniqueKey(), donnees: donnees, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: ecran, magasin: m, horloge: () => auj));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  group('navigation et droits : dérivés, jamais écrits à la main', () {
    test('les deux écrans sont à la rangée « Facturation & Caisse » après les recettes, avec les droits de lecture de « Recettes par période »', () {
      final nav = donnees;
      for (final id in [DonneesNavigation.ecranEtatCaisseModalite, DonneesNavigation.ecranRapprochementMobileMoney]) {
        expect(nav.manifeste.ecran(id), isNotNull, reason: id);
        for (final r in ['admin', 'comptable', 'da', 'caissier', 'direction']) {
          expect(nav.matrice.peutVoir(r, id), nav.matrice.peutVoir(r, 'm8-recettes'), reason: '$id / $r');
        }
        for (final r in ['medecin', 'laborantin', 'reception']) {
          expect(nav.matrice.peutVoir(r, id), isFalse, reason: '$id / $r');
        }
      }
      // ADAPTÉ (décision de la Direction du 08/12/2026, nuit, « rubans par parcours », `planRubans`) : au méga-menu « Encaissements & caisse », les deux écrans suivent
      // « État de caisse journalier » et précèdent « Recettes par période ».
      final rangee = nav.manifeste.rangeeDe('m8-recettes')!;
      final i = rangee.ecrans.indexOf('m8-caisse');
      expect(rangee.ecrans.sublist(i + 1, i + 3), ['m8-etat-caisse-modalite', 'm8-rapprochement-mm']);
      expect(rangee.ecrans[i + 3], 'm8-recettes');
      expect(nav.manifeste.ecran('m8-recettes')!.domaine, 'Caisse', reason: '« Finances » devient « Caisse » (08/12/2026)');
    });

    test('le geste « rapprocher_mobile_money » est porté par l’écran, avec ses rôles d’origine', () {
      final g = gesteReserve(gesteRapprocherMobileMoney)!;
      expect(g.ecran, 'm8-rapprochement-mm');
      expect(g.rolesDefaut, unorderedEquals(['comptable', 'da', 'admin']));
    });
  });

  group('règlement : plafond et refus nommés dans la saisie de la caisse', () {
    test('un trop-perçu est refusé en nommant VERSEMENT_SUPERIEUR_AU_DU ; un montant non entier aussi', () {
      final refus = <String>[];
      final sv = SaisieVersements(magasin: jeu(), aRepartir: () => 3000, toast: (t, d) => refus.add(d));
      sv.form.poser('versement_type', 'especes');
      sv.form.poser('versement_montant', '3500');
      expect(sv.ajouter(), isFalse);
      expect(refus.last, contains('VERSEMENT_SUPERIEUR_AU_DU'));
      sv.form.poser('versement_montant', '1500,5');
      expect(sv.ajouter(), isFalse);
      expect(refus.last, contains('VERSEMENT_MONTANT_INVALIDE'));
      sv.form.poser('versement_montant', '3000');
      expect(sv.ajouter(), isTrue);
      expect(sv.reste, 0);
    });
  });

  testWidgets('état de caisse par modalité : total par modalité, contre-passations déduites, total général, hors jour', (t) async {
    await ouvrir(t, jeu(), 'm8-etat-caisse-modalite', 'comptable');
    expect(find.text('Mobile Money — MTN'), findsOneWidget);
    expect(find.text('Mobile Money — Moov'), findsOneWidget);
    expect(find.text('Espèces'), findsOneWidget);
    expect(find.text('TOTAL GÉNÉRAL'), findsOneWidget);
    // Net du jour : MTN 5 000 + 2 000 − 2 000, Moov 3 000, espèces 4 000 − 1 000 (contre-passation d’un versement de la veille).
    final attendu = 5000 + 3000 + 3000;
    expect(t.widget<Text>(find.byKey(const Key('etatcaisse:total'))).data, money(attendu));
    // La contre-passation du versement de la veille est repérée « hors jour ».
    expect(find.byKey(const Key('etatcaisse:horsjour:0')), findsOneWidget);
    expect(find.textContaining('un autre jour'), findsWidgets);
    // Une période sans versement.
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('état de caisse : rapport en lecture seule, aucune commande d’écriture', (t) async {
    await ouvrir(t, jeu(), 'm8-etat-caisse-modalite', 'caissier');
    expect(find.text('TOTAL GÉNÉRAL'), findsOneWidget);
    expect(find.text('Rapprocher'), findsNothing);
  });

  testWidgets('rapprochement : le comptable colle le relevé ; la concordance rapproche, les écarts se nomment, rien n’est écrit sur un écart', (t) async {
    final m = jeu();
    await ouvrir(t, m, 'm8-rapprochement-mm', 'comptable');
    expect(find.text('Versements Mobile Money à rapprocher'), findsOneWidget);
    expect(find.text('MP26.1234'), findsOneWidget);
    expect(find.text('ANNULEE-9'), findsNothing, reason: 'un versement annulé n’est pas à rapprocher');
    await t.enterText(find.descendant(of: find.byKey(const Key('kit:champ:releve')), matching: find.byType(TextField)), 'MP26.1234 ; 5000\nMV-77 ; 2500\nINCONNUE ; 100\nmp26.1234 ; 5000');
    await t.pump();
    await t.ensureVisible(find.byKey(const Key('rapprochement:lancer')));
    await t.tap(find.byKey(const Key('rapprochement:lancer')));
    await t.pump(const Duration(milliseconds: 500));
    final col = m.collection(colRapprochementsVersement);
    expect(col.toutes.length, 1);
    final f = col.toutes.single;
    expect(f['versementId'], '1');
    expect(f['auteur'], isNotEmpty);
    expect(f['role'], 'comptable');
    expect(f['date'], '2026-11-23');
    // Le versement lui-même n'est pas réécrit.
    expect(m.collection(colVersements).parId('1')!.containsKey('rapproche'), isFalse);
    expect(find.textContaining('rapproché (${money(5000)})'), findsOneWidget);
    expect(find.textContaining(codeRapprochementMontantDifferent), findsOneWidget);
    expect(find.textContaining(codeRapprochementReferenceInconnue), findsOneWidget);
    expect(find.textContaining(codeRapprochementDoublonReleve), findsOneWidget);
    // Journal d'audit (RG-12).
    expect(m.collection('audit').toutes.any((a) => '${a['action']}'.contains('Rapprochement Mobile Money')), isTrue);
    // Le versement rapproché sort de la liste « à rapprocher » et ne se rapproche plus deux fois.
    await t.enterText(find.descendant(of: find.byKey(const Key('kit:champ:releve')), matching: find.byType(TextField)), 'MP26.1234;5000');
    await t.pump();
    // L'écran porte désormais l'import CSV et le bloc espèces (06/12/2026) : il défile et le résultat du premier relevé recouvre le point de touche ; la commande
    // (déjà touchée une fois plus haut) est rejouée par son geste.
    t.widget<BoutonSigh>(find.byKey(const Key('rapprochement:lancer'))).onPressed!();
    await t.pump(const Duration(milliseconds: 500));
    expect(col.toutes.length, 1);
    expect(find.textContaining(codeRapprochementReferenceInconnue), findsNothing, reason: 'le versement rapproché reste lisible : déjà rapproché, pas inconnu');
    expect(find.textContaining(codeRapprochementDejaFait), findsOneWidget);
    await t.pump(const Duration(seconds: 15));
  });

  testWidgets('rapprochement : sans le geste réservé, la saisie du relevé est ABSENTE (jamais grisée) et l’écran se lit seulement', (t) async {
    final m = jeu();
    await ouvrir(t, m, 'm8-rapprochement-mm', 'caissier');
    expect(find.byKey(const Key('rapprochement:lecture-seule')), findsOneWidget);
    expect(find.byKey(const Key('rapprochement:lancer')), findsNothing);
    expect(find.byKey(const Key('kit:champ:releve')), findsNothing);
    expect(find.text('MP26.1234'), findsOneWidget);
    expect(m.collection(colRapprochementsVersement).toutes, isEmpty);
  });

  test('un rapprochement est une ligne de journal : le moteur refuse de la modifier ou de l’archiver', () {
    final m = jeu();
    final col = m.collection(colRapprochementsVersement);
    final f = col.inserer({'versementId': '1', 'reference': 'MP26.1234', 'montant': 5000, 'statut': 'actif'}, prefixe: 'RMM').fiche;
    expect(() => col.mettreAJour(f['id'], {'montant': 1}), throwsA(anything));
    expect(() => col.archiver(f['id']), throwsA(anything));
    expect(col.toutes.single['montant'], 5000);
  });
}
