// Tableau de bord du Responsable Bloc Opératoire (demande de la Direction du 25/11/2026) : chaque indicateur est LU dans les collections du bloc, rien n'est inventé.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  final auj = DateTime(2026, 11, 25, 9); // un mercredi : semaine du 23 au 29
  final salles = [
    {'id': 'SAL1', 'libelle': 'Salle 1', 'ouvertureDebut': '08:00', 'ouvertureFin': '16:00', 'joursOuverts': [1, 2, 3, 4, 5]},
    {'id': 'SAL2', 'libelle': 'Salle 2'}, // sans plage d'ouverture : non calculable
  ];
  Map<String, Object?> inter(String id, String date, String heure, String etat, {String patientId = 'P1'}) =>
      {'id': id, 'statut': 'actif', 'date': date, 'heure': heure, 'dureeMinutes': 60, 'salleId': 'SAL1', 'etat': etat, 'patientId': patientId, 'patient': 'Patient $id', 'acte': 'Acte $id'};

  test('tout vide : zéro partout, aucune alerte, la salle sans plage reste non calculable', () {
    final r = tbbResponsableBloc(interventions: const [], salles: salles, consentements: const [], checklists: const [], comptesRendus: const [], auj: auj);
    expect(r.releve.regard.valeur, 0);
    expect(r.releve.regard.ligne, 'Aucune intervention n’est programmée aujourd’hui.');
    expect(r.duJour, isEmpty);
    expect(r.alertes, isEmpty);
    expect([for (final k in r.releve.kpis) k.valeur], everyElement('0'));
    expect(r.occupation.firstWhere((o) => o.salle == 'Salle 2').taux, isNull, reason: 'non calculable n’est pas zéro');
    expect((r.semaineDu, r.semaineAu), ('2026-11-23', '2026-11-29'));
  });

  test('jour, semaine, en cours, consentements, check-listes et comptes rendus', () {
    final interventions = [
      inter('I1', '2026-11-25', '10:00', blocEtatProgrammee),
      inter('I2', '2026-11-25', '08:00', blocEtatEnCours, patientId: 'P2'),
      inter('I3', '2026-11-27', '09:00', blocEtatProgrammee, patientId: 'P3'),
      inter('I4', '2026-11-24', '09:00', blocEtatTerminee, patientId: 'P4'),
      inter('I5', '2026-11-25', '12:00', blocEtatAnnulee, patientId: 'P5'),
      {...inter('I6', '2026-11-25', '13:00', blocEtatProgrammee, patientId: 'P6'), 'statut': 'archive'},
    ];
    final consentements = <Map<String, Object?>>[];
    final checklists = [
      {'statut': 'actif', 'moment': 'entree', 'coches': 3, 'total': 10, 'patientId': 'P9', 'dateHeure': '2026-11-20T08:00'},
    ];
    final cro = [
      {'statut': 'actif', 'dateOperation': '2026-11-22', 'patientId': 'P8'},
      {'statut': 'actif', 'dateOperation': '2026-11-10', 'patientId': 'P7'},
    ];
    final r = tbbResponsableBloc(interventions: interventions, salles: salles, consentements: consentements, checklists: checklists, comptesRendus: cro, auj: auj);
    expect(r.releve.regard.valeur, 2, reason: 'I1 et I2 ; annulée et archivée exclues');
    expect([for (final i in r.duJour) i.fiche['id']], ['I2', 'I1'], reason: 'triées par heure');
    expect(r.duJour.first.manques, contains('Consentement éclairé signé'));
    final k = {for (final x in r.releve.kpis) x.libelle: x.valeur};
    expect(k['Programmées cette semaine'], '4');
    expect(k['En cours'], '1');
    expect(k['Consentements non signés'], '3', reason: 'I1, I2, I3 (I4 terminée)');
    expect(k['Check-listes incomplètes'], '2', reason: 'une commencée incomplète + I4 terminée sans check-liste');
    expect(k['Comptes rendus à relire'], '1', reason: 'sept derniers jours');
    expect([for (final a in r.alertes) a.ecran], containsAll(['m3-bloc-dossier', 'm3-bloc-checklist', 'm3-bloc-cro']));
    final s1 = r.occupation.firstWhere((o) => o.salle == 'Salle 1');
    expect(s1.interventions, 4);
    expect(s1.taux, closeTo(4 * 60 * 100 / (5 * 8 * 60), 0.001));
  });

  test('un consentement valable retire l’intervention de l’alerte', () {
    final i = inter('I1', '2026-11-26', '10:00', blocEtatProgrammee);
    final c = blocFicheConsentement(
        intervention: i,
        texte: {'code': 'CONS', 'version': 1, 'texte': 'Texte lu', 'validation': blocTexteValide},
        signataire: 'Signataire',
        qualite: blocQualitePatient,
        signeLe: '2026-11-25T08:00:00',
        par: 'Agent');
    final r = tbbResponsableBloc(interventions: [i], salles: salles, consentements: [c], checklists: const [], comptesRendus: const [], auj: auj);
    expect({for (final x in r.releve.kpis) x.libelle: x.valeur}['Consentements non signés'], '0');
  });
}
