import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';
import 'm14_aide.dart';

/// Décisions de la Direction du 25/11/2026 (suite) sur les TYPES DE PIÈCES CERTIFIANTES : le jeu livré est VIDÉ (aucun type sur un poste neuf, aucune liste en dur) ; l'écran « Tarifs des
/// certificats & attestations » (ruban Accueil) liste les types COURANTS de la collection et suit chaque ajout, archivage, restauration sans être rouvert ; « Modifier » ouvre et enregistre le
/// TEXTE de tout type ; le formulaire du type explique les VARIABLES (lues du moteur) avec « Insérer » ; une variable inconnue est refusée avec la plus proche.
String delta(String texte) => jsonEncode([
      {'insert': '$texte\n'}
    ]);

ControleurFormulaire formulaireOuvert(WidgetTester t) => t.widget<FormulaireSigh>(find.byType(FormulaireSigh).last).controleur;
String titreModale(WidgetTester t) => t.widget<Text>(find.byKey(const Key('kit:modale-titre')).last).data ?? '';

/// Un magasin de test SANS AUCUN type de pièce (comme un poste neuf) : la collection vidée, les versions de texte aussi.
Magasin magasinSansType() {
  final m = magasinM14();
  m.collection('typesPiece').remplacerContenu(const []);
  m.collection(colModelesCertificat).remplacerContenu(const []);
  return m;
}

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  group('écran « Tarifs des certificats & attestations » (ruban Accueil) : les types COURANTS, écoutés', () {
    casM14('0 type : état vide dans sa carte, sans erreur ; un type ajouté apparaît, archivé disparaît, restauré revient, SANS rouvrir l’écran', (t) async {
      final m = magasinSansType();
      await ouvrirM14(t, m, 'cfg-certificats', role: 'direction');
      final carte = find.byKey(const Key('cfa:types-courants'));
      expect(carte, findsOneWidget);
      expect(find.descendant(of: carte, matching: find.byType(VideSigh)), findsOneWidget);
      expect(find.text('Aucun type de pièce certifiante.'), findsOneWidget);
      expect(t.takeException(), isNull);
      // Un type ajouté (comme l'écran « Types de pièces certifiantes » l'écrit) : la carte du type apparaît.
      m.collection('typesPiece').inserer({'id': 'TPC-T1', 'statut': 'actif', 'sigle': 'TST', 'libelle': 'Attestation de test', 'direction': 'DA'});
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('cfa:type:TPC-T1')), findsOneWidget);
      expect(find.descendant(of: carte, matching: find.byType(VideSigh)), findsNothing);
      // Modifié : le libellé suit.
      m.collection('typesPiece').mettreAJour('TPC-T1', {'libelle': 'Attestation de test modifiée'});
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('Attestation de test modifiée'), findsWidgets);
      // Archivé : disparaît ; restauré : revient.
      final restaurer = m.collection('typesPiece').archiver('TPC-T1');
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('cfa:type:TPC-T1')), findsNothing);
      expect(find.text('Aucun type de pièce certifiante.'), findsOneWidget);
      restaurer();
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('cfa:type:TPC-T1')), findsOneWidget);
    });

    casM14('« Certificats & attestations » (registre) sans type : il le dit, « Délivrer une pièce » est absent (jamais grisé)', (t) async {
      final m = magasinSansType();
      await ouvrirM14(t, m, 'm1-pieces', role: 'direction');
      expect(find.byKey(const Key('pieces:aucun-type')), findsOneWidget);
      expect(find.widgetWithText(BoutonSigh, 'Délivrer une pièce'), findsNothing);
      expect(find.byKey(const Key('heros:m1-pieces:nouveau')), findsNothing);
      expect(t.takeException(), isNull);
    });

    casM14('la délivrance part du type CHOISI : la carte ouvre le registre et son formulaire, le type déjà sélectionné', (t) async {
      final m = magasinSansType();
      m.collection('typesPiece').inserer({'id': 'TPC-T2', 'statut': 'actif', 'sigle': 'TSU', 'libelle': 'Certificat choisi', 'direction': 'DA'});
      final role = ['direction', 'admin', 'medecin'].firstWhere((r) => donneesNav.matrice.peutEditer(r, 'cfg-certificats') && donneesNav.matrice.peutEditer(r, 'm1-pieces'));
      await ouvrirM14(t, m, 'cfg-certificats', role: role);
      await toucherM14(t, find.byKey(const Key('cfa:type:TPC-T2')));
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('Délivrer un certificat ou une attestation'), findsOneWidget);
      expect(formulaireOuvert(t)['typeId'], 'TPC-T2');
    });
  });

  group('« Types de pièces certifiantes » : Importer, Modifier (texte) sur TOUS les types, variables expliquées', () {
    casM14('« Importer » : le classeur des types (jeu types-piece) est proposé à qui écrit l’écran', (t) async {
      await ouvrirM14(t, magasinSansType(), 'cfg-types-piece', role: 'direction');
      expect(find.byKey(const Key('importer-types-piece')), findsOneWidget);
    });

    // TOUS les cas de texte : riche, ancien texte simple, sans texte, trame à graine, trame avec version riche ; chacun s'ouvre prérempli et s'enregistre en version datée.
    final cas = <(String, Map<String, Object?>, String? corps, String attendu)>[
      ('texte riche', {'sigle': 'TRI', 'libelle': 'Type à texte riche', 'direction': 'DA'}, delta('Riche de {{patient_nom}}.'), 'Riche de {{patient_nom}}.'),
      ('ancien texte simple', {'sigle': 'TSI', 'libelle': 'Type à texte simple', 'direction': 'DA'}, 'Ancien texte simple.', 'Ancien texte simple.'),
      ('sans texte', {'sigle': 'TSA', 'libelle': 'Type sans texte', 'direction': 'DA'}, null, ''),
      ('trame (graine du gabarit)', {'sigle': 'TTG', 'libelle': 'Type à trame', 'direction': 'DG/DE', 'trame': 'repos'}, null, 'repos de {duree} jour(s)'),
      ('trame avec version riche', {'sigle': 'TTV', 'libelle': 'Type à trame versionnée', 'direction': 'DG/DE', 'trame': 'guerison'},
          delta('Guéri(e) : {patient}, {affection}, depuis le {dateGuerison}, signé {praticien}.'), 'Guéri(e) : {patient}'),
    ];
    for (final (nom, fiche, corps, attendu) in cas) {
      casM14('« Modifier » — $nom : l’éditeur riche s’ouvre prérempli (avec « Variables à utiliser »), le texte changé pose une version datée (motif exigé)', (t) async {
        final m = magasinSansType();
        m.collection('typesPiece').inserer({'id': 'TPC-M', 'statut': 'actif', ...fiche});
        final cle = patCleModele('TPC-M', patTrameDuType('TPC-M', fiche));
        if (corps != null) {
          m.collection(colModelesCertificat).inserer({'statut': 'actif', 'trame': cle, 'version': 1, 'dateEffet': '2026-01-01', 'corps': corps, 'motif': 'Texte initial', 'auteur': 'Test', 'creeLe': '2026-01-01T00:00:00Z'});
        }
        final avant = m.collection(colModelesCertificat).actives.where((v) => v['trame'] == cle).length;
        await ouvrirM14(t, m, 'cfg-types-piece', role: 'direction');
        await toucherM14(t, find.byKey(const Key('cfa:modifier:TPC-M')));
        expect(find.byKey(const Key('kit:champ:texteVigueur:riche')), findsOneWidget, reason: nom);
        expect(find.byKey(const Key('kit:texte-riche:variables')), findsOneWidget, reason: 'même explication des variables à la modification');
        final ctl = formulaireOuvert(t);
        if (attendu.isEmpty) {
          expect(texteRicheVide('${ctl['texteVigueur']}') || '${ctl['texteVigueur']}'.isEmpty, isTrue);
        } else {
          expect(texteRicheEnTexte('${ctl['texteVigueur']}'), contains(attendu));
        }
        // Changer le texte : le motif devient obligatoire, puis la version est posée sous la clé du type (ou de sa trame).
        final nouveau = fiche['trame'] == null
            ? delta('Nouveau texte de {{patient_nom_complet}}.')
            : delta('${cfaTypeCertificat(fiche['trame'])!.trame} Fait à {{clinique_ville}}.');
        ctl.poser('texteVigueur', nouveau);
        await toucherM14(t, find.widgetWithText(BoutonSigh, 'Enregistrer').last);
        expect(ctl.erreurs.containsKey('motifTexte'), isTrue, reason: '$nom : motif exigé');
        ctl.poser('motifTexte', 'Mise à jour ($nom)');
        await toucherM14(t, find.widgetWithText(BoutonSigh, 'Enregistrer').last);
        final versions = m.collection(colModelesCertificat).actives.where((v) => v['trame'] == cle).toList();
        expect(versions.length, avant + 1, reason: '$nom : ${find.textContaining('refusé').evaluate().length} refus affiché(s)');
        expect(patCorpsModele(cle, versions, '2026-10-30'), nouveau.trim());
        expect(versions.map((v) => v['dateEffet']), contains('2026-10-30'));
      });

      casM14('« Modifier le prix / Tarifer » — $nom : la modale de PRIX s’ouvre (jamais « Nouvelle prestation »)', (t) async {
        final m = magasinSansType();
        m.collection('typesPiece').inserer({'id': 'TPC-P', 'statut': 'actif', ...fiche});
        await ouvrirM14(t, m, 'cfg-types-piece', role: 'direction');
        await toucherM14(t, find.byKey(const Key('cfa:prix-type:TPC-P')));
        expect(titreModale(t), isNot('Nouvelle prestation'));
        expect(['Fixer le prix', 'Proposer un changement de prix'], contains(titreModale(t)));
      });
    }

    casM14('« Nouveau type de pièce » : « Variables à utiliser » (replié) liste CHAQUE variable du moteur, ce qu’elle insère, un exemple ; « Insérer » la place au curseur', (t) async {
      final m = magasinSansType();
      await ouvrirM14(t, m, 'cfg-types-piece', role: 'direction');
      await toucherM14(t, find.widgetWithText(BoutonSigh, 'Nouveau type de pièce'));
      expect(find.byKey(const Key('kit:texte-riche:variables')), findsOneWidget);
      expect(find.byKey(const Key('kit:texte-riche:inserer:patient_nom')), findsNothing, reason: 'replié par défaut');
      expect(find.text('Variables à utiliser (${patVariablesCertificat.length})'), findsOneWidget, reason: 'le compte vient du moteur');
      await toucherM14(t, find.byKey(const Key('kit:texte-riche:variables:basculer')));
      for (final v in patVariablesCertificat) {
        final ligne = find.byKey(Key('kit:texte-riche:variables:${v.cle}'));
        expect(ligne, findsOneWidget, reason: v.cle);
        expect(find.descendant(of: ligne, matching: find.text(v.jeton)), findsOneWidget, reason: '${v.cle} : le nom exact à écrire');
        expect(find.descendant(of: ligne, matching: find.text(v.insere)), findsOneWidget, reason: '${v.cle} : ce qu’elle insère');
        expect(find.descendant(of: ligne, matching: find.text('Exemple de rendu : ${v.exemple}')), findsOneWidget, reason: v.cle);
        expect(find.byKey(Key('kit:texte-riche:inserer:${v.cle}')), findsOneWidget);
      }
      await toucherM14(t, find.byKey(const Key('kit:texte-riche:inserer:clinique_nom')));
      await toucherM14(t, find.byKey(const Key('kit:texte-riche:inserer:patient_nom_complet')));
      final ctl = formulaireOuvert(t);
      expect(patVariablesDuTexteRiche('${ctl['texteVigueur']}'), ['clinique_nom', 'patient_nom_complet'], reason: 'insérées dans l’ordre, à la position du curseur');
    });

    casM14('une variable INCONNUE : refus nommé qui dit laquelle et propose la plus proche ; rien n’est écrit', (t) async {
      final m = magasinSansType();
      await ouvrirM14(t, m, 'cfg-types-piece', role: 'direction');
      await toucherM14(t, find.widgetWithText(BoutonSigh, 'Nouveau type de pièce'));
      final ctl = formulaireOuvert(t);
      ctl.poser('sigle', 'TVI');
      ctl.poser('libelle', 'Type à variable inconnue');
      ctl.poser('direction', 'DA');
      ctl.poser('texteVigueur', delta('Je soussigné {{medecin_signatair}}.'));
      await toucherM14(t, find.widgetWithText(BoutonSigh, 'Créer').last);
      expect(find.textContaining('VARIABLE_INCONNUE'), findsWidgets);
      expect(find.textContaining('{{medecin_signatair}} (la plus proche : {{medecin_signataire}}'), findsWidgets);
      expect(m.collection('typesPiece').toutes, isEmpty);
      expect(m.collection(colModelesCertificat).toutes, isEmpty);
    });
  });
}
