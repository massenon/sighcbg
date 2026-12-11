import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/certificats_poste.dart';
import 'package:sigh_poste/donnees/chambres_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/tarifs_poste.dart';
import 'package:sigh_poste/modules/m2/cs_tarifs_consultation.dart';

/// Les chambres et les lits sont des DONNÉES (plan d'origine semé, puis ajouter / modifier / archiver) ; les treize certificats de la Direction naissent avec un prix proposé et modifiable ;
/// chaque type de consultation sans prix reçoit un prix proposé (Direction, 01/12/2026).
Magasin neuf() => Magasin.depuisDossier(Magasin.collectionsDuJeu, 'assets/donnees/jeu');

void main() {
  group('chambres et lits', () {
    test('un poste neuf sème le plan d’origine (12 chambres, 19 lits) et le pose au domaine', () {
      final m = neuf();
      ChambresPoste.assurer(m);
      expect(m.collection(ChambresPoste.colChambres).actives.length, 12);
      expect(m.collection(ChambresPoste.colLits).actives.length, 19);
      expect(hosChambres.length, 12);
      expect(hosTousLits().length, 19);
    });

    test('créer une chambre ajoute ses lits au plan ; un code déjà pris est refusé', () {
      final m = neuf();
      ChambresPoste.assurer(m);
      expect(ChambresPoste.creerChambre(m, code: 'E1', aile: 'Aile E — Pédiatrie', type: 'standard', lits: 3), isNull);
      expect(hosChambres.length, 13);
      expect(hosTousLits().length, 22);
      expect(hosChambres.last.lits, ['E1 LIT1', 'E1 LIT2', 'E1 LIT3']);
      expect(ChambresPoste.creerChambre(m, code: 'e1', aile: 'x', type: 'vip', lits: 1), contains('existe déjà'));
      expect(ChambresPoste.creerChambre(m, code: ' ', aile: 'x', type: 'vip', lits: 1), contains('obligatoire'));
      expect(ChambresPoste.creerChambre(m, code: 'E2', aile: 'x', type: 'vip', lits: 0), contains('1 à 20'));
    });

    test('ajouter un lit prend le numéro suivant ; modifier la chambre change sa catégorie sans toucher au code', () {
      final m = neuf();
      ChambresPoste.assurer(m);
      expect(ChambresPoste.ajouterLit(m, 'C1'), 'C1 LIT2');
      expect(hosTousLits().length, 20);
      ChambresPoste.modifierChambre(m, 'C1', aile: 'Aile C — Suites', type: 'vvip');
      final c1 = hosChambres.firstWhere((c) => c.code == 'C1');
      expect(c1.type, 'vvip');
      expect(c1.aile, 'Aile C — Suites');
      expect(c1.lits.length, 2);
    });

    test('un lit occupé ne s’archive pas, une chambre dont un lit est occupé non plus ; libérés, ils s’archivent et le plan suit', () {
      final m = neuf();
      ChambresPoste.assurer(m);
      m.collection('admissions').remplacerContenu(const []);
      m.collection('admissions').ajouterSansJournal({'id': 'ADM1', 'statut': 'en_cours', 'lit': 'A1 LIT1', 'patient': 'Patient Essai', 'typeChambre': 'standard'});
      expect(ChambresPoste.archiverLit(m, 'A1 LIT1'), contains('occupé'));
      expect(ChambresPoste.archiverChambre(m, 'A1'), contains('occupé'));
      expect(hosTousLits().length, 19);
      m.collection('admissions').mettreAJour('ADM1', {'statut': 'terminee'});
      expect(ChambresPoste.archiverLit(m, 'A1 LIT1'), isNull);
      expect(hosTousLits().length, 18);
      expect(ChambresPoste.archiverChambre(m, 'A1'), isNull);
      expect(hosChambres.any((c) => c.code == 'A1'), isFalse);
      expect(hosTousLits().length, 17);
      // Un code archivé ne se réattribue pas.
      expect(ChambresPoste.creerChambre(m, code: 'A1', aile: 'x', type: 'standard', lits: 1), contains('existe déjà'));
    });

    test('un autre poste neuf repart du plan d’origine (aucune fuite entre postes)', () {
      final m = neuf();
      ChambresPoste.assurer(m);
      expect(hosChambres.length, 12);
    });
  });

  group('certificats proposés', () {
    test('treize types, sigles distincts, chacun avec une prestation CERTIFICAT au prix proposé, provisoire et modifiable', () {
      final m = neuf();
      expect(m.collection('typesPiece').toutes, isEmpty, reason: 'le jeu livré n’en porte aucun');
      final n = CertificatsPoste.amorcer(m, horloge: () => DateTime(2026, 12, 1, 9));
      expect(n, 13);
      final types = m.collection('typesPiece').actives;
      expect(types.length, 13);
      expect({for (final t in types) '${t['sigle']}'}.length, 13, reason: 'aucune collision de sigle');
      final h = TarifsPoste.lire(m);
      for (final t in types) {
        final p = h.parCode['${t['tarifCode']}'];
        expect(p, isNotNull, reason: '${t['libelle']}');
        expect(p!['famille'], 'CERTIFICAT');
        final v = h.versionsDe('${t['tarifCode']}');
        expect(v.length, 1);
        expect(v.first['prixNonAssure'], 5000);
        // 02/12/2026 : prix de départ VALIDÉ (plus provisoire), prix assuré = prix non assuré, couverture SOS seule (comme CERT-APT-2), type validé ; tout reste modifiable.
        expect(v.first['provisoire'], isNull);
        expect(v.first['statut'], 'valide');
        expect(v.first['decidePar'], 'Direction');
        expect(v.first['etatAssure'], 'montant');
        expect(v.first['prixAssure'], 5000);
        expect(p['assurable'], 'sos');
        expect(t.containsKey('aValider'), isFalse);
        expect(t.containsKey('motifAValider'), isFalse);
      }
      expect(types.map((t) => t['libelle']), containsAll(['Attestation de grossesse', 'Certificat médical prénuptial', 'Certificat médical de décès']));
    });

    test('rejouable : ne touche jamais une liste que la clinique a déjà composée, archivée comprise', () {
      final m = neuf();
      CertificatsPoste.amorcer(m, horloge: () => DateTime(2026, 12, 1));
      expect(CertificatsPoste.amorcer(m, horloge: () => DateTime(2026, 12, 2)), 0);
      expect(m.collection('typesPiece').actives.length, 13);
      final m2 = neuf();
      m2.collection('typesPiece').ajouterSansJournal({'id': 'TPC-X', 'statut': 'archive', 'sigle': 'X', 'libelle': 'Ancien', 'direction': 'DA'});
      expect(CertificatsPoste.amorcer(m2, horloge: () => DateTime(2026, 12, 1)), 0);
    });
  });

  group('certificats : migration du provisoire', () {
    test('un poste déjà amorcé en « Provisoire » est validé une fois ; une prestation retouchée reste intacte ; rejouable', () {
      final m = neuf();
      m.collection('typesPiece').remplacerContenu(const []);
      CertificatsPoste.amorcer(m, horloge: () => DateTime(2026, 12, 1, 9));
      final vers = m.collection('versionsTarif');
      // L'état d'avant la validation : version unique, proposition, provisoire, assuré « unique » (les versions du jeu de ces deux codes sont écartées pour fixer le cas).
      vers.remplacerContenu([for (final v in vers.toutes) if (v['code'] != 'CERT-ATG' && v['code'] != 'CERT-CMV') v]);
      Map<String, Object?> propo(String code, int n, {bool provisoire = true}) => {
            'id': '$code@2026-12-01@$n', 'code': code, 'version': n, 'prixNonAssure': 5000, 'prixAssure': 5000, 'etatAssure': provisoire ? 'unique' : 'montant',
            'origine': 'proposition', 'statut': 'valide', 'dateEffet': '2026-12-01', if (provisoire) 'provisoire': true,
          };
      vers.ajouterSansJournal(propo('CERT-ATG', 1));
      vers.ajouterSansJournal(propo('CERT-CMV', 1));
      vers.ajouterSansJournal({...propo('CERT-CMV', 2, provisoire: false), 'prixNonAssure': 7000, 'prixAssure': 7000, 'dateEffet': '2026-12-02'});
      final valides = CertificatsPoste.validerPropositionsProvisoires(m, horloge: () => DateTime(2026, 12, 3));
      expect(valides, ['CERT-ATG']);
      final v = vers.parId('CERT-ATG@2026-12-01@1')!;
      expect(v['provisoire'], false);
      expect(v['etatAssure'], 'montant');
      expect(v['prixAssure'], v['prixNonAssure']);
      expect(vers.parId('CERT-CMV@2026-12-01@1')!['provisoire'], true, reason: 'prestation retouchée : jamais touchée');
      expect(CertificatsPoste.validerPropositionsProvisoires(m, horloge: () => DateTime(2026, 12, 3)), isEmpty, reason: 'rejouable');
    });
  });

  group('consultations : prix proposé', () {
    test('chaque type de consultation sans prix reçoit le prix proposé ; une version existante n’est jamais touchée', () {
      final m = neuf();
      m.collection(tarCollectionTarifs).ajouterSansJournal({'id': 'CONS-A', 'code': 'CONS-A', 'libelle': 'Consultation A', 'famille': 'CONSULTATION', 'statut': 'actif'});
      m.collection(tarCollectionTarifs).ajouterSansJournal({'id': 'CONS-B', 'code': 'CONS-B', 'libelle': 'Consultation B', 'famille': 'CONSULTATION', 'statut': 'actif'});
      m.collection(tarCollectionVersions).ajouterSansJournal({
        'id': 'CONS-B@2026-01-01@1', 'code': 'CONS-B', 'version': 1, 'prixNonAssure': 12000, 'etatAssure': 'unique', 'statut': 'valide', 'dateEffet': '2026-01-01'
      });
      final tarifes = proposerPrixConsultations(m, horloge: () => DateTime(2026, 12, 1, 9));
      expect(tarifes, contains('CONS-A'));
      expect(tarifes, isNot(contains('CONS-B')), reason: 'déjà tarifée');
      final h = TarifsPoste.lire(m);
      final va = h.versionsDe('CONS-A').single;
      expect(va['prixNonAssure'], 5000);
      expect(va['etatAssure'], 'montant');
      expect(va['prixAssure'], 5000);
      expect(va['provisoire'], isNot(true), reason: 'prix validé, plus provisoire');
      expect(va['decidePar'], 'Direction');
      expect(h.versionsDe('CONS-B').single['prixNonAssure'], 12000);
      expect(proposerPrixConsultations(m, horloge: () => DateTime(2026, 12, 2)), isEmpty, reason: 'rejouable');
    });

    test('migration : la proposition provisoire jamais retouchée est validée ; une autre famille ou une version modifiée ne l’est pas', () {
      final m = neuf();
      final t = m.collection(tarCollectionTarifs);
      t.ajouterSansJournal({'id': 'CONS-A', 'code': 'CONS-A', 'libelle': 'A', 'famille': 'CONSULTATION', 'statut': 'actif'});
      t.ajouterSansJournal({'id': 'CONS-M', 'code': 'CONS-M', 'libelle': 'M', 'famille': 'CONSULTATION', 'statut': 'actif'});
      t.ajouterSansJournal({'id': 'ACTE-X', 'code': 'ACTE-X', 'libelle': 'X', 'famille': 'ACTE', 'statut': 'actif'});
      Map<String, Object?> prov(String code, {int version = 1}) => {
            'id': '$code@2026-12-01@$version', 'code': code, 'version': version, 'prixNonAssure': 5000, 'etatAssure': 'unique', 'origine': 'proposition',
            'statut': 'valide', 'dateEffet': '2026-12-01', 'provisoire': true, 'decidePar': 'Direction'
          };
      final v = m.collection(tarCollectionVersions);
      v.ajouterSansJournal(prov('CONS-A'));
      v.ajouterSansJournal(prov('ACTE-X'));
      v.ajouterSansJournal(prov('CONS-M'));
      v.ajouterSansJournal({...prov('CONS-M', version: 2), 'origine': 'decision', 'prixNonAssure': 7000, 'dateEffet': '2026-12-02'});
      proposerPrixConsultations(m, horloge: () => DateTime(2026, 12, 3));
      Map<String, Object?> de(String id) => v.toutes.firstWhere((f) => f['id'] == id);
      expect(de('CONS-A@2026-12-01@1')['provisoire'], false);
      expect(de('CONS-A@2026-12-01@1')['etatAssure'], 'montant');
      expect(de('CONS-A@2026-12-01@1')['prixAssure'], 5000);
      expect(de('ACTE-X@2026-12-01@1')['provisoire'], true, reason: 'autre famille : intouchée');
      expect(de('CONS-M@2026-12-01@1')['provisoire'], true, reason: 'la clinique a déjà décidé une nouvelle version');
      proposerPrixConsultations(m, horloge: () => DateTime(2026, 12, 4));
      expect(de('CONS-A@2026-12-01@1')['provisoire'], false, reason: 'rejouable');
    });
  });
}
