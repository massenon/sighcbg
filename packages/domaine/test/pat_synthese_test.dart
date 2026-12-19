// LA FICHE PATIENT (Direction, 06/12/2026) : bandeau d'alerte permanent lu sur le dossier ; historique filtrable ; liaison référence ↔ contre-référence par le numéro.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  final p = <String, Object?>{'id': 'P1', 'code': 'X/1/26', 'allergies': ['Iode', patAucuneAllergie], 'groupeSanguin': 'O-', 'maladiesChroniques': 'Diabète; HTA'};

  test('le bandeau : allergies, groupe et rhésus, maladies chroniques ; un dossier vide le dit', () {
    final b = patBandeau(p);
    expect(b.allergies, ['Iode']);
    expect(b.groupeSanguin, 'O-');
    expect(b.chroniques, ['Diabète', 'HTA']);
    expect(b.vide, isFalse);
    final v = patBandeau({'id': 'P2'});
    expect(v.vide, isTrue);
    expect(v.groupeSanguin, isNull);
  });

  test('l’historique : tous les types, du plus récent au plus ancien, filtrable', () {
    final h = patHistorique(
      patient: p,
      consultations: [
        {'patientId': 'P1', 'date': '2026-11-02', 'motif': 'Fièvre', 'diagnosticCode': 'A00', 'diagnostic': 'Libellé saisi'},
        {'patientId': 'AUTRE', 'date': '2026-11-03'},
      ],
      admissions: [{'patientId': 'P1', 'dateEntree': '2026-11-05', 'chambre': '2', 'lit': 'B'}],
      analyses: [{'patientId': 'P1', 'dateHeure': '2026-11-01T08:00', 'analyse': 'NFS'}],
      imageries: [{'patientId': 'P1', 'dateHeure': '2026-10-30T08:00', 'examen': 'Radio'}],
      pieces: [{'patientCode': 'X/1/26', 'dateDelivrance': '2026-11-04', 'libelle': 'Certificat médical'}],
    );
    expect([for (final e in h) e.type], ['hospitalisation', 'certificat', 'consultation', 'laboratoire', 'imagerie']);
    expect(h[2].detail, contains('A00 Libellé saisi'));
    expect(h.first.detail, contains('en cours'));
    final seules = patHistorique(patient: p, consultations: [{'patientId': 'P1', 'date': '2026-11-02'}], pieces: [{'patientId': 'P1', 'dateDelivrance': '2026-11-04'}], types: {'certificat'});
    expect([for (final e in seules) e.type], ['certificat']);
  });

  test('référence et contre-référence se lient dans les deux sens par le numéro', () {
    final h = patHistorique(
      patient: p,
      references: [
        {'patientCode': 'X/1/26', 'numero': 'REF-1', 'sens': 'sortante', 'dateReference': '2026-11-10', 'centreDestination': 'Centre A'},
        {'patientCode': 'X/1/26', 'numero': 'REF-2', 'sens': 'sortante', 'dateReference': '2026-11-12'},
      ],
      contreReferences: [{'numeroReference': 'REF-1', 'reference': 'CR-9', 'dateArrivee': '2026-11-15', 'centreAccueil': 'Centre A'}],
    );
    final ref1 = h.firstWhere((e) => e.reference == 'REF-1');
    final retour = h.firstWhere((e) => e.reference == 'CR-9');
    expect(ref1.lien, 'CR-9');
    expect(ref1.detail, contains('contre-référence reçue le 2026-11-15'));
    expect(retour.lien, 'REF-1');
    expect(retour.detail, contains('REF-1'));
    expect(h.firstWhere((e) => e.reference == 'REF-2').detail, 'aucune contre-référence reçue');
  });
}
