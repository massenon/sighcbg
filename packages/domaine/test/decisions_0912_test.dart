// DÉCISIONS DE LA DIRECTION DU 09/12/2026 : F5 (notifications jamais nominatives), F7 (relances à 30 / 60 / 90 jours), F9 (seconde validation d'une perte de stock au-delà de
// 50 000 FCFA), F11 (lits de type « observation »). Vecteurs : test/vecteurs/decisions_0912.json. F3 (remise conventionnelle de la complémentaire) : double_assurance_test.dart.
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

void main() {
  final v = lireVecteurs('decisions_0912');
  Map<String, Object?> obj(Object? x) => (x! as Map).cast<String, Object?>();

  group('F5 — une notification dit le nombre seul, jamais un nom', () {
    final n = obj(v['notifications']);
    for (final c in liste(n['comptes'])) {
      test('« ${c['attendu']} »', () => expect(notifCompte(c['n']! as int, '${c['singulier']}', '${c['pluriel']}'), c['attendu']));
    }
    for (final c in liste(n['controle'])) {
      test('${c['nom']}', () {
        final r = notifRefusNominative(obj(c['notification']), notifNomsDe(obj(c['fiche'])));
        expect(r?.code, c['refus']);
        if (r != null) {
          expect(r.motif, isNotEmpty);
          expect(r.geste, isNotEmpty);
        }
      });
    }

    // LE BALAYAGE : chaque notification ÉCRITE par le poste (`collection('notifications').inserer({…})`) a un texte (libellé, détail, titre, message) qui n'interpole AUCUN champ
    // nominatif d'une fiche ni le nom de l'acteur. Les notifications dont le texte vient du DOMAINE (vecteurs de la maquette à reprendre) sont relevées à part, liste qui ne fait que
    // DÉCROÎTRE.
    test('balayage des notifications du poste : aucun nom interpolé (liste des tolérées décroissante)', () {
      final racine = Directory('../../apps/poste/lib');
      if (!racine.existsSync()) {
        markTestSkipped('apps/poste absent');
        return;
      }
      final nominatif = RegExp(r"""\$\{?[^}\n]*(\[['"](patient|nomPatient|medecin|prescripteur|visiteur|agent|nomComplet|nom|prenom|auteur)['"]\]|acteur\(c\)\.nom|\bpar\b)""");
      final ouverture = RegExp(r"notifications'\)\s*\.inserer\(\s*\{");
      final fautifs = <String>[];
      for (final f in racine.listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
        final s = f.readAsStringSync();
        for (final m in ouverture.allMatches(s)) {
          var i = m.end - 1, prof = 0, j = i;
          for (; j < s.length; j++) {
            if (s[j] == '{') prof++;
            if (s[j] == '}' && --prof == 0) break;
          }
          final bloc = s.substring(i, j + 1);
          for (final ligne in bloc.split('\n')) {
            final t = ligne.trim();
            final champTexte = RegExp(r"^'(libelle|detail|titre|message)'\s*:").hasMatch(t) || (t.startsWith("'") && !t.contains("':"));
            if (champTexte && nominatif.hasMatch(t)) {
              fautifs.add('${f.path.replaceAll('\\', '/').split('apps/poste/lib/').last}:${s.substring(0, m.start).split('\n').length}');
              break;
            }
          }
        }
      }
      expect(fautifs, isEmpty, reason: 'notifications nominatives : $fautifs');
    });

    test('les notifications bâties par le DOMAINE qui nomment encore le patient sont relevées (à reprendre avec leurs vecteurs)', () {
      // Relevé du 09/12/2026 : J4 (Direction, 09/12/2026) a repris les quatre textes (demande d'imagerie, compte rendu rendu, résultat disponible, résultat rectifié) :
      // la liste des exceptions est VIDE, et les anciens textes ne doivent plus reparaître.
      const relevees = <String, String>{};
      expect(relevees, isEmpty);
      const disparus = {
        'src/imagerie/img_demandes_ouverture.dart': 'Nouvelle demande d’imagerie — \$nomComplet',
        'src/imagerie/cr_moteur.dart': "Compte rendu d’imagerie rendu — \${r['patient']}",
        'src/labo/res_verrous.dart': "\${demande['patient']} (\${demande['patientCode']})",
      };
      for (final e in disparus.entries) {
        final f = File('lib/${e.key}');
        if (f.existsSync()) expect(f.readAsStringSync().contains(e.value), isFalse, reason: '${e.key} : notification nominative revenue');
      }
      for (final e in relevees.entries) {
        final f = File('lib/${e.key}');
        if (!f.existsSync()) continue;
        if (!f.readAsStringSync().contains(e.value)) {
          fail('« ${e.value} » a disparu de ${e.key} : retirer la ligne de cette liste (elle ne fait que décroître).');
        }
      }
    });
  });

  group('F7 — relances des assureurs à 30 / 60 / 90 jours après le dépôt', () {
    final r = obj(v['relances']);
    final s = obj(r['semees']);
    test('graine : 30 / 60 / 90, décidée par la Direction', () {
      expect(assBornesRelanceSemees, (r1: s['r1'], r2: s['r2'], r3: s['r3']));
      for (final cle in [assCleRelance1Jours, assCleRelance2Jours, assCleRelance3Jours]) {
        final d = definitionDeParametre(cle)!;
        expect(d.source, contains('Direction'), reason: cle);
      }
    });
    for (final c in liste(r['rangs'])) {
      test('${c['jours']} jour(s) après le dépôt : rang ${c['rang']}', () => expect(assRangRelanceDu(c['jours']! as int, assBornesRelanceSemees), c['rang']));
    }
    for (final c in liste(r['dates'])) {
      test('déposé le ${c['depot']}, relance ${c['rang']} due le « ${c['attendu']} »', () => expect(assDateRelanceDue('${c['depot']}', c['rang']! as int, assBornesRelanceSemees), c['attendu']));
    }
    for (final c in liste(r['bornes'])) {
      test('${c['nom']}', () {
        final x = c['valeurs']! as List, a = c['attendu']! as List;
        expect(assBornesRelanceDe(x[0], x[1], x[2]), (r1: a[0], r2: a[1], r3: a[2]));
      });
    }
    test('une version datée s’applique à sa date, pas avant', () {
      final vd = obj(r['versionDatee']);
      final vals = vd['valeurs']! as List;
      final cles = [assCleRelance1Jours, assCleRelance2Jours, assCleRelance3Jours];
      final fiches = [
        for (var i = 0; i < 3; i++)
          {'cle': cles[i], 'famille': 'assurances', 'type': 'entier', 'valeur': vals[i], 'defaut': [30, 60, 90][i], 'dateEffet': vd['dateEffet'], 'version': 1, 'auteur': 'x'}
      ];
      expect(assBornesRelanceA(fiches, '${vd['avant']}'), assBornesRelanceSemees);
      expect(assBornesRelanceA(fiches, '${vd['apres']}'), (r1: vals[0], r2: vals[1], r3: vals[2]));
    });
  });

  group('F9 — seconde validation d’une perte de stock par la Direction au-delà du seuil', () {
    final p = obj(v['pertesStock']);
    test('graine du paramètre : 50 000 FCFA, décidée par la Direction', () {
      expect(seuilSeme(stkCleSeuilSecondeValidationPerte), p['seuilSeme']);
      expect(definitionDeParametre(stkCleSeuilSecondeValidationPerte)!.source, contains('Direction'));
      expect(seuilEntierA(const [], stkCleSeuilSecondeValidationPerte, '2026-12-09'), p['seuilSeme']);
    });
    for (final c in liste(p['cas'])) {
      test('${c['nom']}', () {
        var perte = <String, Object?>{'reference': 'MVT-ESSAI', 'statutPerte': 'a_valider', 'utilisateur': "Agent d'essai A", 'declareParId': 'U1', 'valeur': c['valeur']};
        final seuil = c['sansSeuil'] == true ? null : p['seuilSeme'] as num;
        for (final e in liste(c['etapes'])) {
          try {
            final patch = stkValiderPerte(perte,
                par: '${e['par']}',
                parId: '${e['parId']}',
                le: '2026-12-09T10:00:00',
                refuser: e['refuser'] == true,
                motifRefus: e['motif'],
                valeur: stkValeurPerte(perte, const []),
                seuilDirection: seuil,
                parDirection: e['direction'] == true);
            perte = {...perte, ...patch};
            expect(stkStatutPerte(perte), e['attendu']);
          } on StkRefus catch (x) {
            expect(x.code, e['attendu']);
            expect(x.motif, isNotEmpty);
            expect(x.geste, isNotEmpty);
          }
        }
        // Une perte « à valider par la Direction » n'a encore aucun impact comptable.
        if (stkStatutPerte(perte) == 'a_valider_direction') expect(stkImpactPerte(perte, const []), isNull);
      });
    }
  });

  group('F11 — lits de type « observation »', () {
    final o = obj(v['litsObservation']);
    final lits = liste(o['lits']);
    final observations = liste(o['observations']);
    test('les lits d’observation actifs, dans l’ordre ; les libres', () {
      expect([for (final l in hosLitsObservation(lits)) l['code']], o['litsObservation']);
      expect([for (final l in hosLitsObservationLibres(lits, observations)) l['code']], o['libres']);
    });
    for (final c in liste(o['refus'])) {
      test('mise en observation sur « ${c['lit']} » : ${c['attendu'] ?? 'admise'}', () => expect(hosRefusLitObservation(c['lit'], lits, observations)?.code, c['attendu']));
    }
    test('aucun lit d’observation déclaré : refus nommé, la clinique crée ses places (aucun nombre en dur)', () {
      final a = obj(o['aucunLit']);
      final r = hosRefusLitObservation('A1 LIT1', liste(a['lits']), const []);
      expect(r?.code, a['attendu']);
      expect(r?.geste, contains('Chambres & lits'));
    });
    for (final c in liste(o['changerType'])) {
      test('${c['nom']}', () {
        final lit = lits.firstWhere((l) => l['code'] == c['lit']);
        final adm = c['admission'] == true ? [{'statut': 'en_cours', 'lit': c['lit']}] : const <Map<String, Object?>>[];
        expect(hosRefusChangerTypeLit(lit, adm, observations)?.code, c['attendu']);
      });
    }
  });
}
