import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/lecture_factures_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/session_caisse_poste.dart';
import 'package:sigh_poste/impression/apercu.dart';
import 'package:sigh_poste/impression/feuilles.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/m8/impression.dart';
import 'package:sigh_poste/modules/mecef/commun.dart' show entreeTicketDeFacture;

import 'aide_polices.dart';
import 'm14_aide.dart';

/// LE REGISTRE DES FACTURES (Direction, 06/12/2026) : filtres avancés combinables et totaux recalculés (bandeau des tableaux de bord), ticket de caisse imprimable et
/// téléchargeable depuis la ligne et la fiche (mention DUPLICATA à la réédition), ticket au modèle de la clinique pour une facture d'assurance et pour un particulier,
/// caissier posé sur chaque versement, service posé sur les lignes d'une nouvelle facture. Données fictives ; l'horloge est celle de `m14_aide.dart` (30/10/2026).
Magasin magasinEssai() {
  final m = Magasin();
  m.collection('assureurs').remplacerContenu([
    {'id': 'ASS1', 'code': 'CIE', 'nom': 'COMPAGNIE D’ESSAI', 'statut': 'actif'},
  ]);
  m.collection('actes').remplacerContenu([
    {'id': 'ACT1', 'code': 'CAR01', 'libelle': 'Consultation de cardiologie', 'secteur': 'Cardiologie', 'statut': 'actif'},
  ]);
  m.collection('factures').remplacerContenu([
    {
      'id': 'FAC1',
      'numero': 'FN-2026-00042',
      'date': '2026-10-30',
      'patient': 'PATIENT Assuré',
      'patientCode': 'DOS/1/26',
      'type': 'Consultation',
      'assureur': 'CIE',
      'tauxPriseEnCharge': 80,
      'montantHT': 29700,
      'montantTTC': 29700,
      'partAssurance': 23760,
      'partPatient': 5940,
      'montantPaye': 5940,
      'reliquat': 0,
      'modePaiement': 'especes',
      'statutPaiement': 'soldee',
      'statutMecef': 'en_attente',
      'statut': 'actif',
      'lignes': [
        {'id': 'L1', 'designation': 'Consultation de cardiologie', 'acteCode': 'CAR01', 'categorie': 'consultation', 'quantite': 1, 'prixUnitaire': 15000, 'montant': 15000, 'partAssureur': 12000, 'partPatient': 3000},
        {'id': 'L2', 'designation': 'Bilan lipidique', 'categorie': 'analyse', 'quantite': 2, 'prixUnitaire': 7350, 'montant': 14700, 'partAssureur': 11760, 'partPatient': 2940},
      ],
    },
    {
      'id': 'FAC2',
      'numero': 'FN-2026-00017',
      'date': '2026-09-10',
      'patient': 'CLIENT Particulier',
      'patientCode': 'DOS/2/26',
      'type': 'Pharmacie',
      'tauxPriseEnCharge': 0,
      'montantHT': 29700,
      'montantTTC': 29700,
      'partAssurance': 0,
      'partPatient': 29700,
      'montantPaye': 0,
      'reliquat': 29700,
      'statutPaiement': 'impayee',
      'statut': 'actif',
      'lignes': [
        {'id': 'L1', 'designation': 'Produit d’essai', 'nature': 'medicament', 'categorie': 'medicament', 'produitId': 'PRD1', 'quantite': 3, 'prixUnitaire': 9900, 'montant': 29700, 'partAssureur': 0, 'partPatient': 29700},
      ],
    },
  ]);
  m.collection(colVersements).remplacerContenu([
    {'id': 'VRS1', 'factureId': 'FAC1', 'sens': sensVersement, 'montant': 5940, 'type': 'especes', 'date': '2026-10-30', 'encaissePar': 'CAISSIER Essai', 'statut': 'actif'},
  ]);
  return m;
}

ControleurFormulaire bandeau(WidgetTester t, String champ) =>
    t.widgetList<FormulaireSigh>(find.byType(FormulaireSigh)).firstWhere((x) => x.controleur.champs.any((c) => c.nom == champ)).controleur;

Set<String> champsBandeau(WidgetTester t) => {
      for (final f in t.widgetList<FormulaireSigh>(find.byType(FormulaireSigh)))
        for (final c in f.controleur.champs) c.nom
    };

Future<void> poser(WidgetTester t, String champ, String valeur) async {
  bandeau(t, champ).poser(champ, valeur);
  await t.pump(const Duration(milliseconds: 300));
}

// Quatre cartes au plus (Direction, 07/12/2026) : l'indicateur se lit sur sa carte, ou dans la ligne de synthèse sous la grille.
String kpi(WidgetTester t, String libelle) => [
      for (final k in t.widgetList<KpiSigh>(find.byType(KpiSigh))) (k.libelle, k.valeur),
      for (final s in t.widgetList<SyntheseSigh>(find.byType(SyntheseSigh))) ...s.elements,
    ].firstWhere((k) => k.$1 == libelle).$2;

String plat(String x) => x.replaceAll(' ', ' ').replaceAll(' ', ' ');

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  casM14('m8-factures : le bandeau porte la période et les axes ; les filtres se combinent et les totaux suivent le filtre', (t) async {
    await ouvrirM14(t, magasinEssai(), 'm8-factures');
    expect(find.byKey(const Key('tb:exporter:factures')), findsOneWidget);
    expect(find.byKey(const Key('pil:toute-periode')), findsOneWidget);
    expect(champsBandeau(t), containsAll(['periode', 'du', 'au', 'patient', 'assureur', 'typeVente', 'statut', 'fiscal', 'mode', 'encaisseur', 'service', 'prestation']));
    // Les valeurs offertes viennent du registre : la compagnie par son nom, « Particulier », le caissier du versement, les services dérivés des référentiels.
    List<String> options(String champ) => [for (final o in bandeau(t, champ).champs.firstWhere((c) => c.nom == champ).options) o.libelle];
    expect(options('assureur'), containsAll(['Particulier (sans assurance)', 'COMPAGNIE D’ESSAI']));
    expect(options('encaisseur'), contains('CAISSIER Essai'));
    expect(options('service'), containsAll(['Cardiologie', 'Laboratoire', 'Pharmacie']));
    // + 07/12/2026 (passe d'intégration) : « Pris en charge (100 %) », la pièce du personnel qui n'est jamais « Impayée ».
    expect(options('statut'), ['Tous les statuts', 'Réglée', 'Partielle', 'Impayée', 'Avoir', 'Pris en charge (100 %)']);
    // + 07/12/2026 : « Sans objet », la pièce jamais normalisée puis annulée (Direction, 06/12/2026).
    expect(options('fiscal'), ['Tous les statuts fiscaux', 'Normalisée', 'En attente', 'Facture simple', 'Sans objet']);

    // Sans filtre : les deux pièces.
    expect(kpi(t, 'Factures'), '2');
    expect(plat(kpi(t, 'Montant total')), plat(money(59400)));
    expect(plat(kpi(t, 'Part assureur')), plat(money(23760)));
    expect(plat(kpi(t, 'Part assuré')), plat(money(35640)));
    expect(plat(kpi(t, 'Encaissé')), plat(money(5940)));
    expect(plat(kpi(t, 'Reste à recouvrer')), plat(money(29700)));

    // Type de vente « assurance » : la facture de la compagnie seule, 29 700 dont 23 760 / 5 940.
    await poser(t, 'typeVente', typeVenteAssurance);
    expect(kpi(t, 'Factures'), '1');
    expect(plat(kpi(t, 'Montant total')), plat(money(29700)));
    expect(plat(kpi(t, 'Part assureur')), plat(money(23760)));
    expect(plat(kpi(t, 'Part assuré')), plat(money(5940)));
    expect(find.text('FN-2026-00042'), findsOneWidget);
    expect(find.text('FN-2026-00017'), findsNothing);
    // Combiné à « Particulier » : plus rien (les axes se combinent).
    await poser(t, 'assureur', filtreParticulier);
    expect(kpi(t, 'Factures'), '0');
    expect(plat(kpi(t, 'Montant total')), plat(money(0)));
    // « Réinitialiser les filtres » : le registre entier.
    await t.ensureVisible(find.byKey(const Key('pil:toute-periode')));
    await t.tap(find.byKey(const Key('pil:toute-periode')));
    await t.pump(const Duration(milliseconds: 300));
    expect(kpi(t, 'Factures'), '2');
    // Le caissier, le service, le statut fiscal, la période.
    await poser(t, 'encaisseur', 'CAISSIER Essai');
    expect(kpi(t, 'Factures'), '1');
    await poser(t, 'encaisseur', '');
    await poser(t, 'service', 'Pharmacie');
    expect(find.text('FN-2026-00017'), findsOneWidget);
    expect(find.text('FN-2026-00042'), findsNothing);
    await poser(t, 'service', '');
    await poser(t, 'fiscal', 'simple');
    expect(find.text('FN-2026-00017'), findsOneWidget);
    expect(kpi(t, 'Factures'), '1');
    await poser(t, 'fiscal', '');
    await poser(t, 'periode', 'jour');
    expect(find.text('FN-2026-00042'), findsOneWidget);
    expect(kpi(t, 'Factures'), '1');
  });

  casM14('m8-factures : une facture jamais normalisée puis annulée est « Sans objet », jamais « Rejetée » (Direction, 06/12/2026)', (t) async {
    final m = magasinEssai();
    m.collection('factures').mettreAJour('FAC2', {'statutMecef': 'sans_objet', 'annulee': true});
    await ouvrirM14(t, m, 'm8-factures');
    expect(find.text('Rejetée'), findsNothing);
    await poser(t, 'fiscal', 'sans_objet');
    expect(kpi(t, 'Factures'), '1');
    expect(find.text('FN-2026-00017'), findsOneWidget);
    expect(find.text('FN-2026-00042'), findsNothing);
    // Le badge de la colonne MECeF du registre.
    expect(find.descendant(of: find.byType(BadgeSigh), matching: find.text('Sans objet')), findsWidgets);
  });

  casM14('m8-factures : le ticket se télécharge depuis la ligne et la fiche, autant de fois que voulu ; la réédition est un DUPLICATA journalisé', (t) async {
    final m = magasinEssai();
    final recus = <String, List<int>>{};
    final avant = ImpressionPoste.telecharger;
    ImpressionPoste.telecharger = (pdf, nom) async {
      recus[nom] = pdf;
      return 'Téléchargements/$nom.pdf';
    };
    addTearDown(() => ImpressionPoste.telecharger = avant);
    await ouvrirM14(t, m, 'm8-factures');
    // Deux commandes par ligne, jamais grisées.
    expect(find.byTooltip('Imprimer le ticket'), findsNWidgets(2));
    expect(find.byTooltip('Télécharger le ticket (PDF)'), findsNWidgets(2));
    List<Fiche> editions() => [for (final a in m.collection('audit').toutes) if (a['action'] == actionEditionTicket) a];

    // La facture du jour (30/10/2026) est en tête (tri par date décroissante) : première édition, puis réédition.
    Future<void> telecharger(Finder f) async {
      await t.ensureVisible(f);
      await t.pump();
      await t.runAsync(() async {
        await t.tap(f);
        await Future<void>.delayed(const Duration(milliseconds: 1500));
      });
      await t.pump(const Duration(milliseconds: 300));
    }

    await telecharger(find.byTooltip('Télécharger le ticket (PDF)').first);
    expect(recus.keys.single, 'ticket-FN-2026-00042');
    expect(latin1.decode(recus.values.single.sublist(0, 5)), '%PDF-');
    expect(editions().single['reference'], 'FN-2026-00042');
    expect((editions().single['apres'] as Map)['duplicata'], isFalse, reason: 'première édition d’une pièce du jour');
    expect(ticketEstDuplicata(m, m.collection('factures').parId('FAC1')!, aujourdhui), isTrue, reason: 'une édition est au journal : la suivante est un duplicata');
    await telecharger(find.byTooltip('Télécharger le ticket (PDF)').first);
    expect(editions().length, 2);
    expect([for (final e in editions()) (e['apres'] as Map)['duplicata']], unorderedEquals([false, true]), reason: 'la seconde édition est un duplicata');
    // Une pièce d'un autre jour : son original a été remis à l'émission, toute édition du registre est un duplicata.
    expect(ticketEstDuplicata(m, m.collection('factures').parId('FAC2')!, aujourdhui), isTrue);
    // La pièce n'a pas été réécrite.
    expect(m.collection('factures').parId('FAC1')!.keys, isNot(contains('duplicata')));

    // La fiche (vue latérale) : service, caissier, type de vente, et les deux commandes du ticket au pied.
    await t.tap(find.text('PATIENT Assuré').first);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('kit:tiroir-panneau')), findsOneWidget);
    final tiroir = find.byKey(const Key('kit:tiroir-panneau'));
    for (final texte in ['Type de vente', 'Cardiologie, Laboratoire', 'CAISSIER Essai']) {
      expect(find.descendant(of: tiroir, matching: find.text(texte)), findsOneWidget, reason: texte);
    }
    expect(find.byKey(const Key('facture:ticket-imprimer')), findsOneWidget);
    expect(find.byKey(const Key('facture:ticket-telecharger')), findsOneWidget);
    // « Imprimer le ticket » ouvre l'aperçu du rouleau : DUPLICATA, cadre des parts, commandes d'impression et de téléchargement.
    await t.tap(find.byKey(const Key('facture:ticket-imprimer')));
    await t.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const Key('impression:ticket')), findsOneWidget);
    expect(find.byKey(const Key('impression:ticket-duplicata')), findsOneWidget);
    expect(find.text('ASSUREUR : COMPAGNIE D’ESSAI'), findsOneWidget, reason: 'le NOM de la compagnie, lu sur sa fiche');
    expect(find.byKey(const Key('impression:ticket-imprimer')), findsOneWidget);
    expect(find.byKey(const Key('impression:ticket-telecharger')), findsOneWidget);
  });

  testWidgets('le ticket d’une facture ASSURANCE (23 760 / 5 940 sur 29 700) et d’un PARTICULIER (part assureur 0), rendu 80 mm', (t) async {
    final m = magasinEssai();
    t.view.physicalSize = const Size(1400, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    Future<void> monter(Widget w) async {
      await t.pumpWidget(MaterialApp(theme: ThemeData(fontFamily: 'Inter'), home: Scaffold(body: SingleChildScrollView(child: Align(alignment: Alignment.topLeft, child: w)))));
      await t.pump();
    }

    // Assurance, réellement normalisée : bloc fiscal (QR à gauche, lignes MECeF à droite), code, cadre des parts.
    final normalisee = {
      ...m.collection('factures').parId('FAC1')!,
      'statutMecef': 'valide',
      'nimMecef': 'ED00000000',
      'codeMecefDgi': 'ABCD-EFGH-IJKL-MNOP-QRST-UVWX',
      'compteursMecef': '24398/24401 FV',
      'heureMecef': '30/10/2026 10:22:31',
      'qrCode': 'F;0000000000000;ABCDEFGH',
      'bonPriseEnCharge': 'BPC-0007',
    };
    await monter(FeuilleTicket(
        entree: entreeTicketDeFacture(normalisee, operateur: 'CAISSIER Essai', numeroOperateur: '12', nomAssureur: 'COMPAGNIE D’ESSAI', groupeTaxe: 'A', service: 'Cardiologie', modeReglement: 'Espèces', libellesGroupesTaxe: const {'A': 'Exonéré'}),
        reference: 'FN-2026-00042'));
    expect(t.getSize(find.byKey(const Key('impression:ticket'))).width, closeTo(mm(80), 0.01));
    final bloc = find.byKey(const Key('impression:ticket-bloc-fiscal'));
    expect(bloc, findsOneWidget);
    final qr = t.getRect(find.descendant(of: bloc, matching: find.byType(QrCodeSigh)));
    final nim = t.getRect(find.text('MECeF NIM : ED00000000'));
    expect(qr.right, lessThanOrEqualTo(nim.left), reason: 'le QR code est à GAUCHE des lignes MECeF');
    for (final texte in [
      'MECeF Compteurs : 24398/24401 FV',
      'MECeF Heure : 30/10/2026 10:22:31',
      'CODE MECeF/DGI',
      'ABCD-EFGH-IJKL-MNOP-QRST-UVWX',
      'OPERATEUR : 12 - CAISSIER Essai',
      'TYPE VENTE : ASSURANCE',
      'ASSUREUR : COMPAGNIE D’ESSAI',
      'ASSURE : PATIENT Assuré',
      'FACTURE',
      'N° : FN-2026-00042',
      'CONSULTATION DE CARDIOLOGIE (A)',
      'BILAN LIPIDIQUE (A)',
      'MONTANT TOTAL',
      'Vingt Neuf Mille Sept Cents',
      'PART ASSUREUR',
      'PART ASSURE',
      '[A] Exonéré',
      'SERVICE : Cardiologie',
      'BON DE PRISE EN CHARGE : BPC-0007',
      'MONTANT ENCAISSE (Espèces)',
      'RESTE A PAYER PATIENT',
    ]) {
      expect(find.text(texte), findsOneWidget, reason: texte);
    }
    final cadre = find.byKey(const Key('impression:ticket-cadre-parts'));
    expect([for (final x in t.widgetList<Text>(find.descendant(of: cadre, matching: find.byType(Text)))) plat(x.data!)], ['PART ASSUREUR', '23 760', 'PART ASSURE', '5 940']);
    // L'ordre du modèle, de haut en bas.
    double y(String texte) => t.getRect(find.text(texte)).top;
    final ordre = [y('MECeF NIM : ED00000000'), y('CODE MECeF/DGI'), y('OPERATEUR : 12 - CAISSIER Essai'), y('FACTURE'), y('CONSULTATION DE CARDIOLOGIE (A)'), y('MONTANT TOTAL'), y('Vingt Neuf Mille Sept Cents'), y('PART ASSUREUR')];
    expect(ordre, [...ordre]..sort());

    // Particulier, non normalisée : ni bloc fiscal ni groupe de taxe, « PARTICULIER », part assureur 0.
    await monter(FeuilleTicket(entree: entreeTicketDeFacture(m.collection('factures').parId('FAC2')!, operateur: 'CAISSIER Essai', groupeTaxe: 'A'), reference: 'FN-2026-00017'));
    expect(find.byKey(const Key('impression:ticket-bloc-fiscal')), findsNothing);
    expect(find.textContaining('MECeF NIM'), findsNothing);
    expect(find.textContaining('CODE MECeF'), findsNothing);
    // Non normalisée : le ticket est une PRO-FORMA, titre compris, et le dit (règle du 10/12/2026).
    expect(find.text('FACTURE PRO-FORMA'), findsOneWidget);
    expect(find.textContaining('n’est pas une facture normalisée'), findsOneWidget);
    expect(find.text('TYPE VENTE : COMPTANT'), findsOneWidget);
    expect(find.text('ASSUREUR : PARTICULIER'), findsOneWidget);
    expect(find.text('PRODUIT D’ESSAI ()'), findsOneWidget, reason: 'aucun groupe de taxe sur une pièce non normalisée');
    final cadre2 = find.byKey(const Key('impression:ticket-cadre-parts'));
    expect([for (final x in t.widgetList<Text>(find.descendant(of: cadre2, matching: find.byType(Text)))) plat(x.data!)], ['PART ASSUREUR', '0', 'PART ASSURE', '29 700']);
    expect(find.text('RESTE A PAYER PATIENT'), findsOneWidget);
    expect(find.text('MONTANT ENCAISSE'), findsOneWidget);
  });

  test('le caissier est posé sur chaque VERSEMENT à l’insertion (nom et compte) ; une contre-passation n’encaisse rien', () {
    final m = Magasin()..utilisateur = 'CAISSIER Essai';
    final v = SessionCaissePoste.rattacher(m, {'factureId': 'FAC1', 'sens': sensVersement, 'montant': 1000, 'caissier': 'CAISSIER Essai'});
    expect(v[champEncaissePar], 'CAISSIER Essai');
    final c = SessionCaissePoste.rattacher(m, {'factureId': 'FAC1', 'sens': sensContrepassation, 'annule': 'VRS1', 'montant': 1000});
    expect(c.containsKey(champEncaissePar), isFalse);
    // Un versement qui porte déjà son caissier le garde.
    expect(SessionCaissePoste.rattacher(m, {'sens': sensVersement, champEncaissePar: 'AUTRE Agent'})[champEncaissePar], 'AUTRE Agent');
  });

  // L'impression A4 depuis « Factures » (10/12/2026) : la mise en page du modèle (en-tête de facture : opérateur, bloc fiscal ou cadre pro-forma, date, cadres ASSUREUR / ASSURÉ)
  // pour TOUTE facture ; tant que la pièce n'est pas normalisée, le titre est « FACTURE PRO-FORMA » avec la mention de non-normalisation.
  for (final normalisee in [false, true]) {
    casM14('m8-factures : « Imprimer » produit la facture A4 au format du modèle — ${normalisee ? 'normalisée (bloc fiscal)' : 'pro-forma (MECeF non actif)'}', (t) async {
      final m = magasinEssai();
      if (normalisee) {
        m.collection('factures').mettreAJour('FAC1', {
          'statutMecef': 'valide',
          'numeroMecef': 'ABCD-EFGH-IJKL-MNOP-QRST-UVWX',
          'codeMecefDgi': 'ABCD-EFGH-IJKL-MNOP-QRST-UVWX',
          'nimMecef': 'ED00000000',
          'compteursMecef': '24398/24401 FV',
          'heureMecef': '30/10/2026 10:22:31',
          'qrCode': 'F;0000000000000;ABCDEFGH',
        });
      }
      await ouvrirM14(t, m, 'm8-factures');
      await toucherM14(t, find.text('PATIENT Assuré').first);
      for (var i = 0; i < 5; i++) {
        await t.pump(const Duration(milliseconds: 200));
      }
      final tiroir = find.byKey(const Key('kit:tiroir-panneau'));
      expect(tiroir, findsOneWidget);
      await toucherM14(t, find.descendant(of: tiroir, matching: find.widgetWithText(BoutonSigh, 'Imprimer')));
      for (var i = 0; i < 5; i++) {
        await t.pump(const Duration(milliseconds: 200));
      }
      expect(find.byKey(const Key('impression:facture:entete')), findsOneWidget);
      expect(find.byKey(const Key('impression:facture:cadre:Assureur')), findsOneWidget);
      expect(find.byKey(const Key('impression:facture:cadre:Assuré')), findsOneWidget);
      expect(find.textContaining('COMPAGNIE D’ESSAI'), findsWidgets);
      expect(find.textContaining('OPERATEUR : '), findsWidgets);
      expect(find.textContaining('REF N° : FN-2026-00042'), findsOneWidget);
      expect(find.text('P.U net'), findsOneWidget);
      expect(find.text('MONTANT TOTAL'), findsOneWidget);
      if (normalisee) {
        expect(find.text('FACTURE NORMALISÉE'), findsOneWidget);
        expect(find.byKey(const Key('impression:facture:mecef')), findsOneWidget);
        expect(find.descendant(of: find.byKey(const Key('impression:facture:mecef')), matching: find.text('ABCD-EFGH-IJKL-MNOP-QRST-UVWX')), findsOneWidget);
        expect(find.byKey(const Key('impression:facture:pro-forma')), findsNothing);
      } else {
        expect(find.text('FACTURE PRO-FORMA'), findsOneWidget);
        // L'avertissement rouge du cadre est retiré de l'impression (11/12/2026) : le titre suffit.
        expect(find.byKey(const Key('impression:facture:pro-forma')), findsNothing);
        expect(find.byKey(const Key('impression:facture:mecef')), findsNothing);
        expect(find.textContaining('n’est pas une facture normalisée'), findsNothing, reason: 'paragraphe retiré de l’impression A4 (11/12/2026)');
      }
      await t.pump(const Duration(seconds: 10));
    });
  }

  // « Normaliser » sur la fiche d'une facture pro-forma (décision de l'utilisateur, 10/12/2026) : présente MECeF en service, ABSENTE module fermé ; le refus se nomme.
  for (final ferme in [false, true]) {
    casM14('m8-factures : « Normaliser » sur la fiche d’une pro-forma — ${ferme ? 'module MECeF fermé : commande absente' : 'MECeF en service : refus nommé sans boîtier'}', (t) async {
      final m = magasinEssai();
      if (ferme) {
        m.collection('modulesActifs').remplacerContenu([
          {'id': 'MOD90', 'code': 'MODULE-MECEF', 'module': 'MECEF', 'libelle': 'Module — MECeF', 'actif': false, 'statut': 'actif', 'motif': 'Essai'},
        ]);
      }
      await ouvrirM14(t, m, 'm8-factures');
      await toucherM14(t, find.text('PATIENT Assuré').first);
      for (var i = 0; i < 5; i++) {
        await t.pump(const Duration(milliseconds: 200));
      }
      final bouton = find.byKey(const Key('facture:normaliser'));
      if (ferme) {
        expect(bouton, findsNothing, reason: 'MECeF hors service : la commande est absente, pas grisée');
      } else {
        expect(bouton, findsOneWidget);
        await toucherM14(t, bouton);
        await t.pump(const Duration(milliseconds: 300));
        expect(find.textContaining('Normalisation non aboutie (MECEF_NON_CONFIGURE)'), findsOneWidget);
        expect(m.collection('factures').parId('FAC1')!['numero'], 'FN-2026-00042');
        expect(m.collection('audit').toutes.any((a) => a['action'] == 'Normaliser une facture pro-forma' && a['reference'] == 'FN-2026-00042'), isTrue, reason: 'RG-12');
      }
      await t.pump(const Duration(seconds: 15));
    });
  }

  test('le service est posé sur les lignes d’une NOUVELLE facture, d’après les référentiels du magasin', () {
    final m = magasinEssai();
    final f = avecServiceDesLignes(m, {
      'type': 'Consultation',
      'lignes': [
        {'id': 'L1', 'designation': 'Consultation de cardiologie', 'categorie': 'consultation'},
        {'id': 'L2', 'designation': 'Bilan', 'categorie': 'analyse'},
        {'id': 'L3', 'designation': 'Divers', 'categorie': 'autre'},
      ]
    });
    expect([for (final l in f['lignes'] as List) (l as Map)[champServiceLigne]], ['Cardiologie', 'Laboratoire', null]);
    // Le lecteur du poste lit le service des pièces anciennes sans rien écrire.
    expect(lecteurFactures(m).servicesDeFacture(m.collection('factures').parId('FAC2')!), ['Pharmacie']);
  });
}
