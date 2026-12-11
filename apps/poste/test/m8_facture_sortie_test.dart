import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/facture_sortie_poste.dart';
import 'package:sigh_poste/donnees/session_caisse_poste.dart';
import 'package:sigh_poste/impression/apercu.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';
import 'm8_facturation_test.dart' as f;

/// LA FACTURE DE SORTIE à la caisse : la proposition déposée par « Sorties d'hospitalisation » préremplit « Nouvelle facture » (patient, nature, lignes) ; la pièce émise porte l'admission
/// et l'origine « sortie », et le règlement suit le circuit ordinaire.
void main() {
  setUpAll(chargerPolices);
  setUpAll(() => SessionCaissePoste.desactiveEnEssai = true);
  setUp(() => ImpressionPoste.enregistrer = (pdf, nom) async => '/faux/$nom.pdf');
  tearDown(() {
    ToastsSigh.viderPourTests();
    FactureSortiePoste.enAttente.value = null;
  });

  f.cas('la proposition de sortie préremplit la facture ; émise, la pièce porte admissionId et origine « sortie »', (t) async {
    final m = f.magasin();
    final patient = m.collection('patients').toutes.first;
    final avant = {for (final x in m.collection('factures').toutes) x['id']};
    FactureSortiePoste.enAttente.value = {
      'patientId': patient['id'],
      'admissionId': 'ADM-S1',
      'lit': 'A1 LIT1',
      'lignes': [ligneSaisie(nature: 'hospitalisation', designation: 'Journée — chambre Standard (lit A1 LIT1)', quantite: 3, prixUnitaire: 5000)],
    };
    await f.ouvrir(t, m);
    await t.pump(const Duration(milliseconds: 300));
    expect(FactureSortiePoste.enAttente.value, isNull, reason: 'la proposition se reprend une seule fois');
    expect(find.textContaining('Journée — chambre Standard'), findsWidgets);
    await f.toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer et encaisser'));
    final neuves = [for (final x in m.collection('factures').toutes) if (!avant.contains(x['id'])) x];
    expect(neuves, isNotEmpty);
    final p = neuves.first;
    expect(p['admissionId'], 'ADM-S1');
    expect(p['origine'], 'sortie');
    expect(p['montantTTC'], 15000);
    expect(p['patientId'], patient['id']);
    // Une seconde facture de sortie du même séjour est refusée par la règle du domaine.
    final r = hosFactureSortie(admission: {'id': 'ADM-S1', 'statut': 'en_cours', 'lit': 'A1 LIT1', 'dateEntree': '2026-10-27'}, typeChambre: 'standard', tarifJournee: 5000, dateSortie: '2026-10-30', facturesActives: m.collection('factures').actives);
    expect(r.refus!.code, 'SORTIE_DEJA_FACTUREE');
  });

  f.cas('l’émission de la facture de sortie marque les enregistrements du séjour (factureId) : ils ne se refactureront jamais', (t) async {
    final m = f.magasin();
    final patient = m.collection('patients').toutes.first;
    m.collection('soins').ajouterSansJournal({'id': 'SOI-M1', 'statut': 'actif', 'admissionId': 'ADM-S2', 'patientId': patient['id'], 'acte': 'Injection', 'etat': 'realise', 'date': '2026-10-28', 'codePrestation': 'SO03'});
    final ligne = ligneSaisie(nature: 'acte', designation: 'Soins intramusculaires (IM)', quantite: 1, prixUnitaire: 1500)
      ..['sejourSources'] = [
        {'collection': 'soins', 'id': 'SOI-M1'}
      ];
    FactureSortiePoste.enAttente.value = {'patientId': patient['id'], 'admissionId': 'ADM-S2', 'lit': 'A1 LIT1', 'lignes': [ligne]};
    await f.ouvrir(t, m);
    await t.pump(const Duration(milliseconds: 300));
    await f.toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer et encaisser'));
    final piece = [for (final x in m.collection('factures').toutes) if (x['admissionId'] == 'ADM-S2') x].single;
    expect(m.collection('soins').parId('SOI-M1')!['factureId'], piece['id']);
  });

  f.cas('prestations d’un patient sans admission (bloc ambulatoire) : la pièce porte l’origine « prestations » et marque ses sources', (t) async {
    final m = f.magasin();
    final patient = m.collection('patients').toutes.first;
    m.collection('interventionsBloc').ajouterSansJournal({'id': 'INT-M1', 'statut': 'actif', 'etat': 'terminee', 'patientId': patient['id'], 'acte': 'Petite chirurgie', 'codePrestation': 'CH05', 'date': '2026-10-28'});
    final ligne = ligneSaisie(nature: 'acte', designation: 'Petite chirurgie', quantite: 1, prixUnitaire: 4000)
      ..['sejourSources'] = [
        {'collection': 'interventionsBloc', 'id': 'INT-M1#factureIdActe'}
      ];
    FactureSortiePoste.enAttente.value = {'patientId': patient['id'], 'admissionId': null, 'origine': 'prestations', 'lignes': [ligne]};
    await f.ouvrir(t, m);
    await t.pump(const Duration(milliseconds: 300));
    await f.toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer et encaisser'));
    final piece = [for (final x in m.collection('factures').toutes) if (x['origine'] == 'prestations') x].single;
    expect(piece['admissionId'], isNull);
    expect(m.collection('interventionsBloc').parId('INT-M1')!['factureIdActe'], piece['id']);
  });
}
