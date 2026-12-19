// LOT 2 DES ÉCRANS (Direction, 08/12/2026 ; RD-L2-01 à 12) : logistique, comptabilité, assurances, événements indésirables. Vecteurs : `test/vecteurs/lot3_ecrans.json`.
// Chaque refus se nomme (code, motif, geste) ; « non calculable » est null, jamais zéro.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

import 'aide_vecteurs.dart';

Map<String, Object?> _m(Object? v) => (v as Map).cast<String, Object?>();
List<String> _s(Object? v) => [for (final x in (v as List? ?? const [])) '$x'];

void verifier(RefusHosMat? r, Object? code, String raison) {
  expect(r?.code, code, reason: raison);
  if (r != null) {
    expect(r.motif, isNotEmpty, reason: '$raison : motif');
    expect(r.geste, isNotEmpty, reason: '$raison : geste');
  }
}

RapprochementMecefCompta rmc(num fv, num enc) => RapprochementMecefCompta(
    totalFacturesNormalisees: fv,
    totalAvoirsNormalises: 0,
    creditsPatients: 0,
    partsAssureursNonConstatees: 0,
    creancesCompagnies: 0,
    pertesConstatees: 0,
    encaissementsComptabilises: enc,
    encaissementsHorsVentes: 0,
    facturesNormalisees: 1,
    avoirsNormalises: 0);

void main() {
  final v = lireVecteurs('lot3_ecrans');
  final jour = '${v['jour']}';

  group('retours fournisseurs', () {
    final r = _m(v['retours']);
    final produit = _m(r['produit']);
    for (final c in liste(r['refusSaisie'])) {
      test('saisie : ${c['nom']}', () {
        verifier(
            rtfRefusSaisie(
                fournisseur: '${c['fournisseur']}', motif: '${c['motif']}', produit: c['sansProduit'] == true ? null : produit, lot: _m(r['${c['lot']}']), quantite: c['quantite']),
            c['code'],
            '${c['nom']}');
      });
    }
    test('l’expédition sort du magasin et du lot, au coût moyen ; refus nommés', () {
      final s = _m(r['sortie']);
      final x = rtfSortieStock(_m(s['retour']), produit: produit, lot: _m(r['lot']), date: jour, utilisateur: 'Agent essai', reference: 'M-ESSAI');
      expect(x.refus, isNull);
      expect(x.produitPatch['stock'], s['stock']);
      expect(x.produitPatch['stockGros'], s['stockGros']);
      expect(x.lotPatch['quantiteRestante'], s['lotReste']);
      expect(x.mouvement['valeur'], s['valeur']);
      expect(x.mouvement['sens'], 'sortie');
      expect(x.mouvement['lot'], 'A1');
      for (final c in liste(r['sortieRefus'])) {
        verifier(rtfSortieStock(_m(c['retour']), produit: produit, lot: _m(r['lot']), date: jour, utilisateur: 'Agent essai', reference: 'M-ESSAI').refus, c['code'], '${c['nom']}');
      }
    });
    test('états, valeur à recouvrer, avoir et clôture', () {
      for (final c in liste(r['etats'])) {
        expect(rtfEtat(_m(c['retour'])), c['etat']);
      }
      final a = _m(r['aRecouvrer']);
      expect(rtfValeurARecouvrer(liste(a['retours'])), a['valeur']);
      for (final c in liste(r['refusAvoir'])) {
        verifier(rtfRefusAvoir(_m(c['retour']), reference: '${c['reference']}', montant: c['montant']), c['code'], '${c['nom']}');
      }
      for (final c in liste(r['refusClore'])) {
        verifier(rtfRefusClore(_m(c['retour'])), c['code'], 'clore');
      }
    });
  });

  group('demandes des services (dotations lues)', () {
    final d = _m(v['demandes']);
    test('l’état lu de la dotation et du visa', () {
      for (final c in liste(d['etats'])) {
        expect(demEtat(_m(c['dotation']), liste(d['dispensations']), visaActif: c['visa'] == true), c['etat'], reason: '${c['dotation']}');
      }
    });
    test('viser, délivrer, réceptionner : refus nommés', () {
      for (final c in liste(d['refusViser'])) {
        verifier(demRefusViser(_m(c['dotation']), '${c['etat']}'), c['code'], 'viser ${c['etat']}');
      }
      _m(d['refusDelivrer']).forEach((etat, code) => verifier(demRefusDelivrer(etat), code, 'délivrer $etat'));
      _m(d['refusReceptionner']).forEach((etat, code) => verifier(demRefusReceptionner(etat), code, 'réceptionner $etat'));
    });
    // K7 (Direction, 09/12/2026) : le visa d'une demande s'active quand un chef est nommé pour SON service ; sans chef, rien n'est « à viser » ni bloqué.
    final vr = _m(d['visaRequis']);
    for (final c in liste(vr['cas'])) {
      test('K7 : ${c['nom']}', () {
        final dot = _m(c['dotation']);
        final requis = demVisaRequis(dot, date: '${vr['date']}', services: liste(vr['services']), personnel: liste(vr['personnel']), postes: liste(vr['postes']));
        expect(requis, c['requis']);
        final etat = demEtat(dot, const [], visaActif: requis);
        expect(etat, c['etat']);
        if (!requis) expect(demRefusDelivrer(etat), isNull, reason: 'sans chef nommé, la délivrance n’est jamais bloquée');
      });
    }
  });

  group('kits d’urgence', () {
    final k = _m(v['kits']);
    final comp = liste(k['composition']);
    test('état et retard du contrôle', () {
      for (final c in liste(k['etats'])) {
        final kit = _m(c['kit']);
        expect(kitEtat(kit), c['etat'], reason: '$kit');
        expect(kitEnRetard(kit, jour: jour, delaiJours: k['delai'] as int), c['retard'], reason: '$kit');
      }
    });
    for (final c in liste(k['refusKit'])) {
      test('kit : ${c['code'] ?? 'accepté'}', () {
        verifier(kitRefusKit(nom: '${c['nom']}', lieu: '${c['lieu']}', composition: c['composition'] == 'ok' ? comp : liste(c['composition'])), c['code'], '${c['code']}');
      });
    }
    test('contrôler : un manquant hors composition est refusé ; le contrôle porte la quantité de la composition', () {
      final kit = {'composition': comp};
      verifier(kitControler(kit, manquants: ['P3'], date: jour, par: 'Agent essai').refus, 'KIT_MANQUANT_HORS_COMPOSITION', 'hors composition');
      final x = kitControler(kit, manquants: ['P2'], date: jour, par: 'Agent essai');
      expect(x.refus, isNull);
      expect((x.controle['manquants'] as List).single, {'produitId': 'P2', 'produit': 'Article deux', 'quantite': 1});
    });
    test('réassort : les manquants du dernier contrôle ; refus nommés', () {
      final r = _m(k['reassort']);
      expect(kitLignesReassort(_m(r['kit'])), liste(r['lignes']));
      for (final c in liste(k['refusReassortir'])) {
        verifier(kitRefusReassortir(_m(c['kit'])), c['code'], '${c['kit']}');
      }
    });
  });

  group('rappels de lots', () {
    final r = _m(v['rappels']);
    final lots = liste(r['lots']);
    for (final c in liste(r['cas'])) {
      test('rappel : ${c['nom']}', () {
        final x = _m(c['rappel']);
        expect([for (final l in ralLotsVises(x, lots)) l['id']], _s(c['vises']));
        expect(ralEtat(x, lots), c['etat']);
        expect(ralUnitesBloquees(x, lots), c['unites']);
        verifier(ralRefusBloquer(x, lots), c['bloquer'], 'bloquer');
        verifier(ralRefusRetirer(x, lots), c['retirer'], 'retirer');
        verifier(ralRefusClore(x, lots, conclusion: 'Constat écrit'), c['clore'], 'clore');
      });
    }
    test('clore sans conclusion est refusé', () => verifier(ralRefusClore({'produitId': 'P1', 'lots': 'Z9'}, lots, conclusion: ''), 'RAPPEL_CONCLUSION_REQUISE', 'conclusion'));
    for (final c in liste(r['refusSaisie'])) {
      test('déclaration : ${c['code'] ?? 'acceptée'}', () => verifier(ralRefusSaisie(_m(c['rappel']), jour: jour), c['code'], '${c['code']}'));
    }
    test('les bénéficiaires : dispensations non archivées du produit et d’un lot rappelé', () {
      final b = _m(r['beneficiaires']);
      expect([for (final x in ralBeneficiaires(_m(b['rappel']), liste(b['dispensations']))) x['reference']], _s(b['references']));
    });
  });

  group('compta : rapprochement MECeF', () {
    final c = _m(v['compta']);
    test('le type d’écart', () {
      for (final x in liste(c['typesEcart'])) {
        expect(rmcTypeEcart(rmc(x['fv'] as num, x['enc'] as num)), x['type']);
      }
    });
    test('mois par mois : les pièces et écritures datées du mois', () {
      final r = _m(c['rapprochementMois']);
      expect(rmcMois(factures: liste(r['factures']), ecritures: liste(r['ecritures'])), _s(r['mois']));
      _m(r['ecarts']).forEach((mois, ecart) {
        expect(rmcDuMois(mois, factures: liste(r['factures']), avoirs: const [], ecritures: liste(r['ecritures'])).ecart, ecart, reason: mois);
      });
    });
    // Passe d'intégration (09/12/2026) : le compte d'AIB subi DÉCIDÉ est 449200 (VC-15) ; la graine du code l'est aussi depuis la régénération du jeu (RD-N70), l'ancienne graine 4492 reste lue. Le rapprochement
    // lit les deux, et les comptes de chaque version des paramètres de l'AIB : aucune écriture émise n'est réécrite.
    test('les comptes d’AIB du rapprochement : graine, compte décidé 449200 et comptes de chaque version des paramètres', () {
      final l = rmcComptesAibDe(const [
        {'rubrique': 'comptes', 'compteAibSubi': '4491', 'compteAibRetenu': '447100'},
        {'rubrique': 'base', 'base': 'ht'},
      ]);
      expect(l, containsAll([cpdCompteAibSubi, cpdCompteAibRetenu, '4492', '4491', '447100']));
      expect(cpdCompteAibSubiDecide, '449200');
      // Une écriture d'AIB subi au compte décidé compte comme encaissement de la pièce rattachée (ici une pièce de compagnie), comme à la graine.
      for (final compte in ['449200', cpdCompteAibSubi]) {
        final e = [
          {'date': '2026-12-02', 'compte': '521100', 'debit': 950, 'credit': 0, 'pieceId': 'FM1', 'statut': 'validee'},
          {'date': '2026-12-02', 'compte': compte, 'debit': 50, 'credit': 0, 'pieceId': 'FM1', 'statut': 'validee'},
        ];
        final avec = rmcDuMois('2026-12', factures: const [], avoirs: const [], ecritures: e, piecesCompagnies: const ['FM1'], comptesAib: rmcComptesAibDe(const []));
        final sans = rmcDuMois('2026-12', factures: const [], avoirs: const [], ecritures: e, piecesCompagnies: const ['FM1'], comptesAib: const []);
        expect(avec.encaissementsComptabilises - sans.encaissementsComptabilises, 50, reason: compte);
      }
    });
    test('justifier : la plus récente non archivée ; refus nommés', () {
      expect(rmcJustification('2026-11', liste(c['justifications']))?['texte'], c['justificationEnVigueur']);
      verifier(rmcRefusJustifier(rmc(1000, 1000), 'Une cause bien écrite'), 'RAPPROCHEMENT_CONCORDANT', 'concorde');
      verifier(rmcRefusJustifier(rmc(1000, 800), 'court'), 'JUSTIFICATION_REQUISE', 'court');
      verifier(rmcRefusJustifier(rmc(1000, 800), 'Encaissement du 30 passé le 1er'), null, 'justifié');
    });
  });

  group('compta : comptes de tiers', () {
    final c = _m(v['compta']);
    final ref = CpaComptesSyscohada.enVigueur();
    test('le type de tiers d’un compte (référentiel en vigueur, puis classe OHADA)', () {
      _m(c['typesTiers']).forEach((compte, type) => expect(ctTypeDe(compte, ref), type, reason: compte));
    });
    test('les lignes, l’échéance et les soldes (solde, non lettré, échu)', () {
      final t = _m(c['tiers']);
      final l = ctLignes(liste(t['ecritures']), jour: jour, delaiJours: t['delai'] as int, comptes: ref);
      expect([for (final x in l) x['id']], _s(t['ids']));
      expect([for (final x in l) if (x['echu'] == 'oui') x['id']], _s(t['echus']));
      final s = ctSoldes(l);
      expect(s.solde, t['solde']);
      expect(s.nonLettre, t['nonLettre']);
      expect(s.echu, t['echu']);
      final e = _m(c['echeance']);
      expect(ctEcheance({'date': e['date']}, e['delai'] as int), e['attendu']);
    });
  });

  group('compta : clôture mensuelle', () {
    final c = _m(v['compta']);
    final clotures = liste(c['clotures']);
    for (final x in liste(c['controles'])) {
      test('contrôles : ${x['nom']}', () {
        final r = cmControles('2026-11',
            ecritures: liste(x['ecritures']), rapprochement: x['concorde'] == true ? rmc(1, 1) : rmc(1000, 800), justification: x['justifie'] == true ? {'texte': 'Écart expliqué'} : null);
        expect([for (final k in r) k.ok], x['ok']);
        expect([for (final k in r) k.detail.isNotEmpty], everyElement(isTrue));
      });
    }
    test('l’état d’un mois', () => _m(c['etatsMois']).forEach((mois, etat) => expect(cmEtat(mois, clotures), etat, reason: mois)));
    for (final x in liste(c['refusCloturer'])) {
      test('clôturer ${x['mois']} : ${x['code'] ?? 'permis'}', () {
        final ctl = cmControles('${x['mois']}', ecritures: const [], rapprochement: x['echec'] == true ? rmc(1000, 800) : rmc(1, 1));
        verifier(cmRefusCloturer('${x['mois']}', jour: jour, clotures: clotures, controles: ctl), x['code'], '${x['mois']}');
      });
    }
    for (final x in liste(c['refusRouvrir'])) {
      test('rouvrir ${x['mois']} : ${x['code'] ?? 'permis'}', () => verifier(cmRefusRouvrir('${x['mois']}', clotures: clotures, motif: '${x['motif']}'), x['code'], '${x['mois']}'));
    }
    for (final x in liste(c['garde'])) {
      test('garde des écritures : ${x['nom']}', () {
        final r = cmGardeEcriture('${x['op']}', _m(x['fiche']), x['avant'] == null ? null : _m(x['avant']), clotures);
        if (x['refus'] == true) {
          expect(r, startsWith('MOIS_CLOS'));
          expect(r, contains('Geste'));
        } else {
          expect(r, isNull);
        }
      });
    }
  });

  group('compta : export comptable', () {
    final e = _m(_m(v['compta'])['export']);
    test('les écritures de la période et du journal, triées, archivées exclues', () {
      for (final x in liste(e['cas'])) {
        expect([for (final l in exEcritures(liste(e['ecritures']), du: '${x['du']}', au: '${x['au']}', journal: '${x['journal']}')) l['id']], _s(x['ids']), reason: '$x');
      }
    });
    test('refus nommés, nom du fichier, contenu FEC', () {
      for (final x in liste(e['refus'])) {
        verifier(exRefus(format: '${x['format']}', du: '${x['du']}', au: '${x['au']}', nbEcritures: x['n'] as int), x['code'], '$x');
      }
      final n = _m(e['nom']);
      expect(exNomFichier('${n['format']}', du: '${n['du']}', au: '${n['au']}', journal: '${n['journal']}'), n['attendu']);
      final l = exEcritures(liste(e['ecritures']), du: '2026-11-01', au: '2026-11-30');
      expect(exContenu(exFec, l).split('\n').first, startsWith(cpaColonnesFec.first));
      expect(exContenu(exFec, l), exContenu(exFec, l), reason: 'télécharger à nouveau : le même fichier');
      expect(exContenu(exSage, l), isNotEmpty);
      expect(exContenu(exArchive, l), isNotEmpty);
    });
    test('11/12/2026 : étendue des écritures, période proposée, refus qui dit où sont les écritures', () {
      final ecr = liste(e['ecritures']);
      for (final x in liste(e['etendue'])) {
        final et = exEtendue(ecr, journal: '${x['journal']}');
        expect(et?.du, x['du'], reason: '$x');
        expect(et?.au, x['au'], reason: '$x');
        expect(et?.nombre ?? 0, x['nombre'], reason: '$x');
        final d = exPeriodeDernieres(ecr, journal: '${x['journal']}');
        expect(d?.du, x['dernieresDu'], reason: '$x');
        expect(d?.au, x['dernieresAu'], reason: '$x');
      }
      for (final x in liste(e['periodeParDefaut'])) {
        final p = exPeriodeParDefaut(x['vide'] == true ? const [] : ecr, aujourdhui: DateTime.parse('${x['aujourdhui']}'));
        expect((p.du, p.au), ('${x['du']}', '${x['au']}'), reason: '${x['nom']}');
      }
      for (final x in liste(e['refusDetaille'])) {
        final source = x['vide'] == true ? const <Map<String, Object?>>[] : ecr;
        final n = exEcritures(source, du: '${x['du']}', au: '${x['au']}', journal: '${x['journal']}').length;
        final r = exRefus(format: exFec, du: '${x['du']}', au: '${x['au']}', nbEcritures: n, ecritures: source, journal: '${x['journal']}');
        expect(r?.code, x['code'], reason: '$x');
        expect(r!.motif, contains('${x['motifContient']}'), reason: '$x');
        expect(r.geste, contains('${x['gesteContient']}'), reason: '$x');
      }
    });
  });

  group('assurances', () {
    final a = _m(v['assurances']);
    test('accords préalables : échéance proche, échu', () {
      for (final x in liste(a['accords'])) {
        final b = _m(x['bon']);
        expect(apEcheanceProche(b, const [], jour: jour, delaiJours: a['delaiProche'] as int), x['proche'], reason: '${b['id']}');
        expect(apEchu(b, jour: jour), x['echu'], reason: '${b['id']}');
      }
    });
    test('renouveler, joindre la réponse : refus nommés ; le renouvellement cite l’ancien accord', () {
      for (final x in liste(a['refusRenouveler'])) {
        verifier(apRefusRenouveler(_m(x['bon']), const [], liste(x['bons'])), x['code'], '$x');
      }
      expect(apSaisieRenouvellement({'id': 'B1', 'assureur': 'CIE-ESSAI-A', 'patientId': 'P1', 'objet': 'Séances'})['renouvelleDe'], 'B1');
      verifier(apRefusJoindre(''), 'ACCORD_REPONSE_REFERENCE', 'joindre');
      verifier(apRefusJoindre('Courrier 12'), null, 'joindre');
    });
    test('statistiques : une ligne par facture assurée ; indicateurs ; non calculable = null', () {
      final s = _m(a['stats']);
      final l = assStatsLignes(factures: liste(s['factures']), meres: liste(s['meres']), ouvertes: liste(s['ouvertes']));
      final attendu = liste(s['lignes']);
      expect(l.length, attendu.length);
      for (var i = 0; i < l.length; i++) {
        for (final k in attendu[i].keys) {
          expect(l[i][k], attendu[i][k], reason: '${attendu[i]['numero']}.$k');
        }
      }
      final k = assStatsKpis(l), ka = _m(s['kpis']);
      expect([k.ca, k.tauxRejet, k.delaiMoyen, k.echues], [ka['ca'], ka['tauxRejet'], ka['delaiMoyen'], ka['echues']]);
      final k2 = assStatsKpis([l[1]]), kb = _m(s['kpisSansReleve']);
      expect([k2.ca, k2.tauxRejet, k2.delaiMoyen, k2.echues], [kb['ca'], kb['tauxRejet'], kb['delaiMoyen'], kb['echues']]);
    });
    test('statistiques : le « Service » est le service de soins des lignes (lecteur des factures), jamais la nature de la pièce', () {
      final s = _m(a['stats']);
      final lecteur = LecteurFactures(ReferentielsFactures(consultations: liste(s['consultations'])));
      final l = assStatsLignes(factures: liste(s['factures']), meres: liste(s['meres']), servicesDe: lecteur.servicesDeFacture);
      final attendu = _m(s['servicesAvecReferentiels']);
      expect({for (final x in l) '${x['numero']}': x['services']}, attendu);
      expect(l.every((x) => x['service'] != 'Maternité'), isTrue);
    });
  });

  group('événements indésirables', () {
    final e = _m(v['evenements']);
    test('l’état lu des dates', () {
      for (final x in liste(e['etats'])) {
        expect(eiEtat(_m(x['ei'])), x['etat']);
      }
    });
    test('déclarer, analyser, agir, clore : refus nommés', () {
      for (final x in liste(e['refusDeclaration'])) {
        verifier(eiRefusDeclaration(_m(x['ei']), jour: jour), x['code'], '${x['code']}');
      }
      for (final x in liste(e['refusAnalyser'])) {
        verifier(eiRefusAnalyser(_m(x['ei']), '${x['texte']}'), x['code'], '${x['code']}');
      }
      for (final x in liste(e['refusAction'])) {
        verifier(eiRefusAction(_m(x['ei']), action: '${x['action']}', responsable: '${x['responsable']}', echeance: '${x['echeance']}', jour: jour), x['code'], '${x['code']}');
      }
      for (final x in liste(e['refusClore'])) {
        verifier(eiRefusClore(_m(x['ei']), '${x['conclusion']}'), x['code'], '${x['code']}');
      }
    });
    test('les gravités « graves » se lisent du réglage', () {
      final g = _m(e['graves']);
      final codes = eiGravitesGravesDe(g['reglage']);
      expect(codes, _s(g['codes']));
      expect(eiEstGrave(_m(g['grave']), codes), isTrue);
      expect(eiEstGrave(_m(g['pasGrave']), codes), isFalse);
    });
  });

  // ADAPTÉ (décisions L1 et M du 09/12) : adoptés « à contresigner » ; la composition des kits est désormais semée (`kits_composition_test`).
  test('les paramètres du lot : définis, datés, adoptés « à contresigner » par le professionnel nommé ; listes semées', () {
    for (final cle in [cleRtfMotifs, cleDemUrgences, cleKitLieux, cleKitControleJours, cleRalSources, cleCtEcheanceJours, cleApEcheanceProcheJours, cleEiTypes, cleEiGravites, cleEiGravitesGraves]) {
      final d = definitionDeParametre(cle);
      expect(d, isNotNull, reason: cle);
      // ADAPTÉ (décision du 09/12, L1) : valeurs ADOPTÉES par la Direction, « à contresigner » par le professionnel nommé (elles étaient « à valider »).
      // ADAPTÉ (RD-N77) : la date d'adoption est une donnée de la version (`adopteLe`), jamais écrite dans la source.
      expect(d!.source, contains('Adopté par la Direction, à contresigner par'), reason: cle);
      // ADAPTÉ (10/12/2026) : la définition porte la MARQUE d'adoption ; la date est celle de l'installation, écrite dans la version 0 au semis (ici, une installation d'essai).
      expect(d.adopteLe, adopteALInstallation, reason: cle);
      expect(mentionAContresigner(d.source), isTrue, reason: cle);
      expect(professionnelsNommes(d.source), isNotEmpty, reason: cle);
    }
    for (final cle in [cleRtfMotifs, cleDemUrgences, cleRalSources, cleEiTypes, cleEiGravites]) {
      expect(ListesReference.entrees(cle), isNotEmpty, reason: cle);
    }
  });

  test('les gestes du lot : réservés, l’administrateur les détient d’origine ; le visa des demandes réutilise « viser_service »', () {
    final d = DroitsGestes(fiches: const []);
    for (final g in [gesteComptaLettrer, gesteComptaMoisCloturer, gesteComptaMoisRouvrir, gesteAccordPrealableDecider, gesteRappelLotBloquer, gesteRappelLotBeneficiaires, gesteEiClore]) {
      expect(gesteReserve(g), isNotNull, reason: g);
      expect(d.peut('admin', g), isTrue, reason: g);
      expect(d.peut('caissier', g), isFalse, reason: g);
    }
    expect(d.peut('responsable_assurance', gesteAccordPrealableDecider), isTrue);
    // ADAPTÉ (décision du 09/12/2026, K6) : rouvrir un mois clos = Direction, administrateur ET comptable (motif obligatoire).
    for (final r in ['direction', 'admin', 'comptable']) {
      expect(d.peut(r, gesteComptaMoisRouvrir), isTrue, reason: 'K6 : $r rouvre un mois clos');
    }
    expect(d.peut('aide_comptable', gesteComptaMoisRouvrir), isFalse);
    // K8 (décision du 09/12/2026) : accorder ou refuser un accord préalable = Responsable Assurance, administrateur, Direction ET comptable ; ni le caissier ni
    // l'aide-comptable d'origine (la fiche de rôle peut le leur accorder).
    for (final r in ['responsable_assurance', 'admin', 'direction', 'comptable']) {
      expect(d.peut(r, gesteAccordPrealableDecider), isTrue, reason: 'K8 : $r');
    }
    for (final r in ['caissier', 'aide_comptable']) {
      expect(d.peut(r, gesteAccordPrealableDecider), isFalse, reason: 'K8 : $r');
    }
    expect(DroitsGestes(fiches: const [
      {'role': 'aide_comptable', 'droitsGestes': {gesteAccordPrealableDecider: true}}
    ]).peut('aide_comptable', gesteAccordPrealableDecider), isTrue, reason: 'K8 : la fiche de rôle peut l’accorder');
    // K3 (décision du 09/12/2026) : « transmise » = le directeur médical ET les médecins.
    expect(gesteReserve(gesteMdoTransmettre)!.rolesDefaut, unorderedEquals(['dm', 'medecin']));
    // K5 (décision du 09/12/2026) : lettrer et dé-lettrer exigent le geste dans TOUS les écrans ; la fiche de rôle peut l'accorder (ex. l'aide-comptable).
    expect(d.peut('aide_comptable', gesteComptaLettrer), isFalse);
    expect(DroitsGestes(fiches: const [
      {'role': 'aide_comptable', 'droitsGestes': {gesteComptaLettrer: true}}
    ]).peut('aide_comptable', gesteComptaLettrer), isTrue, reason: 'K5 : la fiche de rôle peut l’accorder');
  });
}
