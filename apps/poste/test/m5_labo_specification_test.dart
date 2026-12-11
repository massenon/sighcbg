import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/m2/cs_commun.dart' show optionsAnalysesCs;
import 'package:sigh_poste/modules/m5/cat_catalogue.dart';
import 'package:sigh_poste/modules/m5/cat_reactifs.dart';
import 'package:sigh_poste/modules/m5/cat_unites.dart';
import 'package:sigh_poste/modules/m5/cat_valeurs.dart';
import 'package:sigh_poste/modules/m5/dem_prelevement.dart';
import 'package:sigh_poste/modules/m5/dem_service.dart';
import 'package:sigh_poste/modules/m5/labo_securite_poste.dart';
import 'package:sigh_poste/modules/m5/res_impression.dart';
import 'package:sigh_poste/modules/m5/res_resultats.dart';
import 'package:sigh_poste/modules/m5/sang_banque.dart';
import 'package:sigh_poste/modules/m5/sang_donneurs.dart';
import 'package:sigh_poste/shell/contexte_ecran.dart';

/// SPÉCIFICATION LABORATOIRE & BANQUE DE SANG (Direction, 08/12/2026) : un essai par critère de recette appliqué au poste, et les FILTRES AVANCÉS présents par écran.
/// Les règles sont rejouées par vecteurs dans `packages/domaine/test/labo_securite_test.dart` ; ici, ce que l'écran offre et ce qu'il écrit. Données fictives.
final _auj = DateTime(2026, 12, 8, 10);

Map<String, Object?> _demande(String id, Map<String, Object?> plus) => {
      'id': id,
      'statut': 'actif',
      'reference': 'LAB-$id',
      'patientId': 'P1',
      'patientCode': 'X/1/26',
      'patient': 'PATIENTE Essai',
      'analyseCode': 'L24',
      'analyse': 'NFS',
      'examenCode': 'NFS',
      'categorie': 'Hématologie',
      'echantillon': 'Sang total (EDTA)',
      'dateHeure': '2026-12-08T08:00:00.000Z',
      'prescripteur': 'PRESCRIPTEUR Essai',
      ...plus,
    };

Magasin _magasin({List<Map<String, Object?>> demandes = const [], List<Map<String, Object?>> poches = const [], List<Map<String, Object?>> caracteristiques = const []}) => Magasin({
      'patients': [
        {'id': 'P1', 'statut': 'actif', 'code': 'X/1/26', 'nom': 'PATIENTE', 'prenom': 'Essai', 'sexe': 'F', 'dateNaissance': '1998-05-01'},
      ],
      'grossesses': [
        {'id': 'G1', 'statut': 'actif', 'patientId': 'P1', 'ddr': '2026-05-01', 'dpa': '2027-02-05'},
      ],
      'examensLabo': [
        {'id': 'EXA01', 'statut': 'actif', 'code': 'NFS', 'designation': 'NFS', 'section': 'hematologie'},
      ],
      'variablesLabo': [
        {'id': 'VAR-HB', 'statut': 'actif', 'examen': 'NFS', 'code': 'HB', 'libelle': 'Hémoglobine', 'type': 'numerique', 'unite': 'g_dl', 'min': 12, 'max': 16, 'actif': true},
      ],
      'unitesLabo': [
        {'id': 'g_dl', 'statut': 'actif', 'symbole': 'g/dl', 'libelle': 'gramme par décilitre', 'domaine': 'Hématologie'},
      ],
      'demandesAnalyses': demandes,
      'poches': poches,
      'donneurs': [
        {'id': 'DON0001', 'statut': 'actif', 'reference': 'DON-0001', 'nom': 'DONNEUR Essai', 'groupe': 'O+', 'type': 'Bénévole', 'dernierDon': '2026-01-10', 'eligible': true},
      ],
      'caracteristiquesCatalogue': caracteristiques,
      'audit': const [],
    }, 'POSTE');

Future<void> _monter(WidgetTester t, Magasin m, Widget ecran, String id) async {
  t.view.physicalSize = const Size(1600, 3000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(MaterialApp(
      home: Scaffold(
          body: SingleChildScrollView(
              child: ContexteEcran(
                  ecranId: id,
                  role: 'admin',
                  droit: const Droit(voir: true, editer: true, annuler: true),
                  magasin: m,
                  utilisateur: 'U-ESSAI',
                  aller: (_) {},
                  horloge: () => _auj,
                  child: ecran)))));
  await t.pump(const Duration(milliseconds: 200));
}

/// Les libellés des filtres de TOUS les tableaux affichés.
Set<String> _filtres(WidgetTester t) => {
      for (final w in t.widgetList<TableauSigh>(find.byType(TableauSigh)))
        for (final f in w.filtres) f.libelle
    };

void main() {
  group('filtres avancés présents par écran', () {
    final attendus = <String, (Widget, List<String>)>{
      'm5-demandes-maternite': (const EcranDemandesService.maternite(), ['Statut du résultat', 'Prescripteur', 'Urgence', 'Période']),
      'm5-demandes-hospitalisation': (const EcranDemandesService.hospitalisation(), ['Service hospitalier', 'Statut du tube', 'Urgence vitale', 'Période']),
      'm5-prelevement': (const EcranPrelevement(), ['Statut de la file', 'Type de prélèvement', 'Urgence']),
      'm5-resultats': (const EcranResultats(), ['Paillasse', 'Statut de saisie', 'Valeur critique', 'Période', 'Prescripteur']),
      'm5-impression-resultats': (const EcranImpressionResultats(), ['Statut de remise', 'Période', 'Paillasse']),
      'm5-catalogue': (const EcranCatalogueAnalyses(), ['Sous-traitance', 'Statut']),
      'm5-unites': (const EcranUnitesLabo(), ['Système', 'Statut']),
      'm5-valeurs-reference': (const EcranValeursReference(), ['Sexe (lignes réglées)', 'Seuil critique saisi']),
      'm5-reactifs': (const EcranReactifsLabo(), ['Statut du flacon']),
      'm5-banque-sang': (const EcranBanqueSang(), ['Type de produit', 'Statut de la poche', 'Péremption sous 5 jours']),
      'm5-donneurs': (const EcranDonneurs(), ['Éligibilité', 'Statut sérologique']),
    };
    for (final e in attendus.entries) {
      testWidgets(e.key, (t) async {
        final m = _magasin(demandes: [
          _demande('D1', {'secteurDemandeur': 'MATERNITÉ', 'hospitalise': true, 'serviceDemandeur': 'Hospitalisation', 'etatAnalyse': 'valide', 'preleveLe': '2026-12-08T08:10:00.000Z', 'valideLe': '2026-12-08T09:00:00.000Z', 'valeurs': {'HB': 13}}),
          _demande('D2', {'etatAnalyse': 'attente_prelevement'}),
        ], poches: [
          {'id': 'POC1', 'statut': 'actif', 'reference': 'PSL-1', 'produit': 'cgr', 'groupe': 'O+', 'datePeremption': '2026-12-11', 'etat': 'actif', 'reserve': false},
        ]);
        await _monter(t, m, e.value.$1, e.key);
        final presents = _filtres(t);
        for (final l in e.value.$2) {
          expect(presents, contains(l), reason: '${e.key} : filtre « $l »');
        }
      });
    }
  });

  group('recette : valeurs de référence et valeur critique', () {
    final fiche = {
      'id': 'CAR-analyse-L24-1',
      'statut': 'actif',
      'cible': cibleCatalogueAnalyse,
      'code': 'L24',
      'version': 1,
      'dateEffet': '2026-12-01',
      'champs': {
        'valeursReference': [
          {'variable': 'HB', 'sexe': 'F', 'ageMin': 18, 'basse': 12, 'haute': 16},
          {'variable': 'HB', 'sexe': 'FE', 'ageMin': 18, 'basse': 11, 'haute': 15, 'critiqueBasse': 7},
        ]
      },
    };

    testWidgets('patiente de 28 ans enceinte : la ligne « Femme enceinte » s’applique (Hb 11,5 normale, 6,5 critique)', (t) async {
      final m = _magasin(caracteristiques: [fiche]);
      await _monter(t, m, const EcranResultats(), 'm5-resultats');
      final c = ContexteEcran.of(t.element(find.byType(EcranResultats)));
      final d = _demande('D9', {'etatAnalyse': 'valide_technique'});
      final v = m.collection('variablesLabo').actives.first;
      expect(enceintePourDemande(c, d), isTrue);
      expect(variablePatientLabo(c, v, d).variable['min'], 11);
      expect(laboDrapeau(variablePatientLabo(c, v, d).variable, 11.5), 'N');
      expect(valeursCritiquesLabo(c, d, {'HB': 6.5}), hasLength(1));
      expect(valeursCritiquesLabo(c, d, {'HB': 11.5}), isEmpty);
    });

    testWidgets('valeur critique validée : notification critique au prescripteur, sans le nom du patient', (t) async {
      final m = _magasin(caracteristiques: [fiche]);
      await _monter(t, m, const EcranResultats(), 'm5-resultats');
      final c = ContexteEcran.of(t.element(find.byType(EcranResultats)));
      final d = _demande('D9', {'etatAnalyse': 'valide', 'valeurs': {'HB': 6.5}});
      final crit = valeursCritiquesLabo(c, d);
      notifierValeursCritiques(c, d, crit);
      final n = m.collection('notifications').actives.single;
      expect(n['type'], 'valeur_critique');
      expect(n['priorite'], 'critique');
      expect(n['poste'], 'prescripteur');
      expect('${n['detail']}', isNot(contains('PATIENTE')));
      expect('${n['detail']}', contains('X/1/26'));
      notifierValeursCritiques(c, d, const []);
      expect(m.collection('notifications').actives, hasLength(1), reason: 'sans valeur critique, rien n’est écrit');
    });
  });

  group('recette : catalogue', () {
    test('une analyse suspendue pour rupture de réactif est ABSENTE de la prescription', () {
      final m = Magasin({
        'analyses': [
          {'id': 'A1', 'statut': 'actif', 'code': 'L1', 'designation': 'SUSPENDUE', 'categorie': 'Biochimie', 'suspendue': true, 'motifSuspension': 'Rupture'},
          {'id': 'A2', 'statut': 'actif', 'code': 'L2', 'designation': 'ACTIVE', 'categorie': 'Biochimie'},
        ],
      }, 'POSTE');
      final codes = [for (final o in optionsAnalysesCs(m, _auj)) o.valeur];
      expect(codes, contains('L2'));
      expect(codes, isNot(contains('L1')));
      expect(analysesPrescriptibles(m.collection('analyses').actives).map((a) => a['code']), ['L2']);
    });
  });

  group('recette : banque de sang', () {
    testWidgets('les gestes d’une poche suivent son statut (commande impossible absente) ; la péremption proche se filtre', (t) async {
      final m = _magasin(poches: [
        {'id': 'POC1', 'statut': 'actif', 'reference': 'PSL-1', 'produit': 'cgr', 'groupe': 'O+', 'datePeremption': '2026-12-11', 'etat': 'actif', 'reserve': false},
        {'id': 'POC2', 'statut': 'actif', 'reference': 'PSL-2', 'produit': 'cgr', 'groupe': 'A+', 'datePeremption': '2026-12-30', 'etat': 'actif', 'statutPoche': 'quarantaine', 'origine': 'donneur'},
        {'id': 'POC3', 'statut': 'actif', 'reference': 'PSL-3', 'produit': 'pfc', 'groupe': 'B+', 'datePeremption': '2026-12-30', 'etat': 'actif', 'statutPoche': 'reserve', 'reserve': true},
      ]);
      await _monter(t, m, const EcranBanqueSang(), 'm5-banque-sang');
      expect(find.byKey(const Key('sang:reserver:PSL-1')), findsOneWidget);
      expect(find.byKey(const Key('sang:qualifier:PSL-1')), findsNothing);
      expect(find.byKey(const Key('sang:qualifier:PSL-2')), findsOneWidget);
      expect(find.byKey(const Key('sang:reserver:PSL-2')), findsNothing, reason: 'une poche en quarantaine ne se réserve pas');
      expect(find.byKey(const Key('sang:delivrer:PSL-3')), findsOneWidget);
      expect(find.byKey(const Key('sang:reserver:PSL-3')), findsNothing, reason: 'une poche réservée est verrouillée');
      final f = t.widget<TableauSigh>(find.byType(TableauSigh)).filtres.firstWhere((x) => x.nom == 'peremptionProche');
      final p = m.collection('poches').actives;
      expect([for (final x in p) if (f.correspond!(x, 'oui')) x['reference']], ['PSL-1']);
      expect(t.widget<KpiSigh>(find.byWidgetPredicate((w) => w is KpiSigh && w.libelle == 'Disponibles')).valeur, '1', reason: 'quarantaine et réservée ne sont pas disponibles');
    });

    test('réservation : incompatibilité ABO bloquante, poche verrouillée après réservation', () {
      final poche = {'reference': 'PSL-1', 'produit': 'cgr', 'groupe': 'A+', 'datePeremption': '2026-12-30'};
      expect(sangRefusReservation(poche, patientId: 'P1', aboPatient: 'O', rhPatient: 'pos', jour: '2026-12-08')?.code, 'ABO_INCOMPATIBLE');
      final reservee = {...poche, ...sangPatchReservation(patientId: 'P1', patientCode: 'X/1/26', utilisateur: 'U', maintenant: _auj)};
      expect(sangRefusReservation(reservee, patientId: 'P2', aboPatient: 'A', rhPatient: 'pos', jour: '2026-12-08')?.code, 'POCHE_NON_DISPONIBLE');
    });

    test('mise à disposition : les quatre marqueurs négatifs sont exigés', () {
      final p = {'reference': 'PSL-2', 'statutPoche': 'quarantaine', 'origine': 'donneur', 'datePeremption': '2026-12-30', 'marqueur_vih': 'negatif'};
      expect(sangRefusLiberation(p, jour: '2026-12-08')?.code, 'QUALIFICATION_INCOMPLETE');
    });
  });

  group('recette : impression et remise', () {
    testWidgets('« Marquer comme remis » est offert pour un résultat validé et non encore remis', (t) async {
      final m = _magasin(demandes: [
        _demande('D1', {'etatAnalyse': 'valide', 'valeurs': {'HB': 13}}),
        _demande('D2', {'etatAnalyse': 'valide', 'valeurs': {'HB': 13}, 'remisLe': '2026-12-08T09:00:00.000Z', 'remisA': 'La patiente'}),
      ]);
      await _monter(t, m, const EcranImpressionResultats(), 'm5-impression-resultats');
      expect(find.byKey(const Key('res:remettre:LAB-D1')), findsOneWidget);
      expect(find.byKey(const Key('res:remettre:LAB-D2')), findsNothing);
    });
  });
}
