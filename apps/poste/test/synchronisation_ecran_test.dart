import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/modules/mere/mrb_synchronisation.dart';
import 'package:sigh_poste/modules/mere/synchro_fileul_ecran.dart';
import 'package:sigh_poste/shell/contexte_ecran.dart';
import 'package:sigh_poste/sync/synchro_fileul.dart';

import 'aide_polices.dart';
import 'mere_b_test.dart' show Faux, maintenant, monterSeul;

/// L'écran « Synchronisation » (décision U 12 du 23/11/2026), côté MÈRE et côté FILEUL. Les écrans ne calculent rien : ils montrent l'état de la mère et les compteurs du moteur,
/// jugés par le domaine. Une valeur qui manque se dit (« non mesurée », « jamais »), jamais zéro.
class FauxSync extends Faux {
  FauxSync(this.charge);
  Map<String, Object?>? charge;
  @override
  Future<Map<String, Object?>?> synchronisation() async => charge;
}

Map<String, Object?> etat() {
  final t = maintenant.millisecondsSinceEpoch;
  return {
    'maintenant': t,
    'seuils': seuilsSynchroA(const [], '2026-10-31').json(),
    'protocole': 7,
    'seqMax': 120,
    'niveau': 'alerte',
    'relais': {
      'actif': true,
      'dernierBattement': t - 60000,
      'retardReplication': 4,
      'enveloppesDeposees': 33,
      'boiteMesuree': false,
      'boiteTotale': null,
      'mereEtat': 'a_jour',
      'mereNiveau': 'ok',
      'mereDetail': 'Dernier battement il y a 1 min.',
    },
    'publication': {'protocole': 7, 'fileulsPublies': 2, 'publiee': true},
    'fileuls': [
      {'uuid': 'f1', 'poste': 'Caisse', 'dernierContact': t - 120000, 'retardJournal': 3, 'conflitsOuverts': 0, 'etat': 'a_jour', 'niveau': 'ok', 'detail': 'ok', 'boite': null, 'boiteEtat': 'non_publie', 'boiteNiveau': 'inconnu'},
      {'uuid': 'f2', 'poste': 'Oublié', 'dernierContact': null, 'retardJournal': null, 'conflitsOuverts': 0, 'etat': 'jamais_vu_depasse', 'niveau': 'alerte', 'detail': 'Appairé il y a 2 j et jamais vu', 'boite': null, 'boiteEtat': 'non_publie', 'boiteNiveau': 'inconnu'},
    ],
    'mobiles': [
      {'uuid': 'm1', 'etiquette': 'Téléphone A', 'dernierContact': t - 13 * 3600000, 'etat': 'en_retard', 'niveau': 'attention', 'detail': 'Dernier signe il y a 13 h', 'boite': null, 'boiteEtat': 'non_publie', 'boiteNiveau': 'inconnu'},
    ],
    'dernierReleve': t - 300000,
    'historique': [
      {'quand': t - 3600000, 'message': '« Caisse » : à jour → en retard. Vu il y a 31 min'},
    ],
  };
}

void main() {
  setUpAll(chargerPolices);

  testWidgets('mère : la santé, les postes, les téléphones, le battement et la version du protocole se lisent', (t) async {
    await monterSeul(t, const EcranMrbSynchronisation(), FauxSync(etat()));
    expect(find.text('Santé de la synchronisation'), findsOneWidget);
    expect(find.text('Alerte'), findsOneWidget);
    expect(find.text('Postes à jour'), findsOneWidget);
    expect(find.text('1 / 2'), findsOneWidget);
    expect(find.text('Version du protocole'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    expect(find.text('Caisse'), findsOneWidget);
    expect(find.text('jamais vu (alerte)'), findsOneWidget);
    expect(find.text('jamais'), findsOneWidget, reason: 'un poste jamais vu dit « jamais », jamais un zéro');
    expect(find.text('non calculable'), findsOneWidget, reason: 'son retard de journal n\'est pas calculable');
    expect(find.text('en retard'), findsOneWidget, reason: 'le téléphone');
    expect(find.text('non mesurée'), findsWidgets, reason: 'la boîte du relais n\'est pas mesurée : ni zéro ni vert');
    expect(find.textContaining('à jour → en retard'), findsOneWidget);
    expect(find.textContaining('jamais vu : alerte après 1 jour(s)'), findsOneWidget, reason: 'les seuils en vigueur sont dits');
  });

  testWidgets('mère : sans état du service, l\'écran le dit et ne montre aucun voyant vert', (t) async {
    await monterSeul(t, const EcranMrbSynchronisation(), FauxSync(null));
    expect(find.textContaining('ne propose pas cet état'), findsOneWidget);
    expect(find.text('non disponible'), findsWidgets);
    expect(find.text('Tout est à jour'), findsNothing);
  });

  testWidgets('fileul : lien, dernier échange, file d\'attente et refus nommés (code, motif, geste)', (t) async {
    final i = InstantaneSynchroFileul(
      horsLigne: false,
      suspendu: false,
      enAttente: 2,
      refus: const [RefusDeLaMere(code: 'STOCK_INSUFFISANT', motif: 'Le stock ne couvre pas la sortie.', geste: 'Réapprovisionner puis ressaisir.')],
      dernierEchange: maintenant.subtract(const Duration(minutes: 3)),
    );
    t.view.physicalSize = const Size(1500, 1100);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    synchroFileulIntervalle = const Duration(hours: 1);
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: ContexteEcran(
                    ecranId: 'cfg-synchronisation',
                    role: 'admin',
                    droit: const Droit(voir: true, editer: true, annuler: true),
                    magasin: Magasin(),
                    aller: (_) {},
                    child: EcranSynchronisationFileul(lecture: () async => i, maintenant: () => maintenant))))));
    await t.pump(const Duration(milliseconds: 200));
    expect(find.text('Lien avec la mère'), findsOneWidget);
    expect(find.text('File d’attente'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('Refus à traiter'), findsOneWidget);
    expect(find.text('STOCK_INSUFFISANT'), findsOneWidget);
    expect(find.text('Réapprovisionner puis ressaisir.'), findsOneWidget);
    expect(find.textContaining('Seuils en vigueur'), findsOneWidget);
  });

  testWidgets('fileul : un poste sans mère le dit (ce n\'est pas une panne)', (t) async {
    lireSynchroFileul = null;
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ContexteEcran(
                ecranId: 'cfg-synchronisation',
                role: 'admin',
                droit: const Droit(voir: true, editer: true, annuler: true),
                magasin: Magasin(),
                aller: (_) {},
                child: const EcranSynchronisationFileul()))));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('rattaché à aucune mère'), findsOneWidget);
  });

  test('navigation : « Synchronisation » est au ruban de la mère (Supervision) et du fileul (Ce poste), avec les droits de leur modèle', () {
    final d = DonneesNavigation.depuisDossier();
    final m = d.manifeste;
    expect(m.ecran(DonneesNavigation.ecranSynchronisationMere)!.label, 'Synchronisation');
    expect(m.ecran(DonneesNavigation.ecranSynchronisationFileul)!.label, 'Synchronisation');
    expect(m.ecran(DonneesNavigation.ecranSynchronisationMere)!.module, 'MERE');
    expect(m.ecran(DonneesNavigation.ecranSynchronisationFileul)!.module, 'CFG');
    for (final r in ['admin', 'da']) {
      expect(d.matrice.peutVoir(r, DonneesNavigation.ecranSynchronisationMere), isTrue, reason: r);
      expect(d.matrice.peutVoir(r, DonneesNavigation.ecranSynchronisationFileul), isTrue, reason: r);
    }
    expect(d.matrice.peutVoir('caissier', DonneesNavigation.ecranSynchronisationMere), isFalse);
    expect(d.matrice.peutVoir('caissier', DonneesNavigation.ecranSynchronisationFileul), isFalse);
    final ruban = d.manifeste.ruban(d.matrice, 'admin', estMere: true);
    final ids = ruban.expand((x) => x.rangees).expand((g) => g.ecrans).map((e) => e.id).toSet();
    expect(ids, contains(DonneesNavigation.ecranSynchronisationMere));
    final rubanFileul = d.manifeste.ruban(d.matrice, 'admin', estMere: false);
    final idsF = rubanFileul.expand((x) => x.rangees).expand((g) => g.ecrans).map((e) => e.id).toSet();
    expect(idsF, contains(DonneesNavigation.ecranSynchronisationFileul));
    expect(idsF, isNot(contains(DonneesNavigation.ecranSynchronisationMere)), reason: 'le domaine « Poste mère » n\'existe que sur la mère');
  });
}
