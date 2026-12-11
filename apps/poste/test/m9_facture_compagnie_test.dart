import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/facture_compagnie_poste.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';
import 'm9_aide.dart';

/// La facture à la compagnie d'assurance (Direction, 05/12/2026) : le BROUILLON (consultable, imprimable marqué « BROUILLON », modifiable, archivable), puis la VALIDATION, puis la NORMALISATION
/// (MECeF) avec l'IFU de la compagnie, qui reste un choix ; le règlement par la compagnie avec ou sans retenue d'AIB ; le détail complet à l'impression.
void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  Future<Map<String, Object?>> brouillon(WidgetTester t, dynamic m) async {
    await ouvrir(t, m, 'm9-facture-mere');
    await toucher(t, find.byKey(const Key('mere:faire-brouillon')));
    await t.pumpAndSettle();
    final b = m.collection('facturesMere').actives.where((x) => x['etat'] == 'brouillon').single as Map<String, Object?>;
    return b;
  }

  cas('le brouillon : sans numéro, détail figé sur toutes les catégories, réserve ses factures patients, ne se règle pas', (t) async {
    final m = magasin();
    final b = await brouillon(t, m);
    expect(b['numero'], isNull);
    expect(b.containsKey('dateEmission'), isFalse);
    final detail = (b['detail'] as List).cast<Map>();
    expect(detail, isNotEmpty);
    expect(detail.every((l) => l['patientNom'] != null && l['factureNumero'] != null && l['partAssureur'] != null && l.containsKey('taux') && l.containsKey('categorie')), isTrue);
    expect(assTotalDetailMere(detail.cast<Map<String, Object?>>()), b['montantReclame']);
    // Réservées : l'émission directe est refusée en nommant le brouillon.
    expect(find.byKey(const Key('mere:deja-reclamees')), findsOneWidget);
    await toucher(t, find.text('Émettre la facture mère'));
    await t.pumpAndSettle();
    expect(find.textContaining('FILLE_DEJA_FACTUREE'), findsWidgets);
    expect(m.collection('facturesMere').actives.where((x) => x['etat'] != 'brouillon' && x['dateEmission'] == '2026-08-16'), isEmpty);
    // Un brouillon ne se règle pas.
    expect(() => assReglerMere({...b, 'id': 'X'}, date: '2026-08-17', montant: 100, reference: 'V'), throwsA(isA<RefusReglementMere>()));
    await t.pump(const Duration(seconds: 15));
  });

  cas('le brouillon s’imprime marqué BROUILLON, avec le détail de toutes les prestations prises en charge', (t) async {
    final m = magasin();
    final b = await brouillon(t, m);
    await toucher(t, find.text('Brouillons').first);
    await t.pumpAndSettle();
    await toucher(t, find.byKey(Key('mere:brouillon:imprimer:${b['id']}')));
    await t.pumpAndSettle();
    expect(find.textContaining('BROUILLON — FACTURE MÈRE'), findsWidgets);
    expect(find.textContaining('n’est pas émise'), findsWidgets);
    expect(find.text('DÉTAIL DES PRESTATIONS PRISES EN CHARGE — PAR ASSURÉ ET PAR FACTURE PATIENT'), findsWidgets);
    expect(find.text('TOTAL DES PARTS ASSUREUR'), findsWidgets);
  });

  // RÈGLE PRO-FORMA (décision de l'utilisateur, 10/12/2026) : le relevé reprend des factures patient non normalisées ; il se valide quand même, et l'impression le dit.
  cas('relevé fait de factures pro-forma : « Imprimer » porte la mention « factures pro-forma », chaque ligne son numéro ; « Valider » reste possible', (t) async {
    final m = magasin();
    for (final f in m.collection('factures').toutes) {
      m.collection('factures').mettreAJour('${f['id']}', {'statutMecef': 'en_attente', 'numeroMecef': null, 'codeMecefDgi': null}, journaliser: false);
    }
    final b = await brouillon(t, m);
    await toucher(t, find.text('Brouillons').first);
    await t.pumpAndSettle();
    await toucher(t, find.byKey(Key('mere:brouillon:imprimer:${b['id']}')));
    await t.pumpAndSettle();
    expect(find.textContaining('Factures pro-forma'), findsWidgets);
    expect(find.text('pro-forma'), findsWidgets, reason: 'la ligne d’une pro-forma ne porte que son numéro');
    await t.tap(find.text('Fermer').last);
    await t.pumpAndSettle();
    expect(find.widgetWithText(BoutonSigh, 'Valider'), findsWidgets, reason: 'la validation ne dépend pas de la normalisation des pièces');
    await toucher(t, find.byKey(Key('mere:brouillon:valider:${b['id']}')));
    await t.pumpAndSettle();
    await t.tap(find.text('Valider').last);
    await t.pumpAndSettle();
    expect('${m.collection('facturesMere').parId(b['id'])!['numero']}', startsWith('FM-'));
    await t.pump(const Duration(seconds: 15));
  });

  cas('valider donne le numéro ; la facture à la compagnie ne se normalise plus (refus nommé, commande absente), puis le règlement avec retenue d’AIB', (t) async {
    final m = magasin();
    final b = await brouillon(t, m);
    final id = b['id'];
    await toucher(t, find.text('Brouillons').first);
    await t.pumpAndSettle();
    await toucher(t, find.byKey(Key('mere:brouillon:valider:$id')));
    await t.pumpAndSettle();
    await t.tap(find.text('Valider').last);
    await t.pumpAndSettle();
    var f = m.collection('facturesMere').parId(id)!;
    expect(f['etat'], 'transmise');
    expect('${f['numero']}', startsWith('FM-'));
    expect(f['dateEmission'], isNotNull);
    expect(f['statutMecef'], isNull, reason: 'la validation ne normalise pas');
    await t.tap(find.text('Fermer').last);
    await t.pumpAndSettle();

    // La facture à la compagnie ne se normalise plus (Direction, 06/12/2026) : la commande est absente, et le geste lui-même est refusé en le nommant ; rien n'est écrit.
    await toucher(t, find.text('Factures mères émises').first);
    await t.pumpAndSettle();
    expect(find.byKey(Key('mere:normaliser:$id')), findsNothing);
    expect(find.textContaining('Normaliser (MECeF)'), findsNothing);
    final refus = await normaliserFactureCompagnie(m, '$id', role: 'admin', maintenant: aujourdhui, ifu: '3201912345678');
    expect(refus.ecrit, isFalse);
    expect(refus.refus!.code, 'MERE_NON_NORMALISEE');
    f = m.collection('facturesMere').parId(id)!;
    expect(f['statutMecef'], isNull);
    expect(f['numeroMecef'], isNull);

    // Règlement avec retenue d'AIB : la compagnie verse le net, l'AIB est écrite en AIB subi.
    await toucher(t, find.text('Factures mères émises').first);
    await t.pumpAndSettle();
    await toucher(t, find.text('Enregistrer le règlement').first);
    await t.pumpAndSettle();
    await saisir(t, 'montantRegle', '1000');
    await saisir(t, 'reference', 'VIR-AIB');
    await choisir(t, 'aibRetenue', 'La compagnie retient l’AIB');
    await saisir(t, 'aibTaux', '5');
    await toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer'));
    await t.pumpAndSettle();
    f = m.collection('facturesMere').parId(id)!;
    final rgl = (f['reglements'] as List).single as Map;
    expect(rgl['aibRetenu'], 50);
    expect(rgl['netRecu'], 950);
    expect(f['montantRegle'], 1000);
    final ecr = m.collection('ecritures').toutes.where((e) => e['pieceId'] == id).toList();
    expect(ecr.length, 3);
    expect(ecr.fold<num>(0, (a, e) => a + (e['debit'] as num)), ecr.fold<num>(0, (a, e) => a + (e['credit'] as num)));
    // La banque : racine 521 (banques locales 521100, validé par le comptable le 07/12/2026).
    expect(ecr.firstWhere((e) => '${e['compte']}'.startsWith('521'))['debit'], 950);
  });

  cas('archiver un brouillon libère ses factures patients', (t) async {
    final m = magasin();
    final b = await brouillon(t, m);
    expect(find.byKey(const Key('mere:faire-brouillon')), findsNothing, reason: 'le brouillon réserve ses factures');
    await toucher(t, find.text('Brouillons').first);
    await t.pumpAndSettle();
    await toucher(t, find.byKey(Key('mere:brouillon:archiver:${b['id']}')));
    await t.pumpAndSettle();
    expect(m.collection('facturesMere').parId(b['id'])!['statut'], 'archive');
    expect(m.collection('facturesMere').toutes.any((x) => x['id'] == b['id']), isTrue, reason: 'jamais supprimé');
    expect(find.byKey(const Key('mere:faire-brouillon')), findsOneWidget, reason: 'ses factures sont de nouveau libres : on peut refaire un brouillon');
  });
}
