// M (Direction, 09/12/2026, VM-25) : composition de référence des kits d'urgence et contrôle par le contenu. Vecteurs : `test/vecteurs/kits_composition.json`.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

List<Map<String, Object?>> _liste(Object? v) => [for (final x in (v as List? ?? const [])) (x as Map).cast<String, Object?>()];
Map<String, Object?> _m(Object? v) => (v as Map).cast<String, Object?>();

void main() {
  final v = lireVecteurs('kits_composition');

  group('les graines adoptées', () {
    _m(v['graines']).forEach((cle, attendu) {
      test(cle, () {
        final d = definitionDeParametre(cle)!;
        expect(d.type, TypeParametre.texte);
        // ADAPTÉ (RD-N77, 09/12/2026) : la date d'adoption est une donnée de la version, la mention la lit.
        expect(d.source, contains('Adopté par la Direction, à contresigner par le pharmacien et le médecin chef'));
        // ADAPTÉ (10/12/2026) : la définition porte la MARQUE d'adoption ; la date est celle de l'installation, écrite dans la version 0 au semis (ici, une installation d'essai).
        expect(d.adopteLe, adopteALInstallation);
        expect(mentionAvecDateAdoption(d.source!, Parametres.semer(d, installeLe: '2026-12-09').adopteLe), startsWith('Adopté par la Direction le 09/12/2026, à contresigner par le pharmacien'));
        expect(professionnelsNommes(d.source), ['pharmacien', 'médecin chef']);
        expect(mentionAContresigner(d.source), isTrue);
        expect(listesReglablesCrud, contains(cle), reason: 'se gère par le CRUD des listes (L2)');
        expect(listesAvecQuantite, contains(cle));
        final l = kitCompositionDe(d.defaut);
        expect(l.length, _m(attendu)['lignes']);
        for (final c in _m(attendu)['contient'] as List) {
          final x = l.firstWhere((e) => e['code'] == (c as List)[0]);
          expect(x['quantite'], c[1], reason: '${c[0]}');
        }
        // Aucune marque : les libellés sont des DCI ou du matériel (pas de nom déposé « ® »).
        expect(l.every((e) => !'${e['produit']}'.contains('®')), isTrue);
      });
    });
  });

  test('la composition de référence se lit au lieu du kit', () {
    for (final c in _liste(v['lieux'])) {
      expect(kitCleCompositionDuLieu(c['lieu']), c['cle'], reason: '${c['lieu']}');
    }
  });

  test('les lignes actives, liées au référentiel produits quand le produit y existe, sinon le libellé', () {
    final l = _m(v['lien']);
    expect(kitCompositionDe(l['texte'], produits: _liste(l['produits'])), _liste(l['attendu']));
  });

  group('le contrôle par le contenu', () {
    final c = _m(v['controles']);
    final comp = _liste(c['composition']);
    for (final x in _liste(c['cas'])) {
      test('${x['nom']}', () {
        final e = kitEcartsContenu(comp, _liste(x['contenu']), jour: '${c['jour']}');
        expect([for (final y in e) {'code': y['code'], 'motif': y['motif'], 'quantite': y['quantite']}], _liste(x['ecarts']));
        // La fiche du contrôle porte les écarts sous `manquants` : l'état du kit et son réassort la lisent.
        final ctl = kitControleParContenu(comp, _liste(x['contenu']), date: '${c['jour']}T10:00:00', par: 'Agent d’essai');
        final kit = {'controles': [ctl]};
        expect(kitEtat(kit), e.isEmpty ? kitConforme : kitNonConforme);
        expect(kitLignesReassort(kit).length, e.length);
      });
    }
  });

  group('le CRUD des compositions (quantités)', () {
    for (final x in _liste(v['crud'])) {
      test('${x['nom']}', () {
        final r = switch ('${x['op']}') {
          'ajouter' => listeAjouter(x['texte'], x['libelle'], avecQuantite: true, quantite: x['quantite']),
          'quantite' => listeChangerQuantite(x['texte'], '${x['cle']}', x['quantite']),
          'archiver' => listeArchiver(x['texte'], '${x['cle']}'),
          _ => listeRenommer(x['texte'], '${x['cle']}', x['libelle']),
        };
        if (x['refus'] != null) {
          expect(r.refus?.code, x['refus']);
        } else {
          expect(r.refus, isNull, reason: r.refus?.motif);
          expect(r.texte, x['attendu']);
        }
      });
    }
  });

  test('une ligne hors référentiel (code seul) se garde dans un kit', () {
    expect(kitRefusKit(nom: 'Kit d’essai', lieu: 'Urgences', composition: [
      {'code': 'perfuseur', 'produit': 'Perfuseur', 'quantite': 5}
    ]), isNull);
  });
}
