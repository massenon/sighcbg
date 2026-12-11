// Les états de la liasse CALCULÉS DEPUIS LE JOURNAL quand aucune liasse n'est déposée (11/12/2026) et l'import de la liasse ou du classeur depuis un classeur Excel :
// rejoués sur `test/vecteurs/etats_journal.json` et `test/vecteurs/documents_fiscaux_classeur.json`.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

Map<String, Object?> _vecteurs(String nom) => (jsonDecode(File('test/vecteurs/$nom').readAsStringSync()) as Map).cast<String, Object?>();
List<Map<String, Object?>> _fiches(Object? l) => [for (final x in (l as List)) (x as Map).cast<String, Object?>()];
double? _d(Object? v) => (v as num?)?.toDouble();

List<FeuilleFiscale> _feuilles(Object? l) => [
      for (final f in (l as List).cast<Map>())
        (nom: '${f['nom']}', lignes: [for (final r in (f['lignes'] as List)) List<Object?>.of(r as List)])
    ];

void main() {
  final v = _vecteurs('etats_journal.json');
  tearDown(DocumentsFiscaux.debrancher);

  group('premier exercice de la clinique : réglage daté, oui/non + date de début (aucune liasse vide engendrée)', () {
    test('les deux paramètres sont définis en base, défaut « non » et date vide', () {
      expect(definitionDeParametre(cpcClePremierExercice)?.defaut, false);
      expect(definitionDeParametre(cpcClePremierExerciceDebut)?.defaut, '');
    });
    for (final c in _fiches(v['premierExercice'])) {
      test('${c['nom']}', () {
        final r = cpcPremierExercice(_fiches(c['fiches']), '${c['date']}');
        final a = c['attendu'] as Map;
        expect([r.premier, r.debut], [a['premier'], a['debut']]);
      });
    }
  });

  group('contrôle du tableau des flux : variation calculée = trésorerie de clôture − d’ouverture', () {
    for (final c in _fiches(v['controleTresorerie'])) {
      test('${c['nom']}', () {
        final r = CpcControleTresorerie(ouverture: _d(c['ouverture'])!, cloture: _d(c['cloture'])!, variationFlux: _d(c['variationFlux'])!);
        final a = (c['attendu'] as Map);
        expect(r.variationSoldes, closeTo(_d(a['variationSoldes'])!, 1e-9));
        expect(r.ecart, closeTo(_d(a['ecart'])!, 1e-9));
        expect(r.concordant, a['concordant']);
      });
    }
  });

  group('totaux du bilan calculé', () {
    for (final c in _fiches(v['bilanCalcule'])) {
      test('${c['nom']}', () {
        final r = cpcBilanCalcule(_fiches(c['actif']), _fiches(c['passif']), _fiches(c['source']));
        final a = (c['attendu'] as Map);
        expect([r.totalActif, r.totalPassif, r.resultatEnInstance, r.ecart], [_d(a['totalActif']), _d(a['totalPassif']), _d(a['resultatEnInstance']), _d(a['ecart'])]);
      });
    }
  });

  group('exercice de référence calculé depuis le journal', () {
    for (final c in _fiches(v['referenceJournal'])) {
      test('${c['nom']}', () {
        final r = cpcReferenceDepuisJournal(_fiches(c['ecritures']), c['annee'] as int);
        final a = c['attendu'] as Map?;
        if (a == null) {
          expect(r, isNull, reason: 'non calculable : jamais des zéros');
          return;
        }
        expect(r, isNotNull);
        List<double> l(Object? x) => [for (final y in (x as List)) (y as num).toDouble()];
        expect(r!.chiffreAffaires, l(a['chiffreAffaires']));
        expect(r.charges, l(a['charges']));
        expect(r.resultat, l(a['resultat']));
        expect([r.totalChiffreAffaires, r.totalCharges, r.totalResultat], [_d(a['totalChiffreAffaires']), _d(a['totalCharges']), _d(a['totalResultat'])]);
        expect([r.nbLignes, r.brouillons], [a['nbLignes'], a['brouillons']]);
      });
    }
  });

  group('sans liasse importée : le gabarit du formulaire, aucun montant déposé', () {
    test('les feuillets ont leurs lignes et leurs préfixes, sans aucun montant ni écart du document', () {
      DocumentsFiscaux.brancher(() => const []);
      expect(cpcLiasseDeposee, isFalse);
      expect(DocumentsFiscaux.liasse['RESULTAT'], isEmpty, reason: 'la liasse déposée reste vide : le gabarit ne se fait pas passer pour un dépôt');
      expect([for (final l in cpbLignesResultat) l.ref], containsAll(['TA', 'XB', 'XD', 'XI']));
      expect([for (final l in cpbLignesFlux) l.cle], containsAll(['ZA', 'FA', 'BF', 'ZB', 'ZG', 'ZH']));
      expect(cpcLiasseDonnees.bilanActif, isNotEmpty);
      expect(cpcLiasseDonnees.bilanPassif, isNotEmpty);
      expect(cpcLiasseDonnees.dispoLignes, isNotEmpty);
      expect(cpcLiasseDonnees.synthese, isEmpty, reason: 'la fiche de synthèse cite le document : non calculable sans lui');
      expect(cpcLiasseDonnees.ecarts, isEmpty);
      for (final l in [...cpbLignesResultat, ...cpbLignesFlux]) {
        expect([l.n, l.n1], [null, null], reason: '${l.ref} : aucun montant déposé dans le gabarit');
      }
      for (final l in [...cpcLiasseDonnees.bilanActif, ...cpcLiasseDonnees.bilanPassif]) {
        for (final k in ['brut', 'amort', 'net', 'netN1']) {
          expect(l[k], isNull, reason: '${l['ref']}.$k');
        }
      }
    });

    test('${(v['feuilletsSansLiasse'] as Map)['nom']}', () {
      DocumentsFiscaux.brancher(() => const []);
      final c = (v['feuilletsSansLiasse'] as Map).cast<String, Object?>();
      final ecr = _fiches(c['ecritures']);
      final annee = c['annee'] as int;
      final a = (c['attendu'] as Map).cast<String, Object?>();
      final res = cpbSourceColonne('resultat', annee, cpbBornesExercice(annee, null), ecr);
      expect(res.depose, isFalse);
      expect([res.val('XB'), res.val('XI')], [_d(a['XB']), _d(a['XI'])]);
      final flux = cpbSourceColonne('flux', annee, cpbBornesExercice(annee, null), ecr);
      expect([flux.val('ZA'), flux.val('ZG'), flux.val('ZH')], [_d(a['ZA']), _d(a['ZG']), _d(a['ZH'])]);
      final ctl = cpcControleTresorerie(flux)!;
      final ca = (a['controle'] as Map);
      expect([ctl.ouverture, ctl.cloture, ctl.variationFlux, ctl.ecart, ctl.concordant], [_d(ca['ouverture']), _d(ca['cloture']), _d(ca['variationFlux']), _d(ca['ecart']), ca['concordant']]);
      // Journal vide : le contrôle est NON CALCULABLE (jamais un « concordant » sur des zéros).
      expect(cpcControleTresorerie(cpbSourceColonne('flux', annee, cpbBornesExercice(annee, null), const [])), isNull);
    });

    test('une liasse importée fait foi : le gabarit s’efface', () {
      final liasse = (jsonDecode(File('../../apps/poste/tool/donnees/liasse_2025_demo.json').readAsStringSync()) as Map).cast<String, Object?>();
      DocumentsFiscaux.brancher(() => [
            docFiscalFiche(genre: docFiscalLiasse, exercice: 2025, dateDepot: '2026-04-30', source: 'test', auteur: 'test', importeLe: '2026-11-17', contenu: liasse)
          ]);
      expect(cpcLiasseDeposee, isTrue);
      expect(cpbLignesResultat.firstWhere((l) => l.ref == 'XB').n, isNotNull);
      expect(cpcLiasseDonnees.synthese, isNotEmpty);
    });
  });

  group('import depuis un classeur Excel : conversion au schéma, même validation stricte, refus nommés à la cellule', () {
    final w = _vecteurs('documents_fiscaux_classeur.json');
    for (final c in _fiches(w['cas'])) {
      test('${c['nom']}', () {
        var f = c['seul'] != null ? _feuilles(c['seul']) : _feuilles(c['base'] == 'liasse' ? w['baseLiasse'] : w['baseClasseur']);
        if (c['retirer'] != null) f = [for (final x in f) if (x.nom != c['retirer']) x];
        if (c['ajouter'] != null) f = [...f, ..._feuilles([c['ajouter']])];
        final rem = c['remplacer'] as Map?;
        if (rem != null) {
          final feuille = f.firstWhere((x) => x.nom == rem['feuille']);
          final ligne = feuille.lignes[(rem['ligne'] as int) - 1];
          while (ligne.length <= (rem['colonne'] as int)) {
            ligne.add('');
          }
          ligne[rem['colonne'] as int] = rem['valeur'];
        }
        final r = lireDocumentFiscalClasseur(f);
        final refus = c['refus'] as Map?;
        if (refus != null) {
          expect(r.refus, isNotNull, reason: 'refus attendu ${refus['code']}');
          expect(r.refus!.code, refus['code'], reason: r.refus!.message);
          if (refus['chemin'] != null) expect(r.refus!.chemin, refus['chemin']);
          expect(r.refus!.geste, isNotEmpty, reason: 'un refus nomme son geste');
          return;
        }
        expect(r.refus, isNull, reason: '${r.refus?.message}');
        final a = (c['attendu'] as Map);
        final d = r.document!;
        expect([d.genre, d.exercice], [a['genre'], a['exercice']]);
        if (a['dateDepot'] != null) expect(d.dateDepotPortee, a['dateDepot']);
        if (a['ifu'] != null) expect((d.contenu['DEPOT'] as Map)['ifu'], a['ifu']);
        if (a['lignesResultat'] != null) expect((d.contenu['RESULTAT'] as List), hasLength(a['lignesResultat']));
        if (a['comptesPassif'] != null) expect(((d.contenu['BILAN_PASSIF'] as List).first as Map)['comptes'], a['comptesPassif']);
        if (a['netPassif'] != null) expect(((d.contenu['BILAN_PASSIF'] as List).first as Map)['net'], a['netPassif']);
        if (a['commentaires'] != null) expect(((d.contenu['DISPONIBILITES'] as Map)['commentaires'] as List), hasLength(a['commentaires']));
        if (a['flux1'] != null) expect((d.contenu['FLUX'] as List)[1], a['flux1']);
        expect((d.contenu['DEPOT'] as Map?)?['exerciceN'] ?? d.contenu['annee'], isA<int>(), reason: 'une année reste un entier (les écrans la lisent comme telle)');
      });
    }

    for (final nom in ['liasse_2025_demo.json', 'classeur_2025_demo.json']) {
      test('aller-retour exact : $nom → feuilles du gabarit → même document', () {
        final doc = (jsonDecode(File('../../apps/poste/tool/donnees/$nom').readAsStringSync()) as Map).cast<String, Object?>();
        final r = lireDocumentFiscalClasseur(docFiscalVersFeuilles(doc));
        expect(r.refus, isNull, reason: '${r.refus?.message}');
        expect(r.document!.contenu, doc);
      });
    }

    test('le modèle à télécharger : feuille d’instructions, gabarit complet ; la liasse pré-remplie de la structure, sans montant ; importé tel quel, il est REFUSÉ (rien n’est complété)', () {
      final m = docFiscalModele(docFiscalLiasse, structure: cpcGabaritLiasse);
      expect(m.first.nom, docFiscalFeuilleInstructions);
      expect([for (final f in m.skip(1)) f.nom], docFiscalEntetesLiasse.keys.toList());
      final resultat = m.firstWhere((f) => f.nom == 'RESULTAT');
      expect(resultat.lignes.first, docFiscalEntetesLiasse['RESULTAT']);
      expect(resultat.lignes.length, greaterThan(30));
      expect(resultat.lignes.skip(1).every((l) => l[6] == '' && l[7] == ''), isTrue, reason: 'aucun montant dans le modèle');
      expect(lireDocumentFiscalClasseur(m).refus, isNotNull);
      final mc = docFiscalModele(docFiscalClasseur);
      expect([for (final f in mc.skip(1)) f.nom], docFiscalEntetesClasseur.keys.toList());
      expect(mc.firstWhere((f) => f.nom == 'CHIFFRE_AFFAIRES').lignes, hasLength(13));
      expect(lireDocumentFiscalClasseur(mc).refus, isNotNull);
    });
  });
}
