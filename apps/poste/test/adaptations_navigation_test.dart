import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/donnees_navigation.dart';
import 'package:sigh_poste/modules/cfg/cfb_notifications.dart' show CfbAudio;
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/shell/recherche_globale.dart' show rechercheGlobale;

/// Les adaptations de navigation de la Direction (20/11/2026) : « Finances » au ruban (« Caisse », « Compta » et « Assurance » depuis le 08/12/2026), « Importation de données » réduite à un lien de l'Administration.
/// Le manifeste de la maquette, lui, n'est pas modifié.
void main() {
  final brut = (jsonDecode(File('assets/donnees/manifeste.json').readAsStringSync()) as Map).cast<String, Object?>();
  final adapte = DonneesNavigation.adapterManifesteJson(brut);
  final m = Manifeste.depuisJson(adapte);

  // 08/12/2026 : « Finances » devient « Caisse » (la facturation seule) ; « Compta » (MECeF, SYSCOHADA) et « Assurance » (Assurances & Créances) en sortent.
  test('le domaine s’appelle « Caisse » partout, jamais « Financier » ni « Finances » ; « Compta » et « Assurance » le suivent', () {
    final noms = m.domaines.map((d) => d.nom).toList();
    expect(noms, containsAllInOrder(['Caisse', 'Compta', 'Assurance']));
    expect(noms.indexOf('Compta'), noms.indexOf('Caisse') + 1);
    expect(noms.indexOf('Assurance'), noms.indexOf('Compta') + 1);
    for (final ancien in ['Financier', 'Finances']) {
      expect(noms, isNot(contains(ancien)));
      expect(m.rangees.where((r) => r.domaine == ancien), isEmpty);
      expect(m.tousLesEcrans.where((e) => e.domaine == ancien), isEmpty);
    }
    // 08/12/2026 (nuit) : « Facturation » puis « Encaissements & caisse », deux méga-menus du module M8.
    expect([for (final r in m.rangees.where((r) => r.domaine == 'Caisse')) r.code], ['M8', 'M8']);
    // 08/12/2026 (nuit, réorganisation arbitrée) : « Comptabilité SYSCOHADA » coupée en « Comptabilité courante » et « États & clôtures ».
    expect([for (final r in m.rangees.where((r) => r.domaine == 'Compta')) r.code], ['MECEF', 'M12', 'M12']);
    // 08/12/2026 : la rangée « Assurance du personnel » (module M10) suit « Assurances & Créances ».
    // 08/12/2026 au soir : « Dotations & action sociale » (module M8) est le troisième méga-menu du ruban « Assurance ».
    expect([for (final r in m.rangees.where((r) => r.domaine == 'Assurance')) r.code], ['M9', 'M10', 'M8']);
    expect(m.domaines.firstWhere((d) => d.nom == 'Compta').icone, 'book-open-check');
    expect(m.domaines.firstWhere((d) => d.nom == 'Assurance').icone, 'shield-check');
    // La rangée « Gestion & trésorerie » du ruban Pilotage (module M12) ne bouge pas.
    expect(m.rangees.where((r) => r.code == 'M12' && r.domaine == 'Pilotage'), isNotEmpty);
  });

  test('le ruban réel : Caisse, Compta et Assurance portent les méga-menus demandés, écrans ajoutés compris ; un ruban sans écran ouvert au rôle est absent', () {
    final d = DonneesNavigation.depuisDossier();
    final admin = d.manifeste.ruban(d.matrice, 'admin', estMere: false);
    List<String> ids(String domaine) => [for (final r in admin.firstWhere((x) => x.nom == domaine).rangees) for (final e in r.ecrans) e.id];
    expect(ids('Caisse'), containsAll(['m8-dashboard', 'm8-facturation', 'm8-factures', 'm8-facture-fiche', 'm8-factures-tiers', 'm8-sessions-caisse', 'm8-credits-patients', 'm8-prises-en-charge-personnel', 'm8-rapprochement-mm']));
    expect(ids('Caisse').where((e) => !e.startsWith('m8-')), isEmpty, reason: 'le ruban Caisse ne garde QUE Facturation & Caisse');
    expect(ids('Compta'), containsAll(['mecef-dashboard', 'mecef-boitier', 'mecef-config', 'm12-dashboard', 'm12-ecritures', 'm12-documents-numerises']));
    expect(ids('Assurance'), containsAll(['m9-dashboard', 'm9-compagnies', 'm9-compagnie-fiche', 'm9-creances', 'm9-relances']));
    // Les droits ne changent pas : pour chaque rôle, un ruban n'existe que s'il porte un écran que la matrice lui ouvre.
    for (final role in d.matrice.roles) {
      for (final dom in d.manifeste.ruban(d.matrice, role, estMere: false).where((x) => ['Caisse', 'Compta', 'Assurance'].contains(x.nom))) {
        expect(dom.rangees.expand((r) => r.ecrans).every((e) => d.matrice.peutVoir(role, e.id)), isTrue, reason: '$role · ${dom.nom}');
        expect(dom.nombreEcrans, greaterThan(0));
      }
    }
  });

  test('ruban Assurance (08/12/2026) : « Encaissements & ventilation » et « Rejets & contestations » aux droits de « Créances » ; l’assurance du personnel quitte le ruban RH, une seule entrée', () {
    final d = DonneesNavigation.depuisDossier();
    for (final e in [DonneesNavigation.ecranEncaissementsAssureurs, DonneesNavigation.ecranRejetsAssureurs]) {
      expect(d.manifeste.ecran(e)!.domaine, 'Assurance', reason: e);
      expect(d.manifeste.rangeeDe(e)!.code, 'M9', reason: e);
      for (final role in d.matrice.roles) {
        expect(d.matrice.peutVoir(role, e), d.matrice.peutVoir(role, 'm9-creances'), reason: '$e / $role');
      }
    }
    const personnel = [
      DonneesNavigation.ecranModeleAssurancePersonnel,
      DonneesNavigation.ecranAssuranceRepertoire,
      DonneesNavigation.ecranAssuranceFiche,
      DonneesNavigation.ecranAssuranceBons,
      DonneesNavigation.ecranAssuranceVerifierBon,
    ];
    for (final e in personnel) {
      expect(d.manifeste.ecran(e)!.domaine, 'Assurance', reason: e);
      expect(d.manifeste.rangeeDe(e)!.label, DonneesNavigation.libelleRangeeAssurancePersonnel, reason: e);
      // Une seule entrée : aucune rangée du ruban RH ne la porte plus.
      expect(d.manifeste.rangees.where((r) => r.domaine == 'RH' && r.ecrans.contains(e)), isEmpty, reason: e);
    }
    // Un rôle RH qui ouvrait l'écran le garde et voit le ruban Assurance par cette rangée ; les droits de l'écran ne changent pas.
    for (final role in d.matrice.roles) {
      if (!d.matrice.peutVoir(role, DonneesNavigation.ecranModeleAssurancePersonnel)) continue;
      final ruban = d.manifeste.ruban(d.matrice, role, estMere: false);
      final assurance = ruban.where((x) => x.nom == 'Assurance').firstOrNull;
      expect(assurance, isNotNull, reason: role);
      expect([for (final r in assurance!.rangees) for (final e in r.ecrans) e.id], contains(DonneesNavigation.ecranModeleAssurancePersonnel), reason: role);
      final rh = ruban.where((x) => x.nom == 'RH').firstOrNull;
      expect([if (rh != null) for (final r in rh.rangees) for (final e in r.ecrans) e.id].where(personnel.contains), isEmpty, reason: role);
    }
  });

  test('les raccourcis permanents « Patients », « Consultations », « Pharmacie », « Facturation » quittent le ruban (08/12/2026)', () {
    expect((brut['raccourcis'] as List).length, 4, reason: 'le manifeste de la maquette les garde');
    final d = DonneesNavigation.depuisDossier();
    for (final role in ['admin', 'reception', 'caissier', 'medecin']) {
      expect(d.manifeste.raccourcis(d.manifeste.ruban(d.matrice, role, estMere: false)), isEmpty, reason: role);
    }
  });

  test('Tarification à l’Accueil : une seule entrée par écran, retirée de Configuration Clinique et de la rangée des consultations (08/12/2026)', () {
    final d = DonneesNavigation.depuisDossier();
    final rangee = d.manifeste.rangees.singleWhere((r) => r.domaine == 'Accueil' && r.label == DonneesNavigation.libelleRangeeTarification);
    expect(rangee.alias, isFalse);
    // « Catalogue tarifaire » et « Tarifs de consultation » ont quitté la navigation le même jour (doublons de « Tarifs et prix »).
    // 08/12/2026 (nuit, réorganisation arbitrée) : l'ordre du document (écart voulu daté).
    expect(rangee.ecrans, ['cfg-tarifs', 'cfg-acte-fiche', 'cfg-analyse-fiche', 'cfg-imagerie-catalogue', 'cfg-natures-facture', 'cfg-types-piece', 'cfg-certificats']);
    final deplaces = [...DonneesNavigation.ecransTarificationAccueil, 'cfg-analyse-fiche', 'cfg-acte-fiche'];
    for (final id in deplaces) {
      final porteurs = d.manifeste.rangees.where((r) => r.ecrans.contains(id)).toList();
      expect(porteurs, hasLength(1), reason: '$id : une seule rangée');
      expect(d.manifeste.ecran(id)!.domaine, 'Accueil', reason: id);
      expect(d.manifeste.rangeeDe(id), same(rangee), reason: id);
    }
    // Les opérateurs GSM et l'importation des types de pièces restent dans « Configuration Clinique », avec les droits de leur modèle.
    // 08/12/2026 (nuit, réorganisation arbitrée) : « Configuration Clinique » coupée en « Identité & organisation » et « Règles & paramètres ».
    final config = [for (final r in d.manifeste.rangees.where((r) => r.domaine == 'Système' && r.code == 'CFG')) ...r.ecrans];
    expect(config, containsAll(['cfg-operateurs-gsm', 'imp-types-piece']));
    expect(config, isNot(contains('cfg-natures-facture')));
    for (final role in d.matrice.roles) {
      expect(d.matrice.peutVoir(role, 'cfg-operateurs-gsm'), d.matrice.peutVoir(role, 'cfg-natures-facture'), reason: role);
    }
    // Admin : l'Accueil porte la rangée, le ruban Système ne la porte plus.
    final admin = d.manifeste.ruban(d.matrice, 'admin', estMere: false);
    final accueil = admin.firstWhere((x) => x.nom == 'Accueil').rangees.expand((r) => r.ecrans).map((e) => e.id).toList();
    final systeme = admin.where((x) => x.nom == 'Système').expand((x) => x.rangees).expand((r) => r.ecrans).map((e) => e.id).toList();
    for (final id in deplaces) {
      if (!d.matrice.peutVoir('admin', id)) continue;
      expect(accueil.where((x) => x == id), hasLength(1), reason: id);
      expect(systeme, isNot(contains(id)), reason: id);
    }
  });

  test('doublons de « Tarifs et prix » (08/12/2026) : « Catalogue tarifaire » et « Tarifs de consultation » hors navigation, gardés au manifeste ; « Registre des certificats délivrés »', () {
    final d = DonneesNavigation.depuisDossier();
    for (final id in DonneesNavigation.ecransHorsNavigation) {
      expect(d.manifeste.rangees.where((r) => r.ecrans.contains(id)), isEmpty, reason: '$id : ni ruban, ni page d’accueil de module, ni plan du site');
      expect(d.manifeste.ecran(id), isNotNull, reason: '$id : l’écran reste (son adresse s’ouvre)');
      for (final role in ['admin', 'direction', 'medecin']) {
        expect(rechercheGlobale(requete: d.manifeste.ecran(id)!.label, role: role, nav: d, magasin: Magasin(const {}, 'POSTE', const {})).expand((g) => g.resultats).where((r) => r.ecran == id), isEmpty, reason: '$id / $role : absent de la recherche');
      }
    }
    expect(d.manifeste.ecran('cfg-certificats')!.label, 'Registre des certificats délivrés');
    expect(d.manifeste.rangees.firstWhere((r) => r.label == DonneesNavigation.libelleRangeeTarification).libellesEcrans['cfg-certificats'], 'Registre des certificats délivrés');
  });

  test('tableaux de bord « Maternité » et « Responsable Maternité » fusionnés (08/12/2026) : une entrée, alias, droits = union des rôles qui voyaient l’un ou l’autre', () {
    final d = DonneesNavigation.depuisDossier();
    final brute = MatriceDroits.depuisJson((jsonDecode(File('assets/donnees/rbac.json').readAsStringSync()) as Map).cast<String, Object?>());
    expect(d.manifeste.ecran('dash-maternite'), isNull);
    expect(d.manifeste.ecran('dash-sage-femme')!.label, 'Responsable Maternité');
    expect(DonneesNavigation.ecranOuvert('dash-maternite'), 'dash-sage-femme');
    final union = <String>[];
    for (final role in d.matrice.roles) {
      final attendu = brute.peutVoir(role, 'dash-sage-femme') || brute.peutVoir(role, 'dash-maternite');
      expect(d.matrice.peutVoir(role, 'dash-sage-femme'), attendu, reason: role);
      if (attendu) union.add(role);
    }
    expect(union, containsAll(['sage_femme', 'infirmier', 'medecin', 'dm', 'da', 'admin', 'direction']));
  });

  test('« Assurance du personnel : tableau de bord » est fondu dans « Assurance du personnel » : plus d’entrée, l’ancien identifiant est un alias', () {
    final d = DonneesNavigation.depuisDossier();
    expect(d.manifeste.ecran(DonneesNavigation.ecranAssuranceTableau), isNull);
    expect(DonneesNavigation.ecranOuvert(DonneesNavigation.ecranAssuranceTableau), DonneesNavigation.ecranModeleAssurancePersonnel);
    expect(DonneesNavigation.ecranOuvert('m8-factures'), 'm8-factures');
    for (final role in d.matrice.roles) {
      expect(d.matrice.peutVoir(role, DonneesNavigation.ecranAssuranceTableau), d.matrice.peutVoir(role, DonneesNavigation.ecranModeleAssurancePersonnel), reason: 'droits de l’alias : $role');
    }
  });

  test('Importation de données : la rangée de Système reste au manifeste mais hors ruban ; un lien unique vers sa page d’accueil dans Administration', () {
    final systeme = m.rangees.where((r) => r.code == 'IMP' && r.domaine == 'Système').toList();
    expect(systeme, hasLength(1), reason: 'la page d’accueil du module, le plan du site et la recherche la composent toujours');
    expect(systeme.single.auRuban, isFalse, reason: 'plus de méga-menu de 26 écrans au ruban Système');
    final lien = m.rangees.where((r) => r.code == 'IMP' && r.auRuban).toList();
    expect(lien, hasLength(1));
    expect(lien.single.domaine, 'Administration');
    expect(lien.single.ecrans, ['imp-accueil']);
    expect(lien.single.libellesRuban['imp-accueil'], 'Importation de données');
    // Les écrans d’import restent connus (la page d’accueil du module les propose).
    expect(m.ecran('imp-patients'), isNotNull);
  });

  test('le lien « Importation de données » est RÉELLEMENT offert au ruban (Administration) et le méga-menu a disparu de Système', () {
    final d = DonneesNavigation.depuisDossier();
    final ruban = d.manifeste.ruban(d.matrice, 'admin', estMere: false);
    final admin = ruban.firstWhere((x) => x.nom == 'Administration').rangees.where((g) => g.code == 'IMP' && g.auRuban).toList();
    expect(admin, hasLength(1), reason: 'le lien existe pour un profil qui importe');
    expect(admin.single.ecrans.map((e) => e.id), ['imp-accueil']);
    expect(admin.single.libellesRuban['imp-accueil'], 'Importation de données');
    final systeme = ruban.where((x) => x.nom == 'Système').expand((x) => x.rangees).where((g) => g.code == 'IMP' && g.auRuban);
    expect(systeme, isEmpty, reason: 'plus de méga-menu de 26 écrans dans Système');
    expect(ruban.expand((x) => x.rangees).any((g) => g.code == 'IMP' && !g.auRuban), isTrue, reason: 'la rangée reste pour la page d’accueil du module');
  });

  // ÉCART VOULU de la maquette (Direction, 21/11/2026) : « Validation Direction » s'appelle « Validation de la paie » au ruban RH (rangée « Paie & Primes »).
  test('« Validation Direction » devient « Validation de la paie » : ruban, fil, recherche, hub ; le manifeste d’origine reste celui de la maquette', () {
    expect(m.ecran('m11-validation')!.label, 'Validation de la paie');
    expect(m.tousLesEcrans.where((e) => e.label == 'Validation Direction'), isEmpty);
    final brutEcran = (brut['ecrans'] as List).cast<Map>().firstWhere((e) => e['id'] == 'm11-validation');
    expect(brutEcran['label'], 'Validation Direction', reason: 'le manifeste de la maquette n’est pas modifié');
    final d = DonneesNavigation.depuisDossier();
    final ruban = d.manifeste.ruban(d.matrice, 'direction', estMere: false);
    final paie = ruban.firstWhere((x) => x.nom == 'RH').rangees.firstWhere((g) => g.code == 'M11');
    expect(paie.ecrans.map((e) => e.id), contains('m11-validation'));
    final entree = paie.ecrans.firstWhere((e) => e.id == 'm11-validation');
    expect(paie.libellesRuban['m11-validation'] ?? entree.label, 'Validation de la paie');
  });

  test('l’adaptation est idempotente et ne touche pas le manifeste d’origine', () {
    expect(jsonEncode(DonneesNavigation.adapterManifesteJson(adapte)), jsonEncode(adapte));
    expect((brut['domaines'] as List).map((d) => (d as Map)['nom']), contains('Financier'));
  });

  test('le son d’alerte est un WAV valide, plus long et plus grave pour une alerte grave', () {
    for (final fort in [false, true]) {
      final w = CfbAudio.sonWav(fort: fort);
      expect(String.fromCharCodes(w.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(w.sublist(8, 16)), 'WAVEfmt ');
      expect(String.fromCharCodes(w.sublist(36, 40)), 'data');
      expect(w.length, greaterThan(44 + 2000));
      // Le fichier n’est pas muet : au moins un échantillon significatif.
      final donnees = w.buffer.asByteData(44);
      var crete = 0;
      for (var i = 0; i + 1 < donnees.lengthInBytes; i += 2) {
        final v = donnees.getInt16(i, Endian.little).abs();
        if (v > crete) crete = v;
      }
      expect(crete, greaterThan(10000));
    }
    expect(CfbAudio.sonWav(fort: true).length, greaterThan(CfbAudio.sonWav(fort: false).length));
  });
}
