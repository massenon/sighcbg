import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/journal_fiscal_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/normalisation_mecef.dart';
import 'package:sigh_poste/impression/apercu.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/modules/m8/impression.dart' show actionEditionTicket, entiteEditionTicket;
import 'package:sigh_poste/modules/mecef/gestes_fiscaux.dart';
import 'package:sigh_poste/modules/mecef/lecture_fiscale.dart';

import 'aide_polices.dart';
import 'm14_aide.dart' show ouvrirM14;

/// LES ÉCRANS FISCAUX, version du 06/12/2026 : tableau de bord (chiffre d'affaires imputé, groupes de taxe, dernier test réel), registre et livre des ventes, transmission
/// (relance réelle, inspection sans jeton), avoirs (jamais « transmis » sans code), journal lu du journal fiscal, boîtier de ce poste, onglets de la configuration.
final donnees = DonneesNavigation.depuisDossier();
final aujourdhui = DateTime(2026, 10, 30);

Magasin magasin() => Magasin.depuisDossier(Magasin.collectionsDuJeu);

List<Fiche> norm(Magasin m, String statut) => m.collection('factures').actives.where((f) => f['proforma'] != true && f['statutMecef'] == statut).toList();

Future<void> ouvrir(WidgetTester t, Magasin m, String ecran, {String role = 'admin'}) async {
  t.view.physicalSize = const Size(1800, 1200);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(
      key: UniqueKey(), donnees: donnees, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: ecran, magasin: m, horloge: () => aujourdhui));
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

// Quatre cartes au plus (Direction, 07/12/2026) : l'indicateur se lit sur sa carte, ou dans la ligne de synthèse sous la grille.
String kpi(WidgetTester t, String libelle) => [
      for (final k in t.widgetList<KpiSigh>(find.byType(KpiSigh))) (k.libelle, k.valeur),
      for (final s in t.widgetList<SyntheseSigh>(find.byType(SyntheseSigh))) ...s.elements,
    ].firstWhere((k) => k.$1 == libelle).$2;

Set<String> champsBandeau(WidgetTester t) => {
      for (final f in t.widgetList<FormulaireSigh>(find.byType(FormulaireSigh)))
        for (final c in f.controleur.champs) c.nom
    };

void cas(String nom, Future<void> Function(WidgetTester) corps) => testWidgets(nom, (t) async {
      await corps(t);
      await t.pump(const Duration(seconds: 10));
    });

void main() {
  setUpAll(chargerPolices);
  setUp(() => ImpressionPoste.enregistrer = (pdf, nom) async => '/faux/$nom.pdf');
  tearDown(ToastsSigh.viderPourTests);

  group('la lecture fiscale', () {
    test('le hors taxes et la TVA ne viennent que de la réponse de la DGI : sans elle, rien n’est recalculé', () {
      expect(totauxDgiDe({'montantTTC': 11800}), isNull);
      expect(htDgiTexte({'montantTTC': 11800}), libelleNonTransmis);
      expect(tvaDgiTexte({'montantTTC': 11800}), libelleNonTransmis);
      final t = totauxDgiDe({
        'totauxMecef': {'taa': 5000, 'hab': 10000, 'vab': 1800}
      })!;
      expect(t.ht, 15000);
      expect(t.tva, 1800);
    });

    test('la base par groupe de taxe : le groupe de la ligne, sinon celui de sa catégorie, sinon le groupe global ; la part du personnel n’y entre pas', () {
      final f = <String, Object?>{
        'montantTTC': 9000,
        'lignes': [
          {'designation': 'Consultation', 'montant': 5000, 'groupeTaxe': 'A', 'categorie': 'acte'},
          {'designation': 'Médicament', 'montant': 3000, 'categorie': 'medicament'},
          {'designation': 'Soin', 'montant': 1000, 'categorie': 'acte', 'partPersonnel': 400},
        ],
      };
      final b = basesParGroupe(f, 'E', const {'medicament': 'B'});
      expect(b['A'], 5000);
      expect(b['B'], 3000);
      expect(b['E'], 600);
      expect(libelleGroupe(''), 'Non renseigné');
      expect(libelleGroupe('A'), '[A]');
    });

    test('le QR code se décode champ par champ, et un contenu d’une autre forme est rendu tel quel', () {
      final d = decoderQrFiscal('F;3202012345678;ABCD-EFGH;0000000000000;20261030141502');
      expect(d.firstWhere((e) => e.$1 == 'Code MECeF/DGI').$2, 'ABCD-EFGH');
      expect(d.firstWhere((e) => e.$1 == 'IFU du client').$2, 'Non renseigné');
      expect(d.firstWhere((e) => e.$1 == 'Date et heure').$2, '30/10/2026 14:15:02');
      expect(decoderQrFiscal('autre'), [('Contenu', 'autre')]);
    });

    test('un avoir sans code n’est jamais dit « transmis »', () {
      expect(etatAvoir({'statutMecef': 'valide'}), 'Pro-forma');
      expect(etatAvoir({'statutMecef': 'en_attente'}), 'Pro-forma');
      expect(etatAvoir({'statutMecef': 'valide', 'codeMecefDgi': 'XYZ'}), 'Certifié');
      expect(avoirCertifie({'statutMecef': 'valide'}), isFalse);
    });

    test('l’inspection retire le jeton de tout texte', () {
      final texte = jsonEpure({'entete': 'Authorization: Bearer abc.def.ghi', 'corps': 'jeton secret-123'}, 'secret-123');
      expect(texte, isNot(contains('abc.def.ghi')));
      expect(texte, isNot(contains('secret-123')));
      expect(texte, contains('[jeton masqué]'));
    });

    test('le journal des transactions lit le journal fiscal et les éditions de ticket, jamais les factures', () {
      final m = magasin();
      expect(lignesJournalTransactions(m), isEmpty, reason: 'aucune ligne n’est reconstruite depuis les factures du jeu');
      journaliserEvenementFiscal(m, type: jfValidationDgi, facture: 'FN-1', codeMecef: 'CODE-1', nim: 'NIM-1', resultat: 'validée', maintenant: DateTime(2026, 10, 30, 9, 15, 7));
      m.journaliser(actionEditionTicket, 'M8', entiteEditionTicket, 'FN-1', null, {'sortie': 'pdf', 'duplicata': true});
      final l = lignesJournalTransactions(m);
      expect(l.length, 2);
      expect(l.map((r) => r['type']), containsAll([jfValidationDgi, jtDuplicataTicket]));
      expect(l.firstWhere((r) => r['type'] == jfValidationDgi)['dateHeure'], '2026-10-30T09:15:07');
      expect(dernierNimConnu(m), 'NIM-1');
      // Le journal fiscal est inaltérable.
      final id = journalFiscal(m).toutes.first['id'];
      expect(() => journalFiscal(m).mettreAJour(id, {'resultat': 'autre'}), throwsA(anything));
    });

    test('la relance envoie RÉELLEMENT chaque pièce en attente, compte la tentative et l’écrit au journal fiscal', () async {
      final m = magasin();
      final file = fileEnAttente(m).take(3).toList();
      expect(file, isNotEmpty);
      final ref = ReferentielEmcf.enVigueur(m.collection('referentielsEmcf').actives, parametreDateIso(aujourdhui));
      final b = await relancerFile(m, file, role: 'admin', maintenant: aujourdhui, adaptateur: ref == null ? null : AdaptateurMecefSimule(referentiel: ref));
      final journal = journalFiscal(m).toutes;
      expect(b.certifiees + b.echecs, b.envoyees);
      var comptees = 0;
      for (final f in file) {
        final apres = m.collection('factures').parId(f['id'])!;
        if (tentativesDe(apres) == tentativesDe(f) + 1) {
          comptees++;
          expect(journal.any((e) => e['facture'] == f['numero']), isTrue, reason: 'chaque envoi laisse au moins une ligne au journal fiscal');
        }
      }
      expect(comptees, b.envoyees);
    });
  });

  cas('tableau de bord : chiffre d’affaires du jour et du mois en montant imputé, compteurs FV / FA, dernier test réel (jamais « Aujourd’hui »), ventilation par groupe', (t) async {
    final m = magasin();
    final f = norm(m, 'valide').first;
    final lignes = [
      {'id': 'L001', 'designation': 'Consultation', 'quantite': 1, 'prixUnitaire': 10000, 'prixNet': 10000, 'montant': 10000, 'groupeTaxe': 'A', 'partPersonnel': 4000}
    ];
    m.collection('factures').mettreAJour(f['id'], {'date': '2026-10-30', 'montantTTC': 10000, 'partPersonnel': 4000, 'lignes': lignes, 'nimMecef': 'NIM-TEST-1'});
    final duJour = norm(m, 'valide').where((x) => '${x['date']}'.startsWith('2026-10-30')).fold<num>(0, (a, x) => a + caDe(x));
    await ouvrir(t, m, 'mecef-dashboard');
    expect(kpi(t, 'Chiffre d’affaires normalisé du jour'), money(duJour));
    expect(caDe(m.collection('factures').parId(f['id'])!), 6000, reason: 'la part du personnel n’entre pas au chiffre d’affaires');
    expect(find.text('Chiffre d’affaires normalisé du mois'), findsOneWidget);
    expect(kpi(t, 'Factures de vente (FV)'), nombre(m.collection('factures').actives.where((x) => x['proforma'] != true).length));
    expect(find.text('Avoirs (FA)'), findsOneWidget);
    expect(find.text('En erreur'), findsWidgets);
    expect(kpi(t, 'TVA rendue par la DGI'), libelleNonTransmis);
    expect(find.text('Dernière synchronisation'), findsNothing);
    expect(find.text('Aujourd’hui'), findsNothing);
    expect(find.descendant(of: find.byKey(const Key('mecef:connexion')), matching: find.text('Jamais testé')), findsWidgets);
    expect(find.descendant(of: find.byKey(const Key('mecef:ventilation-groupes')), matching: find.text('Groupe [A]')), findsOneWidget);
    expect(champsBandeau(t), contains('nim'));
    expect(find.byKey(const Key('mecef:rapport-mensuel')), findsOneWidget);
    await toucher(t, find.byKey(const Key('mecef:actualiser')));
    expect(find.text('Tableau de bord relu.'), findsOneWidget);
    expect(find.text('Écran relu le'), findsOneWidget);
  });

  cas('factures normalisées : filtres, totaux lus (TVA « non transmis »), QR décodé ou absent, « Synchroniser les en attente » refuse en nommant sans rien écrire', (t) async {
    final m = magasin();
    final f = norm(m, 'valide').first;
    m.collection('factures').mettreAJour(f['id'], {'date': '2099-01-01', 'qrCode': 'F;3202012345678;CODE-QR-1;0000000000000;20261030141502', 'codeMecefDgi': 'CODE-QR-1', 'nimMecef': 'NIM-TEST-1'});
    final numeros0 = numerosPris(m).length, attente0 = norm(m, 'en_attente').length;
    await ouvrir(t, m, 'mecef-factures');
    expect(champsBandeau(t), containsAll(['periode', 'numero', 'codeMecef', 'nim', 'typeFiscal', 'patient', 'statut', 'fiscal']));
    expect(kpi(t, 'TVA (réponse DGI)'), libelleNonTransmis);
    expect(find.text('Montant brut'), findsWidgets);
    expect(find.text('Part assureur'), findsWidgets);
    expect(find.text('Part assuré'), findsWidgets);
    expect(find.text('MONTANT HT'), findsNothing);
    expect(find.text('MONTANT BRUT'), findsOneWidget);
    expect(find.text('GROUPE DE TAXE'), findsOneWidget);
    expect(find.text('Montant HT'), findsNothing, reason: 'plus de hors taxes recalculé présenté comme officiel');
    expect(find.byKey(const Key('mecef:livre-des-ventes')), findsOneWidget);
    await toucher(t, find.byTooltip('Vérifier le QR code').first);
    expect(find.byKey(const Key('mecef:qr-contenu')), findsOneWidget);
    expect(find.text('CODE-QR-1'), findsWidgets);
    await toucher(t, find.text('Fermer').last);
    await toucher(t, find.byKey(const Key('mecef:synchroniser-attente')));
    expect(find.textContaining('MECEF_NON_CONFIGURE'), findsWidgets);
    expect(numerosPris(m).length, numeros0);
    expect(norm(m, 'en_attente').length, attente0);
  });

  cas('transmission : « Relancer tout » refuse en nommant sans appareil ; « Inspecter » montre la demande et la réponse SANS le jeton', (t) async {
    final m = magasin();
    final f = norm(m, 'en_attente').first;
    m.collection('factures').mettreAJour(f['id'], {
      'date': '2099-01-01',
      'requeteMecef': {'ifu': '3202012345678', 'entete': 'Authorization: Bearer abc.def.ghi'},
      'retransmissions': 2,
    });
    await ouvrir(t, m, 'mecef-transmission');
    expect(champsBandeau(t), containsAll(['etat', 'numero']));
    expect(find.text('STATUT HTTP'), findsWidgets);
    expect(find.text('TENTATIVES'), findsWidgets);
    await toucher(t, find.byKey(const Key('mecef:relancer-tout')));
    expect(find.textContaining('MECEF_NON_CONFIGURE'), findsWidgets);
    await toucher(t, find.byTooltip('Inspecter').first);
    final requete = find.descendant(of: find.byKey(const Key('mecef:inspecter:requete')), matching: find.byType(SelectableText));
    final texte = t.widget<SelectableText>(requete).data!;
    expect(texte, contains('[jeton masqué]'));
    expect(texte, isNot(contains('abc.def.ghi')));
    expect(find.byKey(const Key('mecef:inspecter:reponse')), findsOneWidget);
  });

  cas('avoirs : un avoir sans code est « en attente de certification », avec le code d’origine, les parts et l’auteur', (t) async {
    final m = magasin();
    final f = norm(m, 'valide').firstWhere((x) => '${x['numeroMecef'] ?? ''}'.isNotEmpty);
    m.collection('avoirs').inserer({
      'id': 'AVRTEST1',
      'reference': 'AV-TEST-0001',
      'date': '2026-10-30',
      'factureId': f['id'],
      'factureNumero': f['numero'],
      'patient': f['patient'],
      'montant': 1000,
      'motif': 'Erreur de facturation',
      'statutMecef': 'valide',
      'emisPar': 'Agent de test',
      'statut': 'actif',
    });
    await ouvrir(t, m, 'mecef-avoirs');
    expect(find.text('Pro-forma'), findsWidgets);
    expect(find.text('Certifié'), findsNothing);
    expect(find.text('Transmis'), findsNothing);
    expect(find.text('Normalisée'), findsNothing, reason: 'sans code, jamais un état de pièce certifiée');
    expect(find.text('Code MECeF d’origine'.toUpperCase()), findsOneWidget);
    expect(find.text('Part assureur annulée'.toUpperCase()), findsOneWidget);
    expect(find.text('AUTEUR'), findsOneWidget);
    expect(find.text('Agent de test'), findsWidgets);
    expect(find.byTooltip('Ticket de l’avoir'), findsWidgets);
    expect(find.byTooltip('Voir la facture d’origine'), findsWidgets);
    await toucher(t, find.byTooltip('Ticket de l’avoir').first);
    expect(find.byKey(const Key('impression:ticket')), findsOneWidget);
  });

  cas('journal : les lignes sont celles du journal fiscal et des éditions de ticket, filtrables par type', (t) async {
    final m = magasin();
    journaliserEvenementFiscal(m, type: jfValidationDgi, facture: 'FN-TEST-1', codeMecef: 'CODE-1', nim: 'NIM-1', resultat: 'validée', maintenant: DateTime(2026, 10, 30, 9, 15, 7));
    journaliserEvenementFiscal(m, type: jfRejet, facture: 'FN-TEST-2', resultat: 'MECEF_REFUS_DGI', maintenant: DateTime(2026, 10, 30, 10, 0, 0));
    // L'édition du ticket est horodatée par l'horloge du magasin : fixée ici (11:00), sinon l'heure RÉELLE de l'essai tombait dans le filtre 09:00–09:30 quand l'essai passait entre 9 h et 9 h 30.
    m.horloge = () => DateTime(2026, 10, 30, 11, 0, 0);
    m.journaliser(actionEditionTicket, 'M8', entiteEditionTicket, 'FN-TEST-1', null, {'sortie': 'impression', 'duplicata': false});
    await ouvrir(t, m, 'mecef-journal');
    expect(kpi(t, 'Transactions enregistrées'), '3');
    expect(kpi(t, 'Validations de la DGI'), '1');
    expect(kpi(t, 'Rejets'), '1');
    expect(find.textContaining('09:15:07'), findsOneWidget, reason: 'horodatage à la seconde');
    expect(champsBandeau(t), containsAll(['periode', 'heureDe', 'heureA', 'type', 'utilisateur', 'facture', 'nim']));
    expect(find.byKey(const Key('mecef:journal-pdf')), findsOneWidget);
    // Chaque champ du bandeau a son contrôleur, relié à celui de l'écran.
    Future<void> poser(String champ, String valeur) async {
      for (final x in t.widgetList<FormulaireSigh>(find.byType(FormulaireSigh))) {
        if (x.controleur.champs.any((c) => c.nom == champ)) x.controleur.poser(champ, valeur);
      }
      await t.pump(const Duration(milliseconds: 300));
      await t.pump(const Duration(milliseconds: 300));
    }

    await poser('type', jfRejet);
    expect(kpi(t, 'Transactions enregistrées'), '1');
    await poser('type', '');
    await poser('heureDe', '09:00');
    await poser('heureA', '09:30');
    expect(kpi(t, 'Transactions enregistrées'), '1');
  });

  // Décision de l'utilisateur du 10/12/2026 : la carte « Référentiel e-MCF » se modifie à l'écran ; l'enregistrement est une nouvelle version datée, tracée.
  cas('référentiel e-MCF : titre sans « DGI », « Modifier le référentiel » ajoute une entrée et enregistre une nouvelle version datée, journalisée', (t) async {
    final m = magasin();
    // Une version en vigueur à la date de l'essai (fiche d'essai, codes fictifs) : la modification part d'elle.
    m.collection(mecefCollectionReferentiel).ajouterSansJournal(const ReferentielEmcf(
      dateEffet: '2026-10-01',
      typesFacture: [EntreeEmcf('T1', libelle: 'Vente')],
      groupesTaxe: [EntreeEmcf('G1')],
      groupesAib: [],
      modesPaiement: [EntreeEmcf('M1', libelle: 'Espèces')],
      source: 'Source d’essai',
    ).toFiche(id: 'REF-ESSAI'));
    final avant = m.collection(mecefCollectionReferentiel).toutes.length;
    // Le poste mère, session d'administrateur : la configuration MECeF s'y règle (un fileul la lit).
    await ouvrirM14(t, m, 'mecef-config', horloge: aujourdhui);
    expect(find.text('Référentiel e-MCF'), findsOneWidget);
    expect(find.text('Référentiel e-MCF de la DGI'), findsNothing);
    final modifier = find.byKey(const Key('mecef:referentiel-modifier'));
    expect(modifier, findsOneWidget);
    await toucher(t, modifier);
    await t.pumpAndSettle();
    await toucher(t, find.byKey(const Key('emcf:ajouter:modesPaiement')));
    await t.pumpAndSettle();
    for (final x in t.widgetList<FormulaireSigh>(find.byType(FormulaireSigh))) {
      if (x.controleur.champs.any((c) => c.nom == 'code')) {
        x.controleur.poser('code', 'ESSAI');
        x.controleur.poser('libelle', 'Mode d’essai');
      }
    }
    await t.pump();
    await toucher(t, find.byKey(const Key('emcf:saisie:ok')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('emcf:modesPaiement:ESSAI')), findsOneWidget);
    await toucher(t, find.byKey(const Key('emcf:enregistrer')));
    await t.pumpAndSettle();
    final col = m.collection(mecefCollectionReferentiel);
    expect(col.toutes.length, avant + 1, reason: 'une nouvelle fiche datée : la version d’avant reste');
    final enVigueur = ReferentielEmcf.enVigueur(col.actives, parametreDateIso(aujourdhui))!;
    expect(enVigueur.codesModesPaiement, contains('ESSAI'));
    expect(m.collection('audit').toutes.any((a) => a['action'] == 'Référentiel e-MCF : nouvelle version'), isTrue, reason: 'RG-12');
    await t.pump(const Duration(seconds: 10));
  });

  cas('boîtier de ce poste : état lu (jamais testé), ticket de test NON fiscal, changement de NIM réservé et écrit au journal fiscal', (t) async {
    final m = magasin();
    await ouvrir(t, m, 'mecef-boitier');
    final carte = find.byKey(const Key('mecef:boitier-poste'));
    expect(carte, findsOneWidget);
    expect(find.descendant(of: carte, matching: find.text('Jamais testé')), findsWidgets);
    expect(find.descendant(of: carte, matching: find.text('non rendu par le dispositif')), findsOneWidget);
    await toucher(t, find.byKey(const Key('mecef:ticket-test')));
    expect(find.byKey(const Key('impression:ticket')), findsOneWidget);
    expect(find.textContaining(mentionTicketTest), findsWidgets);
    expect(find.textContaining('CODE MECeF/DGI'), findsNothing, reason: 'un ticket de test ne porte aucun bloc fiscal');
    await toucher(t, find.text('Fermer').last);
    await toucher(t, find.byKey(const Key('mecef:nim-changer')));
    await t.enterText(find.descendant(of: find.byKey(const Key('kit:champ:nim')), matching: find.byType(TextField)), 'NIM-NEUF-9');
    await t.enterText(find.descendant(of: find.byKey(const Key('kit:champ:motif')), matching: find.byType(TextField)), 'Remplacement du boîtier');
    await toucher(t, find.byKey(const Key('mecef:nim-enregistrer')));
    final ev = journalFiscal(m).toutes.where((e) => e['type'] == jfChangementNim).toList();
    expect(ev.length, 1);
    expect(ev.single['nim'], 'NIM-NEUF-9');
    expect(dernierNimConnu(m), 'NIM-NEUF-9');
  });

  cas('boîtier de ce poste : sans le geste réservé à l’administrateur, « Changer le NIM » est absent', (t) async {
    await ouvrir(t, magasin(), 'mecef-boitier', role: 'caissier');
    if (find.byKey(const Key('mecef:boitier-poste')).evaluate().isNotEmpty) {
      expect(find.byKey(const Key('mecef:nim-changer')), findsNothing);
    }
  });

  cas('configuration fiscale : les onglets, les contrôles dans leur état réel, la correspondance des groupes de taxe et l’aperçu « EXEMPLE »', (t) async {
    final m = magasin();
    await ouvrir(t, m, 'mecef-config');
    for (final o in ['Dispositif', 'Identité & en-tête', 'API', 'Groupes de taxe', 'Aperçu du ticket']) {
      expect(find.text(o), findsWidgets, reason: o);
    }
    expect(find.text('Contrôles automatiques à l’émission'), findsNothing);
    expect(find.byKey(const Key('mecef:controles')), findsOneWidget);
    expect(find.textContaining('Le prototype simule'), findsNothing);
    expect(find.text('Mode de transmission'), findsNothing);
    await toucher(t, find.text('Identité & en-tête'));
    expect(find.byKey(const Key('mecef:onglet-identite')), findsOneWidget);
    expect(find.byKey(const Key('mecef:identite-modifier')), findsOneWidget);
    await toucher(t, find.text('API'));
    expect(find.byKey(const Key('mecef:onglet-api')), findsOneWidget);
    expect(find.byKey(const Key('mecef:nims-aucun')), findsOneWidget);
    expect(find.byKey(const Key('mecef:emecef:jeton-etat')), findsOneWidget, reason: 'le jeton reste masqué');
    await toucher(t, find.text('Groupes de taxe'));
    expect(find.byKey(const Key('mecef:onglet-groupes')), findsOneWidget);
    // Décision du 10/12/2026 : ni « DGI » ni « expert-comptable » dans une mention « à valider ».
    expect(find.text('À valider'), findsWidgets);
    expect(find.textContaining('avec la DGI'), findsNothing);
    await toucher(t, find.text('Aperçu du ticket'));
    await toucher(t, find.byKey(const Key('mecef:ticket-previsualiser')));
    expect(find.byKey(const Key('impression:ticket')), findsOneWidget);
    expect(find.textContaining(mentionTicketExemple), findsWidgets);
  });
}
