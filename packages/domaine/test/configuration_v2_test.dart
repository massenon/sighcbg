// CONFIGURATION v2 (07/12/2026) : natures fiscales, déclencheurs de rappel, règles versionnées (statut, plafond des avances, cotisation des événements),
// chef de service à la date, papier à en-tête par format.
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

void main() {
  group('natures fiscales (chantier 3)', () {
    test('quatre natures relèvent de la caisse fiscale ; la pro-forma n’est pas normalisée ; relevé et bon M10 : « Non fiscalisé »', () {
      expect([for (final n in naturesFiscales) n.code], ['facture-vente', 'avoir', 'proforma', 'facture-tiers', 'releve-assurance', 'bon-m10']);
      expect(natureFiscale('facture-vente')!.typeDgi, 'FV');
      expect(natureFiscale('avoir')!.typeDgi, 'FA');
      expect(natureFiscale('proforma')!.normalisee, isFalse);
      expect(natureFiscale('facture-tiers')!.normalisee, isTrue);
      for (final c in ['releve-assurance', 'bon-m10']) {
        expect(natureFiscale(c)!.normalisee, isFalse);
        expect(natureFiscale(c)!.mention, mentionNonFiscalise);
      }
    });

    test('préfixe, compteur et prochain numéro viennent du référentiel de numérotation', () {
      final fv = natureFiscale('facture-vente')!;
      final e = etatNatureFiscale(fv, '2026-12-07', const ['FN-2026-00004', 'FN-2026-00011', 'PRO-2026-00002', 'FN-2025-00090']);
      expect(e.prefixe, Numerotation.serie('caisse.factures', date: '2026-12-07').prefixe);
      expect(e.compteur, 11, reason: 'série annuelle : seuls les numéros de 2026 comptent');
      expect(e.prochain, numeroSuivant('caisse.factures', date: '2026-12-07', existants: const ['FN-2026-00004', 'FN-2026-00011']));
      final pro = etatNatureFiscale(natureFiscale('proforma')!, '2026-12-07', const ['FN-2026-00004', 'PRO-2026-00002']);
      expect(pro.compteur, 2);
    });
  });

  group('déclencheurs de rappel (chantier 4)', () {
    test('rendez-vous J-n : n = 1 par défaut, réglable', () {
      expect(definitionDeParametre(cleRappelRdvJoursAvant)!.defaut, 1);
      expect(rappelJoursAvantRdv(null), 1);
      expect(rappelJoursAvantRdv(3), 3);
      final rdv = [
        {'id': 'R1', 'date': '2026-12-08T09:00', 'statut': 'Confirmé'},
        {'id': 'R2', 'date': '2026-12-08T10:00', 'statut': 'Annulé'},
        {'id': 'R3', 'date': '2026-12-09T10:00', 'statut': 'Confirmé'},
      ];
      expect([for (final r in rappelsRdvADeclencher(rdv, '2026-12-07', 1)) r['id']], ['R1']);
      expect([for (final r in rappelsRdvADeclencher(rdv, '2026-12-07', 2)) r['id']], ['R3']);
    });

    test('relance assurance : délais VIDES par défaut, aucun niveau ne se déclenche ; un niveau vide arrête la progression', () {
      for (final k in clesRelanceAssuranceNiveaux) {
        expect(definitionDeParametre(k)!.defaut, '', reason: k);
        expect(definitionDeParametre(k)!.source, contains('À valider'));
      }
      expect(relanceNiveauDu(400, relanceDelaisNiveaux(['', '', ''])), 0);
      expect(relanceNiveauDu(45, relanceDelaisNiveaux(['30', '60', '90'])), 1);
      expect(relanceNiveauDu(95, relanceDelaisNiveaux(['30', '60', '90'])), 3);
      expect(relanceNiveauDu(95, relanceDelaisNiveaux(['30', '', '90'])), 1);
    });

    test('CPN : le délai est celui de la maternité (une seule source), à valider par la sage-femme', () {
      final cpn = declencheursRappel.firstWhere((d) => d.code == 'cpn');
      expect(cpn.clesDelai, [cleMatDelaiPerdueDeVue]);
      expect(cpn.quiValide, 'la sage-femme');
    });

    test('canaux : interne toujours branché ; le courriel ne l’est pas, et l’écran le dit', () {
      expect(CanalRappel.brancheFor('rdv', canalInterne), isNull);
      expect(CanalRappel.brancheFor('rdv', canalSms), isNull);
      expect(CanalRappel.brancheFor('cpn', canalSms), contains('non branché'));
      expect(CanalRappel.brancheFor('relance-assurance', canalCourriel), contains('non branché'));
      expect(definitionDeParametre(cleRappelRdvCanal)!.defaut, canalInterne);
    });
  });

  group('règles versionnées (chantier 5)', () {
    Parametre version(String cle, Object? valeur, String date, int v) =>
        Parametre(cle: cle, famille: 'paie', type: TypeParametre.entier, valeur: valeur, defaut: 3, dateEffet: date, version: v, auteur: 'DIRECTION TEST');

    test('plafond des avances : paramètre, 3 par défaut ; le moteur lit le réglage', () {
      expect(definitionDeParametre(clePlafondAvanceMois)!.defaut, 3);
      expect(plafondAvanceMois(null), 3);
      expect(plafondAvanceMois(2), 2);
      final agent = {'id': 'E1', 'salaireBase': 100000};
      expect(paiAvanceRefus(300000, agent), isNull, reason: 'pile au plafond de trois mois');
      expect(paiAvanceRefus(300001, agent), contains('trois mois'));
      expect(paiAvanceRefus(250000, agent, plafondMois: 2), contains('deux mois'));
    });

    test('cotisation des événements : SANS montant (à valider) ; UN SEUL paramètre avec la participation standard (07/12/2026)', () {
      final d = definitionDeParametre(cleCotisationEvenements)!;
      expect(d.defaut, '');
      expect(d.source, contains('À valider'));
      expect(d.cle, rhcCleMontantStandard);
      expect(definitionDeParametre(rhcCleCotisationFusionnee), isNull, reason: 'l’ancienne clé n’a plus de définition propre');
    });

    test('statut : « À valider » tant que la version en vigueur n’est pas validée ; la validation vise UNE version', () {
      final d = definitionDeParametre(clePlafondAvanceMois)!;
      expect(statutParametre(d.cle, const [], const [], '2026-12-07', definition: d).statut, statutParametreValide, reason: 'défaut documenté par une décision');
      // Un réglage dont la graine reste une proposition (le seuil de perte sur créance est décidé depuis le 09/12/2026, VD-10 ; le délai du partogramme est adopté le 09/12/2026 :
      // la liste des gardes infirmières, adoptée à son tour (L1, complément du 09/12/2026), cède la place au délai de verrou d'un poste de secours, qui reste une proposition).
      final dseuil = definitionDeParametre('securite.delaiVerrouPosteSecours')!;
      expect(statutParametre(dseuil.cle, const [], const [], '2026-12-07', definition: dseuil).statut, statutParametreAValider);
      final dparto = definitionDeParametre(cleMatSalleControleRetardMinutes)!;
      expect(statutParametre(dparto.cle, const [], const [], '2026-12-09', definition: dparto).statut, statutParametreValide, reason: 'adopté par la Direction le 09/12/2026');

      final v1 = version(d.cle, 4, '2026-12-01', 1);
      final s1 = statutParametre(d.cle, [v1], const [], '2026-12-07', definition: d);
      expect(s1.statut, statutParametreAValider);
      expect(s1.auteur, 'DIRECTION TEST');
      expect(s1.dateEffet, '2026-12-01');
      final val = ficheValidationParametre(cle: d.cle, versionId: s1.versionId, validations: const [], par: 'ADMIN', role: 'admin', le: '2026-12-07T08:00:00Z');
      expect(val.fiche, isNotNull);
      final s2 = statutParametre(d.cle, [v1], [val.fiche!], '2026-12-07', definition: d);
      expect(s2.statut, statutParametreValide);
      expect(ficheValidationParametre(cle: d.cle, versionId: s1.versionId, validations: [val.fiche!], par: 'ADMIN', role: 'admin', le: 'x').refus, 'PARAMETRE_DEJA_VALIDE');
      // Une NOUVELLE version n'est pas validée par la validation de l'ancienne.
      final v2 = version(d.cle, 5, '2026-12-05', 2);
      expect(statutParametre(d.cle, [v1, v2], [val.fiche!], '2026-12-07', definition: d).statut, statutParametreAValider);
      expect(historiqueParametre(d.cle, [v1, v2], [val.fiche!]).map((e) => e.validation != null).toList(), [false, true]);
    });

    test('le seuil de perte sur créance et la validité des badges sont au registre', () {
      expect(definitionDeParametre('recouvrement.seuilAutorisationPerte'), isNotNull);
      expect(definitionDeParametre('rh.validiteBadgeMois'), isNotNull);
    });
  });

  group('révision des prix par lot (chantier 6)', () {
    test('pourcentage ou montant ; ligne sans prix, négative ou inchangée écartée et nommée', () {
      final lignes = [
        (code: 'A1', libelle: 'Acte un', na: 10000, pa: 12000, etatAssure: 'montant'),
        (code: 'A2', libelle: 'Acte deux', na: null, pa: null, etatAssure: null),
        (code: 'A3', libelle: 'Acte trois', na: 300, pa: null, etatAssure: 'unique'),
      ];
      final pct = tarApercuRevision(lignes, mode: tarRevisionPourcentage, valeur: 5);
      expect(pct[0].apresNa, 10500);
      expect(pct[0].apresPa, 12600, reason: 'la colonne assurée en montant suit la révision');
      expect(pct[1].refus, 'SANS_PRIX_EN_VIGUEUR');
      expect(pct[2].apresNa, 315);
      expect(pct[2].apresPa, isNull);
      final baisse = tarApercuRevision(lignes, mode: tarRevisionMontant, valeur: -500);
      expect(baisse[0].apresNa, 9500);
      expect(baisse[2].refus, 'PRIX_NEGATIF');
      expect(tarApercuRevision([(code: 'Z', libelle: 'Z', na: 100, pa: null, etatAssure: null)], mode: tarRevisionPourcentage, valeur: 0.1).single.refus, 'SANS_CHANGEMENT');
    });

    test('refus global : valeur nulle, baisse de 100 %, date passée (le passé ne se réécrit pas)', () {
      expect(tarRefusRevision(mode: tarRevisionPourcentage, valeur: 0, dateEffet: '2026-12-07', aujourdhui: '2026-12-07'), isNotNull);
      expect(tarRefusRevision(mode: tarRevisionPourcentage, valeur: -100, dateEffet: '2026-12-07', aujourdhui: '2026-12-07'), isNotNull);
      expect(tarRefusRevision(mode: tarRevisionMontant, valeur: 100, dateEffet: '2026-12-01', aujourdhui: '2026-12-07'), contains('passée'));
      expect(tarRefusRevision(mode: tarRevisionMontant, valeur: 100, dateEffet: '2026-12-08', aujourdhui: '2026-12-07'), isNull);
    });
  });

  group('organisation : chef du service à la date (chantier 7)', () {
    test('désignations datées, jamais réécrites ; chefDuService lit celle en force', () {
      var service = <String, Object?>{'id': 'SEC1', 'code': 'LAB', 'libelle': 'Laboratoire', 'pole': 'Plateau technique', 'typeUnite': 'technique'};
      expect(chefDuService('LAB', '2026-12-07', services: [service]), isNull, reason: 'aucun chef semé');
      final r1 = designerChef(service, agent: 'AGENT UN', depuis: '2026-01-01');
      service = {...service, ...r1.patch!};
      final r2 = designerChef(service, agent: 'AGENT DEUX', depuis: '2026-11-01');
      service = {...service, ...r2.patch!};
      expect(chefDuService('LAB', '2026-06-30', services: [service]), 'AGENT UN');
      expect(chefDuService('Laboratoire', '2026-12-07', services: [service]), 'AGENT DEUX');
      expect(chefDuService('SEC1', '2025-12-31', services: [service]), isNull);
      expect(designerChef(service, agent: 'AGENT TROIS', depuis: '2026-10-01').code, 'DATE_ANTERIEURE');
      expect(designerChef(service, agent: 'AGENT DEUX', depuis: '2026-12-01').code, 'DEJA_CHEF');
      expect(designerChef(service, agent: ' ', depuis: '2026-12-01').code, 'CHEF_VIDE');
      expect(typesUnite.keys, ['clinique', 'technique', 'administratif']);
    });
  });

  group('papier à en-tête par format (chantier 8)', () {
    test('quatre formats, un paramètre daté chacun ; la graine reprend le moteur (12 mm A4, 4 mm ticket)', () {
      expect(formatsPapier.keys, [formatA4Portrait, formatA4Paysage, formatA5, formatTicket80]);
      for (final f in formatsPapier.keys) {
        final d = definitionDeParametre(clePapier(f))!;
        expect(lireReglagePapier(f, d.defaut), graineReglagePapier(f));
        expect(d.source, contains('à valider'));
      }
      expect(graineReglagePapier(formatA4Portrait).margeHaut, 12);
      expect(graineReglagePapier(formatTicket80).margeGauche, 4);
    });

    test('lecture : champ par champ, un champ illisible retombe sur la graine ; aller-retour du texte', () {
      final r = lireReglagePapier(formatA5, 'haut=15; bas=x; gauche=10; droite=60; entete=non; pied=oui; filigrane=Confidentiel');
      expect(r.margeHaut, 15);
      expect(r.margeBas, 12, reason: 'illisible');
      expect(r.margeDroite, 12, reason: 'hors bornes');
      expect(r.entete, isFalse);
      expect(r.filigrane, 'Confidentiel');
      expect(lireReglagePapier(formatA5, texteReglagePapier(r)), r);
    });

    test('l’impression lit le réglage branché, la graine sans branchement', () {
      PapierClinique.lecteur = null;
      expect(PapierClinique.de(formatA4Paysage), graineReglagePapier(formatA4Paysage));
      PapierClinique.lecteur = (f) => lireReglagePapier(f, 'haut=20');
      expect(PapierClinique.de(formatA4Paysage).margeHaut, 20);
      PapierClinique.lecteur = null;
    });
  });
}
