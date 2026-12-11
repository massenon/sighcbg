// PHARMACIE & STOCKS du 06/12/2026 : les règles de `stock_v2.dart` rejouées sur `test/vecteurs/stock_v2.json` (vecteurs écrits à la main depuis la spécification de
// la Direction : la maquette ne porte pas ces écrans). RG-02 (valeur de vente = prix d'achat, aucune marge), RG-03 (jamais négatif, refus nommé), RG-05 (FEFO).
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

typedef F = Map<String, Object?>;

F carte(Object? o) => (o! as Map).cast<String, Object?>();
List<F> liste(Object? o) => [for (final x in (o! as List)) (x as Map).cast<String, Object?>()];

const _instant = '2026-12-06T09:00:00.000';

/// Le code du refus que [f] lève, ou `null` s'il ne refuse pas.
String? codeRefus(void Function() f) {
  try {
    f();
    return null;
  } on StkRefus catch (e) {
    expect(e.motif, isNotEmpty);
    expect(e.geste, isNotEmpty, reason: 'un refus se nomme : code, motif ET geste (${e.code})');
    return e.code;
  }
}

/// Applique des correctifs de stock à une copie des produits.
List<F> appliquer(List<F> produits, Iterable<({Object? id, F patch, F avant})> correctifs) => [
      for (final p in produits) {...p, for (final c in correctifs) if (c.id == p['id']) ...c.patch}
    ];

void main() {
  final v = carte(jsonDecode(File('test/vecteurs/stock_v2.json').readAsStringSync()));
  final jour = '${v['jour']}';
  final auj = DateTime.parse(jour);
  final urgent = carte(v['delais'])['urgent'] as int, preavis = carte(v['delais'])['preavis'] as int;
  final produits = liste(v['produits']);
  final lots = liste(v['lots']);
  final mouvements = liste(v['mouvements']);
  F produit(Object? id) => produits.firstWhere((p) => p['id'] == id);

  group('RG-02 : la valeur de vente est le prix d’achat, sans marge', () {
    test('la valeur d’une quantité est quantité × prix d’achat', () {
      expect(stkValeurVente(produit('P1'), 10), 250);
      expect(stkValeurVente(produit('P2'), 2), 1700, reason: 'le PAMP (850) : zéro décalage, il est le prix de cession dès la réception');
    });
    test('un article sans prix d’achat est « à valoriser » : null, jamais zéro', () {
      expect(stkPrixAchat(produit('P4')), isNull);
      expect(stkValeurVente(produit('P4'), 3), isNull);
    });
  });

  group('lots : échéances', () {
    test('les horizons viennent des deux délais de la clinique', () {
      expect(stkHorizonsEcheance(urgent: urgent, preavis: preavis), v['horizons']);
      expect(stkHorizonsEcheance(urgent: 15, preavis: 45), [15, 30, 45]);
    });
    for (final c in liste(v['tranches'])) {
      test('${c['jours']} jour(s) → ${c['tranche']}', () {
        final t = stkTrancheEcheance(c['jours'] as int?, urgent: urgent, preavis: preavis);
        expect(t, c['tranche']);
        expect(stkLibelleTranche(t, urgent: urgent, preavis: preavis), c['libelle']);
      });
    }
    test('le compte des lots en stock par tranche', () {
      expect(stkCompterEcheances(lots, auj, urgent: urgent, preavis: preavis), v['echeances']);
    });
    test('les lots qui périment sous 30, 60 et 90 jours', () {
      carte(v['perimantSous']).forEach((h, ids) {
        expect([for (final l in stkLotsPerimantSous(lots, auj, int.parse(h))) l['id']]..sort(), ids, reason: 'horizon $h j');
      });
    });
  });

  group('lots : quarantaine et FEFO', () {
    test('bloquer exige un motif ; un lot bloqué ne se bloque pas deux fois', () {
      final l = lots.firstWhere((x) => x['id'] == 'L1');
      expect(codeRefus(() => stkBloquerLot(l, motif: ' ', par: 'A', le: _instant)), 'MOTIF_QUARANTAINE_ABSENT');
      final patch = stkBloquerLot(l, motif: 'Rappel de lot', par: 'A', le: _instant);
      expect(patch, {'bloque': true, 'motifBlocage': 'Rappel de lot', 'bloquePar': 'A', 'bloqueLe': _instant});
      expect(codeRefus(() => stkBloquerLot({...l, ...patch}, motif: 'x', par: 'A', le: _instant)), 'LOT_DEJA_BLOQUE');
      expect(codeRefus(() => stkDebloquerLot(l, motif: 'x', par: 'A', le: _instant)), 'LOT_NON_BLOQUE');
      expect(codeRefus(() => stkDebloquerLot({...l, ...patch}, motif: '', par: 'A', le: _instant)), 'MOTIF_LEVEE_ABSENT');
      expect(stkDebloquerLot({...l, ...patch}, motif: 'Contrôle conforme', par: 'B', le: _instant)['bloque'], false);
    });
    test('l’ordre de sortie écarte le lot périmé et le lot en quarantaine', () {
      expect([for (final l in stkLotsSortables('P1', lots, jour)) l['numeroLot']], ['LB', 'LA']);
    });
    test('le moteur de délivrance ne prend pas un lot en quarantaine', () {
      expect(lotFefo('P1', [lots.firstWhere((x) => x['id'] == 'L4'), lots.firstWhere((x) => x['id'] == 'L1')], jour)?['numeroLot'], 'LA');
    });
    for (final c in liste(v['fefo'])) {
      test('sortie FEFO de ${c['quantite']} sur ${c['produitId']}', () {
        final parts = stkAllouerFefo(c['produitId'], c['quantite'] as num, lots, jour);
        expect([for (final p in parts) [p.lot?['numeroLot'], p.quantite]], c['parts']);
      });
    }
  });

  group('pharmacie interne : la dotation', () {
    final d = carte(v['dotation']);
    final fiche = carte(d['fiche']);
    final admissions = liste(d['admissions']);
    StkDotationServie servir(F dotation) => stkServirDotation(
        dotation: dotation, produits: produits, lots: lots, mouvementsExistants: const [], dispensationsExistantes: const [], instant: _instant, utilisateur: 'AGENT Deux');

    test('la demande se contrôle : service, lignes, séjour en cours', () {
      expect(codeRefus(() => stkControlerDotation(fiche, produits: produits, admissions: admissions)), isNull);
      expect(codeRefus(() => stkControlerDotation({...fiche, 'service': ''}, produits: produits)), 'SERVICE_DEMANDEUR_ABSENT');
      expect(codeRefus(() => stkControlerDotation({...fiche, 'admissionId': 'ADM0'}, produits: produits, admissions: admissions)), 'SEJOUR_CLOS');
      expect(codeRefus(() => stkControlerDotation({...fiche, 'admissionId': null}, produits: produits)), isNull, reason: 'une dotation de service ne s’impute à aucun dossier');
    });

    test('servir : sortie FEFO du stock de détail, bon de livraison interne, imputation au séjour', () {
      final a = carte(d['attendu']);
      final r = servir(fiche);
      expect(r.reference, a['reference']);
      final apres = appliquer(produits, r.produits);
      carte(a['stockDetail']).forEach((id, q) => expect(apres.firstWhere((p) => p['id'] == id)['stockDetail'], q, reason: 'stock de détail de $id'));
      carte(a['stock']).forEach((id, q) => expect(apres.firstWhere((p) => p['id'] == id)['stock'], q, reason: 'stock total de $id'));
      expect({for (final l in r.lots) l.id: l.patch['quantiteRestante']}, a['lots']);
      expect([for (final m in r.mouvements) [m['produitId'], m['quantite'], m['lot']]], a['mouvements']);
      for (final m in r.mouvements) {
        expect(m['type'], 'sortie');
        expect(m['stockType'], 'detail');
        expect(m['justificatif'], 'Bon de livraison interne ${a['reference']}', reason: 'RG-03 : toute sortie porte son justificatif');
        expect(stkNatureMouvement(m), 'dotation_interne');
        expect(m['admissionId'], 'ADM1');
      }
      expect(r.dispensation['admissionId'], 'ADM1', reason: 'c’est par la dispensation que la facture du séjour reprend les articles');
      expect(r.dispensation['montant'], a['montant']);
      expect(r.dispensation.containsKey('factureId'), isFalse);
      expect(r.dotationPatch['statutDotation'], 'servi');
      expect(r.dotationPatch['bonLivraison'], a['reference']);
    });

    for (final c in liste(d['refus'])) {
      test('refus nommé : ${c['cas']}', () {
        Object? motif;
        try {
          servir({...fiche, 'lignes': c['lignes']});
          fail('la dotation aurait dû être refusée');
        } on StkRefus catch (e) {
          expect(e.code, c['code']);
          motif = e.motif;
        }
        if (c['nomme'] != null) expect('$motif', contains('${c['nomme']}'), reason: 'le refus nomme l’article');
      });
    }

    test('l’état se LIT : en attente, servi, puis facturé quand la dispensation porte sa pièce', () {
      expect(stkStatutDotation(fiche, const []), 'en_attente');
      final servie = {...fiche, 'dispensationId': 'D9'};
      expect(stkStatutDotation(servie, [
        {'id': 'D9'}
      ]), 'impute', reason: 'servie pour un séjour : « Imputé au séjour »');
      expect(stkStatutDotation({...servie, 'admissionId': null}, [
        {'id': 'D9'}
      ]), 'servi', reason: 'dotation de service : rien à imputer');
      expect(stkLibelleStatutDotation('impute'), 'Imputé au séjour');
      expect(stkStatutDotation(servie, [
        {'id': 'D9', 'factureId': 'FAC1'}
      ]), 'facture');
      expect(stkStatutDotation({...fiche, 'statutDotation': 'annule'}, const []), 'annule');
      expect(codeRefus(() => servir(servie)), 'DOTATION_DEJA_SERVIE');
      expect(codeRefus(() => servir({...fiche, 'statutDotation': 'annule'})), 'DOTATION_ANNULEE');
    });

    test('les filtres : service, séjour, prescripteur, produit ou DCI, statut', () {
      final autre = {...fiche, 'id': 'DOT2', 'service': 'Maternité', 'admissionId': null, 'prescripteur': 'Dr AUTRE', 'dispensationId': 'D9', 'lignes': [
        {'produitId': 'P3', 'produit': 'Seringue 5 ml', 'dci': '', 'quantite': 1}
      ]};
      final tout = [fiche, autre];
      final disp = [
        {'id': 'D9'}
      ];
      List<Object?> ids(List<F> l) => [for (final x in l) x['id']];
      expect(ids(stkFiltrerDotations(tout, disp)), ['DOT1', 'DOT2']);
      expect(ids(stkFiltrerDotations(tout, disp, service: 'Maternité')), ['DOT2']);
      expect(ids(stkFiltrerDotations(tout, disp, admissionId: 'ADM1')), ['DOT1']);
      expect(ids(stkFiltrerDotations(tout, disp, prescripteur: 'Dr TEST')), ['DOT1']);
      expect(ids(stkFiltrerDotations(tout, disp, produit: 'paracetamol')), ['DOT1']);
      expect(ids(stkFiltrerDotations(tout, disp, statut: 'servi')), ['DOT2']);
      expect(ids(stkFiltrerDotations(tout, disp, statut: 'en_attente')), ['DOT1']);
    });
  });

  group('pharmacie externe : la vente au comptoir', () {
    final vente = <String, Object?>{'patientCode': 'CBG/1/26', 'lignes': [
      {'produitId': 'P1', 'quantite': 10},
      {'produitId': 'P2', 'quantite': 1}
    ]};
    test('le contrôle avant l’envoi à la caisse', () {
      expect(codeRefus(() => stkControlerVenteComptoir(vente, produits: produits)), isNull);
      expect(codeRefus(() => stkControlerVenteComptoir({...vente, 'patientCode': ''}, produits: produits)), 'PATIENT_ABSENT');
      expect(codeRefus(() => stkControlerVenteComptoir({...vente, 'lignes': const []}, produits: produits)), 'VENTE_VIDE');
      expect(codeRefus(() => stkControlerVenteComptoir({...vente, 'lignes': [
        {'produitId': 'P1', 'quantite': 0}
      ]}, produits: produits)), 'QUANTITE_INVALIDE');
    });
    test('le total est au prix d’achat ; « à valoriser » n’est pas zéro', () {
      expect(stkTotalVente(vente, produits), 1100);
      expect(stkTotalVente({...vente, 'lignes': [
        {'produitId': 'P4', 'quantite': 1}
      ]}, produits), isNull);
    });
    test('l’état se lit sur l’ordonnance engendrée', () {
      expect(stkStatutVenteComptoir(vente, null), 'brouillon');
      final envoyee = {...vente, 'ordonnanceId': 'O1'};
      expect(stkStatutVenteComptoir(envoyee, {'statutPaiement': 'impayee', 'statutDispensation': 'en_attente'}), 'envoye_caisse');
      expect(stkStatutVenteComptoir(envoyee, {'statutPaiement': 'soldee', 'statutDispensation': 'partielle'}), 'envoye_caisse');
      expect(stkStatutVenteComptoir(envoyee, {'statutPaiement': 'soldee', 'statutDispensation': 'servie'}), 'paye_delivre');
      expect(stkStatutVenteComptoir({...vente, 'statutVente': 'annule'}, null), 'annule');
    });
    test('l’étiquette de posologie', () {
      final e = carte(v['etiquette']);
      expect(
          stkEtiquettePosologie(ligne: carte(e['ligne']), produit: produit(e['produitId']), patient: 'TEST Patient', date: jour, dispensateur: 'AGENT Deux', ordonnance: 'ORD-2026-00001'),
          e['lignes']);
      expect(stkEtiquettePosologie(ligne: {'produit': 'X', 'quantite': 1}, patient: 'P', date: jour), ['X', 'Patient : P', 'Quantité : 1', 'Délivré le 06/12/2026'],
          reason: 'une information absente n’est pas écrite');
    });
    test('les droits d’assurance se LISENT à la cascade du contrat', () {
      final patient = <String, Object?>{'id': 'PAT1', 'assureur': 'ASSU', 'assureurNom': 'ASSUREUR FICTIF', 'souscripteurId': 'S1', 'carteExpiration': '2027-12-31'};
      final couvertures = [
        <String, Object?>{'id': 'C1', 'patientId': 'PAT1', 'assureur': 'ASSU', 'souscripteurId': 'S1', 'carteExpiration': '2027-12-31', 'dateDebut': '2026-01-01'}
      ];
      final sous = [
        <String, Object?>{'id': 'S1', 'nom': 'Souscripteur fictif', 'assureur': 'ASSU'}
      ];
      final garanties = [
        <String, Object?>{'id': 'G1', 'souscripteurId': 'S1', 'assureur': 'ASSU', 'categorie': 'medicament', 'libelle': 'Pharmacie', 'taux': 70}
      ];
      expect(stkDroitsPharmacie(patient: null, couvertures: const [], souscripteurs: const [], garanties: const [], jour: jour).couvert, isFalse);
      final particulier = stkDroitsPharmacie(patient: {'id': 'PAT2'}, couvertures: const [], souscripteurs: const [], garanties: const [], jour: jour);
      expect(particulier.motif, startsWith('Particulier'));
      final d = stkDroitsPharmacie(patient: patient, couvertures: couvertures, souscripteurs: sous, garanties: garanties, jour: jour);
      expect(d.couvert, isTrue);
      expect(d.taux, 70);
      expect(d.assureur, 'ASSUREUR FICTIF');
      final sansRegle = stkDroitsPharmacie(patient: patient, couvertures: couvertures, souscripteurs: sous, garanties: [
        {...garanties.first, 'categorie': 'consultation', 'libelle': 'Consultation'}
      ], jour: jour);
      expect(sansRegle.couvert, isFalse);
      expect(sansRegle.taux, isNull, reason: 'non couvert n’est pas « couvert à zéro »');
      final expiree = stkDroitsPharmacie(patient: patient, couvertures: [
        {...couvertures.first, 'carteExpiration': '2026-01-31'}
      ], souscripteurs: sous, garanties: garanties, jour: jour);
      expect(expiree.couvert, isFalse);
      expect(expiree.motif, contains('Carte non valide'));
    });
  });

  group('référentiel produits', () {
    for (final c in liste(v['filtresProduits'])) {
      test('filtre ${c['filtre']}', () {
        final f = carte(c['filtre']);
        String a(String k) => '${f[k] ?? ''}';
        expect([
          for (final p in stkFiltrerProduits(produits, code: a('code'), nom: a('nom'), dci: a('dci'), famille: a('famille'), forme: a('forme'), groupeTaxe: a('groupeTaxe'), statut: a('statut'))) p['id']
        ], c['ids']);
      });
    }
    for (final c in liste(v['seuils'])) {
      test('seuils minimum « ${c['min']} » / maximum « ${c['max']} » → ${c['code']}', () {
        expect(stkRefuserSeuils(c['min'], c['max'], designation: 'Article')?.code, c['code']);
      });
    }
  });

  group('alertes & seuils : propositions', () {
    void verifier(List<StkProposition> props, List<F> attendus) {
      for (final c in attendus) {
        final p = props.where((x) => x.produit['id'] == c['id']).firstOrNull;
        if (c['absent'] == true) {
          expect(p, isNull, reason: '${c['id']} ne doit pas être proposé');
        } else {
          expect(p?.quantite, c['quantite'], reason: 'quantité proposée pour ${c['id']}');
          expect(p?.base, c['base']);
        }
      }
    }

    test('la commande fournisseur remonte au seuil maximum', () => verifier(stkProposerCommande(produits), liste(v['commande'])));
    test('le transfert gros → détail est borné par ce que le magasin détient', () => verifier(stkProposerTransfert(produits), liste(v['transfertPropose'])));
  });

  group('transfert à double validation', () {
    final t = carte(v['transfert']);
    final bon = carte(t['bon']);
    void verifierStocks(List<F> apres, F attendu) => attendu.forEach((id, s) {
          final p = apres.firstWhere((x) => x['id'] == id);
          expect({for (final k in carte(s).keys) k: p[k]}, s, reason: 'stocks de $id');
        });

    test('un bon d’avant la double validation est « réceptionné »', () {
      expect(stkStatutTransfert({'reference': 'TR-00001'}), 'receptionne');
      expect(stkStatutTransfert(bon), 'brouillon');
    });

    test('expédition : le magasin est débité, la pharmacie pas encore', () {
      final e = stkExpedierTransfert(bon: bon, produits: produits, mouvementsExistants: const [], instant: _instant, utilisateur: 'MAGASINIER');
      expect(e.bonPatch['statutTransfert'], 'en_transit');
      final apres = appliquer(produits, e.produits);
      verifierStocks(apres, carte(t['apresExpedition']));
      expect(e.mouvements.every((m) => m['stockType'] == 'gros' && m['type'] == 'transfert'), isTrue);
      final enRoute = [{...bon, ...e.bonPatch}];
      carte(t['enTransit']).forEach((id, q) => expect(stkEnTransit(id, enRoute), q));
    });

    test('réception par une AUTRE personne : la pharmacie est créditée', () {
      final e = stkExpedierTransfert(bon: bon, produits: produits, mouvementsExistants: const [], instant: _instant, utilisateur: 'MAGASINIER');
      final enRoute = {...bon, ...e.bonPatch};
      final expedies = appliquer(produits, e.produits);
      expect(codeRefus(() => stkReceptionnerTransfert(bon: enRoute, produits: expedies, mouvementsExistants: e.mouvements, instant: _instant, utilisateur: 'MAGASINIER')), 'DOUBLE_VALIDATION');
      expect(codeRefus(() => stkReceptionnerTransfert(bon: bon, produits: expedies, mouvementsExistants: e.mouvements, instant: _instant, utilisateur: 'PHARMACIEN')), 'TRANSFERT_NON_EN_TRANSIT');
      final r = stkReceptionnerTransfert(bon: enRoute, produits: expedies, mouvementsExistants: e.mouvements, instant: _instant, utilisateur: 'PHARMACIEN');
      expect(r.bonPatch['statutTransfert'], 'receptionne');
      expect(r.bonPatch['receptionnaire'], 'PHARMACIEN');
      verifierStocks(appliquer(expedies, r.produits), carte(t['apresReception']));
      expect({for (final m in [...e.mouvements, ...r.mouvements]) m['reference']}.length, e.mouvements.length + r.mouvements.length, reason: 'aucune référence de mouvement en double');
      expect(stkEnTransit('P1', [{...enRoute, ...r.bonPatch}]), 0);
    });

    test('RG-03 : une quantité supérieure au disponible est refusée en nommant l’article, rien ne part', () {
      final c = carte(t['tropGrand']);
      try {
        stkExpedierTransfert(bon: {...bon, 'lignes': [
          {'produitId': c['produitId'], 'quantite': c['quantite']}
        ]}, produits: produits, mouvementsExistants: const [], instant: _instant, utilisateur: 'MAGASINIER');
        fail('l’expédition aurait dû être refusée');
      } on StkRefus catch (e) {
        expect(e.code, c['code']);
        expect(e.motif, contains('${c['nomme']}'));
      }
    });

    test('annulation : un brouillon ne déplace rien, un bon en transit restitue le magasin, un bon réceptionné ne s’annule plus', () {
      expect(codeRefus(() => stkAnnulerTransfert(bon: bon, produits: produits, mouvementsExistants: const [], motif: '', instant: _instant, utilisateur: 'A')), 'MOTIF_ANNULATION_ABSENT');
      final brouillon = stkAnnulerTransfert(bon: bon, produits: produits, mouvementsExistants: const [], motif: 'Erreur de saisie', instant: _instant, utilisateur: 'A');
      expect(brouillon.mouvements, isEmpty);
      expect(brouillon.produits, isEmpty);
      final e = stkExpedierTransfert(bon: bon, produits: produits, mouvementsExistants: const [], instant: _instant, utilisateur: 'MAGASINIER');
      final expedies = appliquer(produits, e.produits);
      final a = stkAnnulerTransfert(bon: {...bon, ...e.bonPatch}, produits: expedies, mouvementsExistants: e.mouvements, motif: 'Colis refusé', instant: _instant, utilisateur: 'A');
      verifierStocks(appliquer(expedies, a.produits), carte(t['apresAnnulationEnTransit']));
      expect(codeRefus(() => stkAnnulerTransfert(bon: {...bon, 'statutTransfert': 'receptionne'}, produits: produits, mouvementsExistants: const [], motif: 'x', instant: _instant, utilisateur: 'A')),
          'TRANSFERT_NON_ANNULABLE');
      expect(codeRefus(() => stkExpedierTransfert(bon: {...bon, 'statutTransfert': 'en_transit'}, produits: produits, mouvementsExistants: const [], instant: _instant, utilisateur: 'A')),
          'TRANSFERT_NON_EXPEDIABLE');
    });
  });

  group('déconditionnement boîte → unités', () {
    for (final c in liste(v['deconditionnement'])) {
      test('${c['boites']} boîte(s) de ${c['produitId']} → ${c['code'] ?? '${c['unites']} unité(s)'}', () {
        StkDeconditionnement? r;
        final code = codeRefus(() => r = stkDeconditionner(produit: produit(c['produitId']), boites: c['boites'], mouvementsExistants: const [], instant: _instant, utilisateur: 'A'));
        expect(code, c['code']);
        if (c['code'] == null) {
          expect(r!.unites, c['unites']);
          expect(r!.patch, c['apres']);
          expect(r!.mouvements.map((m) => stkNatureMouvement(m)).toSet(), {'deconditionnement'});
        }
      });
    }
  });

  group('mouvements : nature, journal, consommation', () {
    for (final m in mouvements) {
      test('${m['id']} (${m['type']}, ${m['justificatif']}) → ${m['nature_attendue']}', () => expect(stkNatureMouvement(m), m['nature_attendue']));
    }
    for (final c in liste(v['filtresMouvements'])) {
      test('filtre ${c['filtre']}', () {
        final f = carte(c['filtre']);
        String a(String k) => '${f[k] ?? ''}';
        expect([
          for (final m in stkFiltrerMouvements(mouvements, depot: a('depot'), type: a('type'), nature: a('nature'), produitId: a('produitId'), lot: a('lot'), utilisateur: a('utilisateur'), du: a('du'), au: a('au')))
            m['id']
        ], c['ids']);
      });
    }
    test('les articles les plus consommés (les pertes ne sont pas une consommation)', () {
      expect([for (final x in stkTopConsommes(mouvements, limite: 10)) [x.produitId, x.quantite]], v['top']);
      expect(stkTopConsommes(mouvements, limite: 2).length, 2);
    });
    test('la répartition des sorties, au prix d’achat', () {
      final r = stkRepartitionSorties(mouvements, produits);
      expect({'venteExterne': r.venteExterne, 'dotationInterne': r.dotationInterne, 'pertes': r.pertes}, v['repartition']);
    });
    test('entrées et sorties : le transfert et l’inventaire ne sont ni l’un ni l’autre', () {
      final r = stkEntreesSorties(mouvements);
      expect({'entrees': r.entrees, 'sorties': r.sorties}, v['entreesSorties']);
    });
  });

  group('point du stock à une date', () {
    for (final c in liste(v['stockALaDate'])) {
      test('${c['produitId']} au ${c['date']} (${c['depot'] == '' ? 'tous dépôts' : c['depot']}) : ${c['trace']}', () {
        final r = stkStockALaDate(produit(c['produitId']), mouvements, '${c['date']}', depot: '${c['depot']}');
        expect(r.quantite, c['quantite']);
        expect(r.incertain, c['incertain']);
      });
    }
    test('une régularisation sans sens rend l’article incertain, jamais un chiffre présenté comme sûr', () {
      final r = stkStockALaDate(produit('P1'), [
        {'produitId': 'P1', 'type': 'inventaire', 'quantite': 3, 'stockType': 'gros', 'date': '2026-12-01'}
      ], '2026-11-01');
      expect(r.incertain, isTrue);
    });
    test('le point valorisé au PAMP, nuls masqués, « à valoriser » sans valeur', () {
      final c = carte(v['pointALaDate']);
      final l = stkPointStockALaDate(produits, mouvements, '${c['date']}', masquerNuls: c['masquerNuls'] == true);
      expect([for (final x in l) [x['code'], x['quantite'], x['pamp'], x['valeur']]], c['lignes']);
      final avecNuls = stkPointStockALaDate([{...produit('P4'), 'stock': 0}], const [], jour);
      expect(avecNuls.length, 1);
      expect(stkPointStockALaDate([{...produit('P4'), 'stock': 0}], const [], jour, masquerNuls: true), isEmpty);
    });
  });

  group('inventaire', () {
    test('la feuille de comptage ne porte NI stock théorique NI prix', () {
      final f = stkFeuilleComptage(produits);
      expect(f.length, produits.length);
      for (final l in f) {
        expect(l.keys.toSet(), {'produitId', 'code', 'designation', 'unite', 'emplacement', 'compte'});
        expect(l['compte'], '');
      }
      expect([for (final l in f) l['code']], ['MED-004', 'MED-001', 'CMD-001', 'MED-002'], reason: 'par emplacement (sans emplacement d’abord), puis par désignation');
    });
    test('l’impact comptable : une charge pour les manquants, un produit pour les excédents, sans numéro de compte', () {
      final i = carte(v['inventaire']);
      final r = stkImpactInventaire(carte(i['fiche']));
      expect([for (final x in r) {'sens': x.sens, 'montant': x.montant}], i['impacts']);
      expect(r.every((x) => x.origine == 'ecart_inventaire' && x.piece == 'INV-0009' && !x.toMap().containsKey('compte')), isTrue);
      expect(stkImpactInventaire({'reference': 'INV-1', 'lignes': const []}), isEmpty);
    });
  });

  group('pertes, casses & rebuts', () {
    final p = carte(v['pertes']);
    for (final c in liste(p['controle'])) {
      test('déclaration ${c['v']} → ${c['code']}', () => expect(stkRefuserPerte(carte(c['v']))?.code, c['code']));
    }
    test('le type de mouvement d’un motif, et le motif d’une perte d’avant les motifs', () {
      expect(stkTypeMouvementDeMotif('chaine_froid'), 'perte');
      expect(stkTypeMouvementDeMotif('peremption'), 'peremption');
      expect(stkMotifDePerte({'type': 'casse'}), 'casse');
      expect(stkMotifDePerte({'type': 'perte'}), 'autre');
      expect(stkStatutPerte({'type': 'perte'}), 'validee', reason: 'une perte d’avant la validation a déjà décompté le stock');
    });
    test('validation par une autre personne, puis impact de classe 6 (charge)', () {
      final fiche = carte(p['fiche']);
      expect(stkImpactPerte(fiche, produits), isNull, reason: 'rien à écrire tant que la perte n’est pas validée');
      expect(codeRefus(() => stkValiderPerte(fiche, par: 'AGENT Deux', le: _instant)), 'DOUBLE_VALIDATION');
      expect(codeRefus(() => stkValiderPerte(fiche, par: 'DIRECTION', le: _instant, refuser: true)), 'MOTIF_REFUS_ABSENT');
      final validee = {...fiche, ...stkValiderPerte(fiche, par: 'DIRECTION', le: _instant)};
      expect(codeRefus(() => stkValiderPerte(validee, par: 'DIRECTION', le: _instant)), 'PERTE_DEJA_TRAITEE');
      final i = stkImpactPerte(validee, produits)!;
      expect({'sens': i.sens, 'montant': i.montant, 'motif': i.motif}, p['impact']);
      expect(i.origine, 'perte_stock');
      final refusee = {...fiche, ...stkValiderPerte(fiche, par: 'DIRECTION', le: _instant, refuser: true, motifRefus: 'Constat non signé')};
      expect(stkImpactPerte(refusee, produits), isNull);
    });
  });

  group('dispensation : état de service et bon de retour', () {
    test('à délivrer, partiel, total', () {
      F ord(String paiement, String disp, List<bool> delivrees) => {
            'statutPaiement': paiement,
            'statutDispensation': disp,
            'medicaments': [for (final d in delivrees) {'produitId': 'P1', if (d) 'delivreLe': _instant}]
          };
      expect(stkEtatService(ord('soldee', 'en_attente', [false, false])), 'a_delivrer');
      expect(stkEtatService(ord('soldee', 'partielle', [true, false])), 'partiel');
      expect(stkEtatService(ord('soldee', 'servie', [true, true])), 'total');
      expect(stkEtatService(ord('impayee', 'en_attente', [false])), isNull, reason: 'rien n’est réglé : rien à délivrer');
      expect(stkEtatService({'medicaments': const []}), isNull);
    });
    final r = carte(v['retour']);
    StkRetour retour(List<F> lignes, {Object? motif = 'Traitement arrêté', bool remise = true}) => stkBonRetour(
        dispensation: carte(r['dispensation']),
        lignesRetour: lignes,
        produits: produits,
        retoursExistants: liste(r['dejaRendus']),
        mouvementsExistants: const [],
        motif: motif,
        instant: _instant,
        utilisateur: 'AGENT Deux',
        remiseEnStock: remise);
    test('le retour remet les unités au stock de détail, dans la limite du délivré moins le déjà rendu', () {
      final x = retour(liste(r['lignes']));
      carte(r['apres']).forEach((id, s) {
        final p = appliquer(produits, x.produits).firstWhere((y) => y['id'] == id);
        expect({for (final k in carte(s).keys) k: p[k]}, s);
      });
      expect(x.mouvements.single['type'], 'entree');
      expect(stkNatureMouvement(x.mouvements.single), 'retour_patient');
      expect(x.bon['dispensationReference'], 'DISP-00007');
    });
    test('refus nommés : trop, sans motif, vide ; un produit non réutilisable ne revient pas en rayon', () {
      expect(codeRefus(() => retour(liste(carte(r['trop'])['lignes']))), carte(r['trop'])['code']);
      expect(codeRefus(() => retour(liste(r['lignes']), motif: '')), 'MOTIF_RETOUR_ABSENT');
      expect(codeRefus(() => retour(const [])), 'RETOUR_VIDE');
      final x = retour(liste(r['lignes']), remise: false);
      expect(x.mouvements, isEmpty);
      expect(x.produits, isEmpty);
      expect(x.bon['remiseEnStock'], isFalse);
    });
  });

  group('entrée en stock gros par lot (appelée par les achats)', () {
    test('le PAMP après une entrée', () {
      expect(stkPampApresEntree(produit('P1'), 60, 30), 27, reason: '(140 × 25 + 60 × 30) / 200 = 26,5 → 27');
      expect(stkPampApresEntree(produit('P4'), 10, 400), 400, reason: 'sans coût moyen : le prix de l’entrée');
    });
    test('l’entrée crédite le magasin, crée le lot, écrit le mouvement d’achat', () {
      final e = stkEntreeStockGros(
          produit: produit('P1'), quantite: 60, prixUnitaire: 30, numeroLot: 'LZ', datePeremption: '2028-01-31', justificatif: 'Bon de livraison BL-ESSAI-1', mouvementsExistants: const [], instant: _instant, utilisateur: 'A');
      expect(e.patch, {'stockGros': 160, 'stock': 200, 'cump': 27});
      expect(e.lot['numeroLot'], 'LZ');
      expect(e.lot['quantiteRestante'], 60);
      expect(e.mouvement['stockType'], 'gros');
      expect(stkNatureMouvement(e.mouvement), 'achat');
      expect(e.mouvement['valeur'], 1800);
    });
    test('refus nommés', () {
      String? r({num q = 1, num? pu = 10, Object? lot = 'L', Object? dp = '2028-01-01'}) => codeRefus(() => stkEntreeStockGros(
          produit: produit('P1'), quantite: q, prixUnitaire: pu, numeroLot: lot, datePeremption: dp, justificatif: 'BL', mouvementsExistants: const [], instant: _instant, utilisateur: 'A'));
      expect(r(), isNull);
      expect(r(q: 0), 'QUANTITE_INVALIDE');
      expect(r(pu: null), 'PRIX_ACHAT_ABSENT');
      expect(r(pu: 0), 'PRIX_ACHAT_ABSENT');
      expect(r(lot: ''), 'LOT_ABSENT');
      expect(r(dp: '2026-01-31'), 'LOT_DEJA_PERIME');
      expect(r(dp: ''), isNull, reason: 'un article sans péremption (consommable) entre sans date');
    });
  });

  group('ajout de la Direction : retour d’un client libre (RL-CL-10) et dotation du personnel (M10)', () {
    final bon = <String, Object?>{'id': 'BR1', 'reference': 'BR-ESSAI-1', 'statutRetour': 'a_valider', 'lignes': [
      {'produitId': 'P1', 'produit': 'Paracétamol 500 mg comprimé', 'quantite': 3, 'lot': 'LB', 'nonOuvert': true}
    ]};
    String? refus(F b) => codeRefus(() => stkValiderRetourClientLibre(bon: b, produits: produits, lots: lots, mouvementsExistants: const [], instant: _instant, utilisateur: 'A'));
    test('à la validation seulement, le médicament non ouvert réintègre SON lot au stock de détail', () {
      final r = stkValiderRetourClientLibre(bon: bon, produits: produits, lots: lots, mouvementsExistants: const [], instant: _instant, utilisateur: 'A');
      expect(r.bonPatch['statutRetour'], 'valide');
      expect(r.produits.single.patch, {'stockDetail': 43, 'stock': 143});
      expect(r.lots.single.id, 'L2');
      expect(r.lots.single.patch, {'quantiteRestante': 11});
      final m = r.mouvements.single;
      expect(m['typeLabel'], 'Retour client libre');
      expect(m['horodatage'], _instant);
      expect(m['lot'], 'LB');
      expect(m['stockType'], 'detail');
      expect(stkNatureMouvement(m), 'retour_patient');
    });
    test('refus nommés', () {
      F avec(Map<String, Object?> ligne) => {...bon, 'lignes': [{...(bon['lignes'] as List).first as Map<String, Object?>, ...ligne}]};
      expect(refus({...bon, 'statutRetour': 'valide'}), 'RETOUR_DEJA_TRAITE');
      expect(refus({...bon, 'statutRetour': 'brouillon'}), 'RETOUR_DEJA_TRAITE');
      expect(refus(avec({'nonOuvert': false})), 'MEDICAMENT_OUVERT');
      expect(refus(avec({'lot': ''})), 'LOT_ORIGINE_INCONNU');
      expect(refus(avec({'lot': 'INCONNU'})), 'LOT_ORIGINE_INCONNU');
      expect(refus(avec({'lot': 'LC'})), 'LOT_NON_REINTEGRABLE', reason: 'lot périmé');
      expect(refus(avec({'lot': 'LD'})), 'LOT_NON_REINTEGRABLE', reason: 'lot en quarantaine');
      expect(refus({...bon, 'lignes': const []}), 'RETOUR_VIDE');
    });
    test('la dotation du personnel sort en FEFO, valorisée au PAMP, mouvement « Dotation personnel M10 »', () {
      final r = stkSortieDotationPersonnel(
          lignes: [
            {'produitId': 'P1', 'quantite': 10},
            {'produitId': 'P2', 'quantite': 1}
          ],
          produits: produits,
          lots: lots,
          mouvementsExistants: const [],
          beneficiaire: 'AGENT Essai',
          justificatif: 'Prise en charge du personnel PEC-ESSAI-1',
          instant: _instant,
          utilisateur: 'A');
      expect([for (final m in r.mouvements) [m['produitId'], m['quantite'], m['lot'], m['valeur']]], [
        ['P1', 8, 'LB', 200],
        ['P1', 2, 'LA', 50],
        ['P2', 1, 'LE', 850]
      ], reason: 'P2 au coût moyen (850), pas au prix d’achat (900)');
      expect(r.mouvements.every((m) => m['typeLabel'] == 'Dotation personnel M10' && m['type'] == 'sortie' && m['stockType'] == 'detail'), isTrue);
      expect(r.valeur, 1100);
      expect({for (final p in r.produits) p.id: p.patch['stockDetail']}, {'P1': 30, 'P2': 3});
      expect(codeRefus(() => stkSortieDotationPersonnel(lignes: [{'produitId': 'P2', 'quantite': 9}], produits: produits, lots: lots, mouvementsExistants: const [], beneficiaire: 'X', justificatif: 'J', instant: _instant, utilisateur: 'A')), 'STOCK_INSUFFISANT');
      expect(codeRefus(() => stkSortieDotationPersonnel(lignes: [{'produitId': 'P1', 'quantite': 1}], produits: produits, lots: lots, mouvementsExistants: const [], beneficiaire: 'X', justificatif: '', instant: _instant, utilisateur: 'A')), 'JUSTIFICATIF_ABSENT');
      final sansCout = stkSortieDotationPersonnel(lignes: [{'produitId': 'P4', 'quantite': 1}], produits: produits, lots: lots, mouvementsExistants: const [], beneficiaire: 'X', justificatif: 'J', instant: _instant, utilisateur: 'A');
      expect(sansCout.valeur, isNull, reason: 'à valoriser, jamais zéro');
    });
  });

  group('compléments de la Direction : recette, circuits, volume cédé', () {
    test('RECETTE : un produit réceptionné à 1 200 se cède à 1 200, sans attendre une proposition de prix', () {
      final neuf = <String, Object?>{'id': 'PN', 'designation': 'Article neuf', 'stockGros': 0, 'stockDetail': 0, 'stock': 0};
      final e = stkEntreeStockGros(produit: neuf, quantite: 10, prixUnitaire: 1200, numeroLot: 'L1', datePeremption: '2027-03-31', justificatif: 'BL', mouvementsExistants: const [], instant: _instant, utilisateur: 'A');
      expect(e.pamp, 1200);
      expect(stkPrixAchat({...neuf, ...e.patch}), 1200);
      expect(stkValeurVente({...neuf, ...e.patch}, 1), 1200);
      // Un ancien prix d'achat tenu par la fiche ne retarde rien : le PAMP de la réception l'emporte.
      final ancien = <String, Object?>{'id': 'PA', 'designation': 'Article suivi', 'stockGros': 10, 'stockDetail': 0, 'stock': 10, 'prixAchat': 1000, 'cump': 1000};
      final e2 = stkEntreeStockGros(produit: ancien, quantite: 10, prixUnitaire: 1400, numeroLot: 'L2', datePeremption: '2027-11-30', justificatif: 'BL', mouvementsExistants: const [], instant: _instant, utilisateur: 'A');
      expect(stkPrixAchat({...ancien, ...e2.patch}), 1200, reason: '(10 × 1 000 + 10 × 1 400) / 20');
    });
    test('RECETTE : deux lots 03/2027 et 11/2027 → 03/2027 sort en premier', () {
      final deux = [
        <String, Object?>{'id': 'A', 'produitId': 'PX', 'numeroLot': 'NOV', 'datePeremption': '2027-11-30', 'quantiteRestante': 10},
        <String, Object?>{'id': 'B', 'produitId': 'PX', 'numeroLot': 'MARS', 'datePeremption': '2027-03-31', 'quantiteRestante': 10},
      ];
      expect([for (final p in stkAllouerFefo('PX', 12, deux, jour)) [p.lot?['numeroLot'], p.quantite]], [['MARS', 10], ['NOV', 2]]);
      expect(lotFefo('PX', deux, jour)?['numeroLot'], 'MARS');
    });
    test('le circuit du client : particulier, assuré M9, personnel M10, client libre', () {
      expect(stkCircuitClient(patient: {'id': 'P'}), 'particulier');
      expect(stkCircuitClient(patient: {'id': 'P', 'assureur': 'ASSU'}), 'assure_m9');
      expect(stkCircuitClient(patient: {'id': 'P', 'assureur': 'ASSU', 'personnelId': 'E1'}), 'personnel_m10', reason: 'un agent assuré relève de M10');
      expect(stkCircuitClient(piece: {'clientLibre': true}), 'client_libre');
      expect(stkCircuitClient(), 'client_libre');
      expect(stkLibelleCircuitClient('personnel_m10'), 'Personnel M10');
    });
    test('le volume cédé est valorisé au PAMP ; les pertes n’en sont pas', () {
      final r = stkVolumeCede(mouvements, produits);
      expect({'valeur': r.valeur, 'quantite': r.quantite, 'mouvements': r.mouvements, 'aValoriser': r.aValoriser}, {'valeur': 3700, 'quantite': 41, 'mouvements': 3, 'aValoriser': 0}, reason: '30 × 25 + 3 × 850 + 8 × 50');
    });
    test('les totaux du suivi des ventes : volume brut (PAMP), part assureur, part assuré, pris en charge M10 ; filtre par circuit', () {
      final lignes = [
        <String, Object?>{'produitId': 'P1', 'quantite': 30, 'partAssureur': 525, 'partPatient': 225, '_circuit': 'assure_m9'},
        <String, Object?>{'produitId': 'P2', 'quantite': 1, 'partPersonnel': 850, 'partPatient': 0, '_circuit': 'personnel_m10'},
        <String, Object?>{'produitId': 'P4', 'quantite': 1, 'partPatient': 400, '_circuit': 'particulier'},
      ];
      final t = stkTotauxSuiviVentes(lignes, produits);
      expect({'brut': t.volumeBrut, 'ass': t.partAssureur, 'pat': t.partAssure, 'm10': t.prisEnChargeM10, 'sansCout': t.sansCout}, {'brut': 1600, 'ass': 525, 'pat': 625, 'm10': 850, 'sansCout': 1});
      final m10 = stkTotauxSuiviVentes(lignes, produits, circuit: 'personnel_m10');
      expect({'brut': m10.volumeBrut, 'm10': m10.prisEnChargeM10, 'lignes': m10.lignes}, {'brut': 850, 'm10': 850, 'lignes': 1});
    });
  });

  group('étiquetage, suivi des ventes, import', () {
    test('l’adresse d’un emplacement : allée, étagère, bac', () {
      expect(stkAdresseEmplacement({'allee': 'B', 'etagere': '3', 'bac': '12'}), 'Allée B · Étagère 3 · Bac 12');
      expect(stkAdresseEmplacement({'allee': 'B'}), 'Allée B');
      expect(stkAdresseEmplacement({'code': 'A1'}), '');
    });
    test('la planche de codes-barres : le code-barres, à défaut le code article ; jamais un code inventé', () {
      final r = stkPlancheCodesBarres([...produits, {'id': 'P9', 'designation': 'Sans code'}]);
      expect([for (final e in r.etiquettes) e.code], ['6130000000017', 'MED-002', 'CMD-001', 'MED-004']);
      expect([for (final p in r.sansCode) p['id']], ['P9']);
    });
    test('le suivi des ventes : chiffre d’affaires, parts, coût d’achat — et aucune marge', () {
      final s = carte(v['suiviVentes']);
      final r = stkSuiviVentes(liste(s['lignes']), produits);
      expect({'chiffreAffaires': r.chiffreAffaires, 'partAssureur': r.partAssureur, 'partAssure': r.partAssure, 'coutAchat': r.coutAchat, 'lignes': r.lignes, 'sansCout': r.sansCout}, s['attendu']);
      final ca = stkChiffreAffairesPharmacie([...liste(s['lignes']), {'produitId': 'P4', 'montant': null}]);
      expect(ca.montant, 2050);
      expect(ca.aValoriser, 1);
    });
    test('le contrôle d’un import : doublons, dates, quantités', () {
      final i = carte(v['import']);
      final r = stkControlerImport(liste(i['lignes']), produitsExistants: produits, jour: jour);
      expect([for (final a in r) [a.ligne, a.code]], i['anomalies']);
      expect(stkControlerImport([
        {'code': 'NEW-009', 'quantite': 1, 'datePeremption': '2028-01-01'}
      ], produitsExistants: produits, jour: jour), isEmpty);
    });
  });
}
