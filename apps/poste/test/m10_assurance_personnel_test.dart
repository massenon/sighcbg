// ASSURANCE DU PERSONNEL — MODULE M10 (Direction, 06/12/2026) : prise en charge interne à 100 %, hors recettes, hors comptabilité, NON FISCALISÉE.
// Navigation et droits dérivés des quatre écrans ; émission d'un bon (aucune facture, aucune écriture, sortie de stock « Dotation personnel M10 » au PAMP) ; plafond,
// dérogation réservée ; famille (dossier patient propre, création rapide) ; départ (clôture en cascade) ; vérification d'un bon par son QR interne.
// Données d'essai fictives : aucun agent, aucun tarif ni aucune limite de la clinique.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/modules/m10/rhc_assurance_m10.dart';
import 'package:sigh_poste/modules/m10/rhc_assurance_service.dart';

import 'aide_polices.dart';

final donnees = DonneesNavigation.depuisDossier();
final auj = DateTime(2026, 12, 6, 10);

const ecrans = [DonneesNavigation.ecranAssuranceTableau, DonneesNavigation.ecranAssuranceRepertoire, DonneesNavigation.ecranAssuranceFiche, DonneesNavigation.ecranAssuranceBons, DonneesNavigation.ecranAssuranceVerifierBon];

Map<String, Object?> reglage(String cle, Object valeur) => {'id': 'PAR-$cle', 'cle': cle, 'famille': 'rh', 'type': valeur is int ? 'entier' : 'choix', 'valeur': valeur, 'dateEffet': null, 'version': 1, 'statut': 'actif'};

Magasin jeu({List<Map<String, Object?>> parametres = const [], List<Map<String, Object?>> bons = const [], List<Map<String, Object?>> membres = const []}) => Magasin({
      'audit': const [],
      'ecritures': const [],
      'factures': const [],
      'personnel': [
        {'id': 'ag-1', 'matricule': 'M-001', 'nom': 'AGENT', 'prenom': 'Premier', 'nomComplet': 'AGENT Premier', 'service': 'Laboratoire', 'poste': 'Technicien', 'statut': 'actif'},
        {'id': 'ag-2', 'matricule': 'M-002', 'nom': 'AGENT', 'prenom': 'Second', 'nomComplet': 'AGENT Second', 'service': 'Maternité', 'poste': 'Sage-femme', 'statut': 'actif'},
      ],
      'patients': [
        {'id': 'p-ag1', 'code': 'ESSAI/1/26', 'nom': 'AGENT', 'prenom': 'Premier', 'sexe': 'M', 'dateNaissance': '1985-02-01', 'personnelId': 'ag-1', 'statut': 'actif'},
        {'id': 'p-conj', 'code': 'ESSAI/2/26', 'nom': 'CONJOINT', 'prenom': 'Essai', 'sexe': 'F', 'dateNaissance': '1987-05-01', 'statut': 'actif'},
        {'id': 'p-enf', 'code': 'ESSAI/3/26', 'nom': 'ENFANT', 'prenom': 'Essai', 'sexe': 'M', 'dateNaissance': '2015-09-01', 'statut': 'actif'},
      ],
      'produits': [
        {'id': 'prd-1', 'code': 'PA', 'designation': 'Produit A', 'unite': 'Boîte', 'prixAchat': 600, 'cump': 650, 'stockGros': 0, 'stockDetail': 10, 'stock': 10, 'statut': 'actif'},
      ],
      'lots': [
        {'id': 'lot-1', 'produitId': 'prd-1', 'numeroLot': 'L-A1', 'datePeremption': '2028-01-31', 'quantiteRestante': 10, 'statut': 'actif'},
      ],
      'mouvements': const [],
      parCollectionParametres: parametres,
      colAyantsDroitPersonnel: membres,
      colBonsPersonnel: bons,
      colDroitsAssurancePersonnel: const [],
    }, 'POSTE');

const consultation = PrestationM10(cle: 'acte:C1', nature: apLigneActe, refId: 'a-1', code: 'C1', designation: 'Consultation d’essai', service: 'Médecine générale', prixUnitaire: 5000);
const produitA = PrestationM10(cle: 'produit:prd-1', nature: apLigneProduit, refId: 'prd-1', code: 'PA', designation: 'Produit A', service: apServicePharmacie, prixUnitaire: 650);

Map<String, Object?> bonEssai(String id, {String statut = apBonValide, int prix = 5000}) => {
      'id': id,
      'numero': 'PEC-M10-2026-0000${id.substring(1)}',
      'date': '2026-12-01T09:00:00.000',
      'agentId': 'ag-1',
      'agent': 'AGENT Premier',
      'matricule': 'M-001',
      'serviceAgent': 'Laboratoire',
      'lien': apLienAgent,
      'patientId': 'p-ag1',
      'patientCode': 'ESSAI/1/26',
      'beneficiaire': 'AGENT Premier',
      'service': 'Médecine générale',
      'lignes': [
        {'id': 'L001', 'nature': apLigneActe, 'designation': 'Consultation d’essai', 'service': 'Médecine générale', 'quantite': 1, 'prixUnitaire': prix}
      ],
      'statutBon': statut,
      'emisPar': 'Essai',
      'statut': 'actif',
    };

Future<void> ouvrir(WidgetTester t, Magasin m, String ecran, {String role = 'rh'}) async {
  m.horloge = () => auj;
  t.view.physicalSize = const Size(1700, 2600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(key: UniqueKey(), donnees: donnees, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: ecran, magasin: m, horloge: () => auj));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> cliquer(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  await t.pump(const Duration(milliseconds: 400));
}

ControleurFormulaire formulaire(WidgetTester t) => t.widget<FormulaireSigh>(find.byType(FormulaireSigh).last).controleur;

void main() {
  setUpAll(chargerPolices);
  setUp(() => apAgentChoisi.value = null);

  test('les écrans suivent « Assurance du personnel » au ruban Assurance (08/12/2026, plus au ruban RH), dans l’ordre, avec ses droits ; le tableau de bord y est fondu', () {
    final rangee = donnees.manifeste.rangeeDe(DonneesNavigation.ecranModeleAssurancePersonnel)!;
    expect(rangee.domaine, 'Assurance');
    expect(rangee.label, DonneesNavigation.libelleRangeeAssurancePersonnel);
    final i = rangee.ecrans.indexOf(DonneesNavigation.ecranModeleAssurancePersonnel);
    expect(rangee.ecrans.sublist(i + 1, i + 5), ecrans.skip(1));
    expect(donnees.manifeste.ecran(DonneesNavigation.ecranAssuranceTableau), isNull, reason: 'fondu : plus d’entrée au ruban, à la recherche ni au plan du site');
    expect(DonneesNavigation.ecranOuvert(DonneesNavigation.ecranAssuranceTableau), DonneesNavigation.ecranModeleAssurancePersonnel, reason: 'l’ancien identifiant est un alias');
    for (final e in ecrans.take(4)) {
      if (e != DonneesNavigation.ecranAssuranceTableau) expect(donnees.manifeste.ecran(e), isNotNull, reason: e);
      for (final r in ['admin', 'rh', 'da', 'direction', 'caissier', 'medecin', 'comptable']) {
        expect(donnees.matrice.peutVoir(r, e), donnees.matrice.peutVoir(r, DonneesNavigation.ecranModeleAssurancePersonnel), reason: '$e / $r');
      }
    }
  });

  test('« Vérifier un bon M10 » est ouvert aux postes qui exécutent (laboratoire, imagerie, pharmacie), par leur geste', () {
    const e = DonneesNavigation.ecranAssuranceVerifierBon;
    // « M10 » quitte les libellés visibles (Direction, 08/12/2026) ; l'identifiant `m10-verifier-bon` reste.
    expect(donnees.manifeste.ecran(e)!.label, 'Vérifier un bon');
    for (final r in ['laborantin', 'responsable_radiologie', 'echographiste', 'pharmacien', 'caissier']) {
      // Un rôle archivé à la clinique n'ouvre rien, quel que soit son geste d'origine.
      expect(donnees.matrice.peutVoir(r, e), !donnees.matrice.estArchive(r), reason: r);
      expect(donnees.matrice.peutVoir(r, DonneesNavigation.ecranAssuranceBons), donnees.matrice.peutVoir(r, DonneesNavigation.ecranModeleAssurancePersonnel), reason: 'rien d’autre du module : $r');
    }
    for (final r in ['reception', 'comptable']) {
      expect(donnees.matrice.peutVoir(r, e), donnees.matrice.peutVoir(r, DonneesNavigation.ecranModeleAssurancePersonnel), reason: r);
    }
  });

  group('service : le bon est interne, jamais une facture', () {
    test('émettre : aucune facture, aucune écriture ; médicaments sortis du stock au PAMP (« Dotation personnel M10 ») ; numéro de la série propre', () {
      final m = jeu()..horloge = () => auj;
      final svc = AssurancePersonnelPoste(m);
      final r = svc.emettre(agentId: 'ag-1', lignes: [(prestation: consultation, quantite: 1), (prestation: produitA, quantite: 2)], date: auj, auteur: 'RESPONSABLE Essai');
      expect(r.refus, isNull);
      final bon = r.bon!;
      expect(bon['numero'], numeroFormate(apSerieBons, date: auj, rang: 1));
      expect(apValeurBon(bon), 6300, reason: 'tarif de l’acte + PAMP du médicament');
      expect(m.collection('factures').toutes, isEmpty);
      expect(m.collection('ecritures').toutes, isEmpty);
      expect(m.collection('produits').parId('prd-1')!['stockDetail'], 8);
      expect(m.collection('lots').parId('lot-1')!['quantiteRestante'], 8);
      final mv = m.collection('mouvements').toutes.single;
      expect(mv['typeLabel'], stkLibelleDotationPersonnel);
      expect(mv['justificatif'], 'Bon M10 ${bon['numero']}');
      expect(mv['valeur'], 1300);
      // Le ticket interne : le gabarit du moteur, sans rien de fiscal, QR de contrôle interne.
      final entree = svc.entree(bon);
      final texte = lignesBonPersonnel(entree).map((l) => '${l.gauche} ${l.droite ?? ''}').join('\n');
      for (final b in bandeauBonPersonnel) {
        expect(texte, contains(b));
      }
      expect(texte, contains('M10|'));
      expect(texte, contains('|${bon['numero']}|M-001|2026-12-06|6300'));
      expect(texte, isNot(contains('MECeF')));
      expect(entree.beneficiaire, isNull, reason: 'l’agent lui-même');
    });

    test('RG-03 : le stock ne couvre pas la demande → refus nommé, RIEN n’est écrit', () {
      final m = jeu()..horloge = () => auj;
      final svc = AssurancePersonnelPoste(m);
      final r = svc.emettre(agentId: 'ag-1', lignes: [(prestation: produitA, quantite: 50)], date: auj, auteur: 'RESPONSABLE Essai');
      expect(r.refus!.code, 'STOCK_INSUFFISANT');
      expect(svc.bons.toutes, isEmpty);
      expect(m.collection('mouvements').toutes, isEmpty);
      expect(m.collection('produits').parId('prd-1')!['stockDetail'], 10);
    });

    test('M10-PLF-03 : dépassement bloqué ; dérogation refusée sans le geste, accordée avec, horodatée et journalisée', () {
      final m = jeu(parametres: [reglage(apClePlafondMode, apPlafondFoyer), reglage(apClePlafondAnnuel, 8000)], bons: [bonEssai('B1')])..horloge = () => auj;
      final svc = AssurancePersonnelPoste(m);
      final lignes = [(prestation: consultation, quantite: 1)];
      final bloque = svc.emettre(agentId: 'ag-1', lignes: lignes, date: auj, auteur: 'AGENT Essai');
      expect(bloque.refus!.code, 'M10_PLF_03_DEPASSEMENT');
      expect(bloque.refus!.geste, contains('caisse normale'));
      expect(svc.emettre(agentId: 'ag-1', lignes: lignes, date: auj, auteur: 'AGENT Essai', motifDerogation: 'Urgence').refus!.code, 'GESTE_RESERVE');
      expect(svc.bons.toutes.length, 1);
      final ok = svc.emettre(agentId: 'ag-1', lignes: lignes, date: auj, auteur: 'RESPONSABLE Essai', motifDerogation: 'Urgence vitale', peutDeroger: true);
      expect(ok.refus, isNull);
      expect(ok.bon!['derogation'], {'par': 'RESPONSABLE Essai', 'le': auj.toIso8601String(), 'motif': 'Urgence vitale', 'depassement': 2000.0});
      expect(m.collection('audit').toutes.any((a) => a['action'] == 'Dérogation au plafond'), isTrue);
    });

    test('famille, départ en cascade, puis plus aucun bon ; dossiers et historique conservés', () {
      final m = jeu(bons: [bonEssai('B1')])..horloge = () => auj;
      final svc = AssurancePersonnelPoste(m);
      final conj = svc.ajouterMembre('ag-1', {'patientId': 'p-conj', 'lien': apLienConjoint}, date: auj, auteur: 'RESPONSABLE Essai');
      expect(conj.refus, isNull);
      expect(conj.avertissements, hasLength(1), reason: 'M10-FAM-03 : justificatif averti par défaut');
      expect(svc.ajouterMembre('ag-2', {'patientId': 'p-conj', 'lien': apLienConjoint}, date: auj, auteur: 'X').refus!.code, 'M10_FAM_04_DEJA_AYANT_DROIT');
      expect(svc.ajouterMembre('ag-1', {'patientId': 'p-ag1', 'lien': apLienConjoint}, date: auj, auteur: 'X').refus!.code, 'M10_FAM_01_DOSSIER_DE_L_AGENT');
      final c = svc.cloturer('ag-1', date: '2026-12-05', motif: 'Fin de contrat', auteur: 'RESPONSABLE Essai');
      expect(c.refus, isNull);
      expect(c.membres, 1);
      expect(svc.statutMembre(svc.membres.parId(conj.fiche!['id'])!, auj), apMembreDesactive);
      expect(svc.emettre(agentId: 'ag-1', lignes: [(prestation: consultation, quantite: 1)], date: auj, auteur: 'X').refus!.code, 'M10_DROITS_CLOS');
      expect(m.collection('patients').parId('p-conj'), isNotNull);
      expect(svc.bons.actives, hasLength(1));
      expect(svc.verifier(svc.bons.parId('B1'), date: auj, auteur: 'X').statut, apVerifExpireDepart);
      final bloque = svc.verifier(svc.bons.parId('B1'), date: auj, lieu: 'pharmacie', peutExecuter: true, auteur: 'X');
      expect((bloque.executable, bloque.code), (false, 'M10_BON_EXPIRE_DEPART'));
      expect(svc.bons.parId('B1')!['executions'], isNull, reason: 'exécution bloquée : rien n’est écrit sur le bon');
      expect(svc.cloturer('ag-1', date: '2026-12-06', motif: 'Encore', auteur: 'X').refus!.code, 'M10_DROITS_DEJA_CLOS');
    });

    test('annuler : motif obligatoire ; un bon sans médicament s’annule et ne compte plus ; un bon avec médicaments exige la réintégration du stock', () {
      final m = jeu(bons: [bonEssai('B1')])..horloge = () => auj;
      final svc = AssurancePersonnelPoste(m);
      expect(svc.annuler(svc.bons.parId('B1')!, motif: ' ', auteur: 'X')!.code, 'M10_BON_ANNULATION_MOTIF');
      expect(svc.annuler(svc.bons.parId('B1')!, motif: 'Erreur', auteur: 'RESPONSABLE Essai'), isNull);
      expect(svc.bons.parId('B1')!['statutBon'], apBonAnnule);
      expect(apConsommation(svc.bons.actives, agentId: 'ag-1', annee: 2026), 0);
      final avecProduit = svc.emettre(agentId: 'ag-1', lignes: [(prestation: produitA, quantite: 1)], date: auj, auteur: 'X').bon!;
      expect(svc.annuler(avecProduit, motif: 'Erreur', auteur: 'X')!.code, 'M10_BON_REINTEGRATION_STOCK');
      expect(svc.bons.parId(avecProduit['id'])!['statutBon'], apBonValide);
    });
  });

  testWidgets('répertoire : suit la liste du personnel ; plafond, consommé, solde ; clôture absente sans le droit', (t) async {
    final m = jeu(parametres: [reglage(apClePlafondMode, apPlafondFoyer), reglage(apClePlafondAnnuel, 8000)], bons: [bonEssai('B1')]);
    await ouvrir(t, m, DonneesNavigation.ecranAssuranceRepertoire);
    expect(find.byKey(const Key('m10ap:repertoire')), findsOneWidget);
    expect(find.text('AGENT Premier'), findsWidgets);
    expect(find.text('AGENT Second'), findsWidgets);
    expect(find.text(money(8000)), findsWidgets, reason: 'plafond');
    expect(find.text(money(5000)), findsWidgets, reason: 'consommé');
    expect(find.text(money(3000)), findsWidgets, reason: 'solde');
    expect(find.byKey(const Key('m10ap:reglages')), findsOneWidget);
    for (final commande in ['Nouveau', 'Importer', 'Supprimer']) {
      expect(find.text(commande), findsNothing, reason: commande);
    }
    expect(find.byTooltip('Clôturer les droits (départ)'), findsNWidgets(2));
    // Clôture par l'écran : motif obligatoire, cascade.
    await cliquer(t, find.byTooltip('Clôturer les droits (départ)').first);
    final agentClos = '${AssurancePersonnelPoste(m).repertoire(auj).first['agentId']}';
    formulaire(t).poser('motif', 'Démission');
    await cliquer(t, find.byKey(const Key('m10ap:cloturer-ok')));
    expect(m.collection(colDroitsAssurancePersonnel).toutes.length, 1);
    expect(m.collection(colDroitsAssurancePersonnel).toutes.single['clotureMotif'], 'Démission');
    expect(find.byTooltip('Clôturer les droits (départ)'), findsOneWidget, reason: 'droits clos : la commande est absente');
    expect(agentClos, isNotEmpty);
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('fiche agent et famille : identité et droits, ajout d’un ayant droit avec création rapide du dossier patient (M10-FAM-01)', (t) async {
    final m = jeu(bons: [bonEssai('B1')]);
    apAgentChoisi.value = 'ag-1';
    await ouvrir(t, m, DonneesNavigation.ecranAssuranceFiche);
    expect(find.byKey(const Key('m10ap:fiche-statut')), findsOneWidget);
    expect(find.textContaining('ESSAI/1/26'), findsWidgets, reason: 'dossier patient lié');
    expect(find.textContaining('Illimité'), findsWidgets, reason: 'graine vide : aucun plafond');
    expect(find.text('Aucun ayant droit déclaré.'), findsOneWidget);
    expect(find.byTooltip('Réimprimer le ticket interne'), findsOneWidget);
    final patients = m.collection('patients').toutes.length;
    await cliquer(t, find.byKey(const Key('m10ap:ajouter-membre')));
    final f = formulaire(t);
    f.poser('lien', apLienEnfant);
    f.poser('patientId', '__nouveau__');
    await t.pump();
    f.poser('nom', 'ENFANT');
    f.poser('prenom', 'Nouveau');
    f.poser('sexe', 'F');
    f.poser('dateNaissance', '2020-03-04');
    f.poser('justificatifIntitule', 'Acte de naissance');
    await cliquer(t, find.byKey(const Key('m10ap:membre-ok')));
    expect(m.collection('patients').toutes.length, patients + 1, reason: 'un dossier patient propre au membre');
    final membre = m.collection(colAyantsDroitPersonnel).toutes.single;
    final dossier = m.collection('patients').parId(membre['patientId'])!;
    expect(dossier['nom'], 'ENFANT');
    expect('${dossier['code']}', isNotEmpty);
    expect(dossier['personnelId'], isNull);
    expect(find.text('ENFANT Nouveau'), findsWidgets);
    expect(find.text('6 ans'), findsOneWidget, reason: 'âge calculé');
    expect(find.textContaining('fichier manquant'), findsOneWidget, reason: 'M10-FAM-03 : averti');
    await t.pump(const Duration(seconds: 12));
  });

  testWidgets('émission et registre : « Vérifier un bon » par le QR interne, statut, exécution autorisée et journalisée ; ticket interne non fiscalisé', (t) async {
    final m = jeu(bons: [bonEssai('B1'), bonEssai('B2', statut: apBonAnnule)]);
    await ouvrir(t, m, DonneesNavigation.ecranAssuranceBons);
    expect(find.byKey(const Key('m10ap:registre')), findsOneWidget);
    expect(find.text('PEC-M10-2026-00001'), findsWidgets);
    expect(find.byTooltip('Annuler le bon'), findsOneWidget, reason: 'un bon annulé ne s’annule plus : commande absente');
    // Bon valide, lu par le contenu du QR.
    await cliquer(t, find.byKey(const Key('m10ap:verifier')));
    formulaire(t).poser('qr', qrBonPersonnel(codeClinique: 'SIG', numero: 'PEC-M10-2026-00001', matricule: 'M-001', date: DateTime(2026, 12, 1), montant: 5000));
    await cliquer(t, find.byKey(const Key('m10ap:verif-ok')));
    expect(find.byKey(const Key('m10ap:verif-$apVerifValide')), findsOneWidget);
    await cliquer(t, find.byKey(const Key('m10ap:executer')));
    final executions = m.collection(colBonsPersonnel).parId('B1')!['executions'] as List;
    expect(executions.single, containsPair('lieu', 'rh'));
    expect(find.byKey(const Key('m10ap:executer')), findsNothing, reason: 'exécution enregistrée : la commande ne se rejoue pas');
    expect(m.collection('audit').toutes.any((a) => a['action'] == 'Exécution enregistrée d’un bon M10'), isTrue);
    // Bon annulé : aucune exécution proposée.
    formulaire(t).poser('qr', 'PEC-M10-2026-00002');
    await cliquer(t, find.byKey(const Key('m10ap:verif-ok')));
    expect(find.byKey(const Key('m10ap:verif-$apVerifAnnule')), findsOneWidget);
    expect(find.byKey(const Key('m10ap:executer')), findsNothing);
    // Numéro inconnu.
    formulaire(t).poser('qr', 'INCONNU-1');
    await cliquer(t, find.byKey(const Key('m10ap:verif-ok')));
    expect(find.byKey(const Key('m10ap:verif-$apVerifIntrouvable')), findsOneWidget);
    await cliquer(t, find.widgetWithText(BoutonSigh, 'Fermer').last);
    // Le poste du laboratoire : son écran, le bon valide s'exécute ; sans le geste, la commande est absente et le service refuse en le nommant.
    await ouvrir(t, m, DonneesNavigation.ecranAssuranceVerifierBon, role: 'laborantin');
    formulaire(t).poser('qr', 'PEC-M10-2026-00001');
    await cliquer(t, find.byKey(const Key('m10ap:verif-ok')));
    expect(find.byKey(const Key('m10ap:verif-$apVerifValide')), findsOneWidget);
    await cliquer(t, find.byKey(const Key('m10ap:executer')));
    expect((m.collection(colBonsPersonnel).parId('B1')!['executions'] as List).last, containsPair('lieu', 'laborantin'));
    final refuse = AssurancePersonnelPoste(m).verifier(m.collection(colBonsPersonnel).parId('B1'), date: auj, lieu: 'laboratoire', auteur: 'X');
    expect((refuse.executable, refuse.code), (false, 'GESTE_RESERVE'));
    await t.pump(const Duration(seconds: 6));
    await ouvrir(t, m, DonneesNavigation.ecranAssuranceBons);
    // Le ticket interne.
    await cliquer(t, find.byTooltip('Imprimer le ticket interne').first);
    expect(find.byKey(const Key('impression:ticket')), findsOneWidget);
    for (final b in bandeauBonPersonnel) {
      expect(find.textContaining(b), findsWidgets, reason: b);
    }
    expect(find.textContaining('MECeF'), findsNothing);
    await t.pump(const Duration(seconds: 12));
  });

  testWidgets('émission : droits actifs et solde affichés ; un profil sans le droit d’écrire n’a pas l’émission', (t) async {
    final m = jeu(parametres: [reglage(apClePlafondMode, apPlafondFoyer), reglage(apClePlafondAnnuel, 8000)], bons: [bonEssai('B1')]);
    apAgentChoisi.value = 'ag-1';
    await ouvrir(t, m, DonneesNavigation.ecranAssuranceBons);
    final note = t.widget<NoteSigh>(find.byKey(const Key('m10ap:droits-solde')));
    expect(note.texte, contains('Droits actifs'));
    expect(note.texte, contains(money(3000)));
    expect(find.byKey(const Key('m10ap:valider')), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    final lecteur = ['medecin', 'comptable', 'caissier', 'direction', 'da', 'admin']
        .where((r) => donnees.matrice.droit(r, DonneesNavigation.ecranAssuranceBons).lectureSeule)
        .firstOrNull;
    if (lecteur != null) {
      await ouvrir(t, m, DonneesNavigation.ecranAssuranceBons, role: lecteur);
      expect(find.byKey(const Key('m10ap:registre')), findsOneWidget);
      expect(find.byKey(const Key('m10ap:valider')), findsNothing, reason: 'commande interdite : absente');
      expect(find.byTooltip('Annuler le bon'), findsNothing);
    }
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('tableau de bord : agents couverts, valeur des soins, médicaments au PAMP, agents au-delà du plafond ; export et état imprimé', (t) async {
    final m = jeu(parametres: [reglage(apClePlafondMode, apPlafondFoyer), reglage(apClePlafondAnnuel, 4000)], bons: [bonEssai('B1'), bonEssai('B2', statut: apBonAnnule)]);
    await ouvrir(t, m, DonneesNavigation.ecranAssuranceTableau);
    expect(find.text('Agents couverts'), findsOneWidget);
    expect(find.text('Médicaments cédés au PAMP'), findsOneWidget);
    expect(find.text('Au-delà du plafond'), findsWidgets);
    expect(find.byKey(const Key('m10ap:plafonds')), findsOneWidget);
    expect(find.text(apLibellesSituation[apSituationDepassee]!), findsWidgets);
    expect(find.byKey(const Key('m10ap:suivi')), findsOneWidget);
    expect(find.byKey(const Key('tb:exporter:assurance-personnel-m10')), findsOneWidget);
    await cliquer(t, find.byKey(const Key('m10ap:etat-agents')));
    expect(find.textContaining('état de consommation par agent'), findsWidgets);
    await t.pump(const Duration(seconds: 12));
  });

  testWidgets('écran FUSIONNÉ (08/12/2026) : « Assurance du personnel » porte en tête les indicateurs du tableau de bord (4 cartes au plus), puis la liste ; l’ancien identifiant ouvre le même écran', (t) async {
    final m = jeu(parametres: [reglage(apClePlafondMode, apPlafondFoyer), reglage(apClePlafondAnnuel, 4000)], bons: [bonEssai('B1')]);
    for (final id in [DonneesNavigation.ecranModeleAssurancePersonnel, DonneesNavigation.ecranAssuranceTableau]) {
      await ouvrir(t, m, id);
      expect(find.byType(KpiSigh), findsNWidgets(4), reason: '$id : quatre cartes au plus, toutes celles du tableau de bord');
      expect(find.text('Agents couverts'), findsOneWidget, reason: id);
      expect(find.byKey(const Key('m10ap:suivi')), findsOneWidget, reason: id);
      expect(find.byKey(const Key('rhb:filtre:periode')), findsOneWidget, reason: '$id : la liste des prestations suit');
      expect(find.textContaining('Prestations prises en charge'), findsWidgets, reason: '$id : ses chiffres en ligne de synthèse');
      expect(find.text('Assurance du personnel : tableau de bord'), findsNothing, reason: id);
      await t.pump(const Duration(seconds: 2));
    }
  });
}
