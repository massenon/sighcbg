import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// LE SOCLE DES POSTES DE SPÉCIALITÉ (Spécification Spécialités, Direction, 08/12/2026) : scores standard rejoués sur les vecteurs `test/vecteurs/spec_socle.json`,
/// questions apportées par les outils, compte rendu verrouillé, posologie bloquée par l'allergie, séances sous accord préalable, synthèse comparée.
void main() {
  final v = (jsonDecode(File('test/vecteurs/spec_socle.json').readAsStringSync()) as Map).cast<String, Object?>();
  List<Map<String, Object?>> cas(String k) => [for (final x in v[k] as List) (x as Map).cast<String, Object?>()];

  group('scores (vecteurs)', () {
    test('Glasgow : somme des trois axes de l’échelle du module Hospitalisation', () {
      for (final c in cas('glasgow')) {
        final r = specGlasgow((c['reponses'] as Map).cast<String, Object?>());
        expect(r.score, c['score'], reason: '${c['reponses']}');
        expect(r.refus?.code, c['refus'], reason: '${c['reponses']}');
        expect(r.niveau, c['interpretation'], reason: 'interprétation de ${c['reponses']}');
      }
    });
    test('IPSS : résultat et interprétation (bandes publiées 0-7, 8-19, 20-35)', () {
      for (final c in cas('ipss')) {
        final r = specIpss((c['reponses'] as Map).cast<String, Object?>());
        expect(r.score, c['score'], reason: '${c['reponses']}');
        expect(r.severite, c['interpretation'], reason: '${c['reponses']}');
        expect(r.refus?.code, c['refus'], reason: '${c['reponses']}');
      }
    });
    test('DAS28 : résultat, formule et interprétation (seuils publiés 2,6 / 3,2 / 5,1)', () {
      for (final c in cas('das28')) {
        final r = specDas28(nad: c['nad'], nag: c['nag'], egp: c['egp'], vs: c['vs'], crp: c['crp']);
        expect(r.score, c['score'], reason: '$c');
        expect(r.formule, c['formule'], reason: '$c');
        expect(r.activite, c['interpretation'], reason: '$c');
        expect(r.refus?.code, c['refus'], reason: '$c');
      }
    });
    test('ASA : classe de l’échelle du bloc, suffixe E en urgence', () {
      for (final c in cas('asa')) {
        final r = specAsa(c['valeur'], urgence: c['urgence']);
        expect(r.classe, c['classe'], reason: '${c['valeur']}');
        expect(r.libelle, c['interpretation'], reason: '${c['valeur']}');
        expect(r.refus?.code, c['refus'], reason: '${c['valeur']}');
      }
    });
    test('force MRC de 0 à 5', () {
      for (final c in cas('force')) {
        final r = specForceMrc(c['valeur']);
        expect(r.cote, c['cote'], reason: '${c['valeur']}');
        expect(r.libelle, c['libelle'], reason: '${c['valeur']}');
        expect(r.refus?.code, c['refus'], reason: '${c['valeur']}');
      }
    });
    test('EVA de 0 à 10', () {
      for (final c in cas('eva')) {
        final r = specEva(c['valeur']);
        expect(r.valeur, c['resultat'], reason: '${c['valeur']}');
        expect(r.interpretation, c['interpretation'], reason: '${c['valeur']}');
        expect(r.refus?.code, c['refus'], reason: '${c['valeur']}');
      }
    });
    test('seuils PSA, HbA1c, PIO : proposés, toujours accompagnés de la mention', () {
      for (final c in cas('seuils')) {
        final r = specLectureSeuil('${c['code']}', c['valeur'], fiche: {if (c['seuilsFiche'] != null) 'seuils': c['seuilsFiche']});
        if (c['absent'] == true) {
          expect(r, isNull, reason: '$c');
          continue;
        }
        expect(r!.seuil, c['seuil'], reason: '$c');
        expect(r.depasse, c['depasse'], reason: '$c');
        expect(r.mention, 'adopté par la Direction, à contresigner par le médecin chef', reason: 'validations du 08/12/2026 (VM-02)');
      }
      expect(specSeuilsProposes.keys, containsAll(['psa', 'hba1c', 'tension_od', 'tension_og']));
    });
    test('tables de référence (OMS, PEV) : non embarquées, donc « à fournir », jamais inventées', () {
      for (final code in ['croissance_oms', 'calendrier_pev']) {
        expect(specTablesReference[code]!.embarquee, isFalse);
        expect(specEtatTableReference(code), contains('à fournir'));
      }
    });
    test('terme et date prévue (durée de référence réglée à la fiche, aucune en graine)', () {
      for (final c in cas('terme')) {
        final r = specTermeGrossesse(c['ddr'], jour: '${c['jour']}', joursReference: (c['joursReference'] as num?)?.toInt());
        expect(r.dpa, c['dpa'], reason: '${c['ddr']}');
        expect(r.semaines, c['semaines'], reason: '${c['ddr']}');
        expect(r.jours, c['jours'], reason: '${c['ddr']}');
        expect(r.refus?.code, c['refus'], reason: '${c['ddr']}');
      }
    });
  });

  group('compte rendu verrouillé après validation (vecteurs)', () {
    test('modification et validation', () {
      for (final c in cas('cr')) {
        final f = (c['consultation'] as Map).cast<String, Object?>();
        expect(specRefusModificationCr(f)?.code, c['refusModification'], reason: '$f');
        expect(specRefusValidationCr(f)?.code, c['refusValidation'], reason: '$f');
      }
      final p = specValidationCr(auteur: 'Praticien', maintenant: DateTime.utc(2026, 12, 8, 9));
      expect(specCrValide(p), isTrue);
      expect(specStatutCr(p), 'valide');
    });
  });

  group('séances sous accord préalable (vecteurs)', () {
    test('compteur, alerte, refus de pointage', () {
      for (final c in cas('seances')) {
        final consultations = [
          for (final x in c['consultations'] as List)
            {...(x as Map).cast<String, Object?>(), 'statut': 'terminee', 'patientCode': 'P1', 'specialite': 'kinesitherapie'}
        ];
        final s = specSuiviSeances(consultations, patientCode: 'P1', specialite: 'kinesitherapie', alerteAvant: (c['alerteAvant'] as num?)?.toInt());
        expect(s.statut, c['statut'], reason: '${c['cas']}');
        expect(s.etat.faites, c['faites'], reason: '${c['cas']}');
        expect(s.restantesAccord, c['restantesAccord'], reason: '${c['cas']}');
        expect(specRefusPointageAccord(s)?.code, c['refusPointage'], reason: '${c['cas']}');
        expect(specRefusPointageAccord(s, nouvellesPrevues: 5), isNull, reason: 'une nouvelle série n’est jamais refusée');
      }
    });
    test('la demande de renouvellement s’écrit une fois, avec un nombre de séances', () {
      final cs = [
        {'id': 'C1', 'statut': 'terminee', 'patientCode': 'P1', 'specialite': 'orthophonie', 'date': '2026-08-01T09:00', 'reponses': {'seances_prevues': 10, 'seances_accordees': 2}},
      ];
      final s = specSuiviSeances(cs, patientCode: 'P1', specialite: 'orthophonie');
      expect(specDemandeRenouvellement(s, auteur: 'A', maintenant: DateTime.utc(2026, 8, 2), seancesDemandees: 0).refus!.code, 'SEANCES_DEMANDEES_INVALIDES');
      final d = specDemandeRenouvellement(s, auteur: 'A', maintenant: DateTime.utc(2026, 8, 2), seancesDemandees: 10);
      expect(d.refus, isNull);
      final apres = specSuiviSeances([{...cs.single, ...d.patch!}], patientCode: 'P1', specialite: 'orthophonie');
      expect(specDemandeRenouvellement(apres, auteur: 'A', maintenant: DateTime.utc(2026, 8, 3), seancesDemandees: 10).refus!.code, 'DEMANDE_DEJA_FAITE');
      final aucune = specSuiviSeances(const [], patientCode: 'P1', specialite: 'orthophonie');
      expect(specDemandeRenouvellement(aucune, auteur: 'A', maintenant: DateTime.utc(2026, 8, 3), seancesDemandees: 10).refus!.code, 'SANS_SERIE');
    });
  });

  group('synthèse comparée (vecteurs)', () {
    test('période et période précédente de même longueur', () {
      final s = (v['synthese'] as Map).cast<String, Object?>();
      final r = specSyntheseComparee([for (final x in s['consultations'] as List) (x as Map).cast<String, Object?>()], ['cardiologie', 'pediatrie'],
          du: '${s['du']}', au: '${s['au']}');
      expect(r.duPrecedent, s['duPrecedent']);
      expect(r.auPrecedent, s['auPrecedent']);
      expect(r.courant, s['courant']);
      expect(r.precedent, s['precedent']);
      expect(r.factureCourant, s['factureCourant']);
      for (final c in cas('ecart')) {
        expect(specEcart(c['courant'] as num, c['precedent'] as num), c['texte']);
      }
    });
  });

  group('les outils apportent leurs questions', () {
    test('le modèle effectif ajoute les sections des outils, sans doublon de code', () {
      final fiches = {for (final f in specFichesDeBase()) '${f['code']}': f};
      Set<String> codes(String s) => {for (final q in specQuestionsPlates(specModeleEffectif(fiches[s]!))) '${q['code']}'};
      expect(codes('neurologie'), containsAll([...specAxesGlasgow, 'force_msd', 'reflexes', 'paires_craniennes', 'glasgow']));
      expect(codes('chirurgie'), containsAll(['asa', 'consentement', 'urgence', 'intervention']));
      expect(codes('kinesitherapie'), containsAll(['seances_accordees', 'accord_reference', 'fin_serie', 'seances_prevues']));
      expect(codes('orthophonie'), containsAll(['seances_accordees', 'fin_serie']));
      expect(codes('ophtalmologie'), containsAll(['avp_od', 'ecart_pupillaire', ...specChampsRefraction]));
      expect(codes('gynecologie'), containsAll(['cpn_rang', 'hauteur_uterine', 'bcf', 'ddr']));
      for (final f in fiches.values) {
        final plates = specQuestionsPlates(specModeleEffectif(f));
        expect(plates.length, {for (final q in plates) q['code']}.length, reason: '${f['code']} : aucune question en double');
        expect(specRefusModele(specModeleEffectif(f)), isNull, reason: '${f['code']}');
      }
      // Un modèle qui porte déjà la question de l'outil la garde telle quelle (rhumatologie : « eva »).
      final rhumato = {...fiches['rhumatologie']!, 'outils': ['das28', 'eva']};
      expect(specQuestionsPlates(specModeleEffectif(rhumato)).where((q) => q['code'] == 'eva').single['libelle'], 'Douleur (échelle de 0 à 10)');
    });
  });

  group('pédiatrie sécurisée', () {
    test('calculateur : produit exact poids × dose saisie, aucune dose par défaut (vecteurs)', () {
      for (final c in cas('posologie')) {
        final r = specPosologie(poidsKg: c['poids'], mgParKg: c['mgkg'], prises: c['prises'], doseMaxMg: c['max']);
        expect(r.doseMg, c['dose'], reason: '${c['cas']}');
        expect(r.parPriseMg, c['parPrise'], reason: '${c['cas']}');
        expect(r.plafonnee, c['plafonnee'] ?? false, reason: '${c['cas']}');
        expect(r.refus?.code, c['refus'], reason: '${c['cas']}');
      }
      // Aucune dose préenregistrée : les questions de l'aide n'ont aucune valeur par défaut, et aucune fiche ne sème de dose.
      final pedia = specFichesDeBase().firstWhere((f) => f['code'] == 'pediatrie');
      for (final q in specQuestionsPlates(specModeleEffectif(pedia))) {
        if ('${q['code']}'.startsWith('poso_')) expect(q.containsKey('defaut') || q.containsKey('valeur'), isFalse, reason: '${q['code']}');
      }
      expect(pedia.keys.where((k) => k.toLowerCase().contains('dose')), isEmpty);
    });
    test('l’aide de posologie est bloquée quand le médicament correspond à une allergie du dossier', () {
      final patient = {'allergies': 'Amoxicilline; Arachide'};
      expect(specRefusPosologieAllergie(patient, {'poso_produit': 'Amoxicilline sirop'})!.code, 'ALLERGIE_PATIENT');
      expect(specRefusPosologieAllergie(patient, {'poso_produit': 'Paracétamol'}), isNull);
      expect(specRefusPosologieAllergie(patient, const {}), isNull);
      expect(specRefusPosologieAllergie({'allergies': 'Aucune allergie connue'}, {'poso_produit': 'Amoxicilline'}), isNull);
    });
  });
}
