// PAIE V2 ET PERSONNEL DE SOINS (Direction, 06/12/2026, S18) : vecteurs `test/vecteurs/paie_v2.json`.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

typedef M = Map<String, Object?>;

void main() {
  final v = jsonDecode(File('test/vecteurs/paie_v2.json').readAsStringSync()) as M;
  final agent = (v['agent'] as Map).cast<String, Object?>();
  final auj = DateTime(2026, 11, 16, 10);
  M mm(Object? x) => (x as Map).cast<String, Object?>();

  group('recette : avance, heures sup et prêt remontent au calcul', () {
    final r = mm(v['recette']);
    final att = mm(r['attendu']);
    final e = PaiEntrees(avances: [mm(r['avance'])], heuresSup: [mm(r['heuresSup'])], prets: [mm(r['pret'])]);
    final c = paiCalculer(agent, r['annee'] as int, r['mois'] as int, e, auj);
    test('les trois retenues et les heures', () {
      expect(c.avances, att['avances']);
      expect(c.heuresSupMontant, att['heuresSupMontant']);
      expect(c.heuresSupNb, att['heuresSupNb']);
      expect(c.prets, att['prets']);
      expect(c.brut, att['brut']);
      expect(c.net, c.brutApresSanction - c.totalRetenues);
    });
    test('un prêt à valider, refusé ou suspendu ne retient rien', () {
      for (final champs in [
        {'statutPret': 'a_valider'},
        {'statutPret': 'refuse'},
        {'suspendu': true}
      ]) {
        final x = paiCalculer(agent, 2026, 10, PaiEntrees(prets: [{...mm(r['pret']), ...champs}]), auj);
        expect(x.prets, 0, reason: '$champs');
      }
    });
    test('un agent exonéré de l’ORTB ne porte aucune redevance', () {
      final mars = paiCalculer(agent, 2026, 2, const PaiEntrees(), auj);
      expect(mars.ortb, greaterThan(0));
      expect(paiCalculer({...agent, 'exonereOrtb': true}, 2026, 2, const PaiEntrees(), auj).ortb, 0);
    });
  });

  test('avance : jamais au-delà du net acquis (refus nommé)', () {
    for (final cas in (v['avanceNetAcquis'] as List).map(mm)) {
      final r = paiRefusAvanceNetAcquis(cas['montant'] as num, cas['net'] as num?);
      expect(r?.code, cas['code'], reason: '$cas');
      if (r != null) {
        expect(r.motif, isNotEmpty);
        expect(r.geste, isNotEmpty);
      }
    }
  });

  test('échéancier : un mois reporté glisse, le total reste le montant accordé', () {
    for (final cas in (v['echeancierReports'] as List).map(mm)) {
      final e = paiEcheancier(mm(cas['pret']));
      expect([for (final x in e) x.mois], cas['mois']);
      expect(e.fold<num>(0, (a, x) => a + x.montant), mm(cas['pret'])['montant']);
      if (cas['montants'] != null) expect([for (final x in e) x.montant], cas['montants']);
    }
  });

  test('prêt : suspendre puis reprendre reporte les échéances tombées pendant la suspension', () {
    final p = <String, Object?>{'reference': 'PRT-T1', 'montant': 90000, 'nbEcheances': 3, 'premiereEcheance': '2026-11', 'retenues': ['2026-11']};
    final s = paiSuspendrePret(p, '2026-12', 'Congé sans solde');
    expect(s.refus, isNull);
    final suspendu = {...p, ...s.champs!};
    expect(paiPretRetenable(suspendu), isFalse);
    expect(paiSuspendrePret(suspendu, '2026-12', 'x').refus?.code, 'PRET_DEJA_SUSPENDU');
    final r = paiReprendrePret(suspendu, '2027-02');
    final repris = {...suspendu, ...r.champs!};
    expect(paiPretRetenable(repris), isTrue);
    expect([for (final x in paiEcheancier(repris)) x.mois], ['2026-11', '2027-02', '2027-03']);
    expect(paiReporterEcheance(repris, '2026-11').refus?.code, 'ECHEANCE_RETENUE');
    expect(paiSuspendrePret(p, '2026-12', '').refus?.code, 'MOTIF_REQUIS');
  });

  test('prêt : la Direction valide, jamais l’auteur de la saisie', () {
    final p = <String, Object?>{'reference': 'PRT-T1', 'statutPret': 'a_valider', '_creePar': 'AGENT Saisie', 'creeParId': 'U1'};
    expect(paiRefusValidationPret(p, validateur: 'AGENT Saisie', validateurId: 'U1')?.code, 'PRET_SEPARATION');
    expect(paiRefusValidationPret(p, validateur: 'DIRECTION Essai', validateurId: 'U2'), isNull);
    expect(paiRefusValidationPret({...p, 'statutPret': 'valide'}, validateur: 'x', validateurId: 'U2')?.code, 'PRET_DEJA_TRAITE');
  });

  test('N° d’inscription à l’Ordre : lu sur la fiche de soignant, jamais supposé', () {
    final n = mm(v['numeroOrdre']);
    final s = [for (final x in n['soignants'] as List) mm(x)];
    for (final cas in (n['cas'] as List).map(mm)) {
      expect(numeroOrdreDe(s, id: cas['id'], nom: cas['nom'] as String?), cas['attendu'], reason: '$cas');
    }
  });

  test('liste consolidée : le personnel d’abord, les externes en dernier', () {
    final o = mm(v['ordreIntervenants']);
    expect([for (final f in paiOrdonnerIntervenants([for (final x in o['entree'] as List) mm(x)])) f['id']], o['ordre']);
    expect(paiOrigineIntervenant({'origine': 'personnel'}), paiOrigineRh);
    expect(paiOrigineIntervenant({'personnelId': null}), paiOrigineExterne);
  });

  test('intervenant externe : nom, qualité, aucun doublon', () {
    expect(paiRefusIntervenantExterne({'qualite': 'medecin'})?.code, 'INTERVENANT_NOM_REQUIS');
    expect(paiRefusIntervenantExterne({'nomComplet': 'X'})?.code, 'INTERVENANT_QUALITE_REQUISE');
    expect(paiRefusIntervenantExterne({'nomComplet': 'agent essai', 'qualite': 'medecin'}, personnel: [agent])?.code, 'INTERVENANT_DOUBLON');
    final f = paiFicheIntervenantExterne({'nomComplet': ' EXTERNE Y ', 'qualite': 'medecin', 'prescrit': true});
    expect(f['origine'], paiOrigineExterne);
    expect(f['nomComplet'], 'EXTERNE Y');
  });

  test('calcul : état de l’agent, recalcul refusé sur un bulletin verrouillé', () {
    final c = paiCalculer(agent, 2026, 10, const PaiEntrees(), auj);
    expect(paiStatutCalcul(c, const []), 'a_calculer');
    final b = paiBulletinDe(c, 'BUL-T1');
    expect(paiStatutCalcul(c, [{...b, 'statut': 'actif'}]), 'brouillon');
    expect(paiStatutCalcul(c, [{...b, 'statut': 'actif', 'statutBulletin': 'valide'}]), 'verrouille');
    expect(paiRecalculBulletin(c, {...b, 'statutBulletin': 'valide'}).refus?.code, 'BULLETIN_VERROUILLE');
    expect(paiRecalculBulletin(c, b).champs?['reference'], 'BUL-T1');
    final negatif = paiCalculer(agent, 2026, 10, PaiEntrees(prets: [
      {'employeId': 'E1', 'montant': 500000, 'nbEcheances': 1, 'premiereEcheance': '2026-11'}
    ]), auj);
    expect(paiStatutCalcul(negatif, const []), 'anomalie');
    expect(paiMotifAnomalie(negatif), contains('Net négatif'));
  });

  test('tableau de bord : M contre M-1, pourcentage non calculable sur une base nulle', () {
    final c = paiCalculer(agent, 2026, 10, const PaiEntrees(), auj);
    final l = paiComparerMois([c], const []);
    expect(l.first.mois, c.brut);
    expect(l.first.pourcentage, isNull);
    expect(paiPourcentageEcart(l.first), '—');
    expect(paiPourcentageEcart(const PaiEcart('x', 110, 100)), '+ 10,0 %');
  });

  test('heures sup : import des présences au-delà de la vacation planifiée, tranches', () {
    final presences = [
      {'id': 'P1', 'employeId': 'E1', 'date': '2026-11-02', 'etat': 'present', 'heureArrivee': '08:00', 'heureDepart': '20:10'},
      {'id': 'P2', 'employeId': 'E1', 'date': '2026-11-08', 'etat': 'present', 'heureArrivee': '08:00', 'heureDepart': '19:00'},
      {'id': 'P3', 'employeId': 'E1', 'date': '2026-11-03', 'etat': 'present', 'heureArrivee': '08:00', 'heureDepart': '23:00'},
    ];
    final planning = [
      {'id': 'V1', 'employeId': 'E1', 'date': '2026-11-02', 'type': 'permanence', 'statut': 'validee'},
      {'id': 'V2', 'employeId': 'E1', 'date': '2026-11-08', 'type': 'permanence', 'statut': 'validee'},
    ];
    final p = paiPropositionsHeuresSup(presences: presences, planning: planning, annee: 2026, mois: 10);
    expect(p.length, 2, reason: 'P3 : aucun planning ce jour, aucune durée supposée');
    expect(p[0]['heures'], 2.0);
    expect(p[0]['tranche'], 'jour');
    expect(p[1]['tranche'], 'dimanche_ferie', reason: 'le 08/11/2026 est un dimanche');
    expect(p.every((x) => x['valide'] == false), isTrue);
    expect(paiPropositionsHeuresSup(presences: presences, planning: planning, annee: 2026, mois: 10, existantes: [{'presenceId': 'P1'}]).length, 1);
    expect(paiTauxTrancheHs(''), isNull);
    expect(paiTauxTrancheHs('12,5'), 12.5);
  });

  test('bulletin : cumul imposable, fichier de virement générique', () {
    final b = [
      {'statut': 'actif', 'employeId': 'E1', 'annee': 2026, 'mois': 9, 'brut': 200000, 'sanction': 0, 'cnssOuvriere': 7200, 'net': 180000, 'employe': 'AGENT Essai', 'matricule': 'T-001'},
      {'statut': 'actif', 'employeId': 'E1', 'annee': 2026, 'mois': 10, 'brut': 210000, 'sanction': 10000, 'cnssOuvriere': 7200, 'net': 170000, 'employe': 'AGENT Essai', 'matricule': 'T-001'},
    ];
    expect(paiCumulImposable(b, 'E1', 2026, 10), 192800 + 192800);
    expect(paiCumulImposable(b, 'E1', 2026, 9), 192800);
    final f = paiFichierVirement([b[1]], [{...agent, 'banque': 'BANQUE Essai', 'numeroCompte': '000-T'}], periode: 'Novembre 2026', emetteur: 'Clinique');
    expect(f.contenu, contains(paiAvisFormatVirement));
    expect(f.contenu, contains('T-001;AGENT Essai;BANQUE Essai;000-T;170000;Salaire Novembre 2026'));
    expect(f.sansCompte, isEmpty);
    expect(paiFichierVirement([b[1]], [agent], periode: 'x', emetteur: 'y').sansCompte, ['AGENT Essai']);
    expect(paiModePaiement(agent), 'Non renseigné');
  });

  test('cotisations : transmission aux échéances fiscales, échéance payée refusée', () {
    final c = paiCalculer(agent, 2026, 10, const PaiEntrees(), auj);
    final ech = [
      {'id': 'X1', 'statut': 'actif', 'code': 'ITS', 'periode': 'novembre 2026', 'paye': false},
      {'id': 'X2', 'statut': 'actif', 'code': 'VPS', 'periode': 'novembre 2026', 'paye': true},
    ];
    final t = paiTransmissionsEcheances([c], ech, 2026, 10);
    expect(t.firstWhere((x) => x.code == 'ITS').refus, isNull);
    expect(t.firstWhere((x) => x.code == 'ITS').montant, c.its);
    expect(t.firstWhere((x) => x.code == 'VPS').refus?.code, 'ECHEANCE_PAYEE');
    expect(t.firstWhere((x) => x.code == 'CNSS-VERS').refus?.code, 'ECHEANCE_ABSENTE');
  });

  test('validation : ventilation par service, pièce toujours équilibrée', () {
    final c1 = paiCalculer(agent, 2026, 10, const PaiEntrees(), auj);
    final c2 = paiCalculer({...agent, 'id': 'E2', 'service': 'Maternité', 'salaireBase': 150000}, 2026, 10, const PaiEntrees(), auj);
    final lot = [paiBulletinDe(c1, 'B1'), paiBulletinDe(c2, 'B2')];
    final piece = paiPieceDePaie('Novembre 2026', lot, date: '2026-11-30', ecritures: const [], montantTexte: (x) => '$x');
    expect(piece.ok, isTrue);
    final v = paiVentilerPiece(piece.fiches, lot, (s) => s == 'Maternité' ? 'maternite' : 'direction', comptesCharges: paiComptes);
    num somme(String k) => v.fold<num>(0, (a, f) => a + (f[k] as num));
    expect(somme('debit'), somme('credit'));
    expect(cpaRefusEquilibreAuto(v), isNull);
    expect(v.where((f) => f['compte'] == paiComptes['remuneration']).length, 2);
    expect(v.where((f) => f['centreCout'] == 'maternite').isNotEmpty, isTrue);
  });
}
