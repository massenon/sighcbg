// HOSPITALISATION & BLOC : RÈGLES DE SÉCURITÉ (Spécification Hospitalisation & Bloc, Direction, 08/12/2026). Vecteurs : test/vecteurs/hos_securite.json.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

Map<String, Object?> _m(Object? v) => v == null ? <String, Object?>{} : (v as Map).cast<String, Object?>();

void main() {
  final vecteurs = _m(jsonDecode(File('test/vecteurs/hos_securite.json').readAsStringSync()));

  group('transfusion : compatibilité ABO / Rh (graine proposée)', () {
    for (final c in (vecteurs['transfusion'] as List).cast<Map>()) {
      test('vecteur : ${c['nom']}', () {
        expect(hosRefusTransfusion(_m(c['saisie']), jour: '2026-12-08')?.code, c['attendu']);
      });
    }
    test('la graine est le défaut du registre, et les plaquettes ne sont pas contrôlées', () {
      expect(definitionDeParametre(cleTransfusionCompatibilite)!.defaut, hosCompatibiliteProposee);
      expect(hosProduitControle('cgr', null), isTrue);
      expect(hosProduitControle('plaquettes', null), isFalse);
    });
    test('une table réglée remplace la graine', () {
      final s = {'produit': 'plaquettes', 'poche': 'P', 'aboPatient': 'O', 'rhPatient': 'pos', 'aboPoche': 'A', 'rhPoche': 'pos', 'controleUltime': true};
      expect(hosRefusTransfusion(s, reglage: 'plaquettes.O=O', jour: '2026-12-08')?.code, 'ABO_INCOMPATIBLE');
    });
  });

  group('Glasgow : baisse depuis l’évaluation précédente', () {
    for (final c in (vecteurs['glasgow'] as List).cast<Map>()) {
      test('vecteur : ${c['nom']}', () {
        expect(hosChuteGlasgow(c['score'] as num, c['precedent'] as num?, c['seuil'] as int) != null, c['alerte']);
      });
    }
    test('évaluation précédente : même patient, avant l’instant, archivées exclues', () {
      final e = [
        {'id': 'a', 'patientId': 'P1', 'dateHeure': '2026-12-08T08:00', 'score': 15},
        {'id': 'b', 'patientId': 'P1', 'dateHeure': '2026-12-08T10:00', 'score': 14},
        {'id': 'c', 'patientId': 'P1', 'dateHeure': '2026-12-08T11:00', 'score': 9, 'statut': 'archive'},
        {'id': 'd', 'patientId': 'P2', 'dateHeure': '2026-12-08T11:30', 'score': 3},
      ];
      expect(hosGlasgowPrecedent(e, 'P1', '2026-12-08T12:00')?['id'], 'b');
      expect(hosGlasgowPrecedent(e, 'P1', '2026-12-08T09:00')?['id'], 'a');
      expect(hosGlasgowPrecedent(e, 'P1', '2026-12-08T07:00'), isNull);
    });
    test('seuil lu du réglage, borné ; graine 2', () {
      expect(hosSecuriteEntier(null, cleGlasgowChuteAlerte), 2);
      expect(hosSecuriteEntier('3', cleGlasgowChuteAlerte), 3);
      expect(hosSecuriteEntier('40', cleGlasgowChuteAlerte), 2);
    });
  });

  group('bloc : sécurité des transitions', () {
    for (final c in (vecteurs['transitions'] as List).cast<Map>()) {
      test('vecteur : ${c['nom']}', () {
        final r = blocSecuriteTransition(_m(c['intervention']), '${c['vers']}',
            cpa: c['cpa'] == null ? null : _m(c['cpa']),
            checklistSortie: c['checklist'] == null ? null : _m(c['checklist']),
            cpaValiditeJours: 30,
            exigerCpa: c['exigerCpa'] as bool? ?? true,
            exigerChecklist: c['exigerChecklist'] as bool? ?? true);
        expect(r.refus?.code, c['attendu']);
        expect([for (final a in r.alertes) a.code], [for (final x in (c['alertes'] as List? ?? const [])) '$x']);
      });
    }
    test('exigences désactivées par le réglage : rien n’est refusé (le lot d’implant l’est toujours)', () {
      expect(blocSecuriteTransition({'date': '2026-12-08'}, 'en_cours', cpaValiditeJours: 30, exigerCpa: false).refus, isNull);
      expect(blocSecuriteTransition({'date': '2026-12-08'}, 'terminee', cpaValiditeJours: 30, exigerChecklist: false).refus, isNull);
      expect(
          blocSecuriteTransition({
            'date': '2026-12-08',
            'implants': [
              {'designation': 'Vis', 'lot': ''}
            ]
          }, 'terminee', cpaValiditeJours: 30, exigerChecklist: false)
              .refus
              ?.code,
          'LOT_IMPLANT_REQUIS');
    });
    test('« contre-indiqué » est une conclusion de CPA', () => expect(blocConclusionsCpa, contains('Contre-indiqué')));
    test('paramètres : graines 30 jours, exigences à « alerte » (Direction, 08/12/2026, nuit), réglables', () {
      expect(hosSecuriteEntier(null, cleCpaValiditeJours), 30);
      expect(hosSecuriteBooleen(null, cleBlocExigerCpa), isFalse);
      expect(hosSecuriteBooleen(null, cleBlocExigerChecklistSortie), isFalse);
      expect(hosSecuriteBooleen('true', cleBlocExigerCpa), isTrue);
      expect(hosSecuriteBooleen('false', cleBlocExigerChecklistSortie), isFalse);
      for (final d in hosSecuriteDefinitionsParametres()) {
        // Validations du 08/12/2026 (VD-21, VM-09 à VM-13) : chaque graine est validée ou adoptée par la Direction, et l'aide le dit.
        expect(d.aide, contains('par la Direction'), reason: d.cle);
        expect(definitionDeParametre(d.cle), isNotNull, reason: '${d.cle} est au registre');
      }
    });
  });

  group('observation', () {
    test('au-delà de la durée sans décision', () {
      final o = {'dateEntree': '2026-12-07', 'heureEntree': '08:00'};
      expect(hosObservationSansDecisionAuDela(o, DateTime(2026, 12, 8, 9), 24), isTrue);
      expect(hosObservationSansDecisionAuDela(o, DateTime(2026, 12, 8, 7), 24), isFalse);
      expect(hosObservationSansDecisionAuDela({...o, 'orientation': 'domicile'}, DateTime(2026, 12, 8, 9), 24), isFalse);
      expect(hosSecuriteEntier(null, cleObservationDureeHeures), 24);
    });
    test('tranches de durée', () {
      expect(hosTrancheObservation(5, 24), 'moins_6');
      expect(hosTrancheObservation(7, 24), 'plus_6');
      expect(hosTrancheObservation(13, 24), 'plus_12');
      expect(hosTrancheObservation(25, 24), 'plus_reference');
    });
  });

  group('erratum d’un document validé', () {
    final valide = {'reference': 'CRO-1', 'verrouille': true, 'statutRedaction': 'valide'};
    test('refusé sur un brouillon, sans texte, sans motif, anonyme', () {
      expect(hosAjouterErratum({}, texte: 'x', motif: 'y', agent: 'A', maintenant: DateTime(2026, 12, 8)).refus?.code, 'ERRATUM_SUR_BROUILLON');
      expect(hosAjouterErratum(valide, texte: '', motif: 'y', agent: 'A', maintenant: DateTime(2026, 12, 8)).refus?.code, 'ERRATUM_VIDE');
      expect(hosAjouterErratum(valide, texte: 'x', motif: '', agent: 'A', maintenant: DateTime(2026, 12, 8)).refus?.code, 'ERRATUM_SANS_MOTIF');
      expect(hosAjouterErratum(valide, texte: 'x', motif: 'y', agent: ' ', maintenant: DateTime(2026, 12, 8)).refus?.code, 'ERRATUM_ANONYME');
    });
    test('ajouté à la suite, le document ne change pas', () {
      final r = hosAjouterErratum({...valide, 'errata': [{'texte': 'a', 'motif': 'm', 'par': 'X', 'le': 'z'}]}, texte: 'b', motif: 'n', agent: 'Y', maintenant: DateTime.utc(2026, 12, 8));
      expect(r.patch!.keys, ['errata']);
      expect((r.patch!['errata'] as List).length, 2);
      expect(((r.patch!['errata'] as List).last as Map)['par'], 'Y');
    });
  });

  group('bornes : température et SpO₂ (graine du 08/12/2026)', () {
    test('38,5 °C et SpO₂ 91 % : critiques ; 38,2 °C : alerte simple de la règle existante, dite une fois', () {
      expect(patAnomaliesReleve({'temperature': 38.5}, patBornesVitalesProposees), ['température (critique)']);
      expect(patAnomaliesReleve({'spo2': 91}, patBornesVitalesProposees), ['SpO₂ (critique)']);
      expect(patAnomaliesReleve({'temperature': 38.2}, patBornesVitalesProposees), ['température']);
      expect(patAnomaliesReleve({'spo2': 93}, patBornesVitalesProposees), ['SpO₂']);
      expect(patAnomaliesReleve({'temperature': 37, 'spo2': 98}, patBornesVitalesProposees), isEmpty);
    });
  });
}
