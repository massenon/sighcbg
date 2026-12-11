// L'ÉTAT D'UN LIT (Direction, 06/12/2026) : à nettoyer après une sortie, hors service, fin de bionettoyage ; une admission y est refusée en le nommant.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  final maintenant = DateTime.utc(2026, 12, 6, 9);
  RefusLit refus(void Function() f) {
    try {
      f();
    } on RefusLit catch (e) {
      return e;
    }
    fail('aucun refus');
  }

  test('un lit sans état est disponible : aucune admission refusée', () {
    expect(hosEtatDuLit(null).code, hosLitDisponible);
    expect(hosEtatDuLit({'etat': 'inconnu'}).code, hosLitDisponible);
    expect(hosRefusLitNonDisponible('A1 LIT1', null), isNull);
  });

  test('la sortie rend le lit à nettoyer ; l\'admission y est refusée ; la fin du bionettoyage le rend, tracée', () {
    final p = hosPatchLitANettoyer(null, 'agent', maintenant, admissionId: 'ADM1');
    expect(p['etat'], hosLitANettoyer);
    expect(p['derniereAdmissionId'], 'ADM1');
    final r = hosRefusLitNonDisponible('A1 LIT1', p)!;
    expect(r.code, 'LIT_A_NETTOYER');
    expect(r.geste, contains('bionettoyage'));
    final q = hosPatchFinBionettoyage('A1 LIT1', p, 'ESSAI Agent', maintenant);
    expect(q['etat'], hosLitDisponible);
    expect(q['nettoyePar'], 'ESSAI Agent');
    expect(q['nettoyeLe'], '2026-12-06T09:00:00.000Z');
    expect(refus(() => hosPatchFinBionettoyage('A1 LIT1', {...p, ...q}, 'x', maintenant)).code, 'LIT_PAS_A_NETTOYER');
  });

  test('hors service : motif obligatoire, refusé sur un lit occupé ; la remise en service passe par le nettoyage', () {
    expect(refus(() => hosPatchLitHorsService('A1 LIT1', null, occupe: true, motif: 'panne', agent: 'x', maintenant: maintenant)).code, 'LIT_OCCUPE');
    expect(refus(() => hosPatchLitHorsService('A1 LIT1', null, occupe: false, motif: ' ', agent: 'x', maintenant: maintenant)).code, 'MOTIF_REQUIS');
    final p = hosPatchLitHorsService('A1 LIT1', null, occupe: false, motif: 'sommier cassé', agent: 'x', maintenant: maintenant);
    expect(p['etat'], hosLitHorsService);
    expect(hosRefusLitNonDisponible('A1 LIT1', p)!.code, 'LIT_HORS_SERVICE');
    expect(hosRefusLitNonDisponible('A1 LIT1', p)!.motif, contains('sommier cassé'));
    expect(refus(() => hosPatchLitHorsService('A1 LIT1', p, occupe: false, motif: 'x', agent: 'x', maintenant: maintenant)).code, 'LIT_DEJA_HORS_SERVICE');
    // Une sortie ne change pas un lit hors service.
    expect(hosPatchLitANettoyer(p, 'x', maintenant), isEmpty);
    expect(hosPatchLitRemisEnService('A1 LIT1', p, 'x', maintenant)['etat'], hosLitANettoyer);
    expect(refus(() => hosPatchLitRemisEnService('A1 LIT1', null, 'x', maintenant)).code, 'LIT_PAS_HORS_SERVICE');
  });

  test('transfert de lit : séjour en cours, lit libre et disponible, motif ; l’historique s’ajoute', () {
    final adm = {'id': 'ADM1', 'statut': 'en_cours', 'lit': 'A1 LIT1', 'typeChambre': 'standard'};
    FicheLit t({String vers = 'A2 LIT1', FicheLit? fiche, bool occupe = false, String motif = 'isolement', FicheLit? a}) =>
        hosPatchTransfertLit(a ?? adm, vers: vers, ficheVers: fiche, versOccupe: occupe, typeChambreVers: 'vip', motif: motif, agent: 'x', maintenant: maintenant);
    expect(refus(() => t(a: {...adm, 'statut': 'sortie'})).code, 'SEJOUR_CLOS');
    expect(refus(() => t(vers: 'A1 LIT1')).code, 'MEME_LIT');
    expect(refus(() => t(occupe: true)).code, 'LIT_OCCUPE');
    expect(refus(() => t(fiche: {'etat': hosLitANettoyer})).code, 'LIT_A_NETTOYER');
    expect(refus(() => t(motif: ' ')).code, 'MOTIF_REQUIS');
    final p = t();
    expect(p['lit'], 'A2 LIT1');
    expect(p['typeChambre'], 'vip');
    final h = p['transferts'] as List;
    expect(h.single, containsPair('de', 'A1 LIT1'));
    expect(h.single, containsPair('typeChambreAvant', 'standard'));
    expect((t(a: {...adm, ...p}, vers: 'A3 LIT1')['transferts'] as List).length, 2);
  });

  test('maintenance d’une chambre : refusée si un lit est occupé ; remise en service des lits hors service', () {
    expect(refus(() => hosPatchsChambreHorsService('A1', [(libelle: 'A1 LIT1', lit: null, occupe: true)], motif: 'peinture', agent: 'x', maintenant: maintenant)).code,
        'CHAMBRE_OCCUPEE');
    expect(refus(() => hosPatchsChambreHorsService('A1', [(libelle: 'A1 LIT1', lit: null, occupe: false)], motif: '', agent: 'x', maintenant: maintenant)).code, 'MOTIF_REQUIS');
    final p = hosPatchsChambreHorsService('A1',
        [(libelle: 'A1 LIT1', lit: null, occupe: false), (libelle: 'A1 LIT2', lit: {'etat': hosLitHorsService}, occupe: false)],
        motif: 'peinture', agent: 'x', maintenant: maintenant);
    expect(p.keys, ['A1 LIT1']);
    expect(p['A1 LIT1']!['maintenanceChambre'], 'A1');
    final r = hosPatchsChambreRemiseEnService([(libelle: 'A1 LIT1', lit: p['A1 LIT1']), (libelle: 'A1 LIT3', lit: null)], agent: 'x', maintenant: maintenant);
    expect(r.keys, ['A1 LIT1']);
    expect(r['A1 LIT1']!['etat'], hosLitANettoyer);
  });
}
