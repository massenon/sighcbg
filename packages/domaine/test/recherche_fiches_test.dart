import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:test/test.dart';

/// La recherche des fiches (Direction, 23/11/2026) : indexation des neuf types, rang, filtre de type, filtre par droit (RG-13).
void main() {
  EntreeRecherche e(TypeFiche t, String id, String libelle, List<String> champs, [String ecran = 'x-fiche']) =>
      EntreeRecherche(type: t, id: id, libelle: libelle, sousTitre: '', champs: champs, ecran: ecran);

  final entrees = [
    e(TypeFiche.patient, 'P1', 'DUPONT Jean', ['CBG/1/26'], 'm1-patient-profil'),
    e(TypeFiche.patient, 'P2', 'Jean DUPONTEL', ['CBG/2/26'], 'm1-patient-profil'),
    e(TypeFiche.fournisseur, 'F1', 'Grossiste Pharma Borgou', ['GPB'], 'm7-fournisseur-fiche'),
    e(TypeFiche.facture, 'FAC1', 'FN-2026-00001', ['DUPONT Jean', 'CBG/1/26'], 'm8-facture-fiche'),
    e(TypeFiche.piece, 'PCE1', 'CMA 001/001/CBG/DG/DE/2026', ['Certificat médical d’aptitude'], 'm1-piece-fiche'),
    e(TypeFiche.resultat, 'D1', 'LAB-00001', ['CREATININE', 'DUPONT Jean'], 'm5-resultat-fiche'),
    e(TypeFiche.produit, 'PRD1', 'Paracétamol 500 mg', ['MED-001'], 'm6-produit-fiche'),
  ];
  bool tout(String _) => true;

  test('le filtre de type : « Patients : dupont » ne cherche que les patients', () {
    final r = RechercheFiches.analyser('Patients : dupont');
    expect(r.filtre, TypeFiche.patient);
    expect(r.terme, 'dupont');
    expect(RechercheFiches.analyser('Dr : dupont').filtre, isNull);
    expect(RechercheFiches.analyser('Fournisseurs: gpb').filtre, TypeFiche.fournisseur);
    expect(RechercheFiches.analyser('certificat : cma').filtre, TypeFiche.piece);
    final g = RechercheFiches.chercher(entrees, 'Patients : dupont', autorise: tout, max: 5);
    expect(g.map((x) => x.type), [TypeFiche.patient]);
  });

  test('le rang : identique, commence par, début de mot, contient', () {
    expect(RechercheFiches.rangDe(entrees[2], 'gpb'), 0);
    expect(RechercheFiches.rangDe(entrees[2], 'gross'), 1);
    expect(RechercheFiches.rangDe(entrees[2], 'borgou'), 2);
    expect(RechercheFiches.rangDe(entrees[2], 'sist'), 3);
    expect(RechercheFiches.rangDe(entrees[2], 'zzz'), isNull);
    // singulier / pluriel, accents, casse
    expect(RechercheFiches.rangDe(entrees[6], 'PARACETAMOLS'), isNotNull);
    // plusieurs mots répartis entre libellé et champs
    expect(RechercheFiches.rangDe(entrees[3], 'fn-2026 dupont'), isNotNull);
  });

  test('le meilleur rang d\'abord : « DUPONT Jean » avant « Jean DUPONTEL »', () {
    final g = RechercheFiches.chercher(entrees, 'dupont', autorise: tout, max: 5);
    final patients = g.firstWhere((x) => x.type == TypeFiche.patient).resultats;
    expect(patients.first.entree.id, 'P1');
    expect(patients.map((r) => r.rang), [1, 2]);
  });

  test('chaque type est indexé et retrouvé par son numéro ou sa référence', () {
    expect(RechercheFiches.chercher(entrees, 'FN-2026-00001', autorise: tout, max: 5).single.type, TypeFiche.facture);
    expect(RechercheFiches.chercher(entrees, 'CMA 001', autorise: tout, max: 5).single.type, TypeFiche.piece);
    expect(RechercheFiches.chercher(entrees, 'LAB-00001', autorise: tout, max: 5).single.type, TypeFiche.resultat);
    expect(RechercheFiches.chercher(entrees, 'MED-001', autorise: tout, max: 5).single.type, TypeFiche.produit);
    expect(RechercheFiches.chercher(entrees, 'GPB', autorise: tout, max: 5).single.type, TypeFiche.fournisseur);
  });

  test('RG-13 : une entrée dont l\'écran de fiche n\'est pas ouvert au rôle n\'est jamais proposée', () {
    bool sansFacture(String ecran) => ecran != 'm8-facture-fiche' && ecran != 'm5-resultat-fiche';
    final g = RechercheFiches.chercher(entrees, 'dupont', autorise: sansFacture, max: 5);
    expect(g.map((x) => x.type), [TypeFiche.patient]);
    expect(RechercheFiches.chercher(entrees, 'LAB-00001', autorise: sansFacture, max: 5), isEmpty);
  });

  test('moins de deux caractères : rien ; les groupes se classent par leur meilleur rang', () {
    expect(RechercheFiches.chercher(entrees, 'd', autorise: tout, max: 5), isEmpty);
    final g = RechercheFiches.chercher(entrees, 'dupont', autorise: tout, max: 5);
    expect(g.first.type, TypeFiche.patient);
    expect(g.map((x) => x.type).toSet(), {TypeFiche.patient, TypeFiche.facture, TypeFiche.resultat});
  });

  test('chaque préfixe proposé par les puces est reconnu comme filtre de son propre type', () {
    for (final t in TypeFiche.values) {
      final r = RechercheFiches.analyser('${t.prefixe} : x');
      expect(r.filtre, t, reason: t.prefixe);
    }
  });

  test('correspondTolerant : pluriel, accents, plusieurs mots', () {
    expect(RechercheFiches.correspondTolerant('Fournisseurs', 'fournisseur'), isTrue);
    expect(RechercheFiches.correspondTolerant('Prescripteurs & exécutants de soins', 'executant soins'), isTrue);
    expect(RechercheFiches.correspondTolerant('Bons de commande', 'fournisseur'), isFalse);
    expect(RechercheFiches.correspondTolerant('x', '  '), isFalse);
  });
}
