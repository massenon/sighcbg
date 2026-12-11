// LA DOUBLE ASSURANCE ET LES FACTURES CHAÎNÉES (Direction, 06/12/2026) : rang 1 (principale) sur le montant brut, rang 2 (complémentaire) sur le ticket modérateur ; le caissier
// n'encaisse que le reste final, sur la facture de rang 2. Les vecteurs (`test/vecteurs/double_assurance.json`) portent l'exemple chiffré de la Direction.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

typedef F = Map<String, Object?>;

List<F> liste(Object? v) => [for (final x in (v ?? const []) as List) (x as Map).cast<String, Object?>()];

num _n0(Object? v) => v is num ? v : 0;

void main() {
  final doc = jsonDecode(File('test/vecteurs/double_assurance.json').readAsStringSync()) as Map;
  final garanties = liste(doc['garanties']);
  final patient = <String, Object?>{'id': 'P1', 'nom': 'ESSAI', 'prenom': 'Un', 'code': 'ESSAI/1/26', 'assureur': 'AAA', 'souscripteurId': 'S1', 'carteExpiration': '2027-12-31'};
  final souscripteurs = <F>[
    {'id': 'S1', 'nom': 'Souscripteur Un', 'assureur': 'AAA', 'police': 'POL-1'},
    {'id': 'S2', 'nom': 'Mutuelle Deux', 'assureur': 'MUT', 'police': 'POL-2'},
  ];
  final principale = <String, Object?>{'id': 'COU-1', 'patientId': 'P1', 'assureur': 'AAA', 'souscripteurId': 'S1', 'carteExpiration': '2027-12-31', 'debut': null, 'fin': null};
  final mutuelle = <String, Object?>{'id': 'COU-2', 'patientId': 'P1', 'rang': 2, 'assureur': 'MUT', 'souscripteurId': 'S2', 'carteExpiration': '2027-12-31', 'debut': '2026-01-01', 'fin': null};

  List<F> saisie(Object? lignes) => [
        for (final l in liste(lignes))
          ligneSaisie(nature: '${l['nature']}', designation: '${l['designation']}', quantite: l['quantite'] as num, prixUnitaire: l['prixUnitaire'] as num)
      ];
  final nfs = [
    {'nature': 'analyse', 'designation': 'NFS', 'quantite': 1, 'prixUnitaire': 10000}
  ];
  ResultatEmission emettre(Object? lignes,
          {num? reglement, List<F>? couvertures, String date = '2026-08-10', bool proforma = false, List<F> assureurs = const [], String? bon, String? bon2, num remiseGlobale = 0}) =>
      emettreFacture(
          patient: patient,
          lignes: saisie(lignes),
          dateRepartition: date,
          dateFacture: date,
          type: 'externe',
          mode: 'especes',
          rangDebut: 0,
          reglement: reglement,
          proforma: proforma,
          couvertures: couvertures ?? [principale, mutuelle],
          souscripteurs: souscripteurs,
          garanties: garanties,
          assureurs: assureurs,
          bonPriseEnCharge: bon,
          bonComplementaire: bon2,
          remiseGlobale: remiseGlobale);

  // F3 (Direction, 09/12/2026) : LA REMISE CONVENTIONNELLE DE LA COMPLÉMENTAIRE, sur SA part, portée par SA facture ; la remise globale reste après la complémentaire.
  group('vecteurs : la remise conventionnelle s’applique aussi à la complémentaire de rang 2, sur sa part', () {
    for (final c in liste(doc['conventionComplementaire'])) {
      test('${c['nom']}', () {
        final assureurs = liste(c['assureurs']);
        final globale = c['remiseGlobale'] as num;
        final pieces = emettre(c['lignes'], assureurs: assureurs, remiseGlobale: globale).pieces;
        final attendues = liste(c['pieces']);
        expect(pieces.length, attendues.length);
        for (var i = 0; i < attendues.length; i++) {
          for (final e in attendues[i].entries) {
            final obtenu = pieces[i][e.key];
            expect(obtenu is num && e.value is num ? obtenu.toDouble() : obtenu, e.value is num ? (e.value as num).toDouble() : e.value, reason: 'pièce $i : ${e.key}');
          }
          final p = pieces[i];
          expect((p['partAssurance'] as num) + (p['partPatient'] as num) + ((p['partComplementaire'] as num?) ?? 0), p['montantTTC'], reason: 'pièce $i : équilibre');
        }
        // La facture n°2 se comptabilise équilibrée (RG-10), la remise de la complémentaire en paire « remise conventionnelle ».
        final n2 = pieces.last;
        if (_n0(c['remiseComplementaire']) > 0) expect(n2['libelleRemiseConventionnelle'], libelleRemiseConventionnelle(n2['tauxRemiseConventionnelle'] as num));
        final ecr = ecritureEncaissement(n2, (n2['montantPaye'] as num).toDouble(), '2026-08-10');
        expect(ecr, isNotEmpty, reason: 'écriture équilibrée');
        final debit = ecr.fold<double>(0, (a, l) => a + (l['debit'] as double)), credit = ecr.fold<double>(0, (a, l) => a + (l['credit'] as double));
        expect(debit, credit);
        final remiseEcrite = ecr.where((l) => l['remiseAccordee'] == true).fold<double>(0, (a, l) => a + (l['debit'] as double));
        if (remiseEcrite > 0) expect(remiseEcrite, (c['remiseComplementaire'] as num).toDouble());
        // Les totaux de l'écran : la complémentaire perd sa remise, le patient paie la même chose qu'avec une complémentaire sans taux.
        TotauxEmission tot(List<F> a) => totauxEmission(
            patient: patient,
            lignes: saisie(c['lignes']),
            date: '2026-08-10',
            couvertures: [principale, mutuelle],
            souscripteurs: souscripteurs,
            garanties: garanties,
            assureurs: a,
            remiseGlobale: globale);
        final t = tot(assureurs);
        final sansTaux2 = tot([for (final a in assureurs) if (a['code'] != 'MUT') a]);
        expect(t.remiseConventionnelleComplementaire, (c['remiseComplementaire'] as num).toDouble());
        expect(t.partComplementaire, sansTaux2.partComplementaire - (c['remiseComplementaire'] as num), reason: 'la complémentaire perd sa remise sur SA part');
        expect(t.resteAPayer, sansTaux2.resteAPayer, reason: 'le patient paie la même chose');
      });
    }
  });

  // LA REMISE GLOBALE APRÈS LA COMPLÉMENTAIRE (Direction, 08/12/2026) : la complémentaire calcule sa part sur le vrai reste à charge, la remise réduit ensuite ce que le patient paie.
  group('vecteurs : la remise globale s’applique après la complémentaire de rang 2', () {
    for (final c in liste(doc['remises'])) {
      test('${c['nom']}', () {
        final pieces = emettre(c['lignes'], remiseGlobale: c['remiseGlobale'] as num).pieces;
        final attendues = liste(c['pieces']);
        expect(pieces.length, attendues.length);
        for (var i = 0; i < attendues.length; i++) {
          for (final e in attendues[i].entries) {
            final obtenu = pieces[i][e.key];
            expect(obtenu is num && e.value is num ? obtenu.toDouble() : obtenu, e.value is num ? (e.value as num).toDouble() : e.value, reason: 'pièce $i : ${e.key}');
          }
          final p = pieces[i];
          expect((p['partAssurance'] as num) + (p['partPatient'] as num) + ((p['partComplementaire'] as num?) ?? 0), p['montantTTC'], reason: 'pièce $i : équilibre');
        }
        // Les totaux de l'écran disent la même chose : la part de la complémentaire n'a pas bougé, le reste à payer a perdu la remise.
        final t = totauxEmission(
            patient: patient,
            lignes: saisie(c['lignes']),
            date: '2026-08-10',
            couvertures: [principale, mutuelle],
            souscripteurs: souscripteurs,
            garanties: garanties,
            remiseGlobale: c['remiseGlobale'] as num);
        final sans = totauxEmission(
            patient: patient, lignes: saisie(c['lignes']), date: '2026-08-10', couvertures: [principale, mutuelle], souscripteurs: souscripteurs, garanties: garanties);
        expect(t.partComplementaire, sans.partComplementaire, reason: 'la complémentaire garde sa part');
        expect(t.resteAPayer, sans.resteAPayer - (c['remiseGlobale'] as num), reason: 'la remise réduit ce que le patient paie lui-même');
        expect(t.remiseGlobale, (c['remiseGlobale'] as num).toDouble());
      });
    }
  });

  group('vecteurs de la double assurance', () {
    for (final c in liste(doc['cas'])) {
      test('${c['nom']}', () {
        final pieces = emettre(c['lignes'], reglement: c['reglement'] as num?).pieces;
        final attendues = liste(c['pieces']);
        expect(pieces.length, attendues.length);
        for (var i = 0; i < attendues.length; i++) {
          for (final e in attendues[i].entries) {
            final obtenu = pieces[i][e.key];
            expect(obtenu is num && e.value is num ? obtenu.toDouble() : obtenu, e.value is num ? (e.value as num).toDouble() : e.value, reason: 'pièce $i : ${e.key}');
          }
          // Aucun franc perdu : une pièce = part assurance + part patient (+ ticket reporté pour la pièce de rang 1).
          final p = pieces[i];
          expect((p['partAssurance'] as num) + (p['partPatient'] as num) + ((p['partComplementaire'] as num?) ?? 0), p['montantTTC'], reason: 'pièce $i : équilibre');
        }
        // Le caissier n'encaisse que le reste final. MECeF (Direction, 06/12/2026) : la facture n°1 est normalisée sur son montant BRUT ; la facture n°2 (rang 2) ne se
        // normalise pas (sa base, le ticket modérateur, est déjà dans la n°1) : elle n'a ni base ni attente de certification.
        final encaisse = pieces.fold<num>(0, (a, p) => a + (p['montantPaye'] as num));
        final rang1 = pieces.where((p) => p['rangAssurance'] == 1);
        expect(rang1.every((p) => p['montantPaye'] == 0 && p['partPatient'] == 0), isTrue, reason: 'rien ne s’encaisse sur la facture de rang 1');
        expect(encaisse, pieces.where((p) => p['rangAssurance'] != 1).fold<num>(0, (a, p) => a + (p['montantPaye'] as num)));
        for (final p in rang1) {
          expect(p['baseMecef'], p['montantTTC'], reason: 'la n°1 est normalisée sur le brut');
          expect(p['mecef'], isTrue);
          expect(p['statutMecef'], 'en_attente');
        }
        for (final p in pieces.where((p) => p['rangAssurance'] == 2)) {
          expect(p['baseMecef'], 0, reason: 'la n°2 ne se normalise pas');
          expect(p['mecef'], isFalse);
          expect(p['statutMecef'], 'sans_objet');
          expect(p['normaliseeParFactureParente'], isTrue);
        }
      });
    }
  });

  group('la facture n°2 est LIÉE et ne montre que ses montants', () {
    test('elle pointe sa parente, porte son propre bon, sa couverture et son souscripteur ; aucune information de l’autre assureur', () {
      final pieces = emettre(nfs, bon: 'BPC-1', bon2: 'MUT-9').pieces;
      final f1 = pieces[0], f2 = pieces[1];
      expect(f2['factureParenteNumero'], f1['numero']);
      expect(f1['factureComplementaireNumero'], f2['numero']);
      expect(f2['numero'], isNot(f1['numero']));
      expect(f1['bonPriseEnCharge'], 'BPC-1');
      expect(f2['bonPriseEnCharge'], 'MUT-9');
      expect(f1['couvertureId'], 'COU-1');
      expect(f2['couvertureId'], 'COU-2');
      expect(f2['souscripteurId'], 'S2');
      final l2 = (f2['lignes'] as List).single as Map;
      expect(l2['montant'], 3000, reason: 'la base est le ticket modérateur');
      expect(l2['regle'], 'categorie');
      expect(l2['taux'], 80);
      expect(l2['partAssureur'], 2400);
      expect(l2['partPatient'], 600);
      expect(l2.containsKey('produitId'), isFalse);
      final j1 = jsonEncode(f1), j2 = jsonEncode(f2);
      expect(j2.contains('AAA') || j2.contains('Souscripteur Un') || j2.contains('BPC-1') || j2.contains('7000') || j2.contains('10000'), isFalse, reason: 'la n°2 ne dit rien de la principale');
      expect(j1.contains('MUT') || j1.contains('Mutuelle') || j1.contains('2400'), isFalse, reason: 'la n°1 ne dit rien de la complémentaire');
    });
    test('les totaux de l’écran : part complémentaire et reste à payer', () {
      final t = totauxEmission(patient: patient, lignes: saisie(nfs), date: '2026-08-10', couvertures: [principale, mutuelle], souscripteurs: souscripteurs, garanties: garanties);
      expect(t.partAssureur, 7000);
      expect(t.partPatient, 3000);
      expect(t.partComplementaire, 2400);
      expect(t.resteAPayer, 600);
    });
    test('sans complémentaire en vigueur à la date du soin : une seule facture, comme avant', () {
      for (final couvertures in [
        [principale],
        [principale, {...mutuelle, 'fin': '2026-06-30'}],
        [principale, {...mutuelle, 'carteExpiration': '2026-07-31'}],
        [principale, {...mutuelle, 'statut': 'archive'}],
      ]) {
        final p = emettre(nfs, couvertures: couvertures).pieces.single;
        expect(p['partAssurance'], 7000);
        expect(p['partPatient'], 3000);
        expect(p['montantPaye'], 3000);
        expect(p.containsKey('rangAssurance'), isFalse);
      }
    });
    test('une pro-forma ne se chaîne pas', () {
      expect(emettre(nfs, proforma: true).pieces.length, 1);
    });
    test('le bon de la complémentaire est exigé par SA convention : refus nommé', () {
      final exige = <F>[
        {'code': 'MUT', 'nom': 'Mutuelle', 'bonExige': true}
      ];
      expect(() => emettre(nfs, assureurs: exige),
          throwsA(isA<RefusEmission>().having((r) => r.code, 'code', codeBonPriseEnChargeRequis).having((r) => r.motif, 'motif', contains('complémentaire'))));
      expect(emettre(nfs, assureurs: exige, bon2: 'MUT-9').pieces.length, 2);
    });
  });

  group('la chaîne : encaissement et avoir', () {
    final pieces = emettre(nfs, reglement: 0).pieces;
    final f1 = {...pieces[0], 'id': 'FAC-1', 'statut': 'actif'};
    final f2 = {...pieces[1], 'id': 'FAC-2', 'statut': 'actif', 'factureParenteId': 'FAC-1'};
    test('encaisser le ticket modérateur sur la facture n°1 est REFUSÉ (nommé) tant que la n°2 est active', () {
      final r = refusEncaissementChaine(f1, [f1, f2])!;
      expect(r.code, codeTicketModerateurReporte);
      expect(r.motif, contains('${f2['numero']}'));
      expect(r.geste, contains('${f2['numero']}'));
      expect(refusEncaissementChaine(f2, [f1, f2]), isNull, reason: 'la n°2 s’encaisse');
      expect(factureComplementaireDe(f1, [f1, f2])!['id'], 'FAC-2');
    });
    test('l’avoir de la n°1 bloque la n°2 : elle ne s’encaisse plus, et la n°1 n’a plus de complémentaire active', () {
      expect(refusAvoirChaine(f1, [f1, f2]), isNull);
      final bloquee = {...f2, 'bloquee': true};
      expect(refusEncaissementChaine(bloquee, [f1, bloquee])!.code, codeFactureComplementaireBloquee);
      expect(factureComplementaireDe(f1, [f1, bloquee]), isNull);
      expect(refusEncaissementChaine(f1, [f1, bloquee]), isNull);
    });
    test('l’avoir de la n°1 est refusé (nommé) quand la n°2 a déjà été réglée', () {
      final reglee = {...f2, 'montantPaye': 600};
      final r = refusAvoirChaine(f1, [f1, reglee])!;
      expect(r.code, codeFactureComplementaireReglee);
      expect(r.geste, contains('${f2['numero']}'));
    });
    test('une facture sans chaîne n’est pas concernée', () {
      final seule = {...emettre(nfs, couvertures: [principale]).pieces.single, 'id': 'FAC-9'};
      expect(refusEncaissementChaine(seule, [seule, f1, f2]), isNull);
      expect(refusAvoirChaine(seule, [seule]), isNull);
    });
  });

  group('les couvertures de rang 1 et de rang 2', () {
    final quand = DateTime(2026, 8, 10, 9);
    test('la couverture se lit par rang ; la fiche du dossier ne dit que la principale', () {
      expect(couvertureALaDate(patient, [principale, mutuelle], '2026-08-10')!['id'], 'COU-1');
      expect(couvertureALaDate(patient, [principale, mutuelle], '2026-08-10', rang: 2)!['id'], 'COU-2');
      expect(couvertureALaDate(patient, [mutuelle], '2026-08-10')!['origine'], 'fiche', reason: 'une complémentaire seule ne masque pas la principale du dossier');
      expect(couvertureALaDate(patient, const [], '2026-08-10', rang: 2), isNull);
      expect(carteValide(patient, [principale, mutuelle], '2026-08-10', rang: 2), isTrue);
    });
    test('à l’ouverture du dossier, l’assurance devient la PREMIÈRE couverture de l’historique (rang 1, rang 2 facultatif)', () {
      final saisie = <String, Object?>{
        'assureur': 'AAA', 'numeroPolice': 'POL-1', 'matricule': 'MAT-1', 'couvertureDebut': '2026-01-01', 'carteExpiration': '2027-12-31',
        'assureur2': 'MUT', 'numeroPolice2': 'POL-2', 'matricule2': 'MAT-2', 'couvertureDebut2': '', 'carteExpiration2': '2027-06-30',
      };
      final r = assCouverturesOuverture(patient, saisie, quand, assureurs: [
        {'code': 'AAA', 'nom': 'Compagnie A'},
        {'code': 'MUT', 'nom': 'Mutuelle'}
      ], auteur: 'Agent d’essai');
      expect(r.code, isNull);
      expect(r.couvertures.length, 2);
      final c1 = r.couvertures[0], c2 = r.couvertures[1];
      expect([c1['assureur'], c1['assureurNom'], c1['numeroPolice'], c1['matricule'], c1['debut'], c1['carteExpiration'], c1['fin']],
          ['AAA', 'Compagnie A', 'POL-1', 'MAT-1', '2026-01-01', '2027-12-31', null]);
      expect(c1.containsKey('rang'), isFalse);
      expect(rangCouverture(c1), 1);
      expect([c2['assureur'], c2['rang'], c2['matricule'], c2['debut'], c2['carteExpiration']], ['MUT', 2, 'MAT-2', null, '2027-06-30'], reason: 'une date de début non saisie ne s’invente pas');
      expect(c1['creePar'], 'Agent d’essai');
      expect(c1.containsKey('tauxPriseEnCharge'), isFalse, reason: 'le taux ne se saisit plus sur le patient');
      expect(assCouverturesOuverture(patient, const {}, quand).couvertures, isEmpty);
      expect(assCouverturesOuverture(patient, {'assureur': 'AAA'}, quand).couvertures.length, 1);
    });
    test('une complémentaire sans principale est refusée (code, motif, geste)', () {
      final r = assCouverturesOuverture(patient, {'assureur2': 'MUT'}, quand);
      expect(r.code, codeComplementaireSansPrincipale);
      expect(r.geste, isNotNull);
      expect(r.couvertures, isEmpty);
    });
    test('« Changer d’assurance » sur la complémentaire ne clôt pas la principale et ne touche pas la fiche du dossier', () {
      final v = <String, Object?>{'rang': 2, 'dateEffet': '2026-09-01', 'motif': 'Changement de mutuelle', 'statutCloture': 'resiliee', 'assureur': 'MU2', 'numeroPolice': 'POL-3'};
      final r = assChangerCouverture(patient, [principale, mutuelle], v, quand, auteur: 'Agent d’essai');
      expect(r.ok, isTrue);
      expect(r.reprise, isNull);
      expect(r.fermer!.id, 'COU-2');
      expect(r.cloture!['statutCouverture'], 'resiliee');
      expect(r.nouvelle!['rang'], 2);
      expect(r.majPatient, isEmpty);
      // Première complémentaire d'un patient qui n'en avait pas : rien à clore.
      final premiere = assChangerCouverture(patient, [principale], v, quand);
      expect(premiere.ok, isTrue);
      expect(premiere.fermer, isNull);
      expect(premiere.reprise, isNull);
      // Et le changement de la principale ne voit pas la complémentaire.
      final p = assChangerCouverture(patient, [principale, mutuelle], {...v, 'rang': 1}, quand);
      expect(p.fermer!.id, 'COU-1');
      expect(p.nouvelle!.containsKey('rang'), isFalse);
    });
    test('une principale et une complémentaire ouvertes ensemble ne sont pas un conflit de couverture', () {
      expect(assCouverturesEnConflit([principale, mutuelle]), isEmpty);
      expect(assCouverturesEnConflit([mutuelle, {...mutuelle, 'id': 'COU-3'}]).single.length, 2);
    });
  });
}
