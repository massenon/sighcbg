import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show codeTicketModerateurReporte, porteeCascadeDefaut;
import 'package:sigh_poste/donnees/parcours_caisse.dart' show RefusCaisse, encaisserFacture;
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/session_caisse_poste.dart';
import 'package:sigh_poste/impression/apercu.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';

import 'aide_polices.dart';
import 'aide_recap_encaissement.dart';

/// LA CAISSE ET LA CASCADE DES TAUX (Direction, 06/12/2026) : le tableau récapitulatif par ligne (Prestation, Service, Montant brut, Règle appliquée, Taux, Part assurance, Part patient),
/// la ligne FIGÉE à l'encaissement et le numéro de bon exigé par la convention. Le moteur est éprouvé par les vecteurs du domaine (`cascade_prise_en_charge_test.dart`) ; ici, l'ÉCRAN.
final donnees = DonneesNavigation.depuisDossier();
final aujourdhui = DateTime(2026, 10, 30);
num n(Object? v) => v is num ? v : (num.tryParse('${v ?? ''}') ?? 0);

/// Le patient assuré du jeu que l'essai de la facturation emploie déjà (`m8_facturation_test.dart`) : sa convention couvre la consultation à 80 %, plafonnée à 5 000 par acte.
const assure = 'PAT0008';

Magasin magasin() {
  final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
  final p = m.collection('patients').parId(assure)!;
  m.collection('garanties').inserer({
    'id': 'GAR-T',
    'souscripteurId': p['souscripteurId'],
    'assureur': p['assureur'],
    'categorie': 'consultation',
    'libelle': 'Consultation',
    'taux': 80,
    'plafond': 5000,
    'unitePlafond': 'acte',
    'statut': 'actif'
  });
  m.collection('patients').mettreAJour(assure, {'carteExpiration': '2099-12-31'});
  return m;
}

String nomDe(Magasin m, String id) {
  final p = m.collection('patients').parId(id)!;
  return '${p['nom']} ${p['prenom']}';
}

Future<void> ouvrir(WidgetTester t, Magasin m) async {
  t.view.physicalSize = const Size(1600, 1100);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(
      key: UniqueKey(),
      donnees: donnees,
      config: const ConfigPoste(mode: ModePoste.fileul, role: 'admin'),
      ecranInitial: 'm8-facturation',
      magasin: m,
      horloge: () => aujourdhui));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> toucher(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
  await t.tap(f);
  await t.pump(const Duration(milliseconds: 300));
  await confirmerRecapSiOuvert(t, f);
}

Future<void> choisir(WidgetTester t, String courant, String cible) async {
  await toucher(t, find.text(courant).first);
  if (find.text(cible).evaluate().isEmpty) {
    await t.enterText(find.byType(TextField).last, cible);
    await t.pump(const Duration(milliseconds: 200));
  }
  await toucher(t, find.text(cible).last);
}

Future<void> saisir(WidgetTester t, String champ, String valeur) async {
  final f = find.descendant(of: find.byKey(Key('kit:champ:$champ')), matching: find.byType(TextField));
  await t.ensureVisible(f);
  await t.enterText(f, valeur);
  await t.pump();
}

Future<void> ajouterLibre(WidgetTester t, String libelle, String prix) async {
  await choisir(t, 'Acte / consultation', 'Ligne libre');
  await saisir(t, 'designation', libelle);
  await saisir(t, 'prix', prix);
  await saisir(t, 'quantite', '1');
  await toucher(t, find.widgetWithText(BoutonSigh, 'Ajouter'));
}

/// Le patient assuré est choisi dans la liste (l'écran s'ouvre sur le premier dossier par code).
Future<void> choisirAssure(WidgetTester t, Magasin m) async {
  final premier = (m.collection('patients').actives.toList()..sort((a, b) => '${a['code']}'.compareTo('${b['code']}'))).first;
  await choisir(t, '${premier['nom']} ${premier['prenom']}', nomDe(m, assure));
}

/// Les textes du récapitulatif de prise en charge, dans l'ordre de lecture.
List<String> recap(WidgetTester t) => [
      for (final w in t.widgetList<Text>(find.descendant(of: find.byKey(const Key('pec:recapitulatif')), matching: find.byType(Text))))
        (w.data ?? '').replaceAll(' ', ' ').replaceAll(' ', ' ')
    ];

void cas(String nom, Future<void> Function(WidgetTester) corps) => testWidgets(nom, (t) async {
      await corps(t);
      await t.pump(const Duration(seconds: 15));
    });

void main() {
  setUpAll(() => SessionCaissePoste.desactiveEnEssai = true);
  setUpAll(chargerPolices);
  setUp(() => ImpressionPoste.enregistrer = (pdf, nom) async => '/faux/$nom.pdf');
  tearDown(ToastsSigh.viderPourTests);

  cas('patient assuré : le récapitulatif par ligne porte la colonne « Règle appliquée », le taux, les deux parts et le total', (t) async {
    final m = magasin();
    await ouvrir(t, m);
    await choisirAssure(t, m);
    // Une consultation du catalogue (famille couverte à 80 %) puis une ligne libre (aucune règle ne la vise).
    await toucher(t, find.widgetWithText(BoutonSigh, 'Ajouter'));
    await ajouterLibre(t, 'Certificat hors convention', '2000');
    expect(find.byKey(const Key('pec:recapitulatif')), findsOneWidget);
    final lus = recap(t);
    for (final entete in ['Prestation', 'Service', 'Montant brut', 'Règle appliquée', 'Taux', 'Part assurance', 'Part patient', 'Total']) {
      expect(lus, contains(entete), reason: entete);
    }
    expect(lus, contains('Famille de prestation : Consultation'), reason: 'le niveau de la cascade qui a donné le taux');
    expect(lus, contains('80 %'));
    expect(lus.where((x) => x.startsWith('Aucune garantie pour la catégorie')), isNotEmpty, reason: 'la ligne non couverte dit pourquoi');
    expect(lus, contains('Certificat hors convention'));
  });

  cas('l’encaissement FIGE la ligne (règle, taux, parts) et la caisse n’encaisse que la part patient', (t) async {
    final m = magasin();
    await ouvrir(t, m);
    await choisirAssure(t, m);
    await toucher(t, find.widgetWithText(BoutonSigh, 'Ajouter'));
    await toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer et encaisser'));
    final f = m.collection('factures').actives.first;
    final l = ((f['lignes'] as List).first as Map).cast<String, Object?>();
    expect(l['regle'], 'categorie');
    expect(l['regleNiveau'], 2);
    expect(l['regleLibelle'], 'Famille de prestation : Consultation');
    expect(l['taux'], 80);
    expect(l['garantieId'], 'GAR-T');
    expect(n(l['partAssureur']) + n(l['partPatient']), n(l['montant']));
    expect(n(f['partAssurance']), greaterThan(0));
    expect(n(f['montantPaye']), n(f['partPatient']), reason: 'le caissier n’encaisse que la part patient');
    expect(n(f['baseMecef']), n(f['montantTTC']), reason: 'MECeF normalise la facture ENTIÈRE (Direction, 06/12/2026), part de l’assureur comprise');
    expect(f['souscripteurId'], m.collection('patients').parId(assure)!['souscripteurId']);
    // Le barème change APRÈS : la pièce émise ne bouge pas.
    final avant = '${f['lignes']}';
    m.collection('garanties').inserer({
      'souscripteurId': f['souscripteurId'],
      'assureur': f['assureur'],
      'categorie': 'consultation',
      'libelle': 'Consultation',
      'taux': 10,
      'plafond': null,
      'dateEffet': '2026-11-15',
      'version': 2,
      'statut': 'actif'
    });
    expect('${m.collection('factures').parId(f['id'])!['lignes']}', avant);
  });

  cas('niveau 5 : le taux par défaut du contrat couvre la ligne qu’aucune règle plus précise ne vise, et l’écran le dit', (t) async {
    final m = magasin();
    final p = m.collection('patients').parId(assure)!;
    m.collection('garanties').inserer({
      'id': 'GAR-D',
      'souscripteurId': p['souscripteurId'],
      'assureur': p['assureur'],
      'categorie': porteeCascadeDefaut,
      'libelle': 'Taux par défaut du contrat',
      'taux': 60,
      'plafond': null,
      'statut': 'actif'
    });
    await ouvrir(t, m);
    await choisirAssure(t, m);
    await ajouterLibre(t, 'Prestation diverse', '1000');
    final lus = recap(t);
    expect(lus, contains('Taux par défaut du contrat'));
    expect(lus, contains('60 %'));
  });

  cas('patient non assuré : aucun récapitulatif de prise en charge, aucun champ de bon', (t) async {
    final m = magasin();
    await ouvrir(t, m);
    await ajouterLibre(t, 'Soin', '1000');
    expect(find.byKey(const Key('pec:recapitulatif')), findsNothing);
    expect(find.byKey(const Key('pec:bon')), findsNothing);
  });

  cas('bon de prise en charge EXIGÉ par la convention : refus nommé sans numéro, puis la pièce et sa ligne le portent', (t) async {
    final m = magasin();
    final p = m.collection('patients').parId(assure)!;
    final compagnie = m.collection('assureurs').actives.firstWhere((a) => a['code'] == p['assureur']);
    m.collection('assureurs').mettreAJour(compagnie['id'], {'bonExige': true});
    final avant = m.collection('factures').actives.length;
    await ouvrir(t, m);
    await choisirAssure(t, m);
    await toucher(t, find.widgetWithText(BoutonSigh, 'Ajouter'));
    expect(find.byKey(const Key('pec:bon-exige')), findsOneWidget);
    await toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer et encaisser'));
    expect(m.collection('factures').actives.length, avant, reason: 'rien n’est écrit sans le bon');
    expect(find.textContaining('BON_PRISE_EN_CHARGE_REQUIS'), findsOneWidget);
    await t.pump(const Duration(seconds: 13));
    await saisir(t, 'bon', 'BPC-0042');
    await toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer et encaisser'));
    expect(m.collection('factures').actives.length, avant + 1);
    final f = m.collection('factures').actives.first;
    expect(f['bonPriseEnCharge'], 'BPC-0042');
    expect(((f['lignes'] as List).first as Map)['bonPriseEnCharge'], 'BPC-0042');
  });
  cas('l’encadré « Rappels » a disparu de l’écran de facturation', (t) async {
    await ouvrir(t, magasin());
    expect(find.text('Rappels'), findsNothing);
    expect(find.text('Médicaments au prix d’achat, sans marge.'), findsNothing);
    expect(find.text('Prise en charge uniquement si la carte est valide.'), findsNothing);
  });

  /// Une assurance COMPLÉMENTAIRE (rang 2) pour le patient assuré : une autre compagnie du jeu, son souscripteur d'essai, la consultation couverte à 50 % du ticket modérateur.
  Magasin magasinDouble() {
    final m = magasin();
    final p = m.collection('patients').parId(assure)!;
    final autre = m.collection('assureurs').actives.firstWhere((a) => a['code'] != p['assureur']);
    m.collection('souscripteurs').inserer({'id': 'SOU-MUT', 'nom': 'Mutuelle d’essai', 'assureur': autre['code'], 'assureurNom': autre['nom'], 'police': 'MUT/ESSAI', 'statut': 'actif'});
    m.collection('garanties').inserer(
        {'id': 'GAR-M', 'souscripteurId': 'SOU-MUT', 'assureur': autre['code'], 'categorie': 'consultation', 'libelle': 'Consultation', 'taux': 50, 'plafond': null, 'statut': 'actif'});
    m.collection('couverturesAssurance').inserer({
      'id': 'COU-MUT',
      'patientId': assure,
      'rang': 2,
      'assureur': autre['code'],
      'assureurNom': autre['nom'],
      'souscripteurId': 'SOU-MUT',
      'carteExpiration': '2099-12-31',
      'debut': '2026-01-01',
      'fin': null,
      'statut': 'actif'
    });
    return m;
  }

  cas('double assurance : deux factures CHAÎNÉES, le patient ne règle que le reste final sur la n°2, et le ticket modérateur ne s’encaisse pas sur la n°1', (t) async {
    final m = magasinDouble();
    final avant = m.collection('factures').actives.length;
    await ouvrir(t, m);
    await choisirAssure(t, m);
    await toucher(t, find.widgetWithText(BoutonSigh, 'Ajouter'));
    expect(find.byKey(const Key('pec:chaine')), findsOneWidget);
    expect(find.text('Part assurance complémentaire'), findsOneWidget);
    await toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer et encaisser'));
    expect(m.collection('factures').actives.length, avant + 2);
    final nouvelles = m.collection('factures').actives.take(2).toList();
    final f2 = nouvelles.firstWhere((f) => f['rangAssurance'] == 2);
    final f1 = nouvelles.firstWhere((f) => f['rangAssurance'] == 1);
    expect(f2['factureParenteId'], f1['id']);
    expect(f1['factureComplementaireId'], f2['id']);
    expect(n(f1['partPatient']), 0);
    expect(n(f1['montantPaye']), 0);
    expect(n(f2['montantTTC']), n(f1['ticketModerateur']), reason: 'la base de la n°2 est le ticket modérateur');
    expect(n(f2['partAssurance']), n(f1['ticketModerateur']) / 2);
    expect(n(f2['montantPaye']), n(f2['partPatient']), reason: 'le caissier encaisse le reste final');
    expect(f2['assureur'], isNot(f1['assureur']), reason: 'chaque facture part au bordereau de SA compagnie');
    expect(n(f1['partAssurance']) + n(f2['partAssurance']) + n(f2['partPatient']), n(f1['montantTTC']), reason: 'aucun franc perdu');
    // Encaisser le ticket modérateur sur la facture n°1 : refus nommé.
    expect(() => encaisserFacture(m, '${f1['id']}', montant: 100, mode: 'especes', maintenant: aujourdhui),
        throwsA(isA<RefusCaisse>().having((r) => r.code, 'code', codeTicketModerateurReporte)));
  });

  cas('paiement en plusieurs modes : la modale reprend le bloc des versements de la caisse et valide quand la somme égale la part du patient', (t) async {
    final m = magasin();
    final avant = m.collection('factures').actives.length;
    await ouvrir(t, m);
    await ajouterLibre(t, 'Soin', '3000');
    // Utilisateur, 09/12/2026 : « Régler en plusieurs modes » est dans la fenêtre du récapitulatif.
    await toucherDepuisRecap(t, 'recap:plusieurs-modes');
    expect(find.text('Règlement en plusieurs modes'), findsOneWidget);
    expect(find.text('RESTE À RÉPARTIR'), findsOneWidget);
    expect(find.textContaining('hèque'), findsNothing, reason: 'pas de chèque au guichet d’un patient');
    expect(find.textContaining('irement'), findsNothing, reason: 'pas de virement au guichet d’un patient');
    // Un premier versement de 1 000, puis le reste (2 000) d'un geste à la validation.
    await saisir(t, 'versement_montant', '1000');
    await toucher(t, find.widgetWithText(BoutonSigh, 'Ajouter un versement'));
    expect(find.byKey(const Key('versements:ligne:0')), findsOneWidget);
    await toucher(t, find.byKey(const Key('multi:valider')));
    expect(m.collection('factures').actives.length, avant + 1);
    final f = m.collection('factures').actives.first;
    expect(n(f['montantPaye']), 3000);
    expect(n(f['reliquat']), 0);
    final versements = m.collection('versements').actives.where((v) => v['factureId'] == f['id']).toList();
    expect(versements.length, 2);
    expect(versements.fold<num>(0, (a, v) => a + n(v['montant'])), 3000);
  });
}
