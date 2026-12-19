// Suites du vidage du jeu de démonstration (Direction, 21/11/2026) :
//  1. les fiches FICTIVES des référentiels conservés (produits, fournisseurs, souscripteurs, ambulances, en plus des prestataires) partent au vidage, jamais une fiche réelle ;
//  2. la suppression physique se lance DEPUIS LA MÈRE : refus NOMMÉ sur un poste fileul rattaché, la mère (ou un poste non rattaché) la lance, un fileul la reçoit ;
//  3. la sauvegarde qui la précède est CHIFFRÉE (.sghx, clé de la clinique), relue ; sans elle, rien n'est supprimé.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show CfbRefusArchivage, ErreurExport, IdentiteClinique, cfbEssentielles, cfbEstFicheDuJeuConservee, cfbFichesDuJeuConservees;
import 'package:sigh_poste/core/etat_installation.dart';
import 'package:sigh_poste/core/parametres_poste.dart';
import 'package:sigh_poste/core/service_installation.dart';
import 'package:sigh_poste/donnees/base_portable_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/cfg/cfb_commun.dart' show cfbPoserReglage;
import 'package:sigh_poste/modules/cfg/cfb_systeme.dart';
import 'package:sigh_sync/sigh_sync.dart' show ExportPortable;

import 'aide_nettoyage.dart';
import 'aide_polices.dart';
import 'm14_aide.dart';
import 'aide_admin.dart';

Magasin livre() => avecAdminInstallation(Magasin.depuisDossier(Magasin.collectionsDuJeu, 'assets/donnees/jeu'));

final cle = List<int>.generate(32, (i) => (i * 11 + 5) % 256);
final autreCle = List<int>.generate(32, (i) => (i * 13 + 1) % 256);

const quatre = ['produits', 'fournisseurs', 'souscripteurs', 'ambulances'];

int nbActivite(Magasin m) {
  final conservees = cfbCollectionsConservees();
  return [for (final n in cfbNomsCollections()) if (!conservees.contains(n)) n].fold<int>(0, (a, n) => a + m.collection(n).toutes.length);
}

Future<void> rattacher(Magasin m) =>
    ServiceInstallation.de(m).attacher(StockageMemoire(), ParametresPoste(uuidPoste: 'u', installation: EtatInstallation.vide, rejoint: true, adresseMere: 'http://127.0.0.1:1'));

void main() {
  setUpAll(chargerPolices);
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('sigh-vidage-suites-'));
  tearDown(() => supprimerTemp(tmp));

  ServiceBasePortable service(Magasin m, {String? dossier, List<int>? laCle}) => ServiceBasePortable(
      magasin: m, dossierDonnees: dossier ?? tmp.path, role: () => 'fileul', cleClinique: () async => laCle ?? cle, peut: (_) => true, rattache: () => false)
    ..installer();

  Magasin pret() {
    final m = livre();
    cfbPoserReglage(m, 'reinitAutorisee', true);
    return m;
  }

  group('1. fiches fictives des autres référentiels', () {
    test('le jeu livré marque `fictif` sur ces fiches ; la donnée du dictionnaire les désigne, et seulement elles', () {
      final m = livre();
      for (final n in quatre) {
        expect(cfbFichesDuJeuConservees[n], 'fictif', reason: n);
        final col = m.collection(n);
        expect(col.actives.where((f) => cfbEstFicheDuJeuConservee(n, f)).length, greaterThan(0), reason: n);
      }
      expect(m.collection('produits').actives.where((f) => cfbEstFicheDuJeuConservee('produits', f)).length, 150);
      expect(m.collection('ambulances').actives.where((f) => !cfbEstFicheDuJeuConservee('ambulances', f)).length, 1, reason: 'la fiche « à compléter » du jeu n\'est pas fictive');
    });

    test('ARCHIVAGE puis SUPPRESSION PHYSIQUE : plus aucune fiche fictive ; la fiche réelle ajoutée avant reste ; l\'activité (mouvements, lots) part avec', () async {
      final m = pret();
      final reelles = <String, String>{};
      for (final n in quatre) {
        reelles[n] = '${m.collection(n).inserer({'statut': 'actif', 'nom': 'Réel $n', 'libelle': 'Réel $n', 'designation': 'Réel $n', 'code': 'REEL-$n'}).fiche['id']}';
      }
      // Un produit FICTIF qui a des mouvements de stock : les mouvements sont de l'activité, ils partent avec lui (archivés, puis supprimés).
      final fictif = m.collection('produits').actives.firstWhere((f) => cfbEstFicheDuJeuConservee('produits', f));
      final mvtAvant = m.collection('mouvements').toutes.length;
      expect(mvtAvant, greaterThan(0));
      final avantReferentiels = {for (final n in quatre) n: m.collection(n).toutes.length};

      cfbArchiverJeuDemo(m, motifDuGeste: 'Mise en production');
      for (final n in quatre) {
        final col = m.collection(n);
        expect(col.actives.where((f) => cfbEstFicheDuJeuConservee(n, f)), isEmpty, reason: '$n : aucune fictive en service');
        expect(col.actives.map((f) => f['id']), contains(reelles[n]), reason: '$n : la réelle reste');
        expect(col.toutes.length, avantReferentiels[n], reason: '$n : archiver ne supprime rien');
      }
      expect(m.collection('mouvements').actives, isEmpty);
      expect(m.collection('mouvements').toutes.length, mvtAvant, reason: 'les mouvements sont archivés avec le produit fictif, pas supprimés');
      m.collection('produits').restaurer(fictif['id']);
      expect(m.collection('produits').actives.map((f) => f['id']), contains(fictif['id']), reason: 'restaurable depuis la Corbeille');
      m.collection('produits').archiver(fictif['id']);

      service(m);
      final r = await cfbSupprimerAvecSauvegardeChiffree(m, motif: 'Fin de la recette', confirmation: IdentiteClinique.confirmationReinit, second: 'Dr Direction');
      for (final n in quatre) {
        final col = m.collection(n);
        expect(col.toutes.where((f) => cfbEstFicheDuJeuConservee(n, f)), isEmpty, reason: '$n : fictives archivées ou non, parties');
        expect(col.toutes.map((f) => f['id']), contains(reelles[n]), reason: '$n : la réelle reste');
      }
      expect(m.collection('mouvements').toutes, isEmpty);
      expect(m.collection('lots').toutes, isEmpty);
      expect((r.bilan.collections), containsAll(quatre));
    });

    casM14('écrans produits, fournisseurs et répertoire des ambulances : plus aucune fiche du jeu après le vidage, la fiche réelle seule', (t) async {
      final m = pret();
      final fictifs = {for (final n in quatre) n: m.collection(n).actives.where((f) => cfbEstFicheDuJeuConservee(n, f)).toList()};
      m.collection('produits').inserer({'statut': 'actif', 'designation': 'Produit réel unique', 'code': 'REEL-P', 'categorie': 'Médicaments', 'unite': 'Boîte', 'stock': 0, 'prixVente': 100, 'prixAchat': 50, 'seuilAlerte': 1});
      m.collection('fournisseurs').inserer({'statut': 'actif', 'nom': 'Fournisseur réel unique', 'code': 'REEL-F'});
      cfbArchiverJeuDemo(m, motifDuGeste: 'Mise en production');
      final sauvegarde = await t.runAsync(() async {
        service(m);
        return cfbSauvegardeChiffreeAvantSuppression(m);
      });
      cfbSupprimerJeuPhysiquement(m, motif: 'Fin de la recette', confirmation: IdentiteClinique.confirmationReinit, second: 'Dr Direction', confirme: true, sauvegarde: sauvegarde);

      await ouvrirM14(t, m, 'm6-produits', role: 'admin');
      for (final f in fictifs['produits']!.take(8)) {
        expect(find.textContaining('${f['designation']}'), findsNothing, reason: 'produit du jeu ${f['designation']}');
      }
      expect(find.textContaining('Produit réel unique'), findsWidgets);
      await ouvrirM14(t, m, 'm7-fournisseurs', role: 'admin');
      for (final f in fictifs['fournisseurs']!) {
        expect(find.textContaining('${f['nom']}'), findsNothing, reason: 'fournisseur du jeu ${f['nom']}');
      }
      expect(find.textContaining('Fournisseur réel unique'), findsWidgets);
      await ouvrirM14(t, m, 'm13-repertoire-ambulances', role: 'admin');
      for (final f in fictifs['ambulances']!) {
        expect(find.textContaining('${f['libelle']}'), findsNothing, reason: 'ambulance du jeu ${f['libelle']}');
      }
      expect(find.textContaining('Numéro fictif de démonstration'), findsNothing);
      // Souscripteurs : écran des conventions (M9) — la collection est vide de fiches du jeu.
      expect(m.collection('souscripteurs').toutes.where((f) => cfbEstFicheDuJeuConservee('souscripteurs', f)), isEmpty);
    });
  });

  group('2. suppression physique : à lancer depuis la mère', () {
    test('un fileul RATTACHÉ : refus NOMMÉ (code, motif, geste), avant toute écriture et avant toute sauvegarde ; rien n\'est supprimé', () async {
      final m = pret();
      await rattacher(m);
      service(m);
      final avant = nbActivite(m);
      final auditAvant = m.collection('audit').toutes.length;
      Object? e;
      try {
        await cfbSupprimerAvecSauvegardeChiffree(m, motif: 'Fin de la recette', confirmation: IdentiteClinique.confirmationReinit, second: 'Dr Direction');
      } catch (x) {
        e = x;
      }
      expect(e, isA<CfbRefusArchivage>());
      final r = e as CfbRefusArchivage;
      expect(r.code, 'suppression_depuis_la_mere');
      expect(r.motif, contains('depuis le poste mère'));
      expect(r.geste, contains('poste mère'));
      expect(nbActivite(m), avant);
      expect(m.collection('audit').toutes.length, auditAvant);
      expect(Directory('${tmp.path}/sauvegardes-avant-suppression').existsSync(), isFalse, reason: 'refusé avant d\'écrire quoi que ce soit');
      // La commande de bas niveau refuse aussi (les gardes sont tenues ici, non seulement par le bouton).
      expect(() => cfbSupprimerJeuPhysiquement(m, motif: 'x', confirmation: IdentiteClinique.confirmationReinit, second: 'Dr Direction', confirme: true, sauvegarde: 'a.sghx'),
          throwsA(isA<CfbRefusArchivage>().having((x) => x.code, 'code', 'suppression_depuis_la_mere')));
      // L'ARCHIVAGE (défaut, RG-14) reste permis sur un fileul : seul le geste destructeur est réservé à la mère.
      expect(cfbArchiverJeuDemo(m, motifDuGeste: 'Mise en production').total, greaterThan(0));
    });

    test('un poste NON rattaché (ou la mère) la lance : sauvegarde chiffrée, puis suppression', () async {
      final m = pret();
      service(m);
      final r = await cfbSupprimerAvecSauvegardeChiffree(m, motif: 'Fin de la recette', confirmation: IdentiteClinique.confirmationReinit, second: 'Dr Direction');
      expect(r.sauvegarde, endsWith('.sghx'));
      expect(m.collection('patients').toutes, isEmpty);
    });

    test('un fileul rattaché REÇOIT la suppression de la mère : son activité est purgée, ses référentiels réels restent ; un poste non rattaché ne purge rien', () async {
      final m = livre();
      final reel = '${m.collection('produits').inserer({'statut': 'actif', 'designation': 'Produit réel', 'code': 'REEL'}).fiche['id']}';
      expect(cfbPurgerSurSuppressionDeLaMere(m, 2), isNull, reason: 'non rattaché : sans effet');
      expect(m.collection('patients').toutes, isNotEmpty);
      await rattacher(m);
      final bilan = cfbPurgerSurSuppressionDeLaMere(m, 2)!;
      expect(bilan.enregistrements, greaterThan(1000));
      expect(m.collection('patients').toutes, isEmpty);
      expect(m.collection('factures').toutes, isEmpty);
      expect(m.collection('produits').toutes.map((f) => f['id']), [reel]);
      expect(m.collection('audit').toutes.length, 1);
      final apres = (m.collection('audit').toutes.single['apres'] as Map).cast<String, Object?>();
      expect([apres['origine'], apres['epoque']], ['mere', 2]);
      expect('${apres['motif']}', contains('décidée à la mère'));
    });
  });

  group('3. sauvegarde CHIFFRÉE avant la suppression', () {
    test('un fichier .sghx : aucune donnée en clair (nom de patient, produit), relu avec la clé de la clinique, refusé avec une autre', () async {
      final m = pret();
      final r = await service(m).exporterAvantSuppression();
      expect(r.chemin, endsWith('.sghx'));
      expect(r.chemin, contains('sauvegardes-avant-suppression'));
      expect(r.verifie, isTrue);
      final octets = File(r.chemin).readAsBytesSync();
      final brut = latin1.decode(octets);
      for (final p in m.collection('patients').toutes.take(40)) {
        expect(brut.contains('${p['nom']}'), isFalse, reason: 'le nom ${p['nom']} ne doit pas apparaître en clair');
        expect(brut.contains('${p['prenom']}'), isFalse);
      }
      // Seul le manifeste (en clair, par conception : compteurs, schéma, empreinte) est lisible ; il ne porte aucune fiche.
      expect(brut.contains('DUPOND'), isFalse);
      expect(utf8.decode(octets, allowMalformed: true).contains('Kadidja'), isFalse);
      // Relecture avec la clé de la clinique : le contenu est entier ; empreinte vérifiée.
      final ouvert = await ExportPortable.ouvrir(octets, cle);
      expect(ouvert.contenu.collections['patients']!.length, m.collection('patients').toutes.length);
      expect((await ExportPortable.verifier(octets, cle)).manifeste.empreinte, ouvert.manifeste.empreinte);
      await expectLater(ExportPortable.ouvrir(octets, autreCle), throwsA(isA<ErreurExport>()));
      // L'ancien JSON, lui, contenait tout en clair : c'est ce que la sauvegarde remplace.
      final enClair = const JsonEncoder().convert({'patients': m.collection('patients').toutes});
      expect(enClair.contains('Kadidja'), isTrue);
      expect(cfbRefusSauvegarde(r.chemin), isNull);
    });

    test('échec d\'ÉCRITURE : rien n\'est supprimé (ni fiche, ni journal)', () async {
      final m = pret();
      // Le « dossier des données » est un FICHIER : le dossier des sauvegardes ne peut pas être créé.
      final fichier = File('${tmp.path}/pas-un-dossier')..writeAsStringSync('x');
      service(m, dossier: fichier.path);
      final avant = nbActivite(m);
      final auditAvant = m.collection('audit').toutes.length;
      await expectLater(cfbSupprimerAvecSauvegardeChiffree(m, motif: 'Fin de la recette', confirmation: IdentiteClinique.confirmationReinit, second: 'Dr Direction'), throwsA(isA<FileSystemException>()));
      expect(nbActivite(m), avant);
      expect(m.collection('audit').toutes.where((a) => '${a['action']}'.contains('Réinitialisation des jeux de test') || '${a['action']}'.contains('Sauvegarde chiffrée')), isEmpty,
          reason: 'ni vidage, ni sauvegarde annoncée au journal');
      expect(auditAvant, greaterThan(0), reason: 'le journal d’avant est intact');
    });

    test('clé de la clinique absente : refus nommé CLE_ABSENTE, rien n\'est supprimé', () async {
      final m = pret();
      ServiceBasePortable(magasin: m, dossierDonnees: tmp.path, role: () => 'fileul', cleClinique: () async => null, peut: (_) => true, rattache: () => false).installer();
      final avant = nbActivite(m);
      await expectLater(cfbSupprimerAvecSauvegardeChiffree(m, motif: 'Fin de la recette', confirmation: IdentiteClinique.confirmationReinit, second: 'Dr Direction'),
          throwsA(isA<ErreurExport>().having((e) => e.code, 'code', 'CLE_ABSENTE')));
      expect(nbActivite(m), avant);
    });

    test('service de sauvegarde absent : refus nommé SAUVEGARDE_INDISPONIBLE, rien n\'est supprimé', () async {
      final m = pret();
      final avant = nbActivite(m);
      await expectLater(cfbSupprimerAvecSauvegardeChiffree(m, motif: 'Fin de la recette', confirmation: IdentiteClinique.confirmationReinit, second: 'Dr Direction'),
          throwsA(isA<ErreurExport>().having((e) => e.code, 'code', 'SAUVEGARDE_INDISPONIBLE')));
      expect(nbActivite(m), avant);
    });

    test('la commande de bas niveau exige une sauvegarde chiffrée EXISTANTE : absente, JSON en clair ou fichier illisible sont refusés (sauvegarde_absente)', () {
      final m = pret();
      final avant = nbActivite(m);
      final json = File('${tmp.path}/sauvegarde.json')..writeAsStringSync('{"patients": []}');
      final faux = File('${tmp.path}/faux.sghx')..writeAsStringSync('ceci n\'est pas un export');
      for (final s in [null, '', '${tmp.path}/inexistant.sghx', json.path, faux.path]) {
        expect(() => cfbSupprimerJeuPhysiquement(m, motif: 'Fin', confirmation: IdentiteClinique.confirmationReinit, second: 'Dr Direction', confirme: true, sauvegarde: s),
            throwsA(isA<CfbRefusArchivage>().having((e) => e.code, 'code', 'sauvegarde_absente')),
            reason: 'sauvegarde « $s »');
      }
      expect(nbActivite(m), avant);
    });
  });
}
