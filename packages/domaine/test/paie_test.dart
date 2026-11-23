// M11 — paie & primes : le moteur de calcul REJOUÉ sur ce que les écrans réels de la maquette ont affiché (vecteurs engendrés par
// `prototype_html/build/vecteurs-paie.js`, piloté dans Chrome, horloge au 30/10/2026 10 h). Deux scénarios : S0 = le jeu du poste tel quel ; S1 = le jeu
// auquel on ajoute ce qu'il ne contient pas (sanctions NS 131, participations imputées sur salaire, grille de primes DATÉE avec son historique).
// Douze mois, quarante-quatre agents, toutes les fonctions : mars et juin portent l'ORTB, juillet-septembre les gardes du planning.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

typedef M = Map<String, Object?>;

M m(Object? x) => (x as Map).cast<String, Object?>();

/// `texte()` du pilote normalise TOUTE espace (U+202F, U+00A0 comprises) : on compare après la même normalisation.
String sp(String s) => s.replaceAll(' ', ' ').replaceAll(' ', ' ');
String mo(num v) => sp(money(v));
String mf(num v) => sp(money(v, avecDevise: false));

/// Les entiers d'une cellule (« − 25 000 reste 25 000 » → [25000, 25000]).
List<int> entiers(String s) => [for (final x in RegExp(r'\d+(?: \d{3})*').allMatches(s)) int.parse(x.group(0)!.replaceAll(' ', ''))];
int premier(String s) => s == '—' ? 0 : entiers(s).first;

/// Un montant dont le signe compte (le net d'un agent peut être négatif quand les échéances de prêt dépassent sa paie).
int signe(String s) => RegExp(r'^[-−]\s*\d').hasMatch(s.trim()) ? -entiers(s).first : entiers(s).first;

PaiEntrees entreesDe(M e) => PaiEntrees(
    planning: liste(e['planning']),
    evaluations: liste(e['evaluations']),
    avances: liste(e['avances']),
    participations: liste(e['participations']),
    grille: liste(e['grillePrimes']),
    historique: liste(e['historiquePrimes']),
    heuresSup: liste(e['heuresSup']),
    prets: liste(e['pretsEtudes']));

void main() {
  paieValidationTests();
  final v = lireVecteurs('paie');
  final auj = DateTime.parse('${v['aujInstant']}');
  final scenarios = m(v['scenarios']);

  group('les paramètres sont ceux de la maquette (aucun taux inventé)', () {
    final p = m(v['param']);
    test('CNSS, VPS et barème ITS', () {
      expect(m(p['cnss'])['ouvriere'], PaiTauxPaie.semence.cnssOuvriere);
      expect(m(p['cnss'])['patronale'], PaiTauxPaie.semence.cnssPatronale);
      expect(m(p['vps'])['taux'], PaiTauxPaie.semence.vps);
      final bareme = liste(m(p['its'])['bareme']);
      expect(bareme.length, PaiTauxPaie.semence.baremeIts.length);
      for (var i = 0; i < bareme.length; i++) {
        expect(bareme[i]['de'], PaiTauxPaie.semence.baremeIts[i].de, reason: 'tranche $i');
        expect(bareme[i]['a'], PaiTauxPaie.semence.baremeIts[i].a, reason: 'tranche $i');
        expect(bareme[i]['taux'], PaiTauxPaie.semence.baremeIts[i].taux, reason: 'tranche $i');
      }
    });
    test('les deux redevances ORTB : montant, mois, seuils, cumul', () {
      final o = m(p['ortb']);
      expect(o['seuilTele'], paiSeuilTele);
      expect(o['cumulMaximum'], paiCumulMaximum);
      final rs = liste(o['redevances']);
      expect(rs.length, paiRedevances.length);
      for (var i = 0; i < rs.length; i++) {
        final r = paiRedevances[i];
        expect([rs[i]['id'], rs[i]['code'], rs[i]['categorie'], rs[i]['libelle'], rs[i]['montant'], rs[i]['mois'], rs[i]['moisLabel'], rs[i]['seuilMin'], rs[i]['seuilMax'], rs[i]['assiette']],
            [r.id, r.code, r.categorie, r.libelle, r.montant, r.mois, r.moisLabel, r.seuilMin, r.seuilMax, r.assiette]);
      }
      expect(paiRedevances.fold<num>(0, (a, r) => a + r.montant), paiCumulMaximum, reason: 'Radio 1 000 + Télé 3 000 = 4 000 sur l’exercice');
    });
    test('les primes NS 132 et les fonctions', () {
      final primes = liste(v['ns132']);
      expect(primes.length, paiPrimesNs132.length);
      for (var i = 0; i < primes.length; i++) {
        expect([primes[i]['id'], primes[i]['label'], primes[i]['mode']], [paiPrimesNs132[i].id, paiPrimesNs132[i].libelle, paiPrimesNs132[i].mode]);
        expect(m(primes[i]['montants']).map((k, x) => MapEntry(k, x as num)), paiPrimesNs132[i].montants);
      }
      final f = liste(v['fonctions']);
      expect({for (final x in f) '${x['id']}': '${x['label']}'}, paiFonctions);
      // Écart voulu (24/11/2026) : les services ne sont plus la liste de la maquette mais ceux de l'organisation de la clinique (ServicesClinique).
    });
  });

  group('ITS : barème progressif, arrondi au franc', () {
    test('bornes de tranches', () {
      expect(paiCalculIts(0), 0);
      expect(paiCalculIts(60000), 0);
      expect(paiCalculIts(60001), 0); // `+ 1` : la tranche 10 % commence à 60 001, un franc imposable vaut 0,1 → 0
      expect(paiCalculIts(70000), 1000);
      expect(paiCalculIts(150000), 9000);
      expect(paiCalculIts(250000), 9000 + 15000);
      expect(paiCalculIts(500000), 9000 + 15000 + 47500);
      expect(paiCalculIts(600000), 9000 + 15000 + 47500 + 30000, reason: 'au-delà de 500 000 : 30 %');
    });
  });

  group('ORTB : deux redevances qui SE CUMULENT, chacune au seul mois de son prélèvement', () {
    test('Radio pour tous en mars, Télé au-delà de 60 000 en juin, en sus', () {
      for (final brut in [40000, 60000, 60001, 100000, 522000]) {
        var annee = 0.0;
        for (var mois = 0; mois < 12; mois++) {
          final d = paiCalculOrtb(brut, mois);
          annee += d.montant;
          expect(d.radio != null, true, reason: 'la radio vise tous les salariés, $brut F compris');
          expect(d.tele != null, brut >= 60001, reason: 'la télé exige plus de 60 000 F ($brut)');
          expect(d.radio!.montant, mois == 2 ? 1000 : 0);
          if (d.tele != null) expect(d.tele!.montant, mois == 5 ? 3000 : 0);
          expect(d.radio!.montantAnnuel, 1000);
        }
        expect(annee, brut >= 60001 ? 4000 : 1000, reason: '$brut F : 4 000 F au-dessus du seuil (cumul), 1 000 F en dessous');
      }
    });
    test('les lignes d’un bulletin : une par catégorie, un tiret hors du mois de prélèvement', () {
      final mars = paiLignesOrtb(paiCalculOrtb(100000, 2));
      expect([for (final l in mars) (l.libelle, l.base, l.montant)], [
        ('Redevance ORTB / Radio', 'Annuelle, prélevée ce mois', '1 000'),
        ('Redevance ORTB / Télé', 'Annuelle, prélevée en juin', '—'),
      ]);
      final bas = paiLignesOrtb(paiCalculOrtb(50000, 9));
      expect([for (final l in bas) (l.libelle, l.base, l.montant)], [('Redevance ORTB / Radio', 'Annuelle, prélevée en mars', '—')]);
      expect(paiLignesOrtb(null).single.base, 'Non applicable');
    });
  });

  group('ORTB DATÉ (Direction, 06/11/2026) : les paramètres en vigueur à la date du bulletin, rejoués sur fiscal-date.json', () {
    final fd = lireVecteurs('fiscal-date');
    final vc = m(fd['calculOrtbDate']);
    final avant = PaiParametresOrtb.depuisFiche(m(vc['parametresAvant']));
    final apres = PaiParametresOrtb.depuisFiche(m(vc['parametresApres']));

    test('une fiche ORTB-PARAMETRES se relit : seuil, redevances, cumul, date d’effet ; la semence est celle des constantes', () {
      expect([avant.seuilTele, avant.cumulMaximum, avant.dateEffet, avant.tele!.seuilMin], [60000, 4000, null, 60001]);
      expect([apres.seuilTele, apres.cumulMaximum, apres.dateEffet, apres.tele!.seuilMin, apres.tele!.assiette], [80000, 4000, '2026-08-01', 80001, 'Salaire brut supérieur à 80 000 FCFA']);
      expect(PaiParametresOrtb.depuisFiche(null), PaiParametresOrtb.semence);
      expect(PaiParametresOrtb.semence.fiche['redevances'], [for (final r in paiRedevances) r.fiche]);
      expect(PaiRedevance.depuisFiche(const {'id': 'tele'}).montant, 3000, reason: 'un champ absent retombe sur la redevance de même identifiant de la semence');
    });

    test('les onze bulletins du vecteur : avant le 01/08 la version d’origine, à partir du 01/08 le seuil à 80 000 ; sans date, aujourd’hui (16/08)', () {
      for (final c in liste(vc['cas'])) {
        final date = c['date'] == null ? '${fd['aujourdhui']}' : '${c['date']}';
        final p = date.compareTo('${apres.dateEffet}') >= 0 ? apres : avant;
        final r = paiCalculOrtb(c['brut'] as num, c['mois'] as int, parametres: p);
        final ctx = '${c['brut']} / mois ${c['mois']} / $date';
        expect([r.montant, r.montantAnnuel, r.du], [c['montant'], c['montantAnnuel'], c['du']], reason: ctx);
        expect([for (final l in r.lignes) [l.id, l.montant, l.montantAnnuel, l.du]], [for (final l in liste(c['lignes'])) [l['id'], l['montant'], l['montantAnnuel'], l['du']]], reason: ctx);
      }
      // MUTATION « date ignorée » : à 70 000 F, le bulletin de juin 2026 doit la télé (3 000), celui de septembre 2026 ne la doit plus
      expect(paiCalculOrtb(70000, 5, parametres: avant).montant, 3000);
      expect(paiCalculOrtb(70000, 5, parametres: apres).montant, 0);
      expect(paiCalculOrtb(70000, 2, parametres: apres).montant, 1000, reason: 'la radio reste due à tous');
    });

    test('un bulletin déjà calculé garde ses lignes ORTB : relues telles qu’écrites, pas reconstruites depuis les paramètres du jour', () {
      final juin = paiCalculOrtb(70000, 5, parametres: avant);
      final relu = paiOrtbDeFiche(paiOrtbVersFiche(juin))!;
      expect(relu.montant, 3000);
      expect(relu.tele!.montantAnnuel, 3000);
      expect(relu.tele!.def.assiette, 'Salaire brut supérieur à 60 000 FCFA', reason: 'l’assiette de SA version, pas celle du jour');
      final autre = PaiParametresOrtb(seuilTele: 60000, cumulMaximum: 4500, redevances: [
        paiRedevances.first,
        PaiRedevance.depuisFiche({...paiRedevances.last.fiche, 'montant': 3500, 'libelle': 'Redevance ORTB / Télé (2027)'})
      ]);
      final relu2 = paiOrtbDeFiche(paiOrtbVersFiche(paiCalculOrtb(70000, 5, parametres: autre)))!;
      expect([relu2.tele!.montant, relu2.tele!.montantAnnuel, relu2.tele!.libelle], [3500, 3500, 'Redevance ORTB / Télé (2027)']);
    });

    test('`paiCalculer` lit les paramètres au PREMIER JOUR de la période de paie : juin 2026 doit la télé, septembre 2026 n’y est plus assujetti à 70 000 F', () {
      // Fonction sans prime fixe ni ancienneté : le brut du bulletin est exactement 70 000 F (un infirmier porterait la prime de bloc fixe).
      final employe = <String, Object?>{'id': 'E1', 'matricule': '1', 'nomComplet': 'TEST Agent', 'fonction': 'accueil', 'salaireBase': 70000, 'statut': 'actif', 'dateEmbauche': '2026-01-15'};
      final e = PaiEntrees(obligationsFiscales: [m(vc['parametresApres'])], historiqueObligations: [m(vc['parametresAvant'])]);
      final juin = paiCalculer(employe, 2026, 5, e, auj);
      final septembre = paiCalculer(employe, 2026, 8, e, auj);
      expect(juin.ortbTele, 3000);
      expect(juin.detailOrtb.tele, isNotNull);
      expect(septembre.detailOrtb.tele, isNull, reason: 'au 01/09/2026 le seuil est à 80 000 : la télé n’est plus applicable');
      expect(paiCalculer(employe, 2026, 8, const PaiEntrees(), auj).detailOrtb.tele, isNotNull, reason: 'sans magasin : la semence');
    });
  });

  for (final nom in ['S0', 'S1']) {
    final s = m(scenarios[nom]);
    final e = m(s['entrees']);
    final entrees = entreesDe(e);
    final personnel = liste(e['personnel']);
    final mois = m(s['mois']);

    group('scénario $nom — le calcul de la paie, mois par mois', () {
      for (var mo = 0; mo < 12; mo++) {
        test('${paiMois[mo]} : calcul, cotisations et ORTB = écrans réels', () {
          final calc = paiCalculerTous(personnel, 2026, mo, entrees, auj);
          final parMat = {for (final c in calc) c.matricule: c};
          final lu = m(mois['$mo']);

          // m11-calcul : le tableau complet et ses KPI
          final lignes = [for (final l in m(m(lu['calcul'])['table'])['lignes'] as List) [for (final c in (l as List)) '$c']];
          expect(lignes.length, calc.length, reason: 'une ligne par agent actif');
          for (final cel in lignes) {
            final c = parMat[cel[0]]!;
            final ctx = '${paiMois[mo]} · ${c.matricule} ${c.nomComplet}';
            expect(cel[1], '${c.nomComplet} ${paiFonctionLibelle(c.employe['fonction'])}', reason: ctx);
            expect(premier(cel[2]), c.salaireBase, reason: '$ctx : base');
            expect(premier(cel[3]), c.gardes, reason: '$ctx : gardes');
            expect(premier(cel[4]), c.permanences, reason: '$ctx : permanences');
            expect(premier(cel[5]), c.totalPrimes, reason: '$ctx : primes');
            expect(premier(cel[6]), c.brut, reason: '$ctx : brut');
            expect(premier(cel[7]), c.sanction, reason: '$ctx : sanction');
            expect(premier(cel[8]), c.cnssOuvriere, reason: '$ctx : CNSS ouvrière');
            expect(premier(cel[9]), c.its, reason: '$ctx : ITS');
            expect(premier(cel[10]), c.avances, reason: '$ctx : avances');
            if (c.avances != 0) {
              expect(entiers(cel[10])[1], paiResteAvances(c.avancesDetail), reason: '$ctx : reste dû');
              expect(cel[10].contains('avances ·'), c.avancesDetail.length > 1, reason: '$ctx : « N avances · reste »');
            }
            expect(premier(cel[11]), c.participations, reason: '$ctx : participations');
            expect(signe(cel[12]), c.net, reason: '$ctx : net à payer');
          }
          final kc = {for (final k in liste(m(lu['calcul'])['kpis'])) '${k['label']}': sp('${k['valeur']}')};
          expect(kc['Agents concernés'], '${calc.length}');
          expect(kc['Masse salariale brute'], mo2(paiSomme(calc, (c) => c.brut)));
          expect(kc['Total des retenues'], mo2(paiSomme(calc, (c) => c.totalRetenues)));
          expect(kc['Net à payer'], mo2(paiSomme(calc, (c) => c.net)));

          // m11-cotisations
          final cot = m(lu['cotisations']);
          for (final l in m(cot['table'])['lignes'] as List) {
            final cel = [for (final c in (l as List)) '$c'];
            final c = parMat[cel[0]]!;
            expect(cel[2], '${c.employe['cnss']}');
            expect(premier(cel[3]), c.brut);
            expect(premier(cel[4]), c.cnssOuvriere);
            expect(premier(cel[5]), c.cnssPatronale);
            expect(premier(cel[6]), c.vps);
            expect(premier(cel[7]), c.its);
            expect(premier(cel[8]), c.ortbRadio);
            expect(premier(cel[9]), c.ortbTele);
            expect(premier(cel[10]), c.ortb);
            expect(cel[8] == '—', c.ortbRadio == 0);
          }
          final kt = {for (final k in liste(cot['kpis'])) '${k['label']}': sp('${k['valeur']}')};
          expect(kt['CNSS part ouvrière'], mo2(paiSomme(calc, (c) => c.cnssOuvriere)));
          expect(kt['CNSS part patronale'], mo2(paiSomme(calc, (c) => c.cnssPatronale)));
          expect(kt['CNSS totale à verser'], mo2(paiSomme(calc, (c) => c.cnssOuvriere) + paiSomme(calc, (c) => c.cnssPatronale)));
          expect(kt['ITS retenu'], mo2(paiSomme(calc, (c) => c.its)));
          expect(kt['VPS'], mo2(paiSomme(calc, (c) => c.vps)));
          expect(kt['ORTB Radio'], mo2(paiSomme(calc, (c) => c.ortbRadio)));
          expect(kt['ORTB Télé'], mo2(paiSomme(calc, (c) => c.ortbTele)));
          expect(kt['Coût employeur'], mo2(paiSomme(calc, (c) => c.coutEmployeur)));

          // m11-ortb : par agent
          final ortb = m(lu['ortb']);
          final par = {for (final r in paiLignesOrtbAgents(personnel, 2026, mo, entrees, auj)) r.matricule: r};
          for (final l in m(ortb['table'])['lignes'] as List) {
            final cel = [for (final c in (l as List)) '$c'];
            final r = par[cel[0]]!;
            expect(cel[1], '${r.agent} ${r.poste}');
            expect(premier(cel[2]), r.brut);
            expect(cel[3], r.radio == 0 ? '—' : mf(r.radio));
            expect(cel[4], r.tele == 0 ? 'non redevable' : mf(r.tele));
            expect(cel[5], r.categorie == 'aucune' ? 'Non redevable' : r.categorieLabel);
            expect(premier(cel[6]), r.totalAnnuel);
            final attendu = r.duCeMois != 0
                ? '${mf(r.duCeMois)} ${r.libelleDuCeMois}'
                : r.aPrelever != 0
                    ? 'à prélever · ${sp(r.resume)}'
                    : r.prelevee != 0
                        ? 'Déjà prélevée'
                        : '—';
            expect(cel[7], attendu, reason: '${r.agent} en ${paiMois[mo]}');
          }
          final ko = {for (final k in liste(ortb['kpis'])) '${k['label']}': k};
          final rows = par.values.toList();
          expect(sp('${ko['Dû sur ${paiMois[mo]}']!['valeur']}'), mo2(rows.fold<num>(0, (a, r) => a + r.duCeMois)));
          expect(sp('${ko['ORTB Radio — tous les salariés']!['valeur']}'), '${rows.length}');
          expect(sp('${ko['ORTB Télé — au-delà de 60 000']!['valeur']}'), '${rows.where((r) => r.tele > 0).length}');
        });
      }
    });
  }

  group('la grille des primes est lue À LA DATE du bulletin (S1)', () {
    final s = m(scenarios['S1']);
    final e = entreesDe(m(s['entrees']));
    test('avant la date d’effet de la version courante, l’historique répond ; sinon le barème d’origine', () {
      // garde d’un infirmier : version courante dès le 15/10 (1 600), historique 13/07→14/10 (1 500), plus ancienne 01/01→12/07 (750)
      expect(paiMontantPrime('garde', 'infirmier', '2026-10-28', e.grille, e.historique), 1600);
      expect(paiMontantPrime('garde', 'infirmier', '2026-10-15', e.grille, e.historique), 1600);
      expect(paiMontantPrime('garde', 'infirmier', '2026-10-14', e.grille, e.historique), 1500);
      expect(paiMontantPrime('garde', 'infirmier', '2026-07-28', e.grille, e.historique), 1500);
      expect(paiMontantPrime('garde', 'infirmier', '2026-03-28', e.grille, e.historique), 750);
      expect(paiMontantPrime('garde', 'infirmier', '2025-12-28', e.grille, e.historique), 1500, reason: 'aucune version en vigueur : repli sur le barème d’origine');
      expect(paiMontantPrime('garde', 'medecin', '2026-10-28', e.grille, e.historique), 0, reason: 'une fonction absente de la grille ne perçoit rien (la hausse ne vise que les fonctions déjà servies)');
      expect(paiMontantPrime('inconnue', 'infirmier', '2026-10-28', e.grille, e.historique), 0);
    });
    test('sans grille au magasin, le barème d’origine de la note répond', () {
      expect(paiMontantPrime('caisse', 'caissiere', '2026-08-28', const [], const []), 10000);
      expect(paiMontantPrime('caisse', 'infirmier', '2026-08-28', const [], const []), 0);
    });
  });

  group('refus et exclusions du moteur (S1)', () {
    final s = m(scenarios['S1']);
    final e = m(s['entrees']);
    final entrees = entreesDe(e);
    final personnel = liste(e['personnel']);
    PaiCalcul calc(String mat, int mo) => paiCalculer(personnel.firstWhere((p) => p['matricule'] == mat), 2026, mo, entrees, auj);
    final agents = (s['agents'] as List).cast<String>();
    test('une sanction NS 131 diminue le BRUT et n’entre pas dans les retenues ; une évaluation archivée ne compte pas', () {
      final c = calc(agents[0], 9);
      expect(c.pctSanction, 10);
      expect(c.sanction, arrondiJs(c.brut * 10 / 100));
      expect(c.brutApresSanction, c.brut - c.sanction);
      expect(c.totalRetenues, c.cnssOuvriere + c.its + c.ortb + c.avances + c.participations + c.prets, reason: 'la sanction n’est pas une retenue');
      expect(calc(agents[3], 9).sanction, 0, reason: 'l’évaluation archivée (50 %) est ignorée');
      expect(calc(agents[2], 9).sanction, 0);
    });
    test('une participation n’est retenue qu’au SEUL mois de retenue, jamais au comptant, jamais archivée', () {
      expect(calc(agents[0], 9).participations, 3500);
      expect(calc(agents[0], 8).participations, 0);
      expect(calc(agents[1], 2).participations, 1000);
      expect(calc(agents[1], 9).participations, 0);
      expect(calc(agents[2], 9).participations, 0, reason: 'règlement au comptant : jamais sur le salaire');
      expect(calc(agents[5], 9).participations, 0, reason: 'participation archivée');
    });
    test('une avance soldée ou archivée ne se retient pas ; deux avances en cours se cumulent', () {
      final c = calc(agents[5], 9);
      expect(c.avances, 25000 + 10000 * 0, reason: 'en cours (25 000) seule : la soldée (20 000) et l’archivée (10 000) sont écartées');
      expect(c.avancesDetail.length, 1);
    });
  });

  group('B6 : le calcul lit les heures supplémentaires VALIDÉES et les échéances de PRÊT du mois (S1)', () {
    final s = m(scenarios['S1']);
    final e = m(s['entrees']);
    final entrees = entreesDe(e);
    final personnel = liste(e['personnel']);
    final agents = (s['agents'] as List).cast<String>();
    PaiCalcul calc(String mat, int mo) => paiCalculer(personnel.firstWhere((p) => p['matricule'] == mat), 2026, mo, entrees, auj);

    test('seules les heures validées de la période entrent au brut (E691) : ni en attente, ni archivées, ni d’un autre mois', () {
      final c = calc(agents[0], 9);
      expect(c.heuresSupMontant, 12 * 2400 + 3 * 800, reason: 'deux déclarations validées d’octobre');
      expect(c.heuresSupNb, 15);
      expect(c.heuresSupDetail.length, 2);
      expect(c.brut, c.salaireBase + c.primeAnciennete + c.totalPrimes + c.heuresSupMontant);
      expect(calc(agents[0], 2).heuresSupMontant, 5 * 1000, reason: 'la déclaration de mars suit SON mois');
      expect(calc(agents[1], 9).heuresSupMontant, 0, reason: 'en attente de validation : rien à payer');
      expect(calc(agents[2], 9).heuresSupMontant, 0, reason: 'déclaration archivée');
      expect(calc(agents[4], 9).heuresSupMontant, 0);
    });

    test('une échéance de prêt n’est retenue qu’au SEUL mois de son échéance ; reliquat sur la dernière ; archivé et autre agent écartés (E689)', () {
      // PRT-S1-A : 100 001 en 3 échéances dès 2026-09 (33 333, 33 333, 33 335) ; PRT-S1-B : 60 000 en 2 dès 2026-10 (30 000, 30 000)
      expect(calc(agents[0], 8).prets, 33333);
      expect(calc(agents[0], 9).prets, 33333 + 30000, reason: 'deux prêts, une échéance chacun en octobre');
      expect((calc(agents[0], 9).pretsDetail.map((d) => '${d['reference']} ${d['rang']}/${d['nbEcheances']}')).toList(), ['PRT-S1-A 2/3', 'PRT-S1-B 1/2']);
      expect(calc(agents[0], 10).prets, 33335 + 30000);
      expect(calc(agents[0], 11).prets, 0, reason: 'plus rien après la dernière échéance');
      expect(calc(agents[0], 7).prets, 0, reason: 'avant la première échéance');
      expect(calc(agents[2], 9).prets, 0, reason: 'prêt archivé');
      final c = calc(agents[0], 9);
      expect(c.totalRetenues, c.cnssOuvriere + c.its + c.ortb + c.avances + c.participations + c.prets);
      expect(c.net, c.brutApresSanction - c.totalRetenues);
    });

    test('le champ `retenues` de la fiche n’entre pas dans le calcul : la retenue est une fonction du MOIS', () {
      // PRT-S1-C : 90 000 en 3 échéances dès 2026-03, mars déjà inscrit « retenu » : le calcul de mars la porte quand même
      expect(calc(agents[1], 2).prets, 30000);
      expect(calc(agents[1], 3).prets, 30000);
    });
  });

  group('A2 et B6 : séparation des tâches, écriture de paie, diffusion (écrans réels de la maquette)', () {
    final g = m(m(v['gestes'])['paie']);
    final sep = m(g['separation']);
    final bulletins = liste(sep['bulletinsGeneres']);
    String texteToast(Object? t) => sp('$t');
    String refusDe(Object? ecart) => texteToast((m(ecart)['toasts'] as List).single);

    test('le validateur ne peut pas être celui qui a généré (refus nommé, rien d’écrit) ; une autre personne valide', () {
      final refus = paiControleSeparation(bulletins, '${sep['generateur']}');
      expect('Validation refusée. ${sp(refus!)}', refusDe(sep['memePersonne']));
      expect(paiControleSeparation(bulletins, '  bicHIASI   Cezoune Sichovian '), isNotNull, reason: 'casse et espaces ne contournent pas le contrôle');
      expect(paiControleSeparation(bulletins, 'TACHEDI Arialu'), isNull);
      expect(paiControleSeparation(bulletins, ''), contains('n’est pas identifié'), reason: 'aucune action anonyme');
      expect(paiControleSeparation([{'periode': 'Mai 2026'}], 'quelqu’un'), isNull, reason: 'une pièce sans auteur n’est pas contestée');
      expect(m(m(sep['memePersonne'])['ecart']), {'inserts': {}, 'modifs': {}});
    });

    test('l’écriture de paie : lignes plates de même numéro, débit = crédit, brouillon, centre porté', () {
      final autre = m(sep['autrePersonne']);
      final attendues = liste(m(m(autre['ecart'])['inserts'])['ecritures']);
      final piece = paiPieceDePaie('Septembre 2026', bulletins,
          date: '2026-10-30', ecritures: [for (final n in [128, 126, 3]) {'numero': 'SAL-2026-${n.toString().padLeft(5, '0')}'}], montantTexte: mo);
      expect(piece.ok, true, reason: piece.refus ?? '');
      expect(piece.numero, attendues.first['numero'], reason: 'le plus grand numéro SAL de l’année plus un');
      expect(piece.numero, 'SAL-2026-00129');
      expect(piece.debit, piece.credit, reason: 'RG-10');
      expect(piece.fiches.length, attendues.length);
      String cle(M f) => '${f['compte']}|${f['libelle']}|${(f['debit'] as num).round()}|${(f['credit'] as num).round()}';
      expect({for (final f in piece.fiches) cle(f)}, {for (final a in attendues) cle(a)});
      for (final a in attendues) {
        expect([a['journal'], a['journalLibelle'], a['centreCout'], a['origine'], a['statut'], a['pieceId'], a['pieceNumero'], a['date']],
            ['SAL', 'Journal des salaires', 'direction', 'Automatique — Paie', 'brouillon', 'PAIE-Septembre 2026', 'Septembre 2026', '2026-10-30']);
      }
      final fa = {for (final f in piece.fiches) cle(f): f};
      for (final a in attendues) {
        expect(fa[cle(a)]!['compteLibelle'], a['compteLibelle'], reason: 'libellé du compte ${a['compte']}');
        expect(fa[cle(a)]!['journalLibelle'], a['journalLibelle']);
      }
      // la somme des lignes retrouve le net, les retenues et les charges du lot
      num tot(String k) => bulletins.fold<num>(0, (a, b) => a + (b[k] as num? ?? 0));
      final debits = piece.fiches.fold<num>(0, (a, f) => a + (f['debit'] as num));
      expect(debits, tot('brut') - tot('sanction') + tot('cnssPatronale') + tot('vps'));
      expect(m(m(autre['ecart'])['modifs']).keys, contains('bulletins'));
      for (final mod in liste(m(m(autre['ecart'])['modifs'])['bulletins'])) {
        expect(m(mod['patch']).keys.toSet(), {'statutBulletin', 'validePar', 'dateValidation', 'ecritureNumero'});
        expect(m(mod['patch'])['validePar'], 'TACHEDI Arialu', reason: 'E687 : l’agent connecté, plus un nom écrit en dur');
      }
    });

    test('un second lot de la même période est refusé (la pièce existe), un lot déséquilibré aussi (écart dit)', () {
      final existantes = liste(m(m(m(sep['autrePersonne'])['ecart'])['inserts'])['ecritures']);
      final second = paiPieceDePaie('Septembre 2026', bulletins, date: '2026-10-30', ecritures: existantes, montantTexte: mo);
      expect(second.ok, false);
      expect('Validation refusée. ${sp(second.refus!)}', refusDe(sep['secondLot']));
      final d = m(sep['desequilibre']);
      final piece = paiPieceDePaie('${d['periode']}', liste(d['bulletins']), date: '2026-10-30', ecritures: const [], montantTexte: mo);
      expect(piece.ok, false);
      expect(piece.fiches, isEmpty);
      expect(piece.credit - piece.debit, 777);
      expect('Validation refusée. ${sp(piece.refus!)}', refusDe(d));
      expect(m(m(d['ecart'])['inserts']), isEmpty);
      // une pièce archivée n'empêche pas de revalider
      final archivee = [for (final e in existantes) {...e, 'statut': 'archive'}];
      expect(paiPieceDePaie('Septembre 2026', bulletins, date: '2026-10-30', ecritures: archivee, montantTexte: mo).ok, true);
    });

    test('le statut « Diffusé » : un lot validé offre « Diffuser », un lot diffusé n’offre plus rien', () {
      final val = ligneUnique(m(sep['apresValidation'])['table']);
      expect(val[5], 'Validé');
      expect(val[6], 'Diffuser');
      final dif = ligneUnique(m(sep['apresDiffusion'])['table']);
      expect(dif[5], 'Diffusé');
      expect(dif[6], '');
      final lot = [for (final b in bulletins) {...b, 'statutBulletin': 'valide'}];
      expect(paiLots(lot).single.aDiffuser, bulletins.length);
      expect(paiLots(lot).single.aValider, 0);
      final diffuses = [for (final b in bulletins) {...b, 'statutBulletin': 'diffuse'}];
      expect(paiLots(diffuses).single.aDiffuser, 0);
      expect(paiLots(diffuses).single.valides, bulletins.length, reason: '« validés » compte aussi les diffusés (KPI de la maquette)');
      for (final mod in liste(m(m(m(sep['diffusion'])['ecart'])['modifs'])['bulletins'])) {
        expect(m(mod['patch']).keys.toSet(), {'statutBulletin', 'diffusePar', 'dateDiffusion'});
        expect(m(mod['patch'])['statutBulletin'], 'diffuse');
      }
    });
  });

  group('les gestes d’écriture rejoués contre la fiche écrite par la maquette', () {
    final g = m(v['gestes']);
    final s0 = m(scenarios['S0']);
    final e0 = m(s0['entrees']);
    final entrees = entreesDe(e0);
    final personnel = liste(e0['personnel']);
    M agent(String mat) => personnel.firstWhere((p) => p['matricule'] == mat);

    test('« Générer les bulletins » : un bulletin par agent, la série suit le registre, le détail ORTB et les participations voyagent avec la pièce', () {
      final paie = m(g['paie']);
      final existants = <M>[];
      for (final cle in ['generation9', 'generation4']) {
        final mo = cle == 'generation9' ? 9 : 4;
        final attendus = liste(m(m(m(paie[cle])['ecart'])['inserts'])['bulletins']);
        expect(attendus.length, personnel.length);
        final produits = <M>[];
        for (final p in personnel) {
          final c = paiCalculer(p, 2026, mo, entrees, auj);
          final b = paiBulletinDe(c, paiReferenceSuivante('BP-', 5, existants), genereePar: 'BICHIASI Cezoune Sichovian', dateGeneration: '2026-10-30');
          existants.add(b);
          produits.add(b);
        }
        final parEmploye = {for (final b in produits) b['employeId']: b};
        for (final a in attendus) {
          memes(parEmploye[a['employeId']], a, 'bulletin ${a['reference']}', ignorer: {'id', 'statut', 'tauxPaie'});
        }
        expect({for (final a in attendus) a['reference']}, {for (final b in produits) b['reference']});
      }
      expect(existants.first['reference'], 'BP-00001');
      expect(existants.last['reference'], 'BP-00088');
      expect(m(paie['generationAnnulee'])['ecart'], {'inserts': {}, 'modifs': {}}, reason: 'une génération annulée ne crée rien');
    });

    test('les lots de la validation : une période = un lot, l’ordre est celui de la première apparition dans le registre', () {
      final paie = m(g['paie']);
      final collection = [
        ...liste(m(m(m(paie['generation4'])['ecart'])['inserts'])['bulletins']),
        ...liste(m(m(m(paie['generation9'])['ecart'])['inserts'])['bulletins']),
      ];
      final lots = paiLots(collection);
      final tbl = [for (final l in m(m(paie['validation'])['table'])['lignes'] as List) [for (final c in (l as List)) '$c']];
      expect(tbl.length, lots.length);
      for (var i = 0; i < lots.length; i++) {
        expect(tbl[i][0], lots[i].periode);
        expect(premier(tbl[i][1]), lots[i].nb);
        expect(premier(tbl[i][2]), lots[i].brut);
        expect(premier(tbl[i][3]), lots[i].cnss);
        expect(premier(tbl[i][4]), lots[i].net);
        expect(tbl[i][5], '${lots[i].aValider} à valider');
      }
      final kpis = {for (final k in liste(m(paie['validation'])['kpis'])) '${k['label']}': sp('${k['valeur']}')};
      expect(kpis['Périodes traitées'], '${lots.length}');
      expect(kpis['Bulletins à valider'], '${lots.fold<int>(0, (a, l) => a + l.aValider)}');
      expect(kpis['Net à payer cumulé'], mo(lots.fold<num>(0, (a, l) => a + l.net)));
    });

    test('heures supplémentaires : taux horaire majoré, montant = heures × taux, majoration 0 → 25 %, la modification garde son numéro', () {
      final hs = m(g['heuresSup']);
      final c1 = m(hs['creation']);
      final a = agent('${m(c1['agent'])['matricule']}');
      final att = liste(m(m(c1['ecart'])['inserts'])['heuresSup']).single;
      final r = paiHeuresSupTransform({'employeId': a['id'], 'periode': 'Octobre 2026', 'heures': 10, 'majoration': 50, 'motif': 'Urgence', 'valide': true}, a, reference: () => 'HS-0021');
      memes(r, att, 'heures sup', ignorer: {'id', 'statut'});
      expect(paiTauxHoraire(95000, 50), 822);
      final z = liste(m(m(m(hs['creationMajorationZero'])['ecart'])['inserts'])['heuresSup']).single;
      memes(paiHeuresSupTransform({'employeId': agent('4')['id'], 'periode': 'Mars 2026', 'heures': 4, 'majoration': 0, 'motif': 'Remplacement', 'valide': false}, agent('4'), reference: () => 'HS-0022'), z, 'majoration 0', ignorer: {'id', 'statut'});
      expect(z['majoration'], 0);
      expect(z['tauxHoraire'], paiTauxHoraire(110000, 25), reason: '0 vaut 25 : `Number(v.majoration) || 25`');
      final edit = liste(m(m(m(hs['modification'])['ecart'])['modifs'])['heuresSup']).single;
      expect(edit['patch'], {'heures': 7, 'montant': 22715}, reason: 'ni numéro ni taux ne bougent');
      expect(paiReferenceSuivante('HS-', 4, [{'reference': 'HS-0020'}, {'reference': 'HS-0001', 'statut': 'archive'}, {'reference': 'XX-0099'}]), 'HS-0021');
    });

    test('avances : trois mois de salaire au plus (pile au plafond accepté), mensualité arrondie, remboursé à 0, la modification garde remboursé et numéro', () {
      final av = m(g['avances']);
      final refus = m(av['refusPlafond']);
      final a = agent('11');
      expect(sp(paiAvanceRefus(285001, a)!), (refus['toasts'] as List).single);
      expect(paiAvanceRefus(285000, a), isNull, reason: 'pile au plafond');
      expect(paiAvanceRefus(1000000, null), isNull, reason: 'agent inconnu : aucun plafond à comparer');
      expect(m(refus['ecart']), {'inserts': {}, 'modifs': {}});
      final pl = liste(m(m(m(av['creationPlafond'])['ecart'])['inserts'])['avances']).single;
      memes(paiAvanceTransform({'employeId': a['id'], 'date': '2026-10-30', 'montant': 285000, 'nbMensualites': 7, 'motif': 'Frais de santé', 'statutAvance': 'en_cours'}, a, reference: () => 'AVS-0013'), pl, 'plafond', ignorer: {'id', 'statut'});
      expect(pl['mensualite'], 40714);
      final cr = liste(m(m(m(av['creation'])['ecart'])['inserts'])['avances']).single;
      memes(paiAvanceTransform({'employeId': agent('21')['id'], 'date': '2026-10-30', 'montant': 50000, 'nbMensualites': 3, 'motif': 'Besoin personnel', 'statutAvance': 'en_cours'}, agent('21'), reference: () => 'AVS-0014'), cr, 'création', ignorer: {'id', 'statut'});
      expect(cr['rembourse'], 0);
      expect(cr['mensualite'], 16667);
      final modif = liste(m(m(m(av['modification'])['ecart'])['modifs'])['avances']).single;
      expect(modif['patch'], {'nbMensualites': 4, 'mensualite': 12500}, reason: 'ni « remboursé » remis à zéro, ni numéro nouveau');
      // la transformation d'une fiche existante ne perd rien
      final t = paiAvanceTransform({'employeId': a['id'], 'montant': 50000, 'nbMensualites': 4, 'rembourse': 30000, 'reference': 'AVS-0011'}, a, reference: () => 'AVS-9999');
      expect([t['rembourse'], t['reference'], t['statutAvance'], t['mensualite']], [30000, 'AVS-0011', 'en_cours', 12500]);
    });

    test('prêts : échéancier calculé, reliquat sur la dernière échéance, passage d’année, solde, ligne conditionnelle', () {
      final pr = m(g['prets']);
      final cree = liste(m(m(m(pr['creation'])['ecart'])['inserts'])['pretsEtudes']).single;
      final a = agent('${m(m(pr['creation'])['agent'])['matricule']}');
      memes(paiPretTransform({'employeId': a['id'], 'nature': 'pret_etudes', 'objet': 'Formation continue', 'montant': 100001, 'dateAccord': '2026-10-30', 'premiereEcheance': '2026-12', 'nbEcheances': 3, 'autorisePar': 'TACHEDI Arialu'}, a, reference: 'PRT-0013'), cree, 'prêt', ignorer: {'id', 'statut'});
      final e = paiEcheancier(cree);
      expect([for (final x in e) (x.mois, x.montant)], [('2026-12', 33333), ('2027-01', 33333), ('2027-02', 33335)]);
      expect(e.fold<num>(0, (a, x) => a + x.montant), 100001, reason: 'le total des échéances vaut le montant accordé au franc près');
      expect(paiSoldePret(cree), 100001);
      final tab = m(pr['tiroirCree'])['tables'] as List;
      final lignesTiroir = liste([for (final l in m(tab.first)['lignes'] as List) {'c': l}]);
      expect([for (final l in lignesTiroir) premier('${(l['c'] as List)[2]}')], [for (final x in e) x.montant]);
      final annee = liste(m(m(m(pr['creationAnnee'])['ecart'])['inserts'])['pretsEtudes']).single;
      expect([for (final x in paiEcheancier(annee)) x.mois], ['2026-11', '2026-12', '2027-01', '2027-02', '2027-03']);
      expect(paiEcheancier({...annee, 'retenues': ['2026-11', '2026-12']}).where((x) => x.retenue).length, 2);
      expect(paiSoldePret({...annee, 'retenues': ['2026-11', '2026-12']}), 150000);
      // les tiroirs lus sur le jeu : « retenue effectuée » = le mois figure dans `retenues`
      for (final t in liste(pr['tiroirs'])) {
        final ligne = (t['ligne'] as List).cast<String>();
        final ref = ligne[0];
        expect(ref.startsWith('PRT-'), true);
      }
      expect(paiNaturePret('avance'), 'Avance sur salaire');
      expect(paiNaturePret('x'), 'x');
    });
  });

  // Retour de la Direction du 01/11/2026 : le vidage des jeux de test retire les salaires de démonstration et garde l'effectif. Une paie ne se calcule
  // pas sur un salaire inconnu, et « non calculable » n'est pas zéro.
  group('agent sans salaire de base (jeu vidé de ses valeurs de démonstration)', () {
    final e = m(m(scenarios['S0'])['entrees']);
    final entrees = entreesDe(e);
    final personnel = liste(e['personnel']);
    final sans = [for (final p in personnel) {...p, 'salaireBase': null, 'cnss': null, 'categorie': null}];

    test('personne n\'est calculable : ni calcul, ni redevance ORTB', () {
      expect(paiCalculerTous(sans, 2026, 7, entrees, auj), isEmpty);
      expect(paiLignesOrtbAgents(sans, 2026, 7, entrees, auj), isEmpty);
    });
    test('« Non calculable » et non « 0 FCFA » ; le bandeau nomme la cause', () {
      expect(paiMontant(const <PaiCalcul>[], (x) => x.brut), 'Non calculable');
      expect(paiAvisSansSalaire(sans), contains('Aucun salaire de base n’est renseigné'));
      expect(paiAvisSansSalaire(personnel), isNull);
    });
    test('un agent sur deux sans salaire : seuls les salariés sont calculés, et le bandeau compte les exclus', () {
      final moitie = [for (var i = 0; i < personnel.length; i++) i.isEven ? personnel[i] : sans[i]];
      final calc = paiCalculerTous(moitie, 2026, 7, entrees, auj);
      expect(calc.length, (personnel.length + 1) ~/ 2);
      expect(paiAvisSansSalaire(moitie), '${personnel.length ~/ 2} agent(s) sans salaire de base sont exclus du calcul.');
      expect(paiMontant(calc, (x) => x.brut), isNot('Non calculable'));
    });
    test('l\'avance n\'est pas plafonnée sur un salaire inconnu : le refus le dit', () {
      expect(paiAvanceRefus(1000, sans.first), contains('n’est pas renseigné'));
      expect(paiAvanceRefus(1000, personnel.first), isNull);
    });
    test('masses du personnel : « Non renseignée » sans salaire, la somme sinon', () {
      expect(sommeOuNul(sans.map((p) => p['salaireBase'])), isNull);
      expect(moneyOu(sommeOuNul(sans.map((p) => p['salaireBase'])), 'Non renseignée'), 'Non renseignée');
      expect(moyenneOuNul(sans.map((p) => p['salaireBase'])), isNull);
      expect(sommeOuNul([null, '', 'x', 5, '7']), 12);
      expect(moyenneOuNul([null, 4, '6']), 5);
      expect(sommeOuNul([0, null]), 0, reason: 'un salaire de zéro est une valeur, pas un inconnu');
    });
  });
}

String mo2(num v) => sp(money(v));

List<String> ligneUnique(Object? table) => [for (final c in ((m(table)['lignes'] as List).single as List)) '$c'];

// E1175 et E1174 (arbitrages du 04/11/2026) : un net négatif ne se valide pas ; la validation écrit les retenues.
void paieValidationTests() {
  group('validation de la paie : net négatif et retenues imputées', () {
    final neg = <String, Object?>{'employe': 'AGORO Marie', 'net': -12500, 'prets': 30000, 'avances': 30000, 'participations': 2000};
    test('un net négatif est refusé en nommant l’agent, le déficit et les retenues en cause', () {
      final r = paiControleNetNegatif([neg])!;
      expect(r, contains('AGORO Marie'));
      expect(r, contains('déficit'));
      expect(r, allOf(contains('prêt'), contains('avance'), contains('participation')));
    });
    test('un net positif ou nul n’est pas refusé', () {
      expect(paiControleNetNegatif([{...neg, 'net': 0}]), isNull);
      expect(paiControleNetNegatif([{...neg, 'net': 50000}]), isNull);
    });
    test('les retenues sont imputées : échéance au prêt, mensualité à l’avance (soldée), participation réglée ; rejouer ne double rien', () {
      final ok = <String, Object?>{'employeId': 'E1', 'annee': 2031, 'mois': 2, 'pretsDetail': [{'pretId': 'P1', 'mois': '2031-03'}]};
      final prets = [<String, Object?>{'id': 'P1', 'retenues': []}];
      final avances = [<String, Object?>{'id': 'A1', 'employeId': 'E1', 'statutAvance': 'en_cours', 'montant': 60000, 'rembourse': 30000, 'mensualite': 30000}];
      final parts = [<String, Object?>{'id': 'X1', 'employeId': 'E1', 'mode': 'salaire', 'periodeRetenue': '2031-03', 'statutPaiement': 'du'}];
      final imp = paiImputationsDeRetenues([ok], prets: prets, avances: avances, participations: parts, date: '2031-03-31', acteur: 'DAF');
      expect(imp.length, 3);
      expect(imp.firstWhere((i) => i.collection == 'pretsEtudes').champs['retenues'], ['2031-03']);
      final av = imp.firstWhere((i) => i.collection == 'avances').champs;
      expect(av['rembourse'], 60000);
      expect(av['statutAvance'], 'solde');
      expect(imp.firstWhere((i) => i.collection == 'participations').champs['statutPaiement'], 'paye');
      final deja = paiImputationsDeRetenues([ok],
          prets: [<String, Object?>{'id': 'P1', 'retenues': ['2031-03']}], avances: const [], participations: [<String, Object?>{...parts.first, 'statutPaiement': 'paye'}], date: 'd', acteur: 'a');
      expect(deja, isEmpty);
    });
  });
}
