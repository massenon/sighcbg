import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/tarifs_poste.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/m1/pieces.dart' show reprendreTramesTypesPiece, trameDuType, typesPiece;

import 'aide_polices.dart';
import 'aide_types_piece.dart';
import 'm14_aide.dart';

/// Direction, 23/11/2026 : les types à trame (repos, initial, guérison) au registre unique des types de pièce (prix à valider, aucun prix inventé) ; le réglage du terme maximal d'un certificat de
/// grossesse est BRANCHÉ sur la délivrance de l'attestation de grossesse. Depuis le 25/11/2026, AUCUN type n'est amorcé par le code : les tests fabriquent les leurs (`aide_types_piece.dart`),
/// et la trame se lit de la fiche du type (reprise non destructive pour l'attestation de grossesse d'un poste déjà chargé).
void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  Future<ControleurFormulaire> ouvrirDelivrance(WidgetTester t, Magasin m) async {
    // Le texte d'un certificat se rédige avec le geste `certificat_rediger_texte` (23/11/2026) : le médecin le détient d'origine.
    await ouvrirM14(t, m, 'm1-pieces', role: 'medecin');
    await toucherM14(t, find.text('Délivrer une pièce').last);
    return t.widget<FormulaireSigh>(find.byType(FormulaireSigh).last).controleur;
  }

  String medecin(Magasin m) => '${m.collection('personnel').actives.firstWhere((a) => a['fonction'] == 'medecin')['nomComplet']}';
  String patient(Magasin m) => '${m.collection('patients').actives.first['code']}';

  group('les types viennent de la collection, la trame de la fiche', () {
    test('types de test posés : prestations de grille « jamais tarifées » ; la trame se lit de la fiche ; la reprise donne sa trame à l’attestation de grossesse d’un poste déjà chargé, une fois', () {
      final m = magasinM14();
      final avant = typesPiece(m).length;
      poserTypesPieceDeTest(m);
      expect(typesPiece(m).map((t) => t.libelle), containsAll(['Certificat de repos', 'Certificat initial', 'Certificat de guérison']));
      expect(typesPiece(m).length, greaterThan(avant));
      for (final code in ['CERT-REP', 'CERT-INI', 'CERT-GUE']) {
        final g = TarifsPoste.entreeGrille(m, code, aujourdhui: aujourdhui);
        expect(g, isNotNull, reason: code);
        expect(g!['prixNonAssure'], isNull, reason: 'prix à valider, pas zéro');
        expect(g['prixAValider'], isTrue);
      }
      expect(trameDuType(m, 'TPC01'), isNull, reason: 'avant la reprise : plus aucune trame par identifiant dans le code');
      expect(reprendreTramesTypesPiece(m), 1);
      expect(reprendreTramesTypesPiece(m), 0, reason: 'rejouable : rien n\'est réécrit');
      expect([trameDuType(m, 'TPC17'), trameDuType(m, 'TPC18'), trameDuType(m, 'TPC19'), trameDuType(m, 'TPC01'), trameDuType(m, 'TPC02')], ['repos', 'initial', 'guerison', 'grossesse', null]);
    });
  });

  group('la délivrance d\'un type à trame', () {
    casM14('« Certificat de repos » : la trame est composée des mentions saisies, le prix est « à valider », aucune pièce de caisse', (t) async {
      final m = magasinM14();
      poserTypesPieceDeTest(m);
      final ctl = await ouvrirDelivrance(t, m);
      expect(find.byKey(const Key('kit:champ:trame_duree')), findsNothing, reason: 'sans type, aucune mention de trame');
      ctl.poser('typeId', 'TPC17');
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('kit:champ:trame_duree')), findsOneWidget);
      expect(find.byKey(const Key('kit:champ:trame_dateDebut')), findsOneWidget);
      expect(find.byKey(const Key('kit:champ:trame_termeSemaines')), findsNothing);
      ctl.poser('patientCode', patient(m));
      ctl.poser('medecin', medecin(m));
      ctl.poser('trame_duree', '3');
      ctl.poser('trame_dateDebut', '2026-10-30');
      await toucherM14(t, find.text('Créer').last);
      final p = m.collection('pieces').toutes.last;
      expect(p['typeId'], 'TPC17');
      expect(p['sigle'], 'CRP');
      expect('${p['contenu']}', contains('repos de 3 jour(s) à compter du 30/10/2026'));
      expect('${p['contenu']}', contains(medecin(m)));
      expect(p['trame'], 'repos');
      expect(p['montant'], isNull, reason: 'aucun prix inventé');
      expect(p['prixAValider'], isTrue);
      expect(p['factureId'], isNull, reason: 'prix à valider : rien à encaisser, dit nommément');
    });

    casM14('une mention de la trame laissée vide : refus, rien n\'est écrit', (t) async {
      final m = magasinM14();
      poserTypesPieceDeTest(m);
      final avant = m.collection('pieces').toutes.length;
      final ctl = await ouvrirDelivrance(t, m);
      ctl.poser('typeId', 'TPC19');
      ctl.poser('patientCode', patient(m));
      ctl.poser('medecin', medecin(m));
      await t.pump(const Duration(milliseconds: 300));
      await toucherM14(t, find.text('Créer').last);
      expect(m.collection('pieces').toutes.length, avant);
      expect(find.text('Le formulaire comporte des erreurs.'), findsOneWidget);
    });

    casM14('attestation de grossesse : le TERME est borné par le réglage daté (45 par défaut) ; 46 est refusé et nommé, 40 passe', (t) async {
      final m = magasinM14();
      reprendreTramesTypesPiece(m);
      final avant = m.collection('pieces').toutes.length;
      final ctl = await ouvrirDelivrance(t, m);
      ctl.poser('typeId', 'TPC01');
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('kit:champ:trame_termeSemaines')), findsOneWidget, reason: 'la trame de grossesse demande le terme');
      expect(find.textContaining('De 1 à ${seuilSeme(cfaCleTermeMaxCertificat)} semaines'), findsOneWidget, reason: 'la borne est lue du réglage');
      ctl.poser('patientCode', patient(m));
      ctl.poser('medecin', medecin(m));
      ctl.poser('trame_termeSemaines', '46');
      ctl.poser('trame_datePresumee', '2026-12-01');
      await toucherM14(t, find.text('Créer').last);
      expect(m.collection('pieces').toutes.length, avant, reason: 'terme hors bornes : rien d\'écrit');
      expect(find.textContaining('Le terme doit être compris entre 1 et 45 semaines'), findsWidgets);
      ctl.poser('trame_termeSemaines', '40');
      await toucherM14(t, find.text('Créer').last);
      final p = m.collection('pieces').toutes.last;
      expect('${p['contenu']}', contains('grossesse évolutive de 40 semaines d’aménorrhée'));
      expect('${p['contenu']}', contains('01/12/2026'));
    });
  });
}
