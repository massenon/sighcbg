import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show colRangsNonUtilises;
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/mere/client_mere.dart';
import 'package:sigh_poste/modules/m4/mat_registre_entete.dart';
import 'package:sigh_poste/modules/mere/mrc_commun.dart' show Mrc;

import 'aide_polices.dart';
import 'm14_aide.dart';

/// LES TROUS JUSTIFIÉS DES REGISTRES (décision du 10/12/2026) : les rangs non utilisés s'affichent en tête des registres des naissances, des accouchements, des décès et SONU
/// (comme celui des avortements) ; « Clore les plages de l'année » n'existe que sur la mère, pour un rôle qui écrit, appelle `POST /admin/registres/clore` pour l'année en cours
/// et se trace au journal. Données d'ESSAI (aucun patient, numéros fictifs).
Magasin registreAvecTrous() {
  final m = magasinM14();
  for (final (col, numero) in [('naissances', 'N/3/2025'), ('accouchements', 'ACC-2025-0003'), ('deces', 'DEC-2025-0003'), ('registreSONU', 'SONU-2025-0003')]) {
    m.collection(colRangsNonUtilises).ajouterSansJournal(
        {'id': 'RNU-$col-2025-3', 'statut': 'actif', 'collection': col, 'annee': 2025, 'rang': 3, 'numero': numero, 'motif': 'Rang réservé au poste ESSAI, non utilisé'});
  }
  return m;
}

void main() {
  setUpAll(chargerPolices);
  tearDown(() {
    ToastsSigh.viderPourTests();
    clientMereRegistres = () => Mrc.client;
  });

  for (final (ecran, numero) in [('m4-naissances', 'N/3/2025'), ('m4-accouchements', 'ACC-2025-0003'), ('m4-deces', 'DEC-2025-0003'), ('m4-sonu', 'SONU-2025-0003')]) {
    casM14('$ecran : les rangs non utilisés sont dits en tête du registre ; hors de la mère, « Clore les plages de l’année » est ABSENT', (t) async {
      clientMereRegistres = () => null;
      await ouvrirM14(t, registreAvecTrous(), ecran);
      expect(find.textContaining('Rangs non utilisés (trous justifiés) : $numero — Rang réservé au poste ESSAI, non utilisé'), findsOneWidget);
      expect(find.textContaining('Clore les plages'), findsNothing);
    });
  }

  casM14('sur la mère : « Clore les plages de l’année » appelle la clôture de la mère pour l’année en cours, et le geste est tracé', (t) async {
    final appels = <(String, Map<String, Object?>)>[];
    final client = ClientMere(
        base: Uri.parse('http://127.0.0.1:1'),
        secretAdmin: 'essai',
        client: MockClient((r) async {
          appels.add((r.url.path, (jsonDecode(r.body) as Map).cast<String, Object?>()));
          return http.Response(jsonEncode({'inscrits': 2}), 200);
        }));
    clientMereRegistres = () => client;
    final m = registreAvecTrous();
    await ouvrirM14(t, m, 'm4-naissances', horloge: DateTime(2026, 12, 10, 9));
    final bouton = find.byKey(const Key('registre:clore:naissances'));
    expect(bouton, findsOneWidget);
    await toucherM14(t, bouton);
    await toucherM14(t, find.widgetWithText(BoutonSigh, 'Clore').last);
    await t.pump(const Duration(milliseconds: 300));
    expect(appels.single.$1, '/admin/registres/clore');
    expect(appels.single.$2['annee'], 2026);
    expect(m.collection('audit').toutes.where((j) => '${j['action']}'.contains('Clôture des plages')), hasLength(1), reason: 'RG-12 : tracé');
    expect(find.textContaining('2 rang(s) non utilisé(s) inscrit(s)'), findsOneWidget);
  });

  casM14('sur la mère, en lecture seule (ni écriture ni geste réservé) : la commande est ABSENTE', (t) async {
    clientMereRegistres = () => ClientMere(base: Uri.parse('http://127.0.0.1:1'), secretAdmin: 'essai', client: MockClient((_) async => http.Response('{}', 200)));
    await ouvrirM14(t, registreAvecTrous(), 'm4-naissances', role: 'sage_femme', donnees: donneesLectureSeule('sage_femme', 'm4-naissances'));
    expect(find.byKey(const Key('registre:clore:naissances')), findsNothing);
  });
}
