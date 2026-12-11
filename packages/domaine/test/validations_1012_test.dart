// LES VALIDATIONS DE L'UTILISATEUR DU 10/12/2026 : code PTME, paliers du stock à risque, comptes (maternité, sous-traitance du laboratoire), liste des sérologies,
// Noristérat à 2 mois, date d'adoption = date d'installation, graines remplacées sur un poste déjà installé. Données d'ESSAI.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  group('valeurs adoptées (réglables, aucune mention « à valider » pour la Direction)', () {
    test('code PTME : format adopté, identifiant anonyme, jamais un mot de passe', () {
      final d = definitionDeParametre(cleMatFormatCodePtme)!;
      expect(d.defaut, 'PTME-C{n}/{aaaa}');
      expect(d.source, 'Adopté par la Direction');
      expect(d.aide, contains('jamais un mot de passe'));
      expect('${d.source} ${d.aide}', isNot(contains('à valider')));
      expect(d.adopteLe, adopteALInstallation);
    });

    test('stock à risque : 30, 60 et 90 jours adoptés', () {
      final d = definitionDeParametre(cleHorizonsRisquePeremption)!;
      expect(horizonsRisqueDe(d.defaut), [30, 60, 90]);
      expect(d.adopteLe, adopteALInstallation);
    });

    test('sous-comptes de la maternité : 706110, 706120, 706130, modifiables par le comptable', () {
      final d = definitionDeParametre(cleMatComptesProduits)!;
      expect(matComptesProduits('${d.defaut}').map((x) => x.compte), ['706110', '706120', '706130']);
      expect(d.source, contains('modifiable par le comptable'));
      expect(sourceDocumentee(d), isTrue, reason: 'affiché « Validé » (aucune contresignature attendue)');
    });

    test('sous-traitance du laboratoire : 605800 et 401100 par défaut (le refus ST_COMPTES_A_RENSEIGNER ne vient plus de la graine)', () {
      expect(definitionDeParametre(cleStCompteCharge)!.defaut, '605800');
      expect(definitionDeParametre(cleStCompteFournisseur)!.defaut, '401100');
      expect(stRefusComptes(compteCharge: '${definitionDeParametre(cleStCompteCharge)!.defaut}', compteFournisseur: '${definitionDeParametre(cleStCompteFournisseur)!.defaut}'), isNull);
    });

    test('AIB subi : 449200 ; groupe de taxe e-MECeF par défaut : A', () {
      expect(cpdCompteAibSubi, '449200');
      expect(CpdComptesAib.graine.subi, '449200');
    });

    test('sérologies : liste adoptée, à contresigner par le Directeur Médical (rien ne bloque la saisie)', () {
      final d = definitionDeParametre('listes.m4.resultatsSerologie')!;
      expect('${d.defaut}'.split(';').map((x) => x.trim()).toSet(), {'Positif', 'Négatif', 'Indéterminé', 'Non fait'});
      expect(d.source, contains('à contresigner par le Directeur Médical'));
      expect(professionnelsNommes(d.source), ['Directeur Médical']);
    });

    test('Noristérat : méthode à part, 2 mois ; Dépo-Provera et Sayana : 3 mois', () {
      final pf = matParametreTexte(null, cleMatPfDurees);
      expect(matDateRenouvellementPf('2027-01-10', 'noristerat', pf), '2027-03-10');
      expect(matDateRenouvellementPf('2027-01-10', 'depo_im', pf), '2027-04-10');
      expect(matDateRenouvellementPf('2027-01-10', 'dmpa_sc', pf), '2027-04-10');
    });
  });

  group('graines remplacées : un poste déjà installé reçoit le nouveau défaut, jamais par-dessus un réglage de la clinique', () {
    late Map<String, Map<String, Object?>> fiches;
    ServiceParametres service() => ServiceParametres(
        definitions: definitionsParametres,
        lireVersions: () => fiches.values.toList(),
        lireUsages: () => const [],
        ecrireVersion: (id, champs) => fiches[id] = {'id': id, ...champs},
        ecrireUsage: (_, __) {},
        auteur: () => 'Poste mère',
        maintenant: () => DateTime(2026, 12, 11));
    Map<String, Object?> ancienneVersion0(String cle, Object? valeur) {
      final p = Parametres.semer(definitionDeParametre(cle)!).toJson();
      return {...p, 'id': Parametres.semer(definitionDeParametre(cle)!).id, 'valeur': valeur, 'defaut': valeur};
    }

    setUp(() => fiches = {});

    test('installé avant le 10/12/2026 : comptes vides et Noristérat à 3 mois → nouvelle version datée du jour', () {
      for (final (cle, v) in [(cleStCompteCharge, ''), (cleStCompteFournisseur, ''), (cleMatPfDurees, matPfDureesGraineAvant1012)]) {
        final f = ancienneVersion0(cle, v);
        fiches['${f['id']}'] = f;
      }
      service().semerDefauts();
      final s = service();
      expect(s.valeur(cleStCompteCharge, '2026-12-11'), '605800');
      expect(s.valeur(cleStCompteFournisseur, '2026-12-11'), '401100');
      expect(s.valeur(cleMatPfDurees, '2026-12-11'), matPfDureesGraine);
      expect(s.valeur(cleStCompteCharge, '2026-12-10'), '', reason: 'une pièce d’avant garde la valeur de sa date');
      final v = s.historique(cleStCompteCharge).first;
      expect(v.version, 1);
      expect(v.motif, contains('Mise à jour'));
      expect(v.auteur, 'Poste mère', reason: 'RG-12 : l’auteur est nommé');
      // Idempotent : un second démarrage n'ajoute rien.
      final n = fiches.length;
      service().semerDefauts();
      expect(fiches.length, n);
    });

    test('sous-comptes de la maternité : un poste qui porte encore 706300 / 706310 / 706320 (graine jamais réglée) reçoit 706110 / 706120 / 706130', () {
      final f = ancienneVersion0(cleMatComptesProduits, matComptesProduitsGraineAvant7061);
      fiches['${f['id']}'] = f;
      service().semerDefauts();
      final s = service();
      expect(matComptesProduits('${s.valeur(cleMatComptesProduits, '2026-12-11')}').map((x) => x.compte), ['706110', '706120', '706130']);
      expect(matComptesProduits('${s.valeur(cleMatComptesProduits, '2026-12-10')}').map((x) => x.compte), ['706300', '706310', '706320'],
          reason: 'une écriture d’avant garde la valeur de sa date');
      expect(s.historique(cleMatComptesProduits).first.motif, contains('7061'));
      final n = fiches.length;
      service().semerDefauts();
      expect(fiches.length, n, reason: 'idempotent');
    });

    test('sous-comptes de la maternité réglés par le comptable : jamais remplacés', () {
      final f = ancienneVersion0(cleMatComptesProduits, matComptesProduitsGraineAvant7061);
      fiches['${f['id']}'] = f;
      service().regler(cleMatComptesProduits, '706300=Accouchements; 706310=CPN; 706320=Hospitalisation', '2026-12-01', motif: 'Choix du comptable');
      service().semerDefauts();
      expect(matComptesProduits('${service().valeur(cleMatComptesProduits, '2026-12-11')}').first.compte, '706300');
    });

    test('une valeur réglée par la clinique n’est jamais touchée', () {
      final f = ancienneVersion0(cleStCompteCharge, '');
      fiches['${f['id']}'] = f;
      service().regler(cleStCompteCharge, '604000', '2026-12-01', motif: 'Choix du comptable');
      service().semerDefauts();
      expect(service().valeur(cleStCompteCharge, '2026-12-11'), '604000');
    });

    test('un poste neuf sème directement le nouveau défaut (aucune version de plus)', () {
      service().semerDefauts();
      expect(service().historique(cleStCompteCharge), hasLength(1));
      expect(service().valeur(cleMatPfDurees, '2026-12-11'), matPfDureesGraine);
    });
  });
}
