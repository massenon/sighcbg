import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  final maintenant = DateTime.utc(2026, 12, 6, 9);
  RefusAg refus(void Function() f) {
    try {
      f();
    } on RefusAg catch (r) {
      return r;
    }
    fail('aucun refus');
  }

  test('statut d’un appel : converti > écrit > suite donnée', () {
    expect(agStatutAppel({}), 'a_traiter');
    expect(agStatutAppel({'suite': 'Rappel'}), 'traite');
    expect(agStatutAppel({'suite': 'Rappel', 'statutAppel': 'a_traiter'}), 'a_traiter');
    expect(agStatutAppel({'rdvId': 'CON1'}), 'converti');
    expect(agRefusConvertirAppel({'rdvId': 'CON1'})!.code, 'APPEL_DEJA_CONVERTI');
    expect(agRefusConvertirAppel({}), isNull);
    expect(agPatchAppelConverti({'id': 'CON1', 'reference': 'R1'}, 'x', maintenant)['statutAppel'], 'converti');
  });

  test('périodes de l’agenda : jour, semaine du lundi au dimanche, mois', () {
    final j = DateTime(2026, 12, 9); // un mercredi
    expect(agPeriodeVue('jour', j), (du: '2026-12-09', au: '2026-12-09'));
    expect(agPeriodeVue('semaine', j), (du: '2026-12-07', au: '2026-12-13'));
    expect(agPeriodeVue('mois', j), (du: '2026-12-01', au: '2026-12-31'));
    expect(agDecalerVue('mois', j, 1), DateTime(2027, 1, 1));
    expect(agIndiceCouleur('Cardiologie', 6), agIndiceCouleur('Cardiologie', 6));
    expect(agIndiceCouleur('x', 0), 0);
  });

  test('lieu d’une intervention', () {
    expect(agLieuIntervention({'type': 'Domicile'}), 'domicile');
    expect(agLieuIntervention({'admissionId': 'A1'}), 'hospitalisation');
    expect(agLieuIntervention({'type': 'Consultation'}), 'cabinet');
  });

  test('bloquer une plage : refus nommés, chevauchement refusé', () {
    AgSuiviFiche b(String d, String f, {String motif = 'congé', List<AgSuiviFiche> ex = const []}) =>
        agBloquerPlage(praticien: 'Dr ESSAI', debut: d, fin: f, motif: motif, plagesExistantes: ex, agent: 'x', maintenant: maintenant);
    expect(refus(() => b('2026-12-07T10:00', '2026-12-07T09:00')).code, 'PLAGE_INVERSEE');
    expect(refus(() => b('x', '2026-12-07T09:00')).code, 'PLAGE_INVALIDE');
    expect(refus(() => b('2026-12-07T08:00', '2026-12-07T09:00', motif: ' ')).code, 'MOTIF_REQUIS');
    final p = b('2026-12-07T08:00', '2026-12-07T12:00');
    expect(refus(() => b('2026-12-07T11:00', '2026-12-07T13:00', ex: [p])).code, 'PLAGE_CHEVAUCHE');
    expect(b('2026-12-07T12:00', '2026-12-07T13:00', ex: [p])['motif'], 'congé');
    expect(agPlageBloquee('Dr ESSAI', '2026-12-07T09:30', [p]), isNotNull);
    expect(agPlageBloquee('Dr ESSAI', '2026-12-07T12:00', [p]), isNull);
    expect(agPlageBloquee('Dr AUTRE', '2026-12-07T09:30', [p]), isNull);
  });

  test('feuille de route : interventions à domicile du jour, par intervenant, triées par zone puis heure', () {
    final f = agFeuilleDeRoute([
      {'type': 'Domicile', 'date': '2026-12-07T10:00', 'medecin': 'A', 'zone': 'Nord'},
      {'type': 'Domicile', 'date': '2026-12-07T09:00', 'medecin': 'A', 'zone': 'Nord'},
      {'type': 'Domicile', 'date': '2026-12-07T08:00', 'medecin': 'A', 'zone': 'Est'},
      {'type': 'Domicile', 'date': '2026-12-08T08:00', 'medecin': 'A'},
      {'type': 'Domicile', 'date': '2026-12-07T08:00', 'medecin': 'B', 'statut': 'annulee'},
      {'type': 'Consultation', 'date': '2026-12-07T08:00', 'medecin': 'B'},
    ], '2026-12-07');
    expect(f.keys, ['A']);
    expect([for (final r in f['A']!) r['date']], ['2026-12-07T08:00', '2026-12-07T09:00', '2026-12-07T10:00']);
  });
}
