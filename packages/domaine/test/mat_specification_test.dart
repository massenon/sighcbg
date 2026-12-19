import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// Spécification Maternité du 08/12/2026 : un dossier obstétrical actif par patiente, date prévue par la durée réglée, pré-éclampsie lue sur les bornes en vigueur,
/// catégories et suites d'un décès, registre des avortements (SAA). Vecteurs : `test/vecteurs/mat_specification.json`.
typedef M = Map<String, Object?>;
M obj(Object? o) => (o as Map).cast<String, Object?>();
List<M> liste(Object? o) => [for (final x in (o as List)) obj(x)];

void main() {
  final v = obj(jsonDecode(File('test/vecteurs/mat_specification.json').readAsStringSync()));

  group('un seul dossier obstétrical actif par patiente', () {
    for (final c in liste(v['dossierActif'])) {
      test('${c['nom']}', () {
        final r = matRefusDossierActif(c['patientId'], liste(c['dossiers']), exceptId: c['exceptId']);
        expect(r?.code, c['code']);
        if (r != null) {
          expect(r.motif, isNotEmpty);
          expect(r.geste, isNotEmpty);
        }
      });
    }
  });

  group('terme et date prévue : durée de référence réglée, jamais écrite', () {
    for (final c in liste(v['terme'])) {
      test('${c['nom']}', () {
        final t = matTerme(c['ddr'], jour: '${c['jour']}', dureeReference: c['duree'] as int?);
        expect(t.dpa, c['dpa']);
        expect(t.semaines, c['semaines']);
        expect(t.jours, c['jours']);
        expect(t.refusCode, c['refus']);
      });
    }
    for (final c in liste(v['dureeReference'])) {
      test('durée : ${c['nom']}', () => expect(matDureeReferenceGrossesse(liste(c['specialites']), parametre: false), c['duree']));
    }
    test('durée : à défaut d’une fiche, le paramètre (280 j adoptés le 09/12/2026), 0 = non calculée', () {
      expect(matDureeReferenceGrossesse(const []), 280);
      expect(matDureeReferenceGrossesse(const [], reglage: '287'), 287);
      expect(matDureeReferenceGrossesse(const [], reglage: '0'), isNull);
      expect(matDureeReferenceGrossesse(const [{'dpaJours': 287}], reglage: '280'), 287, reason: 'la fiche qui la règle l’emporte');
    });
    test('trimestre', () {
      expect(matTrimestre(null), isNull);
      expect(matTrimestre(13), 1);
      expect(matTrimestre(14), 2);
      expect(matTrimestre(28), 3);
    });
  });

  group('suspicion de pré-éclampsie (bornes en vigueur)', () {
    for (final c in liste(v['preEclampsie'])) {
      test('${c['nom']}', () {
        final r = matSuspicionPreEclampsie(tas: c['tas'], tad: c['tad'], proteinurie: c['proteinurie'], alerteTas: c['alerteTas'] as num?, alerteTad: c['alerteTad'] as num?);
        expect(r != null, c['alerte']);
      });
    }
  });

  group('décès : catégorie proposée et suites', () {
    for (final c in liste(v['categorieDeces'])) {
      test('${c['nom']}', () => expect(matCategorieDecesProposee(ageJours: c['ageJours'] as int?, accoucheeDepuisJours: c['accouchee'] as int?), c['categorie']));
    }
    test('rendez-vous futurs et dossiers actifs du défunt', () {
      final s = obj(v['suitesDeces']);
      final r = matSuitesDeces(s['patientId'], jour: '${s['jour']}', rendezVous: liste(s['rendezVous']), dossiers: liste(s['dossiers']));
      expect(r.rendezVous, s['rdvClos']);
      expect(r.dossiers, s['dossiersClos']);
    });
    test('les catégories auditées sont des catégories connues', () {
      expect(matCategoriesAuditSdmr.every((k) => matCategoriesDeces.any((c) => c.code == k)), isTrue);
    });
  });

  group('registre des avortements (SAA)', () {
    for (final c in liste(v['avortements'])) {
      test('${c['nom']}', () {
        final s = obj(c['saisie']);
        expect(matRefusAvortement(s)?.code, c['refus']);
        expect(matFonctionsSonuAvortement(s), c['fonctions']);
      });
    }
    for (final c in liste(v['saa'])) {
      test('SAA : ${c['nom']}', () => expect(matRefusSaa(obj(c['saisie']))?.code, c['refus']));
    }
    test('anti-D requis si Rhésus négatif', () {
      for (final x in (v['antiD'] as List).cast<List>()) {
        expect(matAntiDRequis(x[0]), x[1], reason: '${x[0]}');
      }
    });
    test('sortie SAA sans counseling PF : refusée', () {
      expect(matRefusSortieSaa({})?.code, 'COUNSELING_PF_REQUIS');
      expect(matRefusSortieSaa({'counselingPf': true}), isNull);
    });
    test('l’avortement clôt le dossier actif et annule les CPN futures seulement', () {
      final s = obj(v['suitesAvortement']);
      final r = matSuitesAvortement(s['patientId'], jour: '${s['jour']}', rendezVous: liste(s['rendezVous']), dossiers: liste(s['dossiers']));
      expect(r.rendezVous, s['rdvAnnules']);
      expect(r.dossiers, s['dossiersClos']);
    });
    test('n° d’ordre annuel séquentiel strict (archivés compris, remise à l’année)', () {
      final f = [
        {'numeroOrdre': '0003/26', 'statut': 'archive'},
        {'numeroOrdre': '0002/26'},
        {'numeroOrdre': '0009/25'},
      ];
      expect(matNumeroOrdreAnnuel(f, DateTime(2026, 12, 8)), '0004/26');
      expect(matNumeroOrdreAnnuel(f, DateTime(2027, 1, 2)), '0001/27');
    });
    test('tranche d’âge', () {
      expect(matTrancheAgeAvortement(17), '<18');
      expect(matTrancheAgeAvortement(18), '18-24');
      expect(matTrancheAgeAvortement(25), '>=25');
      expect(matTrancheAgeAvortement(null), '');
    });
  });

  group('suites de couches et hospitalisation', () {
    for (final c in liste(v['bonSortie'])) {
      test('bon de sortie : ${c['nom']}', () {
        expect(matRefusBonSortieSuites(bebeSansVaccins: c['bebeSansVaccins'] == true, critiquesSansAvis: (c['critiques'] as List).cast<String>())?.code, c['refus']);
      });
    }
    test('partogramme pré-rempli au transfert', () {
      final p = matPartogrammeDepuisHospitalisation({'id': 'ADM1', 'patientId': 'P1', 'patientCode': 'X/1/26', 'patient': 'A B'}, maintenant: DateTime(2026, 12, 8, 9, 5));
      expect(p['patientId'], 'P1');
      expect(p['admissionOrigineId'], 'ADM1');
      expect(p['date'], '2026-12-08');
      expect(p['heureDebut'], '09:05');
    });
    test('décisions du 09/12/2026 : seuils, PF, n° d’ordre des naissances, SONU prérempli, comptes proposés, canevas', () {
      expect(matParametreSpecification(null, cleMatSeuilHemorragieMl), 500);
      expect(matParametreSpecification(null, cleMatFaiblePoidsG), 2500);
      expect(matFaiblePoids('2.4', 2500), isTrue);
      expect(matFaiblePoids('2,5', 2500), isFalse);
      expect(matFaiblePoids('', 2500), isFalse);
      final pf = matParametreTexte(null, cleMatPfDurees);
      expect(matDateRenouvellementPf('2026-12-09', 'dmpa_sc', pf), '2027-03-09');
      // ADAPTÉ (validations du 10/12/2026) : le Noristérat est une méthode à part, à 2 mois ; Dépo-Provera reste à 3 mois.
      expect(matDateRenouvellementPf('2026-12-09', 'noristerat', pf), '2027-02-09');
      expect(matDateRenouvellementPf('2026-12-09', 'depo_im', pf), '2027-03-09');
      expect(matDateRenouvellementPf('2026-12-09', 'co', pf), '2027-01-09');
      expect(matDateRenouvellementPf('2026-12-09', 'implanon', pf), '2029-12-09');
      expect(matDateRenouvellementPf('2026-12-09', 'jadelle', pf), '2031-12-09');
      expect(matDateRenouvellementPf('2026-12-09', 'diu', pf), '2036-12-09');
      expect(matDateRenouvellementPf('2026-12-09', 'ligature', pf), isNull);
      final f = [
        {'anneeOrdre': 2026, 'rangOrdre': 2, 'statut': 'archive'},
        {'anneeOrdre': 2026, 'rangOrdre': 1},
        {'anneeOrdre': 2025, 'rangOrdre': 40},
      ];
      expect(matNumeroNaissance(f, DateTime(2026, 12, 9)).numero, 'N/3/2026');
      expect(matNumeroNaissance(f, DateTime(2027, 1, 1)).numero, 'N/1/2027');
      expect(matNumeroNaissance(f, DateTime(2026, 12, 9), format: '{n}-{aaaa}').numero, '3-2026');
      expect(matSonuDepuisAccouchement({'voie': 'Voie basse', 'quantiteSang': 400}, seuilHemorragieMl: 500), isNull);
      expect(matSonuDepuisAccouchement({'voie': 'Voie basse', 'quantiteSang': 600}, seuilHemorragieMl: 500)!['fonctions'], [3]);
      expect(matSonuDepuisAccouchement({'voie': 'Césarienne'}, seuilHemorragieMl: 500)!['fonctions'], [10]);
      expect(matComptesProduits(matParametreTexte(null, cleMatComptesProduits)).map((x) => x.compte), ['706110', '706120', '706130']);
      final ind = matIndicateursMaternite(
          du: '2026-12-01',
          au: '2026-12-31',
          accouchements: [
            {'dateHeure': '2026-12-02T10:00', 'voie': 'Césarienne'},
            {'dateHeure': '2026-11-30T10:00', 'voie': 'Voie basse'}
          ],
          naissances: [
            {'dateHeure': '2026-12-02T10:00', 'vivant': true, 'poids': 2.1}
          ],
          cpn: const [],
          deces: [
            {'dateHeure': '2026-12-03T10:00', 'categorie': 'maternel'}
          ],
          avortements: const [],
          planification: const [],
          sonu: const [],
          faiblePoidsG: 2500);
      int v(String code) => ind.firstWhere((x) => x.code == code).valeur;
      expect(v('MAT_ACC'), 1);
      expect(v('MAT_ACC_CES'), 1);
      expect(v('MAT_FP'), 1);
      expect(v('MAT_DC_MAT'), 1);
    });
    test('fièvre : alerte dès 38 °C aux bornes vitales proposées (09/12/2026), critique dès 38,5 °C', () {
      expect(patAnomaliesReleve({'temperature': 37.8}, patBornesVitalesProposees), isEmpty);
      expect(patAnomaliesReleve({'temperature': 38.0}, patBornesVitalesProposees), ['température']);
      expect(patAnomaliesReleve({'temperature': 38.6}, patBornesVitalesProposees), ['température (critique)']);
    });
    test('paramètres : viabilité 28 SA (09/12/2026), durées de séjour', () {
      expect(matParametreSpecification(null, cleMatSeuilViabiliteSA), 28);
      expect(matParametreSpecification('0', cleMatSeuilViabiliteSA), isNull);
      expect(matParametreSpecification('24', cleMatSeuilViabiliteSA), 24);
      expect(matParametreSpecification(null, cleMatSuitesVoieBasseHeures), 72);
      expect(matParametreSpecification(null, cleMatSuitesCesarienneJours), 5);
    });
    test('statut d’une demande d’échographie lu sur le circuit', () {
      expect(matStatutEcho(facturee: false, realisee: false, crValide: false), 'demandee');
      expect(matStatutEcho(facturee: true, realisee: false, crValide: false), 'facturee');
      expect(matStatutEcho(facturee: true, realisee: true, crValide: false), 'realisee');
      expect(matStatutEcho(facturee: true, realisee: true, crValide: true), 'cr_valide');
    });
  });
}
