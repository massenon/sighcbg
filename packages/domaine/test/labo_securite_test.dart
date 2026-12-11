// LABORATOIRE & BANQUE DE SANG : SÉCURITÉ ET CLASSEMENTS (Spécification Laboratoire & Banque de sang, Direction, 08/12/2026). Vecteurs : test/vecteurs/labo_securite.json.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

Map<String, Object?> _m(Object? v) => v == null ? <String, Object?>{} : (v as Map).cast<String, Object?>();
List<Map<String, Object?>> _l(Object? v) => [for (final x in (v as List? ?? const [])) _m(x)];

void main() {
  final v = _m(jsonDecode(File('test/vecteurs/labo_securite.json').readAsStringSync()));
  final maintenant = DateTime.utc(2026, 12, 8, 10);

  group('drapeau d’un résultat (bas, haut, critique)', () {
    for (final c in _l(v['drapeau'])) {
      test('vecteur : ${c['nom']}', () => expect(laboDrapeau(_m(c['variable']), c['valeur']), c['attendu']));
    }
    test('seul un drapeau CB ou CH est critique', () {
      expect(laboDrapeauCritique('CB'), isTrue);
      expect(laboDrapeauCritique('B'), isFalse);
      expect(laboLibelleDrapeau(null), 'Non évalué');
    });
  });

  group('valeurs de référence par âge, sexe et grossesse', () {
    final r = _m(v['references']);
    final lignes = _l(r['lignes']);
    for (final c in _l(r['cas'])) {
      test('vecteur : ${c['nom']}', () {
        final l = valeurReferencePour(lignes, variable: 'HB', sexe: '${c['sexe']}', ageAnnees: c['age'] as num, enceinte: c['enceinte'] == true);
        expect(l?['basse'], c['basse']);
        expect(l?['critiqueBasse'], c['critique']);
      });
    }
    test('la variable au patient porte les seuils critiques de la ligne « Femme enceinte »', () {
      final fiches = [
        {'cible': cibleCatalogueAnalyse, 'code': 'L24', 'version': 1, 'dateEffet': '2026-12-01', 'champs': {'valeursReference': lignes}, 'statut': 'actif'}
      ];
      final p = variableAuPatient({'code': 'HB', 'min': 12, 'max': 16},
          caracteristiques: fiches, analyseCode: 'L24', sexe: 'F', ageAnnees: 28, jour: '2026-12-08', enceinte: true);
      expect(p.variable['min'], 11);
      expect(p.variable['critiqueMin'], 7);
      expect(p.variable['referenceGrossesse'], isTrue);
      expect(laboDrapeau(p.variable, 10.5), 'B');
      expect(laboDrapeau(p.variable, 6), 'CB');
    });
    test('un seuil critique se place hors de la plage de référence (refus nommé)', () {
      final refus = controlerCaracteristiques(cibleCatalogueAnalyse, {
        'valeursReference': [
          {'variable': 'HB', 'sexe': 'F', 'basse': 12, 'haute': 16, 'critiqueBasse': 13}
        ]
      });
      expect(refus?.code, 'SEUIL_CRITIQUE_INCOHERENT');
      expect(controlerCaracteristiques(cibleCatalogueAnalyse, {
        'valeursReference': [
          {'variable': 'HB', 'sexe': 'FE', 'basse': 11, 'haute': 15, 'critiqueBasse': 7}
        ]
      }), isNull);
    });
    test('« Femme enceinte » est un sexe de ligne admis ; aucune borne n’est semée', () {
      expect(sexesValeursReference.map((s) => s.$1), contains('FE'));
      expect(texteBorne(null), borneAValiderBiologiste);
    });
  });

  group('grossesse en cours à la date', () {
    final g = _m(v['grossesse']);
    for (final c in _l(g['cas'])) {
      test('vecteur : ${c['nom']}', () {
        expect(
            laboEnceinte(c['patientId'],
                grossesses: _l(g['grossesses']), accouchements: _l(g['accouchements']), jour: '${c['jour']}', declaration: c['declaration']),
            c['attendu']);
      });
    }
  });

  group('banque de sang : réservation (compatibilité ABO / Rh bloquante)', () {
    for (final c in _l(v['reservation'])) {
      test('vecteur : ${c['nom']}', () {
        expect(sangRefusReservation(_m(c['poche']), patientId: 'P1', aboPatient: '${c['abo']}', rhPatient: '${c['rh']}', jour: '2026-12-08')?.code, c['attendu']);
      });
    }
    test('sans patient : refus nommé', () {
      expect(sangRefusReservation({'produit': 'cgr', 'groupe': 'O+'}, patientId: null, aboPatient: 'O', rhPatient: 'pos', jour: '2026-12-08')?.code, 'PATIENT_REQUIS');
    });
    test('la réservation verrouille la poche, la délivrance garde le receveur', () {
      final patch = sangPatchReservation(patientId: 'P1', patientCode: 'X/1/26', utilisateur: 'agent', maintenant: maintenant);
      final reservee = {'reference': 'PSL-1', 'produit': 'cgr', 'groupe': 'O+', 'datePeremption': '2026-12-30', ...patch};
      expect(sangStatutPoche(reservee), 'reserve');
      expect(sangRefusReservation(reservee, patientId: 'P2', aboPatient: 'O', rhPatient: 'pos', jour: '2026-12-08')?.code, 'POCHE_NON_DISPONIBLE');
      final d = sangDelivrer(reservee, service: 'Hospitalisation', utilisateur: 'agent', maintenant: maintenant, jour: '2026-12-08');
      expect(d.refus, isNull);
      expect(sangStatutPoche({...reservee, ...d.patch!}), 'delivre');
      expect({...reservee, ...d.patch!}['reserveePourPatientId'], 'P1');
      expect(sangDelivrer({'groupe': 'O+'}, service: 'X', utilisateur: 'a', maintenant: maintenant, jour: '2026-12-08').refus?.code, 'POCHE_NON_RESERVEE');
    });
    test('la destruction est un statut motivé, jamais une suppression (RG-14)', () {
      expect(sangDetruire({'groupe': 'O+'}, motif: '', utilisateur: 'a', maintenant: maintenant).refus?.code, 'MOTIF_REQUIS');
      final d = sangDetruire({'groupe': 'O+'}, motif: 'Périmée', utilisateur: 'a', maintenant: maintenant);
      expect(d.patch!['statutPoche'], 'detruit');
      expect(sangDetruire({'transfuseeLe': '2026-12-01'}, motif: 'x', utilisateur: 'a', maintenant: maintenant).refus?.code, 'POCHE_NON_DESTRUCTIBLE');
    });
    test('une poche ancienne garde un statut lisible ; la traçabilité poche → receveur se lit dans la surveillance transfusionnelle', () {
      expect(sangStatutPoche({'transfuseeLe': '2026-08-24'}), 'transfuse');
      expect(sangStatutPoche({'reserve': true}), 'reserve');
      expect(sangStatutPoche({}), 'disponible');
      expect(sangTransfusionsDe({'reference': 'PSL-1'}, [
        {'pochePSL': 'PSL-1', 'patientId': 'P1'},
        {'pochePSL': 'PSL-2'}
      ]).length, 1);
    });
  });

  group('banque de sang : mise à disposition (quatre marqueurs) et réception', () {
    for (final c in _l(v['liberation'])) {
      test('vecteur : ${c['nom']}', () => expect(sangRefusLiberation(_m(c['poche']), jour: '2026-12-08')?.code, c['attendu']));
    }
    test('une poche issue d’un don entre en quarantaine ; reçue d’un centre, disponible', () {
      expect(sangFicheReception({'origine': 'donneur', 'volume': '450'})['statutPoche'], 'quarantaine');
      expect(sangFicheReception({'origine': 'donneur', 'volume': '450'})['volume'], 450);
      expect(sangFicheReception({'origine': 'centre'})['statutPoche'], 'disponible');
    });
    test('statut sérologique d’un donneur', () {
      expect(sangStatutSerologique({'marqueur_vih': 'negatif', 'marqueur_vhb': 'negatif', 'marqueur_vhc': 'negatif', 'marqueur_syphilis': 'negatif'}), 'negatif');
      expect(sangStatutSerologique({'marqueur_vih': 'positif'}), 'positif');
      expect(sangStatutSerologique({}), 'incomplet');
    });
  });

  group('banque de sang : péremption proche', () {
    for (final c in _l(v['peremption'])) {
      test('vecteur : ${c['nom']}', () => expect(sangPeremptionProche(_m(c['poche']), '2026-12-08', c['jours'] as int), c['attendu']));
    }
    test('paramètre daté, graine 5 jours (spécification), borné', () {
      expect(definitionDeParametre(cleLaboPeremptionPocheJours)!.defaut, 5);
      expect(laboPeremptionPocheJours(null), 5);
      expect(laboPeremptionPocheJours('7'), 7);
      expect(laboPeremptionPocheJours('500'), 5);
    });
  });

  group('délai de rendu (TAT)', () {
    for (final c in _l(v['delai'])) {
      test('vecteur : ${c['nom']}', () => expect(laboDelaiRenduMinutes(_m(c['demande'])), c['attendu']));
    }
    test('moyenne sur les seuls résultats rendus', () {
      expect(laboDelaiRenduMoyen([
        {'etatAnalyse': 'valide', 'preleveLe': '2026-12-08T08:00:00Z', 'valideLe': '2026-12-08T09:00:00Z'},
        {'etatAnalyse': 'valide', 'preleveLe': '2026-12-08T08:00:00Z', 'valideLe': '2026-12-08T10:00:00Z'},
        {'etatAnalyse': 'valide_technique', 'preleveLe': '2026-12-08T08:00:00Z', 'valideLe': '2026-12-08T20:00:00Z'},
      ]), 90);
      expect(laboDelaiRenduMoyen(const []), isNull);
      expect(laboTexteDelai(125), '2 h 05');
      expect(laboTexteDelai(null), 'Non calculable');
    });
  });

  group('classements des demandes (filtres avancés)', () {
    for (final c in _l(v['statutDemande'])) {
      test('statut, tube, saisie : ${c['nom']}', () {
        final d = _m(c['demande']);
        expect(laboStatutDemande(d), c['attendu']);
        expect(laboStatutTube(d), c['tube']);
        expect(laboStatutSaisie(d), c['saisie']);
      });
    }
    for (final c in _l(v['origine'])) {
      test('origine : ${c['nom']}', () => expect(laboOrigineDemande(_m(c['demande'])), c['attendu']));
    }
    for (final c in _l(v['prelevement'])) {
      test('type de prélèvement : « ${c['echantillon']} »', () => expect(laboTypePrelevement(c['echantillon']), c['attendu']));
    }
    test('urgence : case « urgent » ou urgence de la fiche du service', () {
      expect(laboUrgente({'urgent': true}), isTrue);
      expect(laboUrgente({'urgence': 'bilan'}), isTrue);
      expect(laboUrgente({'urgence': 'aucune'}), isFalse);
    });
    test('file de la salle de prélèvement', () {
      expect(laboStatutFile({}), 'en_attente');
      expect(laboStatutFile({'appeleLe': 'x'}), 'appele');
      expect(laboStatutFile({'appeleLe': 'x', 'preleveLe': 'y'}), 'preleve');
    });
  });

  group('remise d’un résultat', () {
    test('seul un résultat validé biologiquement se remet, une fois, à une personne nommée', () {
      expect(laboPatchRemise({'etatAnalyse': 'valide_technique'}, remisA: 'Patient', utilisateur: 'a', maintenant: maintenant).refus?.code, 'RESULTAT_NON_VALIDE');
      expect(laboPatchRemise({'etatAnalyse': 'valide'}, remisA: ' ', utilisateur: 'a', maintenant: maintenant).refus?.code, 'DESTINATAIRE_REQUIS');
      final r = laboPatchRemise({'etatAnalyse': 'valide'}, remisA: 'Le patient', utilisateur: 'a', maintenant: maintenant);
      expect(laboStatutRemise({...r.patch!}), 'remis');
      expect(laboPatchRemise({'etatAnalyse': 'valide', ...r.patch!}, remisA: 'x', utilisateur: 'a', maintenant: maintenant).refus?.code, 'DEJA_REMIS');
      expect(laboStatutRemise({}), 'pret');
    });
  });

  group('réactifs : stabilité après ouverture', () {
    for (final c in _l(v['flacon'])) {
      test('vecteur : ${c['nom']}', () => expect(laboStatutFlacon(_m(c['produit']), '2026-12-08'), c['attendu']));
    }
    test('déclarer l’ouverture : stabilité entière > 0', () {
      expect(laboPatchOuvertureFlacon(stabiliteJours: '0', utilisateur: 'a', jour: '2026-12-08').refus?.code, 'STABILITE_INVALIDE');
      expect(laboPatchOuvertureFlacon(stabiliteJours: '14', utilisateur: 'a', jour: '2026-12-08').patch!['stabiliteApresOuvertureJours'], 14);
    });
  });
}
