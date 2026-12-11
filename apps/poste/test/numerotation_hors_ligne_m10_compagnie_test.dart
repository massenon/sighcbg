import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/core/plages_codes.dart';
import 'package:sigh_poste/donnees/facture_compagnie_poste.dart' show numeroFactureCompagnie;
import 'package:sigh_poste/donnees/magasin.dart';

typedef M = Map<String, Object?>;

/// RACCORD DU 07/12/2026 : les bons de prise en charge du personnel (M10, non fiscalisés) et les factures à la compagnie (non normalisées) se numérotent HORS LIGNE
/// sans doublon, par le mécanisme des bons de besoins et des commandes : chaque poste tire dans la PLAGE que la mère lui a réservée (carnet par série et par année),
/// et deux plages ne se chevauchent jamais (refus nommé chez la mère).
void main() {
  tearDown(Numerotation.reinitialiser);

  /// Une mère simulée qui alloue les plages comme `allouerPlage` (sync_dart) : un compteur par carnet et par année, contrôle de chevauchement du domaine.
  final attribuees = <PlageNumeros>[];
  Future<(int, int)> Function(String nom, int taille, int minimum, {int? annee}) mere(String appareil) => (nom, taille, minimum, {annee}) async {
        var debut = debutProchainePlage(attribuees, nom: nom, annee: annee);
        if (minimum > debut) debut = minimum;
        final fin = debut + taille - 1;
        final refus = refusChevauchementPlage(attribuees, nom: nom, annee: annee, debut: debut, fin: fin);
        if (refus != null) throw StateError(refus.code);
        attribuees.add(PlageNumeros(nom: nom, debut: debut, fin: fin, annee: annee, appareil: appareil));
        return (debut, fin);
      };

  Magasin poste() => Magasin({PlagesCodes.collection: <M>[], colBonsPersonnel: <M>[], 'facturesMere': <M>[]});

  test('deux postes hors ligne émettent en même temps des bons M10 et des factures à la compagnie : aucun numéro en double', () async {
    attribuees.clear();
    final jour = DateTime(2026, 12, 7, 10);
    final a = poste(), b = poste();
    // En ligne : chaque poste reçoit sa plage pour chaque carnet.
    PlagesNumeros.de(a).obtenir = mere('POSTE-A');
    PlagesNumeros.de(b).obtenir = mere('POSTE-B');
    for (final m in [a, b]) {
      await PlagesNumeros.de(m).recharger(colBonsPersonnel, apSerieBons, () => m.collection(colBonsPersonnel).toutes, date: jour);
      await PlagesNumeros.de(m).recharger('facturesMere', 'assurances.factures-meres', () => m.collection('facturesMere').toutes, date: jour);
    }
    // Hors ligne : la mère ne répond plus.
    for (final m in [a, b]) {
      PlagesNumeros.de(m).obtenir = (nom, taille, minimum, {annee}) async => throw StateError('hors ligne');
    }
    final bons = <String>[], factures = <String>[];
    // Les deux postes émettent en alternance, chacun voyant seulement SES pièces (aucune synchronisation entre eux).
    for (var i = 0; i < 12; i++) {
      for (final m in [a, b]) {
        final n = PlagesNumeros.de(m).reference(colBonsPersonnel, apSerieBons, m.collection(colBonsPersonnel).toutes, date: jour);
        m.collection(colBonsPersonnel).ajouterSansJournal({'id': 'BON-${bons.length}', 'numero': n});
        bons.add(n);
        final f = numeroFactureCompagnie(m, jour);
        m.collection('facturesMere').ajouterSansJournal({'id': 'FM-${factures.length}', 'numero': f});
        factures.add(f);
      }
    }
    expect(bons.toSet(), hasLength(bons.length), reason: 'aucun bon M10 en double entre les deux postes');
    expect(factures.toSet(), hasLength(factures.length), reason: 'aucune facture à la compagnie en double entre les deux postes');
    expect(bons.where((n) => n.contains('PROV')), isEmpty, reason: 'la plage suffit : de vrais numéros de la série');
    expect(bons.first, startsWith('PEC-M10-2026-'));
    expect(factures.first, startsWith('FM-2026-'));
    // Avec la règle historique (plus grand rang + 1, chacun sur ses seules pièces), les deux postes auraient produit le même premier numéro.
    expect(numeroSuivant(apSerieBons, date: jour, existants: const []), numeroSuivant(apSerieBons, date: jour, existants: const []));
  });

  test('plage épuisée hors ligne : une référence provisoire, jamais un numéro de série inventé ; poste autonome : la règle historique', () {
    final jour = DateTime(2026, 12, 7, 10);
    final m = poste();
    PlagesNumeros.de(m).obtenir = (nom, taille, minimum, {annee}) async => throw StateError('hors ligne');
    expect(numeroFactureCompagnie(m, jour), contains('PROV'));
    final autonome = Magasin({PlagesCodes.collection: <M>[], 'facturesMere': <M>[
      {'id': 'F1', 'numero': 'FM-2026-0004'}
    ]});
    expect(numeroFactureCompagnie(autonome, jour), 'FM-2026-0005');
  });

  test('références PROVISOIRES : l’identifiant du poste y figure ; deux postes hors ligne, plages épuisées, au même instant, ne produisent jamais la même', () {
    final jour = DateTime(2026, 12, 7, 10);
    final a = poste()..etiquettePoste = 'PF1';
    final b = poste()..etiquettePoste = 'PF2';
    for (final m in [a, b]) {
      PlagesNumeros.de(m).obtenir = (nom, taille, minimum, {annee}) async => throw StateError('hors ligne');
    }
    final instant = DateTime(2026, 12, 7, 10, 0, 0, 123);
    expect(PlagesNumeros.de(a).suffixeProvisoire(instant), isNot(PlagesNumeros.de(b).suffixeProvisoire(instant)), reason: 'même milliseconde, deux postes');
    final refs = <String>[];
    for (var i = 0; i < 20; i++) {
      for (final m in [a, b]) {
        refs.add(PlagesNumeros.de(m).reference(colBonsPersonnel, apSerieBons, const [], date: jour));
        refs.add(numeroFactureCompagnie(m, jour));
      }
    }
    expect(refs.every((r) => r.contains('PROV-')), isTrue);
    expect(refs.toSet(), hasLength(refs.length), reason: 'aucune référence provisoire en double');
    expect(refs.where((r) => r.contains('PROV-PF1-')), hasLength(40));
    expect(refs.where((r) => r.contains('PROV-PF2-')), hasLength(40));
  });
}
