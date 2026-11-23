import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart' as d;
import 'package:sigh_poste/donnees/facture_tiers_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/service_droits.dart';
import 'package:sigh_poste/donnees/tiers_poste.dart';

import 'm9_aide.dart';

/// LA FACTURE À UN TIERS AU POSTE (BE 1 à BE 12, 23/11/2026) : fiche du tiers, brouillon à plusieurs patients, décision de l'AIB hors caisse, émission (numéro provisoire sur un fileul rattaché,
/// définitif ailleurs), écritures équilibrées (D4 respectée), créance, règlement, lettrage, avoir dans la collection UNIQUE, migration de l'ancienne collection, convergence avec le relevé de M9.
const ifu = '1201555000123';
final jour = DateTime(2026, 11, 20, 10);

Magasin monde({bool fileul = false, String mode = ''}) {
  final m = magasin();
  ServiceDroits.de(m).fileulRattache = () => fileul;
  m.etiquettePoste = 'PF1';
  // Le barème d'origine n'arrête que le 5 % de « sans IFU actif » au 07/09/2026 : pour la pièce du 20/11, ce taux arrêté s'applique.
  final f1 = m.collection('factures'), f2 = m.collection('factures');
  f1.inserer({
    'id': 'FAC-T1',
    'numero': 'FN-T-0001',
    'patientId': 'PAT-T1',
    'patient': 'Patient Un',
    'patientCode': 'P/1',
    'statut': 'actif',
    'montantTTC': 30000,
    'lignes': [
      {'id': 'L1', 'designation': 'Consultation', 'montant': 10000, 'partAssureur': 0},
      {'id': 'L2', 'designation': 'Examen', 'montant': 20000, 'partAssureur': 5000},
    ],
  });
  f2.inserer({
    'id': 'FAC-T2',
    'numero': 'FN-T-0002',
    'patientId': 'PAT-T2',
    'patient': 'Patient Deux',
    'patientCode': 'P/2',
    'statut': 'actif',
    'montantTTC': 15000,
    'lignes': [
      {'id': 'L1', 'designation': 'Soins', 'montant': 15000, 'partAssureur': 0},
    ],
  });
  if (mode.isNotEmpty) {
    m.collection('parametres').inserer({'id': 'PAR-T', 'cle': d.cleTiersModeMontantDu, 'famille': 'caisse', 'type': 'choix', 'valeur': mode, 'dateEffet': '2026-01-01', 'version': 1, 'statut': 'actif'});
  }
  return m;
}

TiersPoste tp(Magasin m, String role) => TiersPoste(m, role: role, horloge: () => jour, auteur: 'Test');

/// Un tiers créé par le caissier ; l'IFU et le délai sont posés.
String tiers(Magasin m, {String role = 'caissier', Object? delai = 30}) {
  final r = tp(m, role).creerTiers({'nom': 'Entreprise Fictive SARL', 'ifu': ifu, 'type': 'entreprise', 'delaiPaiementJours': delai, 'dateEffet': '2026-01-01'});
  expect(r['ok'], isTrue, reason: '$r');
  return '${r['code']}';
}

Map<String, Object?> proposer(Magasin m, String code, {String role = 'caissier'}) => tp(m, role).proposer({
      'tiersCode': code,
      'lignes': [
        {'factureId': 'FAC-T1', 'ligneId': 'L1', 'montant': 10000},
        {'factureId': 'FAC-T2', 'ligneId': 'L1', 'montant': 15000},
      ],
    });

void main() {
  group('BE 1 : droits', () {
    test('le caissier tient le tiers, propose et émet ; il ne décide pas de l\'AIB ; le médecin ne fait rien', () {
      final m = monde();
      expect(tp(m, 'medecin').creerTiers({'nom': 'X', 'type': 'entreprise'})['code'], 'TIERS_RESERVE');
      final code = tiers(m);
      expect(code, 'TP-001');
      final p = proposer(m, code);
      expect(p['ok'], isTrue, reason: '$p');
      expect(tp(m, 'caissier').deciderAib(p['id'], {'appliquer': true, 'situation': 'ifu_inactif_ou_absent'})['code'], 'IMPUTATION_AIB_RESERVEE');
      expect(tp(m, 'caissier').emettre(p['id'])['code'], 'TIERS_AIB_DECISION_ABSENTE', reason: 'le caissier émet mais la décision d\'AIB manque');
      expect(tp(m, 'medecin').emettre(p['id'])['code'], 'FACTURE_TIERS_RESERVEE');
      expect(tp(m, 'caissier').delettrer('x', 'm')['code'], 'LETTRAGE_TIERS_RESERVE', reason: 'corriger : pas le caissier');
    });
  });

  group('BE 4 et BE 8 : une pièce, deux patients ; rang provisoire puis définitif', () {
    test('mère ou poste seul : numéro DÉFINITIF ; fileul rattaché : numéro PROVISOIRE du poste', () {
      final m = monde();
      final code = tiers(m);
      final p = proposer(m, code);
      expect((p['fiche'] as Map)['patientIds'], ['PAT-T1', 'PAT-T2']);
      expect(tp(m, 'comptable').deciderAib(p['id'], {'appliquer': true, 'situation': 'ifu_inactif_ou_absent'})['ok'], isTrue);
      final e = tp(m, 'caissier').emettre(p['id']);
      expect(e['ok'], isTrue, reason: '$e');
      expect(e['numero'], 'FT-2026-00001');
      expect(e['provisoire'], isFalse);

      final f = monde(fileul: true);
      final c2 = tiers(f);
      final p2 = proposer(f, c2);
      tp(f, 'da').deciderAib(p2['id'], {'appliquer': true, 'situation': 'ifu_inactif_ou_absent'});
      final e2 = tp(f, 'caissier').emettre(p2['id']);
      expect(e2['numero'], 'FT-2026-PROV-PF1-0001');
      expect(e2['provisoire'], isTrue);
      final suite = tp(f, 'caissier');
      final p3 = proposer(f, c2)['ok'];
      expect(p3, isFalse, reason: 'les lignes sont prises : une prestation ne se facture pas deux fois à un tiers');
      expect(suite.colFactures.parId(p2['id'])!['numero'], 'FT-2026-PROV-PF1-0001');
    });

    test('une pièce émise ne se réécrit jamais : la garde du magasin refuse la modification du montant', () {
      final m = monde();
      final code = tiers(m);
      final p = proposer(m, code);
      tp(m, 'comptable').deciderAib(p['id'], {'appliquer': false, 'motif': 'Exonéré'});
      tp(m, 'caissier').emettre(p['id']);
      expect(() => m.collection(d.colFacturesTiers).mettreAJour(p['id'], {'base': 1}), throwsA(isA<EcritureRefusee>()));
      m.collection(d.colFacturesTiers).mettreAJour(p['id'], {'statutMecef': 'a_verifier'});
    });
  });

  group('BE 2 et BE 6 : le montant dû et les écritures', () {
    int somme(Iterable<Map<String, Object?>> e, String k) => e.fold<int>(0, (n, x) => n + (x[k] as int));

    test('mode base + AIB (défaut) : 25 000 + 1 250 d\'AIB ; écriture équilibrée, AIB collecté au crédit, aucun AIB subi', () {
      final m = monde();
      final code = tiers(m);
      final p = proposer(m, code);
      tp(m, 'comptable').deciderAib(p['id'], {'appliquer': true, 'situation': 'ifu_inactif_ou_absent'});
      final e = tp(m, 'caissier').emettre(p['id']);
      expect([e['montantDu'], e['aib'], e['ecritureStatut']], [26250, 1250, 'passee']);
      final f = m.collection(d.colFacturesTiers).parId(p['id'])!;
      final ecr = [for (final id in f['ecritureIds'] as List) m.collection('ecritures').parId(id)!];
      expect(somme(ecr, 'debit'), somme(ecr, 'credit'), reason: 'RG-10');
      expect(somme(ecr, 'debit'), 26250);
      final comptes = comptesAibPourTest(m);
      expect(ecr.any((x) => x['compte'] == comptes.subi), isFalse, reason: 'D4');
      expect(ecr.every((x) => x['statut'] == 'brouillon'), isTrue);
      expect(f['modeMontantDu'], d.tiersModeBasePlusAib);
      expect(m.collection('audit').toutes.any((a) => a['action'] == 'Facture à un tiers : émission' && a['reference'] == 'FT-2026-00001'), isTrue, reason: 'RG-12');
    });

    test('mode AIB soustrait (réglage de clinique) : dû = base - AIB, AUCUNE écriture (AIB subi, D4), la pièce le dit ; sans AIB l\'écriture est passée', () {
      final m = monde(mode: d.tiersModeAibSoustrait);
      final code = tiers(m);
      final p = proposer(m, code);
      tp(m, 'comptable').deciderAib(p['id'], {'appliquer': true, 'situation': 'ifu_inactif_ou_absent'});
      final avant = m.collection('ecritures').toutes.length;
      final e = tp(m, 'caissier').emettre(p['id']);
      expect([e['montantDu'], e['aib'], e['ecritureStatut']], [23750, 1250, 'non_passee']);
      expect(m.collection('ecritures').toutes.length, avant, reason: 'aucune écriture d\'AIB subi');
      final f = m.collection(d.colFacturesTiers).parId(p['id'])!;
      expect(f['ecritureRaison'], d.ecritureNonPasseeAibSubi);
      expect('${f['ecritureMotif']}', contains('D4'));

      final m2 = monde(mode: d.tiersModeAibSoustrait);
      final c2 = tiers(m2);
      final p2 = proposer(m2, c2);
      tp(m2, 'comptable').deciderAib(p2['id'], {'appliquer': false, 'motif': 'Le tiers règle lui-même son AIB'});
      final e2 = tp(m2, 'caissier').emettre(p2['id']);
      expect([e2['montantDu'], e2['aib'], e2['ecritureStatut']], [25000, 0, 'passee']);
    });
  });

  group('BE 7 et BE 12 : créance, règlement, lettrage, avoir unique', () {
    test('créance = dû - lettrages ; trop-perçu non lettré ; délettrage motivé ; balance âgée ; échéance non calculable sans délai', () {
      final m = monde();
      final code = tiers(m, delai: null);
      final p = proposer(m, code);
      tp(m, 'comptable').deciderAib(p['id'], {'appliquer': true, 'situation': 'ifu_inactif_ou_absent'});
      tp(m, 'caissier').emettre(p['id']);
      final t = tp(m, 'comptable');
      expect(t.creance(m.collection(d.colFacturesTiers).parId(p['id'])!), 26250);
      final r = t.reglement({'tiersCode': code, 'montant': 30000, 'referencePaiement': 'VIR-1', 'mode': 'virement'});
      expect(r['ok'], isTrue, reason: '$r');
      expect(t.reglement({'tiersCode': code, 'montant': 30000, 'referencePaiement': 'vir-1', 'mode': 'virement'})['code'], 'REGLEMENT_TIERS_DEJA_SAISI');
      final l = t.lettrer(r['id'], [
        {'factureTiersId': p['id'], 'montant': 26250}
      ]);
      expect(l['ok'], isTrue, reason: '$l');
      expect(l['resteNonLettre'], 3750, reason: 'le trop-perçu reste non lettré, il ne se rend pas');
      final b = t.creances();
      expect(b['total'], 0);
      expect(b['nonLettre'], 3750);
      expect(t.delettrer((l['ids'] as List).first, '  ')['code'], 'LETTRAGE_TIERS_MOTIF_ABSENT');
      expect(t.delettrer((l['ids'] as List).first, 'Erreur de pièce')['ok'], isTrue);
      expect(t.colLettrages.toutes, hasLength(1), reason: 'archivé, jamais supprimé (RG-14)');
      final b2 = t.creances();
      expect(b2['total'], 26250);
      expect((b2['lignes'] as List).single['echeanceIncalculable'], 26250, reason: 'aucun délai convenu : non calculable, jamais zéro');
      expect(tp(m, 'caissier').lettrer(r['id'], [
        {'factureTiersId': p['id'], 'montant': 1}
      ])['code'], 'LETTRAGE_TIERS_RESERVE');
    });

    test('l\'avoir va dans la collection UNIQUE `avoirs`, contre-passe au prorata (écriture équilibrée) et réduit la créance ; le registre MECeF lit cette seule collection', () {
      final m = monde();
      final code = tiers(m);
      final p = proposer(m, code);
      tp(m, 'comptable').deciderAib(p['id'], {'appliquer': true, 'situation': 'ifu_inactif_ou_absent'});
      tp(m, 'caissier').emettre(p['id']);
      final avant = m.collection('avoirs').toutes.length;
      final r = emettreAvoirTiersPourTest(m, 'comptable', p['id'], 12500);
      expect(r.ok, isTrue, reason: '${r.refus?.code} ${r.refus?.motif}');
      expect(m.collection('avoirs').toutes.length, avant + 1);
      final a = r.fiche!;
      expect(a['type'], d.typeAvoirFactureTiers);
      expect(m.collection(d.colAvoirsTiersAncienne).toutes, isEmpty, reason: 'plus de collection à part');
      final f = m.collection(d.colFacturesTiers).parId(p['id'])!;
      expect(f['montantAvoirs'], 12500);
      expect(tp(m, 'comptable').creance(f), 26250 - 13125);
      final ecr = [for (final id in a['ecritureIds'] as List) m.collection('ecritures').parId(id)!];
      expect(ecr.fold<int>(0, (n, x) => n + (x['debit'] as int)), ecr.fold<int>(0, (n, x) => n + (x['credit'] as int)), reason: 'RG-10');
      expect(ecr.fold<int>(0, (n, x) => n + (x['credit'] as int)), 13125);
      expect(emettreAvoirTiersPourTest(m, 'caissier', p['id'], 100).refus!.code, 'TIERS_PAYEUR_RESERVE', reason: 'corriger : pas le caissier');
    });

    test("MIGRATION : l'ancienne collection `avoirsTiers` est versée dans `avoirs` (copie, ancienne fiche archivée) à l'ouverture, une seule fois", () {
      final m = Magasin({
        'avoirs': const <Map<String, Object?>>[],
        'avoirsTiers': [
          {'id': 'AVT00001', 'reference': 'AV-2026-0001', 'factureId': 'FTP1', 'montant': 5000, 'statut': 'actif', 'type': 'avoir_tiers_payeur'}
        ],
      });
      final avoirs = m.collection('avoirs');
      expect(avoirs.actives.map((a) => a['id']), ['AVT00001']);
      expect(avoirs.parId('AVT00001')!['migreDe'], 'avoirsTiers');
      expect(m.collection(d.colAvoirsTiersAncienne).actives, isEmpty, reason: 'archivée, jamais supprimée');
      expect(m.collection(d.colAvoirsTiersAncienne).toutes, hasLength(1));
      expect(m.collection('audit').toutes.any((a) => a['action'] == 'Migration' && a['reference'] == 'avoirsTiers vers avoirs'), isTrue);
    });
  });
}

d.CpdComptesAib comptesAibPourTest(Magasin m) => d.cpaComptesALaDate(m.collection(d.cpaCollection).actives, jour);

ResultatAvoirTiers emettreAvoirTiersPourTest(Magasin m, String role, Object? id, num montant) =>
    emettreAvoirTiers(m, role: role, maintenant: jour, factureId: '$id', motif: 'Erreur de période', montant: montant);
