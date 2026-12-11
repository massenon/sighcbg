import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/facture_compagnie_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';
import 'm9_aide.dart';

/// Le recouvrement des créances d'assurance (Direction, 06/12/2026) : facture à la compagnie → dépôt → règlement partiel (avec son mode) → lettrage ligne par ligne → les trois issues d'un rejet
/// (recours, report sur le patient, perte sur créance), puis l'écran « Créances assureurs » (encours, taux de rejet, file à re-soumettre) et l'alerte « Débiteur » de la fiche du patient.
void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  /// Une facture à la compagnie VALIDÉE, faite par l'écran (brouillon, puis validation).
  Future<Object?> valider(WidgetTester t, Magasin m) async {
    await ouvrir(t, m, 'm9-facture-mere');
    await toucher(t, find.byKey(const Key('mere:faire-brouillon')));
    await t.pumpAndSettle();
    final b = m.collection('facturesMere').actives.where((x) => x['etat'] == 'brouillon').single;
    await toucher(t, find.text('Brouillons').first);
    await t.pumpAndSettle();
    await toucher(t, find.byKey(Key('mere:brouillon:valider:${b['id']}')));
    await t.pumpAndSettle();
    await t.tap(find.text('Valider').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Fermer').last);
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 15));
    return b['id'];
  }

  double debit(Iterable<Map<String, Object?>> l) => l.fold(0.0, (a, e) => a + (e['debit'] as num));
  double credit(Iterable<Map<String, Object?>> l) => l.fold(0.0, (a, e) => a + (e['credit'] as num));

  /// Quatre passages de plus pour la première compagnie du jeu (celle que l'écran propose), sur quatre patients du jeu : le parcours a besoin de plusieurs lignes à contester.
  void ajouterPassages(Magasin m) {
    final compagnie = m.collection('assureurs').actives.first;
    final patients = m.collection('patients').actives.take(4).toList();
    final nets = [20000, 15000, 12000, 9000];
    for (var i = 0; i < patients.length; i++) {
      final p = patients[i];
      final net = nets[i], total = net + 5000;
      m.collection('factures').ajouterSansJournal({
        'id': 'FACR$i',
        'statut': 'actif',
        'numero': 'FN-2026-9000$i',
        'patientId': p['id'],
        'patient': '${p['nom']} ${p['prenom']}',
        'patientCode': p['code'],
        'date': '2026-08-1$i',
        'type': 'Consultation',
        'assureur': compagnie['code'],
        'souscripteur': 'Souscripteur d’essai',
        'numeroPolice': 'POL-ESSAI-$i',
        if (i == 0) 'bonPriseEnCharge': 'BON-ESSAI-0',
        'lignes': [
          {'id': 'L001', 'nature': 'acte', 'categorie': 'consultation', 'designation': 'Consultation d’essai', 'quantite': 1, 'montant': total, 'partAssureur': net, 'partPatient': 5000, 'taux': 80, 'payePar': 'Agent d’essai'}
        ],
        'montantHT': total,
        'montantTTC': total,
        'partAssurance': net,
        'partPatient': 5000,
        'montantPaye': 5000,
        'reliquat': 0,
        'statutPaiement': 'soldee',
      });
    }
  }

  cas('le parcours : facture à la compagnie → dépôt → règlement partiel → lettrage → issues, par l’écran puis par les gestes', (t) async {
    final m = magasin();
    ajouterPassages(m);
    final id = await valider(t, m);
    final col = m.collection('facturesMere');
    var f = col.parId(id)!;
    // Le bordereau porte le détail par patient et par passage, figé à la validation.
    final lignes = assLignesBordereau(f, m.collection('factures').toutes);
    expect(lignes.length, greaterThanOrEqualTo(3), reason: 'le jeu doit porter au moins trois passages pour ce parcours');
    expect(lignes.fold<double>(0, (a, l) => a + (l['net'] as num)), f['montantReclame']);
    expect(lignes.firstWhere((l) => l['factureNumero'] == 'FN-2026-90000')['bonPriseEnCharge'], 'BON-ESSAI-0', reason: 'le bon figure sur la ligne quand la pièce le porte');
    expect(lignes.firstWhere((l) => l['factureNumero'] == 'FN-2026-90001').containsKey('bonPriseEnCharge'), isFalse);
    expect(lignes.every((l) => l['date'] != null && l['patientNom'] != null && l.containsKey('numeroPolice') && l.containsKey('montantTotal') && l.containsKey('partPatient')), isTrue);
    expect(assStatutRecouvrement(f), 'generee');
    final origine = jsonEncode([for (final x in m.collection('factures').toutes) if (lignes.any((l) => l['factureNumero'] == x['numero'])) x]);

    // 1. Le dépôt.
    await toucher(t, find.text('Factures mères émises').first);
    await t.pumpAndSettle();
    await toucher(t, find.byKey(Key('mere:deposer:$id')));
    await t.pumpAndSettle();
    await toucher(t, find.byKey(const Key('recouvrement:depot-enregistrer')));
    await t.pumpAndSettle();
    f = col.parId(id)!;
    expect(f['deposeeLe'], '2026-08-16');
    expect(assStatutRecouvrement(f), 'deposee');
    expect(find.byKey(Key('mere:deposer:$id')), findsNothing, reason: 'le dépôt ne se saisit qu’une fois : la commande est absente');
    await t.pump(const Duration(seconds: 15));

    // 2. Le règlement partiel, avec son mode (le premier de la liste : virement).
    await toucher(t, find.text('Enregistrer le règlement').first);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('kit:champ:modeReglement')), findsOneWidget);
    await saisir(t, 'montantRegle', '1000');
    await saisir(t, 'reference', 'VIR-1');
    await toucher(t, find.widgetWithText(BoutonSigh, 'Enregistrer'));
    await t.pumpAndSettle();
    f = col.parId(id)!;
    expect((f['reglements'] as List).single['mode'], 'virement');
    expect((f['reglements'] as List).single['modeLibelle'], 'Virement bancaire');
    expect(f['montantRegle'], 1000);
    expect(assStatutRecouvrement(f), 'partielle');
    await t.pump(const Duration(seconds: 15));

    // 3. Le lettrage par l'écran : la première ligne est rejetée en entier, avec son motif pris dans la liste normalisée.
    await toucher(t, find.byKey(Key('mere:lettrer:$id')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('lettrage:totaux')), findsOneWidget);
    await saisir(t, 'montantAccorde', '0');
    // Sans motif, le lettrage est refusé en le nommant : rien n'est écrit.
    await toucher(t, find.byKey(const Key('lettrage:contester')));
    await t.pumpAndSettle();
    await toucher(t, find.byKey(const Key('lettrage:enregistrer')));
    await t.pumpAndSettle();
    expect(find.textContaining('LETTRAGE_MOTIF_OBLIGATOIRE'), findsWidgets);
    expect(assEstLettree(col.parId(id)!), isFalse);
    await t.pump(const Duration(seconds: 15));
    await choisir(t, 'motifRejet', 'Plafond annuel atteint');
    await toucher(t, find.byKey(const Key('lettrage:contester')));
    await t.pumpAndSettle();
    await toucher(t, find.byKey(const Key('lettrage:enregistrer')));
    await t.pumpAndSettle();
    f = col.parId(id)!;
    final l1 = lignes.first;
    expect(assRejetsDe(f).single['cle'], l1['cle']);
    expect(assRejetsDe(f).single['rejete'], l1['net']);
    expect(assRejetsDe(f).single['motifCode'], 'plafond_annuel');
    expect(assTotalAccorde(f) + assTotalRejete(f), f['montantReclame'], reason: 'accordé + rejeté = bordereau');
    expect(assStatutRecouvrement(f), 'litige');
    await t.pump(const Duration(seconds: 15));

    // 4. Les issues par l'écran : un recours sans pièce est refusé en le nommant ; le report sur le patient crée la facture complémentaire.
    await toucher(t, find.byKey(Key('mere:issues:$id')));
    await t.pumpAndSettle();
    await choisir(t, 'issueRejet', 'A — Recours : re-soumettre à la compagnie dans le prochain bordereau');
    await toucher(t, find.byKey(const Key('issue:appliquer')));
    await t.pumpAndSettle();
    await t.tap(find.text('Confirmer').last);
    await t.pumpAndSettle();
    expect(find.textContaining('RECOURS_SANS_PIECE'), findsWidgets);
    expect(assRejetsDe(col.parId(id)!).single['issue'], isNull, reason: 'un refus n’écrit rien');
    await t.pump(const Duration(seconds: 15));
    await choisir(t, 'issueRejet', 'B — Report sur le patient : facture complémentaire de régularisation à son nom');
    await toucher(t, find.byKey(const Key('issue:appliquer')));
    await t.pumpAndSettle();
    await t.tap(find.text('Confirmer').last);
    await t.pumpAndSettle();
    f = col.parId(id)!;
    expect(assRejetsDe(f).single['issue'], 'patient');
    final complement = m.collection('factures').actives.where((x) => x['regularisationAssurance'] is Map).single;
    expect(complement['montantTTC'], l1['net']);
    expect(complement['reliquat'], l1['net']);
    expect(complement['partAssurance'], 0);
    expect(complement['patientId'], l1['patientId']);
    expect(complement['numero'], assRejetsDe(f).single['factureRegularisation']);
    expect(assAlerteDebiteur(l1['patientId'], m.collection('factures').actives), contains('DÉBITEUR'));
    final ecrReport = m.collection('ecritures').toutes.where((e) => e['pieceId'] == id && e['journal'] == 'OD').toList();
    expect(ecrReport.length, 2);
    expect(debit(ecrReport), credit(ecrReport), reason: 'RG-10');
    expect(debit(ecrReport), l1['net']);
    expect(find.byKey(Key('mere:issues:$id')), findsNothing, reason: 'plus aucun rejet sans issue : la commande est absente');
    await t.pump(const Duration(seconds: 15));

    // 5. Les deux autres issues, par les gestes du poste : un recours (avec sa pièce) et une perte sur créance.
    final l2 = lignes[1], l3 = lignes[2];
    final refuse = lettrerFactureCompagnie(m, '$id', role: 'responsable_assurance', maintenant: aujourdhui, contestations: const []);
    expect(refuse.refus!.code, 'LETTRAGE_RESERVE');
    final let = lettrerFactureCompagnie(m, '$id', role: 'comptable', maintenant: aujourdhui, contestations: [
      {'cle': l2['cle'], 'accorde': 0, 'motifCode': 'bon_absent'},
      {'cle': l3['cle'], 'accorde': 0, 'motifCode': 'acte_non_couvert'},
    ]);
    // Le règlement de 1 000 F est déjà encaissé : si l'accordé restant ne le couvre pas, le lettrage est refusé en le nommant.
    final resteAccorde = (f['montantReclame'] as num) - (l1['net'] as num) - (l2['net'] as num) - (l3['net'] as num);
    if (resteAccorde < 1000) {
      expect(let.refus!.code, 'LETTRAGE_SOUS_LE_REGLE');
      return;
    }
    expect(let.refus?.code, isNull);
    expect(assRejetDe(let.fiche!, l1['cle'])!['issue'], 'patient', reason: 'la ligne dont l’issue est prise reste telle quelle');
    final sansPiece = prendreIssueRejet(m, '$id', l2['cle'], assIssueRecours, role: 'comptable', maintenant: aujourdhui);
    expect(sansPiece.refus!.code, 'RECOURS_SANS_PIECE');
    final recours = prendreIssueRejet(m, '$id', l2['cle'], assIssueRecours, role: 'comptable', maintenant: aujourdhui, pieceJointe: 'Bon de prise en charge retrouvé');
    expect(recours.ok, isTrue);
    // ADAPTÉ (décision de la Direction du 09/12/2026, VD-10 : seuil de perte sur créance 50 000 FCFA semé ; en dessous, le COMPTABLE décide, au-delà la Direction).
    // Avant (07/12/2026, seuil non réglé) : le comptable seul était refusé (`PERTE_SEUIL_NON_REGLE`).
    final perte = prendreIssueRejet(m, '$id', l3['cle'], assIssuePerte, role: 'comptable', maintenant: aujourdhui);
    expect(perte.ok, isTrue, reason: 'VD-10 : sous le seuil, le comptable décide la perte (${perte.refus?.code})');
    expect(prendreIssueRejet(m, '$id', l3['cle'], assIssuePatient, role: 'comptable', maintenant: aujourdhui).refus!.code, 'ISSUE_DEJA_PRISE');
    f = col.parId(id)!;
    final ecrPerte = m.collection('ecritures').toutes.where((e) => e['pieceId'] == id && '${e['libelle']}'.startsWith('Perte sur créance')).toList();
    expect(ecrPerte.length, 2);
    expect(debit(ecrPerte), credit(ecrPerte));
    expect(ecrPerte.firstWhere((e) => (e['debit'] as num) > 0)['compte'], comptePerteSurCreance);
    final file = assCreancesAResoumettre(col.actives);
    expect(file.single['montant'], l2['net']);
    expect(file.single['pieceJointe'], 'Bon de prise en charge retrouvé');
    expect(assRejetsParIssue(f, ''), 0);
    // Aucune facture patient d'origine n'a été modifiée : le lettrage vit à part.
    expect(jsonEncode([for (final x in m.collection('factures').toutes) if (lignes.any((l) => l['factureNumero'] == x['numero'])) x]), origine);
    // La compagnie ne verse jamais plus que l'accordé.
    final trop = reglerFactureCompagnie(m, '$id', maintenant: aujourdhui, date: '2026-08-16', montant: resteAccorde, mode: 'cheque', reference: 'CHQ');
    expect(trop.refus!.code, 'REGLEMENT_DEPASSE_ACCORDE');
    // Toutes les écritures du parcours s'équilibrent (RG-10).
    final toutes = m.collection('ecritures').toutes.where((e) => e['pieceId'] == id);
    expect(debit(toutes), credit(toutes));

    // 6. La créance en recours entre dans le prochain brouillon de la compagnie.
    final reprises = assReprisesPour('${f['compagnieCode']}', col.actives);
    expect(reprises.single['net'], l2['net']);

    // 7. L'écran « Créances assureurs » : la section du recouvrement, l'encours et la file à re-soumettre.
    await ouvrir(t, m, 'm9-creances');
    await t.pumpAndSettle();
    expect(find.byKey(const Key('recouvrement:section')), findsOneWidget);
    expect(find.text('En attente de paiement'), findsOneWidget);
    expect(find.text('En litige / recours'), findsOneWidget);
    expect(find.text('Irrécouvrable'), findsOneWidget);
    expect(find.text('Taux de rejet par compagnie'), findsOneWidget);
    expect(find.text('Taux de rejet par caissier'), findsOneWidget);
    expect(find.text('Taux de rejet par service'), findsOneWidget);
    expect(find.text('Délai moyen de paiement par compagnie'), findsOneWidget);
    expect(find.text('Créances à re-soumettre'), findsOneWidget);
    expect(find.text('Bon de prise en charge retrouvé'), findsWidgets);
    expect(find.byKey(const Key('kit:champ:statutRecouvrement')), findsOneWidget);
    expect(find.byKey(const Key('kit:champ:motifRejet')), findsOneWidget);
    final rec = assRecouvrement(meres: col.actives, factures: m.collection('factures').actives);
    final ligne = rec.bordereaux.firstWhere((b) => b['id'] == id);
    expect(ligne['statutRecouvrement'], 'litige');
    expect(rec.encours.irrecouvrable, greaterThanOrEqualTo((l3['net'] as num).toDouble()));
    expect(rec.encours.reportePatients, greaterThanOrEqualTo((l1['net'] as num).toDouble()));
  });

  cas('sans le geste du lettrage, les commandes « Lettrer » et « Traiter les rejets » sont absentes', (t) async {
    final m = magasin();
    final id = await valider(t, m);
    await ouvrir(t, m, 'm9-facture-mere', role: 'responsable_assurance');
    await toucher(t, find.text('Factures mères émises').first);
    await t.pumpAndSettle();
    expect(find.text('Enregistrer le règlement'), findsWidgets);
    expect(find.byKey(Key('mere:lettrer:$id')), findsNothing);
    expect(find.byKey(Key('mere:issues:$id')), findsNothing);
    await ouvrir(t, m, 'm9-facture-mere', role: 'comptable');
    await toucher(t, find.text('Factures mères émises').first);
    await t.pumpAndSettle();
    expect(find.byKey(Key('mere:lettrer:$id')), findsOneWidget);
  });

  cas('la fiche du patient débiteur le dit : pastille « Débiteur » et alerte, jusqu’au règlement de la facture complémentaire', (t) async {
    final ref = (jsonDecode(File('test/fixtures/jeu_reference/referentiels.json').readAsStringSync()) as Map).cast<String, Object?>();
    Magasin avec(num reliquat) => Magasin({
          'patients': [
            {'id': 'P1', 'statut': 'actif', 'code': 'X/1/26', 'nom': 'DEBITEUR', 'prenom': 'Essai', 'sexe': 'F', 'dateNaissance': '1990-01-01', 'dateCreation': '2026-08-01'}
          ],
          'factures': [
            {
              'id': 'F9',
              'statut': 'actif',
              'patientId': 'P1',
              'numero': 'FN-2026-00900',
              'date': '2026-08-10',
              'type': 'Régularisation assurance',
              'montantTTC': 15000,
              'reliquat': reliquat,
              'statutPaiement': reliquat > 0 ? 'impayee' : 'soldee',
              'regularisationAssurance': {'mereNumero': 'FM-2026-0007', 'motifLibelle': 'Plafond annuel atteint'}
            }
          ],
          'audit': <Map<String, Object?>>[],
        }, 'POSTE', ref);
    await ouvrir(t, avec(15000), 'm1-patient-profil');
    await t.pumpAndSettle();
    expect(find.byKey(const Key('patient:debiteur')), findsOneWidget);
    expect(find.byKey(const Key('patient:alerte-debiteur')), findsOneWidget);
    expect(find.textContaining('PATIENT DÉBITEUR'), findsOneWidget);
    expect(find.textContaining('FN-2026-00900'), findsWidgets);
    await ouvrir(t, avec(0), 'm1-patient-profil');
    await t.pumpAndSettle();
    expect(find.byKey(const Key('patient:debiteur')), findsNothing);
    expect(find.byKey(const Key('patient:alerte-debiteur')), findsNothing);
  });
}
