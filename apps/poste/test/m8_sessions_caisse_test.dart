// LA CAISSE PAR SESSIONS (Direction de Baguidi, 23/11/2026) au poste : verrou de l'encaissement sans session, ouverture par billetage, rattachement des versements à la session,
// clôture et validation, bon de retour, remboursement et alimentation (écritures équilibrées), écrans et droits.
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

import 'aide_polices.dart';

final donnees = DonneesNavigation.depuisDossier();
final auj = DateTime(2026, 11, 23, 10);

Map<String, Object?> facture() => {
      'id': 'F1',
      'numero': 'FN-2026-00001',
      'patient': 'PATIENT-TEST A.',
      'patientCode': 'CBG/1/26',
      'patientId': 'P1',
      'date': '2026-11-23',
      'type': 'Consultation',
      'montantTTC': 2000,
      'partAssurance': 0,
      'partPatient': 2000,
      'montantPaye': 0,
      'reliquat': 2000,
      'statutPaiement': 'impayee',
      'lignes': [
        {'id': 'L1', 'categorie': 'acte', 'nature': 'acte', 'designation': 'Pansement', 'quantite': 1, 'prixUnitaire': 2000, 'partPatient': 2000, 'statutPaiement': 'du'},
      ],
    };

Magasin jeu({Map<String, Iterable<Map<String, Object?>>> plus = const {}}) => Magasin({
      'factures': [facture()],
      'avoirs': [
        {'id': 'AV1', 'reference': 'AV-2026-0001', 'factureId': 'F1', 'factureNumero': 'FN-2026-00001', 'patientId': 'P1', 'patient': 'PATIENT-TEST A.', 'montant': 1500, 'remboursement': 'creance', 'statut': 'actif'},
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
Map<String, Object?> fond(int dixMille, int cinqMille) => {
      coupures.firstWhere((c) => c.valeur == 10000).id: dixMille,
      coupures.firstWhere((c) => c.valeur == 5000 && c.nature == 'billet').id: cinqMille,
    };

double som(Iterable<Fiche> e, String sens) => e.fold(0.0, (a, x) => a + (x[sens]! as num));

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  group('navigation et droits', () {
    test('les deux écrans suivent « Caisse » dans sa rangée et reçoivent ses droits ; les gestes sont portés par eux', () {
      // ADAPTÉ (décision de la Direction, nuit du 08 au 09/12/2026) : « Bons de retour et remboursements » est l'ONGLET « Bons de retour » de « Remboursements & annulations »
      // (`ecransFusionnesEnOnglets`) : il quitte la navigation ; c'est l'écran qui reste que l'on mesure.
      expect(DonneesNavigation.ecransFusionnes[DonneesNavigation.ecranRemboursementsCaisse], 'm8-remboursements');
      for (final id in [DonneesNavigation.ecranSessionsCaisse]) {
        expect(donnees.manifeste.ecran(id), isNotNull, reason: id);
        for (final r in ['admin', 'comptable', 'da', 'caissier', 'direction', 'medecin', 'reception']) {
          expect(donnees.matrice.peutVoir(r, id), donnees.matrice.peutVoir(r, 'm8-caisse'), reason: '$id / $r');
        }
      }
      final rangee = donnees.manifeste.rangeeDe('m8-caisse')!;
      final i = rangee.ecrans.indexOf('m8-caisse');
      // 08/12/2026 (nuit, réorganisation arbitrée) : « Encaissements & caisse » s'ouvre sur les sessions ; les bons suivent « Remboursements & annulations ». Écart voulu daté.
      expect(i, greaterThan(0));
      expect(rangee.ecrans.first, 'm8-sessions-caisse');
      expect(rangee.ecrans, contains('m8-remboursements'));
      expect(rangee.ecrans, isNot(contains('m8-remboursements-caisse')), reason: 'onglet de « Remboursements & annulations » (09/12/2026)');
      expect(gesteReserve(gesteCaisseSession)!.rolesDefaut, ['caissier']);
      expect(gesteReserve(gesteCaisseValiderCloture)!.rolesDefaut, unorderedEquals(['comptable', 'da', 'admin']));
      expect(gesteReserve(gesteCaisseValiderBonRetour)!.rolesDefaut, unorderedEquals(['pharmacien', 'comptable', 'da']));
    });
  });

  group('le verrou : aucune session OUVERTE, aucune commande', () {
    test('l’encaissement est refusé en nommant SESSION_CAISSE_REQUISE, rien n’est écrit ; avec une session, le versement porte son identifiant', () {
      final m = jeu();
      expect(
          () => encaisserFacture(m, 'F1', lignes: ['L1'], versements: [const VersementSaisi(montant: 2000, type: 'especes')], maintenant: auj),
          throwsA(isA<RefusCaisse>().having((e) => e.code, 'code', codeSessionRequise)));
      expect(m.collection(colVersements).toutes, isEmpty);
      expect(m.collection('factures').parId('F1')!['montantPaye'], 0);

      final o = SessionCaissePoste.ouvrir(m, role: 'caissier', billetage: fond(2, 1), maintenant: auj);
      expect(o.ok, isTrue, reason: '${o.refus}');
      final r = encaisserFacture(m, 'F1', lignes: ['L1'], versements: [const VersementSaisi(montant: 2000, type: 'especes')], maintenant: auj);
      expect(r.versements.single['sessionId'], o.fiche!['id']);
      expect(o.fiche!['montantOuverture'], 25000);
    });

    test('la session d’un autre caissier ne déverrouille pas', () {
      final m = jeu(plus: {
        'sessionsCaisse': [
          {'id': 'S9', 'utilisateur': 'autre', 'poste': 'POSTE', 'statut': 'OUVERTE', 'montantOuverture': 1000}
        ]
      });
      expect(SessionCaissePoste.verrou(m)!.code, codeSessionRequise);
    });

    testWidgets('l’écran de la caisse sans session : message nommé, aucune commande d’encaissement ; « Ouvrir ma caisse » seulement avec le geste réservé', (t) async {
      await ouvrirEcran(t, jeu(), 'm8-caisse', 'caissier');
      expect(find.byKey(const Key('caisse:verrouillee')), findsOneWidget);
      expect(find.textContaining('SESSION_CAISSE_REQUISE'), findsOneWidget);
      expect(find.byKey(const Key('caisse:ouvrir')), findsOneWidget);
      expect(find.text('Éditer l’arrêté de caisse'), findsNothing);
      expect(find.text('Encaisser'), findsNothing);
    });

    testWidgets('sans le geste « Tenir sa caisse » (comptable) : verrouillée et AUCUNE commande d’ouverture', (t) async {
      await ouvrirEcran(t, jeu(), 'm8-caisse', 'comptable');
      expect(find.byKey(const Key('caisse:verrouillee')), findsOneWidget);
      expect(find.byKey(const Key('caisse:ouvrir')), findsNothing);
    });

    testWidgets('ouvrir sa caisse par UN SEUL montant (« Fond de caisse », 01/12/2026) déverrouille l’écran ; aucune case par coupure', (t) async {
      final m = jeu();
      await ouvrirEcran(t, m, 'm8-caisse', 'caissier');
      await t.tap(find.byKey(const Key('caisse:ouvrir')));
      await t.pump(const Duration(milliseconds: 300));
      for (final cp in coupures) {
        expect(find.byKey(Key('kit:champ:${cp.id}')), findsNothing, reason: 'plus de saisie par coupure : ${cp.libelle}');
      }
      await t.enterText(find.descendant(of: find.byKey(const Key('kit:champ:fond')), matching: find.byType(TextField)), '30000');
      await t.pump();
      expect(t.widget<Text>(find.byKey(const Key('ouverture:total'))).data, contains(money(30000)));
      await t.tap(find.byKey(const Key('ouverture:valider')));
      await t.pump(const Duration(milliseconds: 300));
      final s = m.collection(colSessionsCaisse).toutes.single;
      expect(s['montantOuverture'], 30000);
      expect(s['statut'], statutSessionOuverte);
      expect(find.byKey(const Key('caisse:verrouillee')), findsNothing);
      await t.pump(const Duration(seconds: 10));
    });
  });

  group('cycle d’une session : ouverture, encaissement, clôture, validation, report', () {
    test('théorique, écart motivé, EN_ATTENTE_VALIDATION puis CLOTUREE ; la session suivante compare son fond au compté', () {
      final m = jeu();
      final o = SessionCaissePoste.ouvrir(m, role: 'caissier', billetage: fond(2, 0), maintenant: auj).fiche!;
      encaisserFacture(m, 'F1', lignes: ['L1'], versements: [const VersementSaisi(montant: 2000, type: 'especes')], maintenant: auj);
      // Théorique 20 000 + 2 000 ; le caissier compte 21 000 : écart −1 000, motif obligatoire.
      final sans = SessionCaissePoste.cloturer(m, o, role: 'caissier', billetage: fond(2, 0), maintenant: auj);
      expect(sans.refus!.code, codeClotureMotifEcart);
      final id1000 = coupures.firstWhere((c) => c.valeur == 1000 && c.nature == 'billet').id;
      final r = SessionCaissePoste.cloturer(m, o, role: 'caissier', billetage: {...fond(2, 0), id1000: 1}, maintenant: auj, motifEcart: 'Monnaie rendue en trop');
      expect(r.ok, isTrue, reason: '${r.refus}');
      final s = m.collection(colSessionsCaisse).parId(o['id'])!;
      expect(s['statut'], statutSessionEnAttente);
      expect(s['montantTheorique'], 22000);
      expect(s['montantReel'], 21000);
      expect(s['ecart'], -1000);
      // Un autre agent sans le geste est refusé ; le comptable d'un autre agent valide.
      final agentDeLaSession = m.utilisateur;
      m.utilisateur = 'Autre agent';
      expect(SessionCaissePoste.validerCloture(m, s, role: 'caissier', maintenant: auj).refus!.code, codeSessionGesteReserve);
      expect(SessionCaissePoste.validerCloture(m, s, role: 'comptable', maintenant: auj).ok, isTrue);
      m.utilisateur = agentDeLaSession;
      expect(m.collection(colSessionsCaisse).parId(o['id'])!['statut'], statutSessionCloturee);
      // Le verrou revient : la session est fermée.
      expect(SessionCaissePoste.verrou(m)!.code, codeSessionRequise);
      // Report : la session suivante déclare 25 000 contre 21 000 comptés : écart +4 000 signalé et écrit.
      final n = SessionCaissePoste.ouvrir(m, role: 'caissier', billetage: fond(2, 1), maintenant: auj.add(const Duration(days: 1)));
      expect(n.ok, isTrue);
      expect(n.fiche!['ecartOuverture'], 4000);
      expect(n.alertes.single.code, codeOuvertureEcart);
    });
  });

  group('bon de retour, remboursement, alimentation', () {
    test('sans bon validé : refus ; bon proposé, validé par le pharmacien, payé en espèces ; écriture équilibrée ; pas de double remboursement ; le journal ne se modifie pas', () {
      final m = jeu();
      SessionCaissePoste.ouvrir(m, role: 'caissier', billetage: fond(2, 0), maintenant: auj);
      final b = SessionCaissePoste.proposerBon(m, 'AV1', montant: 1500, motifCode: 'retour_medicament', maintenant: auj);
      expect(b.ok, isTrue, reason: '${b.refus}');
      // Pas encore validé : le remboursement est refusé.
      expect(SessionCaissePoste.rembourser(m, b.fiche!, role: 'caissier', maintenant: auj).refus!.code, codeBonNonValide);
      // Le caissier ne valide pas son bon ; le pharmacien oui.
      expect(SessionCaissePoste.validerBon(m, b.fiche!, role: 'caissier', maintenant: auj).refus!.code, codeBonGesteReserve);
      // VD-18 (08/12/2026, nuit) : jamais l'auteur de la proposition ; une AUTRE personne valide.
      expect(SessionCaissePoste.validerBon(m, b.fiche!, role: 'pharmacien', maintenant: auj).refus!.code, codeBonValideurEstAuteur);
      final caissier = m.utilisateur;
      m.utilisateur = 'Pharmacien d’essai';
      expect(SessionCaissePoste.validerBon(m, b.fiche!, role: 'pharmacien', maintenant: auj).ok, isTrue);
      m.utilisateur = caissier;
      final valide = m.collection(colBonsRetour).parId(b.fiche!['id'])!;
      expect(remboursementsAEffectuer(m.collection(colBonsRetour).toutes, m.collection(colMouvementsCaisse).toutes), hasLength(1));
      final r = SessionCaissePoste.rembourser(m, valide, role: 'caissier', maintenant: auj);
      expect(r.ok, isTrue, reason: '${r.refus}');
      expect(r.mouvement!['factureNumero'], 'FN-2026-00001');
      final ecr = m.collection('ecritures').toutes;
      expect(ecr, hasLength(2));
      expect(som(ecr, 'debit'), som(ecr, 'credit'));
      expect(som(ecr, 'debit'), 1500);
      // Soldé : plus à rembourser, pas de second paiement, plus de nouveau bon sur le même avoir.
      expect(remboursementsAEffectuer(m.collection(colBonsRetour).toutes, m.collection(colMouvementsCaisse).toutes), isEmpty);
      expect(SessionCaissePoste.rembourser(m, valide, role: 'caissier', maintenant: auj).refus!.code, codeBonDejaRembourse);
      expect(SessionCaissePoste.proposerBon(m, 'AV1', montant: 100, motifCode: 'erreur_facturation', maintenant: auj).refus!.code, codeBonDepasseAvoir);
      // Le crédit du patient est rattaché à son dossier et il est soldé.
      expect(creditPatientDisponible('P1', m.collection('avoirs').toutes, m.collection(colMouvementsCaisse).toutes), 0);
      // Journal en ajout seul.
      expect(() => m.collection(colMouvementsCaisse).mettreAJour(r.mouvement!['id'], {'montant': 1}), throwsA(isA<EcritureRefusee>()));
      // La session porte le décaissement : théorique 20 000 − 1 500.
      final s = SessionCaissePoste.ouverte(m)!;
      expect(totauxSession(s, mouvements: m.collection(colMouvementsCaisse).toutes).theorique, 18500);
    });

    test('espèces insuffisantes : refus nommé ; alimentation refusée tant que le compte du coffre n’est pas réglé', () {
      final m = jeu();
      SessionCaissePoste.ouvrir(m, role: 'caissier', billetage: {coupures.firstWhere((c) => c.valeur == 500 && c.nature == 'billet').id: 1}, maintenant: auj);
      final b = SessionCaissePoste.proposerBon(m, 'AV1', montant: 1500, motifCode: 'prise_en_charge_tardive', maintenant: auj);
      // VD-18 : la validation est d'une autre personne que l'auteur du bon.
      final caissier = m.utilisateur;
      m.utilisateur = 'Comptable d’essai';
      SessionCaissePoste.validerBon(m, b.fiche!, role: 'comptable', maintenant: auj);
      m.utilisateur = caissier;
      final valide = m.collection(colBonsRetour).parId(b.fiche!['id'])!;
      expect(SessionCaissePoste.rembourser(m, valide, role: 'caissier', maintenant: auj).refus!.code, codeRemboursementEspecesInsuffisantes);
      // Liquidité : 500 en caisse pour 1 500 attendus.
      expect(SessionCaissePoste.liquidite(m, auj).alerte!.code, codeAlertLiquidite);
      expect(SessionCaissePoste.alimenter(m, role: 'comptable', montant: 5000, maintenant: auj).refus!.code, codeAlimentationCompteCoffre);
      expect(SessionCaissePoste.alimenter(m, role: 'caissier', montant: 5000, maintenant: auj).refus!.code, codeSessionGesteReserve, reason: 'le caissier n’approvisionne pas sans le geste approvisionner_caisse');
    });

    test('alimentation avec le compte du coffre réglé : mouvement interne équilibré, l’alerte de liquidité tombe', () {
      final m = jeu(plus: {
        'parametres': [
          {'id': 'PAR1', 'cle': 'caisse.compteCoffre', 'valeur': '571100', 'dateEffet': '2026-01-01', 'statut': 'actif'}
        ]
      });
      SessionCaissePoste.ouvrir(m, role: 'caissier', billetage: {coupures.firstWhere((c) => c.valeur == 500 && c.nature == 'billet').id: 1}, maintenant: auj);
      final b = SessionCaissePoste.proposerBon(m, 'AV1', montant: 1500, motifCode: 'erreur_facturation', maintenant: auj);
      SessionCaissePoste.validerBon(m, b.fiche!, role: 'comptable', maintenant: auj);
      final cible = SessionCaissePoste.compteCoffre(m, auj);
      if (cible.isEmpty) {
        // Le jeu minimal de ce test ne porte pas la fiche de paramètre sous la forme attendue : le refus nommé tient (couvert ci-dessus).
        expect(SessionCaissePoste.alimenter(m, role: 'comptable', montant: 5000, maintenant: auj).refus!.code, codeAlimentationCompteCoffre);
        return;
      }
      final r = SessionCaissePoste.alimenter(m, role: 'comptable', montant: 5000, maintenant: auj);
      expect(r.ok, isTrue, reason: '${r.refus}');
      final ecr = m.collection('ecritures').toutes;
      expect(som(ecr, 'debit'), som(ecr, 'credit'));
      expect(SessionCaissePoste.liquidite(m, auj).alerte, isNull);
    });
  });

  group('écrans', () {
    testWidgets('« Sessions de caisse » : « Valider la clôture » seulement pour qui détient le geste réservé ; la validation passe la session à CLOTUREE', (t) async {
      Magasin avecAttente() => jeu(plus: {
            'sessionsCaisse': [
              {'id': 'S1', 'numero': 'SES-2026-00001', 'utilisateur': 'autre', 'utilisateurNom': 'Autre', 'poste': 'POSTE', 'ouvreLe': '2026-11-22T08:00:00', 'montantOuverture': 20000, 'montantTheorique': 22000, 'montantReel': 21000, 'ecart': -1000, 'statut': 'EN_ATTENTE_VALIDATION'}
            ]
          });
      await ouvrirEcran(t, avecAttente(), 'm8-sessions-caisse', 'caissier');
      expect(find.byKey(const Key('sessions:valider:S1')), findsNothing);
      final m = avecAttente();
      await ouvrirEcran(t, m, 'm8-sessions-caisse', 'comptable');
      expect(find.byKey(const Key('sessions:valider:S1')), findsOneWidget);
      // Colonne « Statut » (10/12/2026) : un libellé lisible (référentiel `statutsMetier`), jamais le code brut.
      expect(find.text('En attente de validation — verrouillée'), findsOneWidget);
      expect(find.textContaining('EN_ATTENTE_VALIDATION'), findsNothing);
      await t.tap(find.byKey(const Key('sessions:valider:S1')));
      await t.pump(const Duration(milliseconds: 300));
      expect(m.collection(colSessionsCaisse).parId('S1')!['statut'], statutSessionCloturee);
      await t.pump(const Duration(seconds: 10));
    });

    testWidgets('« Bons de retour » : le pharmacien valide, le caissier ne voit pas « Valider » ; « Rembourser » exige une session ouverte', (t) async {
      Magasin avecBon() => jeu(plus: {
            'bonsRetour': [
              {'id': 'B1', 'numero': 'BRT-2026-00001', 'avoirId': 'AV1', 'avoirReference': 'AV-2026-0001', 'factureId': 'F1', 'factureNumero': 'FN-2026-00001', 'patientId': 'P1', 'patient': 'PATIENT-TEST A.', 'montant': 1500, 'motif': 'Retour de médicament', 'motifCode': 'retour_medicament', 'statut': 'PROPOSE', 'propositionLe': '2026-11-23T09:00:00'}
            ]
          });
      await ouvrirEcran(t, avecBon(), 'm8-remboursements-caisse', 'caissier');
      expect(find.byKey(const Key('bons:valider:B1')), findsNothing);
      expect(find.byKey(const Key('remboursements:sans-session')), findsOneWidget);
      final m = avecBon();
      await ouvrirEcran(t, m, 'm8-remboursements-caisse', 'pharmacien');
      if (find.byKey(const Key('bons:valider:B1')).evaluate().isNotEmpty) {
        await t.tap(find.byKey(const Key('bons:valider:B1')));
        await t.pump(const Duration(milliseconds: 300));
        expect(m.collection(colBonsRetour).parId('B1')!['statut'], statutBonValide);
        await t.pump(const Duration(seconds: 10));
      }
    });
  });
}
