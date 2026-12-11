import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/tarifs_poste.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';
import 'm7_achats_test.dart' show ouvrir, toucher, bouton, ecrire, cas, magasin, aujourdhui, saisirLots;

/// UNE RÉCEPTION D'ACHAT À UN AUTRE PRIX PROPOSE le changement du prix d'achat : une seule proposition ouverte par produit, jamais d'écriture directe du prix de la fiche, jamais de réception bloquée,
/// l'entrée en stock et le CUMP inchangés, le retour d'une annulation de réception qui retire la proposition, l'autorité de MODIFIER les réceptions (pas celle de « Référentiel produits »).
Map<String, Object?> commande(Magasin m, {num prix2 = 1100, num prix1 = 650}) => m.collection('commandes').inserer({
      'reference': 'BC-TEST-PRIX',
      'date': '2026-10-30',
      'fournisseur': 'CAME',
      'fournisseurNom': 'CAME',
      'statutCommande': 'validee',
      'valideePar': 'TACHEDI Arialu',
      'statut': 'actif',
      'lignes': [
        {'produitId': 'PRD0001', 'produit': 'ABAISSE LANGUE', 'unite': 'Unité', 'quantite': 20, 'prixUnitaire': prix1, 'montant': 20 * prix1},
        {'produitId': 'PRD0002', 'produit': 'ACCUZON', 'unite': 'Unité', 'quantite': 7, 'prixUnitaire': prix2, 'montant': 7 * prix2},
      ],
      'montant': 20 * prix1 + 7 * prix2,
    }, prefixe: 'COM').fiche;

/// ACCUZON est un médicament dans le jeu sobre : cédé au prix d'achat (RG-02), il prend son PAMP DÈS la réception (cas « ZÉRO DÉCALAGE »). Les cas de la PROPOSITION portent sur un
/// article d'une autre catégorie ([medicament] faux), dont le prix d'achat ne change qu'au Oui.
Magasin monde({num prix2 = 1100, num prix1 = 650, bool medicament = false}) {
  final m = magasin();
  if (!medicament) m.collection('produits').mettreAJour('PRD0002', {'categorie': 'conso_medical'});
  TarifsPoste.assurerProduits(m);
  commande(m, prix1: prix1, prix2: prix2);
  return m;
}

List<Map<String, Object?>> propositions(Magasin m, String code) => [for (final v in TarifsPoste.lire(m).versionsDe(code)) if (v['statut'] == 'propose') v];

Future<void> receptionner(WidgetTester t, Magasin m, {String role = 'stock', String bl = '26LNA00777'}) async {
  await ouvrir(t, m, 'm7-receptions', role: role);
  await toucher(t, bouton('Réceptionner').first);
  await ecrire(t, 'referenceBL', bl);
  // 06/12/2026 : lot et péremption obligatoires pour toute quantité acceptée.
  await saisirLots(t, 2);
  await toucher(t, bouton('Valider la réception'));
}

void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  cas('la réception à un autre prix OUVRE une proposition (une seule, datée de la réception, motivée) : le prix et la fiche ne bougent pas, le stock et le CUMP bougent comme avant', (t) async {
    final m = monde();
    final p2 = {...m.collection('produits').parId('PRD0002')!};
    final achat = p2['prixAchat'] as num, cump = p2['cump'];
    expect(achat, 1000);
    await receptionner(t, m);
    // Le produit reçu à 650, identique : aucune proposition. Le produit reçu à 1100 : une.
    expect(propositions(m, 'ABA'), isEmpty);
    final ps = propositions(m, 'ACC');
    expect(ps.length, 1);
    expect([ps.single['prixNonAssure'], ps.single['version'], ps.single['origine'], ps.single['dateEffet'], ps.single['motif']], [1100, 2, 'ecran', '2026-10-30', 'prix constaté à la réception n° 26LNA00777']);
    expect(ps.single['source'], 'Réception 26LNA00777');
    final apres = m.collection('produits').parId('PRD0002')!;
    expect([apres['prixAchat'], apres['prixVente']], [achat, achat], reason: 'jamais d\'écriture directe du prix : il change au Oui');
    expect(apres['stockGros'], (p2['stockGros'] as num) + 7, reason: 'la réception n\'est pas bloquée');
    expect(apres['cump'], isNot(cump), reason: 'le CUMP suit l\'entrée, comme avant');
    expect(TarifsPoste.prixProduit(m, apres, aujourdhui: aujourdhui, date: '2026-10-30').achat, 1000);
    expect(find.textContaining('proposition(s) de changement du prix d’achat ouverte(s)'), findsOneWidget);
  });

  cas('RG-02, ZÉRO DÉCALAGE (arbitrage de clôture, 07/12/2026) : un article cédé au prix d’achat prend son PAMP comme prix de cession DÈS la validation de la réception', (t) async {
    final m = monde(medicament: true);
    expect(m.collection('produits').parId('PRD0002')!['categorie'], tarCategorieSansMarge);
    await receptionner(t, m);
    final apres = m.collection('produits').parId('PRD0002')!;
    final pamp = stkPampVersion(apres);
    expect(pamp, isNotNull, reason: 'la réception a recalculé le PAMP');
    final vs = [for (final v in TarifsPoste.lire(m).versionsDe('${apres['code']}')) if (v['pampReception'] == true) v];
    expect(vs, hasLength(1));
    expect([vs.single['statut'], vs.single['dateEffet']], ['valide', '2026-10-30'], reason: 'validée aussitôt, sans Oui à attendre');
    expect(vs.single['motif'], stkMotifVersionPamp('26LNA00777'));
    expect(TarifsPoste.prixProduit(m, apres, aujourdhui: aujourdhui, date: '2026-10-30').achat, pamp, reason: 'la pièce de caisse lit le PAMP le jour même');
    expect(propositions(m, '${apres['code']}'), isEmpty, reason: 'aucune proposition en attente pour cet article');
  });

  cas('une seule proposition ouverte par produit : une seconde réception à un autre prix n\'en ouvre pas une deuxième', (t) async {
    final m = monde();
    TarifsPoste(m, role: 'stock', auteur: () => 'Gestionnaire', peutProposerPrixAchat: true, horloge: () => aujourdhui)
        .proposerPrixAchat(DemandeProduit(code: 'ACC', prixAchat: 1050, dateEffet: tarIso(aujourdhui), motif: 'Déjà proposé'));
    await receptionner(t, m);
    expect(propositions(m, 'ACC').length, 1);
    expect(propositions(m, 'ACC').single['prixNonAssure'], 1050, reason: 'la proposition ouverte avant reste la seule');
    expect(find.textContaining('attend déjà sa décision pour ACC'), findsOneWidget);
  });

  cas('un prix de réception identique à celui en vigueur n\'ouvre rien', (t) async {
    final m = monde(prix2: 1000);
    await receptionner(t, m);
    expect(propositions(m, 'ACC'), isEmpty);
    expect(propositions(m, 'ABA'), isEmpty);
    expect(find.textContaining('proposition(s) de changement'), findsNothing);
  });

  cas('annuler la réception retire la proposition qu\'elle avait ouverte (elle reste lisible : RG-14) ; le stock revient', (t) async {
    final m = monde();
    final gros = m.collection('produits').parId('PRD0002')!['stockGros'];
    await receptionner(t, m);
    expect(propositions(m, 'ACC').length, 1);
    await toucher(t, find.text('Annuler').last);
    expect(propositions(m, 'ACC'), isEmpty);
    final v = TarifsPoste.lire(m).versionsDe('ACC').last;
    expect([v['statut'], v['version']], ['retire', 2], reason: 'la version reste au registre, retirée');
    expect(m.collection('produits').parId('PRD0002')!['stockGros'], gros);
  });

  cas('sans le droit de modifier « Réceptions & contrôles », aucune proposition : le moteur refuse en le disant et la réception n\'est pas bloquée', (t) async {
    final m = monde();
    // Le rôle « aide_comptable » modifie les réceptions mais pas « Référentiel produits » : l'autorité d'une réception est la sienne, pas l'autre.
    final r = TarifsPoste(m, role: 'x', auteur: () => 'X', peutProposerPrixAchat: true, peutProposerReception: false, horloge: () => aujourdhui)
        .proposerPrixReception(produit: m.collection('produits').parId('PRD0002')!, prixRecu: 1100, date: '2026-10-30', reference: 'BL');
    expect(r.issue.etat, 'refusee');
    expect(r.issue.refus!.code, 'PROPOSITION_RESERVEE');
    expect(propositions(m, 'ACC'), isEmpty);
    final ok = TarifsPoste(m, role: 'x', auteur: () => 'X', peutProposerPrixAchat: false, peutProposerReception: true, horloge: () => aujourdhui)
        .proposerPrixReception(produit: m.collection('produits').parId('PRD0002')!, prixRecu: 1100, date: '2026-10-30', reference: 'BL');
    expect(ok.issue.etat, 'ouverte', reason: 'modifier les réceptions suffit, sans modifier le référentiel produits');
  });

  cas('RG-02 : annuler la réception d’un médicament retire la version au PAMP (lisible, RG-14) et le prix d’avant revient ; la veille de la réception, le prix reste celui d’avant', (t) async {
    final m = monde(medicament: true);
    await receptionner(t, m);
    final p = m.collection('produits').parId('PRD0002')!;
    final pamp = stkPampVersion(p)!;
    expect(TarifsPoste.prixProduit(m, p, aujourdhui: aujourdhui, date: '2026-10-30').achat, pamp);
    expect(TarifsPoste.prixProduit(m, p, aujourdhui: aujourdhui, date: '2026-10-29').achat, 1000, reason: 'les prix passés ne sont pas réécrits');
    expect(find.textContaining('Prix de cession au PAMP de cette réception'), findsOneWidget);
    await toucher(t, find.text('Annuler').last);
    final v = TarifsPoste.lire(m).versionsDe('ACC').where((x) => x['pampReception'] == true).single;
    expect(v['statut'], 'retire');
    expect(TarifsPoste.prixProduit(m, m.collection('produits').parId('PRD0002')!, aujourdhui: aujourdhui, date: '2026-10-30').achat, 1000);
  });

  cas('RG-02 L’EMPORTE sur une proposition ouverte : la réception d’un médicament CLÔT la proposition en attente (tracée) et pose la version au PAMP validée, jamais « deja_ouverte »', (t) async {
    final m = monde(medicament: true);
    TarifsPoste(m, role: 'stock', auteur: () => 'Gestionnaire', peutProposerPrixAchat: true, horloge: () => aujourdhui)
        .proposerPrixAchat(DemandeProduit(code: 'ACC', prixAchat: 1050, dateEffet: tarIso(aujourdhui), motif: 'Déjà proposé'));
    expect(propositions(m, 'ACC'), hasLength(1));
    await receptionner(t, m);
    expect(propositions(m, 'ACC'), isEmpty);
    final close = TarifsPoste.lire(m).versionsDe('ACC').where((v) => v['prixNonAssure'] == 1050).single;
    expect([close['statut'], close['motifDecision']], ['retire', TarifsPoste.motifRemplaceeParPamp('26LNA00777')]);
    final p = m.collection('produits').parId('PRD0002')!;
    final vs = [for (final v in TarifsPoste.lire(m).versionsDe('ACC')) if (v['pampReception'] == true) v];
    expect([vs.single['statut'], vs.single['prixNonAssure']], ['valide', stkPampVersion(p)]);
    expect(TarifsPoste.prixProduit(m, p, aujourdhui: aujourdhui, date: '2026-10-30').achat, stkPampVersion(p));
    expect(find.textContaining('attend déjà sa décision'), findsNothing);
  });

  test('RG-02 sur un FILEUL avec une proposition ouverte : la mère la clôt et écrit la version au PAMP validée', () {
    final m = monde(medicament: true);
    TarifsPoste(m, role: 'stock', auteur: () => 'Gestionnaire', peutProposerPrixAchat: true, horloge: () => aujourdhui)
        .proposerPrixAchat(DemandeProduit(code: 'ACC', prixAchat: 1050, dateEffet: tarIso(aujourdhui), motif: 'Déjà proposé'));
    m.collection('produits').mettreAJour('PRD0002', {'cump': 1012.4});
    final f = TarifsPoste(m, role: 'stock', auteur: () => 'Gestionnaire', fileul: true, peutProposerReception: true, horloge: () => aujourdhui)
        .proposerPrixReception(produit: m.collection('produits').parId('PRD0002')!, prixRecu: 1100, date: '2026-10-30', reference: 'BL-F');
    expect(f.issue.etat, 'ouverte');
    expect(propositions(m, 'ACC'), hasLength(1), reason: 'un fileul n’écrit rien : la mère clôt');
    TarifsPoste(m, role: 'mere', auteur: () => 'Poste mère', peutProposerReceptionPour: (_) => true, horloge: () => aujourdhui).appliquerDemandes();
    expect(propositions(m, 'ACC'), isEmpty);
    expect(TarifsPoste.lire(m).versionsDe('ACC').where((v) => v['prixNonAssure'] == 1050).single['motifDecision'], TarifsPoste.motifRemplaceeParPamp('BL-F'));
    final v = TarifsPoste.lire(m).versionsDe('ACC').where((x) => x['pampReception'] == true).single;
    expect([v['statut'], v['prixNonAssure']], ['valide', 1012]);
  });

  test('RG-02 sur un FILEUL : la réception dépose sa version au PAMP, que la MÈRE écrit VALIDÉE (jamais une proposition à attendre)', () {
    final m = monde(medicament: true);
    m.collection('produits').mettreAJour('PRD0002', {'cump': 1012.4});
    final f = TarifsPoste(m, role: 'stock', auteur: () => 'Gestionnaire', fileul: true, peutProposerReception: true, horloge: () => aujourdhui)
        .proposerPrixReception(produit: m.collection('produits').parId('PRD0002')!, prixRecu: 1100, date: '2026-10-30', reference: 'BL-F');
    expect(f.issue.etat, 'ouverte');
    expect(f.demande, isNotNull);
    expect(f.demande!['pampReception'], true);
    expect(TarifsPoste.lire(m).versionsDe('ACC').where((x) => x['pampReception'] == true), isEmpty, reason: 'un fileul n’écrit aucune version');
    final n = TarifsPoste(m, role: 'mere', auteur: () => 'Poste mère', peutProposerReceptionPour: (_) => true, horloge: () => aujourdhui).appliquerDemandes();
    expect(n, 1);
    final v = TarifsPoste.lire(m).versionsDe('ACC').where((x) => x['pampReception'] == true).single;
    expect([v['statut'], v['prixNonAssure'], v['dateEffet']], ['valide', 1012, '2026-10-30']);
    expect(propositions(m, 'ACC'), isEmpty);
  });
}
