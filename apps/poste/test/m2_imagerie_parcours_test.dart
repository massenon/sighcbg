import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/lecture_factures_poste.dart' show avecServiceDesLignes;
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/parcours_caisse.dart';
import 'package:sigh_poste/donnees/session_caisse_poste.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/modules/cfg/cfb_livraison.dart';
import 'package:sigh_poste/modules/m2/img_commun.dart';
import 'package:sigh_poste/modules/m2/img_galerie.dart' show TelechargementImagerie;

import '../tool/preparer_jeu_livraison.dart' show fichiersLivraisonSansJeu;
import 'aide_nettoyage.dart';
import 'aide_polices.dart';

/// LE POSTE D'IMAGERIE ET LE LABORATOIRE, SPÉCIFICATION DU 06/12/2026 : file unifiée (caisse, tiers payant, bon M10), filtres de paiement et d'examen, indicateurs du jour,
/// « Démarrer l'examen » et contre-indications de l'IRM AVANT l'examen, examen envoyé par un bon M10, annulation d'une demande non réglée avec sa pièce (« Sans objet »),
/// constantes techniques et lot du contraste, filtre de période, import des clichés depuis le tableau, galerie (filtres, visionneuse, comparaison, téléchargements), pièce d'une
/// demande d'analyse saisie à la main, réactifs non visés bloqués. Poste INSTALLÉ (catalogues livrés), agents et patient saisis.
final donnees = DonneesNavigation.depuisDossier();
final aujourdhui = DateTime(2026, 12, 6, 10);
const medecin = 'ESSAI Médecin';
const echographiste = 'ESSAI Échographie';

// Une image PNG d'un pixel.
const _png = 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

Future<void> ouvrir(WidgetTester t, Magasin m, String ecran, {String role = 'admin'}) async {
  t.view.physicalSize = const Size(1800, 1400);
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

void cas(String nom, Future<void> Function(WidgetTester) corps) => testWidgets(nom, (t) async {
      await corps(t);
      await t.pump(const Duration(seconds: 10));
    });

void main() {
  setUpAll(chargerPolices);
  late Directory sortie;
  setUpAll(() {
    sortie = Directory.systemTemp.createTempSync('sigh-imagerie-parcours-');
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

  Magasin poste() {
    final m = Magasin.depuisDossier(LivraisonJeu.collectionsLivrees(), sortie.path);
    LivraisonJeu.epurerMagasin(m);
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
    agent('E-004', echographiste, 'echographiste', 'Responsable échographie');
    m.collection('patients').inserer({'code': 'ESSAI/1/26', 'nom': 'PATIENTE', 'prenom': 'Essai', 'sexe': 'F', 'dateNaissance': '1990-05-12', 'statut': 'actif'},
        prefixe: 'PAT');
    return m;
  }

  Fiche examenDe(Magasin m, String modalite) => m.collection('examensImagerie').actives.firstWhere((x) => modaliteDeExamen(x) == modalite);
  Fiche patient(Magasin m) => m.collection('patients').actives.first;

  /// Une demande émise par le moteur (facture, tâches), comme « Émettre la demande ».
  ({Fiche demande, Fiche facture}) demander(Magasin m, Fiche examen) {
    final r = ouvrirDemandeImagerie(
        examens: ['${examen['code']}'],
        catalogue: m.collection('examensImagerie').actives,
        patients: m.collection('patients').toutes,
        couvertures: const [],
        demandesExistantes: m.collection('demandesImagerie').toutes,
        facturesExistantes: m.collection('factures').toutes,
        prixDe: prixDepuisMagasin(m, aujourdhui),
        nouvelId: nouvelIdImagerie,
        date: aujourdhui.toIso8601String(),
        maintenant: aujourdhui.toIso8601String(),
        patientId: '${patient(m)['id']}',
        prescripteur: medecin,
        indication: 'Contrôle');
    final d = m.collection('demandesImagerie').inserer(r.demandes.single, prefixe: 'IME').fiche;
    final f = m.collection('factures').inserer(avecServiceDesLignes(m, r.facture), prefixe: 'FAC').fiche;
    m.collection('taches').inserer(r.tacheEncaissement, prefixe: 'TCH');
    m.collection('taches').inserer(r.tacheExamen, prefixe: 'TCH');
    return (demande: d, facture: f);
  }

  Fiche payer(Magasin m, ({Fiche demande, Fiche facture}) x) {
    final ligne = ((x.facture['lignes'] as List).single as Map).cast<String, Object?>();
    encaisserFacture(m, '${x.facture['id']}', lignes: ['${ligne['id']}'], maintenant: aujourdhui);
    return m.collection('demandesImagerie').parId(x.demande['id'])!;
  }

  /// Un bon M10 VALIDE (émis par l'assurance du personnel) qui porte l'examen [examen] pour le patient.
  Fiche bon(Magasin m, Fiche examen, {String numero = 'BPP-ESSAI-1'}) => m.collection('bonsPersonnel').inserer({
        'numero': numero,
        'date': aujourdhui.toIso8601String(),
        'agentId': 'PER-X',
        'agent': echographiste,
        'matricule': 'E-004',
        'lien': 'agent',
        'patientId': patient(m)['id'],
        'patientCode': patient(m)['code'],
        'beneficiaire': 'PATIENTE Essai',
        'lignes': [
          {'id': 'L001', 'nature': 'acte', 'code': examen['code'], 'designation': examen['label'], 'service': 'Imagerie', 'quantite': 1, 'prixUnitaire': 1000}
        ],
        'statutBon': 'valide',
        'statut': 'actif',
      }, prefixe: 'BPP').fiche;

  group('règles (domaine)', () {
    test('statuts de paiement et d’examen, indicateurs du jour', () {
      expect(imgStatutsPaiementDe({'statut': 'demandee'}, null), {imgPaiementAttente});
      expect(imgStatutsPaiementDe({'statut': 'payee', 'bonM10Numero': 'B1'}, null), {imgPaiementBonM10});
      expect(imgStatutsPaiementDe({'statut': 'payee'}, {'partAssurance': 800, 'statutMecef': 'valide'}), {imgPaiementTiersPayant, imgPaiementMecef});
      expect(imgStatutsPaiementDe({'statut': 'payee'}, {'partAssurance': 0}), {imgPaiementMecef});
      final d = {'id': 'D1', 'statut': 'payee'};
      expect(imgStatutExamenDe(d), imgExamenARealiser);
      expect(imgStatutExamenDe(d, cliches: [{'demandeImagerieId': 'D1', 'statut': 'actif'}]), imgExamenClichesAcquis);
      expect(imgStatutExamenDe({...d, 'statut': 'executee'}, compteRendu: {'statut': 'brouillon'}), imgExamenCrRedaction);
      expect(imgStatutExamenDe({...d, 'statut': 'validee'}), imgExamenValide);
      expect(imgStatutExamenDe({...d, 'statut': 'demandee'}), isNull);
      final j = imgIndicateursDuJour(
          demandes: [
            {'examenCode': 'X', 'dateHeure': '2026-12-06T09:00:00', 'examenDemarreLe': '2026-12-06T09:30:00', 'statut': 'payee'},
            {'examenCode': 'X', 'dateHeure': '2026-12-05T09:00:00', 'statut': 'payee'},
            {'examenCode': 'X', 'dateHeure': '2026-12-06T09:00:00', 'statut': imgEtatAnnulee},
          ],
          comptesRendus: [
            {'examenCode': 'X', 'date': '2026-12-06T10:00:00', 'statut': 'rendu', 'renduLe': '2026-12-06T11:00:00'}
          ],
          catalogue: [
            {'code': 'X', 'modalite': 'scanner'}
          ],
          jour: '2026-12-06');
      final sc = j.firstWhere((x) => x.modalite.code == 'scanner');
      expect([sc.demandes, sc.demarres, sc.redige, sc.rendus], [1, 1, 1, 1], reason: 'une demande annulée ne compte pas');
      expect(j.firstWhere((x) => x.modalite.code == 'irm').demandes, 0);
    });

    test('IRM : une contre-indication cochée bloque, seule une levée nommée et motivée débloque ; la liste est un réglage daté', () {
      expect(imgRefusContreIndicationsIrm(const []), isNull);
      expect(imgRefusContreIndicationsIrm(const ['pacemaker'])?.code, 'IRM_CONTRE_INDICATION');
      expect(imgRefusContreIndicationsIrm(const ['pacemaker'], levee: {'par': medecin, 'motif': ''})?.code, 'IRM_CONTRE_INDICATION');
      expect(imgRefusContreIndicationsIrm(const ['pacemaker'], levee: {'par': medecin, 'motif': 'Stimulateur compatible IRM'}), isNull);
      final def = definitionDeParametre(imgCleContreIndicationsIrm)!;
      expect(def.source, contains('à valider'));
      expect(ListesReference.semence(imgCleContreIndicationsIrm), contains('pacemaker'));
    });

    test('scanner injecté : le lot du contraste est exigé ; constantes de radiographie déclarées par la modalité', () {
      expect(imgRefusTechnique('scanner', {'TDM_INJ': 'avec injection'}, const {})?.code, 'IMG_LOT_CONTRASTE_REQUIS');
      expect(imgRefusTechnique('scanner', {'TDM_INJ': 'avec injection'}, {'lotContraste': 'L-42'}), isNull);
      expect(imgRefusTechnique('scanner', {'TDM_INJ': 'sans injection'}, const {}), isNull);
      expect([for (final c in imgChampsTechniques('radiographie')) c.code], containsAll(['kv', 'mas']));
      expect(imgChampsTechniques('echographie'), isEmpty);
    });

    test('bon M10 : même patient, examen porté, une ligne ne sert qu’une fois ; annulation : seule une demande non réglée', () {
      final ex = {'code': 'X', 'label': 'Examen X'};
      final b = {'id': 'B1', 'numero': 'N1', 'patientId': 'P1', 'statutBon': 'valide', 'lignes': [{'id': 'L001', 'code': 'X'}]};
      expect(imgRefusBonPourExamen(bon: null, patientId: 'P1', examen: ex, demandes: const [])?.code, 'IMG_BON_INTROUVABLE');
      expect(imgRefusBonPourExamen(bon: b, patientId: 'P2', examen: ex, demandes: const [])?.code, 'IMG_BON_AUTRE_PATIENT');
      expect(imgRefusBonPourExamen(bon: b, patientId: 'P1', examen: {'code': 'Y', 'label': 'Y'}, demandes: const [])?.code, 'IMG_BON_SANS_EXAMEN');
      expect(imgRefusBonPourExamen(bon: b, patientId: 'P1', examen: ex, demandes: const []), isNull);
      expect(imgRefusBonPourExamen(bon: b, patientId: 'P1', examen: ex, demandes: [{'bonM10Id': 'B1', 'bonM10LigneId': 'L001', 'statut': 'payee'}])?.code, 'IMG_BON_DEJA_EXECUTE');
      expect(imgExamensDesBons(bons: [b], catalogue: [ex], demandes: const []).length, 1);
      expect(imgRefusAnnulationDemande({'statut': 'payee', 'reference': 'R'}, null)?.code, 'IMG_ANNULATION_REGLEE');
      expect(imgRefusAnnulationDemande({'statut': 'demandee', 'reference': 'R'}, {'numero': 'F', 'montantPaye': 500, 'statutPaiement': 'partielle'})?.code, 'IMG_ANNULATION_REGLEE');
      expect(imgRefusAnnulationDemande({'statut': 'demandee', 'reference': 'R'}, {'numero': 'F', 'montantPaye': 0, 'statutPaiement': 'impayee'}), isNull);
    });

    test('laboratoire : lot de réactifs sans visa du biologiste refusé ; pièce d’une demande saisie à la main', () {
      final vars = [
        {'code': 'LOT1', 'type': 'lot'}
      ];
      final livraisons = [
        {'reference': 'BL-1', 'lignes': [{'produitId': 'R1', 'lot': 'LOT-A'}], 'statut': 'actif'}
      ];
      final pv = {'reference': 'PV-1', 'nature': natureReactifs, 'livraisonRef': 'BL-1', 'statut': 'actif'};
      final r = resRefusLotsReactifs(variables: vars, valeurs: {'LOT1': 'LOT-A'}, livraisons: livraisons, pvs: [pv]);
      expect(r?.code, 'VISA_BIOLOGISTE_REQUIS');
      expect(r?.motif, contains('LOT-A'));
      expect(resRefusLotsReactifs(variables: vars, valeurs: {'LOT1': 'LOT-A'}, livraisons: livraisons, pvs: [{...pv, 'visaBiologiste': {'par': 'B', 'le': '2026-12-01'}}]), isNull);
      expect(resRefusLotsReactifs(variables: vars, valeurs: {'LOT1': 'LOT-Z'}, livraisons: livraisons, pvs: [pv]), isNull, reason: 'aucun PV ne couvre ce lot');
      // 07/12/2026 : un lot de RÉACTIF reçu sur un bon SANS PV n'a pas de visa : refusé à une nouvelle saisie ; un lot déjà enregistré sur le résultat n'est pas rejugé.
      final produits = [
        {'id': 'R1', 'categorie': 'reactif'}
      ];
      final sansPv = resRefusLotsReactifs(variables: vars, valeurs: {'LOT1': 'LOT-A'}, livraisons: livraisons, pvs: const [], exigerPv: true, produits: produits);
      expect(sansPv?.code, resCodePvReactifsAbsent);
      expect(sansPv?.motif, allOf(contains('LOT-A'), contains('BL-1')));
      expect(sansPv?.geste, startsWith('Établir le PV de réception'));
      expect(resRefusLotsReactifs(variables: vars, valeurs: {'LOT1': 'LOT-A'}, livraisons: livraisons, pvs: const []), isNull, reason: 'la validation d’un résultat existant n’est pas bloquée');
      expect(resRefusLotsReactifs(variables: vars, valeurs: {'LOT1': 'LOT-A'}, livraisons: livraisons, pvs: const [], exigerPv: true, produits: produits, lotsDejaSaisis: {'LOT-A'}), isNull,
          reason: 'un lot déjà enregistré n’est pas rejugé');
      expect(resRefusLotsReactifs(variables: vars, valeurs: {'LOT1': 'LOT-A'}, livraisons: livraisons, pvs: const [], exigerPv: true, produits: [{'id': 'R1', 'categorie': 'conso_labo'}]), isNull,
          reason: 'un consommable n’a pas de PV de réactifs');
      expect(resRefusLotsReactifs(variables: vars, valeurs: {'LOT1': 'LOT-A'}, livraisons: livraisons, pvs: [pv], exigerPv: true, produits: produits)?.code, 'VISA_BIOLOGISTE_REQUIS');
      final demande = {'id': 'DEM1', 'analyse': 'Glycémie', 'prix': 1500, 'patientId': 'P1', 'patientCode': 'C1', 'etatAnalyse': 'en_attente'};
      expect(demAppellePiece(demande), isTrue);
      expect(demAppellePiece({...demande, 'origine': 'ordonnance'}), isFalse);
      final p = demOuvrirPieceDemande(
          demande: demande, patient: {'id': 'P1', 'nom': 'A', 'prenom': 'B'}, couvertures: const [], facturesExistantes: const [], nouvelId: (x) => '${x}1', date: aujourdhui);
      final ligne = ((p.facture['lignes'] as List).single as Map);
      expect(ligne['demandeId'], 'DEM1');
      expect(ligne['categorie'], 'analyse');
      expect(p.facture['montantTTC'], 1500);
      expect(p.patchDemande['bloqueParPaiement'], isTrue);
      expect(() => demOuvrirPieceDemande(demande: {...demande, 'prix': null}, patient: null, couvertures: const [], facturesExistantes: const [], nouvelId: (x) => x, date: aujourdhui),
          throwsA(isA<RefusPieceDemande>().having((e) => e.code, 'code', 'DEM_PRIX_A_DEFINIR')));
    });
  });

  group('poste d’imagerie', () {
    cas('file unifiée : examen réglé et examen d’un bon M10, filtres de paiement et d’examen, indicateurs du jour, « Démarrer l’examen », « Vérifier un bon M10 »', (t) async {
      final m = poste();
      final echo = examenDe(m, 'echographie');
      final radio = examenDe(m, 'radiographie');
      final d = payer(m, demander(m, echo));
      bon(m, radio);
      await ouvrir(t, m, 'm2-dashboard-imagerie');
      expect(find.text('À exécuter — examens réglés'), findsOneWidget);
      expect(find.text('${d['reference']}'), findsOneWidget);
      expect(find.text('BPP-ESSAI-1'), findsOneWidget, reason: 'l’examen du bon M10 est dans la file');
      expect(find.text('Bon M10 du personnel'), findsWidgets);
      expect(find.textContaining(RegExp('demandes du jour', caseSensitive: false)), findsOneWidget);
      expect(find.textContaining(RegExp('démarrés du jour', caseSensitive: false)), findsOneWidget);
      // « Démarrer l'examen » d'un examen réglé : l'heure et l'agent sont tracés.
      await toucher(t, find.byKey(Key('img:demarrer:${d['id']}')));
      expect(m.collection('demandesImagerie').parId(d['id'])!['examenDemarreLe'], isNotNull);
      expect(find.text('Examen démarré.'), findsOneWidget);
      // L'examen du bon : la demande naît réglée, SANS facture, le bon est exécuté au nom de l'imagerie.
      final avant = m.collection('factures').actives.length;
      final ligneBon = find.byWidgetPredicate((w) => w.key is ValueKey<String> && '${(w.key as ValueKey<String>).value}'.startsWith('img:demarrer:BON:'));
      await toucher(t, ligneBon);
      final parBon = m.collection('demandesImagerie').actives.firstWhere((x) => x['bonM10Numero'] == 'BPP-ESSAI-1');
      expect(parBon['statut'], 'payee');
      expect(parBon['factureId'], isNull);
      expect(parBon['examenDemarreLe'], isNotNull);
      expect(m.collection('factures').actives.length, avant, reason: 'un bon M10 n’est pas une facture');
      expect((m.collection('bonsPersonnel').actives.single['executions'] as List).single['lieu'], 'Imagerie');
      // « Vérifier un bon M10 » : la modale du module M10.
      await toucher(t, find.byKey(const Key('img:verifier-bon')));
      expect(find.text('QR de contrôle interne — ce n’est pas un code MECeF'), findsOneWidget);
    });

    cas('IRM : la contre-indication cochée BLOQUE (refus nommé, rien n’est écrit), le médecin la lève avec un motif tracé', (t) async {
      final m = poste();
      final d = payer(m, demander(m, examenDe(m, 'irm')));
      await ouvrir(t, m, 'm2-dashboard-imagerie');
      await toucher(t, find.byKey(Key('img:demarrer:${d['id']}')));
      expect(find.text('IRM — contre-indications avant l’examen'), findsOneWidget);
      await toucher(t, find.descendant(of: champ('verifie'), matching: find.byType(InkWell)));
      await cocher(t, 'contreIndications', 'pacemaker');
      await toucher(t, find.byKey(const Key('img:irm:demarrer')));
      expect(find.textContaining('IRM_CONTRE_INDICATION'), findsOneWidget);
      expect(m.collection('demandesImagerie').parId(d['id'])!['examenDemarreLe'], isNull);
      ToastsSigh.viderPourTests();
      await choisir(t, 'medecin', medecin);
      await t.enterText(find.descendant(of: champ('motif'), matching: find.byType(TextField)), 'Stimulateur compatible IRM');
      await toucher(t, find.byKey(const Key('img:irm:demarrer')));
      final apres = m.collection('demandesImagerie').parId(d['id'])!;
      expect(apres['examenDemarreLe'], isNotNull);
      final ctl = (apres['controleIrm'] as Map);
      expect(ctl['contreIndications'], ['pacemaker']);
      expect((ctl['levee'] as Map)['par'], medecin);
      expect((ctl['levee'] as Map)['motif'], 'Stimulateur compatible IRM');
    });
  });

  group('demandes d’imagerie', () {
    cas('annuler une demande NON RÉGLÉE avec sa pièce : jamais normalisée → « Sans objet », demande annulée, tâches closes', (t) async {
      final m = poste();
      final x = demander(m, examenDe(m, 'echographie'));
      await ouvrir(t, m, 'm2-imagerie-demandes');
      await toucher(t, find.byKey(Key('img:annuler:${x.demande['id']}')));
      await t.enterText(find.byType(TextField).last, 'Patient parti avant le passage en caisse');
      await toucher(t, find.widgetWithText(BoutonSigh, 'Annuler la demande').last);
      final d = m.collection('demandesImagerie').parId(x.demande['id'])!;
      expect(d['statut'], imgEtatAnnulee);
      expect(d['motifAnnulation'], 'Patient parti avant le passage en caisse');
      final f = m.collection('factures').parId(x.facture['id'])!;
      expect(f['annulee'], isTrue);
      expect(f['statutMecef'], isNot('rejete'));
      expect(m.collection('taches').actives.where((tc) => tc['factureId'] == x.facture['id'] && tc['statut'] == 'en_attente'), isEmpty);
      expect(find.text('Annulée'), findsWidgets);
      // Une demande réglée n'offre pas la commande.
      final p = payer(m, demander(m, examenDe(m, 'echographie')));
      await ouvrir(t, m, 'm2-imagerie-demandes');
      expect(find.byKey(Key('img:annuler:${p['id']}')), findsNothing);
    });

    cas('envoi par bon M10 : la demande naît réglée sans facture ; un bon d’un autre examen est refusé en le nommant', (t) async {
      final m = poste();
      final echo = examenDe(m, 'echographie');
      bon(m, examenDe(m, 'radiographie'));
      await ouvrir(t, m, 'm2-imagerie-demandes');
      await toucher(t, find.text('Nouvelle demande'));
      await choisir(t, 'patientCode', 'ESSAI/1/26 — PATIENTE Essai');
      await cocher(t, 'examens', '${echo['label']}');
      await choisir(t, 'prescripteur', '$medecin — Médecin généraliste');
      await t.enterText(find.descendant(of: champ('indication'), matching: find.byType(TextField)), 'Contrôle');
      await choisir(t, 'priseEnCharge', 'Bon M10 du personnel (non fiscalisé)');
      await t.enterText(find.descendant(of: champ('bonM10'), matching: find.byType(TextField)), 'BPP-ESSAI-1');
      await toucher(t, find.widgetWithText(BoutonSigh, 'Émettre la demande'));
      expect(find.textContaining('IMG_BON_SANS_EXAMEN'), findsOneWidget);
      expect(m.collection('demandesImagerie').toutes, isEmpty);
      ToastsSigh.viderPourTests();
      // Un second bon, qui porte l'échographie : la demande part.
      bon(m, echo, numero: 'BPP-ESSAI-2');
      await t.enterText(find.descendant(of: champ('bonM10'), matching: find.byType(TextField)), 'BPP-ESSAI-2');
      await t.pump(const Duration(milliseconds: 200));
      await toucher(t, find.widgetWithText(BoutonSigh, 'Émettre la demande'));
      final d = m.collection('demandesImagerie').actives.single;
      expect(d['statut'], 'payee');
      expect(d['bonM10Numero'], 'BPP-ESSAI-2');
      expect(m.collection('factures').actives, isEmpty);
    });
  });

  group('laboratoire', () {
    cas('« Vérifier un bon M10 » est posé à la salle de prélèvement et aux demandes d’analyses (lieu : laboratoire)', (t) async {
      final m = poste();
      for (final e in ['m5-prelevement', 'm5-demandes']) {
        await ouvrir(t, m, e);
        expect(find.byKey(const Key('labo:verifier-bon')), findsOneWidget, reason: e);
      }
      await toucher(t, find.byKey(const Key('labo:verifier-bon')));
      expect(find.text('QR de contrôle interne — ce n’est pas un code MECeF'), findsOneWidget);
    });
  });

  group('tableaux et galerie', () {
    cas('tableau : filtre de période, import des clichés depuis la ligne ; galerie : filtres, visionneuse, comparaison, téléchargements', (t) async {
      final m = poste();
      final radio = examenDe(m, 'radiographie');
      final pt = patient(m);
      final cr = m.collection('resultatsImagerie').inserer({
        'reference': 'CR-ESSAI-1',
        'date': aujourdhui.toIso8601String(),
        'examenCode': radio['code'],
        'examen': radio['label'],
        'patientId': pt['id'],
        'patient': 'PATIENTE Essai',
        'patientCode': pt['code'],
        'prescripteur': medecin,
        'realisateur': medecin,
        'technique': {'kv': '70', 'mas': '10'},
        'statut': 'brouillon',
      }, prefixe: 'IMG').fiche;
      await ouvrir(t, m, 'm2-imagerie-radiographie');
      expect(find.text('Période'), findsWidgets);
      await toucher(t, find.byKey(Key('img:importer-cliches:${cr['id']}')));
      expect(find.text('Ajouter un cliché'), findsWidgets);
      expect(find.text('CR-ESSAI-1 — ${radio['label']} — PATIENTE Essai'), findsOneWidget, reason: 'le compte rendu est repris');
      await toucher(t, find.widgetWithText(BoutonSigh, 'Annuler').last);
      await t.pump(const Duration(milliseconds: 400));
      // Galerie : deux clichés, l'un lié au compte rendu.
      for (final (i, ref) in [('CR-ESSAI-1'), null].indexed) {
        m.collection('clichesImagerie').inserer({
          'date': aujourdhui.subtract(Duration(days: i * 40)).toIso8601String(),
          'patientId': pt['id'],
          'patient': 'PATIENTE Essai',
          'patientCode': pt['code'],
          'examen': radio['label'],
          'crReference': ref,
          'fichier': _png,
          'deposePar': echographiste,
          'statut': 'actif',
        }, prefixe: 'CLI');
      }
      // Les clichés désignés par leur contenu, non par leur rang : la collection rend le plus récent INSÉRÉ en tête (le cliché d'il y a 40 jours, inséré en second, vient
      // donc d'abord). [0] : celui du jour, lié au compte rendu ; [1] : celui d'il y a 40 jours, sans compte rendu.
      final cl = [
        m.collection('clichesImagerie').actives.firstWhere((x) => x['crReference'] != null),
        m.collection('clichesImagerie').actives.firstWhere((x) => x['crReference'] == null),
      ];
      await ouvrir(t, m, 'm2-echographie-galerie');
      expect(find.byKey(Key('img:cliche:${cl[0]['id']}')), findsOneWidget);
      expect(find.byKey(Key('img:cliche:${cl[1]['id']}')), findsOneWidget);
      // Filtre de date : aujourd'hui seulement.
      Future<void> filtrer(String valeur) async {
        await toucher(t, find.descendant(of: champ('periode'), matching: find.byType(InkWell)));
        await toucher(t, find.text(valeur).last);
        await t.pump(const Duration(milliseconds: 300));
      }
      await filtrer('Aujourd’hui');
      expect(find.byKey(Key('img:cliche:${cl[1]['id']}')), findsNothing);
      await filtrer('Toutes');
      // Le compte rendu lié s'ouvre ; absent pour un cliché sans CR.
      expect(find.byKey(Key('img:cliche:cr:${cl[1]['id']}')), findsNothing);
      await toucher(t, find.byKey(Key('img:cliche:cr:${cl[0]['id']}')));
      expect(find.text('Constantes techniques'), findsNothing);
      expect(find.text('Tension (kV)'), findsOneWidget, reason: 'les constantes techniques sont relues au compte rendu');
      await t.tapAt(const Offset(4, 4));
      await t.pump(const Duration(milliseconds: 400));
      // Visionneuse : zoom et contraste.
      await toucher(t, find.byKey(Key('img:cliche:voir:${cl[0]['id']}')));
      await toucher(t, find.byKey(const Key('img:vision:zoom+')));
      await toucher(t, find.byKey(const Key('img:vision:contraste+')));
      expect(find.text('Zoom ×1.5 · contraste ×1.2'), findsOneWidget);
      // Téléchargement de l'image : « Enregistrer sous » (injecté) ; Annuler n'écrit rien.
      final ecrits = <String, List<int>>{};
      var annuler = true;
      final avant = TelechargementImagerie.enregistrer;
      addTearDown(() => TelechargementImagerie.enregistrer = avant);
      TelechargementImagerie.enregistrer = (o, nom, ext) async {
        if (annuler) return null;
        ecrits['$nom.$ext'] = o;
        return 'Téléchargements/$nom.$ext';
      };
      await t.runAsync(() async {
        await t.tap(find.widgetWithText(BoutonSigh, 'Télécharger l’image'));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await t.pump(const Duration(milliseconds: 300));
      expect(ecrits, isEmpty);
      expect(find.text('Téléchargement annulé : aucun fichier n’a été écrit.'), findsOneWidget);
      annuler = false;
      await t.runAsync(() async {
        await t.tap(find.widgetWithText(BoutonSigh, 'Télécharger l’image'));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await t.pump(const Duration(milliseconds: 300));
      expect(ecrits.keys.single, endsWith('.png'));
      await toucher(t, find.widgetWithText(BoutonSigh, 'Fermer').last);
      await t.pump(const Duration(milliseconds: 400));
      // Archive de l'examen : les clichés, le compte rendu en PDF, le sommaire.
      ecrits.clear();
      await t.runAsync(() async {
        await t.tap(find.byKey(Key('img:cliche:archive:${cl[0]['id']}')));
        await Future<void>.delayed(const Duration(milliseconds: 2500));
      });
      await t.pump(const Duration(milliseconds: 300));
      final zip = ZipDecoder().decodeBytes(ecrits.values.single);
      expect([for (final f in zip.files) f.name], containsAll(['cliche-01.png', 'sommaire.txt']));
      expect(zip.files.any((f) => f.name.startsWith('compte-rendu-') && f.name.endsWith('.pdf')), isTrue);
      expect(utf8.decode(zip.files.firstWhere((f) => f.name == 'sommaire.txt').content as List<int>), contains('CR-ESSAI-1'));
      // Comparer deux clichés côte à côte.
      await toucher(t, find.byKey(Key('img:cliche:comparer:${cl[0]['id']}')));
      await toucher(t, find.byKey(Key('img:cliche:comparer:${cl[1]['id']}')));
      await toucher(t, find.byKey(const Key('img:galerie:comparer')));
      expect(find.byKey(const Key('img:comparer:0')), findsOneWidget);
      expect(find.byKey(const Key('img:comparer:1')), findsOneWidget);
    });
  });
}
