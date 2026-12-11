// LA LIGNE LIBRE (Direction, 08/12/2026) : à la charge du patient, imprimée, jamais facturée, jamais déstockée, jamais envoyée à la pharmacie — à « Nouvelle ordonnance » comme
// à la fiche de consultation. Vecteurs : `test/vecteurs/ligne_libre.json`.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

/// Une mémoire minimale du magasin (insertion en tête, `statut: 'actif'` par défaut, archivage logique).
class _Memoire implements StockCs {
  _Memoire(Map<String, List<Map<String, Object?>>> jeux, this.maintenant) : _d = {for (final e in jeux.entries) e.key: [for (final f in e.value) {...f}]};
  final Map<String, List<Map<String, Object?>>> _d;
  @override
  final DateTime maintenant;
  int _n = 0;

  List<Map<String, Object?>> _c(String c) => _d.putIfAbsent(c, () => []);
  @override
  List<Map<String, Object?>> actives(String c) => [for (final f in _c(c)) if (f['statut'] != 'archive') f];
  @override
  List<Map<String, Object?>> toutes(String c) => List.of(_c(c));
  @override
  Map<String, Object?>? parId(String c, Object? id) => _c(c).where((f) => f['id'] == id).firstOrNull;
  @override
  Map<String, Object?> inserer(String c, Map<String, Object?> f) {
    final n = {'statut': 'actif', ...f};
    n['id'] ??= 'X${c.substring(0, 2)}${_n++}';
    _c(c).insert(0, n);
    return n;
  }

  @override
  void mettreAJour(String c, Object? id, Map<String, Object?> patch) => parId(c, id)?.addAll(patch);
  @override
  void archiver(String c, Object? id) => parId(c, id)?['statut'] = 'archive';
  @override
  void defaire(String c, Object? id) => archiver(c, id);
  @override
  List<Map<String, Object?>> referentiel(String nom) => const [];
}

void main() {
  final v = lireVecteurs('ligne_libre');
  final cat = (v['catalogues'] as Map).cast<String, Object?>();
  final jour = DateTime.parse('${v['jour']}T12:00:00');
  const session = SessionCs(role: 'admin', fonction: 'direction', secteur: 'Consultation');

  _Memoire memoire() => _Memoire({
        'patients': liste(cat['patients']),
        'produits': liste(cat['produits']),
        'pathologies': liste(cat['pathologies']),
        'dossiersConsultation': liste(cat['dossiers']),
        'couverturesAssurance': [],
      }, jour);

  /// Ce que la pièce, la pharmacie et le stock ont reçu : rien de la ligne libre.
  void sansTraceDeLibre(_Memoire m, Map<String, Object?> a, Map<String, Object?>? facture) {
    final factures = m.actives('factures');
    expect(factures.length, a['facture'] == true ? 1 : 0, reason: 'une facture seulement s’il y a du catalogue');
    final designations = [for (final f in factures) for (final l in (f['lignes'] as List? ?? const [])) '${(l as Map)['designation']}'];
    expect(designations, a['lignesFacture'], reason: 'la ligne libre n’entre jamais dans la facture');
    // Jamais déstockée : le stock du catalogue ne bouge pas à la prescription, aucune sortie n'est écrite.
    expect(m.actives('produits').single['stockDetail'], 20);
    expect(m.actives('mouvements'), isEmpty);
    // Jamais envoyée à la pharmacie : aucune tâche, aucune notification ne la nomme.
    for (final x in [...m.actives('taches'), ...m.actives('notifications')]) {
      expect('$x', isNot(contains('Vitamine C')), reason: 'rien n’annonce la ligne libre');
    }
    if (a['facture'] != true) expect(m.actives('taches'), isEmpty, reason: 'rien à encaisser ni à servir');
  }

  group('normalisation des lignes libres', () {
    for (final c in liste(v['normalisation'])) {
      test('${c['nom']}', () => expect(csLignesLibres(c['entree']), c['attendu']));
    }
    for (final c in liste(v['libelle'])) {
      test('libellé : ${c['attendu']}', () => expect(csLibelleLigneLibre((c['ligne'] as Map).cast<String, Object?>()), c['attendu']));
    }
    test('la mention de l’écran et de l’ordonnance', () => expect(csMentionChargePatient, 'à la charge du patient'));
  });

  group('Nouvelle ordonnance (csPrescrire)', () {
    for (final c in liste(v['prescrire'])) {
      test('${c['nom']}', () {
        final m = memoire();
        final a = (c['attendu'] as Map).cast<String, Object?>();
        final r = csPrescrire(m, (c['params'] as Map).cast<String, Object?>(), session);
        expect(r.ordonnance['montant'], a['montant']);
        expect(r.ordonnance['statutPaiement'], a['statutPaiement']);
        expect((r.ordonnance['medicaments'] as List).length, a['medicaments']);
        final libres = (r.ordonnance['medicamentsLibres'] as List).cast<Map>();
        expect(libres.length, a['libres']);
        expect(libres.every((l) => l['aLaChargeDuPatient'] == true), isTrue);
        expect(r.facture.isNotEmpty, a['facture']);
        sansTraceDeLibre(m, a, r.facture);
      });
    }
  });

  group('Fiche de consultation (csEnregistrerFiche, décision du 08/12/2026 au soir)', () {
    for (final c in liste(v['fiche'])) {
      test('${c['nom']}', () {
        final m = memoire();
        final a = (c['attendu'] as Map).cast<String, Object?>();
        final r = csEnregistrerFiche(m, (c['params'] as Map).cast<String, Object?>(), session);
        expect(r.prescription != null, a['ordonnance']);
        expect(m.actives('ordonnances').length, a['ordonnance'] == true ? 1 : 0);
        if (r.prescription != null) {
          final o = r.prescription!.ordonnance;
          expect(((o['medicamentsLibres'] as List?) ?? const []).length, a['libres']);
          expect(r.consultation['ordonnanceId'] ?? m.parId('consultations', r.consultation['id'])?['ordonnanceId'], o['id']);
          final cons = m.parId('consultations', r.consultation['id'])!;
          expect(cons.containsKey('factureId'), a['facture'], reason: 'la consultation ne cite une facture que si elle existe');
        }
        sansTraceDeLibre(m, a, r.prescription?.facture);
      });
    }
  });
}
