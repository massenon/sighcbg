// CONTRÔLE : le jeu livré ne porte AUCUN prix provisoire ou hérité (décision de la Direction, 21/11/2026), et la validation en lot des prix provisoires.
//
// Le poste démarre SANS prix : la clinique saisit sa grille. Si un prix hérité réapparaît dans le jeu (générateur, régénération) ce test échoue.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

List<Map<String, Object?>> lire(String nom) {
  final f = File('../../apps/poste/assets/donnees/jeu/$nom.json');
  return [for (final x in jsonDecode(f.readAsStringSync()) as List) (x as Map).cast<String, Object?>()];
}

const champsDePrix = ['prix', 'prixNonAssure', 'prixAssure', 'prixAValider', 'grilleColonne1', 'grilleColonne2', 'tarifProvisoire', 'tarifArreteLe', 'motifPrix', 'provisoire', 'tarif'];

void main() {
  group('le jeu livré ne porte aucun prix de référentiel', () {
    test('aucune version de prix hormis les 206 prix de départ de la Direction (03/12/2026), aucune valorisation', () {
      // Décision du décideur (03/12/2026) : il pose lui-même des prix de départ plausibles, VALIDÉS et MODIFIABLES, pour toutes les prestations du catalogue (journées, analyses, imagerie, consultations, actes, gynéco, AMI, certificats ; jamais un
      // médicament). Aucun n'est provisoire ni en attente ; chacun porte son motif.
      final v = lire('versionsTarif');
      expect(v.length, 206);
      for (final x in v) {
        expect(x['statut'], 'valide', reason: '${x['code']}');
        expect(x['decidePar'], 'Direction', reason: '${x['code']}');
        expect(x['provisoire'], isNull, reason: '${x['code']}');
        expect('${x['motif']}', contains('Prix de départ posé et validé par la Direction le 03/12/2026, modifiable'), reason: '${x['code']}');
      }
      final familles = {for (final p in lire('tarifs')) '${p['code']}': p['famille']};
      expect({for (final x in v) familles['${x['code']}']}, {'HOSPITALISATION', 'LABO', 'IMAGERIE', 'CONSULTATION', 'ACTE', 'GYNECO', 'AMI', 'CERTIFICAT'});
      expect({for (final p in lire('tarifs')) if (p['famille'] != 'PRODUIT') '${p['code']}'}.difference({for (final x in v) '${x['code']}'}), isEmpty);
      expect(lire('valorisationsSage'), isEmpty);
    });

    for (final nom in ['actes', 'analyses', 'catalogueTarifs', 'tarifs']) {
      test('$nom : le référentiel reste, sans prix ni marquage d\'attente', () {
        final fiches = lire(nom);
        expect(fiches, isNotEmpty, reason: 'les codes, libellés, familles et secteurs sont gardés');
        for (final f in fiches) {
          for (final k in champsDePrix) {
            expect(f.containsKey(k), isFalse, reason: '$nom ${f['code']} porte « $k » : un prix hérité est revenu dans le jeu');
          }
          expect('${f['source'] ?? ''}'.toLowerCase().contains('hérité'), isFalse, reason: '$nom ${f['code']} : source héritée');
          for (final v in (f['variantesGrille'] as List? ?? const [])) {
            for (final k in champsDePrix) {
              expect(v is Map && v.containsKey(k), isFalse, reason: '$nom ${f['code']} : variante de grille avec « $k »');
            }
          }
        }
      });
    }

    test('les analyses et les types de chambre du référentiel statique sont sans prix', () {
      final ref = jsonDecode(File('../../apps/poste/assets/donnees/jeu/referentiels.json').readAsStringSync()) as Map;
      for (final nom in ['analyses', 'typesChambre']) {
        for (final f in (ref[nom] as List).cast<Map>()) {
          for (final k in champsDePrix) {
            expect(f.containsKey(k), isFalse, reason: 'referentiels.$nom ${f['id']} porte « $k »');
          }
        }
      }
    });

    test('les prestations gardent leur référentiel (codes, familles, couverture)', () {
      final t = lire('tarifs');
      expect(t.every((x) => x['code'] != null && x['libelle'] != null && x['famille'] != null), isTrue);
      expect(t.any((x) => x.containsKey('assurable')), isTrue);
    });
  });

  group('« Valider les prix provisoires » (lot)', () {
    FicheTarif prest(String code, {String? secteur}) => {'id': code, 'code': code, 'libelle': 'Prestation $code', 'famille': 'ACTE', 'statut': 'actif', if (secteur != null) 'secteur': secteur};
    FicheTarif ver(String code, {bool provisoire = true, String statut = 'valide'}) =>
        {'id': '$code@1', 'code': code, 'version': 1, 'prixNonAssure': 5000, 'prixAssure': 3000, 'etatAssure': 'montant', 'origine': 'import', 'statut': statut, 'provisoire': provisoire};

    test('tarPrixProvisoires : seuls les prix en vigueur marqués provisoires, jamais une prestation sans prix', () {
      final h = ReferentielTarifs([prest('A', secteur: 'Médecine générale'), prest('B'), prest('C'), prest('D')], [ver('A'), ver('B', provisoire: false), ver('D', statut: 'propose')]);
      final l = tarPrixProvisoires(h, '2026-11-21');
      expect([for (final p in l) p.code], ['A']);
      expect(l.single.prixNonAssure, 5000);
      expect(l.single.secteur, 'Médecine générale');
    });

    test('le geste « décider un prix » est exigé, puis le motif, puis une sélection', () {
      RefusTarif? jamais(String c, String s, String m) => fail('rien ne doit s\'écrire');
      var r = tarValiderProvisoiresEnLot(peutDecider: false, codes: ['A'], motif: 'm', secteurDe: (_) => 'S', valider: jamais);
      expect(r.refus!.code, 'VALIDATION_RESERVEE');
      r = tarValiderProvisoiresEnLot(peutDecider: true, codes: ['A'], motif: '  ', secteurDe: (_) => 'S', valider: jamais);
      expect(r.refus!.code, 'MOTIF_REQUIS');
      r = tarValiderProvisoiresEnLot(peutDecider: true, codes: [], motif: 'm', secteurDe: (_) => 'S', valider: jamais);
      expect(r.refus!.code, 'LOT_VIDE');
    });

    test('un refus par ligne, nommé, sans arrêter les autres ; le secteur manquant est exigé', () {
      final vues = <String>[];
      final r = tarValiderProvisoiresEnLot(
        peutDecider: true,
        codes: ['A', 'B', 'C', 'D'],
        motif: 'Grille reçue',
        secteurSaisi: '',
        secteurDe: (c) => c == 'C' ? '' : 'Médecine générale',
        valider: (c, s, m) {
          vues.add('$c/$s/$m');
          return c == 'B' ? const RefusTarif('USAGE', 'Une pièce utilise ce prix.', 'Proposer un changement.') : null;
        },
      );
      final b = r.valeur!;
      expect([for (final x in b.valides) x['code']], ['A', 'D']);
      expect([for (final x in b.refuses) '${x['code']}:${x['refus']}'], ['B:USAGE', 'C:SECTEUR_REQUIS']);
      expect(vues, ['A/Médecine générale/Grille reçue', 'B/Médecine générale/Grille reçue', 'D/Médecine générale/Grille reçue'], reason: 'C n\'atteint jamais le moteur sans secteur');
    });

    test('le secteur saisi vaut pour les lignes qui n\'en ont pas', () {
      final vues = <String>[];
      final r = tarValiderProvisoiresEnLot(peutDecider: true, codes: ['C'], motif: 'm', secteurSaisi: 'Laboratoire', secteurDe: (_) => '', valider: (c, s, m) {
        vues.add(s);
        return null;
      });
      expect(r.valeur!.valides.length, 1);
      expect(vues, ['Laboratoire']);
    });
  });
}
