// La date d'installation et les échéances qui en découlent (Direction, 21/11/2026) : règles de calcul depuis une date d'installation donnée, passage d'exercice, modification d'une
// règle (l'AIB) qui change la date des échéances et des rappels, paiement qui retire le rappel, refus nommés. Aucune date d'échéance n'est écrite dans le code testé : les
// attentes viennent de la graine du calendrier confirmé (`cfbCalendrierFiscal`).
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

typedef M = Map<String, Object?>;

DateTime jour(int a, int m, int j) => DateTime(a, m, j);

List<M> engendrer(int exercice, DateTime depuis, {List<M> obligations = const [], List<M> historique = const []}) => cfbGenEcheances(exercice,
    obligations: obligations.isEmpty ? cfbSemenceObligations() : obligations, historique: historique, aujourdhui: depuis, sansReglement: true, depuis: depuis);

int jourSeed(String code) => cfbCalendrierFiscal.firstWhere((o) => o.code == code).jour;

void main() {
  group('date d’installation : enregistrée une fois, jamais réécrite', () {
    test('première écriture, puis refus nommé INSTALLATION_DEJA_ENREGISTREE', () {
      final r = cfbEnregistrerInstallation(const [], date: jour(2026, 11, 21), acteur: 'Système', maintenant: DateTime.utc(2026, 11, 21, 8));
      expect(r.ok, isTrue);
      expect(r.fiche!['dateInstallation'], '2026-11-21');
      expect(r.fiche!['version'], 1);
      expect(cfbDateInstallation([r.fiche!]), jour(2026, 11, 21));
      final deux = cfbEnregistrerInstallation([r.fiche!], date: jour(2027, 1, 5), acteur: 'Système', maintenant: DateTime.utc(2027, 1, 5));
      expect(deux.refus!.code, 'INSTALLATION_DEJA_ENREGISTREE');
      expect(deux.refus!.motif, contains('21/11/2026'));
    });

    test('un fileul n’écrit pas : la date est celle de la mère', () {
      final r = cfbEnregistrerInstallation(const [], date: jour(2026, 11, 21), acteur: 'x', maintenant: DateTime.utc(2026, 11, 21), fileul: true);
      expect(r.refus!.code, 'FILEUL_LECTURE_SEULE');
    });

    test('la correction est une VERSION de plus, motivée ; la précédente reste', () {
      final v1 = cfbEnregistrerInstallation(const [], date: jour(2026, 11, 21), acteur: 'a', maintenant: DateTime.utc(2026, 11, 21)).fiche!;
      final maintenant = DateTime.utc(2026, 12, 1);
      expect(cfbCorrigerInstallation([v1], date: jour(2026, 11, 3), motif: '', acteur: 'a', maintenant: maintenant).refus!.code, 'MOTIF_REQUIS');
      expect(cfbCorrigerInstallation([v1], date: jour(2027, 1, 1), motif: 'm', acteur: 'a', maintenant: maintenant).refus!.code, 'DATE_FUTURE');
      expect(cfbCorrigerInstallation([v1], date: jour(2026, 11, 21), motif: 'm', acteur: 'a', maintenant: maintenant).refus!.code, 'INSTALLATION_INCHANGEE');
      expect(cfbCorrigerInstallation(const [], date: jour(2026, 11, 3), motif: 'm', acteur: 'a', maintenant: maintenant).refus!.code, 'INSTALLATION_INCONNUE');
      final r = cfbCorrigerInstallation([v1], date: jour(2026, 11, 3), motif: 'Date réelle de la pose', acteur: 'a', maintenant: maintenant);
      expect(r.ok, isTrue);
      expect(r.fiche!['version'], 2);
      expect(r.patchPrecedente!['remplaceePar'], 'a');
      expect(cfbDateInstallation([{...v1, ...r.patchPrecedente!}, r.fiche!]), jour(2026, 11, 3));
    });
  });

  group('les périodes antérieures à l’installation n’existent pas', () {
    test('aucune échéance engendrée n’est échue avant le jour d’installation', () {
      final depuis = jour(2026, 11, 21);
      final l = engendrer(2026, depuis);
      expect(l, isNotEmpty);
      expect(l.every((e) => '${e['echeance']}'.compareTo('2026-11-21') >= 0), isTrue);
      // Le dernier mois de l'exercice porte l'AIB, à la date de la règle (jour de la graine, reporté au jour ouvrable).
      final aib = l.where((e) => e['code'] == 'AIB').toList();
      expect(aib.length, 1);
      expect(aib.single['echeanceTheorique'], '2026-12-${jourSeed('AIB').toString().padLeft(2, '0')}');
    });

    test('sans date d’installation, tout l’exercice est engendré comme avant', () {
      final tout = cfbGenEcheances(2026, obligations: cfbSemenceObligations(), aujourdhui: jour(2026, 11, 21), sansReglement: true);
      final depuis = engendrer(2026, jour(2026, 11, 21));
      expect(tout.length, greaterThan(depuis.length));
    });

    test('le jour même de l’installation compte (échéance du jour), la veille non', () {
      final l = engendrer(2026, jour(2026, 12, 10)).where((e) => e['code'] == 'ITS').toList();
      expect(l.map((e) => '${e['echeance']}').toList(), ['2026-12-10']);
      final l2 = engendrer(2026, jour(2026, 12, 11)).where((e) => e['code'] == 'ITS').toList();
      expect(l2, isEmpty);
    });

    test('passage d’exercice : l’exercice suivant est complet (rien n’est antérieur à l’installation)', () {
      final suivant = engendrer(2027, jour(2026, 11, 21)).where((e) => e['code'] == 'ITS').toList();
      expect(suivant.length, 12);
    });

    test('visibilité : liste, calendrier et compteurs ne lisent que ce qui existe', () {
      final tout = cfbGenEcheances(2026, obligations: cfbSemenceObligations(), aujourdhui: jour(2026, 11, 21), sansReglement: true);
      final vis = cfbEcheancesVisibles(tout, jour(2026, 11, 21));
      expect(vis.every((e) => '${e['echeance']}'.compareTo('2026-11-21') >= 0), isTrue);
      expect(vis.length, lessThan(tout.length));
      expect(cfbEcheancesVisibles(tout, null).length, tout.length);
      // Une échéance archivée n'est jamais visible.
      expect(cfbEcheancesVisibles([{...vis.first, 'statut': 'archive'}], jour(2026, 11, 21)), isEmpty);
    });
  });

  group('modifier la règle de l’AIB met à jour les échéances et les rappels', () {
    final installation = jour(2026, 11, 21);
    final maintenant = DateTime(2026, 11, 21, 9);

    test('nouveau jour : échéances régénérées, rappel à la nouvelle date, ancienne date retirée', () {
      final obligations = cfbSemenceObligations();
      var echeances = engendrer(2026, installation, obligations: obligations);
      final ancienne = echeances.firstWhere((e) => e['code'] == 'AIB');
      final ancienneDate = '${ancienne['echeance']}';

      final aib = obligations.firstWhere((o) => o['code'] == 'AIB');
      final jourNouveau = jourSeed('AIB') + 4; // décalage de quatre jours : AUCUNE date écrite en dur, tout part de la graine.
      final e = cfbModifierObligation(obligations, id: '${aib['id']}', valeurs: {'jour': '$jourNouveau', 'mois': '', 'part': '${aib['part']}'}, dateEffet: isoJour(installation), motif: 'Décision de la Direction', acteur: 'DAF', maintenant: maintenant, aujourdhui: installation);
      expect(e.ok, isTrue, reason: '${e.refus}');
      final apres = [for (final o in obligations) o['id'] == e.id ? e.fiche! : o];
      final regen = cfbRegenererEcheances(echeances, code: 'AIB', dateEffet: e.dateEffet!, auteur: 'DAF', maintenant: maintenant, obligations: apres, historique: [e.historique!], depuis: installation);
      expect(regen.archivees, 1);
      expect(regen.creees, 1);
      final nouvelle = regen.creeesFiches.single;
      expect(nouvelle['echeanceTheorique'], '2026-12-${jourNouveau.toString().padLeft(2, '0')}');
      expect(nouvelle['echeance'], isNot(ancienneDate));
      echeances = regen.echeances;

      // Les rappels (un seuil d'« à payer » large pour voir l'échéance de décembre depuis le 21/11) portent la NOUVELLE date et plus l'ancienne.
      final seuils = const CpcSeuilsEcheance(aPayerJours: 30, declarationJours: 45);
      final rappels = cfbRappelsEcheances(echeances, installation: installation, aujourdhui: installation, seuils: seuils);
      final rAib = rappels.where((r) => r.code == 'AIB').toList();
      expect(rAib.length, 1);
      expect(rAib.single.echeance, nouvelle['echeance']);
      expect(rAib.single.detail, contains(dateFR(DateTime.parse('${nouvelle['echeance']}'))));
      expect(rappels.any((r) => r.echeance == ancienneDate && r.code == 'AIB'), isFalse);
    });

    test('un paiement validé retire le rappel ; une échéance payée ne se régénère pas', () {
      final echeances = engendrer(2026, installation);
      final seuils = const CpcSeuilsEcheance(aPayerJours: 30, declarationJours: 45);
      final avant = cfbRappelsEcheances(echeances, installation: installation, aujourdhui: installation, seuils: seuils);
      expect(avant.where((r) => r.code == 'AIB'), isNotEmpty);
      final payees = [for (final e in echeances) e['code'] == 'AIB' ? {...e, 'paye': true} : e];
      final apres = cfbRappelsEcheances(payees, installation: installation, aujourdhui: installation, seuils: seuils);
      expect(apres.where((r) => r.code == 'AIB'), isEmpty);
      expect(cfbRefusEcheancePayee(payees.firstWhere((e) => e['code'] == 'AIB'))!.code, 'ECHEANCE_PAYEE');
    });

    test('niveaux : proche sous le délai réglé, retard une fois la date passée, rien avant l’installation', () {
      final echeances = engendrer(2026, installation);
      final its = echeances.firstWhere((e) => e['code'] == 'ITS');
      final date = DateTime.parse('${its['echeance']}');
      final seuils = const CpcSeuilsEcheance(aPayerJours: 10, declarationJours: 30);
      CfbRappelEcheance? r(DateTime auj) => cfbRappelsEcheances([its], installation: installation, aujourdhui: auj, seuils: seuils).firstOrNull;
      expect(r(date.subtract(const Duration(days: 5)))!.niveau, 'proche');
      expect(r(date.add(const Duration(days: 3)))!.niveau, 'retard');
      expect(r(date.subtract(const Duration(days: 60))), isNull);
      // Installée APRÈS l'échéance : la période n'existe pas, aucun rappel de retard.
      expect(cfbRappelsEcheances([its], installation: date.add(const Duration(days: 1)), aujourdhui: date.add(const Duration(days: 3)), seuils: seuils), isEmpty);
    });
  });
}
