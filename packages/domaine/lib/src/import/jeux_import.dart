/// LES DIX JEUX D'IMPORT : port de la déclaration `JEUX` de la maquette (prototype_html/assets/js/modules/import.js).
///
/// Aucun jeu n'invente une donnée : les colonnes sont celles des collections existantes, les référentiels de contrôle viennent du magasin
/// (assureurs, fournisseurs, plan comptable) ou de `donnees_import.dart` (engendré depuis la maquette). Un jeu « proposition à valider » écrit
/// une donnée incomplète et le dit. Les vecteurs de la maquette (`test/vecteurs/import.json`) rejouent chaque règle.
library;

import '../administration/adm_import_ambulances.dart' show jeuAmbulances;
import '../administration/adm_v2.dart' show admConfidentialites;
import '../administration/adm_regles.dart' show admNaturesCourrier, admReferenceCourrier, admServicesCourrier, admTraitementsCourrier;
import '../comptabilite/cpb_gestion.dart' show cpbCategoriesImmobilisation, cpbEtatsImmobilisation, cpbNaturesBudget;
import '../comptabilite/cpc_exercice.dart' show cpcEtatExercice, cpcOrigineImportOuverture;
import '../assurances/ass_garanties.dart';
import '../parametres/enumerations.dart' show enumCategoriesProduit, enumFamillesTarif;
import '../parametres/listes_reference.dart' show ListesReference;
import '../organisation/services_clinique.dart' show ServicesClinique;
import '../parametres/parametres_clinique.dart' show delaiPreavisPeremptionA, seuilEntierA;
import '../assurances/ass_regles.dart'
    show assCategoriesGarantie, assChangerCouverture, assConventions, assDate, assLibelleUnite, assStatutsCloture, assUnitesPlafond, codeComplementaireSansPrincipale;
import '../assurances/ass_suivi.dart' show assModesFacturation;
import '../achats/achats_v2.dart' show achStatutsFournisseur;
import '../caisse/prise_en_charge.dart' show rangCouverture;
import '../format/format_fr.dart' show dateFR, nombre;
import '../format/recherche.dart' show normaliser;
import '../imagerie/cr_modalites.dart' show modaliteImagerie, modalitesImagerie;
import '../imagerie/img_birads.dart' show biradsModalites, colCategoriesBirads;
import '../consultation/cs_referentiels.dart' show csChapitresPathologie;
import '../parametres/parametres.dart' show Parametre, Parametres, parCollectionParametres;
import '../parametres/definitions.dart' show definitionDeParametre;
import '../labo/cat_regles.dart' show catDomainesUnite;
import '../rh/rha_regles.dart' show rhaSituations, rhaSpecialitesPrestataire;
import '../organisation/fonctions_clinique.dart' show FonctionsClinique;
import '../stock/emplacements.dart' show temperaturesConservation, zonesEmplacement;
import '../stock/mouvements_stock.dart' show controlerBonAvantEcriture, emettreTransfert;
import '../droits/gestes_reserves.dart' show gesteCertificatModelesRegler, gesteDeciderPrix;
import '../patients/pat_certificat_texte.dart' show colModelesCertificat, patCleModele, patFicheModele, patRefusModeleRiche;
import '../patients/pat_trames.dart' show patTrameDuType, patTramesProposees;
import '../patients/pat_types_piece.dart' show patDelaiValiditeJours, patExigeSignataire;
import '../tarifs/tarifs.dart';
import '../sync/gestion_synchronisee.dart' show gestionReferenceSuivante;
import 'import_code_patient.dart' show cleCodePatient, importCodesAttribues, importRefusCodePatient;
import 'demande_import.dart' show causesDeCompteur, champDepartCompteurs, champRefuseeParMere;
import 'donnees_import.dart';
import 'moteur_import.dart';
import '../numerotation/numerotation.dart';

part 'jeux_import_stock.dart';
part 'jeux_import_tarifs.dart';
part 'jeux_import_prix_produits.dart';
part 'jeux_import_referentiels.dart';
part 'jeux_import_assurance.dart';
part 'jeux_import_rh.dart';
part 'jeux_import_types_piece.dart';
part 'jeux_import_nomenclatures.dart';

typedef _V = Map<String, Object?>;

String _n(Object? s) => normaliser(s);

ColonneImport _col(String cle, String label, String type,
        {bool obligatoire = false,
        List<ValeurListe> Function(dynamic ctx)? liste,
        num? min,
        num? max,
        int? longueurMax,
        RegExp? motif,
        String? motifTexte,
        Object? exemple,
        String? aide,
        SousMinImport? sousMin,
        List<String> anciennes = const []}) =>
    ColonneImport(cle, label, type,
        anciennes: anciennes,
        obligatoire: obligatoire,
        liste: liste,
        min: min,
        max: max,
        longueurMax: longueurMax,
        motif: motif,
        motifTexte: motifTexte,
        exemple: exemple,
        aide: aide,
        sousMin: sousMin);

ColonneImport _oblig(String cle, String label, String type,
        {List<ValeurListe> Function(dynamic ctx)? liste,
        num? min,
        num? max,
        int? longueurMax,
        RegExp? motif,
        String? motifTexte,
        Object? exemple,
        String? aide,
        SousMinImport? sousMin}) =>
    _col(cle, label, type,
        obligatoire: true, liste: liste, min: min, max: max, longueurMax: longueurMax, motif: motif, motifTexte: motifTexte, exemple: exemple, aide: aide, sousMin: sousMin);

List<ValeurListe> Function(dynamic) _fixe(List<String> valeurs) => (_) => [for (final v in valeurs) ValeurListe(v)];
ProblemeImport _p(String colonne, Object? valeur, String code, String niveau, String motif, String geste) => constat(colonne, valeur, code, niveau, motif, geste);
List<ProblemeImport> _aucun(_V v, dynamic ctx, _V sc, int n) => const [];

num _num(Object? x) => (x as num?) ?? 0;
String _s(Object? x) => x == null ? '' : '$x';

// --- 1. GRAND STOCK ----------------------------------------------------------------------------------------------------------------

const _perissables = ['medicament', 'reactif'];

final JeuImport jeuGrandStock = JeuImport(
  id: 'grand-stock',
  ecran: 'm6-import-grand-stock',
  libelle: 'Importation Grand Stock',
  module: 'M6',
  statut: 'supporte',
  description: 'Situation initiale du magasin central : articles, lots, péremptions, quantités et prix de revient (inventaire du Grand Stock).',
  source: 'Fichier d’inventaire du Grand Stock : une ligne par article et par lot.',
  cibles: const ['produits', 'lots', 'mouvements'],
  fichierModele: 'modele-import-grand-stock',
  gesteExiste: 'Retirez la ligne du fichier, ou archivez d’abord l’article existant. Un import ne modifie jamais un article déjà tenu.',
  colonnes: [
    _oblig('code', 'Code article', 'texte', longueurMax: 24, exemple: 'PARA500', aide: 'Référence de l’article. Une ligne par lot : le même code peut figurer plusieurs fois avec des lots différents.'),
    _oblig('designation', 'Désignation', 'texte', longueurMax: 160, exemple: 'PARACETAMOL 500 MG CP B/100'),
    _oblig('categorie', 'Catégorie', 'liste', liste: _categoriesProduit(), exemple: 'Médicaments'),
    _col('unite', 'Unité', 'texte', longueurMax: 30, exemple: 'Boîte', aide: 'Vide : « Unité ».'),
    _oblig('quantite', 'Quantité', 'entier',
        min: 0,
        exemple: 120,
        aide: 'Quantité de CE lot. Jamais négative.',
        sousMin: const SousMinImport('RG03_STOCK_NEGATIF', 'quantité négative : le stock ne peut jamais être négatif',
            'Saisissez la quantité réellement comptée, zéro ou plus. Une sortie se déclare au mouvement de stock, pas à l’import.')),
    _col('lot', 'N° de lot', 'texte', longueurMax: 40, exemple: 'L2026-014', aide: 'Obligatoire pour les médicaments et réactifs (rangement FEFO).'),
    _col('peremption', 'Date de péremption', 'date', exemple: '2028-06-30'),
    _col('prixRevient', 'Prix de revient unitaire', 'entier', min: 0, exemple: 350, aide: 'En francs CFA. Vide : l’article est créé « à valoriser » et le dit (aucun prix n’est inventé).'),
    _col('seuil', 'Seuil d’alerte', 'entier', min: 0, exemple: 20, aide: 'Vide : proposé à 20 % de la quantité (minimum 5), marqué « à valider ».'),
    _col('emplacement', 'Emplacement', 'texte', longueurMax: 60, exemple: 'Rayon A, Casier 3'),
    _col('fournisseur', 'Code fournisseur', 'texte', longueurMax: 24, exemple: 'SOBAPS', aide: 'Code d’un fournisseur connu. Un code inconnu est signalé, jamais refusé.'),
  ],
  contexte: (port) => {
    'produits': {for (final x in port.toutes('produits')) _n(x['code']): x},
    'fournisseurs': {for (final x in port.actives('fournisseurs')) _n(x['code']): true},
    'jour': port.jour,
  },
  cle: (v) => ['${_n(v['code'])}|${_n(v['lot'] ?? '')}'],
  existe: (v, ctx) {
    final p = (ctx['produits'] as Map)[_n(v['code'])] as _V?;
    return p != null ? 'l’article « ${p['code']} » existe déjà dans le référentiel (${p['designation']})' : null;
  },
  regles: (v, ctx, sc, n) {
    final pb = <ProblemeImport>[];
    final lot = v['lot'], per = v['peremption'] as String?;
    final cat = v['categorie'];
    if (_perissables.contains(cat) && (lot == null || per == null)) {
      pb.add(_p(lot == null ? 'N° de lot' : 'Date de péremption', '', 'LOT_OBLIGATOIRE', importRefus,
          'un ${cat == 'reactif' ? 'réactif' : 'médicament'} sans lot ni péremption ne peut pas se ranger en FEFO', 'Renseignez le numéro de lot ET la date de péremption relevés sur la boîte.'));
    } else if ((lot != null && per == null) || (lot == null && per != null)) {
      pb.add(_p(lot == null ? 'N° de lot' : 'Date de péremption', '', 'LOT_INCOMPLET', importRefus, 'le lot et sa péremption vont ensemble : l’un est renseigné, l’autre non',
          'Renseignez les deux colonnes, ou laissez-les vides toutes les deux.'));
    }
    final qte = _num(v['quantite']);
    // Recette de la spécification Pharmacie & Achats (Direction, 08/12/2026) : une ligne dont la péremption est ANTÉRIEURE au jour de l'import est REJETÉE (elle était
    // un avertissement, le lot naissait « périmé »). Un lot périmé n'entre pas au stock : il se détruit par procès-verbal hors du logiciel.
    if (per != null && per.compareTo(ctx['jour'] as String) < 0) {
      pb.add(_p('Date de péremption', per, 'PEREMPTION_PASSEE', importRefus, 'le lot est déjà périmé au $per : une péremption antérieure au jour de l’import est rejetée',
          'Retirez la ligne (un lot périmé n’entre pas au stock, il se détruit par procès-verbal), ou corrigez la date saisie.'));
    }
    if (qte == 0) {
      pb.add(_p('Quantité', 0, 'QUANTITE_NULLE', importAvertissement, 'quantité nulle : l’article sera créé sans stock', 'Vérifiez le comptage si ce n’est pas voulu.'));
    }
    if (v['prixRevient'] == null) {
      pb.add(_p('Prix de revient unitaire', '', 'A_VALORISER', importAvertissement, 'prix de revient absent : l’article sera créé « à valoriser »', 'Valorisez-le ensuite à l’écran « Importation Grand Stock », avec sa source.'));
    }
    final f = v['fournisseur'];
    if (f != null && (ctx['fournisseurs'] as Map)[_n(f)] == null) {
      pb.add(_p('Code fournisseur', f, 'FOURNISSEUR_INCONNU', importAvertissement, 'aucun fournisseur « $f » au référentiel', 'Créez le fournisseur (jeu Fournisseurs) ou corrigez le code.'));
    }
    final k = _n(v['code']);
    final articles = sc['articles'] as Map<String, _V>;
    final ref = articles[k];
    if (ref == null) {
      articles[k] = {'n': n, 'designation': v['designation'], 'categorie': v['categorie'], 'unite': v['unite'] ?? 'Unité', 'prix': v['prixRevient']};
    } else if (ref['designation'] != v['designation'] || ref['categorie'] != v['categorie']) {
      pb.add(_p('Désignation', v['designation'], 'ARTICLE_INCOHERENT', importRefus, 'le code « ${v['code']} » porte une autre désignation ou catégorie que la ligne ${ref['n']}',
          'Un code désigne un seul article : alignez la désignation et la catégorie sur la ligne ${ref['n']}.'));
    }
    return pb;
  },
  ecrire: (lignes, ecrireFiche, lot, ctx, port) {
    final jour = port.jour;
    final groupes = <String, List<_V>>{};
    final ordre = <String>[];
    for (final l in lignes) {
      final k = _n(l.v['code']);
      if (!groupes.containsKey(k)) {
        groupes[k] = [];
        ordre.add(k);
      }
      groupes[k]!.add(l.v);
    }
    final mouvs = <_V>[...port.toutes('mouvements')];
    // La fenêtre d'alerte d'un lot importé est le PRÉAVIS DE PÉREMPTION en vigueur à la date de l'import (paramètre `stock.delaiPreavisPeremptionJours`), et le seuil d'alerte
    // proposé à un article sans seuil fourni est un pourcentage du stock importé, avec un plancher (paramètres `stock.seuilAlerteImportPourcent` et `…Minimum`), « à valider ».
    final preavis = delaiPreavisPeremptionA(port.toutes('parametres'), jour);
    final pourcentageSeuil = seuilEntierA(port.toutes('parametres'), 'stock.seuilAlerteImportPourcent', jour);
    final seuilMinimum = seuilEntierA(port.toutes('parametres'), 'stock.seuilAlerteImportMinimum', jour);
    for (final k in ordre) {
      final ls = groupes[k]!, p = ls.first;
      final total = ls.fold<num>(0, (t, x) => t + _num(x['quantite']));
      final prix = p['prixRevient'] as num?;
      final seuilFourni = ls.any((x) => x['seuil'] != null);
      final seuil = seuilFourni
          ? ls.map((x) => _num(x['seuil'])).reduce((a, b) => a > b ? a : b)
          : (total * pourcentageSeuil / 100).round() < seuilMinimum
              ? seuilMinimum
              : (total * pourcentageSeuil / 100).round();
      final prod = ecrireFiche('produits', {
        'code': p['code'],
        'designation': p['designation'],
        'unite': p['unite'] ?? 'Unité',
        'categorie': p['categorie'],
        'prixAchat': prix ?? 0,
        'prixVente': prix ?? 0,
        'cump': prix ?? 0,
        'seuilAlerte': seuil,
        'seuilAValider': !seuilFourni,
        'stockGros': total,
        'stockDetail': 0,
        'stock': total,
        'quantiteImportee': total,
        'emplacement': p['emplacement'] ?? '',
        'fournisseur': p['fournisseur'] ?? '',
        'valoriseSage': false,
        if (prix == null || prix == 0) ...{'valorisationProvisoire': true, 'sourceValorisation': 'Prix de revient absent du fichier d’import ${lot['reference']} : à valoriser'},
      });
      for (final x in ls) {
        if (x['lot'] != null) {
          final jours = importJoursEntre(jour, x['peremption'] as String);
          ecrireFiche('lots', {
            'produitId': prod['id'],
            'produit': p['designation'],
            'numeroLot': x['lot'],
            'datePeremption': x['peremption'],
            'quantiteRestante': x['quantite'],
            'emplacement': x['emplacement'] ?? p['emplacement'] ?? '',
            'statut': jours < 0 ? 'perime' : (jours < preavis ? 'alerte' : 'actif'),
          });
        }
        final ref = _referenceMouvement(mouvs);
        mouvs.add({'reference': ref});
        ecrireFiche('mouvements', {
          'reference': ref,
          'date': jour,
          'produitId': prod['id'],
          'produit': p['designation'],
          'type': 'entree',
          'typeLabel': 'Entrée',
          'quantite': x['quantite'],
          'stockType': 'gros',
          'justificatif': 'Import ${lot['reference']} (stock initial${x['lot'] != null ? ', lot ${x['lot']}' : ''})',
          'utilisateur': port.utilisateur,
        });
      }
    }
  },
  dependances: (lot, port) {
    final ecrits = (lot['ecrits'] as List).cast<Map>();
    final ids = {for (final e in ecrits) if (e['collection'] == 'produits') e['id']};
    final propres = {for (final e in ecrits) if (e['collection'] == 'mouvements') e['id']};
    final autre = port.actives('mouvements').where((m) => ids.contains(m['produitId']) && !propres.contains(m['id'])).firstOrNull;
    if (autre != null) {
      return DependanceImport('MOUVEMENT_POSTERIEUR', 'l’article « ${autre['produit']} » a déjà un mouvement de stock (${autre['reference']}, ${autre['typeLabel']})',
          'Annulez d’abord ce mouvement, ou régularisez le stock par un inventaire : le lot ne peut pas être retiré sous un stock vivant.');
    }
    return null;
  },
  restituer: _restituerGrandStock,
);

/// LOT IMP-E : la RESTITUTION du Grand Stock quand la mère refuse ce qu'un fileul a écrit chez lui. Article par article (tout ou rien par article) :
///  * un article déjà SORTI (un compteur ou un lot sous sa valeur de départ, ou un autre mouvement qui s'appuie sur lui) ne se restitue PAS : une pièce émise ne se réécrit jamais ; l'article,
///    ses lots et ses entrées restent, marqués « refusée par la mère » avec le motif de la mère, et le verdict le dit (restitution PARTIELLE) ;
///  * sinon chaque mouvement d'entrée est CONTRE-PASSÉ par un mouvement de sortie inverse, nommé (un mouvement écrit ne se réécrit pas), puis le lot et l'article sont ARCHIVÉS. La
///    quantité inverse est celle de l'entrée, jamais plus que ce que le stock tient : le stock ne devient jamais négatif.
/// Les mouvements d'entrée et les mouvements inverses restent propres au poste (marqués), ils ne partent pas au journal : la mère n'a jamais tenu ce stock.
///
/// DÉCISION ARRÊTÉE par la Direction le 13/11/2026 (comportement conservé) : garder l'article entier dès qu'UNE unité en est sortie (au lieu de ne restituer que la part non sortie) est le choix le
/// plus prudent — restituer une part supposerait de scinder un lot, donc d'écrire une quantité que ni la mère ni le fichier n'ont jamais portée.
RestitutionJeu _restituerGrandStock(FicheImport lot, String libelleMotif, String motifMarque, PortImport port) {
  final ecrits = (lot['ecrits'] as List).cast<Map>();
  List<Map> de(String c) => [for (final e in ecrits) if (e['collection'] == c) e];
  final propres = {for (final e in de('mouvements')) e['id']};
  final gardees = <Map<String, Object?>>[];
  var archives = 0;
  void garder(String collection, Map<String, Object?> f, String motif) {
    port.mettreAJour(collection, f['id'], {champRefuseeParMere: motifMarque});
    gardees.add({'collection': collection, 'id': f['id'], 'code': 'STOCK_DEJA_SORTI', 'motif': '$motif : une pièce émise ne se réécrit jamais, la fiche reste en place'});
  }

  for (final e in de('produits')) {
    final p = port.parId('produits', e['id']);
    if (p == null || p['statut'] == 'archive') continue;
    final lots = [
      for (final l in de('lots'))
        if (port.parId('lots', l['id']) case final f? when f['produitId'] == p['id'] && f['statut'] != 'archive') f
    ];
    final entrees = [
      for (final m in de('mouvements'))
        if (port.parId('mouvements', m['id']) case final f? when f['produitId'] == p['id'] && f['statut'] != 'archive') f
    ];
    final autre = port.actives('mouvements').where((m) => m['produitId'] == p['id'] && !propres.contains(m['id']) && m['restitutionDe'] == null).firstOrNull;
    String? sorti;
    final dp = p[champDepartCompteurs];
    for (final k in const ['stockGros', 'stockDetail', 'stock']) {
      final d = dp is Map ? dp[k] : null;
      if (d is num && p[k] is num && (p[k] as num) < d) sorti = 'le stock de « ${p['designation']} » est passé de $d à ${p[k]}';
    }
    for (final l in lots) {
      final dl = l[champDepartCompteurs];
      final d = dl is Map ? dl['quantiteRestante'] : null;
      if (d is num && l['quantiteRestante'] is num && (l['quantiteRestante'] as num) < d) {
        sorti ??= 'le lot ${l['numeroLot']} de « ${p['designation']} » est passé de $d à ${l['quantiteRestante']}';
      }
    }
    if (sorti == null && autre != null) sorti = 'un mouvement de stock (${autre['reference']}, ${autre['typeLabel']}) s’appuie déjà sur « ${p['designation']} »';
    if (sorti != null) {
      garder('produits', p, sorti);
      for (final l in lots) {
        garder('lots', l, sorti);
      }
      for (final m in entrees) {
        garder('mouvements', m, sorti);
      }
      continue;
    }
    // Rien n'est sorti : chaque entrée est contre-passée (mouvement inverse nommé), puis le lot et l'article sont archivés.
    final mouvs = <_V>[...port.toutes('mouvements')];
    for (final m in entrees) {
      final ref = _referenceMouvement(mouvs);
      mouvs.add({'reference': ref});
      port.inserer('mouvements', {
        'statut': 'actif',
        'reference': ref,
        'date': port.jour,
        'produitId': p['id'],
        'produit': p['designation'],
        'type': 'sortie',
        'typeLabel': 'Sortie',
        'quantite': m['quantite'],
        'stockType': m['stockType'] ?? 'gros',
        'justificatif': 'Restitution du lot ${lot['reference']} : refusé par la mère (contre-passation de ${m['reference']})',
        'restitutionDe': m['id'],
        champRefuseeParMere: motifMarque,
        'utilisateur': port.utilisateur,
      });
      port.mettreAJour('mouvements', m['id'], {champRefuseeParMere: motifMarque});
    }
    for (final l in lots) {
      if (port.archiver('lots', l['id'], libelleMotif)) {
        archives++;
      } else {
        port.mettreAJour('lots', l['id'], {champRefuseeParMere: motifMarque});
        gardees.add({'collection': 'lots', 'id': l['id'], 'code': 'ARCHIVAGE_REFUSE', 'motif': 'le moteur a refusé d’archiver le lot (garde ou exercice clos)'});
      }
    }
    if (port.archiver('produits', p['id'], libelleMotif)) {
      archives++;
    } else {
      port.mettreAJour('produits', p['id'], {champRefuseeParMere: motifMarque});
      gardees.add({'collection': 'produits', 'id': p['id'], 'code': 'ARCHIVAGE_REFUSE', 'motif': 'le moteur a refusé d’archiver l’article (garde ou exercice clos)'});
    }
  }
  return (archives: archives, gardees: gardees);
}

/// `C.referenceSuivante('M', 6, fiches)` : le plus grand rang des références `M…` plus un, sur 6 chiffres.
String _referenceMouvement(List<_V> fiches) {
  var max = 0;
  for (final f in fiches) {
    final r = _s(f['reference']);
    if (r.startsWith('M')) {
      final k = int.tryParse(r.substring(1)) ?? 0;
      if (k > max) max = k;
    }
  }
  return 'M${(max + 1).toString().padLeft(6, '0')}';
}

// --- 2. PERSONNEL ------------------------------------------------------------------------------------------------------------------

final JeuImport jeuPersonnel = JeuImport(
  id: 'personnel',
  restreint: true,
  // Décision du 23/11/2026 (P 4) : le personnel VOYAGE dans la demande d'un fileul, sous le droit paie de l'auteur (relu par la mère) ; les autres jeux restreints gardent leur règle.
  voyageSiDroitPaie: true,
  octetsMaxDefaut: octetsMaxImportCourt,
  ecran: 'imp-personnel',
  libelle: 'Importation du personnel',
  module: 'IMP',
  statut: 'supporte',
  description: 'Fiches des agents : matricule, identité, fonction, service, embauche. Aucune donnée de paie hors salaire de base.',
  source: 'Organigramme et liste du personnel de la clinique (docs/).',
  cibles: const ['personnel'],
  // Le salaire de base est une donnée de PAIE : sa colonne n'est dans le modèle (ni acceptée dans le fichier) que pour le profil qui a le droit paie.
  colonnesReservees: const {'salaireBase'},
  fichierModele: 'modele-import-personnel',
  gesteExiste: 'Retirez la ligne : un import ne modifie pas une fiche existante. Corrigez-la à l’écran Personnel.',
  colonnes: [
    _oblig('matricule', 'Matricule', 'texte', longueurMax: 20, exemple: '45'),
    _oblig('nom', 'Nom', 'texte', longueurMax: 60, exemple: 'AGBUZIA'),
    _oblig('prenom', 'Prénom', 'texte', longueurMax: 80, exemple: 'Marie'),
    _oblig('sexe', 'Sexe', 'liste', liste: _fixe(['M', 'F']), exemple: 'F'),
    // DÉCISION DE LA DIRECTION DU 08/12/2026 : la liste de la fiche du personnel (`FonctionsClinique` : semence et fonctions créées à « Organisation »), plus la liste figée ;
    // les codes de l'ancienne liste (`importFonctions`) restent lisibles même archivés depuis. Code ou libellé.
    _oblig('fonction', 'Fonction', 'liste',
        liste: (_) => [for (final f in FonctionsClinique.avecValeurs(importFonctions)) ValeurListe(f.key, f.value)],
        exemple: 'infirmier',
        aide: 'Code ou libellé d’une fonction de la clinique (« Organisation », onglet « Fonctions ») : il décide des capacités métier.'),
    _oblig('poste', 'Poste', 'texte', longueurMax: 80, exemple: 'Infirmière'),
    _oblig('service', 'Service', 'liste', liste: (ctx) => [for (final s in ctx['services'] as List<String>) ValeurListe(s)], exemple: 'Soins infirmiers'),
    _col('categorie', 'Catégorie', 'texte', motif: RegExp(r'^E[1-5]-[1-3]$'), motifTexte: 'catégorie de la convention (E1-1 à E5-3)', exemple: 'E3-2'),
    _col('dateEmbauche', 'Date d’embauche', 'date', exemple: '2024-03-01'),
    _col('telephone', 'Téléphone', 'texte', longueurMax: 20, exemple: '0197000000'),
    _col('cnss', 'N° CNSS', 'texte', motif: RegExp(r'^\d{9}$'), motifTexte: '9 chiffres', exemple: '294011540'),
    // La liste de la fiche du personnel (`rhaSituations`, dont « Divorcé(e) »).
    _col('situation', 'Situation familiale', 'liste', liste: _fixe(rhaSituations), exemple: 'Marié(e)'),
    _col('salaireBase', 'Salaire de base', 'entier', min: 0, exemple: 150000, aide: 'Francs CFA bruts mensuels. Réservé à la Direction et à l’administrateur.'),
    // Les champs de la fiche du personnel (08/12/2026) : facultatifs, un fichier d'avant s'importe encore sans eux.
    _col('dateNaissance', 'Date de naissance', 'date'),
    _col('titreMedical', 'Titre médical', 'texte', longueurMax: 80),
    _col('numeroOrdre', 'Numéro d’ordre', 'texte', longueurMax: 40),
    _col('titreOrganigramme', 'Titre à l’organigramme', 'texte', longueurMax: 12, aide: 'Douze caractères au plus.'),
    _col('ifu', 'IFU de l’agent', 'texte', longueurMax: 20, aide: 'Facultatif : l’identifiant fiscal de l’agent, s’il en a un.'),
  ],
  contexte: (port) {
    final m = <String, _V>{}, ident = <String, _V>{};
    final serv = <String>{...ServicesClinique.libelles()};
    for (final p in port.toutes('personnel')) {
      m[_n(p['matricule'])] = p;
      ident['${_n(p['nom'])}|${_n(p['prenom'])}'] = p;
      if (p['statut'] != 'archive' && p['service'] != null && '${p['service']}'.isNotEmpty) serv.add('${p['service']}');
    }
    return {'matricules': m, 'identites': ident, 'services': serv.toList()..sort(), 'jour': port.jour};
  },
  cle: (v) => [_n(v['matricule']), 'id:${_n(v['nom'])}|${_n(v['prenom'])}'],
  existe: (v, ctx) {
    final p = (ctx['matricules'] as Map)[_n(v['matricule'])] ?? (ctx['identites'] as Map)['${_n(v['nom'])}|${_n(v['prenom'])}'];
    return p != null ? 'l’agent ${p['nom']} ${p['prenom']} (matricule ${p['matricule']}) existe déjà' : null;
  },
  regles: (v, ctx, sc, n) {
    final pb = <ProblemeImport>[];
    final d = v['dateEmbauche'] as String?;
    if (d != null && d.compareTo(ctx['jour'] as String) > 0) {
      pb.add(_p('Date d’embauche', d, 'DATE_FUTURE', importRefus, 'la date d’embauche est dans le futur', 'Saisissez la date réelle d’entrée en fonction.'));
    }
    if (v['salaireBase'] == null) {
      pb.add(_p('Salaire de base', '', 'SALAIRE_ABSENT', importAvertissement, 'salaire de base non renseigné', 'Le bulletin de paie ne pourra pas se calculer avant sa saisie.'));
    }
    return pb;
  },
  ecrire: (lignes, ecrireFiche, lot, ctx, port) {
    for (final l in lignes) {
      final v = l.v;
      ecrireFiche('personnel', {
        'matricule': v['matricule'],
        'nom': v['nom'],
        'prenom': v['prenom'],
        'nomComplet': '${v['nom']} ${v['prenom']}',
        'sexe': v['sexe'],
        'fonction': v['fonction'],
        'poste': v['poste'],
        'service': v['service'],
        'categorie': v['categorie'],
        'dateEmbauche': v['dateEmbauche'],
        'telephone': v['telephone'],
        'cnss': v['cnss'],
        'situation': v['situation'],
        'salaireBase': v['salaireBase'],
        for (final k in const ['dateNaissance', 'titreMedical', 'numeroOrdre', 'titreOrganigramme', 'ifu'])
          if (v[k] != null) k: v[k],
      });
    }
  },
  dependances: (lot, port) {
    final ids = {for (final e in (lot['ecrits'] as List).cast<Map>()) e['id']};
    final p = port.actives('planning').where((x) => ids.contains(x['employeId'])).firstOrNull;
    return p != null ? DependanceImport('AGENT_AU_PLANNING', 'l’agent ${p['employe']} figure déjà au planning', 'Retirez-le du planning avant d’annuler le lot.') : null;
  },
);

// --- 3. PATIENTS -------------------------------------------------------------------------------------------------------------------


final JeuImport jeuPatients = JeuImport(
  id: 'patients',
  restreint: true,
  octetsMaxDefaut: octetsMaxImportPatients,
  ecran: 'imp-patients',
  libelle: 'Importation du répertoire patients',
  module: 'IMP',
  statut: 'supporte',
  description: 'Reprise du répertoire papier : identité, coordonnées, couverture. Jamais de dossier médical.',
  // Point F (09/12/2026) : la première colonne, facultative, porte le code du registre ; il est gardé tel quel (forme et unicité contrôlées), une case vide reçoit le code suivant.
  limite: 'Modèle d’accueil : la colonne « Code patient » (facultative) garde le code du registre papier, contrôlé (forme, unicité) ; vide, le code est attribué par le logiciel, '
      'après le plus grand numéro de l’année. Le groupe sanguin n’en fait pas partie (renseignement médical, hors du guichet).',
  source: 'Registre papier des dossiers (environ 18 000) : seule l’identité administrative se reprend.',
  cibles: const ['patients'],
  fichierModele: 'modele-import-patients',
  gesteExiste: 'Retirez la ligne : le dossier existe déjà. Un doublon d’identité se règle à l’écran Patients, jamais par un second dossier.',
  colonnes: [
    // RG-01, point F (09/12/2026) : en PREMIÈRE position, facultative. Clé `codePatient` : le code écrit sur la fiche (`code`) n'est jamais lu tel quel d'une autre colonne.
    _col('codePatient', 'Code patient', 'texte', longueurMax: 20, exemple: '',
        aide: 'Facultatif. Le code du registre papier (sigle/numéro/année sur 2 chiffres), gardé tel quel s’il est libre ; vide : le logiciel attribue le code suivant de l’année.'),
    _oblig('nom', 'Nom', 'texte', longueurMax: 60, exemple: 'AGBUZIA'),
    _oblig('prenom', 'Prénom', 'texte', longueurMax: 80, exemple: 'Marie'),
    _oblig('sexe', 'Sexe', 'liste', liste: _fixe(['M', 'F']), exemple: 'F'),
    _col('dateNaissance', 'Date de naissance', 'date', exemple: '1990-04-12', aide: 'Date de naissance OU âge déclaré : au moins l’une des deux.'),
    _col('age', 'Âge déclaré', 'entier', min: 0, max: 120, exemple: ''),
    _col('telephone', 'Téléphone', 'texte', longueurMax: 20, exemple: '0197000000'),
    _col('quartier', 'Quartier', 'texte', longueurMax: 60, exemple: 'Boukoumbé'),
    _col('adresse', 'Adresse', 'texte', longueurMax: 120, exemple: 'Zongo II, Parakou'),
    _col('personneAPrevenir', 'Personne à prévenir', 'texte', longueurMax: 100, exemple: 'AGBUZIA Pouchul'),
    _col('assureur', 'Code assureur', 'liste', liste: (ctx) => [for (final a in ctx['assureurs'] as List<String>) ValeurListe(a)], exemple: ''),
    _col('numeroPolice', 'N° de police', 'texte', longueurMax: 40, exemple: ''),
    _col('dateCreation', 'Date d’ouverture du dossier', 'date', exemple: '2024-05-02', aide: 'Vide : date du jour.'),
    // Les champs non médicaux de la fiche patient (08/12/2026) : facultatifs, un fichier d'avant s'importe encore sans eux. La couverture détaillée (rang, matricule,
    // complémentaire) s'importe par le jeu « Importation des couvertures d’assurance ».
    _col('profession', 'Profession', 'texte', longueurMax: 80),
    _col('telephonePersonneAPrevenir', 'Téléphone de la personne à prévenir', 'texte', longueurMax: 20),
  ],
  contexte: (port) {
    final codes = <String, _V>{}, ident = <String, _V>{}, tel = <String, _V>{};
    // Point F : les codes déjà attribués, par rang et année (archivés compris, RG-01 : jamais réutilisés).
    final rangsPris = <String, String>{};
    for (final p in port.toutes('patients')) {
      codes[_n(p['code'])] = p;
      final k = cleCodePatient(p['code']);
      if (k != null) rangsPris[k] = _s(p['code']);
      if (p['dateNaissance'] != null) ident['${_n(p['nom'])}|${_n(p['prenom'])}|${p['dateNaissance']}'] = p;
      if (p['telephone'] != null && _s(p['telephone']).isNotEmpty) tel['${_n(p['nom'])}|${_n(p['prenom'])}|${_s(p['telephone']).replaceAll(RegExp(r'\s'), '')}'] = p;
    }
    final ass = <String, String>{};
    for (final a in port.actives('assureurs')) {
      ass['${a['code']}'] = '${a['nom']}';
    }
    return {'codes': codes, 'rangsPris': rangsPris, 'ident': ident, 'tel': tel, 'assureurs': ass.keys.toList(), 'nomsAssureurs': ass, 'jour': port.jour};
  },
  cle: (v) {
    final k = <String>[];
    if (v['dateNaissance'] != null) k.add('nd:${_n(v['nom'])}|${_n(v['prenom'])}|${v['dateNaissance']}');
    if (v['telephone'] != null) k.add('nt:${_n(v['nom'])}|${_n(v['prenom'])}|${_s(v['telephone']).replaceAll(RegExp(r'\s'), '')}');
    return k;
  },
  existe: (v, ctx) {
    _V? p;
    if (v['dateNaissance'] != null) p = (ctx['ident'] as Map)['${_n(v['nom'])}|${_n(v['prenom'])}|${v['dateNaissance']}'] as _V?;
    if (p == null && v['telephone'] != null) p = (ctx['tel'] as Map)['${_n(v['nom'])}|${_n(v['prenom'])}|${_s(v['telephone']).replaceAll(RegExp(r'\s'), '')}'] as _V?;
    return p != null ? 'doublon probable du dossier ${p['code']} (${p['nom']} ${p['prenom']})' : null;
  },
  regles: (v, ctx, sc, n) {
    final pb = <ProblemeImport>[];
    final jour = ctx['jour'] as String;
    final dn = v['dateNaissance'] as String?, dc = v['dateCreation'] as String?;
    // Point F (RG-01) : un code fourni se contrôle (forme, sigle, année, unicité au magasin et dans le fichier) ; recevable, il est gardé tel quel.
    final cp = v['codePatient'] == null ? '' : _s(v['codePatient']).trim();
    if (cp.isNotEmpty) {
      final vus = (sc['codesPatients'] ??= <String, int>{}) as Map<String, int>;
      final r = importRefusCodePatient(cp, existants: (ctx['rangsPris'] as Map).cast<String, String>(), dejaVus: vus, jour: jour);
      if (r != null) {
        pb.add(_p('Code patient', cp, r.code, importRefus, r.motif, r.geste));
      } else {
        vus[cleCodePatient(cp)!] = n;
        final an = (dc ?? jour).substring(2, 4);
        if (cp.substring(cp.length - 2) != an) {
          pb.add(_p('Code patient', cp, 'CODE_PATIENT_ANNEE_OUVERTURE', importAvertissement, 'le code porte l’année 20${cp.substring(cp.length - 2)}, le dossier est ouvert en 20$an',
              'Renseignez la date d’ouverture réelle du dossier (l’année du code), si le registre la porte.'));
        }
      }
    }
    if (dn == null && v['age'] == null) {
      pb.add(_p('Date de naissance', '', 'CHAMP_OBLIGATOIRE', importRefus, 'ni date de naissance ni âge déclaré', 'Renseignez la date de naissance, ou à défaut l’âge déclaré.'));
    }
    if (dn != null && dn.compareTo(jour) > 0) {
      pb.add(_p('Date de naissance', dn, 'DATE_FUTURE', importRefus, 'la date de naissance est dans le futur', 'Corrigez la date.'));
    }
    if (dc != null && dc.compareTo(jour) > 0) {
      pb.add(_p('Date d’ouverture du dossier', dc, 'DATE_FUTURE', importRefus, 'la date d’ouverture est dans le futur', 'Corrigez la date, ou laissez la colonne vide.'));
    }
    if (v['assureur'] != null && v['numeroPolice'] == null) {
      pb.add(_p('N° de police', '', 'POLICE_ABSENTE', importAvertissement, 'assuré sans numéro de police', 'La prise en charge ne pourra pas s’appliquer avant sa saisie.'));
    }
    if (v['telephone'] == null) {
      pb.add(_p('Téléphone', '', 'TELEPHONE_ABSENT', importAvertissement, 'aucun téléphone : le patient ne pourra pas être rappelé', 'Renseignez-le si le registre papier le porte.'));
    }
    return pb;
  },
  ecrire: (lignes, ecrireFiche, lot, ctx, port) {
    final jour = port.jour;
    // RG-01, point F (09/12/2026) : un code fourni (et contrôlé à l'analyse) est gardé tel quel ; une case vide reçoit le code suivant de la série de l'année
    // d'ouverture, APRÈS le plus grand rang de l'année, codes du fichier compris (jamais réattribué).
    final codes = importCodesAttribues(
      [for (final l in lignes) l.v['codePatient'] == null ? null : _s(l.v['codePatient'])],
      [for (final l in lignes) int.parse(((l.v['dateCreation'] as String?) ?? jour).substring(0, 4))],
      [for (final p in port.toutes('patients')) p['code']],
    );
    for (var i = 0; i < lignes.length; i++) {
      final v = lignes[i].v;
      final creation = (v['dateCreation'] as String?) ?? jour;
      final code = codes[i];
      final fiche = <String, Object?>{
        'code': code,
        'nom': v['nom'],
        'prenom': v['prenom'],
        'sexe': v['sexe'],
        'dateNaissance': v['dateNaissance'],
        'telephone': v['telephone'],
        'quartier': v['quartier'],
        'adresse': v['adresse'],
        'personneAPrevenir': v['personneAPrevenir'],
        'assureur': v['assureur'],
        'numeroPolice': v['numeroPolice'],
        'dateCreation': creation,
        'externe': false,
        'origineDossier': 'Reprise du répertoire papier',
        for (final k in const ['profession', 'telephonePersonneAPrevenir']) if (v[k] != null) k: v[k],
      };
      if (v['dateNaissance'] != null) {
        fiche['age'] = importAgeAu(v['dateNaissance'] as String, jour);
      } else {
        fiche['age'] = v['age'];
        fiche['ageReferenceLe'] = jour;
      }
      if (v['assureur'] != null) {
        fiche['assure'] = true;
        fiche['assureurNom'] = (ctx['nomsAssureurs'] as Map)[v['assureur']];
      }
      ecrireFiche('patients', fiche);
    }
  },
  dependances: (lot, port) {
    final ids = {for (final e in (lot['ecrits'] as List).cast<Map>()) e['id']};
    for (final c in ['consultations', 'factures', 'admissions', 'demandesLabo', 'ordonnances', 'rendezVous']) {
      final r = port.actives(c).where((x) => ids.contains(x['patientId'])).firstOrNull;
      if (r != null) {
        return DependanceImport('DOSSIER_UTILISE', 'le dossier ${r['patientCode'] ?? r['patientId']} est déjà utilisé ($c)', 'Un dossier qui porte des actes ne s’annule pas par son lot : archivez-le à l’écran Patients.');
      }
    }
    return null;
  },
);

// --- 4. TARIFS ET PRIX : voir `jeux_import_tarifs.dart` (le jeu « catalogue des actes » d'avant écrivait des prix dans une liste devenue projection de lecture) ----------

// --- 5. ANALYSES (supporté ; plus de validation manuelle d'un jeu, décision du 23/11/2026) ---------------------------------------------------------------------------------------------

final JeuImport jeuAnalyses = JeuImport(
  id: 'analyses',
  ecran: 'imp-analyses',
  libelle: 'Importation du catalogue des analyses',
  module: 'IMP',
  statut: 'supporte',
  description: 'Entrées du catalogue des examens (code, désignation, section). Les variables, unités et bornes ne se reprennent pas : le biologiste les valide.',
  source: 'Bulletin d’analyses bio-médicales et fiche de résultats du 21/08/2026 (docs/) : 48 analyses au catalogue.',
  limite: 'Seule l’entrée du catalogue est créée. Sans variables ni bornes, un examen importé ne peut pas recevoir de résultat avant que le biologiste les ait saisies et validées.',
  // DÉCISION DE LA DIRECTION DU 08/12/2026 : le jeu alimente la MÊME collection que la fiche du catalogue (`analyses`, écran « Catalogue des analyses »), plus `examensLabo`.
  // Les examens déjà écrits dans `examensLabo` par un import d'avant restent lus (aucune perte) : leur code compte comme « déjà tenu », et leur lot s'annule toujours.
  cibles: const ['analyses'],
  fichierModele: 'modele-import-analyses',
  gesteExiste: 'Retirez la ligne : un examen en service se modifie à l’écran du catalogue du laboratoire.',
  colonnes: [
    _oblig('code', 'Code examen', 'texte', longueurMax: 20, exemple: 'GLY'),
    _oblig('designation', 'Désignation', 'texte', longueurMax: 160, exemple: 'Glycémie à jeun'),
    // La catégorie de la fiche du catalogue : celles déjà tenues au catalogue, et les sections d'origine (un fichier d'avant, par code ou par libellé, se relit encore).
    _oblig('section', 'Section', 'liste', liste: (ctx) => [for (final s in (ctx as Map)['categories'] as List<String>) ValeurListe(s)], exemple: 'Biochimie',
        aide: 'La catégorie du catalogue des analyses.'),
    _col('echantillon', 'Échantillon', 'texte', longueurMax: 60, exemple: 'Sérum'),
    _col('delai', 'Délai de rendu', 'texte', longueurMax: 20, exemple: '4 h'),
  ],
  contexte: (port) {
    final categories = <String>{for (final s in importSectionsLabo) s[1]};
    for (final a in port.actives('analyses')) {
      if ('${a['categorie'] ?? ''}'.trim().isNotEmpty) categories.add('${a['categorie']}'.trim());
    }
    return {
      // Le catalogue (`analyses`) d'abord, puis les examens d'un import d'avant (`examensLabo`) : un code déjà tenu dans l'un ou l'autre ne se double pas.
      'examens': {
        for (final e in port.toutes('examensLabo')) _n(e['code']): e,
        for (final a in port.toutes('analyses')) _n(a['code']): a,
      },
      'categories': (categories.toList()..sort()),
    };
  },
  cle: (v) => [_n(v['code'])],
  existe: (v, ctx) {
    final e = (ctx['examens'] as Map)[_n(v['code'])];
    return e != null ? 'l’examen « ${e['code']} » existe déjà (${e['designation']})' : null;
  },
  regles: (v, ctx, sc, n) => [_p('Code examen', '', 'SANS_VARIABLES', importAvertissement, 'examen importé sans variables ni bornes de référence', 'Le biologiste les saisit puis les valide avant toute saisie de résultat.')],
  ecrire: (lignes, ecrireFiche, lot, ctx, port) {
    for (final l in lignes) {
      final v = l.v;
      // La fiche que l'écran du catalogue écrit : code, désignation, catégorie, échantillon, délai (le tarif se propose à « Tarifs et prix »).
      ecrireFiche('analyses', {
        'code': v['code'],
        'designation': v['designation'],
        'categorie': v['section'],
        if (v['echantillon'] != null) 'echantillon': v['echantillon'],
        if (v['delai'] != null) 'delai': v['delai'],
        'aValider': true,
      });
    }
  },
  dependances: (lot, port) {
    final codes = <Object?>{};
    for (final e in (lot['ecrits'] as List).cast<Map>()) {
      final a = port.parId('${e['collection']}', e['id']);
      if (a != null) codes.add(a['code']);
    }
    final u = port.actives('demandesLabo').where((x) => codes.contains(x['examenCode']) || codes.contains(x['code'])).firstOrNull;
    return u != null ? const DependanceImport('EXAMEN_DEMANDE', 'l’examen est déjà demandé', 'Archivez-le au catalogue du laboratoire.') : null;
  },
);

// --- 6. FOURNISSEURS --------------------------------------------------------------------------------------------------------------

final JeuImport jeuFournisseurs = JeuImport(
  id: 'fournisseurs',
  octetsMaxDefaut: octetsMaxImportCourt,
  ecran: 'imp-fournisseurs',
  libelle: 'Importation des fournisseurs',
  module: 'IMP',
  statut: 'supporte',
  description: 'Fournisseurs de la clinique : identité fiscale, coordonnées, délai, banque.',
  source: 'Factures de vente et bons de livraison collectés (docs/), dont la facture SoBAPS.',
  cibles: const ['fournisseurs'],
  ignorable: true,
  fichierModele: 'modele-import-fournisseurs',
  gesteExiste: 'Retirez la ligne : modifiez la fiche existante à l’écran Fournisseurs.',
  colonnes: [
    _oblig('code', 'Code fournisseur', 'texte', longueurMax: 24, exemple: 'SOBAPS'),
    _oblig('nom', 'Raison sociale', 'texte', longueurMax: 160, exemple: 'SoBAPS SA'),
    _col('type', 'Type', 'texte', longueurMax: 60, exemple: 'Grossiste pharmaceutique'),
    _col('ville', 'Ville', 'texte', longueurMax: 60, exemple: 'Parakou'),
    _col('adresse', 'Adresse', 'texte', longueurMax: 120, exemple: 'BP 201 Parakou'),
    _col('tel', 'Téléphone', 'texte', longueurMax: 60, exemple: '0191484242'),
    _col('ifu', 'IFU', 'texte', motif: RegExp(r'^\d{13}$'), motifTexte: '13 chiffres', exemple: '3202112446712'),
    _col('delai', 'Délai de livraison (jours)', 'entier', min: 0, max: 365, exemple: 5),
    _col('banque', 'Banque', 'texte', longueurMax: 60, exemple: 'BANK OF AFRICA'),
    _col('compte', 'N° de compte', 'texte', longueurMax: 30, exemple: '007393360019', aide: 'Le RIB de la fiche fournisseur.'),
    // Les champs de la fiche fournisseur (identité fiscale et bancaire, 08/12/2026) : facultatifs, un fichier d'avant s'importe encore sans eux.
    _col('rccm', 'RCCM', 'texte', longueurMax: 60),
    _col('courriel', 'Courriel', 'texte', motif: RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$'), motifTexte: 'adresse e-mail'),
    _col('delaiReglement', 'Délai de règlement (jours)', 'entier', min: 0),
    _col('assujettiAib', 'Assujetti à l’AIB', 'liste', liste: _fixe(['Oui', 'Non']), aide: 'Vide : Non.'),
    _col('statutFournisseur', 'Statut', 'liste', liste: (_) => [for (final s in achStatutsFournisseur) ValeurListe(s.$1, s.$2)], aide: 'Vide : Actif.'),
  ],
  contexte: (port) => {
    'f': {for (final f in port.toutes('fournisseurs')) _n(f['code']): f}
  },
  cle: (v) => [_n(v['code'])],
  existe: (v, ctx) {
    final f = (ctx['f'] as Map)[_n(v['code'])];
    return f != null ? 'le fournisseur « ${f['code']} » existe déjà (${f['nom']})' : null;
  },
  regles: (v, ctx, sc, n) => v['ifu'] != null
      ? const []
      : [_p('IFU', '', 'IFU_ABSENT', importAvertissement, 'IFU absent : la facture fournisseur ne sera pas justifiable fiscalement', 'Renseignez-le dès que la facture le porte.')],
  ecrire: (lignes, ecrireFiche, lot, ctx, port) {
    for (final l in lignes) {
      final v = l.v;
      ecrireFiche('fournisseurs', {
        'code': v['code'],
        'nom': v['nom'],
        'type': v['type'],
        'ville': v['ville'],
        'adresse': v['adresse'],
        'tel': v['tel'],
        'ifu': v['ifu'],
        'delai': v['delai'],
        'banque': v['banque'],
        'compte': v['compte'],
        'habilite': false,
        // La fiche lit le RIB sous `rib` (l'ancien `compte` reste écrit pour les lecteurs d'avant).
        if (v['compte'] != null) 'rib': v['compte'],
        for (final k in const ['rccm', 'courriel', 'delaiReglement']) if (v[k] != null) k: v[k],
        if (v['assujettiAib'] != null) 'assujettiAib': v['assujettiAib'] == 'Oui',
        if (v['statutFournisseur'] != null) 'statutFournisseur': v['statutFournisseur'],
      });
    }
  },
  dependances: (lot, port) {
    final codes = <Object?>{};
    for (final e in (lot['ecrits'] as List).cast<Map>()) {
      final a = port.parId('${e['collection']}', e['id']);
      if (a != null) codes.add(a['code']);
    }
    final u = port.actives('commandes').where((x) => codes.contains(x['fournisseur']) || codes.contains(x['fournisseurCode'])).firstOrNull;
    return u != null ? const DependanceImport('FOURNISSEUR_UTILISE', 'une commande est déjà passée à ce fournisseur', 'Archivez-le à l’écran Fournisseurs.') : null;
  },
);

// --- 7. ASSUREURS ----------------------------------------------------------------------------------------------------------------

final JeuImport jeuAssureurs = JeuImport(
  id: 'assureurs',
  octetsMaxDefaut: octetsMaxImportCourt,
  ecran: 'imp-assureurs',
  libelle: 'Importation des compagnies d’assurance',
  module: 'IMP',
  statut: 'supporte',
  description: 'Compagnies d’assurance : code, raison sociale, contacts, état de la convention, RCCM, adresse, IFU, facturation et recouvrement (mode, délai de paiement, plafond).',
  source: 'Treize assureurs relevés dans les documents de cadrage (docs/).',
  cibles: const ['assureurs'],
  fichierModele: 'modele-import-assureurs',
  gesteExiste: 'Retirez la ligne : modifiez la compagnie à l’écran Compagnies.',
  colonnes: [
    _oblig('code', 'Code compagnie', 'texte', motif: RegExp(r'^[A-Za-z0-9]{2,8}$'), motifTexte: '2 à 8 lettres ou chiffres', exemple: 'NSIA'),
    _oblig('nom', 'Raison sociale', 'texte', longueurMax: 120, exemple: 'NSIA ASSURANCE'),
    _col('tel', 'Téléphones', 'texte', longueurMax: 80, exemple: '0153212091 / 0196043695', aide: 'Plusieurs numéros séparés par une barre oblique.'),
    _col('email', 'E-mail', 'texte', motif: RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$'), motifTexte: 'adresse e-mail', exemple: 'contact@exemple.bj'),
    // La liste des états suit celle de la fiche (réglage `listes.m9.etatsConvention`) ; « En négociation » et « Aucune », des fichiers d'avant, se relisent encore.
    _col('convention', 'Convention', 'liste', liste: (_) => [for (final x in assConventions) ValeurListe(x)], anciennes: const ['En négociation', 'Aucune'], exemple: 'Signée'),
    // LA FICHE COMPLÈTE DE LA COMPAGNIE (Direction, 06 et 08/12/2026) : colonnes facultatives ; un fichier d'avant, sans elles, s'importe encore (valeurs vides, rien n'est supposé).
    _col('ifu', 'IFU de la compagnie', 'texte', longueurMax: 20, exemple: '0000000000000', aide: 'Mention d’identification facultative, portée sur les pièces de la compagnie.'),
    _col('contact', 'Personne de contact', 'texte', longueurMax: 120),
    _col('rccm', 'RCCM', 'texte', longueurMax: 60),
    _col('adresse', 'Adresse', 'texte', longueurMax: 160),
    // Les trois colonnes du MÉDECIN-CONSEIL sont retirées du modèle (décision de l'utilisateur du 10/12/2026). Un classeur d'avant qui les porte encore reste ACCEPTÉ : le moteur
    // signale chaque colonne inconnue par un AVERTISSEMENT (`COLONNE_IGNOREE`, « elle est ignorée ») et ne la lit pas ; aucune ligne n'est refusée pour elle.
    _col('facturationNom', 'Contact facturation / recouvrement', 'texte', longueurMax: 120),
    _col('facturationTel', 'Téléphone facturation / recouvrement', 'texte', longueurMax: 60),
    _col('facturationEmail', 'Courriel facturation / recouvrement', 'texte', motif: RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$'), motifTexte: 'adresse e-mail'),
    _col('modeFacturation', 'Mode de facturation', 'liste', liste: (_) => [for (final x in assModesFacturation) ValeurListe(x.$1, x.$2)], aide: 'Vide : non renseigné (rien n’est supposé).'),
    _col('delaiPaiementJours', 'Délai de paiement contractuel (jours)', 'entier', min: 0, aide: 'Celui de la convention. Vide : aucun délai.'),
    _col('plafondGlobal', 'Plafond global d’encours (FCFA)', 'entier', min: 0, aide: 'Vide : aucun plafond.'),
    _col('bonExige', 'Numéro de bon exigé', 'liste', liste: _fixe(['Oui', 'Non']), aide: 'Oui : la caisse refuse une facture à part assurance sans numéro de bon (accord de prise en charge). Vide : Non.'),
    _col('observations', 'Observations', 'texte', longueurMax: 500),
  ],
  contexte: (port) => {
    'a': {for (final a in port.toutes('assureurs')) _n(a['code']): a}
  },
  cle: (v) => [_n(v['code'])],
  existe: (v, ctx) {
    final a = (ctx['a'] as Map)[_n(v['code'])];
    return a != null ? 'la compagnie « ${a['code']} » existe déjà (${a['nom']})' : null;
  },
  regles: (v, ctx, sc, n) => v['convention'] != null
      ? const []
      : [_p('Convention', '', 'CONVENTION_ABSENTE', importAvertissement, 'état de la convention non renseigné', 'Sans convention saisie, la facture reste intégralement au patient.')],
  ecrire: (lignes, ecrireFiche, lot, ctx, port) {
    for (final l in lignes) {
      final v = l.v;
      ecrireFiche('assureurs', {
        'code': v['code'],
        'nom': v['nom'],
        'tel': v['tel'] != null ? [for (final x in '${v['tel']}'.split('/')) x.trim()] : <String>[],
        'email': v['email'],
        'convention': v['convention'],
        'assures': 0,
        // Les champs de la fiche complète : écrits seulement quand le fichier les porte.
        for (final k in const ['ifu', 'contact', 'rccm', 'adresse', 'facturationNom', 'facturationTel', 'facturationEmail', 'modeFacturation', 'delaiPaiementJours', 'plafondGlobal', 'observations'])
          if (v[k] != null) k: v[k],
        if (v['bonExige'] != null) 'bonExige': v['bonExige'] == 'Oui',
      });
    }
  },
  dependances: (lot, port) {
    final codes = <Object?>{};
    for (final e in (lot['ecrits'] as List).cast<Map>()) {
      final a = port.parId('${e['collection']}', e['id']);
      if (a != null) codes.add(a['code']);
    }
    final u = port.actives('souscripteurs').where((x) => codes.contains(x['assureur'])).firstOrNull ?? port.actives('patients').where((x) => codes.contains(x['assureur'])).firstOrNull;
    return u != null ? const DependanceImport('COMPAGNIE_UTILISEE', 'un souscripteur ou un patient dépend de cette compagnie', 'Annulez d’abord le lot des souscripteurs, ou archivez la compagnie.') : null;
  },
);

// --- 8. SOUSCRIPTEURS --------------------------------------------------------------------------------------------------------------

final JeuImport jeuSouscripteurs = JeuImport(
  id: 'souscripteurs',
  octetsMaxDefaut: octetsMaxImportCourt,
  ecran: 'imp-souscripteurs',
  libelle: 'Importation des souscripteurs',
  module: 'IMP',
  statut: 'supporte',
  description: 'Souscripteurs rattachés à une compagnie : n° de police, catégorie, effectif, période.',
  source: 'Relevés de prestations et factures mensuelles par souscripteur (docs/).',
  limite: 'La grille de garanties du souscripteur (taux par catégorie, plafonds, exclusions) ne s’importe pas : elle se saisit à l’écran Souscripteurs. Sans elle, la facture reste intégralement au patient.',
  cibles: const ['souscripteurs'],
  fichierModele: 'modele-import-souscripteurs',
  gesteExiste: 'Retirez la ligne : modifiez le souscripteur à l’écran Souscripteurs.',
  colonnes: [
    _oblig('nom', 'Souscripteur', 'texte', longueurMax: 120, exemple: 'PIB Bénin'),
    _oblig('police', 'N° de police', 'texte', longueurMax: 40, exemple: 'AFR/2024/0100'),
    _oblig('assureur', 'Code compagnie', 'liste', liste: (ctx) => [for (final a in ctx['assureurs'] as List<String>) ValeurListe(a)], exemple: 'AFR', aide: 'Une compagnie déjà connue du magasin : importez-la d’abord.'),
    _col('categorie', 'Catégorie', 'liste', liste: _fixe(['entreprise', 'particulier', 'personnel']), exemple: 'entreprise'),
    _col('effectif', 'Effectif', 'entier', min: 0, exemple: 75),
    _col('dateDebut', 'Date de début', 'date', exemple: '2024-08-01'),
    _col('dateFin', 'Date de fin', 'date', exemple: ''),
    // Le contact du souscripteur (fiche « Conventions & garanties ») : facultatif, un fichier d'avant s'importe encore sans lui.
    _col('contact', 'Interlocuteur', 'texte', longueurMax: 120),
  ],
  contexte: (port) {
    final a = <String, String>{};
    for (final x in port.actives('assureurs')) {
      a['${x['code']}'] = '${x['nom']}';
    }
    return {'polices': {for (final s in port.toutes('souscripteurs')) _n(s['police']): s}, 'nomsAssureurs': a, 'assureurs': a.keys.toList()};
  },
  cle: (v) => [_n(v['police'])],
  existe: (v, ctx) {
    final s = (ctx['polices'] as Map)[_n(v['police'])];
    return s != null ? 'la police « ${s['police']} » existe déjà (${s['nom']})' : null;
  },
  regles: (v, ctx, sc, n) {
    final d = v['dateDebut'] as String?, f = v['dateFin'] as String?;
    if (d != null && f != null && f.compareTo(d) < 0) {
      return [_p('Date de fin', f, 'PERIODE_INVERSEE', importRefus, 'la date de fin précède la date de début', 'Corrigez l’une des deux dates.')];
    }
    return const [];
  },
  ecrire: (lignes, ecrireFiche, lot, ctx, port) {
    for (final l in lignes) {
      final v = l.v;
      ecrireFiche('souscripteurs', {
        'nom': v['nom'],
        'police': v['police'],
        'assureur': v['assureur'],
        'assureurNom': (ctx['nomsAssureurs'] as Map)[v['assureur']],
        'categorie': v['categorie'],
        'effectif': v['effectif'],
        'dateDebut': v['dateDebut'],
        'dateFin': v['dateFin'],
        'grilleSaisie': false,
        if (v['contact'] != null) 'contact': v['contact'],
        'actesExclus': <Object?>[],
        'produitsExclus': <Object?>[],
        'accordPrealable': <Object?>[],
      });
    }
  },
  dependances: (lot, port) {
    final ids = {for (final e in (lot['ecrits'] as List).cast<Map>()) e['id']};
    final u = port.actives('patients').where((x) => ids.contains(x['souscripteurId'])).firstOrNull;
    return u != null ? DependanceImport('SOUSCRIPTEUR_UTILISE', 'le dossier ${u['code']} est rattaché à ce souscripteur', 'Archivez le souscripteur plutôt que d’annuler son lot.') : null;
  },
);

// --- 9. PLAN COMPTABLE -------------------------------------------------------------------------------------------------------------

final JeuImport jeuPlanComptable = JeuImport(
  id: 'plan-comptable',
  ecran: 'imp-plan-comptable',
  libelle: 'Importation du plan comptable',
  module: 'IMP',
  statut: 'supporte',
  description: 'Comptes SYSCOHADA : numéro, libellé, journal par défaut. La classe se déduit du premier chiffre.',
  source: 'Plan comptable de la clinique, classeur SYSCOHADA 2025 (docs/) : 93 comptes.',
  cibles: const ['comptes'],
  fichierModele: 'modele-import-plan-comptable',
  gesteExiste: 'Retirez la ligne : un numéro de compte ne se double jamais au plan (le plan ne tolère aucun doublon).',
  colonnes: [
    // Direction, 08/12/2026 : l'exemple est le compte de caisse validé (571100). La règle reste « 4 à 8 chiffres » (la fiche en saisit 6) : les plans d'origine, que les
    // vecteurs de la maquette rejouent, portent des comptes à 4 chiffres (6051).
    _oblig('num', 'N° de compte', 'texte', motif: RegExp(r'^[1-9]\d{3,7}$'), motifTexte: 'numéro de 4 à 8 chiffres, premier chiffre de 1 à 9', exemple: '571100'),
    _oblig('libelle', 'Libellé', 'texte', longueurMax: 160, exemple: 'Caisse'),
    _col('journal', 'Journal', 'liste', liste: (_) => [for (final j in importJournaux) ValeurListe(j[0], j[0])], exemple: 'CAI'),
  ],
  contexte: (port) => {
    'comptes': {for (final x in port.toutes('comptes')) if (x['statut'] != 'archive') '${x['num']}': x}
  },
  cle: (v) => ['${v['num']}'],
  existe: (v, ctx) {
    final c = (ctx['comptes'] as Map)['${v['num']}'];
    return c != null ? 'le compte ${c['num']} existe déjà (${c['libelle']})' : null;
  },
  regles: _aucun,
  ecrire: (lignes, ecrireFiche, lot, ctx, port) {
    for (final l in lignes) {
      final v = l.v;
      ecrireFiche('comptes', {'num': v['num'], 'libelle': v['libelle'], 'classe': int.parse('${v['num']}'[0]), 'journal': v['journal'] ?? 'OD'});
    }
  },
  dependances: (lot, port) {
    final nums = <String>{};
    for (final e in (lot['ecrits'] as List).cast<Map>()) {
      final a = port.parId('${e['collection']}', e['id']);
      if (a != null) nums.add('${a['num']}');
    }
    final u = port.actives('ecritures').where((x) => nums.contains('${x['compte']}')).firstOrNull;
    return u != null ? DependanceImport('COMPTE_UTILISE', 'le compte ${u['compte']} porte déjà l’écriture ${u['numero']}', 'Archivez le compte au plan plutôt que d’annuler son lot.') : null;
  },
);

// --- 10. SOLDES D'OUVERTURE -------------------------------------------------------------------------------------------------------

final JeuImport jeuSoldesOuverture = JeuImport(
  id: 'soldes-ouverture',
  restreint: true,
  ecran: 'imp-soldes-ouverture',
  libelle: 'Importation des soldes d’ouverture',
  module: 'IMP',
  statut: 'supporte',
  description: 'À-nouveaux d’un exercice : une pièce du journal AN, en brouillon, équilibrée. Seules les classes 1 à 5 se reportent.',
  source: 'Bilan de clôture de l’exercice précédent : liasse déposée le 15/05/2026 (docs/).',
  cibles: const ['ecritures'],
  fichierModele: 'modele-import-soldes-ouverture',
  colonnes: [
    _oblig('date', 'Date', 'date', exemple: '2026-01-01', aide: 'Premier jour de l’exercice. Une seule date pour tout le fichier.'),
    _oblig('compte', 'N° de compte', 'texte', motif: RegExp(r'^[1-9]\d{3,7}$'), motifTexte: 'numéro de 4 à 8 chiffres', exemple: '571000'),
    _col('libelle', 'Libellé', 'texte', longueurMax: 160, exemple: 'Caisse à l’ouverture'),
    _col('tiers', 'Tiers', 'texte', longueurMax: 80, exemple: '', aide: 'Comptes de tiers (40, 41, 42, 43, 44, 47) : une ligne par tiers, le même compte peut donc se répéter.'),
    _col('debit', 'Débit', 'entier', min: 0, exemple: 250000),
    _col('credit', 'Crédit', 'entier', min: 0, exemple: ''),
  ],
  contexte: (port) {
    final c = <String, _V>{}, an = <String, String>{};
    for (final x in port.toutes('comptes')) {
      if (x['statut'] != 'archive') c['${x['num']}'] = x;
    }
    for (final e in port.toutes('ecritures')) {
      if (e['journal'] == 'AN' && e['statut'] != 'archive') an['${e['date']}'.substring(0, 4)] = '${e['numero']}';
    }
    return {'comptes': c, 'an': an};
  },
  cle: (v) => ['${v['compte']}|${_n(v['tiers'] ?? '')}'],
  existe: (v, ctx) => null,
  regles: (v, ctx, sc, n) {
    final pb = <ProblemeImport>[];
    final d = _num(v['debit']), cr = _num(v['credit']);
    final compte = '${v['compte']}';
    if ((ctx['comptes'] as Map)[compte] == null) {
      pb.add(_p('N° de compte', compte, 'COMPTE_INCONNU', importRefus, 'le compte $compte n’existe pas au plan comptable', 'Importez-le d’abord (jeu Plan comptable) ou corrigez le numéro.'));
    }
    if (int.parse(compte[0]) > 5) {
      pb.add(_p('N° de compte', compte, 'CLASSE_NON_REPORTABLE', importRefus, 'un compte de gestion (classes 6, 7, 8, 9) ne se reporte jamais : il est soldé par le résultat', 'Retirez la ligne : seules les classes 1 à 5 forment l’ouverture.'));
    }
    if (d > 0 && cr > 0) {
      pb.add(_p('Crédit', cr, 'DEUX_SENS', importRefus, 'une ligne d’écriture a un sens, pas deux : débit et crédit sont tous deux renseignés', 'Gardez le solde net dans UNE seule des deux colonnes.'));
    }
    if (d == 0 && cr == 0) {
      pb.add(_p('Débit', 0, 'LIGNE_NULLE', importRefus, 'ligne sans montant', 'Renseignez le débit ou le crédit, ou retirez la ligne.'));
    }
    return pb;
  },
  reglesLot: (lignes, ctx) {
    final pb = <ProblemeImport>[];
    final dates = <String>[];
    num td = 0, tc = 0;
    for (final l in lignes) {
      final d = '${l.v['date']}';
      if (!dates.contains(d)) dates.add(d);
      td += _num(l.v['debit']);
      tc += _num(l.v['credit']);
    }
    String fr(num x) => x.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '\u202F');
    if (dates.length > 1) {
      pb.add(_p('Date', dates.join(', '), 'DATES_MULTIPLES', importRefus, 'le fichier porte ${dates.length} dates : l’ouverture est une seule pièce à une seule date', 'Alignez toutes les lignes sur le premier jour de l’exercice.'));
    }
    if (td != tc) {
      pb.add(_p('Débit / Crédit', 'débit $td ≠ crédit $tc', 'RG10_DESEQUILIBRE', importRefus,
          'écriture non équilibrée : total débit ${fr(td)}, total crédit ${fr(tc)}, écart ${fr((td - tc).abs())}', 'Corrigez les montants jusqu’à égalité des deux totaux ; aucune pièce déséquilibrée ne s’écrit.'));
    }
    if (dates.length == 1 && (ctx['an'] as Map)[dates.first.substring(0, 4)] != null) {
      pb.add(_p('Date', dates.first, 'A_NOUVEAU_EXISTANT', importRefus, 'l’exercice ${dates.first.substring(0, 4)} porte déjà un à-nouveau (${(ctx['an'] as Map)[dates.first.substring(0, 4)]})',
          'Un exercice ne s’ouvre qu’une fois : annulez d’abord le lot ou l’à-nouveau existant.'));
    }
    return pb;
  },
  ecrire: (lignes, ecrireFiche, lot, ctx, port) {
    final dateAn = lignes.first.v['date'];
    // Le PLUS GRAND rang déjà porté par les pièces d'à-nouveau de l'année + 1 (archivées comprises), et non le nombre de LIGNES du journal AN.
    final numero = numeroSuivant('compta.a-nouveaux', date: dateAn, existants: [for (final e in port.toutes('ecritures')) if (e['journal'] == 'AN') e]);
    final libJ = importJournaux.where((j) => j[0] == 'AN').map((j) => j[1]).firstOrNull ?? 'À-nouveaux';
    for (final l in lignes) {
      final v = l.v;
      final c = port.toutes('comptes').where((x) => '${x['num']}' == '${v['compte']}').firstOrNull ?? <String, Object?>{};
      ecrireFiche('ecritures', {
        'numero': numero,
        'date': v['date'],
        'journal': 'AN',
        'journalLibelle': libJ,
        'libelle': v['libelle'] ?? 'Solde d’ouverture ${v['compte']}${v['tiers'] != null ? ' ${v['tiers']}' : ''}',
        'compte': '${v['compte']}',
        'compteLibelle': c['libelle'] ?? '',
        'debit': v['debit'] ?? 0,
        'credit': v['credit'] ?? 0,
        'origine': cpcOrigineImportOuverture,
        'statut': 'brouillon',
      });
    }
  },
  dependances: (lot, port) => null,
);

/// Les dix jeux de la maquette, les six du 11/11/2026 (produits, stock détail, transferts, inventaire, emplacements, courriers), puis les sept référentiels du lot « jeux supplémentaires ».
final List<JeuImport> jeuxImport = [
  jeuGrandStock,
  jeuPersonnel,
  jeuPatients,
  jeuTarifs,
  jeuAnalyses,
  jeuFournisseurs,
  jeuAssureurs,
  jeuSouscripteurs,
  jeuPlanComptable,
  jeuSoldesOuverture,
  jeuProduits,
  jeuStockDetail,
  jeuTransferts,
  jeuInventaire,
  jeuEmplacements,
  jeuCourriers,
  // Lot « jeux supplémentaires » : quatre référentiels de configuration (direct et demande), trois jeux restreints (direct seul).
  jeuNaturesFacture,
  jeuCentresCouts,
  jeuUnitesLabo,
  jeuCatalogueImagerie,
  jeuPrestataires,
  jeuImmobilisations,
  jeuBudgets,
  // T13 : les garanties datées (direct et demande, configuration de la mère) et les couvertures datées des assurés (direct seul, restreint).
  jeuGaranties,
  jeuCouverturesAssurance,
  // Le prix d'achat des produits par proposition (même fabrique, même chemin que l'écran « Changer le prix d'achat »), restreint à la mère.
  jeuTarifsProduits,
  // Module RH, lot 4 (24/11/2026) : la grille salariale (catégories, échelons, coefficients ; aucun montant), restreinte, son écran `imp-grille-salariale` ajouté par le poste.
  jeuGrilleSalariale,
  // 25/11/2026 (Direction : le jeu des types de pièces certifiantes est vidé, le mécanisme d'importation reste) : les types et leurs textes, écran `imp-types-piece` ajouté par le poste.
  jeuTypesPiece,
  // Administration v3 (Direction, 07/12/2026) : le répertoire des ambulances (aucun numéro inventé : une fiche sans téléphone s'importe « à compléter »), écran `imp-ambulances` ajouté par le poste.
  jeuAmbulances,
  // Configuration v2 (07/12/2026) : les nomenclatures normées s'importent du fichier de l'utilisateur (CIM-10, BI-RADS, tranches d'âge du ministère) ; écrans ajoutés par le poste.
  jeuPathologiesCim10,
  jeuBirads,
  jeuTranchesAge,
];

/// Les anciens identifiants de jeu qui survivent à une refonte (un fichier ou une demande d'avant : `actes` devient `tarifs`).
const Map<String, String> _anciensJeux = {'actes': 'tarifs'};

JeuImport? jeuImportParId(String id) {
  final cible = _anciensJeux[id] ?? id;
  return jeuxImport.where((j) => j.id == cible).firstOrNull;
}
JeuImport? jeuImportParEcran(String ecran) => jeuxImport.where((j) => j.ecran == ecran).firstOrNull;
