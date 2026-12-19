// Les neuf fiches d'aide RÉDIGÉES (Direction, 24/11/2026) au poste : TOUTES livrées VALIDÉES par la Direction (25/11/2026 ; la check-liste du bloc par la décision du 25/11/2026, suite), tracées
// au journal ; migration non destructive d'un poste déjà chargé (Q94 comprise) ; état fidèle de l'écran (« 9 rédigées, 9 validées ») ; l'assistant cite les neuf ; « Tout valider (N) » sur des
// fiches encore proposées (poste non migré).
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

  /// Les fiches telles qu'un poste chargé AVANT le 25/11/2026 les porte : toutes proposées.
  List<Map<String, Object?>> proposees() => [
        for (final f in fichesAideRedigeesACharger(existantes: const []))
          {for (final e in f.entries) if (!ficheAideChampsValidation.contains(e.key)) e.key: e.value, 'statut': ficheAideProposee}
      ];

  Magasin magasin({bool charger = true, bool anciennes = false}) {
    final m = magasinM14();
    m.collection(colFichesAide).remplacerContenu(anciennes ? proposees() : const []);
    if (charger) chargerFichesAideRedigees(m);
    return m;
  }

  List<Map<String, Object?>> validationsAuJournal(Magasin m) =>
      [for (final x in m.collection('audit').toutes) if (x['action'] == 'Validation' && '${x['reference']}'.startsWith('FAI-Q')) x];

  ReponseAst demander(Magasin m, int numero) => AssistantAst().repondre(fichesAideAttendues.firstWhere((a) => a.numero == numero).question,
      ContexteAst(role: validateur, lire: (n) => n == colFichesAide ? m.collection(colFichesAide).actives : const [], peutVoirEcran: (_) => true, sensibles: DroitsSensibles(fiches: const []), maintenant: DateTime(2026, 11, 25)));

  test('le chargement pose neuf fiches, TOUTES validées par la Direction le 25/11/2026 (tracées au journal), Q94 comprise ; rejoué, il ne fait rien ; les écrans cités existent', () {
    final m = magasin(charger: false);
    expect(chargerFichesAideRedigees(m), 9);
    final col = m.collection(colFichesAide);
    final fiches = col.toutes;
    expect(fiches.length, 9);
    final validees = [for (final f in fiches) if (f['statut'] == ficheAideValidee) f];
    expect([for (final f in validees) f['id']], [for (final n in fichesAideValideesParLaDirection) 'FAI-Q$n']);
    expect(validees.every((f) => ficheAideCitable(f) && f['validePar'] == 'Direction' && f['valideLe'] == '2026-11-25' && f['validateurId'] == ficheAideValidationLivreeId), isTrue);
    expect(validees.length, 9, reason: 'aucune fiche livrée proposée à valider');
    expect(col.parId('FAI-Q94')!['statut'], ficheAideValidee);
    expect(ficheAideCitable(col.parId('FAI-Q94')!), isTrue);
    expect(col.parId('FAI-Q94')!['validateurId'], ficheAideValidationLivreeId);
    final journal = validationsAuJournal(m);
    expect(journal.length, 9, reason: 'une ligne de journal par fiche validée');
    expect(journal.any((x) => x['reference'] == 'FAI-Q94'), isTrue, reason: 'ligne « Validation » de la Q94');
    expect(journal.every((x) => '${(x['apres'] as Map)['motif']}'.contains('Validation livrée de la Direction') && (x['apres'] as Map)['validePar'] == 'Direction' && (x['apres'] as Map)['valideLe'] == '2026-11-25'), isTrue);
    expect(chargerFichesAideRedigees(m), 0, reason: 'idempotent');
    expect(col.toutes.length, 9);
    expect(validationsAuJournal(m).length, 9, reason: 'rejoué, rien de plus au journal');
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

  test('un poste déjà chargé (fiches proposées) : elles PASSENT à « validée », Q94 comprise, journalisées ; une fiche archivée ou modifiée par la Direction n’est pas touchée', () {
    final m = magasin(charger: false, anciennes: true);
    final col = m.collection(colFichesAide);
    col.mettreAJour('FAI-Q4', {'statut': ficheAideArchivee}, journaliser: false);
    col.mettreAJour('FAI-Q29', {'modifieLe': '2026-11-24T09:00:00Z'}, journaliser: false);
    expect(chargerFichesAideRedigees(m), 0, reason: 'aucune fiche nouvelle');
    expect(col.parId('FAI-Q4')!['statut'], ficheAideArchivee);
    expect(col.parId('FAI-Q29')!['statut'], ficheAideProposee);
    expect(col.parId('FAI-Q94')!['statut'], ficheAideValidee, reason: 'un poste déjà chargé voit la Q94 passer à « validée »');
    final migrees = [for (final n in [58, 64, 68, 80, 84, 94, 99]) col.parId('FAI-Q$n')!];
    expect(migrees.every((f) => ficheAideCitable(f) && f['validePar'] == 'Direction' && f['valideLe'] == '2026-11-25'), isTrue);
    final journal = validationsAuJournal(m);
    expect(journal.length, 7);
    expect(journal.every((x) => (x['avant'] as Map)['statut'] == ficheAideProposee), isTrue);
    expect(validerFichesAideLivrees(m), 0, reason: 'idempotent');
  });

  test('l’assistant cite les neuf fiches validées par la Direction, la check-liste du bloc comprise', () {
    final m = magasin();
    for (final a in fichesAideAttendues) {
      final r = demander(m, a.numero);
      expect(r.statut, 'reponse', reason: 'Q${a.numero} : ${r.code}');
      expect(r.lignes.join(' | '), contains('Fiche validée par Direction le 25/11/2026'), reason: 'Q${a.numero}');
    }
    final avoir = demander(m, 99).lignes.join(' | ');
    expect(avoir, contains('annule ou réduit une facture déjà émise'));
    expect(avoir, contains('Factures d’avoir'));
  });

  casM14('l’écran dit l’état fidèle : 9 rédigées, 9 validées ; Q94 validée, « relue par le professionnel nommé : à confirmer » à titre d’information', (t) async {
    final m = magasin();
    await ouvrirM14(t, m, 'cfg-fiches-aide', role: validateur);
    expect(find.textContaining('Sur les 9 fiches attendues : 9 rédigées, 9 validées.'), findsOneWidget);
    expect(find.text('Écrite, en attente de validation'), findsNothing);
    expect(find.text('Direction · $ficheAideRelectureProLibelle'), findsOneWidget);
    expect(find.text('Pas encore écrite'), findsNothing);
    expect(find.byKey(const Key('aide:tout-valider')), findsNothing, reason: 'plus aucune fiche n’attend');
  });

  casM14('« Tout valider (8) » : huit fiches validées par le détenteur du geste, la check-liste du bloc refusée nommément et laissée proposée, une ligne de journal par fiche ; idempotent', (t) async {
    // Un poste où les fiches sont encore proposées (le geste de masse sert toute fiche rédigée en attente) : la migration n'est pas jouée ici (le MÉCANISME de masse, qui garde sa règle du
    // professionnel nommé pour une fiche proposée).
    final m = magasin(charger: false, anciennes: true);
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
    expect(validationsAuJournal(m).length, 8, reason: 'une ligne par fiche');
    expect(audit.where((x) => x['action'] == 'Validation en masse').length, 1);
    // le bilan nomme la fiche refusée et son code
    expect(find.textContaining('PROFESSIONNEL_NOMME_REQUIS'), findsWidgets);
    expect(find.textContaining('Remplir la check-liste du bloc'), findsWidgets);
    // idempotent : plus rien à valider pour ce rôle, le bouton disparaît
    await toucherM14(t, find.text('Fermer'));
    expect(find.byKey(const Key('aide:tout-valider')), findsNothing);
    expect(find.textContaining('Sur les 9 fiches attendues : 9 rédigées, 8 validées.'), findsOneWidget);
    // l'assistant cite maintenant les huit, et dit encore « pas de fiche validée » pour la check-liste du bloc
    expect(demander(m, 58).statut, 'reponse');
    expect(demander(m, 94).code, 'PAS_DE_FICHE');
  });

  casM14('sans le geste de validation : « Tout valider » est ABSENT (jamais grisé), les fiches restent proposées', (t) async {
    const redacteur = 'admin';
    final m = magasin(charger: false, anciennes: true);
    m.collection('rbac').inserer({'id': 'RBAC-TEST', 'role': redacteur, 'statut': 'actif', 'droitsGestes': {gesteFichesAideValider: false}});
    await ouvrirM14(t, m, 'cfg-fiches-aide', role: redacteur);
    expect(find.byKey(const Key('aide:tout-valider')), findsNothing);
    expect(find.textContaining('Tout valider'), findsNothing);
    expect(m.collection(colFichesAide).toutes.every((f) => f['statut'] == ficheAideProposee), isTrue);
  });
}
