// LA DEMANDE D'ACCÈS D'UN POSTE FILEUL (décision du 24/11/2026) : rôles proposés tirés de la matrice, rôles élevés dérivés des gestes, refus nommés du dépôt et de l'approbation,
// état d'une demande, textes sans secret.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  final matrice = (jsonDecode(File('../rbac/data/rbac.json').readAsStringSync()) as Map).cast<String, Object?>();
  final rolesMatrice = [for (final r in (matrice['roles'] as List)) (r as Map).cast<String, Object?>()];
  final proposes = daRolesProposes(rolesMatrice);
  final empreinte = {'algorithme': 'argon2id', 'memoireKio': 16, 'iterations': 1, 'parallelisme': 1, 'longueur': 16, 'hash': 'QUJDREVGR0hJSktMTU5PUA==', 'sel': 'MDEyMzQ1Njc4OWFiY2RlZg=='};

  test('rôles proposés : les rôles actifs de la matrice, dans son ordre, avec leur libellé ; aucun archivé', () {
    expect(proposes, isNotEmpty);
    final archives = {for (final r in rolesMatrice) if (r['archive'] == true) '${r['id']}'};
    expect(proposes.map((r) => r.id).toSet().intersection(archives), isEmpty, reason: 'un rôle archivé n’est jamais proposé');
    expect(proposes.length, rolesMatrice.length - archives.length);
    for (final r in proposes) {
      expect(r.libelle, '${rolesMatrice.firstWhere((x) => x['id'] == r.id)['label']}');
    }
    final premier = proposes.first.id;
    expect(daRolesProposes(rolesMatrice, archives: {premier}).map((r) => r.id), isNot(contains(premier)), reason: 'un rôle archivé par la clinique sort de la liste');
  });

  test('rôles élevés : dérivés des gestes (approbation des accès élevés ou gestion de l’appairage), réglables par la fiche de rôle', () {
    final g = gestesOrigine();
    final eleves = proposes.where((r) => daRoleEleve(r.id, g)).map((r) => r.id).toSet();
    expect(eleves, containsAll(gesteReserve(gesteApprouverAccesEleve)!.rolesDefaut), reason: 'la liste d’origine du geste, jamais recopiée ici');
    final ordinaire = proposes.firstWhere((r) => !eleves.contains(r.id)).id;
    expect(daRoleEleve(ordinaire, g), isFalse);
    final accorde = DroitsGestes(fiches: [
      {'id': ordinaire, 'role': ordinaire, 'droitsGestes': {gesteApprouverAccesEleve: true}}
    ]);
    expect(daRoleEleve(ordinaire, accorde), isTrue, reason: 'une fiche de rôle rend un rôle élevé');
  });

  test('saisie du poste : nom, identifiant au format usuel, rôle proposé, mot de passe faible nommé', () {
    final role = proposes.first.id;
    expect(daControlerSaisie(nom: ' ', identifiant: 'jean.dupont', role: role, roles: proposes)!.code, daNomRequis);
    expect(daControlerSaisie(nom: 'DUPONT Jean', identifiant: 'Jean Dupont', role: role, roles: proposes)!.code, daIdentifiantInvalide);
    expect(daControlerSaisie(nom: 'DUPONT Jean', identifiant: 'jean.dupont', role: 'role_inexistant', roles: proposes)!.code, daRoleNonPropose);
    final faible = accControlerNouveauMotDePasse('abc', 'abc', identifiant: 'jean.dupont');
    final r = daControlerSaisie(nom: 'DUPONT Jean', identifiant: 'jean.dupont', role: role, roles: proposes, refusMotDePasse: faible)!;
    expect(r.code, daMotDePasseFaible);
    expect(r.motif, contains('caractères minimum'), reason: 'le refus nomme les règles manquantes');
    expect(daControlerSaisie(nom: 'DUPONT Jean', identifiant: 'jean.dupont', role: role, roles: proposes), isNull);
  });

  test('dépôt à la mère : bloqué, un seul en attente par poste, saturation, identifiant pris, empreinte exigée (jamais un mot de passe en clair)', () {
    final role = proposes.first.id;
    RefusAppairage? depot({bool bloque = false, bool deja = false, int enAttente = 0, Set<String> pris = const {}, Map<String, Object?>? e}) => daControlerDepot(
        nom: 'DUPONT Jean', identifiant: 'jean.dupont', role: role, roles: proposes, identifiantsPris: pris, dejaEnAttentePourCePoste: deja, enAttente: enAttente, maxEnAttente: 20, bloque: bloque, empreinte: e ?? empreinte);
    expect(depot(bloque: true)!.code, daExpediteurBloque);
    expect(depot(deja: true)!.code, daDemandeDejaEnAttente);
    expect(depot(enAttente: 20)!.code, daTropDeDemandes);
    expect(depot(pris: {'jean.dupont'})!.code, daIdentifiantDejaPris);
    expect(depot(e: {'motDePasse': 'Secret#2026'})!.code, daMotDePasseFaible, reason: 'un mot de passe en clair n’est pas une empreinte');
    expect(depot(e: {...empreinte, 'algorithme': 'md5'})!.code, daMotDePasseFaible);
    expect(depot(), isNull);
  });

  test('état : une demande en attente expire à l’échéance réglée ; les autres états ne bougent pas', () {
    expect(daEtat(etat: daEtatEnAttente, creeLeMs: 0, validiteMs: 1000, maintenantMs: 1000), daEtatEnAttente);
    expect(daEtat(etat: daEtatEnAttente, creeLeMs: 0, validiteMs: 1000, maintenantMs: 1001), daEtatExpiree);
    expect(daEtat(etat: daEtatRefusee, creeLeMs: 0, validiteMs: 1000, maintenantMs: 99999), daEtatRefusee);
    final d = definitionDeParametre(daCleValiditeHeures)!;
    expect((d.defaut, d.min, d.max, d.famille), (0, 0, 720, 'mere'), reason: 'durée réglable, datée, avec un défaut');
    expect(definitionDeParametre(daCleMaxEnAttente)!.defaut, 20);
  });

  test('sans expiration par défaut : 0 = cent ans, une demande en attente n’expire jamais ; un réglage positif reste une durée en heures', () {
    expect(definitionDeParametre(daCleValiditeHeures)!.defaut, 0, reason: 'décision du 29/11/2026 : pas de temps de validité par défaut');
    expect(daValiditeEffectiveHeures(0), daSansExpirationHeures);
    expect(daValiditeEffectiveHeures(-5), daSansExpirationHeures);
    expect(daValiditeEffectiveHeures(72), 72);
    const dixAns = 10 * 365 * 24 * 3600 * 1000;
    expect(daEtat(etat: daEtatEnAttente, creeLeMs: 0, validiteMs: daValiditeEffectiveHeures(0) * 3600 * 1000, maintenantMs: dixAns), daEtatEnAttente);
    expect(daEtat(etat: daEtatEnAttente, creeLeMs: 0, validiteMs: daValiditeEffectiveHeures(72) * 3600 * 1000, maintenantMs: dixAns), daEtatExpiree);
  });

  test('approbation : close, expirée, premier administrateur, rôle, identifiant, rôle élevé (geste et confirmation renforcée)', () {
    final g = gestesOrigine();
    final eleve = proposes.firstWhere((r) => daRoleEleve(r.id, g)).id;
    final ordinaire = proposes.firstWhere((r) => !daRoleEleve(r.id, g)).id;
    RefusAppairage? ok({String etat = daEtatEnAttente, String? role, bool peut = true, String? conf, int admins = 1, Set<String> pris = const {}}) {
      final r = role ?? ordinaire;
      return daControlerApprobation(
          etat: etat, roleAccorde: r, roles: proposes, eleve: daRoleEleve(r, g), approbateurPeutEleve: peut, confirmation: conf, identifiant: 'jean.dupont', identifiantsPris: pris, administrateursActifs: admins);
    }

    expect(ok(etat: daEtatExpiree)!.code, daDemandeExpiree);
    expect(ok(etat: daEtatRefusee)!.code, daDemandeClose);
    expect(ok(admins: 0)!.code, daPremierAdministrateurLocal, reason: 'le premier administrateur ne naît jamais d’une demande');
    expect(ok(role: 'inexistant')!.code, daRoleNonPropose);
    expect(ok(pris: {'jean.dupont'})!.code, daIdentifiantDejaPris);
    expect(ok(role: eleve, peut: false, conf: 'jean.dupont')!.code, daApprobationEleveeReservee);
    expect(ok(role: eleve, conf: 'autre')!.code, daConfirmationRenforcee);
    expect(ok(role: eleve, conf: 'jean.dupont'), isNull);
    expect(ok(), isNull, reason: 'un rôle ordinaire s’approuve sans confirmation renforcée');
    expect(daControlerRefus('  ')!.code, 'motif_requis', reason: 'refuser exige un motif');
    expect(daControlerRefus('Inconnu du service'), isNull);
  });

  test('fiche du compte et notifications : aucun secret, le rôle en libellé, le motif et l’auteur dits', () {
    final f = daFicheCompte(id: 'USR009', nom: ' DUPONT Jean ', identifiant: 'jean.dupont', role: proposes.first.id, agent: 'PER003', jour: '2026-11-24', par: 'admin');
    expect(f['nomComplet'], 'DUPONT Jean');
    expect(f['employeId'], 'PER003');
    expect(f['source'], 'demande_acces');
    expect(f.keys.any((k) => k.contains('hash') || k.contains('motDePasse')), isFalse);
    for (final t in daTypesEvenements) {
      final n = appNotification({'type': t, 'utilisateur_libelle': 'DUPONT Jean', 'profil': proposes.first.id, 'motif': 'Inconnu', 'par': 'admin'},
          libelleProfil: (p) => proposes.firstWhere((r) => r.id == p).libelle);
      expect(n.titre, startsWith(daLibelleEvenement(t)));
      expect(n.titre, contains('DUPONT Jean'));
      for (final interdit in ['argon', 'hash', 'empreinte', 'mot de passe :', 'code d’appairage :']) {
        expect(n.detail.toLowerCase(), isNot(contains(interdit)), reason: '$t : $interdit');
      }
      expect(appLibelleEvenement(t), daLibelleEvenement(t));
    }
    expect(appPrioriteNotification(daEvtRecue), 'haute');
    expect(daPhraseEtatPoste(daEtatRefusee, motif: 'Inconnu du service'), contains('Inconnu du service'));
    for (final e in [daEtatNonEnvoyee, daEtatEnAttente, daEtatApprouvee, daEtatRattache, daEtatExpiree, daEtatAnnulee, daEtatBloquee]) {
      expect(daPhraseEtatPoste(e), isNot('État de la demande inconnu.'));
      expect(daLibelleEtat(e), isNot('Inconnu'));
    }
  });

  test('les sept refus de la décision sont nommés (code, motif, geste)', () {
    for (final c in [daDemandeDejaEnAttente, daIdentifiantDejaPris, daRoleNonPropose, daDemandeRefusee, daCliniqueInjoignable, daMotDePasseFaible, daDemandeExpiree]) {
      final r = daRefus(c);
      expect(r.code, c);
      expect(r.motif, isNotEmpty);
      expect(r.geste, isNotEmpty);
      expect(r.motif, isNot(contains('RG-')));
    }
  });

  test('rôles demandables (image 161) : aucun rôle qui gère l’appairage ou administre le système, dérivé des gestes ; réglable par la fiche de rôle', () {
    final g = gestesOrigine();
    final demandables = daRolesDemandables(rolesMatrice, gestes: g).map((r) => r.id).toSet();
    final reserves = {...gesteReserve(gesteGererAppairage)!.rolesDefaut, ...gesteReserve(gesteSystemeAdministrer)!.rolesDefaut};
    expect(reserves, isNotEmpty);
    expect(demandables.intersection(reserves), isEmpty, reason: 'ni l’administrateur système ni un rôle qui gère le système (listes d’origine des gestes, jamais recopiées ici)');
    expect(demandables, isNotEmpty);
    expect(demandables.length, proposes.length - proposes.where((r) => reserves.contains(r.id)).length);
    for (final r in demandables) {
      expect(daRoleReserveSysteme(r, g), isFalse);
    }
    // Une fiche de rôle qui RETIRE les deux gestes rend le rôle demandable ; une fiche qui en accorde un le retire de la liste.
    final unReserve = reserves.first;
    final ordinaire = demandables.first;
    final regle = DroitsGestes(fiches: [
      {'id': unReserve, 'role': unReserve, 'droitsGestes': {gesteGererAppairage: false, gesteSystemeAdministrer: false}},
      {'id': ordinaire, 'role': ordinaire, 'droitsGestes': {gesteSystemeAdministrer: true}},
    ]);
    final apres = daRolesDemandables(rolesMatrice, gestes: regle).map((r) => r.id).toSet();
    expect(apres, contains(unReserve));
    expect(apres, isNot(contains(ordinaire)));
  });

  test('relance du poste : au plus une par délai réglé (RELANCE_TROP_RAPPROCHEE), jamais sur une demande close', () {
    const delai = 30 * 60000;
    expect(daControlerRelance(etat: daEtatEnAttente, maintenantMs: 1000, delaiMs: delai), isNull, reason: 'première relance');
    final r = daControlerRelance(etat: daEtatEnAttente, derniereMs: 0, maintenantMs: 10 * 60000, delaiMs: delai);
    expect(r?.code, daRelanceTropRapprochee);
    expect(r!.motif, contains('dans 20 min'));
    expect(r.geste, isNotEmpty);
    expect(daControlerRelance(etat: daEtatEnAttente, derniereMs: 0, maintenantMs: delai, delaiMs: delai), isNull);
    expect(daControlerRelance(etat: daEtatRefusee, maintenantMs: 1, delaiMs: delai)?.code, daDemandeClose);
    final n = appNotification({'type': daEvtRelancee, 'utilisateur_libelle': 'DUPONT Jean', 'profil': 'caissier'});
    expect(n.titre, contains('relancée'));
    expect(appPrioriteNotification(daEvtRelancee), 'haute');
    for (final c in [daCleRelanceDelaiMinutes, daCleRappelIntervalleMinutes, daCleRappelReportMinutes]) {
      final d = definitionDeParametre(c);
      expect(d, isNotNull, reason: c);
      expect(d!.aide, contains('à valider'), reason: '$c : valeur proposée, à valider');
    }
  });

  test('rappel à la mère : à l’ouverture de session, puis à intervalle ; « Plus tard » repousse ; rien sans demande en attente', () {
    const iv = 60 * 60000;
    expect(daRappelDu(enAttente: 0, maintenantMs: 0, intervalleMs: iv), isFalse);
    expect(daRappelDu(enAttente: 2, maintenantMs: 0, intervalleMs: iv), isTrue, reason: 'jamais montré : ouverture de session');
    expect(daRappelDu(enAttente: 2, dernierMs: 0, maintenantMs: iv - 1, intervalleMs: iv), isFalse);
    expect(daRappelDu(enAttente: 2, dernierMs: 0, maintenantMs: iv, intervalleMs: iv), isTrue);
    expect(daRappelDu(enAttente: 2, dernierMs: 0, reporteJusquaMs: 3 * iv, maintenantMs: 2 * iv, intervalleMs: iv), isFalse, reason: 'reporté');
    expect(daTexteRappel(1), '1 demande d’accès attend votre décision');
    expect(daTexteRappel(3), '3 demandes d’accès attendent votre décision');
  });
}
