// LES SUITES DE LA CAISSE PAR SESSIONS (Direction de Baguidi, réponses du 23/11/2026, nuit) au poste : écran « Paramètres de caisse » (geste réservé, seuil de remise proposé, coupures éditables),
// seuil de remise appliqué à la facturation, « Crédits patients » (solde, historique, remboursement, imputation sur une pièce), pharmacien et écran des bons, nature « Consommable »,
// alimentation de caisse de bout en bout, contre-passation par le comptable.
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
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/sync/service_validations_deposees.dart';

import 'aide_polices.dart';

final donnees = DonneesNavigation.depuisDossier();
final auj = DateTime(2026, 11, 23, 10);

Map<String, Object?> facture({String id = 'F1', int montant = 2000}) => {
      'id': id,
      'numero': 'FN-2026-0000${id.substring(1)}',
      'patient': 'PATIENT-TEST A.',
      'patientCode': 'CBG/1/26',
      'patientId': 'P1',
      'date': '2026-11-23',
      'type': 'Consultation',
      'montantTTC': montant,
      'partAssurance': 0,
      'partPatient': montant,
      'montantPaye': 0,
      'reliquat': montant,
      'statutPaiement': 'impayee',
      'lignes': [
        {'id': 'L1', 'categorie': 'acte', 'nature': 'acte', 'designation': 'Pansement', 'quantite': 1, 'prixUnitaire': montant, 'partPatient': montant, 'statutPaiement': 'du'},
      ],
    };

Magasin jeu({Map<String, Iterable<Map<String, Object?>>> plus = const {}}) => Magasin({
      'factures': [facture()],
      'avoirs': [
        {'id': 'AV1', 'reference': 'AV-2026-0001', 'factureId': 'F0', 'factureNumero': 'FN-2026-00000', 'patientId': 'P1', 'patient': 'PATIENT-TEST A.', 'patientCode': 'CBG/1/26', 'montant': 1500, 'remboursement': 'creance', 'statut': 'actif', 'date': '2026-11-20'},
      ],
      'utilisateurs': [
        {'id': 'U-DAF', 'nomComplet': 'La DAF', 'role': 'da', 'actif': true, 'statut': 'actif'},
        {'id': 'U-CAI', 'nomComplet': 'Le caissier', 'role': 'caissier', 'actif': true, 'statut': 'actif'},
      ],
      ...plus,
    })..horloge = () => auj;

Future<void> ouvrirEcran(WidgetTester t, Magasin m, String ecran, String role) async {
  t.view.physicalSize = const Size(1600, 1600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(key: UniqueKey(), donnees: donnees, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: ecran, magasin: m, horloge: () => auj));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

final coupures = coupuresEnService(const []);
Map<String, Object?> fond(int dixMille) => {coupures.firstWhere((c) => c.valeur == 10000).id: dixMille};

double som(Iterable<Fiche> e, String sens) => e.fold(0.0, (a, x) => a + (x[sens]! as num));

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  group('navigation et droits', () {
    test('« Crédits patients » et « Paramètres de caisse » suivent « Bons de retour » dans la rangée de la caisse', () {
      // ADAPTÉ (décisions de la Direction : « rubans par parcours » du 08/12/2026, nuit, et fusion des remboursements de la nuit du 08 au 09/12/2026) : « Bons de retour »
      // est un ONGLET de « Remboursements & annulations » ; au méga-menu « Encaissements & caisse », « Crédits patients » précède les remboursements et « Paramètres de
      // caisse » ferme la rangée (`planRubans`). Les deux écrans restent dans la rangée de la caisse.
      final rangee = donnees.manifeste.rangeeDe('m8-caisse')!;
      final i = rangee.ecrans.indexOf('m8-remboursements');
      expect(i, greaterThan(0));
      expect(rangee.ecrans[i - 1], DonneesNavigation.ecranCreditsPatients);
      expect(rangee.ecrans.last, DonneesNavigation.ecranParametresCaisse);
      expect(rangee.ecrans, isNot(contains(DonneesNavigation.ecranRemboursementsCaisse)), reason: 'onglet de « Remboursements & annulations »');
      expect(donnees.manifeste.ecran(DonneesNavigation.ecranCreditsPatients)!.label, contains('Crédits patients'));
      // Les deux sens du mot « reliquat » sont nommés : le reste dû d'une facture, le crédit d'un patient.
      expect(donnees.manifeste.ecran(DonneesNavigation.ecranCreditsPatients)!.label, isNot(contains('Reliquats')));
    });

    test('les crédits patients suivent la lecture de « Caisse » ; les paramètres de caisse ne s’ouvrent qu’aux détenteurs du geste (administrateur et DAF), jamais au caissier', () {
      for (final r in ['admin', 'comptable', 'da', 'caissier', 'direction', 'medecin', 'reception']) {
        expect(donnees.matrice.peutVoir(r, DonneesNavigation.ecranCreditsPatients), donnees.matrice.peutVoir(r, 'm8-caisse'), reason: r);
      }
      expect(donnees.matrice.peutVoir('admin', DonneesNavigation.ecranParametresCaisse), isTrue);
      expect(donnees.matrice.peutVoir('da', DonneesNavigation.ecranParametresCaisse), isTrue);
      for (final r in ['caissier', 'comptable', 'direction', 'medecin', 'reception']) {
        expect(donnees.matrice.peutVoir(r, DonneesNavigation.ecranParametresCaisse), isFalse, reason: r);
      }
      expect(gesteReserve(gesteCaisseParametres)!.rolesDefaut, unorderedEquals(['admin', 'da']));
    });

    test('une fiche de rôle accorde le geste des paramètres au comptable : l’écran s’ouvre à lui ; elle le retire à la DAF : il se ferme', () {
      final fiches = [for (final f in (jsonDecode(File('assets/donnees/jeu/rbac.json').readAsStringSync()) as List)) (f as Map).cast<String, Object?>()];
      final m = Magasin({
        'rbac': [
          ...fiches,
          {'id': 'RBAC-X1', 'role': 'comptable', 'statut': 'actif', 'droitsGestes': {gesteCaisseParametres: true}},
          {'id': 'RBAC-X2', 'role': 'da', 'statut': 'actif', 'droitsGestes': {gesteCaisseParametres: false}},
        ],
      });
      final dn = donnees.aChaud(m);
      expect(dn.matrice.peutVoir('comptable', DonneesNavigation.ecranParametresCaisse), isTrue);
      expect(dn.matrice.peutVoir('da', DonneesNavigation.ecranParametresCaisse), isFalse);
      expect(dn.matrice.peutVoir('caissier', DonneesNavigation.ecranParametresCaisse), isFalse);
    });

    test('LE PHARMACIEN : le détenteur du geste de validation lit l’écran des bons, sans ouvrir le reste de la caisse', () {
      // Un rôle sans module M8 reçoit le geste de validation par sa fiche : il lit l'écran des bons (lecture seule), pas « Caisse ».
      final fiches = [for (final f in (jsonDecode(File('assets/donnees/jeu/rbac.json').readAsStringSync()) as List)) (f as Map).cast<String, Object?>()];
      final m = Magasin({
        'rbac': [
          ...fiches,
          {'id': 'RBAC-X3', 'role': 'infirmier', 'statut': 'actif', 'droitsGestes': {gesteCaisseValiderBonRetour: true}},
        ],
      });
      final dn = donnees.aChaud(m);
      expect(dn.matrice.peutVoir('infirmier', 'm8-caisse'), isFalse);
      expect(dn.matrice.peutVoir('infirmier', DonneesNavigation.ecranRemboursementsCaisse), isTrue);
      expect(dn.matrice.droit('infirmier', DonneesNavigation.ecranRemboursementsCaisse).editer, isFalse, reason: 'lecture seule : il valide (geste), il ne propose ni ne rembourse');
      expect(dn.matrice.peutVoir('infirmier', DonneesNavigation.ecranParametresCaisse), isFalse);
      expect(dn.matrice.peutVoir('infirmier', DonneesNavigation.ecranSessionsCaisse), isFalse);
      // Le pharmacien d'origine (rôle rouvert par la Direction le 06/11/2026) détient le geste : l'écran des bons lui est ouvert.
      final dnPharma = donnees.aChaud(Magasin({'rbac': fiches}));
      expect(dnPharma.matrice.peutVoir('pharmacien', DonneesNavigation.ecranRemboursementsCaisse), isTrue);
      // Un rôle qui ne détient pas le geste ne gagne rien.
      expect(dn.matrice.peutVoir('aide_soignant', DonneesNavigation.ecranRemboursementsCaisse), isFalse);
    });
  });

  group('paramètres de caisse : le seuil de remise est une PROPOSITION', () {
    // LE PLAFOND DES REMISES (décision de la Direction du 08/12/2026) : 10 % OU 10 000 FCFA ; au-delà, la Direction seule.
    test('sans version : 10 % (graine du 08/12/2026) ; une version datée le remplace ; une remise au-delà exige le geste de la Direction', () {
      final m = jeu();
      expect(SessionCaissePoste.seuilRemise(m, auj), 10);
      // Sans le geste réservé « paramètres de caisse », le réglage est refusé en le nommant.
      final refus = ServiceValidationsDeposees.de(m).reglerSousGeste(cleCaisseSeuilRemisePct, 20, '2026-11-23', role: 'caissier', acteur: 'C', estMere: true);
      expect(refus.refus!.code, 'REGLAGE_RESERVE');
      final ok = ServiceValidationsDeposees.de(m).reglerSousGeste(cleCaisseSeuilRemisePct, 20, '2026-11-23', role: 'admin', acteur: 'A', estMere: true);
      expect(ok.refus, isNull, reason: '${ok.refus}');
      expect(SessionCaissePoste.seuilRemise(m, auj), 20);
      // 15 % passe sous le nouveau seuil ; 25 % non, pour un caissier, ni pour la DAF ; la Direction accorde d'elle-même (décision du 08/12/2026).
      expect(SessionCaissePoste.controlerRemise(m, role: 'caissier', brut: 10000, remises: 1500, date: auj), isNull);
      expect(SessionCaissePoste.controlerRemise(m, role: 'caissier', brut: 10000, remises: 2500, date: auj)!.code, codeRemiseAuDela);
      expect(SessionCaissePoste.controlerRemise(m, role: 'da', brut: 10000, remises: 2500, date: auj)!.code, codeRemiseAuDela);
      expect(SessionCaissePoste.controlerRemise(m, role: 'direction', brut: 10000, remises: 2500, date: auj), isNull);
    });

    test('un poste rattaché DÉPOSE le réglage (la mère l’applique) ; les autorisateurs sont les utilisateurs dont le rôle détient le geste', () {
      // La Direction seule détient « Autoriser une remise exceptionnelle » d'origine (décision du 08/12/2026) : l'essai porte un utilisateur de la Direction.
      final m = jeu(plus: {
        'utilisateurs': [
          {'id': 'U-DAF', 'nomComplet': 'La DAF', 'role': 'da', 'actif': true, 'statut': 'actif'},
          {'id': 'U-DIR', 'nomComplet': 'La Direction', 'role': 'direction', 'actif': true, 'statut': 'actif'},
          {'id': 'U-CAI', 'nomComplet': 'Le caissier', 'role': 'caissier', 'actif': true, 'statut': 'actif'},
        ],
      });
      final r = ServiceValidationsDeposees.de(m).reglerSousGeste(cleCaisseFondFixe, 50000, '2026-11-23', role: 'da', acteur: 'DAF', estMere: false);
      expect(r.refus, isNull, reason: '${r.refus}');
      expect(r.depot, isNotNull, reason: 'déposé, pas écrit : la valeur en vigueur reste 0 jusqu’à la mère');
      expect(SessionCaissePoste.fondFixe(m, auj), 0);
      expect(SessionCaissePoste.autorisateursRemise(m).map((a) => a.nom), ['La Direction']);
      expect(SessionCaissePoste.controlerRemise(m, role: 'caissier', brut: 10000, remises: 3000, date: auj, autorisePar: 'La Direction'), isNull);
      expect(SessionCaissePoste.controlerRemise(m, role: 'caissier', brut: 10000, remises: 3000, date: auj, autorisePar: 'La DAF')!.code, codeRemiseAutorisationInvalide);
      expect(SessionCaissePoste.controlerRemise(m, role: 'caissier', brut: 10000, remises: 3000, date: auj, autorisePar: 'Le caissier')!.code, codeRemiseAutorisationInvalide);
    });

    testWidgets('l’écran : le plafond de remise (08/12/2026), les types de règlement et les opérateurs s’y tiennent ; une coupure se crée, se modifie, s’archive', (t) async {
      final m = jeu();
      await ouvrirEcran(t, m, DonneesNavigation.ecranParametresCaisse, 'admin');
      expect(find.byKey(const Key('parametres-caisse:note')), findsOneWidget);
      // REMISES AUTORISÉES (Direction, 08/12/2026, remplace « on ne fait pas de remise » du 01/12/2026) : le plafond en % et en montant se règle ici.
      expect(find.byKey(Key('parametres-caisse:carte:$cleCaisseSeuilRemisePct')), findsOneWidget);
      expect(find.byKey(Key('parametres-caisse:carte:$cleCaissePlafondRemiseMontant')), findsOneWidget);
      // Les types (Espèces, TPE, Mobile Money) et les opérateurs (MTN, Moov, Celtiis), validés, se tiennent ici.
      expect(find.byKey(const Key('parametres-caisse:types')), findsOneWidget);
      expect(find.byKey(const Key('parametres-caisse:operateurs')), findsOneWidget);
      for (final k in const ['parametres-caisse:types', 'parametres-caisse:operateurs']) {
        expect(find.descendant(of: find.byKey(Key(k)), matching: find.textContaining('À confirmer')), findsNothing, reason: 'validés le 01/12/2026');
      }
      // Une coupure créée par la clinique : le référentiel d'attente est d'abord enregistré, puis la coupure s'ajoute.
      await t.ensureVisible(find.byKey(const Key('coupures:nouvelle')));
      await t.tap(find.byKey(const Key('coupures:nouvelle')));
      await t.pump(const Duration(milliseconds: 300));
      await t.enterText(find.descendant(of: find.byKey(const Key('kit:champ:valeur')), matching: find.byType(TextField)), '1500');
      await t.pump();
      await t.tap(find.byKey(const Key('coupures:enregistrer')));
      await t.pump(const Duration(milliseconds: 300));
      expect(m.collection(colCoupuresCaisse).toutes.where((c) => c['valeur'] == 1500), hasLength(1));
      expect(m.collection(colCoupuresCaisse).toutes.length, 13, reason: '12 coupures d’attente (BK 5 : 5 billets, 7 pièces) plus la coupure créée par le test');
      await t.pump(const Duration(seconds: 10));
    });

    testWidgets('sans le geste (caissier) : l’écran des paramètres n’est pas offert', (t) async {
      await ouvrirEcran(t, jeu(), DonneesNavigation.ecranParametresCaisse, 'caissier');
      expect(find.byKey(Key('parametres-caisse:regler:$cleCaisseSeuilRemisePct')), findsNothing);
      expect(find.byKey(const Key('coupures:nouvelle')), findsNothing);
    });
  });

  group('coupures du franc CFA : référentiel éditable', () {
    test('créer, modifier, archiver, restaurer ; refus nommés ; le billetage lit la coupure créée ; jamais la dernière', () {
      final m = jeu();
      expect(SessionCaissePoste.creerCoupure(m, role: 'caissier', valeur: 1500, nature: 'billet')!.code, codeParametresCaisseGeste);
      expect(m.collection(colCoupuresCaisse).toutes, isEmpty, reason: 'rien n’est écrit sur un refus');
      expect(SessionCaissePoste.creerCoupure(m, role: 'admin', valeur: 10000, nature: 'billet')!.code, codeCoupureDoublon);
      expect(SessionCaissePoste.creerCoupure(m, role: 'admin', valeur: 1500, nature: 'billet'), isNull);
      final cp = m.collection(colCoupuresCaisse).toutes.firstWhere((c) => c['valeur'] == 1500);
      // Le billetage d'une ouverture compte la nouvelle coupure.
      final o = SessionCaissePoste.ouvrir(m, role: 'caissier', billetage: {'${cp['id']}': 2}, maintenant: auj);
      expect(o.fiche!['montantOuverture'], 3000);
      expect(SessionCaissePoste.modifierCoupure(m, '${cp['id']}', role: 'admin', valeur: 2500, nature: 'billet'), isNull);
      expect(m.collection(colCoupuresCaisse).parId(cp['id'])!['libelle'], 'Billet de 2500');
      // Archivage annulable ; le billetage passé garde la valeur gelée.
      expect(SessionCaissePoste.archiverCoupure(m, '${cp['id']}', role: 'admin'), isNull);
      expect(coupuresEnService(m.collection(colCoupuresCaisse).toutes).any((c) => c.id == cp['id']), isFalse);
      expect(o.fiche!['billetageOuverture'], isNotEmpty);
      expect(SessionCaissePoste.restaurerCoupure(m, '${cp['id']}', role: 'admin'), isNull);
      expect(coupuresEnService(m.collection(colCoupuresCaisse).toutes).any((c) => c.id == cp['id']), isTrue);
      // Journalisé (RG-12).
      expect(m.collection('audit').toutes.where((e) => '${e['action']}'.contains('coupure')), isNotEmpty);
    });
  });

  group('crédit patient : solde, historique, imputation sur la prochaine pièce', () {
    test('le crédit est rattaché au patient ; il s’impute sur une pièce SANS mouvement d’espèces, écriture équilibrée ; le solde baisse', () {
      final m = jeu();
      expect(SessionCaissePoste.creditDuPatient(m, 'P1'), 1500);
      expect(SessionCaissePoste.creditDuPatient(m, 'P2'), 0);
      final o = SessionCaissePoste.ouvrir(m, role: 'caissier', billetage: fond(2), maintenant: auj).fiche!;
      // Au-delà du solde : refus nommé, rien d'écrit.
      expect(
          () => encaisserFacture(m, 'F1', lignes: ['L1'], versements: [const VersementSaisi(montant: 2000, type: codeTypeCreditPatient)], maintenant: auj),
          throwsA(isA<RefusCaisse>().having((e) => e.code, 'code', 'CREDIT_INSUFFISANT')));
      expect(m.collection(colVersements).toutes, isEmpty);
      // 1 500 en crédit, 500 en espèces.
      final r = encaisserFacture(m, 'F1', lignes: ['L1'], versements: [const VersementSaisi(montant: 1500, type: codeTypeCreditPatient), const VersementSaisi(montant: 500, type: 'especes')], maintenant: auj);
      expect(m.collection('factures').parId('F1')!['statutPaiement'], 'soldee');
      final v = m.collection(colVersements).toutes;
      expect(v.firstWhere((x) => x['type'] == codeTypeCreditPatient)['sessionId'], o['id']);
      final ecr = m.collection('ecritures').toutes;
      expect(som(ecr, 'debit'), som(ecr, 'credit'), reason: 'RG-10');
      expect(som(ecr.where((e) => e['compte'] == compteCaisse), 'debit'), 500, reason: 'seule la part payée en espèces entre en caisse');
      expect(som(ecr.where((e) => e['compte'] == compteCreditPatient), 'debit'), 1500);
      expect(r.ecritures, isNotEmpty);
      // La session ne compte que les 500 en espèces : théorique 20 000 + 500.
      expect(totauxSession(o, versements: v, typesFiches: m.collection(colTypesVersement).toutes).theorique, 20500);
      // Le solde du crédit tombe à 0 ; l'historique garde l'avoir et l'imputation.
      expect(SessionCaissePoste.creditDuPatient(m, 'P1'), 0);
      final h = historiqueCredit('P1', avoirs: m.collection('avoirs').toutes, versements: v);
      expect(h.map((e) => e.nature), ['avoir', 'imputation']);
    });

    test('un bon de remboursement ne dépasse pas le crédit restant : une partie imputée n’est plus remboursable', () {
      final m = jeu();
      SessionCaissePoste.ouvrir(m, role: 'caissier', billetage: fond(2), maintenant: auj);
      encaisserFacture(m, 'F1', lignes: ['L1'], versements: [const VersementSaisi(montant: 1000, type: codeTypeCreditPatient), const VersementSaisi(montant: 1000, type: 'especes')], maintenant: auj);
      expect(SessionCaissePoste.creditDuPatient(m, 'P1'), 500);
      expect(SessionCaissePoste.proposerBon(m, 'AV1', montant: 1000, motifCode: 'retour_medicament', maintenant: auj).refus!.code, codeBonDepasseCredit);
      final b = SessionCaissePoste.proposerBon(m, 'AV1', montant: 500, motifCode: 'retour_medicament', maintenant: auj);
      expect(b.ok, isTrue, reason: '${b.refus}');
      // Le bon promis réserve le crédit : plus rien à imputer.
      expect(SessionCaissePoste.creditDuPatient(m, 'P1'), 0);
    });

    test('l’annulation de l’imputation par le comptable rend le crédit ; rattachée à SA session s’il en a une, sans verrou sinon', () {
      final m = jeu();
      final o = SessionCaissePoste.ouvrir(m, role: 'caissier', billetage: fond(2), maintenant: auj).fiche!;
      encaisserFacture(m, 'F1', lignes: ['L1'], versements: [const VersementSaisi(montant: 1500, type: codeTypeCreditPatient), const VersementSaisi(montant: 500, type: 'especes')], maintenant: auj);
      final vid = m.collection(colVersements).toutes.first['id'];
      // Le comptable n'a PAS de session : la contre-passation passe, sans verrou, et ne porte aucune session.
      m.poserActeur(Agent(utilisateurId: 'U-CPT', nom: 'Le comptable', role: 'comptable'));
      expect(SessionCaissePoste.verrou(m)!.code, codeSessionRequise, reason: 'le verrou existe pour la facturation du comptable…');
      contrepasserVersement(m, '$vid', motif: 'Erreur de saisie', maintenant: auj, droit: () => true);
      final contres = m.collection(colVersements).toutes.where((x) => x['sens'] == sensContrepassation).toList();
      expect(contres, isNotEmpty, reason: '…mais n’est pas posé sur l’annulation d’un règlement');
      expect(contres.every((c) => c['sessionId'] == null), isTrue);
      // Le crédit est rendu au patient.
      expect(SessionCaissePoste.creditDuPatient(m, 'P1'), 1500);
      expect(o['id'], isNotNull);
    });

    test('un comptable qui a une session ouverte : sa contre-passation porte SON identifiant de session', () {
      final m = jeu(plus: {
        'sessionsCaisse': [
          {'id': 'SC1', 'numero': 'SES-2026-00009', 'utilisateur': 'U-CPT', 'utilisateurNom': 'Le comptable', 'poste': 'POSTE', 'statut': 'OUVERTE', 'montantOuverture': 1000, 'ouvreLe': '2026-11-23T08:00:00'}
        ]
      });
      m.poserActeur(Agent(utilisateurId: 'U-CPT', nom: 'Le comptable', role: 'comptable'));
      // Un règlement saisi hors session (jeu) : l'implicite n'est pas contre-passable ; on pose un versement d'un autre caissier.
      m.collection(colVersements).inserer({
        'id': 'V1', 'numero': 'VRS-1', 'factureId': 'F1', 'factureNumero': 'FN-2026-00001', 'patientId': 'P1', 'sens': 'versement', 'montant': 2000, 'type': 'especes', 'typeLibelle': 'Espèces',
        'compteTresorerie': compteCaisse, 'date': '2026-11-23', 'dateHeure': '2026-11-23T09:00:00', 'lot': 'L', 'rang': 1, 'lignes': ['L1'], 'statut': 'actif', 'sessionId': 'AUTRE'
      });
      m.collection('factures').mettreAJour('F1', {'montantPaye': 2000, 'reliquat': 0, 'statutPaiement': 'soldee', 'lignes': [
        {'id': 'L1', 'categorie': 'acte', 'nature': 'acte', 'designation': 'Pansement', 'quantite': 1, 'prixUnitaire': 2000, 'partPatient': 2000, 'statutPaiement': 'paye', 'montantRegle': 2000, 'payeLe': '2026-11-23'}
      ]});
      contrepasserVersement(m, 'V1', motif: 'Erreur de saisie', maintenant: auj, droit: () => true);
      final c = m.collection(colVersements).toutes.firstWhere((x) => x['sens'] == sensContrepassation);
      expect(c['sessionId'], 'SC1');
    });
  });

  group('alimentation de caisse depuis le coffre : de bout en bout', () {
    test('compte du coffre réglé par le geste (paramètre daté) → mouvement interne, écriture 571 contre le compte du coffre, alerte de liquidité', () {
      final m = jeu();
      SessionCaissePoste.ouvrir(m, role: 'caissier', billetage: {coupures.firstWhere((c) => c.valeur == 500 && c.nature == 'billet').id: 1}, maintenant: auj);
      final b = SessionCaissePoste.proposerBon(m, 'AV1', montant: 1500, motifCode: 'erreur_facturation', maintenant: auj);
      // ADAPTÉ (décision de la Direction du 08/12/2026, nuit, VD-18) : celui qui propose un bon ne le valide jamais lui-même ; une AUTRE personne valide.
      final auteur = m.utilisateur;
      m.utilisateur = 'Comptable d’essai';
      expect(SessionCaissePoste.validerBon(m, b.fiche!, role: 'comptable', maintenant: auj).ok, isTrue);
      m.utilisateur = auteur;
      // Alerte : 500 en caisse pour 1 500 de remboursements en attente ; le coffre n'est pas réglé : refus nommé qui dit où le régler.
      expect(SessionCaissePoste.liquidite(m, auj).alerte!.code, codeAlerteLiquiditeDeTest);
      final sans = SessionCaissePoste.alimenter(m, role: 'comptable', montant: 5000, maintenant: auj);
      expect(sans.refus!.code, codeAlimentationCompteCoffre);
      expect(sans.refus!.geste, contains('paramètres'));
      expect(m.collection(colMouvementsCaisse).toutes, isEmpty);
      // Le comptable (administrateur) règle le compte du coffre.
      final ok = ServiceValidationsDeposees.de(m).reglerSousGeste(cleCaisseCompteCoffre, '572000', '2026-11-23', role: 'admin', acteur: 'A', estMere: true);
      expect(ok.refus, isNull, reason: '${ok.refus}');
      expect(SessionCaissePoste.compteCoffre(m, auj), '572000');
      final r = SessionCaissePoste.alimenter(m, role: 'comptable', montant: 5000, maintenant: auj, motif: 'Fond de roulement');
      expect(r.mouvement!['approuvePar'], isNotEmpty, reason: 'mouvement signé par son auteur');
      expect(r.ok, isTrue, reason: '${r.refus}');
      final ecr = m.collection('ecritures').toutes;
      expect(ecr, hasLength(2));
      expect(som(ecr, 'debit'), som(ecr, 'credit'), reason: 'RG-10');
      expect(ecr.firstWhere((e) => (e['debit'] as num) > 0)['compte'], compteCaisse);
      expect(ecr.firstWhere((e) => (e['credit'] as num) > 0)['compte'], '572000');
      // Aucune recette : la session voit 500 + 5 000 d'espèces, l'alerte de liquidité tombe.
      final liq = SessionCaissePoste.liquidite(m, auj);
      expect(liq.especes, 5500);
      expect(liq.alerte, isNull);
      expect(m.collection(colMouvementsCaisse).toutes.single['sens'], sensAlimentation);
      // Le rôle sans le geste « Approvisionner la caisse » n'alimente pas (le caissier non plus, d'origine).
      expect(SessionCaissePoste.alimenter(m, role: 'caissier', montant: 100, maintenant: auj).refus!.code, codeSessionGesteReserve);
    });

    testWidgets('l’écran : « Approvisionner la caisse depuis le coffre » (comptable, session ouverte d’un caissier) pose le mouvement signé et la ligne de journal', (t) async {
      final m = jeu(plus: {
        'parametres': <Map<String, Object?>>[],
      });
      ServiceValidationsDeposees.de(m).reglerSousGeste(cleCaisseCompteCoffre, '572000', '2026-11-23', role: 'admin', acteur: 'A', estMere: true);
      await ouvrirEcran(t, m, 'm8-remboursements-caisse', 'comptable');
      // La session s'ouvre APRÈS l'ouverture de l'écran (celle du caissier) ; le comptable la choisit et l'approvisionne.
      SessionCaissePoste.ouvrir(m, role: 'caissier', billetage: fond(1), maintenant: auj);
      await t.pump(const Duration(milliseconds: 200));
      await t.ensureVisible(find.byKey(const Key('remboursements:alimenter')));
      await t.tap(find.byKey(const Key('remboursements:alimenter')));
      await t.pump(const Duration(milliseconds: 300));
      await t.enterText(find.descendant(of: find.byKey(const Key('kit:champ:montant')), matching: find.byType(TextField)), '7000');
      await t.pump();
      await t.tap(find.byKey(const Key('alimentation:valider')));
      await t.pump(const Duration(milliseconds: 300));
      expect(m.collection(colMouvementsCaisse).toutes.single['montant'], 7000);
      expect(m.collection('audit').toutes.any((e) => e['action'] == 'Alimentation de caisse'), isTrue);
      await t.pump(const Duration(seconds: 10));
    });
  });

  group('« Crédits patients » : l\'écran', () {
    testWidgets('le patient et son solde ; l’historique ; l’imputation sur une pièce ; l’ancien écran « Reliquats » garde son sens', (t) async {
      final m = jeu();
      await ouvrirEcran(t, m, DonneesNavigation.ecranCreditsPatients, 'caissier');
      SessionCaissePoste.ouvrir(m, role: 'caissier', billetage: fond(2), maintenant: auj);
      await t.pump(const Duration(milliseconds: 200));
      expect(find.byKey(const Key('credits:note')), findsOneWidget);
      expect(find.textContaining('PATIENT-TEST A.'), findsWidgets);
      await t.ensureVisible(find.byKey(const Key('credits:historique:P1')));
      await t.tap(find.byKey(const Key('credits:historique:P1')));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('credits:historique')), findsOneWidget);
      expect(find.textContaining('AV-2026-0001'), findsWidgets);
      await t.tap(find.text('Fermer').last);
      await t.pump(const Duration(milliseconds: 300));
      // Imputation du crédit (1 500) sur la pièce F1 (2 000) : refus nommé, prestation non couverte entièrement (une ligne ne se règle qu'en entier).
      await t.ensureVisible(find.byKey(const Key('credits:imputer:P1')));
      await t.tap(find.byKey(const Key('credits:imputer:P1')));
      await t.pump(const Duration(milliseconds: 300));
      await t.tap(find.byKey(const Key('credits:imputer:valider')));
      await t.pump(const Duration(milliseconds: 300));
      expect(m.collection(colVersements).toutes, isEmpty, reason: 'le montant de 1 500 ne règle entièrement aucune prestation de 2 000 : refus nommé, rien d’écrit');
      expect(SessionCaissePoste.creditDuPatient(m, 'P1'), 1500);
      await t.pump(const Duration(seconds: 12));
    });

    testWidgets('l’imputation d’un crédit qui couvre une pièce entière la règle, sans espèces', (t) async {
      final m = jeu(plus: {
        'factures': [facture(montant: 1500)]
      });
      await ouvrirEcran(t, m, DonneesNavigation.ecranCreditsPatients, 'caissier');
      SessionCaissePoste.ouvrir(m, role: 'caissier', billetage: fond(2), maintenant: auj);
      await t.pump(const Duration(milliseconds: 200));
      await t.ensureVisible(find.byKey(const Key('credits:imputer:P1')));
      await t.tap(find.byKey(const Key('credits:imputer:P1')));
      await t.pump(const Duration(milliseconds: 300));
      await t.tap(find.byKey(const Key('credits:imputer:valider')));
      await t.pump(const Duration(milliseconds: 300));
      expect(m.collection('factures').parId('F1')!['statutPaiement'], 'soldee');
      expect(m.collection(colVersements).toutes.single['type'], codeTypeCreditPatient);
      expect(SessionCaissePoste.creditDuPatient(m, 'P1'), 0);
      await t.pump(const Duration(seconds: 12));
    });

    testWidgets('sans le geste « Tenir sa caisse » (comptable) : aucune commande d’imputation ; l’écran « Reliquats » se nomme « Reliquats de factures »', (t) async {
      await ouvrirEcran(t, jeu(), DonneesNavigation.ecranCreditsPatients, 'comptable');
      expect(find.byKey(const Key('credits:imputer:P1')), findsNothing);
      await ouvrirEcran(t, jeu(), 'm8-reliquats', 'comptable');
      expect(find.textContaining('Reliquats de factures'), findsWidgets);
    });
  });

  group('nature « Consommable »', () {
    test('la nature de LIGNE ventile le brouillard ; la graine de la nature de FACTURE « Consommables » est en base, « à valider »', () {
      final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
      final n = m.collection('naturesFacture').actives.where((x) => x['libelle'] == 'Consommables').toList();
      expect(n, hasLength(1));
      expect(n.single['aConfirmer'], true);
      expect(n.single['source'], contains('à valider'));
    });
  });
}

const codeAlerteLiquiditeDeTest = 'LIQUIDITE_FAIBLE';
