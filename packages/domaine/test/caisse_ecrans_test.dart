// Les écrans de caisse complétés le 06/12/2026 : journal par transaction, état de caisse journalier, écart de clôture par modalité, opérations libres, guichets et
// plafonds, échéancier, validation par un superviseur, export d'écritures paramétrable, rapprochement des paiements. Vecteurs : test/vecteurs/caisse_ecrans.json.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

typedef F = Map<String, Object?>;

void main() {
  final v = jsonDecode(File('test/vecteurs/caisse_ecrans.json').readAsStringSync()) as Map<String, dynamic>;
  List<F> liste(Object? l) => [for (final x in (l as List? ?? const [])) (x as Map).cast<String, Object?>()];
  final types = liste(v['types']), sessions = liste(v['sessions']), factures = liste(v['factures']), versements = liste(v['versements']), mouvements = liste(v['mouvements']);
  Map<String, num> carte(List<LigneVentilation> l) => {for (final x in l) x.cle: x.montant};
  DroitsGestes droits([List<F> f = const []]) => DroitsGestes(fiches: f);
  // Le rôle d'essai reçoit les gestes par une fiche de rôle (aucun rôle n'est écrit dans une règle).
  final tous = droits([
    {'id': 'role:essai', 'role': 'essai', 'droitsGestes': {gesteCaisseSession: true, gesteCaisseParametres: true}}
  ]);

  group('journal des transactions : une ligne par versement', () {
    final j = journalTransactions(factures: factures, versements: versements, typesFiches: types, sessionsCaisse: sessions);
    final a = v['journal'] as Map<String, dynamic>;

    test('une facture payée en deux modes porte deux lignes ; les contre-passations sont négatives ; le plus récent en tête', () {
      expect(j.length, a['nombre']);
      expect(j.where((t) => t.factureId == 'F1').length, a['lignesFacture1']);
      expect(j.first.numeroRecu, a['premiere']['numeroRecu']);
      expect(j.first.heure, a['premiere']['heure']);
      expect(j.first.montant, a['premiere']['montant']);
      expect(j.first.contrepassation, isTrue);
      expect(j.firstWhere((t) => t.id == 'V4').annulee, isTrue);
    });

    test('la référence de transaction, l’opérateur et le caissier sont lus du versement ; le caissier d’un ancien versement vient de sa session', () {
      final v1 = j.firstWhere((t) => t.id == 'V1');
      expect([v1.reference, v1.modalite, v1.libelleMode, v1.encaissePar], ['MP051201', 'MTN', 'Mobile Money', 'Agent Caisse Un']);
      expect(j.firstWhere((t) => t.id == 'V3').encaissePar, a['caissierSession']);
      expect(j.firstWhere((t) => t.id == 'V5').encaissePar, 'Agent Caisse Un', reason: 'la contre-passation se déduit du caissier du versement annulé');
    });

    test('une pièce d’avant les versements est affichée telle quelle : mode unique, ni heure ni numéro de reçu', () {
      final anc = j.firstWhere((t) => t.implicite);
      final w = a['ancienne'] as Map<String, dynamic>;
      expect([anc.factureNumero, anc.date, anc.heure, anc.numeroRecu, anc.montant, anc.type], [w['factureNumero'], w['date'], w['heure'], w['numeroRecu'], w['montant'], w['type']]);
    });
  });

  group('état de caisse journalier', () {
    final a = v['etatJournalier'] as Map<String, dynamic>;
    final e = etatCaisseJournalier(jour: '${a['jour']}', factures: factures, versements: versements, mouvements: mouvements, sessions: sessions, typesFiches: types);

    test('solde d’ouverture, encaissements espèces et digital, entrées, décaissements, solde théorique', () {
      expect(e.soldeOuverture, a['soldeOuverture']);
      expect(e.encaissementsEspeces, a['encaissementsEspeces']);
      expect(e.encaissementsDigital, a['encaissementsDigital']);
      expect(e.entrees, a['entrees']);
      expect(e.decaissements, a['decaissements']);
      expect(e.soldeTheorique, a['soldeTheorique']);
    });

    test('ventilation par service (prorata des lignes), par caissier, par type de vente, par modalité ; chaque axe totalise l’encaissé', () {
      expect(carte(e.recettes.parService), a['parService']);
      expect(carte(e.recettes.parCaissier), a['parCaissier']);
      expect(carte(e.recettes.parTypeVente), a['parTypeVente']);
      expect(carte(e.recettes.parModalite), a['parModalite']);
      for (final axe in [e.recettes.parService, e.recettes.parCaissier, e.recettes.parTypeVente, e.recettes.parModalite]) {
        expect(axe.fold<num>(0, (s, x) => s + x.montant), e.encaissements);
      }
    });

    test('un autre jour ne compte rien', () {
      final vide = etatCaisseJournalier(jour: '2026-12-04', factures: factures, versements: versements, mouvements: mouvements, sessions: sessions, typesFiches: types);
      expect([vide.soldeOuverture, vide.encaissements, vide.soldeTheorique], [0, 0, 0]);
    });
  });

  group('clôture : écart par modalité', () {
    final a = v['cloture'] as Map<String, dynamic>;
    final s = sessions.firstWhere((x) => x['id'] == a['session']);

    test('espèces comptées contre le tiroir théorique, TPE et Mobile Money déclarés contre le journal de la session', () {
      final l = ecartsClotureParModalite(
          session: s, versements: versements, mouvements: mouvements, typesFiches: types, especesComptees: a['especesComptees'] as num, declares: (a['declares'] as Map).cast<String, num?>());
      expect([for (final x in l) {'type': x.type, 'theorique': x.theorique, 'declare': x.declare, 'ecart': x.ecart}], a['attendu']);
      expect(l.first.especes, isTrue);
    });

    test('un mode non déclaré reste « non déclaré » : ni zéro, ni écart', () {
      final l = ecartsClotureParModalite(session: s, versements: versements, mouvements: mouvements, typesFiches: types);
      expect(l.every((x) => x.declare == null && x.ecart == null), isTrue);
    });
  });

  group('opérations libres de caisse', () {
    final s2 = sessions.firstWhere((x) => x['id'] == 'S2');
    final plan = <F>[
      {'num': '571000', 'libelle': 'Caisse', 'statut': 'actif'},
      {'num': '521000', 'libelle': 'Banque', 'statut': 'actif'},
      {'num': cpaCompteCautionGraine, 'libelle': 'Clients, avances et acomptes reçus', 'statut': 'actif'},
    ];
    ResultatMouvement op({F? session, String categorie = 'remise_banque', num montant = 4000, String motif = 'Bordereau 12', String compte = '521000', num? plafond, DroitsGestes? g, String patientId = ''}) =>
        enregistrerOperationLibre(
            session: session ?? s2,
            utilisateur: 'u.caisse2',
            nomUtilisateur: 'Agent Caisse Deux',
            role: 'essai',
            gestes: g ?? tous,
            mouvements: mouvements,
            versements: versements,
            typesFiches: types,
            planComptable: plan,
            id: 'MVC-X',
            categorie: categorie,
            montant: montant,
            motif: motif,
            compteContrepartie: compte,
            maintenant: '2026-12-05T12:00:00.000',
            piece: 'bordereau-12.pdf',
            patientId: patientId,
            plafond: plafond);

    test('une sortie écrit un mouvement et une écriture équilibrée : débit de la contrepartie, crédit de la caisse', () {
      final r = op();
      expect(r.ok, isTrue);
      expect([r.mouvement!['sens'], r.mouvement!['nature'], r.mouvement!['categorie'], r.mouvement!['pieceJustificative'], r.mouvement!['auteur']],
          [sensRemboursement, natureOperationLibre, 'remise_banque', 'bordereau-12.pdf', 'Agent Caisse Deux']);
      expect(r.ecritures.length, 2);
      expect(r.ecritures.fold<num>(0, (a, e) => a + (e['debit'] as num)), r.ecritures.fold<num>(0, (a, e) => a + (e['credit'] as num)));
      expect([r.ecritures[0]['compte'], r.ecritures[0]['debit'], r.ecritures[1]['compte'], r.ecritures[1]['credit']], ['521000', 4000, compteCaisse, 4000]);
      // Le tiroir théorique de la session en tient compte.
      final apres = totauxSession(s2, versements: versements, mouvements: [...mouvements, r.mouvement!], typesFiches: types);
      expect(apres.theorique, 10000 - 4000);
    });

    test('une entrée débite la caisse ; la CAUTION crédite 4191 (référentiel, arbitrage du 07/12/2026), quel que soit le compte proposé', () {
      final r = op(categorie: 'caution_hospitalisation', patientId: 'P1', compte: '521000');
      expect(r.ok, isTrue);
      expect([r.mouvement!['sens'], r.ecritures[0]['compte'], r.ecritures[1]['compte']], [sensAlimentation, compteCaisse, cpaCompteCautionGraine]);
      expect(r.ecritures.fold<num>(0, (a, e) => a + (e['debit'] as num)), r.ecritures.fold<num>(0, (a, e) => a + (e['credit'] as num)), reason: 'RG-10');
    });

    test('la caution IMPUTÉE à la sortie : 4191 au débit en déduction du 411110 ; écriture équilibrée (RG-10)', () {
      final l = cpaLignesCautionSortie(30000, comptePrestations: '706000');
      expect(l, hasLength(4));
      num s(String k) => l.fold<num>(0, (a, e) => a + (e[k] as num));
      expect(s('debit'), s('credit'));
      expect([for (final e in l) (e['compte'], e['debit'], e['credit'])], [
        (cpaCompteCreancePatientGraine, 30000.0, 0.0),
        ('706000', 0.0, 30000.0),
        (cpaCompteCautionGraine, 30000.0, 0.0),
        (cpaCompteCreancePatientGraine, 0.0, 30000.0),
      ]);
      expect(cpaLignesCautionSortie(0, comptePrestations: '706000'), isEmpty);
      // Par le moteur d'encaissement : un versement de caution sur une facture sans part assurée.
      final e = ecritureEncaissementSur({'id': 'F1', 'numero': 'FN-1', 'patient': 'ESSAI'}, 30000, '2026-12-07', const [], caution: true);
      num t(String k) => e.fold<num>(0, (a, x) => a + (x[k] as num));
      expect(t('debit'), t('credit'));
      expect(e.where((x) => x['compte'] == cpaCompteCautionGraine).single['debit'], 30000);
      expect(e.any((x) => x['compte'] == compteCaisse), isFalse, reason: 'aucune espèce n’entre : la caution est déjà en caisse');
    });

    test('refus nommés', () {
      expect(op(session: {...s2, 'statut': statutSessionCloturee}).refus!.code, codeSessionRequise);
      expect(op(g: droits()).refus!.code, codeSessionGesteReserve);
      expect(op(categorie: 'inconnue').refus!.code, codeOperationCategorie);
      expect(op(montant: 0).refus!.code, codeOperationMontant);
      expect(op(montant: 12.5).refus!.code, codeOperationMontant);
      expect(op(motif: ' ').refus!.code, codeOperationMotif);
      expect(op(compte: '').refus!.code, codeOperationCompte);
      expect(op(compte: compteCaisse).refus!.code, codeOperationCompte);
      expect(op(compte: '999999').refus!.code, codeOperationCompte);
      expect(op(categorie: 'caution_hospitalisation').refus!.code, codeOperationPatient);
      expect(op(plafond: 3000).refus!.code, codeOperationPlafond);
      expect(op(montant: 10001).refus!.code, codeOperationEspeces);
      expect(op(plafond: 4000).ok, isTrue);
    });
  });

  group('guichets et plafond de décaissement', () {
    test('le plafond en vigueur est la fiche la plus récente à la date ; sans fiche, aucun plafond', () {
      final fiches = <F>[
        {'caissier': 'u.caisse', 'montant': 20000, 'depuis': '2026-11-01', 'statut': 'actif'},
        {'caissier': 'u.caisse', 'montant': 50000, 'depuis': '2026-12-01', 'statut': 'actif'},
        {'caissier': 'u.caisse', 'montant': 90000, 'depuis': '2026-12-03', 'statut': 'archive'},
      ];
      expect(plafondDecaissementDe(fiches, caissier: 'u.caisse', date: '2026-11-15'), 20000);
      expect(plafondDecaissementDe(fiches, caissier: 'u.caisse', date: '2026-12-05'), 50000);
      expect(plafondDecaissementDe(fiches, caissier: 'u.caisse', date: '2026-10-01'), isNull);
      expect(plafondDecaissementDe(fiches, caissier: 'u.autre', date: '2026-12-05'), isNull);
    });

    test('refus nommés du réglage', () {
      expect(refusPlafond(gestes: droits(), role: 'essai', caissier: 'u', montant: 1000, depuis: '2026-12-01')!.code, codeParametresCaisseGesteEcrans);
      expect(refusPlafond(gestes: tous, role: 'essai', caissier: '', montant: 1000, depuis: '2026-12-01')!.code, codePlafondCaissier);
      expect(refusPlafond(gestes: tous, role: 'essai', caissier: 'u', montant: 0, depuis: '2026-12-01')!.code, codePlafondMontant);
      expect(refusPlafond(gestes: tous, role: 'essai', caissier: 'u', montant: 1000, depuis: '')!.code, codePlafondDate);
      expect(refusPlafond(gestes: tous, role: 'essai', caissier: 'u', montant: 1000, depuis: '2026-12-01'), isNull);
      final existants = <F>[
        {'id': 'G1', 'libelle': 'Caisse centrale', 'postes': ['P1'], 'statut': 'actif'}
      ];
      expect(refusGuichet(gestes: tous, role: 'essai', libelle: ' ', existants: existants)!.code, codeGuichetLibelle);
      expect(refusGuichet(gestes: tous, role: 'essai', libelle: 'caisse CENTRALE', existants: existants)!.code, codeGuichetDoublon);
      expect(refusGuichet(gestes: tous, role: 'essai', libelle: 'Caisse centrale', existants: existants, idExclu: 'G1'), isNull);
      expect(guichetDuPoste(existants, 'P1')!['libelle'], 'Caisse centrale');
      expect(guichetDuPoste(existants, 'P2'), isNull);
    });
  });

  group('échéancier d’un reliquat', () {
    for (final c in liste(v['echeanciers'])) {
      test('${c['nom']}', () {
        if (c['proposer'] != null) {
          final p = (c['proposer'] as Map).cast<String, Object?>();
          final e = proposerEcheancier(montant: p['montant'] as num, nombre: p['nombre'] as int, premiere: '${p['premiere']}', pasJours: p['pasJours'] as int);
          expect([for (final x in e) [x.date, x.montant]], c['attendu']);
          expect(refusEcheancier(e, reliquat: p['montant'] as num), isNull);
        } else {
          expect(refusEcheancier(lireEcheancier('${c['saisie']}'), reliquat: c['reliquat'] as num)?.code, c['refus']);
        }
      });
    }

    test('état des échéances : les règlements s’imputent dans l’ordre ; une échéance passée non couverte est en retard', () {
      final e = <Echeance>[(date: '2026-11-10', montant: 4000), (date: '2026-11-30', montant: 3000), (date: '2027-01-10', montant: 3000)];
      final etat = etatEcheancier(e, regleDepuis: 5000, aujourdhui: '2026-12-06');
      expect([for (final x in etat) x.etat], ['soldee', 'en_retard', 'a_venir']);
      expect([for (final x in etat) x.regle], [4000, 1000, 0]);
    });

    test('alerte à l’accueil : factures dues du patient, total, échéances en retard ; rien si le patient ne doit rien', () {
      final f = <F>[
        {'id': 'A', 'patientId': 'P1', 'reliquat': 5000, 'engagement': {'montant': 10000, 'echeances': [{'date': '2026-11-10', 'montant': 4000}, {'date': '2026-11-30', 'montant': 3000}, {'date': '2027-01-10', 'montant': 3000}]}},
        {'id': 'B', 'patientId': 'P1', 'reliquat': 2000},
        {'id': 'C', 'patientId': 'P1', 'reliquat': 9000, 'proforma': true},
        {'id': 'D', 'patientId': 'P2', 'reliquat': 0},
      ];
      final a = alerteReliquatPatient(f, 'P1', aujourdhui: '2026-12-06')!;
      expect([a.factures, a.total, a.echeancesEnRetard, a.insolvable], [2, 7000, 1, false]);
      expect(libelleAlerteReliquat(a), contains('1 échéance en retard'));
      expect(alerteReliquatPatient(f, 'P2', aujourdhui: '2026-12-06'), isNull);
      expect(libelleAlerteReliquat(null), isNull);
    });
  });

  group('client libre (Direction, 06/12/2026) : ni crédit patient, ni caution', () {
    test('une pièce détachée du dossier ou sans dossier est celle d’un client libre ; le crédit patient y est refusé en le nommant', () {
      expect(pieceDeClientLibre({'patientId': 'P1'}), isFalse);
      expect(pieceDeClientLibre({'patientId': 'P1', 'operationDissociee': true}), isTrue);
      expect(pieceDeClientLibre({'patientId': null}), isTrue);
      expect(pieceDeClientLibre(null), isFalse);
      expect(refusCreditClientLibre({'patientId': 'P1'}), isNull);
      final r = refusCreditClientLibre({'operationDissociee': true})!;
      expect([r.code, r.motif], [codeCreditSansDossier, 'Impossible de créer un crédit patient sans dossier nominatif : rembourser directement en caisse']);
    });

    test('le relevé d’un opérateur ne se confronte qu’aux versements de cet opérateur ; un ancien paiement sans caissier reste « non renseigné »', () {
      expect([for (final x in versementsARapprocherPaiements(versements, typesFiches: types, modalite: 'MTN')) x['id']], ['V1']);
      expect(versementsARapprocherPaiements(versements, typesFiches: types, modalite: 'Moov'), isEmpty);
      final anc = journalTransactions(factures: factures, versements: versements, typesFiches: types, sessionsCaisse: sessions).firstWhere((t) => t.implicite);
      expect(anc.enFiche()['encaissePar'], cleAxeNonRenseigne);
    });
  });

  group('remboursements et annulations : validation par un superviseur', () {
    final facture = <String, Object?>{'id': 'F1', 'numero': 'FAC-1', 'patient': 'Patient Fictif Un'};
    test('le motif est obligatoire ; la demande garde la saisie sans rien exécuter', () {
      expect(proposerDemandeRemboursement(saisie: {'nature': 'Annulation', 'montant': 1000, 'motif': ' '}, facture: facture, demandeur: 'Agent', maintenant: '2026-12-06T09:00:00.000').refus!.code, codeDemandeMotif);
      expect(proposerDemandeRemboursement(saisie: {'motif': 'x'}, facture: null, demandeur: 'Agent', maintenant: '2026-12-06T09:00:00.000').refus!.code, codeDemandeFacture);
      final d = proposerDemandeRemboursement(saisie: {'nature': 'Annulation', 'montant': 1000, 'motif': 'Erreur de saisie'}, facture: facture, demandeur: 'Agent', maintenant: '2026-12-06T09:00:00.000');
      expect([d.fiche!['etat'], d.fiche!['demandePar'], (d.fiche!['saisie'] as Map)['motif']], [statutDemandeProposee, 'Agent', 'Erreur de saisie']);
    });

    test('décider est réservé au superviseur (droit « annuler » de l’écran) ; un refus se motive ; une décision ne se rejoue pas', () {
      final d = <String, Object?>{'id': 'D1', 'etat': statutDemandeProposee};
      expect(deciderDemandeRemboursement(demande: d, droitAnnuler: false, superviseur: 'S', maintenant: 'x').refus!.code, codeDemandeGeste);
      expect(deciderDemandeRemboursement(demande: d, droitAnnuler: true, superviseur: 'S', maintenant: 'x', refuser: true).refus!.code, codeDemandeRefusMotif);
      final ok = deciderDemandeRemboursement(demande: d, droitAnnuler: true, superviseur: 'S', maintenant: '2026-12-06T10:00:00.000');
      expect([ok.patch!['etat'], ok.patch!['decidePar']], [statutDemandeValidee, 'S']);
      expect(deciderDemandeRemboursement(demande: {...d, ...ok.patch!}, droitAnnuler: true, superviseur: 'S', maintenant: 'x').refus!.code, codeDemandeEtat);
    });
  });

  group('export CSV d’écritures, générique et paramétrable', () {
    final a = v['export'] as Map<String, dynamic>;
    final ecritures = liste(a['ecritures']);

    test('le modèle générique : en-tête, point-virgule, date française, cellule protégée ; l’équilibre est dit', () {
      final r = exporterEcrituresCsv(ecritures, ModeleExportEcritures.generique);
      expect(r.csv, a['generique']);
      expect([r.debit, r.credit, r.equilibre, r.lignes], [3000, 3000, true, 2]);
    });

    test('les colonnes, le séparateur et le format de date se choisissent ; un champ inconnu est nommé, jamais deviné', () {
      final lu = ModeleExportEcritures.lireColonnes('${a['colonnes']}');
      expect(lu.inconnus, isEmpty);
      final r = exporterEcrituresCsv(ecritures, ModeleExportEcritures(colonnes: lu.colonnes, separateur: '${a['separateur']}', formatDate: '${a['formatDate']}', entete: false));
      expect(r.csv, a['personnalise']);
      expect(ModeleExportEcritures.lireColonnes('date, codeSage').inconnus, ['codeSage']);
    });

    test('un export déséquilibré se voit', () {
      expect(exporterEcrituresCsv([ecritures.first], ModeleExportEcritures.generique).equilibre, isFalse);
    });
  });

  group('rapprochement des paiements', () {
    final a = v['rapprochement'] as Map<String, dynamic>;
    final releve = lireReleveCsv('${a['csv']}', colReference: a['colReference'] as int, colMontant: a['colMontant'] as int, colDate: a['colDate'] as int);
    final aRapprocher = versementsARapprocherPaiements(versements, typesFiches: types, du: '2026-12-05', au: '2026-12-05');

    test('les intitulés du relevé se lisent pour choisir les colonnes', () {
      expect(entetesReleveCsv('${a['csv']}'), ['Date', 'Identifiant', 'Client', 'Montant']);
    });

    test('croisement par référence, montant et date ; anomalies dans les deux sens', () {
      final r = rapprocherPaiements(releve: releve, versements: aRapprocher);
      expect([for (final c in r.concordants) c.ligne.reference], a['concordants']);
      expect([for (final x in r.anomaliesReleve) x.code], a['anomaliesReleve']);
      expect([for (final x in r.anomaliesJournal) x.code], a['anomaliesJournal']);
      expect([r.totalReleve, r.totalJournal], [a['totalReleve'], a['totalJournal']]);
      expect(r.juste, isFalse);
    });

    test('un versement que le relevé ne porte pas est une anomalie du journal ; une date hors tolérance aussi', () {
      final r = rapprocherPaiements(releve: lireReleveCsv('ref;montant;date\nMP051201;9000;07/12/2026', colReference: 1, colMontant: 2, colDate: 3), versements: aRapprocher);
      expect([for (final x in r.anomaliesReleve) x.code], [anomalieDateDifferente]);
      expect([for (final x in r.anomaliesJournal) x.code], [anomalieVersementAbsent]);
      final tolere = rapprocherPaiements(releve: lireReleveCsv('ref;montant;date\nMP051201;9000;07/12/2026', colReference: 1, colMontant: 2, colDate: 3), versements: aRapprocher, toleranceJours: 2);
      expect(tolere.concordants.length, 1);
    });

    test('bloc espèces : billetage des clôtures contre bordereaux de versement', () {
      final e = rapprochementEspeces(sessions: sessions, mouvements: mouvements, du: '2026-12-05', au: '2026-12-05');
      final w = a['especes'] as Map<String, dynamic>;
      expect({'compte': e.compte, 'ouvertures': e.ouvertures, 'bordereaux': e.bordereaux, 'generees': e.generees, 'resteAVerser': e.resteAVerser, 'sessionsCloses': e.sessionsCloses, 'sessionsOuvertes': e.sessionsOuvertes}, w);
    });
  });
}
