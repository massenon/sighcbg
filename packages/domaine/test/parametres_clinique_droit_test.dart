import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// Décision AO (23/11/2026) : le droit `regler_parametres_clinique` et les bornes d'écriture des paramètres de clinique.
void main() {
  const roles = ['admin', 'da', 'direction', 'comptable', 'caissier', 'stock'];

  test('le droit est celui de l\'administrateur, de la DAF, du comptable et de la Direction ; le caissier et le stock ne l\'ont pas', () {
    expect(DroitsGestes(fiches: const []).rolesAvec(gesteReglerParametresClinique, roles), ['admin', 'da', 'direction', 'comptable']);
    expect(gesteReglerParametresClinique, 'regler_parametres_clinique');
  });

  test('chaque paramètre de clinique déclare ce geste ; une fiche de rôle peut le retirer à un seul rôle', () {
    for (final cle in const [
      'stock.delaiPreavisPeremptionJours',
      'comptabilite.balanceAgeePatientBorne1Jours',
      'comptabilite.balanceAgeePatientBorne2Jours',
      'assurances.balanceAgeeAssureurBorne1Jours',
      'assurances.balanceAgeeAssureurBorne2Jours'
    ]) {
      expect(definitionDeParametre(cle)!.geste, gesteReglerParametresClinique, reason: cle);
    }
    final f = DroitsGestes(fiches: [
      {'role': 'comptable', 'droitsGestes': {gesteReglerParametresClinique: false}}
    ]);
    expect(f.peut('comptable', gesteReglerParametresClinique), isFalse);
    expect(f.peut('da', gesteReglerParametresClinique), isTrue);
  });

  Object? essai(String cle, Object? valeur) {
    final r = Parametres.proposer(definition: definitionDeParametre(cle), versions: const [], usages: const [], valeur: valeur, dateEffet: '2030-01-01', auteur: 'Essai', motif: 'Essai de borne');
    return r.ok ? null : r.refus!.code;
  }

  test('bornes d\'écriture : préavis 1 à 730 ; première tranche 1 à 365 ; seconde de 2 à 730', () {
    expect(essai('stock.delaiPreavisPeremptionJours', 730), isNull);
    expect(essai('stock.delaiPreavisPeremptionJours', 731), isNotNull);
    expect(essai('stock.delaiPreavisPeremptionJours', 0), isNotNull);
    expect(essai('comptabilite.balanceAgeePatientBorne1Jours', 365), isNull);
    expect(essai('comptabilite.balanceAgeePatientBorne1Jours', 366), isNotNull);
    expect(essai('comptabilite.balanceAgeePatientBorne2Jours', 730), isNull);
    expect(essai('comptabilite.balanceAgeePatientBorne2Jours', 731), isNotNull);
  });

  test('la balance âgée des patients a ses tranches PROPRES, distinctes de celles des assureurs ; une paire incohérente retombe ensemble sur les valeurs semées', () {
    expect(cleBalanceAgeePatientBorne1, isNot(cleBalanceAgeeAssureurBorne1));
    expect(cleBalanceAgeePatientBorne2, isNot(cleBalanceAgeeAssureurBorne2));
    final p = [
      {'cle': cleBalanceAgeePatientBorne1, 'valeur': 15, 'dateEffet': '2026-01-01', 'version': 1, 'statut': 'actif'},
      {'cle': cleBalanceAgeePatientBorne2, 'valeur': 45, 'dateEffet': '2026-01-01', 'version': 1, 'statut': 'actif'},
    ];
    expect(bornesBalanceAgeePatientA(p, '2026-06-01'), (borne1: 15, borne2: 45));
    expect(bornesBalanceAgeeAssureurA(p, '2026-06-01'), (borne1: balanceAgeeAssureurBorne1Semee, borne2: balanceAgeeAssureurBorne2Semee), reason: 'les assureurs ne lisent pas les bornes des patients');
    final fausse = [
      {'cle': cleBalanceAgeePatientBorne1, 'valeur': 100, 'dateEffet': '2026-01-01', 'version': 1, 'statut': 'actif'},
      {'cle': cleBalanceAgeePatientBorne2, 'valeur': 45, 'dateEffet': '2026-01-01', 'version': 1, 'statut': 'actif'},
    ];
    expect(bornesBalanceAgeePatientA(fausse, '2026-06-01'), (borne1: balanceAgeeBorne1Semee, borne2: balanceAgeeBorne2Semee));
  });
}
