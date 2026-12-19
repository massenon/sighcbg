import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/installation_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/cfg/cfb_configuration_fiscale.dart';
import 'package:sigh_poste/shell/centre_notifications.dart';

import 'aide_polices.dart';
import 'm14_aide.dart';

/// La date d'installation et les échéances qui se recalculent (Direction, 21/11/2026) : la date s'enregistre UNE fois ; la liste, le calendrier, les compteurs et les
/// notifications ne lisent que les échéances échues à partir d'elle ; modifier l'échéance de l'AIB aux « Validations de l'AIB » régénère les échéances et la notification
/// porte la nouvelle date ; un paiement validé retire la notification ; tout est au journal (RG-12).
Magasin magasinLivre() => Magasin.depuisDossier(Magasin.collectionsDuJeu, 'assets/donnees/jeu');

List<AlerteNotif> alertes(Magasin m, DateTime horloge, String source) => CentreNotifications(magasin: m, donnees: () => donneesNav, role: () => 'comptable', horloge: () => horloge)
    .collecter(detaille: true)
    .where((n) => n.source == source)
    .toList();

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  test('la date d’installation s’enregistre une fois au journal, jamais réécrite ; une correction est une version motivée', () {
    final m = magasinLivre();
    expect(dateInstallationPoste(m), isNull);
    final f = enregistrerInstallationPoste(m, DateTime(2026, 11, 21));
    expect(f, isNotNull);
    expect(dateInstallationPoste(m), DateTime(2026, 11, 21));
    expect(enregistrerInstallationPoste(m, DateTime(2026, 12, 25)), isNull, reason: 'jamais modifiée en silence');
    expect(dateInstallationPoste(m), DateTime(2026, 11, 21));
    expect(m.collection('audit').actives.where((j) => j['action'] == 'Date d’installation enregistrée').length, 1);
    expect(corrigerInstallationPoste(m, DateTime(2026, 11, 3), motif: '', auj: DateTime(2026, 11, 22))!.code, 'MOTIF_REQUIS');
    expect(corrigerInstallationPoste(m, DateTime(2026, 11, 3), motif: 'Date réelle de la pose', auj: DateTime(2026, 11, 22)), isNull);
    expect(dateInstallationPoste(m), DateTime(2026, 11, 3));
    expect(m.collection(colInstallation).toutes.length, 2, reason: 'rien ne s’écrase : deux versions');
    expect(m.collection('audit').actives.where((j) => j['action'] == 'Date d’installation corrigée').length, 1);
  });

  test('un fileul n’écrit pas la date ni les échéances : il lit celles de la mère', () {
    final m = magasinLivre();
    expect(enregistrerInstallationPoste(m, DateTime(2026, 11, 21), fileul: true), isNull);
    expect(dateInstallationPoste(m), isNull);
    m.collection(colInstallation).appliquerDistante({'id': 'INST-1', 'statut': 'actif', 'version': 1, 'dateInstallation': '2026-11-21'});
    expect(dateInstallationPoste(m), DateTime(2026, 11, 21));
    expect(amorcerEcheancesPoste(m, DateTime(2026, 11, 21), fileul: true), 0);
  });

  test('installation sur un poste vierge : les échéances engendrées n’ont AUCUNE période antérieure, et l’exercice suivant est prêt', () {
    final m = magasinLivre();
    m.collection('echeancesFiscales').remplacerContenu(const []);
    ConfigurationFiscalePoste.amorcer(m);
    enregistrerInstallationPoste(m, DateTime(2026, 11, 21));
    final n = amorcerEcheancesPoste(m, DateTime(2026, 11, 21));
    expect(n, greaterThan(0));
    final e = m.collection('echeancesFiscales').actives;
    expect(e.where((x) => '${x['echeance']}'.compareTo('2026-11-21') < 0), isEmpty);
    expect(e.any((x) => '${x['echeance']}'.startsWith('2027')), isTrue, reason: 'passage d’exercice : 2027 est engendré en entier');
    expect(e.every((x) => x['paye'] != true), isTrue, reason: 'aucune quittance inventée');
    expect(amorcerEcheancesPoste(m, DateTime(2026, 11, 21)), 0, reason: 'idempotent');
  });

  test('les notifications : plus de retard sur une période d’avant l’installation ; l’échéance proche est annoncée, un paiement la retire', () {
    final m = magasinLivre();
    // Sans installation : le jeu de démonstration porte des échéances passées non réglées (le comportement d'avant).
    final avant = alertes(m, DateTime(2026, 12, 2, 10), 'echeance_fiscale');
    enregistrerInstallationPoste(m, DateTime(2026, 11, 21));
    final apres = alertes(m, DateTime(2026, 12, 2, 10), 'echeance_fiscale');
    expect(apres.length, lessThanOrEqualTo(avant.length));
    expect(apres, isEmpty, reason: 'aucune échéance échue depuis le 21/11 : rien n’est en retard');
    final proches = alertes(m, DateTime(2026, 12, 2, 10), 'echeance_proche');
    expect(proches, isNotEmpty, reason: 'les paiements du mois de décembre approchent');
    expect(proches.every((a) => a.priorite == 'important'), isTrue);
    // Un paiement validé retire la notification de CETTE échéance.
    final col = m.collection('echeancesFiscales');
    final cible = col.actives.firstWhere((e) => e['paye'] != true && '${e['echeance']}'.compareTo('2026-11-21') >= 0 && '${e['echeance']}'.compareTo('2026-12-12') <= 0);
    final nb = alertes(m, DateTime(2026, 12, 2, 10), 'echeance_proche').length;
    col.mettreAJour(cible['id'], {'paye': true, 'datePaiement': '2026-12-02', 'reference': 'QUIT-TEST'});
    expect(alertes(m, DateTime(2026, 12, 2, 10), 'echeance_proche').length, nb - 1);
  });

  casM14('« Validations de l’AIB » : modifier l’échéance de l’AIB met à jour la liste, le calendrier et la notification, avec la nouvelle date', (t) async {
    final m = magasinLivre();
    ConfigurationFiscalePoste.amorcer(m);
    enregistrerInstallationPoste(m, DateTime(2026, 11, 21));
    final horloge = DateTime(2026, 12, 1, 10); // le 1er : la version en vigueur au premier du mois fixe l'échéance du mois
    final aib = m.collection('obligationsFiscales').actives.firstWhere((o) => o['famille'] == cfbFamilleAib && o['type'] == 'obligation');
    final code = '${aib['code']}';
    final jourAvant = (aib['jour'] as num).toInt();
    final jourApres = jourAvant - 3;
    String dec(int j) => '2026-12-${j.toString().padLeft(2, '0')}';

    String? decembre() {
      final l = [for (final e in m.collection('echeancesFiscales').actives) if (e['code'] == code && e['paye'] != true && '${e['echeanceTheorique']}'.startsWith('2026-12')) e];
      return l.isEmpty ? null : '${l.single['echeanceTheorique']}';
    }

    // La date « échue » (reportée au jour ouvrable) de l'échéance AIB de décembre, telle que la liste la porte.
    String dateEcheanceDecembre() {
      final e = m.collection('echeancesFiscales').actives.firstWhere((e) => e['code'] == code && e['paye'] != true && '${e['echeanceTheorique']}'.startsWith('2026-12'));
      return dateFR(DateTime.parse('${e['echeance']}'));
    }

    expect(decembre(), dec(jourAvant));
    final ancienneDate = dateEcheanceDecembre();
    final anciennes = alertes(m, horloge, 'echeance_proche').where((a) => a.titre.contains('${aib['libelle']}')).toList();
    expect(anciennes, hasLength(1));
    expect(anciennes.single.titre, contains(ancienneDate));

    await ouvrirM14(t, m, 'cfg-validations-aib', horloge: horloge);
    await toucherM14(t, find.text('Échéance de l’AIB'));
    expect(find.byKey(Key('aib:echeance:regle:$code')), findsOneWidget);
    expect(find.textContaining('Échéance le $jourAvant de chaque mois'), findsOneWidget);
    await toucherM14(t, find.byKey(Key('aib:echeance:modifier:$code')));
    await saisir(t, 'jour', '$jourApres');
    await toucherM14(t, find.byKey(const Key('aib:echeance:continuer')));
    expect(find.text('Portée de la modification'), findsOneWidget);
    await saisir(t, 'motif', 'Décision de la Direction');
    await toucherM14(t, find.byKey(const Key('cfb:portee:appliquer')));

    // La règle (version datée), l'historique, les échéances régénérées : la date de décembre est la nouvelle.
    expect(m.collection('obligationsFiscales').actives.firstWhere((o) => o['code'] == code)['jour'], jourApres);
    expect(m.collection('historiqueObligations').actives.where((h) => h['code'] == code).length, greaterThanOrEqualTo(1), reason: 'rien ne s’écrase');
    expect(decembre(), dec(jourApres));
    expect(m.collection('echeancesFiscales').actives.where((e) => e['code'] == code && e['paye'] != true && '${e['echeanceTheorique']}' == dec(jourAvant)), isEmpty,
        reason: 'l’ancienne date n’existe plus');
    // La notification porte la nouvelle date et plus l'ancienne (calculée à chaque lecture : elle se met à jour toute seule).
    final nouvelleDate = dateEcheanceDecembre();
    expect(nouvelleDate, isNot(ancienneDate));
    final nouvelles = alertes(m, horloge, 'echeance_proche').where((a) => a.titre.contains('${aib['libelle']}')).toList();
    expect(nouvelles.length, lessThanOrEqualTo(1));
    // Le jour d'avant (10) est dans les dix jours, le jour d'après (14) l'est aussi au 02/12 : la notification est UNE, à la nouvelle date.
    expect(nouvelles.single.titre, contains(nouvelleDate));
    expect(nouvelles.single.titre, isNot(contains(ancienneDate)));
    // Le journal consigne la modification et la régénération (RG-12).
    final journal = [for (final j in m.collection('audit').actives) '${j['action']}'];
    expect(journal, contains('Échéances régénérées'));
    // L'onglet affiche la nouvelle règle.
    expect(find.textContaining('Échéance le $jourApres de chaque mois'), findsOneWidget);
  });
}
