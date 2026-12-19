import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/impression/apercu.dart' show ImpressionPoste;
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';
import 'm14_aide.dart';

/// LE RÉFÉRENTIEL COMPTABLE SYSCOHADA (Direction, 07/12/2026, à valider par le comptable) vu du poste : l'onglet du plan comptable (comptes par rôle, comptes à créer, remise
/// en banque), l'intangibilité d'une écriture validée tenue AU MOTEUR, les codes de journal documentés, l'export Sage Saari par « Enregistrer sous ». Les schémas
/// d'écriture sont rejoués au domaine (`packages/domaine/test/cpa_syscohada_test.dart`, vecteurs `syscohada_ecritures.json`).
void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  group('onglet « Référentiel SYSCOHADA (à valider) » du plan comptable', () {
    casM14('les comptes par rôle et leur défaut, « à valider par le comptable » ; les comptes absents du plan se créent par un geste', (t) async {
      final m = magasinM14();
      await ouvrirM14(t, m, 'm12-plan-comptable');
      await toucherM14(t, find.text('Référentiel SYSCOHADA (à valider)'));
      expect(find.textContaining('à valider par le comptable'), findsWidgets);
      expect(find.text('Créance compagnie d’assurance (part assurée)'), findsOneWidget);
      expect(find.text('411120'), findsWidgets);
      final avant = m.collection('comptes').actives.length;
      final absents = cpaComptesAbsentsDuPlan(m.collection('comptes').actives);
      expect(absents, isNotEmpty);
      await toucherM14(t, find.byKey(const Key('syscohada:creer-comptes')));
      expect(m.collection('comptes').actives.length, avant + absents.length);
      final cree = m.collection('comptes').actives.firstWhere((x) => x['num'] == '411120');
      expect('${cree['source']}', contains('à valider'));
      expect(cpaComptesAbsentsDuPlan(m.collection('comptes').actives), isEmpty);
      await t.pump();
      expect(find.byKey(const Key('syscohada:creer-comptes')), findsNothing, reason: 'plus rien à créer : la commande disparaît');
    });

    casM14('en lecture seule : ni création de comptes, ni remise en banque, ni reclassement — ABSENTS', (t) async {
      final m = magasinM14();
      await ouvrirM14(t, m, 'm12-plan-comptable', role: 'comptable', donnees: donneesLectureSeule('comptable', 'm12-plan-comptable'));
      await toucherM14(t, find.text('Référentiel SYSCOHADA (à valider)'));
      expect(find.byKey(const Key('syscohada:creer-comptes')), findsNothing);
      expect(find.byKey(const Key('syscohada:remise-cheques')), findsNothing);
      expect(find.byKey(const Key('syscohada:reclasser')), findsNothing);
    });

    casM14('remise de chèques en banque : une pièce équilibrée en brouillon, 521 au débit, 513 au crédit', (t) async {
      final m = magasinM14();
      await ouvrirM14(t, m, 'm12-plan-comptable');
      await toucherM14(t, find.text('Référentiel SYSCOHADA (à valider)'));
      await toucherM14(t, find.byKey(const Key('syscohada:remise-cheques')));
      await saisir(t, 'montant', '45000');
      await saisir(t, 'reference', 'BRD-0001');
      await toucherM14(t, find.byKey(const Key('syscohada:remise-confirmer')));
      final pose = m.collection('ecritures').actives.where((e) => e['origine'] == cpaOrigineRemiseBanque).toList();
      expect(pose.length, 2);
      expect(pose.every((e) => e['statut'] == 'brouillon' && e['journal'] == 'BQ'), isTrue);
      // Banques locales 521100 : compte validé par le comptable (07/12/2026).
      expect(pose.firstWhere((e) => (e['debit'] as num) > 0)['compte'], cpaCompteBanqueRemiseGraine);
      expect(pose.firstWhere((e) => (e['credit'] as num) > 0)['compte'], '513000');
      expect(cpaEcartsParPiece(pose), isEmpty, reason: 'RG-10');
    });
  });

  group('écriture validée : intangible, au moteur', () {
    test('ni archivage, ni changement de compte ou de montant ; le lettrage reste permis ; un brouillon se corrige', () {
      final m = magasinM14();
      final col = m.collection('ecritures');
      final v = col.inserer({'numero': 'OD-2026-99001', 'date': '2026-10-30', 'journal': 'OD', 'compte': '601100', 'libelle': 'Essai', 'debit': 500, 'credit': 0, 'statut': 'validee'}, prefixe: 'ECR').fiche;
      expect(() => col.archiver(v['id']), throwsA(isA<EcritureRefusee>().having((e) => e.motif, 'motif', contains(cpaCodeEcritureIntangible))));
      expect(() => col.mettreAJour(v['id'], {'compte': '601200'}), throwsA(isA<EcritureRefusee>()));
      expect(() => col.mettreAJour(v['id'], {'debit': 900}), throwsA(isA<EcritureRefusee>()));
      col.mettreAJour(v['id'], {'lettrage': 'AA'});
      expect(col.parId(v['id'])!['lettrage'], 'AA');
      final b = col.inserer({'numero': 'OD-2026-99002', 'date': '2026-10-30', 'journal': 'OD', 'compte': '601100', 'libelle': 'Essai', 'debit': 500, 'credit': 0, 'statut': 'brouillon'}, prefixe: 'ECR').fiche;
      col.mettreAJour(b['id'], {'compte': '601200'});
      col.archiver(b['id']);
      expect(col.parId(b['id'])!['statut'], 'archive');
    });
  });

  group('journaux et export', () {
    casM14('les journaux montrent le code documenté (CAI → CA, VTE → VE) à côté du code technique gardé', (t) async {
      final m = magasinM14();
      await ouvrirM14(t, m, 'm12-journaux');
      expect(find.text('CODE DOCUMENTÉ (À VALIDER)'), findsOneWidget, reason: 'les en-têtes de tableau sont en capitales');
      expect(find.text('CA'), findsWidgets);
      expect(find.text('VE'), findsWidgets);
      expect(find.text('CAI'), findsWidgets, reason: 'le code technique reste');
    });

    casM14('l’export Sage Saari suit le gabarit (en-tête, codes documentés) et s’écrit par « Enregistrer sous »', (t) async {
      final m = magasinM14();
      m.collection('ecritures').inserer({'numero': 'CAI-2026-99001', 'date': '2026-10-30', 'journal': 'CAI', 'compte': '571000', 'libelle': 'Essai', 'debit': 700, 'credit': 0, 'statut': 'brouillon'}, prefixe: 'ECR');
      m.collection('ecritures').inserer({'numero': 'CAI-2026-99001', 'date': '2026-10-30', 'journal': 'CAI', 'compte': '706000', 'libelle': 'Essai', 'debit': 0, 'credit': 700, 'statut': 'brouillon'}, prefixe: 'ECR');
      final avant = ImpressionPoste.enregistrerTexte;
      addTearDown(() => ImpressionPoste.enregistrerTexte = avant);
      String? contenu, nom;
      ImpressionPoste.enregistrerTexte = (c, n) async {
        contenu = c;
        nom = n;
        return 'C:/Téléchargements/$n';
      };
      await ouvrirM14(t, m, 'm12-ecritures');
      await toucherM14(t, find.byKey(const Key('ecr:export-sage')));
      await t.pump(const Duration(milliseconds: 300));
      expect(nom, startsWith('ecritures-sage-saari-'));
      final lignes = contenu!.trim().split('\n');
      expect(lignes.first.split('\t'), ['Code journal', 'Date', 'N° pièce', 'N° compte', 'N° tiers', 'Libellé', 'Débit', 'Crédit']);
      expect(lignes.any((l) => l.startsWith('CA\t301026\t')), isTrue, reason: 'code documenté CA, date JJMMAA');
    });
  });
}
