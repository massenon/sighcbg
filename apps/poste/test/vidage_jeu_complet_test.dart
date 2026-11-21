import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart' show CfbRefusArchivage, IdentiteClinique, cfbActiviteHorsJeu, cfbEssentielles, cfbEstFicheDuJeuConservee, cfbFichesDuJeuConservees;
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/cfg/cfb_commun.dart' show cfbPoserReglage;
import 'package:sigh_poste/modules/cfg/cfb_systeme.dart';

import 'aide_polices.dart';
import 'm14_aide.dart';

/// Le vidage du jeu de démonstration vide TOUT (Direction, 21/11/2026) : prestataires externes « fictifs de démonstration » compris, archives comprises (celles de l'utilisateur et celles de la mise en
/// production), Corbeille, journal d'audit (une ligne de trace reste, RG-12), collections créées à l'usage. Les référentiels, le paramétrage, les comptes et les droits restent. Banc au GESTE, sur le
/// jeu LIVRÉ (`assets/donnees/jeu`).
Magasin livre() => Magasin.depuisDossier(Magasin.collectionsDuJeu, 'assets/donnees/jeu');

Set<String> conservees() => {...cfbEssentielles, ...cfbCollectionsTechniques};

List<String> activite() => [for (final n in cfbNomsCollections()) if (!conservees().contains(n)) n];

void main() {
  setUpAll(chargerPolices);

  test('le jeu livré porte douze prestataires fictifs ; la donnée du dictionnaire les désigne, et seulement eux', () {
    final m = livre();
    final col = m.collection('prestataires');
    expect(cfbFichesDuJeuConservees.keys, contains('prestataires'));
    expect(col.actives.where((f) => cfbEstFicheDuJeuConservee('prestataires', f)).length, 12);
    expect(cfbEstFicheDuJeuConservee('prestataires', {'nom': 'Dr Réel'}), isFalse);
    expect(cfbEstFicheDuJeuConservee('actes', {'fictif': true}), isFalse, reason: 'une collection absente de la donnée n\'est jamais touchée');
    for (final n in cfbActiviteHorsJeu) {
      expect(conservees().contains(n), isFalse, reason: '$n est de l\'activité');
      expect(cfbNomsCollections(), contains(n));
    }
  });

  group('archivage puis suppression physique, jeu livré', () {
    late Magasin m;
    late Map<String, int> referentielsAvant;
    late String realId;
    late int fichesDuJeu;

    setUpAll(() {
      m = livre();
      cfbPoserReglage(m, 'reinitAutorisee', true);
      // Un prestataire RÉEL (sans le marquage fictif) : il ne doit jamais partir.
      realId = '${m.collection('prestataires').inserer({'statut': 'actif', 'nom': 'Dr Réel', 'specialite': 'Cardiologie', 'tarifActe': 15000, 'actesRealises': 2}, prefixe: 'PRE').fiche['id']}';
      // Des fiches d'activité créées à l'usage, hors du jeu livré (facture à une entreprise, clôture) et une fiche archivée par l'UTILISATEUR.
      m.collection('facturesTiers').inserer({'statut': 'actif', 'numero': 'FT-1'});
      m.collection('clotures').inserer({'statut': 'actif', 'annee': 2025});
      final p = m.collection('patients');
      p.archiver(p.actives.first['id']);
      referentielsAvant = {for (final n in cfbEssentielles) if (!{'audit', 'utilisateurs', 'prestataires', 'installationClinique'}.contains(n)) n: m.collection(n).toutes.length};
      fichesDuJeu = activite().fold(0, (a, n) => a + m.collection(n).toutes.length);
    });

    test('ARCHIVAGE : plus aucune fiche active, prestataires fictifs compris ; la fiche réelle reste ; rien n\'est supprimé', () {
      final bilan = cfbArchiverJeuDemo(m, motifDuGeste: 'Mise en production');
      for (final n in activite()) {
        if (n == 'echeancesFiscales') continue;
        expect(m.collection(n).actives, isEmpty, reason: n);
      }
      final pre = m.collection('prestataires');
      expect(pre.actives.map((f) => f['id']), [realId], reason: 'seul le prestataire réel reste en service');
      expect(pre.archivees, isEmpty, reason: 'les fictifs archivés ne paraissent plus aux écrans');
      expect(pre.archiveesAvecJeu.length, 12, reason: 'la Corbeille les garde, restaurables');
      expect(bilan.parCollection['prestataires'], 12);
      expect(m.collection('facturesTiers').actives, isEmpty, reason: 'une collection créée à l\'usage est archivée aussi');
      expect(m.collection('clotures').actives, isEmpty);
      expect(m.collection('audit').toutes, isNotEmpty, reason: 'l\'archivage garde le journal');
      expect(cfbCorbeille(m).where((l) => l.collection == 'prestataires').length, 12);
    });

    test('SUPPRESSION PHYSIQUE : refus nommés avant toute écriture, puis tout part (archives, corbeille, journal) sauf la ligne de trace', () {
      final avant = activite().fold<int>(0, (a, n) => a + m.collection(n).toutes.length);
      expect(avant, fichesDuJeu);
      void refuse(String attendu, {String m1 = 'Fin de la recette', String conf = IdentiteClinique.confirmationReinit, String second = 'Dr Direction', bool confirme = true}) {
        expect(() => cfbSupprimerJeuPhysiquement(m, motif: m1, confirmation: conf, second: second, confirme: confirme), throwsA(isA<CfbRefusArchivage>().having((e) => e.motif, 'motif', contains(attendu))));
        expect(activite().fold<int>(0, (a, n) => a + m.collection(n).toutes.length), avant, reason: 'refusé : rien n\'est écrit');
      }

      refuse('nom de la clinique', conf: 'autre');
      refuse('second profil', second: '  ');
      refuse('autre personne', second: m.utilisateur);
      refuse('Motif obligatoire', m1: '  ');
      refuse('confirmer', confirme: false);
      cfbPoserReglage(m, 'reinitAutorisee', false);
      refuse('fermée');
      cfbPoserReglage(m, 'reinitAutorisee', true);

      final bilan = cfbSupprimerJeuPhysiquement(m, motif: 'Fin de la recette', confirmation: IdentiteClinique.confirmationReinit, second: 'Dr Direction', confirme: true, sauvegarde: '/tmp/sauvegarde.json');
      for (final n in activite()) {
        // Le calendrier fiscal, dérivé d'un document, revient aussitôt SANS aucun règlement (ce n'est pas une fiche du jeu).
        if (n == 'echeancesFiscales') {
          expect(m.collection(n).toutes.any((e) => e['paye'] == true), isFalse);
          continue;
        }
        expect(m.collection(n).toutes, isEmpty, reason: '$n : actives, archivées et archivées par le jeu : tout est parti');
      }
      expect(bilan.collections, contains('prestataires'));
      expect(bilan.enregistrements, greaterThanOrEqualTo(fichesDuJeu), reason: 'le bilan compte aussi les prestataires fictifs');
      // Les 12 fictifs sont partis, archivés ou non ; le prestataire réel reste.
      expect(m.collection('prestataires').toutes.map((f) => f['id']), [realId]);
      // Corbeille vide (hors rôles et comptes archivés qui ferment un accès).
      expect(cfbCorbeille(m).where((l) => !{'rbac', 'utilisateurs'}.contains(l.collection)), isEmpty);
      // Journal : UNE ligne de trace, qui dit qui, quand, combien (RG-12).
      final audit = m.collection('audit').toutes;
      expect(audit.length, 1);
      expect(audit.single['action'], 'Réinitialisation des jeux de test');
      expect(audit.single['utilisateur'], m.utilisateur);
      expect(audit.single['dateHeure'], isNotNull);
      final apres = (audit.single['apres'] as Map).cast<String, Object?>();
      expect(apres['enregistrements'], bilan.enregistrements);
      expect(apres['secondProfil'], 'Dr Direction');
      expect(apres['sauvegardePrealable'], '/tmp/sauvegarde.json');
      expect(apres['fichesFictivesRetirees'], 12);
      // Les référentiels, le paramétrage, les droits, les tarifs restent.
      for (final e in referentielsAvant.entries) {
        expect(m.collection(e.key).toutes.length, e.value, reason: '${e.key} est conservé');
      }
      expect(m.collection('rbac').toutes, isNotEmpty);
      expect(m.collection('tarifs').toutes, isNotEmpty);
      expect(m.collection('modulesManifeste').toutes, isNotEmpty);
    });
  });

  test('le mode ARCHIVAGE (défaut) ne supprime rien : les fictifs de prestataires sont restaurables', () {
    final m = livre();
    cfbPoserReglage(m, 'reinitAutorisee', true);
    final avant = m.collection('prestataires').toutes.length;
    cfbArchiverJeuDemo(m, motifDuGeste: 'Mise en production');
    expect(m.collection('prestataires').toutes.length, avant);
    final f = m.collection('prestataires').archiveesAvecJeu.first;
    m.collection('prestataires').restaurer(f['id']);
    expect(m.collection('prestataires').actives.map((x) => x['id']), [f['id']]);
  });

  casM14('« Prestataires externes » après le vidage : liste vide, KPI à zéro, « Archivés 0 »', (t) async {
    final m = livre();
    cfbPoserReglage(m, 'reinitAutorisee', true);
    // Avant : les vacataires fictifs sont à l'écran.
    await ouvrirM14(t, m, 'm10-prestataires', role: 'admin');
    expect(find.textContaining('vacataire (fictif de démonstration)'), findsWidgets);
    cfbArchiverJeuDemo(m, motifDuGeste: 'Mise en production');
    cfbSupprimerJeuPhysiquement(m, motif: 'Fin de la recette', confirmation: IdentiteClinique.confirmationReinit, second: 'Dr Direction', confirme: true);
    await ouvrirM14(t, m, 'm10-prestataires', role: 'admin');
    expect(find.textContaining('fictif de démonstration'), findsNothing);
    expect(m.collection('prestataires').toutes, isEmpty);
    expect(find.text('Prestataires référencés'), findsOneWidget);
    expect(find.text('Actes du mois'), findsOneWidget);
    final onglets = t.widget<OngletsSigh>(find.byType(OngletsSigh).first).onglets;
    expect(onglets.first.compte, 0, reason: 'la liste est vide');
    expect(onglets.last.libelle, 'Archivés');
    expect(onglets.last.compte, 0, reason: '« Archivés 0 »');
    // Le KPI « Actes du mois » est à zéro : aucun des 30 actes du jeu ne reste.
    expect(find.textContaining('30'), findsNothing);
  });

  casM14('même écran après l\'ARCHIVAGE seul : liste vide, « Archivés 0 » (la Corbeille garde les fictifs)', (t) async {
    final m = livre();
    cfbPoserReglage(m, 'reinitAutorisee', true);
    cfbArchiverJeuDemo(m, motifDuGeste: 'Mise en production');
    await ouvrirM14(t, m, 'm10-prestataires', role: 'admin');
    expect(find.textContaining('fictif de démonstration'), findsNothing);
    final onglets = t.widget<OngletsSigh>(find.byType(OngletsSigh).first).onglets;
    expect(onglets.first.compte, 0);
    expect(onglets.last.compte, 0);
    expect(m.collection('prestataires').archiveesAvecJeu.length, 12);
  });
}
