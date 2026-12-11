// FORMATS DE NUMÉROTATION DÉCIDÉS PAR LA DIRECTION LE 09/12/2026 (remplacent VD-14) : accouchements `A/001/26`, naissances `N/0001/26`, dossiers
// patients `<sigle>/001/27`. Vecteurs : test/vecteurs/numerotation_formats_0912.json (sigle d'essai neutre).
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

void main() {
  final v = lireVecteurs('numerotation_formats_0912');
  final sigle = v['sigle']! as String;

  setUp(() {
    Numerotation.reinitialiser();
    IdentiteClinique.appliquer({'sigle': sigle});
  });
  tearDown(() {
    Numerotation.reinitialiser();
    IdentiteClinique.reinitialiser();
  });

  DateTime jour(Object? s) => DateTime.parse('$s');

  group('code patient : <sigle>/001/27', () {
    for (final c in liste(v['codePatient'])) {
      test('${c['nom']}', () => expect(codePatient(c['ordre']!, c['annee']!), c['attendu']));
    }
    for (final c in liste(v['lecture'])) {
      test('lecture de « ${c['code']} »', () {
        final l = lireCodePatient(c['code']);
        if (c['rang'] == null) {
          expect(l, isNull);
        } else {
          expect(l?.rang, c['rang']);
          expect(l?.annee, c['annee']);
        }
      });
    }
    for (final c in liste(v['prochainCode'])) {
      test('prochain code : ${c['nom']}', () {
        final patients = [
          for (final x in (c['codes'] as List)) {'code': (x as List)[0], 'statut': x[1]}
        ];
        expect(patProchainCode(patients, jour(c['maintenant'])), c['attendu']);
        // RG-01 : aucun code existant n'est réécrit.
        expect([for (final p in patients) p['code']], [for (final x in (c['codes'] as List)) (x as List)[0]]);
      });
    }
    for (final c in liste(v['doublons'])) {
      test('doublon : ${c['nom']}', () {
        final existants = [
          for (final x in (c['existants'] as List)) {'code': x, 'nom': 'Essai', 'prenom': 'Fictif'}
        ];
        final r = patRefusCodeSaisi(existants, c['saisi']);
        expect(r?.code, c['attendu']);
        if (r != null) {
          expect(r.motif, isNotEmpty);
          expect(r.geste, isNotEmpty);
        }
      });
    }
  });

  group('accouchements A/001/26, naissances N/0001/26', () {
    test('les trois séries sont décidées (plus « à valider »), annuelles, année courte après le rang', () {
      for (final code in ['patients.dossiers', 'maternite.accouchements', 'maternite.naissances']) {
        final s = Numerotation.semence(code);
        expect(s.aValider, isFalse, reason: code);
        expect(s.remiseAnnuelle, isTrue, reason: code);
        expect(s.annee, anneeCourte, reason: code);
        expect(s.positionAnnee, anneeApres, reason: code);
        expect(s.separateur, '/', reason: code);
        expect(serieInvalide(s), isNull, reason: code);
      }
      expect(Numerotation.semence('patients.dossiers').largeur, 3);
      expect(Numerotation.semence('maternite.accouchements').largeur, 3);
      expect(Numerotation.semence('maternite.naissances').largeur, 4);
    });
    for (final c in liste(v['series'])) {
      test('${c['nom']}', () {
        expect(numeroSuivant('${c['serie']}', date: c['date'], existants: [for (final x in (c['existants'] as List)) {'reference': x}]), c['attendu']);
      });
    }
  });

  group('J1 (09/12/2026) : le nouveau format CONTINUE après les numéros de l’année sous l’ancien (ACC-…, NAI-…)', () {
    for (final c in liste(v['continuiteAncienFormat'])) {
      test('${c['nom']}', () {
        final a = (c['anciens']! as Map).cast<String, Object?>();
        final depart = a['rangDepart']! as int;
        final anciens = [
          for (var i = 0; i < (a['nombre']! as int); i++) {'reference': '${a['prefixe']}${'${depart + i}'.padLeft(4, '0')}', 'dateHeure': '${a['annee']}-06-01T08:00:00'}
        ];
        final existants = [...anciens, for (final x in (c['nouveaux'] as List)) {'reference': x, 'dateHeure': '${c['date']}'}];
        expect(numeroSuivant('${c['serie']}', date: c['date'], existants: existants), c['attendu']);
        // Les anciens numéros ne sont jamais réécrits.
        expect([for (final x in anciens) x['reference']].every((r) => '$r'.startsWith('${a['prefixe']}')), isTrue);
      });
    }
  });

  group('réglable par version datée (base, graine datée)', () {
    for (final c in liste(v['versionsDatees'])) {
      test('${c['nom']}', () {
        Numerotation.appliquer([(c['version'] as Map).cast<String, Object?>()]);
        if (c['serie'] != null) {
          expect(numeroSuivant('${c['serie']}', date: c['date'], existants: [for (final x in (c['existants'] as List)) {'reference': x}]), c['attendu']);
        } else {
          final code = codePatient(c['ordre']!, c['annee']!);
          expect(code, c['attendu']);
          expect(lireCodePatient(code)?.rang, c['relu'], reason: 'le code produit sous la version se relit');
          expect(lireCodePatient('$sigle/7/26')?.rang, 7, reason: 'l’ancienne forme reste lue');
        }
      });
    }
    test('le sigle n’est jamais écrit dans la semence : il suit l’identité de la clinique', () {
      expect(Numerotation.semence('patients.dossiers').prefixe, isEmpty);
      IdentiteClinique.appliquer({'sigle': 'XYZ'});
      expect(codePatient(1, 2026), 'XYZ/001/26');
    });
  });

  group('deux postes qui numérotent (plages de la mère, déjà en place)', () {
    final d = (v['deuxPostes']! as Map).cast<String, Object?>();
    final an = d['annee']! as int;
    final plages = [for (final p in liste(d['plages'])) PlageNumeros.depuis(p)!];
    test('chaque poste tire dans SA plage : jamais le même code', () {
      final produits = <String>{};
      for (final t in liste(d['tirages'])) {
        final p = plages.firstWhere((x) => x.appareil == t['appareil']);
        final rang = t['rang']! as int;
        expect(rang >= p.debut && rang <= p.fin, isTrue);
        final code = codePatient(rang, an);
        expect(code, t['attendu']);
        expect(produits.add(code), isTrue, reason: 'collision : $code');
      }
    });
    test('une plage qui chevauche est refusée en nommant le poste ; la reprise se fait au plus grand rang + 1', () {
      final dem = (d['demandeChevauchante']! as Map).cast<String, Object?>();
      final r = refusChevauchementPlage(plages, nom: 'patients', annee: an, debut: dem['debut']! as int, fin: dem['fin']! as int);
      expect(r?.code, dem['refus']);
      expect(r?.motif, contains('F1'));
      expect(r?.geste, isNotEmpty);
      expect(debutProchainePlage(plages, nom: 'patients', annee: an), d['prochainDebut']);
    });
    test('l’année suivante, la série repart à 1 sans chevauchement', () {
      final s = (d['anneeSuivante']! as Map).cast<String, Object?>();
      expect(refusChevauchementPlage(plages, nom: 'patients', annee: s['annee'] as int, debut: s['debut']! as int, fin: s['fin']! as int)?.code, s['refus']);
      expect(codePatient(s['debut']!, s['annee']!), '$sigle/001/27');
    });
  });
}
