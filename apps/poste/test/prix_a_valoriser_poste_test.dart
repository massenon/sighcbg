import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/gestes_magasin.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/parcours_caisse.dart';
import 'package:sigh_poste/donnees/tarifs_poste.dart';
import 'package:sigh_poste/modules/m2/cs_commun.dart';
import 'package:sigh_poste/shell/centre_notifications.dart';

import 'aide_session_caisse.dart';

/// ÉCART DATÉ DU 23/11/2026 (décision AM de la Direction) : un article SANS PRIX est désormais REFUSÉ À LA COMPOSITION (`ARTICLE_SANS_PRIX`) ; la décision locale du 16/11/2026 « le médecin
/// prescrit toujours, la ligne porte prix à valoriser » est REMPLACÉE. Le test (1) vérifie le refus ; les tests (3) et (3 bis) rejouent l'encaissement d'une PIÈCE ANCIENNE (émise avant AM) qui
/// porte encore une ligne « prix à valoriser », pour que le mécanisme (qui sert aussi au prix assuré à définir, AJ) reste prouvé.
///
/// MÉDICAMENT SANS PRIX D'ACHAT : PRESCRIRE, BLOQUER LA CAISSE (Direction de Baguidi, 16/11/2026, complément §7), au poste, sur le jeu livré :
///  (1) le médecin prescrit toujours ; la ligne porte « prix à valoriser », jamais 0 (ordonnance, facture, totaux) ;
///  (2) l'alerte « prix manquant » d'un médicament part vers les rôles qui détiennent le geste `tarif_proposer_achat` (17/11/2026), une seule ouverte par article, sans nom de patient ;
///  (3) PAR DÉFAUT, rien de la facture ne s'encaisse (FACTURE_EN_ATTENTE_DE_PRIX), la pharmacie ne délivre rien ; réglage « encaisser le reste » ouvert, seule cette ligne est refusée ;
///  (4) le prix d'achat se lit à la DATE DE LA PIÈCE : un prix daté après elle ne la débloque pas ; une version DATÉE du jour de la pièce (date passée, geste réservé) la valorise
///      EN PLACE, la facture s'encaisse en entier ; l'ordonnance suit, rien d'émis n'est réécrit.
typedef M = Map<String, Object?>;

final jour1 = DateTime(2026, 11, 16, 10);
final jour2 = DateTime(2026, 11, 18, 9);

Magasin jeu() => Magasin.depuisDossier(Magasin.collectionsDuJeu, 'assets/donnees/jeu')..horloge = () => jour1;

List<M> lignes(M f) => [for (final l in f['lignes'] as List) (l as Map).cast<String, Object?>()];

/// Ouvre le réglage de clinique « encaisser le reste d'une facture qui a une ligne sans prix » (une version datée en base, comme la mère l'écrirait).
void ouvrirReste(Magasin m) => m.collection(parCollectionParametres).inserer({
      'id': '$cleEncaisserResteSansPrix@2026-01-01@1',
      'statut': 'actif',
      'cle': cleEncaisserResteSansPrix,
      'famille': 'caisse',
      'type': 'booleen',
      'valeur': true,
      'defaut': false,
      'dateEffet': '2026-01-01',
      'version': 1,
      'auteur': 'Essai',
    });

void main() {
  final donnees = DonneesNavigation.depuisDossier();

  ({Magasin m, M pt, M connu, M sansPrix}) monde() {
    final m = jeu();
    final pt = m.collection('patients').actives.firstWhere((p) => p['externe'] != true && !csVrai(p['assureur']) && !csVrai(p['personnelId']));
    final connu = m.collection('produits').actives.firstWhere((p) => p['categorie'] == 'medicament' && (p['prixAchat'] as num? ?? 0) > 0);
    // Un article CONNU mais « à valoriser » : sa version 1 de prix d'achat est `manquant` (reprise sans prix), comme un article repris du Grand Stock.
    final sansPrix = m.collection('produits').inserer({
      'code': 'AMOX-VAL',
      'designation': 'Amoxicilline 1 g (à valoriser)',
      'categorie': 'medicament',
      'unite': 'boîte',
      'stock': 40,
      'stockDetail': 40,
      'statut': 'actif',
    }, prefixe: 'PRD').fiche;
    TarifsPoste.assurerProduits(m);
    expect(TarifsPoste.produitsAValoriser(m, aujourdhui: jour1).map((x) => x.produit['code']), contains('AMOX-VAL'));
    ouvrirSessionDeTest(m);
    return (m: m, pt: pt, connu: connu, sansPrix: sansPrix);
  }

  ResultatPrescription prescrire(Magasin m, M pt, List<M> produits) => csPrescrire(
      StockMagasin(m, () => jour1),
      {
        'patientCode': pt['code'],
        'medecin': 'Dr ESSAI',
        'diagnostic': 'essai',
        'medicaments': [for (final p in produits) {'produitId': p['id'], 'quantite': 2, 'posologie': '1 x 2', 'duree': '5 j'}],
      },
      const SessionCs(role: 'medecin', fonction: 'medecin'));

  /// Une pièce ANCIENNE (émise avant la décision AM) : l'ordonnance et la facture portent, en plus de la ligne valorisée, une ligne « prix à valoriser » pour l'article sans prix.
  ({M facture, M ordonnance}) ancienne(({Magasin m, M pt, M connu, M sansPrix}) w) {
    final r = prescrire(w.m, w.pt, [w.connu]);
    final fid = '${r.facture['id']}';
    final ls = lignes(w.m.collection('factures').parId(fid)!);
    w.m.collection('factures').mettreAJour(fid, {
      'lignes': [
        ...ls,
        {
          'id': 'L${(ls.length + 1).toString().padLeft(3, '0')}',
          'categorie': 'medicament',
          'designation': w.sansPrix['designation'],
          'quantite': 2,
          'prixUnitaire': null,
          'prixUnitaireNet': null,
          'montantBrut': null,
          'remise': 0,
          'motifRemise': null,
          'montant': null,
          'partAssureur': null,
          'partPersonnel': null,
          'partPatient': null,
          'prixAValoriser': true,
          'demandeId': null,
          'produitId': w.sansPrix['id'],
          'acteCode': null,
          'demandeImagerieId': null,
          'statutPaiement': 'du',
          'montantRegle': 0,
          'payeLe': null,
          'payePar': null,
        }
      ],
      'lignesAValoriser': 1,
    });
    final oid = '${r.ordonnance['id']}';
    final meds = ((w.m.collection('ordonnances').parId(oid)!['medicaments']) as List).cast<M>();
    w.m.collection('ordonnances').mettreAJour(oid, {
      'medicaments': [
        ...meds,
        {'produitId': w.sansPrix['id'], 'produit': w.sansPrix['designation'], 'unite': 'boîte', 'quantite': 2, 'posologie': '1 x 2', 'duree': '5 j', 'prix': null, 'total': null, 'prixAValoriser': true}
      ],
      'lignesAValoriser': 1,
    });
    return (facture: w.m.collection('factures').parId(fid)!, ordonnance: w.m.collection('ordonnances').parId(oid)!);
  }

  /// Une prescription refusée en bloc (article sans prix seul) lève RefusCs : l'alerte de prix n'en est pas moins posée.
  void refuse(void Function() f) => expect(f, throwsA(isA<RefusCs>()));

  test('(1) AM, 23/11/2026 : un article sans prix est REFUSÉ À LA COMPOSITION (ARTICLE_SANS_PRIX), aucune ligne sans prix, le reste de l’ordonnance passe', () {
    final w = monde();
    final r = prescrire(w.m, w.pt, [w.connu, w.sansPrix]);
    expect(r.refus.single['codeErreur'], codeArticleSansPrix);
    expect(r.refus.single['libelle'], w.sansPrix['designation']);
    final meds = (r.ordonnance['medicaments'] as List).cast<M>();
    expect(meds, hasLength(1), reason: 'la ligne sans prix n’existe pas');
    expect(meds.single['produitId'], w.connu['id']);
    expect(meds.any((x) => x['prixAValoriser'] == true), isFalse);
    final l = lignes(r.facture);
    expect(l, hasLength(1));
    expect(l.any(ligneAValoriser), isFalse);
    expect([for (final x in l) x['montant']].where((x) => x == 0), isEmpty, reason: 'aucune ligne à 0');
    expect(r.facture['lignesAValoriser'], isNull);
    // Seul l'article sans prix : la prescription est refusée en le nommant, rien n'est écrit.
    final avant = w.m.collection('ordonnances').actives.length;
    expect(() => prescrire(w.m, w.pt, [w.sansPrix]), throwsA(isA<RefusCs>().having((e) => e.code, 'code', codeArticleSansPrix)));
    expect(w.m.collection('ordonnances').actives.length, avant);
  });

  test('(2) l’alerte va aux rôles qui détiennent le geste « Proposer un changement de prix d’achat » (et non plus ceux qui modifient l’écran), UNE seule ouverte par article, sans nom de patient ; la matrice la reroute', () {
    final w = monde();
    refuse(() => prescrire(w.m, w.pt, [w.sansPrix]));
    prescrire(w.m, w.pt, [w.connu, w.sansPrix]);
    final notifs = w.m.collection('notifications').actives.where((n) => n['type'] == csTypeNotifPrixAValoriser).toList();
    expect(notifs, hasLength(1), reason: 'pas de doublon pour le même article');
    expect(notifs.single['poste'], posteGeste(gesteProposerPrixAchat), reason: 'point 8 du 17/11/2026 : le geste, pas le droit de modifier m6-produits');
    expect('${notifs.single['libelle']}', contains('Amoxicilline'));
    expect('${notifs.single['libelle']} ${notifs.single['detail']}', isNot(contains('${w.pt['nom']}')), reason: 'aucun nom de patient');
    bool recoit(String r) => CentreNotifications(magasin: w.m, donnees: () => donnees.aChaud(w.m), role: () => r, horloge: () => jour1)
        .collecter(detaille: true)
        .any((a) => a.cle == 'notif:${notifs.single['id']}');
    final roles = ['stock', 'da', 'caissier', 'medecin', 'comptable', 'admin', 'reception'];
    // La liste attendue est LUE dans les gestes en force (fiches de rôle), jamais écrite ici.
    final detenteurs = [for (final r in roles) if (gestesDuMagasin(w.m).peut(r, gesteProposerPrixAchat)) r];
    expect(detenteurs, isNotEmpty);
    expect([for (final r in roles) if (recoit(r)) r], detenteurs);
    // Le caissier modifie la fiche d'un produit (stock détail) mais n'a pas le geste : il ne reçoit plus l'alerte.
    expect(donnees.matrice.peutEditer('caissier', 'm6-produits'), isTrue, reason: 'il garde le droit d\'écrire l\'écran…');
    expect(recoit('caissier'), isFalse, reason: '…mais l\'alerte suit le geste');
    expect(recoit('medecin'), isFalse);
    // La Direction retire le geste au premier détenteur : l'alerte le quitte, sans une ligne de code ; elle l'accorde au caissier : elle l'atteint.
    final premier = detenteurs.first;
    w.m.collection('rbac').inserer({
      'role': premier,
      'statut': 'actif',
      'droitsGestes': {gesteProposerPrixAchat: false}
    });
    expect(recoit(premier), isFalse);
    w.m.collection('rbac').inserer({
      'role': 'caissier',
      'statut': 'actif',
      'droitsGestes': {gesteProposerPrixAchat: true}
    });
    expect(recoit('caissier'), isTrue);
    // Lue, elle n'est plus ouverte : un nouvel oubli rouvre UNE alerte.
    w.m.collection('notifications').mettreAJour(notifs.single['id'], {'lue': true});
    refuse(() => prescrire(w.m, w.pt, [w.sansPrix]));
    expect(w.m.collection('notifications').actives.where((n) => n['type'] == csTypeNotifPrixAValoriser && n['lue'] != true), hasLength(1));
  });

  test('(3) PAR DÉFAUT, rien de la facture ne s’encaisse ni ne se délivre ; (4) un prix daté APRÈS la pièce ne la débloque pas ; daté du jour de la pièce (date passée réservée), la ligne se valorise et la facture s’encaisse EN ENTIER', () {
    final w = monde();
    final r = ancienne(w);
    final fid = '${r.facture['id']}';
    final l = lignes(r.facture);
    for (final visees in [
      [for (final x in l) '${x['id']}'],
      ['${l[0]['id']}'],
      ['${l[1]['id']}'],
    ]) {
      expect(
          () => encaisserFacture(w.m, fid, lignes: visees, maintenant: jour1),
          throwsA(isA<RefusCaisse>()
              .having((e) => e.code, 'code', codeFactureEnAttenteDePrix)
              .having((e) => e.motif, 'motif', contains('Amoxicilline'))
              .having((e) => e.lignes.single['id'], 'ligne nommée', l[1]['id'])));
    }
    final f0 = w.m.collection('factures').parId(fid)!;
    expect(f0['statutPaiement'], 'impayee', reason: 'rien n’est écrit');
    expect(lignes(f0).every((x) => x['statutPaiement'] != 'paye'), isTrue);
    expect(w.m.collection('taches').actives.firstWhere((t) => t['factureId'] == fid && t['type'] == 'dispensation')['statut'], 'bloque',
        reason: 'la pharmacie ne délivre rien tant que la facture n’est pas encaissée');
    final etats0 = lignesDelivrance(w.m.collection('ordonnances').parId(r.ordonnance['id'])!, f0);
    expect(etats0.where((e) => e.delivrable), isEmpty, reason: 'aucune ligne délivrable');

    // Le gestionnaire de stock propose un prix d'achat le 18, la DAF dit Oui : la version entre en vigueur le 18, APRÈS la pièce du 16 — elle ne la débloque PAS (repli retiré).
    final stock = TarifsPoste(w.m, role: 'stock', auteur: () => 'Gestionnaire', peutProposerPrixAchat: true, horloge: () => jour2);
    final prop = stock.proposerPrixAchat(DemandeProduit(code: 'AMOX-VAL', prixAchat: 450, dateEffet: tarIso(jour2), motif: 'Premier prix d’achat'));
    expect(prop.ok, isTrue, reason: '${prop.refus?.code} ${prop.refus?.motif}');
    final da = TarifsPoste(w.m, role: 'da', auteur: () => 'DAF', peutEditerEcran: true, peutProposerPrixAchat: true, horloge: () => jour2);
    expect(da.decider('${prop.version!['id']}', 'oui', motif: 'Prix fournisseur').ok, isTrue);
    w.m.horloge = () => jour2;
    expect(() => encaisserFacture(w.m, fid, maintenant: jour2), throwsA(isA<RefusCaisse>().having((e) => e.code, 'code', codeFactureEnAttenteDePrix)),
        reason: 'le prix du 18 ne vaut pas pour la pièce du 16');
    expect(w.m.collection('factures').parId(fid)!['lignesAValoriser'], 1, reason: 'la valorisation tentée est défaite avec le refus');

    // Le guide de l'écran de prix dit QUELLE date débloque : au plus tard le jour de la pièce, une date passée (décision réservée).
    final guide = guidePiecesEnAttenteDePrix(piecesEnAttenteDePrix(w.m.collection('factures').actives, produitId: w.sansPrix['id']), tarIso(jour2));
    expect(guide, allOf(contains('${r.facture['numero']}'), contains('16/11/2026'), contains('Dater un prix dans le passé')));

    // La DAF (geste « dater dans le passé ») pose une version datée du 16, jour de la pièce, avec motif : la ligne se valorise à ce prix et la facture s'encaisse EN ENTIER.
    expect(da.peutDaterPasse, isTrue, reason: 'la DAF détient le geste réservé d’origine');
    final passe = da.proposerPrixAchat(DemandeProduit(code: 'AMOX-VAL', prixAchat: 420, dateEffet: tarIso(jour1), motif: 'Prix à la date de la pièce', datePassee: true, valider: true));
    expect(passe.ok, isTrue, reason: '${passe.refus?.code} ${passe.refus?.motif}');
    final c2 = encaisserFacture(w.m, fid, maintenant: jour2);
    expect(c2.lignesValorisees, ['${l[1]['id']}']);
    expect(c2.lignesRefusees, isEmpty);
    expect(c2.lignesReglees, ['${l[0]['id']}', '${l[1]['id']}']);
    final f2 = w.m.collection('factures').parId(fid)!;
    final v = lignes(f2)[1];
    expect([v['prixUnitaire'], v['montant'], v['statutPaiement']], [420, 840, 'paye'], reason: '2 × 420, le prix EN VIGUEUR à la date de la pièce');
    expect((v['valorisation'] as Map)['regle'], 'a_la_date');
    expect([f2['numero'], f2['date']], [r.facture['numero'], r.facture['date']], reason: 'la pièce est COMPLÉTÉE, jamais renumérotée');
    expect(f2['statutPaiement'], 'soldee');
    expect(f2['lignesAValoriser'], 0);
    final ord = w.m.collection('ordonnances').parId(r.ordonnance['id'])!;
    expect((ord['medicaments'] as List).cast<M>()[1]['prix'], 420);
    expect(w.m.collection('taches').actives.firstWhere((t) => t['factureId'] == fid && t['type'] == 'dispensation')['statut'], 'en_attente');
    expect(w.m.collection('audit').toutes.any((a) => '${a['action']}'.contains('Valorisation d’une ligne')), isTrue, reason: 'RG-12');
    c2.annuler();
    expect(ligneAValoriser(lignes(w.m.collection('factures').parId(fid)!)[1]), isTrue, reason: 'annuler défait aussi la valorisation');
  });

  test('(3 bis) réglage « encaisser le reste » OUVERT : la caisse encaisse le reste, refuse la ligne nommée, et la pharmacie délivre ligne par ligne (comportement v21)', () {
    final w = monde();
    ouvrirReste(w.m);
    final r = ancienne(w);
    final fid = '${r.facture['id']}';
    final l = lignes(r.facture);
    final c1 = encaisserFacture(w.m, fid, lignes: [for (final x in l) '${x['id']}'], maintenant: jour1);
    expect(c1.lignesReglees, ['${l[0]['id']}']);
    expect(c1.lignesRefusees.single['code'], codePrixAValoriser);
    final f1 = w.m.collection('factures').parId(fid)!;
    expect(f1['statutPaiement'], 'partielle', reason: 'jamais soldée avec une ligne sans montant');
    expect(f1['numeroMecef'], isNull);
    expect(w.m.collection('taches').actives.firstWhere((t) => t['factureId'] == fid && t['type'] == 'dispensation')['statut'], 'en_attente');
    expect(c1.debloquees, ['dispensation']);
    final etats = lignesDelivrance(w.m.collection('ordonnances').parId(r.ordonnance['id'])!, f1);
    expect(etats.map((e) => e.etat), [EtatLigneDelivrance.delivrable, EtatLigneDelivrance.prixAValoriser]);
    expect(() => encaisserFacture(w.m, fid, lignes: ['${l[1]['id']}'], maintenant: jour1), throwsA(isA<RefusCaisse>().having((e) => e.code, 'code', codePrixAValoriser)));
  });

  test('SÉPARATION : les notifications de la « caisse » et du « stock » suivent les gestes de la fiche, jamais un nom de rôle', () {
    final m = jeu();
    m.collection('notifications').inserer({'type': 'encaissement', 'poste': 'caisse', 'libelle': 'À encaisser', 'lue': false, 'statut': 'actif'});
    m.collection('notifications').inserer({'type': 'besoin_accorde', 'poste': 'stock', 'libelle': 'Besoin accordé', 'lue': false, 'statut': 'actif'});
    Set<String> recues(String r) => {
          for (final a in CentreNotifications(magasin: m, donnees: () => donnees.aChaud(m), role: () => r, horloge: () => jour1).collecter(detaille: true))
            if (a.source == 'poste' && const {'À encaisser', 'Besoin accordé'}.contains(a.titre)) a.titre
        };
    // Aujourd'hui (aucune décision) : la caisse va au Caissier, le stock au gestionnaire, au pharmacien et à la DAF (les listes d'avant).
    expect(recues('caissier'), {'À encaisser'});
    expect(recues('stock'), {'Besoin accordé'});
    expect(recues('pharmacien'), {'Besoin accordé'});
    expect(recues('da'), {'Besoin accordé'});
    // La Direction sépare : le pharmacien perd le stock et prend… rien de la caisse ; le caissier prend aussi le stock. Des cases, aucun code.
    m.collection('rbac').inserer({'role': 'caissier', 'statut': 'actif', 'droitsGestes': {gesteAlertesStock: true}});
    m.collection('rbac').inserer({'role': 'pharmacien', 'statut': 'actif', 'droitsGestes': {gesteAlertesStock: false}});
    expect(recues('caissier'), {'À encaisser', 'Besoin accordé'});
    expect(recues('pharmacien'), isEmpty);
  });
}
