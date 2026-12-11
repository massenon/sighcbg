import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/chambres_poste.dart';
import 'package:sigh_poste/donnees/facture_sortie_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/prestations_sejour_poste.dart';
import 'package:sigh_poste/donnees/tarifs_poste.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';
import 'm14_aide.dart';

/// LA FACTURE DE SORTIE CONSOLIDÉE (Direction, 02/12/2026) : tout ce qui a été consommé pendant le séjour et pas encore facturé (soins, administrations, bloc, maternité), au prix du référentiel ;
/// le déjà réglé exclu et dit ; le sans prix signalé ; la sortie bloquée jusqu'à l'émission de la facture, qui s'ouvre d'elle-même ; aucune double facturation, une pièce archivée libère.
final auj = DateTime(2026, 12, 2, 9);

/// Le jeu livré ne porte AUCUN prix (la clinique ne les a pas encore donnés : « à valider », jamais inventé) : l'essai pose ici, dans sa propre base, des prix FICTIFS
/// pour les prestations qu'il consomme (journées HO01 à HO03, soins, bloc, maternité, analyse). Rien de cela ne sort de l'essai.
const _prixEssai = {'HO01': 10000, 'HO02': 20000, 'HO03': 30000, 'SO02': 1000, 'SO03': 1500, 'CH03': 40000, 'CH05': 5000, 'MA02': 25000, 'SO23': 2000};

Magasin jeu() {
  final m = Magasin.depuisDossier(Magasin.collectionsDuJeu, 'assets/donnees/jeu');
  final versions = m.collection(tarCollectionVersions);
  for (final e in _prixEssai.entries) {
    // Le jeu livré porte des prix de départ posés le 03/12/2026 : ils ne sont pas en vigueur aux dates de l'essai (1er et 2 décembre).
    if (versions.toutes.any((v) => v['code'] == e.key && '${v['dateEffet'] ?? ''}'.compareTo('2026-12-01') <= 0)) continue;
    versions.ajouterSansJournal({'id': '${e.key}@essai@1', 'code': e.key, 'version': 1, 'prixNonAssure': e.value, 'etatAssure': 'unique', 'origine': 'migration', 'statut': 'valide'});
  }
  // Le jeu livré porte des admissions de démonstration ; l'essai part d'une salle vide pour ne tester que son séjour.
  final admissions = m.collection('admissions');
  for (final a in admissions.actives.toList()) {
    admissions.archiver('${a['id']}');
  }
  return m;
}

num prixActe(Magasin m, String code) => TarifsPoste.prixActe(m, code, aujourdhui: auj, date: '2026-12-01')!;

/// Un séjour de 3 nuits au premier lit du plan, avec ce qu'il faut consommer.
Map<String, Object?> sejour(Magasin m) {
  ChambresPoste.assurer(m);
  final lit = ChambresPoste.lire(m).firstWhere((c) => c.lits.isNotEmpty).lits.first;
  m.collection('patients').ajouterSansJournal({'id': 'PAT-T1', 'code': 'P-T1', 'nom': 'Essai', 'prenom': 'Patient', 'statut': 'actif'});
  m.collection('admissions').ajouterSansJournal(
      {'id': 'ADM-T1', 'statut': 'en_cours', 'lit': lit, 'patient': 'Patient Essai', 'patientCode': 'P-T1', 'patientId': 'PAT-T1', 'dateEntree': '2026-11-29'});
  return m.collection('admissions').parId('ADM-T1')!;
}

void soin(Magasin m, String id, {String? code = 'SO03', Map<String, Object?> plus = const {}}) => m.collection('soins').ajouterSansJournal({
      'id': id,
      'statut': 'actif',
      'admissionId': 'ADM-T1',
      'patientId': 'PAT-T1',
      'acte': 'Injection',
      'date': '2026-12-01',
      'etat': 'realise',
      if (code != null) 'codePrestation': code,
      ...plus
    });

HosFactureSortie proposer(Magasin m) {
  final r = FactureSortiePoste.proposer(m, m.collection('admissions').parId('ADM-T1')!, jour: auj, dateSortie: '2026-12-02');
  expect(r.ok, isTrue, reason: '${r.refus}');
  return r.facture!;
}

Map<String, Object?> ligne(HosFactureSortie f, String code) => f.lignes.firstWhere((l) => l['codePrestation'] == code);

void main() {
  setUpAll(chargerPolices);
  tearDown(() {
    FactureSortiePoste.enAttente.value = null;
    ToastsSigh.viderPourTests();
  });

  test('séjour sans consommation : la journée seule', () {
    final m = jeu();
    sejour(m);
    final f = proposer(m);
    expect(f.lignes, hasLength(1));
    expect(f.lignes.single['nature'], 'hospitalisation');
    expect(f.journees, 3);
    expect(f.convention, isNot(contains('provisoire')));
  });

  test('soins, administration, bloc et accouchement du séjour s’agrègent au prix du référentiel', () {
    final m = jeu();
    sejour(m);
    soin(m, 'S1');
    soin(m, 'S2');
    m.collection('prescriptions').ajouterSansJournal({
      'id': 'PRS1', 'statut': 'actif', 'admissionId': 'ADM-T1', 'patientId': 'PAT-T1', 'statutPaiement': 'impayee',
      'lignes': [{'acteCode': 'SO02', 'libelle': 'Soins IV', 'nbAdministrations': 1}],
    });
    m.collection('administrations').ajouterSansJournal({'id': 'AD1', 'statut': 'actif', 'prescriptionId': 'PRS1', 'ligneIndex': 0, 'libelle': 'Soins IV', 'patientId': 'PAT-T1', 'dateHeure': '2026-12-01T08:00:00Z'});
    m.collection(colInterventionsBloc).ajouterSansJournal({
      'id': 'INT1', 'statut': 'actif', 'etat': blocEtatTerminee, 'admissionId': 'ADM-T1', 'patientId': 'PAT-T1', 'acte': 'Opération', 'codePrestation': 'CH03', 'codeAnesthesie': 'CH05', 'date': '2026-12-01'
    });
    m.collection('accouchements').ajouterSansJournal({'id': 'ACC1', 'statut': 'actif', 'admissionId': 'ADM-T1', 'patientId': 'PAT-T1', 'type': 'Eutocique', 'dateHeure': '2026-12-01T10:00:00Z'});
    final f = proposer(m);
    expect(ligne(f, 'SO03')['quantite'], 2);
    expect(ligne(f, 'SO03')['prixUnitaire'], prixActe(m, 'SO03'));
    expect(ligne(f, 'SO02')['prixUnitaire'], prixActe(m, 'SO02'), reason: 'l’administration vient de la ligne de la prescription (ancienne forme)');
    expect(ligne(f, 'CH03')['prixUnitaire'], prixActe(m, 'CH03'));
    expect(ligne(f, 'CH05')['prixUnitaire'], prixActe(m, 'CH05'), reason: 'l’anesthésie est une ligne du bloc');
    expect(ligne(f, 'MA02')['prixUnitaire'], prixActe(m, 'MA02'), reason: 'l’accouchement eutocique est lu au référentiel d’actes');
    expect(f.sansPrix, isEmpty);
  });

  test('un acte du bloc d’un autre patient, ou planifié (non terminé), n’entre pas', () {
    final m = jeu();
    sejour(m);
    m.collection(colInterventionsBloc).ajouterSansJournal({'id': 'INT1', 'statut': 'actif', 'etat': blocEtatEnCours, 'admissionId': 'ADM-T1', 'patientId': 'PAT-T1', 'acte': 'Opération', 'codePrestation': 'CH03', 'date': '2026-12-01'});
    soin(m, 'S9', plus: {'etat': 'planifie'});
    expect(proposer(m).lignes, hasLength(1));
  });

  test('ligne sans code ou sans prix : signalée avec son refus nommé, jamais à zéro ; les autres lignes restent', () {
    final m = jeu();
    sejour(m);
    soin(m, 'S1');
    soin(m, 'S2', code: null);
    soin(m, 'S3', code: 'CODE-INCONNU');
    final f = proposer(m);
    expect(f.lignes.map((l) => l['codePrestation']).whereType<String>(), ['SO03']);
    expect(f.sansPrix.map((x) => x.refus.code).toSet(), {'LIGNE_SANS_CODE', 'LIGNE_SANS_PRIX'});
    expect(f.lignes.every((l) => (l['prixUnitaire'] as num) > 0), isTrue);
  });

  test('ce qui est déjà facturé et réglé à la caisse (demande d’analyse payée, soin sur une pièce) est exclu et dit', () {
    final m = jeu();
    sejour(m);
    m.collection('factures').ajouterSansJournal({
      'id': 'FAC-X', 'numero': 'FAC-0100', 'statut': 'actif', 'statutPaiement': 'soldee', 'patientId': 'PAT-T1',
      'lignes': [{'demandeId': 'DEM1', 'designation': 'NFS'}]
    });
    m.collection('demandesAnalyses').ajouterSansJournal({'id': 'DEM1', 'statut': 'actif', 'admissionId': 'ADM-T1', 'patientId': 'PAT-T1', 'analyseCode': 'SO23', 'analyse': 'Glycémie', 'dateHeure': '2026-12-01T09:00:00Z', 'bloqueParPaiement': false});
    soin(m, 'S1', plus: {'factureId': 'FAC-X'});
    final f = proposer(m);
    expect(f.lignes, hasLength(1));
    expect(f.dejaFacturees, hasLength(2));
    expect(f.dejaFacturees.every((x) => x.motif.contains('FAC-0100')), isTrue);
  });

  test('double facturation refusée : marquer fait porter le factureId, la sortie ne reprend plus rien ; archiver la pièce libère les lignes (RG-14)', () {
    final m = jeu();
    sejour(m);
    soin(m, 'S1');
    final f = proposer(m);
    final fac = m.collection('factures').inserer({'statut': 'actif', 'numero': 'FAC-0200', 'admissionId': 'ADM-T1', 'origine': 'sortie', 'statutPaiement': 'impayee', 'lignes': f.lignes}, prefixe: 'FAC').fiche;
    expect(PrestationsSejourPoste.marquer(m, f.lignes, fac['id']), isNotEmpty);
    expect(m.collection('soins').parId('S1')!['factureId'], fac['id']);
    // Le séjour a sa facture de sortie : une seconde est refusée, et la pièce est connue de la finalisation.
    final r = FactureSortiePoste.proposer(m, m.collection('admissions').parId('ADM-T1')!, jour: auj, dateSortie: '2026-12-02');
    expect(r.refus!.code, 'SORTIE_DEJA_FACTUREE');
    expect(FactureSortiePoste.pieceDeSortie(m, 'ADM-T1'), 'FAC-0200');
    // La pièce est archivée (jamais supprimée) : la ligne est libérée, la facture de sortie se propose de nouveau avec elle.
    m.collection('factures').mettreAJour(fac['id'], {'statut': 'archive'});
    expect(FactureSortiePoste.pieceDeSortie(m, 'ADM-T1'), isNull);
    final g = proposer(m);
    expect(ligne(g, 'SO03')['quantite'], 1);
    expect(g.dejaFacturees, isEmpty);
  });

  test('bloc sans admission : la facture du patient ambulatoire porte l’acte ; marquée, elle ne revient plus', () {
    final m = jeu();
    m.collection('patients').ajouterSansJournal({'id': 'PAT-A', 'code': 'P-A', 'nom': 'Amb', 'prenom': 'Ula', 'statut': 'actif'});
    m.collection(colInterventionsBloc).ajouterSansJournal({'id': 'INT9', 'statut': 'actif', 'etat': blocEtatTerminee, 'patientId': 'PAT-A', 'acte': 'Petite chirurgie', 'codePrestation': 'CH05', 'date': '2026-12-01'});
    final r = PrestationsSejourPoste.proposerAmbulatoire(m, 'PAT-A', jour: auj, services: const {'bloc'});
    expect(r.ok, isTrue);
    expect(r.facture!.total, prixActe(m, 'CH05'));
    PrestationsSejourPoste.marquer(m, r.facture!.lignes, 'FAC-1');
    expect(m.collection(colInterventionsBloc).parId('INT9')!['factureIdActe'], 'FAC-1');
    m.collection('factures').ajouterSansJournal({'id': 'FAC-1', 'numero': 'FAC-0001', 'statut': 'actif', 'statutPaiement': 'soldee'});
    expect(PrestationsSejourPoste.proposerAmbulatoire(m, 'PAT-A', jour: auj, services: const {'bloc'}).refus!.code, 'AUCUNE_PRESTATION_A_FACTURER');
  });

  test('maternité : une césarienne dont le référentiel n’a pas l’acte est une ligne sans code (refus nommé), aucun prix inventé', () {
    final m = jeu();
    sejour(m);
    m.collection('accouchements').ajouterSansJournal({'id': 'ACC2', 'statut': 'actif', 'admissionId': 'ADM-T1', 'patientId': 'PAT-T1', 'type': 'Césarienne', 'dateHeure': '2026-12-01T10:00:00Z'});
    final f = proposer(m);
    expect(f.lignes, hasLength(1));
    expect(f.sansPrix.single.refus.code, 'LIGNE_SANS_CODE');
  });

  casM14('finalisation : la facture de sortie proposable et non émise bloque la sortie et s’ouvre d’elle-même ; émise, la sortie passe', (t) async {
    final m = jeu();
    sejour(m);
    soin(m, 'S1');
    await ouvrirM14(t, m, 'm3-sorties', horloge: auj);
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Préparer la sortie').first);
    await t.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('sortie:proposition')), findsOneWidget);
    expect(find.textContaining('autre(s) ligne(s) consommée(s)'), findsOneWidget);
    for (final n in ['sigPatient', 'sigInfirmier', 'constatGardien']) {
      await cocher(t, n);
    }
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Finaliser la sortie'));
    expect(m.collection('admissions').parId('ADM-T1')!['statut'], 'en_cours', reason: 'la sortie reste bloquée');
    final p = FactureSortiePoste.enAttente.value;
    expect(p, isNotNull, reason: 'la facture de sortie s’est ouverte, préremplie');
    expect(p!['admissionId'], 'ADM-T1');
    expect((p['lignes'] as List).length, 2);
    // La facture est émise (pièce de sortie du séjour) : la sortie se finalise, sans seconde facture.
    FactureSortiePoste.enAttente.value = null;
    m.collection('factures').ajouterSansJournal({'id': 'FAC-S', 'numero': 'FAC-0300', 'statut': 'actif', 'admissionId': 'ADM-T1', 'origine': 'sortie', 'statutPaiement': 'soldee', 'patientId': 'PAT-T1', 'reliquat': 0});
    await ouvrirM14(t, m, 'm3-sorties', horloge: auj);
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Préparer la sortie').first);
    await t.pump(const Duration(seconds: 1));
    for (final n in ['sigPatient', 'sigInfirmier', 'constatGardien']) {
      await cocher(t, n);
    }
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Finaliser la sortie'));
    expect(m.collection('admissions').parId('ADM-T1')!['statut'], 'sortie');
    expect(FactureSortiePoste.enAttente.value, isNull, reason: 'jamais de facture en double');
  });

  casM14('la sortie dit le déjà réglé et le sans prix sous la proposition', (t) async {
    final m = jeu();
    sejour(m);
    soin(m, 'S1', code: null);
    m.collection('factures').ajouterSansJournal({'id': 'FAC-X', 'numero': 'FAC-0100', 'statut': 'actif', 'statutPaiement': 'soldee', 'patientId': 'PAT-T1'});
    soin(m, 'S2', plus: {'factureId': 'FAC-X'});
    await ouvrirM14(t, m, 'm3-sorties', horloge: auj);
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Préparer la sortie').first);
    await t.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('sortie:deja')), findsOneWidget);
    expect(find.textContaining('Déjà réglé à la caisse (pièce FAC-0100)'), findsOneWidget);
    expect(find.byKey(const Key('sortie:sansprix')), findsOneWidget);
    expect(find.textContaining('LIGNE_SANS_CODE'), findsWidgets);
  });
}
