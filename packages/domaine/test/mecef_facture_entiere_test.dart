// LA FACTURE ENTIÈRE EST NORMALISÉE (Direction, 06/12/2026, « Normalisation MECeF et modes de règlement ») : la base, les paiements dits à l'e-MCF, le groupe de taxe par ligne,
// la double assurance (la n°2 ne se normalise pas), l'avoir réellement transmis et l'annulation d'une facture normalisée. Vecteurs écrits à la main : `mecef_facture_entiere.json`.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

typedef F = Map<String, Object?>;
List<F> liste(Object? v) => [for (final x in (v ?? const []) as List) (x as Map).cast<String, Object?>()];

void main() {
  final j = (jsonDecode(File('test/vecteurs/mecef_facture_entiere.json').readAsStringSync()) as Map).cast<String, Object?>();

  group('base MECeF = facture entière, hors part du personnel', () {
    for (final c in liste(j['montants'])) {
      test('${c['nom']}', () {
        final r = mecefMontants(lignes: liste(c['lignes'])).montants!;
        expect(r.base, c['base']);
        expect(r.partPatient, c['partPatient']);
        expect(r.partAssureur, c['partAssureur']);
        expect(r.partPersonnel, c['partPersonnel']);
        expect(r.base, r.total - r.partPersonnel);
        expect(r.lignes.fold<int>(0, (a, l) => a + l.base), r.base, reason: 'la base se somme ligne par ligne');
        expect(baseMecefDePiece({'lignes': c['lignes']}), c['base']);
      });
    }
    test('pièce sans lignes : le total moins la part du personnel de l’en-tête', () {
      expect(baseMecefDePiece({'montantTTC': 9000, 'partAssurance': 5000, 'partPersonnel': 1000}), 8000);
      expect(baseMecefDePiece({'montantTTC': 9000, 'partPersonnel': 9000}), 0);
    });
  });

  group('paiements dits à l’e-MCF', () {
    for (final c in liste(j['paiements'])) {
      test('${c['nom']}', () {
        List<PaiementFacture> p() => mecefPaiementsFactureEntiere(
            base: c['base'] as int, partAssureur: c['partAssureur'] as int, modePatient: c['mode'], codesDuReferentiel: (c['codes'] as List).cast<String>());
        if (c['refus'] != null) {
          expect(p, throwsA(isA<ErreurMecef>().having((e) => e.refus.code, 'code', c['refus'])));
          return;
        }
        final r = p();
        expect([for (final x in r) x.toJson()], c['attendu']);
        expect(r.fold<int>(0, (a, x) => a + x.montant), c['base'], reason: 'les paiements totalisent la base');
      });
    }
  });

  group('groupe de taxe par ligne', () {
    for (final c in liste(j['groupes'])) {
      test('${c['nom']}', () {
        final map = mecefLireGroupesTaxeParCategorie(c['reglage']);
        expect(mecefGroupeTaxeDeLigne((c['ligne'] as Map).cast(), map, '${c['defaut']}'), c['attendu']);
      });
    }
    test('le paramètre est déclaré, daté, à valider, graine vide', () {
      final d = definitionsParametres.singleWhere((x) => x.cle == mecefCleEmecefGroupesTaxeParCategorie);
      expect(d.defaut, '');
      expect(d.famille, 'mecef');
      expect(d.source, contains('à valider'));
    });
    test('l’émission fige le groupe sur chaque ligne ; MECeF fermé ou rien de réglé : aucun champ', () {
      List<F> lignes() => [
            ligneSaisie(nature: 'analyse', designation: 'A', quantite: 1, prixUnitaire: 1000),
            ligneSaisie(nature: 'acte', designation: 'B', quantite: 1, prixUnitaire: 2000),
          ];
      ResultatEmission e({bool mecef = true, Map<String, String> map = const {}, String defaut = ''}) => emettreFacture(
          patient: {'id': 'P', 'nom': 'ESSAI', 'prenom': 'Un', 'code': 'E/1'},
          lignes: lignes(),
          dateRepartition: '2026-12-06',
          dateFacture: '2026-12-06',
          type: 'externe',
          mode: 'especes',
          rangDebut: 0,
          mecefActif: mecef,
          groupesTaxeParCategorie: map,
          groupeTaxeDefaut: defaut);
      final ls = liste(e(map: {'analyse': 'Z'}, defaut: 'X').pieces.single['lignes']);
      expect([for (final l in ls) l['groupeTaxe']], ['Z', 'X']);
      expect(liste(e().pieces.single['lignes']).any((l) => l.containsKey('groupeTaxe')), isFalse);
      expect(liste(e(mecef: false, defaut: 'X').pieces.single['lignes']).any((l) => l.containsKey('groupeTaxe')), isFalse);
      // La fonction des montants transporte le groupe figé jusqu'à la demande.
      final m = mecefMontants(lignes: [for (final l in ls) ligneVersMecef(l)]).montants!;
      expect([for (final l in m.lignes) l.groupeTaxe], ['Z', 'X']);
    });
  });

  group('préparation de la normalisation', () {
    F piece([F plus = const {}]) => {
          'numero': 'FN-1',
          'montantTTC': 4000,
          'partAssurance': 4000,
          'partPatient': 0,
          'montantPaye': 0,
          'lignes': [
            {'designation': 'a', 'quantite': 1, 'prixUnitaire': 4000, 'montant': 4000, 'partAssureur': 4000, 'partPatient': 0}
          ],
          ...plus
        };
    test('une facture 100 % assureur se normalise, sans encaissement, sur son total', () {
      final p = preparerNormalisation(piece(), facturePatient: true);
      expect(p.ok, isTrue);
      expect(p.montants!.base, 4000);
    });
    test('LA FACTURE À CRÉDIT PATIENT se normalise dès l’émission (06/12/2026) ; hors facture d’un patient, une vente attend son règlement', () {
      final p = preparerNormalisation(piece({'partAssurance': 3000, 'partPatient': 1000, 'lignes': null}), facturePatient: true);
      expect(p.ok, isTrue, reason: '${p.refus}');
      expect(preparerNormalisation(piece({'partAssurance': 3000, 'partPatient': 1000, 'lignes': null})).refus!.code, 'VENTE_NON_ENCAISSEE');
    });
    test('la facture complémentaire (rang 2) ne se normalise pas : refus nommé', () {
      final p = preparerNormalisation(piece({'rangAssurance': 2, 'factureParenteNumero': 'FN-0', 'montantPaye': 600}), facturePatient: true);
      expect(p.refus!.code, codeRang2NonNormalisee);
      expect(p.refus!.motif, contains('FN-0'));
      expect(p.refus!.geste, isNotEmpty);
    });
    test('une pièce entièrement prise en charge au titre du personnel n’a pas de base : refus nommé', () {
      final p = preparerNormalisation({
        'numero': 'FN-2', 'montantTTC': 2000, 'montantPaye': 1,
        'lignes': [
          {'designation': 'a', 'quantite': 1, 'prixUnitaire': 2000, 'montant': 2000, 'partPersonnel': 2000}
        ]
      }, facturePatient: true);
      expect(p.refus!.code, codeSansBaseMecef);
    });
    test('la n°2 porte le numéro et le code de la n°1, seulement quand la n°1 est réellement normalisée', () {
      expect(champsMecefDeLaParente({'numero': 'FN-0', 'statutMecef': 'en_attente'}), isEmpty);
      final c = champsMecefDeLaParente({'numero': 'FN-0', 'statutMecef': 'valide', 'numeroMecef': 'CODE-ESSAI', 'codeMecefDgi': 'CODE-ESSAI', 'nimMecef': 'NIM-ESSAI'});
      expect(c, {'mecefParenteNumero': 'FN-0', 'numeroMecefParente': 'CODE-ESSAI', 'codeMecefDgiParente': 'CODE-ESSAI', 'nimMecefParente': 'NIM-ESSAI'});
    });
  });

  group('avoirs réellement transmis', () {
    final ref = ReferentielEmcf(dateEffet: '2026-01-01', typesFacture: const [EntreeEmcf('FV'), EntreeEmcf('FA', avoir: true)], groupesTaxe: const [EntreeEmcf('X')], groupesAib: const [], modesPaiement: const [EntreeEmcf('ESPECES'), EntreeEmcf('CREDIT')]);
    DemandeFacture demande(String type, {String? reference}) => DemandeFacture(
        ifuEmetteur: '0000000000000', type: type, lignes: const [LigneFacture(nom: 'a', prix: 1000, quantite: 1, groupeTaxe: 'X')], paiements: const [PaiementFacture('ESPECES', 1000)], operateur: 'Essai', reference: reference);
    test('l’avoir (FA) référence le CODE MECeF de la facture de vente et reçoit son propre code', () async {
      final ad = AdaptateurMecefSimule(referentiel: ref);
      final fv = await ad.finaliser((await ad.ouvrirFacture(demande('FV'))).uid);
      final ouverte = await ad.avoir(demande('FA', reference: fv.codeMecefDgi));
      final fa = await ad.finaliser(ouverte.uid);
      expect(fa.codeMecefDgi, isNot(fv.codeMecefDgi));
      expect(fa.simulation, isTrue);
    });
    test('un avoir sans référence, ou sur une facture non finalisée, est refusé en le nommant', () async {
      final ad = AdaptateurMecefSimule(referentiel: ref);
      expect(demande('FA').refusLocalSelon(ref)!.code, mecefCodeDemande);
      expect(() => ad.avoir(demande('FA', reference: 'CODE-INCONNU')), throwsA(isA<ErreurMecef>().having((e) => e.refus.code, 'code', mecefCodeRefusDgi)));
    });
    test('l’avoir MECeF ne se dit jamais « valide » avant le code rendu', () {
      final a = avoirMecef(
          facture: {'id': 'F1', 'numero': 'FN-1', 'montantTTC': 5000, 'statutMecef': 'valide', 'numeroMecef': 'CODE-ESSAI'},
          saisie: {'factureId': 'F1', 'date': '2026-12-06', 'montant': 1000, 'motif': 'Erreur de facturation'},
          avoirs: const []);
      expect(a.fiche['statutMecef'], 'en_attente');
      expect(a.emission.avoir['statutMecef'], 'en_attente');
    });
  });

  group('annulation d’une facture normalisée = avoir MECeF (E11 corrigé)', () {
    F saisie() => {'factureId': 'F1', 'nature': 'Annulation', 'date': '2026-12-06', 'montant': 5000, 'motif': 'Doublon', 'autorisePar': 'Direction'};
    final normalisee = <String, Object?>{'id': 'F1', 'numero': 'FN-1', 'montantTTC': 5000, 'montantPaye': 5000, 'statutPaiement': 'soldee', 'statutMecef': 'valide', 'numeroMecef': 'CODE-ESSAI'};
    test('un avoir du reste de la pièce est émis, en attente ; le statut fiscal de la facture n’est pas basculé', () {
      final op = enregistrerOperation(saisie: saisie(), facture: normalisee, remboursements: const [], idAvoir: 'AVR1', jour: '2026-12-06', utilisateur: 'Essai');
      expect(op.avoir, isNotNull);
      expect(op.avoir!.avoir['montant'], 5000);
      expect(op.avoir!.avoir['statutMecef'], 'en_attente');
      expect(op.avoir!.avoir['factureId'], 'F1');
      expect(op.remboursement['avoirId'], 'AVR1');
      expect(op.remboursement['avoirNumero'], op.avoir!.avoir['reference']);
      expect(op.patchFacture!.containsKey('statutMecef'), isFalse, reason: 'jamais une simple bascule');
      expect(op.patchFacture!['annulee'], isTrue);
      expect(op.patchFacture!['annuleeParAvoir'], op.avoir!.avoir['reference']);
      // RG-10 : la contre-passation est équilibrée.
      final e = op.avoir!.ecritures;
      expect(e.fold<num>(0, (a, x) => a + (x['debit'] as num)), e.fold<num>(0, (a, x) => a + (x['credit'] as num)));
    });
    test('des avoirs existent déjà : l’annulation ne contre-passe que le reste ; plus rien : refus nommé', () {
      final deja = [
        {'id': 'AVR0', 'factureId': 'F1', 'montant': 2000, 'statut': 'actif', 'reference': 'AV-2026-0001', 'date': '2026-12-01'}
      ];
      final op = enregistrerOperation(saisie: saisie(), facture: normalisee, remboursements: const [], avoirs: deja, idAvoir: 'AVR1', jour: '2026-12-06', utilisateur: 'Essai');
      expect(op.avoir!.avoir['montant'], 3000);
      final tout = [
        {'id': 'AVR0', 'factureId': 'F1', 'montant': 5000, 'statut': 'actif', 'reference': 'AV-2026-0001', 'date': '2026-12-01'}
      ];
      expect(() => enregistrerOperation(saisie: saisie(), facture: normalisee, remboursements: const [], avoirs: tout, idAvoir: 'AVR1', jour: '2026-12-06', utilisateur: 'Essai'),
          throwsA(isA<RefusOperation>().having((r) => r.motif, 'motif', contains(codeAnnulationDejaContrepassee))));
    });
    test('une pièce jamais normalisée : aucun avoir MECeF, l’ancienne voie', () {
      final op = enregistrerOperation(saisie: saisie(), facture: {...normalisee, 'statutMecef': 'en_attente', 'numeroMecef': null}, remboursements: const []);
      expect(op.avoir, isNull);
      // Décision de la Direction du 06/12/2026 : jamais normalisée puis annulée = « Sans objet ».
      expect(op.patchFacture!['statutMecef'], 'sans_objet');
    });
    test('MECeF fermé : aucun avoir MECeF, aucun statut fiscal touché', () {
      final op = enregistrerOperation(saisie: saisie(), facture: normalisee, remboursements: const [], mecefActif: false);
      expect(op.avoir, isNull);
      expect(op.patchFacture!.containsKey('statutMecef'), isFalse);
    });
  });

  test('la facture normalisée imprimée ne somme pas la part du personnel', () {
    final f = factureNormalisee({
      'numero': 'FN-9', 'type': 'externe', 'montantTTC': 8000,
      'lignes': [
        {'designation': 'a', 'quantite': 1, 'prixUnitaire': 6000, 'partPersonnel': 6000},
        {'designation': 'b', 'quantite': 1, 'prixUnitaire': 2000},
      ]
    }, const ParamFiscal(), facturePatient: true);
    expect(f.netAPayer, 2000);
    final totaux = {for (final l in f.totaux.lignes) '${l['k']}': l['v']};
    expect(totaux.keys, contains('Prise en charge du personnel (gratuite, hors base)'));
    expect(totaux['TOTAL TTC'], isNot(contains('8')));
  });

  group('client libre (RL-CL, Direction, 06/12/2026)', () {
    test('RL-CL-01/03 : 100 % au comptant, en un ou plusieurs modes ; sinon refus nommé', () {
      expect(refusReglementClientLibre(total: 5000, encaisse: 5000, modes: ['especes']), isNull);
      expect(refusReglementClientLibre(total: 5000, encaisse: 5000, modes: ['especes', 'mobile_money', 'tpe']), isNull);
      final partiel = refusReglementClientLibre(total: 5000, encaisse: 3000, modes: ['especes'])!;
      expect(partiel.code, codeClientLibreComptant);
      expect(partiel.motif, contains('Un Client libre doit régler 100 % au comptant'));
      expect(partiel.motif, contains('pour un différé, ouvrir un dossier patient'));
      expect(partiel.geste, isNotEmpty);
      expect(refusReglementClientLibre(total: 5000, encaisse: 5000, modes: ['especes'], differe: true)!.code, codeClientLibreComptant);
      expect(refusReglementClientLibre(total: 5000, encaisse: 6000, modes: ['especes'])!.code, codeClientLibreComptant);
    });
    test('RL-CL-04/05 : ni chèque, ni virement, ni crédit patient, ni avance', () {
      expect(refusReglementClientLibre(total: 5000, encaisse: 5000, modes: ['cheque'])!.code, codeClientLibreSansCheque);
      expect(refusReglementClientLibre(total: 5000, encaisse: 5000, modes: ['especes', 'Virement bancaire'])!.code, codeClientLibreSansCheque);
      expect(refusReglementClientLibre(total: 5000, encaisse: 5000, modes: ['credit_patient'])!.code, codeClientLibreSansCredit);
      expect(refusReglementClientLibre(total: 5000, encaisse: 5000, modes: ['Avance'])!.code, codeClientLibreSansCredit);
    });
    final libre = <String, Object?>{'id': 'F1', 'numero': 'FN-1', 'montantTTC': 5000, 'montantPaye': 5000, 'clientLibre': true, 'statutMecef': 'valide', 'numeroMecef': 'CODE-ESSAI'};
    List<Map<String, Object?>> ligne() => [
          {'designation': 'a', 'montant': 1000}
        ];
    test('RL-CL-09 : l’avoir d’un client libre est un remboursement direct en caisse, jamais un crédit patient (refus nommé)', () {
      expect(() => emettreAvoir(facture: libre, idAvoir: 'A1', lignes: ligne(), motif: 'x', jour: '2026-12-06', utilisateur: 'Essai', remboursement: 'creance'),
          throwsA(isA<RefusAvoir>().having((r) => r.code, 'code', codeAvoirClientLibreSansCredit)));
      final a = emettreAvoir(facture: libre, idAvoir: 'A1', lignes: ligne(), motif: 'x', jour: '2026-12-06', utilisateur: 'Essai', remboursement: 'especes');
      expect(a.avoir['remboursement'], 'especes');
      expect(a.ecritures.last['compte'], '571100', reason: 'la caisse rend l’argent : aucun crédit patient');
      // L'annulation et l'avoir MECeF d'un client libre prennent d'office le remboursement direct.
      final op = enregistrerOperation(
          saisie: {'factureId': 'F1', 'nature': 'Annulation', 'date': '2026-12-06', 'montant': 5000, 'motif': 'Doublon', 'autorisePar': 'Direction'},
          facture: libre, remboursements: const [], idAvoir: 'A2', jour: '2026-12-06', utilisateur: 'Essai');
      expect(op.avoir!.avoir['remboursement'], 'especes');
      expect(avoirMecef(facture: libre, saisie: {'factureId': 'F1', 'date': '2026-12-06', 'montant': 1000, 'motif': 'Erreur'}, avoirs: const []).emission.avoir['remboursement'], 'especes');
    });
    test('RL-CL-12 : « Convertir en dossier patient » tant que la facture n’est pas normalisée ; refus nommé ensuite (RL-CL-08)', () {
      final patient = {'id': 'P9', 'nom': 'ESSAI', 'prenom': 'Un', 'code': 'E/9'};
      final ok = convertirClientLibreEnPatient({...libre, 'statutMecef': 'en_attente', 'numeroMecef': null}, patient, par: 'Essai', le: '2026-12-06');
      expect(ok.refus, isNull);
      expect(ok.patch!['patientId'], 'P9');
      expect(ok.patch!['clientLibre'], isFalse);
      expect(ok.patch!['convertiDepuisClientLibre'], isTrue);
      expect(convertirClientLibreEnPatient(libre, patient, par: 'Essai', le: '2026-12-06').refus!.code, codeConversionFactureNormalisee);
      expect(convertirClientLibreEnPatient({...libre, 'clientLibre': false}, patient, par: 'Essai', le: '2026-12-06').refus!.code, codeConversionPasClientLibre);
    });
  });

  group('prise en charge du personnel : NON FISCALISÉE (Direction, 06/12/2026)', () {
    final bon = <String, Object?>{
      'numero': 'FN-7', 'montantTTC': 3000, 'montantPaye': 0, 'priseEnChargePersonnel': true,
      'lignes': [
        {'designation': 'Consultation', 'quantite': 1, 'prixUnitaire': 3000, 'montant': 3000, 'partPersonnel': 3000}
      ]
    };
    test('une pièce 100 % personnel ne se normalise jamais (refus nommé, rien à transmettre) ; une pièce mixte reste une vente', () {
      expect(estBonPriseEnChargePersonnel(bon), isTrue);
      expect(preparerNormalisation(bon, facturePatient: true).refus!.code, codeSansBaseMecef);
      expect(preparerNormalisation({...bon, 'montantPaye': 3000}, facturePatient: true).refus!.code, codeSansBaseMecef);
      expect(estBonPriseEnChargePersonnel({'montantTTC': 3000, 'priseEnChargePersonnel': true, 'lignes': [
        {'designation': 'a', 'prixAValoriser': true}
      ]}), isTrue, reason: 'une ligne à valoriser ne fait pas une vente');
      expect(estBonPriseEnChargePersonnel({'montantTTC': 3000, 'lignes': [
        {'designation': 'a', 'quantite': 1, 'prixUnitaire': 3000, 'montant': 3000, 'partPersonnel': 1000}
      ]}), isFalse);
      expect(estBonPriseEnChargePersonnel({'montantTTC': 3000, 'partPatient': 3000}), isFalse);
    });
  });
}
