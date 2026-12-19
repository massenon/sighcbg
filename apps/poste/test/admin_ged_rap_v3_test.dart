import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/config_poste.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/impression/apercu.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/main.dart';

import 'fuseau_aide.dart';

/// Vague 3 de l'administration, de la GED et des rapports (Direction, 06/12/2026) : enquêtes par campagne et papier, bibliothèque versionnée et droits de
/// lecture, circuit visa du chef de service → Direction, favoris des états, générateur de requêtes. Joués comme l'agent les joue.
typedef M = Map<String, Object?>;
M obj(Object? o) => (o as Map).cast<String, Object?>();
List<M> jeu(String nom) => [for (final x in jsonDecode(File('test/fixtures/jeu_reference/$nom.json').readAsStringSync()) as List) obj(x)];

final donnees = DonneesNavigation.depuisDossier();
final auj = instantMaquette(2026, 10, 30, 10);

Magasin poste(Map<String, List<M>> collections) => Magasin({
      'audit': const [],
      'personnel': jeu('personnel'),
      for (final e in collections.entries) e.key: [for (final x in e.value) {...x}],
    }, 'POSTE');

Future<void> ouvrir(WidgetTester t, Magasin m, String ecran, {String role = 'admin'}) async {
  t.view.physicalSize = const Size(2800, 1600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  await t.pumpWidget(SighPoste(
      key: UniqueKey(), donnees: donnees, config: ConfigPoste(mode: ModePoste.fileul, role: role), ecranInitial: ecran, magasin: m, horloge: () => auj));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> cliquer(WidgetTester t, Finder f) async {
  await t.ensureVisible(f.first);
  await t.pump();
  await t.tap(f.first);
  await t.pump(const Duration(milliseconds: 400));
}

void poser(WidgetTester t, Map<String, Object?> saisie) {
  final ctl = t.widget<FormulaireSigh>(find.byType(FormulaireSigh).last).controleur;
  for (final e in saisie.entries) {
    ctl.poser(e.key, e.value is bool || e.value is List ? e.value : '${e.value}');
  }
}

/// Un rôle qui LIT [ecran] sans y écrire (tiré de la matrice : aucun nom de rôle supposé).
String? lecteurSeul(String ecran) {
  final mat = donnees.matrice;
  for (final r in mat.roles) {
    if (!mat.estArchive(r) && mat.peutVoir(r, ecran) && !mat.peutEditer(r, ecran)) return r;
  }
  return null;
}

void main() {
  tearDown(ToastsSigh.viderPourTests);

  testWidgets('workflow GED : soumettre, visa du chef désigné AVANT la Direction, publication, file classique épargnée', (t) async {
    final m = poste({
      'documents': [
        {
          'id': 'D1', 'statut': 'actif', 'reference': 'DOC-2026-00001', 'libelle': 'Procédure d’accueil', 'categorie': 'courrier', 'service': 'Direction', 'chefService': 'Personne',
          'version': 1, 'etatValidation': 'en_attente', 'statutDocument': 'en_revision', 'circuit': 'redaction', 'date': '2026-10-30', 'deposePar': 'Rédacteur', 'visas': []
        },
      ],
    });
    await ouvrir(t, m, 'ged-workflow');
    expect(find.text('Aucun document en attente de validation.'), findsOneWidget, reason: 'un document du circuit n’entre pas dans la file de validation directe');
    expect(find.byTooltip('Viser'), findsNothing);
    await cliquer(t, find.widgetWithText(BoutonSigh, 'Soumettre au visa'));
    final soumis = m.collection('documents').parId('D1')!;
    expect(soumis['circuit'], 'visa_service');
    expect(find.widgetWithText(BoutonSigh, 'Viser'), findsNothing, reason: 'le visa est réservé au chef de service DÉSIGNÉ');
    expect(find.widgetWithText(BoutonSigh, 'Approuver et publier'), findsNothing, reason: 'la Direction n’approuve qu’après le visa');
    // L'agent qui agit devient le chef désigné : son visa est alors proposé.
    final moi = '${(soumis['visas'] as List).last['par']}';
    m.collection('documents').mettreAJour('D1', {'chefService': moi});
    await t.pump(const Duration(milliseconds: 300));
    await cliquer(t, find.widgetWithText(BoutonSigh, 'Viser'));
    expect(m.collection('documents').parId('D1')!['circuit'], 'approbation_direction');
    await cliquer(t, find.widgetWithText(BoutonSigh, 'Approuver et publier'));
    final publie = m.collection('documents').parId('D1')!;
    expect(publie['circuit'], 'publie');
    expect(publie['statutDocument'], 'en_vigueur');
    expect([for (final v in publie['visas'] as List) v['decision']],
        ['Soumis au visa du chef de service', 'Visé par le chef de service', 'Approuvé par la Direction et publié']);
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('workflow GED : le renvoi pour correction exige un commentaire et le consigne', (t) async {
    final m = poste({
      'documents': [
        {'id': 'D2', 'statut': 'actif', 'reference': 'DOC-2026-00002', 'libelle': 'Protocole', 'categorie': 'courrier', 'service': 'Direction', 'chefService': 'x', 'version': 1, 'etatValidation': 'en_attente', 'circuit': 'redaction', 'visas': []},
      ],
    });
    await ouvrir(t, m, 'ged-workflow');
    await cliquer(t, find.widgetWithText(BoutonSigh, 'Soumettre au visa'));
    final moi = '${(m.collection('documents').parId('D2')!['visas'] as List).last['par']}';
    m.collection('documents').mettreAJour('D2', {'chefService': moi});
    await t.pump(const Duration(milliseconds: 300));
    await cliquer(t, find.byTooltip('Renvoyer pour correction'));
    await t.enterText(find.byType(TextField).last, 'Préciser les horaires');
    await cliquer(t, find.widgetWithText(BoutonSigh, 'Renvoyer'));
    final d = m.collection('documents').parId('D2')!;
    expect(d['circuit'], 'renvoye');
    expect(d['motifRejet'], 'Préciser les horaires');
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('bibliothèque : statut, nouvelle version qui conserve la précédente, rédaction', (t) async {
    final m = poste({
      'documents': [
        {'id': 'D3', 'statut': 'actif', 'reference': 'DOC-2026-00003', 'libelle': 'Règlement intérieur', 'categorie': 'courrier', 'version': 1, 'etatValidation': 'valide', 'date': '2026-01-10', 'deposePar': 'Agent', 'format': 'PDF', 'taille': 10},
      ],
    });
    await ouvrir(t, m, 'ged-bibliotheque');
    expect(find.text('En vigueur'), findsWidgets);
    await cliquer(t, find.byTooltip('Nouvelle version'));
    await t.enterText(find.byType(TextField).last, 'Mise à jour annuelle');
    await cliquer(t, find.widgetWithText(BoutonSigh, 'Ouvrir la version 2'));
    final d = m.collection('documents').parId('D3')!;
    expect(d['version'], 2);
    expect(d['statutDocument'], 'en_revision');
    expect((d['versionsAnterieures'] as List).single['version'], 1);
    expect(find.byTooltip('Nouvelle version'), findsNothing, reason: 'une révision est en cours');
    await t.pump(const Duration(seconds: 10));
    await cliquer(t, find.widgetWithText(BoutonSigh, 'Rédiger un document'));
    poser(t, {'libelle': 'Protocole d’hygiène', 'categorie': 'courrier', 'service': '${jeu('personnel').first['service']}', 'chefService': '${jeu('personnel').first['nomComplet']}'});
    await cliquer(t, find.widgetWithText(BoutonSigh, 'Ouvrir la rédaction'));
    final nouveau = m.collection('documents').actives.firstWhere((x) => x['libelle'] == 'Protocole d’hygiène');
    expect(nouveau['reference'], startsWith('DOC-2026-'));
    expect(nouveau['circuit'], 'redaction');
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('bibliothèque : un document réservé à d’autres rôles est absent pour un lecteur', (t) async {
    final role = lecteurSeul('ged-bibliotheque');
    if (role == null) return; // aucune lecture seule dans la matrice : rien à prouver ici
    final m = poste({
      'documents': [
        {'id': 'D4', 'statut': 'actif', 'reference': 'DOC-2026-00004', 'libelle': 'Document réservé', 'categorie': 'courrier', 'version': 1, 'etatValidation': 'valide', 'rolesLecture': ['__aucun__']},
        {'id': 'D5', 'statut': 'actif', 'reference': 'DOC-2026-00005', 'libelle': 'Document ouvert', 'categorie': 'courrier', 'version': 1, 'etatValidation': 'valide'},
      ],
    });
    await ouvrir(t, m, 'ged-bibliotheque', role: role);
    expect(find.text('Document ouvert'), findsWidgets);
    expect(find.text('Document réservé'), findsNothing);
    expect(find.widgetWithText(BoutonSigh, 'Rédiger un document'), findsNothing, reason: 'sans droit d’écrire, la commande est absente');
  });

  testWidgets('enquêtes : brouillon sans recueil, activation, questionnaire papier, export CSV dédié', (t) async {
    final m = poste({
      'enquetes': [
        {
          'id': 'E1', 'statut': 'actif', 'reference': 'ENQ-010', 'titre': 'Accueil de la maternité', 'service': 'Maternité', 'statutCampagne': 'brouillon', 'aValider': false,
          'questions': [
            {'code': 'Q1', 'libelle': 'Qualité de l’accueil', 'type': 'note'}
          ]
        }
      ],
      'reponsesEnquetes': [],
      'jetonsEnquete': [],
    });
    String? ecrit;
    final avant = ImpressionPoste.enregistrerTexte;
    ImpressionPoste.enregistrerTexte = (contenu, nom) async {
      ecrit = contenu;
      return 'C:/exports/$nom';
    };
    addTearDown(() => ImpressionPoste.enregistrerTexte = avant);
    await ouvrir(t, m, 'adm-enquetes');
    expect(find.text('Brouillon'), findsWidgets);
    expect(find.widgetWithText(BoutonSigh, 'Recueillir'), findsNothing, reason: 'une campagne en brouillon ne recueille rien');
    await cliquer(t, find.byTooltip('Activer l’enquête'));
    expect(admStatutCampagneCode(m.collection('enquetes').parId('E1')!), 'active');
    await cliquer(t, find.byTooltip('Saisir un questionnaire papier'));
    poser(t, {'_feuillet': 'F-12', '_date': '2026-10-29', 'Q1': '4'});
    await cliquer(t, find.widgetWithText(BoutonSigh, 'Enregistrer la transcription'));
    final r = m.collection('reponsesEnquetes').actives.single;
    expect(r['canal'], admCanalPapier);
    expect(r['service'], 'Maternité');
    expect(r['feuillet'], 'F-12');
    await t.pump(const Duration(seconds: 10));
    await cliquer(t, find.byTooltip('Exporter les réponses (CSV)'));
    await t.pump(const Duration(milliseconds: 300));
    expect(ecrit, contains('"Qualité de l’accueil"'));
    expect(ecrit, contains('"F-12"'));
    await cliquer(t, find.byTooltip('Clôturer l’enquête'));
    expect(admStatutCampagneCode(m.collection('enquetes').parId('E1')!), 'cloturee');
    expect(find.byTooltip('Saisir un questionnaire papier'), findsNothing);
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('bibliothèque des états : favori par utilisateur, « À régler » sans réglage', (t) async {
    final m = poste({'favorisEtats': [], 'reglagesEtats': []});
    await ouvrir(t, m, 'rapports-bibliotheque');
    expect(find.textContaining('Périodicité : À régler'), findsWidgets);
    await cliquer(t, find.byTooltip('Ajouter aux favoris'));
    expect(m.collection('favorisEtats').actives, hasLength(1));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Mes états favoris'), findsWidgets);
    expect(find.widgetWithText(BoutonSigh, 'Exécuter'), findsOneWidget);
    expect(find.widgetWithText(BoutonSigh, 'Éditer'), findsNWidgets(76), reason: 'le catalogue garde ses « Éditer »');
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('générateur de requêtes : source, colonnes, regroupement, calculs, export CSV ; une source fermée est absente', (t) async {
    final m = poste({
      'factures': [
        {'id': 'F1', 'statut': 'actif', 'numero': 'FP-1', 'date': '2026-10-01', 'assureur': 'A', 'montantTTC': 1000},
        {'id': 'F2', 'statut': 'actif', 'numero': 'FP-2', 'date': '2026-10-02', 'assureur': 'A', 'montantTTC': 2000},
        {'id': 'F3', 'statut': 'archive', 'numero': 'FP-3', 'date': '2026-10-03', 'assureur': 'B', 'montantTTC': 9000},
      ],
      'modelesRequetes': [],
    });
    String? ecrit;
    final avant = ImpressionPoste.enregistrerTexte;
    ImpressionPoste.enregistrerTexte = (contenu, nom) async {
      ecrit = contenu;
      return 'C:/exports/$nom';
    };
    addTearDown(() => ImpressionPoste.enregistrerTexte = avant);
    await ouvrir(t, m, 'rapports-generateur');
    await cliquer(t, find.byKey(const Key('req:source:factures')));
    await cliquer(t, find.byKey(const Key('req:grp:assureur')));
    await cliquer(t, find.byKey(const Key('req:calc:somme:montantTTC')));
    await cliquer(t, find.byKey(const Key('req:executer')));
    expect(find.text('2 fiche(s) retenue(s).'), findsOneWidget, reason: 'la facture archivée n’est pas lue');
    await cliquer(t, find.byKey(const Key('req:csv')));
    await t.pump(const Duration(milliseconds: 300));
    expect(ecrit, contains('"Somme — Montant TTC"'));
    expect(ecrit, contains('"3000"'));
    await t.pump(const Duration(seconds: 10));

    // Un rôle qui ouvre le générateur mais pas les factures : la source est ABSENTE.
    final mat = donnees.matrice;
    final role = mat.roles.where((r) => !mat.estArchive(r) && mat.peutVoir(r, 'rapports-generateur') && !mat.peutVoir(r, 'm8-factures')).firstOrNull;
    if (role != null) {
      await ouvrir(t, poste({}), 'rapports-generateur', role: role);
      expect(find.byKey(const Key('req:source:factures')), findsNothing);
    }
  });
}
