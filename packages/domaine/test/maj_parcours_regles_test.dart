// Le parcours guidé de mise à jour (Direction, 23/11/2026, BG 1 à BG 16) : copie exigée, écart de version, retour arrière, journal sans donnée de santé, migration M002.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

final now = DateTime(2026, 11, 23, 22);
PreuveMaj p(int h, {bool ok = true}) => PreuveMaj(date: now.subtract(Duration(hours: h)), verifiee: ok);

void main() {
  group('réglages BG 16 : définis une fois, bornés', () {
    test('valeurs et bornes de la Direction', () {
      expect(majHeuresDefaut, 24);
      expect((majHeuresMin, majHeuresMax), (1, 168));
      expect(majRetourArriereDefaut, 30);
      expect((majRetourArriereMin, majRetourArriereMax), (5, 480));
      expect(majEcartVersionDefaut, 1);
      expect((majEcartVersionMin, majEcartVersionMax), (0, 5));
      expect(majEcartDeploiementDefaut, 2);
      expect(majArretMaxDefaut, 60);
      expect((majArretMaxMin, majArretMaxMax), (5, 480));
    });
    test('le nom du réglage est celui de la décision, tous rangés dans une famille libellée', () {
      expect(cleMajAgeMaxCopieHeures, 'maj.ageMaxCopieHeures');
      for (final c in [cleMajAgeMaxCopieHeures, cleMajRetourArriereMinutes, cleMajArretMaxMinutes, cleMajEcartVersionTolere, cleMajEcartVersionDeploiement]) {
        final d = definitionsParametres.where((x) => x.cle == c).single;
        expect(libellesFamillesParametres[d.famille], isNotNull, reason: c);
        expect(d.min, isNotNull);
        expect(d.max, isNotNull);
        expect(d.source, contains('2026'), reason: 'chaque valeur dit sa source');
      }
      expect(definitionsParametres.where((x) => x.cle == 'maj.sauvegardeMaxHeures'), isEmpty, reason: 'un seul réglage, jamais deux');
    });
  });

  group('arrêt maximal toléré', () {
    test('le texte dit le réglage et la fenêtre conseillée', () {
      expect(majTexteArretPrevu(60), contains('Arrêt prévu : au plus 60 minutes ; fenêtre conseillée : la nuit'));
      expect(definitionsParametres.where((x) => x.cle == cleMajArretMaxMinutes).single.libelle, contains('à valider'));
    });
    test('durée mesurée contre le réglage : ARRET_TROP_LONG au-delà, rien en deçà', () {
      expect(majAlerteArret(duree: const Duration(minutes: 60), minutesMax: 60), isNull);
      final a = majAlerteArret(duree: const Duration(minutes: 61), minutesMax: 60, operation: 'La migration')!;
      expect(a.code, 'ARRET_TROP_LONG');
      expect(a.plus, {'minutes': 61, 'minutesMax': 60});
    });
  });

  group('BG 3 : un seul droit pour tout le parcours', () {
    test('administrateur et Directrice Administrative d’origine ; réattribuable à la fiche', () {
      final g = gesteReserve(gesteLancerMiseAJour)!;
      expect(g.rolesDefaut, unorderedEquals(['admin', 'da']));
      expect(gestesOrigine().peut('admin', gesteLancerMiseAJour), isTrue);
      expect(gestesOrigine().peut('caissier', gesteLancerMiseAJour), isFalse);
      expect(gestesReserves.where((x) => x.id == gesteLancerMiseAJour), hasLength(1));
    });
  });

  group('BG 1 : la copie vérifiée récente est exigée', () {
    List<String> codes(PreuveMaj? c, PreuveMaj? e) => [for (final r in majControlerAvantMigration(maintenant: now, ageMaxHeures: 24, copie: c, export: e)) r.code];
    test('à jour : rien à dire', () => expect(codes(p(3), p(1)), isEmpty));
    test('copie trop ancienne : COPIE_TROP_ANCIENNE, avec le bouton « Faire une copie maintenant »', () {
      final r = majControlerAvantMigration(maintenant: now, ageMaxHeures: 24, copie: p(25), export: p(1));
      expect(r.single.code, 'COPIE_TROP_ANCIENNE');
      expect(r.single.geste, majBoutonFaireCopie);
      expect(r.single.plus['ageHeures'], 25);
      expect(r.single.plus['maxHeures'], 24);
    });
    test('chaque manque est nommé', () {
      expect(codes(null, null), ['COPIE_ABSENTE', 'EXPORT_ABSENT']);
      expect(codes(p(30), p(30)), ['COPIE_TROP_ANCIENNE', 'EXPORT_TROP_ANCIEN']);
      expect(codes(p(1, ok: false), p(1, ok: false)), ['COPIE_NON_VERIFIEE', 'EXPORT_NON_VERIFIE']);
    });
    test('l’âge maximal est le réglage : 48 h accepte ce que 24 h refuse', () {
      expect(majControlerAvantMigration(maintenant: now, ageMaxHeures: 48, copie: p(30), export: p(30)), isEmpty);
    });
  });

  group('étapes du parcours', () {
    test('copie et export faits, migration à faire, contrôle à faire', () {
      final e = majEtapes(refusAvant: const [], schemaMagasin: 1, schemaCible: 2);
      expect([for (final x in e) x.id], ['copie', 'export', 'migration', 'controle', 'retour']);
      expect(e[0].statut, StatutEtapeMaj.fait);
      expect(e[2].statut, StatutEtapeMaj.aFaire);
    });
    test('rien à migrer : migration et contrôle sans objet ; copie refusée : l’étape porte le refus nommé', () {
      final r = majControlerAvantMigration(maintenant: now, ageMaxHeures: 24, copie: p(40), export: p(1));
      final e = majEtapes(refusAvant: r, schemaMagasin: 2, schemaCible: 2);
      expect(e[0].statut, StatutEtapeMaj.refuse);
      expect(e[0].refus?.code, 'COPIE_TROP_ANCIENNE');
      expect(e[2].statut, StatutEtapeMaj.sansObjet);
    });
  });

  group('BG 2 et BG 5 : écart de version mère / fileul (426)', () {
    VerdictEcart v(int mere, int fileul, {int tolere = 1, bool deploiement = false}) =>
        majEcartVersion(schemaMere: mere, schemaFileul: fileul, tolere: tolere, tolereDeploiement: majEcartDeploiementDefaut, deploiement: deploiement);
    test('identique et dans la tolérance : accepté', () {
      expect(v(3, 3).etat, 'identique');
      expect(v(3, 2).etat, 'tolere');
      expect(v(3, 4).accepte, isTrue);
    });
    test('fileul trop ancien : 426 nommé, la mère d’abord ne change rien pour lui', () {
      final x = v(4, 2);
      expect(x.accepte, isFalse);
      expect(x.statutHttp, 426);
      expect(x.refus!.code, 'ECART_VERSION_FILEUL_ANCIEN');
      expect(x.refus!.plus['statut'], 426);
      expect(x.refus!.geste, contains('Mettre ce poste à jour'));
    });
    test('fileul plus récent que la mère : 426 nommé, « la mère se met à jour d’abord »', () {
      final x = v(2, 4);
      expect(x.refus!.code, 'ECART_VERSION_FILEUL_RECENT');
      expect(x.refus!.motif, contains('mère se met à jour d’abord'));
      expect(x.refus!.geste, contains('Mettre la mère à jour'));
    });
    test('pendant un déploiement, deux versions sont tolérées ; hors déploiement, une seule', () {
      expect(v(4, 2).accepte, isFalse);
      expect(v(4, 2, deploiement: true).accepte, isTrue);
      expect(v(4, 2, deploiement: true).tolerance, 2);
      expect(v(5, 2, deploiement: true).accepte, isFalse);
    });
    test('le déploiement n’abaisse jamais une tolérance plus large réglée par la clinique', () {
      expect(v(6, 2, tolere: 4, deploiement: true).tolerance, 4);
    });
    test('tolérance 0 : tout écart est refusé', () => expect(v(3, 2, tolere: 0).accepte, isFalse));
    test('état de déploiement dit à l’écran', () {
      expect(majEtatDeploiement(deploiement: true, schemaMere: 2, schemasFileuls: [1, 2]), contains('Déploiement en cours : 1 fileul'));
      expect(majEtatDeploiement(deploiement: false, schemaMere: 2, schemasFileuls: [1]), contains('déclarer le déploiement'));
      expect(majEtatDeploiement(deploiement: false, schemaMere: 2, schemasFileuls: [2]), contains('même format'));
    });
  });

  group('BG 9 : retour arrière visé en moins de N minutes', () {
    test('dans le délai : pas d’alerte ; au-delà : alerte nommée, non bloquante', () {
      expect(majMesurerRetourArriere(duree: const Duration(minutes: 12), minutesVisees: 30).dansLeDelai, isTrue);
      final x = majMesurerRetourArriere(duree: const Duration(minutes: 45), minutesVisees: 30);
      expect(x.dansLeDelai, isFalse);
      expect(x.alerte!.code, 'RETOUR_ARRIERE_TROP_LONG');
    });
  });

  group('BG 11 : le journal ne porte aucune donnée de santé', () {
    test('dates, nom de copie, schémas, comptes : rien d’autre ; un chemin est réduit à son nom, un libellé libre est refusé', () {
      final l = majLigneJournal(le: now, etape: 'migration', evenement: 'pas', copie: r'C:\Clinique\copies\copie-20261123.enc', schemaAvant: 1, schemaApres: 2, pas: 2, comptes: {'patients': 120, 'factures': 351});
      expect(l['copie'], 'copie-20261123.enc');
      expect(majLigneJournalSure(l), isTrue);
      expect(majLigneJournal(le: now, etape: 'copie', evenement: 'faite', copie: 'Dupont Marie (diabète)')['copie'], '?');
      expect(majLigneJournalSure({...l, 'patient': 'Dupont'}), isFalse, reason: 'une clé inconnue est refusée');
      expect(majLigneJournalSure({...l, 'comptes': {'patients': 'Dupont'}}), isFalse, reason: 'un compte est un entier');
      expect(majLigneJournalSure({'etape': 'x'}), isFalse);
    });
    test('écarts de comptes avant / après', () {
      expect(majEcartsDeComptes({'a': 3, 'b': 1}, {'a': 3, 'b': 1}), isEmpty);
      expect(majEcartsDeComptes({'a': 3}, {'a': 2, 'c': 1}), {'a': [3, 2], 'c': [0, 1]});
    });
  });

  group('BG 6 : migration M002 (champs nuls retirés, noms archivés), non destructive', () {
    ContenuDonnees contenu() => ContenuDonnees({
          'patients': [
            {'id': 'P1', 'nom': 'X', 'telephone': null, 'archive': false},
            {'id': 'P2', 'nom': 'Y', 'email': null, 'telephone': null, 'archive': true},
          ],
          'factures': [
            {'id': 'F1', 'montant': 100}
          ],
        }, {'schema': 1});
    test('la chaîne avec M002 est ordonnée et contiguë', () => verifierChaine(chaineAvecM002()));
    test('retire les champs nuls, archive leurs NOMS, garde toutes les fiches (archivées comprises), conserve la forme d’origine', () {
      final c = contenu();
      final r = migrerDonnees(c, chaine: chaineAvecM002(), horloge: () => now);
      expect((r.schemaAvant, r.schemaApres), (1, 2));
      final p = r.modifiees['patients']!;
      expect(p, hasLength(2));
      expect(p[0].containsKey('telephone'), isFalse);
      expect(p[1].keys, unorderedEquals(['id', 'nom', 'archive']));
      expect(r.modifiees.containsKey('factures'), isFalse, reason: 'une collection sans champ nul n’est pas réécrite');
      expect(r.formesAvant[2]!['patients']![0].containsKey('telephone'), isTrue, reason: 'la forme d’origine est rangée avant');
      final j = r.journal.single;
      expect(j['nom'], 'champs-nuls-retires');
      expect(j['champsRetires'], 3);
      expect(j['nomsArchives'], {'patients': ['email', 'telephone']});
      expect(j.toString(), isNot(contains('Y')), reason: 'aucune valeur au journal');
      expect(c.collections['patients']![0].containsKey('telephone'), isTrue, reason: 'l’original n’est jamais modifié');
    });
    test('idempotente : rejouée sur un magasin déjà migré, elle ne change rien', () {
      final r1 = migrerDonnees(contenu(), chaine: chaineAvecM002(), horloge: () => now);
      final apres = ContenuDonnees({...contenu().collections, ...r1.modifiees}, metaMigree({'schema': 1}, r1));
      final r2 = migrerDonnees(apres, chaine: chaineAvecM002(), horloge: () => now);
      expect(r2.aFait, isFalse);
      expect(r2.modifiees, isEmpty);
    });
    test('pas reprenables : un pas à la fois donne la même forme finale qu’une chaîne d’un coup', () {
      final c = contenu();
      final d = migrerDonnees(c, chaine: chaineAvecM002(), horloge: () => now);
      final pas = migrerDonnees(c, chaine: chaineAvecM002(), cible: 2, horloge: () => now);
      expect(pas.modifiees, d.modifiees);
    });
  });
}
