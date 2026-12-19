// HOSPITALISATION & SURVEILLANCE : transmissions, évaluations, bilan hydrique & drains, transferts entre services (Direction, 08/12/2026). Vecteurs :
// `test/vecteurs/hos_soins_infirmiers.json`.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

void main() {
  final v = lireVecteurs('hos_soins_infirmiers');
  Map<String, Object?> m(Object? x) => (x as Map).cast<String, Object?>();

  for (final c in liste(v['refusTransmission'])) {
    test('transmission : ${c['nom']}', () {
      final r = hosRefusTransmission(
          admissionId: '${c['admissionId']}', garde: '${c['garde']}', cible: '${c['cible']}', donnees: '${c['donnees']}', actions: '${c['actions']}', resultats: '${c['resultats']}');
      expect(r?.code, c['code']);
      if (r != null) expect(r.geste, isNotEmpty);
    });
  }

  test('une transmission validée est intangible ; l’historique d’un séjour est du plus récent au plus ancien, archivées exclues', () {
    final t = liste(v['transmissions']);
    expect(hosRefusModifierTransmission(t[0])?.code, 'TRANSMISSION_VALIDEE');
    expect(hosRefusModifierTransmission(t[1]), isNull);
    expect(hosPatchValiderTransmission('Agent essai', DateTime(2026, 12, 8, 14))['validee'], isTrue);
    expect(hosHistoriqueTransmissions(t, admissionId: 'A1').map((x) => x['id']), v['historiqueA1']);
  });

  for (final c in liste(v['refusEvaluation'])) {
    test('évaluation : ${c['nom']}', () {
      expect(hosRefusEvaluation('${c['grille']}', c['score'])?.code, c['code']);
    });
  }

  test('le niveau de risque se lit des seuils en vigueur (graines à valider) ; Braden : plus bas, plus risqué', () {
    final s = HosSeuilsEvaluation(
      evaModere: definitionDeParametre(cleHosEvaSeuilModere)!.defaut as int,
      evaEleve: definitionDeParametre(cleHosEvaSeuilEleve)!.defaut as int,
      bradenModere: definitionDeParametre(cleHosBradenSeuilModere)!.defaut as int,
      bradenEleve: definitionDeParametre(cleHosBradenSeuilEleve)!.defaut as int,
      chuteModere: definitionDeParametre(cleHosChuteSeuilModere)!.defaut as int,
      chuteEleve: definitionDeParametre(cleHosChuteSeuilEleve)!.defaut as int,
    );
    for (final c in (v['niveaux'] as List)) {
      final l = c as List;
      expect(hosNiveauRisque('${l[0]}', l[1] as num, s), l[2], reason: '$l');
    }
    expect(definitionDeParametre(cleHosEvaSeuilEleve)!.source, contains('médecin chef'));
  });

  test('dernières évaluations, évolution, réévaluation en retard', () {
    final e = liste(v['evaluations']);
    expect(hosDernieresEvaluations(e).map((x) => x['id']).toSet(), {...(v['dernieres'] as List)});
    expect([for (final x in hosEvolutionEvaluations(e, admissionId: 'A1', grille: 'eva')) [x.$1, x.$2]], v['evolutionA1Eva']);
    final r = m(v['retards']);
    for (final c in liste(r['cas'])) {
      final ev = e.firstWhere((x) => x['id'] == c['id']);
      expect(
          hosReevaluationEnRetard(ev,
              maintenant: DateTime.parse('${r['maintenant']}'), heures: r['heures'] as int, sejourEnCours: c['enCours'] == true, derniere: hosEstDerniereEvaluation(ev, e)),
          c['retard'],
          reason: '$c');
    }
  });

  test('bilan hydrique : totaux et solde calculés (saisie annulée exclue), drain actif, bornes', () {
    final b = m(v['bilan']);
    final t = m(v['totaux']);
    expect(hosTotalEntrees(b), t['entrees']);
    expect(hosTotalSorties(b), t['sorties']);
    expect(hosSoldeHydrique(b), t['solde']);
    expect(hosDrainActif(b), isTrue);
    final min = definitionDeParametre(cleHosBilanSoldeMin)!.defaut as int, max = definitionDeParametre(cleHosBilanSoldeMax)!.defaut as int;
    for (final c in (v['bornes'] as List)) {
      expect(hosSoldeHorsBornes((c as List)[0] as num, min: min, max: max), c[1], reason: '$c');
    }
    expect(hosPatchCloturerBilan(b, 'Agent essai', DateTime(2026, 12, 8, 8))['solde'], t['solde']);
  });

  for (final c in liste(v['refusSaisie'])) {
    test('saisie du bilan : ${c['nom']}', () {
      expect(hosRefusSaisieBilan(m(v['bilan']), sens: '${c['sens']}', nature: '${c['nature']}', volume: c['volume'], drainId: '${c['drainId']}')?.code, c['code']);
    });
  }

  test('un bilan clos refuse toute saisie et tout drain', () {
    final b = {...m(v['bilan']), 'clos': true};
    expect(hosRefusSaisieBilan(b, sens: 'entree', nature: 'Boisson', volume: 100)?.code, 'BILAN_CLOS');
    expect(hosRefusAjouterDrain(b, type: 'Redon', site: 'Abdomen')?.code, 'BILAN_CLOS');
    expect(hosRefusAjouterDrain(m(v['bilan']), type: 'Redon', site: '')?.code, 'DRAIN_TYPE_SITE_REQUIS');
  });

  group('retirer un drain (écart relevé par les manuels, 09/12/2026)', () {
    final r = m(v['retraitDrain']);
    final b = m(r['bilan']);
    final maintenant = DateTime.parse('${r['maintenant']}');
    test('un recueil daté après le retrait ne compte pas ; drains actifs', () {
      expect(hosTotalSorties(b), r['sorties']);
      expect([for (final d in hosDrainsActifs(b)) d['id']], r['actifs']);
      expect(hosDrainActif(b), isTrue);
    });
    for (final c in liste(r['refus'])) {
      test('retrait : ${c['nom']}', () {
        final x = hosRefusRetirerDrain(b, drainId: '${c['drainId']}', retireLe: '${c['retireLe']}', maintenant: maintenant);
        expect(x?.code, c['code']);
        if (x != null) expect(x.geste, isNotEmpty);
      });
    }
    test('après le retrait : le drain garde sa fiche, n’accepte plus de recueil ; un bilan clos refuse le retrait', () {
      final apres = {...b, ...hosPatchRetirerDrain(b, drainId: 'DR1', retireLe: '2026-12-08T11:00', agent: 'Agent essai')};
      final a = m(r['apresRetrait']);
      expect(hosTotalSorties(apres), a['sorties']);
      expect([for (final d in hosDrainsActifs(apres)) d['id']], a['actifs']);
      expect(hosDrainActif(apres), isFalse);
      final dr1 = (apres['drains'] as List).cast<Map>().firstWhere((d) => d['id'] == 'DR1');
      expect([dr1['type'], dr1['retirePar']], ['Redon', 'Agent essai']);
      expect(hosRefusSaisieBilan(apres, sens: 'sortie', nature: '', volume: 10, drainId: 'DR1')?.code, a['recueil']);
      expect(hosRefusRetirerDrain({...b, 'clos': true}, drainId: 'DR1', retireLe: '2026-12-08T11:00', maintenant: maintenant)?.code, 'BILAN_CLOS');
    });
  });

  for (final c in liste(v['cloture'])) {
    test('clôture des 24 h : ${c['nom']}', () {
      expect(
          hosRefusCloturerBilan({...m(v['bilan']), 'clos': c['clos']}, DateTime.parse('${c['maintenant']}'),
                  dureeHeures: definitionDeParametre(cleHosBilanDureeHeures)!.defaut as int)
              ?.code,
          c['code']);
    });
  }

  test('transferts du jour', () => expect(hosTransfertsDuJour(liste(v['transferts']), '2026-12-08'), v['transfertsDuJour']));

  for (final c in liste(v['refusTransfert'])) {
    test('demande de transfert : ${c['nom']}', () {
      final r = hosRefusTransfert(
          admission: c['admission'] == null ? null : m(c['admission']),
          serviceOrigine: '${c['origine']}',
          serviceDestination: '${c['destination']}',
          litDestination: '${c['lit']}',
          litsDestination: [for (final x in v['litsAileB'] as List) '$x'],
          litOccupe: c['occupe'] == true,
          motif: '${c['motif']}',
          transferts: liste(v['transferts']));
      expect(r?.code, c['code']);
      if (r != null) expect(r.geste, isNotEmpty);
    });
  }

  for (final c in liste(v['refusPriseEnCharge'])) {
    test('prise en charge : ${c['nom']}', () {
      expect(hosRefusPriseEnChargeTransfert({'etat': c['etat']}, litOccupe: c['occupe'] == true, sejourEnCours: c['enCours'] == true)?.code, c['code']);
    });
  }

  for (final c in liste(v['refusAnnulation'])) {
    test('annulation : ${c['nom']}', () {
      expect(hosRefusAnnulerTransfert({'etat': c['etat']}, '${c['motif']}')?.code, c['code']);
    });
  }
}
