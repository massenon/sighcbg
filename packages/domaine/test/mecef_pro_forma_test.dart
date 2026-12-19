// Règle du 10/12/2026 : « Tant que le MECeF ou le boîtier n'est pas actif, toutes les factures émises sont des PRO-FORMA, et leur titre aussi. »
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

Map<String, Object?> piece({String? statut, String? numero, bool proforma = false, bool simple = false}) => {
      'id': 'F1',
      'numero': 'FN-2026-00001',
      'montantTTC': 5000,
      'partPatient': 5000,
      'montantPaye': 5000,
      if (statut != null) 'statutMecef': statut,
      if (numero != null) 'numeroMecef': numero,
      if (proforma) 'proforma': true,
      if (simple) 'factureSimple': true,
    };

void main() {
  group('nature imprimée d’une pièce de caisse', () {
    test('MECeF en service et pièce certifiée : facture normalisée', () {
      final f = piece(statut: 'valide', numero: 'CODE-1');
      expect(natureFactureImprimee(f, mecefEnService: true), NatureFactureImprimee.normalisee);
      expect(titreFactureImprimee(natureFactureImprimee(f, mecefEnService: true)), 'Facture normalisée');
      expect(factureImprimeeProForma(f, mecefEnService: true), isFalse);
      expect(mentionFactureImprimee(f, mecefEnService: true), mentionFactureNormalisee);
    });

    test('module MECeF fermé (P0-5) : même une pièce certifiée s’imprime pro-forma', () {
      final f = piece(statut: 'valide', numero: 'CODE-1');
      expect(natureFactureImprimee(f, mecefEnService: false), NatureFactureImprimee.proFormaNonNormalisee);
      expect(raisonNonNormalisee(f, mecefEnService: false), contains('module MECeF n’est pas en service'));
    });

    test('pièce émise MECeF fermé (aucun statut) : pro-forma', () {
      final f = piece();
      expect(natureFactureImprimee(f, mecefEnService: false), NatureFactureImprimee.proFormaNonNormalisee);
      expect(titreFactureImprimee(NatureFactureImprimee.proFormaNonNormalisee), 'Facture pro-forma');
    });

    for (final (statut, raison) in [
      ('en_attente', 'boîtier MECeF ou l’e-MECeF n’est pas actif'),
      ('rejete', 'refusée'),
      ('expiree', 'expiré'),
      ('a_verifier', 'à vérifier'),
    ]) {
      test('boîtier non relié ou non activé — état « $statut » : pro-forma, la raison est dite', () {
        final f = piece(statut: statut);
        expect(factureImprimeeProForma(f, mecefEnService: true), isTrue);
        final mention = mentionFactureImprimee(f, mecefEnService: true);
        expect(mention, startsWith('FACTURE PRO-FORMA'));
        expect(mention, contains('n’est pas une facture normalisée'));
        expect(mention, contains(raison));
        expect(mentionCourteProForma(f, mecefEnService: true), contains('n’est pas une facture normalisée'));
      });
    }

    test('état « valide » sans numéro : jamais normalisée (rien n’est fabriqué)', () {
      expect(factureImprimeeProForma(piece(statut: 'valide'), mecefEnService: true), isTrue);
    });

    test('facture simple : jamais normalisée, donc pro-forma', () {
      expect(natureFactureImprimee(piece(statut: 'valide', numero: 'X', simple: true), mecefEnService: true), NatureFactureImprimee.proFormaNonNormalisee);
    });

    test('pro-forma devis : reste une estimation', () {
      final f = piece(proforma: true);
      expect(natureFactureImprimee(f, mecefEnService: true), NatureFactureImprimee.proFormaDevis);
      expect(mentionFactureImprimee(f, mecefEnService: true), mentionFactureProFormaDevis);
    });

    test('bon de prise en charge du personnel : ni facture ni pro-forma (non fiscalisé, 06/12/2026)', () {
      final f = {'id': 'B1', 'priseEnChargePersonnel': true, 'montantPaye': 0, 'partAssurance': 0, 'partPatient': 0, 'montantTTC': 3000};
      expect(natureFactureImprimee(f, mecefEnService: true), NatureFactureImprimee.bonPersonnel);
      expect(factureImprimeeProForma(f, mecefEnService: true), isFalse);
    });
  });

  group('le ticket de caisse suit la règle', () {
    EntreeTicket ticket({bool proforma = false, String? mention}) => EntreeTicket(
        operateur: 'Caissier',
        numero: 'FN-2026-00001',
        date: DateTime(2026, 12, 10),
        total: 5000,
        partPatient: 5000,
        proforma: proforma,
        mentionProForma: mention,
        lignes: const [LigneArticle(designation: 'Consultation', quantite: 1, prixUnitaire: 5000, montant: 5000)]);

    test('MECeF actif : « FACTURE »', () {
      final l = lignesTicketCaisse(ticket()).map((x) => x.brut).toList();
      expect(l, contains('FACTURE'));
      expect(l, isNot(contains('FACTURE PRO-FORMA')));
    });

    test('MECeF inactif : « FACTURE PRO-FORMA » et la mention', () {
      final l = lignesTicketCaisse(ticket(proforma: true, mention: 'Ce document n’est pas une facture normalisée (x).')).map((x) => x.brut).toList();
      expect(l, contains('FACTURE PRO-FORMA'));
      expect(l, isNot(contains('FACTURE')));
      expect(l.join('|'), contains('n’est pas une facture normalisée'));
    });
  });
}
