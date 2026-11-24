import 'dart:convert';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// La vue des statistiques RH (lot 5b, 24/11/2026) : textes des cellules, tuiles, feuilles d'export et classeur à plusieurs feuilles. Agents FICTIFS.
typedef M = Map<String, Object?>;

List<M> personnel() => [
      // Service « Soins » : 12 agents (visible) ; « Direction » : 2 agents et « Administration » : 3 agents (masqués, petit effectif ; leur somme atteint le seuil).
      for (var i = 1; i <= 12; i++)
        {'id': 'S$i', 'service': 'Soins', 'fonction': 'infirmier', 'sexe': i.isEven ? 'F' : 'M', 'categorie': 'B', 'dateEmbauche': '2020-0${(i % 9) + 1}-10', 'dateNaissance': '19${80 + i}-03-15', 'salaireBase': 100000 + i * 1000, 'statut': 'actif'},
      for (var i = 1; i <= 2; i++)
        {'id': 'D$i', 'service': 'Direction', 'fonction': 'direction', 'sexe': 'F', 'categorie': 'A', 'dateEmbauche': '2019-01-10', 'dateNaissance': '1975-03-15', 'salaireBase': 987654 + i, 'statut': 'actif'},
      for (var i = 1; i <= 3; i++)
        {'id': 'M$i', 'service': 'Administration', 'fonction': 'administratif', 'sexe': 'M', 'categorie': 'C', 'dateEmbauche': '2018-02-10', 'dateNaissance': '1970-03-15', 'salaireBase': 555000 + i, 'statut': 'actif'},
    ];

StatsRh calcul({bool remuneration = false, bool statistiques = true, String service = '', bool avecDates = true}) => statsRhCalculer(EntreeStatsRh(
      personnel: avecDates ? personnel() : [for (final p in personnel()) {...p, 'dateNaissance': null}],
      dateReference: '2026-11-24',
      du: '2026-09-01',
      au: '2026-11-30',
      droitStatistiques: statistiques,
      droitRemuneration: remuneration,
      service: service,
    ));

void main() {
  group('texte des cellules', () {
    test('masquée : « Effectif trop faible », jamais un nombre', () {
      expect(statRhTexteValeur(const ValeurStatRh.masquee(), 'personnes'), 'Effectif trop faible');
    });
    test('non calculable : nomme la donnée manquante, jamais zéro', () {
      expect(statRhTexteValeur(const ValeurStatRh.nonCalculable(), 'personnes', manque: 'date de sortie'), 'Non calculable (date de sortie)');
      expect(statRhTexteValeur(const ValeurStatRh.nonCalculable(), '%'), 'Non calculable');
    });
    test('unités : pourcentage, montant, années', () {
      expect(statRhTexteValeur(const ValeurStatRh.nombre(12.5), '%'), pourcent(12.5, 1));
      expect(statRhTexteValeur(const ValeurStatRh.nombre(1250000), 'FCFA'), money(1250000));
      expect(statRhTexteValeur(const ValeurStatRh.nombre(4.2), 'ans', avecUnite: true), '${nombre(4.2, 1)} ans');
      expect(statRhTexteValeur(const ValeurStatRh.nombre(8), 'personnes'), '8');
    });
  });

  group('tuiles', () {
    test('sans le droit de rémunération : cinq indicateurs, aucune masse salariale', () {
      final t = statsRhTuiles(calcul(), droitRemuneration: false);
      expect([for (final x in t) x.id], statRhIndicateursCles);
      expect(t.any((x) => x.libelle.toLowerCase().contains('masse')), isFalse);
    });
    test('avec le droit : la masse salariale du dernier mois s’ajoute', () {
      final t = statsRhTuiles(calcul(remuneration: true), droitRemuneration: true);
      expect(t.last.id, 'masse_salariale_mois');
      expect(t.last.libelle, 'Masse salariale de novembre 2026');
      expect(t.last.texte, contains('FCFA'));
    });
    test('droit demandé mais calcul fait sans le droit : la vue n’invente pas la tuile', () {
      final t = statsRhTuiles(calcul(remuneration: false), droitRemuneration: true);
      expect(t.any((x) => x.id == 'masse_salariale_mois'), isFalse);
    });
    test('effectif visible, turnover non calculable sans date de sortie (donnée nommée)', () {
      final t = {for (final x in statsRhTuiles(calcul(), droitRemuneration: false)) x.id: x};
      expect(t['effectif']!.texte, '17');
      expect(t['turnover']!.calculable, isFalse);
      expect(t['turnover']!.texte, 'Non calculable');
      expect(t['turnover']!.manque, 'date de sortie');
    });
  });

  group('feuilles d’export', () {
    final filtres = [('Service', 'Tous les services')];
    test('une feuille par bloc, plus synthèse, indicateurs et notes de méthode ; filtres et date inscrits', () {
      final s = calcul();
      final f = statsRhFeuilles(s, droitRemuneration: false, filtres: filtres, edite: '24/11/2026', auteur: 'Utilisateur');
      expect(f.first.nom, 'Synthèse');
      expect(f[1].nom, 'Indicateurs');
      expect(f.last.nom, 'Notes de méthode');
      expect(f.length, 3 + s.blocs.where((b) => !b.reserveRemuneration).length);
      final synthese = f.first.lignes.map((l) => l.join(' ')).join('\n');
      expect(synthese, contains('24/11/2026'));
      expect(synthese, contains('Tous les services'));
      expect(synthese, contains('du 01/09/2026 au 30/11/2026'));
    });
    test('petit effectif : le service de 2 agents n’est écrit nulle part comme nombre', () {
      final f = statsRhFeuilles(calcul(), droitRemuneration: false);
      final service = f.firstWhere((x) => x.nom == 'Effectif par service');
      final direction = service.lignes.firstWhere((l) => l.first == 'Direction');
      expect(direction[1], 'Effectif trop faible');
      final soins = service.lignes.firstWhere((l) => l.first == 'Soins');
      expect(soins[1], 12);
    });
    test('sans le droit : aucun montant, aucune feuille de rémunération, aucun salaire dans le contenu', () {
      final f = statsRhFeuilles(calcul(remuneration: false), droitRemuneration: false);
      expect(f.any((x) => x.nom.toLowerCase().contains('masse') || x.nom.toLowerCase().contains('salaire')), isFalse);
      final tout = jsonEncode([for (final x in f) x.lignes]);
      expect(tout.contains('FCFA'), isFalse);
      expect(tout.contains('987654'), isFalse);
      expect(f.first.lignes.map((l) => l.join(' ')).join(' '), contains('Non inclus'));
    });
    test('avec le droit : masse et salaire moyen par catégorie présents, la catégorie de 2 agents masquée', () {
      final f = statsRhFeuilles(calcul(remuneration: true), droitRemuneration: true);
      final masse = f.firstWhere((x) => x.nom == 'Masse salariale par mois');
      expect(masse.lignes, isNotEmpty);
      final sal = f.firstWhere((x) => x.nom == 'Salaire moyen par catégorie');
      final a = sal.lignes.firstWhere((l) => l.first == 'A');
      expect(a.skip(1).every((c) => c == 'Effectif trop faible'), isTrue);
      expect(jsonEncode(f.map((x) => x.lignes).toList()).contains('987654'), isFalse, reason: 'le salaire d’une catégorie masquée ne fuit pas');
    });
    test('donnée manquante : le bloc non calculable nomme ce qui manque', () {
      final f = statsRhFeuilles(calcul(avecDates: false), droitRemuneration: false);
      final age = f.firstWhere((x) => x.nom == 'Effectif par tranche d’âge');
      expect(age.lignes.single.last, 'date de naissance');
      expect(age.lignes.single.first, startsWith('Non calculable'));
    });
    test('le journal ne porte ni valeur ni agent', () {
      final s = calcul(remuneration: true);
      final d = statsRhDetailJournal(s, droitRemuneration: true, format: 'xlsx', filtres: filtres);
      expect(d['blocs'], statsRhBlocsVisibles(s, droitRemuneration: true).length);
      expect(d['montants'], isTrue);
      final t = jsonEncode(d);
      expect(t.contains('S1'), isFalse);
      expect(t.contains('987654'), isFalse);
    });
  });

  group('classeur à plusieurs feuilles', () {
    final instant = DateTime(2026, 11, 24, 10);
    CelluleXlsx t(String s) => CelluleTexte(s);
    test('trois feuilles, noms rendus uniques, une seule en-tête par feuille', () {
      final octets = ecrireClasseurXlsx([
        FeuilleDeClasseur(nom: 'Effectifs', entetes: const ['a'], lignes: [[t('x')]]),
        FeuilleDeClasseur(nom: 'effectifs', entetes: const ['a'], lignes: [[const CelluleNombre(3)]], filtre: false),
        FeuilleDeClasseur(nom: 'Notes: [méthode]', entetes: const ['a', 'b'], lignes: const []),
      ], maintenant: instant);
      final b = latin1.decode(octets);
      for (final n in ['xl/worksheets/sheet1.xml', 'xl/worksheets/sheet2.xml', 'xl/worksheets/sheet3.xml']) {
        expect(b.contains(n), isTrue, reason: n);
      }
      expect(b.contains('xl/worksheets/sheet4.xml'), isFalse);
    });
    test('aucune feuille : refus nommé', () {
      expect(() => ecrireClasseurXlsx(const [], maintenant: instant), throwsA(isA<RefusExport>()));
    });
    test('le classeur d’une feuille est inchangé (ecrireXlsx délègue)', () {
      final a = ecrireXlsx(feuille: 'F', entetes: const ['a'], lignes: [[t('x')]], maintenant: instant);
      final b = ecrireClasseurXlsx([FeuilleDeClasseur(nom: 'F', entetes: const ['a'], lignes: [[t('x')]])], maintenant: instant);
      expect(b, a);
    });
  });
}
