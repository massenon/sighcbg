// L'ÉTAT DE CAISSE PAR JOUR ET PAR MODALITÉ, le RAPPROCHEMENT MOBILE MONEY, l'égalité total des versements / lignes cochées (Direction de Baguidi, 23/11/2026).
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

Map<String, Object?> vers(String id, String jour, num montant, String type, {String? op, String ref = '', String sens = 'versement', String? annule, String? dateHeure, String statut = 'actif'}) => {
      'id': id,
      'numero': 'VRS-2026-$id',
      'factureId': 'F-$id',
      'factureNumero': 'FN-$id',
      'sens': sens,
      if (annule != null) 'annule': annule,
      'montant': montant,
      'type': type,
      'typeLibelle': type == 'especes' ? 'Espèces' : (type == 'tpe' ? 'TPE' : 'Mobile Money'),
      if (op != null) 'modaliteLibelle': op,
      if (ref.isNotEmpty) 'reference': ref,
      'date': jour,
      'dateHeure': dateHeure ?? '${jour}T10:00:00.000',
      'statut': statut,
    };

DroitsGestes droits([List<Map<String, Object?>> f = const []]) => DroitsGestes(fiches: f);

void main() {
  group('état de caisse par jour et par modalité', () {
    final journal = [
      vers('1', '2026-11-23', 5000, 'mobile_money', op: 'MTN', ref: 'A1'),
      vers('2', '2026-11-23', 3000, 'mobile_money', op: 'Moov', ref: 'B1'),
      vers('3', '2026-11-23', 2000, 'mobile_money', op: 'MTN', ref: 'A2'),
      vers('4', '2026-11-23', 4000, 'especes'),
      vers('5', '2026-11-23', 1500, 'tpe'),
      vers('6', '2026-11-22', 9000, 'especes'),
      // Annulation du versement 2 (Moov, 3 000) le 23.
      vers('7', '2026-11-23', 3000, 'mobile_money', op: 'Moov', ref: 'B1', sens: 'contrepassation', annule: '2'),
      // Un versement archivé n'existe pas.
      vers('8', '2026-11-23', 700, 'especes', statut: 'archive'),
    ];

    test('par modalité : mobile money par opérateur, espèces, TPE ; nombre ; total général = somme des lignes ; contre-passations déduites', () {
      final e = etatCaisseParModalite(journal, debut: '2026-11-23');
      final l = {for (final x in e.lignes) x.libelle: x};
      expect(l.keys.toSet(), {'Mobile Money — MTN', 'Mobile Money — Moov', 'Espèces', 'TPE (carte bancaire)'});
      expect(l['Mobile Money — MTN']!.encaisse, 7000);
      expect(l['Mobile Money — MTN']!.nombre, 2);
      expect(l['Mobile Money — Moov']!.encaisse, 3000);
      expect(l['Mobile Money — Moov']!.contrepasse, 3000);
      expect(l['Mobile Money — Moov']!.net, 0);
      expect(l['Mobile Money — Moov']!.nombreContrepassations, 1);
      expect(l['Espèces']!.net, 4000, reason: 'le 22 et l’archivé n’y sont pas');
      expect(e.nombreVersements, 5);
      expect(e.totalEncaisse, 7000 + 3000 + 4000 + 1500);
      expect(e.totalContrepasse, 3000);
      expect(e.totalNet, 12500);
      expect(e.totalNet, e.lignes.fold<num>(0, (a, x) => a + x.net), reason: 'le total général est EXACTEMENT la somme des lignes');
    });

    test('une période : les jours s’additionnent ; fin vide = le seul jour', () {
      final e = etatCaisseParModalite(journal, debut: '2026-11-22', fin: '2026-11-23');
      expect(e.lignes.firstWhere((x) => x.libelle == 'Espèces').encaisse, 13000);
      expect(etatCaisseParModalite(journal, debut: '2026-11-22').totalNet, 9000);
      expect(etatCaisseParModalite(journal, debut: '2026-11-01', fin: '2026-11-21').lignes, isEmpty);
    });

    test('hors jour : contre-passation d’un versement d’un autre jour, versement saisi à une date qui n’est pas celle de son horodatage', () {
      final j = [
        vers('1', '2026-11-22', 5000, 'mobile_money', op: 'MTN', ref: 'A1'),
        vers('2', '2026-11-23', 5000, 'mobile_money', op: 'MTN', ref: 'A1', sens: 'contrepassation', annule: '1'),
        vers('3', '2026-11-23', 800, 'especes', dateHeure: '2026-11-24T08:00:00.000'),
        vers('4', '2026-11-23', 100, 'especes'),
      ];
      final e = etatCaisseParModalite(j, debut: '2026-11-23');
      expect(e.horsJour.length, 2);
      final c = e.horsJour.firstWhere((h) => h.sens == sensContrepassation);
      expect(c.dateOrigine, '2026-11-22');
      expect(c.montant, 5000);
      expect(e.horsJour.firstWhere((h) => h.sens == sensVersement).montant, 800);
      // Sur la période qui contient les deux jours, la contre-passation n'est plus hors jour.
      expect(etatCaisseParModalite(j, debut: '2026-11-22', fin: '2026-11-23').horsJour.where((h) => h.sens == sensContrepassation), isEmpty);
    });

    test('les libellés des types viennent des fiches quand elles existent', () {
      final e = etatCaisseParModalite([vers('1', '2026-11-23', 100, 'especes')], debut: '2026-11-23', typesFiches: [
        {'id': 'TV01', 'code': 'especes', 'libelle': 'Cash caisse', 'actif': true}
      ]);
      expect(e.lignes.single.libelle, 'Cash caisse');
    });
  });

  group('rapprochement mobile money', () {
    final journal = [
      vers('1', '2026-11-23', 5000, 'mobile_money', op: 'MTN', ref: 'MP26.1234'),
      vers('2', '2026-11-23', 3000, 'mobile_money', op: 'Moov', ref: 'MV-77'),
      vers('3', '2026-11-23', 2000, 'especes'),
      vers('4', '2026-11-23', 1000, 'mobile_money', op: 'MTN', ref: 'ANNULE-1'),
      vers('5', '2026-11-23', 1000, 'mobile_money', op: 'MTN', ref: 'ANNULE-1', sens: 'contrepassation', annule: '4'),
    ];
    ResultatRapprochement lancer(List<LigneReleve> r, {Iterable<Map<String, Object?>> existants = const [], String role = 'comptable', List<Map<String, Object?>>? v}) => rapprocherMobileMoney(
        releve: r, versements: v ?? journal, rapprochements: existants, gestes: droits(), role: role, auteur: 'Compta 1', maintenant: '2026-11-23T15:00:00.000');

    test('à rapprocher : mobile money en vigueur seulement (ni espèces, ni annulé)', () {
      expect(versementsARapprocher(journal, const []).map((v) => v['id']), ['1', '2']);
      expect(versementsARapprocher(journal, [{'versementId': '1', 'statut': 'actif'}]).map((v) => v['id']), ['2']);
    });

    test('référence ET montant concordent : une fiche de rapprochement (date, auteur, rôle) ; le versement n’est pas réécrit', () {
      final r = lancer([const LigneReleve(reference: ' mp26.1234 ', montant: 5000)]);
      expect(r.nombreRapproches, 1);
      final f = r.fiches.single;
      expect(f['versementId'], '1');
      expect(f['auteur'], 'Compta 1');
      expect(f['role'], 'comptable');
      expect(f['date'], '2026-11-23');
      expect(f['montant'], 5000);
      expect(journal.first.containsKey('rapproche'), isFalse);
    });

    test('écarts nommés : référence inconnue, montant différent, doublon (déjà rapproché, relevé, versements), vide, montant invalide, versement annulé', () {
      final r = lancer([
        const LigneReleve(reference: 'INCONNUE', montant: 100),
        const LigneReleve(reference: 'MV-77', montant: 2999),
        const LigneReleve(reference: '', montant: 100),
        const LigneReleve(reference: 'MV-77', montant: 0),
        const LigneReleve(reference: 'MV-77', montant: 12.5),
        const LigneReleve(reference: 'ANNULE-1', montant: 1000),
      ]);
      expect(r.issues.map((i) => i.refus?.code), [
        codeRapprochementReferenceInconnue,
        codeRapprochementMontantDifferent,
        codeRapprochementReferenceVide,
        codeRapprochementMontantInvalide,
        codeRapprochementMontantInvalide,
        codeRapprochementReferenceInconnue,
      ]);
      expect(r.fiches, isEmpty);
      expect(r.issues.every((i) => i.refus!.geste.isNotEmpty && i.refus!.motif.isNotEmpty), isTrue);
      // Déjà rapproché.
      final deja = lancer([const LigneReleve(reference: 'MV-77', montant: 3000)], existants: [{'versementId': '2', 'statut': 'actif'}]);
      expect(deja.issues.single.refus!.code, codeRapprochementDejaFait);
      // Doublon dans le relevé : la 2e ligne est refusée, la 1re passe.
      final dr = lancer([const LigneReleve(reference: 'MV-77', montant: 3000), const LigneReleve(reference: 'mv-77', montant: 3000)]);
      expect(dr.issues.map((i) => i.refus?.code), [null, codeRapprochementDoublonReleve]);
      // Deux versements en vigueur portent la même référence.
      final dv = lancer([const LigneReleve(reference: 'MV-77', montant: 3000)], v: [...journal, vers('9', '2026-11-23', 3000, 'mobile_money', op: 'Moov', ref: 'MV-77')]);
      expect(dv.issues.single.refus!.code, codeRapprochementDoublonVersements);
    });

    test('une ligne en écart n’empêche pas les concordantes', () {
      final r = lancer([const LigneReleve(reference: 'MP26.1234', montant: 5000), const LigneReleve(reference: 'X', montant: 1)]);
      expect(r.nombreRapproches, 1);
      expect(r.nombreEcarts, 1);
    });

    test('geste réservé : comptable, DAF, administrateur ; ni le caissier ; une fiche de rôle accorde ou retire', () {
      final g = droits();
      expect(g.peut('comptable', gesteRapprocherMobileMoney), isTrue);
      expect(g.peut('da', gesteRapprocherMobileMoney), isTrue);
      expect(g.peut('admin', gesteRapprocherMobileMoney), isTrue);
      expect(g.peut('caissier', gesteRapprocherMobileMoney), isFalse);
      final r = lancer([const LigneReleve(reference: 'MP26.1234', montant: 5000)], role: 'caissier');
      expect(r.issues.single.refus!.code, codeRapprochementGesteReserve);
      expect(r.issues.single.refus!.geste, gesteRapprocherMobileMoney);
      expect(r.fiches, isEmpty);
      final accorde = DroitsGestes(fiches: [{'id': 'R1', 'role': 'caissier', 'droitsGestes': {gesteRapprocherMobileMoney: true}}]);
      expect(accorde.peut('caissier', gesteRapprocherMobileMoney), isTrue);
      final retire = DroitsGestes(fiches: [{'id': 'R2', 'role': 'comptable', 'droitsGestes': {gesteRapprocherMobileMoney: false}}]);
      expect(retire.peut('comptable', gesteRapprocherMobileMoney), isFalse);
    });

    test('lecture d’un relevé collé : « réf ; montant », tabulation, espaces, milliers', () {
      final l = lireReleve('MP26.1234;5000\n\nMV-77\t3 000\nA B;1 200 FCFA\nSANSMONTANT');
      expect(l.map((x) => x.reference), ['MP26.1234', 'MV-77', 'A B', 'SANSMONTANT']);
      expect(l[0].montant, 5000);
      expect(l[1].montant, 3000);
      expect(l[2].montant, 1200);
      expect(l[3].montant.isNaN, isTrue);
      expect(lireReleve('REF 1;1 200').single.montant, 1200);
    });

    test('la garde : un rapprochement s’ajoute, il ne se modifie ni ne s’archive', () {
      expect(gardeRapprochement('inserer', const {}), isNull);
      expect(gardeRapprochement('modifier', const {}), contains(codeRapprochementNonModifiable));
      expect(gardeRapprochement('archiver', const {}), isNotNull);
    });
  });

  group('égalité total des versements / lignes cochées, trop-perçu, mobile money', () {
    Map<String, Object?> facture() => {
          'id': 'F1', 'numero': 'FN-1', 'patient': 'P', 'date': '2026-11-23', 'montantTTC': 8000, 'partPatient': 8000, 'partAssurance': 0, 'montantPaye': 0, 'reliquat': 8000, 'statutPaiement': 'impayee',
          'lignes': [
            {'id': 'L1', 'designation': 'A', 'categorie': 'analyse', 'quantite': 1, 'prixUnitaire': 5000, 'partPatient': 5000, 'partAssureur': 0, 'statutPaiement': 'du'},
            {'id': 'L2', 'designation': 'B', 'categorie': 'consultation', 'quantite': 1, 'prixUnitaire': 3000, 'partPatient': 3000, 'partAssureur': 0, 'statutPaiement': 'du'},
          ],
        };
    ResultatVersements r(List<VersementSaisi> v, List<String> l, {Iterable<Map<String, Object?>> types = const []}) =>
        reglerParVersements(facture(), v, lignes: l, aujourdhui: '2026-11-23', maintenant: '2026-11-23T10:00:00.000', utilisateur: 'c', typesFiches: types);
    const momo = VersementSaisi(montant: 5000, type: 'mobile_money', modalite: 'MV01', reference: 'R-1');

    test('égal : accepté ; inférieur : VERSEMENTS_ECART_LIGNES ; supérieur : VERSEMENT_SUPERIEUR_AU_DU ; rien n’est écrit sur un refus', () {
      final ok = r([momo, const VersementSaisi(montant: 3000, type: 'especes')], ['L1', 'L2']);
      expect(ok.ok, isTrue);
      expect(ok.versements.fold<num>(0, (a, v) => a + (v['montant']! as num)), 8000);
      // Une écriture équilibrée par versement, au compte de sa modalité.
      expect(ok.ecritures.fold<num>(0, (a, e) => a + (e['debit']! as num)), ok.ecritures.fold<num>(0, (a, e) => a + (e['credit']! as num)));
      final moins = r([momo], ['L1', 'L2']);
      expect(moins.refusCode, codeVersementsEcartLignes);
      final plus = r([momo, const VersementSaisi(montant: 3001, type: 'especes')], ['L1', 'L2']);
      expect(plus.refusCode, 'VERSEMENT_SUPERIEUR_AU_DU');
      expect(plus.versements, isEmpty);
      expect(plus.ecritures, isEmpty);
    });

    test('la référence du Mobile Money est exigée même si la fiche du type ne l’exige pas', () {
      final types = [
        for (final t in typesVersementSemence()) {...t, 'referenceExigee': false}
      ];
      expect(typesVersementEnService(types).firstWhere((t) => t.code == codeTypeMobileMoney).referenceExigee, isTrue);
      expect(typesVersementEnService(types).firstWhere((t) => t.code == 'especes').referenceExigee, isFalse);
      final sans = r([const VersementSaisi(montant: 8000, type: 'mobile_money', modalite: 'MV01')], ['L1', 'L2'], types: types);
      expect(sans.refusCode, codeVersementReferenceExigee);
    });

    test('montant entier strictement positif', () {
      expect(r([const VersementSaisi(montant: 0, type: 'especes')], ['L1']).refusCode, codeVersementMontant);
      expect(r([const VersementSaisi(montant: 5000.5, type: 'especes')], ['L1']).refusCode, codeVersementMontant);
    });
  });
}
