// Assurances (Direction, 08/12/2026) : rejets dossier par dossier et leurs trois issues équilibrées, recours accepté (416100 → 411120), ventilation d'un virement global sur plusieurs
// factures à la compagnie avec AIB retenue, frais bancaires et reste à ventiler, échéance (dépôt + délai), tiers payant suspendu, pièces exigées bloquantes, double validation du statut.
// Vecteurs : test/vecteurs/ass_ventilation.json.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

typedef M = Map<String, Object?>;

M copie(M m) => {
      for (final e in m.entries)
        e.key: e.value is List ? [for (final x in e.value as List) x is Map ? copie(x.cast<String, Object?>()) : x] : (e.value is Map ? copie((e.value as Map).cast<String, Object?>()) : e.value)
    };

M mp(Object? v) => copie((v as Map).cast<String, Object?>());

/// Les soldes par compte (débit − crédit).
Map<String, double> soldes(List<M> l) {
  final s = <String, double>{};
  for (final e in l) {
    s['${e['compte']}'] = (s['${e['compte']}'] ?? 0) + (e['debit'] as num).toDouble() - (e['credit'] as num).toDouble();
  }
  return s;
}

double ecart(List<M> l) => l.fold(0.0, (n, x) => n + (x['debit'] as num) - (x['credit'] as num));

void main() {
  final v = lireVecteurs('ass_ventilation');

  group('rejets dossier par dossier : trois issues, chacune équilibrée', () {
    final issues = mp(v['issues']);
    // ADAPTÉ (décision du 08/12/2026) : la liste des motifs de rejet a été VALIDÉE par la Direction le 08/12/2026 ; sa source le dit, elle n'est plus « à valider ».
    test('la liste des motifs porte « Absence de signature » et « Autre motif », validée par la Direction', () {
      final codes = [for (final e in assMotifsRejet) e.code];
      expect(codes, containsAll(['carte_expiree', 'acte_non_couvert', 'plafond_annuel', 'signature_absente', 'autre']));
      expect(definitionDeParametre(assCleMotifsRejet)!.source, contains('validée par la Direction'));
    });

    test('« Autre motif » exige une précision au lettrage', () {
      final mere = <String, Object?>{
        'id': 'FMZ', 'numero': 'FM-2026-0999', 'compagnieCode': 'ASSUR', 'montantReclame': 1000, 'etat': 'transmise', 'statut': 'actif', 'dateEmission': '2026-11-02',
        'passages': [
          {'cle': 'L1', 'factureNumero': 'L1', 'net': 1000}
        ],
      };
      VerdictFactureCompagnie lettrer(String note) => assLettrerBordereau(mere,
          factures: const [],
          contestations: [
            {'cle': 'L1', 'accorde': 0, 'motifCode': 'autre', 'note': note}
          ],
          role: 'comptable',
          date: '2026-12-08',
          auteur: 'Le comptable');
      expect(lettrer('').refus!.code, 'LETTRAGE_PRECISION_OBLIGATOIRE');
      expect(lettrer('Dossier incomplet').ok, isTrue);
    });

    test('la liste des rejets dit chaque dossier, son motif et son état', () {
      final l = assRejetsATraiter([mp(v['mereRejets'])]);
      expect(l.length, 3);
      expect({for (final r in l) r['etat']}, {'litige'});
      expect(l.first['mereNumero'], 'FM-2026-0101');
    });

    for (final cas in ['recours', 'patient', 'perte']) {
      test('issue « $cas » : écriture équilibrée sur les comptes validés', () {
        final c = mp(issues[cas]);
        final mere = mp(v['mereRejets']);
        final ResultatIssue r = switch (cas) {
          'recours' => assIssuePrendreRecours(mere, c['cle'], role: 'comptable', date: '2026-12-08', auteur: 'Le comptable', pieceJointe: 'Copie de la carte renouvelée'),
          'patient' => assIssueReporterSurPatient(mere, c['cle'], role: 'comptable', date: '2026-12-08', auteur: 'Le comptable', factures: const [], ecritures: const []),
          _ => assIssuePasserEnPerte(mere, c['cle'], role: 'comptable', date: '2026-12-08', auteur: 'Le comptable', ecritures: const [], plafondPerte: c['seuil'] as num),
        };
        expect(r.ok, isTrue, reason: '${r.refus?.code} ${r.refus?.motif}');
        expect(ecart(r.ecritures).abs() < 0.001, isTrue);
        final s = soldes(r.ecritures);
        expect(s[c['debit']], c['montant']);
        expect(s[c['credit']], -(c['montant'] as num));
      });
    }

    test('perte au-delà du seuil : la Direction décide (refus nommé)', () {
      final c = mp(issues['perte']);
      final r = assIssuePasserEnPerte(mp(v['mereRejets']), c['cle'], role: 'comptable', date: '2026-12-08', auteur: 'Le comptable', ecritures: const [], plafondPerte: 1000);
      expect(r.refus!.code, 'PERTE_AU_DELA_DU_PLAFOND');
    });

    test('recours accepté : la créance litigieuse revient au compte de la compagnie, une seule fois', () {
      final c = mp(issues['recoursAccepte']);
      final mere = mp(v['mereRejets']);
      final r1 = assIssuePrendreRecours(mere, c['cle'], role: 'comptable', date: '2026-12-08', auteur: 'Le comptable', pieceJointe: 'Copie de la carte renouvelée');
      final apres = {...mere, ...r1.patch!};
      final r2 = assRecoursAccepte(apres, c['cle'], role: 'comptable', date: '2026-12-09', auteur: 'Le comptable', reference: 'Courrier de l’assureur', ecritures: r1.ecritures);
      expect(r2.ok, isTrue, reason: '${r2.refus?.code} ${r2.refus?.motif}');
      final s = soldes(r2.ecritures);
      expect(s[c['debit']], c['montant']);
      expect(s[c['credit']], -(c['montant'] as num));
      final r3 = assRecoursAccepte({...apres, ...r2.patch!}, c['cle'], role: 'comptable', date: '2026-12-09', auteur: 'Le comptable', reference: 'Bis', ecritures: [...r1.ecritures, ...r2.ecritures]);
      expect(r3.refus!.code, 'RECOURS_DEJA_REVENU');
      expect(assRejetsATraiter([{...apres, ...r2.patch!}]).firstWhere((x) => x['cle'] == c['cle'])['etat'], 'accepte');
    });
  });

  group('ventilation d’un virement global', () {
    final x = mp(v['ventilation']);
    final meres = [for (final m in x['meres'] as List) mp(m)];
    final s = mp(x['saisie']);
    final att = mp(x['attendu']);
    ResultatVentilation ventiler({num? recu, List<M>? parts, num frais = 2000}) => assVentilerReglement(
        compagnieCode: '${s['compagnieCode']}',
        date: '${s['date']}',
        mode: s['mode'],
        reference: '${s['reference']}',
        montantRecu: recu ?? s['montantRecu'] as num,
        fraisBancaires: frais,
        parts: parts ?? [for (final p in s['parts'] as List) mp(p)],
        meres: meres,
        compteFrais: '631800',
        compteAttente: '471000',
        compteAibSubi: '449200');

    test('plusieurs factures, AIB retenue, frais bancaires et reste à ventiler : tout tombe juste', () {
      final r = ventiler();
      expect(r.ok, isTrue, reason: '${r.refus?.code} ${r.refus?.motif}');
      expect(ecart(r.ecritures).abs() < 0.001, isTrue);
      final b = r.bordereau!;
      for (final k in ['montantVerse', 'tresorerieParts', 'resteInitial', 'totalImpute']) {
        expect(b[k], att[k], reason: k);
      }
      final so = soldes(r.ecritures);
      for (final e in (att['soldes'] as Map).entries) {
        expect(so[e.key], e.value, reason: e.key);
      }
      expect(((b['parts'] as List).first as Map)['aibRetenu'], att['aibRetenuA']);
      expect(r.patches.keys, containsAll(['FMA', 'FMB']));
      expect(r.patches['FMB']!['etat'], 'reglee');
      expect(assResteAVentiler(b), att['resteInitial']);
    });

    test('le reste se ventile ensuite sur une facture (compte d’attente → créance de la compagnie), jamais au-delà', () {
      final b = {...ventiler().bordereau!, 'id': 'BRG1'};
      final rr = mp(x['reste']);
      final mereC = meres.firstWhere((m) => m['id'] == rr['mereId']);
      final trop = assVentilerReste(b, mereC, montant: rr['depasse'] as num, date: '2026-12-09');
      expect(trop.refus!.code, 'VENTILATION_RESTE_DEPASSE');
      final r = assVentilerReste(b, mereC, montant: rr['montant'] as num, date: '2026-12-09');
      expect(r.ok, isTrue, reason: '${r.refus?.code} ${r.refus?.motif}');
      final so = soldes(r.ecritures);
      for (final e in (rr['soldes'] as Map).entries) {
        expect(so[e.key], e.value, reason: e.key);
      }
      final apres = {...b, ...r.bordereau!};
      expect(assResteAVentiler(apres), 0);
      expect(assVentilerReste(apres, mereC, montant: 1, date: '2026-12-09').refus!.code, 'VENTILATION_SANS_RESTE');
    });

    test('refus nommés : parts au-delà du versement, autre compagnie, facture citée deux fois, compte des frais absent', () {
      expect(ventiler(recu: 1000).refus!.code, 'VENTILATION_DEPASSE_RECU');
      expect(ventiler(parts: [{'mereId': 'FMX', 'montant': 10000}]).refus!.code, 'VENTILATION_AUTRE_COMPAGNIE');
      expect(ventiler(parts: [{'mereId': 'FMA', 'montant': 100}, {'mereId': 'FMA', 'montant': 100}]).refus!.code, 'VENTILATION_EN_DOUBLE');
      final sansCompte = assVentilerReglement(
          compagnieCode: 'ASSUR', date: '2026-12-08', mode: 'virement', reference: 'R', montantRecu: 1000, fraisBancaires: 10, parts: const [], meres: meres, compteAttente: '471000');
      expect(sansCompte.refus!.code, 'VENTILATION_COMPTE_FRAIS');
      // La règle du règlement reste la seule : une part au-delà du dû de la facture est refusée par elle, préfixée du numéro.
      final r = ventiler(parts: [{'mereId': 'FMB', 'montant': 60000}], recu: 70000);
      expect(r.refus!.motif, startsWith('Facture FM-2026-0202'));
    });
  });

  test('l’échéance d’une facture à la compagnie : date du dépôt + délai contractuel', () {
    final e = mp(v['echeance']);
    expect(assEcheanceFactureCompagnie({'deposeeLe': e['deposeeLe'], 'dateEmission': '2026-11-20'}, {'delaiPaiementJours': e['delaiPaiementJours']}), e['attendu']);
    expect(assEcheanceFactureCompagnie({'deposeeLe': e['deposeeLe']}, {}), '', reason: 'sans délai sur la fiche, aucune échéance inventée');
  });

  group('tiers payant suspendu : comptant requis, refus nommé', () {
    final t = mp(v['tiersPayant']);
    final a = mp(t['compagnie']);
    final patient = {'id': 'P1', 'assureur': 'ASSUR', 'carteExpiration': '2027-12-31', 'souscripteurId': 'S1'};
    test('à la caisse et à l’accueil (répartition) : la part de l’assureur passe au comptant', () {
      final r = repartir(patient: patient, lignes: [{'libelle': 'Consultation', 'categorie': 'consultation', 'montant': 10000}], date: '2026-12-08', assureurs: [a]);
      expect(r.partAssureur, 0);
      expect(r.partPatient, 10000);
      expect(r.refusTiersPayant!.code, t['code']);
      expect(r.refusTiersPayant!.motif, t['motif']);
      final avant = repartir(patient: patient, lignes: [{'libelle': 'Consultation', 'categorie': 'consultation', 'montant': 10000}], date: '2026-12-07', assureurs: [a]);
      expect(avant.refusTiersPayant, isNull, reason: 'la suspension vaut à sa date d’effet');
    });
    test('à la pharmacie : les droits disent le refus', () {
      final d = stkDroitsPharmacie(patient: patient, couvertures: const [], souscripteurs: const [], garanties: const [], jour: '2026-12-08', assureurs: [a]);
      expect(d.couvert, isFalse);
      expect(d.motif, contains(t['motif'] as String));
    });
    test('suspendre exige un motif et la double validation Direction / Comptabilité, par deux personnes', () {
      final c = {'code': 'ASSUR', 'nom': 'COMPAGNIE D’ESSAI', 'statut': 'actif'};
      expect(assDemanderStatut(c, 'suspendu', motif: '', role: 'comptable', auteur: 'A', date: '2026-12-08').refus!.code, 'STATUT_MOTIF_OBLIGATOIRE');
      final d = assDemanderStatut(c, 'suspendu', motif: 'Impayés', role: 'comptable', auteur: 'A', date: '2026-12-08');
      expect(d.ok, isTrue);
      final enAttente = {...c, ...d.donnees!};
      expect(tiersPayantArreteLe([enAttente], 'ASSUR', '2026-12-08'), isNull, reason: 'une demande seule n’arrête rien');
      expect(assValiderStatut(enAttente, role: 'comptable', auteur: 'B', date: '2026-12-08').refus!.code, 'STATUT_VALIDATION_RESERVEE');
      expect(assValiderStatut(enAttente, role: 'direction', auteur: 'A', date: '2026-12-08').refus!.code, 'STATUT_MEME_PERSONNE');
      final ok = assValiderStatut(enAttente, role: 'direction', auteur: 'C', date: '2026-12-08');
      expect(ok.ok, isTrue);
      final suspendue = {...enAttente, ...ok.donnees!};
      expect(assStatutContrat(suspendue), 'suspendu');
      expect(tiersPayantArreteLe([suspendue], 'ASSUR', '2026-12-08')!.code, codeTiersPayantSuspendu);
    });
  });

  group('pièces exigées : un dossier « Pièce manquante » n’entre pas dans la facture à la compagnie', () {
    final p = mp(v['pieces']);
    final a = mp(p['compagnie']);
    final f = mp(p['facture']);
    test('les pièces manquantes, puis pointées', () {
      expect(assPiecesManquantes(f, a), p['manquantes']);
      final pointage = assPointerPieces(f, ['feuille_soins'], auteur: 'Agent', date: '2026-12-08T10:00:00').donnees!;
      expect(assPiecesManquantes({...f, 'bonPriseEnCharge': 'BON-1'}, a, pointages: [pointage]), isEmpty);
      expect(assPiecesManquantes(f, {'code': 'ASSUR'}), isEmpty, reason: 'une fiche sans exigence n’exige rien');
    });
    test('le brouillon de la facture à la compagnie est refusé en nommant les dossiers', () {
      final facture = {
        ...f,
        'souscripteur': 'Société A',
        'date': '2026-11-10',
        'montantTTC': 75000,
        'partPatient': 15000,
        'statut': 'actif',
        'lignes': [
          {'id': 'L1', 'designation': 'Acte', 'partAssureur': 60000}
        ],
      };
      final filles = assFillesMere([facture], 'ASSUR', 'COMPAGNIE D’ESSAI', '2026-11-01');
      final v1 = assProposerBrouillonMere(
          code: 'ASSUR', nom: 'COMPAGNIE D’ESSAI', periode: assPeriodesMere.first.$1, filles: filles, rap: assRapprocher(filles), depuis: '2026-11-01', auj: DateTime(2026, 12, 8), auteur: 'A', assureurs: [a]);
      expect(v1.refus!.code, 'PIECE_MANQUANTE');
      expect(v1.refus!.motif, contains('FN-2026-00301'));
      final v2 = assProposerBrouillonMere(
          code: 'ASSUR', nom: 'COMPAGNIE D’ESSAI', periode: assPeriodesMere.first.$1, filles: filles, rap: assRapprocher(filles), depuis: '2026-11-01', auj: DateTime(2026, 12, 8), auteur: 'A');
      expect(v2.ok, isTrue, reason: 'sans fiche de compagnie passée, rien n’est exigé (comportement d’avant)');
    });
  });
}
