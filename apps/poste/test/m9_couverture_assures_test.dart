import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/parametres_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/migration_droits_accueil.dart';
import 'package:sigh_poste/donnees/service_droits.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/mere/activation.dart';
import 'package:sigh_poste/modules/m1/patients.dart' show sansNomCompagnie;

import 'activation_test.dart' show FauxService;
import 'aide_polices.dart';
import 'm9_aide.dart';

/// DEMANDES DE LA DIRECTION DU 08/12/2026 :
///  - la couverture d'assurance QUITTE la page « Ouvrir un dossier patient » et se gère à « Assurés et cartes » (M9) : « Ajouter », « Modifier », « Archiver » (RG-14) ;
///    mêmes champs, mêmes règles, mêmes données (historique `couverturesAssurance`, fiche du dossier), donc la cascade de la caisse s'applique à la couverture ajoutée ;
///  - la catégorie de produit « Autre » s'ajoute à la liste « Catégorie » du produit.
void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  Finder champCle(String nom) => find.byKey(Key('kit:champ:$nom'));

  Future<void> rechercher(WidgetTester t, String texte) async {
    await t.enterText(find.byKey(const Key('kit:tableau-recherche')).first, texte);
    await t.pump(const Duration(milliseconds: 400));
  }

  /// Un dossier SANS couverture du jeu, rattaché à un souscripteur dont la convention porte un taux par défaut de 80 % (la cascade de la caisse s'appliquera).
  ({Magasin m, Fiche p}) preparer() {
    final m = magasin();
    final sous = m.collection('souscripteurs').actives.firstWhere((s) => s['assureur'] == 'NSIA');
    m.collection('garanties').inserer({
      'souscripteurId': sous['id'],
      'assureur': 'NSIA',
      'categorie': porteeCascadeDefaut,
      'libelle': 'Taux par défaut du contrat',
      'taux': 80,
    }, prefixe: 'GAR');
    final p = m.collection('patients').actives.firstWhere((x) => !patVrai(x['assureur']));
    m.collection('patients').mettreAJour(p['id'], {'souscripteurId': sous['id']});
    return (m: m, p: m.collection('patients').parId(p['id'])!);
  }

  Future<void> ajouter(WidgetTester t, Fiche p) async {
    await toucher(t, find.byKey(const Key('assures:ajouter')));
    expect(find.text('Ajouter une couverture'), findsWidgets);
    await choisir(t, 'patientId', '${p['nom']} ${p['prenom']} — ${p['code']}');
    await choisir(t, 'assureur', 'NSIA ASSURANCE');
    await saisir(t, 'numeroPolice', 'NSIA/AJOUT/0001');
    await saisir(t, 'matricule', 'MAT-AJOUT');
    // Le sélecteur s'ouvre sur le mois de l'horloge du SYSTÈME (champ vide) : le 28 existe dans tous les mois ; la date choisie est postérieure au 16/08/2026 de l'essai.
    await dater(t, 'carteExpiration', 28);
    await toucher(t, find.byKey(const Key('couverture:ajouter')));
  }

  cas('« Autre » figure dans la liste « Catégorie » du nouveau produit', (t) async {
    expect([for (final c in categoriesProduit) c.id], contains('autre'));
    await ouvrir(t, magasin(), 'm6-produits');
    await toucher(t, find.text('Nouveau'));
    await choisir(t, 'categorie', 'Autre');
    expect(find.descendant(of: champCle('categorie'), matching: find.text('Autre')), findsOneWidget);
  });

  cas('la page « Ouvrir un dossier patient » ne porte plus la section couverture ; le dossier s’ouvre sans couverture (payant intégral)', (t) async {
    final m = magasin();
    final avant = m.collection('couverturesAssurance').toutes.length;
    await ouvrir(t, m, 'm1-patient-nouveau');
    for (final nom in ['assureur', 'numeroPolice', 'matricule', 'couvertureDebut', 'tauxConvention', 'carteExpiration', 'assureur2', 'numeroPolice2', 'carteExpiration2']) {
      expect(champCle(nom), findsNothing, reason: nom);
    }
    expect(find.text('Compagnie d’assurance'), findsNothing);
    expect(find.text('Identité et coordonnées'), findsOneWidget);
    // La création elle-même est couverte par les essais de M1 (m1_test.dart, « Nouveau » conduit à la page d'ouverture…) : elle n'écrit plus aucune couverture.
    expect(m.collection('couverturesAssurance').toutes.length, avant, reason: 'aucune couverture n’est écrite par la page d’ouverture');
    final sans = m.collection('patients').actives.firstWhere((x) => !patVrai(x['assureur']));
    final r = repartir(patient: sans, lignes: const [{'libelle': 'Consultation', 'categorie': 'consultation', 'montant': 10000}], date: '2026-08-16');
    expect(r.partPatient, 10000, reason: 'sans couverture, le patient paie l’intégralité');
  });

  cas('Assurés et cartes : Ajouter, puis Modifier, puis Archiver une couverture (RG-14 : rien n’est effacé)', (t) async {
    final (:m, :p) = preparer();
    await ouvrir(t, m, 'm9-assures');
    await ajouter(t, p);
    final cou = m.collection('couverturesAssurance');
    final ajoutee = cou.actives.firstWhere((x) => x['patientId'] == p['id']);
    expect(ajoutee['assureur'], 'NSIA');
    expect(ajoutee['numeroPolice'], 'NSIA/AJOUT/0001');
    expect(ajoutee['matricule'], 'MAT-AJOUT');
    final expiration = '${ajoutee['carteExpiration']}';
    expect(expiration.compareTo('2026-08-16') >= 0, isTrue, reason: expiration);
    expect(ajoutee['souscripteurId'], p['souscripteurId']);
    expect(ajoutee['fin'], isNull);
    final apres = m.collection('patients').parId(p['id'])!;
    expect(apres['assureur'], 'NSIA');
    expect(apres['assureurNom'], 'NSIA ASSURANCE');
    expect(apres['numeroPolice'], 'NSIA/AJOUT/0001');
    expect(apres['carteExpiration'], expiration);

    // MODIFIER : une saisie corrigée (police, matricule) ; la compagnie ne change pas ici.
    await t.pump(const Duration(seconds: 8));
    await rechercher(t, '${p['code']}');
    await toucher(t, find.byTooltip('Modifier la couverture').first);
    expect(find.text('Modifier la couverture'), findsWidgets);
    await saisir(t, 'numeroPolice', 'NSIA/CORR/0002');
    await saisir(t, 'matricule', 'MAT-CORR');
    await toucher(t, find.byKey(const Key('couverture:modifier')));
    // ADAPTÉ (10/12/2026) : après une correction, les factures déjà émises depuis la date d'effet dont les parts changent sont PROPOSÉES à la régularisation ; rien
    // n'est fait sans confirmation : on ferme la liste.
    await t.pump(const Duration(milliseconds: 300));
    if (find.byKey(const Key('regularisation:liste')).evaluate().isNotEmpty) {
      await toucher(t, find.widgetWithText(BoutonSigh, 'Fermer').last);
      await t.pumpAndSettle();
    }
    expect(cou.parId(ajoutee['id'])!['numeroPolice'], 'NSIA/CORR/0002');
    expect(cou.parId(ajoutee['id'])!['matricule'], 'MAT-CORR');
    expect(m.collection('patients').parId(p['id'])!['numeroPolice'], 'NSIA/CORR/0002');
    expect(m.collection('patients').parId(p['id'])!['assureur'], 'NSIA');

    // ARCHIVER : la couverture est archivée (pas effacée), le dossier redevient non assuré.
    await t.pump(const Duration(seconds: 8));
    await rechercher(t, '${p['code']}');
    await toucher(t, find.byTooltip('Archiver la couverture').first);
    await t.pumpAndSettle();
    await toucher(t, find.widgetWithText(BoutonSigh, 'Archiver').last);
    await t.pumpAndSettle();
    expect(cou.parId(ajoutee['id'])!['statut'], 'archive', reason: 'archivée, jamais supprimée');
    expect(patVrai(m.collection('patients').parId(p['id'])!['assureur']), isFalse);
  });

  cas('une couverture qui a déjà servi à une facture ne s’archive pas : refus nommé, rien n’est écrit', (t) async {
    final m = magasin();
    final f = assFacturesAssurance(m.collection('factures').actives).firstWhere((f) => (num.tryParse('${f['partAssurance'] ?? 0}') ?? 0) > 0 && m.collection('patients').parId(f['patientId']) != null);
    final p = m.collection('patients').parId(f['patientId'])!;
    await ouvrir(t, m, 'm9-assures');
    await rechercher(t, '${p['code']}');
    await toucher(t, find.byTooltip('Archiver la couverture').first);
    await t.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('COUVERTURE_DEJA_FACTUREE'), findsWidgets);
    expect(m.collection('patients').parId(p['id'])!['assureur'], p['assureur']);
    await t.pump(const Duration(seconds: 13)); // le message du refus reste 12 s
  });

  cas('une couverture DÉJÀ facturée se corrige (datée, tracée, factures inchangées) ; seul son archivage est refusé', (t) async {
    final m = magasin();
    final f = assFacturesAssurance(m.collection('factures').actives).firstWhere((f) => (num.tryParse('${f['partAssurance'] ?? 0}') ?? 0) > 0 && m.collection('patients').parId(f['patientId']) != null);
    final p = m.collection('patients').parId(f['patientId'])!;
    final avantFacture = {...f};
    await ouvrir(t, m, 'm9-assures');
    await rechercher(t, '${p['code']}');
    await toucher(t, find.byTooltip('Modifier la couverture').first);
    await saisir(t, 'matricule', 'MAT-CORRIGE');
    await saisir(t, 'numeroPolice', 'POL/CORRIGEE/1');
    await toucher(t, find.byKey(const Key('couverture:modifier')));
    expect(find.textContaining('COUVERTURE_DEJA_FACTUREE'), findsNothing);
    final c1 = assCouvertureEnCours(p['id'], m.collection('couverturesAssurance').actives)!;
    expect(c1['matricule'], 'MAT-CORRIGE');
    expect(m.collection('patients').parId(p['id'])!['numeroPolice'], 'POL/CORRIGEE/1');
    final corrections = c1['corrections'] as List? ?? const [];
    expect(corrections, isNotEmpty, reason: 'la correction est datée et garde l’état d’avant');
    expect((corrections.last as Map)['le'], isNotNull);
    expect(m.collection('audit').toutes.any((a) => a['action'] == 'Correction d’une couverture'), isTrue);
    expect(m.collection('factures').parId(f['id']), avantFacture, reason: 'les factures émises ne changent pas');
    await t.pump(const Duration(seconds: 8));
  });

  cas('l’accueil (et la caisse) ajoutent, modifient et archivent les couvertures à « Assurés et cartes »', (t) async {
    for (final role in ['reception', 'caissier']) {
      await ouvrir(t, magasin(), 'm9-assures', role: role);
      expect(find.byKey(const Key('assures:ajouter')), findsOneWidget, reason: role);
      expect(find.byTooltip('Modifier la couverture'), findsWidgets, reason: role);
      expect(find.byTooltip('Archiver la couverture'), findsWidgets, reason: role);
    }
  });

  cas('« Modifier le dossier » ne porte plus la section couverture ; le nom de la compagnie rangé n’est pas réécrit', (t) async {
    final m = magasin();
    await ouvrir(t, m, 'm1-patient-profil');
    await toucher(t, find.text('Modifier le dossier'));
    for (final nom in ['assureur', 'numeroPolice', 'matricule', 'tauxConvention', 'carteExpiration']) {
      expect(champCle(nom), findsNothing, reason: nom);
    }
    expect(sansNomCompagnie({'nom': 'X', 'assureurNom': null}, {'nom': 'X'}).containsKey('assureurNom'), isFalse);
    expect(sansNomCompagnie({'assureurNom': 'NSIA ASSURANCE'}, {'assureur': 'NSIA'})['assureurNom'], 'NSIA ASSURANCE');
  });

  group('migration des droits de l’accueil (mise à jour du logiciel)', () {
    Fiche accueil(Magasin m) => m.collection('rbac').toutes.firstWhere((f) => f['role'] == 'reception');
    Map ecrans(Magasin m) => (accueil(m)['droitsEcrans'] as Map?) ?? const {};
    /// Un poste installé AVANT la décision : sa fiche de l'accueil ne porte pas la surcharge (écrite telle quelle, sans décision, comme le jeu d'alors).
    Magasin ancienPoste() {
      final m = magasin();
      final e = {...ecrans(m)}..remove('m9-assures');
      m.collection('rbac').mettreAJour(accueil(m)['id'], {'droitsEcrans': e}, journaliser: false);
      ServiceDroits.de(m).fileulRattache = () => false;
      return m;
    }

    test('posée UNE fois sur un poste déjà installé, par une décision journalisée de « mise à jour du logiciel »', () {
      final m = ancienPoste();
      expect(migrerDroitsAccueilAssures(m), 'posee');
      expect(ecrans(m)['m9-assures'], {'voir': true, 'editer': true, 'annuler': false});
      final d = m.collection(drCollectionDecisions).toutes.where((d) => d['role'] == 'reception').toList();
      expect(d, hasLength(1));
      expect(d.single['auteur'], auteurMiseAJourLogiciel);
      expect(m.collection('audit').toutes.any((a) => '${a['action']}'.contains('« Assurés et cartes » ouvert à l’accueil')), isTrue);
      expect(migrerDroitsAccueilAssures(m), 'deja', reason: 'jamais deux fois');
      expect(m.collection(drCollectionDecisions).toutes.where((d) => d['role'] == 'reception'), hasLength(1));
    });

    test('retirée ensuite par l’administrateur : la migration ne la repose JAMAIS', () {
      final m = ancienPoste();
      migrerDroitsAccueilAssures(m);
      final e = {...ecrans(m)}..remove('m9-assures');
      ServiceDroits.de(m).decider(role: 'reception', valeurs: {'droitsEcrans': e}, journal: 'Retrait', motif: 'Décision de l’administrateur');
      expect(ecrans(m)['m9-assures'], isNull);
      expect(migrerDroitsAccueilAssures(m), 'deja');
      expect(ecrans(m)['m9-assures'], isNull, reason: 'le choix de l’administrateur fait foi');
    });

    test('sans effet sur une base neuve dont la fiche porte déjà la surcharge', () {
      final m = magasin();
      ServiceDroits.de(m).fileulRattache = () => false;
      final avant = {...ecrans(m)};
      expect(avant['m9-assures'], isNotNull);
      expect(migrerDroitsAccueilAssures(m), 'deja');
      expect(ecrans(m), avant);
      expect(m.collection(drCollectionDecisions).toutes.where((d) => d['role'] == 'reception'), isEmpty);
    });
  });

  cas('droits : « Ajouter », « Modifier » et « Archiver » sont ABSENTS sans le droit d’écrire', (t) async {
    await ouvrir(t, magasin(), 'm9-assures', role: 'direction');
    expect(find.byKey(const Key('assures:ajouter')), findsNothing);
    expect(find.byTooltip('Modifier la couverture'), findsNothing);
    expect(find.byTooltip('Archiver la couverture'), findsNothing);
  });

  cas('facturation : la couverture ajoutée à « Assurés et cartes » porte la cascade de la convention (80 % par défaut)', (t) async {
    final (:m, :p) = preparer();
    await ouvrir(t, m, 'm9-assures');
    await ajouter(t, p);
    final patient = m.collection('patients').parId(p['id'])!;
    final r = repartir(
        patient: patient,
        lignes: const [{'libelle': 'Consultation de médecine générale', 'categorie': 'consultation', 'montant': 10000}],
        date: '2026-08-16',
        couvertures: m.collection('couverturesAssurance').actives,
        souscripteurs: m.collection('souscripteurs').actives,
        garanties: m.collection('garanties').actives);
    expect(r.carteValide, isTrue);
    expect(r.assureur, 'NSIA');
    expect(r.couvertureId, isNotNull, reason: 'la facture pointe vers la couverture écrite à l’historique');
    expect(r.partAssureur, 8000);
    expect(r.partPatient, 2000);
  });

  // --- Demandes complémentaires du 08/12/2026 ----------------------------------------------------------------------------------------------

  cas('ouverture du dossier : coordonnées et éléments médicaux sur deux lignes, aide du consentement retirée, traitement en cours à l’éditeur riche', (t) async {
    await ouvrir(t, magasin(), 'm1-patient-nouveau');
    double y(String nom) => t.getTopLeft(champCle(nom)).dy;
    expect(y('personneAPrevenir'), y('adresse'), reason: 'Adresse et Personne à prévenir sur la même ligne');
    expect(y('consentementSms'), y('telephonePersonneAPrevenir'), reason: 'Téléphone de la personne à prévenir et Consentement aux SMS sur la même ligne');
    expect(y('antecedentsAutres'), y('antecedents'));
    expect(y('allergies'), y('maladiesChroniques'));
    expect(find.textContaining('Rappels de rendez-vous et vœux'), findsNothing);
    expect(find.descendant(of: champCle('traitementEnCours'), matching: find.byType(EditeurTexteRiche)), findsOneWidget);
  });

  cas('répertoire des ambulances : plus de bouton « Ouvrir les importations » ; « Importer » dans la barre du tableau ouvre la fenêtre d’import', (t) async {
    await ouvrir(t, magasin(), 'm13-repertoire-ambulances');
    expect(find.text('Ouvrir les importations'), findsNothing);
    final bouton = find.byKey(const Key('importer-ambulances'));
    expect(bouton, findsOneWidget);
    await toucher(t, bouton);
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('Importation du répertoire des ambulances'), findsWidgets);
  });

  cas('Tarifs et prix : Famille, Secteur, En vigueur depuis et Version sont masquées à l’ouverture', (t) async {
    await ouvrir(t, magasin(), 'cfg-tarifs');
    for (final x in ['En vigueur depuis', 'Version', 'Secteur']) {
      expect(find.descendant(of: find.byKey(const Key('kit:tableau-table')), matching: find.text(x)), findsNothing, reason: x);
    }
  });

  test('taille d’affichage : 90 % pour un poste dont le fichier n’a jamais porté de réglage ; un réglage choisi est gardé', () {
    expect(zoomAffichageGraine, 0.9);
    expect(ParametresPoste.depuisJson({'uuid_poste': 'u', 'mode': 'fileul'}).zoom, 0.9);
    // MIGRATION UNIQUE (Direction, 08/12/2026) : un fichier d'avant (sans drapeau) est ramené à 90 %, quel que soit le zoom rangé ; avec le drapeau, le choix rangé fait foi.
    final ancien = ParametresPoste.depuisJson({'uuid_poste': 'u', 'mode': 'fileul', 'affichage_zoom': 1.25});
    expect((ancien.zoom, ancien.zoomGraineAppliquee), (0.9, false));
    final choisi = ParametresPoste.depuisJson({...ancien.avec(zoom: 1.25, zoomGraineAppliquee: true).toJson()});
    expect((choisi.zoom, choisi.zoomGraineAppliquee), (1.25, true), reason: 'après la migration, le choix de l’utilisateur n’est plus ramené à 90 %');
  });

  test('migration du zoom à la mise à jour : une seule fois, puis le choix de l’utilisateur est gardé', () async {
    final st = StockageMemoire();
    await st.ecrire(ParametresPoste.depuisJson({'uuid_poste': 'u', 'mode': 'fileul', 'affichage_zoom': 1.0}));
    final service = ActivationMere(stockage: st, service: FauxService(), relaisPour: (_, __) => throw StateError('hors sujet'));
    final p1 = await service.parametres();
    expect((p1.zoom, p1.zoomGraineAppliquee), (0.9, true));
    await st.ecrire(p1.avec(zoom: 1.25));
    final p2 = await service.parametres();
    expect(p2.zoom, 1.25, reason: 'la migration ne se rejoue pas');
  });

  test('« M10 » quitte les libellés de menu (les identifiants restent)', () {
    expect(donnees.manifeste.ecran('m10-verifier-bon')!.label, 'Vérifier un bon');
    expect(donnees.manifeste.ecran('m10-assurance-bons')!.label, 'Bons de prise en charge');
  });
}
