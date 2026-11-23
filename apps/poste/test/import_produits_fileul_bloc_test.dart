import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigh_domaine/sigh_domaine.dart';
import 'package:sigh_poste/donnees/magasin.dart' show Fiche;
import 'package:sigh_poste/import/port_magasin.dart';
import 'package:sigh_poste/sync/service_demandes_import.dart';

import 'aide_grand_stock.dart';

/// AF (Direction, 23/11/2026, « validations une à une ») : le RÉFÉRENTIEL PRODUITS importé par un FILEUL. Tout fileul dont l'utilisateur détient le droit d'import de produits dépose le fichier ;
/// la vérification et la validation sont AUTOMATIQUES (analyse du moteur, refus nommés ligne par ligne, rien d'écrit si refus) ; la MÈRE applique l'ensemble EN UN SEUL BLOC, sous le rôle
/// de l'auteur, avec le prix d'achat de la version 1 venu du lot ; une seule décision pour tout le lot ; idempotence par identité de contenu (`LOT_DEJA_IMPORTE`) ; annulation permise tant
/// que la mère n'a pas statué ; refus du bloc ENTIER si l'état de la mère a changé de façon incompatible. Vraie mère, vrais fileuls, vrais ponts (outils de `aide_grand_stock.dart`).
List<List<Object?>> lignes(List<(String, num?)> articles) => [
      [for (final c in jeuProduits.colonnes) c.label],
      for (final (code, achat) in articles) [code, 'ARTICLE $code', 'Médicaments', 'Boîte', achat ?? '', '', '', '', ''],
    ];

AnalyseImport analyser(Poste p, List<List<Object?>> l, {bool ignorer = false, String? role}) => analyserLignes(
    jeuProduits, l, 'produits.xlsx', PortMagasin(p.m, aujourdhui: () => jourTest, nomAgent: p.par, profil: profilDe(role ?? p.role)),
    options: OptionsImport(ignorerExistants: ignorer))
  ..empreinte = 'e-produits';

({ResultatImport resultat, String? demande}) deposer(Poste p, List<List<Object?>> l, {bool ignorer = false}) =>
    p.service.importerEtDemander(jeuProduits, analyser(p, l, ignorer: ignorer), profil: profilDe(p.role), nomAgent: p.par);

List<Fiche> chezMere(Clinique c, Iterable<String> codes) => [for (final f in c.mm.collection('produits').actives) if (codes.contains(f['code'])) f];

void main() {
  test('AF : refus nommés ligne par ligne sans rien écrire ; un bloc appliqué par la mère sous le rôle de l\'auteur avec la version 1 du lot ; LOT_DEJA_IMPORTE ; annulation avant verdict ; refus du bloc ENTIER', () async {
    final c = Clinique(9461, '${Directory.systemTemp.createTempSync('sigh-produits-').path}/mere.sqlite');
    await c.demarrer();
    try {
      final f1 = await c.fileul('F1', 'stock', 'GESTIONNAIRE UN');
      final f2 = await c.fileul('F2', 'stock', 'GESTIONNAIRE DEUX');
      await c.tour();
      expect(profilDe('stock').peutImporterEcran(jeuProduits.ecran), isTrue, reason: 'le droit d\'import de produits se lit de la matrice');
      expect(f1.service.passeParUneDemande(jeuProduits), isTrue);

      // 1. SANS LE DROIT : l'analyse refuse en nommant, rien ne part.
      final sansDroit = analyser(f1, lignes([('AF1', 100)]), role: 'caissier');
      expect(sansDroit.accepte, isFalse);
      expect([for (final p in sansDroit.problemes) p.code], contains('DROIT_IMPORT_REFUSE'));

      // 2. VÉRIFICATION AUTOMATIQUE : une ligne refusée (prix d'achat absent) refuse tout le fichier, la ligne et la colonne sont nommées, RIEN n'est écrit ni déposé.
      final mauvais = lignes([('AF1', 100), ('AF2', null), ('AF3', 300)]);
      final refus = analyser(f1, mauvais);
      expect(refus.accepte, isFalse);
      expect([for (final p in refus.problemes) if (p.estRefus) p.n], contains(3), reason: 'la ligne du fichier (en-tête = ligne 1) est nommée');
      final r0 = deposer(f1, mauvais);
      expect(r0.resultat.ok, isFalse);
      expect(r0.demande, isNull);
      expect(f1.m.collection('produits').toutes.any((x) => '${x['code']}'.startsWith('AF')), isFalse, reason: 'rien n\'est écrit chez le fileul');
      expect(f1.m.collection(demandesImportCollection).toutes, isEmpty, reason: 'rien n\'est déposé');

      // 3. LE BLOC : trois articles déposés ; la mère applique l'ensemble sous le rôle de l'auteur, une seule décision, la version 1 de prix d'achat vient du lot.
      final bon = lignes([('AF1', 100), ('AF2', 250), ('AF3', 400)]);
      final r1 = deposer(f1, bon);
      expect(r1.resultat.ok, isTrue, reason: '${r1.resultat.code} ${r1.resultat.motif}');
      final id1 = '${r1.demande}';
      await c.converger(() => f1.demande(id1)?['marquageLeve'] == true && f2.produits('AF3').isNotEmpty, 'la mère applique le bloc, la configuration arrive chez le second fileul', apres: 3);
      final v1 = f1.demande(id1)!;
      expect(v1['etat'], demandeImportAppliquee);
      expect(v1['resultatEcrits'], 3, reason: 'une décision pour tout le lot : trois fiches, pas ligne à ligne');
      expect(v1['lignes'], isEmpty);
      final surMere = chezMere(c, ['AF1', 'AF2', 'AF3']);
      expect(surMere, hasLength(3));
      expect(surMere.every((f) => f['validePar'] == 'GESTIONNAIRE UN' && f['lotImport'] == v1['resultatLot']), isTrue, reason: 'sous le rôle et le nom de l\'auteur, un seul lot');
      expect(c.mm.collection(collectionLots).toutes.where((l) => l['etat'] == 'applique'), hasLength(1));
      for (final (code, prix) in [('AF1', 100), ('AF2', 250), ('AF3', 400)]) {
        final versions = c.mm.collection(tarCollectionVersions).toutes.where((v) => '${v['code']}' == code).toList();
        expect(versions, hasLength(1), reason: '$code : une seule version 1');
        expect(tarPrixAchatDe(versions.single), prix, reason: '$code : le prix d\'achat de la version 1 vient du lot');
      }

      // 4. IDEMPOTENCE : le même fichier (même contenu), par le même fileul comme par l'autre, est reconnu : rien à écrire, rien à déposer.
      final demandes = c.mm.collection(demandesImportCollection).toutes.length;
      for (final p in [f1, f2]) {
        final r = deposer(p, bon);
        expect([r.resultat.ok, r.resultat.code, r.demande], [false, 'LOT_DEJA_IMPORTE', isNull], reason: p.nom);
      }
      expect(c.mm.collection(demandesImportCollection).toutes.length, demandes);

      // 5. ANNULATION TANT QUE LA MÈRE N'A PAS STATUÉ : mère arrêtée, le fileul annule ; la demande est retirée ; la mère n'écrit rien à son retour.
      await c.mere.arreter();
      final r2 = deposer(f1, lignes([('AG1', 10), ('AG2', 20)]));
      expect(r2.resultat.ok, isTrue);
      final a = f1.service.annulerLotDuFileul(r2.resultat.lot!['id'], profil: profilDe('admin'), nomAgent: f1.par, motif: 'erreur de fichier');
      expect(a.ok, isTrue, reason: '${a.motif}');
      await c.demarrerMere();
      await c.converger(() => f1.demande('${r2.demande}')?['etat'] == demandeImportRetiree, 'la mère revient, la demande est retirée', apres: 3);
      expect(chezMere(c, ['AG1', 'AG2']), isEmpty, reason: 'jamais écrit à la mère');
      expect(f1.produits('AG1'), isEmpty, reason: 'archivé chez le fileul');

      // 6. REFUS DU BLOC ENTIER : un article du lot a été créé à la mère entre-temps ; la mère n'écrit AUCUN des trois, nomme le refus, le fileul restitue tout.
      final bloc = lignes([('AH1', 1), ('AH2', 2), ('AH3', 3)]);
      c.mm.collection('produits').inserer({'id': 'PRD-AILLEURS', 'code': 'AH2', 'designation': 'créé par un autre poste', 'statut': 'actif', 'categorie': 'medicament', 'prixAchat': 2, 'prixVente': 2}, prefixe: 'PRD');
      final r3 = deposer(f1, bloc);
      expect(r3.resultat.ok, isTrue);
      final id3 = '${r3.demande}';
      await c.converger(() => f1.demande(id3)?['restitution'] == restitutionFaite, 'la mère refuse le bloc, le fileul restitue', apres: 2);
      expect(f1.demande(id3)!['etat'], demandeImportRefusee);
      expect(f1.demande(id3)!['resultatCode'], 'DOUBLON_MAGASIN');
      expect(chezMere(c, ['AH1', 'AH3']), isEmpty, reason: 'le bloc est refusé EN ENTIER : aucune des deux autres lignes n\'est écrite');
      expect(f1.produits('AH1'), isEmpty);
      expect(f1.produits('AH3'), isEmpty, reason: 'restitué chez le fileul (archivé)');

      // 7. « IGNORER LES EXISTANTS » : le résultat de la mère diffère (elle n'écrirait pas la ligne qu'elle tient déjà) : RESULTAT_DIFFERENT, le bloc est refusé EN ENTIER.
      c.mm.collection('produits').inserer({'id': 'PRD-AILLEURS2', 'code': 'AJ2', 'designation': 'créé par un autre poste', 'statut': 'actif', 'categorie': 'medicament', 'prixAchat': 2, 'prixVente': 2}, prefixe: 'PRD');
      final r4 = deposer(f1, lignes([('AJ1', 1), ('AJ2', 2), ('AJ3', 3)]), ignorer: true);
      expect(r4.resultat.ok, isTrue, reason: '${r4.resultat.code} ${r4.resultat.motif}');
      final id4 = '${r4.demande}';
      await c.converger(() => f1.demande(id4)?['restitution'] == restitutionFaite, 'RESULTAT_DIFFERENT puis restitution', apres: 2);
      expect(f1.demande(id4)!['resultatCode'], 'RESULTAT_DIFFERENT');
      expect(chezMere(c, ['AJ1', 'AJ3']), isEmpty, reason: 'un résultat différent refuse tout le lot : rien n\'est écrit');
    } finally {
      await c.arreter();
    }
  }, timeout: const Timeout(Duration(seconds: 300)));
}
