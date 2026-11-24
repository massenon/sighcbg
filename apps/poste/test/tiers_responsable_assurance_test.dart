import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart' as d;
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/session_caisse_poste.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';
import 'm9_aide.dart';
import 'tiers_poste_test.dart' as base;

/// LE RESPONSABLE ASSURANCE ET « FACTURES À UN TIERS » (validation de la Direction du 24/11/2026) : il détient le geste `emettre_facture_tiers` (origine), donc voit l'écran et la commande ;
/// RIEN d'autre (ni caisse, ni comptabilité générale, ni paie, ni correction d'une pièce, ni décision de l'AIB). Un rôle sans le geste ne peut pas.
void main() {
  setUpAll(chargerPolices);
  setUpAll(() => SessionCaissePoste.desactiveEnEssai = true);
  tearDown(ToastsSigh.viderPourTests);

  test('le geste est dans l\'origine du Responsable Assurance, et RIEN d\'autre de la facturation, de la caisse, de la comptabilité ou de la paie', () {
    final g = d.gestesOrigine();
    expect(g.peut('responsable_assurance', d.gesteEmettreFactureTiers), isTrue);
    expect(g.peut('direction', d.gesteEmettreFactureTiers), isFalse, reason: 'la Direction consulte');
    expect(g.peut('responsable_assurance', d.gesteCorrigerFactureTiers), isFalse);
    expect(g.peut('responsable_assurance', d.gesteAibTenir), isFalse);
    expect(g.peut('responsable_assurance', d.gesteFiscalConfirmer), isFalse);
    expect(g.peut('responsable_assurance', d.gesteClotureInventaire), isFalse);
    // Aucun autre geste ne lui vient de l'origine, hors ceux qu'il avait déjà.
    final siens = [for (final r in d.gestesReserves) if (r.rolesDefaut.contains('responsable_assurance')) r.id];
    expect(siens, contains(d.gesteEmettreFactureTiers));
    for (final id in siens) {
      expect(id, isNot(anyOf(startsWith('rh_'), startsWith('caisse_'), startsWith('paie'), d.gesteBaseExporter)), reason: id);
    }
  });

  test('l\'écran est lu par le Responsable Assurance ; la caisse, la paie et la comptabilité générale restent fermées ; un soignant ne le voit pas', () {
    final nav = DonneesNavigation.depuisDossier();
    expect(nav.matrice.peutVoir('responsable_assurance', DonneesNavigation.ecranFacturesTiers), isTrue);
    expect(nav.matrice.peutVoir('medecin', DonneesNavigation.ecranFacturesTiers), isFalse);
    for (final e in const ['m8-caisse', 'm8-sessions-caisse', 'm11-calcul', 'm9-ecritures', 'cfg-roles']) {
      expect(nav.matrice.peutVoir('responsable_assurance', e), isFalse, reason: e);
    }
  });

  test('émettre : le Responsable Assurance le peut (la décision de l\'AIB reste au comptable) ; la Direction et le médecin non', () {
    final m = base.monde();
    final code = base.tiers(m);
    final p = base.proposer(m, code, role: 'responsable_assurance');
    expect(p['ok'], isTrue, reason: '$p');
    expect(base.tp(m, 'responsable_assurance').emettre(p['id'])['code'], 'TIERS_AIB_DECISION_ABSENTE', reason: 'il émet, mais n\'a pas décidé de l\'AIB');
    expect(base.tp(m, 'responsable_assurance').deciderAib(p['id'], {'appliquer': true, 'situation': 'ifu_inactif_ou_absent'})['ok'], isFalse);
    base.tp(m, 'comptable').deciderAib(p['id'], {'appliquer': true, 'situation': 'ifu_inactif_ou_absent'});
    final e = base.tp(m, 'responsable_assurance').emettre(p['id']);
    expect(e['ok'], isTrue, reason: '$e');
    expect(m.collection(d.colFacturesTiers).parId(p['id'])!['statut'], 'actif');
    final q = base.proposer(m, code);
    expect(base.tp(m, 'direction').emettre(q['id'])['code'], 'FACTURE_TIERS_RESERVEE');
    expect(base.tp(m, 'medecin').emettre(q['id'])['code'], 'FACTURE_TIERS_RESERVEE');
  });

  cas('à l\'écran : le Responsable Assurance a « Nouvelle facture » et « Émettre », pas « Avoir » ni la décision de l\'AIB ; la Direction n\'a que la note', (t) async {
    final m = base.monde();
    final code = base.tiers(m);
    final p = base.proposer(m, code);
    await ouvrir(t, m, 'm8-factures-tiers', role: 'responsable_assurance', le: base.jour);
    t.view.physicalSize = const Size(1600, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('ftiers:reserve')), findsNothing);
    expect(find.byKey(const Key('ftiers:nouvelle')), findsOneWidget);
    expect(find.byKey(Key('ftiers:emettre:${p['id']}')), findsOneWidget);
    expect(find.byKey(Key('ftiers:aib:${p['id']}')), findsNothing, reason: 'décider de l\'AIB : le comptable');
    await ouvrir(t, m, 'm8-factures-tiers', role: 'direction', le: base.jour);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('ftiers:reserve')), findsOneWidget);
    expect(find.byKey(const Key('ftiers:nouvelle')), findsNothing);
  });
}
