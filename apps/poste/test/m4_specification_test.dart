import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/core/service_parametres.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/modules/m4/mat_commun.dart';
import 'package:sigh_poste/modules/m4/mat_dossier.dart';
import 'package:sigh_poste/modules/m4/mat_registres.dart';
import 'package:sigh_poste/modules/m4/mat_specification_ecrans.dart';
import 'package:sigh_poste/modules/m3/hos_etat_lits_vue.dart' show refusLitNonDisponible;
import 'package:sigh_poste/shell/contexte_ecran.dart';

/// Spécification Maternité du 08/12/2026 : les CRITÈRES DE RECETTE des écrans ajoutés, rejoués sur le jeu livré — lit occupé refusé, transfert en salle de travail (lit
/// libéré, partogramme pré-rempli), entrée automatique en suites de couches et bon de sortie bloqué, avortement qui clôt le dossier et annule les CPN, SAA (PF créée,
/// anti-D), un seul dossier obstétrical actif, DPA non calculée sans durée réglée, ruban « Maternité ».
final auj = DateTime(2026, 12, 8, 10);

ContexteEcran contexte(Magasin m, [String ecran = 'm4-hospitalisation']) => ContexteEcran(
    ecranId: ecran,
    role: 'admin',
    droit: const Droit(voir: true, editer: true, annuler: true),
    magasin: m,
    utilisateur: 'U-ESSAI',
    aller: (_) {},
    horloge: () => auj,
    child: const SizedBox());

Fiche femme(Magasin m, [int rang = 0]) => matFemmes(m)[rang];

List<String> litsMaternite() {
  final l = [for (final x in hosTousLits()) if (matLitDeMaternite(aile: x.chambre.aile)) x.label];
  return l.isNotEmpty ? l : [for (final x in hosTousLits()) x.label];
}

/// UN LIT LIBRE de la maternité : le jeu livré n'en garantit aucun (plan de la clinique, lits occupés). Le test pose alors SES lits d'essai au plan en vigueur, le temps
/// du test (rétabli à la fin) : jamais le jeu livré.
String litLibreMaternite(Magasin m) {
  List<String> libres() => [for (final l in litsMaternite()) if (hosLitOccupePar(l, m.collection('admissions').actives) == null && refusLitNonDisponible(m, l) == null) l];
  if (libres().isEmpty) {
    final avant = hosChambres;
    addTearDown(() => hosPoserChambres(avant));
    hosPoserChambres([...avant, const HosChambre('ESSAI-MAT', 'standard', 'Aile d’essai — Maternité', ['ESSAI-MAT LIT1', 'ESSAI-MAT LIT2'])]);
  }
  return libres().first;
}

Fiche admettre(Magasin m, Fiche p, String lit) => m.collection('admissions').inserer({
      'statut': 'en_cours',
      'patientId': p['id'],
      'patientCode': p['code'],
      'patient': '${p['nom']} ${p['prenom']}',
      'lit': lit,
      'service': matServiceMaternite,
      'categorieMaternite': 'prenatal',
      'dateEntree': iso(auj),
      'reference': 'ADM-ESSAI-${p['id']}',
    }, prefixe: 'ADM').fiche;

void main() {
  test('hospitalisation : un lit occupé ne s’attribue pas à une deuxième patiente (LIT_OCCUPE)', () {
    final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
    final lit = litLibreMaternite(m);
    final a = femme(m, 0), b = femme(m, 1);
    for (final x in [...m.collection('admissions').actives]) {
      if (x['patientId'] == a['id'] || x['patientId'] == b['id']) m.collection('admissions').mettreAJour(x['id'], {'statut': 'sortie'});
    }
    expect(matRefusLitMaternite(m, lit, patientId: a['id']), isNull);
    admettre(m, a, lit);
    expect(matRefusLitMaternite(m, lit, patientId: b['id']), startsWith('LIT_OCCUPE'));
  });

  test('hospitalisation : le transfert en salle de travail libère le lit et pré-remplit le partogramme', () {
    final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
    final lit = litLibreMaternite(m);
    final p = femme(m, 2);
    final adm = admettre(m, p, lit);
    final n0 = m.collection('partogrammes').toutes.length;
    final r = matTransfererSalleTravail(contexte(m), adm);
    expect(hosLitOccupePar(lit, m.collection('admissions').actives), isNull, reason: 'lit prénatal libéré');
    expect(m.collection('admissions').parId(adm['id'])!['modeSortie'], 'transfert_salle_travail');
    expect(m.collection('partogrammes').toutes.length, n0 + 1);
    expect(r.partogramme['patientId'], p['id']);
    expect(r.partogramme['patientCode'], p['code']);
    expect(r.partogramme['admissionOrigineId'], adm['id']);
    r.annuler();
    expect(hosLitOccupePar(lit, m.collection('admissions').actives)?['id'], adm['id'], reason: 'l’annulation rétablit tout');
  });

  test('suites de couches : entrée automatique à l’accouchement ; bon de sortie bloqué sans vaccins de naissance, puis sur constante critique sans avis', () {
    final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
    serviceParametres(m, auteur: () => 'essai', horloge: () => auj);
    patSemerBornesVitalesProposees(serviceParametres(m, auteur: () => 'essai', horloge: () => auj));
    final c = contexte(m, 'm4-accouchements');
    final p = femme(m, 3);
    final acc = m.collection('accouchements').inserer({
      'statut': 'actif',
      'patientId': p['id'],
      'patientCode': p['code'],
      'patient': '${p['nom']} ${p['prenom']}',
      'dateHeure': '2026-12-08T06:00',
      'type': 'Eutocique',
      'voie': 'Voie basse',
      'reference': 'ACC-ESSAI',
      'nouveauNeSexe': 'F',
      'nouveauNeVivant': true,
    }, prefixe: 'ACC').fiche;
    apresAccouchement(c, acc);
    final s = m.collection(colSuitesCouches).actives.where((x) => x['accouchementId'] == acc['id']).toList();
    expect(s, hasLength(1), reason: 'entrée automatique');
    expect('${s.single['sortiePrevue']}', '2026-12-11', reason: '72 h proposées après voie basse');
    expect(matRefusBonSortie(m, s.single, auj)?.code, 'VACCINS_NAISSANCE_MANQUANTS');
    for (final n in m.collection('naissances').actives.where((n) => n['accouchementId'] == acc['id'])) {
      m.collection('naissances').mettreAJour(n['id'], {'bcg': true});
    }
    expect(matRefusBonSortie(m, s.single, auj), isNull);
    // Décisions du 09/12/2026 : n° d'ordre annuel « N/n/aaaa » et fièvre (borne de température, 38 °C par défaut) bloquante sans avis.
    final nai = m.collection('naissances').actives.firstWhere((n) => n['accouchementId'] == acc['id']);
    expect('${nai['numeroOrdre']}', matches(RegExp(r'^N/\d+/2026$')));
    m.collection(colSuitesCouches).mettreAJour(s.single['id'], {
      'surveillances': [
        {'temperature': 38.2, 'dateHeure': auj.toIso8601String()}
      ]
    });
    expect(matRefusBonSortie(m, m.collection(colSuitesCouches).parId(s.single['id'])!, auj)?.motif, contains('fièvre'));
    m.collection(colSuitesCouches).mettreAJour(s.single['id'], {
      'surveillances': [
        {'tas': 190, 'tad': 95, 'dateHeure': auj.toIso8601String()}
      ]
    });
    final s2 = m.collection(colSuitesCouches).parId(s.single['id'])!;
    expect(matRefusBonSortie(m, s2, auj)?.code, 'CONSTANTE_CRITIQUE_SANS_AVIS', reason: 'borne critique en vigueur (graine proposée)');
    m.collection(colSuitesCouches).mettreAJour(s2['id'], {
      'surveillances': [
        {'tas': 190, 'tad': 95, 'dateHeure': auj.toIso8601String(), 'avisMedical': 'Dr X : surveillance rapprochée'}
      ]
    });
    expect(matRefusBonSortie(m, m.collection(colSuitesCouches).parId(s2['id'])!, auj), isNull);
  });

  test('accouchement par césarienne : fiche SONU préremplie « à compléter » (09/12/2026) ; pertes sous le seuil : rien', () {
    final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
    final c = contexte(m, 'm4-accouchements');
    final p = femme(m, 7);
    Fiche acc(String ref, String voie, int pertes) => m.collection('accouchements').inserer({
          'statut': 'actif',
          'patientId': p['id'],
          'patientCode': p['code'],
          'patient': '${p['nom']} ${p['prenom']}',
          'dateHeure': '2026-12-08T06:00',
          'type': voie == 'Césarienne' ? 'Césarienne' : 'Eutocique',
          'voie': voie,
          'quantiteSang': pertes,
          'reference': ref,
        }, prefixe: 'ACC').fiche;
    final a1 = acc('ACC-E1', 'Voie basse', 300);
    apresAccouchement(c, a1);
    expect(m.collection('registreSONU').actives.where((s) => s['accouchementId'] == a1['id']), isEmpty);
    final a2 = acc('ACC-E2', 'Voie basse', 800);
    apresAccouchement(c, a2);
    expect(m.collection('registreSONU').actives.firstWhere((s) => s['accouchementId'] == a2['id'])['fonctions'], [3]);
    final a3 = acc('ACC-E3', 'Césarienne', 0);
    apresAccouchement(c, a3);
    final s3 = m.collection('registreSONU').actives.firstWhere((s) => s['accouchementId'] == a3['id']);
    expect(s3['fonctions'], [10]);
    expect(s3['aCompleter'], isTrue);
  });

  test('avortement : clôt le dossier obstétrical actif (« Avortement ») et annule les CPN futures', () {
    final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
    final p = femme(m, 4);
    final d = m.collection('dossiersObstetricaux').inserer({'statut': 'actif', 'patientId': p['id'], 'patientCode': p['code'], 'statutDossier': 'suivi', 'numeroDossier': '09999/26'}, prefixe: 'DOB').fiche;
    final r1 = m.collection('rendezvous').inserer({'statut': 'planifiee', 'patientId': p['id'], 'date': '2026-12-20', 'motif': 'CPN 3'}, prefixe: 'RDV').fiche;
    final r2 = m.collection('rendezvous').inserer({'statut': 'planifiee', 'patientId': p['id'], 'date': '2026-12-20', 'motif': 'Ophtalmologie'}, prefixe: 'RDV').fiche;
    final a = m.collection(colAvortements).inserer({'statut': 'actif', 'patientId': p['id'], 'patientCode': p['code'], 'numeroOrdre': '0001/26'}, prefixe: 'AVT').fiche;
    final r = matApresAvortement(contexte(m, 'm4-avortements'), a);
    expect(m.collection('dossiersObstetricaux').parId(d['id'])!['statutDossier'], 'interrompue');
    expect(m.collection('dossiersObstetricaux').parId(d['id'])!['motifCloture'], 'Avortement');
    expect(m.collection('rendezvous').parId(r1['id'])!['statut'], 'annule');
    expect(m.collection('rendezvous').parId(r2['id'])!['statut'], 'planifiee', reason: 'un rendez-vous hors CPN reste');
    r.annuler!();
    expect(m.collection('dossiersObstetricaux').parId(d['id'])!['statutDossier'], 'suivi');
  });

  test('SAA : la méthode PF adoptée crée l’entrée de planification familiale ; anti-D requis si Rhésus négatif', () {
    final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
    final p = femme(m, 5);
    final methode = '${matMethodesPf.first['code']}';
    final s = m.collection(colSaa).inserer({'statut': 'actif', 'patientId': p['id'], 'patientCode': p['code'], 'patient': 'X', 'methodePf': methode}, prefixe: 'SAA').fiche;
    final n0 = m.collection('planificationFamiliale').toutes.length;
    matCreerPfDepuisSaa(contexte(m, 'm4-saa'), s);
    expect(m.collection('planificationFamiliale').toutes.length, n0 + 1);
    final pf = m.collection('planificationFamiliale').toutes.firstWhere((x) => x['saaId'] == s['id']);
    expect(pf['methode'], methode);
    expect(pf['patientId'], p['id']);
    expect(matCreerPfDepuisSaa(contexte(m, 'm4-saa'), m.collection(colSaa).parId(s['id'])!), isNull, reason: 'jamais deux entrées');
    expect(matAntiDRequis('O-'), isTrue);
    expect(matAntiDRequis('O+'), isFalse);
  });

  test('dossier obstétrical : un seul actif par patiente ; DPA par le paramètre (280 j, 09/12/2026), la fiche de spécialité l’emporte', () {
    final m = Magasin.depuisDossier(Magasin.collectionsDuJeu);
    final p = femme(m, 6);
    for (final d in [...m.collection('dossiersObstetricaux').actives.where((d) => d['patientId'] == p['id'])]) {
      m.collection('dossiersObstetricaux').mettreAJour(d['id'], {'statutDossier': 'clos'});
    }
    expect(matRefusDossierObstetrical(m, {'patientCode': p['code'], 'statutDossier': 'suivi'}), isNull);
    m.collection('dossiersObstetricaux').inserer({'statut': 'actif', 'patientId': p['id'], 'statutDossier': 'suivi', 'numeroDossier': '09998/26'}, prefixe: 'DOB');
    expect(matRefusDossierObstetrical(m, {'patientCode': p['code'], 'statutDossier': 'suivi'}), contains('DOSSIER_OBSTETRICAL_ACTIF'));
    for (final s in [...m.collection('specialites').actives]) {
      if (s['dpaJours'] != null) m.collection('specialites').mettreAJour(s['id'], {'dpaJours': null});
    }
    // Décision du 09/12/2026 : sans fiche qui la règle, le paramètre `maternite.dpaJours` (280 jours par défaut) : la date est calculée.
    final f = matFicheDossier(m, {'patientCode': p['code'], 'ddr': '2026-10-01', 'dateEntree': '2026-12-08'}, auj);
    expect(f['dpa'], '2027-07-08');
    expect(f['dpaNonCalculee'], isNull);
    // Une fiche de spécialité qui règle sa propre durée l'emporte.
    m.collection('specialites').inserer({'statut': 'actif', 'code': 'ESSAI', 'dpaJours': 287}, prefixe: 'SPE');
    final g = matFicheDossier(m, {'patientCode': p['code'], 'ddr': '2026-10-01', 'dateEntree': '2026-12-08'}, auj);
    expect(g['dpa'], '2027-07-15');
  });

  test('ruban « Maternité » : le module M4 et les écrans ajoutés y sont, droits dérivés du modèle', () {
    final n = DonneesNavigation.depuisDossier();
    final m4 = n.manifeste.rangees.where((r) => r.code == 'M4' && !r.alias).toList();
    expect(m4, isNotEmpty);
    expect(m4.every((r) => r.domaine == DonneesNavigation.domaineRubanMaternite), isTrue);
    for (final id in [DonneesNavigation.ecranMatEchographie, DonneesNavigation.ecranMatHospitalisation, DonneesNavigation.ecranMatSuitesCouches, DonneesNavigation.ecranMatAvortements, DonneesNavigation.ecranMatSaa]) {
      expect(n.matrice.peutVoir('sage_femme', id), isTrue, reason: id);
      // 08/12/2026 (nuit) : avortements et SAA sont rangés au méga-menu « Registres & comptes rendus » (droits composés, même modèle).
      final modele = DonneesNavigation.ecransAjoutes[id] ?? DonneesNavigation.ecransAjoutesDroitsComposes[id]!.droits.first;
      expect(n.matrice.peutVoir('caissier', id), n.matrice.peutVoir('caissier', modele), reason: '$id : droits du modèle');
    }
  });
}
