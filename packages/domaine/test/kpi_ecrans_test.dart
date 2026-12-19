// LES INDICATEURS AJOUTÉS AUX ÉCRANS (demande de l'utilisateur du 11/12/2026). Vecteurs : `test/vecteurs/kpi_ecrans.json`. « Non calculable » est null (« — »), jamais zéro.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

Map<String, Object?> _m(Object? v) => (v as Map).cast<String, Object?>();
List<String>? _s(Object? v) => v == null ? null : [for (final x in v as List) '$x'];
PeriodeKpi? _p(Object? v) => v == null ? null : (du: '${(v as List)[0]}', au: '${v[1]}');

void main() {
  final v = lireVecteurs('kpi_ecrans');
  final lignes = liste(v['lignes']);

  test('périodes : jour, mois civil, semaine du lundi au dimanche', () {
    for (final x in liste(v['periodes'])) {
      final d = DateTime.parse('${x['date']}');
      expect(kpiJour(d), _p(x['jour']), reason: '$x');
      expect(kpiMois(d), _p(x['mois']), reason: '$x');
      expect(kpiSemaine(d), _p(x['semaine']), reason: '$x');
    }
  });

  test('nombre : filtres de date et de valeur, archivées exclues, null sans ligne', () {
    for (final x in liste(v['nombre'])) {
      expect(
          kpiNombre(x['vide'] == true ? const [] : lignes,
              champDate: x['champDate'] as String?,
              periode: _p(x['periode']),
              champ: x['champ'] as String?,
              valeurs: _s(x['valeurs']),
              sauf: _s(x['sauf']) ?? const [],
              nonVide: x['nonVide'] == true),
          x['attendu'],
          reason: '${x['nom']}');
    }
  });

  test('personnes distinctes : première clé non vide', () {
    for (final x in liste(v['distincts'])) {
      expect(
          kpiDistincts(x['vide'] == true ? const [] : lignes,
              champsCle: _s(x['champsCle'])!, champDate: x['champDate'] as String?, periode: _p(x['periode']), champ: x['champ'] as String?, valeurs: _s(x['valeurs'])),
          x['attendu'],
          reason: '${x['nom']}');
    }
  });

  test('somme : null sans montant lisible retenu', () {
    for (final x in liste(v['somme'])) {
      expect(
          kpiSomme(lignes,
              champMontant: '${x['champMontant']}', champDate: x['champDate'] as String?, periode: _p(x['periode']), champ: x['champ'] as String?, valeurs: _s(x['valeurs'])),
          x['attendu'],
          reason: '${x['nom']}');
    }
  });

  test('dernier : la plus grande valeur retenue', () {
    for (final x in liste(v['dernier'])) {
      expect(kpiDernier(liste(x['lignes']), champ: '${x['champ']}', champFiltre: x['champFiltre'] as String?, valeurs: _s(x['valeurs'])), x['attendu']);
    }
  });

  test('personnel : contrats arrivant à échéance (règle rh2ContratsAEcheance), agents sortis exclus', () {
    final k = _m(v['contrats']);
    for (final x in liste(k['cas'])) {
      expect(
          kpiAgentsContratAEcheance(liste(k['agents']), x['sansContrat'] == true ? const [] : liste(k['contrats']), aujourdhui: '${x['aujourdhui']}', jours: x['jours'] as int),
          x['attendu'],
          reason: '${x['nom']}');
    }
  });

  test('personnel : agents sans affectation en cours (règle posteAfficheAgent)', () {
    final a = _m(v['affectations']);
    final affs = [for (final f in liste(a['affectations'])) Affectation.depuisJson(f)!];
    for (final x in liste(a['cas'])) {
      expect(kpiAgentsSansAffectation(liste(a['agents']), x['sansAffectation'] == true ? const [] : affs, DateTime.parse('${x['date']}')), x['attendu'], reason: '${x['nom']}');
    }
  });

  test('caisse : versements vivants (contre-passations déduites) et encaissé par période, session, type', () {
    final x = _m(v['versements']);
    final l = liste(x['liste']);
    expect([for (final f in kpiVersementsVivants(l)) f['id']], x['vivants']);
    for (final k in liste(x['cas'])) {
      expect(kpiEncaisse(l, periode: _p(k['periode']), sessions: _s(k['sessions'])?.toSet(), types: _s(k['types'])), k['attendu'], reason: '${k['nom']}');
    }
  });

  test('année civile ; valeur la plus fréquente (égalité : ordre du texte)', () {
    for (final x in liste(v['annees'])) {
      expect(kpiAnnee(DateTime.parse('${x['date']}')), _p(x['annee']), reason: '$x');
    }
    for (final x in liste(v['plusFrequent'])) {
      final r = kpiPlusFrequent(liste(x['lignes']), champ: 'cat');
      expect(r?.valeur, x['valeur'], reason: '$x');
      expect(r?.nombre, x['nombre'], reason: '$x');
    }
  });

  test('affichage : « — » pour non calculable', () {
    expect(kpiTexteNombre(null), '—');
    expect(kpiTexteMontant(null), '—');
    expect(kpiTexteNombre(0), '0');
  });
}
