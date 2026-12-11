import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/service_parametres.dart';
import 'package:sigh_poste/donnees/facture_compagnie_poste.dart';
import 'package:sigh_poste/donnees/gestes_magasin.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/m9/compagnies.dart';

import 'aide_polices.dart';
import 'm9_aide.dart';

/// M9, DEUXIÈME VAGUE (Direction, 06/12/2026) : tableau de bord du tiers-payant et ses alertes, fiche complète de la compagnie (IFU enfin écrit), suspension d'une couverture, bons de prise
/// en charge, factures du mois avec bons et tickets, extrait de compte, règlement global, recours porté par un fichier, file et journal des relances, réglages du recouvrement.
/// Les règles sont rejouées sur leurs vecteurs (`packages/domaine/test/ass_suivi_test.dart`) ; ici, les écrans et la couche d'écriture, sur le jeu de démonstration.
void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  double solde(Iterable<Map<String, Object?>> l) => l.fold(0.0, (a, e) => a + (e['debit'] as num) - (e['credit'] as num));
  List<Map<String, Object?>> aRegler(Magasin m, String code) => assRelevesARegler(m.collection('facturesMere').actives, code);
  /// Une compagnie avec DEUX relevés à régler : le jeu n'en porte qu'un par compagnie, un second (plus récent, fictif) est ajouté à celle du premier relevé ouvert.
  String compagnieAvecDeuxReleves(Magasin m) {
    final premier = m.collection('facturesMere').actives.firstWhere((x) => x['etat'] == 'transmise' && assResteARecouvrer(x) > 0);
    m.collection('facturesMere').inserer({
      'numero': 'FM-2026-9001',
      'compagnieCode': premier['compagnieCode'],
      'compagnie': premier['compagnie'],
      'periode': 'mois',
      'periodeLabel': 'Mensuelle',
      'debut': '2026-10-01',
      'fin': '2026-10-31',
      'dateEmission': '2026-11-05',
      'nbFactures': 0,
      'montantReclame': 40000,
      'piecesFilles': <Object?>[],
      'etat': 'transmise',
      'statut': 'actif',
    }, prefixe: 'FM');
    final code = '${premier['compagnieCode']}';
    expect(aRegler(m, code).length, 2);
    return code;
  }

  group('tableau de bord', () {
    cas('la rangée du tiers-payant, les graphiques et les alertes', (t) async {
      final m = magasin();
      await ouvrir(t, m, 'm9-dashboard');
      final fa = assFacturesAssurance(m.collection('factures').actives);
      for (final l in ['Chiffre d’affaires tiers-payant', 'Part assureur', 'Part assuré encaissée', 'Créances échues', 'Taux de rejet', 'Créances ouvertes par compagnie', 'Encaissements et rejets par mois', 'Chiffre d’affaires tiers-payant par service']) {
        expect(find.text(l), findsWidgets, reason: l);
      }
      expect(kpis(t).sublist(8, 11), [sp(money(assSomme(fa, 'montantTTC'))), sp(money(assSomme(fa, 'partAssurance'))), sp(money(assPartAssureEncaissee(fa)))]);
      expect(kpis(t)[8], '2 265 550 FCFA');
      // Aucun relevé du jeu n'est lettré : le taux de rejet n'a de base que les relevés soldés, sans rejet.
      // Quatre cartes au plus (Direction, 07/12/2026) : le taux de rejet se lit dans la ligne de synthèse.
      expect(t.widgetList<SyntheseSigh>(find.byType(SyntheseSigh)).expand((s) => s.elements).firstWhere((e) => e.$1 == 'Taux de rejet').$2, isNot('Non calculable'));
      expect(find.byKey(const Key('alerte:bons')), findsNothing);
      // Un bon en attente d'accord : l'alerte paraît.
      m.collection(assColBons).inserer({'numeroBon': 'B-1', 'assureur': 'NSIA', 'patientId': 'P', 'patient': 'Essai', 'statutBon': 'en_attente', 'statut': 'actif'}, prefixe: 'BPC');
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('alerte:bons')), findsOneWidget);
      expect(find.textContaining('1 prise(s) en charge en attente'), findsOneWidget);
    });
  });

  group('compagnies', () {
    cas('l’IFU saisi est ÉCRIT (bug corrigé), avec le RCCM, le délai de paiement et le plafond ; un champ vide reste vide', (t) async {
      final m = magasin();
      await ouvrir(t, m, 'm9-compagnies');
      await toucher(t, find.text('Nouveau'));
      await saisir(t, 'code', 'TST');
      await saisir(t, 'nom', 'COMPAGNIE DE TEST');
      await saisir(t, 'ifu', '3 2026 0000 0001');
      await saisir(t, 'rccm', 'RB/PKO/26 B 0001');
      await saisir(t, 'delaiPaiementJours', '45');
      await toucher(t, find.widgetWithText(BoutonSigh, 'Créer'));
      final c = m.collection('assureurs').actives.firstWhere((x) => x['code'] == 'TST');
      expect([c['ifu'], c['rccm'], c['delaiPaiementJours'], c['plafondGlobal'], c['modeFacturation']], ['3202600000001', 'RB/PKO/26 B 0001', 45, null, '']);
      expect(assDelaiPaiement(c), 45);
    });

    test('l’aide de l’IFU ne dit plus « exigé pour normaliser »', () {
      final aide = champsCompagnie.firstWhere((x) => x.nom == 'ifu').aide ?? '';
      expect(aide, isNot(contains('Exigé')));
      // Décision du 08/12/2026 (« Nouvelle compagnie ») : le texte d'aide sous l'IFU est retiré.
      expect(aide, isNot(contains('Mention d’identification')));
      expect([for (final x in champsCompagnie) x.nom], containsAll(['rccm', 'adresse', 'facturationNom', 'modeFacturation', 'delaiPaiementJours', 'plafondGlobal']));
      // Le médecin-conseil est retiré du formulaire (décision de l'utilisateur du 10/12/2026).
      expect([for (final x in champsCompagnie) x.nom].where((n) => n.startsWith('medecinConseil')), isEmpty);
      expect([for (final x in champsCompagnie) x.libelle], isNot(contains('Médecin-conseil')));
    });

    cas('la fiche : onglets Conventions, Assurés, Factures & bordereaux, Règlements & rejets ; encours et plafond', (t) async {
      final m = magasin();
      final nsia = m.collection('assureurs').actives.firstWhere((a) => a['code'] == 'NSIA');
      m.collection('assureurs').mettreAJour(nsia['id'], {'plafondGlobal': 1});
      await ouvrir(t, m, 'm9-compagnies');
      await toucher(t, find.text('NSIA ASSURANCE').first);
      await t.pumpAndSettle();
      for (final l in ['Coordonnées', 'Conventions', 'Assurés', 'Factures & bordereaux', 'Règlements & rejets', 'Encours réel', 'Plafond global']) {
        expect(find.text(l), findsWidgets, reason: l);
      }
      expect(find.byKey(const Key('compagnie:plafond-depasse')), findsOneWidget);
    });
  });

  group('assurés', () {
    cas('une couverture SUSPENDUE se dit dans la liste et se filtre ; rien n’est clos', (t) async {
      final m = magasin();
      final couvertures = m.collection('couverturesAssurance');
      final p = assAssures(m.collection('patients').actives).firstWhere((x) => carteValide(x, couvertures.actives, iso(aujourdhui)));
      final cou = couvertures.inserer({
        'patientId': p['id'],
        'assureur': p['assureur'],
        'numeroPolice': p['numeroPolice'],
        'tauxPriseEnCharge': p['tauxPriseEnCharge'],
        'carteExpiration': p['carteExpiration'],
        'debut': null,
        'fin': null,
        'statut': 'actif',
      }, prefixe: 'COU').fiche;
      final r = assSuspendreCouverture(cou, motif: 'Prime impayée', date: iso(aujourdhui), auteur: 'Test');
      couvertures.mettreAJour(cou['id'], r.donnees!);
      expect(assEtatCouverture(couvertures.parId(cou['id'])!), 'Suspendue');
      expect(couvertures.parId(cou['id'])!['fin'], isNull);
      await ouvrir(t, m, 'm9-assures');
      final autre = assAssures(m.collection('patients').actives).firstWhere((x) => x['id'] != p['id']);
      await filtrer(t, 'Validité de la carte', 'Couvertures suspendues');
      expect(find.text('${p['code']}'), findsWidgets);
      expect(find.text('${autre['code']}'), findsNothing, reason: 'le filtre ne garde que la couverture suspendue');
      expect(find.text('Suspendue'), findsWidgets);
    });
  });

  group('bons de prise en charge', () {
    cas('un bon s’enregistre « en attente », la compagnie l’accorde, une facture qui porte son numéro le rend « facturé »', (t) async {
      final m = magasin();
      final p = assAssures(m.collection('patients').actives).firstWhere((x) => x['assureur'] == 'NSIA');
      await ouvrir(t, m, 'm9-prises-en-charge');
      expect(find.text('Bons et accords préalables'), findsOneWidget);
      await toucher(t, find.byKey(const Key('bon:nouveau')));
      await saisir(t, 'numeroBon', 'BON-2026-001');
      await choisir(t, 'assureurBon', 'NSIA ASSURANCE');
      await choisir(t, 'patientBon', '${p['nom']} ${p['prenom']} — ${p['code']}');
      await saisir(t, 'objetBon', 'Hospitalisation');
      await saisir(t, 'montantEstime', '45000');
      await toucher(t, find.byKey(const Key('bon:enregistrer')));
      final col = m.collection(assColBons);
      var b = col.actives.single;
      expect([b['numeroBon'], b['assureur'], b['patientId'], b['statutBon'], b['montantEstime'], b['tauxValide']], ['BON-2026-001', 'NSIA', p['id'], 'en_attente', 45000, null]);
      expect(find.text('En attente d’accord'), findsWidgets);
      // Le même numéro pour la même compagnie : refus nommé, rien n'est écrit.
      expect(assBonEnregistrer({'numeroBon': 'BON-2026-001', 'assureur': 'NSIA', 'patientId': p['id']}, existants: col.toutes, auteur: 'x', date: '2026-08-16').refus!.code, 'BON_EN_DOUBLE');
      await t.pump(const Duration(seconds: 12));
      await toucher(t, find.byTooltip('Accord de la compagnie').first);
      await saisir(t, 'tauxDecide', '80');
      await toucher(t, find.byKey(const Key('bon:decider')));
      b = col.actives.single;
      expect([b['statutBon'], b['tauxValide']], ['validee', 80]);
      expect(find.byTooltip('Accord de la compagnie'), findsNothing, reason: 'une décision ne se prend qu’une fois : la commande est absente');
      final f = assFacturesAssurance(m.collection('factures').actives).firstWhere((x) => x['assureur'] == 'NSIA');
      m.collection('factures').mettreAJour(f['id'], {'bonPriseEnCharge': 'BON-2026-001'});
      expect(assStatutBon(col.actives.single, m.collection('factures').actives), 'facturee');
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('Facturée'), findsWidgets);
    });

    cas('sans le droit d’écrire, « Nouveau bon » est ABSENT', (t) async {
      await ouvrir(t, magasin(), 'm9-prises-en-charge', role: 'direction');
      expect(find.text('Bons et accords préalables'), findsOneWidget);
      expect(find.byKey(const Key('bon:nouveau')), findsNothing);
    });
  });

  group('relevé, historique', () {
    cas('relevé : la colonne des bons et l’onglet « Factures du mois » avec le ticket par ligne', (t) async {
      final m = magasin();
      final code = '${m.collection('assureurs').actives.first['code']}';
      final duMois = assFacturesAssurance(m.collection('factures').actives).where((f) => f['assureur'] == code && assDate(f['date']).toLocal().month == aujourdhui.month && assDate(f['date']).toLocal().year == aujourdhui.year).toList();
      expect(duMois, isNotEmpty, reason: 'le jeu porte des factures d’août 2026 pour la première compagnie');
      m.collection('factures').mettreAJour(duMois.first['id'], {'bonPriseEnCharge': 'BON-77'});
      await ouvrir(t, m, 'm9-factures-assureur');
      expect(find.text('BON-77'), findsWidgets, reason: 'le relevé porte le numéro de bon du patient');
      await toucher(t, find.text('Factures du mois (bons, tickets)'));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('releve:factures')), findsOneWidget);
      expect(find.text('Principale'), findsWidgets);
      expect(find.text('BON-77'), findsWidgets);
      expect(find.text('${duMois.first['numero']}'), findsWidgets);
    });

    cas('historique : l’extrait de compte d’une compagnie (solde = ses lignes ouvertes) et la ventilation par service et par mois', (t) async {
      final m = magasin();
      await ouvrir(t, m, 'm9-historique');
      expect(find.byKey(const Key('extrait:choisir')), findsOneWidget);
      expect(find.text('Ventilation par service'), findsOneWidget);
      expect(find.text('Ventilation par mois'), findsOneWidget);
      await choisir(t, 'compagnie', 'NSIA ASSURANCE');
      expect(find.byKey(const Key('extrait:compte')), findsOneWidget);
      expect(find.text('Solde du compte'), findsOneWidget);
      // L'extrait COMPLET (sans borne) solde sur la somme des lignes ouvertes de la compagnie.
      final x = assExtraitCompte(code: 'NSIA', nom: 'NSIA ASSURANCE', meres: m.collection('facturesMere').actives, factures: m.collection('factures').actives);
      final ouvert = assLignesOuvertes(factures: m.collection('factures').actives, meres: m.collection('facturesMere').actives, assureurs: m.collection('assureurs').actives, auj: aujourdhui)
          .where((l) => l['compagnieCode'] == 'NSIA')
          .fold<double>(0, (a, l) => a + (l['montant'] as double));
      expect(x.soldeFinal, closeTo(ouvert, 0.01));
      expect(x.lignes.map((l) => l['type']).toSet(), containsAll(['releve']));
    });
  });

  group('règlement global', () {
    test('un virement réparti sur deux relevés : une écriture équilibrée par relevé, tout ou rien', () {
      final m = magasin();
      final code = compagnieAvecDeuxReleves(m);
      final releves = aRegler(m, code);
      final r1 = assResteARecouvrer(releves[0]), r2 = assResteARecouvrer(releves[1]);
      final avant = m.collection('ecritures').toutes.length;
      // La somme des parts ne fait pas le virement : refus nommé, rien n'est écrit.
      final refuse = reglerGlobalCompagnie(m, code, maintenant: aujourdhui, date: '2026-10-01', montant: r1 + 5000, parts: {'${releves[0]['id']}': r1, '${releves[1]['id']}': 1000}, mode: 'virement', reference: 'VIR-G1');
      expect(refuse.refus!.code, 'REGLEMENT_GLOBAL_NE_TOMBE_PAS');
      expect(m.collection('ecritures').toutes.length, avant);
      final part2 = r2 > 1000 ? 1000.0 : r2;
      final ok = reglerGlobalCompagnie(m, code, maintenant: aujourdhui, date: '2026-10-01', montant: r1 + part2, parts: {'${releves[0]['id']}': r1, '${releves[1]['id']}': part2}, mode: 'virement', reference: 'VIR-G1');
      expect(ok.refus, isNull);
      expect(ok.fiches.length, 2);
      final nouvelles = m.collection('ecritures').toutes.skip(avant).toList();
      expect(nouvelles, isNotEmpty);
      expect(solde(nouvelles), 0, reason: 'RG-10');
      expect(assResteARecouvrer(m.collection('facturesMere').parId(releves[0]['id'])!), 0);
      expect(assResteARecouvrer(m.collection('facturesMere').parId(releves[1]['id'])!), r2 - part2);
      expect(assReglementsDe(m.collection('facturesMere').parId(releves[1]['id'])!).last['reference'], 'VIR-G1');
      // Défaire : RG-14, rien n'est supprimé, les écritures sont archivées et les relevés retrouvent leur reste.
      ok.annuler();
      expect(assResteARecouvrer(m.collection('facturesMere').parId(releves[0]['id'])!), r1);
    });

    cas('l’écran Créances ouvre la répartition du virement', (t) async {
      final m = magasin();
      final code = compagnieAvecDeuxReleves(m);
      await ouvrir(t, m, 'm9-creances');
      await toucher(t, find.byKey(Key('creances:reglement-global:$code')));
      await t.pumpAndSettle();
      expect(find.textContaining('Règlement global — '), findsOneWidget);
      expect(find.byKey(const Key('global:repartir')), findsOneWidget);
      final releves = aRegler(m, code);
      await saisir(t, 'montantVirement', '${(assResteARecouvrer(releves[0]) + 1).round()}');
      await toucher(t, find.byKey(const Key('global:repartir')));
      final ctl = t.widget<FormulaireSigh>(find.byType(FormulaireSigh).last).controleur;
      expect('${ctl['part_${releves[0]['id']}']}', '${assResteARecouvrer(releves[0]).round()}');
      expect('${ctl['part_${releves[1]['id']}']}', '1');
    });
  });

  group('réglages du recouvrement et recours', () {
    Map<String, Object?> lettrer(Magasin m) {
      final mere = m.collection('facturesMere').actives.firstWhere((x) => x['etat'] == 'transmise' && assTotalRegle(x) == 0 && assLettrageLignes(x, m.collection('factures').actives).isNotEmpty);
      final l = assLettrageLignes(mere, m.collection('factures').actives).first;
      final res = lettrerFactureCompagnie(m, '${mere['id']}', role: 'comptable', maintenant: aujourdhui, contestations: [
        {'cle': l['cle'], 'accorde': 0, 'motifCode': assMotifsRejet.first.code}
      ]);
      expect(res.refus, isNull, reason: '${res.refus}');
      return {'mereId': mere['id'], 'cle': l['cle'], 'rejete': l['net']};
    }

    test('les trois réglages sont semés sur le comportement d’avant, et s’appliquent quand la clinique les règle', () {
      final m = magasin();
      final s = serviceParametres(m, auteur: () => 'Test', horloge: () => aujourdhui)..semerDefauts();
      final r0 = reglagesRecouvrement(m, aujourdhui);
      // VD-10 (Direction, nuit du 08 au 09/12/2026) : le seuil de perte sur créance est semé à 50 000 FCFA.
      expect([r0.seuilPerte, r0.depotObligatoire, r0.normaliserRegularisation], [50000, false, true]);
      final mere = m.collection('facturesMere').actives.firstWhere((x) => x['etat'] == 'transmise' && '${x['deposeeLe'] ?? ''}'.isEmpty && assResteARecouvrer(x) > 0);
      ResultatRecouvrement regler() => reglerFactureCompagnie(m, '${mere['id']}', maintenant: aujourdhui, date: '2026-10-01', montant: 1000, mode: 'virement', reference: 'V-1');
      expect(s.regler('recouvrement.depotObligatoireAvantReglement', true, '2026-01-01', motif: 'essai').ok, isTrue);
      expect(reglagesRecouvrement(m, aujourdhui).depotObligatoire, isTrue);
      expect(regler().refus!.code, 'REGLEMENT_AVANT_DEPOT');
      expect(deposerFactureCompagnie(m, '${mere['id']}', date: '2026-09-20', reference: 'AR-9').ok, isTrue);
      expect(regler().ok, isTrue);
      expect(s.regler('recouvrement.seuilAutorisationPerte', '1 000', '2026-01-01', motif: 'essai').ok, isTrue);
      expect(s.regler('recouvrement.normaliserFactureRegularisation', false, '2026-01-01', motif: 'essai').ok, isTrue);
      final r1 = reglagesRecouvrement(m, aujourdhui);
      expect([r1.seuilPerte, r1.normaliserRegularisation], [1000, false]);
    });

    test('perte au-delà du seuil : refusée à qui n’a pas le geste de la Direction ; report sur le patient : « Avis de régularisation » quand la pièce ne se normalise pas', () {
      final m = magasin();
      final s = serviceParametres(m, auteur: () => 'Test', horloge: () => aujourdhui)..semerDefauts();
      final x = lettrer(m);
      expect(s.regler('recouvrement.seuilAutorisationPerte', '1', '2026-01-01', motif: 'essai').ok, isTrue);
      final direction = gestesDuMagasin(m).peut('comptable', gesteValiderRefDirection);
      final perte = prendreIssueRejet(m, '${x['mereId']}', x['cle'], assIssuePerte, role: 'comptable', maintenant: aujourdhui);
      expect(perte.refus?.code, direction ? null : 'PERTE_AU_DELA_DU_PLAFOND');
      if (!direction) {
        expect(assRejetDe(m.collection('facturesMere').parId(x['mereId'])!, x['cle'])!['issue'], isNull, reason: 'un refus n’écrit rien');
        expect(s.regler('recouvrement.normaliserFactureRegularisation', false, '2026-01-01', motif: 'essai').ok, isTrue);
        final report = prendreIssueRejet(m, '${x['mereId']}', x['cle'], assIssuePatient, role: 'comptable', maintenant: aujourdhui);
        expect(report.refus, isNull);
        expect([report.facture!['libellePiece'], report.facture!['avisRegularisation'], report.facture!.containsKey('statutMecef')], ['Avis de régularisation', true, false]);
      }
    });

    test('recours : la pièce est un FICHIER ; sans fichier déposé le recours est refusé, avec, la file porte la pièce', () {
      final m = magasin();
      final x = lettrer(m);
      final docs = m.collection('documentsComptables');
      final piece = docs.inserer({'type': 'Pièce de recours d’assurance', 'date': '2026-08-16', 'numeroPiece': 'BON-RETROUVE', 'natureTiers': 'assureur', 'tiers': 'Essai', 'statut': 'actif'}, prefixe: 'DCN').fiche;
      ResultatRecouvrement recours({bool? numerisee}) => prendreIssueRejet(m, '${x['mereId']}', x['cle'], assIssueRecours,
          role: 'comptable', maintenant: aujourdhui, pieceJointe: 'Pièce de recours d’assurance — BON-RETROUVE', pieceJointeId: piece['id'], pieceNumerisee: numerisee);
      expect(recours(numerisee: docNumerise(docs.parId(piece['id'])!)).refus!.code, 'RECOURS_PIECE_NON_NUMERISEE');
      // Le fichier déposé par la numérisation du poste pose son empreinte sur la fiche : la pièce est alors « numérisée ».
      docs.mettreAJour(piece['id'], {
        'scan': {'sha256': 'a' * 64, 'nomNormalise': '2026-08-16_COMPTA_recours_01.pdf', 'taille': 1200}
      });
      expect(recours(numerisee: docNumerise(docs.parId(piece['id'])!)).refus, isNull);
      final file = assCreancesAResoumettre(m.collection('facturesMere').actives);
      expect(file.single['pieceJointeId'], piece['id']);
      expect(file.single['montant'], x['rejete']);
      expect(assResteDuMere(m.collection('facturesMere').parId(x['mereId'])!), m.collection('facturesMere').parId(x['mereId'])!['montantReclame'], reason: 'un rejet en recours reste dans l’encours');
    });
  });

  group('relances', () {
    // Le 06/12/2026, les relevés du jeu (émis en septembre) sont échus : sans délai contractuel, l'échéance est la date d'émission.
    final decembre = DateTime(2026, 12, 6, 12);
    cas('la file des relevés échus non soldés ; le courrier de niveau 1 joint le relevé ; un appel se consigne au journal', (t) async {
      final m = magasin();
      final attendue = assFileRelances(meres: m.collection('facturesMere').actives, assureurs: m.collection('assureurs').actives, relances: m.collection('relances').actives, auj: decembre);
      expect(attendue, isNotEmpty);
      expect(attendue.every((e) => (e['reste'] as double) > 0 && (e['retard'] as int) > 0), isTrue);
      await ouvrir(t, m, 'm9-relances', le: decembre);
      expect(find.byKey(const Key('relances:file')), findsOneWidget);
      expect(find.text('${attendue.first['numero']}'), findsWidgets);
      final avant = m.collection('relances').actives.length;
      await toucher(t, find.byTooltip('Établir le courrier (${attendue.first['niveauProchain']})').first);
      await t.pumpAndSettle();
      final r = m.collection('relances').actives.firstWhere((x) => x['mereId'] == attendue.first['mereId']);
      expect(m.collection('relances').actives.length, avant + 1);
      expect([r['genre'], r['niveau'], r['montant'], r['mereNumero']], ['courrier', attendue.first['niveauProchain'], (attendue.first['reste'] as double).round(), attendue.first['numero']]);
      expect(textes(t).where((x) => x.contains('Le relevé est joint à la présente')), isNotEmpty);
      // Le prochain courrier de ce relevé monte d'un niveau.
      final apres = assFileRelances(meres: m.collection('facturesMere').actives, assureurs: m.collection('assureurs').actives, relances: m.collection('relances').actives, auj: decembre)
          .firstWhere((e) => e['mereId'] == attendue.first['mereId']);
      expect(apres['rangProchain'], (attendue.first['rangProchain'] as int) + 1);
    });

    cas('« Consigner un appel » : compte rendu obligatoire, date de suivi et chargé écrits au journal', (t) async {
      final m = magasin();
      await ouvrir(t, m, 'm9-relances', le: decembre);
      final avant = m.collection('relances').actives.length;
      await toucher(t, find.byKey(const Key('relance:appel')));
      await toucher(t, find.byKey(const Key('relance:action-enregistrer')));
      expect(m.collection('relances').actives.length, avant, reason: 'sans compte rendu, rien n’est écrit');
      await saisir(t, 'compteRendu', 'Le service comptable promet un retour sous huitaine.');
      await saisir(t, 'chargeSuivi', 'Responsable Assurance');
      await toucher(t, find.byKey(const Key('relance:action-enregistrer')));
      final a = m.collection('relances').actives.firstWhere((x) => x['genre'] == 'appel');
      expect([a['charge'], a['observations'], a['date'], a['statutRelance']], ['Responsable Assurance', 'Le service comptable promet un retour sous huitaine.', '2026-12-06', 'en_attente']);
      expect('${a['reference']}', startsWith('REL-'));
    });
  });
}
