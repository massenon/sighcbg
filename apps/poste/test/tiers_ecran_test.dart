import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart' as d;
import 'package:sigh_poste/donnees/session_caisse_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/parcours_caisse.dart';
import 'package:sigh_poste/donnees/tiers_poste.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';
import 'm9_aide.dart';
import 'tiers_poste_test.dart' as base;

/// L'ÉCRAN « Factures à un tiers » (`m8-factures-tiers`, BE 1 à BE 12, 23/11/2026) : la commande est ABSENTE sans le geste ; le caissier propose et émet mais ne décide pas de l'AIB ; le comptable
/// décide ; la pièce émise passe son écriture ; le règlement se lettre ; la créance se lit ; la CAISSE n'encaisse que la part du patient (BE 11).
void grandEcran(WidgetTester t) {
  t.view.physicalSize = const Size(1600, 3000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
}

Future<void> ouvrirEcran(WidgetTester t, Magasin m, String role) async {
  await ouvrir(t, m, 'm8-factures-tiers', role: role, le: base.jour);
  grandEcran(t);
  await t.pump(const Duration(milliseconds: 300));
}

void main() {
  setUpAll(chargerPolices);
  // La caisse est verrouillée sans session (23/11/2026) : ces tests ne portent pas sur la session.
  setUpAll(() => SessionCaissePoste.desactiveEnEssai = true);
  tearDown(ToastsSigh.viderPourTests);

  test('l\'écran est au ruban de « Facturation & Caisse », juste après « Factures », avec ses droits de lecture', () {
    final nav = DonneesNavigation.depuisDossier();
    final rangee = nav.manifeste.rangeeDe('m8-factures')!;
    final i = rangee.ecrans.indexOf('m8-factures');
    expect(rangee.ecrans.indexOf(DonneesNavigation.ecranFacturesTiers), greaterThan(i), reason: 'dans la rangée, après « Factures »');
    // ADAPTÉ (décision de la Direction du 08/12/2026, nuit, « rubans par parcours », `planRubans`) : méga-menu « Facturation » : factures, fiche facture, proforma, puis
    // factures à une entreprise.
    expect(rangee.ecrans.indexOf(DonneesNavigation.ecranFacturesTiers) - i, lessThanOrEqualTo(3), reason: 'juste après (avec la fiche facture et la proforma)');
    expect(nav.matrice.peutVoir('caissier', DonneesNavigation.ecranFacturesTiers), isTrue);
    expect(nav.matrice.peutVoir('medecin', DonneesNavigation.ecranFacturesTiers), isFalse);
  });

  cas('sans le geste (la Direction consulte) : la commande est ABSENTE, la note nomme le geste', (t) async {
    final m = base.monde();
    await ouvrirEcran(t, m, 'direction');
    expect(find.byKey(const Key('ftiers:reserve')), findsOneWidget);
    expect(find.byKey(const Key('ftiers:nouvelle')), findsNothing, reason: 'absente, jamais grisée');
  });

  cas('le caissier propose une facture à deux patients, ne décide pas de l\'AIB ; le comptable décide ; le caissier émet ; l\'écriture est passée', (t) async {
    final m = base.monde();
    final code = base.tiers(m);
    await ouvrirEcran(t, m, 'caissier');
    await toucher(t, find.byKey(const Key('ftiers:nouvelle')));
    await choisir(t, 'tiersCode', '$code — Entreprise Fictive SARL');
    for (final (num, ligne) in [('FN-T-0001', 'L1'), ('FN-T-0002', 'L1')]) {
      await t.enterText(find.descendant(of: find.byKey(const Key('kit:champ:numero')), matching: find.byType(TextField)), num);
      await t.pump();
      await toucher(t, find.byKey(const Key('ftiers:chercher')));
      await toucher(t, find.byKey(Key('ftiers:ajouter:$ligne')));
    }
    await toucher(t, find.byKey(const Key('ftiers:proposer')));
    await t.pump(const Duration(milliseconds: 400));
    final f = m.collection(d.colFacturesTiers).toutes.single;
    expect(f['statut'], 'brouillon');
    expect((f['patients'] as List).length, 2);
    expect(f['base'], 10000 + 15000, reason: 'la ligne L1 de chaque facture, au reste facturable');
    // Le caissier n'a pas la commande de l'AIB ; il émet, mais la décision manque : refus nommé, rien d'écrit.
    expect(find.byKey(Key('ftiers:aib:${f['id']}')), findsNothing);
    await toucher(t, find.byKey(Key('ftiers:emettre:${f['id']}')));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('TIERS_AIB_DECISION_ABSENTE'), findsOneWidget);
    expect(m.collection(d.colFacturesTiers).parId(f['id'])!['statut'], 'brouillon');
    ToastsSigh.viderPourTests();

    // Le comptable décide de l'AIB (la situation choisie, le taux arrêté du barème).
    await ouvrirEcran(t, m, 'comptable');
    await toucher(t, find.byKey(Key('ftiers:aib:${f['id']}')));
    await choisir(t, 'appliquer', 'Appliquer l’AIB');
    await saisir(t, 'taux', '5');
    await choisir(t, 'mode', 'La clinique l’ajoute à sa facture');
    await toucher(t, find.byKey(const Key('ftiers:aib-valider')));
    await t.pump(const Duration(milliseconds: 400));
    final dec = m.collection(d.colFacturesTiers).parId(f['id'])!['aibDecision'] as Map;
    expect([dec['appliquer'], dec['taux']], [true, 5]);
    ToastsSigh.viderPourTests();

    // Le caissier émet : numéro définitif (poste seul), dû = base + AIB, écriture équilibrée.
    await ouvrirEcran(t, m, 'caissier');
    await toucher(t, find.byKey(Key('ftiers:emettre:${f['id']}')));
    await t.pump(const Duration(milliseconds: 400));
    final e = m.collection(d.colFacturesTiers).parId(f['id'])!;
    expect([e['statut'], e['numero'], e['montantDu'], e['ecritureStatut']], ['actif', 'FT-2026-0001', 26250, 'passee']);
    expect(find.text('FT-2026-0001'), findsWidgets);
    expect(find.byKey(Key('ftiers:avoir:${f['id']}')), findsNothing, reason: 'corriger : pas le caissier');
  });

  cas('règlement reçu, lettrage partiel, créance et trop-perçu lus à l\'écran ; le délettrage exige un motif', (t) async {
    final m = base.monde();
    final code = base.tiers(m);
    final p = base.proposer(m, code);
    base.tp(m, 'comptable').deciderAib(p['id'], {'appliquer': true, 'taux': '5'});
    base.tp(m, 'caissier').emettre(p['id']);
    await ouvrirEcran(t, m, 'comptable');
    expect(kpis(t).sublist(0, 4), ['0', '1', '26 250 FCFA', '0 FCFA']);
    await toucher(t, find.text('Règlements et lettrage').first);
    await toucher(t, find.byKey(const Key('ftiers:nouveau-reglement')));
    await choisir(t, 'tiersCode', '$code — Entreprise Fictive SARL');
    await saisir(t, 'montant', '30000');
    await saisir(t, 'referencePaiement', 'VIR-77');
    await toucher(t, find.byKey(const Key('ftiers:reglement-valider')));
    await t.pump(const Duration(milliseconds: 400));
    final r = m.collection(d.colReglementsTiers).toutes.single;
    expect(r['numero'], 'RGT-2026-0001');
    await toucher(t, find.byKey(Key('ftiers:lettrer:${r['id']}')));
    await saisir(t, 'p_${p['id']}', '20000');
    await toucher(t, find.byKey(const Key('ftiers:lettrer-valider')));
    await t.pump(const Duration(milliseconds: 400));
    expect(m.collection(d.colLettragesTiers).actives.single['montant'], 20000);
    await toucher(t, find.text('Créances').last);
    expect(find.byKey(const Key('ftiers:nonlettre')), findsOneWidget);
    expect(textes(t).any((x) => x.contains('10 000')), isTrue, reason: 'le trop-perçu (30 000 reçus, 20 000 lettrés) reste non lettré');
    expect(base.tp(m, 'comptable').creances()['total'], 6250);
  });

  test('BE 11 — la CAISSE n\'encaisse que la part du patient : la pièce émise réduit sa part, le reste est au tiers', () {
    final m = base.monde();
    // La facture du patient dans sa forme de caisse : chaque ligne porte sa part du patient.
    final f = m.collection('factures');
    f.mettreAJour('FAC-T1', {
      'partPatient': 25000,
      'lignes': [
        {'id': 'L1', 'designation': 'Consultation', 'montant': 10000, 'partAssureur': 0, 'partPatient': 10000, 'statutPaiement': 'a_payer'},
        {'id': 'L2', 'designation': 'Examen', 'montant': 20000, 'partAssureur': 5000, 'partPatient': 15000, 'statutPaiement': 'a_payer'},
      ],
    });
    final code = base.tiers(m);
    final p = base.tp(m, 'caissier').proposer({
      'tiersCode': code,
      'lignes': [
        {'factureId': 'FAC-T1', 'ligneId': 'L1', 'montant': 10000},
        {'factureId': 'FAC-T1', 'ligneId': 'L2', 'montant': 6000},
      ],
    });
    expect(p['ok'], isTrue, reason: '$p');
    base.tp(m, 'comptable').deciderAib(p['id'], {'appliquer': false, 'motif': 'Exonéré'});
    final e = base.tp(m, 'caissier').emettre(p['id']);
    expect(e['facturesPatientReduites'], 1);
    final apres = m.collection('factures').parId('FAC-T1')!;
    expect(apres['partPatient'], 25000 - 16000);
    expect(apres['partTiers'], 16000);
    expect((apres['lignes'] as List).map((l) => (l as Map)['partPatient']).toList(), [0, 9000]);
    expect(apres['partAssurance'] ?? 0, 0);
    final r = encaisserFacture(m, 'FAC-T1', maintenant: base.jour);
    expect(r.montantRegle, 9000, reason: 'le patient ne règle que sa part : 15 000 - 6 000');
    // Un avoir TOTAL rétablit la part du patient (si elle n'est pas encore encaissée) : la caisse peut de nouveau l'encaisser.
    final m2 = base.monde();
    m2.collection('factures').mettreAJour('FAC-T1', {
      'partPatient': 10000,
      'lignes': [
        {'id': 'L1', 'designation': 'Consultation', 'montant': 10000, 'partAssureur': 0, 'partPatient': 10000, 'statutPaiement': 'a_payer'},
      ],
    });
    final c2 = base.tiers(m2);
    final p2 = base.tp(m2, 'caissier').proposer({
      'tiersCode': c2,
      'lignes': [
        {'factureId': 'FAC-T1', 'ligneId': 'L1', 'montant': 10000}
      ]
    });
    base.tp(m2, 'comptable').deciderAib(p2['id'], {'appliquer': false, 'motif': 'Exonéré'});
    base.tp(m2, 'caissier').emettre(p2['id']);
    expect(m2.collection('factures').parId('FAC-T1')!['partPatient'], 0);
    final av = base.emettreAvoirTiersPourTest(m2, 'comptable', p2['id'], 10000);
    expect(av.ok, isTrue, reason: '${av.refus?.code} ${av.refus?.motif}');
    expect(m2.collection('factures').parId('FAC-T1')!['partPatient'], 10000);
    expect(m2.collection('factures').parId('FAC-T1')!['partTiers'], 0);
  });

  test('le registre MECeF des avoirs lit la collection UNIQUE `avoirs` : l\'avoir d\'un tiers y figure, aucune collection à part n\'est écrite', () {
    final m = base.monde();
    final code = base.tiers(m);
    final p = base.proposer(m, code);
    base.tp(m, 'comptable').deciderAib(p['id'], {'appliquer': true, 'taux': '5'});
    base.tp(m, 'caissier').emettre(p['id']);
    final r = base.emettreAvoirTiersPourTest(m, 'comptable', p['id'], 5000);
    expect(r.ok, isTrue);
    expect(m.collection('avoirs').actives.where((a) => a['type'] == d.typeAvoirFactureTiers), hasLength(1));
    expect(m.collection(d.colAvoirsTiersAncienne).toutes, isEmpty);
  });

  cas("BE 11 à l'écran : la caisse propose « Facturer un tiers » avant l'encaissement ; la pièce émise, elle dit la part du patient et n'encaisse que le reste", (t) async {
    final m = base.monde();
    final code = base.tiers(m);
    // Une facture du jeu à régler, ni payée ni normalisée : on la rend facturable à un tiers.
    final fac = m.collection('factures').actives.firstWhere((f) => ((f['reliquat'] as num?) ?? 0) > 0 && f['proforma'] != true && (f['lignes'] as List).isNotEmpty);
    m.collection('factures').mettreAJour(fac['id'], {
      'numeroMecef': null,
      'montantPaye': 0,
      'reliquat': fac['partPatient'],
      'lignes': [
        for (final l in fac['lignes'] as List) {...(l as Map).cast<String, Object?>(), 'statutPaiement': 'a_payer', 'montantRegle': null, 'prixManquant': null}
      ],
    });
    await ouvrir(t, m, 'm8-paiements', role: 'caissier', le: base.jour);
    grandEcran(t);
    await toucher(t, find.widgetWithText(BoutonSigh, 'Encaisser').first);
    expect(find.byKey(const Key('caisse:facturer-tiers')), findsOneWidget, reason: 'le caissier émet : la commande est là');
    expect(find.byKey(const Key('caisse:part-tiers')), findsNothing);
    await toucher(t, find.byKey(const Key('caisse:facturer-tiers')));
    expect(find.text('Nouvelle facture à un tiers'), findsOneWidget);
    expect(find.byKey(const Key('ftiers:chercher')), findsOneWidget);
    // Hors écran, la pièce est proposée puis émise sur la première ligne ; la caisse en porte la part.
    final id = '${fac['id']}';
    final ligne = ((m.collection('factures').parId(id)!['lignes'] as List).first as Map).cast<String, Object?>();
    final part = (ligne['partPatient'] as num).toInt();
    final p = base.tp(m, 'caissier').proposer({
      'tiersCode': code,
      'lignes': [
        {'factureId': id, 'ligneId': ligne['id'], 'montant': part}
      ],
    });
    expect(p['ok'], isTrue, reason: '$p');
    base.tp(m, 'comptable').deciderAib(p['id'], {'appliquer': false, 'motif': 'Exonéré'});
    expect(base.tp(m, 'caissier').emettre(p['id'])['ok'], isTrue);
    expect(m.collection('factures').parId(id)!['partTiers'], part);
  });
}
