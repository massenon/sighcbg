// LE RÈGLEMENT DIFFÉRÉ À L'ÉMISSION (Direction, 01/12/2026) : le geste réservé, la durée maximale, le plafond, le patient identifié, l'engagement posé à l'émission. Vecteurs : test/vecteurs/differe.json.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  final cas = ((jsonDecode(File('test/vecteurs/differe.json').readAsStringSync()) as Map)['cas'] as List).cast<Map<String, Object?>>();

  for (final c in cas) {
    test('${c['nom']}', () {
      final gestes = DroitsGestes(fiches: [for (final f in (c['fiches'] as List? ?? const [])) (f as Map).cast<String, Object?>()]);
      final r = refusDiffere(
        gestes: gestes,
        role: '${c['role']}',
        patientIdentifie: c['patientIdentifie'] == true,
        resteDu: c['resteDu'] as num,
        dateFacture: '${c['dateFacture']}',
        dateEcheance: '${c['dateEcheance']}',
        joursMax: c['joursMax'] as int,
        plafond: c['plafond'] as num,
      );
      expect(r?.code, c['code']);
      if (r != null) {
        expect(r.motif, isNotEmpty);
        expect(r.geste, isNotNull, reason: 'un refus se nomme : code, motif, geste');
      }
    });
  }

  test('le geste est déclaré : admin, DAF et Direction d’origine, jamais le caissier ; la commande est réservée', () {
    final g = DroitsGestes(fiches: const []);
    for (final r in ['admin', 'da', 'direction']) {
      expect(g.peut(r, gesteCaisseAccorderDiffere), isTrue, reason: r);
    }
    for (final r in ['caissier', 'comptable', 'medecin', 'reception']) {
      expect(g.peut(r, gesteCaisseAccorderDiffere), isFalse, reason: r);
    }
    expect(gesteReserve(gesteCaisseAccorderDiffere)!.ecran, 'm8-facturation');
  });

  test('les deux paramètres : durée 30 jours et aucun plafond d’attente, bornés, réglés par le geste des paramètres de caisse, à valider', () {
    final j = definitionDeParametre(cleCaisseDiffereJoursMax)!;
    expect(j.defaut, 30);
    expect(j.type, TypeParametre.entier);
    expect(seuilEntierDe(cleCaisseDiffereJoursMax, 0), 30, reason: 'hors bornes : la valeur d’attente');
    expect(seuilEntierDe(cleCaisseDiffereJoursMax, 45), 45);
    final p = definitionDeParametre(cleCaisseDifferePlafond)!;
    expect(p.defaut, 0, reason: '0 = aucun plafond (illimité)');
    expect(seuilEntierDe(cleCaisseDifferePlafond, 100000), 100000);
    for (final d in [j, p]) {
      expect(d.geste, gesteCaisseParametres);
      expect(d.famille, 'caisse');
      expect(d.mobile, isFalse);
      expect(d.source, isNotNull);
    }
  });

  test('l’engagement posé à l’émission a le format de « Reliquats », plus l’auteur du geste ; une tranche hors bornes est ramenée', () {
    final e = engagementDePaiement(dateEcheance: '2026-12-31', modalite: 'echeancier', tranches: 40, montant: 9000, recuPar: 'Caissier', accordePar: 'Directrice', prisLe: '2026-12-01', origine: 'emission');
    expect(e['tranches'], 12);
    expect(e['modalite'], 'echeancier');
    expect(e['accordePar'], 'Directrice');
    expect(e['origine'], 'emission');
    expect(e['montant'], 9000);
    expect(engagementDePaiement(dateEcheance: '2026-12-31', modalite: 'unique', tranches: 5, montant: 1, recuPar: 'a', accordePar: 'b', prisLe: 'c')['tranches'], 1);
    expect(engagementDePaiement(dateEcheance: 'x', modalite: 'echeancier', tranches: 0, montant: 1, recuPar: 'a', accordePar: 'b', prisLe: 'c')['tranches'], 1);
    expect(aEngagementALEmission({'engagement': e}), isTrue);
    final r = engagementDePaiement(dateEcheance: '2026-12-31', modalite: 'unique', tranches: 1, montant: 5, recuPar: 'a', prisLe: 'c');
    expect(r.containsKey('accordePar'), isFalse, reason: 'à Reliquats, nul différé accordé');
    expect(aEngagementALEmission({'engagement': r}), isFalse);
    expect(aEngagementALEmission({'engagement': {'date': 'x'}}), isFalse);
    expect(aEngagementALEmission({}), isFalse);
  });
}
