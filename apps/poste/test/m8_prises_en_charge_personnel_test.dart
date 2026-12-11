// PRISES EN CHARGE DU PERSONNEL (Direction, 06/12/2026) : soins gratuits, hors comptabilité et hors chiffre d'affaires, mais traçables. Navigation et droits dérivés, état en
// lecture seule filtré par agent, recettes et état de caisse sans la part du personnel.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/main.dart';
import 'package:sigh_poste/modules/pil/pil_commun.dart';

import 'aide_polices.dart';

final donnees = DonneesNavigation.depuisDossier();
final auj = DateTime(2026, 12, 6, 10);

Map<String, Object?> ligne(String id, String categorie, String designation, int montant, {int personnel = 0}) => {
      'id': id,
      'categorie': categorie,
      'designation': designation,
      'quantite': 1,
      'prixUnitaire': montant,
      'montantBrut': montant,
      'remise': 0,
      'montant': montant,
      'partAssureur': 0,
      'partPersonnel': personnel,
      'partPatient': montant - personnel,
      'statutPaiement': montant - personnel > 0 ? 'paye' : 'du',
      'montantRegle': montant - personnel,
    };

Map<String, Object?> piece(String id, String jour, List<Map<String, Object?>> lignes, {String? agent, String patient = 'PATIENT Essai'}) {
  int s(String c) => lignes.fold(0, (a, l) => a + (l[c] as int));
  return {
    'id': id,
    'numero': 'FAC-2026-0000$id',
    'date': '${jour}T09:00:00.000',
    'type': 'Prescription',
    'patientId': 'p-$id',
    'patient': patient,
    'lignes': lignes,
    'montantHT': s('montant'),
    'montantTTC': s('montant'),
    'partAssurance': 0,
    'partPersonnel': s('partPersonnel'),
    'partPatient': s('partPatient'),
    'priseEnChargePersonnel': agent != null,
    'personnelId': agent,
    'montantPaye': s('partPatient'),
    'reliquat': 0,
    'modePaiement': 'especes',
    'statutPaiement': 'soldee',
    'statut': 'actif',
  };
}

Magasin jeu() => Magasin({
      'personnel': [
        {'id': 'ag-1', 'matricule': 'M-001', 'nomComplet': 'AGENT Premier', 'service': 'Laboratoire', 'statut': 'actif'},
        {'id': 'ag-2', 'matricule': 'M-002', 'nomComplet': 'AGENT Second', 'service': 'Maternité', 'statut': 'actif'},
      ],
      'factures': [
        // Entièrement prise en charge : 5 000 F de consultation servis à un agent.
        piece('1', '2026-12-06', [ligne('L001', 'consultation', 'Consultation générale', 5000, personnel: 5000)], agent: 'ag-1', patient: 'AGENT Premier'),
        // Mixte : 4 000 F d'analyse pris en charge, 3 000 F de médicament réglés par l'agent.
        piece('2', '2026-12-06', [ligne('L001', 'analyse', 'Glycémie', 4000, personnel: 4000), ligne('L002', 'medicament', 'Amoxicilline 500 mg', 3000)], agent: 'ag-2', patient: 'AGENT Second'),
        // Ordinaire : 2 000 F réglés par un patient.
        piece('3', '2026-12-06', [ligne('L001', 'consultation', 'Consultation générale', 2000)]),
      ],
    });

Future<void> ouvrir(WidgetTester t, Magasin m, String ecran, String role) async {
  t.view.physicalSize = const Size(1600, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(key: UniqueKey(), donnees: donnees, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: ecran, magasin: m, horloge: () => auj));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(chargerPolices);

  test('l’écran est à la rangée « Facturation & Caisse » après le rapprochement Mobile Money, avec les droits de lecture de « Recettes par période »', () {
    const id = DonneesNavigation.ecranPrisesEnChargePersonnel;
    expect(donnees.manifeste.ecran(id)!.label, 'Prises en charge du personnel');
    for (final r in ['admin', 'comptable', 'da', 'caissier', 'direction', 'medecin', 'laborantin', 'reception']) {
      expect(donnees.matrice.peutVoir(r, id), donnees.matrice.peutVoir(r, 'm8-recettes'), reason: r);
    }
    // ADAPTÉ (décision de la Direction du 08/12/2026, nuit, « rubans par parcours », `planRubans`) : l'écran est au méga-menu « Facturation » du ruban Caisse, après
    // les factures à une entreprise ; les recettes sont à « Encaissements & caisse ».
    final rangee = donnees.manifeste.rangeeDe(id)!;
    expect(rangee.label, DonneesNavigation.libelleRangeeCaisseFacturation);
    final i = rangee.ecrans.indexOf(DonneesNavigation.ecranFacturesTiers);
    expect(rangee.ecrans[i + 1], id);
  });

  testWidgets('l’état liste ce qui a été servi gratuitement, à la valeur du tarif, et se filtre par agent ; aucune commande d’écriture', (t) async {
    await ouvrir(t, jeu(), DonneesNavigation.ecranPrisesEnChargePersonnel, 'comptable');
    expect(find.byKey(const Key('pecp:regle')), findsOneWidget);
    // « Ce mois-ci » n'est pas posé d'office : toute la période, les deux prises en charge (5 000 + 4 000), jamais la part réglée ni la pièce ordinaire.
    expect(find.text(money(9000)), findsWidgets);
    expect(find.text('Consultation générale'), findsOneWidget);
    expect(find.text('Glycémie'), findsOneWidget);
    expect(find.text('Amoxicilline 500 mg'), findsNothing);
    expect(find.text('AGENT Premier'), findsWidgets);
    expect(find.text('Maternité'), findsWidgets);
    for (final commande in ['Nouveau', 'Modifier', 'Archiver', 'Supprimer', 'Importer']) {
      expect(find.text(commande), findsNothing, reason: commande);
    }
    // Filtre par agent : la seule prise en charge de cet agent.
    final f = t.widget<PilChamp>(find.byType(PilChamp).first).maitre;
    f.poser('agent', 'ag-2');
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Glycémie'), findsOneWidget);
    expect(find.text('Consultation générale'), findsNothing);
    expect(find.text(money(4000)), findsWidgets);
    expect(find.text(money(9000)), findsNothing);
  });

  testWidgets('recettes par période : le facturé ne compte pas la part du personnel', (t) async {
    await ouvrir(t, jeu(), 'm8-recettes', 'comptable');
    // Imputé : 0 + 3 000 + 2 000 ; encaissé : 5 000. La valeur au tarif (14 000) n'apparaît nulle part.
    expect(find.text(money(5000)), findsWidgets);
    expect(find.text(money(14000)), findsNothing);
    expect(find.text('100 %'), findsOneWidget);
    expect(find.byKey(const Key('recettes:pec-personnel')), findsOneWidget);
  });
}
