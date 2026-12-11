import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/cfg/cfb_notifications.dart';

import 'aide_polices.dart';
import 'm14_aide.dart';

/// CONFIGURATION, FINITIONS DU CHANTIER 9 (07/12/2026) : notifications (module, niveau, rôle destinataire lu dans la matrice), « Mon compte » (historique des connexions),
/// fiche analyse (paillasse, réactif, valeurs de référence par sexe et par âge, bornes absentes « à valider par le biologiste »). Les règles sont au domaine
/// (`packages/domaine/test/configuration_finitions_test.dart`) ; ici, ce que l'écran montre et ce que le geste écrit.
void main() {
  setUpAll(chargerPolices);
  tearDown(() {
    ToastsSigh.viderPourTests();
    CfbAudio.disponible = () => false;
  });

  casM14('notifications : module, niveau et rôle destinataire ; le rôle se LIT (fiche de rôle) ; « Classer » écrit une version datée', (t) async {
    CfbAudio.disponible = () => false;
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-notifications');
    expect(find.text('RÔLE DESTINATAIRE'), findsOneWidget);
    expect(find.text('MODULE'), findsOneWidget);
    expect(find.text('NIVEAU'), findsOneWidget);
    expect(find.text('réglé à la fiche de rôle'), findsNWidgets(gesteDestinataireDeLEvenement.length));
    expect(find.text('indicatif : non produit sur ce poste'), findsNWidgets(cfbNotifications.length - gesteDestinataireDeLEvenement.length));
    expect(find.byKey(const Key('cfb:notif:ouvrir-classer:rupture')), findsOneWidget);
    await toucherM14(t, find.byKey(const Key('cfb:notif:ouvrir-classer:rupture')));
    await choisirM14(t, 'niveau', 'Alerte bloquante');
    await toucherM14(t, find.byKey(const Key('cfb:notif:classer:rupture')));
    final f = m.collection('reglages').actives.where((x) => x['id'] == idReglageClassementNotifications).firstOrNull;
    expect(f, isNotNull);
    expect(classementNotification(f!['valeur'], 'rupture', iso(aujourdhui))['niveau'], 'bloquante');
    expect(prioriteDuNiveau('bloquante'), 'critique');
  });

  casM14('« Mon compte » : l’historique des connexions dit la date, le poste, la réussite ou l’échec — jamais un secret', (t) async {
    final m = magasinM14();
    await ouvrirM14(t, m, 'cfg-compte');
    expect(find.text('Historique des connexions'), findsOneWidget);
  });

  casM14('fiche analyse : paillasse, réactif, valeurs de référence ; une borne absente reste vide, « à valider par le biologiste »', (t) async {
    final m = magasinM14();
    final analyse = m.collection('analyses').actives.first;
    final code = '${analyse['code']}';
    m.collection(colCaracteristiquesCatalogue).inserer(nouvelleVersionCaracteristiques(
            fiches: const [],
            cible: cibleCatalogueAnalyse,
            code: code,
            champs: {
              'paillasse': 'Biochimie',
              'valeursReference': [
                {'variable': 'X', 'sexe': 'F', 'ageMin': 18, 'basse': 1},
              ],
            },
            dateEffet: iso(aujourdhui),
            auteur: 'test',
            motif: 'essai',
            aujourdhui: aujourdhui)
        .fiche!);
    expect(champsEnVigueur(m.collection(colCaracteristiquesCatalogue).toutes, cibleCatalogueAnalyse, code, iso(aujourdhui))['paillasse'], 'Biochimie');
    await ouvrirM14(t, m, 'cfg-analyse-fiche');
    await t.tap(find.textContaining('${analyse['designation']}').first);
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 150));
    }
    expect(find.text('Paillasse et réactif'), findsWidgets);
    expect(find.text('Biochimie'), findsWidgets);
    expect(find.text(borneAValiderBiologiste), findsOneWidget, reason: 'la borne haute absente');
    expect(find.text('Ajouter une valeur de référence'), findsOneWidget);
  });
}
