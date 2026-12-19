// L'ÉQUIPE DU SURVEILLANT (BF 1 à 7, 23/11/2026) : portée, équipe de plusieurs services sans soi-même, fiche complète SANS les champs de paie (masquage au niveau du domaine,
// LISTE BLANCHE), refus nommés, valeurs d'attente hors portée, droits d'origine. Données fictives.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

typedef F = Map<String, Object?>;

void main() {
  final surveillant = <String, Object?>{'id': 'm-050', 'nomComplet': 'SURVEILLANT Fictif', 'fonction': 'infirmier', 'service': 'Soins infirmiers', 'servicesEquipe': ['Maternité']};
  final a1 = <String, Object?>{
    'id': 'm-051', 'matricule': 'm-051', 'nom': 'AGENT', 'prenom': 'Un', 'nomComplet': 'AGENT Un', 'sexe': 'F', 'fonction': 'infirmier', 'poste': 'Infirmière', 'service': 'Soins infirmiers',
    'telephone': '0100000001', 'situation': 'mariée', 'statut': 'actif', 'salaireBase': 90000, 'salaireProvisoire': true, 'categorie': 'E2', 'dateEmbauche': '2026-01-05', 'cnss': '123',
    'cnssProvisoire': false, 'confirmationsValeurs': [{'champ': 'salaireBase'}], 'source': 'jeu', 'fictif': true,
  };
  final a2 = <String, Object?>{...a1, 'id': 'm-052', 'nomComplet': 'AGENT Deux', 'service': 'Maternité'};
  final a3 = <String, Object?>{...a1, 'id': 'm-053', 'nomComplet': 'AGENT Trois', 'service': 'Comptabilité'};
  final personnel = [surveillant, a1, a2, a3];

  group('la portée vient des droits', () {
    test('lecture complète : aucune limite ; le geste sans lecture complète : équipe ; ni l’un ni l’autre : aucune', () {
      expect(porteePersonnelRh(lectureComplete: true, geste: false), PorteePersonnel.complete);
      expect(porteePersonnelRh(lectureComplete: true, geste: true), PorteePersonnel.complete, reason: 'administrateur, DAF, Direction : aucun périmètre d’équipe (BF 4)');
      expect(porteePersonnelRh(lectureComplete: false, geste: true), PorteePersonnel.equipe);
      expect(porteePersonnelRh(lectureComplete: false, geste: false), PorteePersonnel.aucune);
    });

    test('droit de planning sans lecture complète ni fiche d’équipe : FICHE_EQUIPE_RESERVEE', () {
      final r = controlerPerimetreEquipeRh(portee: PorteePersonnel.aucune, agent: a1, moi: surveillant);
      expect(r!.code, 'FICHE_EQUIPE_RESERVEE');
      expect(r.geste, isNotEmpty);
      expect(equipeDeLaSessionRh(portee: PorteePersonnel.aucune, personnelActif: personnel, moi: surveillant).refus!.code, 'FICHE_EQUIPE_RESERVEE');
      expect(ficheEquipeRh(portee: PorteePersonnel.aucune, agent: null, moi: surveillant).refus!.code, 'FICHE_EQUIPE_RESERVEE');
    });
  });

  group('l’équipe : les agents de SES services, sans lui-même', () {
    test('un Surveillant a plusieurs services : son équipe les réunit, sans lui', () {
      expect(servicesEquipeRh(surveillant), ['Soins infirmiers', 'Maternité']);
      final e = equipeDeLaSessionRh(portee: PorteePersonnel.equipe, personnelActif: personnel, moi: surveillant);
      expect(e.refus, isNull);
      expect(e.agents.map((x) => x['id']), ['m-051', 'm-052']);
      expect(e.agents.any((x) => x['id'] == 'm-050'), isFalse, reason: 'nul ne règle son propre planning');
    });

    test('hors équipe, soi-même, session sans fiche de personnel ou sans service : refus nommés', () {
      expect(controlerPerimetreEquipeRh(portee: PorteePersonnel.equipe, agent: a3, moi: surveillant)!.code, 'AGENT_HORS_EQUIPE');
      expect(controlerPerimetreEquipeRh(portee: PorteePersonnel.equipe, agent: surveillant, moi: surveillant)!.code, 'AGENT_HORS_EQUIPE');
      expect(controlerPerimetreEquipeRh(portee: PorteePersonnel.equipe, agent: a1, moi: null)!.code, 'EQUIPE_INDETERMINEE');
      expect(controlerPerimetreEquipeRh(portee: PorteePersonnel.equipe, agent: a1, moi: {'id': 'm-9', 'nomComplet': 'SANS SERVICE'})!.code, 'EQUIPE_INDETERMINEE');
      expect(equipeDeLaSessionRh(portee: PorteePersonnel.equipe, personnelActif: personnel, moi: null).refus!.code, 'EQUIPE_INDETERMINEE');
      expect(controlerPerimetreEquipeRh(portee: PorteePersonnel.equipe, agent: a2, moi: surveillant), isNull);
    });

    test('la portée complète lit tout le personnel, sans limite et sans masquage', () {
      final e = equipeDeLaSessionRh(portee: PorteePersonnel.complete, personnelActif: personnel, moi: null);
      expect(e.agents, hasLength(4));
      expect(ficheEquipeRh(portee: PorteePersonnel.complete, agent: a3, moi: null).fiche!['salaireBase'], 90000);
    });
  });

  group('la fiche COMPLÈTE sans les champs de paie (masquage au niveau du domaine)', () {
    test('le Surveillant lit l’identité, la fonction, le service, le contact ; ni salaire, ni catégorie, ni embauche, ni CNSS, ni confirmations', () {
      final f = ficheEquipeRh(portee: PorteePersonnel.equipe, agent: a1, moi: surveillant).fiche!;
      expect(f['nomComplet'], 'AGENT Un');
      expect(f['telephone'], '0100000001');
      for (final c in champsPersonnelPaieRh) {
        expect(f.containsKey(c), isFalse, reason: 'le champ de paie « $c » ne fuit pas');
      }
      expect(f.containsKey('source'), isFalse);
    });

    test('LISTE BLANCHE : un champ ajouté demain, non classé, ne fuit pas', () {
      final f = masquerFichePersonnelEquipeRh({...a1, 'primeExceptionnelle': 5000, 'iban': 'XX'});
      expect(f.containsKey('primeExceptionnelle'), isFalse);
      expect(f.containsKey('iban'), isFalse);
      expect(champsPersonnelNonClassesRh(['primeExceptionnelle', 'nomComplet']), ['primeExceptionnelle']);
    });

    test('les trois listes sont disjointes et chaque champ a une seule classe', () {
      final tous = [...champsPersonnelVisiblesEquipeRh, ...champsPersonnelPaieRh, ...champsPersonnelReservesRh, ...champsPersonnelTechniquesRh];
      expect(tous.toSet().length, tous.length, reason: 'un champ ne peut être classé deux fois');
      expect(classeChampPersonnelRh('salaireBase'), 'paie');
      expect(classeChampPersonnelRh('nomComplet'), 'visible');
      expect(classeChampPersonnelRh('dateNaissance'), 'reserve');
      expect(masquerFichePersonnelEquipeRh({...a1, 'dateNaissance': '1990-01-01', 'motifSortie': 'x'}).keys, isNot(anyOf(contains('dateNaissance'), contains('motifSortie'))));
      expect(classeChampPersonnelRh('inconnu'), isNull);
    });

    /// LE CLIQUET : toute clé de la fiche du personnel (jeu livré, fixture de référence) doit être CLASSÉE. Un champ de paie ajouté sans classement fait échouer ce test : il ne
    /// peut donc pas fuir vers la portée « équipe » par un champ ajouté. (Le test du poste fait de même sur les champs du formulaire de `m10-personnel`.)
    test('CLIQUET : tout champ des fiches du personnel livrées est classé (visible, paie ou technique)', () {
      final vus = <String>{};
      for (final chemin in ['../../apps/poste/assets/donnees/jeu/personnel.json', '../../apps/poste/test/fixtures/jeu_reference/personnel.json']) {
        final f = File(chemin);
        if (!f.existsSync()) continue;
        final l = jsonDecode(f.readAsStringSync());
        for (final x in (l is List ? l : (l as Map)['items'] as List)) {
          vus.addAll((x as Map).keys.cast<String>());
        }
      }
      expect(vus, isNotEmpty);
      expect(champsPersonnelNonClassesRh(vus), isEmpty, reason: 'classer chaque champ du personnel dans fiche_equipe.dart (visible, paie ou technique)');
    });
  });

  group('les valeurs d’attente et les droits d’origine', () {
    test('une valeur d’attente ne se lit ni ne se confirme depuis la portée d’équipe (VALEUR_ATTENTE_HORS_PORTEE)', () {
      expect(controlerPorteeValeurAttenteRh(PorteePersonnel.equipe)!.code, 'VALEUR_ATTENTE_HORS_PORTEE');
      expect(controlerPorteeValeurAttenteRh(PorteePersonnel.aucune)!.code, 'VALEUR_ATTENTE_HORS_PORTEE');
      expect(controlerPorteeValeurAttenteRh(PorteePersonnel.complete), isNull);
    });

    test('origine : le Surveillant ouvre la fiche d’équipe, règle le planning personnalisé et le régime individuel ; les valeurs d’attente : administrateur et DAF seulement', () {
      final d = gestesOrigine();
      expect(d.peut('surveillant', gesteFicheEquipe), isTrue);
      expect(d.peut('surveillant', gesteRhPlanningPersonnalise), isTrue);
      expect(d.peut('surveillant', gesteRhPlanningIndividuel), isTrue);
      expect(d.peut('surveillant', gesteRhEncadrer), isTrue);
      expect(d.peut('surveillant', gesteRhConfirmerValeur), isFalse);
      expect(d.peut('admin', gesteRhConfirmerValeur), isTrue);
      expect(d.peut('da', gesteRhConfirmerValeur), isTrue);
      expect(d.peut('direction', gesteRhConfirmerValeur), isFalse);
      expect(d.peut('caissier', gesteFicheEquipe), isFalse);
    });
  });
}
