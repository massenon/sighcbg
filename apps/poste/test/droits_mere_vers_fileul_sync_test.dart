import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/migration_droits_defaut.dart';
import 'package:sigh_poste/donnees/service_droits.dart';
import 'package:sigh_poste/sync/configuration_sync.dart';
import 'package:sigh_poste/sync/transcription_mobile.dart' show PieceSync;
import 'package:sigh_sync/src/mere.dart' show collectionsPosteSeulement, familles;

/// LES DROITS DE RÔLE SYNCHRONISÉS (décision de l'utilisateur du 10/12/2026, points 2 et 3) : une fiche de rôle réglée à la mère (« Rôles & permissions », ou la migration des droits
/// par défaut) arrive sur le fileul par la configuration diffusée (`rbac`, famille R : la mère seule écrit), s'applique À CHAUD (`DonneesNavigation.aChaud`) — l'écran paraît ou
/// disparaît — et c'est la MÊME fiche que le journal porte au téléphone (rien n'exclut `rbac` du chemin du mobile).
final donnees = DonneesNavigation.depuisDossier();
const collections = ['rbac', 'modulesActifs', 'specialites', 'audit'];

/// Une mère, un fileul, et le journal entre les deux (ce que `POST /admin/referentiel` écrit, ce que `GET /liste` relit) : le chemin réel de la configuration, sans réseau.
class Clinique {
  Clinique() {
    ServiceDroits.de(mere).fileulRattache = () => false;
    ServiceDroits.de(fileul).fileulRattache = () => true;
    applicateur.poserGardes();
  }
  final mere = Magasin.depuisDossier(collections, 'assets/donnees/jeu');
  final fileul = Magasin.depuisDossier(collections, 'assets/donnees/jeu');
  final journal = <String, Map<String, Map<String, Object?>>>{};
  late final publicateur = PublicateurConfiguration(mere, (c, id, champs) async => (journal[c] ??= {})[id] = champs, collections: {'rbac'});
  late final applicateur = ApplicateurConfiguration(fileul, (c) async => [for (final e in (journal[c] ?? const {}).entries) PieceSync(e.key, e.value)], collections: {'rbac'});

  Future<void> synchroniser() async {
    await publicateur.pousser();
    await applicateur.tirer();
  }

  bool voit(Magasin m, String role, String ecran) => donnees.aChaud(m).matrice.peutVoir(role, ecran);
}

Fiche ficheStock(Magasin m) => m.collection('rbac').toutes.firstWhere((f) => f['role'] == 'stock');

/// La fiche du Gestionnaire de stock d'un poste INSTALLÉ AVANT la décision du 10/12/2026 : sans droit sur M9 (quelle que soit la graine livrée de l'installation).
void ficheDAvant(Magasin m) {
  final f = ficheStock(m);
  m.collection('rbac').mettreAJour(f['id'], {'droits': {...(f['droits'] as Map).cast<String, Object?>()}..remove('M9')}, journaliser: false);
}

/// Une décision de la mère sur M9 du Gestionnaire de stock.
void deciderM9(Magasin m, bool voir) {
  final f = ficheStock(m);
  ServiceDroits.de(m).decider(
      role: 'stock',
      valeurs: {'droits': {...(f['droits'] as Map).cast<String, Object?>(), 'M9': {'voir': voir, 'editer': voir, 'annuler': false}}},
      journal: 'Essai',
      motif: voir ? 'Ouverture' : 'Retrait');
}

void main() {
  test('la fiche `rbac` est de la configuration diffusée (R) et descend aussi au téléphone : mère, fileuls et mobile lisent la même', () {
    expect(collectionsConfiguration(), contains('rbac'));
    expect(familles['rbac'], 'R');
    expect(collectionsPosteSeulement, isNot(contains('rbac')), reason: 'le téléphone reçoit la même fiche de rôle que les postes');
  });

  test('une fiche modifiée sur la mère arrive sur le fileul : l’écran paraît, puis disparaît, à chaud', () async {
    final c = Clinique();
    // Départ connu, quelle que soit la graine de l'installation : M9 fermé au Gestionnaire de stock, diffusé.
    deciderM9(c.mere, false);
    await c.synchroniser();
    expect(c.voit(c.fileul, 'stock', 'm9-assures'), isFalse, reason: 'départ : le Gestionnaire de stock ne voit pas M9');
    deciderM9(c.mere, true);
    expect(c.voit(c.mere, 'stock', 'm9-assures'), isTrue, reason: 'à la mère, la décision s’applique aussitôt');
    await c.synchroniser();
    expect(c.voit(c.fileul, 'stock', 'm9-assures'), isTrue, reason: 'l’écran paraît sur le fileul, sans redémarrage');
    expect((ficheStock(c.fileul)['droits'] as Map)['M9'], {'voir': true, 'editer': true, 'annuler': false});
    // Le fileul ne peut pas la réécrire lui-même (famille R).
    expect(() => c.fileul.collection('rbac').mettreAJour(ficheStock(c.fileul)['id'], {'statut': 'archive'}), throwsA(isA<EcritureRefusee>()));
    // Retrait à la mère : l'écran disparaît du fileul.
    deciderM9(c.mere, false);
    await c.synchroniser();
    expect(c.voit(c.fileul, 'stock', 'm9-assures'), isFalse, reason: 'l’écran disparaît, à chaud');
  });

  group('la migration des droits par défaut (point 3)', () {
    /// La graine d'une installation qui ouvre M9 au Gestionnaire de stock (cas de la clinique d'origine) : la fiche livrée, plus M9.
    Fiche Function(String) graineAvecM9(Magasin m) => (role) {
          final f = ServiceDroits.de(m).graineDuRole(role) ?? ficheStock(m);
          return {...f, 'droits': {...(f['droits'] as Map).cast<String, Object?>(), 'M9': {'voir': true, 'editer': true, 'annuler': false}}};
        };

    test('la liste est versionnée : identifiants uniques, le premier cas est RD-1012-STOCK-M9', () {
      expect(migrationsDroits.map((x) => x.id).toSet(), hasLength(migrationsDroits.length));
      expect(migrationsDroits.first.id, 'RD-1012-STOCK-M9');
      expect(migrationsDroits.first.cles, ['droits.M9']);
    });

    test('appliquée UNE fois à la mère, tracée, rejouée sans doublon ; la fiche migrée part vers le fileul, l’écran y paraît', () async {
      final c = Clinique();
      ficheDAvant(c.mere);
      await c.synchroniser();
      expect(c.voit(c.fileul, 'stock', 'm9-assures'), isFalse, reason: 'poste installé avant la décision');
      final r1 = migrerDroitsParDefaut(c.mere, migrations: [migrationsDroits.first], graine: graineAvecM9(c.mere));
      expect(r1.single.issue, 'posee');
      final traces = c.mere.collection(drCollectionDecisions).toutes.where((d) => d[migChampMigration] == 'RD-1012-STOCK-M9').toList();
      expect(traces, hasLength(1));
      expect(traces.single['genre'], migGenreMiseAJour);
      expect(traces.single['auteur'], migAuteurMiseAJour);
      expect(migrerDroitsParDefaut(c.mere, migrations: [migrationsDroits.first], graine: graineAvecM9(c.mere)).single.issue, 'deja', reason: 'rejouable sans doublon');
      expect(c.mere.collection(drCollectionDecisions).toutes.where((d) => d[migChampMigration] == 'RD-1012-STOCK-M9'), hasLength(1));
      await c.synchroniser();
      expect(c.voit(c.fileul, 'stock', 'm9-assures'), isTrue, reason: 'la fiche migrée se synchronise comme toute autre');
    });

    test('elle ne touche JAMAIS une fiche que l’administrateur a déjà réglée lui-même (et le dit au journal)', () {
      final c = Clinique();
      ficheDAvant(c.mere);
      final f = ficheStock(c.mere);
      ServiceDroits.de(c.mere).decider(
          role: 'stock', valeurs: {'droits': {...(f['droits'] as Map).cast<String, Object?>(), 'M7': {'voir': true, 'editer': false, 'annuler': false}}}, journal: 'Réglage', motif: 'Choix de l’administrateur');
      final avant = Map<String, Object?>.of(ficheStock(c.mere));
      final r = migrerDroitsParDefaut(c.mere, migrations: [migrationsDroits.first], graine: graineAvecM9(c.mere));
      expect(r.single.issue, 'reglee_par_admin');
      expect(ficheStock(c.mere)['droits'], avant['droits'], reason: 'fiche intacte');
      expect(c.mere.collection('audit').toutes.where((a) => a['action'] == 'Migration de droits écartée' && a['reference'] == 'RD-1012-STOCK-M9'), hasLength(1));
      migrerDroitsParDefaut(c.mere, migrations: [migrationsDroits.first], graine: graineAvecM9(c.mere));
      expect(c.mere.collection('audit').toutes.where((a) => a['action'] == 'Migration de droits écartée'), hasLength(1), reason: 'dit une fois');
    });

    test('M-DROITS-1012-SANG : le laborantin reçoit « Banque de sang » et « Donneurs » (voir, éditer, sans annuler) UNE fois, tracée ; jamais sur une fiche réglée par l’administrateur', () async {
      final sang = migrationsDroits.where((x) => x.id == 'M-DROITS-1012-SANG').toList();
      expect(sang, hasLength(1));
      Fiche labo(Magasin m) => m.collection('rbac').toutes.firstWhere((f) => f['role'] == 'laborantin');
      void avant(Magasin m) {
        final f = labo(m);
        m.collection('rbac').mettreAJour(f['id'], {'droitsEcrans': {...(f['droitsEcrans'] as Map).cast<String, Object?>()}..remove('m5-banque-sang')..remove('m5-donneurs')}, journaliser: false);
      }

      final c = Clinique();
      avant(c.mere);
      await c.synchroniser();
      // La fiche du rôle d'un poste installé AVANT la décision ne porte pas ces deux écrans (le module M5 peut les ouvrir d'ailleurs : c'est la FICHE que la migration règle).
      bool porte(Magasin m) => ['m5-banque-sang', 'm5-donneurs'].every((e) => ((labo(m)['droitsEcrans'] as Map?) ?? const {}).containsKey(e));
      expect(porte(c.fileul), isFalse, reason: 'poste installé avant la décision');
      expect(migrerDroitsParDefaut(c.mere, migrations: sang).single.issue, 'posee');
      expect(migrerDroitsParDefaut(c.mere, migrations: sang).single.issue, 'deja', reason: 'rejouable sans doublon');
      final ecrans = (labo(c.mere)['droitsEcrans'] as Map);
      for (final e in ['m5-banque-sang', 'm5-donneurs']) {
        expect(ecrans[e], {'voir': true, 'editer': true, 'annuler': false}, reason: e);
      }
      expect(c.mere.collection(drCollectionDecisions).toutes.where((d) => d[migChampMigration] == 'M-DROITS-1012-SANG'), hasLength(1));
      await c.synchroniser();
      expect(porte(c.fileul), isTrue, reason: 'la fiche migrée arrive au fileul');
      expect(c.voit(c.fileul, 'laborantin', 'm5-banque-sang') && c.voit(c.fileul, 'laborantin', 'm5-donneurs'), isTrue, reason: 'et s’applique à chaud');

      final r = Clinique();
      avant(r.mere);
      final f = labo(r.mere);
      ServiceDroits.de(r.mere).decider(role: 'laborantin', valeurs: {'droits': {...((f['droits'] as Map?) ?? const {}).cast<String, Object?>(), 'M7': {'voir': true, 'editer': false, 'annuler': false}}}, journal: 'Réglage', motif: 'Choix de l’administrateur');
      expect(migrerDroitsParDefaut(r.mere, migrations: sang).single.issue, 'reglee_par_admin');
      expect((labo(r.mere)['droitsEcrans'] as Map).containsKey('m5-banque-sang'), isFalse, reason: 'fiche réglée par l’administrateur : intacte');
    });

    test('une installation dont la graine livrée ne porte pas le droit n’a rien à migrer', () {
      final c = Clinique();
      ficheDAvant(c.mere);
      final r = migrerDroitsParDefaut(c.mere).where((x) => x.id == 'RD-1012-STOCK-M9').toList();
      final g = ServiceDroits.de(c.mere).graineDuRole('stock');
      final graineM9 = g != null && (g['droits'] as Map?)?['M9'] != null;
      expect(r.single.issue, graineM9 ? 'posee' : 'sans_objet', reason: 'la valeur vient de la graine de l’installation');
    });
  });
}
