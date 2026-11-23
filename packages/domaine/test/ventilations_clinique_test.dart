// LES VENTILATIONS NON NOMINATIVES (Direction, 23/11/2026, ADR-0007 amendé) : calcul, règle de cloisonnement RG13_PETIT_EFFECTIF (jamais un effectif < 5), schéma fermé, aucun nom.
import 'dart:convert';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

typedef F = Map<String, Object?>;

void main() {
  final maintenant = DateTime.utc(2026, 11, 23, 10);

  F facture(int i, String date, int paye, String mode, String categorie, {int reliquat = 0}) => {
        'id': 'F$i',
        'date': date,
        'patient': 'ZANTCHEDE Kadidja',
        'patientCode': 'CBG/1/26',
        'montantTTC': paye + reliquat,
        'montantPaye': paye,
        'reliquat': reliquat,
        'modePaiement': mode,
        'dernierReglement': {'date': '${date}T10:00:00.000Z', 'montant': paye, 'mode': mode},
        'lignes': [
          {'categorie': categorie, 'montantRegle': paye, 'payeLe': '${date}T10:00:00.000Z', 'designation': 'Consultation spécialisée'}
        ],
        'statut': 'actif',
      };

  IkEntree entree({List<F>? factures, List<F>? consultations, List<F>? produits, List<F>? lots}) => IkEntree(
      maintenant: maintenant,
      joursPeremption: 90,
      collections: {if (factures != null) 'factures': factures, if (consultations != null) 'consultations': consultations, if (produits != null) 'produits': produits, if (lots != null) 'lots': lots});

  Map<String, Object?> ligne(List l, String code) => (l.firstWhere((x) => (x as Map)['code'] == code) as Map).cast<String, Object?>();

  test('recettes par mode et par catégorie sur 7 et 30 jours : seules les périodes comptent', () {
    final f = <F>[
      for (var i = 0; i < 6; i++) facture(i, '2026-11-2${i % 3}', 1000, 'especes', 'consultation'),
      for (var i = 10; i < 17; i++) facture(i, '2026-11-10', 2000, 'tpe', 'analyse'),
    ];
    final v = ventCalculer(entree(factures: f));
    final r7 = (v['recettes'] as Map)['j7'] as Map, r30 = (v['recettes'] as Map)['j30'] as Map;
    expect(ligne(r7['modes'] as List, 'especes')['montant'], 6000);
    expect((r7['modes'] as List).any((x) => (x as Map)['code'] == 'tpe'), isFalse, reason: 'le 10/11 est hors des 7 jours');
    expect(ligne(r30['modes'] as List, 'tpe')['montant'], 14000);
    expect(ligne(r30['categories'] as List, 'analyse')['nb'], 7);
    expect(ventValider(v), isEmpty);
  });

  test('RG13_PETIT_EFFECTIF : jamais un effectif < 5 publié ; les petites lignes sont regroupées dans « autres », masqué s\'il reste sous le seuil', () {
    final f = <F>[
      for (var i = 0; i < 8; i++) facture(i, '2026-11-20', 500, 'especes', 'consultation'),
      for (var i = 20; i < 23; i++) facture(i, '2026-11-20', 9000, 'cheque', 'chirurgie'),
      facture(30, '2026-11-20', 7000, 'virement', 'imagerie'),
    ];
    final v = ventCalculer(entree(factures: f));
    final modes = ((v['recettes'] as Map)['j7'] as Map)['modes'] as List;
    expect(ligne(modes, 'especes')['nb'], 8);
    expect(modes.any((x) => (x as Map)['code'] == 'cheque'), isFalse);
    // 3 chèques + 1 virement = 4 < 5 : « autres » est MASQUÉ, ni nombre ni montant.
    final autres = ligne(modes, ventCodeAutres);
    expect(autres['nb'], isNull);
    expect(autres['montant'], isNull);
    final brut = jsonEncode(v);
    expect(brut.contains('9000'), isFalse);
    expect(brut.contains('7000'), isFalse);
    expect(ventValider(v), isEmpty);
    // Avec 5 petites pièces regroupées, « autres » devient visible.
    final f2 = [...f, facture(31, '2026-11-20', 100, 'virement', 'imagerie')];
    final autres2 = ligne(((ventCalculer(entree(factures: f2))['recettes'] as Map)['j7'] as Map)['modes'] as List, ventCodeAutres);
    expect(autres2['nb'], 5);
  });

  test('fréquentation par service ; créances par tranche ; stocks critiques par catégorie (comptes seulement)', () {
    final consultations = <F>[
      for (var i = 0; i < 6; i++) {'id': 'C$i', 'date': '2026-11-22', 'specialite': 'cardiologie', 'patient': 'ZANTCHEDE Kadidja', 'motif': 'Paludisme grave'},
      for (var i = 10; i < 13; i++) {'id': 'C$i', 'date': '2026-11-22', 'specialite': 'medecine-travail'},
    ];
    final factures = <F>[
      for (var i = 0; i < 5; i++) facture(i, '2026-11-15', 100, 'especes', 'acte', reliquat: 1000),
      for (var i = 10; i < 17; i++) facture(i, '2026-08-01', 100, 'especes', 'acte', reliquat: 2000),
      facture(30, '2026-10-01', 100, 'especes', 'acte', reliquat: 500),
    ];
    final produits = <F>[
      for (var i = 0; i < 6; i++) {'id': 'PRD$i', 'code': 'MED-$i', 'categorie': 'medicament', 'seuilAlerte': 10, 'stock': 2},
      {'id': 'PRD90', 'code': 'REA-1', 'categorie': 'reactif', 'seuilAlerte': 10, 'stock': 1},
    ];
    final lots = <F>[
      for (var i = 0; i < 5; i++) {'produitId': 'PRD$i', 'quantiteRestante': 3, 'datePeremption': '2026-10-01'},
    ];
    final v = ventCalculer(entree(factures: factures, consultations: consultations, produits: produits, lots: lots));
    final freq = (v['frequentation'] as Map)['j7'] as List;
    expect(ligne(freq, 'cardiologie')['nb'], 6);
    expect(ligne(freq, ventCodeAutres)['nb'], isNull, reason: '3 consultations de médecine du travail : sous le seuil');
    final cr = v['creances'] as List;
    expect(ligne(cr, 't0_30')['montant'], 5000);
    expect(ligne(cr, 't90_plus')['nb'], 7);
    // Une seule facture dans la tranche 31-60 : la tranche est MASQUÉE telle quelle (ni nombre, ni montant), jamais un effectif de 1.
    expect(ligne(cr, 't31_60')['nb'], isNull);
    expect(ligne(cr, 't31_60')['montant'], isNull);
    final st = v['stocks_critiques'] as List;
    final med = ligne(st, 'medicament');
    expect(med['sous_seuil'], 6);
    expect(med['perimes'], 5);
    expect(med['proches_peremption'], isNull);
    expect(st.any((x) => (x as Map)['code'] == 'reactif'), isFalse);
    expect(ventValider(v), isEmpty);
  });

  test('une collection jamais reçue : « non disponible » (null), jamais zéro', () {
    final v = ventCalculer(entree());
    expect((v['recettes'] as Map)['j7'], isNull);
    expect((v['frequentation'] as Map)['j30'], isNull);
    expect(v['creances'], isNull);
    expect(v['stocks_critiques'], isNull);
    expect(ventValider(v), isEmpty);
  });

  test('aucune chaîne libre ni nom ne sort : codes de forme imposée seulement', () {
    final f = [for (var i = 0; i < 9; i++) facture(i, '2026-11-22', 1500, 'Espèces / Caisse n°1', 'Consultation spécialisée')];
    final v = ventCalculer(entree(factures: f, consultations: [for (var i = 0; i < 9; i++) {'id': 'C$i', 'date': '2026-11-22', 'specialite': 'Pédiatrie générale'}]));
    final brut = jsonEncode(v);
    for (final interdit in ['ZANTCHEDE', 'Kadidja', 'CBG/1/26', 'Consultation spécialisée', 'Pédiatrie']) {
      expect(brut.contains(interdit), isFalse, reason: interdit);
    }
    for (final c in ikChaines(v)) {
      if (c == 'seuil' || c.isEmpty) continue;
      expect(RegExp(r'^[a-z0-9_]{1,40}$').hasMatch(c), isTrue, reason: c);
    }
    expect(brut.contains('pediatrie_generale'), isTrue);
  });

  group('le schéma fermé refuse', () {
    Map<String, Object?> sain() => ventCalculer(entree(factures: [for (var i = 0; i < 6; i++) facture(i, '2026-11-22', 1000, 'especes', 'acte')]));

    test('un effectif sous le seuil, un montant sans effectif, un champ en trop, un code libre, un seuil abaissé', () {
      expect(ventValider(sain()), isEmpty);
      final a = jsonDecode(jsonEncode(sain())) as Map<String, Object?>;
      (((a['recettes'] as Map)['j7'] as Map)['modes'] as List)[0]['nb'] = 3;
      expect(ventValider(a).join(' '), contains(ventRegleCloisonnement));
      final b = jsonDecode(jsonEncode(sain())) as Map<String, Object?>;
      (((b['recettes'] as Map)['j7'] as Map)['modes'] as List)[0]['nb'] = null;
      expect(ventValider(b).join(' '), contains('sans effectif visible'));
      final c = jsonDecode(jsonEncode(sain())) as Map<String, Object?>;
      c['patients'] = ['ZANTCHEDE'];
      expect(ventValider(c).join(' '), contains('champ inattendu'));
      final d = jsonDecode(jsonEncode(sain())) as Map<String, Object?>;
      (((d['recettes'] as Map)['j7'] as Map)['modes'] as List)[0]['code'] = 'ZANTCHEDE Kadidja';
      expect(ventValider(d).join(' '), contains('code de forme imposée'));
      final e = jsonDecode(jsonEncode(sain())) as Map<String, Object?>;
      e['seuil'] = 1;
      expect(ventValider(e).join(' '), contains('seuil'));
    });

    test('le message du téléphone porte les ventilations et les revérifie', () {
      final inst = (jsonDecode(jsonEncode(ikCalculer(entree(factures: [facture(1, '2026-11-22', 1, 'especes', 'acte')])))) as Map).cast<String, Object?>();
      final msg = mobConstruireTableauDirection(instantane: inst, comptes: const [], libellesElements: const {}, maintenant: maintenant, ventilations: sain());
      expect(mobValiderTableauDirection(msg), isEmpty);
      expect(mobDecoderTableauDirection(msg).ventilations, isNotNull);
      final trop = {...msg, 'ventilations': {...sain(), 'seuil': 1}};
      expect(mobValiderTableauDirection(trop), isNotEmpty);
    });
  });
}
