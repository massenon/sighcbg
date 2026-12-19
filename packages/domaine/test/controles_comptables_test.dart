// CONTRÔLES COMPTABLES DE BOUT EN BOUT (exigés par l'expert-comptable de la Direction, passe d'intégration du 08/12/2026). Chaque groupe porte la lettre du contrôle ;
// les contrôles déjà prouvés ailleurs sont rappelés par leur fichier, ceux qui manquaient sont écrits ici. Aucune règle nouvelle : les moteurs du domaine sont appelés
// tels quels, les comptes sont ceux du référentiel en vigueur (graines validées le 07/12/2026).
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

typedef F = Map<String, Object?>;

num somme(Iterable<F> l, String k) => l.fold<num>(0, (a, e) => a + ((e[k] as num?) ?? 0));

void main() {
  final r = CpaComptesSyscohada.enVigueur();

  group('a. aucune écriture déséquilibrée ; une écriture validée est intangible', () {
    test('les écritures automatiques de caisse naissent équilibrées (brouillon), quel que soit le cas : espèces, part assurée, caution, régularisation', () {
      final cas = <(F, double, bool)>[
        ({'id': 'F1', 'numero': 'FN-1', 'patient': 'ESSAI'}, 10000, false),
        ({'id': 'F2', 'numero': 'FN-2', 'patient': 'ESSAI', 'partAssurance': 16000, 'assureur': 'Compagnie'}, 1000, false),
        ({'id': 'F3', 'numero': 'FN-3', 'patient': 'ESSAI'}, 30000, true),
        ({'id': 'F4', 'numero': 'FN-4', 'patient': 'ESSAI', 'creanceTransferee': true}, 2500, false),
      ];
      for (final (f, m, caution) in cas) {
        final e = ecritureEncaissementSur(f, m, '2026-12-08', const [], caution: caution);
        expect(e, isNotEmpty, reason: '${f['id']}');
        expect(somme(e, 'debit'), somme(e, 'credit'), reason: 'RG-10 ${f['id']}');
        expect(e.every((x) => x['statut'] == 'brouillon' && x['journal'] == 'CAI'), isTrue);
        expect(cpaRefusEquilibreAuto(e), isNull);
      }
    });
    test('une liste automatique déséquilibrée est refusée en la nommant AVANT toute écriture (garde du magasin)', () {
      final l = <F>[
        {'numero': 'CAI-2026-00001', 'compte': r.creancePatient, 'debit': 1000, 'credit': 0},
        {'numero': 'CAI-2026-00001', 'compte': '706000', 'debit': 0, 'credit': 900},
      ];
      final refus = cpaRefusEquilibreAuto(l, origine: 'Caisse');
      expect(refus?.code, cpaCodeDesequilibre);
      expect(() => cpaExigerEquilibre(l, origine: 'Caisse'), throwsA(isA<CpaRefus>()));
    });
    test('la saisie manuelle : une pièce VALIDÉE déséquilibrée est refusée ; un brouillon déséquilibré ne se valide jamais', () {
      final lignes = [
        {'compte': '601100', 'debit': 5000, 'credit': 0},
        {'compte': r.caution, 'debit': 0, 'credit': 4000},
      ];
      expect(
          () => cpaEcrituresDeSaisie(date: '2026-12-08', journal: 'OD', libelle: 'Essai', centreCout: '', piece: '', lignes: lignes, statut: 'validee', exercice: 2026, toutes: const []),
          throwsA(isA<CpaRefus>()));
      final brouillon = cpaEcrituresDeSaisie(date: '2026-12-08', journal: 'OD', libelle: 'Essai', centreCout: '', piece: '', lignes: lignes, statut: 'brouillon', exercice: 2026, toutes: const []);
      expect(() => cpaValiderPiece(brouillon, brouillon.first), throwsA(isA<CpaRefus>()));
    });
    test('une écriture validée ne se modifie ni ne s’archive : correction par contre-passation seulement', () {
      final v = <String, Object?>{'id': 'E1', 'numero': 'OD-2026-00001', 'date': '2026-12-01', 'journal': 'OD', 'compte': '601100', 'debit': 1000, 'credit': 0, 'libelle': 'Achat', 'statut': 'validee'};
      expect(cpaGardeEcritureValidee('archiver', v, v), contains(cpaCodeEcritureIntangible));
      expect(cpaGardeEcritureValidee('modifier', {...v, 'debit': 900}, v), contains(cpaCodeEcritureIntangible));
      // Rappel : la contre-passation et ses refus nommés sont prouvés par cpa_contrepassation_test.dart.
    });
  });

  group('b. numérotation continue des journaux, sans trou ni doublon', () {
    test('CAI : une pièce par facture encaissée, rangs 1 à n de l’année ; un second versement de la même facture garde son numéro', () {
      final ecr = <F>[];
      for (var i = 1; i <= 6; i++) {
        ecr.addAll(ecritureEncaissementSur({'id': 'F$i', 'numero': 'FN-$i', 'patient': 'ESSAI'}, 1000, '2026-12-08', ecr));
      }
      ecr.addAll(ecritureEncaissementSur({'id': 'F3', 'numero': 'FN-3', 'patient': 'ESSAI'}, 500, '2026-12-08', ecr));
      final numeros = {for (final e in ecr) '${e['pieceId']}': '${e['numero']}'};
      expect(numeros.values.toList(), [for (var i = 1; i <= 6; i++) 'CAI-2026-${'$i'.padLeft(5, '0')}']);
      expect(ecr.where((e) => e['pieceId'] == 'F3').map((e) => e['numero']).toSet(), {'CAI-2026-00003'});
    });
    test('chaque journal a sa série (BQ, BQE, OD…) ; une pièce archivée garde son rang, jamais réutilisé', () {
      final toutes = <F>[];
      for (final j in ['BQ', 'BQE', 'OD', 'BQ', 'OD', 'BQ']) {
        toutes.add({'numero': cpaNumeroPiece(j, 2026, toutes), 'journal': j});
      }
      expect(toutes.map((e) => e['numero']), ['BQ-2026-00001', 'BQE-2026-00001', 'OD-2026-00001', 'BQ-2026-00002', 'OD-2026-00002', 'BQ-2026-00003']);
      toutes.last['statut'] = 'archive';
      expect(cpaNumeroPiece('BQ', 2026, toutes), 'BQ-2026-00004');
      expect(cpaNumeroPiece('BQ', 2027, toutes), 'BQ-2027-00001');
    });
    // LIMITE (dite au relevé d'intégration) : le rang est tiré sur le poste qui écrit, sans plage réservée pour les écritures ; deux fileuls hors ligne peuvent tirer le
    // même rang. Le doublon est alors MARQUÉ à la fusion (apps/poste/test/pont_regles_test.dart), il n'est pas empêché. Question posée à la Direction et au comptable.
  });

  group('c. caution et rejets d’assurance (comptes validés le 07/12/2026)', () {
    test('caution : encaissement au crédit de 419100 ; imputation à la sortie 419100 au débit, 411110 au crédit ; équilibrées', () {
      expect(r.caution, '419100');
      final sortie = cpaLignesCautionSortie(30000, comptePrestations: '706000');
      expect(somme(sortie, 'debit'), somme(sortie, 'credit'));
      expect(sortie.where((e) => e['compte'] == '419100').single['debit'], 30000);
      expect(sortie.where((e) => e['compte'] == '411110' && (e['credit'] as num) > 0).single['credit'], 30000);
      // L'encaissement (crédit 419100 contre la trésorerie) est prouvé par caisse_ecrans_test.dart (« la CAUTION crédite 4191 »).
    });
    test('rejet : les comptes des trois issues sont ceux du référentiel validé', () {
      expect([r.creancePatient, r.creanceCompagnie, r.creanceLitigieuse, r.perteCreance, r.perteCreanceHao], ['411110', '411120', '416100', '651100', '831000']);
      // Les trois issues équilibrées, le retour 416100 → 411120 au recours accepté et le refus au-delà du seuil : ass_recouvrement_test.dart (issues A, B, C) et
      // cpa_syscohada_test.dart (un vecteur par schéma d'écriture, PERTE_HAO_DECISION_REQUISE, retour unique de la créance litigieuse).
    });
  });

  group('d. stock : PAMP des médicaments, pertes jamais en 651100', () {
    test('le PAMP est la moyenne pondérée recalculée à chaque entrée ; valeur = quantité × PAMP courant', () {
      var stock = 0, pamp = 0 as num;
      final suite = <num>[];
      for (final (q, prix) in [(10, 100), (30, 140), (20, 95)]) {
        pamp = pampApresEntree(stock: stock, pamp: pamp, quantite: q, prix: prix);
        stock += q;
        suite.add(pamp);
      }
      // Arrondi au franc à chaque entrée (la formule unique) : 100, puis (10×100 + 30×140) / 40 = 130, puis (40×130 + 20×95) / 60 = 118,33 → 118.
      expect(suite, [100, 130, 118]);
      expect(stock * pamp, 60 * 118, reason: 'valeur du stock = quantité × PAMP courant');
      expect((stock * pamp - (10 * 100 + 30 * 140 + 20 * 95)).abs(), lessThan(stock * 0.5 + 1), reason: 'l’écart à la valeur d’achat ne tient qu’à l’arrondi au franc');
    });
    test('le compte de perte de stock : 6031 / 6032 ou 658 au choix du comptable, jamais 651', () {
      expect(r.perteStock.startsWith('603') || r.perteStock.startsWith('658'), isTrue);
      expect(r.perteStock.startsWith('651'), isFalse);
      // Le refus d'un compte 651 au réglage (COMPTE_REFERENTIEL_INVALIDE) : cpa_syscohada_test.dart ; le prix de cession = PAMP pour les seuls médicaments, l'autre
      // article au prix proposé puis validé : apps/poste/test/prix_achat_reception_test.dart.
    });
  });

  group('e. rapprochement MECeF ↔ comptabilité (encaissement, cas B)', () {
    const jour = '2026-12-08';
    // F1 payée comptant ; F2 assurée, le patient verse 1 000 ; F3 à crédit, soldée par un avoir normalisé ; F4 bon du personnel (hors MECeF) ; F5 non normalisée mais
    // encaissée (dite à part) ; F6 assurée à 100 %, rien encaissé ; F7 réglée par la caution.
    final f = <F>[
      {'id': 'F1', 'numero': 'FN-1', 'statutMecef': 'valide', 'montantTTC': 10000, 'partPatient': 10000, 'reliquat': 0},
      {'id': 'F2', 'numero': 'FN-2', 'statutMecef': 'valide', 'montantTTC': 20000, 'partPatient': 4000, 'partAssurance': 16000, 'assureur': 'Compagnie', 'reliquat': 3000},
      {'id': 'F3', 'numero': 'FN-3', 'statutMecef': 'valide', 'montantTTC': 5000, 'partPatient': 5000, 'reliquat': 0},
      {'id': 'F4', 'numero': 'FN-4', 'statutMecef': 'valide', 'montantTTC': 8000, 'partPersonnel': 8000, 'priseEnChargePersonnel': true, 'reliquat': 0},
      {'id': 'F5', 'numero': 'FN-5', 'statutMecef': 'en_attente', 'montantTTC': 2000, 'partPatient': 2000, 'reliquat': 0},
      {'id': 'F6', 'numero': 'FN-6', 'statutMecef': 'valide', 'montantTTC': 7000, 'partPatient': 0, 'partAssurance': 7000, 'assureur': 'Compagnie', 'reliquat': 0},
      {'id': 'F7', 'numero': 'FN-7', 'statutMecef': 'valide', 'montantTTC': 30000, 'partPatient': 30000, 'reliquat': 0},
      {'id': 'PF', 'numero': 'PF-1', 'proforma': true, 'statutMecef': 'valide', 'montantTTC': 99999},
    ];
    final avoirs = <F>[
      {'id': 'AV1', 'reference': 'FA-1', 'factureId': 'F3', 'montant': 5000, 'statutMecef': 'valide'},
    ];
    List<F> journal() {
      final e = <F>[];
      e.addAll(ecritureEncaissementSur(f[0], 10000, jour, e));
      e.addAll(ecritureEncaissementSur(f[1], 1000, jour, e));
      e.addAll(ecritureEncaissementSur(f[4], 2000, jour, e));
      e.addAll(ecritureEncaissementSur(f[6], 30000, jour, e, caution: true));
      // Règlement partiel de la compagnie (10 000) puis perte courante de 2 000 sur le reste.
      e.addAll([
        {'numero': 'BQ-2026-00001', 'pieceId': 'MERE1', 'compte': '521100', 'debit': 10000, 'credit': 0},
        {'numero': 'BQ-2026-00001', 'pieceId': 'MERE1', 'compte': r.creanceCompagnie, 'debit': 0, 'credit': 10000},
        {'numero': 'RCA-2026-00001', 'pieceId': 'MERE1', 'compte': r.perteCreance, 'debit': 2000, 'credit': 0},
        {'numero': 'RCA-2026-00001', 'pieceId': 'MERE1', 'compte': r.creanceCompagnie, 'debit': 0, 'credit': 2000},
      ]);
      return e;
    }

    test('l’identité tient : FV − FA − reste à encaisser − pertes = encaissements comptabilisés', () {
      final e = journal();
      expect(somme(e, 'debit'), somme(e, 'credit'), reason: 'RG-10 sur tout le journal');
      final x = rapprocherMecefComptabilite(factures: f, avoirs: avoirs, ecritures: e, piecesCompagnies: ['MERE1']);
      expect(x.facturesNormalisees, 5, reason: 'F4 (bon du personnel), F5 (non normalisée) et la pro-forma sont hors registre');
      expect(x.totalFacturesNormalisees, 10000 + 20000 + 5000 + 7000 + 30000);
      expect(x.totalAvoirsNormalises, 5000);
      expect(x.creditsPatients, 3000);
      expect(x.partsAssureursNonConstatees, 7000);
      expect(x.creancesCompagnies, 16000 - 10000 - 2000);
      expect(x.pertesConstatees, 2000);
      expect(x.encaissementsComptabilises, 10000 + 1000 + 30000 + 10000);
      expect(x.encaissementsHorsVentes, 2000, reason: 'encaissé sans normalisation : dit, jamais compensé');
      expect(x.ecart, 0);
      expect(x.concorde, isTrue);
    });
    test('un encaissement non comptabilisé, ou une facture normalisée oubliée, fait un écart nommé', () {
      final e = journal()..removeWhere((l) => l['pieceId'] == 'F1');
      final x = rapprocherMecefComptabilite(factures: f, avoirs: avoirs, ecritures: e, piecesCompagnies: ['MERE1']);
      expect(x.ecart, -10000);
      expect(x.concorde, isFalse);
      final y = rapprocherMecefComptabilite(factures: [...f, {'id': 'F8', 'statutMecef': 'valide', 'montantTTC': 4000, 'reliquat': 0}], avoirs: avoirs, ecritures: journal(), piecesCompagnies: ['MERE1']);
      expect(y.ecart, -4000);
    });
    test('une écriture archivée ne compte pas', () {
      final e = [for (final l in journal()) l['pieceId'] == 'F1' ? {...l, 'statut': 'archive'} : l];
      expect(rapprocherMecefComptabilite(factures: f, avoirs: avoirs, ecritures: e, piecesCompagnies: ['MERE1']).ecart, -10000);
    });
  });

  group('f. séparation des tâches (matrice engendrée et gestes réservés d’origine)', () {
    final rbac = (jsonDecode(File('../rbac/data/rbac.json').readAsStringSync()) as Map).cast<String, Object?>();
    final parRole = (rbac['parRole'] as Map).cast<String, Object?>();
    Map<String, Object?> ecrans(String role) => (parRole[role] as Map).cast<String, Object?>();
    List<int> droits(String role, String ecran) => ((ecrans(role)[ecran] as List?) ?? const [0, 0, 0]).cast<int>();
    final g = gestesOrigine();

    test('le caissier n’écrit aucune écriture comptable : aucun écran de la comptabilité (M12) dans sa ligne', () {
      expect(ecrans('caissier').keys.where((k) => k.startsWith('m12-')), isEmpty);
      expect(droits('comptable', 'm12-ecritures'), [1, 1, 1], reason: 'le comptable saisit et valide les pièces');
    });
    test('le caissier propose un remboursement, il ne le valide pas (décision du 06/12/2026 : droit « annuler » de l’écran, geste réservé)', () {
      expect(droits('caissier', 'm8-remboursements')[2], 0);
      expect(g.peut('caissier', gesteCaisseValiderBonRetour), isFalse);
      expect(g.peut('caissier', gesteCaisseValiderCloture), isFalse);
      final avoir = {'id': 'AV1', 'reference': 'AV-1', 'factureId': 'F1', 'factureNumero': 'FN-1', 'patientId': 'P1', 'patient': 'Essai', 'montant': 6000, 'remboursement': 'creance', 'statut': 'actif'};
      final bon = proposerBon(avoir: avoir, bons: const [], mouvements: const [], id: 'B', montant: 1000, motifCode: 'erreur_facturation', utilisateur: 'caissier1', maintenant: '2026-12-08T10:00:00').fiche!;
      expect(validerBon(bon: bon, utilisateur: 'caissier1', role: 'caissier', gestes: g, maintenant: 'x').refus!.code, codeBonGesteReserve);
      expect(validerBon(bon: bon, utilisateur: 'comptable1', role: 'comptable', gestes: g, maintenant: 'x').ok, isTrue);
    });
    test('personne ne valide son propre lot de primes', () {
      final lot = <String, Object?>{'id': 'L1', 'reference': 'PRIMES-2026-12', 'mois': '2026-12', 'etat': 'brouillon', 'preparePar': 'Agent A', 'lignesGardes': [
          {'employeId': 'A1', 'primeGarde': 2000, 'primePermanence': 0, 'primesFixes': 0, 'honoraireRegime': 0}
        ]};
      expect(rh2ValiderLotPrimes(lot, variables: const [], auteur: 'Agent A', instant: 'i').refus!.code, 'LOT_AUTO_VALIDATION');
      expect(rh2ValiderLotPrimes(lot, variables: const [], auteur: 'Agent B', instant: 'i').refus, isNull);
    });
    test('la perte au-delà du seuil est réservée à la Direction : le comptable n’a pas le geste de validation de la Direction', () {
      // Le poste passe `autoriseAuDela: gestes.peut(role, valider_ref_direction)` (apps/poste/lib/donnees/facture_compagnie_poste.dart) ; le refus
      // PERTE_AU_DELA_DU_PLAFOND / PERTE_SEUIL_NON_REGLE du moteur est prouvé par ass_recouvrement_test.dart.
      expect(g.peut('comptable', gesteValiderRefDirection), isFalse);
      expect(g.peut('caissier', gesteValiderRefDirection), isFalse);
      expect(g.peut('direction', gesteValiderRefDirection), isTrue);
    });
  });

  group('g. aucune constante métier en dur', () {
    test('les comptes lus par les moteurs viennent du référentiel réglable (graines validées), pas d’un littéral', () {
      final autre = CpaComptesSyscohada.depuis((cle) => cle == cpaCleCompteCaution ? '419900' : null);
      expect(autre.caution, '419900', reason: 'un réglage en base l’emporte sur la graine');
      expect(cpaLignesCautionSortie(100, comptePrestations: '706000', comptes: autre).any((e) => e['compte'] == '419900'), isTrue);
      // Le cliquet des valeurs en dur (tools/baguidi/inventaire-en-dur.mjs, familles A à H) et le contrôle d'identité sont lancés à la passe d'intégration.
    });
  });
}
