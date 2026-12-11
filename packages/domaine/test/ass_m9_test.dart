// M9 — assurances, créances & relances : les règles du domaine REJOUÉES sur ce que les écrans réels de la maquette ont affiché
// (vecteurs engendrés par `prototype_html/build/vecteurs-m9.js`, piloté dans Chrome, horloge au 16/08/2026 midi). Le JEU lu ici est celui du poste.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'aide_rangs.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';
import 'outils/bareme_reference.dart';

typedef M = Map<String, Object?>;

const jeu = '../../apps/poste/test/fixtures/jeu_reference';
List<M> charger(String nom) =>
    liste(jsonDecode(File('$jeu/$nom.json').readAsStringSync()));

M m(Object? x) => (x as Map).cast<String, Object?>();
List<M> lm(Object? x) => liste(x);
/// `texte()` du pilote normalise TOUTE espace (U+202F, U+00A0 comprises) : on compare donc après la même normalisation.
String sp(String s) => s.replaceAll('\u202f', ' ').replaceAll('\u00a0', ' ');
String mo(Object? v) => sp(money(v));
String nb(Object? v) => sp(nombre(v));
String pc(Object? v) => sp(pourcent(v));
String f0(num v) => sp(money(v, avecDevise: false));
List<String> cellules(Object? ligne) =>
    [for (final c in (m(ligne)['cellules'] as List)) '$c'];

void main() {
  sousLeSigleDeLaMaquette();
  final v = lireVecteurs('ass_m9');
  final ecrans = m(v['ecrans']);
  final auj = DateTime.parse('${v['aujInstant']}');
  final jour = '${v['auj']}';
  final assureurs = charger('assureurs');
  final patients = charger('patients');
  final factures = charger('factures');
  final couvertures = charger('couverturesAssurance');
  final souscripteurs = charger('souscripteurs');
  final fa = assFacturesAssurance(factures);
  final assures = assAssures(patients);
  bool valide(M p) => carteValide(p, couvertures, jour);

  M ecran(String id) => m(ecrans[id]);
  List<M> lignesTable(M e, [int i = 0]) => lm(m((e['tables'] as List)[i])['lignes']);

  test('l’horloge des vecteurs est celle du banc (16/08/2026 midi)', () {
    expect(jour, '2026-08-16');
    expect(auj.hour, 12);
  });

  group('m9-dashboard', () {
    test('les huit indicateurs = ceux de l’écran réel', () {
      final k = assKpisDashboard(
          assureurs: assureurs,
          patients: patients,
          factures: factures,
          carteValide: valide);
      final lus = [for (final x in lm(ecran('m9-dashboard')['kpis'])) '${x['valeur']}'];
      expect(lus, [
        nb(k.compagnies),
        nb(k.assures),
        nb(k.valides),
        nb(k.expirees),
        nb(k.facturesAssurance),
        mo(k.creances),
        mo(k.creances),
        pc(k.tauxMoyen),
      ]);
    });

    test('le classement des créances par compagnie est décroissant et sans zéro',
        () {
      final texte = '${ecran('m9-dashboard')['texte']}';
      final ordre = [
        for (final a in assureurs)
          (a['code'], assCreance(fa, '${a['code']}'))
      ]..sort((a, b) => b.$2.compareTo(a.$2));
      final attendu = [
        for (final x in ordre)
          if (x.$2 > 0) '${x.$1} ${f0(x.$2)}'
      ];
      var pos = texte.indexOf('Créances par compagnie');
      expect(pos, greaterThan(-1));
      for (final s in attendu) {
        final p = texte.indexOf(s, pos);
        expect(p, greaterThan(-1), reason: s);
        pos = p;
      }
    });
  });

  group('m9-compagnies', () {
    final e = ecran('m9-compagnies');
    test('KPI, assurés et créances par ligne', () {
      expect([for (final x in lm(e['kpis'])) '${x['valeur']}'], [
        nb(assureurs.length),
        nb(assureurs.where((a) => assConvention(a) == 'Signée').length),
        nb(assures.length),
        mo(assureurs.fold<double>(
            0, (a, x) => a + assCreance(fa, '${x['code']}'))),
      ]);
      for (final l in lignesTable(e)) {
        final c = cellules(l);
        final code = c[2];
        expect(c[7], nb(assures.where((p) => p['assureur'] == code).length));
        final cr = assCreance(fa, code);
        expect(c[8], cr > 0 ? f0(cr) : '—', reason: code);
      }
    });

    test('les cinq filtres avancés = les listes de l’écran', () {
      final res = m(e['filtresResultats']);
      expect(res.length, [for (final f in lm(e['filtres'])) (f['options'] as List).length - 1].fold<int>(0, (a, b) => a + b));
      res.forEach((cle, attendu) {
        final p = cle.split('|');
        final nom = switch (p[0]) {
          'Convention' => 'convention',
          'Créances' => 'creanceEtat',
          'Ancienneté de la dette' => 'anciennete',
          'Portefeuille d’assurés' => 'portefeuille',
          _ => 'carte',
        };
        final obtenu = [
          for (final a in assureurs)
            if (assFiltreCompagnie(nom, p[1], a,
                assures: assures,
                facturesAssurance: fa,
                carteValide: valide,
                auj: auj))
              '${a['n']}'
        ];
        expect(obtenu, [for (final x in attendu as List) '$x'], reason: cle);
      });
    });

    test('la création met les champs saisis et rien d’autre', () {
      final c = lm(m(m(e['creation'])['inserts'])['assureurs']).single;
      expect(c['code'], 'TST');
      expect(c['convention'], 'Suspendue');
      expect(c['statut'], 'actif');
      expect(e['formulaire'], [
        'Code *',
        'Raison sociale *',
        'Adresse électronique',
        'État de la convention',
        'Personne de contact',
        'Observations'
      ]);
    });
  });

  group('m9-assures', () {
    final e = ecran('m9-assures');
    test('KPI : assurés, valides, expirées, taux moyen', () {
      final exp = assures.where((p) => !valide(p)).length;
      expect([for (final x in lm(e['kpis'])) '${x['valeur']}'], [
        nb(assures.length),
        nb(assures.length - exp),
        nb(exp),
        pc(assSomme(assures, 'tauxPriseEnCharge') / assures.length),
      ]);
    });

    test('filtres : validité, compagnie, catégorie (première page de 15)', () {
      List<String> codes(Iterable<M> r) => [for (final p in r.take(15)) '${p['code']}'];
      final res = m(e['filtresResultats']);
      List<String> lus(String k) => [for (final x in res[k] as List) '$x'];
      expect(lus('Validité de la carte|valide'), codes(assures.where(valide)));
      expect(lus('Validité de la carte|expiree'), codes(assures.where((p) => !valide(p))));
      expect(lus('Compagnie|NSIA'), codes(assures.where((p) => p['assureur'] == 'NSIA')));
      for (final c in ['entreprise', 'particulier', 'personnel']) {
        expect(lus('Catégorie|$c'),
            codes(assures.where((p) => p['categorieAssurance'] == c)));
      }
    });

    test('la colonne « Validité » : Expirée / Expire dans N j / Valide', () {
      for (final l in lignesTable(e)) {
        final c = cellules(l);
        final p = assures.firstWhere((x) => x['code'] == c[0]);
        expect(c[8], assValidite(p, valide: valide(p), auj: auj), reason: c[0]);
      }
    });

    test('les vérifications citent le bon verdict et la bonne attestation', () {
      final ver = m(e['verifications']);
      for (final k in ['valide', 'expiree']) {
        final x = m(ver[k]);
        final p = assures.firstWhere((q) => q['code'] == x['code']);
        expect(valide(p), k == 'valide');
        final t = '${x['texte']}';
        expect(t, contains(k == 'valide' ? 'Carte valide — prise en charge applicable' : 'Carte expirée — prise en charge refusée'));
        final pc = m(x['piece']);
        final lignes = m((pc['tables'] as List).first)['lignes'] as List;
        expect((lignes.last as List).last, k == 'valide' ? 'CARTE VALIDE' : 'CARTE EXPIRÉE');
      }
    });

    for (final c in lm(v['changements'])) {
      test('couverture datée — ${c['nom']}', () {
        final entree = m(c['entree']);
        final patient = m(entree['patient']);
        final hist = lm(entree['historique']);
        final r = assChangerCouverture(patient, hist, m(entree['v']), auj);
        final sortie = m(c['sortie']);
        expect(r.ok, sortie['ok']);
        expect(r.motif, sortie['motif']);
        if (!r.ok) return;
        final inserts = lm(m(m(c['ecart'])['inserts'])['couverturesAssurance']);
        if (inserts.isNotEmpty) {
          final neuve = inserts.firstWhere((x) => x['motif'] != 'Couverture reprise du dossier à la première mise à jour');
          for (final k in ['assureur', 'numeroPolice', 'tauxPriseEnCharge', 'carteExpiration', 'debut', 'fin', 'motif', 'patientId']) {
            expect(r.nouvelle![k], neuve[k], reason: k);
          }
          final reprises = inserts.where((x) => x['motif'] == 'Couverture reprise du dossier à la première mise à jour');
          expect(r.reprise != null, reprises.isNotEmpty);
          if (r.reprise != null) {
            expect(r.reprise!['fin'], reprises.single['fin']);
            expect(r.reprise!['assureur'], reprises.single['assureur']);
            expect(r.reprise!['debut'], isNull);
          }
        }
        final patch = lm(m(m(c['ecart'])['modifs'])['patients'] ?? const []);
        final apres = c['patientApres'];
        if (apres != null) {
          final maj = {...patient, ...r.majPatient!};
          for (final k in r.majPatient!.keys) {
            final attendu = (apres as Map)[k];
            final a = maj[k];
            expect(a == null || a == 0 ? null : a, attendu == null || attendu == 0 ? null : attendu, reason: k);
          }
          expect(patch.length <= 1, isTrue);
        }
        if (c['historiqueApres'] != null) {
          // bascule datée du mois prochain : la fiche garde la couverture en force AUJOURD'HUI
          expect(r.majPatient!['numeroPolice'], isNot('NSIA/2026/0002'));
        }
      });
    }
  });

  group('m9-conventions', () {
    final e = ecran('m9-conventions');
    test('KPI avant toute saisie : le jeu ne porte aucune grille', () {
      final k = [for (final x in lm(e['kpis'])) '${x['valeur']}'];
      expect(k, ['9', '0', '9', '0']);
      expect(charger('garanties'), isEmpty);
      expect(souscripteurs.length, 9);
    });

    test('filtres des souscripteurs', () {
      final res = m(e['filtresResultats']);
      List<String> noms(Iterable<M> r) => [
            for (final s in r) '${s['nom']} ${s['police']}'
          ]..sort();
      for (final c in ['entreprise', 'particulier', 'personnel']) {
        expect(([for (final x in res['Catégorie|$c'] as List) '$x']..sort()),
            noms(souscripteurs.where((s) => s['categorie'] == c)));
      }
      expect(res['Convention|oui'], isEmpty);
      expect(([for (final x in res['Convention|non'] as List) '$x']..sort()), noms(souscripteurs));
    });

    test('saisie du barème : 20 garanties ajustées, convention marquée saisie', () {
      final s = souscripteurs.firstWhere((x) => x['id'] == 'SOU006');
      final taux = List<Object?>.filled(20, null)..[0] = '75';
      final plafonds = List<Object?>.generate(20, (i) => baremeDuJeu().garanties[i]['plafond'])
        ..[0] = '6000'
        ..[1] = '';
      final g = assGarantiesDepuisBareme(s, bareme: baremeDuJeu(), taux: taux, plafonds: plafonds);
      final posees = lm(m(m(m(e['saisieBareme'])['ecart'])['inserts'])['garanties']);
      expect(g.length, 20);
      expect(posees.length, 20);
      // la maquette insère en tête : la dernière du barème est lue en premier
      final parCode = {for (final x in posees) x['code']: x};
      for (final x in g) {
        final p = m(parCode[x['code']]);
        for (final k in ['souscripteurId', 'assureur', 'libelle', 'categorie', 'taux', 'plafond', 'unitePlafond', 'zone', 'source']) {
          expect(x[k], p[k], reason: '${x['code']}.$k');
        }
      }
      final patch = lm(m(m(m(e['saisieBareme'])['ecart'])['modifs'])['souscripteurs']).single['patch'] as Map;
      final c = assConventionSaisie(baremeDuJeu());
      for (final k in patch.keys) {
        expect(c[k], patch[k], reason: k);
      }
    });

    test('création d’un souscripteur : nom de la compagnie, listes vides, provenance', () {
      final cr = m(v['souscripteurCreation']);
      final fiche = lm(m(m(cr['ecart'])['inserts'])['souscripteurs']).single;
      final r = assSouscripteurDepuis({
        'nom': 'Employeur de test',
        'assureur': 'NSIA',
        'police': 'NSIA/2026/7777',
        'categorie': 'particulier',
        'effectif': 12,
        'contact': 'Mme Test',
        'dateDebut': '2026-08-01',
        'dateFin': ''
      }, assureurs);
      for (final k in ['assureurNom', 'actesExclus', 'produitsExclus', 'accordPrealable', 'source', 'nom', 'police']) {
        expect(r[k], fiche[k], reason: k);
      }
    });

    test('simulateur : la répartition ligne par ligne = celle de l’écran', () {
      final sous = [for (final s in souscripteurs) s['id'] == 'SOU006' ? {...s, ...m(e['souscripteurApres'])} : s];
      final garanties = lm(e['garantiesPosees']);
      final sims = lm(e['simulations']);
      expect(sims, isNotEmpty);
      for (final s in sims) {
        final p = m(s['patient']);
        final r = repartir(
            patient: p,
            lignes: [for (final l in assLignesSimulateur) {...l}],
            date: jour,
            couvertures: couvertures,
            souscripteurs: sous,
            garanties: garanties);
        final tableau = ((s['tables'] as List).last as List).map((l) => [for (final c in l as List) '$c']).toList();
        expect(tableau.length, 5);
        for (var i = 0; i < 5; i++) {
          final l = r.lignes[i];
          expect(tableau[i][0], l['libelle']);
          expect(tableau[i][1], f0(l['montant'] as num));
          expect(tableau[i][2], f0(l['partAssureur'] as num), reason: '${p['code']} ${l['libelle']}');
          expect(tableau[i][3], f0(l['partPatient'] as num));
          expect(tableau[i][4], sp('${l['motif']}'));
        }
        final t = '${s['texte']}';
        expect(t, contains('Part assureur ${mo(r.partAssureur)}'));
        expect(t, contains('Part patient ${mo(r.partPatient)}'));
        expect(t, contains(r.grilleSaisie ? 'Convention saisie' : 'Convention à collecter'));
      }
    });

    test('libellés : unités de plafond et catégories de garantie', () {
      expect(assLibelleUnite('personne_2ans'), 'par personne, tous les deux ans');
      expect(assLibelleCategorie('maternite'), 'Maternité et accouchements');
      expect(assCategoriesGarantie.length, 17, reason: 'la catégorie « consommable » est distincte (Direction, 23/11/2026)');
      expect(assLibelleCategorie('consommable'), 'Consommables et petit matériel');
    });
  });

  group('m9-prises-en-charge', () {
    final e = ecran('m9-prises-en-charge');
    test('KPI : prises en charge, total, part assureurs, part patients', () {
      expect([for (final x in lm(e['kpis'])) '${x['valeur']}'], [
        nb(fa.length),
        mo(assSomme(fa, 'montantTTC')),
        mo(assSomme(fa, 'partAssurance')),
        mo(assSomme(fa, 'partPatient')),
      ]);
    });

    test('niveau totale / partielle : même tri (date décroissante) et mêmes pièces', () {
      final tri = trierPar<M>(fa, (f) => f['date'], descendant: true);
      final res = m(e['filtresResultats']);
      for (final k in ['totale', 'partielle']) {
        final attendu = tri.where((f) => assNiveau(f, k)).take(3).map((f) => f['numero']).toList();
        final lus = [for (final l in (m(res['Niveau de prise en charge|$k'])['premieres'] as List)) '${(l as List).first}'];
        expect(lus, attendu, reason: k);
      }
    });

    test('la correction d’une prise en charge change les parts et le taux, rien d’autre', () {
      final mod = m(e['modification']);
      final patch = lm(m(m(mod['ecart'])['modifs'])['factures']).single['patch'] as Map;
      expect(patch.keys.toSet(), {'tauxPriseEnCharge', 'partAssurance', 'partPatient', 'observations'});
    });
  });

  group('m9-factures-assureur', () {
    final e = ecran('m9-factures-assureur');
    for (final c in lm(e['cas'])) {
      final code = '${c['assureur']}';
      final mois = c['mois'] as int;
      test('$code / mois ${mois + 1} : relevé par souscripteur, écarts, numéro de facture', () {
        final g = assReleveSouscripteurs(
            facturesAssurance: fa,
            patients: patients,
            souscripteurs: souscripteurs,
            code: code,
            mois: mois,
            annee: 2026);
        final vue = m(c['vue']);
        final k = [for (final x in lm(vue['kpis'])) '${x['valeur']}'];
        expect(k, [
          nb(g.length),
          nb(g.fold<int>(0, (a, x) => a + x.patients.length)),
          mo(g.fold<double>(0, (a, x) => a + x.total)),
          mo(g.fold<double>(0, (a, x) => a + x.assureur)),
        ]);
        if (g.isEmpty) {
          expect('${vue['texte']}', contains('Aucune prestation assurée pour cette compagnie sur le mois choisi.'));
          return;
        }
        // relevé : une ligne par patient, montants lus par NOM de colonne
        final lignes = lignesTable(vue);
        final aplat = [for (final x in g) ...x.patients];
        expect(lignes.length, aplat.length);
        String mt(double x) => x != 0 ? f0(x) : '—';
        for (var i = 0; i < aplat.length; i++) {
          final cel = cellules(lignes[i]);
          final p = aplat[i];
          expect(cel[0], p.patientCode);
          expect(cel[1], '${p.patient}');
          expect(cel[3], mt(p.consultation));
          expect(cel[4], mt(p.analyse));
          expect(cel[5], mt(p.soin));
          expect(cel[6], f0(p.total));
          expect(cel[7], mt(p.assure));
          expect(cel[8], f0(p.assureur));
        }
        final ecarts = assEcartsReleve(g);
        final facture = m(c['facture']);
        expect('${facture['texte']}',
            ecarts.isEmpty ? contains('Relevé et facture se recoupent') : contains('en écart'));
        final pieces = m(c['pieces']);
        expect('${m(pieces['facture'])['sousTitre']}',
            startsWith(assNumeroFactureMensuelle(g.length, mois, 2026)));
        final pied = [for (final x in (m((m(pieces['releve'])['tables'] as List).last)['pied'] as List)) '$x'];
        expect(pied.last, f0(g.fold<double>(0, (a, x) => a + x.assureur)));
      });
    }
  });

  group('m9-facture-mere', () {
    final e = ecran('m9-facture-mere');
    final base = DateTime(auj.year, auj.month, auj.day);
    String depuis(String per) {
      final jours = assPeriodesMere.firstWhere((p) => p.$1 == per).$3;
      return iso(DateTime.fromMillisecondsSinceEpoch(auj.millisecondsSinceEpoch)
          .subtract(Duration(days: jours)));
    }

    test('52 situations (13 compagnies x 4 périodicités) : KPI et rapprochement', () {
      final grille = lm(e['grille']);
      expect(grille.length, 52);
      for (final g in grille) {
        final code = '${g['assureur']}';
        final nom = assNomAssureur(code, assureurs);
        final filles = assFillesMere(factures, code, nom, depuis('${g['periode']}'));
        final rap = assRapprocher(filles);
        final kp = [for (final x in lm(g['kpis'])) '${x['valeur']}'];
        expect(kp, [
          nb(filles.length),
          nb(rap.nbFactures),
          mo(rap.totalFilles),
          rap.vide ? 'Aucune pièce' : (rap.concorde ? 'Concordant' : '${nb(rap.ecarts.length)} écart(s)'),
        ], reason: '$code ${g['periode']}');
        // la commande d'émission n'est offerte que si le rapprochement concorde
        expect((g['boutons'] as List).contains('Émettre la facture mère'), rap.concorde && filles.isNotEmpty, reason: '$code ${g['periode']}');
      }
      expect(base.year, 2026);
    });

    test('émission : la fiche écrite = celle de l’écran (numéros des filles figés, contrôle des trois totaux)', () {
      final em = m(e['emission']);
      final attendu = lm(m(m(em['ecart'])['inserts'])['facturesMere']).single;
      final code = '${em['assureur']}';
      final nom = assNomAssureur(code, assureurs);
      final filles = assFillesMere(factures, code, nom, depuis('${em['periode']}'));
      final rap = assRapprocher(filles);
      final fiche = assEmettreMere(
          code: code,
          nom: nom,
          periode: '${em['periode']}',
          filles: filles,
          rap: rap,
          depuis: depuis('${em['periode']}'),
          auj: DateTime(2026, 8, 16),
          existantes: piecesAuRang('assurances.factures-meres', charger('facturesMere').length),
          emisePar: 'BICHIASI Cezoune Sichovian');
      for (final k in attendu.keys) {
        if (k == 'id' || k == 'statut') continue;
        expect(fiche[k], attendu[k], reason: k);
      }
    });

    test('règlement (B5, E501 levé) : les règlements S\'ADDITIONNENT, la pièce est soldée à zéro, une écriture 521 / 411 par règlement', () {
      final em = lm(m(m(m(e['emission'])['ecart'])['inserts'])['facturesMere']).single;
      const cles = ['etat', 'montantRegle', 'reliquat', 'dateReglement', 'referenceReglement'];
      final p = m(lm(m(m(m(e['reglementPartiel'])['ecart'])['modifs'])['facturesMere']).single['patch']);
      // ÉCART VOULU (référentiel SYSCOHADA, 07/12/2026) : la maquette crédite l'ancien compte de la part assurée (411110) ; le rejeu le lui passe, le défaut est vérifié ailleurs.
      final r1 = assReglerMere(em, date: '2026-08-20', montant: 1000, reference: 'VIR-001', compteCreance: compteClientsAssurance);
      for (final k in cles.where(p.containsKey)) {
        expect(r1.patch[k], p[k], reason: k);
      }
      expect(r1.solde, isFalse);
      final ecr1 = lm(m(m(m(e['reglementPartiel'])['ecart'])['inserts'])['ecritures']);
      expect(ecr1.length, 2);
      // Comptes validés par le comptable (07/12/2026) : la banque des vecteurs (521000) est la banque en vigueur (521100).
      expect([for (final x in r1.ecritures) '${x['compte']}'].toSet(), {for (final x in ecr1) x['compte'] == '521000' ? cpaCompteBanqueRemiseGraine : '${x['compte']}'});
      // Le second règlement s'AJOUTE au premier : 1 000 + (réclamé - 1 000) solde la pièce.
      final s2 = m(lm(m(m(m(e['reglementSolde'])['ecart'])['modifs'])['facturesMere']).single['patch']);
      final mere1 = {...em, ...r1.patch};
      final r2 = assReglerMere(mere1,
          date: '2026-08-20',
          montant: (em['montantReclame'] as num) - 1000,
          reference: 'VIR-002');
      for (final k in cles.where(s2.containsKey)) {
        expect(r2.patch[k], s2[k], reason: k);
      }
      expect(r2.patch['etat'], 'reglee', reason: 'E501 levé : 1 000 puis le solde soldent la pièce');
      expect(r2.patch['reliquat'], 0);
      expect((r2.patch['reglements'] as List).length, 2);
      expect(assTotalRegle({...mere1, ...r2.patch}), em['montantReclame']);
    });

    test('le moteur des règlements cumulatifs rejoue les ${lm(e['moteurReglements']).length} situations de la maquette', () {
      final seq = lm(e['moteurReglements']);
      expect(seq.length, greaterThanOrEqualTo(13));
      // Deux mères de 30 140 posées par le vecteur : la 2e commence à la situation « plafond ».
      AssFiche mere = {'id': 'M1', 'numero': 'FM-2026-9001', 'compagnie': 'TEST Compagnie', 'montantReclame': 30140, 'etat': 'transmise'};
      // Le journal du jeu portait déjà des écritures de banque : la série annuelle repart de la première numérotation observée.
      final premier = '${lm(seq.firstWhere((c) => lm(c['ecritures']).isNotEmpty)['ecritures']).first['numero']}';
      final rang0 = int.parse(premier.substring(premier.length - 5)) - 1;
      final ecritures = <AssFiche>[
        {'numero': 'BQ-${premier.substring(3, 7)}-${rang0.toString().padLeft(5, '0')}'}
      ];
      for (final c in seq) {
        if ('${c['nom']}'.startsWith('plafond : jamais')) {
          mere = {'id': 'M2', 'numero': 'FM-2026-9002', 'compagnie': 'TEST Compagnie', 'montantReclame': 30140, 'etat': 'transmise'};
        }
        final params = m(c['params']);
        final erreur = c['erreur'];
        try {
          final r = assReglerMere(mere,
              date: '${params['date']}',
              montant: params['montant'] as num,
              reference: '${params['reference']}',
              ecritures: ecritures,
              // Écart voulu (référentiel SYSCOHADA, 07/12/2026) : le rejeu de la maquette garde l'ancien compte de la part assurée.
              compteCreance: compteClientsAssurance);
          expect(erreur, isNull, reason: '${c['nom']} : la maquette a refusé');
          mere = {...mere, ...r.patch};
          ecritures.addAll(r.ecritures);
          final fiche = m(c['fiche']);
          for (final k in ['etat', 'montantRegle', 'reliquat', 'dateReglement', 'referenceReglement']) {
            expect(mere[k], fiche[k], reason: '${c['nom']} : $k');
          }
          // Les lignes de règlement : date, montant, référence et numéro d'écriture.
          final att = lm(fiche['reglements']);
          final obt = assReglementsDe(mere);
          expect(obt.length, att.length, reason: '${c['nom']} : lignes');
          for (var i = 0; i < att.length; i++) {
            for (final k in ['date', 'montant', 'reference', 'numeroEcriture']) {
              expect(obt[i][k], att[i][k], reason: '${c['nom']} : règlement $i $k');
            }
          }
          // Deux écritures plates, équilibrées (RG-10), mêmes comptes, mêmes numéros et libellés que la maquette.
          // L'ordre de lecture du magasin (insertion en tête) n'est pas une règle comptable : comparées par compte.
          // Comptes validés par le comptable (07/12/2026) : la banque des vecteurs (521000) est la banque en vigueur (521100).
          final ae = [
            for (final x in lm(c['ecritures'])) {...x, if (x['compte'] == '521000') 'compte': cpaCompteBanqueRemiseGraine}
          ]..sort((a, b) => '${a['compte']}'.compareTo('${b['compte']}'));
          final oe = [...r.ecritures]..sort((a, b) => '${a['compte']}'.compareTo('${b['compte']}'));
          expect(oe.length, ae.length);
          for (var i = 0; i < ae.length; i++) {
            for (final k in ['numero', 'date', 'journal', 'journalLibelle', 'libelle', 'pieceNumero', 'origine', 'statut', 'compte', 'compteLibelle', 'debit', 'credit']) {
              final x = ae[i][k], y = oe[i][k];
              expect(x is num ? (y as num).toDouble() : y, x is num ? x.toDouble() : x, reason: '${c['nom']} : écriture $i $k');
            }
          }
          expect(r.ecritures.fold<double>(0, (t, x) => t + (x['debit']! as num)),
              r.ecritures.fold<double>(0, (t, x) => t + (x['credit']! as num)));
          expect(r.solde, c['solde']);
        } on RefusReglementMere catch (r) {
          expect(r.motif, erreur, reason: '${c['nom']} : le refus doit être celui de la maquette');
        }
      }
    });
  });

  group('m9-historique', () {
    final e = ecran('m9-historique');
    test('plage par défaut : 180 jours jusqu’à aujourd’hui', () {
      final d = [for (final x in e['dates'] as List) '$x'];
      expect(d, [iso(auj.subtract(const Duration(days: 180))), jour]);
    });
    for (final c in lm(e['cas'])) {
      test('${c['assureur'] == '' ? 'toutes' : c['assureur']} du ${c['du']} au ${c['au']}', () {
        final rows = assHistorique(
            facturesAssurance: fa,
            patients: patients,
            souscripteurs: souscripteurs,
            assureurs: assureurs,
            code: '${c['assureur']}',
            du: '${c['du']}',
            au: '${c['au']}');
        final k = [for (final x in lm(c['kpis'])) '${x['valeur']}'];
        expect(k, [
          nb(rows.length),
          nb({for (final r in rows) r['patientId']}.length),
          mo(assSomme(rows, 'montantTTC')),
          mo(assSomme(rows, 'partAssurance')),
        ]);
        final tri = trierPar<M>(rows, (r) => r['date'], descendant: true);
        final prem = (c['premieres'] as List).cast<List>();
        for (var i = 0; i < prem.length; i++) {
          expect(prem[i][1], tri[i]['numero']);
          expect(prem[i][6], f0(_num(tri[i]['montantTTC'])));
          expect(prem[i][7], f0(_num(tri[i]['partAssurance'])));
        }
      });
    }
  });

  group('m9-creances', () {
    final e = ecran('m9-creances');
    for (final c in lm(e['cas'])) {
      test('filtres du ${c['du']} au ${c['au']} / ${c['comp']} / ${c['anc']} / ${c['seuil']}', () {
        final rows = assBalanceAgee(
            assureurs: assureurs,
            facturesAssurance: fa,
            auj: auj,
            du: '${c['du']}',
            au: '${c['au']}',
            compagnie: '${c['comp']}',
            anciennete: '${c['anc']}',
            seuil: c['seuil'] == '' ? 0 : num.parse('${c['seuil']}'));
        expect([for (final x in lm(c['kpis'])) '${x['valeur']}'], [
          mo(rows.fold<double>(0, (a, x) => a + x.total)),
          mo(rows.fold<double>(0, (a, x) => a + x.tranche1)),
          mo(rows.fold<double>(0, (a, x) => a + x.tranche2)),
          mo(rows.fold<double>(0, (a, x) => a + x.tranche3)),
        ]);
        final tri = trierPar<AssLigneCreance>(rows, (r) => r.total, descendant: true);
        final lus = (c['lignes'] as List).cast<List>();
        expect(lus.length, tri.length);
        for (var i = 0; i < lus.length; i++) {
          expect([for (final x in lus[i]) '$x'], [
            tri[i].code,
            tri[i].nom,
            '${tri[i].nbFactures}',
            f0(tri[i].tranche1),
            f0(tri[i].tranche2),
            f0(tri[i].tranche3),
            f0(tri[i].total)
          ]);
        }
      });
    }

    test('les tranches : 30 j inclus, jusqu’à 90 j inclus ; une facture datée d’après aujourd’hui est « moins de 30 jours »', () {
      expect(assTrancheDe(-9), 'tranche1');
      expect(assTrancheDe(30), 'tranche1');
      expect(assTrancheDe(31), 'tranche2');
      expect(assTrancheDe(90), 'tranche2');
      expect(assTrancheDe(91), 'tranche3');
    });

    test('les tranches suivent les bornes RÉGLÉES : un changement de réglage change le classement et les libellés (assureurs)', () {
      // valeurs d'attente : les libellés d'avant, mot pour mot
      expect([for (final t in assTranchesDef()) t.libelle], ['Moins de 30 jours', 'De 30 à 90 jours', 'Au-delà de 90 jours']);
      expect([for (final t in assTranchesDef()) t.libelleKpi], ['Moins de 30 jours', '30 à 90 jours', 'Plus de 90 jours']);
      expect([for (final t in assTranchesDef()) t.libelleColonne], ['< 30 j', '30 – 90 j', '> 90 j']);
      // une version datée des deux bornes (45 et 120) : le même âge change de tranche, les libellés se recalculent
      final fiches = [
        for (final (c, v) in [(cleBalanceAgeeAssureurBorne1, 45), (cleBalanceAgeeAssureurBorne2, 120)])
          {'cle': c, 'famille': 'assurances', 'type': 'entier', 'valeur': v, 'defaut': c == cleBalanceAgeeAssureurBorne1 ? 30 : 90, 'dateEffet': '2026-01-01', 'version': 1, 'auteur': 'x'}
      ];
      final b = bornesBalanceAgeeAssureurA(fiches, '2026-06-01');
      expect((b.borne1, b.borne2), (45, 120));
      expect(assTrancheDe(40), 'tranche2', reason: 'avec les bornes d\'attente');
      expect(assTrancheDe(40, bornes: b), 'tranche1');
      expect(assTrancheDe(100, bornes: b), 'tranche2');
      expect(assTrancheDe(121, bornes: b), 'tranche3');
      expect([for (final t in assTranchesDef(b)) t.libelle], ['Moins de 45 jours', 'De 45 à 120 jours', 'Au-delà de 120 jours']);
      // avant la date d'effet, ou paire incohérente (première >= seconde), ou hors bornes : les valeurs d'attente ENSEMBLE
      expect(bornesBalanceAgeeAssureurA(fiches, '2025-12-31'), (borne1: 30, borne2: 90));
      expect(bornesBalanceAgeeAssureurDe(100, 50), (borne1: 30, borne2: 90));
      expect(bornesBalanceAgeeAssureurDe(0, 90), (borne1: 30, borne2: 90));
      expect(bornesBalanceAgeeAssureurDe(30, 800), (borne1: 30, borne2: 90));
    });
  });

  group('m9-relances', () {
    final e = ecran('m9-relances');
    test('référence suivante : le plus grand numéro du registre + 1 (E500)', () {
      expect(assReferenceRelance(const []), 'REL-0001');
      expect(assReferenceRelance([{'reference': 'REL-0007'}, {'reference': 'REL-0002'}, {'reference': 'autre'}]), 'REL-0008');
    });

    test('le montant proposé suit la créance de la compagnie choisie', () {
      final cas = lm(e['cas']);
      expect(cas[0]['montantDefaut'], '${assCreance(fa, 'AFR').toInt()}');
      expect(cas[0]['montantApresChoix'], '${assCreance(fa, 'NSIA').toInt()}');
      expect(cas[1]['montantApresChoix'], '${assCreance(fa, 'OLEA').toInt()}');
    });

    test('la lettre : relance ou mise en demeure, observations seulement si saisies', () {
      for (final c in lm(e['cas'])) {
        final fiche = lm(m(m(c['ecart'])['inserts'])['relances']).single;
        final piece = m(c['piece']);
        final lettre = sp(assLettreRelance(fiche).join(''));
        expect(piece['contenu'], lettre);
        expect(piece['titre'], fiche['niveau'] == 'Mise en demeure' ? 'Mise en demeure de payer' : 'Lettre de relance');
      }
      expect(assLettreRelance({'niveau': '1re relance', 'montant': 1, 'periode': 'x', 'observations': ''}).length, 4);
      expect(assLettreRelance({'niveau': '1re relance', 'montant': 1, 'periode': 'x', 'observations': 'note'}).length, 5);
    });

    test('indicateurs vivants après création, correction et archivage (corrigé dans la maquette)', () {
      final k = lm(e['kpisApres']);
      expect([for (final x in k) '${x['valeur']}'], ['3', '3', '0', '280 000 FCFA']);
    });
  });
}

num _num(Object? x) => x is num ? x : num.parse('$x');
