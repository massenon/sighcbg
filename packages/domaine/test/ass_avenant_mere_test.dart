// L'AVENANT AUTOMATIQUE À LA FACTURE MENSUELLE DE L'ASSUREUR (décision de l'utilisateur du 10/12/2026). Vecteurs : test/vecteurs/ass_avenant_mere.json.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

void main() {
  final v = lireVecteurs('ass_avenant_mere');
  final meres = liste(v['facturesMere']);
  Map<String, Object?>? mere(Object? id) => id == null ? null : meres.where((m) => m['id'] == id).firstOrNull;

  group('cible de l’avenant', () {
    for (final c in liste(v['cibles'])) {
      test('${c['nom']}', () {
        final r = assCibleAvenant(c['numero'], meres);
        expect(r?.mere['id'], c['mere']);
        expect(r?.avenantOuvert?['id'], c['ouvert']);
      });
    }
  });

  group('avenant d’une régularisation', () {
    for (final c in liste(v['avenants'])) {
      test('${c['nom']}', () {
        final a = (c['attendu']! as Map).cast<String, Object?>();
        final r = assAvenantMere(
            mere: mere(c['mere']),
            ancienne: (c['ancienne']! as Map).cast(),
            avoir: (c['avoir']! as Map).cast(),
            nouvelles: liste(c['nouvelles']),
            auteur: 'Agent Essai',
            jour: '2026-12-10',
            facturesMere: meres);
        expect(r.refus, isNull, reason: '${r.refus?.code}');
        final d = r.donnees!;
        for (final k in const ['ecart', 'aReclamer', 'aRendre', 'montantReclame', 'rangAvenant']) {
          expect(d[k], a[k], reason: k);
        }
        expect(d['piecesFilles'], a['piecesFilles']);
        expect(d['horsAvenant'], a['horsAvenant']);
        expect([for (final l in d['lignesAvenant']! as List) (l as Map)['partAssureur']], a['lignes']);
        expect(d['etat'], assEtatMereBrouillon, reason: 'il naît en brouillon, sans numéro');
        expect(d['numero'], isNull);
        expect(assEstAvenant(d), isTrue);
        expect(d['proposePar'], 'Agent Essai', reason: 'RG-12 : l’auteur est nommé');
        // L'écart est la somme signée des lignes.
        expect(assTotauxAvenant([for (final l in d['lignesAvenant']! as List) (l as Map).cast<String, Object?>()]).ecart, a['ecart']);
      });
    }

    test('un avenant encore en brouillon reçoit la régularisation suivante (patch, aucune nouvelle pièce)', () {
      final premier = assAvenantMere(
              mere: mere('FM1'),
              ancienne: {'numero': 'FN-2026-0010', 'montantTTC': 20000, 'partAssurance': 10000, 'assureur': 'ASS1'},
              avoir: {'reference': 'AV-1', 'montant': 20000},
              nouvelles: [
                {'numero': 'FN-2026-0040', 'partAssurance': 12000, 'assureur': 'ASS1'}
              ],
              auteur: 'Agent Essai',
              jour: '2026-12-10',
              facturesMere: meres)
          .donnees!;
      final ouvert = {...premier, 'id': 'AV2', 'statut': 'actif'};
      final toutes = [...meres, ouvert];
      final cible = assCibleAvenant('FN-2026-0040', toutes)!;
      expect(cible.mere['id'], 'FM1');
      expect(cible.avenantOuvert?['id'], 'AV2');
      final second = assAvenantMere(
          mere: cible.mere,
          avenantOuvert: cible.avenantOuvert,
          ancienne: {'numero': 'FN-2026-0011', 'montantTTC': 30000, 'partAssurance': 24000, 'assureur': 'ASS1'},
          avoir: {'reference': 'AV-2', 'montant': 30000},
          nouvelles: [
            {'numero': 'FN-2026-0041', 'partAssurance': 20000, 'assureur': 'ASS1'}
          ],
          auteur: 'Agent Essai',
          jour: '2026-12-11',
          facturesMere: toutes);
      final d = second.donnees!;
      expect(d.containsKey('nature'), isFalse, reason: 'un patch, pas une nouvelle pièce');
      expect(d['piecesFilles'], ['FN-2026-0040', 'FN-2026-0041']);
      expect(d['ecart'], (12000 - 10000) + (20000 - 24000));
      final encore = assAvenantMere(mere: cible.mere, avenantOuvert: {...ouvert, ...d}, ancienne: const {'numero': 'FN-2026-0011'}, avoir: const {'reference': 'AV-2', 'montant': 1}, auteur: 'A', jour: '2026-12-11');
      expect(encore.refus?.code, 'AVENANT_AVOIR_DEJA_REPRIS');
    });
  });

  group('refus nommés', () {
    for (final c in liste(v['refus'])) {
      test('${c['nom']}', () {
        final r = assAvenantMere(
            mere: mere(c['mere']),
            ancienne: const {'numero': 'FN-2026-0012', 'montantTTC': 1000, 'partAssurance': 500},
            avoir: (c['avoir'] as Map?)?.cast(),
            auteur: 'Agent Essai',
            jour: '2026-12-10',
            facturesMere: meres);
        expect(r.refus?.code, c['code']);
        expect(r.refus!.motif, isNotEmpty);
        expect(r.refus!.geste, isNotEmpty);
      });
    }
  });

  group('validation de l’avenant (même cycle que la facture mensuelle)', () {
    test('numéro dérivé de la facture d’origine, date d’émission, état transmis', () {
      final a = assAvenantMere(
              mere: mere('FM1'),
              ancienne: const {'numero': 'FN-2026-0010', 'montantTTC': 20000, 'partAssurance': 10000, 'assureur': 'ASS1'},
              avoir: const {'reference': 'AV-9', 'montant': 20000},
              auteur: 'Agent Essai',
              jour: '2026-12-10',
              facturesMere: meres)
          .donnees!;
      final v = assValiderAvenantMere(a, jour: '2026-12-12', validePar: 'Agent Essai');
      expect(v.donnees!['numero'], 'FM-2026-0007-AV2');
      expect(v.donnees!['dateEmission'], '2026-12-12');
      expect(v.donnees!['etat'], assEtatMereTransmise);
      final valide = {...a, ...v.donnees!};
      expect(assValiderAvenantMere(valide, jour: '2026-12-12', validePar: 'X').refus?.code, 'AVENANT_DEJA_VALIDE');
      expect(assValiderAvenantMere(mere('FM1'), jour: '2026-12-12', validePar: 'X').refus?.code, 'PAS_UN_AVENANT');
      // Le dépôt (« Transmise ») suit la même règle que la facture mensuelle.
      expect(assDeposerBordereau(a, date: '2026-12-12', auteur: 'X').refus?.code, 'MERE_BROUILLON');
      expect(assDeposerBordereau(valide, date: '2026-12-13', auteur: 'X').ok, isTrue);
    });

    test('le montant corrigé de la facture mensuelle ajoute l’écart de ses avenants validés', () {
      expect(assMontantCorrigeMere(mere('FM1')!, meres), 52000);
    });
  });

  test('le moteur des avoirs ne refuse plus une fille consolidée quand l’avenant est automatique', () {
    final facture = {'id': 'F10', 'numero': 'FN-2026-0010', 'montantTTC': 20000, 'statut': 'actif', 'lignes': const <Object?>[]};
    AvoirEmis emettre({required bool avenant}) => emettreAvoir(
        facture: facture,
        idAvoir: 'AVR-TEST',
        lignes: const [
          {'designation': 'Régularisation', 'montant': 20000}
        ],
        motif: 'Régularisation',
        jour: '2026-12-10',
        utilisateur: 'Agent Essai',
        facturesMere: meres,
        avenantAutomatique: avenant);
    expect(() => emettre(avenant: false), throwsA(isA<RefusAvoir>()));
    expect(emettre(avenant: true).avoir['montant'], 20000);
  });
}
