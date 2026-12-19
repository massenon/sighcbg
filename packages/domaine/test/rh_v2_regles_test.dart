// Ressources humaines, écrans hybrides et compléments (Direction, 06/12/2026) : rejoue les vecteurs `rh_v2.json` (écrits à la main d'après la décision, aucun nom de personne).
import 'dart:convert';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

typedef F = Map<String, Object?>;
F f(Object? x) => (x as Map).cast<String, Object?>();
List<F> lf(Object? x) => [for (final e in (x as List)) f(e)];
List<List<Object?>> ll(Object? x) => [for (final e in (x as List)) (e as List).cast<Object?>()];

void main() {
  final v = lireVecteurs('rh_v2');
  final auj = '${v['aujourdhui']}';

  tearDown(TypesVacation.debrancher);

  group('types de vacation : référentiel paramétrable', () {
    test('la durée se déduit des horaires (fin ≤ début : lendemain)', () {
      for (final c in ll(v['dureeVacation'])) {
        expect(rhbDureeVacation(c[0], c[1]), c[2], reason: '$c');
      }
    });
    test('la graine reprend l’existant et sème matin, après-midi, nuit, astreinte SANS horaires', () {
      expect(rhbTypesPlanning.length, rhbTypesPlanningSemence.length);
      for (final id in ['matin', 'apres_midi', 'nuit', 'astreinte']) {
        final t = rhbTypePlanning(id)!;
        expect([t.debut, t.fin, t.duree, t.horairesARenseigner], [null, null, 0, true], reason: id);
      }
      expect(rhbTypePlanning('garde')!.duree, 24);
      for (final t in rhbTypesPlanningSemence) {
        if (t.debut != null) expect(rhbDureeVacation(t.debut, t.fin), t.duree, reason: t.id);
      }
    });
    test('la collection ajoute, remplace et archive ; un type archivé garde son libellé', () {
      final fiches = <F>[
        {'id': 'T1', 'code': 'matin', 'libelle': 'Matin', 'sigle': 'M', 'debut': '07:00', 'fin': '13:00', 'ton': 'info'},
        {'id': 'T2', 'code': 'renfort', 'libelle': 'Renfort', 'debut': '10:00', 'fin': '14:00', 'ton': 'violet'},
        {'id': 'T3', 'code': 'soiree', 'libelle': 'Soirée', 'statut': 'archive'},
      ];
      TypesVacation.brancher(() => fiches);
      final ids = [for (final t in rhbTypesPlanning) t.id];
      expect(ids.contains('soiree'), isFalse);
      expect(ids.last, 'renfort');
      expect(rhbTypePlanning('matin')!.duree, 6);
      expect(rhbTypePlanning('matin')!.horairesARenseigner, isFalse);
      expect([rhbTypePlanning('renfort')!.duree, rhbTypePlanning('renfort')!.couleur, rhbTypePlanning('renfort')!.court], [4, 'neutral', 'renfort']);
      expect(rhbTypePlanningLabel('soiree'), 'Soirée');
      expect(ids.indexOf('matin'), [for (final t in rhbTypesPlanningSemence) t.id].indexOf('matin') - 1, reason: 'l’ordre de la graine est gardé (soirée retirée)');
    });
    test('le contrôle nomme ses refus', () {
      String? code(F s, {List<F> ex = const [], Object? id}) => TypesVacation.controler(s, existantes: ex, idCourant: id)?.code;
      expect(code({'code': 'renfort', 'libelle': 'Renfort', 'debut': '10:00', 'fin': '14:00'}), isNull);
      expect(code({'code': 'Renfort 2', 'libelle': 'x'}), 'TYPE_VACATION_CODE');
      expect(code({'code': 'renfort', 'libelle': ' '}), 'TYPE_VACATION_LIBELLE');
      expect(code({'code': 'renfort', 'libelle': 'x', 'debut': '10:00'}), 'TYPE_VACATION_HORAIRES');
      expect(code({'code': 'renfort', 'libelle': 'x', 'debut': '10h', 'fin': '14h'}), 'TYPE_VACATION_HORAIRES');
      final ex = <F>[{'id': 'T1', 'code': 'renfort', 'libelle': 'Renfort'}];
      expect(code({'code': 'renfort', 'libelle': 'x'}, ex: ex), 'TYPE_VACATION_DOUBLON');
      expect(code({'code': 'renfort', 'libelle': 'x'}, ex: ex, id: 'T1'), isNull);
    });
  });

  group('sanctions disciplinaires', () {
    test('contrôle de la saisie', () {
      for (final c in lf(v['sanctions'])) {
        expect(rh2ControlerSanction(f(c['saisie']), aujourdhui: auj)?.code, c['code'], reason: jsonEncode(c['saisie']));
      }
    });
    test('réponse de l’agent', () {
      for (final c in lf(v['reponses'])) {
        expect(rh2ControlerReponseAgent(f(c['sanction']), texte: c['texte'], date: c['date'], piece: c['piece'])?.code, c['code'], reason: jsonEncode(c));
      }
    });
    test('un refus porte code, motif et geste', () {
      final r = rh2ControlerSanction(const {}, aujourdhui: auj)!;
      expect([r.code.isNotEmpty, r.motif.isNotEmpty, r.geste.isNotEmpty], [true, true, true]);
      expect(r.toJson()['ok'], false);
    });
  });

  group('événements de carrière', () {
    final c = f(v['carriere']);
    test('lien d’ayant droit proposé par la nature', () {
      for (final l in ll(c['liens'])) {
        expect(rh2LienAyantDroitDe(l[0]), l[1], reason: '${l[0]}');
      }
    });
    test('contrôle', () {
      for (final x in lf(c['controles'])) {
        expect(rh2ControlerEvenementCarriere(f(x['saisie']))?.code, x['code'], reason: jsonEncode(x['saisie']));
      }
    });
    test('alertes RH : non traités, dans l’horizon ou échus, triés', () {
      final a = rh2AlertesCarriere(lf(c['evenements']), aujourdhui: auj, horizonJours: c['horizonJours'] as int);
      expect([for (final x in a) [x.fiche['id'], x.jours, x.retard]], c['alertes']);
    });
  });

  group('formations et congrès', () {
    final g = f(v['formations']);
    test('contrôle de la demande', () {
      for (final x in lf(g['controles'])) {
        expect(rh2ControlerFormation(f(x['saisie']))?.code, x['code'], reason: jsonEncode(x['saisie']));
      }
    });
    test('demandé → approuvé → payé, refus nommés', () {
      for (final x in lf(g['transitions'])) {
        final r = rh2TransitionFormation(f(x['fiche']), '${x['vers']}', auteur: '${x['auteur']}', instant: 'T', montant: x['montant'], piece: x['piece'], motif: x['motif']);
        expect(r.refus?.code, x['code'], reason: jsonEncode(x));
        if (x['patch'] != null) {
          for (final e in f(x['patch']).entries) {
            expect(r.patch[e.key], e.value, reason: '${e.key} ${jsonEncode(x)}');
          }
        } else {
          expect(r.patch, isEmpty);
        }
      }
    });
    test('bilan', () {
      final b = rh2BilanFormations(lf(f(g['bilan'])['fiches']));
      expect({'demande': b.demande, 'approuve': b.approuve, 'paye': b.paye, 'enAttente': b.enAttente}, f(g['bilan'])['attendu']);
    });
  });

  group('opérations d’hygiène', () {
    final h = f(v['hygiene']);
    test('points de contrôle saisis', () => expect(rh2PointsControle(f(h['points'])['texte']), f(h['points'])['attendu']));
    test('contrôle', () {
      for (final x in lf(h['controles'])) {
        expect(rh2ControlerOperationHygiene(f(x['saisie']))?.code, x['code'], reason: jsonEncode(x['saisie']));
      }
    });
    test('exécution horodatée, jamais réécrite', () {
      for (final x in lf(h['cochages'])) {
        final r = rh2CocherPoint(f(x['operation']), '${x['point']}', auteur: '${x['auteur']}', instant: 'T1');
        expect([r.refus?.code, r.executions.length, r.etat], [x['code'], x['faits'], x['etat']], reason: jsonEncode(x));
        if (r.refus == null) expect(r.executions.last, {'point': x['point'], 'par': x['auteur'], 'le': 'T1'});
      }
    });
  });

  group('clôturer le départ', () {
    final d = f(v['depart']);
    test('cascade : contrats résiliés, comptes suspendus, badges retirés ; refus nommés', () {
      for (final x in lf(d['cas'])) {
        final r = rh2PlanCloturerDepart(
            agent: f(x['agent']), date: x['date'], motif: x['motif'], auteur: '${x['auteur']}', instant: 'T', contrats: lf(d['contrats']), utilisateurs: lf(d['utilisateurs']), badges: lf(d['badges']));
        expect(r.refus?.code, x['code'], reason: jsonEncode(x));
        if (x['code'] != null) {
          expect(r.plan, isNull);
          continue;
        }
        final p = r.plan!;
        expect([for (final c in p.contrats) c.id], x['contrats']);
        expect([for (final c in p.comptes) c.id], x['comptes']);
        expect([for (final c in p.badges) c.id], x['badges']);
        expect(p.agent['dateSortie'], x['date']);
        expect(p.agent['departCloturePar'], x['auteur']);
        expect(p.contrats.every((c) => c.patch['statutContrat'] == 'resilie' && c.patch['resilieLe'] == x['date']), isTrue);
        expect(p.comptes.every((c) => c.patch['actif'] == false), isTrue);
        expect(p.badges.every((c) => c.patch['etat'] == 'retire'), isTrue);
      }
    });
  });

  group('contrats', () {
    final c = f(v['contrats']);
    final h = c['horizonJours'] as int;
    test('fin de la période d’essai', () {
      for (final x in ll(c['finEssai'])) {
        expect(rh2FinEssai(f(x[0])), x[1], reason: jsonEncode(x[0]));
      }
    });
    test('statut calculé', () {
      for (final x in ll(c['statuts'])) {
        expect(rh2StatutContrat(f(x[0]), aujourdhui: auj, horizonJours: h), x[1], reason: jsonEncode(x[0]));
      }
    });
    test('échéances à 30 et 60 jours', () {
      final e = f(c['echeances']);
      expect([seuilSeme(rh2CleEcheanceProche), seuilSeme(rh2CleEcheance)], [30, 60], reason: 'valeurs de départ des deux paramètres');
      expect([for (final x in rh2ContratsAEcheance(lf(e['contrats']), aujourdhui: auj, jours: 30)) x['id']], e['a30']);
      expect([for (final x in rh2ContratsAEcheance(lf(e['contrats']), aujourdhui: auj, jours: 60)) x['id']], e['a60']);
    });
    test('résilier', () {
      for (final x in lf(c['resiliations'])) {
        final r = rh2ResilierContrat(f(x['contrat']), date: x['date'], motif: x['motif'], auteur: '${x['auteur']}');
        expect(r.refus?.code, x['code'], reason: jsonEncode(x));
        if (x['code'] == null) expect([r.patch['statutContrat'], r.patch['resilieLe'], r.patch['resiliationMotif']], ['resilie', x['date'], x['motif']]);
      }
    });
    test('renouveler', () {
      for (final x in lf(c['renouvellements'])) {
        final r = rh2RenouvelerContrat(f(x['contrat']), nouvelleFin: x['nouvelleFin'], auteur: 'U1', instant: 'T');
        expect(r.refus?.code, x['code'], reason: jsonEncode(x));
        if (x['code'] == null) expect([r.patch['dateFin'], (r.patch['renouvellements'] as List).length], [x['dateFin'], x['historique']]);
      }
    });
    test('avenants', () {
      for (final x in lf(c['avenants'])) {
        expect(rh2ControlerAvenant(f(x['avenant']), contrat: x['contrat'] == null ? null : f(x['contrat']))?.code, x['code'], reason: jsonEncode(x));
      }
    });
  });

  group('congés', () {
    final c = f(v['conges']);
    test('jours acquis (prorata des mois entamés si la règle le demande)', () {
      for (final x in ll(c['acquis'])) {
        expect(rh2JoursAcquis(f(x[0]), annee: x[1] as int, dateEmbauche: x[2]), x[3], reason: jsonEncode(x));
      }
    });
    test('compteurs acquis / pris / restants ; sans règle : à renseigner, jamais zéro', () {
      final k = f(c['compteurs']);
      final l = rh2CompteursConges(employeId: k['employeId'], conges: lf(c['conges']), droits: lf(c['droits']), annee: k['annee'] as int);
      expect([for (final x in l) [x.nature, x.acquis, x.pris, x.enAttente, x.restants]], k['attendu']);
    });
    test('règles d’acquisition : contrôle', () {
      for (final x in lf(c['controlesDroits'])) {
        expect(rh2ControlerDroitConge(f(x['saisie']), existants: lf(c['droits']))?.code, x['code'], reason: jsonEncode(x['saisie']));
      }
    });
    test('congé validé couvrant une date ; refus de la vacation de travail', () {
      for (final x in ll(c['couvertures'])) {
        expect(rh2CongeValideCouvrant(x[0], x[1], lf(c['conges'])) != null, x[2], reason: '$x');
      }
      for (final x in ll(c['refusVacation'])) {
        expect(rh2RefusVacationSurConge(employeId: x[0], date: x[1], vacationDeTravail: x[2] as bool, conges: lf(c['conges']))?.code, x[3], reason: '$x');
      }
    });
  });

  group('type de jour', () {
    final j = f(v['jours']);
    test('semaine, week-end, férié du référentiel', () {
      for (final x in ll(j['types'])) {
        expect(rh2TypeJour(x[0], lf(j['feries'])), x[1], reason: '${x[0]}');
      }
      expect(rh2TypeJour('2026-11-02', const []), 'semaine', reason: 'graine vide : aucun férié inventé');
      final r = rh2RepartitionParJour(lf(j['vacations']), lf(j['feries']));
      expect({'semaine': r.semaine, 'weekend': r.weekend, 'ferie': r.ferie}, j['repartition']);
    });
    test('contrôle du référentiel', () {
      for (final x in lf(j['controles'])) {
        expect(rh2ControlerJourFerie(f(x['saisie']), existants: lf(j['feries']))?.code, x['code'], reason: jsonEncode(x['saisie']));
      }
    });
  });

  group('badge : QR signé', () {
    final b = f(v['badge']);
    test('HMAC-SHA-256 (RFC 4231)', () {
      for (final x in lf(b['hmac'])) {
        final cle = x['cleHex'] != null ? [for (var i = 0; i < '${x['cleHex']}'.length; i += 2) int.parse('${x['cleHex']}'.substring(i, i + 2), radix: 16)] : utf8.encode('${x['cleTexte']}');
        expect(rh2HmacSha256(cle, utf8.encode('${x['message']}')), x['attendu']);
      }
    });
    test('signer, relire, vérifier', () {
      final charge = '${b['charge']}', cle = '${b['cle']}';
      final qr = rh2SignerQr(cle, charge);
      expect(qr.startsWith('$charge|SIG:'), isTrue);
      expect(qr.length, charge.length + 5 + rh2LongueurJeton);
      expect(utf8.encode(qr).length <= rhcQrOctetsMax, isTrue);
      final l = rh2LireQrSigne(qr);
      expect([l.charge, l.jeton], [charge, rh2JetonBadge(cle, charge)]);
      expect(rh2VerifierSignature(cle, qr).verdict, 'valide');
      expect(rh2VerifierSignature('${b['autreCle']}', qr).verdict, 'invalide');
      expect(rh2VerifierSignature('${b['autreCle']}', qr).refus!.code, 'BADGE_SIGNATURE_INVALIDE');
      expect(rh2VerifierSignature(cle, qr.replaceFirst('MAT:12', 'MAT:13')).verdict, 'invalide', reason: 'le matricule seul ne suffit plus');
      expect(rh2VerifierSignature(cle, charge).verdict, 'absente');
      expect(rh2VerifierSignature(cle, 'BDG-00001-2026').verdict, 'absente');
    });
  });

  group('tableau de bord, présences, permanences', () {
    final t = f(v['tableauDeBord']);
    test('répartition par sexe', () => expect(rh2RepartitionSexe(lf(t['personnel'])), t['sexe']));
    test('absentéisme du mois ; non calculable sans pointage', () {
      for (final k in ['absenteisme', 'absenteismeVide']) {
        final a = f(t[k]);
        final r = rh2Absenteisme(lf(t['presences']), '${a['mois']}');
        expect([r.absences, r.pointages, r.taux], [a['absences'], a['pointages'], a['taux']], reason: k);
      }
    });
    test('gardes planifiées contre réalisées', () {
      final g = f(t['gardes']);
      final r = rh2GardesPlanifieesRealisees(lf(t['planning']), lf(t['presences']), '${g['mois']}', estGarde: (x) => (g['types'] as List).contains(x));
      expect([r.planifiees, r.realisees], [g['planifiees'], g['realisees']]);
    });
    test('heures prévues contre réalisées', () {
      final h = f(t['heures']);
      final d = f(h['durees']);
      final r = rh2HeuresPrevuesRealisees(lf(t['planning']), lf(t['presences']), '${h['mois']}', dureeType: (x) => ((d[x] as num?) ?? 0).toDouble());
      expect([r.prevues, r.realisees, r.pointagesIncomplets], [h['prevues'], h['realisees'], h['pointagesIncomplets']]);
      expect(rh2HeuresRealisees(const {'heureArrivee': '08:00'}), isNull);
    });
    test('permanences : planifiée, effectuée, remplacée', () {
      for (final x in ll(t['permanences'])) {
        final vac = lf(t['planning']).firstWhere((p) => p['employeId'] == x[0] && p['date'] == x[1]);
        expect(rh2EtatPermanence(vac, lf(t['presences'])), x[2], reason: '$x');
      }
    });
test('sexe : lu, jamais déduit ; l’indicateur dit les fiches non renseignées', () {
      final s = f(v['sexe']);
      for (final x in ll(s['lus'])) {
        expect(rh2SexeLu(x[0]), x[1], reason: '${x[0]}');
      }
      for (final x in ll(s['indicateurs'])) {
        expect(rh2FemmesHommes(lf(x[0])), x[1]);
        expect(rhaKpisPersonnel(lf(x[0])).last.valeur, x[1]);
      }
      expect(rh2SexeLu('Marie'), isNull, reason: 'aucune déduction d’un prénom');
    });
        test('absences justifiées : permission, arrêt maladie', () {
      for (final x in lf(v['absences'])) {
        expect(rh2ControlerAbsenceJustifiee(f(x['saisie']))?.code, x['code'], reason: jsonEncode(x['saisie']));
      }
    });
  });
}
