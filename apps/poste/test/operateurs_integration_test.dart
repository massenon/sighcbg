import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';

import 'aide_polices.dart';
import 'm14_aide.dart';

/// 02/12/2026 (Direction) : l'écran « Opérateurs GSM » montrait « 0 » ; l'écran « Intégration des documents » (matrice des sources) doit DIRE ce que la base contient.
void main() {
  setUpAll(chargerPolices);
  tearDown(ToastsSigh.viderPourTests);

  test('migration : d\'anciennes modalités sans type sont archivées, MTN, Moov, Celtiis (validés) sont créés ; idempotent ; collection vide ou déjà typée intacte', () {
    final anciennes = [
      {'id': 'MVS-001', 'statut': 'actif', 'actif': true, 'libelle': 'Acompte'},
      {'id': 'MVS-006', 'statut': 'actif', 'actif': true, 'code': 'mtn', 'libelle': 'MTN Mobile Money'},
    ];
    final mig = migrerModalitesSansType(anciennes);
    expect(mig.aArchiver, ['MVS-001', 'MVS-006']);
    expect([for (final f in mig.modalitesACreer) f['libelle']], ['MTN', 'Moov', 'Celtiis']);
    expect(mig.modalitesACreer.every((f) => f['aConfirmer'] == false && f['type'] == codeTypeMobileMoney), isTrue);
    final apres = [for (final f in anciennes) {...f, 'statut': 'archive'}, ...mig.modalitesACreer];
    expect(migrerModalitesSansType(apres).aFait, isFalse, reason: 'idempotent');
    expect(migrerModalitesSansType(const []).aFait, isFalse);
    expect(migrerModalitesSansType(modalitesVersementSemence()).aFait, isFalse);
  });

  test('à l\'ouverture de la collection, un poste déjà amorcé migre une fois, avec trace au journal', () {
    final m = Magasin({
      'modalitesVersement': [
        {'id': 'MVS-001', 'statut': 'actif', 'actif': true, 'libelle': 'Acompte'}
      ],
    });
    final col = m.collection('modalitesVersement');
    expect(col.actives.map((f) => f['libelle']).toSet(), {'MTN', 'Moov', 'Celtiis'});
    expect(col.archivees.length, 1);
    expect(modalitesVersementEnService(col.toutes, type: codeTypeMobileMoney).length, 3);
  });

  casM14('« Opérateurs GSM » : MTN, Moov, Celtiis validés et les modes Espèces, Mobile Money, TPE', (t) async {
    final m = Magasin({
      'typesVersement': typesVersementSemence(),
      'modalitesVersement': modalitesVersementSemence(),
    });
    await ouvrirM14(t, m, 'cfg-operateurs-gsm');
    expect(find.byKey(const Key('operateurs:modes')), findsOneWidget);
    for (final x in ['MTN', 'Moov', 'Celtiis']) {
      expect(find.text(x), findsWidgets, reason: x);
    }
    expect(find.text('Espèces'), findsWidgets);
    expect(find.text('Mobile Money'), findsWidgets);
    expect(find.textContaining('TPE'), findsWidgets);
    expect(find.text('3'), findsWidgets, reason: '3 opérateurs en service');
    expect(find.text('À confirmer'), findsWidgets); // KPI (valeur 0) et colonne ; aucun badge d'attente n'est attendu :
    expect(m.collection('modalitesVersement').actives.where((f) => f['aConfirmer'] == true), isEmpty);
  });

  test('les états des documents sources se DÉRIVENT des lignes en base : « Intégré » quand elles sont là, « À importer » quand la base est vide', () {
    final labo = cfbSourcesVerite.firstWhere((s) => s.ecran == 'm5-catalogue');
    final compta = cfbSourcesVerite.firstWhere((s) => s.ecran == 'm12-plan-comptable');
    final org = cfbSourcesVerite.firstWhere((s) => s.ecran == 'cfg-organisation');
    expect(cfbStatutDeriveDesDonnees(labo, lignes: 48), 'Intégré');
    expect(cfbStatutDeriveDesDonnees(compta, lignes: 110), 'Intégré');
    expect(cfbStatutDeriveDesDonnees(labo, lignes: 0), 'À importer');
    expect(cfbStatutDeriveDesDonnees(org, lignes: 0), org.statut, reason: 'document sans collection : statut du registre');
    expect(cfbTonStatutSource('Intégré'), 'success');
  });

  casM14('l\'écran lit les états en base : analyses, produits et plan comptable présents donnent « Intégré » (plus de « tarifs à confirmer » ni « partiel »)', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-regles');
    expect(find.text('Intégré — tarifs à confirmer'), findsNothing);
    expect(find.text('Intégré — partiel'), findsNothing);
    expect(find.text('Intégré'), findsWidgets);
  });

  test('un soignant sans secteur est habilité dans tous les secteurs ; avec secteurs, seulement dans les siens', () {
    expect(secSoignantHabiliteAuSecteur({'secteurs': <Object?>[]}, 'MATERNITE'), isTrue);
    expect(secSoignantHabiliteAuSecteur({}, 'MATERNITE'), isTrue);
    expect(secSoignantHabiliteAuSecteur({'secteurs': ['HOSPITALISATION']}, 'MATERNITE'), isFalse);
    expect(secSoignantHabiliteAuSecteur({'secteurs': ['MATERNITE']}, 'MATERNITE'), isTrue);
  });
}
