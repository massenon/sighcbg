// Les axes de lecture du registre des factures (Direction, 06/12/2026) : service d'une ligne, caissier d'un versement, type de vente, statuts, filtre combiné et totaux.
import 'dart:convert';
import 'dart:io';

import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

typedef F = Map<String, Object?>;

void main() {
  final v = jsonDecode(File('test/vecteurs/axes_facture.json').readAsStringSync()) as Map<String, dynamic>;
  List<F> liste(Object? l) => [for (final x in (l as List? ?? const [])) (x as Map).cast<String, Object?>()];
  final r = v['referentiels'] as Map<String, dynamic>;
  final lecteur = LecteurFactures(ReferentielsFactures(
      actes: liste(r['actes']),
      naturesFacture: liste(r['naturesFacture']),
      consultations: liste(r['consultations']),
      admissions: liste(r['admissions']),
      versements: liste(r['versements']),
      sessionsCaisse: liste(r['sessionsCaisse'])));

  group('le service d’une ligne se dérive des référentiels, jamais d’une liste écrite', () {
    for (final c in liste(v['services'])) {
      test('${c['nom']}', () {
        expect(lecteur.serviceDeLigne((c['ligne'] as Map).cast(), facture: (c['facture'] as Map).cast()), c['attendu']);
      });
    }

    test('sans aucun référentiel, une ligne d’acte reste « non renseignée »', () {
      final nu = LecteurFactures(const ReferentielsFactures());
      expect(nu.serviceDeLigne({'categorie': 'soin', 'designation': 'Pansement simple'}), '');
      expect(nu.servicesDeFacture({'lignes': [{'categorie': 'soin'}, {'categorie': 'analyse'}]}), [cleAxeNonRenseigne, 'Laboratoire']);
    });

    test('à l’émission, le service se pose sur chaque ligne sans toucher au champ que lit la cascade de prise en charge', () {
      final f = lecteur.avecServiceDesLignes({
        'type': 'Consultation',
        'lignes': [
          {'id': 'L1', 'acteCode': 'MG01', 'categorie': 'consultation'},
          {'id': 'L2', 'categorie': 'analyse'},
          {'id': 'L3', 'categorie': 'autre'},
          {'id': 'L4', 'categorie': 'soin', champServiceLigne: 'Déjà posé'},
        ]
      });
      final l = liste(f['lignes']);
      expect([for (final x in l) x[champServiceLigne]], ['Médecine générale', 'Laboratoire', null, 'Déjà posé']);
      expect(l.every((x) => !x.containsKey('service') && !x.containsKey('secteur')), isTrue);
    });
  });

  group('le caissier d’une facture se lit sur ses versements, jamais deviné', () {
    for (final c in liste(v['caissiers'])) {
      test('${c['nom']}', () {
        expect(lecteur.caissiersDeFacture((c['facture'] as Map).cast()), c['attendu']);
      });
    }
  });

  group('type de vente, statut du règlement, statut fiscal', () {
    for (final c in liste(v['axes'])) {
      test('${c['nom']}', () {
        final f = (c['facture'] as Map).cast<String, Object?>();
        expect([typeVenteDeFacture(f), statutReglementDeFacture(f), statutFiscalDeFacture(f)], [c['typeVente'], c['statut'], c['fiscal']]);
      });
    }
  });

  group('le filtre combine ses axes et les totaux se recalculent sur ce qui reste', () {
    final registre = liste(v['registre']);
    for (final c in liste(v['filtres'])) {
      test('${c['nom']}', () {
        final x = (c['filtre'] as Map).cast<String, Object?>();
        String a(String k) => '${x[k] ?? ''}';
        final retenues = lecteur.filtrer(
            registre,
            FiltreFactures(
                du: a('du'),
                au: a('au'),
                patient: a('patient'),
                assureur: a('assureur'),
                typeVente: a('typeVente'),
                statut: a('statut'),
                fiscal: a('fiscal'),
                mode: a('mode'),
                caissier: a('caissier'),
                service: a('service'),
                prestation: a('prestation'),
                nature: a('nature')));
        expect([for (final f in retenues) f['id']], c['attendu']);
        final att = c['totaux'] as Map?;
        if (att != null) {
          final t = totauxFactures(retenues);
          expect({'nombre': t.nombre, 'montantTotal': t.montantTotal, 'partAssureur': t.partAssureur, 'partAssure': t.partAssure, 'encaisse': t.encaisse, 'reste': t.reste},
              {for (final e in att.entries) e.key: e.key == 'nombre' ? e.value : (e.value as num).toDouble()});
        }
      });
    }
  });
}
