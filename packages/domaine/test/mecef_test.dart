// Rejoue les vecteurs de la MECeF (simulation) engendrés en pilotant `mecef.js` de la maquette (prototype_html/build/vecteurs-mecef.js).
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

List<Map<String, Object?>> liste(Object? v) => ((v ?? const []) as List)
    .map((x) => (x as Map).cast<String, Object?>())
    .toList();

List<List<String>> lignes(TableauEtat t) => [
      [for (final c in t.colonnes) c.libelle],
      ...t.cellules,
      if (t.pied != null) t.pied!,
    ];

void main() {
  final f = File('test/vecteurs/mecef.json');
  if (!f.existsSync()) {
    fail('vecteurs absents : lancer `node prototype_html/build/vecteurs-mecef.js`');
  }
  final j = (jsonDecode(f.readAsStringSync()) as Map).cast<String, Object?>();

  group('facture normalisée imprimée', () {
    for (final c in liste(j['impressions'])) {
      test('${c['regime']} · ${c['nom']}', () {
        final p = ParamFiscal(regimeTva: '${c['regime']}');
        // ÉCART VOULU (décision du 01/12/2026 : l'AIB est un taux SAISI, aucun taux semé) : les pièces de la maquette portaient l'AIB de 1 % du régime ; elles sont rejouées
        // comme une pièce dont le taux de 1 % a été SAISI (même montant, même libellé « AIB 1 % »).
        final fac = factureNormalisee({...(c['facture']! as Map).cast<String, Object?>(), 'aibTaux': 1}, p);
        final tables = (c['tables']! as List)
            .map((t) => (t as List).map((r) => (r as List).cast<String>()).toList())
            .toList();
        expect(lignes(fac.lignes), tables[0], reason: 'lignes');
        expect(lignes(fac.taxes), tables[1], reason: 'taxes');
        expect(lignes(fac.totaux), tables[2], reason: 'totaux');
        final para = (c['paragraphes']! as List).cast<String>();
        expect(para, contains('Devise : FCFA'));
        expect(para, contains('${p.mentionMontant} :'));
        expect(para, contains(fac.enLettres));
        // Le bloc fiscal n'existe que sur une pièce normalisée ; sinon le bandeau DEMO, jamais un faux code (E2299).
        final f = (c['facture']! as Map).cast<String, Object?>();
        final normalisee = f['statutMecef'] == 'valide' && '${f['numeroMecef'] ?? ''}'.isNotEmpty;
        expect(fac.blocFiscal, normalisee);
        if (normalisee) {
          expect(para, contains(fac.codeDgi));
          expect(para, contains('MECeF NIM : ${fac.nim}'));
          expect(para, contains('MECeF Compteurs : ${fac.compteurs}'));
          expect(para.contains('DEMO : pièce non normalisée'), isFalse);
        } else {
          expect(fac.bandeau, isNotEmpty);
          for (final l in fac.bandeau) {
            expect(para, contains(l));
          }
          expect(para.any((x) => x.startsWith('MECeF NIM')), isFalse);
          expect(para, isNot(contains(fac.codeDgi)));
        }
        // La mention d'exonération n'existe qu'à taux 0.
        expect(para.contains(p.mentionExoneration), p.tauxTva == 0);
        expect(fac.mentionExoneration != null, p.tauxTva == 0);
      });
    }
  });

  group('synchronisation avec le dispositif (tirage graine)', () {
    for (final c in liste(j['synchronisations'])) {
      test('un lot de ${c['nb']} facture(s)', () {
        final r = synchroniser(c['nb']! as int, c['jour']! as String);
        // Le vecteur liste les factures dans l'ordre de leur CRÉATION ; le dispositif les traite dans l'ordre de la liste, qui insère en tête (ÉCART E16) :
        // la dernière créée est donc la première traitée.
        final att = liste(c['resultats']).reversed.toList();
        expect(r.length, att.length);
        for (var i = 0; i < att.length; i++) {
          expect(r[i].statutMecef, att[i]['statutMecef'], reason: 'facture $i');
          expect(r[i].numeroMecef, att[i]['numeroMecef'], reason: 'facture $i');
          expect(r[i].codeRetour, att[i]['codeRetour'], reason: 'facture $i');
          expect(r[i].dateTransmission, att[i]['dateTransmission']);
        }
      });
    }
    test('le lot de 21 contient des rejets : le tirage n\'est pas un « tout accepté »', () {
      final r = synchroniser(21, '2026-10-30');
      expect(r.where((x) => x.statutMecef == 'rejete'), isNotEmpty);
      expect(r.where((x) => x.statutMecef == 'valide'), isNotEmpty);
    });
  });

  group('avoir MECeF (B10 : le moteur unique, plafond cumulé, montant > 0)', () {
    for (final c in liste(j['avoirs'])) {
      final e = (c['entree']! as Map).cast<String, Object?>();
      test('${e['nom']}', () {
        final fac = (e['facture']! as Map).cast<String, Object?>();
        final saisie = {
          'factureId': fac['id'],
          'observations': '',
          ...(e['saisie']! as Map).cast<String, Object?>()
        };
        final attendus = liste(c['avoirs']);
        AvoirMecefEmis emettre() => avoirMecef(
            facture: fac,
            saisie: saisie,
            avoirs: liste(e['avoirs']),
            idAvoir: 'AVR-TEST',
            utilisateur: 'BICHIASI Cezoune Sichovian');
        if (attendus.isEmpty) {
          expect(emettre, throwsA(isA<RefusAvoirMecef>()));
          return;
        }
        final r = emettre();
        final a = attendus.single;
        for (final k in a.keys) {
          if (k == 'ecritureIds' || k.startsWith('_')) continue;
          // Une pièce non transmise ne se dit jamais « transmise » (Direction, 06/12/2026) : la maquette disait l'avoir `valide` d'office ; le moteur le laisse au statut
          // que `emettreAvoir` lui donne, il ne devient `valide` qu'avec le code rendu par l'appareil ou la DGI.
          if (k == 'statutMecef') {
            expect(r.fiche[k], fac['statutMecef'] == 'valide' ? 'en_attente' : 'sans_objet', reason: 'jamais valide sans code rendu');
            continue;
          }
          final x = a[k], y = r.fiche[k];
          if (x is num) {
            expect((y as num).toDouble(), x.toDouble(), reason: k);
          } else {
            expect(y, x, reason: k);
          }
        }
        expect(r.fiche['origine'], 'mecef');
        // Le moteur unique a contre-passé : deux lignes plates équilibrées (RG-10).
        final debit = r.emission.ecritures.fold<double>(0, (t, x) => t + (x['debit']! as num));
        final credit = r.emission.ecritures.fold<double>(0, (t, x) => t + (x['credit']! as num));
        expect(debit, credit);
      });
    }

    test('E10 : un montant nul est refusé en le nommant', () {
      final cm = liste(j['avoirs']).firstWhere(
          (c) => '${(c['entree']! as Map)['nom']}'.startsWith('montant nul'));
      final e = (cm['entree']! as Map).cast<String, Object?>();
      expect(
          () => avoirMecef(
              facture: (e['facture']! as Map).cast(),
              saisie: {
                'factureId': 'x',
                ...(e['saisie']! as Map).cast<String, Object?>()
              },
              avoirs: const []),
          throwsA(isA<RefusAvoirMecef>().having((r) => r.motif, 'motif',
              'Le montant doit être strictement supérieur à 0 FCFA.')));
    });
  });

  group('IFU client (E14)', () {
    test('l\'IFU du client, vide si inconnu, jamais celui de la clinique', () {
      expect(ifuClientDe({'ifuClient': '3201912345678'}), '3201912345678');
      expect(ifuClientDe({}, {'ifu': '3200000000001'}), '', reason: 'un patient n’a pas d’IFU (01/12/2026) : son dossier n’est plus lu');
      expect(ifuClientDe({}), '');
      expect(ifuClientDe({}), isNot(IdentiteClinique.ifu));
    });
    for (final c in liste(j['impressions']).where((c) => '${c['nom']}'.startsWith('IFU du client'))) {
      test('${c['regime']} : ${c['nom']}', () {
        final cartouche = (c['cartouche']! as List).map((x) => (x as List).cast<String>()).toList();
        final ifu = cartouche.firstWhere((x) => x[0] == 'IFU client')[1];
        expect(ifu, ifuClientDe((c['facture']! as Map).cast()));
        expect(ifu, isNot(IdentiteClinique.ifu));
      });
    }
  });

  test('l\'identifiant simulé a la forme MECEF + 7 chiffres, et la graine le fixe', () {
    final a = numeroMecefSimule(12345);
    expect(RegExp(r'^MECEF\d{7}$').hasMatch(a), isTrue);
    expect(numeroMecefSimule(12345), a);
    expect(numeroMecefSimule(12346), isNot(a));
  });

  test('un numéro fabriqué ne se lit jamais comme un numéro fiscal (E5252)', () {
    final n = numeroMecefSimule(1);
    expect(numeroMecefAffiche({'numeroMecef': n}), n, reason: 'un numéro réel se lit nu');
    expect(numeroMecefAffiche({'numeroMecef': n, 'mecefSimule': true}), '$n ($mentionMecefDemonstration)');
    expect(numeroMecefDeDemonstration({'mecefSimule': true}), isTrue);
    expect(numeroMecefDeDemonstration({}), isFalse);
    expect(numeroMecefAffiche({'statutMecef': 'en_attente'}), '—', reason: 'sans certification : aucun numéro');
    expect(numeroMecefAffiche({'statutMecef': 'en_attente'}, 'Non transmise'), 'Non transmise');
  });

  test('transmettre une facture : acceptée d\'office, OK-200', () {
    final r = transmettreUne(777, '2026-10-30');
    expect(r.statutMecef, 'valide');
    expect(r.codeRetour, 'OK-200');
    expect(r.numeroMecef, startsWith('MECEF'));
  });

  group('taux d\'AIB choisi à l\'encaissement (E2299)', () {
    final f = {
      'numero': 'FN-2099-00001',
      'montantTTC': 10000,
      'statutMecef': 'valide',
      'numeroMecef': 'MECEF1234567',
      'lignes': [
        {'designation': 'Consultation', 'quantite': 1, 'prixUnitaire': 10000}
      ],
    };
    test('5 % : l\'AIB et le net suivent le choix, la ligne de taxe le dit', () {
      final fac = factureNormalisee({...f, 'aibTaux': 5}, const ParamFiscal());
      expect(fac.netAPayer, 10500);
      expect(lignes(fac.taxes).last, ['AIB 5 % (AIB2)', money(500, avecDevise: false)]);
    });
    // Décision du 01/12/2026 : plus aucun taux d'AIB semé ; sans taux saisi sur la pièce, aucune ligne d'AIB n'est imprimée et le net est le total.
    test('sans taux saisi : aucun AIB, aucune ligne d’AIB ; un taux saisi s’imprime avec son libellé', () {
      final base = factureNormalisee(f, const ParamFiscal());
      expect(base.netAPayer, 10000);
      expect(lignes(base.taxes).where((l) => l.first.startsWith('AIB')), isEmpty);
      final un = factureNormalisee({...f, 'aibTaux': 1}, const ParamFiscal());
      expect(un.netAPayer, 10100);
      expect(lignes(un.taxes).last.first, 'AIB 1 % (AIB2)');
    });
    test('0 % : aucun AIB', () {
      final fac = factureNormalisee({...f, 'aibTaux': 0}, const ParamFiscal());
      expect(fac.netAPayer, 10000);
    });
  });
}
