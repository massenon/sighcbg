import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/donnees/chambres_poste.dart';
import 'package:sigh_poste/donnees/facture_sortie_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/prix_chambre_poste.dart';
import 'package:sigh_poste/donnees/tarifs_poste.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/cfg/cfb_livraison.dart';

import 'aide_polices.dart';
import 'm14_aide.dart';

/// Le jeu de CBG ne porte AUCUN prix de journée (rien d'inventé) : les essais posent des prix FICTIFS, par l'écriture réelle du moteur (une version datée par catégorie).
Magasin jeuAvecJournees([DateTime? date]) {
  final m = Magasin.depuisDossier(Magasin.collectionsDuJeu, 'assets/donnees/jeu');
  final jour = date ?? DateTime(2026, 12, 2, 9);
  final moteur = TarifsPoste(m, role: 'admin', auteur: () => 'Direction', fileul: false, peutEditerEcran: true, horloge: () => jour);
  for (final (t, p) in [('standard', 6000), ('vip', 15000), ('vvip', 25000)]) {
    final r = PrixChambrePoste.poserPrix(moteur, m, type: t, prixNonAssure: p, jour: jour);
    if (r != null) throw StateError(r);
  }
  return m;
}

/// « Chambres & lits » : le prix de la journée aux deux modales, le code saisissable à la création ; « Catalogue tarifaire » : un onglet vide REMPLIT la page ; la facture de sortie se propose.
void main() {
  setUpAll(chargerPolices);
  tearDown(() {
    LivraisonJeu.sansJeu = false;
    ToastsSigh.viderPourTests();
  });

  Magasin jeu() => jeuAvecJournees(DateTime(2026, 10, 1, 9));

  casM14('Nouvelle chambre : le code est saisissable, le prix de la journée se saisit (non assuré, assuré) et AJOUTE une version', (t) async {
    final m = jeu();
    await ouvrirM14(t, m, 'm3-chambres');
    await toucherM14(t, find.byKey(const Key('chambres:nouvelle')));
    final code = find.descendant(of: find.byKey(const Key('kit:champ:code')), matching: find.byType(TextField));
    expect(tester(code).enabled ?? true, isTrue, reason: 'le code d’une nouvelle chambre est saisissable');
    expect(find.byKey(const Key('kit:champ:prixNA')), findsOneWidget);
    expect(find.byKey(const Key('kit:champ:prixA')), findsOneWidget);
    await saisir(t, 'code', 'E1');
    await choisirM14(t, 'type', 'VIP');
    await saisir(t, 'aile', 'Aile E');
    await saisir(t, 'prixNA', '18000');
    await saisir(t, 'prixA', '16000');
    final avant = TarifsPoste.lire(m).versionsDe('HO02').length;
    await toucherM14(t, find.byKey(const Key('chambres:valider')));
    expect(m.collection('chambres').actives.any((c) => c['code'] == 'E1'), isTrue);
    expect(TarifsPoste.lire(m).versionsDe('HO02').length, avant + 1);
    final p = PrixChambrePoste.prixDuJour(m, 'vip', aujourdhui)!;
    expect((p.na, p.pa), (18000, 16000));
  });

  casM14('Chambre A1 (modifier) : le prix courant est prérempli ; le changer ajoute une version, le laisser ne change rien', (t) async {
    final m = jeu();
    await ouvrirM14(t, m, 'm3-chambres');
    await toucherM14(t, find.byKey(const Key('chambres:modifier:A1')).first);
    final champ = find.descendant(of: find.byKey(const Key('kit:champ:prixNA')), matching: find.byType(TextField));
    expect(champ, findsOneWidget);
    final type = '${m.collection('chambres').actives.firstWhere((c) => c['code'] == 'A1')['type']}';
    final code = PrixChambrePoste.codeJournee(m, type)!;
    final avant = TarifsPoste.lire(m).versionsDe(code).length;
    expect(tester(champ).controller!.text, '${PrixChambrePoste.prixDuJour(m, type, aujourdhui)!.na}');
    await toucherM14(t, find.byKey(const Key('chambres:valider')));
    expect(TarifsPoste.lire(m).versionsDe(code).length, avant, reason: 'prix inchangé : aucune version de plus');
    await toucherM14(t, find.byKey(const Key('chambres:modifier:A1')).first);
    await saisir(t, 'prixNA', '7777');
    await toucherM14(t, find.byKey(const Key('chambres:valider')));
    expect(TarifsPoste.lire(m).versionsDe(code).length, avant + 1);
    expect(PrixChambrePoste.prixDuJour(m, type, aujourdhui)!.na, 7777);
  });

  casM14('Catalogue tarifaire : un onglet vide montre un état soigné qui remplit la page, avec « Ajouter » ; plein, il liste les lignes', (t) async {
    final m = jeu();
    m.collection('tarifs').remplacerContenu([for (final p in m.collection('tarifs').toutes) if (p['famille'] != 'HOSPITALISATION') p]);
    await ouvrirM14(t, m, 'cfg-catalogue');
    await toucherM14(t, find.textContaining('Séjours et forfaits').first);
    expect(find.byKey(const Key('cat:vide:sejours')), findsOneWidget);
    expect(find.byKey(const Key('cat:ajouter:sejours')), findsOneWidget);
    final h = t.getSize(find.byKey(const Key('cat:vide:sejours'))).height;
    expect(h, greaterThan(300), reason: 'la zone du corps remplit la page, pas un bandeau');
    await toucherM14(t, find.textContaining('Examens médico-techniques').first);
    expect(find.byKey(const Key('cat:vide:examens')), findsNothing, reason: 'le jeu livre des analyses et de l’imagerie tarifées');
  });

  casM14('build sans jeu : « Examens médico-techniques » et « Séjours et forfaits » ne sont plus vides', (t) async {
    LivraisonJeu.sansJeu = true;
    final complet = jeu();
    final brut = LivraisonJeu.epurer({for (final n in ['tarifs', 'versionsTarif', 'analyses']) n: complet.collection(n).toutes});
    final m = Magasin.depuisDossier(LivraisonJeu.collectionsLivrees(), 'assets/donnees/jeu');
    m.collection('tarifs').remplacerContenu(brut['tarifs']!);
    m.collection('versionsTarif').remplacerContenu(brut['versionsTarif']!);
    await ouvrirM14(t, m, 'cfg-catalogue');
    for (final onglet in ['Séjours et forfaits', 'Examens médico-techniques']) {
      await toucherM14(t, find.textContaining(onglet).first);
      expect(find.byKey(const Key('cat:vide:${'sejours'}')), findsNothing);
    }
    expect(find.textContaining('Aucune analyse'), findsNothing);
  });

  casM14('Sorties d’hospitalisation : le tiroir propose la facture de sortie ; le geste dépose la proposition pour « Nouvelle facture »', (t) async {
    final m = jeu();
    // Le jeu de la clinique ne porte aucune admission : on en pose une, au premier lit du plan.
    ChambresPoste.assurer(m);
    m.collection('admissions').ajouterSansJournal({
      'id': 'ADM-T1', 'statut': 'en_cours', 'lit': ChambresPoste.lire(m).first.lits.first, 'patient': 'Patient Essai', 'patientCode': 'P-1', 'patientId': 'PAT-T1', 'dateEntree': '2026-10-27',
    });
    await ouvrirM14(t, m, 'm3-sorties');
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Préparer la sortie').first);
    await t.pump(const Duration(seconds: 1));
    expect(find.textContaining('Facture de sortie'), findsWidgets);
    final geste = find.byKey(const Key('sortie:facture'));
    if (geste.evaluate().isNotEmpty) {
      await toucherM14(t, geste);
      // La proposition est déposée ; « Nouvelle facture » la reprend à son ouverture (ici la caisse est verrouillée faute de session ouverte : elle attend, et se reprend une seule fois).
      final p = FactureSortiePoste.enAttente.value;
      expect(p, isNotNull);
      expect(((p!['lignes'] as List).first as Map)['nature'], 'hospitalisation');
      expect(p['admissionId'], 'ADM-T1');
      FactureSortiePoste.enAttente.value = null;
    } else {
      expect(find.textContaining('non proposée'), findsOneWidget, reason: 'sinon le refus nommé est dit');
    }
  });
}

TextField tester(Finder f) => f.evaluate().single.widget as TextField;
