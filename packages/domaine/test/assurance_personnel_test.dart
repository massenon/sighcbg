// L'ASSURANCE DU PERSONNEL — MODULE M10 (Direction, 06/12/2026) : règles M10-FAM-01 à 04 (ayants droit), M10-PLF-01 à 03 (plafond, consommation, dépassement), départ de
// l'agent (clôture en cascade), vérification d'un bon par son QR interne. Vecteurs : test/vecteurs/assurance_personnel.json.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

Map<String, Object?> _m(Object? o) => (o as Map).cast<String, Object?>();
Map<String, Object?>? _mo(Object? o) => o == null ? null : _m(o);
List<Map<String, Object?>> _l(Object? o) => [for (final x in (o as List? ?? const [])) _m(x)];
ReglagesAssurancePersonnel _r(Object? o) {
  final m = _m(o);
  return ReglagesAssurancePersonnel.depuis((cle) => m[cle]);
}

void main() {
  final v = _m(jsonDecode(File('test/vecteurs/assurance_personnel.json').readAsStringSync()));
  final bons = _l(v['bons']);
  Map<String, Object?> bon(Object? id) => bons.firstWhere((b) => b['id'] == id);

  group('paramètres : datés, famille RH, aucune limite semée', () {
    test('les sept paramètres sont au registre, sans valeur de clinique', () {
      for (final cle in apClesParametres) {
        final d = definitionDeParametre(cle);
        expect(d, isNotNull, reason: cle);
        expect(d!.famille, 'rh', reason: cle);
        if (d.type == TypeParametre.entier) expect(d.defaut, 0, reason: '$cle : 0 = aucune limite');
      }
      expect(definitionDeParametre(apClePlafondMode)!.defaut, apPlafondIllimite);
    });

    test('graine vide : ni quota, ni âge limite, ni plafond, ni seuil', () {
      final r = ReglagesAssurancePersonnel.depuis((cle) => definitionDeParametre(cle)?.defaut);
      expect([r.quotaConjoints, r.quotaEnfants, r.ageLimiteEnfant, r.plafondAnnuel, r.seuilAlertePct], everyElement(isNull));
      expect(r.illimite, isTrue);
      expect(r.justificatifExige, isFalse);
    });

    test('le geste de dérogation est réservé à la Direction et aux RH d’origine', () {
      final g = DroitsGestes(fiches: const []);
      expect(g.rolesAvec(gesteRhAssuranceDerogerPlafond, const ['admin', 'rh', 'da', 'direction', 'caissier', 'medecin']), ['rh', 'da', 'direction']);
    });

    test('vérifier un bon et enregistrer son exécution : laboratoire, imagerie et pharmacie d’origine', () {
      final g = DroitsGestes(fiches: const []);
      expect(g.rolesAvec(gesteRhAssuranceVerifierBon, const ['laborantin', 'responsable_radiologie', 'echographiste', 'pharmacien', 'caissier', 'medecin', 'reception']), ['laborantin', 'responsable_radiologie', 'echographiste', 'pharmacien', 'caissier']);
    });

    test('les bons M10 ont leur série de numérotation propre, annuelle', () {
      final n = numeroSuivant(apSerieBons, date: '2026-12-06', existants: const []);
      expect(n, endsWith('-2026-00001'));
      expect(numeroSuivant(apSerieBons, date: '2026-12-06', existants: [
        {'numero': n}
      ]), endsWith('-2026-00002'));
      expect(n, isNot(startsWith(numeroSuivant('caisse.factures', date: '2026-12-06', existants: const []).split('-').first + '-')));
    });
  });

  group('M10-FAM-02 : âge et date limite', () {
    for (final c in _l(v['ages'])) {
      test('${c['nom']}', () => expect(apAge(c['naissance'], c['date']), c['age']));
    }
    for (final c in _l(v['datesLimite'])) {
      test('${c['nom']}', () => expect(apDateLimiteAge(c['naissance'], c['ageLimite'] as int?), c['limite']));
    }
    for (final c in _l(v['statutsMembre'])) {
      test('${c['nom']}', () => expect(apStatutMembre(_m(c['membre']), naissance: c['naissance'], reglages: _r(c['reglages']), date: '${c['date']}'), c['statut']));
    }
  });

  group('M10-FAM-01 à 04 : ajout d’un ayant droit', () {
    for (final c in _l(v['ajoutsMembre'])) {
      test('${c['nom']}', () {
        final r = apControlerAjoutMembre(
            agentId: 'AG1', saisie: _m(c['saisie']), patient: _mo(c['patient']), membres: _l(c['membres']), naissances: const {}, reglages: _r(c['reglages']), date: '2026-12-06', droits: _mo(c['droits']));
        expect(r.refus?.code, c['code']);
        if (r.refus != null) {
          expect(r.refus!.motif, isNotEmpty);
          expect(r.refus!.geste, isNotEmpty);
        } else {
          expect(r.avertissements.length, c['avertissements']);
        }
      });
    }

    test('désactiver un ayant droit : date, motif et auteur ; jamais deux fois', () {
      final r = apDesactiverMembre({'id': 'M1'}, date: '2026-12-06', motif: 'Divorce', auteur: 'RESPONSABLE Rh');
      expect(r.refus, isNull);
      expect(r.patch, {'desactiveLe': '2026-12-06', 'desactiveMotif': 'Divorce', 'desactivePar': 'RESPONSABLE Rh'});
      expect(apDesactiverMembre({'id': 'M1'}, date: '2026-12-06', motif: '', auteur: 'RESPONSABLE Rh').refus!.code, 'M10_FAM_DESACTIVATION_INCOMPLETE');
      expect(apDesactiverMembre({'id': 'M1', ...r.patch}, date: '2026-12-07', motif: 'Encore', auteur: 'RESPONSABLE Rh').refus!.code, 'M10_FAM_DEJA_DESACTIVE');
    });
  });

  group('M10-PLF-02 : consommation = tarif des actes + PAMP des médicaments', () {
    for (final c in _l(v['valeursBon'])) {
      test('${c['nom']}', () {
        final b = bon(c['bon']);
        expect(apValeurBon(b), c['valeur']);
        expect(apValeurBon(b, nature: apLigneActe), c['actes']);
        expect(apValeurBon(b, nature: apLigneProduit), c['produits']);
        expect(apLignesAValoriser(b), c['aValoriser']);
      });
    }
  });

  group('M10-PLF-01 : plafond par foyer, individuel ou illimité', () {
    for (final c in _l(v['plafonds'])) {
      test('${c['nom']}', () {
        final s = apSituationPlafond(reglages: _r(c['reglages']), bons: bons, agentId: '${c['agentId']}', patientId: '${c['patientId']}', annee: c['annee'] as int);
        expect(s.toJson(), c['situation']);
      });
    }

    test('répertoire : au plafond individuel, l’état de l’agent est celui du bénéficiaire le plus avancé', () {
      final r = _r({apClePlafondMode: apPlafondIndividuel, apClePlafondAnnuel: 6300});
      final s = apSituationAgent(reglages: r, bons: bons, agentId: 'AG1', patientIds: const ['P-AG1', 'P1'], annee: 2026);
      expect(s.etat, apSituationAtteinte);
      expect(s.consomme, 6300);
      expect(s.solde, 0);
    });
  });

  group('M10-PLF-03 et droits : émission d’un bon', () {
    for (final c in _l(v['emissions'])) {
      test('${c['nom']}', () {
        final d = _mo(c['derogation']);
        final r = apControlerEmission(
            agent: _mo(c['agent']),
            droits: _mo(c['droits']),
            lien: '${c['lien']}',
            statutMembre: '${c['statutMembre'] ?? apMembreActif}',
            patientId: '${c['patientId']}',
            lignes: _l(c['lignes']),
            reglages: _r(c['reglages']),
            bons: bons,
            date: '${c['date']}',
            derogation: d == null ? null : DerogationPlafond(par: '${d['par']}', le: '${d['le']}', motif: '${d['motif']}'),
            peutDeroger: c['peutDeroger'] == true);
        expect(r.refus?.code, c['code']);
        expect(r.valeur, c['valeur']);
        expect(r.depassement, c['depassement']);
        if (r.refus != null) expect(r.refus!.geste, isNotEmpty);
      });
    }

    test('le refus de dépassement invite à facturer l’excédent en caisse normale, ou à demander une dérogation', () {
      final r = apControlerEmission(
          agent: {'id': 'AG1'},
          droits: null,
          lien: apLienAgent,
          patientId: 'P-AG1',
          lignes: [
            {'nature': apLigneActe, 'designation': 'Consultation', 'quantite': 1, 'prixUnitaire': 5000}
          ],
          reglages: _r({apClePlafondMode: apPlafondFoyer, apClePlafondAnnuel: 12000}),
          bons: bons,
          date: '2026-12-06');
      expect(r.refus!.geste, contains('caisse normale'));
      expect(r.refus!.geste, contains('dérogation'));
      expect(r.refus!.geste, contains('la Direction'));
    });

    test('annuler un bon : motif et auteur, jamais deux fois ; le bon annulé ne compte plus', () {
      final b = bon('B1');
      expect(apAnnulerBon(b, motif: '', auteur: 'X', instant: '2026-12-06T10:00:00.000').refus!.code, 'M10_BON_ANNULATION_MOTIF');
      final r = apAnnulerBon(b, motif: 'Erreur de bénéficiaire', auteur: 'RESPONSABLE Rh', instant: '2026-12-06T10:00:00.000');
      expect(r.refus, isNull);
      expect(r.patch['statutBon'], apBonAnnule);
      expect(apAnnulerBon({...b, ...r.patch}, motif: 'Encore', auteur: 'X', instant: 'i').refus!.code, 'M10_BON_DEJA_ANNULE');
      final apres = [for (final x in bons) x['id'] == 'B1' ? {...x, ...r.patch} : x];
      expect(apConsommation(apres, agentId: 'AG1', annee: 2026), 4000);
    });
  });

  group('départ de l’agent : clôture en cascade', () {
    for (final c in _l(v['departs'])) {
      test('${c['nom']}', () {
        final r = apCloturerDroits(droits: _mo(c['droits']), membres: _l(c['membres']), date: '${c['date']}', motif: '${c['motif']}', auteur: '${c['auteur']}', instant: '${c['instant']}');
        expect(r.refus?.code, c['code']);
        if (r.refus != null) {
          expect(r.droitsPatch, isEmpty);
          expect(r.membres, isEmpty);
          return;
        }
        expect(r.droitsPatch, c['droitsPatch']);
        expect([for (final m in r.membres) m.id], c['membresClos']);
        for (final m in r.membres) {
          expect(m.patch['desactiveLe'], c['date']);
          expect(m.patch['desactivePar'], c['auteur']);
          expect(m.patch['clotureCascade'], isTrue);
        }
      });
    }

    test('après la clôture : plus aucun bon, plus aucun ayant droit actif ; dossiers et historique des bons conservés', () {
      final droits = <String, Object?>{'agentId': 'AG1'};
      final membres = [
        <String, Object?>{'id': 'M1', 'agentId': 'AG1', 'patientId': 'P1', 'lien': apLienConjoint}
      ];
      final r = apCloturerDroits(droits: droits, membres: membres, date: '2026-12-06', motif: 'Démission', auteur: 'RESPONSABLE Rh', instant: '2026-12-06T10:00:00.000');
      final clos = {...droits, ...r.droitsPatch};
      final m1 = {...membres.first, ...r.membres.first.patch};
      const reglages = ReglagesAssurancePersonnel();
      expect(apDroitsA(clos, '2026-12-06').ouverts, isTrue, reason: 'le jour du départ est le dernier jour couvert');
      expect(apDroitsA(clos, '2026-12-07').refus!.code, 'M10_DROITS_CLOS');
      expect(apDroitsA(clos, '2026-12-07').refus!.geste, contains('facture normalisée'));
      expect(apStatutMembre(m1, reglages: reglages, date: '2026-12-06'), apMembreDesactive);
      final lignes = apLignesRepertoire(
          personnel: [
            {'id': 'AG1', 'matricule': 'M-001', 'nomComplet': 'AGENT Premier', 'service': 'Laboratoire', 'statut': 'actif'}
          ],
          droits: [clos],
          membres: [m1],
          patients: [
            {'id': 'P-AG1', 'personnelId': 'AG1', 'code': 'X/1/26'}
          ],
          bons: bons,
          reglages: reglages,
          date: '2026-12-07');
      expect(lignes.single['droits'], apDroitsClos);
      expect(lignes.single['ayantsDroitActifs'], 0);
      expect(lignes.single['consomme'], 10300, reason: 'l’historique des bons est conservé');
      expect(lignes.single['patientCode'], 'X/1/26', reason: 'le dossier médical est conservé');
    });
  });

  group('vérifier un bon par son QR de contrôle interne', () {
    for (final c in _l(v['qr'])) {
      test('${c['nom']}', () {
        final r = apLireQr('${c['contenu']}');
        expect(r.numero, c['numero']);
        expect(r.matricule, c['matricule']);
      });
    }
    for (final c in _l(v['verifications'])) {
      test('${c['nom']}', () {
        final r = apVerifierBon(_mo(c['bon']), droits: _mo(c['droits']), date: '${c['date']}');
        expect(r.statut, c['statut']);
        expect(r.executable, c['executable']);
        expect(r.code, c['code']);
        expect(r.motif, isNotEmpty);
      });
    }

    test('le contenu lu est celui que le moteur du ticket écrit', () {
      final qr = qrBonPersonnel(codeClinique: 'SIG', numero: 'N-12', matricule: 'M-001', date: DateTime(2026, 12, 6), montant: 6300);
      expect(apLireQr(qr), (numero: 'N-12', matricule: 'M-001'));
    });
  });

  group('suivi et tableau de bord', () {
    test('une ligne par prestation ; les bons annulés ne comptent pas à la valeur', () {
      final lignes = apLignesSuivi(bons.where((b) => b['agentId'] == 'AG1'));
      expect(lignes.length, 6);
      final t = apTotauxSuivi(lignes.where((l) => '${l['date']}'.startsWith('2026')));
      expect(t.bons, 2);
      expect(t.annules, 1);
      expect(t.actes, 9000);
      expect(t.medicaments, 1300);
      expect(t.valeur, 10300);
      expect(t.aValoriser, 1);
      expect(t.parMois, {'2026-03': 6300.0, '2026-05': 4000.0});
    });
  });
}
