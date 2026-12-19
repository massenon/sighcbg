import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';
import 'm9_aide.dart';

/// LE CONTRAT DU PATIENT EST HISTORISÉ (Direction, 06/12/2026) : le geste « Changer d'assurance » clôt la couverture en cours (date de fin, statut, motif, auteur, date) et en ouvre une
/// nouvelle (date de début, police, matricule) ; rien n'est écrasé, et une facture d'avant le changement reste à l'ancienne compagnie.
void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  cas('« Changer d’assurance » : l’ancienne couverture est close avec son statut, son motif, son auteur ; la nouvelle porte la police et le matricule', (t) async {
    final m = magasin();
    await ouvrir(t, m, 'm9-assures');
    await toucher(t, find.byTooltip('Changer d’assurance').first);
    expect(find.text('Changer d’assurance'), findsWidgets);
    expect(find.textContaining('n’est pas écrasée'), findsOneWidget);
    await dater(t, 'dateEffet', 20);
    await choisir(t, 'statutCloture', 'Résiliée');
    await saisir(t, 'numeroPolice', 'POL/ESSAI/0001');
    await saisir(t, 'matricule', 'MAT-0077');
    await saisir(t, 'tauxPriseEnCharge', '70');
    await toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer le changement'));
    expect(find.text('Assurance changée — l’historique conserve la précédente.'), findsOneWidget);

    final neuve = m.collection('couverturesAssurance').actives.firstWhere((x) => x['debut'] == '2026-08-20');
    final p = m.collection('patients').parId(neuve['patientId'])!;
    final hist = m.collection('couverturesAssurance').actives.where((x) => x['patientId'] == p['id']).toList();
    expect(hist.length, 2, reason: 'la couverture reprise du dossier, close, et la nouvelle');
    final close = hist.firstWhere((x) => x['id'] != neuve['id']);
    expect(close['fin'], '2026-08-19', reason: 'close la veille de la date d’effet');
    expect(close['statutCouverture'], 'resiliee');
    expect(close['motifCloture'], isNotNull);
    expect('${close['closPar']}', isNotEmpty);
    expect('${close['closLe']}', startsWith('2026-08-16'));
    expect(assEtatCouverture(close), 'Résiliée');
    expect(neuve['numeroPolice'], 'POL/ESSAI/0001');
    expect(neuve['matricule'], 'MAT-0077');
    expect('${neuve['creePar']}', isNotEmpty);
    expect(neuve['fin'], isNull);

    // CHAQUE FACTURE POINTE VERS LA COUVERTURE DE LA DATE DU SOIN : avant le 20, l'ancienne ; à partir du 20, la nouvelle.
    final couvertures = m.collection('couverturesAssurance').actives;
    expect(couvertureALaDate(p, couvertures, '2026-08-10')!['id'], close['id']);
    expect(couvertureALaDate(p, couvertures, '2026-08-25')!['id'], neuve['id']);
    final avant = repartir(patient: p, lignes: const [], date: '2026-08-10', couvertures: couvertures);
    final apres = repartir(patient: p, lignes: const [], date: '2026-08-25', couvertures: couvertures);
    expect(avant.couvertureId, close['id']);
    expect(apres.couvertureId, neuve['id']);
  });

  cas('l’historique dit l’état de chaque couverture (« Résiliée », « En cours ») et qui a tracé le changement', (t) async {
    final m = magasin();
    await ouvrir(t, m, 'm9-assures');
    await toucher(t, find.byTooltip('Changer d’assurance').first);
    await dater(t, 'dateEffet', 10);
    await choisir(t, 'statutCloture', 'Résiliée');
    await toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer le changement'));
    final neuve = m.collection('couverturesAssurance').actives.firstWhere((x) => x['debut'] == '2026-08-10');
    expect(m.collection('couverturesAssurance').actives.where((x) => x['patientId'] == neuve['patientId']).length, 2);
    await t.pump(const Duration(seconds: 6));
    await toucher(t, find.text('Vérifier la carte').first);
    await t.pumpAndSettle();
    expect(find.text('Résiliée'), findsOneWidget);
    expect(find.text('En cours'), findsOneWidget);
    // La trace de la clôture : qui, et quand (horloge de l'essai au 16/08/2026) ; le rang de chaque couverture.
    expect(find.textContaining(', le 16/08/2026'), findsWidgets);
    expect(find.text('Principale'), findsNWidgets(2));
  });

  cas('droits : « Changer d’assurance » est ABSENT sans le droit d’écrire', (t) async {
    await ouvrir(t, magasin(), 'm9-assures', role: 'direction');
    expect(find.byTooltip('Changer d’assurance'), findsNothing);
  });
}
