import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/mecef_poste.dart';
import 'package:sigh_poste/donnees/normalisation_mecef.dart';
import 'package:sigh_poste/impression/apercu.dart';
import 'package:sigh_poste/impression/piece.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/modules/mecef/commun.dart' show pieceFactureNormalisee, paramFiscal;

import 'aide_polices.dart';

/// MECeF en SIMULATION : les six écrans lisent la même collection que la caisse (aucune seconde vérité) ; les réponses du dispositif sont celles de la maquette
/// (tirage graine, rejouées sur vecteurs). Le boîtier physique n'est pas simulé.
final donnees = DonneesNavigation.depuisDossier();
final aujourdhui = DateTime(2026, 10, 30);
num n(Object? v) => v is num ? v : (num.tryParse('${v ?? ''}') ?? 0);

Magasin magasin() => Magasin.depuisDossier(Magasin.collectionsDuJeu);

List<Fiche> norm(Magasin m, String statut) => m
    .collection('factures')
    .actives
    .where((f) => f['proforma'] != true && f['statutMecef'] == statut)
    .toList();

Future<void> ouvrir(WidgetTester t, Magasin m, String ecran,
    {String role = 'admin'}) async {
  t.view.physicalSize = const Size(1600, 1100);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(
      key: UniqueKey(),
      donnees: donnees,
      config: ConfigPoste(mode: ModePoste.fileul, role: role),
      ecranInitial: ecran,
      magasin: m,
      horloge: () => aujourdhui));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> toucher(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  await t.pump(const Duration(milliseconds: 300));
}

void cas(String nom, Future<void> Function(WidgetTester) corps) =>
    testWidgets(nom, (t) async {
      await corps(t);
      await t.pump(const Duration(seconds: 10));
    });

void main() {
  setUpAll(chargerPolices);
  setUp(
      () => ImpressionPoste.enregistrer = (pdf, nom) async => '/faux/$nom.pdf');
  tearDown(ToastsSigh.viderPourTests);

  cas('tableau de bord : les compteurs et les alertes sont recomptés sur la caisse', (t) async {
    final m = magasin();
    await ouvrir(t, m, 'mecef-dashboard');
    final rej = norm(m, 'rejete').length, att = norm(m, 'en_attente').length;
    expect(rej, greaterThan(0));
    expect(find.textContaining('$rej facture(s) rejetée(s) par le dispositif fiscal'), findsOneWidget);
    expect(find.textContaining('$att facture(s) en attente de transmission'), findsOneWidget);
    expect(find.text('Taux de validation'), findsOneWidget);
  });

  cas('factures normalisées : une pièce NORMALISÉE imprime le bloc fiscal et le net à payer', (t) async {
    final m = magasin();
    // La pièce normalisée la plus récente passe en tête du registre (tri par date décroissante).
    final fac = norm(m, 'valide').firstWhere((f) => '${f['numeroMecef'] ?? ''}'.isNotEmpty);
    m.collection('factures').mettreAJour(fac['id'], {'date': '2099-01-01'});
    await ouvrir(t, m, 'mecef-factures');
    final tous = m.collection('factures').actives.where((f) => f['proforma'] != true).length;
    expect(find.text('Factures normalisées'), findsWidgets);
    expect(find.text('Normalisées'), findsWidgets);
    expect(find.text(nombre(tous)), findsWidgets);
    await toucher(t, find.byTooltip('Imprimer la facture normalisée').first);
    expect(find.text('Facture de vente — normalisée'), findsWidgets);
    expect(find.textContaining('Code MECeF :'), findsWidgets);
    expect(find.textContaining('NET À PAYER'), findsWidgets);
    expect(find.textContaining('DEMO : pièce non normalisée'), findsNothing);
  });

  cas('facture non normalisée : le bandeau DEMO, jamais un faux code (E2299)', (t) async {
    final m = magasin();
    final fac = norm(m, 'en_attente').first;
    m.collection('factures').mettreAJour(fac['id'], {'date': '2099-01-01'});
    await ouvrir(t, m, 'mecef-factures');
    await toucher(t, find.byTooltip('Imprimer la facture normalisée').first);
    // Non normalisée : une PRO-FORMA, titre compris (règle du 10/12/2026).
    expect(find.text('Facture pro-forma'), findsWidgets);
    expect(find.text('Facture de vente — normalisée'), findsNothing);
    expect(find.textContaining('n’est pas une facture normalisée'), findsNothing, reason: 'paragraphe retiré de l’impression (11/12/2026)');
    expect(find.textContaining('DEMO : pièce non normalisée'), findsWidgets);
    expect(find.textContaining('Code MECeF :'), findsNothing);
    expect(find.textContaining('NIM-TC'), findsNothing);
  });

  // Porté puis corrigé (E3772, Direction de Baguidi, 16/11/2026) : la pièce imprimait le nom de l'acheteur ; la facture d'un patient n'a plus d'acheteur ni d'AIB.
  test('la pièce imprimée : bloc fiscal seulement si normalisée, simulation dite ; facture patient SANS acheteur ni AIB (E3772)', () {
    final m = magasin();
    final p = paramFiscal(m);
    final base = norm(m, 'valide').firstWhere((f) => '${f['numeroMecef'] ?? ''}'.isNotEmpty);
    PieceA4 piece(Fiche f) => pieceFactureNormalisee(f, p,
        utilisateur: 'T', edite: aujourdhui, reference: 'R');
    List<String> textes(PieceA4 pc) => [
          for (final b in pc.blocs)
            if (b is BlocTexte) b.texte else if (b is BlocCadreFiscal) ...[b.titre, ...b.lignes.map((l) => l.startsWith('Code MECeF') ? 'Code MECeF / DGI' : l)]
        ];
    final ok = piece({...base, 'acheteurNom': 'Clinique X', 'mecefSimule': true});
    expect(textes(ok), contains('Code MECeF / DGI'));
    expect(ok.blocs.whereType<BlocCadreFiscal>().any((b) => b.echantillon), isTrue);
    expect(ok.cartouche.any((c) => c.$1 == 'Nom de l’acheteur'), isFalse, reason: 'facture patient : aucun acheteur imprimé, même porté par une pièce ancienne');
    expect(textes(ok), contains(mecefMentionFacturePatient));
    final taxes = [for (final b in ok.blocs) if (b is BlocTableau) for (final r in b.tableau.lignes) '${r['k'] ?? ''}'];
    expect(taxes.any((k) => k.contains('AIB')), isFalse, reason: 'aucune ligne d’AIB sur la facture d’un patient');
    expect(textes(ok).any((x) => x == montantEnLettres(n(base['montantTTC'])).toUpperCase()), isTrue, reason: 'net à payer = TTC');
    for (final statut in ['en_attente', 'a_verifier', 'rejete', 'expiree']) {
      final nok = piece({...base, 'statutMecef': statut});
      expect(textes(nok), isNot(contains('Code MECeF / DGI')), reason: statut);
      expect(textes(nok), contains('DEMO : pièce non normalisée'), reason: statut);
    }
    // Un état « normalisée » sans numéro n'imprime pas de bloc fiscal.
    final sansNumero = piece({...base}..remove('numeroMecef'));
    expect(textes(sansNumero), isNot(contains('Code MECeF / DGI')));
  });

  cas('synchroniser : sans adaptateur configuré (lot L3), refus nommé, AUCUN tirage ni numéro fabriqué, les ventes restent en attente',
      (t) async {
    final m = magasin();
    final att = norm(m, 'en_attente');
    final numeros0 = numerosPris(m).length;
    await ouvrir(t, m, 'mecef-transmission');
    await toucher(t, find.text('Relancer tout'));
    expect(find.textContaining('MECEF_NON_CONFIGURE'), findsWidgets);
    expect(find.widgetWithText(BoutonSigh, 'Transmettre'), findsNothing, reason: 'aucune confirmation n\'est proposée');
    expect(norm(m, 'en_attente').length, att.length);
    expect(numerosPris(m).length, numeros0);
  });

  cas('rejet : « Corriger et retransmettre » refuse en nommant (aucun adaptateur), la vente repasse en attente SANS numéro et la retransmission n\'est pas comptée', (t) async {
    final m = magasin();
    // Les pièces refusées du jeu portent un numéro semé (un numéro déjà porté est repris, jamais réécrit) : on le retire pour éprouver le cas d'une vente SANS numéro.
    for (final f in norm(m, 'rejete')) {
      m.collection('factures').mettreAJour(f['id'], {'numeroMecef': null});
    }
    final avant = norm(m, 'rejete');
    final numeros0 = numerosPris(m).length;
    await ouvrir(t, m, 'mecef-transmission');
    await toucher(t, find.text('Rejets'));
    await toucher(t, find.widgetWithText(BoutonSigh, 'Corriger et retransmettre').first);
    expect(find.textContaining('MECEF_NON_CONFIGURE'), findsWidgets);
    expect(numerosPris(m).length, numeros0);
    expect(m.collection('factures').actives.where((f) => f['reemise'] == true), isEmpty);
    expect(avant, isNotEmpty);
    final reprises = m.collection('factures').actives.where((f) => f['codeRetour'] == 'MECEF_NON_CONFIGURE');
    expect(reprises.length, 1);
    expect(reprises.single['statutMecef'], 'en_attente');
    expect(reprises.single['numeroMecef'], isNull);
    expect(n(reprises.single['retransmissions']), 0);
  });

  cas('RBAC : un profil en lecture voit la file sans pouvoir la transmettre', (t) async {
    await ouvrir(t, magasin(), 'mecef-transmission', role: 'direction');
    expect(find.text('Transmission & réponses'), findsWidgets);
    expect(find.text('Relancer tout'), findsNothing);
    await toucher(t, find.text('Rejets'));
    expect(find.widgetWithText(BoutonSigh, 'Corriger et retransmettre'), findsNothing);
  });

  cas('avoir MECeF : supérieur à la facture → refusé nommément, rien n\'est écrit', (t) async {
    final m = magasin();
    final f = norm(m, 'valide').first;
    await ouvrir(t, m, 'mecef-avoirs');
    expect(find.text('Aucun avoir émis.'), findsOneWidget);
    await toucher(t, find.text('Émettre un avoir'));
    // Le registre de la facture choisie : on en prend la plus récente (la liste est triée par date décroissante).
    await toucher(t, find.descendant(of: find.byKey(const Key('kit:champ:factureId')), matching: find.byType(InkWell)).first);
    await t.enterText(find.byType(TextField).last, '${f['numero']}');
    await t.pump(const Duration(milliseconds: 200));
    await toucher(t, find.textContaining('${f['numero']}').last);
    await t.enterText(
        find.descendant(of: find.byKey(const Key('kit:champ:montant')), matching: find.byType(TextField)),
        '${n(f['montantTTC']) + 1}');
    await toucher(t, find.widgetWithText(BoutonSigh, 'Émettre l’avoir'));
    // B10 : le plafond est le CUMUL des avoirs (moteur unique), plus le seul « montant ≤ facture ».
    expect(find.textContaining('excéderait la facture'), findsWidgets);
    expect(m.collection('avoirs').actives, isEmpty);
  });

  /// Saisit la modale d'avoir MECeF sur la plus récente facture validée, avec [montant], et clique « Émettre l'avoir ».
  Future<void> emettre(WidgetTester t, Magasin m, Fiche f, String montant) async {
    await ouvrir(t, m, 'mecef-avoirs');
    await toucher(t, find.text('Émettre un avoir'));
    await toucher(t, find.descendant(of: find.byKey(const Key('kit:champ:factureId')), matching: find.byType(InkWell)).first);
    await t.enterText(find.byType(TextField).last, '${f['numero']}');
    await t.pump(const Duration(milliseconds: 200));
    await toucher(t, find.textContaining('${f['numero']}').last);
    await t.enterText(
        find.descendant(of: find.byKey(const Key('kit:champ:montant')), matching: find.byType(TextField)), montant);
    await toucher(t, find.widgetWithText(BoutonSigh, 'Émettre l’avoir'));
  }

  cas('E10 : un avoir MECeF de 0 FCFA est refusé en nommant le défaut, rien n\'est écrit', (t) async {
    final m = magasin();
    await emettre(t, m, norm(m, 'valide').first, '0');
    expect(find.textContaining('strictement supérieur à 0 FCFA'), findsWidgets);
    expect(m.collection('avoirs').actives, isEmpty);
  });

  cas('B10 : l\'avoir MECeF passe par le moteur unique : contre-passation en brouillon, facture qui porte son avoir, origine mecef', (t) async {
    final m = magasin();
    final f = norm(m, 'valide').first;
    await emettre(t, m, f, '500');
    final a = m.collection('avoirs').actives.single;
    expect(a['origine'], 'mecef');
    expect(a['lignesAnnulees'], isNotEmpty, reason: 'E2 : une pièce sans lignes est refusée, la ligne est nommée');
    final ecr = m.collection('ecritures').actives.where((e) => e['pieceId'] == a['id']).toList();
    expect(ecr.length, 2);
    expect(ecr.every((e) => e['statut'] == 'brouillon'), isTrue);
    expect(ecr.fold<num>(0, (x, e) => x + n(e['debit'])), 500);
    expect(ecr.fold<num>(0, (x, e) => x + n(e['credit'])), 500);
    expect(n(m.collection('factures').parId(f['id'])!['montantAvoirs']), 500);
  });

  cas('E15 : le plafond est CUMULÉ entre canaux : un avoir de caisse déjà émis borne l\'avoir MECeF', (t) async {
    final m = magasin();
    final f = norm(m, 'valide').first;
    m.collection('avoirs').inserer({
      'reference': 'AV-2026-0001', 'factureId': f['id'], 'montant': n(f['montantTTC']) - 100, 'origine': 'caisse', 'statut': 'actif',
    }, prefixe: 'AVR');
    await emettre(t, m, f, '101');
    expect(find.textContaining('cumul des avoirs'), findsWidgets);
    expect(m.collection('avoirs').actives.length, 1);
  });

  cas('E14 : la facture normalisée imprime l\'IFU du CLIENT (vide s\'il est inconnu), jamais celui de la clinique', (t) async {
    final m = magasin();
    final f = norm(m, 'valide').first;
    final p = m.collection('patients').parId(f['patientId']);
    expect(ifuClientDe(f, p), isNot(IdentiteClinique.ifu));
    expect(ifuClientDe({...f, 'ifuClient': '3201912345678'}, p), '3201912345678');
    // La pièce imprimée : la ligne « IFU client » du cartouche.
    String ifuImprime(Fiche x, Fiche? pat) => pieceFactureNormalisee(x, paramFiscal(m),
            patient: pat, utilisateur: 'TEST', edite: aujourdhui, reference: 'REF')
        .cartouche
        .firstWhere((c) => c.$1 == 'IFU client')
        .$2;
    expect(ifuImprime(f, p), '');
    expect(ifuImprime(f, p), isNot(IdentiteClinique.ifu));
    expect(ifuImprime({...f, 'ifuClient': '3201912345678'}, p), '3201912345678');
  });

  cas('avoir MECeF : émis SANS numéro fiscal (aucun adaptateur, lot L3), en attente de certification, référence en série annuelle, annulable', (t) async {
    final m = magasin();
    final f = norm(m, 'valide').first;
    await ouvrir(t, m, 'mecef-avoirs');
    await toucher(t, find.text('Émettre un avoir'));
    await toucher(t, find.descendant(of: find.byKey(const Key('kit:champ:factureId')), matching: find.byType(InkWell)).first);
    await t.enterText(find.byType(TextField).last, '${f['numero']}');
    await t.pump(const Duration(milliseconds: 200));
    await toucher(t, find.textContaining('${f['numero']}').last);
    await t.enterText(
        find.descendant(of: find.byKey(const Key('kit:champ:montant')), matching: find.byType(TextField)), '500');
    await toucher(t, find.widgetWithText(BoutonSigh, 'Émettre l’avoir'));
    final a = m.collection('avoirs').actives.single;
    expect(a['reference'], 'AV-2026-0001');
    expect(a['statutMecef'], isNot('valide'));
    expect(a['factureNumero'], f['numero']);
    expect(a['numeroMecef'], isNull, reason: 'aucun numéro fabriqué');
    expect(find.textContaining('(pro-forma)'), findsWidgets);
    expect(find.textContaining('MECEF_NON_CONFIGURE'), findsWidgets);
    await toucher(t, find.text('Annuler').last);
    expect(m.collection('avoirs').actives, isEmpty);
  });

  // Depuis le 06/12/2026 le journal LIT le journal fiscal (inaltérable) : il n'est plus recalculé depuis les factures (une ligne par ÉVÉNEMENT, aucune sans événement).
  cas('journal : lecture seule, aucune ligne recalculée depuis les factures', (t) async {
    final m = magasin();
    await ouvrir(t, m, 'mecef-journal');
    expect(find.text('Aucun événement fiscal sur le filtre.'), findsOneWidget);
    expect(find.byType(BoutonSigh).evaluate().where((e) => (e.widget as BoutonSigh).libelle.startsWith('Émettre') || (e.widget as BoutonSigh).libelle == 'Transmettre'), isEmpty);
  });

  cas('configuration : aucune saisie « journalisée, non appliquée » ; le bouton renvoie aux paramètres fiscaux, où l\'identité se modifie', (t) async {
    final m = magasin();
    await ouvrir(t, m, 'mecef-config');
    expect(find.text('Régime de TVA'), findsWidgets);
    expect(find.widgetWithText(BoutonSigh, 'Enregistrer les paramètres'), findsNothing);
    expect(find.widgetWithText(BoutonSigh, 'Modifier les paramètres fiscaux'), findsOneWidget);
    expect(find.textContaining('non appliquée'), findsNothing);
  });

  // D1 (Direction, 09/11/2026) : l'écran disait quel taux ARRÊTÉ était en vigueur, lu au barème. PORTÉ PUIS CORRIGÉ (E3773, Direction de Baguidi, 16/11/2026) :
  // la facture d'un patient ne porte pas d'AIB ; l'écran le dit, quel que soit l'état du barème, et nomme où l'acheteur et l'AIB gardent un sens. Tests gardés.
  cas('configuration : l\'AIB est « sans objet sur la facture d\'un patient » — plus de taux du barème annoncé pour la vente, jamais un 1 % écrit en dur (E3773)', (t) async {
    final m = magasin();
    await ouvrir(t, m, 'mecef-config');
    expect(find.text('Taux d’AIB (%)'), findsOneWidget, reason: 'le libellé de la maquette, en lecture : une ligne, pas un champ');
    expect(find.text('sans objet sur la facture d’un patient (le patient paie le total)'), findsOneWidget);
    expect(find.textContaining('5 % arrêté au barème, du montant hors taxes'), findsNothing);
    // Écart voulu du 23/11/2026 (Direction) : les bandeaux « AIB : Facture d'un patient… » et « Le régime exonéré est celui relevé… » sont retirés de l'écran.
    expect(find.byKey(const Key('mecef:config-aib')), findsNothing);
    expect(find.textContaining('Facture d’un fournisseur (M7)'), findsNothing);
    expect(find.textContaining('Le régime exonéré est celui relevé'), findsNothing);
    expect(find.textContaining('AIB 1 %'), findsNothing);
    expect(find.byKey(const Key('kit:champ:tauxAib')), findsNothing, reason: 'le taux ne se saisit pas ici : il se règle au barème');
  });

  cas('configuration : sans taux arrêté au barème, l\'écran ne change pas — l\'AIB reste sans objet pour le patient, aucun « repli » annoncé (E3773)', (t) async {
    final m = magasin();
    final b = m.collection('baremeAib');
    for (final f in b.actives.where((f) => f['arrete'] == true)) {
      b.mettreAJour(f['id'], {'arrete': false, 'statutArret': 'non_arrete'});
    }
    await ouvrir(t, m, 'mecef-config');
    expect(find.textContaining('aucun taux arrêté'), findsNothing);
    expect(find.textContaining('Aucun taux arrêté en vigueur'), findsNothing);
    expect(find.text('sans objet sur la facture d’un patient (le patient paie le total)'), findsOneWidget);
  });

  cas('configuration : un taux de repli validé aux Paramètres (3 %) n\'est pas annoncé pour la facture patient (E3773)', (t) async {
    final m = magasin();
    final b = m.collection('baremeAib');
    for (final f in b.actives.where((f) => f['arrete'] == true)) {
      b.mettreAJour(f['id'], {'arrete': false, 'statutArret': 'non_arrete'});
    }
    m.collection('parametresAib').ajouterSansJournal({
      'id': 'PAA-IFU-2', 'statut': 'actif', 'rubrique': 'branchement_ifu', 'version': 2, 'longueurIfu': 13, 'situationIfuRenseigne': 'ifu_actif',
      'situationIfuAbsent': 'ifu_inactif_ou_absent', 'tauxRepli': 3, 'dateEffet': '2026-10-01', 'decideur': 'Direction', 'dateDecision': '2026-09-30', 'motif': 'x',
    });
    await ouvrir(t, m, 'mecef-config');
    expect(find.textContaining('3 % (taux de repli des Paramètres)'), findsNothing);
    expect(find.text('sans objet sur la facture d’un patient (le patient paie le total)'), findsOneWidget);
  });

  cas('configuration : le mode de certification (boîtier par défaut), la bascule e-MECeF versionnée et « non configuré, dossier d\'interface DGI requis » (lot L3)', (t) async {
    final m = magasin();
    await ouvrir(t, m, 'mecef-config');
    expect(find.text('Mode de certification'), findsWidgets);
    // Décision du 16/11/2026 : le MODÈLE du boîtier est connu (ELTRADE CC300, réglage de clinique semé) ; l'interface et le protocole, non.
    expect(find.textContaining('Boîtier physique : ELTRADE CC300. L’interface, les commandes et le certificat du boîtier ne figurent dans aucun document du dépôt'), findsNothing, reason: 'bandeau retiré (24/11/2026)');
    expect(modeMecefDuPoste(m, aujourdhui), 'boitier');
    await toucher(t, find.text('Boîtier physique').first);
    await toucher(t, find.text('e-MECeF').last);
    await toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer le mode'));
    expect(modeMecefDuPoste(m, aujourdhui), 'emecef');
    expect(m.collection('parametres').toutes.where((v) => v['cle'] == 'mecef.mode' && v['valeur'] == 'emecef').length, 1);
    expect(find.textContaining('e-MECeF : non configuré, dossier d’interface DGI requis'), findsOneWidget);
    await toucher(t, find.text('Tester la connexion au dispositif'));
    expect(find.textContaining('MECEF_NON_CONFIGURE'), findsWidgets);
    expect(find.textContaining('340 ms'), findsNothing);
  });
}
