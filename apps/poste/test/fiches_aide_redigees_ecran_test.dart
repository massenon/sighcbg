// Les neuf fiches d'aide RÉDIGÉES (Direction, 24/11/2026) au poste : chargement (jamais validées), état fidèle de l'écran, « Tout valider (N) » (huit par le détenteur du geste, la check-liste du bloc
// refusée nommément), une ligne de journal par fiche, idempotence, et l'assistant qui ne cite que la fiche validée.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/fiches_aide_redigees_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';

import 'aide_polices.dart';
import 'm14_aide.dart';

void main() {
  setUpAll(chargerPolices);

  final validateur = gesteReserve(gesteFichesAideValider)!.rolesDefaut.first;

  Magasin magasin({bool charger = true}) {
    final m = magasinM14();
    m.collection(colFichesAide).remplacerContenu(const []);
    if (charger) chargerFichesAideRedigees(m);
    return m;
  }

  ReponseAst demander(Magasin m, int numero) => AssistantAst().repondre(fichesAideAttendues.firstWhere((a) => a.numero == numero).question,
      ContexteAst(role: validateur, lire: (n) => n == colFichesAide ? m.collection(colFichesAide).actives : const [], peutVoirEcran: (_) => true, sensibles: DroitsSensibles(fiches: const []), maintenant: DateTime(2026, 11, 24)));

  test('le chargement pose neuf fiches proposées, jamais validées ; rejoué, il ne fait rien ; les écrans cités existent à la navigation du poste', () {
    final m = magasin(charger: false);
    expect(chargerFichesAideRedigees(m), 9);
    final fiches = m.collection(colFichesAide).toutes;
    expect(fiches.length, 9);
    expect(fiches.every((f) => f['statut'] == ficheAideProposee && !ficheAideCitable(f)), isTrue);
    expect(chargerFichesAideRedigees(m), 0, reason: 'idempotent');
    expect(m.collection(colFichesAide).toutes.length, 9);
    final ecrans = [for (final e in donneesNav.manifeste.tousLesEcrans) e.id];
    final roles = [for (final r in donneesNav.matrice.rolesBruts) '${r['id']}'];
    for (final f in fiches) {
      expect(controlerContenuFicheAide(contenuFicheAide(f), rolesConnus: roles, ecransConnus: ecrans), isNull, reason: '${f['id']}');
      for (final e in (f['ecrans'] as List)) {
        final nav = donneesNav.manifeste.tousLesEcrans.firstWhere((x) => x.id == e);
        expect(nav.hub, isFalse, reason: '$e');
      }
    }
  });

  test('sans validation, l’assistant répond « pas de fiche validée » aux neuf questions ; une fiche validée en test est citée avec son validateur et son écran', () {
    final m = magasin();
    for (final a in fichesAideAttendues) {
      expect(demander(m, a.numero).code, 'PAS_DE_FICHE', reason: 'Q${a.numero}');
    }
    m.collection(colFichesAide).mettreAJour('FAI-Q99', {'statut': ficheAideValidee, 'validateurId': 'U-V', 'validePar': 'Valideur Fictif', 'valideLe': '2026-11-24'}, journaliser: false);
    final r = demander(m, 99);
    expect(r.statut, 'reponse');
    final texte = r.lignes.join(' | ');
    expect(texte, contains('annule ou réduit une facture déjà émise'));
    expect(texte, contains('Fiche validée par Valideur Fictif le 24/11/2026'));
    expect(texte, contains('Factures d’avoir'));
    expect(demander(m, 4).code, 'PAS_DE_FICHE', reason: 'les autres ne sont pas validées');
  });

  casM14('l’écran dit l’état fidèle : 9 rédigées, 0 validée ; « Écrite, en attente de validation » pour les neuf ; Q94 par le professionnel nommé', (t) async {
    final m = magasin();
    await ouvrirM14(t, m, 'cfg-fiches-aide', role: validateur);
    expect(find.textContaining('Sur les 9 fiches attendues : 9 rédigée(s), 0 validée(s).'), findsOneWidget);
    expect(find.textContaining('Aucune des 9 fiches attendues'), findsNothing);
    expect(find.text('Écrite, en attente de validation'), findsNWidgets(9));
    expect(find.text('Professionnel nommé'), findsOneWidget);
    expect(find.text('Pas encore écrite'), findsNothing);
  });

  casM14('« Tout valider (8) » : huit fiches validées par le détenteur du geste, la check-liste du bloc refusée nommément et laissée proposée, une ligne de journal par fiche ; idempotent', (t) async {
    final m = magasin();
    await ouvrirM14(t, m, 'cfg-fiches-aide', role: validateur);
    expect(find.text('Tout valider (8)'), findsOneWidget);
    await toucherM14(t, find.byKey(const Key('aide:tout-valider')));
    expect(find.textContaining('Chaque validation est journalisée'), findsOneWidget);
    await toucherM14(t, find.text('Tout valider'));
    final col = m.collection(colFichesAide);
    final validees = [for (final f in col.toutes) if (f['statut'] == ficheAideValidee) f];
    expect(validees.length, 8);
    expect(validees.every((f) => ficheAideCitable(f) && '${f['validePar']}'.isNotEmpty && f['valideLe'] == '2026-10-30'), isTrue);
    expect(col.parId('FAI-Q94')!['statut'], ficheAideProposee, reason: 'le professionnel nommé n’a pas validé');
    final audit = m.collection('audit').toutes;
    expect(audit.where((x) => x['action'] == 'Validation' && '${x['reference']}'.startsWith('FAI-Q')).length, 8, reason: 'une ligne par fiche');
    expect(audit.where((x) => x['action'] == 'Validation en masse').length, 1);
    // le bilan nomme la fiche refusée et son code
    expect(find.textContaining('PROFESSIONNEL_NOMME_REQUIS'), findsWidgets);
    expect(find.textContaining('Remplir la check-liste du bloc'), findsWidgets);
    // idempotent : plus rien à valider pour ce rôle, le bouton disparaît
    await toucherM14(t, find.text('Fermer'));
    expect(find.byKey(const Key('aide:tout-valider')), findsNothing);
    expect(find.textContaining('Sur les 9 fiches attendues : 9 rédigée(s), 8 validée(s).'), findsOneWidget);
    // l'assistant cite maintenant les huit, et dit encore « pas de fiche validée » pour la check-liste du bloc
    expect(demander(m, 58).statut, 'reponse');
    expect(demander(m, 94).code, 'PAS_DE_FICHE');
  });

  casM14('sans le geste de validation : « Tout valider » est ABSENT (jamais grisé), les fiches restent proposées', (t) async {
    const redacteur = 'admin';
    final m = magasin();
    m.collection('rbac').inserer({'id': 'RBAC-TEST', 'role': redacteur, 'statut': 'actif', 'droitsGestes': {gesteFichesAideValider: false}});
    await ouvrirM14(t, m, 'cfg-fiches-aide', role: redacteur);
    expect(find.byKey(const Key('aide:tout-valider')), findsNothing);
    expect(find.textContaining('Tout valider'), findsNothing);
    expect(m.collection(colFichesAide).toutes.every((f) => f['statut'] == ficheAideProposee), isTrue);
  });
}
