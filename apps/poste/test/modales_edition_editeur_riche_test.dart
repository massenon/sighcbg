import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/m1/pieces.dart' show amorcerTypesCertificatsDirection;

import 'aide_polices.dart';
import 'm14_aide.dart';

/// Constats de la Direction du 25/11/2026 (essai manuel) : (A) « Tarifs de consultation » et (B) « Types de pièces certifiantes » : « Modifier » le prix ouvrait la modale « Nouvelle prestation » ;
/// (C) la modale de MODIFICATION d'un type de pièce n'affichait plus l'éditeur de texte riche. Causes et correctifs : `docs/modifications/modales-edition-editeur-riche-25-11.md`.
String delta(String texte) => jsonEncode([
      {'insert': '$texte\n'}
    ]);

String titreModale(WidgetTester t) => t.widget<Text>(find.byKey(const Key('kit:modale-titre')).last).data ?? '';

ControleurFormulaire formulaireOuvert(WidgetTester t) => t.widget<FormulaireSigh>(find.byType(FormulaireSigh).last).controleur;

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  group('(B) Types de pièces certifiantes : « Modifier le prix » ouvre la modale de PRIX', () {
    casM14('un type rattaché par un code de GRILLE (MT-FAP / CONS-GEN) ouvre « Proposer un changement de prix », jamais « Nouvelle prestation »', (t) async {
      final m = magasinM14();
      amorcerTypesCertificatsDirection(m);
      // Le jeu livré rattache « FAP » à la ligne de grille `MT-FAP` (prestation `MT04`) : le code du type n'est PAS le code de la prestation. Même cas ici avec une ligne de grille du jeu de test.
      m.collection('typesPiece').inserer({'id': 'TPCZ', 'statut': 'actif', 'sigle': 'AAZ', 'libelle': 'Aa attestation de grille', 'direction': 'DA', 'tarifCode': 'CONS-GEN'});
      await ouvrirM14(t, m, 'cfg-types-piece', role: 'direction');
      await toucherM14(t, find.byKey(const Key('cfa:prix-type:TPCZ')));
      expect(titreModale(t), isNot('Nouvelle prestation'));
      expect(titreModale(t), 'Proposer un changement de prix');
      // La modale porte la prestation résolue et son prix en vigueur (champ prérempli).
      expect(find.textContaining('MG01'), findsWidgets);
      expect('${formulaireOuvert(t)['prixNonAssure']}', isNotEmpty);
    });

    casM14('un type sans prestation (« Tarifer ») ouvre « Fixer le prix » au nom du type, prérempli', (t) async {
      final m = magasinM14();
      amorcerTypesCertificatsDirection(m);
      m.collection('typesPiece').inserer({'id': 'TPCY', 'statut': 'actif', 'sigle': 'AAY', 'libelle': 'Aa attestation sans prix', 'direction': 'DA'});
      await ouvrirM14(t, m, 'cfg-types-piece', role: 'direction');
      await toucherM14(t, find.byKey(const Key('cfa:prix-type:TPCY')));
      expect(titreModale(t), 'Fixer le prix');
      final ctl = formulaireOuvert(t);
      expect('${ctl['code']}', 'CERT-AAY');
      expect('${ctl['famille']}', 'CERTIFICAT');
    });
  });

  group('(A) Tarifs de consultation : « Proposer / Modifier le prix » ouvre la modale de PRIX', () {
    casM14('un type tarifé ouvre « Proposer un changement de prix » sur sa prestation', (t) async {
      final m = magasinM14();
      await ouvrirM14(t, m, 'm2-tarifs-consultation', role: 'direction');
      await toucherM14(t, find.byKey(const Key('tarifs-consultation:prix:MG01')));
      expect(titreModale(t), 'Proposer un changement de prix');
    });

    casM14('une spécialité sans prestation ouvre « Fixer le prix » (code CONS-<SPÉCIALITÉ>, famille, libellé), jamais « Nouvelle prestation »', (t) async {
      final m = magasinM14();
      m.collection('specialites').inserer({'id': 'SPX', 'code': 'medecine-travail', 'libelle': 'Médecine du travail', 'statut': 'actif'});
      await ouvrirM14(t, m, 'm2-tarifs-consultation', role: 'direction');
      await toucherM14(t, find.byKey(const Key('tarifs-consultation:prix:spec:medecine-travail')));
      expect(titreModale(t), isNot('Nouvelle prestation'));
      expect(titreModale(t), 'Fixer le prix');
      final ctl = formulaireOuvert(t);
      expect('${ctl['code']}', 'CONS-MEDECINE-TRAVAIL');
      expect('${ctl['famille']}', 'CONSULTATION');
      expect('${ctl['libelle']}', contains('Médecine du travail'));
    });
  });

  group('(C) Types de pièces certifiantes : l’éditeur riche dans la modale de MODIFICATION', () {
    casM14('« Modifier » : titre d’édition, champs préremplis, éditeur riche prérempli du texte en vigueur ; le changer pose une version datée (motif exigé)', (t) async {
      final m = magasinM14();
      amorcerTypesCertificatsDirection(m);
      m.collection('typesPiece').inserer({'id': 'TPCX1', 'statut': 'actif', 'sigle': 'ATX', 'libelle': 'Attestation de test', 'direction': 'DA'});
      m.collection(colModelesCertificat).inserer({'statut': 'actif', 'trame': 'TPCX1', 'version': 1, 'dateEffet': '2026-01-01', 'corps': delta('Texte V1 de {{patient_nom}}.'), 'motif': 'Texte initial', 'auteur': 'Test', 'creeLe': '2026-01-01T00:00:00Z'});
      await ouvrirM14(t, m, 'cfg-types-piece', role: 'direction');
      await toucherM14(t, find.byKey(const Key('cfa:modifier:TPCX1')));
      expect(titreModale(t), isNot('Type de pièce certifiante'), reason: 'le titre de la création');
      expect(find.byKey(const Key('kit:champ:texteVigueur:riche')), findsOneWidget);
      expect(find.byKey(const Key('kit:texte-riche:outil:variable')), findsOneWidget);
      final ctl = formulaireOuvert(t);
      expect(ctl['sigle'], 'ATX');
      expect(texteRicheEnTexte('${ctl['texteVigueur']}'), contains('Texte V1'));
      // Sans changer le texte : aucune version de plus.
      await toucherM14(t, find.widgetWithText(BoutonSigh, 'Enregistrer').last);
      expect(m.collection(colModelesCertificat).actives.where((v) => v['trame'] == 'TPCX1').length, 1);
      ToastsSigh.viderPourTests();
      // Changer le texte sans motif : refus du formulaire ; avec motif : version 2.
      await toucherM14(t, find.byKey(const Key('cfa:modifier:TPCX1')));
      final ctl2 = formulaireOuvert(t);
      ctl2.poser('texteVigueur', delta('Texte V2 de {{patient_nom_complet}}.'));
      await toucherM14(t, find.widgetWithText(BoutonSigh, 'Enregistrer').last);
      expect(ctl2.erreurs.containsKey('motifTexte'), isTrue);
      ctl2.poser('motifTexte', 'Mise à jour');
      await toucherM14(t, find.widgetWithText(BoutonSigh, 'Enregistrer').last);
      final versions = m.collection(colModelesCertificat).actives.where((v) => v['trame'] == 'TPCX1').toList();
      expect(versions.length, 2);
      expect(texteRicheEnTexte('${versions.firstWhere((v) => v['version'] == 2)['corps']}'), contains('V2'));
      expect(m.collection('typesPiece').parId('TPCX1')!.containsKey('texteVigueur'), isFalse);
      expect(m.collection('typesPiece').parId('TPCX1')!.containsKey('motifTexte'), isFalse);
    });

    casM14('une ancienne version en TEXTE SIMPLE s’ouvre dans l’éditeur riche sans perte', (t) async {
      final m = magasinM14();
      amorcerTypesCertificatsDirection(m);
      m.collection('typesPiece').inserer({'id': 'TPCX2', 'statut': 'actif', 'sigle': 'ATY', 'libelle': 'Attestation ancienne', 'direction': 'DA'});
      m.collection(colModelesCertificat).inserer({'statut': 'actif', 'trame': 'TPCX2', 'version': 1, 'dateEffet': '2026-01-01', 'corps': 'Ancien texte simple.', 'motif': 'Texte initial', 'auteur': 'Test', 'creeLe': '2026-01-01T00:00:00Z'});
      await ouvrirM14(t, m, 'cfg-types-piece', role: 'direction');
      await toucherM14(t, find.byKey(const Key('cfa:modifier:TPCX2')));
      expect(find.byKey(const Key('kit:champ:texteVigueur:riche')), findsOneWidget);
      expect(texteRicheEnTexte('${formulaireOuvert(t)['texteVigueur']}'), contains('Ancien texte simple.'));
    });
  });

  group('kit : un champ riche rétro-compatible (stockageTexte)', () {
    test('un ancien texte brut s’ouvre converti ; l’enregistrement garde le texte brut sous le nom du champ et le Delta à côté', () {
      const def = ChampDef(nom: 'observation', libelle: 'Observation', type: TypeChamp.texteRiche, stockageTexte: true);
      final ctl = ControleurFormulaire([def], {'observation': 'Ligne 1\nLigne 2'});
      expect(texteRicheEnTexte('${ctl['observation']}'), 'Ligne 1\nLigne 2');
      final s = ctl.valider()!;
      expect(s['observation'], 'Ligne 1\nLigne 2');
      expect(texteRicheRefus('${s['observationRiche']}'), isNull);
      // Une fiche qui porte déjà son Delta le rouvre tel quel (mise en forme gardée).
      final riche = jsonEncode([
        {'insert': 'Gras', 'attributes': {'bold': true}},
        {'insert': '\n'}
      ]);
      final ctl2 = ControleurFormulaire([def], {'observation': 'Gras', 'observationRiche': riche});
      expect(ctl2['observation'], riche);
      // Vide : les deux champs vides.
      final ctl3 = ControleurFormulaire([def]);
      final s3 = ctl3.valider()!;
      expect(s3['observation'], '');
      expect(s3['observationRiche'], '');
    });
  });
}
