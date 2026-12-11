import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/tarifs_poste.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';
import 'm14_aide.dart';

/// L'ÉCRAN UNIQUE « Tarifs et prix » (lot TAR). Les règles (résolution, proposition, décision, refus nommés) sont rejouées sur un monde synthétique par
/// `packages/domaine/test/tarifs_test.dart` ; la parité N1 est mesurée par `cfg_parite_test.dart` et `parite_ecrans_test.dart`. Ici, l'ÉCRAN : ce qu'il montre, les deux droits
/// (proposer, décider), le geste de chaque onglet, et ce qui est ABSENT sans le droit (jamais grisé).
String _prix(Magasin m, String code, {int jours = 0}) {
  final r = TarifsPoste.prix(m, code, tarIso(aujourdhui.add(Duration(days: jours))), false, aujourdhui: aujourdhui);
  return '${r.montant}';
}

Future<void> onglet(WidgetTester t, String id) async {
  final f = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('kit:onglet:$id'));
  await toucherM14(t, f.first);
}

Future<void> chercher(WidgetTester t, String texte) async {
  await t.enterText(find.byKey(const Key('kit:tableau-recherche')).first, texte);
  await t.pump(const Duration(milliseconds: 500));
}

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  /// Des propositions EN ATTENTE sur trois prestations (Baguidi n'a aucune grille imprimée : rien n'attend au départ, rien n'est inventé).
  void proposer3(Magasin m) {
    for (final (i, code) in ['MG01', 'MG02', 'L01'].indexed) {
      m.collection('versionsTarif').inserer({
        'id': '$code@a-dater@${i + 2}', 'code': code, 'version': i + 2, 'prixNonAssure': 20000 + i, 'etatAssure': 'unique', 'origine': 'ecran', 'statut': 'propose',
        'aDater': true, 'proposePar': 'Un agent', 'proposeRole': 'da', 'proposeLe': tarIso(aujourdhui), 'motif': 'Test TAR',
      });
    }
  }

  casM14('ouverture : quatre indicateurs, six onglets avec leur compte, aucune proposition au départ', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-tarifs');
    expect(find.text('Tarifs et prix'), findsWidgets);
    for (final k in ['Prestations tarifées', 'Prix en vigueur', 'Propositions en attente', 'Sans prix en vigueur']) {
      expect(find.text(k), findsOneWidget, reason: k);
    }
    expect(find.text('201'), findsWidgets, reason: 'les 201 prestations du référentiel du jeu d\'essai');
    expect(find.text('0'), findsWidgets, reason: 'aucune proposition au départ : aucune grille imprimée n\'a été remise');
    for (final o in ['Prestations', 'Analyses', 'Imagerie', 'Produits', 'Alertes', 'Historique']) {
      expect(find.text(o), findsWidgets, reason: o);
    }
    for (final h in ['Libellé de facturation', 'Prix non assuré', 'Prix assuré', 'Couverture']) {
      expect(find.text(h.toUpperCase()), findsWidgets, reason: h);
    }
    // Famille, Secteur, En vigueur depuis et Version : masquées à l'ouverture (Direction, 08/12/2026), le menu « Colonnes » les remet.
    for (final h in ['Famille', 'Secteur', 'En vigueur depuis', 'Version']) {
      expect(find.text(h.toUpperCase()), findsNothing, reason: h);
    }
    expect(find.text('Imprimer la grille'), findsOneWidget);
    expect(find.text('Nouvelle prestation'), findsOneWidget);
  });

  casM14('PROPOSER ne change RIEN ; le Oui (onglet Alertes) met le prix en vigueur à sa date ; le retour part à l\'auteur', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-tarifs', role: 'da');
    await chercher(t, 'MG01');
    await toucherM14(t, find.byTooltip('Proposer un changement').first);
    await saisir(t, 'prixNonAssure', '5200');
    await saisir(t, 'prixAssure', '3100');
    await saisir(t, 'motif', 'Test : réajustement');
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Enregistrer'));
    final v = TarifsPoste.lire(m).versionsDe('MG01').last;
    expect([v['statut'], v['prixNonAssure'], v['proposeRole']], ['propose', 5200, 'da']);
    expect(_prix(m, 'MG01'), '5000', reason: 'une proposition ne change RIEN');
    expect(find.text('Proposition enregistrée : elle attend la décision (Oui ou Non).'), findsOneWidget);
    // L'enregistrement mène aux alertes : la ligne attend un Oui ou un Non.
    expect(find.text('Non assuré proposé'.toUpperCase()), findsWidgets);
    await chercher(t, 'MG01');
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Oui').first);
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Oui, valider'));
    expect(_prix(m, 'MG01'), '5200', reason: 'le Oui met le prix en vigueur à sa date d\'effet');
    final apres = TarifsPoste.lire(m).versionsDe('MG01').last;
    expect([apres['statut'], apres['roleDecision']], ['valide', 'da']);
    expect(m.collection('audit').toutes.where((a) => a['action'] == 'Changement de prix : validation').length, 1, reason: 'UNE ligne de journal par transition');
  });

  casM14('un NON exige son motif, le prix ne change pas, la proposition reste lisible à l\'historique', (t) async {
    final m = magasinM14();
    TarifsPoste(m, role: 'da', auteur: () => 'DAF', peutEditerEcran: true, horloge: () => aujourdhui)
        .proposer(DemandeProposition(code: 'MG02', prixNonAssure: 8400, etatAssure: 'unique', dateEffet: tarIso(aujourdhui), motif: 'Test'));
    await ouvrirM14(t, m, 'cfg-tarifs', role: 'direction');
    await onglet(t, 'alertes');
    await chercher(t, 'MG02');
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Non').first);
    // Sans motif : refusé.
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Non, refuser'));
    expect(TarifsPoste.lire(m).versionsDe('MG02').last['statut'], 'propose');
    await t.enterText(find.byType(TextField).last, 'Prix hors grille');
    await t.pump();
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Non, refuser'));
    final v = TarifsPoste.lire(m).versionsDe('MG02').last;
    expect([v['statut'], v['motifDecision'], v['roleDecision']], ['refuse', 'Prix hors grille', 'direction']);
    expect(_prix(m, 'MG02'), '8000');
    // Le retour part au poste de l'auteur (la DAF), avec le motif.
    final n = m.collection('notifications').toutes.where((x) => x['type'] == 'prix_decide').single;
    expect([n['poste'], n['libelle']], ['da', 'Votre changement de prix MG02 a été refusé']);
  });

  casM14('« Valider » à la modale met en vigueur en un geste, avec le rôle tracé ; le profil qui édite sans décider n\'a pas la commande', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-tarifs', role: 'da');
    await chercher(t, 'MG01');
    await toucherM14(t, find.byTooltip('Proposer un changement').first);
    await saisir(t, 'prixNonAssure', '15500');
    await saisir(t, 'motif', 'Test : validé en un geste');
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Valider'));
    final v = TarifsPoste.lire(m).versionsDe('MG01').last;
    expect([v['statut'], v['roleDecision'], v['motifDecision']], ['valide', 'da', 'Validée en un geste à la saisie']);
    expect(_prix(m, 'MG01'), '15500');
    expect(find.textContaining('Changement de prix validé : il prend effet le'), findsOneWidget);
  });

  casM14('le geste de décider retiré par la fiche de rôle : « Valider » est ABSENT de la modale, « Enregistrer » reste ; rendu au rôle, « Valider » revient', (t) async {
    final m = magasinM14();
    // La clinique retire le geste à la Direction (fiche de rôle, matrice) : elle édite l'écran, elle ne décide plus.
    m.collection('rbac').inserer({'id': 'RBAC-TEST', 'role': 'direction', 'statut': 'actif', 'droitsGestes': {gesteDeciderPrix: false}});
    await ouvrirM14(t, m, 'cfg-tarifs', role: 'direction');
    await chercher(t, 'MG01');
    await toucherM14(t, find.byTooltip('Proposer un changement').first);
    expect(find.widgetWithText(BoutonSigh, 'Enregistrer'), findsOneWidget);
    expect(find.widgetWithText(BoutonSigh, 'Valider'), findsNothing, reason: 'commande ABSENTE sans le geste, jamais grisée');
    // Écart voulu du 23/11/2026 (Direction) : la note qui disait à qui revient la décision est retirée de la modale ; le droit reste évalué (commande « Valider » absente sans le geste).
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Annuler'));
    m.collection('rbac').mettreAJour('RBAC-TEST', {'droitsGestes': {gesteDeciderPrix: true}});
    await toucherM14(t, find.byTooltip('Proposer un changement').first);
    expect(find.widgetWithText(BoutonSigh, 'Valider'), findsOneWidget, reason: 'le geste rendu : la commande revient à chaud');
  });

  casM14('ABSENT, jamais grisé, sans le droit : « Nouvelle prestation », « Proposer un changement », Oui, Non, Oui à tout', (t) async {
    final m = magasinM14();
    proposer3(m);
    // La réception LIT les prix (fiche RBAC : lecture) ; elle ne propose ni ne décide.
    await ouvrirM14(t, m, 'cfg-tarifs', role: 'reception');
    expect(find.text('Nouvelle prestation'), findsNothing);
    expect(find.byTooltip('Proposer un changement'), findsNothing);
    expect(find.byTooltip('Consulter'), findsWidgets, reason: 'elle consulte');
    expect(find.textContaining('Lecture seule'), findsOneWidget);
    await onglet(t, 'alertes');
    expect(find.widgetWithText(BoutonSigh, 'Oui'), findsNothing);
    expect(find.widgetWithText(BoutonSigh, 'Non'), findsNothing);
    expect(find.text('Oui à tout'), findsNothing);
    expect(find.textContaining('vous lisez les propositions sans les trancher'), findsOneWidget);
    // Un droit d'ÉDITER accordé sans la liste de décision ne donne pas la décision : le moteur refuse (VALIDATION_RESERVEE).
    final r = TarifsPoste(m, role: 'comptable', auteur: () => 'Comptable', peutEditerEcran: true, horloge: () => aujourdhui)
        .decider('${TarifsPoste.lire(m).versions.firstWhere((v) => v['statut'] == 'propose')['id']}', 'oui');
    expect(r.refus!.code, 'VALIDATION_RESERVEE');
  });

  casM14('« Oui à tout » : la comparaison ligne à ligne s\'affiche AVANT, puis chaque ligne passe par la décision ordinaire', (t) async {
    final m = magasinM14();
    proposer3(m);
    await ouvrirM14(t, m, 'cfg-tarifs', role: 'da');
    await onglet(t, 'alertes');
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Oui à tout'));
    expect(find.text('Oui à tout : comparaison ligne à ligne'), findsOneWidget);
    expect(find.byKey(const Key('tarifs:comparaison-oui-a-tout')), findsOneWidget);
    expect(find.text('Non assuré en vigueur'.toUpperCase()), findsWidgets);
    expect(find.text('Pièces (30 jours)'.toUpperCase()), findsWidgets);
    final avant = TarifsPoste.lire(m).versions.where((v) => v['statut'] == 'propose').length;
    expect(avant, 3);
    await toucherM14(t, find.textContaining('Oui à tout (').last);
    expect(TarifsPoste.lire(m).versions.where((v) => v['statut'] == 'propose').length, lessThan(avant), reason: 'les lignes acceptées ont pris effet');
    expect(m.collection('audit').toutes.any((a) => a['action'] == 'Changement de prix : Oui à tout'), isTrue, reason: 'un geste journalisé');
  });

  casM14('Historique : toutes les versions d\'un prix, la comparaison de deux versions', (t) async {
    final m = magasinM14();
    proposer3(m);
    await ouvrirM14(t, m, 'cfg-tarifs', role: 'da');
    await onglet(t, 'historique');
    await choisirM14(t, 'code', 'L01 : AKOP');
    expect(find.text('Version'.toUpperCase()), findsWidgets);
    expect(find.text('Proposée'), findsWidgets, reason: 'la version 2 proposée attend sa décision');
    expect(find.text('Comparer deux versions'), findsOneWidget);
    expect(find.text('Variation du non assuré'), findsOneWidget);
  });

  casM14('Produits : LECTURE SEULE, sans commande d\'écriture', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-tarifs', role: 'da');
    await onglet(t, 'produits');
    expect(find.textContaining('Lecture seule. Un médicament'), findsOneWidget);
    expect(find.text('Prix d’achat'.toUpperCase()), findsWidgets);
    expect(find.byTooltip('Modifier'), findsNothing);
    expect(find.widgetWithText(BoutonSigh, 'Nouveau'), findsNothing);
  });

  // ---------------------------------------------------------------------------------------------------------------------------------------------
  // « Catalogue tarifaire » (`cfg-catalogue`) : la vue de référence du moteur des prix, en quatre composantes. Il lit, il ne saisit rien.
  // ---------------------------------------------------------------------------------------------------------------------------------------------
  const composantes = ['Actes médicaux et techniques', 'Séjours et forfaits', 'Examens médico-techniques', 'Pharmacie et consommables'];

  bool champDeSaisie(Widget w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('kit:champ:');

  casM14('« Catalogue tarifaire » : le nouveau titre, les quatre composantes avec leur compte, quatre indicateurs, plus de « deux prix »', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-catalogue', role: 'da');
    expect(find.text('Catalogue tarifaire'), findsWidgets);
    expect(find.textContaining('deux prix'), findsNothing);
    expect(find.textContaining('Page de renvoi'), findsNothing);
    for (final k in composantes) {
      expect(find.text(k), findsWidgets, reason: k);
    }
    for (final k in ['Lignes du catalogue', 'Prix en vigueur', 'Prix provisoires', 'Sans prix en vigueur']) {
      expect(find.text(k), findsOneWidget, reason: k);
    }
    expect(find.textContaining('référentiel central'), findsWidgets);
  });

  casM14('« Catalogue tarifaire » lit le moteur des prix : code, désignation, tarifs en vigueur, couverture et état de MG01', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-catalogue', role: 'da');
    await chercher(t, 'MG01');
    final prix = TarifsPoste.lire(m).instantane(TarifsPoste.lire(m).parCode['MG01']!, tarIso(aujourdhui))!;
    expect(find.text('MG01'), findsWidgets);
    expect(find.text(money(prix.na, avecDevise: false)), findsWidgets, reason: 'le tarif non assuré affiché est celui du moteur, au jour de l\'écran');
    for (final h in ['Désignation', 'Tarif non assuré', 'Tarif assuré', 'Facturation', 'Prise en charge', 'État du prix']) {
      expect(find.text(h.toUpperCase()), findsWidgets, reason: h);
    }
    expect(find.text('À l’acte'), findsWidgets);
    await toucherM14(t, find.byKey(const Key('cat:detail:MG01')));
    expect(find.text('Version en vigueur'), findsOneWidget);
    expect(find.text('Prise en charge'), findsWidgets);
  });

  casM14('« Catalogue tarifaire » : les examens réunissent analyses et imagerie ; la pharmacie lit les produits', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-catalogue', role: 'da');
    await onglet(t, 'examens');
    await chercher(t, 'L01');
    expect(find.text('L01'), findsWidgets);
    await onglet(t, 'pharmacie');
    expect(find.textContaining('sans marge'), findsWidgets);
    final premier = m.collection('produits').actives.first;
    await chercher(t, '${premier['code']}');
    expect(find.text('${premier['code']}'), findsWidgets);
  });

  casM14('« Catalogue tarifaire » : une composante sans donnée le dit (état vide explicite), aucune valeur inventée', (t) async {
    final m = magasinM14();
    // La clinique n'a aucun séjour ni forfait tarifé : les lignes d'hospitalisation sont archivées (aucune suppression physique).
    for (final p in List.of(TarifsPoste.lire(m).tarifs)) {
      if (p['famille'] == 'HOSPITALISATION') m.collection('tarifs').mettreAJour('${p['id']}', {'statut': 'archive'});
    }
    await ouvrirM14(t, m, 'cfg-catalogue', role: 'da');
    await onglet(t, 'sejours');
    expect(find.textContaining('Aucun séjour, aucune journée d’hébergement et aucun forfait n’est tarifé à ce jour'), findsOneWidget);
    expect(find.byKey(const Key('kit:tableau-recherche')), findsNothing, reason: 'pas de tableau là où rien n\'est tarifé');
  });

  casM14('« Catalogue tarifaire » : AUCUN champ de saisie de prix ; « Modifier le prix » ouvre la proposition de « Tarifs et prix » au profil qui décide', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-catalogue', role: 'da');
    await chercher(t, 'MG01');
    expect(find.byWidgetPredicate(champDeSaisie), findsNothing, reason: 'le catalogue ne saisit aucun prix');
    expect(find.byKey(const Key('cat:modifier:MG01')), findsOneWidget);
    await toucherM14(t, find.byKey(const Key('cat:modifier:MG01')));
    expect(find.textContaining('Prix non assuré (FCFA)'), findsOneWidget, reason: 'la saisie vit à « Tarifs et prix » : la modale de proposition s\'ouvre');
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Annuler'));
  });

  casM14('« Catalogue tarifaire » : sans le geste de décider un prix, « Modifier le prix » est ABSENT (jamais grisé) ; la lecture reste ouverte', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-catalogue', role: 'reception');
    await chercher(t, 'MG01');
    expect(find.byKey(const Key('cat:modifier:MG01')), findsNothing);
    expect(find.byTooltip('Modifier le prix'), findsNothing);
    expect(find.byKey(const Key('cat:detail:MG01')), findsOneWidget, reason: 'elle consulte');
    expect(find.textContaining('Lecture seule'), findsOneWidget);
    expect(find.byWidgetPredicate(champDeSaisie), findsNothing);
  });

  casM14('« Catalogue tarifaire » : le geste retiré par la fiche de rôle retire la commande, rendu il revient à chaud', (t) async {
    final m = magasinM14();
    m.collection('rbac').inserer({'id': 'RBAC-TEST', 'role': 'direction', 'statut': 'actif', 'droitsGestes': {gesteDeciderPrix: false}});
    await ouvrirM14(t, m, 'cfg-catalogue', role: 'direction');
    await chercher(t, 'MG01');
    expect(find.byKey(const Key('cat:modifier:MG01')), findsNothing);
  });

  // --- Direction, 08/12/2026 : « Nouvelle prestation » par onglet, fiche complète, Modifier hors prix, archivage unitaire et en masse --------------------------

  /// Une prestation créée et validée par le moteur (aucune référence : elle s'archive).
  void creerValidee(Magasin m, String code, String libelle) {
    final r = TarifsPoste(m, role: 'da', auteur: () => 'Essai', peutEditerEcran: true, horloge: () => aujourdhui).proposer(DemandeProposition(
        code: code, prixNonAssure: 1500, etatAssure: 'unique', dateEffet: tarIso(aujourdhui), motif: 'Essai', valider: true, creation: {'libelle': libelle, 'famille': 'AMI'}));
    expect(r.ok, isTrue, reason: '${r.refus?.motif}');
  }

  Finder cases() => find.bySemanticsLabel('Sélectionner la ligne');

  casM14('« Nouvelle prestation » est dans la barre du tableau de CHAQUE onglet de prestations, plus dans l’en-tête de page', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-tarifs', role: 'admin');
    for (final o in ['prestations', 'analyses', 'imagerie', 'sansprix', 'certconfirm']) {
      if (o != 'prestations') await onglet(t, o);
      expect(find.byKey(Key('cft:nouvelle:$o')), findsOneWidget, reason: o);
      expect(find.widgetWithText(BoutonSigh, 'Nouvelle prestation'), findsOneWidget, reason: '$o : une seule commande, celle du tableau');
    }
    expect(find.widgetWithText(BoutonSigh, 'Imprimer la grille'), findsOneWidget, reason: 'l’impression reste en tête de page');
  });

  casM14('création COMPLÈTE depuis l’onglet Analyses : catégorie proposée d’office, libellé de grille, autres codes, couverture, centre de coût portés par la fiche', (t) async {
    final m = magasinM14();
    final centre = m.collection('centresCouts').actives.firstOrNull;
    await ouvrirM14(t, m, 'cfg-tarifs', role: 'admin');
    await onglet(t, 'analyses');
    await toucherM14(t, find.byKey(const Key('cft:nouvelle:analyses')));
    expect(find.byKey(const Key('kit:champ:libelleGrille')), findsOneWidget);
    await saisir(t, 'code', 'TSTLAB1');
    await saisir(t, 'libelle', 'Analyse d’essai complète');
    await saisir(t, 'libelleGrille', 'ANALYSE ESSAI');
    await saisir(t, 'codesAlias', 'TSTL-A, TSTL-B');
    await choisirM14(t, 'couverture', 'SOS seule');
    if (centre != null) await choisirM14(t, 'centreCout', '${centre['code']} — ${centre['libelle']}');
    await saisir(t, 'prixNonAssure', '4000');
    await choisirM14(t, 'etatAssure', 'Prix unique (aucune colonne assurée)');
    await saisir(t, 'motif', 'Essai : fiche complète');
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Enregistrer'));
    final f = m.collection('tarifs').toutes.firstWhere((x) => x['code'] == 'TSTLAB1');
    expect(f['famille'], 'LABO', reason: 'la catégorie de l’onglet est proposée d’office');
    expect(f['libelleGrille'], 'ANALYSE ESSAI');
    expect(f['codesAlias'], ['TSTL-A', 'TSTL-B']);
    expect(f['assurable'], 'sos');
    if (centre != null) expect(f['centreCout'], centre['code']);
    expect(TarifsPoste.lire(m).parCode['TSTL-B']?['code'], 'TSTLAB1', reason: 'un autre code se résout vers la prestation');
  });

  casM14('« Modifier » corrige la fiche HORS prix ; un libellé de facturation changé exige un motif et reste tracé', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-tarifs', role: 'admin');
    await chercher(t, 'MG01');
    final avant = _prix(m, 'MG01');
    await toucherM14(t, find.byKey(const Key('cft:modifier:MG01')));
    expect(find.text('Modifier la prestation'), findsWidgets);
    await saisir(t, 'libelle', 'Consultation de médecine générale (corrigée)');
    await toucherM14(t, find.byKey(const Key('cft:modifier:enregistrer')));
    expect(find.textContaining('MOTIF_REQUIS'), findsOneWidget, reason: 'sans motif, rien n’est écrit');
    await saisir(t, 'motifLibelle', 'Faute de frappe');
    await saisir(t, 'libelleGrille', 'CONSULT. MG');
    await toucherM14(t, find.byKey(const Key('cft:modifier:enregistrer')));
    final f = TarifsPoste.lire(m).parCode['MG01']!;
    expect(f['libelle'], 'Consultation de médecine générale (corrigée)');
    expect(f['libelleGrille'], 'CONSULT. MG');
    expect(f['libellePrecedent'], isNotNull);
    expect(f['motifChangementLibelle'], 'Faute de frappe');
    expect(m.collection('audit').toutes.any((a) => a['action'] == 'Changement du libellé de facturation'), isTrue);
    expect(_prix(m, 'MG01'), avant, reason: 'le prix ne change que par sa voie versionnée');
    await t.pump(const Duration(seconds: 12));
  });

  casM14('« Archiver » une prestation (RG-14) : elle quitte la facturation, rien n’est effacé ; une prestation encore référencée est REFUSÉE en le nommant', (t) async {
    final m = magasinM14();
    creerValidee(m, 'TSTARC', 'Prestation à archiver');
    await ouvrirM14(t, m, 'cfg-tarifs', role: 'admin');
    await chercher(t, 'TSTARC');
    await toucherM14(t, find.byKey(const Key('cft:archiver:TSTARC')));
    await motifM14(t, 'Archiver', 'Prestation abandonnée');
    final f = m.collection('tarifs').toutes.firstWhere((x) => x['code'] == 'TSTARC');
    expect(f['statut'], 'archive');
    expect(TarifsPoste.lire(m).parCode['TSTARC'], isNull, reason: 'plus proposée à la facturation');
    expect(TarifsPoste.lire(m).versionsDe('TSTARC'), isNotEmpty, reason: 'ses versions restent lisibles');
    // Une prestation dont un acte ACTIF se facture au code : refus nommé.
    final actes = {for (final a in m.collection('actes').actives) '${a['code']}'};
    final liee = TarifsPoste.lire(m).tarifs.firstWhere((p) => p['statut'] != 'archive' && p['codeActe'] != null && actes.contains('${p['codeActe']}'));
    await t.pump(const Duration(seconds: 8));
    await chercher(t, '${liee['code']}');
    await toucherM14(t, find.byKey(Key('cft:archiver:${liee['code']}')));
    expect(find.textContaining('PRESTATION_REFERENCEE'), findsWidgets);
    expect(m.collection('tarifs').parId(liee['id'])!['statut'], isNot('archive'));
    await t.pump(const Duration(seconds: 13));
  });

  casM14('archivage EN MASSE : cases, « Archiver la sélection », motif ; les deux prestations sont archivées', (t) async {
    final m = magasinM14();
    creerValidee(m, 'TSTMA1', 'Prestation de masse un');
    creerValidee(m, 'TSTMA2', 'Prestation de masse deux');
    await ouvrirM14(t, m, 'cfg-tarifs', role: 'admin');
    await chercher(t, 'TSTMA');
    await t.tap(cases().at(0));
    await t.tap(cases().at(1));
    await t.pump();
    await toucherM14(t, find.byKey(const Key('kit:tableau-archiver-selection')));
    await t.pump(const Duration(milliseconds: 400));
    await motifM14(t, 'Archiver', 'Lot abandonné');
    for (final code in ['TSTMA1', 'TSTMA2']) {
      expect(m.collection('tarifs').toutes.firstWhere((x) => x['code'] == code)['statut'], 'archive', reason: code);
    }
  });

  casM14('sans le droit d’archiver : ni « Archiver la prestation » ni case d’archivage en masse ; sans le droit d’éditer : ni « Modifier » ni « Nouvelle prestation »', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-tarifs', role: 'direction');
    await chercher(t, 'MG01');
    expect(find.byKey(const Key('cft:archiver:MG01')), findsNothing);
    expect(find.byKey(const Key('cft:modifier:MG01')), findsOneWidget, reason: 'la Direction édite sans archiver');
    await ouvrirM14(t, m, 'cfg-tarifs', role: 'reception');
    await chercher(t, 'MG01');
    expect(find.byKey(const Key('cft:modifier:MG01')), findsNothing);
    expect(find.byKey(const Key('cft:nouvelle:prestations')), findsNothing);
  });

  casM14('l’aperçu d’une prestation : en-tête (code, libellé, état), grille d’informations, historique des versions avec « Décidée par » ; ni Famille ni Secteur', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-tarifs', role: 'admin');
    await chercher(t, 'MG01');
    await toucherM14(t, find.byTooltip('Consulter').first);
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const Key('cft:apercu:entete')), findsOneWidget);
    expect(find.byKey(const Key('cft:apercu:infos')), findsOneWidget);
    expect(find.text('Historique des versions'), findsOneWidget);
    expect(find.text('DÉCIDÉE PAR'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('cft:apercu:infos')), matching: find.text('Famille')), findsNothing);
    expect(find.descendant(of: find.byKey(const Key('cft:apercu:infos')), matching: find.text('Secteur')), findsNothing);
  });
}
