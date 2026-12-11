import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'aide_kpis.dart';
import 'aide_part_personnel.dart';
import 'aide_polices.dart';
import 'm14_aide.dart';
import 'aide_signataires.dart';

/// PILOTAGE (PIL) — le COMPORTEMENT des treize écrans (la parité N1 est dans `pil_test.dart`). Les règles (filtres, durée moyenne sur les séjours terminés,
/// deux colonnes jamais additionnées, rapprochement arrêté, « non calculable » ≠ zéro, périodes calendaires…) sont rejouées sur les vecteurs de la maquette
/// par `packages/domaine/test/pilotage_test.dart` ; ici, l'ÉCRAN : ce qui est lu, annoncé, refusé — et ce qui n'est JAMAIS inventé. Les chiffres attendus
/// viennent du vecteur tiré de l'écran réel de la maquette quand il existe : le même chiffre doit sortir de l'écran Flutter.
Map<String, Object?> vecteurs() =>
    (jsonDecode(File('../../packages/domaine/test/vecteurs/pilotage.json').readAsStringSync()) as Map).cast<String, Object?>();
Map<String, Object?> cm(Object? v) => (v as Map).cast<String, Object?>();
List<List<Object?>> kp(Object? v) => [for (final k in (v as List)) (k as List).cast<Object?>()];
String valeurVecteur(Object? kpis, String libelle) => '${kp(kpis).firstWhere((k) => k[0] == libelle)[1]}';

// Factures : part du personnel retirée, comme la maquette les comptait (écart voulu, `aide_part_personnel.dart`).
Magasin magasinComplet() => commeLaMaquette(Magasin.depuisDossier(Magasin.collectionsDuJeu));
/// Un texte affiché, comparé SANS tenir compte de la nature des espaces (insécables du formatage français, ordinaires du vecteur).
Finder ft(Object? attendu) => find.byWidgetPredicate((w) => w is Text && w.data != null && nt(w.data) == nt(attendu), description: 'texte « ${nt(attendu)} »');
String nt(Object? s) => '$s'.replaceAll(RegExp(r'[\s  ]+'), ' ').trim();

/// Pose [valeur] dans le champ [champ] (un champ de date : la saisie est une chaîne ISO, comme celle que rend le sélecteur de dates).
Future<void> poserChamp(WidgetTester t, String champ, String valeur) async {
  final f = t.widgetList<FormulaireSigh>(find.byType(FormulaireSigh)).firstWhere((x) => x.controleur.champs.any((c) => c.nom == champ));
  f.controleur.poser(champ, valeur);
  await t.pump(const Duration(milliseconds: 300));
}

void archiverTout(Magasin m, String collection) {
  for (final f in m.collection(collection).actives.toList()) {
    m.collection(collection).archiver(f['id']);
  }
}

/// Le BFR du jeu tel que l'écran le calcule (relevé du 07/12/2026) : reste dû réel des compagnies, stock au PAMP, au 30/10/2026.
CpcBfr bfrReel(Magasin m) => cpcBfr(
    factures: m.collection('factures').actives,
    produits: m.collection('produits').actives,
    facturesFournisseurs: m.collection('facturesFournisseurs').actives,
    meres: m.collection('facturesMere').actives,
    auj: aujourdhui);

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  group('m5-stats-examens : chaque axe est un FILTRE', () {
    final e = cm(vecteurs()['examens']);
    final sc = cm(e['scenarios']);

    casM14('sans filtre : la population entière du jeu (358 examens), comme la maquette', (t) async {
      await ouvrirM14(t, magasinComplet(), 'm5-stats-examens');
      expect(valeurVecteur(cm(e['defaut'])['kpis'], 'Examens (population filtrée)'), '358');
      expect(find.text('358'), findsOneWidget);
      expect(find.text('Par section d’examen'), findsOneWidget);
      expect(find.text('NFS COMPLETE (HEMOGRAMME)'), findsOneWidget);
    });

    casM14('le service demandeur filtre : « Maternité » ne garde que ses examens (le chiffre de la maquette)', (t) async {
      await ouvrirM14(t, magasinComplet(), 'm5-stats-examens');
      await choisirM14(t, 'service', 'Maternité');
      final attendu = valeurVecteur(cm(sc['service:Maternité'])['kpis'], 'Examens (population filtrée)');
      expect(attendu, '12');
      expect(find.text('358'), findsNothing);
      expect(find.text(attendu), findsWidgets);
    });

    casM14('l’origine : les patients externes ne sont comptés que sur l’axe externe', (t) async {
      await ouvrirM14(t, magasinComplet(), 'm5-stats-examens');
      await choisirM14(t, 'origine', 'Patients internes');
      final interne = cm(sc['origine:interne'])['kpis'];
      expect(valeurVecteur(interne, 'Patients externes'), '0');
      expect(find.text(valeurVecteur(interne, 'Examens (population filtrée)')), findsWidgets);
      await choisirM14(t, 'origine', 'Patients externes');
      expect(find.text(valeurVecteur(cm(sc['origine:externe'])['kpis'], 'Examens (population filtrée)')), findsWidgets);
    });

    casM14('une plage qui ne retient rien : « 0 », jamais un tableau inventé, et la raison est dite', (t) async {
      await ouvrirM14(t, magasinComplet(), 'm5-stats-examens');
      await poserChamp(t, 'du', '2030-01-01');
      await poserChamp(t, 'au', '2030-02-01');
      expect(find.text('Rien à compter sur ces axes.'), findsOneWidget);
      expect(find.text('Aucun examen dans la population filtrée.'), findsOneWidget);
      expect(find.text('Aucun service à compter.'), findsOneWidget);
    });
  });

  group('m2-stats-echographie : calculées depuis les registres', () {
    final im = cm(vecteurs()['imagerie']);
    casM14('les chiffres du jeu sont ceux de la maquette : 156 comptes rendus, 145 rendus, part obstétricale, 67 h sur 5 paires tracées', (t) async {
      await ouvrirM14(t, magasinComplet(), 'm2-stats-echographie');
      for (final k in kp(cm(im['defaut'])['kpis'])) {
        expect(ft(k[1]), findsWidgets, reason: '${k[0]}');
        if (k[2] != null) expect(find.text('${k[2]}'), findsOneWidget);
      }
      expect(find.text('AKPOMER Ridur'), findsWidgets);
    });
    casM14('aucun registre : « — » et le délai dit qu’aucune paire n’est tracée, jamais un zéro', (t) async {
      final m = magasinComplet();
      archiverTout(m, 'resultatsImagerie');
      archiverTout(m, 'demandesImagerie');
      await ouvrirM14(t, m, 'm2-stats-echographie');
      expect(find.text('Aucune paire demande/CR tracée'), findsOneWidget);
      expect(find.text('Aucun compte rendu à compter.'), findsOneWidget);
      expect(find.text('Aucune donnée.'), findsOneWidget);
    });
  });

  group('m2-stats-consultations : par praticien, par type, plage de dates', () {
    final c = cm(vecteurs()['consultations']);
    casM14('le jeu : 228 consultations réalisées (sur 282 au registre), 46 à domicile, 54 rendez-vous planifiés à part ; chaque praticien avec son service', (t) async {
      await ouvrirM14(t, magasinComplet(), 'm2-stats-consultations');
      expect(find.text('Consultations réalisées'), findsOneWidget);
      expect(find.text('228'), findsOneWidget);
      expect(find.text('282'), findsNothing);
      expect(find.text('46'), findsWidgets);
      // Direction, 01/12/2026 : quatre cartes ; « Rendez-vous planifiés, non encore honorés » ne s'affiche plus (le calcul reste au domaine).
      expect(find.text('Rendez-vous planifiés, non encore honorés'), findsNothing);
      expect(find.text('BICHIASI Cezoune Sichovian — Direction'), findsOneWidget);
      expect(find.text('TACHEDI Odjipiar — Médecine générale'), findsOneWidget);
    });
    casM14('la plage filtre ; « Toute la période » la lève', (t) async {
      await ouvrirM14(t, magasinComplet(), 'm2-stats-consultations');
      await poserChamp(t, 'du', '2026-08-01');
      final attendu = valeurVecteur(cm(cm(c['scenarios'])['depuis-aout'])['kpis'], 'Consultations réalisées');
      expect(attendu, '39');
      expect(find.text('228'), findsNothing);
      expect(find.text(attendu), findsWidgets);
      await toucherM14(t, find.byKey(const Key('pil:toute-periode')));
      expect(find.text('228'), findsOneWidget);
    });
    casM14('une plage inversée ne compte rien : « Aucune donnée. »', (t) async {
      await ouvrirM14(t, magasinComplet(), 'm2-stats-consultations');
      await poserChamp(t, 'du', '2026-10-31');
      await poserChamp(t, 'au', '2026-10-01');
      expect(find.text('Aucune donnée.'), findsOneWidget);
    });
  });

  group('m3-stats-bloc : sans CPA signalées, jamais bloquées', () {
    Magasin avecBloc() {
      final m = magasinComplet();
      final ops = m.collection('crOperatoires').actives.toList();
      m.collection('cpa').inserer({'id': 'CPA-T1', 'patientId': ops[0]['patientId'], 'date': '2026-09-02', 'conclusion': 'Apte'});
      m.collection('crAnesthesie').inserer({'id': 'CRA-T1', 'dateOperation': '2026-09-02', 'technique': 'Rachianesthésie', 'incidents': 'Aucun incident'});
      m.collection('crAnesthesie').inserer({
        'id': 'CRA-T2',
        'dateOperation': '2026-09-20',
        'technique': 'Anesthésie générale',
        'incidents': 'Hypotension transitoire',
        'decisionSortie': 'Surveillance prolongée en salle de réveil'
      });
      return m;
    }

    casM14('les interventions sans CPA sont comptées et le disent : « Signalées, jamais bloquées »', (t) async {
      await ouvrirM14(t, avecBloc(), 'm3-stats-bloc');
      expect(find.text('26'), findsOneWidget, reason: 'comptes rendus opératoires');
      expect(find.text('25'), findsOneWidget, reason: 'interventions sans CPA : 26 moins celle dont la CPA est posée');
      expect(find.text('Signalées, jamais bloquées'), findsOneWidget);
    });
    casM14('« aucun incident » s’écrit et ne compte pas ; un incident NOMMÉ compte (1 sur 2 comptes rendus), et la surveillance prolongée aussi', (t) async {
      await ouvrirM14(t, avecBloc(), 'm3-stats-bloc');
      // Quatre cartes au plus par écran (Direction, 07/12/2026) : quatre cartes, les deux autres indicateurs en ligne de synthèse.
      expect(find.byKey(const Key('kit:kpi')), findsNWidgets(4));
      final kpis = [for (final (l, v) in indicateursAffiches(t)) '$l=$v'];
      expect(kpis, contains('Incidents per-opératoires NOMMÉS=1'));
      expect(kpis, contains('Surveillances prolongées en réveil=1'));
      expect(kpis, contains('Comptes rendus d’anesthésie=2'));
    });
    casM14('registres vides : chaque carte dit ce qu’elle ne trouve pas', (t) async {
      final m = magasinComplet();
      archiverTout(m, 'crOperatoires');
      await ouvrirM14(t, m, 'm3-stats-bloc');
      expect(find.text('Aucun compte rendu opératoire au registre.'), findsOneWidget);
      expect(find.text('Aucun compte rendu d’anesthésie.'), findsOneWidget);
      expect(find.text('Aucune CPA au registre.'), findsOneWidget);
    });
  });

  group('m3-stats-hospitalisations : la durée moyenne ne porte que sur les séjours TERMINÉS', () {
    casM14('le jeu : 91 séjours dont 77 terminés, 585 journées, 7,6 j, 14 lits occupés sur 19', (t) async {
      await ouvrirM14(t, magasinComplet(), 'm3-stats-hospitalisations');
      final k = t.widgetList<KpiSigh>(find.byType(KpiSigh)).map((k) => '${k.libelle}=${k.valeur}').toList();
      expect(k, [
        'Séjours de la période=91',
        'Journées d’hospitalisation=585',
        'Durée moyenne de séjour=7.6 j',
        'Taux d’occupation=${pourcent(73.7)}',
      ]);
      expect(find.text('14 lit(s) occupé(s) sur 19 — à ce jour'), findsOneWidget);
      expect(find.text('Standard'), findsOneWidget);
      expect(find.text(money(2150000, avecDevise: false)), findsWidgets);
    });
    casM14('un séjour en cours, même long, n’abaisse pas la durée moyenne : elle reste à 7,6 j', (t) async {
      final m = magasinComplet();
      m.collection('admissions').inserer({'id': 'ADM-T', 'dateEntree': '2026-09-01', 'typeChambre': 'vip', 'diagnosticEntree': 'Test'});
      await ouvrirM14(t, m, 'm3-stats-hospitalisations');
      final k = t.widgetList<KpiSigh>(find.byType(KpiSigh)).map((k) => '${k.libelle}=${k.valeur}').toList();
      expect(k, contains('Durée moyenne de séjour=7.6 j'));
      expect(k, contains('Séjours de la période=92'));
      // Direction, 01/12/2026 : quatre cartes ; « Séjours terminés » et « Séjours en cours » ne s'affichent plus.
      expect(find.text('Sur les séjours terminés seulement'), findsOneWidget);
    });
    casM14('l’état imprimé : cartouche, tableau avec TOTAL calculé et la note de méthode', (t) async {
      await ouvrirM14(t, magasinComplet(), 'm3-stats-hospitalisations');
      await toucherM14(t, find.byKey(const Key('pil:editer-etat')));
      expect(find.text('TOTAL'), findsOneWidget);
      expect(find.text(money(4855000, avecDevise: false)), findsWidgets);
      expect(find.textContaining('La durée moyenne ne porte que sur les séjours TERMINÉS'), findsWidgets);
      expect(find.text('Durée moyenne de séjour : 7.6 jours'), findsOneWidget);
    });
  });

  group('m4-stats-maternite : indicateurs DHIS2 calculés', () {
    final mat = cm(vecteurs()['maternite']);
    casM14('le jeu : les huit indicateurs de la maquette, au chiffre près', (t) async {
      await ouvrirM14(t, magasinComplet(), 'm4-stats-maternite');
      for (final k in kp(cm(mat['defaut'])['kpis'])) {
        expect(ft(k[1]), findsWidgets, reason: '${k[0]}');
        if (k[2] != null) expect(ft(k[2]), findsWidgets, reason: '${k[0]} : indice');
      }
      expect(find.text(pourcent(61.1)), findsOneWidget);
      expect(find.text('Vitamine K1'), findsOneWidget);
    });
    casM14('registre des grossesses vide : 0 %, pas une division par zéro', (t) async {
      final m = magasinComplet();
      archiverTout(m, 'grossesses');
      await ouvrirM14(t, m, 'm4-stats-maternite');
      expect(find.text('0 / 0 grossesses suivies'), findsOneWidget);
      expect(find.text(pourcent(0)), findsWidgets);
    });
  });

  group('m10-cout-agent : DEUX colonnes à ne jamais additionner', () {
    casM14('sans agent : l’écran dit de choisir, il n’invente aucun coût', (t) async {
      await ouvrirM14(t, magasinComplet(), 'm10-cout-agent');
      expect(find.text('Choisir un agent pour lire son coût global et l’historique de ses paies.'), findsOneWidget);
      expect(find.text('Coût employeur mensuel'), findsNothing);
    });
    casM14('un agent à 450 000 F : 541 800 F de coût employeur, la CNSS ouvrière à part, ORTB 4 000 F (radio + télé qui se CUMULENT)', (t) async {
      await ouvrirM14(t, magasinComplet(), 'm10-cout-agent');
      await choisirM14(t, 'agent', 'BICHIASI Cezoune Sichovian — Directeur Médical');
      // Relevé du 07/12/2026 : le coût employeur se relit aussi dans la carte « Coût global du mois ».
      expect(find.text(money(541800)), findsWidgets);
      expect(find.text('COÛT EMPLOYEUR'), findsOneWidget);
      expect(find.text('Retenue à l’agent'), findsOneWidget);
      expect(find.text(money(16200, avecDevise: false)), findsOneWidget);
      expect(find.text(money(4000)), findsOneWidget);
      expect(find.text('Radio 1 000 + Télé 3 000 — elles se CUMULENT'), findsOneWidget);
      expect(find.text(money(541800 + 16200)), findsNothing, reason: 'jamais d’addition des deux colonnes');
    });
    casM14('l’historique des paies LIT les bulletins et ne génère rien ; sans bulletin il dit où la paie se calcule', (t) async {
      await ouvrirM14(t, magasinComplet(), 'm10-cout-agent');
      await choisirM14(t, 'agent', 'BICHIASI Cezoune Sichovian — Directeur Médical');
      expect(find.textContaining('Aucun bulletin émis pour cet agent'), findsOneWidget);
      final m = magasinComplet();
      final id = m.collection('personnel').actives.firstWhere((p) => p['nomComplet'] == 'BICHIASI Cezoune Sichovian')['id'];
      m.collection('bulletins').inserer({'id': 'BUL-T', 'personnelId': id, 'annee': 2026, 'mois': 8, 'brut': 450000, 'net': 364500});
      await ouvrirM14(t, m, 'm10-cout-agent');
      await choisirM14(t, 'agent', 'BICHIASI Cezoune Sichovian — Directeur Médical');
      expect(find.text('septembre 2026'), findsOneWidget);
      expect(find.text(money(364500, avecDevise: false)), findsOneWidget);
    });
  });

  group('m12-rentabilite-groupes : deux registres, un rapprochement ARRÊTÉ', () {
    final r = cm(vecteurs()['rentabilite']);
    casM14('les recettes (lignes de facture) et les charges (écritures validées) du jeu, au franc près', (t) async {
      await ouvrirM14(t, magasinComplet(), 'm12-rentabilite-groupes');
      for (final k in kp(cm(r['defaut'])['kpis'])) {
        expect(ft(k[1]), findsWidgets, reason: '${k[0]}');
      }
      expect(find.text('Transverse — non ventilé'), findsOneWidget);
      expect(find.textContaining('ne sont PAS ventilées'), findsOneWidget);
    });
    casM14('une écriture sans centre est « Non imputé » et transverse ; un brouillon est écarté et compté', (t) async {
      final m = magasinComplet();
      m.collection('ecritures').inserer({'id': 'ECR-T1', 'numero': 'OD-T-1', 'date': '2026-10-10', 'compte': '601000', 'statut': 'validee', 'debit': 12345, 'credit': 0});
      m.collection('ecritures')
          .inserer({'id': 'ECR-T2', 'numero': 'OD-T-2', 'date': '2026-10-11', 'compte': '604000', 'statut': 'brouillon', 'debit': 999, 'credit': 0, 'centreCout': 'laboratoire'});
      await ouvrirM14(t, m, 'm12-rentabilite-groupes');
      expect(find.text('Non imputé'), findsOneWidget);
      expect(find.text(money(35885345)), findsOneWidget, reason: 'le brouillon n’est pas un fait comptable');
      expect(find.text('1'), findsWidgets);
    });
    casM14('la plage filtre recettes ET charges', (t) async {
      await ouvrirM14(t, magasinComplet(), 'm12-rentabilite-groupes');
      await poserChamp(t, 'du', '2030-01-01');
      expect(find.text(money(0)), findsWidgets);
      expect(find.text('Aucune charge validée sur la période.'), findsOneWidget);
    });
  });

  group('m12-tableau-decisionnel : objectif fixé / réel atteint — aucun objectif n’est documenté', () {
    casM14('huit cibles proposées, dites « à valider » ; atteintes et seuils franchis dérivés du moteur (reste dû réel) ; le BFR en jours', (t) async {
      await ouvrirM14(t, magasinComplet(), 'm12-tableau-decisionnel');
      expect(find.textContaining('8 cible(s) en attente d’arbitrage de la Direction.'), findsOneWidget);
      expect(find.text('À VALIDER'), findsNWidgets(8));
      // Relevé du 07/12/2026 (écart voulu) : la créance des compagnies est leur reste dû RÉEL et le stock est au PAMP — le BFR attendu se DÉRIVE du moteur.
      final b = bfrReel(magasinComplet());
      expect(find.text('Besoin en fonds de roulement au 30/10/2026 : ${money(b.bfr)}, soit ${nombre(b.bfrJours)} jours de chiffre d’affaires.'), findsOneWidget);
      final m0 = magasinComplet();
      final ind = pilIndicateurs(
          factures: m0.collection('factures').actives,
          produits: m0.collection('produits').actives,
          facturesFournisseurs: m0.collection('facturesFournisseurs').actives,
          mouvements: m0.collection('mouvements').actives,
          admissions: m0.collection('admissions').actives,
          facturesMere: m0.collection('facturesMere').actives,
          objectifs: m0.collection('objectifsPilotage').actives,
          auj: aujourdhui,
          resteDuReel: true);
      final g = pilCompteGrille(ind);
      expect(find.text(pilValeurIndicateur(ind.firstWhere((x) => x.id == 'dso'))), findsWidgets);
      expect(find.text('Seuil d’alerte franchi'), findsNWidgets(g.alertes));
      expect(find.text('Objectif atteint'), findsNWidgets(g.atteints));
      final k = t.widgetList<KpiSigh>(find.byType(KpiSigh)).map((k) => '${k.libelle}=${k.valeur}').toList();
      expect(k.take(4).toList(), ['Objectifs atteints=${g.atteints}', 'Sous surveillance=${g.vigilance}', 'Seuils franchis=${g.alertes}', 'Non calculables=${g.indisponibles}']);
    });
    casM14('sans facture, les indicateurs qui en dépendent sont « Non calculable » — jamais zéro, jamais en échec', (t) async {
      final m = magasinComplet();
      archiverTout(m, 'factures');
      await ouvrirM14(t, m, 'm12-tableau-decisionnel');
      expect(find.text('Non calculable'), findsWidgets);
      expect(find.text('donnée manquante, jamais un zéro'), findsOneWidget);
      expect(find.textContaining('Non calculable'), findsWidgets, reason: 'le DSO n’est pas calculable sans chiffre d’affaires : il ne devient pas un zéro');
    });
    // Lot L1 (09/11/2026) : « enregistrer valide » pour le profil de la FAMILLE (direction, DAF, administrateur) ; tout autre profil qui corrige laisse la cible
    // « à valider ». Les deux cas sont éprouvés, sous les deux profils.
    casM14('HORS famille (comptable) : corriger une cible ne l’arrête PAS — elle reste « à valider », sans motif demandé', (t) async {
      final m = magasinComplet();
      await ouvrirM14(t, m, 'm12-tableau-decisionnel', role: 'comptable');
      await toucherM14(t, find.text('Objectifs & seuils'));
      expect(find.text('À valider'), findsNWidgets(8));
      await toucherM14(t, find.byTooltip('Modifier').first);
      await saisir(t, 'cible', '40');
      await toucherM14(t, find.byKey(const Key('pil:enregistrer-objectif')));
      final dso = m.collection('objectifsPilotage').actives.firstWhere((o) => o['id'] == 'dso');
      expect(dso['cible'], 40);
      expect(dso['aValider'], true, reason: 'hors famille, modifier ne valide pas');
      expect(dso['arreteLe'], isNull);
      expect(find.text('À valider'), findsNWidgets(8));
    });
    casM14('FAMILLE (administrateur) : « Arrêter » valide l’élément ; corriger la cible EXIGE son motif et enregistre VALIDÉ ; la cible arrêtée corrigée reste arrêtée', (t) async {
      final m = magasinComplet();
      await ouvrirM14(t, m, 'm12-tableau-decisionnel');
      await toucherM14(t, find.text('Objectifs & seuils'));
      expect(find.text('À valider'), findsNWidgets(8));
      // Corriger une cible en attente : la valeur chiffrée change, le motif est demandé ; sans lui, rien n'est écrit.
      await toucherM14(t, find.byTooltip('Modifier').first);
      await saisir(t, 'cible', '40');
      await toucherM14(t, find.byKey(const Key('pil:enregistrer-objectif')));
      var dso = m.collection('objectifsPilotage').actives.firstWhere((o) => o['id'] == 'dso');
      expect(dso['cible'], 45, reason: 'le motif n’est pas encore donné : rien n’est écrit');
      await t.enterText(find.byType(TextField).last, 'Cible revue avec la Direction');
      await t.pump();
      await toucherM14(t, find.widgetWithText(BoutonSigh, 'Enregistrer').last);
      dso = m.collection('objectifsPilotage').actives.firstWhere((o) => o['id'] == 'dso');
      expect(dso['cible'], 40);
      expect(dso['aValider'], false, reason: 'la famille qui enregistre VALIDE du même geste');
      expect(dso['valideLe'], isNotNull);
      expect(dso['motifCorrection'], 'Cible revue avec la Direction');
      final j = m.collection('audit').toutes.first;
      expect([j['action'], j['reference']], ['Validation', 'dso']);
      expect(find.text('À valider'), findsNWidgets(7));
    });
    casM14('lot L1 : hors famille, corriger une cible ARRÊTÉE la remet « à valider » (le comptable édite, il ne valide pas)', (t) async {
      final m = magasinComplet();
      // La cible est arrêtée par un geste de la famille, puis un profil hors famille la corrige.
      m.collection('objectifsPilotage').mettreAJour('dso', {'aValider': false, 'valideLe': '2026-10-29T10:00:00.000Z', 'validePar': 'TACHEDI Arialu', 'valideRole': 'Directrice Administrative'});
      await ouvrirM14(t, m, 'm12-tableau-decisionnel', role: 'comptable');
      await toucherM14(t, find.text('Objectifs & seuils'));
      expect(find.text('À valider'), findsNWidgets(7));
      await toucherM14(t, find.byTooltip('Modifier').first);
      await saisir(t, 'cible', '45');
      await toucherM14(t, find.byKey(const Key('pil:enregistrer-objectif')));
      final dso = m.collection('objectifsPilotage').actives.firstWhere((o) => o['id'] == 'dso');
      expect(dso['cible'], 45);
      expect(dso['aValider'], true);
      expect(dso['valideLe'], isNull);
      expect(find.text('À valider'), findsNWidgets(8));
    });
    casM14('sans le droit d’éditer, la commande « Modifier » est ABSENTE ; la consultation reste', (t) async {
      final m = magasinComplet();
      await ouvrirM14(t, m, 'm12-tableau-decisionnel', role: 'direction', donnees: donneesLectureSeule('direction', 'm12-tableau-decisionnel'));
      await toucherM14(t, find.text('Objectifs & seuils'));
      expect(find.byTooltip('Modifier'), findsNothing);
      expect(find.byTooltip('Consulter'), findsWidgets);
    });
    casM14('les compagnies au-delà du seuil, avec leur NOM, et le geste qui y mène', (t) async {
      await ouvrirM14(t, magasinComplet(), 'm12-tableau-decisionnel');
      expect(find.text('Compagnies au-delà du seuil d’ancienneté'), findsOneWidget);
      expect(find.text('OLEA ASSURANCE'), findsOneWidget);
      expect(find.text('295 j'), findsWidgets);
      expect(find.widgetWithText(BoutonSigh, 'Ouvrir les relances'), findsOneWidget);
    });
    casM14('la grille s’imprime avec ses cibles « à valider »', (t) async {
      await ouvrirM14(t, magasinComplet(), 'm12-tableau-decisionnel');
      await toucherM14(t, find.byKey(const Key('pil:imprimer-grille')));
      expect(find.text('Objectif fixé / réel atteint — arrêté au 30/10/2026'), findsOneWidget);
      expect(find.textContaining('(à valider)'), findsWidgets);
    });
  });

  group('dash-direction', () {
    casM14('le bandeau d’alertes, le premier regard et le BFR : 51 produits sous seuil, 13 échéances dépassées, BFR 305 jours de CA', (t) async {
      await ouvrirM14(t, magasinComplet(), 'dash-direction');
      expect(find.textContaining('51 produit(s) sous le seuil d’alerte'), findsOneWidget);
      // Q10 : le statut d'un lot se RECALCULE à la date de l'écran (30/10), il n'est plus lu tel qu'écrit à l'import — recompte indépendant : 42 périmés, 56 sous 90 jours.
      expect(find.text('42 lot(s) périmé(s) à retourner'), findsOneWidget);
      expect(find.text('56 lot(s) à péremption proche (FEFO)'), findsOneWidget);
      expect(find.textContaining('13 échéance(s) fiscale(s) dépassée(s) — engagent la clinique'), findsOneWidget);
      final b = bfrReel(magasinComplet());
      expect(find.text(money(b.bfr)), findsWidgets);
      expect(find.text('${nombre(b.bfrJours)} jours de CA'), findsOneWidget);
      expect(find.textContaining('5 indicateur(s) au-delà du seuil d’alerte'), findsOneWidget);
    });
    casM14('les variations « +8,4 % vs mois dernier » de la maquette étaient des constantes : elles ne sont pas portées (E1002)', (t) async {
      await ouvrirM14(t, magasinComplet(), 'dash-direction');
      expect(find.textContaining('vs mois dernier'), findsNothing);
    });
    casM14('aucune échéance en retard : le premier regard énonce une phrase', (t) async {
      final m = magasinComplet();
      for (final e in m.collection('echeancesFiscales').actives.toList()) {
        m.collection('echeancesFiscales').mettreAJour(e['id'], {'paye': true});
      }
      await ouvrirM14(t, m, 'dash-direction');
      expect(find.text('Aucune échéance fiscale en retard.'), findsOneWidget);
    });
    casM14('un composant du BFR non amorcé SE DIT (les dettes fournisseurs)', (t) async {
      final m = magasinComplet();
      archiverTout(m, 'facturesFournisseurs');
      await ouvrirM14(t, m, 'dash-direction');
      expect(find.textContaining('Calcul incomplet — les factures fournisseurs ne sont pas amorcés sur ce poste'), findsOneWidget);
    });
    casM14('le mode de paiement absent ne s’affiche plus « undefined » : les modes se lisent aux versements (E5500, ancien E1001)', (t) async {
      await ouvrirM14(t, magasinComplet(), 'dash-direction');
      expect(find.textContaining('undefined'), findsNothing);
    });
    casM14('le rapport de direction s’imprime avec le mois, les indicateurs et les deux signatures', (t) async {
      await ouvrirM14(t, magasinComplet(), 'dash-direction');
      await toucherM14(t, find.byKey(const Key('pil:rapport-direction')));
      expect(find.text('Rapport d’activité — Direction'), findsOneWidget);
      expect(find.text('Période : octobre 2026'), findsWidgets);
      expect(find.text('Masse salariale mensuelle'), findsOneWidget);
      expect(find.text(intituleSigne(magasinComplet(), PaiQualite.directeurMedical, 'Le Directeur Médical')), findsWidgets);
    });
    casM14('les liens du BFR mènent aux écrans de la Direction', (t) async {
      await ouvrirM14(t, magasinComplet(), 'dash-direction');
      await toucherM14(t, find.byKey(const Key('pil:tableau-decisionnel')));
      expect(find.text('Grille objectif / réel'), findsOneWidget);
    });
  });

  group('dash-admin', () {
    casM14('les quatre indicateurs de la maquette ; la journalisation compte 400 actions', (t) async {
      await ouvrirM14(t, magasinComplet(), 'dash-admin');
      expect(find.text('44'), findsWidgets);
      expect(find.text('400'), findsOneWidget);
      expect(find.text('Aucune action anonyme'), findsOneWidget);
      // Relevé du 07/12/2026 : la dernière sauvegarde n'est plus la constante de la maquette ; ce jeu n'en a aucune écrite par le poste.
      expect(find.text('02h00 — automatique'), findsNothing);
    });
    casM14('une tentative de connexion refusée est le signal vu en premier ; sans tentative, la phrase le dit', (t) async {
      await ouvrirM14(t, magasinComplet(), 'dash-admin');
      expect(find.text('Aucune tentative de connexion refusée.'), findsOneWidget);
      final m2 = magasinComplet();
      m2.collection('tentativesConnexion').inserer({'id': 'TC1'});
      m2.collection('tentativesConnexion').inserer({'id': 'TC2'});
      await ouvrirM14(t, m2, 'dash-admin');
      expect(find.textContaining('2 tentative(s) de connexion refusée(s) — à examiner'), findsOneWidget);
    });
    // 115 comptes depuis la validation du comptable (07/12/2026) : 521100, 571100 et 411120 rejoignent le plan.
    casM14('l’intégrité des référentiels est comptée : 210 patients, 184 produits, 48 analyses, 13 assureurs, 115 comptes', (t) async {
      await ouvrirM14(t, magasinComplet(), 'dash-admin');
      for (final v in ['210', '184', '48', '13', '115']) {
        expect(find.text(v), findsWidgets, reason: v);
      }
      expect(find.text('POSTE-LOCAL'), findsWidgets);
    });
  });

  group('dash-da : la caisse du jour et les cumuls', () {
    final da = cm(vecteurs()['da']);
    casM14('l’encaissé n’est pas le facturé : deux grandeurs, et la note le dit', (t) async {
      await ouvrirM14(t, magasinComplet(), 'dash-da');
      expect(find.text('Encaissé aujourd’hui'), findsOneWidget);
      expect(find.text('Facturé aujourd’hui'), findsOneWidget);
      expect(find.textContaining('Les confondre ferait prendre une créance pour de l’argent en caisse.'), findsOneWidget);
      expect(find.text('Aucun encaissement enregistré aujourd’hui.'), findsOneWidget);
    });
    casM14('une période SE NOMME : le jour, ses bornes calendaires, et la période précédente de même nature', (t) async {
      await ouvrirM14(t, magasinComplet(), 'dash-da');
      expect(find.text('Période retenue : journée du 30/10/2026 — du 30/10/2026 au 30/10/2026. Comparée à journée du 29/10/2026 (du 29/10/2026 au 29/10/2026).'), findsOneWidget);
      expect(find.text('pas de base de comparaison'), findsWidgets);
    });
    casM14('choisir juin 2026 : les chiffres de la maquette, et la variation sur mai', (t) async {
      await ouvrirM14(t, magasinComplet(), 'dash-da');
      await toucherM14(t, find.text('Mois'));
      await choisirM14(t, 'p', 'Juin 2026');
      final u = cm(cm(cm(da['onglets'])['mois'])['unites'])['5'];
      expect(ft(cm(u)['note']), findsOneWidget);
      final premiere = ((cm(u)['tables'] as List).first as Map)['lignes'] as List;
      final ligne = (premiere.first as List).map(nt).toList();
      expect(find.text(ligne[0]), findsWidgets);
      expect(ft(ligne[1]), findsWidgets, reason: 'Chiffre d’affaires facturé de juin');
      expect(ft(ligne[3]), findsWidgets, reason: 'variation sur mai');
    });
    casM14('l’analyse libre : une plage nommée donne les pièces émises, le facturé, l’encaissé et les dépenses', (t) async {
      await ouvrirM14(t, magasinComplet(), 'dash-da');
      expect(find.text('Pièces émises sur la plage'), findsNothing);
      await poserChamp(t, 'du', '2026-09-01');
      await poserChamp(t, 'au', '2026-09-30');
      expect(find.text('Pièces émises sur la plage'), findsOneWidget);
      final k = kp(cm(cm(da['plage'])['sept'])['kpis']);
      expect(ft(k[3][1]), findsWidgets, reason: 'Dépenses de la plage');
    });
    casM14('le BFR est posé avant la caisse du jour, avec son renvoi', (t) async {
      await ouvrirM14(t, magasinComplet(), 'dash-da');
      expect(find.text('Trésorerie & besoin en fonds de roulement'), findsOneWidget);
      expect(find.text(money(bfrReel(magasinComplet()).bfr)), findsWidgets);
      expect(find.byKey(const Key('pil:detail-bfr')), findsOneWidget);
    });
  });

  group('dash-croise : une source, deux axes, une mesure, une période', () {
    final cr = cm(vecteurs()['croise']);
    casM14('par défaut (30 derniers jours) le jeu ne porte rien : l’écran le dit et propose d’élargir', (t) async {
      await ouvrirM14(t, magasinComplet(), 'dash-croise');
      expect(find.text('Aucune donnée sur la période choisie.'), findsOneWidget);
      expect(find.text('0 × 0'), findsOneWidget);
      expect(find.text('30 derniers jours'), findsWidgets);
    });
    casM14('« Tout l’historique » : 282 consultations croisées mois × médecin, le tableau et son TOTAL calculés', (t) async {
      await ouvrirM14(t, magasinComplet(), 'dash-croise');
      await choisirM14(t, 'periode', 'Tout l’historique');
      final d = cm(cm(cm(cr['sources'])['consultations'])['toutDefaut']);
      expect(ft(kp(d['kpis'])[3][1]), findsOneWidget);
      expect(find.text('282'), findsWidgets);
      expect(find.text('Nombre de consultations — Mois × Médecin'), findsOneWidget);
      expect(find.text('juillet 2026'), findsOneWidget);
      expect(find.text('Les douze premières valeurs — Mois'), findsOneWidget);
    });
    casM14('changer de source change les axes proposés et la mesure : Facturation → montant en FCFA', (t) async {
      await ouvrirM14(t, magasinComplet(), 'dash-croise');
      await choisirM14(t, 'periode', 'Tout l’historique');
      await choisirM14(t, 'source', 'Facturation');
      expect(find.text('Nombre de factures'), findsWidgets);
      await choisirM14(t, 'mesure', 'Montant total');
      final r = cm(cm(cm(cr['sources'])['factures'])['mesuresLues'])['montant'];
      expect(ft(kp(cm(r)['kpis'])[2][1]), findsWidgets, reason: 'Montant total');
    });
    casM14('un effectif ne s’additionne pas avec un montant : la mesure est déclarée par la source (Patients : un seul choix)', (t) async {
      await ouvrirM14(t, magasinComplet(), 'dash-croise');
      await choisirM14(t, 'source', 'Patients');
      expect(find.text('Nombre de patients'), findsWidgets);
      expect(find.text('Montant'), findsNothing);
    });
  });
}
