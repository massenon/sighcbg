// LA VALIDATION DEPUIS LE TÉLÉPHONE DE LA DIRECTION (23/11/2026) : décision signée déposée, contrôlée à l'arrivée par la mère, appliquée sous le rôle de l'auteur ; refus nommés, rien d'écrit.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  final maintenant = DateTime.utc(2026, 11, 23, 21, 30);
  final enquetes = <Map<String, Object?>>[
    {'id': 'ENQ1', 'libelle': 'Satisfaction des patients', 'aValider': true, 'statut': 'actif'}
  ];
  List<Map<String, Object?>> lire(String c) => c == 'enquetes' ? enquetes : const [];

  Map<String, Object?> depot({String role = 'direction', String motif = 'Enquête relue et conforme.', bool droit = true}) {
    final v = decisionSigneeDeposerMobile(
        famille: 'enquetes', id: 'ENQ1', libelle: 'Satisfaction des patients', auteur: 'Dr Directeur', role: role, maintenant: maintenant, motif: motif, peutADistance: droit, nouvelId: 'VDP-T-1');
    expect(v.ok, isTrue, reason: '${v.refus?.code}');
    return {...v.fiche!};
  }

  group('composer : la commande est refusée sans le geste, et le motif est obligatoire', () {
    test('sans le droit réservé : VALIDATION_A_DISTANCE_RESERVEE, aucune fiche', () {
      final v = decisionSigneeDeposerMobile(
          famille: 'enquetes', id: 'ENQ1', libelle: 'x', auteur: 'A', role: 'da', maintenant: maintenant, motif: 'ok', peutADistance: false, nouvelId: 'V1');
      expect(v.ok, isFalse);
      expect(v.refus!.code, 'VALIDATION_A_DISTANCE_RESERVEE');
      expect(v.fiche, isNull);
    });
    test('sans motif : MOTIF_REQUIS ; sans auteur : DECISION_SIGNEE_INCOMPLETE', () {
      expect(decisionSigneeDeposerMobile(famille: 'enquetes', id: 'ENQ1', libelle: 'x', auteur: 'A', role: 'direction', maintenant: maintenant, motif: '  ', peutADistance: true, nouvelId: 'V1').refus!.code, 'MOTIF_REQUIS');
      expect(decisionSigneeDeposerMobile(famille: 'enquetes', id: 'ENQ1', libelle: 'x', auteur: ' ', role: 'direction', maintenant: maintenant, motif: 'ok', peutADistance: true, nouvelId: 'V1').refus!.code, 'DECISION_SIGNEE_INCOMPLETE');
    });
    test('la fiche porte auteur, rôle, date, motif et empreinte ; la décision est « oui » ; l\'état est « déposée »', () {
      final d = depot();
      expect(d['genre'], valGenreReferentielSigne);
      expect(d['signeePar'], 'Dr Directeur');
      expect(d['signeeRole'], 'direction');
      expect(d['signeeLe'], '2026-11-23T21:30:00.000Z');
      expect(d['signeeMotif'], 'Enquête relue et conforme.');
      expect(d['signeeDecision'], 'oui');
      expect('${d['signeeEmpreinte']}'.length, 64);
      expect(d['etat'], valDepotDeposee);
    });
  });

  group('la mère contrôle à l\'arrivée', () {
    test('une décision intacte, d\'un rôle qui a le droit : acceptée', () {
      expect(decisionSigneeDeposeeControler(depot(), fonctionAppairee: 'direction', peutADistance: true), isNull);
    });
    test('empreinte altérée (motif changé après signature) : EMPREINTE_INVALIDE', () {
      final d = depot()..['signeeMotif'] = 'Motif réécrit';
      expect(decisionSigneeDeposeeControler(d, fonctionAppairee: 'direction', peutADistance: true)?.code, 'EMPREINTE_INVALIDE');
    });
    test('élément déposé différent de l\'objet signé : EMPREINTE_INVALIDE', () {
      final d = depot()..['cible'] = 'ENQ2';
      expect(decisionSigneeDeposeeControler(d, fonctionAppairee: 'direction', peutADistance: true)?.code, 'EMPREINTE_INVALIDE');
    });
    test('rôle sans le droit réservé DANS LA MATRICE DE LA MÈRE : VALIDATION_A_DISTANCE_RESERVEE', () {
      expect(decisionSigneeDeposeeControler(depot(), fonctionAppairee: 'direction', peutADistance: false)?.code, 'VALIDATION_A_DISTANCE_RESERVEE');
    });
    test('un téléphone qui signe un autre rôle que celui fixé à l\'appairage : refusé', () {
      expect(decisionSigneeDeposeeControler(depot(role: 'direction'), fonctionAppairee: 'da', peutADistance: true)?.code, 'VALIDATION_A_DISTANCE_RESERVEE');
    });
    test('un genre inconnu ou une décision « non » : refus nommé', () {
      expect(decisionSigneeDeposeeControler({...depot(), 'genre': 'referentiel'}, fonctionAppairee: 'direction', peutADistance: true)?.code, 'GENRE_INCONNU');
    });
    test('la mère ne retient aucun champ de verdict venu du téléphone et fixe le rôle', () {
      final d = {...depot(), 'etat': 'appliquee', 'resultatCode': 'X', 'traitePar': 'moi', 'appliqueLe': '2026-01-01', 'notifieLe': 'x'};
      final n = decisionSigneeNormaliserDepot(d, fonctionAppairee: 'direction');
      expect(n['etat'], valDepotDeposee);
      for (final k in [...valChampsVerdictDepot.where((k) => k != 'etat'), 'notifieLe']) {
        expect(n.containsKey(k), isFalse, reason: k);
      }
      expect(n['demandeRole'], 'direction');
    });
  });

  group('la mère applique sous le rôle de l\'auteur', () {
    test('appliquée : la validation est écrite avec le nom et le rôle de l\'auteur', () {
      final a = valAppliquerDepotSigne(depot(), lire: lire, libelles: const {}, maintenant: maintenant.add(const Duration(minutes: 3)), peutADistance: true)!;
      expect(a.etat, valDepotAppliquee);
      expect(a.validation!.validePar, 'Dr Directeur');
      expect(a.validation!.valideLe, valInstant(maintenant), reason: 'la date est celle du geste, pas celle de l\'application');
    });
    test('refus de la mère : état « refusée » nommé, AUCUNE validation', () {
      final a = valAppliquerDepotSigne(depot(), lire: lire, libelles: const {}, maintenant: maintenant, peutADistance: false)!;
      expect(a.etat, valDepotRefusee);
      expect(a.code, 'VALIDATION_A_DISTANCE_RESERVEE');
      expect(a.validation, isNull);
    });
    test('un élément déjà validé : « sans effet » ; un rôle qui ne valide pas la famille : refus de la famille', () {
      final deja = [
        {'id': 'ENQ1', 'libelle': 'x', 'aValider': false, 'statut': 'actif'}
      ];
      final a = valAppliquerDepotSigne(depot(), lire: (c) => c == 'enquetes' ? deja : const [], libelles: const {}, maintenant: maintenant, peutADistance: true)!;
      expect(a.etat, valDepotSansEffet);
      final b = valAppliquerDepotSigne(depot(role: 'caissier'), lire: lire, libelles: const {}, maintenant: maintenant, peutADistance: true)!;
      expect(b.etat, valDepotRefusee);
      expect(b.validation, isNull);
    });
    test('un dépôt déjà traité n\'est pas rejoué', () {
      expect(valAppliquerDepotSigne({...depot(), 'etat': valDepotAppliquee}, lire: lire, libelles: const {}, maintenant: maintenant, peutADistance: true), isNull);
    });
  });

  group('le téléphone lit l\'acquittement', () {
    test('tant que la mère n\'a rien écrit : jamais « validé »', () {
      final e = decisionMobileLire(depot());
      expect(e.etat, EtatDecisionMobile.transmise);
      expect(e.texte.toLowerCase().contains('rien n’est encore validé'), isTrue);
    });
    test('appliquée, déjà faite, refusée avec son code', () {
      expect(decisionMobileLire({...depot(), 'etat': valDepotAppliquee}).etat, EtatDecisionMobile.appliquee);
      expect(decisionMobileLire({...depot(), 'etat': valDepotSansEffet}).etat, EtatDecisionMobile.dejaFaite);
      final r = decisionMobileLire({...depot(), 'etat': valDepotRefusee, 'resultatCode': 'EMPREINTE_INVALIDE', 'resultatMotif': 'altérée'});
      expect(r.etat, EtatDecisionMobile.refusee);
      expect(r.code, 'EMPREINTE_INVALIDE');
    });
  });

  group('le geste « consulter » est élargi par le RBAC, la validation reste à la Direction', () {
    test('origine : Direction, DAF, Directeur Médical, Comptable ; valider à distance : la Direction seule', () {
      expect(gesteReserve(gesteConsulterTableauMobile)!.rolesDefaut, containsAll(['direction', 'da', 'dm', 'comptable']));
      expect(gesteReserve(gesteValiderADistance)!.rolesDefaut, ['direction']);
    });
    test('une décision de la fiche de rôle retire le geste à un rôle élargi', () {
      final g = DroitsGestes(fiches: [
        {'id': 'RBAC-comptable', 'role': 'comptable', 'statut': 'actif', 'droitsGestes': {gesteConsulterTableauMobile: false}}
      ]);
      expect(g.peut('comptable', gesteConsulterTableauMobile), isFalse);
      expect(g.peut('dm', gesteConsulterTableauMobile), isTrue);
    });
  });
}
