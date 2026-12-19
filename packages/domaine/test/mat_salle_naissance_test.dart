// LE TABLEAU DE LA SALLE DE NAISSANCE ET LA VACCINATION DU NOUVEAU-NÉ (Direction, 08/12/2026, nuit). Vecteurs : `test/vecteurs/mat_salle_naissance.json`.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

void main() {
  final v = lireVecteurs('mat_salle_naissance');

  test('le tableau : femmes en travail (partogrammes ouverts), lit, dilatation, RCF, temps écoulé, dernier contrôle, alertes', () {
    final t = matSalleNaissance(
        partogrammes: liste(v['partogrammes']),
        admissions: liste(v['admissions']),
        maintenant: DateTime.parse('${v['maintenant']}'),
        bcfMin: v['bcfMin'] as int,
        bcfMax: v['bcfMax'] as int,
        controleRetardMinutes: v['controleRetardMinutes'] as int);
    final attendu = liste(v['tableau']);
    expect(t.length, attendu.length);
    for (var i = 0; i < t.length; i++) {
      final o = t[i].versJson()..remove('dernierControle');
      memes(o, attendu[i], 'tableau[$i]');
      expect(o['alertes'], attendu[i]['alertes'], reason: 'alertes[$i]');
    }
  });

  test('une durée non calculable s’écrit « — », jamais zéro', () {
    for (final c in (v['durees'] as List)) {
      expect(matDureeLisible((c as List)[0] as int?), c[1]);
    }
  });

  test('la liste des vaccins se lit « code=libellé », doublons et vides ignorés ; la graine est à valider', () {
    final l = v['listeVaccins'] as Map;
    expect([for (final x in matVaccinsNouveauNe([for (final e in l['entrees'] as List) '$e'])) [x.code, x.libelle]], l['attendu']);
    final d = definitionDeParametre(cleMatVaccinsNouveauNe)!;
    expect(d.source, contains('médecin chef et la sage-femme'));
    // H5 (Direction, 09/12/2026) : liste adoptée, prophylaxie oculaire ajoutée sous le code de la case du registre des naissances.
    expect(matVaccinsNouveauNe(ListesReference.semence(cleMatVaccinsNouveauNe)).map((x) => x.code), ['vitK1', 'vpo0', 'bcg', 'hepB0', 'collyre']);
    expect(matVaccinsNouveauNe(ListesReference.semence(cleMatVaccinsNouveauNe)).last.libelle, 'Collyre antibiotique (prophylaxie oculaire)');
    // ADAPTÉ (RD-N77) : la date d'adoption est une donnée de la version, la mention la lit.
    expect(d.source, contains('Adopté par la Direction'));
    // ADAPTÉ (10/12/2026) : la définition porte la MARQUE d'adoption ; la date est celle de l'installation, écrite dans la version 0 au semis (ici, une installation d'essai).
    expect(d.adopteLe, adopteALInstallation);
    expect(definitionDeParametre(cleMatSalleControleRetardMinutes)!.source, contains('à contresigner par la sage-femme responsable'));
    expect(definitionDeParametre(cleMatSalleControleRetardMinutes)!.defaut, 60);
  });

  test('l’état des vaccins : dernière saisie, sinon case cochée à la naissance, sinon « à renseigner » ; saisie archivée ignorée', () {
    final vaccins = matVaccinsNouveauNe(ListesReference.semence(cleMatVaccinsNouveauNe));
    final e = matEtatVaccinsNouveauNe((v['naissance'] as Map).cast<String, Object?>(), liste(v['saisies']), vaccins);
    final attendu = liste(v['etatVaccins']);
    for (var i = 0; i < e.length; i++) {
      memes(e[i].versJson(), attendu[i], 'vaccin[$i]');
    }
    expect(e.where((x) => x.manquant).map((x) => x.code), ['vpo0', 'hepB0']);
  });

  for (final c in liste(v['refusSaisie'])) {
    test('saisie de vaccination : ${c['nom']}', () {
      final r = matRefusSaisieVaccinNn(
          statut: '${c['statut']}', date: '${c['date']}', lot: '${c['lot']}', motif: '${c['motif']}', jour: '2026-12-08', naissance: '2026-12-07T10:00:00');
      expect(r?.code, c['code']);
      if (r != null) {
        expect(r.motif, isNotEmpty);
        expect(r.geste, isNotEmpty);
      }
    });
  }
}
