import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_poste/donnees/chambres_poste.dart';
import 'package:sigh_poste/donnees/facture_sortie_poste.dart';
import 'package:sigh_poste/donnees/magasin.dart';
import 'package:sigh_poste/donnees/prix_chambre_poste.dart';
import 'package:sigh_poste/donnees/tarifs_poste.dart';
import 'package:sigh_poste/modules/cfg/cfb_livraison.dart';

/// Le prix de la journée d'une chambre (lot du 02/12/2026) : une prestation « journée » par catégorie, une version AJOUTÉE à chaque changement ; la facture de sortie en est le consommateur ;
/// le build sans jeu garde les séjours, les analyses et l'imagerie tarifés.
Magasin jeu() => jeuAvecJournees();

/// Le jeu de CBG ne porte AUCUN prix de journée (rien d'inventé) : les essais posent des prix FICTIFS, par l'écriture réelle du moteur (une version datée par catégorie).
Magasin jeuAvecJournees([DateTime? date]) {
  final m = Magasin.depuisDossier(Magasin.collectionsDuJeu, 'assets/donnees/jeu');
  final jour = date ?? DateTime(2026, 12, 2, 9);
  final moteur = TarifsPoste(m, role: 'admin', auteur: () => 'Direction', fileul: false, peutEditerEcran: true, horloge: () => jour);
  for (final (t, p) in [('standard', 6000), ('vip', 15000), ('vvip', 25000)]) {
    final r = PrixChambrePoste.poserPrix(moteur, m, type: t, prixNonAssure: p, jour: jour);
    if (r != null) throw StateError(r);
  }
  return m;
}
final auj = DateTime(2026, 12, 2, 9);
TarifsPoste moteur(Magasin m) => TarifsPoste(m, role: 'admin', auteur: () => 'Direction', fileul: false, peutEditerEcran: true, horloge: () => auj);

void main() {
  test('les codes de journée suivent l’ordre des catégories (HO01 Standard, HO02 VIP, HO03 VVIP)', () {
    final m = jeu();
    expect(PrixChambrePoste.codeJournee(m, 'standard'), 'HO01');
    expect(PrixChambrePoste.codeJournee(m, 'vip'), 'HO02');
    expect(PrixChambrePoste.codeJournee(m, 'vvip'), 'HO03');
    expect(PrixChambrePoste.codeJournee(m, 'inconnu'), isNull);
  });

  test('un poste sans prestation de journée en ouvre trois, sans prix, rejouable ; jamais de version inventée', () {
    final m = jeu();
    m.collection('tarifs').remplacerContenu([for (final p in m.collection('tarifs').toutes) if (p['famille'] != 'HOSPITALISATION') p]);
    m.collection('versionsTarif').remplacerContenu([for (final v in m.collection('versionsTarif').toutes) if (!'${v['code']}'.startsWith('HO')) v]);
    expect(PrixChambrePoste.assurerJournees(m), ['HO01', 'HO02', 'HO03']);
    expect(PrixChambrePoste.assurerJournees(m), isEmpty);
    expect(TarifsPoste.lire(m).versionsDe('HO02'), isEmpty);
    expect(PrixChambrePoste.prixDuJour(m, 'vip', auj), isNull, reason: 'sans prix : à valider, jamais zéro');
  });

  test('poser un prix AJOUTE une version datée ; la première n’est pas réécrite ; un prix inchangé n’est pas un refus', () {
    final m = jeu();
    final avant = TarifsPoste.lire(m).versionsDe('HO02');
    expect(avant, isNotEmpty);
    expect(PrixChambrePoste.prixDuJour(m, 'vip', auj)!.na, 15000);
    expect(PrixChambrePoste.poserPrix(moteur(m), m, type: 'vip', prixNonAssure: 18000, prixAssure: 16000, jour: auj), isNull);
    final apres = TarifsPoste.lire(m).versionsDe('HO02');
    expect(apres.length, avant.length + 1);
    expect(apres.first['prixNonAssure'], avant.first['prixNonAssure'], reason: 'la version d’origine n’est pas réécrite');
    final p = PrixChambrePoste.prixDuJour(m, 'vip', auj)!;
    expect(p.na, 18000);
    expect(p.pa, 16000);
    expect(PrixChambrePoste.poserPrix(moteur(m), m, type: 'vip', prixNonAssure: 18000, prixAssure: 16000, jour: auj), isNull);
    expect(TarifsPoste.lire(m).versionsDe('HO02').length, avant.length + 1);
  });

  test('créer la journée d’un type sans prestation avec son prix : prestation HOSPITALISATION et version 1 ; refus en français sur un prix nul', () {
    final m = jeu();
    m.collection('tarifs').remplacerContenu([for (final p in m.collection('tarifs').toutes) if (p['famille'] != 'HOSPITALISATION') p]);
    m.collection('versionsTarif').remplacerContenu([for (final v in m.collection('versionsTarif').toutes) if (!'${v['code']}'.startsWith('HO')) v]);
    expect(PrixChambrePoste.poserPrix(moteur(m), m, type: 'standard', prixNonAssure: 0, jour: auj), contains('positif'));
    expect(PrixChambrePoste.poserPrix(moteur(m), m, type: 'standard', prixNonAssure: 6000, jour: auj), isNull);
    final h = TarifsPoste.lire(m);
    expect(h.parCode['HO01']!['famille'], 'HOSPITALISATION');
    expect(h.versionsDe('HO01').length, 1);
    final p = PrixChambrePoste.prixDuJour(m, 'standard', auj)!;
    expect((p.na, p.pa), (6000, 6000), reason: 'assuré = même prix par défaut');
    // « Chambres & lits » le relit : le prix de la catégorie.
    expect(TarifsPoste.tarifsJournee(m, aujourdhui: auj)['standard'], 6000);
  });

  group('facture de sortie', () {
    Map<String, Object?> admission(Magasin m) => {'id': 'ADM1', 'statut': 'en_cours', 'lit': 'C1 LIT1', 'dateEntree': '2026-11-28', 'patientId': 'P1', 'patient': 'X'};

    test('le lit se rattache à sa catégorie ; la proposition = nuits × prix de la catégorie', () {
      final m = jeu();
      ChambresPoste.assurer(m);
      final c1 = ChambresPoste.lire(m).firstWhere((c) => c.lits.isNotEmpty && c.code == 'C1');
      final a = {...admission(m), 'lit': c1.lits.first};
      expect(FactureSortiePoste.typeDuLit(m, c1.lits.first), c1.type);
      final r = FactureSortiePoste.proposer(m, a, jour: auj, dateSortie: '2026-12-02');
      expect(r.ok, isTrue, reason: '${r.refus}');
      final prix = PrixChambrePoste.prixDuJour(m, c1.type, auj)!.na;
      expect(r.facture!.journees, 4);
      expect(r.facture!.total, 4 * prix);
    });

    test('lit hors plan : refus nommé ; sans prix de journée : refus nommé ; une pièce de sortie existante : refus', () {
      final m = jeu();
      ChambresPoste.assurer(m);
      expect(FactureSortiePoste.proposer(m, {...admission(m), 'lit': 'Z9 LIT1'}, jour: auj).refus!.code, 'CHAMBRE_INCONNUE');
      final a = {...admission(m), 'lit': ChambresPoste.lire(m).first.lits.first};
      m.collection('versionsTarif').remplacerContenu([for (final v in m.collection('versionsTarif').toutes) if (!'${v['code']}'.startsWith('HO')) v]);
      expect(FactureSortiePoste.proposer(m, a, jour: auj).refus!.code, 'TARIF_JOURNEE_A_VALIDER');
      final m2 = jeu();
      ChambresPoste.assurer(m2);
      m2.collection('factures').ajouterSansJournal({'id': 'F9', 'numero': 'FAC-9', 'statut': 'actif', 'admissionId': 'ADM1', 'origine': 'sortie', 'proforma': false});
      expect(FactureSortiePoste.proposer(m2, {...a, 'lit': ChambresPoste.lire(m2).first.lits.first}, jour: auj).refus!.code, 'SORTIE_DEJA_FACTUREE');
    });
  });

  test('le build sans jeu GARDE les journées, les analyses et l’imagerie tarifées et vide le reste (consultations, actes, AMI, certificats)', () {
    final complet = jeu();
    final brut = {for (final n in ['tarifs', 'versionsTarif', 'analyses']) n: complet.collection(n).toutes};
    final sortie = LivraisonJeu.epurer({...brut, 'chambres': const []});
    final tarifs = sortie['tarifs']!;
    expect({for (final p in tarifs) p['famille']}, {'HOSPITALISATION', 'LABO', 'IMAGERIE'});
    expect(tarifs.where((p) => p['famille'] == 'HOSPITALISATION').length, 3);
    final codes = {for (final p in tarifs) '${p['code']}'};
    expect(sortie['versionsTarif']!.every((v) => codes.contains('${v['code']}')), isTrue);
    expect(sortie['versionsTarif']!.any((v) => v['code'] == 'HO02' && v['prixNonAssure'] == 15000), isTrue, reason: 'les prix de la clinique, tels que le jeu les porte');
    expect(sortie['analyses'], isNotEmpty);
    // Idempotent : appliquée à des fichiers déjà épurés, elle ne change rien.
    final deux = LivraisonJeu.epurer(sortie);
    expect(deux['tarifs']!.length, tarifs.length);
    expect(deux['versionsTarif']!.length, sortie['versionsTarif']!.length);
  });
}
