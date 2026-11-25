import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/m1/pieces.dart' show amorcerTypesCertificatsDirection;

import 'aide_polices.dart';
import 'm14_aide.dart';

/// Direction, 24/11/2026 : créer, modifier (version datée, motif) et archiver un TYPE DE PIÈCE CERTIFIANTE avec un texte en vigueur en éditeur riche ; variables du texte (jeu fermé, `VARIABLE_INCONNUE`
/// à l'enregistrement, `VARIABLE_SANS_VALEUR` à la délivrance) ; éditeur riche à la délivrance (modifiable avec le geste, en lecture seule sinon) ; boutons d'accès rapide du héros.
String delta(String texte) => jsonEncode([
      {'insert': '$texte\n'}
    ]);

ControleurFormulaire formulaireOuvert(WidgetTester t) => t.widget<FormulaireSigh>(find.byType(FormulaireSigh).last).controleur;

Magasin magasin() {
  final m = magasinM14();
  amorcerTypesCertificatsDirection(m);
  return m;
}

/// Pose directement un type à texte riche (sans passer par l'écran) pour tester la délivrance.
void poserTypeRiche(Magasin m, String corps, {String id = 'TPCX1', Map<String, Object?> extra = const {}}) {
  m.collection('typesPiece').inserer({'id': id, 'statut': 'actif', 'sigle': 'ATX', 'libelle': 'Attestation de test', 'direction': 'DA', ...extra});
  m.collection(colModelesCertificat).inserer({'statut': 'actif', 'trame': id, 'version': 1, 'dateEffet': '2026-01-01', 'corps': corps, 'motif': 'Texte initial', 'auteur': 'Test', 'creeLe': '2026-01-01T00:00:00Z'});
}

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  group('créer un type de pièce avec son texte en vigueur', () {
    casM14('la Direction crée un type : réglages, première version du texte en éditeur riche, rien du texte sur le type', (t) async {
      final m = magasin();
      await ouvrirM14(t, m, 'cfg-types-piece', role: 'direction');
      await toucherM14(t, find.widgetWithText(BoutonSigh, 'Nouveau type de pièce'));
      // Le texte en vigueur est un éditeur riche, avec le sélecteur de variables.
      expect(find.byKey(const Key('kit:champ:texteVigueur:riche')), findsOneWidget);
      expect(find.byKey(const Key('kit:texte-riche:outil:variable')), findsOneWidget);
      final ctl = formulaireOuvert(t);
      ctl.poser('sigle', 'ATE');
      ctl.poser('libelle', 'Attestation d’essai');
      ctl.poser('direction', 'DA');
      ctl.poser('exigeSignataire', false);
      ctl.poser('delaiValiditeJours', '30');
      ctl.poser('texteVigueur', delta('Je certifie que {{patient_nom_complet}} s’est présenté(e) le {{date_jour}}.'));
      await toucherM14(t, find.widgetWithText(BoutonSigh, 'Créer').last);
      final type = m.collection('typesPiece').actives.firstWhere((x) => x['sigle'] == 'ATE');
      expect(type['exigeSignataire'], false);
      expect(type['delaiValiditeJours'], 30);
      expect(type.containsKey('texteVigueur'), isFalse, reason: 'le texte vit dans les versions datées, jamais sur le type');
      final v = m.collection(colModelesCertificat).actives.where((x) => x['trame'] == type['id']).toList();
      expect(v.length, 1);
      expect(v.first['version'], 1);
      expect(patCorpsEstRiche('${v.first['corps']}'), isTrue);
      expect('${v.first['motif']}', isNotEmpty);
    });

    casM14('une variable hors du jeu est refusée (VARIABLE_INCONNUE) : ni type ni version écrits', (t) async {
      final m = magasin();
      final avant = m.collection('typesPiece').toutes.length;
      await ouvrirM14(t, m, 'cfg-types-piece', role: 'direction');
      await toucherM14(t, find.widgetWithText(BoutonSigh, 'Nouveau type de pièce'));
      final ctl = formulaireOuvert(t);
      ctl.poser('sigle', 'ATF');
      ctl.poser('libelle', 'Attestation fautive');
      ctl.poser('direction', 'DA');
      ctl.poser('texteVigueur', delta('Tension : {{tension}}'));
      await toucherM14(t, find.widgetWithText(BoutonSigh, 'Créer').last);
      expect(find.textContaining('VARIABLE_INCONNUE'), findsWidgets);
      expect(m.collection('typesPiece').toutes.length, avant);
      expect(m.collection(colModelesCertificat).toutes, isEmpty);
    });

    casM14('un délai de validité invalide est refusé, nommé', (t) async {
      final m = magasin();
      final avant = m.collection('typesPiece').toutes.length;
      await ouvrirM14(t, m, 'cfg-types-piece', role: 'direction');
      await toucherM14(t, find.widgetWithText(BoutonSigh, 'Nouveau type de pièce'));
      final ctl = formulaireOuvert(t);
      ctl.poser('sigle', 'ATG');
      ctl.poser('libelle', 'Attestation délai');
      ctl.poser('direction', 'DA');
      ctl.poser('delaiValiditeJours', '0');
      await toucherM14(t, find.widgetWithText(BoutonSigh, 'Créer').last);
      expect(find.textContaining('TYPE_PIECE_DELAI_INVALIDE'), findsWidgets);
      expect(m.collection('typesPiece').toutes.length, avant);
    });
  });

  group('modifier le texte en vigueur : nouvelle version datée, motif, jamais de réécriture', () {
    casM14('le sélecteur insère une variable ; deux versions coexistent ; une variable inconnue est refusée', (t) async {
      final m = magasin();
      poserTypeRiche(m, delta('Texte V1 de {{patient_nom}}.'));
      await ouvrirM14(t, m, 'cfg-types-piece', role: 'direction');
      await toucherM14(t, find.byKey(const Key('cfa:modele:TPCX1')));
      // Insérer une variable par le sélecteur.
      await toucherM14(t, find.byKey(const Key('kit:texte-riche:outil:variable')));
      await toucherM14(t, find.byKey(const Key('kit:texte-riche:variable:clinique_nom')));
      final ctl = formulaireOuvert(t);
      expect(patVariablesDuTexteRiche('${ctl['corps']}'), contains('clinique_nom'));
      expect(patVariablesDuTexteRiche('${ctl['corps']}'), contains('patient_nom'));
      // Une variable inconnue : refus nommé, rien d'écrit.
      ctl.poser('corps', delta('Faux {{inconnue}}'));
      ctl.poser('motif', 'Essai');
      await toucherM14(t, find.byKey(const Key('cfa:texte-vigueur:enregistrer')));
      expect(find.textContaining('VARIABLE_INCONNUE'), findsWidgets);
      expect(m.collection(colModelesCertificat).toutes.length, 1);
      ToastsSigh.viderPourTests();
      ctl.poser('corps', delta('Texte V2 de {{patient_nom_complet}}.'));
      await toucherM14(t, find.byKey(const Key('cfa:texte-vigueur:enregistrer')));
      final l = m.collection(colModelesCertificat).toutes;
      expect(l.length, 2);
      expect(l.map((x) => x['version']), containsAll([1, 2]));
      expect(texteRicheEnTexte(patCorpsModele('TPCX1', l, '2026-10-30')), contains('V2'));
      expect(texteRicheEnTexte(patCorpsModele('TPCX1', l, '2026-10-30')), isNot(contains('V1')));
      final v1 = l.firstWhere((x) => x['version'] == 1);
      expect(() => m.collection(colModelesCertificat).mettreAJour('${v1['id']}', {'corps': 'autre'}), throwsA(isA<EcritureRefusee>()), reason: 'une version ne se réécrit pas');
    });

    casM14('« Texte en vigueur » : absent sans le geste (administrateur), présent pour la Direction, sur les deux écrans', (t) async {
      final m = magasin();
      poserTypeRiche(m, delta('Texte {{patient_nom}}.'));
      await ouvrirM14(t, m, 'cfg-types-piece', role: 'admin');
      expect(find.byKey(const Key('cfa:modele:TPCX1')), findsNothing);
      await ouvrirM14(t, m, 'cfg-certificats', role: 'admin');
      expect(find.byKey(const Key('cfa:texte:TPC17')), findsNothing);
      await ouvrirM14(t, m, 'cfg-certificats', role: 'direction');
      expect(find.byKey(const Key('cfa:texte:TPC17')), findsOneWidget);
    });

    casM14('archiver un type : motif, annulable, rien n’est supprimé (RG-14)', (t) async {
      final m = magasin();
      poserTypeRiche(m, delta('Texte {{patient_nom}}.'));
      await ouvrirM14(t, m, 'cfg-types-piece', role: 'direction');
      final avant = m.collection('typesPiece').toutes.length;
      m.collection('typesPiece').archiver('TPCX1');
      expect(m.collection('typesPiece').parId('TPCX1')!['statut'], 'archive');
      expect(m.collection('typesPiece').toutes.length, avant);
      expect(m.collection(colModelesCertificat).toutes.length, 1, reason: 'les versions du texte restent');
    });
  });

  group('la délivrance : le texte du modèle est proposé, rendu avec les valeurs réelles et figé', () {
    Future<ControleurFormulaire> ouvrirDelivrance(WidgetTester t, Magasin m, String role) async {
      await ouvrirM14(t, m, 'm1-pieces', role: role);
      await toucherM14(t, find.widgetWithText(BoutonSigh, 'Délivrer une pièce').last);
      return formulaireOuvert(t);
    }

    casM14('le médecin (geste de rédaction) voit l’éditeur avec le texte du modèle, le modifie, et la pièce garde le texte rendu', (t) async {
      final m = magasin();
      poserTypeRiche(m, delta('Je certifie que {{patient_nom_complet}} est venu(e) le {{date_jour}} ({{clinique_nom}}). Réf. {{piece_numero}}.'));
      final ctl = await ouvrirDelivrance(t, m, 'medecin');
      ctl.poser('typeId', 'TPCX1');
      await t.pump();
      expect(find.byKey(const Key('kit:champ:texteRiche:riche')), findsOneWidget);
      expect(find.byKey(const Key('kit:texte-riche:outil:variable')), findsOneWidget, reason: 'avec le geste : barre d’outils et sélecteur de variables');
      expect(patVariablesDuTexteRiche('${ctl['texteRiche']}'), containsAll(['patient_nom_complet', 'date_jour']), reason: 'le texte du modèle est proposé');
      final patient = m.collection('patients').actives.first;
      ctl.poser('patientCode', patient['code']);
      ctl.poser('medecin', '${m.collection('personnel').actives.firstWhere((a) => a['fonction'] == 'medecin')['nomComplet']}');
      await toucherM14(t, find.widgetWithText(BoutonSigh, 'Créer').last);
      final p = m.collection('pieces').actives.firstWhere((x) => x['typeId'] == 'TPCX1');
      final texte = '${p['contenu']}';
      expect(texte, contains('${patient['nom']} ${patient['prenom']}'));
      expect(texte, contains('30/10/2026'));
      expect(texte, isNot(contains('{{')), reason: 'aucune variable ne reste dans la pièce délivrée');
      expect(texte, contains('${p['reference']}'));
      expect(patCorpsEstRiche('${p['contenuRiche']}'), isTrue);
      // Le texte est figé : le modèle ou une réécriture ne changent plus la pièce.
      expect(() => m.collection('pieces').mettreAJour('${p['id']}', {'contenuRiche': delta('autre')}), throwsA(isA<EcritureRefusee>().having((e) => '$e', 'message', contains('CERTIFICAT_FIGE'))));
    });

    casM14('VARIABLE_SANS_VALEUR : une donnée qui manque refuse la délivrance, rien n’est écrit', (t) async {
      final m = magasin();
      poserTypeRiche(m, delta('{{patient_nom}} exerce comme {{patient_profession}}.'));
      final ctl = await ouvrirDelivrance(t, m, 'medecin');
      ctl.poser('typeId', 'TPCX1');
      await t.pump();
      final patient = m.collection('patients').actives.first;
      expect('${patient['profession'] ?? ''}', isEmpty, reason: 'le jeu sobre ne porte pas de profession : rien à inventer');
      ctl.poser('patientCode', patient['code']);
      ctl.poser('medecin', '${m.collection('personnel').actives.firstWhere((a) => a['fonction'] == 'medecin')['nomComplet']}');
      final avant = m.collection('pieces').toutes.length;
      await toucherM14(t, find.widgetWithText(BoutonSigh, 'Créer').last);
      expect(find.textContaining('VARIABLE_SANS_VALEUR'), findsWidgets);
      expect(m.collection('pieces').toutes.length, avant);
      expect(m.collection('factures').toutes.where((f) => '${f['libelle']}'.contains('Attestation de test')), isEmpty, reason: 'aucune écriture avant le refus');
    });

    casM14('une donnée saisie à la délivrance (motif, durée) alimente ses variables, et le champ devient obligatoire quand le texte l’emploie', (t) async {
      final m = magasin();
      poserTypeRiche(m, delta('Arrêt de {{duree_arret}} jour(s) pour {{motif}} (examen du {{date_examen}}).'));
      final ctl = await ouvrirDelivrance(t, m, 'medecin');
      ctl.poser('typeId', 'TPCX1');
      await t.pump();
      final patient = m.collection('patients').actives.first;
      ctl.poser('patientCode', patient['code']);
      ctl.poser('medecin', '${m.collection('personnel').actives.firstWhere((a) => a['fonction'] == 'medecin')['nomComplet']}');
      ctl.poser('var_date_examen', '2026-10-29');
      await toucherM14(t, find.widgetWithText(BoutonSigh, 'Créer').last);
      expect(m.collection('pieces').actives.where((x) => x['typeId'] == 'TPCX1'), isEmpty, reason: 'motif et durée sont exigés puisque le texte les emploie');
      ctl.poser('var_motif', 'syndrome grippal');
      ctl.poser('var_duree_arret', '3');
      await toucherM14(t, find.widgetWithText(BoutonSigh, 'Créer').last);
      final p = m.collection('pieces').actives.firstWhere((x) => x['typeId'] == 'TPCX1');
      expect('${p['contenu']}', contains('Arrêt de 3 jour(s) pour syndrome grippal (examen du 29/10/2026).'));
    });

    casM14('sans le geste de rédaction, le texte du modèle est en LECTURE SEULE (ni barre d’outils ni sélecteur) et c’est lui qui est délivré', (t) async {
      final m = magasin();
      poserTypeRiche(m, delta('{{patient_nom}} — attestation du {{date_jour}}.'));
      final ctl = await ouvrirDelivrance(t, m, 'reception');
      ctl.poser('typeId', 'TPCX1');
      await t.pump();
      final champ = find.byKey(const Key('kit:champ:texteRiche'));
      expect(champ, findsOneWidget);
      expect(find.descendant(of: champ, matching: find.byKey(const Key('kit:texte-riche:lecture'))), findsOneWidget);
      expect(find.byKey(const Key('kit:texte-riche:outil:gras')), findsNothing);
      expect(find.byKey(const Key('kit:texte-riche:outil:variable')), findsNothing);
      // Même une valeur posée par une autre voie est ignorée : le modèle s'applique.
      final patient = m.collection('patients').actives.first;
      ctl.poser('patientCode', patient['code']);
      ctl.poser('texteRiche', delta('TEXTE FALSIFIÉ'));
      final medecin = m.collection('personnel').actives.where((a) => a['fonction'] == 'medecin').firstOrNull;
      if (medecin != null) ctl.poser('medecin', '${medecin['nomComplet']}');
      await toucherM14(t, find.widgetWithText(BoutonSigh, 'Créer').last);
      final p = m.collection('pieces').actives.where((x) => x['typeId'] == 'TPCX1').toList();
      expect(p.length, 1);
      expect('${p.first['contenu']}', isNot(contains('FALSIFIÉ')));
      expect('${p.first['contenu']}', contains(patient['nom']));
    });

    casM14('un type sans signataire et avec délai : pas de médecin exigé, « Valable jusqu’au » porté par la pièce', (t) async {
      final m = magasin();
      poserTypeRiche(m, delta('{{patient_nom}} — {{clinique_nom}}.'), extra: {'exigeSignataire': false, 'delaiValiditeJours': 10});
      final ctl = await ouvrirDelivrance(t, m, 'medecin');
      ctl.poser('typeId', 'TPCX1');
      await t.pump();
      ctl.poser('patientCode', m.collection('patients').actives.first['code']);
      ctl.poser('medecin', '');
      await toucherM14(t, find.widgetWithText(BoutonSigh, 'Créer').last);
      final p = m.collection('pieces').actives.firstWhere((x) => x['typeId'] == 'TPCX1');
      expect(p['exigeSignataire'], false);
      expect(p['valableJusquau'], '2026-11-08');
    });
  });

  group('les boutons d’accès rapide du héros', () {
    casM14('« Certificats et attestations » : Types de pièces certifiantes, Tarifs des certificats, Nouvelle pièce', (t) async {
      final m = magasin();
      await ouvrirM14(t, m, 'm1-pieces', role: 'admin');
      expect(find.byKey(const Key('heros:m1-pieces:cfg-types-piece')), findsOneWidget);
      expect(find.byKey(const Key('heros:m1-pieces:cfg-certificats')), findsOneWidget);
      expect(find.byKey(const Key('heros:m1-pieces:nouveau')), findsOneWidget);
      expect(find.text('Types de pièces certifiantes'), findsWidgets);
      await toucherM14(t, find.byKey(const Key('heros:m1-pieces:nouveau')));
      expect(find.text('Délivrer un certificat ou une attestation'), findsOneWidget, reason: 'le bouton ouvre le formulaire de délivrance');
    });

    casM14('un bouton dont l’écran est fermé au rôle est ABSENT (jamais grisé)', (t) async {
      final m = magasin();
      await ouvrirM14(t, m, 'm1-pieces', role: 'reception');
      final peut = donneesNav.matrice.peutVoir('reception', 'cfg-types-piece');
      expect(find.byKey(const Key('heros:m1-pieces:cfg-types-piece')), peut ? findsOneWidget : findsNothing);
      if (!peut) expect(find.text('Types de pièces certifiantes'), findsNothing);
    });

    casM14('un écran qui gère l’import propose « Importer » parmi ses trois boutons : il ouvre l’écran d’import du jeu', (t) async {
      // Depuis le 24/11/2026, les écrans de la table DÉCLARENT leur propre « Importer » (Tarifs et prix, Grand Stock…) : le héros ne le double plus (cas suivant). Le bouton du héros
      // s'éprouve donc sur la grille salariale (module RH, lot 4), qui n'en déclare pas, au premier rôle d'origine du geste qui l'importe et qui voit l'écran.
      final m = magasin();
      // Validation de la Direction du 25/11/2026 : l'import de la grille relève du geste « Importer la grille salariale » (la RH et l'administrateur d'origine) ; le rôle éprouvé est le premier
      // d'origine de ce geste qui voit l'écran de la grille et que le banc M14 ouvre (l'administrateur : ce banc n'ouvre pas la grille au rôle RH ; que la RH importe la grille est
      // éprouvé par `droits_rh_par_role_test.dart` sur la matrice en force).
      final role = gesteReserve(gesteRhImporterGrille)!.rolesDefaut.firstWhere((r) => donneesNav.matrice.peutVoir(r, 'm10-grille-salariale') && donneesNav.matrice.peutVoir(r, 'imp-personnel'));
      await ouvrirM14(t, m, 'm10-grille-salariale', role: role);
      expect(find.byKey(const Key('importer-grille-salariale')), findsNothing, reason: 'l’écran ne déclare pas d’import : seul le héros le propose');
      final bouton = find.byKey(const Key('heros:m10-grille-salariale:importer'));
      expect(bouton, findsOneWidget);
      await toucherM14(t, bouton);
      expect(find.byKey(const Key('heros:m10-grille-salariale:importer')), findsNothing, reason: 'l’écran d’import est ouvert');
    });

    casM14('« Tarifs et prix » déclare son « Importer » : le héros ne le double pas', (t) async {
      final m = magasin();
      await ouvrirM14(t, m, 'cfg-tarifs', role: 'admin');
      expect(find.byKey(const Key('importer-tarifs')), findsOneWidget);
      expect(find.byKey(const Key('heros:cfg-tarifs:importer')), findsNothing);
    });

    casM14('« Importer » absent sans le droit d’importer le jeu (jamais grisé) ; non doublé quand l’écran le déclare déjà', (t) async {
      final m = magasin();
      // La Direction ne peut pas importer le plan comptable : ni bouton du héros ni bouton déclaré.
      await ouvrirM14(t, m, 'm12-plan-comptable', role: 'direction');
      expect(find.byKey(const Key('heros:m12-plan-comptable:importer')), findsNothing);
      expect(find.byKey(const Key('importer-plan-comptable')), findsNothing);
      // L'administrateur le peut : l'écran déclare déjà « Importer », le héros ne le double pas.
      await ouvrirM14(t, m, 'm12-plan-comptable', role: 'admin');
      expect(find.byKey(const Key('importer-plan-comptable')), findsOneWidget);
      expect(find.byKey(const Key('heros:m12-plan-comptable:importer')), findsNothing);
    });
  });
}
