// LES REMISES ACCORDÉES (Direction, 08/12/2026, remplace « aucune remise » du 05/12/2026). Vecteurs : `test/vecteurs/remises.json` (répartition au prorata, remise de ligne avant ou
// après la cascade, remise globale sur la part assuré ou sur le total, refus nommés : geste, motif, auteur, bon du personnel, plafond en % et en montant). Ce fichier éprouve en
// plus : la pièce émise porte ses montants nets et sa trace ; la normalisation MECeF reçoit des lignes ENTIÈRES dont la somme est le total exact ; l'écriture d'encaissement
// porte la remise au compte des remises accordées et reste équilibrée (RG-10) ; le ticket dit la remise ; l'état des remises accordées.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

typedef F = Map<String, Object?>;

List<F> liste(Object? v) => [for (final x in (v ?? const []) as List) (x as Map).cast<String, Object?>()];

final patient = <String, Object?>{'id': 'P2', 'nom': 'ESSAI', 'prenom': 'Deux', 'code': 'ESSAI/2/26', 'assureur': 'BBB', 'souscripteurId': 'S2', 'carteExpiration': '2027-06-30'};
final souscripteurs = <F>[
  {'id': 'S2', 'nom': 'Souscripteur Deux', 'assureur': 'BBB', 'police': 'POL-2'},
];
final couvertures = <F>[
  {'id': 'COU-2', 'patientId': 'P2', 'assureur': 'BBB', 'souscripteurId': 'S2', 'carteExpiration': '2027-06-30', 'debut': '2026-01-01', 'fin': null},
];
final garanties = <F>[
  {'id': 'G9', 'souscripteurId': 'S2', 'assureur': 'BBB', 'categorie': 'analyse', 'libelle': 'Analyses', 'taux': 50, 'plafond': null},
];
const date = '2026-07-10';

List<F> lignesDe(F c) => [
      for (final l in liste(c['lignes']))
        ligneSaisie(
            nature: '${l['nature'] ?? 'analyse'}',
            designation: '${l['designation']}',
            quantite: l['quantite']! as num,
            prixUnitaire: l['prix']! as num,
            remise: l['remise']! as num,
            typeRemise: '${l['typeRemise']}',
            motifRemise: l['motif'] as String?)
    ];

/// La fiche compagnie BBB d'un vecteur de la remise conventionnelle (VD-03).
List<F> assureursDe(F c) => [
      if (c.containsKey('taux')) {'id': 'ASS-BBB', 'code': 'BBB', 'nom': 'BBB', 'statut': c['statutCompagnie'] ?? 'actif', 'tauxRemiseConvention': c['taux']},
    ];

ResultatEmission emettre(F c, {Map<String, Object?> trace = const {}}) => emettreFacture(
    assureurs: assureursDe(c),
    patient: patient,
    lignes: lignesDe(c),
    dateRepartition: date,
    dateFacture: date,
    type: 'externe',
    mode: 'especes',
    rangDebut: 0,
    couvertures: couvertures,
    souscripteurs: souscripteurs,
    garanties: garanties,
    remiseGlobale: c['remiseGlobale']! as num,
    assietteRemiseGlobale: '${c['assiette']}',
    ordreRemiseLigne: '${c['ordre']}',
    traceRemise: trace);

void main() {
  final doc = jsonDecode(File('test/vecteurs/remises.json').readAsStringSync()) as Map;

  group('la répartition au prorata (francs entiers, total exact)', () {
    for (final c in liste(doc['prorata'])) {
      test('${c['nom']}', () {
        final parts = repartirRemiseProrata(c['montant']! as int, [for (final p in c['poids']! as List) p as num]);
        expect(parts, c['attendu']);
      });
    }
  });

  group('la remise et la cascade de couverture', () {
    for (final c in liste(doc['emission'])) {
      test('${c['nom']}', () {
        final a = (c['attendu']! as Map).cast<String, Object?>();
        final t = totauxEmission(
            patient: patient,
            lignes: lignesDe(c),
            date: date,
            couvertures: couvertures,
            souscripteurs: souscripteurs,
            garanties: garanties,
            remiseGlobale: c['remiseGlobale']! as num,
            assietteRemiseGlobale: '${c['assiette']}',
            ordreRemiseLigne: '${c['ordre']}');
        expect(t.total, (a['total']! as num).toDouble(), reason: 'total net');
        expect(t.partAssureur, (a['partAssureur']! as num).toDouble(), reason: 'part assureur');
        expect(t.partPatient, (a['partPatient']! as num).toDouble(), reason: 'part assuré');
        expect(t.remises, (a['remises']! as num).toDouble(), reason: 'remises');
        expect(t.remiseGlobale, (a['remiseGlobale']! as num).toDouble(), reason: 'remise globale');
        final attendues = liste(a['lignes']);
        for (var i = 0; i < attendues.length; i++) {
          final l = t.repartition.lignes[i];
          expect(nombreOuZero(l['montant']), attendues[i]['montant'], reason: 'ligne $i : montant net');
          expect(nombreOuZero(l['partAssureur']), attendues[i]['partAssureur'], reason: 'ligne $i : part assureur');
          expect(nombreOuZero(l['partPatient']), attendues[i]['partPatient'], reason: 'ligne $i : part assuré');
          expect(nombreOuZero(l['partAssureur']) + nombreOuZero(l['partPatient']), nombreOuZero(l['montant']), reason: 'ligne $i : aucun franc perdu');
        }
        // La pièce émise porte les MÊMES montants nets (une ou deux pièces : la somme fait foi).
        final pieces = emettre(c).pieces;
        expect(pieces.fold<num>(0, (s, p) => s + nombreOuZero(p['montantTTC'])), a['total']);
        expect(pieces.fold<num>(0, (s, p) => s + nombreOuZero(p['montantRemises'])), a['remises']);
        expect(pieces.fold<num>(0, (s, p) => s + nombreOuZero(p['partAssurance'])), a['partAssureur']);
      });
    }

    test('sans remise, la répartition et la pièce ne changent pas (les pièces d’avant restent telles)', () {
      final c = <String, Object?>{
        'remiseGlobale': 0, 'assiette': 'part_assure', 'ordre': 'avant_cascade',
        'lignes': [{'designation': 'NFS', 'prix': 10000, 'quantite': 1, 'remise': 0, 'typeRemise': 'pct', 'motif': null}],
      };
      final p = emettre(c).pieces.single;
      expect(p['montantRemises'], 0);
      expect(p.containsKey('remiseGlobale'), isFalse);
      expect(p.containsKey(champRemiseMotif), isFalse);
      expect(((p['lignes'] as List).single as Map).containsKey('remiseGlobale'), isFalse);
    });
  });

  // VD-03 (Direction, 08/12/2026) : la remise conventionnelle de la fiche compagnie s'applique d'office sur la part de l'assureur.
  group('la remise conventionnelle (VD-03)', () {
    for (final c in liste(doc['convention'])) {
      test('${c['nom']}', () {
        final a = (c['attendu']! as Map).cast<String, Object?>();
        final t = totauxEmission(
            patient: patient,
            lignes: lignesDe(c),
            date: date,
            couvertures: couvertures,
            souscripteurs: souscripteurs,
            garanties: garanties,
            assureurs: assureursDe(c),
            remiseGlobale: c['remiseGlobale']! as num,
            assietteRemiseGlobale: '${c['assiette']}',
            ordreRemiseLigne: '${c['ordre']}');
        expect(t.total, (a['total']! as num).toDouble(), reason: 'total net');
        expect(t.partAssureur, (a['partAssureur']! as num).toDouble(), reason: 'part assureur');
        expect(t.partPatient, (a['partPatient']! as num).toDouble(), reason: 'part assuré');
        expect(t.remises, (a['remises']! as num).toDouble(), reason: 'remises accordées (hors convention)');
        expect(t.remiseConventionnelle, (a['remiseConventionnelle']! as num).toDouble(), reason: 'remise conventionnelle');
        final attendues = liste(a['lignes']);
        for (var i = 0; i < attendues.length; i++) {
          final l = t.repartition.lignes[i];
          expect(nombreOuZero(l['montant']), attendues[i]['montant'], reason: 'ligne $i : montant net');
          expect(nombreOuZero(l['partAssureur']), attendues[i]['partAssureur'], reason: 'ligne $i : part assureur');
          expect(nombreOuZero(l['partPatient']), attendues[i]['partPatient'], reason: 'ligne $i : part assuré');
          expect(nombreOuZero(l[champRemiseConventionnelle]), attendues[i]['remiseConventionnelle'], reason: 'ligne $i : remise conventionnelle');
        }
        // La pièce émise porte la remise conventionnelle, son taux et son libellé ; `montantRemises` la compte (709000).
        final pieces = emettre(c).pieces;
        expect(pieces.fold<num>(0, (s, p) => s + nombreOuZero(p['montantTTC'])), a['total']);
        expect(pieces.fold<num>(0, (s, p) => s + nombreOuZero(p['montantRemises'])), nombreOuZero(a['remises']) + nombreOuZero(a['remiseConventionnelle']));
        expect(pieces.fold<num>(0, (s, p) => s + nombreOuZero(p[champRemiseConventionnelle])), a['remiseConventionnelle']);
        for (final p in pieces.where((p) => nombreOuZero(p[champRemiseConventionnelle]) > 0)) {
          expect(p[champLibelleRemiseConventionnelle], startsWith('Remise conventionnelle '));
          expect(p[champLibelleRemiseConventionnelle], endsWith(' %'));
        }
      });
    }

    test('hors plafond : le contrôle des remises manuelles ne la voit pas (aucun geste, aucun motif, aucune validation)', () {
      final c = liste(doc['convention']).first;
      final ls = lignesDe(c);
      final r = refusRemiseALEmission(
          lignes: ls, remiseGlobale: 0, motifGlobal: '', brut: 10000, partAssureDisponible: 5000, auteur: '', role: 'caissier', gestes: DroitsGestes(fiches: const []), seuilPct: 0);
      expect(r, isNull);
    });

    test('libellé et lecture du taux', () {
      expect(libelleRemiseConventionnelle(5), 'Remise conventionnelle 5 %');
      expect(libelleRemiseConventionnelle(2.5), 'Remise conventionnelle 2,5 %');
      final a = [
        {'code': 'AAA', 'nom': 'Compagnie A', 'tauxRemiseConvention': 150},
        {'code': 'BBB', 'nom': 'Compagnie B', 'tauxRemiseConvention': '-3'},
      ];
      expect(tauxRemiseConventionnelleDe(a, 'AAA'), 100, reason: 'borné à 100');
      expect(tauxRemiseConventionnelleDe(a, 'Compagnie A'), 100, reason: 'lu par le nom aussi');
      expect(tauxRemiseConventionnelleDe(a, 'BBB'), 0, reason: 'négatif : aucun');
      expect(tauxRemiseConventionnelleDe(a, 'ZZZ'), 0);
      expect(tauxRemiseConventionnelleDe(a, null), 0);
    });

    test('comptabilité : la remise conventionnelle passe au 709000 en une paire de lignes À PART, libellée ; l’état des remises accordées ne la compte pas', () {
      final c = liste(doc['convention'])[2];
      final trace = traceRemise(remises: 1000, motif: 'Indigence constatée', auteur: 'La Direction', date: date, remiseGlobale: 1000);
      final p = {...emettre(c, trace: trace).pieces.single, 'id': 'FAC-C'};
      expect(p['montantRemises'], 1650);
      final e = ecritureEncaissementSur(p, 5500, date, const []);
      expect(e, isNotEmpty);
      expect(e.fold<num>(0, (s, x) => s + nombreOuZero(x['debit'])), e.fold<num>(0, (s, x) => s + nombreOuZero(x['credit'])), reason: 'RG-10');
      final r709 = e.where((x) => x['compte'] == cpaCompteRemisesAccordeesGraine).toList();
      expect(r709.map((x) => x['debit']), [1000, 650]);
      expect('${r709.last['libelle']}', contains('remise conventionnelle 10'));
      expect(e.where((x) => x['compte'] == comptePrestations).fold<num>(0, (s, x) => s + nombreOuZero(x['credit'])), 13000, reason: 'le 706 porte le brut');
      final etat = etatRemisesAccordees([p]);
      expect(etat.single.montant, 1000, reason: 'seule la remise accordée au guichet');
      final seule = {...emettre(liste(doc['convention']).first).pieces.single, 'id': 'FAC-D'};
      expect(etatRemisesAccordees([seule]), isEmpty, reason: 'une pièce qui ne porte que la convention n’est pas une remise accordée');
      // MECeF : les lignes nettes, entières, font le total exact.
      final m = mecefMontants(lignes: [for (final l in (p['lignes'] as List)) ligneVersMecef((l as Map).cast<String, Object?>())]);
      expect(m.ok, isTrue, reason: '${m.refus}');
      expect(m.montants!.total, 11350);
    });
  });

  group('les refus nommés', () {
    for (final c in liste(doc['refus'])) {
      test('${c['nom']}', () {
        final role = '${c['role']}';
        final gestes = DroitsGestes(fiches: [
          if (c['accorderAuRole'] == true) {'id': 'R-$role', 'role': role, 'droitsGestes': {gesteAccorderRemise: true}},
        ]);
        final r = refusRemiseALEmission(
          lignes: liste(c['lignes']),
          remiseGlobale: c['remiseGlobale']! as num,
          motifGlobal: '${c['motif']}',
          brut: (c['brut'] as num?) ?? 10000,
          partAssureDisponible: (c['disponible'] as num?) ?? 5000,
          auteur: '${c['auteur']}',
          role: role,
          gestes: gestes,
          seuilPct: c['seuilPct']! as num,
          plafondMontant: c['plafondMontant']! as num,
          autorisePar: '${c['autorisePar'] ?? ''}',
          roleAutorisateur: '${c['roleAutorisateur'] ?? ''}',
          bonPersonnel: c['bonPersonnel'] == true,
        );
        expect(r?.code, c['attendu']);
        if (r != null) {
          expect(r.motif, isNotEmpty);
          expect(r.geste, isNotNull, reason: 'un refus nommé dit le geste de correction');
        }
      });
    }

    test('origine du geste : l’administrateur et la Direction accordent ; au-delà du plafond, la Direction SEULE (décision du 08/12/2026)', () {
      final g = DroitsGestes(fiches: const []);
      expect(g.rolesAvec(gesteAccorderRemise, const ['admin', 'direction', 'da', 'caissier', 'comptable']), ['admin', 'direction']);
      expect(g.rolesAvec(gesteCaisseAutoriserRemise, const ['admin', 'direction', 'da', 'caissier', 'comptable']), ['direction']);
    });

    test('le plafond double est en base, graines datées du 08/12/2026 : 10 % et 10 000 FCFA, sans mention « à valider »', () {
      final pct = definitionsParametres.firstWhere((x) => x.cle == cleCaisseSeuilRemisePct);
      final mnt = definitionsParametres.firstWhere((x) => x.cle == cleCaissePlafondRemiseMontant);
      expect(pct.defaut, 10);
      expect(mnt.defaut, 10000);
      for (final d in [pct, mnt]) {
        // ADAPTÉ (RD-N77) : la date de la décision est lue de la version (`adopteLe`).
        // ADAPTÉ (10/12/2026) : la définition porte la MARQUE d'adoption ; la date est celle de l'installation, écrite dans la version 0 au semis (ici, une installation d'essai).
        expect(mentionAvecDateAdoption(d.source!, Parametres.semer(d, installeLe: '2026-12-08').adopteLe), contains('Décision de la Direction du 08/12/2026'));
        expect('${d.libelle} ${d.source}', isNot(contains('à valider')));
      }
    });

    test('une pièce émise ne se réécrit pas : la remise passe par un avoir ; un rejet irrécouvrable reste une perte sur créance', () {
      final r = refusRemiseApresEmission({'numero': 'FN-2026-00001'});
      expect(r.code, codeRemiseApresEmission);
      expect(r.geste, contains('avoir'));
      expect(r.geste, contains('perte sur créance'));
    });

    test('le montant d’une remise : % ou francs, arrondi au franc, borné à la base', () {
      expect(montantDeRemise(base: 4235, valeur: 10, pourcentage: true), 424);
      expect(montantDeRemise(base: 4235, valeur: 150, pourcentage: true), 4235);
      expect(montantDeRemise(base: 4235, valeur: 5000, pourcentage: false), 4235);
      expect(montantDeRemise(base: 4235, valeur: -1, pourcentage: false), 0);
    });
  });

  group('MECeF, comptabilité, ticket, état', () {
    final c = liste(doc['emission'])[2];
    final trace = traceRemise(remises: 1000, motif: 'Indigence constatée', auteur: 'La Direction', date: date, remiseGlobale: 1000);
    final piece = {...emettre(c, trace: trace).pieces.single, 'id': 'FAC-1'};

    test('la pièce porte la trace de la remise (RG-12)', () {
      expect(piece['montantRemises'], 1000);
      expect(piece['remiseGlobale'], 1000);
      expect(piece[champRemiseMotif], 'Indigence constatée');
      expect(piece[champRemiseAccordeePar], 'La Direction');
      expect(piece[champRemiseAccordeeLe], date);
    });

    test('MECeF : les lignes partent pour leur montant NET, entier, et leur somme est exactement le total normalisé', () {
      final r = mecefMontants(lignes: [for (final l in (piece['lignes'] as List)) ligneVersMecef((l as Map).cast<String, Object?>())]);
      expect(r.ok, isTrue, reason: '${r.refus}');
      final m = r.montants!;
      expect(m.base, 12000);
      expect(m.total, 12000);
      expect(m.lignes.map((l) => l.net), [9230, 2770]);
      expect(m.lignes.fold<int>(0, (s, l) => s + l.net), piece['montantTTC']);
      expect(baseMecefDePiece(piece), piece['baseMecef']);
    });

    test('comptabilité : au premier encaissement, débit 709000 et crédit 706 de la remise ; écriture équilibrée (RG-10) ; une seule fois', () {
      final e = ecritureEncaissementSur(piece, 5500, date, const []);
      expect(e, isNotEmpty);
      final debit = e.fold<num>(0, (s, x) => s + nombreOuZero(x['debit']));
      final credit = e.fold<num>(0, (s, x) => s + nombreOuZero(x['credit']));
      expect(debit, credit, reason: 'RG-10');
      final remise = e.where((x) => x['remiseAccordee'] == true).toList();
      expect(remise.length, 2);
      expect(remise.firstWhere((x) => nombreOuZero(x['debit']) > 0)['compte'], cpaCompteRemisesAccordeesGraine);
      expect(remise.firstWhere((x) => nombreOuZero(x['credit']) > 0)['compte'], comptePrestations);
      // Le 706 porte le BRUT (net + remise).
      expect(e.where((x) => x['compte'] == comptePrestations).fold<num>(0, (s, x) => s + nombreOuZero(x['credit'])), 13000);
      final suivant = ecritureEncaissementSur(piece, 0.0 + 1, date, [for (final x in e) {...x}]);
      expect(suivant.where((x) => x['remiseAccordee'] == true), isEmpty, reason: 'la remise ne se constate qu’une fois');
    });

    test('le compte des remises est un rôle du référentiel, adopté par la Direction (08/12/2026), à contresigner par le comptable ; le traitement se règle (compte ou déduction du 706)', () {
      final d = definitionsParametres.where((x) => x.cle == cpaCleCompteRemisesAccordees).single;
      expect(d.defaut, '709000');
      expect(d.source, contains('à contresigner par le comptable'));
      expect(cpaControlerCompteDuRole(cpaCleCompteRemisesAccordees, '709000'), isNull);
      expect(cpaControlerCompteDuRole(cpaCleCompteRemisesAccordees, '411110'), isNotNull);
      final t = definitionsParametres.where((x) => x.cle == cleComptaRemisesTraitement).single;
      expect(t.defaut, remisesTraitementCompte);
      expect(t.choix, [remisesTraitementCompte, remisesTraitementDeduction]);
      expect(traitementRemisesDe('deduction_706'), remisesTraitementDeduction);
      expect(traitementRemisesDe(null), remisesTraitementCompte);
      for (final k in [cleCaisseRemiseOrdreLigne, cleCaisseRemiseGlobaleAssiette, cleCaissePlafondRemiseMontant]) {
        expect(definitionsParametres.where((x) => x.cle == k), hasLength(1), reason: k);
      }
      expect(definitionsParametres.firstWhere((x) => x.cle == cleCaisseRemiseOrdreLigne).defaut, remiseLigneAvantCascade);
      expect(definitionsParametres.firstWhere((x) => x.cle == cleCaisseRemiseGlobaleAssiette).defaut, remiseGlobalePartAssure);
    });

    test('le ticket dit le brut et la remise avant le total net ; sans remise, rien', () {
      EntreeTicket e(num? remise) => EntreeTicket(
          operateur: 'AGENT', numero: 'FN-2026-00001', typeVente: 'ASSURANCE', assureur: 'BBB', date: DateTime(2026, 7, 10),
          lignes: const [], total: 12000, remise: remise, partAssureur: 6500, partPatient: 5500);
      final avec = lignesTicketCaisse(e(1000));
      expect(avec.any((l) => l.gauche == 'REMISE ACCORDÉE'), isTrue);
      expect(avec.any((l) => l.gauche == 'TOTAL BRUT'), isTrue);
      expect(lignesTicketCaisse(e(null)).any((l) => l.gauche.toLowerCase().contains('remise')), isFalse);
    });

    test('l’état des remises accordées : période, agent, motif ; ni pro-forma ni pièce archivée', () {
      final factures = <F>[
        piece,
        {...piece, 'id': 'FAC-2', 'numero': 'FN-2026-00002', 'proforma': true},
        {...piece, 'id': 'FAC-3', 'numero': 'FN-2026-00003', 'statut': 'archive'},
        {...piece, 'id': 'FAC-4', 'numero': 'FN-2026-00004', 'date': '2026-08-01', champRemiseAccordeePar: 'Admin', champRemiseMotif: 'Erreur de tarif'},
        {'id': 'FAC-5', 'numero': 'FN-2026-00005', 'date': date, 'montantRemises': 0, 'montantTTC': 1000},
      ];
      expect(etatRemisesAccordees(factures).map((r) => r.numero), ['FN-2026-00001', 'FN-2026-00004']);
      expect(etatRemisesAccordees(factures, du: '2026-07-01', au: '2026-07-31').map((r) => r.numero), ['FN-2026-00001']);
      expect(etatRemisesAccordees(factures, agent: 'Admin').single.numero, 'FN-2026-00004');
      expect(etatRemisesAccordees(factures, motif: 'indigence').single.numero, 'FN-2026-00001');
      final r = etatRemisesAccordees(factures).first;
      expect(r.montant, 1000);
      expect(r.brut, 13000);
    });
  });
}
