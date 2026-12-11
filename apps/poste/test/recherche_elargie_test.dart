import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/shell/recherche_globale.dart';
import 'package:sigh_poste/shell/recherche_synonymes.dart';

import 'm14_aide.dart';

/// LA RECHERCHE ÉLARGIE (Direction, 03/12/2026) : « soignant », « urgence », « soin » trouvent TOUT ce qui s'y rapporte ; racine, accents, synonymes, aucune coupure, droits respectés.
void main() {
  final m = magasinM14();
  final nav = donneesNav.aChaud(m);

  List<GroupeRecherche> cherche(String q, [String role = 'admin']) => rechercheGlobale(requete: q, role: role, nav: nav, magasin: m, fiches: true);
  Set<String> ecrans(String q, [String role = 'admin']) => {
        for (final g in cherche(q, role))
          if (g.groupe == 'Écrans') for (final r in g.resultats) r.ecran
      };

  test('« soignant » trouve l\'écran des soignants, au pluriel, au féminin et accentué', () {
    for (final q in ['soignant', 'soignants', 'Soignante', 'SOIGNANTES']) {
      expect(ecrans(q), contains('m14-soignants'), reason: q);
    }
    expect(ecrans('soignant'), contains('m14-soignant-fiche'));
  });

  test('« soignant » nomme aussi l\'annuaire des prescripteurs et exécutants', () {
    final total = m.collection('soignants').actives.length;
    expect(total, greaterThan(0));
    final g = cherche('soignant').where((x) => x.groupe == 'Prescripteurs & exécutants').toList();
    expect(g, hasLength(1));
    expect(g.single.resultats.length, total, reason: 'tous les soignants, aucun coupé');
  });

  test('« urgence » et « urgences » rendent les écrans de facturation et de consultation de type urgence', () {
    for (final q in ['urgence', 'urgences', 'Urgénce']) {
      final r = ecrans(q);
      expect(r, containsAll(['m2-consultations', 'm2-dossiers-consultation', 'm2-salle-soins', 'm4-soins-curatifs']), reason: q);
    }
  });

  test('« soin » et ses dérivés : salle de soins, feuille de soins, soignants par synonyme', () {
    expect(ecrans('soin'), containsAll(['m2-salle-soins', 'm3-soins', 'm14-soignants']));
    expect(ecrans('infirmier'), contains('m14-soignants'));
  });

  test('facturation de fin de prise en charge : consultation, urgences, ambulatoire', () {
    for (final q in ['facturer', 'facturation urgences', 'fin de prise en charge']) {
      expect(ecrans(q), containsAll(['m2-consultations', 'm2-dossiers-consultation', 'm2-salle-soins']), reason: q);
    }
  });

  test('synonymes : docteur, sonore, momo, sauvegarde', () {
    expect(ecrans('docteur'), contains('m14-soignants'));
    expect(ecrans('médecin'), contains('m14-soignants'));
    expect(ecrans('sonore'), contains('cfg-sonorisation'));
    expect(ecrans('momo'), contains('cfg-operateurs-gsm'));
    expect(ecrans('sauvegarde'), contains('cfg-base-portable'));
  });

  test('les écrans récents se trouvent', () {
    const attendu = {
      'sonorisation': 'cfg-sonorisation',
      'soignants': 'm14-soignants',
      'fiches de poste': 'm10-fiches-poste',
      'types de pièces': 'cfg-types-piece',
      'opérateurs GSM': 'cfg-operateurs-gsm',
      'rappels': 'cfg-rappels',
      'règles métier': 'cfg-regles',
      'intégration des documents': 'm12-documents-numerises',
      'export import': 'cfg-base-portable',
      'chambres lits': 'm3-chambres',
      'consultations': 'm2-consultations',
    };
    for (final e in attendu.entries) {
      expect(ecrans(e.key), contains(e.value), reason: e.key);
    }
  });

  test('aucune coupure : tous les écrans qui correspondent sont rendus (plus de douze)', () {
    final r = cherche('de').firstWhere((g) => g.groupe == 'Écrans').resultats;
    expect(r.length, greaterThan(12));
    expect(r.map((x) => x.ecran).toSet().length, r.length, reason: 'pas de doublon');
    // Les fiches : plus de cinq par groupe quand il y en a plus de cinq.
    final grands = [for (final q in ['an', 'er', 'on', 'ma']) ...cherche(q).where((g) => g.groupe != 'Écrans' && g.resultats.length > 5)];
    expect(grands, isNotEmpty);
  });

  test('les écrans trouvés par le titre passent avant ceux trouvés par synonyme', () {
    final r = cherche('urgence').firstWhere((g) => g.groupe == 'Écrans').resultats.map((x) => x.ecran).toList();
    expect(r.indexOf('m4-soins-curatifs'), lessThan(r.indexOf('m2-salle-soins')), reason: 'titre avant mots-clés');
  });

  test('droits : un écran fermé au rôle ne s\'affiche jamais, quelle que soit la requête ou le synonyme', () {
    var sansM14 = 0;
    for (final role in ['admin', 'stock', 'direction', 'caisse', 'medecin', 'laboratoire', 'comptable', 'reception', 'aide_soignante']) {
      for (final q in ['soignant', 'urgence', 'soin', 'facturer', 'sonorisation', 'docteur']) {
        for (final g in cherche(q, role)) {
          for (final r in g.resultats) {
            expect(ecranOuvertAuRole(nav, role, r.ecran), isTrue, reason: '$role « $q » : ${r.ecran}');
          }
        }
      }
      if (!ecranOuvertAuRole(nav, role, 'm14-soignants')) {
        sansM14++;
        expect(ecrans('soignant', role), isNot(contains('m14-soignants')), reason: role);
        expect(cherche('soignant', role).any((g) => g.groupe.startsWith('Prescripteurs')), isFalse, reason: role);
      }
    }
    expect(sansM14, greaterThan(0), reason: 'au moins un rôle ne voit pas les soignants');
  });

  test('« numérotation », « série », « fiscalité » trouvent les Paramètres fiscaux (cfg-fiscalite)', () {
    for (final q in ['numérotation', 'numerotation des pièces', 'série', 'fiscalité', 'IFU', 'RCCM']) {
      expect(ecrans(q), contains('cfg-fiscalite'), reason: q);
    }
  });

  test('« goutte » et « goutte épaisse » trouvent l’analyse GE-DP / frottis sanguin', () {
    for (final q in ['goutte', 'goutte épaisse']) {
      final libelles = [for (final g in cherche(q)) for (final r in g.resultats) r.label.toUpperCase()];
      expect(libelles.any((l) => l.contains('FROTTIS SANGUIN')), isTrue, reason: q);
    }
  });

  test('une phrase complète : les mots vides sont ignorés, la correspondance se fait sur les mots restants', () {
    expect(requeteSansMotsVides('Ouvrir un dossier patient'), 'dossier patient');
    expect(requeteSansMotsVides('Nouveau patient'), 'patient');
    expect(requeteSansMotsVides('liste d’un patient'), 'liste patient');
    expect(requeteSansMotsVides('le la de'), 'le la de', reason: 'une requête de mots vides seuls est gardée');
    for (final q in ['Ouvrir un dossier patient', 'Nouveau patient']) {
      expect(ecrans(q), contains('m1-patients'), reason: q);
    }
  });

  test('la table de synonymes : racines distinctes, mots-clés d\'écrans existants', () {
    final racines = synonymesRecherche.keys.map(racineRecherche).toList();
    expect(racines.toSet().length, racines.length, reason: 'deux clés ne partagent pas une racine');
    for (final id in motsClesEcrans.keys) {
      expect(nav.manifeste.ecran(id), isNotNull, reason: id);
    }
    expect(racineRecherche('soignantes'), 'soign');
    expect(racineRecherche('facturation'), racineRecherche('facturer'));
    expect(racineRecherche('agent'), 'agent');
    expect(variantesParSynonymes('soignant'), contains('medecin'));
    expect(variantesParSynonymes('zzzz'), isEmpty);
  });
}
