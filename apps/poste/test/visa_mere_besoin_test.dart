import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/service_parametres.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/sync/service_validations_deposees.dart';

typedef M = Map<String, Object?>;

/// RACCORD DU 07/12/2026 : quand la MÈRE applique l'arbitrage d'un besoin déposé par un fileul, elle recontrôle le visa du chef de service si le paramètre est actif ; sans visa,
/// le dépôt est refusé (refus nommé `VISA_SERVICE_REQUIS`) et le bon ne bouge pas. Paramètre inactif : rien ne change.
void main() {
  final auj = DateTime(2026, 12, 7, 9);
  M bon({bool vise = false}) => {
        'id': 'BES1',
        'idSync': 'F1-BES1',
        'reference': 'BEB-2026-0001',
        'etape': 'soumis',
        'service': 'Laboratoire',
        'montantEstime': 1000,
        'lignes': <M>[],
        'statut': 'actif',
        if (vise) ...{'visaServicePar': 'ESSAI Chef', 'visaServiceLe': '2026-12-06', 'visaServiceService': 'Laboratoire'},
      };

  ({Magasin m, ServiceValidationsDeposees svc}) mere({required bool visaActif, required bool vise}) {
    final m = Magasin({
      parCollectionParametres: <M>[],
      parCollectionUsages: <M>[],
      'besoins': <M>[bon(vise: vise)],
      'commandes': <M>[],
      'notifications': <M>[],
      'validationsDeposees': <M>[],
      'rbac': <M>[],
      'utilisateurs': <M>[
        {'id': 'U-da', 'statut': 'actif', 'role': 'da', 'actif': true}
      ],
    })
      ..horloge = () => auj;
    if (visaActif) {
      final r = serviceParametres(m, auteur: () => 'Direction', horloge: () => auj).regler(visaCleActif, true, '2026-12-01', motif: 'Décision de la Direction');
      expect(r.ok, isTrue, reason: '${r.refus}');
    }
    final svc = ServiceValidationsDeposees.de(m)
      ..etiquette = 'M'
      ..horloge = () => auj;
    final d = circuitDeposer(
            famille: circuitBesoinArbitrage,
            bon: bon(vise: vise),
            role: 'da',
            acteur: 'La Direction',
            poste: 'F1',
            maintenant: auj,
            besoins: [bon(vise: vise)],
            commandes: const [],
            depots: const [],
            nouvelId: () => 'D1',
            gestes: DroitsGestes(fiches: const []))
        .fiche!
      ..[champCompteDecision] = 'U-da';
    m.collection('validationsDeposees').ajouterSansJournal(d);
    return (m: m, svc: svc);
  }

  M depot(Magasin m) => m.collection('validationsDeposees').toutes.single;
  Object? etape(Magasin m) => m.collection('besoins').parId('BES1')!['etape'];

  test('paramètre inactif : la mère applique l’arbitrage comme avant', () {
    final x = mere(visaActif: false, vise: false);
    expect(x.svc.traiter(), 1);
    expect(depot(x.m)['etat'], valDepotAppliquee);
    expect(etape(x.m), isNot('soumis'));
  });

  test('paramètre actif, bon non visé : la mère refuse (VISA_SERVICE_REQUIS), le bon reste soumis', () {
    final x = mere(visaActif: true, vise: false);
    expect(x.svc.traiter(), 1);
    expect(depot(x.m)['etat'], valDepotRefusee);
    expect(depot(x.m)['resultatCode'], visaCodeRequis);
    expect(etape(x.m), 'soumis');
  });

  test('paramètre actif, bon visé par le chef de son service : la mère applique', () {
    final x = mere(visaActif: true, vise: true);
    expect(x.svc.traiter(), 1);
    expect(depot(x.m)['etat'], valDepotAppliquee);
  });
}
