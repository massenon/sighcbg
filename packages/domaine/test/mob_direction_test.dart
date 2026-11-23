// LE TÉLÉPHONE DE LA DIRECTION (Direction, 23/11/2026) : tableau de bord, pilotage et validations en lecture, droits dérivés de la matrice, message fermé et non nominatif.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

String _lire(String chemin) => File(chemin).readAsStringSync();

void main() {
  const assets = '../../apps/mobile/assets/droits';
  final graine = GraineDroits.depuisJson(
    manifeste: _lire('$assets/manifeste.json'),
    rbac: _lire('$assets/rbac.json'),
    rbacReference: _lire('$assets/rbac.reference.json'),
    rbacLivre: _lire('$assets/rbac.livre.json'),
    modulesReference: _lire('$assets/modulesActifs.reference.json'),
    modulesLivres: _lire('$assets/modulesActifs.livre.json'),
  );
  final matrice = MatriceMobile.graine(graine);
  final instantane = (jsonDecode(_lire('../schema/indicateurs-clinique.exemple.json')) as Map).cast<String, Object?>();

  CompteFamille compte(String id, List<String> ids) => CompteFamille(
      famille: id, libelle: 'Famille $id', module: 'CFG', mode: 'fiche-marquee', collections: const [], champs: const [], roles: const [], profil: '', ecran: '',
      enAttente: ids.length, total: ids.length, nonAmorce: false, ids: ids);

  group('les droits : dérivés de la matrice, Direction et DAF seulement', () {
    test('la fonction fixée par la mère donne le rôle de la matrice ; un autre rôle n\'en reçoit aucun', () {
      expect(mobRoleDroits(reception: false, fonction: 'direction'), 'direction');
      expect(mobRoleDroits(reception: false, fonction: 'da'), 'da');
      expect(mobRoleDroits(reception: false, fonction: 'caissier'), isNull);
      // 23/11/2026 : le geste est élargi (proposition de la graine) au Directeur Médical et au Comptable, dont le profil a déjà un tableau de bord décisionnel au poste.
      expect(mobRoleDroits(reception: false, fonction: 'comptable'), 'comptable');
      expect(mobRoleDroits(reception: false, fonction: 'dm'), 'dm');
    });

    test('Direction et DAF voient les trois écrans ; les rôles élargis ne voient que ce que leur matrice leur ouvre au poste ; aucun rôle de soin, ni la réception, ne les voit (RG-13)', () {
      for (final role in ['direction', 'da']) {
        for (final e in mobEcransDirection.keys) {
          expect(matrice.peutVoir(role, e), isTrue, reason: '$role/$e');
        }
      }
      expect(mobFonctionsDirection, containsAll(['direction', 'da', 'dm', 'comptable']));
      for (final role in mobFonctionsDirection) {
        for (final e in mobEcransDirection.entries) {
          expect(matrice.peutVoir(role, e.key), matrice.matrice.droit(role, e.value).voir, reason: '$role/${e.key} suit l’écran du poste ${e.value}');
        }
      }
      for (final role in ['medecin', 'sage_femme', 'infirmier', 'aide_soignant', 'reception', 'caissier', 'stock']) {
        for (final e in mobEcransDirection.keys) {
          expect(matrice.peutVoir(role, e), isFalse, reason: '$role/$e');
        }
      }
    });

    test('chaque écran est relié à un écran du manifeste, et le droit suit une décision de la clinique', () {
      for (final cible in mobEcransDirection.values) {
        expect(graine.manifeste.ecran(cible) != null, isTrue, reason: cible);
      }
      final decision = {'id': 'RBACX', 'role': 'da', 'statut': 'actif', 'droitsEcrans': {'adm-validations': {'voir': false, 'editer': false, 'annuler': false}}, 'definiLe': '2026-11-23'};
      final m = matrice.avecFiches(rbac: [...graine.rbacLivre, decision], modulesActifs: const []);
      expect(m.peutVoir('da', 'validations'), isFalse);
      expect(m.peutVoir('da', 'tableau-de-bord'), isTrue);
      expect(m.peutVoir('direction', 'validations'), isTrue);
    });

    test('le refus d\'un droit retiré nomme l\'écran de la Direction par son libellé', () {
      final r = mobRefusDroitRetire('pilotage', ecriture: false);
      expect(r.code, 'DROIT_RETIRE');
      expect(r.motif, contains('Pilotage & analyse'));
    });
  });

  group('l\'affectation du code d\'appairage', () {
    test('le profil Direction accepte Direction et DAF, refuse tout autre rôle en le nommant', () {
      expect(mobRefusAffectation(mobProfilDirection, 'direction'), isNull);
      expect(mobRefusAffectation(mobProfilDirection, 'da'), isNull);
      final r = mobRefusAffectation(mobProfilDirection, 'medecin');
      expect(r?.code, 'fonction_inconnue');
      expect(r?.geste, isNotEmpty);
      expect(mobRefusAffectation(mobProfilDirection, ''), isNotNull);
    });

    test('c\'est le geste réservé de la matrice qui décide : retiré à la DAF, elle est refusée ; accordé au Directeur Médical, il est accepté', () {
      Map<String, Object?> fiche(String role, bool v) => {'id': 'RBAC-$role', 'role': role, 'statut': 'actif', 'droitsGestes': {gesteConsulterTableauMobile: v}};
      final retire = DroitsGestes(fiches: [fiche('da', false)]);
      expect(mobRefusAffectation(mobProfilDirection, 'da', gestes: retire)?.code, 'fonction_inconnue');
      expect(mobRefusAffectation(mobProfilDirection, 'direction', gestes: retire), isNull);
      expect(mobRefusAffectation(mobProfilDirection, 'dm', gestes: DroitsGestes(fiches: [fiche('dm', true)])), isNull);
      expect(gesteReserve(gesteConsulterTableauMobile)!.rolesDefaut, containsAll(['direction', 'da']));
    });

    test('les profils d\'avant sont inchangés ; un soignant ne peut pas porter la fonction Direction', () {
      expect(mobRefusAffectation('soignant', 'medecin'), isNull);
      expect(mobRefusAffectation('reception', ''), isNull);
      expect(mobRefusAffectation('soignant', 'direction')?.code, 'fonction_inconnue');
      expect(mobRefusAffectation('inconnu', 'direction')?.code, 'profil_requis');
    });
  });

  group('le message : fermé, non nominatif, plafonné', () {
    Map<String, Object?> message() => mobConstruireTableauDirection(
        instantane: instantane,
        comptes: [compte('actes', ['ACT1', 'ACT2']), compte('enquetes', ['ENQ1'])],
        libellesElements: {'actes|ACT1': 'Consultation générale', 'actes|ACT2': 'Pansement', 'enquetes|ENQ1': 'Satisfaction'},
        maintenant: DateTime.utc(2026, 11, 23, 14, 5));

    test('un message construit est conforme et se décode', () {
      final m = message();
      expect(mobValiderTableauDirection(m), isEmpty);
      final t = mobDecoderTableauDirection(m);
      expect(t.totalAValider, 3);
      expect(t.validations.first.elements.first.libelle, 'Consultation générale');
      expect(t.genereLe, DateTime.utc(2026, 11, 23, 14, 5));
    });

    test('une famille sans élément en attente ne part pas ; un libellé trop long est rogné ; les plafonds tiennent', () {
      final m = mobConstruireTableauDirection(
          instantane: instantane,
          comptes: [compte('vide', const []), compte('long', [for (var i = 0; i < 40; i++) 'E$i'])],
          libellesElements: {'long|E0': 'x' * 500},
          maintenant: DateTime.utc(2026, 11, 23));
      final v = (m['validations'] as List);
      expect(v, hasLength(1));
      expect((v.first as Map)['elements'], hasLength(mobMaxElementsParFamille));
      expect((((v.first as Map)['elements'] as List).first as Map)['libelle'].toString().length, lessThanOrEqualTo(mobMaxLibelle));
      expect(mobValiderTableauDirection(m), isEmpty);
    });

    test('tout champ en trop, tout type inattendu et tout champ nominatif dans l\'instantané sont refusés', () {
      expect(mobValiderTableauDirection(null), isNotEmpty);
      final plus = {...message(), 'patient': 'KOUZO'};
      expect(mobValiderTableauDirection(plus).single, contains('patient : champ inattendu'));
      final inst = {...instantane, 'nom_patient': 'DULOUNE'};
      final m = {...message(), 'instantane': inst};
      expect(mobValiderTableauDirection(m).join(), contains('instantane.nom_patient : champ inattendu'));
      final famille = {
        ...message(),
        'validations': [
          {'famille': 'actes', 'libelle': 'a', 'module': 'CFG', 'en_attente': 1, 'elements': [{'id': 'x', 'libelle': 'y', 'patient': 'z'}]}
        ]
      };
      expect(mobValiderTableauDirection(famille).join(), contains('objet {id, libelle} attendu'));
      expect(mobValiderTableauDirection({...message(), 'schema': 2}).join(), contains('version inconnue'));
    });
  });

  group('la lecture : « non disponible » n\'est pas zéro', () {
    test('une mesure nulle ou absente dit « non disponible » ; zéro dit 0', () {
      final i = {
        'facturation_mois': {'montant_facture': null, 'reste_du': 0, 'montant_encaisse': 9500}
      };
      expect(mobFormaterIndicateur(mobLireIndicateur(i, 'facturation_mois.montant_facture'), 'fcfa'), 'non disponible');
      expect(mobFormaterIndicateur(mobLireIndicateur(i, 'facturation_mois.absent'), 'entier'), 'non disponible');
      expect(mobFormaterIndicateur(mobLireIndicateur(i, 'facturation_mois.reste_du'), 'entier'), '0');
      expect(mobFormaterIndicateur(mobLireIndicateur(i, 'facturation_mois.montant_encaisse'), 'fcfa'), contains('FCFA'));
      expect(mobFormaterIndicateur(72, 'pct'), contains('%'));
    });

    test('les cartes pointent des chemins que le schéma du relais permet', () {
      final chemins = ikChemins().toSet();
      for (final c in [...mobCartesTableau, ...mobCartesPilotage]) {
        expect(chemins.contains(c.chemin), isTrue, reason: c.chemin);
      }
    });

    test('la variation ne juge pas quand une mesure manque, et lit le sens', () {
      expect(mobVariationIndicateur(null, 5, 'hausse'), isNull);
      expect(mobVariationIndicateur(5, null, 'hausse'), isNull);
      expect(mobVariationIndicateur(8, 5, 'hausse')!.bon, isTrue);
      expect(mobVariationIndicateur(8, 5, 'baisse')!.bon, isFalse);
      expect(mobVariationIndicateur(5, 5, 'baisse')!.bon, isNull);
      expect(mobVariationIndicateur(8, 5, 'neutre')!.bon, isNull);
    });
  });

  group('la fraîcheur et le refus de valider', () {
    test('l\'âge se dit, et un instantané ancien se signale', () {
      final t = DateTime.utc(2026, 11, 23, 12);
      expect(mobFraicheurTableau(t, t.add(const Duration(minutes: 12))).ancien, isFalse);
      expect(mobFraicheurTableau(t, t.add(const Duration(hours: 3))).ancien, isTrue);
      expect(mobFraicheurTableau(t, t.subtract(const Duration(minutes: 5))).minutes, 0);
      expect(mobPhraseFraicheur(t, t.add(const Duration(minutes: 12))), contains('il y a 12 min'));
      expect(mobPhraseFraicheur(t, t.add(const Duration(hours: 3))), contains('ancien'));
    });

    test('valider depuis le téléphone est refusé en le nommant (code, motif, geste)', () {
      final r = mobRefusValidationAuPoste('Tarifs des actes');
      expect(r.code, 'VALIDATION_AU_POSTE');
      expect(r.motif, contains('Tarifs des actes'));
      expect(r.geste, contains('Validations en attente'));
      expect(mobRefusTableauAbsent.code, 'TABLEAU_NON_RECU');
    });
  });
}
