import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/kit/kit.dart';
import 'package:sigh_poste/modules/cfg/cfb_livraison.dart';
import 'package:sigh_poste/modules/m2/cs_commun.dart';
import 'package:sigh_poste/modules/m2/praticiens_commun.dart';
import 'package:sigh_poste/modules/m3/bloc_commun.dart';
import 'package:sigh_poste/modules/m3/hos_commun.dart';
import 'package:sigh_poste/modules/m3/surv_commun.dart';

import '../tool/preparer_jeu_livraison.dart' show fichiersLivraisonSansJeu;
import 'aide_nettoyage.dart';
import 'aide_polices.dart';

/// LES LISTES DE PRATICIENS SUR UN POSTE NEUF (Direction, 06/12/2026 : « Praticien attendu », « Prescripteur », « Exécutant », « Médecin » étaient vides).
///
/// Le magasin est celui d'un poste INSTALLÉ : les seuls fichiers de l'installateur (`LivraisonJeu.collectionsLivrees()`, épurés), sans personnel ni soignant habilité.
/// La clinique saisit ses agents en RH ; AUCUN n'est habilité à « Sécurité > Soignants ». Chaque liste du parcours patient doit alors les offrir.
final donnees = DonneesNavigation.depuisDossier();
final aujourdhui = DateTime(2026, 12, 6, 10);

const medecin = 'ESSAI Médecin';
const infirmier = 'ESSAI Infirmier';
const sageFemme = 'ESSAI Sage-femme';
const aide = 'ESSAI Aide-soignant';
const comptable = 'ESSAI Comptable';

List<String> valeurs(List<OptionChamp> l) => [for (final o in l) o.valeur];
List<String> libelles(List<OptionChamp> l) => [for (final o in l) o.libelle];

void main() {
  setUpAll(chargerPolices);

  late Directory sortie;
  setUpAll(() {
    sortie = Directory.systemTemp.createTempSync('sigh-parcours-praticiens-');
    fichiersLivraisonSansJeu('assets/donnees/jeu').forEach((nom, contenu) => File('${sortie.path}/$nom').writeAsStringSync(contenu));
  });
  tearDownAll(() => supprimerTemp(sortie));
  setUp(() => LivraisonJeu.sansJeu = true);
  tearDown(() {
    LivraisonJeu.sansJeu = false;
    ToastsSigh.viderPourTests();
  });

  Magasin posteNeuf() {
    final m = Magasin.depuisDossier(LivraisonJeu.collectionsLivrees(), sortie.path);
    LivraisonJeu.epurerMagasin(m);
    return m;
  }

  String agent(Magasin m, String matricule, String nomComplet, String fonction, String poste) => '${m.collection('personnel').inserer({
        'matricule': matricule,
        'nom': nomComplet.split(' ').first,
        'prenom': nomComplet.split(' ').skip(1).join(' '),
        'nomComplet': nomComplet,
        'fonction': fonction,
        'poste': poste,
        'service': 'Soins',
        'dateEmbauche': '2026-12-01',
        'statut': 'actif',
      }, prefixe: 'PER').fiche['id']}';

  late String idMedecin, idInfirmier, idSageFemme;
  Magasin posteEnService() {
    final m = posteNeuf();
    idMedecin = agent(m, 'E-001', medecin, 'medecin', 'Médecin généraliste');
    idInfirmier = agent(m, 'E-002', infirmier, 'infirmier', 'Infirmier');
    idSageFemme = agent(m, 'E-003', sageFemme, 'sage_femme', 'Sage-femme');
    agent(m, 'E-004', aide, 'aide_soignant', '');
    agent(m, 'E-005', comptable, 'comptable', 'Comptable');
    m.collection('patients').inserer({'code': 'ESSAI/1/26', 'nom': 'PATIENTE', 'prenom': 'Essai', 'sexe': 'F', 'dateNaissance': '1990-05-12', 'statut': 'actif'}, prefixe: 'PAT');
    return m;
  }

  group('poste installé : les agents saisis en RH peuplent les listes', () {
    test('le poste neuf n\'a ni soignant ni personnel : les listes sont vides, sans erreur', () {
      final m = posteNeuf();
      expect(m.collection('soignants').actives, isEmpty);
      expect(m.collection('personnel').actives, isEmpty);
      expect(praticiens(m), isEmpty);
      expect(optionsMedecinsCs(m), isEmpty);
    });

    test('praticiens : médecin, infirmier, sage-femme, aide-soignant ; jamais le comptable ; capacités lues de la table par fonction', () {
      final m = posteEnService();
      expect(m.collection('soignants').actives, isEmpty, reason: 'aucun soignant habilité : tout vient de la RH');
      final l = praticiens(m);
      expect([for (final x in l) x['nomComplet']], unorderedEquals([medecin, infirmier, sageFemme, aide]));
      Fiche de(String nom) => l.firstWhere((x) => x['nomComplet'] == nom);
      expect(de(medecin)['prescrit'], true);
      expect(de(medecin)['execute'], false);
      expect(de(infirmier)['prescrit'], false);
      expect(de(infirmier)['execute'], true);
      expect(de(sageFemme)['prescrit'], true);
      expect(de(sageFemme)['execute'], true);
      expect(de(aide)['prescrit'], false);
      expect(de(aide)['execute'], false);
      expect(de(medecin)['id'], idMedecin, reason: 'l\'identifiant est celui de la fiche d\'agent');
      expect(praticienEstMedecin(de(medecin)), true);
      expect(praticienEstMedecin(de(sageFemme)), false);
    });

    test('consultation : médecins et praticiens (valeur = nom)', () {
      final m = posteEnService();
      expect(valeurs(optionsMedecinsCs(m)), [medecin]);
      expect(valeurs(optionsPraticiensCs(m)), unorderedEquals([medecin, sageFemme]));
    });

    test('prescription de soins : prescripteur = qui prescrit ; exécutant et salle de soins = qui exécute (valeur = identifiant)', () {
      final m = posteEnService();
      expect(valeurs(optionsPraticiensParId(m, praticienPrescrit)), unorderedEquals([idMedecin, idSageFemme]));
      expect(valeurs(optionsPraticiensParId(m, (x) => praticienExecute(x) && secSoignantHabiliteAuSecteur(x, 'salle_soins'))), unorderedEquals([idInfirmier, idSageFemme]));
      expect(nomDePraticien(m, idInfirmier), infirmier);
      expect(nomDePraticien(m, 'inconnu'), '—');
    });

    test('hospitalisation : médecins, et infirmiers / sages-femmes / aides-soignants ; jamais « Nom — » sans poste', () {
      final m = posteEnService();
      expect(valeurs(optionsMedecinsHos(m)), [medecin]);
      expect(valeurs(optionsInfirmiersNom(m)), unorderedEquals([infirmier, sageFemme, aide]));
      for (final l in libelles(optionsInfirmiersNom(m))) {
        expect(l.trim().endsWith('—'), false, reason: l);
        expect(l.contains('null'), false, reason: l);
      }
    });

    test('surveillance (administrations, transfusion, Glasgow, rapport) : la liste commune lit la RH', () {
      final m = posteEnService();
      expect(valeurs(optionsSoignants(m, (x) => x['execute'] == true)), unorderedEquals([idInfirmier, idSageFemme]));
      expect(valeurs(optionsSoignants(m, (x) => x['execute'] == true || x['prescrit'] == true)), unorderedEquals([idMedecin, idInfirmier, idSageFemme]));
      expect(valeurs(optionsSoignants(m, praticienEstMedecin)), [idMedecin]);
      expect(nomSoignant(m, idMedecin), medecin);
      // Le moteur de l'administration reçoit la même liste : l'exécutant y est retrouvé, avec sa capacité.
      expect(soignantsActifs(m).firstWhere((x) => x['id'] == idInfirmier)['execute'], true);
    });

    test('bloc (CRO, check-list, pansements) : la liste commune lit la RH', () {
      final m = posteEnService();
      expect(valeurs(optionsSoignantsBloc(m)).toSet().containsAll({idMedecin, idInfirmier, idSageFemme}), true);
      expect(valeurs(optionsSoignantsBloc(m, praticienEstMedecin)), [idMedecin]);
      expect(valeurs(optionsPrescripteursBlocNom(m)), unorderedEquals([medecin, sageFemme]));
      expect(nomSoignantBloc(m, idSageFemme), sageFemme);
    });

    test('domicile : intervenant = médecin, infirmier, sage-femme', () {
      final m = posteEnService();
      expect(valeurs(optionsPraticiensParNom(m, praticienDomicile)), unorderedEquals([medecin, infirmier, sageFemme]));
    });

    test('un agent habilité à « Sécurité > Soignants » n\'apparaît qu\'une fois (la fiche de soignant l\'emporte)', () {
      final m = posteEnService();
      m.collection('soignants').inserer({'personnelId': idMedecin, 'nomComplet': medecin, 'poste': 'Médecin', 'qualite': 'medecin', 'prescrit': true, 'execute': false, 'secteurs': const [], 'statut': 'actif'}, prefixe: 'SOI');
      final l = [for (final x in praticiens(m)) if (x['nomComplet'] == medecin) x];
      expect(l.length, 1);
      expect(l.single['id'], isNot(idMedecin));
      expect(valeurs(optionsMedecinsCs(m)), [medecin]);
    });
  });
  // WIDGETS
}
