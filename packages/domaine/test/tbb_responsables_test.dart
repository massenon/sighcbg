import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// TABLEAUX DE BORD DES RESPONSABLES RADIOLOGIE ET ASSURANCE (Direction, 25/11/2026) : des LECTURES des registres réels ; un délai sans paire tracée est
/// « non disponible » (jamais zéro) ; le seuil d'alerte est un réglage passé par l'appelant.
void main() {
  final auj = DateTime(2026, 11, 25, 10);

  group('Responsable Radiologie', () {
    final demandes = [
      {'id': 'D1', 'statut': 'demandee', 'dateHeure': '2026-11-25T08:00:00', 'modalite': 'echographie'},
      {'id': 'D2', 'statut': 'payee', 'dateHeure': '2026-11-25T09:00:00', 'modalite': 'radiographie', 'urgent': true},
      {'id': 'D3', 'statut': 'payee', 'dateHeure': '2026-11-10T09:00:00', 'modalite': 'scanner'},
      {'id': 'D4', 'statut': 'executee', 'dateHeure': '2026-11-20T09:00:00', 'examenCode': 'IMG-IRM'},
      {'id': 'D5', 'statut': 'validee', 'dateHeure': '2026-11-02T08:00:00', 'modalite': 'echographie', 'urgent': true},
      {'id': 'D6', 'statut': 'archive', 'dateHeure': '2026-11-25T07:00:00', 'modalite': 'echographie'},
      {'id': 'D7', 'statut': 'validee', 'dateHeure': '2026-10-02T08:00:00', 'modalite': 'irm'},
    ];
    final crs = [
      {'id': 'C1', 'statut': 'brouillon', 'conclusion': '', 'demandeImagerieId': 'D4'},
      {'id': 'C2', 'statut': 'brouillon', 'conclusion': 'Normal.'},
      {'id': 'C3', 'statut': 'rendu', 'renduLe': '2026-11-02T20:00:00', 'demandeImagerieId': 'D5'},
      {'id': 'C4', 'statut': 'rendu', 'renduLe': '2026-10-03T08:00:00', 'demandeImagerieId': 'D7'},
    ];
    final catalogue = [
      {'code': 'IMG-IRM', 'modalite': 'irm'},
    ];

    test('indicateurs, listes et alertes lus des registres ; le seuil est le réglage passé', () {
      final r = tbbRadiologie(demandes: demandes, comptesRendus: crs, catalogue: catalogue, auj: auj, seuilSansCompteRenduJours: 5);
      String kpi(String l) => r.releve.kpis.firstWhere((k) => k.libelle == l).valeur;
      expect(r.releve.regard.valeur, 2, reason: 'deux demandes payées à exécuter');
      expect(kpi('En attente de la caisse'), '1');
      expect(kpi('Demandes du jour'), '2', reason: 'l’archivée ne compte pas');
      expect([for (final d in r.duJour) d['id']], ['D1', 'D2']);
      expect([for (final d in r.urgentes) d['id']], ['D2'], reason: 'une urgente rendue (validée) n’est plus en cours');
      expect(kpi('Comptes rendus à rédiger'), '1');
      expect(kpi('Comptes rendus à rendre'), '1');
      expect(kpi('Rendus ce mois-ci'), '1');
      expect([for (final d in r.sansCompteRendu) d['id']], ['D3', 'D4'], reason: 'payées ou exécutées depuis 5 jours ou plus');
      expect(r.seuilSansCompteRenduJours, 5);
      expect(r.parModalite, [('Échographie', 2), ('Radiographie', 1), ('Scanner', 1), ('IRM — imagerie par résonance magnétique', 1)]);
      expect(r.delaiMoyenHeures, 12, reason: 'D5 demandée à 8 h, rendue à 20 h le même jour');
      expect(kpi('Délai moyen de rendu'), '12 h');
    });

    test('sans seuil passé : la valeur d’attente du réglage (7 jours), jamais un littéral de l’écran', () {
      final r = tbbRadiologie(demandes: demandes, comptesRendus: crs, catalogue: catalogue, auj: auj);
      expect(r.seuilSansCompteRenduJours, seuilSeme(tbbCleAlerteSansCompteRenduJours));
      expect(definitionDeParametre(tbbCleAlerteSansCompteRenduJours)?.source, contains('à valider'));
      expect([for (final d in r.sansCompteRendu) d['id']], ['D3']);
    });

    test('jeu vide : tout à zéro, le délai est « non disponible », aucune liste inventée', () {
      final r = tbbRadiologie(demandes: const [], comptesRendus: const [], catalogue: const [], auj: auj);
      expect(r.releve.regard.valeur, 0);
      expect(r.delaiMoyenHeures, isNull);
      expect(r.releve.kpis.firstWhere((k) => k.libelle == 'Délai moyen de rendu').valeur, 'non disponible');
      expect(r.duJour, isEmpty);
      expect(r.parModalite, isEmpty);
    });
  });

  group('Responsable Assurance', () {
    final assureurs = [
      {'code': 'AFR', 'nom': 'AFRICAINE DES ASSURANCES', 'statut': 'actif'},
      {'code': 'ASK', 'nom': 'ASK ASSURANCE BENIN', 'statut': 'actif'},
    ];
    final patients = [
      {'id': 'P1', 'assureur': 'AFR', 'statut': 'actif'},
      {'id': 'P2', 'assureur': 'ASK', 'statut': 'actif'},
      {'id': 'P3', 'statut': 'actif'},
    ];
    final factures = [
      {'id': 'F1', 'assureur': 'AFR', 'date': '2026-11-25', 'partAssurance': 8000, 'statut': 'actif'},
      {'id': 'F2', 'assureur': 'AFR', 'date': '2026-10-10', 'partAssurance': 2000, 'statut': 'actif'},
      {'id': 'F3', 'assureur': 'ASK', 'date': '2026-07-01', 'partAssurance': 5000, 'statut': 'actif'},
      {'id': 'F4', 'assureur': 'ASK', 'date': '2026-10-20', 'partAssurance': 1000, 'statut': 'actif'},
      {'id': 'F5', 'date': '2026-11-25', 'partAssurance': 0, 'statut': 'actif'},
    ];
    final meres = [
      {'id': 'M1', 'compagnieCode': 'ASK', 'compagnie': 'ASK ASSURANCE BENIN', 'debut': '2026-10-01', 'fin': '2026-10-31', 'statut': 'actif', 'reglements': [{'date': '2026-11-05', 'montant': 1000}]},
    ];
    final tiers = [
      {'id': 'T1', 'type': typeFactureTiersPayeur, 'statut': statutFactureTiersEmise, 'tiersCode': 'ENT1', 'tiersNom': 'Entreprise Une', 'date': '2026-10-01', 'montantDu': 30000, 'delaiPaiementJours': 30},
      {'id': 'T2', 'type': typeFactureTiersPayeur, 'statut': statutFactureTiersBrouillon, 'tiersCode': 'ENT1', 'tiersNom': 'Entreprise Une', 'date': '2026-11-20', 'montantDu': 5000},
    ];
    TbbAssurance lire({List<Map<String, Object?>>? f}) => tbbAssurance(
        assureurs: assureurs,
        patients: patients,
        factures: f ?? factures,
        relances: const [],
        facturesMere: meres,
        facturesTiers: tiers,
        reglementsTiers: [
          {'id': 'R1', 'tiersCode': 'ENT1', 'date': '2026-11-12', 'montant': 2500, 'statut': 'actif'}
        ],
        lettragesTiers: const [],
        carteValide: (p) => p['id'] != 'P2',
        bornesAssureurs: (borne1: 30, borne2: 90),
        bornesTiers: (borne1: 30, borne2: 90),
        auj: auj);

    test('prises en charge du jour, cartes expirées, balance en quatre tranches, tiers, relevés à émettre, règlements du mois', () {
      final r = lire();
      String kpi(String l) => r.releve.kpis.firstWhere((k) => k.libelle == l).valeur;
      expect([for (final f in r.prisesEnChargeDuJour) f['id']], ['F1']);
      expect(kpi('Assurés actifs'), '2');
      expect(kpi('Cartes expirées'), '1');
      expect(r.libellesTranches, ['0 à 30 jours', '31 à 60 jours', '61 à 90 jours', 'plus de 90 jours']);
      final afr = r.creancesAssureurs.firstWhere((c) => c.code == 'AFR');
      expect(afr.tranches, [8000, 2000, 0, 0], reason: 'F2 a 46 jours');
      final ask = r.creancesAssureurs.firstWhere((c) => c.code == 'ASK');
      expect(ask.tranches, [0, 1000, 0, 5000]);
      final ent = r.tiers.single;
      expect((ent.emises, ent.brouillons, ent.du, ent.echu), (1, 1, 30000, 30000), reason: 'échéance au 31/10 dépassée');
      expect(kpi('Factures à un tiers en attente'), '1');
      expect(r.moisReleve, '2026-10');
      expect([for (final x in r.relevesAEmettre) x.code], ['AFR'], reason: 'ASK a sa facture mère d’octobre ; AFR non');
      expect(r.reglementsMois, 3500);
      expect(r.nbReglementsMois, 2);
    });

    test('jeu vide : aucune créance, aucun tiers, aucun relevé à émettre', () {
      final r = tbbAssurance(
          assureurs: const [],
          patients: const [],
          factures: const [],
          relances: const [],
          facturesMere: const [],
          facturesTiers: const [],
          reglementsTiers: const [],
          lettragesTiers: const [],
          carteValide: (_) => true,
          bornesAssureurs: (borne1: 30, borne2: 90),
          bornesTiers: (borne1: 30, borne2: 90),
          auj: auj);
      expect(r.creancesAssureurs, isEmpty);
      expect(r.tiers, isEmpty);
      expect(r.relevesAEmettre, isEmpty);
      expect(r.releve.regard.valeur, 0);
    });
  });
}
