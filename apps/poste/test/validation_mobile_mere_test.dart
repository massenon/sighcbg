import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/sync/service_validations_deposees.dart';

/// LA VALIDATION DEPUIS LE TÉLÉPHONE DE LA DIRECTION, CÔTÉ MÈRE (23/11/2026) : une décision signée arrivée du téléphone est appliquée par la mère sous le rôle de son auteur (mêmes contrôles que le
/// geste direct), refus nommé et RIEN d'écrit sinon ; le verdict s'écrit sur la même fiche (c'est l'acquittement que le téléphone affiche) ; le journal dit « décision signée à distance ».
typedef M = Map<String, Object?>;
final auj = DateTime.utc(2026, 11, 23, 21, 45);

void main() {
  Magasin magasin({List<M> rbac = const []}) => Magasin({
        'enquetes': <M>[
          {'id': 'ENQ1', 'libelle': 'Satisfaction des patients', 'aValider': true, 'statut': 'actif'}
        ],
        'validationsDeposees': <M>[],
        'validationsReferentiels': <M>[],
        'audit': <M>[],
        'rbac': <M>[...rbac],
        'notifications': <M>[],
        'utilisateurs': <M>[],
      })..horloge = (() => auj);

  M depot({String role = 'direction', String? id}) {
    final v = decisionSigneeDeposerMobile(
        famille: 'enquetes', id: 'ENQ1', libelle: 'Satisfaction des patients', auteur: 'Dr Directeur', role: role, maintenant: auj.subtract(const Duration(minutes: 2)), motif: 'Enquête relue.', peutADistance: true, nouvelId: id ?? 'VDP-MOB-1');
    return {...decisionSigneeNormaliserDepot(v.fiche!, fonctionAppairee: role)};
  }

  ServiceValidationsDeposees mere(Magasin m) => ServiceValidationsDeposees.de(m)
    ..etiquette = 'M'
    ..horloge = (() => auj);

  test('appliquée : l\'élément est validé sous le nom et le rôle de l\'auteur, avec la date de SON geste ; le verdict « appliquée » s\'écrit sur la même fiche ; le journal le dit', () {
    final m = magasin();
    m.collection('validationsDeposees').ajouterSansJournal(depot());
    expect(mere(m).traiter(), 1);
    final d = m.collection('validationsDeposees').toutes.single;
    expect(d['etat'], valDepotAppliquee);
    expect(d['traitePar'], 'Poste mère');
    final e = m.collection('enquetes').toutes.single;
    expect(e['aValider'], isNot(true));
    expect(e['validePar'], 'Dr Directeur');
    expect('${e['valideLe']}', contains('2026-11-23'));
    final journal = m.collection('audit').toutes.map((j) => '$j').join(' ');
    expect(journal, contains('décision signée à distance'));
  });

  test('le droit réservé retiré dans la matrice de la mère : refusée VALIDATION_A_DISTANCE_RESERVEE, élément inchangé', () {
    final m = magasin(rbac: [
      {'id': 'RBAC-direction', 'role': 'direction', 'statut': 'actif', 'droitsGestes': {gesteValiderADistance: false}, 'definiLe': '2026-11-23'}
    ]);
    m.collection('validationsDeposees').ajouterSansJournal(depot());
    mere(m).traiter();
    final d = m.collection('validationsDeposees').toutes.single;
    expect(d['etat'], valDepotRefusee);
    expect(d['resultatCode'], 'VALIDATION_A_DISTANCE_RESERVEE');
    expect(m.collection('enquetes').toutes.single['aValider'], isTrue);
  });

  test('empreinte altérée en route : refusée EMPREINTE_INVALIDE, rien d\'écrit', () {
    final m = magasin();
    m.collection('validationsDeposees').ajouterSansJournal({...depot(), 'signeeMotif': 'Motif réécrit'});
    mere(m).traiter();
    final d = m.collection('validationsDeposees').toutes.single;
    expect(d['resultatCode'], 'EMPREINTE_INVALIDE');
    expect(m.collection('enquetes').toutes.single['aValider'], isTrue);
  });

  test('rejouée : un élément déjà validé rend « sans effet », jamais une seconde validation', () {
    final m = magasin();
    final s = mere(m);
    m.collection('validationsDeposees').ajouterSansJournal(depot());
    s.traiter();
    m.collection('validationsDeposees').ajouterSansJournal(depot(id: 'VDP-MOB-2'));
    s.traiter();
    final etats = m.collection('validationsDeposees').toutes.map((d) => d['etat']).toSet();
    expect(etats, {valDepotAppliquee, valDepotSansEffet});
  });
}
