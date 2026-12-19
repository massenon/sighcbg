// Rejoue `test/vecteurs/rh_affectation.json` et `test/vecteurs/rh_anciennete.json` (module RH, lot 1, 24/11/2026) : affectations (plusieurs principales permises, même paire sans
// chevauchement, effectif cible signalé ou bloquant, clôture = nouvelle version), vacance des postes, frise, et la formule UNIQUE d'ancienneté.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

DateTime d(Object? v) => DateTime.parse('${v}T00:00:00Z');

Affectation aff(Map<String, Object?> j) => Affectation.depuisJson(j)!;

List<Affectation> affs(Object? l) => [for (final j in liste(l)) aff(j)];

ContexteRh contexte(Map<String, Object?> racine, List<Affectation> existantes, {bool bloquant = false}) {
  final c = (racine['contexte'] as Map).cast<String, Object?>();
  return ContexteRh(
    agents: {for (final a in c['agents'] as List) '$a'},
    postes: [
      for (final p in liste(c['postes']))
        PosteRh(id: '${p['id']}', intitule: '${p['intitule']}', fonction: '${p['fonction']}', effectifCible: (p['effectifCible'] as num).toInt(), archive: p['archive'] == true)
    ],
    existantes: existantes,
    effectifCibleBloquant: bloquant,
  );
}

void main() {
  final v = lireVecteurs('rh_affectation');
  final va = lireVecteurs('rh_anciennete');

  group('gestes d’affectation', () {
    for (final c in liste(v['gestes'])) {
      test('${c['nom']}', () {
        final existantes = affs(c['existantes']);
        final ctx = contexte(v, existantes, bloquant: c['bloquant'] == true);
        Affectation cible() => existantes.firstWhere((a) => a.id == c['cible']);
        final r = switch (c['action']) {
          'affecter' => affecter(aff((c['affectation'] as Map).cast()), ctx),
          'interim' => ouvrirInterim(aff((c['affectation'] as Map).cast()), ctx),
          'cloturer' => cloturer(cible(), d(c['fin']), '${c['motif']}', '${c['auteur']}'),
          'muter' => muter(cible(), '${c['posteId']}', '${c['serviceId']}', d(c['dateEffet']), '${c['motif']}', '${c['auteur']}', ctx, idNouvelle: '${c['idNouvelle']}'),
          'promouvoir' => promouvoir(cible(), '${c['posteId']}', '${c['serviceId']}', d(c['dateEffet']), '${c['motif']}', '${c['auteur']}', ctx, idNouvelle: '${c['idNouvelle']}'),
          final a => fail('action inconnue $a'),
        };
        expect(r.refus?.code, c['refus']);
        if (r.refus != null) {
          expect(r.refus!.motif, isNotEmpty);
          expect(r.refus!.geste, isNotEmpty);
        }
        expect([for (final s in r.signalements) s.code], (c['signalements'] as List).cast<String>());
        final att = liste(c['ecrites']);
        expect(r.ecrites.length, att.length);
        for (var i = 0; i < att.length; i++) {
          final e = r.ecrites[i], a = att[i];
          expect(e.id, a['id']);
          expect(e.debut, d(a['debut']));
          expect(e.fin, a['fin'] == null ? isNull : d(a['fin']));
          expect(e.type.name, a['type']);
          expect(e.version, a['version']);
        }
      });
    }
  });

  test('une clôture ne réécrit pas l’affectation d’origine : même lignée, version suivante, motif de clôture gardé', () {
    final e1 = aff({'id': 'E1', 'agentId': 'a1', 'posteId': 'p1', 'debut': '2024-01-01', 'type': 'principale', 'motif': 'reprise'});
    final r = cloturer(e1, d('2026-11-30'), 'départ', 'u1');
    expect(e1.fin, isNull, reason: 'la version d’origine reste intacte');
    final n = r.premiere!;
    expect(n.lignee, 'E1');
    expect(n.motifCloture, 'départ');
    expect(n.auteur, 'u1');
    expect(versionsCourantes([e1, n]).single.id, 'E1#v2');
    expect(versionsCourantes([n, e1]).single.id, 'E1#v2', reason: 'l’ordre des versions ne change pas la courante');
  });

  test('archiver (RG-14) : nouvelle version archivée avec motif, elle ne compte plus mais reste dans la frise ; sans motif, refus nommé', () {
    final e1 = aff({'id': 'E1', 'agentId': 'a1', 'posteId': 'p1', 'debut': '2024-01-01', 'type': 'principale', 'motif': 'reprise'});
    expect(archiverAffectation(e1, ' ', 'u1').refus?.code, motifRequis);
    final n = archiverAffectation(e1, 'saisie par erreur', 'u1').premiere!;
    expect(n.archivee, isTrue);
    expect(titulairesDuPoste([e1, n], 'p1', d('2026-01-01')), isEmpty);
    expect(historiqueAgent([e1, n], 'a1').single.archivee, isTrue);
    expect(archiverAffectation(n, 'encore', 'u1').refus?.code, affectationDejaCloturee);
  });

  test('corriger : nouvelle version datée, le contrôle rejoue (une correction qui chevaucherait est refusée)', () {
    final ctxV = contexte(v, const []);
    final e1 = aff({'id': 'E1', 'agentId': 'a1', 'posteId': 'p1', 'debut': '2024-01-01', 'fin': '2024-12-31', 'type': 'principale', 'motif': 'reprise'});
    final e2 = aff({'id': 'E2', 'agentId': 'a1', 'posteId': 'p1', 'debut': '2025-02-01', 'type': 'principale', 'motif': 'retour'});
    final ctx = ctxV.avecExistantes([e1, e2]);
    final ok = corrigerAffectation(e2, ctx, 'u1', serviceId: 's5', piece: 'DEC-1');
    expect(ok.refus, isNull);
    expect(ok.premiere!.version, 2);
    expect(ok.premiere!.serviceId, 's5');
    expect(ok.premiere!.piece, 'DEC-1');
    expect(corrigerAffectation(e2, ctx, 'u1', debut: d('2024-06-01')).refus?.code, affectationChevauchante);
  });

  group('vacance des postes', () {
    for (final c in liste(v['vacance'])) {
      test('${c['nom']}', () {
        final ctx = contexte(v, const []);
        final vac = vacanceDesPostes(ctx.postes, affs(c['affectations']), d(c['date']));
        final att = liste(c['attendu']);
        expect(vac.length, att.length, reason: 'un poste archivé n’est pas compté');
        for (var i = 0; i < att.length; i++) {
          expect(vac[i].posteId, att[i]['posteId']);
          expect(vac[i].titulaires, att[i]['titulaires'], reason: '${att[i]['posteId']}');
          expect(vac[i].placesVacantes, att[i]['placesVacantes']);
          expect(vac[i].sureffectif, att[i]['sureffectif']);
          expect(vac[i].tauxOccupationPct, att[i]['tauxPct']);
          expect(vac[i].vacant, att[i]['vacant']);
        }
        expect(tauxOccupationGlobalPct(vac), c['tauxGlobalPct']);
      });
    }
    test('un poste sans effectif cible : taux non calculable (null), jamais zéro', () {
      expect(const VacancePoste(posteId: 'x', effectifCible: 0, titulaires: 0).tauxOccupationPct, isNull);
      expect(tauxOccupationGlobalPct([const VacancePoste(posteId: 'x', effectifCible: 0, titulaires: 0)]), isNull);
    });
  });

  test('postes occupés par un agent à une date', () {
    for (final c in liste(v['occupes'])) {
      final l = affs(c['affectations']);
      for (final x in liste(c['dates'])) {
        expect(postesOccupesParAgent(l, '${c['agent']}', d(x['date'])), (x['postes'] as List).cast<String>(), reason: '${x['date']}');
      }
    }
  });

  test('frise : historique chronologique d’un agent', () {
    for (final c in liste(v['frise'])) {
      expect([for (final a in historiqueAgent(affs(c['affectations']), '${c['agent']}')) a.id], (c['ordre'] as List).cast<String>(), reason: '${c['nom']}');
    }
  });

  test('la fiche JSON d’une affectation fait l’aller-retour', () {
    final a = aff({'id': 'E1', 'lignee': 'L', 'version': 3, 'agentId': 'a1', 'posteId': 'p1', 'serviceId': 's1', 'debut': '2024-01-01', 'fin': '2025-01-01', 'type': 'detachement', 'motif': 'm', 'motifCloture': 'c', 'auteur': 'u', 'piece': 'P', 'statut': 'actif'});
    final b = Affectation.depuisJson(a.toJson())!;
    expect(b.toJson(), a.toJson());
    expect(Affectation.depuisJson({'id': 'x', 'agentId': '', 'posteId': 'p', 'debut': '2024-01-01'}), isNull);
  });

  group('ancienneté : une seule formule', () {
    for (final c in liste(va['entre'])) {
      test('${c['nom']}', () {
        final a = ancienneteEntre(d(c['debut']), d(c['reference']));
        expect([a.ans, a.mois, a.joursRestants, a.jours], [c['ans'], c['mois'], c['joursRestants'], c['jours']]);
      });
    }
    for (final c in liste(va['clinique'])) {
      test('clinique : ${c['nom']}', () {
        final a = ancienneteClinique(c['dateEmbauche'], d(c['reference']), dateProvisoire: c['provisoire'] == true);
        if (c['nul'] == true) {
          expect(a, isNull);
        } else {
          expect([a!.ans, a.mois, a.provisoire], [c['ans'], c['mois'], c['provisoire_attendu']]);
        }
      });
    }
    for (final c in liste(va['conges'])) {
      test('congés : ${c['nom']}', () => expect(congesAncienneteJours('${c['paliers']}', (c['ans'] as num).toInt()), c['jours']));
    }
    test('la date de référence est un paramètre : le même agent, deux dates, deux anciennetés (jamais l’horloge)', () {
      expect(ancienneteAnnees('2020-01-01', d('2022-01-01')), 2);
      expect(ancienneteAnnees('2020-01-01', d('2026-11-24')), 6);
      expect(ancienneteAnnees('', d('2026-11-24')), 0, reason: 'sans date, comme avant (la prime lit 0)');
    });
    test('ancienneté dans le poste et dans la fonction', () {
      final c = liste(v['ancienneteAffectation']).single;
      final l = affs(c['affectations']);
      final ref = d(c['reference']);
      final ctx = contexte(v, const []);
      String? fonctionDe(String id) => ctx.poste(id)?.fonction;
      final p = c['poste'] as Map, f = c['fonction'] as Map;
      final ap = anciennetePoste(l, '${c['agent']}', '${p['posteId']}', ref)!;
      expect([ap.ans, ap.mois, ap.joursRestants], [p['ans'], p['mois'], p['joursRestants']]);
      final af = ancienneteFonction(l, '${c['agent']}', '${f['fonction']}', ref, fonctionDe)!;
      expect([af.ans, af.mois, af.joursRestants], [f['ans'], f['mois'], f['joursRestants']]);
      expect(anciennetePoste(l, '${c['agent']}', 'p1', ref), isNull, reason: 'affectation close avant la référence');
      expect(ancienneteFonction(l, '${c['agent']}', 'comptable', ref, fonctionDe), isNull);
    });
    test('les appelants (RH et paie) lisent la même formule', () {
      expect(rhaAnciennete('2018-06-27', d('2026-11-24')), (ans: 8, mois: 4));
      expect(rhbAnciennete('2018-06-27', d('2026-11-24')), (ans: 8, mois: 4));
      expect(paiAnciennete({'dateEmbauche': '2024-11-24'}, d('2026-11-24')), 2);
    });
  });
}
