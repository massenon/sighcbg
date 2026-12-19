import 'dart:convert';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// LES MODÈLES DE TEXTE PROPOSÉS (Direction, 10/12/2026) : treize modèles, chacun recevable comme une version du texte en vigueur, sans donnée réelle, associé à un type par son
/// intitulé, semé sans rien écraser et marqué « à valider par » le rôle qui contresigne (le Directeur Médical à l'origine, décision du 10/12/2026).
void main() {
  test('treize modèles, identifiants uniques, chacun recevable comme une version (variables du moteur, mentions de sa trame)', () {
    expect(patGraineModelesTexte, hasLength(13));
    expect(patGraineModelesTexte.map((m) => m.id).toSet(), hasLength(13));
    for (final m in patGraineModelesTexte) {
      final r = patRefusModeleRiche(trameId: m.trame, corps: m.corps, motif: patMotifModelePropose(), dateEffet: '2026-12-10', aujourdhui: '2026-12-10');
      expect(r, isNull, reason: '${m.id} : ${r?.code} ${r?.motif}');
      expect(texteRicheRefus(m.corps), isNull, reason: m.id);
      expect(patVariablesDuTexteRiche(m.corps), contains('patient_nom_complet'), reason: m.id);
      expect(m.anomalies, isNotEmpty, reason: '${m.id} : les anomalies du papier sont dites');
    }
  });

  test('aucune donnée réelle : ni nom de clinique, ni ville, ni téléphone, ni signataire écrits dans un texte', () {
    for (final m in patGraineModelesTexte) {
      final brut = patTexteBrutRiche(m.corps);
      expect(RegExp(r'[Cc]linique\s+[A-Z]').hasMatch(brut), isFalse, reason: '${m.id} : la clinique passe par {{clinique_nom}}');
      expect(RegExp(r'\d{2}\s\d{2}\s\d{2}\s\d{2}').hasMatch(brut), isFalse, reason: '${m.id} : aucun téléphone');
      expect(brut, isNot(contains('Fait à')), reason: '${m.id} : lieu et date sont portés par la pièce imprimée');
      expect(RegExp(r'Docteur\s+[A-Z]{2}').hasMatch(brut), isFalse, reason: '${m.id} : le signataire est {{medecin_signataire}}');
    }
  });

  test('le texte rendu : variables remplacées, zones « …… » laissées, mise en forme gardée (puces, gras)', () {
    final m = patGraineModelesTexte.firstWhere((x) => x.id == 'deces');
    final valeurs = patValeursVariables(
        patient: {'nom': 'ESSAI', 'prenom': 'Prénom', 'dateNaissance': '1950-12-11'},
        nomMedecin: 'MÉDECIN Essai',
        reference: 'R-1',
        dateDelivrance: '2026-12-10',
        clinique: (nom: 'CLINIQUE ESSAI', adresse: 'Rue Essai', ville: 'Ville Essai'),
        saisies: {'date_evenement': '2026-12-09', 'heure_evenement': '14 h 30'});
    final r = patRendreContenuRiche(m.corps, valeurs);
    expect(r.refus, isNull);
    expect(r.brut, contains('Docteur MÉDECIN Essai, Médecin en service à la CLINIQUE ESSAI'));
    expect(r.brut, contains('ESSAI Prénom, à l’âge de 75 ans'), reason: 'âge révolu à la date de délivrance (anniversaire le lendemain)');
    expect(r.brut, contains('le 09/12/2026 à 14 h 30 heures'));
    expect(r.brut, contains('Lieu du décès : ……'));
    final p = patGraineModelesTexte.firstWhere((x) => x.id == 'prenuptial');
    final ops = jsonDecode(p.corps) as List;
    expect(ops.where((o) => (o as Map)['attributes']?['list'] == 'bullet'), isNotEmpty);
    expect(ops.where((o) => (o as Map)['attributes']?['bold'] == true), isNotEmpty);
  });

  test('VARIABLE_SANS_VALEUR : un âge ni calculable ni déclaré refuse la délivrance (rien n’est inventé) ; l’âge déclaré sert à défaut', () {
    Map<String, String?> v(Map<String, Object?> patient) =>
        patValeursVariables(patient: patient, nomMedecin: 'M', reference: 'R', dateDelivrance: '2026-12-10', clinique: (nom: 'C', adresse: 'A', ville: 'V'));
    expect(v({'nom': 'X'})['patient_age'], isNull);
    expect(v({'nom': 'X', 'age': '41'})['patient_age'], '41');
    expect(v({'nom': 'X', 'dateNaissance': '2000-01-01'})['patient_age'], '26');
    final m = patGraineModelesTexte.firstWhere((x) => x.id == 'arret-travail-hospitalisation');
    final r = patRendreContenuRiche(m.corps, v({'nom': 'X'}));
    expect(r.refus!.code, codeVariableSansValeur);
    expect(r.refus!.motif, contains('Âge du patient'));
  });

  test('les variables saisies à la délivrance viennent du jeu : une nouvelle variable saisie est rendue sans autre liste', () {
    final v = patValeursVariables(
        patient: const {'nom': 'X'},
        nomMedecin: 'M',
        reference: 'R',
        dateDelivrance: '2026-12-10',
        clinique: (nom: 'C', adresse: 'A', ville: 'V'),
        saisies: {'date_debut': '2026-12-01', 'date_fin': '2026-12-05', 'duree': '3 mois', 'candidature': 'au concours', 'sexe_enfant': 'masculin', 'motif': 'm', 'duree_arret': '4'});
    expect(v['date_debut'], '01/12/2026');
    expect(v['date_fin'], '05/12/2026');
    expect(v['duree'], '3 mois');
    expect(v['candidature'], 'au concours');
    expect(v['sexe_enfant'], 'masculin');
    expect(v['motif'], 'm');
    expect(v['duree_arret'], '4');
    for (final x in patVariablesCertificat.where((x) => x.saisie != null)) {
      expect(v.containsKey(x.cle), isTrue, reason: x.cle);
    }
  });

  test('association par l’intitulé du type (sans casse, accents ni ponctuation) ; aucun modèle pour un intitulé inconnu', () {
    expect(patModeleProposePour({'libelle': 'CERTIFICAT MEDICAL DE DECES'})!.id, 'deces');
    expect(patModeleProposePour({'libelle': 'Certificat médical d\'accouchement'})!.id, 'accouchement');
    expect(patModeleProposePour({'libelle': 'Certificat médical d’arrêt de travail et/ou d’hospitalisation'})!.id, 'arret-travail-hospitalisation');
    expect(patModeleProposePour({'libelle': 'Certificat médical de visite et de contre-visite'})!.id, 'visite-contre-visite');
    expect(patModeleProposePour({'libelle': 'Fiche d’aptitude (médecine du travail)'}), isNull);
    expect(patModeleProposePour({'libelle': 'Certificat d’aptitude'}), isNull, reason: 'un autre type que le certificat MÉDICAL d’aptitude');
  });

  group('le plan de semis', () {
    final types = [
      {'id': 'T1', 'libelle': 'Certificat médical de décès'},
      {'id': 'T2', 'libelle': 'Attestation de grossesse', 'trame': 'grossesse'},
      {'id': 'T3', 'libelle': 'Attestation de grossesse (sans trame)'},
      {'id': 'T4', 'libelle': 'Certificat médical prénuptial'},
      {'id': 'T5', 'libelle': 'Type sans modèle'},
      {'id': 'T6', 'libelle': 'Attestation de grossesse'},
    ];

    test('une version par type sans texte, marquée à valider par le Directeur Médical ; rien pour un type qui a déjà un texte ; trame exigée', () {
      final existantes = [
        {'trame': 'T4', 'version': 1, 'dateEffet': '2026-11-30', 'corps': 'x', 'statut': 'archive'},
      ];
      final plan = patPlanSemisModeles(types, existantes, jour: '2026-12-10', par: patAuteurModelePropose, le: '2026-12-10T08:00:00Z');
      final ecrits = plan.where((x) => x.fiche != null).toList();
      expect(ecrits.map((x) => x.typeId), ['T1', 'T2']);
      final f = ecrits.first.fiche!;
      expect(f['trame'], 'T1');
      expect(f['version'], 1);
      expect(f['dateEffet'], '2026-12-10');
      expect(f['aValider'], isTrue);
      expect(f['motifAValider'], patMentionModelePropose());
      expect('${f['motifAValider']}', contains('à valider par le Directeur Médical'));
      expect(professionnelsNommes('${f['motifAValider']}'), ['Directeur Médical']);
      final autre = patPlanSemisModeles(types.take(1), const [], jour: '2026-12-10', par: 'G', le: 'L', valideur: 'Libellé réglé').single.fiche!;
      expect('${autre['motifAValider']}', contains('à valider par le Libellé réglé'), reason: 'le libellé affiché du rôle, lu par l’appelant');
      expect(ecrits[1].fiche!['trame'], 'grossesse', reason: 'l’attestation de grossesse range son texte sous sa trame');
      expect(plan.firstWhere((x) => x.typeId == 'T4').raison, contains('garde'), reason: 'un texte retiré (archivé) ne revient pas');
      expect(plan.firstWhere((x) => x.typeId == 'T6').raison, contains('trame'));
      expect(plan.any((x) => x.typeId == 'T3' || x.typeId == 'T5'), isFalse);
      // rejoué sur ce qu'il a écrit, le plan n'écrit plus rien
      final rejoue = patPlanSemisModeles(types, [...existantes, for (final e in ecrits) e.fiche!], jour: '2026-12-10', par: 'x', le: 'y');
      expect(rejoue.where((x) => x.fiche != null), isEmpty);
    });

    test('la version semée est figée comme les autres (MODELE_FIGE), la contresignature reste libre', () {
      final f = patPlanSemisModeles(types.take(1), const [], jour: '2026-12-10', par: 'G', le: 'L').single.fiche!;
      expect(patGardeModele('modifier', {...f, 'corps': 'autre'}, f), contains(codeModeleFige));
      expect(patGardeModele('modifier', {...f, 'aValider': false, 'validePar': 'X'}, f), isNull);
    });
  });

  test('le geste de contresignature : origine Directeur Médical et administrateur, personne d’autre', () {
    final g = gesteReserve(gesteCertificatTextesContresigner)!;
    expect(g.ecran, 'cfg-types-piece');
    final d = gestesOrigine();
    expect(d.peut('dm', gesteCertificatTextesContresigner), isTrue);
    expect(d.peut('admin', gesteCertificatTextesContresigner), isTrue);
    for (final r in ['medecin', 'direction', 'da', 'infirmier']) {
      expect(d.peut(r, gesteCertificatTextesContresigner), isFalse, reason: r);
    }
    final retire = DroitsGestes(fiches: [
      {'role': 'dm', 'droitsGestes': {gesteCertificatTextesContresigner: false}}
    ]);
    expect(retire.peut('dm', gesteCertificatTextesContresigner), isFalse, reason: 'réglable par la fiche de rôle');
  });
}
