import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/parcours_caisse.dart';
import 'package:sigh_poste/donnees/session_caisse_poste.dart';
import 'package:sigh_poste/donnees/tarifs_poste.dart';
import 'package:sigh_poste/impression/apercu.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/modules/cfg/cfb_livraison.dart';
import 'package:sigh_poste/modules/m2/cr_commun.dart' show AdresseCompteRendu, refusCRVerrouille;
import 'package:sigh_poste/modules/m2/cr_saisie.dart';
import 'package:sigh_poste/modules/m2/img_commun.dart';
import 'package:sigh_poste/modules/m5/dem_commun.dart';
import 'package:sigh_poste/modules/m5/dem_registre.dart';

import '../tool/preparer_jeu_livraison.dart' show fichiersLivraisonSansJeu;
import 'aide_nettoyage.dart';
import 'aide_polices.dart';
import 'aide_texte_riche.dart';

/// LE PARCOURS DE L'IMAGERIE SUR UN POSTE NEUF (Direction, 06/12/2026 : « la liste Examen est vide », « la liste Prescripteur n'offre que le prescripteur extérieur »).
///
/// Le magasin est celui d'un poste INSTALLÉ : les seuls fichiers que `tool/preparer_jeu_livraison.dart` écrit dans l'installateur (`LivraisonJeu.collectionsLivrees()`,
/// épurés par `LivraisonJeu.epurer`), sans patient, sans personnel, sans soignant habilité. On y saisit ce qu'une clinique saisit d'abord : ses agents en RH et un patient.
/// Chaque étape du parcours est ensuite pilotée à l'écran : demande → facture au prix du catalogue tarifaire → caisse → file du poste → compte rendu → rendu au prescripteur →
/// impression et téléchargement → galerie → statistiques.
final donnees = DonneesNavigation.depuisDossier();
final aujourdhui = DateTime(2026, 12, 6, 10);

const medecin = 'ESSAI Médecin';
const infirmier = 'ESSAI Infirmier';
const sageFemme = 'ESSAI Sage-femme';
const echographiste = 'ESSAI Échographie';
const comptable = 'ESSAI Comptable';
const externe = '— Prescripteur extérieur à la clinique —';

Future<void> ouvrir(WidgetTester t, Magasin m, String ecran, {String role = 'admin'}) async {
  t.view.physicalSize = const Size(1600, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(
      key: UniqueKey(), donnees: donnees, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: ecran, magasin: m, horloge: () => aujourdhui));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> toucher(WidgetTester t, Finder f) async {
  await Scrollable.ensureVisible(t.element(f.first), alignment: 0.5);
  await t.pump();
  await t.tap(f.first);
  await t.pump(const Duration(milliseconds: 300));
}

Finder champ(String nom) => find.byKey(Key('kit:champ:$nom'));

Future<void> choisir(WidgetTester t, String nom, String cible) async {
  await toucher(t, find.descendant(of: champ(nom), matching: find.byType(InkWell)));
  if (find.text(cible).evaluate().isEmpty) {
    await t.enterText(find.byType(TextField).last, cible);
    await t.pump(const Duration(milliseconds: 200));
  }
  await toucher(t, find.text(cible).last);
  await t.pump(const Duration(milliseconds: 400));
}

Future<void> cocher(WidgetTester t, String nom, String libelle) async {
  await toucher(t, find.descendant(of: champ(nom), matching: find.byType(InkWell)));
  if (find.text(libelle).evaluate().isEmpty) {
    await t.enterText(find.byType(TextField).last, libelle);
    await t.pump(const Duration(milliseconds: 200));
  }
  await toucher(t, find.text(libelle).last);
  await t.tapAt(const Offset(4, 4));
  await t.pump(const Duration(milliseconds: 300));
}

Future<void> saisir(WidgetTester t, String nom, String texte) async {
  if (await poserSiRiche(t, nom, texte)) return;
  final f = find.descendant(of: champ(nom), matching: find.byType(TextField));
  await t.ensureVisible(f);
  await t.enterText(f, texte);
  await t.pump(const Duration(milliseconds: 100));
}

void cas(String nom, Future<void> Function(WidgetTester) corps) => testWidgets(nom, (t) async {
      await corps(t);
      await t.pump(const Duration(seconds: 10));
    });

void main() {
  setUpAll(chargerPolices);

  late Directory sortie;
  setUpAll(() {
    sortie = Directory.systemTemp.createTempSync('sigh-imagerie-livraison-');
    fichiersLivraisonSansJeu('assets/donnees/jeu').forEach((nom, contenu) => File('${sortie.path}/$nom').writeAsStringSync(contenu));
    SessionCaissePoste.desactiveEnEssai = true;
  });
  tearDownAll(() async {
    SessionCaissePoste.desactiveEnEssai = false;
    await supprimerTemp(sortie);
  });
  setUp(() => LivraisonJeu.sansJeu = true);
  tearDown(() {
    LivraisonJeu.sansJeu = false;
    ToastsSigh.viderPourTests();
  });

  /// Le magasin d'un poste installé, tel que le démarrage le construit (assets livrés puis épuration).
  Magasin posteNeuf() {
    final m = Magasin.depuisDossier(LivraisonJeu.collectionsLivrees(), sortie.path);
    LivraisonJeu.epurerMagasin(m);
    return m;
  }

  /// Ce qu'une clinique saisit d'abord : ses agents (Ressources humaines > Personnel) et un patient. AUCUN soignant n'est habilité à « Sécurité > Soignants ».
  Magasin posteEnService() {
    final m = posteNeuf();
    void agent(String matricule, String nomComplet, String fonction, String poste) => m.collection('personnel').inserer({
          'matricule': matricule,
          'nom': nomComplet.split(' ').first,
          'prenom': nomComplet.split(' ').skip(1).join(' '),
          'nomComplet': nomComplet,
          'fonction': fonction,
          'poste': poste,
          'service': 'Soins',
          'dateEmbauche': '2026-12-01',
          'statut': 'actif',
        }, prefixe: 'PER');
    agent('E-001', medecin, 'medecin', 'Médecin généraliste');
    agent('E-002', infirmier, 'infirmier', 'Infirmier');
    agent('E-003', sageFemme, 'sage_femme', 'Sage-femme');
    agent('E-004', echographiste, 'echographiste', 'Responsable échographie');
    agent('E-005', comptable, 'comptable', 'Comptable');
    m.collection('patients').inserer({
      'code': 'ESSAI/1/26',
      'nom': 'PATIENTE',
      'prenom': 'Essai',
      'sexe': 'F',
      'dateNaissance': '1990-05-12',
      'telephone': '',
      'statut': 'actif',
    }, prefixe: 'PAT');
    return m;
  }

  List<Fiche> examensDe(Magasin m, String modalite) => [
        for (final x in m.collection('examensImagerie').actives)
          if (modaliteDeExamen(x) == modalite) x
      ];

  group('livraison : le catalogue de l\'imagerie est livré', () {
    test('un poste neuf porte les examens des cinq modalités, leurs variables et leurs tarifs ; ni patient ni personnel ni soignant', () {
      final m = posteNeuf();
      final complet = Magasin.depuisDossier(Magasin.collectionsDuJeu, 'assets/donnees/jeu');
      expect(cfbCollectionsLivreesVides, isNot(contains('examensImagerie')));
      expect(cfbCollectionsLivreesVides, isNot(contains('variablesImagerie')));
      for (final n in ['examensImagerie', 'variablesImagerie']) {
        expect(LivraisonJeu.collectionsLivrees(), contains(n));
        expect(m.collection(n).actives, isNotEmpty, reason: '$n est livré');
        expect(jsonEncode(m.collection(n).toutes), jsonEncode(complet.collection(n).toutes), reason: '$n : les fiches du jeu, sans en inventer');
      }
      for (final mod in modalitesImagerie) {
        expect(examensDe(m, mod.code), isNotEmpty, reason: 'aucun examen de ${mod.label} au catalogue livré');
      }
      // Chaque examen livré a ses variables de compte rendu OU ses rubriques rédigées, et un prix au catalogue tarifaire (jamais inventé : celui que le jeu porte).
      final prix = prixDepuisMagasin(m, aujourdhui);
      final sansPrix = [
        for (final x in m.collection('examensImagerie').actives)
          if (prix('${x['code']}', false).montant == null) '${x['code']}'
      ];
      expect(sansPrix, isEmpty, reason: 'examens livrés sans tarif au référentiel : la demande serait refusée en les nommant');
      for (final n in ['patients', 'personnel', 'soignants', 'demandesImagerie', 'resultatsImagerie', 'clichesImagerie']) {
        expect(m.collection(n).toutes, isEmpty, reason: n);
      }
    });

    test('les listes « Examen », « Prescripteur » et « Réalisé par » de « Nouveau compte rendu », par modalité', () {
      final m = posteEnService();
      for (final mod in modalitesImagerie) {
        final champs = {for (final c in champsEnteteCR(m, mod)) c.nom: c};
        expect([for (final o in champs['examenCode']!.options) o.valeur], [for (final x in examensDe(m, mod.code)) '${x['code']}'], reason: mod.label);
        final prescripteurs = [for (final o in champs['prescripteurId']!.options) o.libelle];
        expect(prescripteurs, ['$infirmier — Infirmier', '$medecin — Médecin généraliste', '$sageFemme — Sage-femme', externe], reason: mod.label);
        final realisateurs = [for (final o in champs['realisateurId']!.options) o.libelle];
        expect(realisateurs, ['$echographiste — Responsable échographie', '$medecin — Médecin généraliste'], reason: mod.label);
        expect(champs['realisateurId']!.aide, isNull);
      }
    });

    test('prescripteurs : soignants habilités ∪ personnel, sans doublon, l\'extérieur en dernier ; un agent archivé ou d\'une autre fonction n\'y est pas', () {
      final m = posteEnService();
      final agentMedecin = m.collection('personnel').actives.firstWhere((e) => e['nomComplet'] == medecin);
      // Le même médecin est AUSSI habilité à « Sécurité > Soignants » : une seule ligne, celle du soignant.
      final soi = m.collection('soignants').inserer({
        'personnelId': agentMedecin['id'],
        'nomComplet': medecin,
        'poste': 'Médecin',
        'qualite': 'medecin',
        'prescrit': true,
        'realiseImagerie': false,
        'statut': 'actif',
      }, prefixe: 'SOI').fiche;
      // Un soignant habilité à l'imagerie sans fiche d'agent : proposé pour réaliser, pas pour prescrire.
      m.collection('soignants').inserer({'nomComplet': 'ESSAI Manipulateur', 'poste': 'Manipulateur', 'qualite': 'technicien', 'prescrit': false, 'realiseImagerie': true, 'statut': 'actif'},
          prefixe: 'SOI');
      final p = praticiensPrescripteurs(m);
      expect([for (final x in p) x.nom], [medecin, infirmier, sageFemme]);
      expect(p.first.id, soi['id'], reason: 'la fiche de soignant l’emporte sur la fiche d’agent');
      expect([for (final x in praticiensImagerie(m)) x.nom], ['ESSAI Manipulateur', medecin, echographiste]);
      expect(nomPraticien(m, soi['id']), medecin);
      expect(nomPraticien(m, m.collection('personnel').actives.firstWhere((e) => e['nomComplet'] == infirmier)['id']), infirmier);
      expect(nomPraticien(m, 'INCONNU'), '—');
      // RG-14 : un agent archivé (sorti) n'est plus proposé.
      m.collection('personnel').archiver(m.collection('personnel').actives.firstWhere((e) => e['nomComplet'] == sageFemme)['id']);
      expect([for (final x in praticiensPrescripteurs(m)) x.nom], [medecin, infirmier]);
      // Aucun praticien : « Réalisé par » le DIT (un refus nommé, avec le geste), jamais une liste muette.
      final vide = posteNeuf();
      final champs = {for (final c in champsEnteteCR(vide, modalitesImagerie.first)) c.nom: c};
      expect(champs['realisateurId']!.options, isEmpty);
      expect(champs['realisateurId']!.aide, aideAucunRealisateur);
      expect([for (final o in champs['prescripteurId']!.options) o.libelle], [externe]);
    });
  });

  group('écrans d\'un poste neuf', () {
    cas('« Nouveau compte rendu » de la radiographie propose les examens du catalogue et le médecin saisi en RH', (t) async {
      final m = posteEnService();
      final examen = examensDe(m, 'radiographie').first;
      await ouvrir(t, m, 'm2-imagerie-radiographie');
      expect(find.byKey(const Key('img:catalogue-vide')), findsNothing);
      await toucher(t, find.text('Nouveau compte rendu'));
      expect(find.text('Examen *'), findsOneWidget);
      await choisir(t, 'examenCode', '${examen['label']}');
      await choisir(t, 'patientCode', 'ESSAI/1/26 — PATIENTE Essai');
      await saisir(t, 'indication', 'Toux fébrile');
      await choisir(t, 'prescripteurId', '$medecin — Médecin généraliste');
      await choisir(t, 'realisateurId', '$medecin — Médecin généraliste');
      await toucher(t, find.widgetWithText(BoutonSigh, 'Continuer vers la saisie'));
      await t.pump(const Duration(milliseconds: 400));
      expect(t.takeException(), isNull);
      expect(find.text('${examen['label']}'), findsWidgets);
      expect(find.text(medecin), findsNWidgets(2), reason: 'prescripteur et réalisateur, nommés depuis la fiche d’agent');
      // Sans conclusion, la radiographie n'est pas enregistrée ; avec, la fiche naît, au nom du médecin du personnel.
      await toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer le compte rendu').last);
      expect(find.text('Le formulaire comporte des erreurs.'), findsOneWidget);
      expect(m.collection('resultatsImagerie').toutes, isEmpty);
      await saisir(t, 'conclusion', 'Radiographie normale.');
      await toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer le compte rendu').last);
      final cr = m.collection('resultatsImagerie').actives.single;
      expect(cr['examenCode'], examen['code']);
      expect(cr['prescripteur'], medecin);
      expect(cr['realisateur'], medecin);
      expect(cr['prescripteurId'], m.collection('personnel').actives.firstWhere((e) => e['nomComplet'] == medecin)['id']);
      expect(cr['conclusion'], 'Radiographie normale.');
      expect(cr['demandeImagerieId'], isNull, reason: 'saisie directe');
    });

    cas('catalogue VIDE : le tableau et « Nouveau compte rendu » le DISENT et mènent à Configuration > Imagerie (jamais une liste muette)', (t) async {
      final m = posteEnService();
      for (final x in examensDe(m, 'irm')) {
        m.collection('examensImagerie').archiver(x['id']);
      }
      await ouvrir(t, m, 'm2-imagerie-irm');
      const message = 'Aucun examen de IRM au catalogue : créez-les ou importez-les dans Configuration > Imagerie.';
      expect(messageCatalogueImagerieVide('IRM — imagerie par résonance magnétique'), message);
      expect(messageCatalogueImagerieVide('Radiographie'), 'Aucun examen de radiographie au catalogue : créez-les ou importez-les dans Configuration > Imagerie.');
      expect(find.text(message), findsOneWidget);
      await toucher(t, find.text('Nouveau compte rendu'));
      expect(find.text(message), findsNWidgets(2), reason: 'la modale le dit aussi');
      expect(find.text('Examen *'), findsNothing, reason: 'aucune liste muette');
      expect(find.widgetWithText(BoutonSigh, 'Continuer vers la saisie'), findsNothing);
      await toucher(t, find.byKey(const Key('img:ouvrir-catalogue')).last);
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('Catalogue de l’imagerie'), findsWidgets);
      // Les autres modalités gardent leur liste.
      await ouvrir(t, m, 'm2-imagerie-scanner');
      expect(find.byKey(const Key('img:catalogue-vide')), findsNothing);
      // Le registre des demandes : catalogue entièrement vide, « Nouvelle demande » le dit.
      for (final x in m.collection('examensImagerie').actives.toList()) {
        m.collection('examensImagerie').archiver(x['id']);
      }
      await ouvrir(t, m, 'm2-imagerie-demandes');
      await toucher(t, find.text('Nouvelle demande'));
      expect(find.text('Aucun examen d’imagerie au catalogue : créez-les ou importez-les dans Configuration > Imagerie.'), findsOneWidget);
      expect(find.widgetWithText(BoutonSigh, 'Émettre la demande'), findsNothing);
    });

    cas('le parcours ENTIER : demande → facture au prix du catalogue → caisse → file du poste → compte rendu → rendu → impression et téléchargement', (t) async {
      final m = posteEnService();
      final examen = examensDe(m, 'echographie').first;
      final attendu = prixDepuisMagasin(m, aujourdhui)('${examen['code']}', false).montant;
      expect(attendu, isNotNull);

      // 1. LA DEMANDE, prescrite par le médecin saisi en RH.
      await ouvrir(t, m, 'm2-imagerie-demandes');
      await toucher(t, find.text('Nouvelle demande'));
      await choisir(t, 'patientCode', 'ESSAI/1/26 — PATIENTE Essai');
      await cocher(t, 'examens', '${examen['label']}');
      await choisir(t, 'prescripteur', '$medecin — Médecin généraliste');
      await t.enterText(find.descendant(of: champ('indication'), matching: find.byType(TextField)), 'Douleurs pelviennes');
      await toucher(t, find.widgetWithText(BoutonSigh, 'Émettre la demande'));
      expect(t.takeException(), isNull);
      final d0 = m.collection('demandesImagerie').actives.single;
      expect(d0['statut'], 'demandee');
      expect(d0['prescripteur'], medecin);
      expect(d0['examenCode'], examen['code']);

      // 2. LA FACTURE : la ligne de l'examen, au prix du catalogue tarifaire.
      expect(d0['prix'], attendu);
      final f = m.collection('factures').actives.single;
      final ligne = ((f['lignes'] as List).single as Map).cast<String, Object?>();
      expect(ligne['demandeImagerieId'], d0['id']);
      expect(ligne['prixUnitaire'], attendu);
      expect(f['statutPaiement'], 'impayee');

      // 3. Tant que la caisse n'a pas encaissé, la saisie est refusée en la nommant.
      await toucher(t, find.text('Saisir le CR'));
      expect(find.text('Saisie impossible : examen non réglé.'), findsOneWidget);
      ToastsSigh.viderPourTests();
      encaisserFacture(m, '${f['id']}', lignes: ['${ligne['id']}'], maintenant: aujourdhui);
      expect(m.collection('demandesImagerie').parId(d0['id'])!['statut'], 'payee');

      // 4. LA FILE DU POSTE : l'examen réglé y est, « Saisir le CR » ouvre le compte rendu de LA DEMANDE (plus de « pas encore portée »).
      await ouvrir(t, m, 'm2-dashboard-imagerie');
      expect(find.text('À exécuter — examens réglés'), findsOneWidget);
      expect(find.text('${d0['reference']}'), findsOneWidget);
      await toucher(t, find.text('Saisir le CR'));
      expect(find.text('Compte rendu — ${examen['label']}'), findsOneWidget);
      expect(find.textContaining('DDR'), findsWidgets, reason: 'la DDR est une donnée d’échographie');
      await toucher(t, find.widgetWithText(BoutonSigh, 'Continuer vers la saisie'));
      expect(find.text('L’en-tête comporte des erreurs.'), findsOneWidget, reason: '« Réalisé par » est obligatoire');
      ToastsSigh.viderPourTests();
      await choisir(t, 'realisateurId', '$echographiste — Responsable échographie');
      await toucher(t, find.widgetWithText(BoutonSigh, 'Continuer vers la saisie'));
      await t.pump(const Duration(milliseconds: 400));
      expect(t.takeException(), isNull);
      expect(find.text('Compte rendu d’imagerie'), findsWidgets);
      expect(find.text(medecin), findsOneWidget, reason: 'le prescripteur vient de la demande');
      expect(find.text('Douleurs pelviennes'), findsOneWidget);
      expect(m.collection('resultatsImagerie').toutes, isEmpty, reason: 'rien n’est écrit avant l’enregistrement');

      // 5. LE COMPTE RENDU : variables de l'examen à l'écran, conclusion rédigée ; l'enregistrement le lie à la demande, qui passe « exécutée ».
      final variables = variablesDeExamen(m.collection('variablesImagerie').actives, '${examen['code']}');
      expect(variables, isNotEmpty);
      expect(find.text('${variables.first['rubrique']}'), findsWidgets);
      await saisir(t, 'conclusion', 'Examen sans particularité.');
      await toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer le compte rendu').last);
      final cr = m.collection('resultatsImagerie').actives.single;
      expect(cr['demandeImagerieId'], d0['id']);
      expect(cr['prescripteur'], medecin);
      expect(cr['realisateur'], echographiste);
      expect(cr['patientCode'], 'ESSAI/1/26');
      expect(cr['ddr'], 'inconnue');
      expect(cr['statut'], 'brouillon');
      expect(m.collection('demandesImagerie').parId(d0['id'])!['statut'], 'executee');
      expect(find.text('Poste d’imagerie médicale'), findsWidgets, reason: 'retour à l’écran d’où la saisie est partie');

      // 6. LE RENDU AU PRESCRIPTEUR, depuis le tableau de l'échographie : demande « validée », poste de consultation avisé.
      // ADAPTÉ (décision de la Direction du 09/12/2026, K2) : le rendu exige la SIGNATURE du radiologue (geste « Signer » des « Comptes rendus d'imagerie ») ; non signé, il est refusé.
      await ouvrir(t, m, 'm2-imagerie');
      await toucher(t, find.byTooltip('Rendre au prescripteur'));
      expect(find.text('Un compte rendu se rend au prescripteur une fois signé par le radiologue.'), findsOneWidget);
      expect(m.collection('resultatsImagerie').parId(cr['id'])!['statut'], 'brouillon');
      await t.pump(const Duration(seconds: 11));
      m.collection('resultatsImagerie').mettreAJour(cr['id'], crPatchSigner(par: 'Radiologue d’essai', le: DateTime(2026, 10, 30, 11)));
      await ouvrir(t, m, 'm2-imagerie');
      expect(find.text('${cr['reference']}'), findsOneWidget);
      await toucher(t, find.byTooltip('Rendre au prescripteur'));
      expect(find.text('Le compte rendu ${cr['reference']} sera transmis à $medecin. Une correction ultérieure devra être signalée comme telle.'), findsOneWidget);
      await toucher(t, find.widgetWithText(BoutonSigh, 'Rendre').last);
      expect(m.collection('resultatsImagerie').parId(cr['id'])!['statut'], 'rendu');
      expect(m.collection('demandesImagerie').parId(d0['id'])!['statut'], 'validee');
      final avis = m.collection('notifications').actives.firstWhere((n) => n['type'] == 'imagerie_rendue');
      expect(avis['poste'], 'consultation');
      // J4 (Direction, 09/12/2026) : la notification ne nomme ni le patient ni le prescripteur ; elle dit le nombre et la référence.
      expect('${avis['detail']}', isNot(contains(medecin)));
      expect('${avis['libelle']}', '1 compte rendu d’imagerie rendu');
      expect('${avis['detail']}', contains('${cr['reference']}'));

      // 7. LE REGISTRE : le compte rendu entier se consulte depuis la demande (en-tête, résultats, conclusion), et s'imprime.
      await ouvrir(t, m, 'm2-imagerie-demandes');
      expect(find.text('Saisir le CR'), findsNothing);
      await toucher(t, find.text('PATIENTE Essai — ESSAI/1/26'));
      expect(find.text('Rendu au prescripteur'), findsOneWidget);
      // Le tableau des variables et la conclusion rédigée (relue à l'éditeur riche, en lecture seule) : le compte rendu ENTIER, plus seulement son en-tête.
      expect(find.text('Résultats'), findsWidgets);
      expect(find.text('Conclusion'), findsWidgets);
      expect(m.collection('resultatsImagerie').parId(cr['id'])!['conclusion'], 'Examen sans particularité.');
      await t.tapAt(const Offset(4, 4));
      await t.pump(const Duration(milliseconds: 400));

      // 8. IMPRESSION : l'aperçu de la pièce, puis « Enregistrer en PDF », qui passe par la fenêtre « Enregistrer sous » ouverte sur Téléchargements
      // (`ImpressionPoste.telecharger`, injecté ici ; Direction, 06/12/2026).
      final recus = <String, List<int>>{};
      final avant = ImpressionPoste.telecharger;
      ImpressionPoste.telecharger = (pdf, nom) async {
        recus[nom] = pdf;
        return 'Téléchargements/$nom.pdf';
      };
      addTearDown(() => ImpressionPoste.telecharger = avant);
      await toucher(t, find.byTooltip('Imprimer le compte rendu'));
      await t.pump(const Duration(milliseconds: 600));
      expect(t.takeException(), isNull);
      final pdf = find.widgetWithText(BoutonSigh, 'Enregistrer en PDF');
      expect(pdf, findsOneWidget);
      await t.runAsync(() async {
        await t.tap(pdf);
        await Future<void>.delayed(const Duration(milliseconds: 1500));
      });
      await t.pump(const Duration(milliseconds: 300));
      expect(recus.length, 1, reason: 'le PDF du compte rendu est produit');
      expect(latin1.decode(recus.values.single.sublist(0, 5)), '%PDF-');

      // 9. TÉLÉCHARGEMENT par « Enregistrer sous » (ouvert sur Téléchargements : `ImpressionPoste.telecharger`, injecté ici), depuis le tableau de la modalité.
      final telecharges = <String, List<int>>{};
      final avantT = ImpressionPoste.telecharger;
      ImpressionPoste.telecharger = (pdf, nom) async {
        telecharges[nom] = pdf;
        return 'Téléchargements/$nom.pdf';
      };
      addTearDown(() => ImpressionPoste.telecharger = avantT);
      await ouvrir(t, m, 'm2-imagerie');
      final dl = find.byTooltip('Télécharger le compte rendu (PDF)');
      expect(dl, findsOneWidget);
      await t.runAsync(() async {
        await t.tap(dl);
        await Future<void>.delayed(const Duration(milliseconds: 1500));
      });
      await t.pump(const Duration(milliseconds: 300));
      expect(telecharges.length, 1, reason: 'le PDF passe par la fenêtre « Enregistrer sous »');
      expect(latin1.decode(telecharges.values.single.sublist(0, 5)), '%PDF-');
      ToastsSigh.viderPourTests();

      // 10. VALIDER = VERROUILLER : le compte rendu rendu n'offre plus ni saisie ni rendu, et sa page de saisie, ouverte quand même, refuse en le disant.
      expect(find.byTooltip('Poursuivre la saisie'), findsNothing);
      expect(find.byTooltip('Rendre au prescripteur'), findsNothing);
      AdresseCompteRendu.enAttente = AdresseCompteRendu(id: '${cr['id']}');
      await ouvrir(t, m, 'm2-imagerie-cr');
      // ADAPTÉ (décision de la Direction du 09/12/2026, K2) : un compte rendu ne se rend que SIGNÉ ; le refus affiché est donc celui du compte rendu signé (domaine,
      // `crRefusModifier`), qui renvoie vers l'addendum, et non plus le refus générique du compte rendu rendu.
      final signe = crRefusModifier(const {'signeLe': 'x', 'signePar': 'x'});
      expect(find.text(signe == null ? refusCRVerrouille : '${signe.motif} ${signe.geste}'), findsOneWidget);
      expect(find.byType(CorpsCR), findsNothing, reason: 'aucun champ de saisie sur un compte rendu verrouillé');
    });

    cas('la galerie des clichés, le poste d\'imagerie, les statistiques et le catalogue s\'ouvrent sans exception sur un poste neuf', (t) async {
      final m = posteEnService();
      for (final e in ['m2-echographie-galerie', 'm2-dashboard-imagerie', 'm2-stats-echographie', 'cfg-imagerie-catalogue', 'm2-imagerie', 'm2-imagerie-mammographie', 'm2-imagerie-scanner']) {
        await ouvrir(t, m, e);
        expect(t.takeException(), isNull, reason: e);
      }
      await ouvrir(t, m, 'cfg-imagerie-catalogue');
      expect(find.text('Catalogue de l’imagerie'), findsWidgets);
      expect(find.text('${m.collection('examensImagerie').actives.first['label']}'), findsWidgets);
    });
  });

  // LE LABORATOIRE, même défaut (Direction, 06/12/2026) : la liste « Analyse demandée » était vide sur un poste installé (elle lisait le référentiel statique, vidé à la livraison).
  group('laboratoire d\'un poste neuf', () {
    test('le catalogue du laboratoire est livré : analyses, examens, variables ; « Analyse demandée » et « Médecin prescripteur » ne sont plus vides', () {
      final m = posteEnService();
      final complet = Magasin.depuisDossier(Magasin.collectionsDuJeu, 'assets/donnees/jeu');
      for (final n in ['analyses', 'examensLabo', 'variablesLabo', 'plagesReactif']) {
        expect(cfbCollectionsLivreesVides.contains(n) && !cfbCollectionsLivreesFiltrees.contains(n), isFalse, reason: n);
        expect(jsonEncode(m.collection(n).toutes), jsonEncode(complet.collection(n).toutes), reason: '$n : les fiches du jeu, sans en inventer');
      }
      for (final n in ['analyses', 'examensLabo', 'variablesLabo']) {
        expect(m.collection(n).actives, isNotEmpty, reason: n);
      }
      expect(m.referentiel('analyses'), isEmpty, reason: 'le référentiel statique reste vidé : la liste se lit sur la collection');
      final champs = {for (final c in EcranDemandesAnalyses.champs(m)) c.nom: c};
      expect(champs['analyseCode']!.options.length, m.collection('analyses').actives.length);
      expect(champs['analyseCode']!.aide, isNull);
      expect([for (final o in champs['prescripteur']!.options) o.libelle], ['$infirmier — Infirmier', '$medecin — Médecin généraliste', '$sageFemme — Sage-femme', externe]);
      expect(champs['prescripteurExterne']!.aide, isNull, reason: 'aucun nom de personne en exemple (Direction, 06/12/2026)');
      expect(TarifsPoste.analyses(m, aujourdhui: aujourdhui), isNotEmpty);
    });

    // Le parcours complet du laboratoire (deux demandes, prélèvement, saisie, validations, comparaison, PDF) est piloté par `m5_labo_livraison_test.dart`.

    cas('catalogue des analyses VIDE : l\'écran le DIT et mène au catalogue (jamais une liste muette)', (t) async {
      final m = posteEnService();
      for (final a in m.collection('analyses').actives.toList()) {
        m.collection('analyses').archiver(a['id']);
      }
      expect(catalogueAnalyses(m), isEmpty);
      final champs = {for (final c in EcranDemandesAnalyses.champs(m)) c.nom: c};
      expect(champs['analyseCode']!.aide, messageCatalogueAnalysesVide);
      await ouvrir(t, m, 'm5-demandes');
      expect(find.text(messageCatalogueAnalysesVide), findsOneWidget);
      await toucher(t, find.byKey(const Key('labo:ouvrir-catalogue')));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('Catalogue des analyses'), findsWidgets);
    });
  });
}
